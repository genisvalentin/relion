// CPU-only benchmark of the real tagged HealpixSampling selector.
#include "src/healpix_sampling.h"
#include <chrono>
#include <cstdint>
#include <iostream>
#include <random>

#ifdef H5_PROFILE
extern thread_local uint64_t h5_scan_ns, h5_blocks, h5_kept, h5_fallback;
#endif
using Clock = std::chrono::steady_clock;
using Ns = std::chrono::nanoseconds;
struct Query { double rot, tilt, psi, sigma; };

int main(int argc, char **argv) {
    if (argc != 4) return 2;
    const int order = std::stoi(argv[1]);
    const std::string sym(argv[2]), mode(argv[3]);
    if (order < 7 || order > 9 || (sym != "C1" && sym != "D2") ||
        (mode != "verify" && mode != "time")) return 2;
    const bool test = mode == "verify";
    HealpixSampling sampling;
    sampling.healpix_order = order;
    sampling.fn_sym = sym;
    sampling.fn_sym_relax = "";
    sampling.offset_range = sampling.offset_step = 1;
    sampling.helical_offset_step = sampling.psi_step = -1;
    sampling.limit_tilt = 90;
    sampling.initialise(3);
    sampling.beginDirCacheEpoch();
    const auto t0 = Clock::now();
    const auto cache = sampling.getDirCache();
    const auto build_ns = std::chrono::duration_cast<Ns>(Clock::now()-t0).count();
    if (cache->bx.empty() || sampling.rot_angles.empty()) return 3;
    const double step = sampling.getAngularSampling();
    std::mt19937 rng(51673);
    std::uniform_real_distribution<double> unit(0, 1);
    std::vector<Query> queries;
    for (int n=0; n<(test ? 96 : 256); ++n) {
        const double u=unit(rng), v=unit(rng), w=unit(rng);
        queries.push_back({360*u-180, std::acos(2*v-1)*180/PI, 360*w, (1+n%3)*step});
    }
    if (test) {
        queries.insert(queries.end(), {{0,0,0,step/1000}, {180,90,180,step/1000},
            {-180,90,359.99,step}, {0,90,0,step}, {0,180,0,step}, {0,5,0,65}});
    }
    std::vector<int> d, p;
    std::vector<RFLOAT> dp, pp;
    auto select = [&](const Query &q) {
        sampling.selectOrientationsWithNonZeroPriorProbability(q.rot,q.tilt,q.psi,q.sigma,q.sigma,q.sigma,d,dp,p,pp);
        if (d.empty() || p.empty() || d.size()!=dp.size() || p.size()!=pp.size() ||
            !std::is_sorted(d.begin(),d.end()) || !std::is_sorted(p.begin(),p.end()))
            REPORT_ERROR("H5 invalid ordered prior output");
    };
    for (int i=0; i<16; ++i) select(queries[i]);
    std::cout << "CONFIG " << order << ' ' << sym << ' ' << sampling.rot_angles.size() << ' '
              << cache->bx.size()/(1+cache->nsym) << ' ' << build_ns << '\n';
    uint64_t fingerprint=1469598103934665603ULL;
    auto hash=[&](const auto &v) {
        for (const auto &e: v) {
            const auto *bytes = reinterpret_cast<const unsigned char *>(&e);
            for (size_t i=0; i<sizeof(e); ++i) { fingerprint ^= bytes[i]; fingerprint *= 1099511628211ULL; }
        }
    };
    if (test) {
#ifdef H5_PROFILE
        h5_fallback = 0;
#endif
        for (const Query &q: queries) { select(q); hash(d); hash(p); hash(dp); hash(pp); }
        std::cout << "VERIFY " << queries.size() << ' ' << fingerprint;
#ifdef H5_PROFILE
        std::cout << ' ' << h5_fallback;
#endif
        std::cout << '\n';
    } else {
        for (unsigned rep=0; rep<5; ++rep) {
#ifdef H5_PROFILE
            h5_scan_ns = h5_blocks = h5_kept = h5_fallback = 0;
#endif
            const auto start=Clock::now();
            uint64_t support=0;
            for (unsigned i=0;i<queries.size();++i) {
                select(queries[(i+43*rep)%queries.size()]);
                support += d.size();
            }
            auto elapsed=std::chrono::duration_cast<Ns>(Clock::now()-start).count();
            std::cout << "TIME " << queries.size() << ' ' << elapsed << ' ' << support;
#ifdef H5_PROFILE
            std::cout << ' ' << h5_scan_ns << ' ' << h5_blocks << ' ' << h5_kept << ' ' << h5_fallback;
#endif
            std::cout << '\n';
        }
    }
}
