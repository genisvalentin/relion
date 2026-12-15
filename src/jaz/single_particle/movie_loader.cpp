#include "movie_loader.h"

#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <memory>
#include <vector>
#include <omp.h>

namespace {
using Tiff = std::unique_ptr<TIFF, decltype(&TIFFClose)>;

// Each outer micrograph worker owns its own TIFF handles and decoder scratch.
// Do not share libtiff handles between threads: its codec/file cursor is mutable.
struct TiffSession
{
    std::string name;
    int threads = 0;
    long width = 0, height = 0;
    uint32_t rows = 0, strips = 0;
    uint64_t stripBytes = 0;
    std::vector<toff_t> directories;
    std::vector<Tiff> handles;
    std::vector<unsigned char> scratch;

    bool open(const std::string& movie, int requested)
    {
        Tiff first(TIFFOpen(movie.c_str(), "r"), TIFFClose);
        if (!first) return false;
        uint32_t w = 0, h = 0;
        uint16_t bits = 0, sample = 0, samples = 0, compression = 0;
        TIFFGetField(first.get(), TIFFTAG_IMAGEWIDTH, &w);
        TIFFGetField(first.get(), TIFFTAG_IMAGELENGTH, &h);
        TIFFGetFieldDefaulted(first.get(), TIFFTAG_BITSPERSAMPLE, &bits);
        TIFFGetFieldDefaulted(first.get(), TIFFTAG_SAMPLEFORMAT, &sample);
        TIFFGetFieldDefaulted(first.get(), TIFFTAG_SAMPLESPERPIXEL, &samples);
        TIFFGetFieldDefaulted(first.get(), TIFFTAG_COMPRESSION, &compression);
        TIFFGetFieldDefaulted(first.get(), TIFFTAG_ROWSPERSTRIP, &rows);
        if (!w || !h || bits != 8 || sample != SAMPLEFORMAT_UINT ||
            samples != 1 || TIFFIsTiled(first.get()) ||
            compression != COMPRESSION_LZW || !rows) return false;
        width = w;
        height = h;
        strips = TIFFNumberOfStrips(first.get());
        stripBytes = static_cast<uint64_t>(width) * std::min<long>(height, rows);
        if (strips < 2 || strips != 1 + (height - 1) / rows ||
            stripBytes > (1u << 20) ||
            TIFFStripSize(first.get()) != static_cast<tmsize_t>(stripBytes)) return false;

        // Index the IFD chain once rather than rescan it for each frame.
        // Reject mixed frame layouts; the general Image path handles those.
        do {
            uint32_t fw = 0, fh = 0, fr = 0;
            uint16_t fb = 0, fs = 0, fsp = 0, fc = 0;
            TIFFGetField(first.get(), TIFFTAG_IMAGEWIDTH, &fw);
            TIFFGetField(first.get(), TIFFTAG_IMAGELENGTH, &fh);
            TIFFGetFieldDefaulted(first.get(), TIFFTAG_ROWSPERSTRIP, &fr);
            TIFFGetFieldDefaulted(first.get(), TIFFTAG_BITSPERSAMPLE, &fb);
            TIFFGetFieldDefaulted(first.get(), TIFFTAG_SAMPLEFORMAT, &fs);
            TIFFGetFieldDefaulted(first.get(), TIFFTAG_SAMPLESPERPIXEL, &fsp);
            TIFFGetFieldDefaulted(first.get(), TIFFTAG_COMPRESSION, &fc);
            if (fw != w || fh != h || fr != rows || fb != bits || fs != sample ||
                fsp != samples || fc != compression || TIFFIsTiled(first.get()) ||
                TIFFNumberOfStrips(first.get()) != strips) return false;
            directories.push_back(TIFFCurrentDirOffset(first.get()));
        } while (TIFFReadDirectory(first.get()));
        if (directories.empty()) return false;
        threads = std::min<uint32_t>(std::min(std::max(requested, 1), 16), strips);
        handles.reserve(threads);
        handles.push_back(std::move(first));
        for (int i = 1; i < threads; ++i) {
            Tiff handle(TIFFOpen(movie.c_str(), "r"), TIFFClose);
            if (!handle) return false;
            handles.push_back(std::move(handle));
        }
        scratch.resize(threads * stripBytes);
        name = movie;
        return true;
    }
};
} // namespace

bool MovieLoader::readParallelTiffFrame(const std::string& name, int frame, int num_threads,
                                       long width, long height, Image<float>& destination,
                                       long* totalFrames)
{
    if (std::getenv("RELION_POLISH_SERIAL_TIFF")) return false;
    const FileName ext = FileName(name).getFileFormat();
    if ((ext != "tif" && ext != "tiff") || name.find_first_of("@:%") != std::string::npos)
        return false;

    // Only one active movie per outer worker; switching micrographs closes all
    // old handles. The decoder never retains corrected movie frames.
    static thread_local TiffSession session;
    if (session.name != name || session.threads == 0) {
        session = TiffSession();
        if (!session.open(name, num_threads)) {
            session = TiffSession();
            return false;
        }
        std::cerr << " + POL-M09: one-open TIFF session: " << name << std::endl;
    }
    if (width && (session.width != width || session.height != height)) return false;
    if (frame < 0 || static_cast<size_t>(frame) >= session.directories.size()) return false;
    if (totalFrames) *totalFrames = session.directories.size();

    destination().resizeNoCp(1, 1, session.height, session.width);
    float* const pixels = MULTIDIM_ARRAY(destination());
    int failed = 0;
    #pragma omp parallel for num_threads(session.threads) schedule(static) reduction(|:failed)
    for (uint32_t strip = 0; strip < session.strips; ++strip) {
        const int thread = omp_get_thread_num();
        TIFF* handle = session.handles[thread].get();
        // Each thread visits a different strip but stays within its IFD.
        if (TIFFCurrentDirOffset(handle) != session.directories[frame] &&
            !TIFFSetSubDirectory(handle, session.directories[frame])) {
            failed = 1;
            continue;
        }
        auto* const buf = session.scratch.data() + thread * session.stripBytes;
        const long y0 = static_cast<long>(strip) * session.rows;
        const long count = std::min<long>(session.height - y0, session.rows);
        const tmsize_t bytes = count * session.width;
        if (TIFFReadEncodedStrip(handle, strip, buf, bytes) != bytes) {
            failed = 1;
            continue;
        }
        for (long y = 0; y < count; ++y) {
            // Preserve Image::readTIFF's Y reversal and original float conversion.
            const auto* src = buf + session.width * y;
            auto* dst = pixels + (session.height - 1 - y0 - y) * session.width;
            for (long x = 0; x < session.width; ++x) dst[x] = src[x];
        }
    }
    if (failed) {
        REPORT_ERROR_STR("Failed to decode TIFF " << name << " frame " << frame + 1);
    }
    return true;
}
