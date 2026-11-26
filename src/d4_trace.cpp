// D4 posterior-mode trace: registry, reduction and CSV writer. See d4_trace.h.
#include "src/d4_trace.h"
#include "src/ml_optimiser.h"
#include "src/healpix_sampling.h"
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <mutex>
#include <memory>
#include <map>
#include <algorithm>
#include <filesystem>
#include <array>
#include <sys/stat.h>

namespace d4trace
{
/* CSV format: one file per follower rank per iteration, <dir>/d4_it<iter:03d>_rank<rank:02d>.csv, header line then one
 * row per particle (order = completion order, not sorted). Angles in degrees, masses are fractions of the particle's
 * normalised coarse (pass-1) posterior (sum over class, direction, psi, translation = 1), taken after pass-1 weights
 * are exponentiated and BEFORE significance truncation. "Symmetry-aware" = minimum over the sampling's symmetry
 * operators (HealpixSampling R_repository/L_repository, i.e. RELION's --sym), E' = L E R.
 *   iter rank thread part_id image_name half      RELION iteration, MPI rank, worker thread, Experiment particle id
 *                                                 (= row in run_itNNN_data.star), rlnImageName, rlnRandomSubset
 *   path            0 = accDoExpectationOneParticle, 1 = A2 batched driver stage C (pass-1 time not measured there)
 *   cc              1 if the iteration uses cross-correlation (iter 1 with --firstiter_cc): coarse weights are 0/1
 *   nr_classes nr_dir nr_psi nr_trans             coarse sampling sizes of this particle
 *   nsig_coarse     number of significant coarse samples as RELION computes it (METADATA_NR_SIGN after pass 1)
 *   top_dir top_dir_mass top_dir_rot top_dir_tilt direction (sampling index) with the largest mass (sum over psi,trans)
 *   comp_dir comp_dir_mass comp_dir_angle comp_dir_rot comp_dir_tilt
 *                   competing mode: the direction with the largest mass among directions whose symmetry-aware
 *                   angle between direction unit vectors to the top direction is >= 30 deg (-1 / 0 if none)
 *   far_dir_mass    total mass of all directions >= 30 deg from the top direction
 *   eff_dirs        exp(entropy) of the direction mass distribution
 *   n_dirs_gt1e3    number of directions with mass > 1e-3
 *   top_or_mass top_or_rot top_or_tilt top_or_psi  best coarse (direction, psi) orientation (sum over trans)
 *   comp_or_mass comp_or_angle comp_or_rot comp_or_tilt comp_or_psi
 *                   largest (direction,psi) mass >= 30 deg from the top orientation, distance =
 *                   HealpixSampling::calculateAngularDistance definition (mean row-axis angle, symmetry-aware);
 *                   evaluated over orientations with mass > 1e-10
 *   far_or_mass     total mass of (direction,psi) orientations >= 30 deg from the top one (mass > 1e-10 only)
 *   eff_ors         exp(entropy) over (direction, psi)
 *   t_ft_us t_pass1_us t_trace_us t_pass2_us t_store_us
 *                   host wall (us): getFourierTransformsAndCtfs; pass 1 (coarse diff2 + coarse weight conversion);
 *                   this trace's own copy + reduction (excluded from pass 1/2); pass 2 (fine projection setup + fine
 *                   diff2 + fine weight conversion); storeWeightedSums. -1 = not measured.
 *   final_rot final_tilt final_psi final_pmax final_nsig
 *                   exp_metadata after storeWeightedSums (what run_itNNN_data.star receives: AngleRot/Tilt/Psi,
 *                   MaxValueProbDistribution, NrOfSignificantSamples)
 */
static const char *kHeader =
	"iter,rank,thread,part_id,image_name,half,path,cc,nr_classes,nr_dir,nr_psi,nr_trans,nsig_coarse,"
	"top_dir,top_dir_mass,top_dir_rot,top_dir_tilt,comp_dir,comp_dir_mass,comp_dir_angle,comp_dir_rot,comp_dir_tilt,"
	"far_dir_mass,eff_dirs,n_dirs_gt1e3,top_or_mass,top_or_rot,top_or_tilt,top_or_psi,comp_or_mass,comp_or_angle,"
	"comp_or_rot,comp_or_tilt,comp_or_psi,far_or_mass,eff_ors,t_ft_us,t_pass1_us,t_trace_us,t_pass2_us,t_store_us,"
	"final_rot,final_tilt,final_psi,final_pmax,final_nsig\n";

static const double kCompDeg = 30.;

const std::string &dir()
{
	static const std::string d = [] { const char *e = std::getenv("RELION_D4_TRACE"); return std::string(e ? e : ""); }();
	return d;
}

bool enabled()
{
	static const bool on = !dir().empty();
	return on;
}

struct Registry
{
	std::mutex m;
	std::vector<std::unique_ptr<std::vector<Record>>> bufs;
};
static Registry &registry() { static Registry r; return r; }
static thread_local std::vector<Record> *tl_buf = nullptr;

void push(const Record &rec)
{
	if (!tl_buf)
	{
		Registry &r = registry();
		std::lock_guard<std::mutex> g(r.m);
		r.bufs.emplace_back(new std::vector<Record>());
		tl_buf = r.bufs.back().get();
		tl_buf->reserve(4096);
	}
	tl_buf->push_back(rec);
}

// RELION Euler_angles2matrix (degrees)
static void euler(double rot, double tilt, double psi, double E[3][3])
{
	const double d2r = M_PI / 180.;
	double ca = cos(rot * d2r), sa = sin(rot * d2r), cb = cos(tilt * d2r), sb = sin(tilt * d2r);
	double cg = cos(psi * d2r), sg = sin(psi * d2r);
	double cc = cb * ca, cs = cb * sa, sc = sb * ca, ss = sb * sa;
	E[0][0] = cg * cc - sg * sa; E[0][1] = cg * cs + sg * ca; E[0][2] = -cg * sb;
	E[1][0] = -sg * cc - cg * sa; E[1][1] = -sg * cs + cg * ca; E[1][2] = sg * sb;
	E[2][0] = sc; E[2][1] = ss; E[2][2] = cb;
}

struct SymOps
{
	std::vector<std::array<double, 9>> L, R;
	explicit SymOps(HealpixSampling &s)
	{
		for (size_t j = 0; j < s.R_repository.size(); j++)
		{
			std::array<double, 9> l, r;
			for (int a = 0; a < 3; a++)
				for (int b = 0; b < 3; b++)
				{
					r[a * 3 + b] = MAT_ELEM(s.R_repository[j], a, b);
					l[a * 3 + b] = (j < s.L_repository.size()) ? MAT_ELEM(s.L_repository[j], a, b) : (a == b);
				}
			L.push_back(l); R.push_back(r);
		}
		if (R.empty())
		{
			std::array<double, 9> I = {1, 0, 0, 0, 1, 0, 0, 0, 1};
			L.push_back(I); R.push_back(I);
		}
	}
	// out = L E R
	void apply(size_t j, const double E[3][3], double out[3][3]) const
	{
		double t[3][3];
		for (int a = 0; a < 3; a++)
			for (int b = 0; b < 3; b++)
			{
				double v = 0;
				for (int k = 0; k < 3; k++) v += L[j][a * 3 + k] * E[k][b];
				t[a][b] = v;
			}
		for (int a = 0; a < 3; a++)
			for (int b = 0; b < 3; b++)
			{
				double v = 0;
				for (int k = 0; k < 3; k++) v += t[a][k] * R[j][k * 3 + b];
				out[a][b] = v;
			}
	}
};

static inline double acosd(double x) { return acos(std::max(-1., std::min(1., x))) * 180. / M_PI; }

// symmetry-aware angle between direction unit vectors: min_j angle(row2(E1), row2(L_j E2 R_j)), psi = 0
static double dirDist(const SymOps &ops, const double E1[3][3], const double E2[3][3])
{
	double best = 1e9, Ep[3][3];
	for (size_t j = 0; j < ops.R.size(); j++)
	{
		ops.apply(j, E2, Ep);
		best = std::min(best, acosd(E1[2][0] * Ep[2][0] + E1[2][1] * Ep[2][1] + E1[2][2] * Ep[2][2]));
	}
	return best;
}

// HealpixSampling::calculateAngularDistance: min_j mean_i angle(row_i(E1), row_i(L_j E2 R_j))
static double orDist(const SymOps &ops, const double E1[3][3], const double E2[3][3])
{
	double best = 1e9, Ep[3][3];
	for (size_t j = 0; j < ops.R.size(); j++)
	{
		ops.apply(j, E2, Ep);
		double d = 0;
		for (int i = 0; i < 3; i++)
			d += acosd(E1[i][0] * Ep[i][0] + E1[i][1] * Ep[i][1] + E1[i][2] * Ep[i][2]);
		best = std::min(best, d / 3.);
	}
	return best;
}

int buildDirTable(HealpixSampling &sampling, const std::vector<int> &dir_map, int nr_dir, std::vector<double> &v,
		std::vector<double> &u)
{
	const SymOps ops(sampling);
	const int nsym = (int)ops.R.size();
	v.assign((size_t)nr_dir * 3, 0.);
	u.assign((size_t)nsym * nr_dir * 3, 0.);
	double E[3][3], Ep[3][3];
	for (int d = 0; d < nr_dir; d++)
	{
		RFLOAT r, t;
		sampling.getDirection(dir_map.empty() ? d : dir_map[d], r, t);
		euler((double)r, (double)t, 0., E);
		for (int k = 0; k < 3; k++) v[(size_t)d * 3 + k] = E[2][k];
		for (int j = 0; j < nsym; j++)
		{
			ops.apply(j, E, Ep);
			for (int k = 0; k < 3; k++) u[((size_t)j * nr_dir + d) * 3 + k] = Ep[2][k];
		}
	}
	return nsym;
}

void analyse(const std::vector<double> &or_mass, int nr_dir, int nr_psi, HealpixSampling &sampling,
		const std::vector<int> &dir_map, const std::vector<int> &psi_map, Record &rec, bool full)
{
	const SymOps ops(sampling);
	auto sdir = [&](int d) { return dir_map.empty() ? d : dir_map[d]; };
	auto spsi = [&](int p) { return psi_map.empty() ? p : psi_map[p]; };
	double tot = 0;
	for (double v : or_mass) tot += v;
	if (!(tot > 0)) return;
	std::vector<double> dm(nr_dir, 0.);
	for (int d = 0; d < nr_dir; d++)
		for (int p = 0; p < nr_psi; p++)
			dm[d] += or_mass[(size_t)d * nr_psi + p] / tot;
	// direction level
	int top = (int)(std::max_element(dm.begin(), dm.end()) - dm.begin());
	std::vector<std::array<double, 2>> rt(nr_dir);
	for (int d = 0; d < nr_dir; d++)
	{
		RFLOAT r, t;
		sampling.getDirection(sdir(d), r, t);
		rt[d] = {(double)r, (double)t};
	}
	double Etop[3][3], E[3][3];
	euler(rt[top][0], rt[top][1], 0., Etop);
	rec.top_dir = sdir(top); rec.top_dir_mass = dm[top]; rec.top_dir_rot = rt[top][0]; rec.top_dir_tilt = rt[top][1];
	double H = 0;
	for (int d = 0; d < nr_dir; d++)
	{
		double p = dm[d];
		if (p > 0) H -= p * log(p);
		if (p > 1e-3) rec.n_dirs_gt1e3++;
		if (d == top || p <= 0) continue;
		euler(rt[d][0], rt[d][1], 0., E);
		double a = dirDist(ops, Etop, E);
		if (a >= kCompDeg)
		{
			rec.far_dir_mass += p;
			if (p > rec.comp_dir_mass)
			{
				rec.comp_dir_mass = p; rec.comp_dir = sdir(d); rec.comp_dir_angle = a;
				rec.comp_dir_rot = rt[d][0]; rec.comp_dir_tilt = rt[d][1];
			}
		}
	}
	rec.eff_dirs = exp(H);
	if (!full) return;
	// orientation level
	size_t n = or_mass.size(), itop = 0;
	for (size_t i = 1; i < n; i++) if (or_mass[i] > or_mass[itop]) itop = i;
	auto psiOf = [&](size_t i) { RFLOAT ps; sampling.getPsiAngle(spsi((int)(i % nr_psi)), ps); return (double)ps; };
	int dtop = (int)(itop / nr_psi);
	euler(rt[dtop][0], rt[dtop][1], psiOf(itop), Etop);
	rec.top_or_mass = or_mass[itop] / tot; rec.top_or_rot = rt[dtop][0]; rec.top_or_tilt = rt[dtop][1]; rec.top_or_psi = psiOf(itop);
	H = 0;
	for (size_t i = 0; i < n; i++)
	{
		double p = or_mass[i] / tot;
		if (p > 0) H -= p * log(p);
		if (i == itop || p <= 1e-10) continue;
		int d = (int)(i / nr_psi);
		double ps = psiOf(i);
		euler(rt[d][0], rt[d][1], ps, E);
		double a = orDist(ops, Etop, E);
		if (a >= kCompDeg)
		{
			rec.far_or_mass += p;
			if (p > rec.comp_or_mass)
			{
				rec.comp_or_mass = p; rec.comp_or_angle = a;
				rec.comp_or_rot = rt[d][0]; rec.comp_or_tilt = rt[d][1]; rec.comp_or_psi = ps;
			}
		}
	}
	rec.eff_ors = exp(H);
}

void flush(MlOptimiser *mlo, int rank)
{
	if (!enabled()) return;
	Registry &r = registry();
	std::lock_guard<std::mutex> g(r.m);
	std::map<int, std::vector<const Record *>> by_iter;
	for (auto &b : r.bufs)
		for (const Record &x : *b)
			by_iter[x.iter].push_back(&x);
	if (!by_iter.empty())
	{
		std::error_code ec;
		std::filesystem::create_directories(dir(), ec);
	}
	for (auto &kv : by_iter)
	{
		char fn[4096];
		std::snprintf(fn, sizeof(fn), "%s/d4_it%03d_rank%02d.csv", dir().c_str(), kv.first, rank);
		struct stat st;
		bool fresh = stat(fn, &st) != 0;
		FILE *f = std::fopen(fn, "a");
		if (!f) { std::fprintf(stderr, "D4_TRACE: cannot open %s\n", fn); continue; }
		if (fresh) std::fputs(kHeader, f);
		for (const Record *x : kv.second)
		{
			FileName img;
			if (!mlo->mydata.MDimg.getValue(EMDL_IMAGE_NAME, img, x->part_id)) img = "?";
			std::fprintf(f, "%d,%d,%d,%ld,%s,%d,%d,%d,%d,%d,%d,%d,%.0f,"
					"%ld,%.6g,%.4f,%.4f,%ld,%.6g,%.4f,%.4f,%.4f,"
					"%.6g,%.6g,%ld,%.6g,%.4f,%.4f,%.4f,%.6g,%.4f,"
					"%.4f,%.4f,%.4f,%.6g,%.6g,%.1f,%.1f,%.1f,%.1f,%.1f,"
					"%.4f,%.4f,%.4f,%.6g,%.0f\n",
					x->iter, rank, x->thread, x->part_id, img.c_str(), x->half, x->path, x->cc, x->nr_classes, x->nr_dir,
					x->nr_psi, x->nr_trans, x->nsig_coarse,
					x->top_dir, x->top_dir_mass, x->top_dir_rot, x->top_dir_tilt, x->comp_dir, x->comp_dir_mass,
					x->comp_dir_angle, x->comp_dir_rot, x->comp_dir_tilt,
					x->far_dir_mass, x->eff_dirs, x->n_dirs_gt1e3, x->top_or_mass, x->top_or_rot, x->top_or_tilt,
					x->top_or_psi, x->comp_or_mass, x->comp_or_angle,
					x->comp_or_rot, x->comp_or_tilt, x->comp_or_psi, x->far_or_mass, x->eff_ors, x->t_ft_us,
					x->t_pass1_us, x->t_trace_us, x->t_pass2_us, x->t_store_us,
					x->final_rot, x->final_tilt, x->final_psi, x->final_pmax, x->final_nsig);
		}
		std::fclose(f);
		std::fprintf(stderr, "D4_TRACE wrote %zu records to %s\n", kv.second.size(), fn);
	}
	for (auto &b : r.bufs) b->clear();
}
}

namespace d4r1
{
bool enabled()
{
	static const bool on = [] { const char *e = std::getenv("RELION_D4_R1"); return e != nullptr && e[0] == '1' && e[1] == 0; }();
	return on;
}

double tau()
{
	static const double t = [] { const char *e = std::getenv("RELION_D4_R1_TAU"); return (e && e[0]) ? std::atof(e) : 0.002; }();
	return t;
}

static std::mutex acc_m;
static double acc_sum = 0., acc_n = 0., acc_maxdiff = -1.;

bool checkMode()
{
	static const bool on = [] { const char *e = std::getenv("RELION_D4_R1_CHECK"); return e != nullptr && e[0] == '1'; }();
	return on;
}

bool forceHost()
{
	static const bool on = [] { const char *e = std::getenv("RELION_D4_R1_HOST"); return e != nullptr && e[0] == '1'; }();
	return on;
}

void addCheck(double abs_diff)
{
	std::lock_guard<std::mutex> g(acc_m);
	acc_maxdiff = std::max(acc_maxdiff, abs_diff);
}
static int advance_iter = -1;

void add(double comp_dir_mass)
{
	std::lock_guard<std::mutex> g(acc_m);
	acc_sum += comp_dir_mass;
	acc_n += 1.;
}

static double (*device_drain)() = nullptr;

void addCount()
{
	std::lock_guard<std::mutex> g(acc_m);
	acc_n += 1.;
}

void setDeviceDrain(double (*drain)())
{
	std::lock_guard<std::mutex> g(acc_m);
	device_drain = drain;
}

void take(double &sum, double &count)
{
	std::lock_guard<std::mutex> g(acc_m);
	sum = acc_sum; count = acc_n;
	acc_sum = 0.; acc_n = 0.;
	if (device_drain) sum += device_drain();
}

int decide(int iter, int order, double sum, double count, bool eligible, int local_order, bool verb)
{
	const double mean = (count > 0.) ? sum / count : std::nan("");
	const bool below = (eligible && iter >= 3 && count > 0. && mean < tau());
	// R1 only advances the GLOBAL grid: the forced next order must stay below auto_local_healpix_order. If the next
	// step would enter local searches, R1 does nothing and RELION's native rules decide (as if R1 were off).
	const bool global_next = (order >= 0 && order + 1 < local_order);
	const int adv = (below && global_next) ? 1 : 0;
	const char *dec = adv ? "advance" : (below ? "native_local_guard" : "native");
	if (verb)
	{
		std::printf("D4R1 it=%d order=%d mean_comp=%.6g n=%.0f local_order=%d decision=%s\n", iter, order, mean, count, local_order, dec);
		std::fflush(stdout);
	}
	return adv;
}

void reportCheck(int iter, int rank)
{
	if (!checkMode()) return;
	double md;
	{ std::lock_guard<std::mutex> g(acc_m); md = acc_maxdiff; acc_maxdiff = -1.; }
	if (md >= 0.)
		std::fprintf(stderr, "D4R1_CHECK it=%d rank=%d max_abs_diff_device_vs_host=%.3g\n", iter, rank, md);
}

void setAdvanceIter(int iter) { advance_iter = iter; }
bool forceAdvanceAt(int iter) { return enabled() && advance_iter > 0 && iter == advance_iter; }
}
