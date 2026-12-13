// I72 probe 2 (not committed): split the masked-subtraction pair at 288 px into its steps, persistent arrays.
#include "src/fftw.h"
#include "src/image.h"
#include "src/multidim_array.h"
#include "src/mask.h"
#include <chrono>
#include <iostream>

int main()
{
	const int full = 288, cur = 136, N = 400;
	MultidimArray<Complex> Fsum(cur, cur / 2 + 1), F, Faux;
	FOR_ALL_DIRECT_ELEMENTS_IN_MULTIDIMARRAY(Fsum) DIRECT_MULTIDIM_ELEM(Fsum, n) = Complex(rnd_unif(-1, 1), rnd_unif(-1, 1));
	FourierTransformer transformer;
	MultidimArray<RFLOAT> img(full, full);
	double t[6] = {0, 0, 0, 0, 0, 0};
	auto now = [] { return std::chrono::steady_clock::now(); };
	auto ms = [](auto a, auto b) { return std::chrono::duration<double, std::milli>(b - a).count(); };
	for (int it = 0; it < N; it++)
	{
		auto t0 = now();
		F = Fsum;
		CenterFFTbySign(F);
		windowFourierTransform(F, Faux, full);
		auto t1 = now();
		transformer.inverseFourierTransform(Faux, img);
		auto t2 = now();
		softMaskOutsideMap(img, full / 2 - 5., 5.);
		auto t3 = now();
		transformer.FourierTransform(img, Faux);
		auto t4 = now();
		windowFourierTransform(Faux, F, cur);
		CenterFFTbySign(F);
		auto t5 = now();
		t[0] += ms(t0, t1); t[1] += ms(t1, t2); t[2] += ms(t2, t3); t[3] += ms(t3, t4); t[4] += ms(t4, t5);
	}
	const char *name[] = {"copy+center+window", "iFFT", "softmask", "FFT", "window+center"};
	for (int k = 0; k < 5; k++)
		std::cout << name[k] << " ms_per_call=" << t[k] / N << std::endl;
	return 0;
}
