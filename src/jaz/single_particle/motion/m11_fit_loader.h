#ifndef M11_FIT_LOADER_H
#define M11_FIT_LOADER_H

// POL-M11: fused, frame-batched loader of the Fourier observations used by
// motion fitting. For 8-bit LZW stripped TIFF movies it replaces
// MicrographHandler::loadMovie (+ the per-particle power normalisation) with
// one pass per frame batch:
//   strip-parallel decode -> gain (and --hot) -> defect repair -> particle x
//   frame window extraction / r2c FFT / crop, all frames' tasks in one
//   dynamically scheduled loop, with persistent per-thread FFT plans and
//   frame buffers (no per-frame allocations).
// The observation values are bitwise identical to the stock loader except for
// the defect-repair random draws: by default they come from a per-movie
// counter-based generator (deterministic for any thread / worker layout);
// RELION_M11_STOCK_RNG=1 reproduces the stock single-threaded rand() sequence
// (bitwise identical to stock --j 1 with one micrograph worker).
// RELION_M11_LOADER=0 restores the stock loader.

#include <memory>
#include <vector>
#include <src/image.h>
#include <src/metadata_table.h>

class MicrographHandler;

class M11FitLoader
{
	public:

		M11FitLoader();
		~M11FitLoader();
		M11FitLoader(const M11FitLoader&) = delete;
		M11FitLoader& operator=(const M11FitLoader&) = delete;

		static bool enabled();

		// Returns false (and leaves 'movie' untouched) if this movie cannot be
		// handled; the caller then uses the stock loader.
		bool load(
			const MetaDataTable& mdt, MicrographHandler& mh,
			int s, double angpix, int nthreads,
			std::vector<std::vector<Image<Complex>>>& movie);

		// wall seconds of the last successful load
		double tDecode, tDefect, tExtract, tNorm;

	private:

		struct Impl;
		std::unique_ptr<Impl> d;
};

#endif
