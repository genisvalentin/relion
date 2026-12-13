// Host-only orientation oracle using the pinned RELION sampler, not CUDA captures.
#include "src/healpix_sampling.h"
#include <cmath>
#include <iomanip>
#include <iostream>

int main(int argc, char **argv)
{
    if (argc != 4 && argc != 5 && argc != 8) {
        std::cerr << "usage: sample-orientations SAMPLING.star OVERSAMPLING MAGNIFICATION_SCALE [FRESH_ITER1_SEED [PARTICLES.star PARTICLE_INDEX SIGMA]]\n";
        return 2;
    }
    const int order = std::stoi(argv[2]);
    const double scale = std::stod(argv[3]);
    if ((order != 0 && order != 1) || !std::isfinite(scale) || scale <= 0) return 2;

    HealpixSampling sampling;
    const FileName filename(argv[1]);
    sampling.read(filename);
    if (!sampling.is_3D || sampling.is_3d_trans || sampling.fn_sym != "C1") return 2;
    MetaDataTable config;
    config.read(filename, "sampling_general");
    double perturbation, psi_step;
    if (!config.getValue(EMDL_SAMPLING_PERTURB, perturbation) ||
        !config.getValue(EMDL_SAMPLING_PSI_STEP, psi_step)) return 2;
    // read() deliberately clears the 3D psi step, and initialise() advances the RNG.
    sampling.psi_step = psi_step;
    sampling.initialise();
    sampling.random_perturbation = perturbation;
    if (argc >= 5) {
        // Fresh serial search, glibc default RNG before sampling.initialise(),
        // then the explicitly seeded first MlOptimiser::expectationSetup().
        const int seed = std::stoi(argv[4]);
        if (seed < 0 || seed == std::numeric_limits<int>::max()) return 2;
        sampling.random_perturbation = 0;
        init_random_generator(1);
        sampling.resetRandomlyPerturbedSampling();
        init_random_generator(seed + 1);
        sampling.resetRandomlyPerturbedSampling();
        if (std::abs(sampling.random_perturbation - perturbation) > 5.1e-6) return 2;
    }

    std::vector<int> dir_idx, psi_idx;
    std::vector<RFLOAT> dir_prior, psi_prior, rot, tilt, psi;
    if (argc == 8) {
        MetaDataTable particles;
        particles.read(FileName(argv[5]), "particles");
        // Match the SPA ID assignment in Experiment::read before any tasks
        // are shuffled. Local K=1 classification centres at previous pose.
        if (particles.containsLabel(EMDL_MICROGRAPH_NAME))
            particles.newSort(EMDL_MICROGRAPH_NAME);
        const long id = std::stol(argv[6]);
        const double sigma = std::stod(argv[7]);
        RFLOAT r, t, p;
        if (id < 0 || id >= particles.numberOfObjects() || !std::isfinite(sigma) || sigma <= 0 ||
            !particles.getValue(EMDL_ORIENT_ROT, r, id) || !particles.getValue(EMDL_ORIENT_TILT, t, id) ||
            !particles.getValue(EMDL_ORIENT_PSI, p, id)) return 2;
        sampling.selectOrientationsWithNonZeroPriorProbability(r, t, p, sigma, sigma, sigma,
                                                               dir_idx, dir_prior, psi_idx, psi_prior, false);
        if (dir_idx.empty() || psi_idx.empty()) return 2;
    }
    const long nd = sampling.NrDirections(0, &dir_idx), np = sampling.NrPsiSamplings(0, &psi_idx);
    std::cout << std::setprecision(17) << nd << ' ' << np << ' ' << sampling.random_perturbation << '\n';
    long idir, ipsi;
    while (std::cin >> idir >> ipsi) {
        if (idir < 0 || idir >= nd || ipsi < 0 || ipsi >= np) return 2;
        sampling.getOrientations(idir, ipsi, order, rot, tilt, psi,
                                 dir_idx, dir_prior, psi_idx, psi_prior);
        if (rot.size() != static_cast<size_t>(sampling.oversamplingFactorOrientations(order))) return 2;
        for (size_t child = 0; child < rot.size(); ++child) {
            Matrix2D<RFLOAT> m;
            Euler_angles2matrix(rot[child], tilt[child], psi[child], m);
            Matrix2D<RFLOAT> mag;
            mag.initIdentity(3);
            mag *= scale;
            if (!mag.isIdentity()) m = mag * m;
            m = m.inv();
            for (int row = 0; row < 3; ++row)
                for (int col = 0; col < 3; ++col)
                    std::cout << m(row, col) << (row == 2 && col == 2 ? '\n' : ' ');
        }
    }
    return std::cin.eof() && std::cout ? 0 : 2;
}
