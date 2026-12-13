// Host-only probe of the actual v11 RELION orientation-prior selector.
#include "src/healpix_sampling.h"
#include <chrono>
#include <cstdint>
#include <iomanip>
#include <random>
#include <string>

using Clock = std::chrono::steady_clock;
struct Query { RFLOAT rot, tilt, psi, sigma; };
struct Result { std::vector<int> d, p; std::vector<RFLOAT> dw, pw; };
int h5_mode = 0;
const std::vector<long>* h5_blocks = nullptr;

static void select(HealpixSampling& s, const Query& q, Result& r)
{
    s.selectOrientationsWithNonZeroPriorProbability(q.rot, q.tilt, q.psi, q.sigma, q.sigma,
        q.sigma, r.d, r.dw, r.p, r.pw, false, 3.);
}

static std::vector<long> blocks(const HealpixSampling::DirCache& c, const Query& q)
{
    Matrix1D<RFLOAT> dir;
    Euler_angles2direction(q.rot, q.tilt, dir);
    const double theta = c.rmax + DEG2RAD(3.*q.sigma) + 1e-5;
    if (!(theta < PI)) return {};
    const double bound = std::cos(theta)-1e-12;
    const int stride = 1+c.nsym;
    std::vector<long> out;
    for (size_t b = 0; b < c.bx.size()/stride; ++b)
        for (int m = 0; m < stride; ++m) {
            const size_t k = b*stride+m;
            if (XX(dir)*c.bx[k]+YY(dir)*c.by[k]+ZZ(dir)*c.bz[k] >= bound) {
                out.push_back(b*HealpixSampling::DirCache::kBlk);
                break;
            }
        }
    return out;
}

template<class T> static bool same(const std::vector<T>& a, const std::vector<T>& b)
{
    return a.size()==b.size() && (a.empty() || !std::memcmp(a.data(),b.data(),a.size()*sizeof(T)));
}
static bool same(const Result& a, const Result& b)
{
    return same(a.d,b.d) && same(a.p,b.p) && same(a.dw,b.dw) && same(a.pw,b.pw);
}
static double ms(Clock::time_point a) { return std::chrono::duration<double,std::milli>(Clock::now()-a).count(); }

int main(int argc, char** argv)
{
    if (argc!=4) return 2;
    const int order=std::stoi(argv[1]);
    if (order<7 || order>9 || (std::string(argv[2])!="C1" && std::string(argv[2])!="D2")) return 2;
    HealpixSampling s;
    s.healpix_order=order; s.psi_step=-1; s.offset_range=1.; s.offset_step=1.; s.limit_tilt=-91.;
    s.fn_sym=argv[2];
    auto now=Clock::now();
    s.initialise(3);
    const double grid_ms=ms(now);
    s.beginDirCacheEpoch();
    now=Clock::now();
    auto cache=s.getDirCache();
    const double cache_ms=ms(now);
    const double step=s.getAngularSampling();
    std::cout<<std::setprecision(12)<<"GRID "<<order<<' '<<argv[2]<<' '<<s.rot_angles.size()<<' '
             <<cache->bx.size()/(1+cache->nsym)<<' '<<s.psi_angles.size()<<' '<<step<<' '
             <<cache->rmax<<' '<<grid_ms<<' '<<cache_ms<<std::endl;
    std::mt19937 rng(431005);
    auto u=[&] { return static_cast<double>(rng())/4294967296.; };
    std::vector<Query> qs;
    for (int i=0;i<256;++i)
        qs.push_back({360.*u()-180.,ACOSD(2.*u()-1.),360.*u(),step*(1.+2.*u())});
    // Fixed seams/poles, immediately inside/outside a cutoff, zero-support
    // matched nearest-direction fallback, and a broad non-culling control.
    for(double a:{-180.,-90.,0.,90.,180.})
        for(double b:{0.,1e-9,90.,179.999999,180.}) qs.push_back({a,b,180.,step});
    for (int i=0;i<12;++i) {
        qs.push_back({qs[i].rot,qs[i].tilt,qs[i].psi,step*1e-5});
        const double prior_rot=s.rot_angles[i]+step*0.5;
        Matrix1D<RFLOAT> center, point;
        Euler_angles2direction(prior_rot,s.tilt_angles[i],center);
        Euler_angles2direction(s.rot_angles[i],s.tilt_angles[i],point);
        const double edge=ACOSD(dotProduct(point,center))/3.;
        qs.push_back({prior_rot,s.tilt_angles[i],0.,edge*(1.-1e-8)});
        qs.push_back({prior_rot,s.tilt_angles[i],0.,edge*(1.+1e-8)});
    }
    const double frac = std::stod(argv[3]);
    qs.resize(96);
    const double sigma = frac > 0 ? RAD2DEG(frac * PI/8 - cache->rmax - 1e-5)/3. : step;
    if (!(sigma > 0)) return 3;
    double keep = 0, visit = 0;
    for (auto& q : qs) {
        q.sigma = sigma;
        keep += blocks(*cache, q).size();
        if (!cache->block_tree.empty()) {
            Matrix1D<RFLOAT> dir;
            Euler_angles2direction(q.rot,q.tilt,dir);
            const double cutoff = std::cos(cache->rmax + DEG2RAD(3*q.sigma) + 1e-5)-1e-12;
            cache->block_tree.visit(XX(dir),YY(dir),ZZ(dir),cutoff,[&](size_t){++visit;});
        }
    }
    const double n = qs.size() * (cache->bx.size()/(1+cache->nsym));
    std::cout << "WIDTH " << sigma << ' ' << keep/n << ' ' << visit/n << '\n';
#ifdef H5_REAL_SELECTOR
    unsigned long count=0;
    std::uint64_t fingerprint=14695981039346656037ull;
    auto hash=[&](const auto& values) {
        fingerprint^=values.size(); fingerprint*=1099511628211ull;
        const auto* raw=reinterpret_cast<const unsigned char*>(values.data());
        for (size_t i=0;i<values.size()*sizeof(values[0]);++i) {
            fingerprint^=raw[i]; fingerprint*=1099511628211ull;
        }
    };
    for (auto q:qs) {
        Result r;
        select(s,q,r);
        if (r.d.empty() || r.p.empty()) return 1;
        count+=r.d.size()+r.p.size();
        hash(r.d); hash(r.dw); hash(r.p); hash(r.pw);
    }
    std::cout<<"REAL_CALLS "<<qs.size()<<" COUNT "<<count<<" FINGERPRINT "<<fingerprint<<'\n';
    Result real;
    for (int rep=0;!std::getenv("RELION_BB1_CHECK") && rep<7;++rep) {
        now=Clock::now();
        for(int cycle=0;cycle<12;++cycle) for(size_t i=0;i<qs.size();++i) {
            select(s,qs[i],real); count+=real.d.size()+real.p.size();
        }
        std::cout<<"REAL_TIME "<<rep<<' '<<ms(now)*1000./(12*qs.size())<<std::endl;
    }
    std::cout<<"REAL_GUARD "<<count<<"\nH5_REAL_SELECTOR_PASS\n";
#else
    std::vector<std::vector<long>> lists;
    for (auto q:qs) lists.push_back(blocks(*cache,q));
    Result a,b;
    unsigned long selected=0, kept=0, fallbacks=0;
    for (size_t i=0;i<qs.size();++i) {
        h5_blocks=&lists[i];
        h5_mode=3; select(s,qs[i],a); // same cached path, no block cull
        for (int mode:{0,1,2}) {
            h5_mode=mode; select(s,qs[i],b);
            if (!same(a,b)) { std::cerr<<"parity mismatch "<<i<<" mode="<<mode<<'\n'; return 1; }
        }
        if (i<256) { selected+=a.d.size(); kept+=lists[i].size(); }
        if (i>=281 && i<317 && (i-281)%3==0 && a.d.size()==1 && a.dw[0]==1.) ++fallbacks;
    }
    if (fallbacks!=12 || kept==0 || kept>=256*(cache->bx.size()/(1+cache->nsym))) return 1;
    std::cout<<"PARITY "<<qs.size()<<' '<<fallbacks<<' '<<selected<<' '<<kept<<std::endl;
    std::uint64_t guard=0;
    // Interleave and rotate the arms, same queries and reusable outputs.
    for (int rep=0;rep<7;++rep) for(int j=0;j<3;++j) {
        h5_mode=(rep+j)%3;
        now=Clock::now();
        for(int cycle=0;cycle<32;++cycle) for(size_t i=0;i<256;++i) {
            h5_blocks=&lists[i]; select(s,qs[i],b); guard+=b.d.size()+b.p.size();
        }
        std::cout<<"TIME "<<rep<<' '<<h5_mode<<' '<<ms(now)*1000./8192.<<std::endl;
    }
    h5_mode=3; now=Clock::now();
    for(size_t i=0;i<48;++i) { select(s,qs[i],b); guard+=b.d.size()+b.p.size(); }
    std::cout<<"FULL "<<ms(now)*1000./48.<<" GUARD "<<guard<<"\nH5_SCREEN_PASS\n";
#endif
}
