// I72 probe (not committed): cost of the multi-body masked-subtraction FFT pair at 288 px, as written in
// getFourierTransformsAndCtfs (fresh Image + Faux per call: new FFTW plans each call) vs persistent arrays (plans kept).
#include "src/fftw.h"
#include "src/image.h"
#include "src/multidim_array.h"
#include "src/mask.h"
#include <chrono>
#include <iostream>

int main()
{
	const int full = 288, cur = 136, N = 400;
	MultidimArray<Complex> Fsum(cur, cur / 2 + 1);
	FOR_ALL_DIRECT_ELEMENTS_IN_MULTIDIMARRAY(Fsum) DIRECT_MULTIDIM_ELEM(Fsum, n) = Complex(rnd_unif(-1, 1), rnd_unif(-1, 1));
	FourierTransformer transformer;
	auto run = [&](bool persistent)
	{
		static Image<RFLOAT> img_p;
		static MultidimArray<Complex> Faux_p, F_p;
		auto t0 = std::chrono::steady_clock::now();
		double sink = 0.;
		for (int it = 0; it < N; it++)
		{
			Image<RFLOAT> img_l;
			MultidimArray<Complex> Faux_l, F_l;
			Image<RFLOAT> &img = persistent ? img_p : img_l;
			MultidimArray<Complex> &Faux = persistent ? Faux_p : Faux_l;
			MultidimArray<Complex> &F = persistent ? F_p : F_l;
			if (XSIZE(img()) != full)
			{
				img().resize(full, full);
				img().initZeros();
			}
			F = Fsum;
			CenterFFTbySign(F);
			windowFourierTransform(F, Faux, full);
			transformer.inverseFourierTransform(Faux, img());
			softMaskOutsideMap(img(), full / 2 - 5., 5.);
			transformer.FourierTransform(img(), Faux);
			windowFourierTransform(Faux, F, cur);
			CenterFFTbySign(F);
			sink += F.data[7].real;
		}
		auto t1 = std::chrono::steady_clock::now();
		std::cout << (persistent ? "persistent" : "fresh     ") << " ms_per_call=" << std::chrono::duration<double, std::milli>(t1 - t0).count() / N << " sink=" << sink << std::endl;
	};
	run(false); run(true); run(false); run(true);
	return 0;
}
