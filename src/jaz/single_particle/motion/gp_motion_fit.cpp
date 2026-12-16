/***************************************************************************
 *
 * Author: "Jasenko Zivanov"
 * MRC Laboratory of Molecular Biology
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * This complete copyright notice must be included in any revised version of the
 * source code. Additional authorship citations may be added, but existing
 * author citations must be preserved.
 ***************************************************************************/

#include "gp_motion_fit.h"

#include <src/jaz/single_particle/interpolation.h>
#include <src/jaz/math/Gaussian_process.h>

#include <omp.h>
#include <algorithm>
#include <cmath>
#include <limits>

namespace
{
	// POL-M11: a non-finite parameter vector (e.g. a line search started from a
	// NaN objective) must not reach the map interpolation: (int) NaN indexes
	// out of bounds. The objective is reported as NaN and the gradient as zero,
	// so L-BFGS stops and the caller's NaN handling takes over.
	bool allFinite(const std::vector<double>& x)
	{
		for (double v : x) if (!std::isfinite(v)) return false;
		return true;
	}
}

using namespace gravis;

GpMotionFit::GpMotionFit(
		const std::vector<std::vector<Image<double>>>& correlation,
		double cc_pad,
		double sig_vel_px, double sig_div_px, double sig_acc_px,
		int maxDims,
		const std::vector<d2Vector>& positions,
		const std::vector<d2Vector>& perFrameOffsets,
		int threads, bool expKer,
		const std::vector<std::vector<gravis::t2Vector<int>>>* cropOrigins)
	:
	  expKer(expKer),
	  pc(correlation.size()),
	  fc(correlation[0].size()),
	  threads(threads),
	  cc_pad(cc_pad),
	  sig_vel_px(sig_vel_px),
	  sig_div_px(sig_div_px),
	  sig_acc_px(sig_acc_px),
	  correlation(correlation),
	  positions(positions),
	  perFrameOffsets(perFrameOffsets),
	  cropOrigins(cropOrigins),
	  cropOutOfBounds(false),
	  evalCount(0)
{
	Matrix2D<double> A(pc,pc);

	const double sv2 = sig_vel_px * sig_vel_px;
	const double sd2 = sig_div_px * sig_div_px;
	const double sd1 = sig_div_px;

	for (int i = 0; i < pc; i++)
	for (int j = i; j < pc; j++)
	{
		const double dd = (positions[i] - positions[j]).norm2();
		const double k = sv2 * (expKer? exp(-sqrt(dd/sd2)) : exp(-0.5*dd/sd1));
		A(i,j) = k;
		A(j,i) = k;
	}

	GaussianProcess::Basis defBasis = GaussianProcess::getBasis(A, maxDims, 1e-10);

	dc = defBasis.eigenvalues.size();

	basis = Matrix2D<RFLOAT>(pc,dc);

	for (int d = 0; d < dc; d++)
	{
		for (int p = 0; p < pc; p++)
		{
			basis(p,d) = (RFLOAT) defBasis.eigenvectors[dc*p + d];
		}
	}

	eigenVals = std::vector<double>(dc);

	for (int d = 0; d < dc; d++)
	{
		eigenVals[d] = (RFLOAT) defBasis.eigenvalues[d];
	}
}


static double evalCubicCropped(
		const Image<double>& img, double x, double y, int ox, int oy,
		std::atomic<bool>& oob)
{
	const int xi = (int)std::floor(x);
	const int yi = (int)std::floor(y);
	const double xf = x - xi;
	const double yf = y - yi;

	const int w = img.data.xdim;
	const int h = img.data.ydim;

	int lxi    = xi - ox;
	int lyi    = yi - oy;
	int lxi_n1 = lxi - 1;
	int lyi_n1 = lyi - 1;
	int lxi_p1 = lxi + 1;
	int lyi_p1 = lyi + 1;
	int lxi_p2 = lxi + 2;
	int lyi_p2 = lyi + 2;

	if (lxi_n1 < 0 || lxi_p2 >= w || lyi_n1 < 0 || lyi_p2 >= h)
	{
		oob.store(true, std::memory_order_relaxed);
		lxi    = XMIPP_MAX(0, XMIPP_MIN(w - 1, lxi));
		lyi    = XMIPP_MAX(0, XMIPP_MIN(h - 1, lyi));
		lxi_n1 = XMIPP_MAX(0, XMIPP_MIN(w - 1, lxi_n1));
		lyi_n1 = XMIPP_MAX(0, XMIPP_MIN(h - 1, lyi_n1));
		lxi_p1 = XMIPP_MAX(0, XMIPP_MIN(w - 1, lxi_p1));
		lyi_p1 = XMIPP_MAX(0, XMIPP_MIN(h - 1, lyi_p1));
		lxi_p2 = XMIPP_MAX(0, XMIPP_MIN(w - 1, lxi_p2));
		lyi_p2 = XMIPP_MAX(0, XMIPP_MIN(h - 1, lyi_p2));
	}

	const double f00 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_n1, lxi_n1);
	const double f01 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_n1, lxi);
	const double f02 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_n1, lxi_p1);
	const double f03 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_n1, lxi_p2);

	const double f10 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi,    lxi_n1);
	const double f11 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi,    lxi);
	const double f12 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi,    lxi_p1);
	const double f13 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi,    lxi_p2);

	const double f20 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p1, lxi_n1);
	const double f21 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p1, lxi);
	const double f22 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p1, lxi_p1);
	const double f23 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p1, lxi_p2);

	const double f30 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p2, lxi_n1);
	const double f31 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p2, lxi);
	const double f32 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p2, lxi_p1);
	const double f33 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p2, lxi_p2);

	const gravis::d4Matrix A( -1.0/2.0,  3.0/2.0, -3.0/2.0,  1.0/2.0,
	                           1.0,     -5.0/2.0,  2.0,     -1.0/2.0,
	                          -1.0/2.0,  0.0,      1.0/2.0,  0.0,
	                           0.0,      1.0,      0.0,      0.0);

	const gravis::d4Matrix V( f00, f10, f20, f30,
	                          f01, f11, f21, f31,
	                          f02, f12, f22, f32,
	                          f03, f13, f23, f33);

	gravis::d4Matrix At = A;
	At.transpose();
	gravis::d4Matrix AVA = A * V * At;

	const gravis::d4Vector xx(xf*xf*xf, xf*xf, xf, 1.0);
	const gravis::d4Vector yy(yf*yf*yf, yf*yf, yf, 1.0);

	return xx.dot(AVA * yy);
}

static d2Vector evalCubicGradCropped(
		const Image<double>& img, double x, double y, int ox, int oy,
		std::atomic<bool>& oob)
{
	const int xi = (int)std::floor(x);
	const int yi = (int)std::floor(y);
	const double xf = x - xi;
	const double yf = y - yi;

	const int w = img.data.xdim;
	const int h = img.data.ydim;

	int lxi    = xi - ox;
	int lyi    = yi - oy;
	int lxi_n1 = lxi - 1;
	int lyi_n1 = lyi - 1;
	int lxi_p1 = lxi + 1;
	int lyi_p1 = lyi + 1;
	int lxi_p2 = lxi + 2;
	int lyi_p2 = lyi + 2;

	if (lxi_n1 < 0 || lxi_p2 >= w || lyi_n1 < 0 || lyi_p2 >= h)
	{
		oob.store(true, std::memory_order_relaxed);
		lxi    = XMIPP_MAX(0, XMIPP_MIN(w - 1, lxi));
		lyi    = XMIPP_MAX(0, XMIPP_MIN(h - 1, lyi));
		lxi_n1 = XMIPP_MAX(0, XMIPP_MIN(w - 1, lxi_n1));
		lyi_n1 = XMIPP_MAX(0, XMIPP_MIN(h - 1, lyi_n1));
		lxi_p1 = XMIPP_MAX(0, XMIPP_MIN(w - 1, lxi_p1));
		lyi_p1 = XMIPP_MAX(0, XMIPP_MIN(h - 1, lyi_p1));
		lxi_p2 = XMIPP_MAX(0, XMIPP_MIN(w - 1, lxi_p2));
		lyi_p2 = XMIPP_MAX(0, XMIPP_MIN(h - 1, lyi_p2));
	}

	const double f00 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_n1, lxi_n1);
	const double f01 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_n1, lxi);
	const double f02 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_n1, lxi_p1);
	const double f03 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_n1, lxi_p2);

	const double f10 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi,    lxi_n1);
	const double f11 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi,    lxi);
	const double f12 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi,    lxi_p1);
	const double f13 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi,    lxi_p2);

	const double f20 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p1, lxi_n1);
	const double f21 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p1, lxi);
	const double f22 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p1, lxi_p1);
	const double f23 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p1, lxi_p2);

	const double f30 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p2, lxi_n1);
	const double f31 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p2, lxi);
	const double f32 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p2, lxi_p1);
	const double f33 = DIRECT_NZYX_ELEM(img.data, 0, 0, lyi_p2, lxi_p2);

	const gravis::d4Matrix A( -1.0/2.0,  3.0/2.0, -3.0/2.0,  1.0/2.0,
	                           1.0,     -5.0/2.0,  2.0,     -1.0/2.0,
	                          -1.0/2.0,  0.0,      1.0/2.0,  0.0,
	                           0.0,      1.0,      0.0,      0.0);

	const gravis::d4Matrix V( f00, f10, f20, f30,
	                          f01, f11, f21, f31,
	                          f02, f12, f22, f32,
	                          f03, f13, f23, f33);

	gravis::d4Matrix At = A;
	At.transpose();
	gravis::d4Matrix AVA = A * V * At;

	const gravis::d4Vector xx(xf*xf*xf, xf*xf, xf, 1.0);
	const gravis::d4Vector yy(yf*yf*yf, yf*yf, yf, 1.0);
	const gravis::d4Vector xxd(3.0*xf*xf, 2.0*xf, 1.0, 0.0);
	const gravis::d4Vector yyd(3.0*yf*yf, 2.0*yf, 1.0, 0.0);

	return d2Vector(xxd.dot(AVA * yy), xx.dot(AVA * yyd));
}

double GpMotionFit::evalCorrelation(int p, int f, double x, double y) const
{
	if (cropOrigins == NULL)
	{
		return Interpolation::cubicXY(correlation[p][f], x, y, 0, 0, true);
	}
	return evalCubicCropped(correlation[p][f], x, y,
	                        (*cropOrigins)[p][f].x, (*cropOrigins)[p][f].y,
	                        cropOutOfBounds);
}

d2Vector GpMotionFit::evalCorrelationGrad(int p, int f, double x, double y) const
{
	if (cropOrigins == NULL)
	{
		return Interpolation::cubicXYgrad(correlation[p][f], x, y, 0, 0, true);
	}
	return evalCubicGradCropped(correlation[p][f], x, y,
	                            (*cropOrigins)[p][f].x, (*cropOrigins)[p][f].y,
	                            cropOutOfBounds);
}

double GpMotionFit::f(const std::vector<double> &x) const
{
	if (!allFinite(x)) return std::numeric_limits<double>::quiet_NaN();

	std::vector<std::vector<d2Vector>> pos(pc, std::vector<d2Vector>(fc));

	paramsToPos(x, pos);

	const int pad = 512;
	std::vector<double> e_t(pad*threads, 0.0);

#pragma omp parallel for num_threads(threads)
	for (int p = 0; p < pc; p++)
	{
		int t = omp_get_thread_num();

		for (int f = 0; f < fc; f++)
		{
			e_t[pad*t] -= evalCorrelation(
						p, f,
						cc_pad * (pos[p][f].x + perFrameOffsets[f].x),
						cc_pad * (pos[p][f].y + perFrameOffsets[f].y));
		}
	}

#pragma omp parallel for num_threads(threads)
	for (int f = 0; f < fc-1; f++)
	{
		int t = omp_get_thread_num();

		for (int d = 0; d < dc; d++)
		{
			const double cx = x[2*(pc + dc*f + d)    ];
			const double cy = x[2*(pc + dc*f + d) + 1];

			e_t[pad*t] += cx*cx + cy*cy;
		}
	}

	if (sig_acc_px > 0.0)
	{
#pragma omp parallel for num_threads(threads)
		for (int f = 0; f < fc-2; f++)
		{
			int t = omp_get_thread_num();

			for (int d = 0; d < dc; d++)
			{
				const double cx0 = x[2*(pc + dc*f + d)    ];
				const double cy0 = x[2*(pc + dc*f + d) + 1];
				const double cx1 = x[2*(pc + dc*(f+1) + d)    ];
				const double cy1 = x[2*(pc + dc*(f+1) + d) + 1];

				const double dcx = cx1 - cx0;
				const double dcy = cy1 - cy0;

				e_t[pad*t] += eigenVals[d]*(dcx*dcx + dcy*dcy) / (sig_acc_px*sig_acc_px);
			}
		}
	}

	double e_tot = 0.0;

	for (int t = 0; t < threads; t++)
	{
		e_tot += e_t[pad*t];
	}

	return e_tot;
}

double GpMotionFit::f(const std::vector<double> &x, void* tempStorage) const
{
	if (tempStorage == 0) return f(x);
	if (!allFinite(x)) return std::numeric_limits<double>::quiet_NaN();

	TempStorage* ts = (TempStorage*) tempStorage;

	// POL-M11: every value is accumulated in the order of the single-thread
	// (threads == 1) evaluation, so the result is bitwise independent of the
	// thread count. Correlations are evaluated in parallel and summed in order.

	#pragma omp parallel for num_threads(threads) schedule(static)
	for (int p = 0; p < pc; p++)
	{
		posOfParticle(x, p, ts->pos[p]);

		for (int f = 0; f < fc; f++)
		{
			ts->ccv[p][f] = evalCorrelation(
				p, f,
				cc_pad * (ts->pos[p][f].x + perFrameOffsets[f].x),
				cc_pad * (ts->pos[p][f].y + perFrameOffsets[f].y));
		}
	}

	double e = 0.0;

	for (int p = 0; p < pc; p++)
	for (int f = 0; f < fc; f++)
	{
		e -= ts->ccv[p][f];
	}

	for (int f = 0; f < fc-1; f++)
	for (int d = 0; d < dc; d++)
	{
		const double cx = x[2*(pc + dc*f + d)    ];
		const double cy = x[2*(pc + dc*f + d) + 1];

		e += cx*cx + cy*cy;
	}

	if (sig_acc_px > 0.0)
	{
		for (int f = 0; f < fc-2; f++)
		for (int d = 0; d < dc; d++)
		{
			const double cx0 = x[2*(pc + dc*f + d)    ];
			const double cy0 = x[2*(pc + dc*f + d) + 1];
			const double cx1 = x[2*(pc + dc*(f+1) + d)    ];
			const double cy1 = x[2*(pc + dc*(f+1) + d) + 1];

			const double dcx = cx1 - cx0;
			const double dcy = cy1 - cy0;

			e += eigenVals[d]*(dcx*dcx + dcy*dcy) / (sig_acc_px*sig_acc_px);
		}
	}

	double e_tot = 0.0;
	e_tot += e;

	return e_tot;
}

void GpMotionFit::grad(const std::vector<double> &x,
					   std::vector<double> &gradDest) const
{
	if (!allFinite(x))
	{
		std::fill(gradDest.begin(), gradDest.end(), 0.0);
		return;
	}

	std::vector<std::vector<d2Vector>> pos(pc, std::vector<d2Vector>(fc));
	paramsToPos(x, pos);

	int pad = 512;
	std::vector<std::vector<d2Vector>> ccg_pf(pc, std::vector<d2Vector>(fc + pad));

#pragma omp parallel for num_threads(threads)
	for (int p = 0; p < pc; p++)
	{
		for (int f = 0; f < fc; f++)
		{
			d2Vector vr = evalCorrelationGrad(
						p, f,
						cc_pad * (pos[p][f].x + perFrameOffsets[f].x),
						cc_pad * (pos[p][f].y + perFrameOffsets[f].y));

			ccg_pf[p][f] = d2Vector(vr.x, vr.y);
		}
	}

	std::vector<std::vector<double>> gradDestT(threads, std::vector<double>(gradDest.size()+pad, 0.0));

#pragma omp parallel for num_threads(threads)
	for (int p = 0; p < pc; p++)
		for (int f = 0; f < fc; f++)
		{
			int t = omp_get_thread_num();

			gradDestT[t][2*p  ] -= ccg_pf[p][f].x;
			gradDestT[t][2*p+1] -= ccg_pf[p][f].y;
		}

#pragma omp parallel for num_threads(threads)
	for (int d = 0; d < dc; d++)
		for (int p = 0; p < pc; p++)
		{
			int t = omp_get_thread_num();

			d2Vector g(0.0, 0.0);

			const double bpd = basis(p,d);

			for (int f = fc-2; f >= 0; f--)
			{
				g.x += bpd * ccg_pf[p][f+1].x;
				g.y += bpd * ccg_pf[p][f+1].y;

				gradDestT[t][2*(pc + dc*f + d)  ] -= g.x;
				gradDestT[t][2*(pc + dc*f + d)+1] -= g.y;
			}
		}

#pragma omp parallel for num_threads(threads)
	for (int f = 0; f < fc-1; f++)
		for (int d = 0; d < dc; d++)
		{
			int t = omp_get_thread_num();

			gradDestT[t][2*(pc + dc*f + d)  ] += 2.0 * x[2*(pc + dc*f + d)  ];
			gradDestT[t][2*(pc + dc*f + d)+1] += 2.0 * x[2*(pc + dc*f + d)+1];
		}

	if (sig_acc_px > 0.0)
	{
		const double sa2 = sig_acc_px*sig_acc_px;

#pragma omp parallel for num_threads(threads)
		for (int f = 0; f < fc-2; f++)
			for (int d = 0; d < dc; d++)
			{
				int t = omp_get_thread_num();

				const double cx0 = x[2*(pc + dc*f + d)    ];
				const double cy0 = x[2*(pc + dc*f + d) + 1];
				const double cx1 = x[2*(pc + dc*(f+1) + d)    ];
				const double cy1 = x[2*(pc + dc*(f+1) + d) + 1];

				const double dcx = cx1 - cx0;
				const double dcy = cy1 - cy0;

				//e_tot += eigenVals[d]*(dcx*dcx + dcy*dcy) / (sig_acc_px*sig_acc_px);

				gradDestT[t][2*(pc + dc*f + d)  ] -= 2.0 * eigenVals[d] * dcx / sa2;
				gradDestT[t][2*(pc + dc*f + d)+1] -= 2.0 * eigenVals[d] * dcy / sa2;
				gradDestT[t][2*(pc + dc*(f+1) + d)  ] += 2.0 * eigenVals[d] * dcx / sa2;
				gradDestT[t][2*(pc + dc*(f+1) + d)+1] += 2.0 * eigenVals[d] * dcy / sa2;
			}
	}

	for (int i = 0; i < gradDest.size(); i++)
	{
		gradDest[i] = 0.0;
	}

	for (int t = 0; t < threads; t++)
		for (int i = 0; i < gradDest.size(); i++)
		{
			gradDest[i] += gradDestT[t][i];
		}
}

void GpMotionFit::grad(const std::vector<double> &x,
					   std::vector<double> &gradDest,
					   void* tempStorage) const
{
	if (tempStorage == 0) return grad(x, gradDest);
	if (!allFinite(x))
	{
		std::fill(gradDest.begin(), gradDest.end(), 0.0);
		return;
	}

	TempStorage* ts = (TempStorage*) tempStorage;
	evalCount.fetch_add(1, std::memory_order_relaxed);

	// POL-M11: single-thread accumulation order for every gradient entry
	// (bitwise independent of the thread count). Particle entries depend on
	// one particle each, coefficient entries (f, d) on one d each.
	std::vector<double>& gT = ts->gradDestT[0];

	#pragma omp parallel num_threads(threads)
	{
		#pragma omp for schedule(static)
		for (int p = 0; p < pc; p++)
		{
			posOfParticle(x, p, ts->pos[p]);

			for (int f = 0; f < fc; f++)
			{
				d2Vector vr = evalCorrelationGrad(
							p, f,
							cc_pad * (ts->pos[p][f].x + perFrameOffsets[f].x),
							cc_pad * (ts->pos[p][f].y + perFrameOffsets[f].y));

				ts->ccg_pf[p][f] = d2Vector(vr.x, vr.y);
			}
		}

		#pragma omp for schedule(static) nowait
		for (int p = 0; p < pc; p++)
		{
			gT[2*p  ] = 0.0;
			gT[2*p+1] = 0.0;

			for (int f = 0; f < fc; f++)
			{
				gT[2*p  ] -= ts->ccg_pf[p][f].x;
				gT[2*p+1] -= ts->ccg_pf[p][f].y;
			}
		}

		#pragma omp for schedule(static)
		for (int d = 0; d < dc; d++)
		{
			for (int f = 0; f < fc-1; f++)
			{
				gT[2*(pc + dc*f + d)  ] = 0.0;
				gT[2*(pc + dc*f + d)+1] = 0.0;
			}

			for (int p = 0; p < pc; p++)
			{
				d2Vector g(0.0, 0.0);

				const double bpd = basis(p,d);

				for (int f = fc-2; f >= 0; f--)
				{
					g.x += bpd * ts->ccg_pf[p][f+1].x;
					g.y += bpd * ts->ccg_pf[p][f+1].y;

					gT[2*(pc + dc*f + d)  ] -= g.x;
					gT[2*(pc + dc*f + d)+1] -= g.y;
				}
			}

			for (int f = 0; f < fc-1; f++)
			{
				gT[2*(pc + dc*f + d)  ] += 2.0 * x[2*(pc + dc*f + d)  ];
				gT[2*(pc + dc*f + d)+1] += 2.0 * x[2*(pc + dc*f + d)+1];
			}

			if (sig_acc_px > 0.0)
			{
				const double sa2 = sig_acc_px*sig_acc_px;

				for (int f = 0; f < fc-2; f++)
				{
					const double cx0 = x[2*(pc + dc*f + d)    ];
					const double cy0 = x[2*(pc + dc*f + d) + 1];
					const double cx1 = x[2*(pc + dc*(f+1) + d)    ];
					const double cy1 = x[2*(pc + dc*(f+1) + d) + 1];

					const double dcx = cx1 - cx0;
					const double dcy = cy1 - cy0;

					gT[2*(pc + dc*f + d)  ] -= 2.0 * eigenVals[d] * dcx / sa2;
					gT[2*(pc + dc*f + d)+1] -= 2.0 * eigenVals[d] * dcy / sa2;
					gT[2*(pc + dc*(f+1) + d)  ] += 2.0 * eigenVals[d] * dcx / sa2;
					gT[2*(pc + dc*(f+1) + d)+1] += 2.0 * eigenVals[d] * dcy / sa2;
				}
			}
		}
	}

	for (int i = 0; i < gradDest.size(); i++)
	{
		gradDest[i] = 0.0;
		gradDest[i] += gT[i];
	}
}

void *GpMotionFit::allocateTempStorage() const
{
	TempStorage* ts = new TempStorage;

	const int pad = 512;
	const int parCt = 2*(pc + dc*(fc-1));

	ts->pad = pad;
	ts->pos = std::vector<std::vector<d2Vector>>(pc, std::vector<d2Vector>(fc + pad));
	ts->ccg_pf = std::vector<std::vector<d2Vector>>(pc, std::vector<d2Vector>(fc + pad));
	ts->gradDestT = std::vector<std::vector<double>>(1, std::vector<double>(parCt + pad, 0.0));
	ts->e_t = std::vector<double>(pad*threads, 0.0);
	ts->ccv = std::vector<std::vector<double>>(pc, std::vector<double>(fc + pad, 0.0));

	return ts;
}

void GpMotionFit::deallocateTempStorage(void* ts) const
{
	if (ts) delete (TempStorage*) ts;
}

void GpMotionFit::posOfParticle(
		const std::vector<double>& x, int p,
		std::vector<d2Vector>& pos) const
{
	d2Vector pp(x[2*p], x[2*p+1]);

	for (int f = 0; f < fc; f++)
	{
		pos[f] = pp;

		if (f < fc-1)
		{
			d2Vector vel(0.0, 0.0);

			for (int d = 0; d < dc; d++)
			{
				const double cx = x[2*(pc + dc*f + d)    ];
				const double cy = x[2*(pc + dc*f + d) + 1];

				vel.x += cx * basis(p,d);
				vel.y += cy * basis(p,d);
			}

			pp += vel;
		}
	}
}

void GpMotionFit::paramsToPos(
		const std::vector<double>& x,
		std::vector<std::vector<d2Vector>>& pos) const
{
#pragma omp parallel for num_threads(threads)
	for (int p = 0; p < pc; p++)
	{
		d2Vector pp(x[2*p], x[2*p+1]);

		for (int f = 0; f < fc; f++)
		{
			pos[p][f] = pp;

			if (f < fc-1)
			{
				d2Vector vel(0.0, 0.0);

				for (int d = 0; d < dc; d++)
				{
					const double cx = x[2*(pc + dc*f + d)    ];
					const double cy = x[2*(pc + dc*f + d) + 1];

					vel.x += cx * basis(p,d);
					vel.y += cy * basis(p,d);
				}

				pp += vel;
			}
		}
	}
}

void GpMotionFit::posToParams(
		const std::vector<std::vector<d2Vector>>& pos,
		std::vector<double>& x) const
{
	x.resize(2*(pc + dc*(fc-1)));

	for (int p = 0; p < pc; p++)
	{
		x[2*p]   = pos[p][0].x;
		x[2*p+1] = pos[p][0].y;
	}

	for (int f = 0; f < fc-1; f++)
		for (int d = 0; d < dc; d++)
		{
			d2Vector c(0.0, 0.0);

			for (int p = 0; p < pc; p++)
			{
				d2Vector v = pos[p][f+1] - pos[p][f];

				c.x += v.x * basis(p,d);
				c.y += v.y * basis(p,d);
			}

			x[2*(pc + dc*f + d)  ] = c.x/eigenVals[d];
			x[2*(pc + dc*f + d)+1] = c.y/eigenVals[d];
		}
}
