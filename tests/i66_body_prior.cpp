// I66 same-call test. With RELION_I66_BODYPRIOR=2 every body-prior call (sigma_tilt_from_ninety > 0) runs the stock
// loop and the fast path and aborts (REPORT_ERROR) on any difference in direction/psi indices or priors (bitwise).
// This driver feeds synthetic body queries that cover the cases the live fixture rarely reaches: cap boundaries,
// empty supports (stock nearest-direction fallback), a body cap that excludes every residual survivor, zero and
// asymmetric residual widths, residual caps of 180 degrees or more (no block culling), and symmetry mates.
// usage: i66_body_prior [calls per (symmetry, order) cell, default 400]
#include "src/healpix_sampling.h"
#include <cmath>
#include <cstdlib>
#include <iostream>
#include <random>
#include <vector>

int main(int argc, char **argv)
{
	setenv("RELION_I66_BODYPRIOR", "2", 1);   // read once, at the first call
	const long per_cell = (argc > 1) ? atol(argv[1]) : 400;
	std::mt19937_64 rng(6602);
	std::uniform_real_distribution<double> U(0., 1.);
	long calls = 0, empty_dir = 0, fast_shape = 0;
	for (const char *sym : {"C1", "C2", "D2"})
		for (int order : {3, 4, 5, 7})
		{
			HealpixSampling s;
			s.clear();
			s.fn_sym = sym;
			s.fn_sym_relax = "";   // clear() sets "C1", which turns on symmetry relaxation (stock-only path)
			s.healpix_order = order;
			s.psi_step = -1.;
			s.offset_range = 2.;
			s.offset_step = 1.;
			s.limit_tilt = -91.;
			s.initialise(3);
			const double step = 360. / (6 * std::round(std::pow(2., order)));
			const long ndir = s.NrDirections();
			for (long q = 0; q < per_cell; q++)
			{
				const int kind = q % 8;
				// body-frame residual prior: mostly near (rot, tilt) = (0, 90) like live body passes
				double rot = (U(rng) - 0.5) * 40., tilt = 90. + (U(rng) - 0.5) * 40., psi = (U(rng) - 0.5) * 40.;
				double sr = step * (0.5 + 3. * U(rng)), st = sr, sp = sr, s90 = 10., spsi0 = 10.;
				switch (kind)
				{
				case 0: break;                                                          // live-like local search
				case 1: st = sr * (0.2 + U(rng)); break;                               // asymmetric rot/tilt widths
				case 2: sr = st = sp = step * 1e-3; break;                              // empty residual support
				case 3: rot = 60. + 40. * U(rng); break;                                // body cap excludes all survivors
				case 4: { const long i = (long)(U(rng) * ndir) % ndir;                  // prior on a grid direction,
				          rot = s.rot_angles[i]; tilt = s.tilt_angles[i];               // residual cap at a cap boundary
				          s90 = std::max(0.05, std::acos(std::max(-1., std::min(1., std::sin(tilt * PI / 180.) * std::cos(rot * PI / 180.)))) * 180. / PI / 3.);
				          break; }
				case 5: sr = st = 60. + 70. * U(rng); s90 = 5. + 40. * U(rng); break;   // cutoff >= 180 for most: no culling
				case 6: rot = U(rng) * 360. - 180.; tilt = U(rng) * 180.; psi = U(rng) * 360. - 180.;
				        s90 = 90.; spsi0 = 0.3; break;                                  // anywhere on the sphere, narrow psi
				case 7: if (U(rng) < 0.5) sr = 0.; else st = 0.; break;                 // one residual width zero: stock
				}
				std::vector<int> pd, pp;
				std::vector<RFLOAT> dp, ppr;
				s.selectOrientationsWithNonZeroPriorProbability(rot, tilt, psi, sr, st, sp, pd, dp, pp, ppr, false, 3., s90, spsi0);
				calls++;
				if (pd.size() == 1 && dp.size() == 1 && dp[0] == 1.) empty_dir++;
				if (kind != 7) fast_shape++;
			}
			std::cout << "I66_UNIT sym=" << sym << " order=" << order << " ndir=" << ndir << " calls=" << calls << std::endl;
		}
	std::cout << "I66_UNIT_PASS calls=" << calls << " single_direction_results=" << empty_dir << " fast_eligible_shapes=" << fast_shape << std::endl;
	return 0;
}
