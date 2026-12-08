#ifndef I63_CENSUS_H_
#define I63_CENSUS_H_
// I63 (testbed instrumentation): opt-in multi-body census. Computations are unchanged in every mode.
// RELION_I63_CENSUS=1 records, per process (MPI rank), iteration, body tag and optics group:
//  - E-step stage wall / thread-CPU / calls (every acc_stage_timer scope, incl. the subtraction sub-stages),
//  - serial-phase wall / calls (every I49_SCOPE, tagged with the thread's body tag),
//  - work and engagement counters (I63_COUNT), and free-text notes (memory snapshots, fallbacks, policies).
// The tables are written at exit to $RELION_I63_CENSUS_DIR/i63_rank<R>_pid<P>.tsv (stderr if the variable is unset).
// Body tag: canonical body index in the E-step and M-step loops, the PPref index while projectors are built or
// uploaded (indexes >= nr_bodies are overlap variants), "none" outside any body scope.
// Cost when disabled: one cached bool test per hook.
#include <atomic>
#include <chrono>
#include <cstdarg>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <map>
#include <mutex>
#include <string>
#include <tuple>
#include <vector>
#include <sys/resource.h>
#include <unistd.h>

namespace i63 {

enum Counter {
	// E-step body loop
	C_PART_BODY = 0,        // particle x active body jobs entered
	C_PART_BODY_FIXED,      // particle x body skipped because the body is kept fixed
	// orientation prior selection (HealpixSampling::selectOrientationsWithNonZeroPriorProbability)
	C_PRIOR_CALLS, C_PRIOR_H2, C_PRIOR_STOCK, C_PRIOR_NDIR_GRID, C_PRIOR_DIRS, C_PRIOR_PSIS,
	// other-body subtraction (getFourierTransformsAndCtfs)
	C_SUB_TARGET_IMG,       // target-body image blocks that subtract other bodies
	C_SUB_PROJ,             // other-body slices projected (get2DFourierTransform calls)
	C_SUB_PROJ_PIX,         // Fourier pixels of those slices
	C_SUB_PROJ_VARIANT,     // ... from an overlap-variant PPref (index >= nr_bodies)
	C_SUB_SRC_FIXED,        // ... whose source body is kept fixed in this iteration
	C_SUB_REPEAT_EXACT,     // ... identical to an earlier request of this particle (same PPref, matrix, size): exact reuse
	C_SUB_REPEAT_VARIANT,   // ... same source body, matrix and size as an earlier request but another PPref variant
	C_SUB_SRC_POSE_CHANGED, // ... same source body as an earlier request of this particle, different matrix
	C_SUB_MASKFFT,          // masked inverse/forward FFT pairs
	C_SUB_MASKFFT_PIX,      // real-space pixels per pair (full image size)
	C_SUB_UNMASKED,         // unmasked-image subtractions (--reconstruct_subtracted_bodies)
	// scoring
	C_COARSE_SAMPLES,       // coarse weights per particle-body (classes x dirs x psis x trans x oversampling)
	C_COARSE_DIRPSI,        // coarse orientations (dirs x psis after the prior)
	C_COARSE_TRANS,         // coarse translations
	C_FINE_ORIENT,          // fine orientations generated (all classes)
	C_FINE_SAMPLES,         // fine weights allocated (orientations x translations x oversampled translations)
	C_FD1, C_FD1_SHIFTLIST, C_FD3, C_FD_OFF,  // fine-pass translated-image path (FD1 / H13-S4 shift list / H13 FD3)
	C_FINE_ELIDE, C_FINE_NOELIDE,             // H7 fine barrier elision on the FD1 kernel path
	// weighted sums / back-projection
	C_BP_CALLS_BP8, C_BP_CALLS_BB7, C_BP_CALLS_K2 /* all calls */, C_BP_CALLS_ORIG /* untiled */, C_BP_ORIENT, C_BP_TRANS, C_BP_SPLIT,
	C_BB3_TOUCHED, C_BB3_DENSE,               // BB3: pdf_direction entries added (sparse) vs dense row length
	C_H14_WDIFF_ON, C_H14_WDIFF_OFF,          // H14-S2 device shell sums
	C_H7S10_ON, C_H7S10_OFF,                  // H7-S10 device-resident transforms (per particle-body)
	C_H14_IMG_HIT, C_H14_IMG_FILL, C_H14_IMG_OTHER, C_H14_IMG_INACTIVE,   // H14-S1 device image cache
	// serial phases
	C_I49_RECON_GPU, C_I49_RECON_CPU, C_I49_SYMM_NONE,
	C_ACC_REUSE_ON, C_ACC_REUSE_OFF,          // nominal projection reuse in the accuracy estimate (per body)
	C_MSTEP_BODY_FIXED,                       // M-step / FSC body loops skipped for a fixed body
	C_PROJ_UPLOAD_BYTES, C_PROJ_VOXELS, C_BPROJ_BYTES,   // device projector / back-projector bytes per PPref / BPref
	C_H11_RECV, C_H11_SLEEPS,                 // H11 leader: sleepy receives and 100 us sleeps
	NCOUNTERS
};
static const char *counter_names[NCOUNTERS] = {
	"part_body", "part_body_fixed_skip",
	"prior_calls", "prior_h2_fast", "prior_stock_scan", "prior_ndir_grid", "prior_dirs_kept", "prior_psis_kept",
	"sub_target_img", "sub_proj", "sub_proj_pix", "sub_proj_variant", "sub_src_fixed", "sub_repeat_exact",
	"sub_repeat_variant", "sub_src_pose_changed", "sub_maskfft", "sub_maskfft_pix", "sub_unmasked",
	"coarse_samples", "coarse_dirpsi", "coarse_trans", "fine_orient", "fine_samples",
	"fd1", "fd1_shiftlist", "fd3", "fd_off", "fine_elide", "fine_noelide",
	"bp_calls_bp8", "bp_calls_bb7", "bp_calls_total", "bp_calls_orig", "bp_orient", "bp_trans", "bp_split_ranges",
	"bb3_touched", "bb3_dense",
	"h14_wdiff_on", "h14_wdiff_off", "h7s10_on", "h7s10_off",
	"h14_img_hit", "h14_img_fill", "h14_img_other", "h14_img_inactive",
	"i49_recon_gpu", "i49_recon_cpu", "i49_symm_none",
	"acc_reuse_on", "acc_reuse_off", "mstep_body_fixed_skip",
	"proj_upload_bytes", "proj_voxels", "bproj_bytes",
	"h11_recv", "h11_sleeps"};

const int MAXIT = 64, NB = 17, NOG = 2, MAXSTAGE = 48;   // body tags 0..15, 16 = none

inline bool enabled()
{
	static const bool on = [] { const char *e = std::getenv("RELION_I63_CENSUS"); return e != nullptr && e[0] == '1'; }();
	return on;
}
inline int &tbody() { static thread_local int b = -1; return b; }
inline int &tog() { static thread_local int o = 0; return o; }
inline std::atomic<int> &giter() { static std::atomic<int> it(0); return it; }
inline int bidx(int b) { return (b >= 0 && b < NB - 1) ? b : NB - 1; }
inline int iidx(int it) { return it < 0 ? 0 : (it >= MAXIT ? MAXIT - 1 : it); }
inline int oidx(int o) { return o < 0 ? 0 : (o >= NOG ? NOG - 1 : o); }

inline void write_all();

struct Registry
{
	std::atomic<unsigned long long> st[MAXIT][NB][NOG][MAXSTAGE][3];
	std::atomic<unsigned long long> cnt[MAXIT][NB][NOG][NCOUNTERS];
	std::mutex mu;
	std::map<std::tuple<int, int, std::string>, std::pair<double, long> > phases;
	std::vector<std::string> phase_order;
	std::vector<std::string> notes;
	const char *const *stage_names = nullptr;
	int nstages = 0;
	std::chrono::steady_clock::time_point t0;
	Registry() : t0(std::chrono::steady_clock::now())
	{
		std::memset((void *) st, 0, sizeof(st));
		std::memset((void *) cnt, 0, sizeof(cnt));
	}
};
inline Registry &reg()
{
	static Registry *r = [] { Registry *p = new Registry(); std::atexit(write_all); return p; }();   // never destroyed
	return *r;
}

inline void set_iter(int it) { if (enabled()) giter() = it; }
inline void count(int c, unsigned long long n = 1)
{
	if (!enabled() || n == 0) return;
	reg().cnt[iidx(giter())][bidx(tbody())][oidx(tog())][c] += n;
}
inline void count_b(int c, int body, unsigned long long n = 1)
{
	if (!enabled() || n == 0) return;
	reg().cnt[iidx(giter())][bidx(body)][oidx(tog())][c] += n;
}
inline void stage_add(int s, unsigned long long wall_ns, unsigned long long cpu_ns)
{
	if (!enabled() || s < 0 || s >= MAXSTAGE) return;
	auto &a = reg().st[iidx(giter())][bidx(tbody())][oidx(tog())][s];
	a[0] += wall_ns; a[1] += cpu_ns; a[2] += 1;
}
inline void set_stage_names(const char *const *names, int n) { if (enabled()) { reg().stage_names = names; reg().nstages = n; } }
inline void phase_add_b(const char *name, int body, double s)
{
	if (!enabled()) return;
	Registry &r = reg();
	std::lock_guard<std::mutex> g(r.mu);
	auto key = std::make_tuple(iidx(giter()), bidx(body), std::string(name));
	auto it = r.phases.find(key);
	if (it == r.phases.end()) { r.phases[key] = std::make_pair(s, 1L); r.phase_order.push_back(name); }
	else { it->second.first += s; it->second.second += 1; }
}
inline void phase_add(const char *name, double s) { phase_add_b(name, tbody(), s); }
inline void note(const char *fmt, ...)
{
	if (!enabled()) return;
	char buf[1024];
	va_list ap;
	va_start(ap, fmt);
	std::vsnprintf(buf, sizeof(buf), fmt, ap);
	va_end(ap);
	Registry &r = reg();
	const double t = std::chrono::duration<double>(std::chrono::steady_clock::now() - r.t0).count();
	char pre[96];
	std::snprintf(pre, sizeof(pre), "%d\t%d\t%.3f\t", (int) giter(), tbody(), t);
	std::lock_guard<std::mutex> g(r.mu);
	r.notes.push_back(std::string(pre) + buf);
}
// VmRSS / VmHWM of this process in MiB (from /proc/self/status)
inline void host_mem(double &rss, double &hwm)
{
	rss = hwm = -1.;
	FILE *f = std::fopen("/proc/self/status", "r");
	if (!f) return;
	char line[256];
	while (std::fgets(line, sizeof(line), f))
	{
		long v;
		if (std::sscanf(line, "VmRSS: %ld kB", &v) == 1) rss = v / 1024.;
		if (std::sscanf(line, "VmHWM: %ld kB", &v) == 1) hwm = v / 1024.;
	}
	std::fclose(f);
}
// memory snapshot: host RSS/peak, and device free/total when the caller passes them (>= 0)
inline void mem_note(const char *where, long long dev_free = -1, long long dev_total = -1)
{
	if (!enabled()) return;
	double rss, hwm;
	host_mem(rss, hwm);
	note("mem\t%s\thost_rss_MiB=%.0f\thost_hwm_MiB=%.0f\tdev_free_MiB=%.0f\tdev_total_MiB=%.0f", where, rss, hwm,
	     dev_free >= 0 ? dev_free / 1048576. : -1., dev_total >= 0 ? dev_total / 1048576. : -1.);
}

struct BodyTag
{
	int prev;
	explicit BodyTag(int b) : prev(tbody()) { tbody() = b; }
	~BodyTag() { tbody() = prev; }
};
struct OgTag
{
	int prev;
	explicit OgTag(int o) : prev(tog()) { tog() = o; }
	~OgTag() { tog() = prev; }
};
// wall-clock scope with an explicit body tag (for loops whose worker threads do not carry the tag)
struct PhaseScope
{
	const char *name; int body; bool on; std::chrono::steady_clock::time_point t0;
	PhaseScope(const char *n, int b) : name(n), body(b), on(enabled()) { if (on) t0 = std::chrono::steady_clock::now(); }
	~PhaseScope() { if (on) phase_add_b(name, body, std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count()); }
};

// I73 census: exact repeats of other-body slice requests within one particle (no cache is built; counts only)
struct SubKey { int pp, src; long nx, ny, nz; double A[9]; };
inline std::vector<SubKey> &sub_keys() { static thread_local std::vector<SubKey> v; return v; }
inline void sub_reset() { if (enabled()) sub_keys().clear(); }
inline void sub_request(int pp, int src, int nr_bodies, bool src_fixed, long nx, long ny, long nz, const double *A9)
{
	if (!enabled()) return;
	count(C_SUB_PROJ);
	count(C_SUB_PROJ_PIX, (unsigned long long) (nx * ny * (nz > 0 ? nz : 1)));
	if (pp >= nr_bodies) count(C_SUB_PROJ_VARIANT);
	if (src_fixed) count(C_SUB_SRC_FIXED);
	bool exact = false, variant = false, changed = false;
	for (const SubKey &k : sub_keys())
	{
		if (k.src != src) continue;
		const bool same = k.nx == nx && k.ny == ny && k.nz == nz && std::memcmp(k.A, A9, sizeof(k.A)) == 0;
		if (same && k.pp == pp) exact = true;
		else if (same) variant = true;
		else changed = true;
	}
	if (exact) count(C_SUB_REPEAT_EXACT);
	else if (variant) count(C_SUB_REPEAT_VARIANT);
	else if (changed) count(C_SUB_SRC_POSE_CHANGED);
	SubKey k;
	k.pp = pp; k.src = src; k.nx = nx; k.ny = ny; k.nz = nz;
	std::memcpy(k.A, A9, sizeof(k.A));
	sub_keys().push_back(k);
}

inline void write_all()
{
	Registry &r = reg();
	const char *rk = std::getenv("OMPI_COMM_WORLD_RANK");
	const char *dir = std::getenv("RELION_I63_CENSUS_DIR");
	FILE *f = stderr;
	if (dir != nullptr && *dir)
	{
		char fn[1024];
		std::snprintf(fn, sizeof(fn), "%s/i63_rank%s_pid%d.tsv", dir, rk ? rk : "x", (int) getpid());
		FILE *g = std::fopen(fn, "w");
		if (g) f = g;
	}
	double rss, hwm;
	host_mem(rss, hwm);
	struct rusage ru;
	getrusage(RUSAGE_SELF, &ru);
	const double wall = std::chrono::duration<double>(std::chrono::steady_clock::now() - r.t0).count();
	std::fprintf(f, "#I63_CENSUS\trank=%s\tpid=%d\twall_s=%.3f\thost_hwm_MiB=%.0f\tru_maxrss_MiB=%.0f\tutime_s=%.3f\tstime_s=%.3f\n",
	             rk ? rk : "-", (int) getpid(), wall, hwm, ru.ru_maxrss / 1024., ru.ru_utime.tv_sec + 1e-6 * ru.ru_utime.tv_usec,
	             ru.ru_stime.tv_sec + 1e-6 * ru.ru_stime.tv_usec);
	std::fprintf(f, "#kind\titer\tbody\tog\tname\tv1\tv2\tv3\n");
	for (int it = 0; it < MAXIT; it++)
		for (int b = 0; b < NB; b++)
			for (int o = 0; o < NOG; o++)
			{
				const int body = (b == NB - 1) ? -1 : b;
				for (int s = 0; s < MAXSTAGE; s++)
				{
					const unsigned long long calls = r.st[it][b][o][s][2];
					if (calls == 0) continue;
					std::string nm = (r.stage_names != nullptr && s < r.nstages) ? r.stage_names[s] : ("stage" + std::to_string(s));
					size_t a = nm.find_first_not_of(' ');
					std::fprintf(f, "stage\t%d\t%d\t%d\t%s\t%.6f\t%.6f\t%llu\n", it, body, o, nm.c_str() + (a == std::string::npos ? 0 : a),
					             r.st[it][b][o][s][0] * 1e-9, r.st[it][b][o][s][1] * 1e-9, calls);
				}
				for (int c = 0; c < NCOUNTERS; c++)
				{
					const unsigned long long v = r.cnt[it][b][o][c];
					if (v) std::fprintf(f, "count\t%d\t%d\t%d\t%s\t%llu\t\t\n", it, body, o, counter_names[c], v);
				}
			}
	{
		std::lock_guard<std::mutex> g(r.mu);
		for (const auto &p : r.phases)
			std::fprintf(f, "phase\t%d\t%d\t-\t%s\t%.6f\t%ld\t\n", std::get<0>(p.first),
			             std::get<1>(p.first) == NB - 1 ? -1 : std::get<1>(p.first), std::get<2>(p.first).c_str(),
			             p.second.first, p.second.second);
		for (const std::string &n : r.notes)
			std::fprintf(f, "note\t%s\n", n.c_str());
	}
	if (f != stderr) std::fclose(f);
}

} // namespace i63

#define I63_COUNT(c, n) do { if (i63::enabled()) i63::count(i63::c, (unsigned long long) (n)); } while (0)
#define I63_COUNT_B(c, b, n) do { if (i63::enabled()) i63::count_b(i63::c, (b), (unsigned long long) (n)); } while (0)
#define I63_CAT2(a, b) a##b
#define I63_CAT(a, b) I63_CAT2(a, b)
#define I63_PHASE(name, body) i63::PhaseScope I63_CAT(_i63_phase_, __LINE__)(name, body)

#endif
