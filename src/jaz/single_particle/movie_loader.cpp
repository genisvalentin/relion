#include "movie_loader.h"

#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <memory>
#include <vector>
#include <omp.h>

// Limit this fast path to ordinary unsigned-byte, stripped LZW movies. The
// general Image reader remains responsible for other formats, including packed
// 4-bit super-resolution TIFFs and calls that request an entire movie stack.
bool MovieLoader::readParallelTiffFrame(const std::string& name, int frame, int num_threads,
                                      long width, long height, Image<float>& destination)
{
	if (std::getenv("RELION_POLISH_SERIAL_TIFF")) return false;
	const FileName ext = FileName(name).getFileFormat();
	if ((ext != "tif" && ext != "tiff") || name.find_first_of("@:%") != std::string::npos)
		return false;

	using Tiff = std::unique_ptr<TIFF, decltype(&TIFFClose)>;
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

	// Do not share a TIFF handle (libtiff's codec and file cursor are mutable).
	// One handle and at most 1 MiB of decode scratch per worker, up to 16
	// workers. Jump to the chosen IFD once per handle, not through earlier pages.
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
			// Match Image::readTIFF's Y reversal without making a second pass
			// over the frame. Workers own disjoint output rows.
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