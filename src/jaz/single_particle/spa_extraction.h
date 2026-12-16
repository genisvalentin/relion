#ifndef SPA_EXTRACTION_H
#define SPA_EXTRACTION_H

#include <src/metadata_table.h>
#include <src/image.h>
#include <src/jaz/image/raw_image.h>
#include <src/jaz/gravis/t2Vector.h>
#include <src/jaz/single_particle/parallel_ft.h>
#include <src/jaz/single_particle/img_proc/filter_helper.h>
#include <vector>


class SpaExtraction
{
	public:
		
		// @TODO: replace output type by vector<BufferedImage>
		template <typename T>
		static std::vector<std::vector<Image<Complex>>> extractMovieStackFS(
				const MetaDataTable& mdt, 
				const RawImage<T>& movie,
				int boxSize,
				double outPs, double coordsPs, double moviePs, double dataPs, // @TODO: replace by data type
				const std::vector<std::vector<gravis::d2Vector>>* offsets_in,
				std::vector<std::vector<gravis::d2Vector>>* offsets_out,
				int num_threads);
};

template <typename T>
std::vector<std::vector<Image<Complex>>> SpaExtraction::extractMovieStackFS(
		const MetaDataTable& mdt, 
		const RawImage<T>& movie,
		int boxSize,
		double outPs, double coordsPs, double moviePs, double dataPs,
		const std::vector<std::vector<gravis::d2Vector>>* offsets_in,
		std::vector<std::vector<gravis::d2Vector>>* offsets_out,
		int num_threads)
{
	std::vector<std::vector<Image<Complex>>> out(mdt.numberOfObjects());
	const long pc = mdt.numberOfObjects();

	const int w0 = movie.xdim;
	const int h0 = movie.ydim;
	const int fc = movie.zdim;

	if (dataPs < 0) 
	{
		dataPs = outPs;
	}

	for (long p = 0; p < pc; p++)
	{
		out[p] = std::vector<Image<Complex>>(fc);
	}

	const int sqMg = 2*(int)(0.5 * boxSize * outPs / moviePs + 0.5);

	std::vector<ParFourierTransformer> fts(num_threads);

	std::vector<Image<RFLOAT>> aux0(num_threads);
	std::vector<Image<Complex>> aux1(num_threads);

	for (int th = 0; th < num_threads; th++)
	{
		aux0[th] = Image<RFLOAT>(sqMg, sqMg);

		if (outPs != moviePs)
		{
			aux1[th] = Image<Complex>(sqMg/2 + 1, sqMg);
		}
	}

	// Streaming recombination supplies one frame, so give each worker its
	// own particles and scratch space. Keep the existing multi-frame schedule.
	const bool splitParticles = fc == 1 && num_threads > 1;
	const long tasks = splitParticles ? pc : fc;
	#pragma omp parallel for num_threads(num_threads)
	for (long task = 0; task < tasks; task++)
	{
		const long f = splitParticles ? 0 : task;
		const long first = splitParticles ? task : 0;
		const long end = splitParticles ? task + 1 : pc;
		const int t = omp_get_thread_num();
		for (long p = first; p < end; p++)
		{
			// POL-M10: no full sqMg x sqMg complex placeholder per particle-frame
			// (41 MB allocated, zeroed and discarded at a 1600 px window); both
			// branches below assign the result.

			double xpC, ypC;

			mdt.getValue(EMDL_IMAGE_COORD_X, xpC, p);
			mdt.getValue(EMDL_IMAGE_COORD_Y, ypC, p);

			const double xpO = (int)(coordsPs * xpC / dataPs);
			const double ypO = (int)(coordsPs * ypC / dataPs);

			int x0 = (int)round(xpO * dataPs / moviePs) - sqMg / 2;
			int y0 = (int)round(ypO * dataPs / moviePs) - sqMg / 2;

			if (offsets_in != 0 && offsets_out != 0)
			{
				double dxM = (*offsets_in)[p][f].x * outPs / moviePs;
				double dyM = (*offsets_in)[p][f].y * outPs / moviePs;

				int dxI = (int)round(dxM);
				int dyI = (int)round(dyM);

				x0 += dxI;
				y0 += dyI;

				double dxR = (dxM - dxI) * moviePs / outPs;
				double dyR = (dyM - dyI) * moviePs / outPs;

				(*offsets_out)[p][f] = gravis::d2Vector(dxR, dyR);
			}

			for (long int y = 0; y < sqMg; y++)
			for (long int x = 0; x < sqMg; x++)
			{
				int xx = x0 + x;
				int yy = y0 + y;

				if (xx < 0) xx = 0;
				else if (xx >= w0) xx = w0 - 1;

				if (yy < 0) yy = 0;
				else if (yy >= h0) yy = h0 - 1;

				DIRECT_NZYX_ELEM(aux0[t].data, 0, 0, y, x) = movie(xx,yy,f);
			}

			if (outPs == moviePs)
			{
				fts[t].FourierTransform(aux0[t](), out[p][f]());
			}
			else
			{
				// POL-M10: same values as FourierTransform (normalises every
				// coefficient by /= size) followed by cropCorner2D, but only the
				// kept corner is normalised and copied, straight from the
				// transformer's buffer (no full-size copy).
				fts[t].setReal(aux0[t]());
#ifdef RELION_SINGLE_PRECISION
				fftwf_execute_dft_r2c(fts[t].fPlanForward, MULTIDIM_ARRAY(aux0[t]()),
						(fftwf_complex*) MULTIDIM_ARRAY(fts[t].fFourier));
#else
				fftw_execute_dft_r2c(fts[t].fPlanForward, MULTIDIM_ARRAY(aux0[t]()),
						(fftw_complex*) MULTIDIM_ARRAY(fts[t].fFourier));
#endif
				const unsigned long size = MULTIDIM_SIZE(aux0[t]());
				const MultidimArray<Complex>& F = fts[t].fFourier;
				const int h1 = YSIZE(F), w1 = XSIZE(F);
				const int w = boxSize/2 + 1, h = boxSize;

				out[p][f] = Image<Complex>(w, h);
				MultidimArray<Complex>& O = out[p][f].data;

				for (int y0 = 0; y0 < h; y0++)
				{
					const int y1 = y0 < h/2 ? y0 : y0 - h;
					if (y1 >= h1/2 || y1 < -h1/2) continue;
					const int y = y1 < 0 ? y1 + h1 : y1;

					for (int x = 0; x < w && x < w1; x++)
					{
						Complex v = DIRECT_A2D_ELEM(F, y, x);
						v /= size;
						DIRECT_A2D_ELEM(O, y0, x) = v;
					}
				}
			}

			out[p][f](0,0) = Complex(0.0,0.0);
		}
	}

	return out;
}


#endif
