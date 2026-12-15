#include "movie_loader.h"

#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <vector>
#include <omp.h>

namespace {
using Tiff = std::unique_ptr<TIFF, decltype(&TIFFClose)>;

// Same-binary control: RELION_POLISH_TIFF_SESSION=0 restores the v19
// per-frame parallel decoder (fresh handles for every frame).
bool tiffSessionDisabled()
{
    const char* value = std::getenv("RELION_POLISH_TIFF_SESSION");
    return value && std::strcmp(value, "0") == 0;
}

// One session per outer micrograph worker (std::thread). Each strip-decoding
// OpenMP thread owns one libtiff handle and one strip buffer; handles are never
// shared, and no decoded movie frame is retained between calls.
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

        // Index the IFD chain once instead of re-walking it for every frame.
        // Mixed layouts fall back to the general reader.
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

// v19 decoder: opens up to 16 handles for every requested frame. Limited to
// ordinary unsigned-byte, stripped LZW movies; other formats use Image::read.
bool MovieLoader::readParallelTiffFrame(const std::string& name, int frame, int num_threads,
                                      long width, long height, Image<float>& destination)
{
	if (std::getenv("RELION_POLISH_SERIAL_TIFF")) return false;
	const FileName ext = FileName(name).getFileFormat();
	if ((ext != "tif" && ext != "tiff") || name.find_first_of("@:%") != std::string::npos)
		return false;

	Tiff first(TIFFOpen(name.c_str(), "r"), TIFFClose);
	if (!first) return false;
	const auto compatible = [width, height](TIFF* tiff)
	{
		uint32_t w = 0, h = 0;
		uint16_t bits = 0, sample = 0, samples = 0;
		TIFFGetField(tiff, TIFFTAG_IMAGEWIDTH, &w);
		TIFFGetField(tiff, TIFFTAG_IMAGELENGTH, &h);
		TIFFGetFieldDefaulted(tiff, TIFFTAG_BITSPERSAMPLE, &bits);
		TIFFGetFieldDefaulted(tiff, TIFFTAG_SAMPLEFORMAT, &sample);
		TIFFGetFieldDefaulted(tiff, TIFFTAG_SAMPLESPERPIXEL, &samples);
		return w > 0 && h > 0 && w == width && h == height && bits == 8 &&
		       sample == SAMPLEFORMAT_UINT && samples == 1 && !TIFFIsTiled(tiff);
	};
	if (!compatible(first.get()) || !TIFFSetDirectory(first.get(), frame) || !compatible(first.get()))
		return false;

	uint16_t compression = 0;
	uint32_t rows = 0;
	TIFFGetFieldDefaulted(first.get(), TIFFTAG_COMPRESSION, &compression);
	TIFFGetFieldDefaulted(first.get(), TIFFTAG_ROWSPERSTRIP, &rows);
	if (compression != COMPRESSION_LZW || !rows) return false;
	const uint32_t strips = TIFFNumberOfStrips(first.get());
	const tmsize_t stripSize = TIFFStripSize(first.get());
	const auto stripBytes = static_cast<uint64_t>(width) * std::min<long>(height, rows);
	if (strips < 2 || strips != 1 + (height - 1) / rows || stripBytes > (1u << 20) ||
	    stripSize != static_cast<tmsize_t>(stripBytes))
		return false;

	const int threads = std::min<uint32_t>(std::min(num_threads, 16), strips);
	const auto directory = TIFFCurrentDirOffset(first.get());
	std::vector<Tiff> handles;
	handles.reserve(threads);
	handles.push_back(std::move(first));
	for (int i = 1; i < threads; ++i)
	{
		Tiff handle(TIFFOpen(name.c_str(), "r"), TIFFClose);
		if (!handle || (TIFFCurrentDirOffset(handle.get()) != directory &&
		                !TIFFSetSubDirectory(handle.get(), directory)))
			return false;
		handles.push_back(std::move(handle));
	}
	std::vector<unsigned char> scratch(threads * stripBytes);
	destination().resizeNoCp(1, 1, height, width);
	float* const pixels = MULTIDIM_ARRAY(destination());
	int failed = 0;
	#pragma omp parallel for num_threads(threads) schedule(static) reduction(|:failed)
	for (uint32_t strip = 0; strip < strips; ++strip)
	{
		const int thread = omp_get_thread_num();
		auto* const buf = scratch.data() + thread * stripBytes;
		const long y0 = static_cast<long>(strip) * rows;
		const long count = std::min<long>(height - y0, rows);
		const tmsize_t bytes = count * width;
		if (TIFFReadEncodedStrip(handles[thread].get(), strip, buf, bytes) != bytes)
		{
			failed = 1;
			continue;
		}
		for (long y = 0; y < count; ++y)
		{
			// Match Image::readTIFF's Y reversal; workers own disjoint rows.
			const auto* src = buf + width * y;
			auto* dst = pixels + (height - 1 - y0 - y) * width;
			for (long x = 0; x < width; ++x) dst[x] = src[x];
		}
	}
	if (failed)
	{
		REPORT_ERROR_STR("Failed to decode TIFF " << name << " frame " << frame + 1);
	}
	return true;
}

bool MovieLoader::readStreamingTiffFrame(const std::string& name, int frame, int num_threads,
                                       long width, long height, Image<float>& destination,
                                       long* totalFrames)
{
    if (std::getenv("RELION_POLISH_SERIAL_TIFF") || tiffSessionDisabled()) return false;
    const FileName ext = FileName(name).getFileFormat();
    if ((ext != "tif" && ext != "tiff") || name.find_first_of("@:%") != std::string::npos)
        return false;

    // One active movie per outer worker; switching micrographs closes the old
    // handles. thread_local is resolved per OpenMP thread too, so take the
    // calling worker's session address before entering the parallel region.
    static thread_local TiffSession owned;
    TiffSession* const s = &owned;
    if (s->name != name || s->threads == 0) {
        *s = TiffSession();
        if (!s->open(name, num_threads)) {
            *s = TiffSession();
            return false;
        }
        std::cerr << " + POL-M09: one-open TIFF session (" << s->threads
                  << " decoder handles): " << name << std::endl;
    }
    if (width && (s->width != width || s->height != height)) return false;
    if (frame < 0 || static_cast<size_t>(frame) >= s->directories.size()) return false;
    if (totalFrames) *totalFrames = s->directories.size();

    // Position each handle on the requested IFD by offset (no IFD-chain walk).
    for (int i = 0; i < s->threads; ++i) {
        TIFF* const handle = s->handles[i].get();
        if (TIFFCurrentDirOffset(handle) != s->directories[frame] &&
            !TIFFSetSubDirectory(handle, s->directories[frame])) {
            REPORT_ERROR_STR("Failed to seek TIFF " << name << " frame " << frame + 1);
        }
    }

    destination().resizeNoCp(1, 1, s->height, s->width);
    float* const pixels = MULTIDIM_ARRAY(destination());
    int failed = 0;
    #pragma omp parallel for num_threads(s->threads) schedule(static) reduction(|:failed)
    for (uint32_t strip = 0; strip < s->strips; ++strip) {
        const int thread = omp_get_thread_num();
        TIFF* const handle = s->handles[thread].get();
        auto* const buf = s->scratch.data() + thread * s->stripBytes;
        const long y0 = static_cast<long>(strip) * s->rows;
        const long count = std::min<long>(s->height - y0, s->rows);
        const tmsize_t bytes = count * s->width;
        if (TIFFReadEncodedStrip(handle, strip, buf, bytes) != bytes) {
            failed = 1;
            continue;
        }
        for (long y = 0; y < count; ++y) {
            // Preserve Image::readTIFF's Y reversal and float conversion.
            const auto* src = buf + s->width * y;
            auto* dst = pixels + (s->height - 1 - y0 - y) * s->width;
            for (long x = 0; x < s->width; ++x) dst[x] = src[x];
        }
    }
    if (failed) {
        REPORT_ERROR_STR("Failed to decode TIFF " << name << " frame " << frame + 1);
    }
    return true;
}
