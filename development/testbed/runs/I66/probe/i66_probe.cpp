// I66 debug probe (not committed): one body call per order in the mode given by RELION_I66_BODYPRIOR, timed.
#include "src/healpix_sampling.h"
#include <chrono>
#include <cmath>
#include <iostream>
#include <vector>

int main()
{
	for (int order : {4, 7})
	{
		HealpixSampling s;
		s.clear();
		s.fn_sym = "C1";
		s.fn_sym_relax = "";
		s.healpix_order = order;
		s.psi_step = -1.;
		s.offset_range = 2.;
		s.offset_step = 1.;
		s.limit_tilt = -91.;
		s.initialise(3);
		const double step = 360. / (6 * std::round(std::pow(2., order)));
		std::cout << "order=" << order << " is_3D=" << s.is_3D << " isRelax=" << s.isRelax << " ndir=" << s.rot_angles.size() << " step=" << step << std::endl;
		std::vector<int> pd, pp; std::vector<RFLOAT> dp, ppr;
		s.selectOrientationsWithNonZeroPriorProbability(3., 88., 2., 2 * step, 2 * step, 2 * step, pd, dp, pp, ppr, false, 3., 10., 10.);   // warm-up (direction cache)
		auto t0 = std::chrono::steady_clock::now();
		for (int i = 0; i < 20; i++)
			s.selectOrientationsWithNonZeroPriorProbability(3., 88., 2., 2 * step, 2 * step, 2 * step, pd, dp, pp, ppr, false, 3., 10., 10.);
		auto t1 = std::chrono::steady_clock::now();
		std::cout << "  ndir_sel=" << pd.size() << " npsi=" << pp.size() << " ms_per_call=" << std::chrono::duration<double, std::milli>(t1 - t0).count() / 20 << std::endl;
	}
	return 0;
}
