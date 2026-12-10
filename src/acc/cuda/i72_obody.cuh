#ifndef I72_OBODY_CUH_
#define I72_OBODY_CUH_
// I72-G1: GPU producer of the multi-body other-body sum.
//
// For a target body, the stock code (acc_ml_optimiser_impl.h, getFourierTransformsAndCtfs) projects every other body
// on the host (Projector::project, double trilinear interpolation of PPref[pointer_body_overlap(ibody,obody)]),
// phase-shifts it (shiftImageInFourierTransform, double sincos per pixel) and sums the results in body order. Here
// one kernel does the same per pixel, in double, from the device copy of the same projector (its real and imaginary
// arrays, read with point filtering so every voxel value is exact; the host interpolates the double map, so the only input
// difference is the float rounding of the map, about 6e-8 relative). Coordinates, bounds, the r_max test, the
// conjugate rule, the interpolation order, the shift formula and the summation order follow the host code. The
// sum is downloaded into Fsum_obody (double); CTF, the masked FFT pair and the subtraction stay on the host.
//
// RELION_I72_GPU: 0 = host projection (stock), 1 = GPU (default), 2 = GPU plus the host sum for comparison
// (statistics on stderr; the GPU sum is used, so outputs equal mode 1).

#include <cuda_runtime.h>
#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <mutex>
#include <vector>

namespace i72g
{

inline int mode()
{
	static const int m = [] { const char *e = std::getenv("RELION_I72_GPU"); return (e != NULL && *e) ? std::atoi(e) : 1; }();
	return m;
}

const int MAXB = 15;   // other bodies per target handled on the GPU; more falls back to the host

struct Body
{
	double a00, a01, a10, a11, a20, a21;   // first two columns of Ainv = A.inv() * padding_factor (as in project())
	double xs, ys;                         // shift / (-oridim), as in shiftImageInFourierTransform
	double rmax2;                          // r_max_ref_2 of project() (an int there)
	cudaTextureObject_t re, im;            // point-filtered real / imaginary arrays of the device projector
	int xdim, ydim, zdim, yinit, zinit;
	int noshift;
};

struct Bodies
{
	Body b[MAXB];
	int n;
};

// One thread per output pixel of a (Y rows, X = Y/2+1 cols) half transform.
// The host code (Projector::project, shiftImageInFourierTransform; -O3 -march=x86-64-v3) has no fused multiply-adds,
// so every operation here is an explicitly rounded __d*_rn in the host's evaluation order: the coordinates, the
// r_max test, floor and the bounds checks then decide exactly as on the host (a contracted r^2 flipped pixels on the
// r_max circle in the first build).
#define I72_M(a, b) __dmul_rn((a), (b))
#define I72_A(a, b) __dadd_rn((a), (b))
#define I72_S(a, b) __dsub_rn((a), (b))
#define I72_LI(a, l, h) I72_A((l), I72_M(I72_S((h), (l)), (a)))   // LIN_INTERP(a, l, h) = l + (h - l) * a
// One thread per output pixel of a (Y rows, X = Y/2+1 cols) half transform.
static __global__ void obody_sum(double *__restrict__ out, int Y, int X, Bodies B)
{
	const int n = blockIdx.x * blockDim.x + threadIdx.x;
	if (n >= Y * X)
		return;
	const int i = n / X, j = n - (n / X) * X;
	const int r_max_out = X - 1;
	const int y = (i <= r_max_out) ? i : i - Y;
	const int x = j;
	const double xd = x, yd = y;
	// project(): x <= FLOOR(sqrt(r_max_out^2 - y^2)), i.e. x^2 + y^2 <= r_max_out^2 for integers
	const bool inside = (x * x + y * y <= r_max_out * r_max_out);
	double sr = 0., si = 0.;
	for (int k = 0; k < B.n; k++)
	{
		const Body &b = B.b[k];
		double vr = 0., vi = 0.;
		if (inside)
		{
			double xp = I72_A(I72_M(b.a00, xd), I72_M(b.a01, yd));
			double yp = I72_A(I72_M(b.a10, xd), I72_M(b.a11, yd));
			double zp = I72_A(I72_M(b.a20, xd), I72_M(b.a21, yd));
			const double r2 = I72_A(I72_A(I72_M(xp, xp), I72_M(yp, yp)), I72_M(zp, zp));
			if (!(r2 > b.rmax2))
			{
				const bool neg = (xp < 0);
				if (neg) { xp = -xp; yp = -yp; zp = -zp; }
				const int x0 = (int)floor(xp);
				const double fx = I72_S(xp, (double)x0);
				int y0 = (int)floor(yp);
				const double fy = I72_S(yp, (double)y0);
				y0 -= b.yinit;
				int z0 = (int)floor(zp);
				const double fz = I72_S(zp, (double)z0);
				z0 -= b.zinit;
				if (!(x0 < 0 || x0 + 1 >= b.xdim || y0 < 0 || y0 + 1 >= b.ydim || z0 < 0 || z0 + 1 >= b.zdim))
				{
					const float X0 = x0 + 0.5f, X1 = x0 + 1.5f, Y0 = y0 + 0.5f, Y1 = y0 + 1.5f, Z0 = z0 + 0.5f, Z1 = z0 + 1.5f;
#define I72_V(X, Y, Z) make_float2(tex3D<float>(b.re, X, Y, Z), tex3D<float>(b.im, X, Y, Z))
					const float2 d000 = I72_V(X0, Y0, Z0), d001 = I72_V(X1, Y0, Z0);
					const float2 d010 = I72_V(X0, Y1, Z0), d011 = I72_V(X1, Y1, Z0);
					const float2 d100 = I72_V(X0, Y0, Z1), d101 = I72_V(X1, Y0, Z1);
					const float2 d110 = I72_V(X0, Y1, Z1), d111 = I72_V(X1, Y1, Z1);
#undef I72_V
					const double x00r = I72_LI(fx, (double)d000.x, (double)d001.x), x00i = I72_LI(fx, (double)d000.y, (double)d001.y);
					const double x01r = I72_LI(fx, (double)d100.x, (double)d101.x), x01i = I72_LI(fx, (double)d100.y, (double)d101.y);
					const double x10r = I72_LI(fx, (double)d010.x, (double)d011.x), x10i = I72_LI(fx, (double)d010.y, (double)d011.y);
					const double x11r = I72_LI(fx, (double)d110.x, (double)d111.x), x11i = I72_LI(fx, (double)d110.y, (double)d111.y);
					const double xy0r = I72_LI(fy, x00r, x10r), xy0i = I72_LI(fy, x00i, x10i);
					const double xy1r = I72_LI(fy, x01r, x11r), xy1i = I72_LI(fy, x01i, x11i);
					vr = I72_LI(fz, xy0r, xy1r);
					vi = I72_LI(fz, xy0i, xy1i);
					if (neg)
						vi = -vi;
				}
			}
		}
		if (!b.noshift)
		{
			double sb, ca;
			// dotp = 2 * PI * (x * xshift + y * yshift)
			sincos(I72_M(2. * 3.14159265358979323846, I72_A(I72_M(xd, b.xs), I72_M(yd, b.ys))), &sb, &ca);
			const double ac = I72_M(ca, vr), bd = I72_M(sb, vi), abcd = I72_M(I72_A(ca, sb), I72_A(vr, vi));
			vr = I72_S(ac, bd);
			vi = I72_S(I72_S(abcd, ac), bd);
		}
		sr = I72_A(sr, vr);
		si = I72_A(si, vi);
	}
	out[2 * (size_t)n] = sr;
	out[2 * (size_t)n + 1] = si;
}
#undef I72_LI
#undef I72_S
#undef I72_A
#undef I72_M

// Engagement: GPU sums and host fallbacks, one stderr line per power-of-two count.
inline void count(bool gpu)
{
	static std::atomic<long> ng(0), nf(0);
	const long q = gpu ? ++ng : ++nf;
	if ((q & (q - 1)) == 0)
		std::fprintf(stderr, gpu ? " I72_GPU sums %ld\n" : " I72_GPU fallbacks %ld\n", q);
}

// Comparison statistics for mode 2 (one line per power-of-two call count).
struct Stats
{
	std::mutex m;
	long calls = 0, support = 0;
	double maxrel = 0., maxabs = 0.;
};
inline Stats &stats() { static Stats s; return s; }

// host = stock sum, dev = GPU sum, n complex values. Relative error is per call: max |dev - host| / max |host|.
inline void compare(const double *host, const double *dev, size_t n)
{
	double mh = 0., md = 0.;
	long sup = 0;
	for (size_t k = 0; k < 2 * n; k++)
	{
		mh = std::fmax(mh, std::fabs(host[k]));
		md = std::fmax(md, std::fabs(dev[k] - host[k]));
		if ((host[k] == 0.) != (dev[k] == 0.))
			sup++;
	}
	const double rel = (mh > 0.) ? md / mh : md;
	if (!(rel < 1e-4) && mode() == 2)
	{
		std::fprintf(stderr, " I72_GPU_CHECK FAIL rel=%.3e abs=%.3e support=%ld\n", rel, md, sup);
		std::abort();
	}
	Stats &s = stats();
	std::lock_guard<std::mutex> g(s.m);
	s.calls++;
	s.support += sup;
	s.maxrel = std::fmax(s.maxrel, rel);
	s.maxabs = std::fmax(s.maxabs, md);
	if ((s.calls & (s.calls - 1)) == 0)
		std::fprintf(stderr, " I72_GPU_CHECK calls=%ld maxrel=%.3e maxabs=%.3e support_mismatch=%ld\n", s.calls, s.maxrel,
		             s.maxabs, s.support);
}

// Mode 3 (diagnosis only): one body's projection without shift on the GPU against the host's FTo, worst pixel printed
// for the first 24 calls per process.
inline void debugOne(Body b, int Y, int X, const double *host, cudaStream_t s)
{
	static std::atomic<int> nd(0);
	if (nd++ >= 24)
		return;
	b.noshift = 1;
	Bodies B;
	B.n = 1;
	B.b[0] = b;
	double *d = NULL;
	std::vector<double> h((size_t)2 * Y * X);
	cudaMalloc(&d, h.size() * sizeof(double));
	obody_sum<<<(Y * X + 127) / 128, 128, 0, s>>>(d, Y, X, B);
	cudaMemcpyAsync(h.data(), d, h.size() * sizeof(double), cudaMemcpyDeviceToHost, s);
	cudaStreamSynchronize(s);
	cudaFree(d);
	double mh = 0., md = 0.;
	size_t at = 0;
	for (size_t k = 0; k < h.size(); k++)
	{
		mh = std::fmax(mh, std::fabs(host[k]));
		if (std::fabs(h[k] - host[k]) > md) { md = std::fabs(h[k] - host[k]); at = k; }
	}
	const size_t n = at / 2;
	const int i = (int)(n / X), j = (int)(n % X);
	std::fprintf(stderr, " I72_GPU_DEBUG Y=%d X=%d maxhost=%.4e maxdiff=%.4e at i=%d j=%d host=(%.6e,%.6e) dev=(%.6e,%.6e) dims=%d,%d,%d init=%d,%d rmax2=%.1f a=%.6f,%.6f,%.6f,%.6f,%.6f,%.6f\n",
	             Y, X, mh, md, i, j, host[2 * n], host[2 * n + 1], h[2 * n], h[2 * n + 1], b.xdim, b.ydim, b.zdim, b.yinit, b.zinit,
	             b.rmax2, b.a00, b.a01, b.a10, b.a11, b.a20, b.a21);
}

} // namespace i72g

#endif
