#include "src/d4_exact_ckpt.h"
#include "src/ml_model.h"
#include "src/metadata_table.h"
#include "src/error.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cstdint>
#include <vector>

namespace d4exact
{
static const uint64_t MAGIC = 0x44345845414354ULL;  // "D4XEACT"

bool writeRequested(int iter)
{
	const char *e = getenv("RELION_CHECKPOINT_EXACT");
	if (e == nullptr || e[0] == '\0' || strcmp(e, "0") == 0) return false;
	if (strcmp(e, "all") == 0) return true;
	return iter == atoi(e);
}

std::string sidecarName(const std::string &fn)
{
	const std::string s = ".star";
	if (fn.size() > s.size() && fn.compare(fn.size() - s.size(), s.size(), s) == 0)
		return fn.substr(0, fn.size() - s.size()) + "_exact.bin";
	return fn + "_exact.bin";
}

namespace
{
struct W
{
	FILE *f;
	void raw(const void *p, size_t n) { if (n && fwrite(p, 1, n, f) != n) REPORT_ERROR("d4exact: write failed"); }
	void u64(uint64_t v) { raw(&v, 8); }
	void tag(const char *t) { uint64_t n = strlen(t); u64(n); raw(t, n); }
	void dbl(const double *p, size_t n) { u64(n); for (size_t i = 0; i < n; i++) { double v = p[i]; raw(&v, 8); } }
	void scalar(const char *t, double v) { tag(t); dbl(&v, 1); }
	void vec(const char *t, const std::vector<RFLOAT> &v) { tag(t); std::vector<double> d(v.begin(), v.end()); dbl(d.data(), d.size()); }
	void arr(const char *t, const MultidimArray<RFLOAT> &a) { tag(t); std::vector<double> d(a.data, a.data + MULTIDIM_SIZE(a)); dbl(d.data(), d.size()); }
	void arrs(const char *t, const std::vector<MultidimArray<RFLOAT> > &v) { u64(v.size()); for (size_t i = 0; i < v.size(); i++) arr(t, v[i]); }
};
struct R
{
	FILE *f; std::string fn;
	void raw(void *p, size_t n) { if (n && fread(p, 1, n, f) != n) REPORT_ERROR("d4exact: truncated sidecar " + fn); }
	uint64_t u64() { uint64_t v; raw(&v, 8); return v; }
	void tag(const char *t)
	{
		uint64_t n = u64(); std::string s(n, '\0'); raw(&s[0], n);
		if (s != t) REPORT_ERROR("d4exact: sidecar " + fn + " expected block " + t + ", found " + s);
	}
	std::vector<double> dbl() { uint64_t n = u64(); std::vector<double> d(n); raw(d.data(), n * 8); return d; }
	void scalar(const char *t, RFLOAT &v) { tag(t); std::vector<double> d = dbl(); if (d.size() != 1) REPORT_ERROR("d4exact: bad scalar"); v = d[0]; }
	void vec(const char *t, std::vector<RFLOAT> &v)
	{
		tag(t); std::vector<double> d = dbl();
		if (d.size() != v.size()) REPORT_ERROR(std::string("d4exact: size mismatch in ") + t + " of " + fn);
		for (size_t i = 0; i < d.size(); i++) v[i] = d[i];
	}
	void arr(const char *t, MultidimArray<RFLOAT> &a)
	{
		tag(t); std::vector<double> d = dbl();
		if (d.size() != (size_t)MULTIDIM_SIZE(a)) REPORT_ERROR(std::string("d4exact: size mismatch in ") + t + " of " + fn);
		for (size_t i = 0; i < d.size(); i++) a.data[i] = d[i];
	}
	void arrs(const char *t, std::vector<MultidimArray<RFLOAT> > &v)
	{
		if (u64() != v.size()) REPORT_ERROR(std::string("d4exact: count mismatch in ") + t + " of " + fn);
		for (size_t i = 0; i < v.size(); i++) arr(t, v[i]);
	}
};
}

void writeModel(const std::string &fn, const MlModel &mc)
{
	MlModel &m = const_cast<MlModel &>(mc);
	FILE *f = fopen(fn.c_str(), "wb");
	if (!f) REPORT_ERROR("d4exact: cannot write " + fn);
	W w{f};
	w.u64(MAGIC);
	w.scalar("current_resolution", m.current_resolution);
	w.scalar("ave_Pmax", m.ave_Pmax);
	w.scalar("avg_norm_correction", m.avg_norm_correction);
	w.scalar("sigma2_offset", m.sigma2_offset);
	w.scalar("LL", m.LL);
	w.scalar("sigma2_rot", m.sigma2_rot);
	w.scalar("sigma2_tilt", m.sigma2_tilt);
	w.scalar("sigma2_psi", m.sigma2_psi);
	w.vec("scale_correction", m.scale_correction);
	w.vec("bfactor_correction", m.bfactor_correction);
	w.vec("pdf_class", m.pdf_class);
	w.vec("acc_rot", m.acc_rot);
	w.vec("acc_trans", m.acc_trans);
	w.arrs("Iref", m.Iref);
	w.arrs("sigma2_noise", m.sigma2_noise);
	w.arrs("tau2_class", m.tau2_class);
	w.arrs("sigma2_class", m.sigma2_class);
	w.arrs("fsc_halves_class", m.fsc_halves_class);
	w.arrs("data_vs_prior_class", m.data_vs_prior_class);
	w.arrs("fourier_coverage_class", m.fourier_coverage_class);
	w.arrs("pdf_direction", m.pdf_direction);
	w.u64(m.prior_offset_class.size());
	for (size_t i = 0; i < m.prior_offset_class.size(); i++)
	{
		w.tag("prior_offset_class");
		std::vector<double> d(m.prior_offset_class[i].vdata, m.prior_offset_class[i].vdata + m.prior_offset_class[i].vdim);
		w.dbl(d.data(), d.size());
	}
	fclose(f);
}

bool readModel(const std::string &fn, MlModel &m)
{
	FILE *f = fopen(fn.c_str(), "rb");
	if (!f) return false;
	R r{f, fn};
	if (r.u64() != MAGIC) REPORT_ERROR("d4exact: bad magic in " + fn);
	r.scalar("current_resolution", m.current_resolution);
	r.scalar("ave_Pmax", m.ave_Pmax);
	r.scalar("avg_norm_correction", m.avg_norm_correction);
	r.scalar("sigma2_offset", m.sigma2_offset);
	r.scalar("LL", m.LL);
	r.scalar("sigma2_rot", m.sigma2_rot);
	r.scalar("sigma2_tilt", m.sigma2_tilt);
	r.scalar("sigma2_psi", m.sigma2_psi);
	r.vec("scale_correction", m.scale_correction);
	r.vec("bfactor_correction", m.bfactor_correction);
	r.vec("pdf_class", m.pdf_class);
	r.vec("acc_rot", m.acc_rot);
	r.vec("acc_trans", m.acc_trans);
	r.arrs("Iref", m.Iref);
	r.arrs("sigma2_noise", m.sigma2_noise);
	r.arrs("tau2_class", m.tau2_class);
	r.arrs("sigma2_class", m.sigma2_class);
	r.arrs("fsc_halves_class", m.fsc_halves_class);
	r.arrs("data_vs_prior_class", m.data_vs_prior_class);
	r.arrs("fourier_coverage_class", m.fourier_coverage_class);
	r.arrs("pdf_direction", m.pdf_direction);
	if (r.u64() != m.prior_offset_class.size()) REPORT_ERROR("d4exact: prior_offset_class count mismatch in " + fn);
	for (size_t i = 0; i < m.prior_offset_class.size(); i++)
	{
		r.tag("prior_offset_class");
		std::vector<double> d = r.dbl();
		if (d.size() != (size_t)m.prior_offset_class[i].vdim) REPORT_ERROR("d4exact: prior_offset_class size mismatch");
		for (size_t k = 0; k < d.size(); k++) m.prior_offset_class[i].vdata[k] = d[k];
	}
	fclose(f);
	return true;
}

void writeData(const std::string &fn, const MetaDataTable &md)
{
	FILE *f = fopen(fn.c_str(), "wb");
	if (!f) REPORT_ERROR("d4exact: cannot write " + fn);
	W w{f};
	w.u64(MAGIC);
	const size_t n = md.numberOfObjects();
	w.u64(n);
	std::vector<EMDLabel> labels;
	for (EMDLabel l : md.getActiveLabels())
		if (EMDL::isDouble(l)) labels.push_back(l);
	w.u64(labels.size());
	std::vector<double> col(n);
	for (EMDLabel l : labels)
	{
		w.tag(EMDL::label2Str(l).c_str());
		for (size_t i = 0; i < n; i++) { double v = 0.; md.getValue(l, v, (long)i); col[i] = v; }
		w.dbl(col.data(), n);
	}
	fclose(f);
}

bool readData(const std::string &fn, MetaDataTable &md)
{
	FILE *f = fopen(fn.c_str(), "rb");
	if (!f) return false;
	R r{f, fn};
	if (r.u64() != MAGIC) REPORT_ERROR("d4exact: bad magic in " + fn);
	const size_t n = r.u64();
	if (n != md.numberOfObjects()) REPORT_ERROR("d4exact: particle count mismatch in " + fn);
	const size_t nl = r.u64();
	for (size_t k = 0; k < nl; k++)
	{
		uint64_t len = r.u64(); std::string name(len, '\0'); r.raw(&name[0], len);
		std::vector<double> d = r.dbl();
		if (d.size() != n) REPORT_ERROR("d4exact: column size mismatch in " + fn);
		const EMDLabel l = EMDL::str2Label(name);
		if (l == EMDL_UNDEFINED || !md.containsLabel(l)) continue;  // column not present after read: leave as is
		for (size_t i = 0; i < n; i++) md.setValue(l, d[i], (long)i);
	}
	fclose(f);
	return true;
}
}
