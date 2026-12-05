#ifndef I49_WRITER_H_
#define I49_WRITER_H_
// I49-S3: asynchronous writer for the per-iteration reference maps (run_itNNN_half?_class001.mrc).
// The caller still copies the map (as before); the float conversion and the file write run on one background
// thread. Files are byte-identical to the synchronous write. Final-iteration maps stay synchronous.
// MlOptimiser::write flushes before every write and MlOptimiser(Mpi)::iterate flushes at the end.
// RELION_I49_ASYNCWRITE=0 writes synchronously.
#include "src/image.h"
#include <condition_variable>
#include <cstdlib>
#include <deque>
#include <mutex>
#include <thread>
#include <utility>
#include <vector>
#include <fstream>
#include <iterator>
#include <string>
#include <cstdio>

namespace i49w {
inline bool poolOn()   // RELION_I49_WRITERPOOL=0: a new image per map (opt/int6 @ 1ef32cd1 behaviour)
{
	static const bool on = [] { const char *e = std::getenv("RELION_I49_WRITERPOOL"); return !(e != NULL && e[0] == '0'); }();
	return on;
}
inline bool checkMode()
{
	static const bool on = [] { const char *e = std::getenv("RELION_I49_WRITERCHECK"); return (e != NULL && e[0] == '1'); }();
	return on;
}
inline bool enabled()
{
	static const bool on = [] { const char *e = std::getenv("RELION_I49_ASYNCWRITE"); return !(e != NULL && e[0] == '0'); }();
	return on;
}
struct Writer {
	std::mutex mu;
	std::condition_variable cv, cv_done;
	std::deque<std::pair<Image<RFLOAT> *, FileName> > q;
	std::vector<Image<RFLOAT> *> pool;   // I49-S4: written images are recycled, so the next copy reuses the allocation
	bool stop = false;
	int busy = 0;
	std::thread th;
	Writer() { th = std::thread([this] { run(); }); }
	~Writer()
	{
		{ std::lock_guard<std::mutex> g(mu); stop = true; }
		cv.notify_all();
		if (th.joinable()) th.join();
		for (Image<RFLOAT> *p : pool) delete p;
	}
	void run()
	{
		for (;;)
		{
			std::pair<Image<RFLOAT> *, FileName> job;
			{
				std::unique_lock<std::mutex> l(mu);
				cv.wait(l, [this] { return stop || !q.empty(); });
				if (q.empty()) return;   // stop requested and drained
				job = q.front(); q.pop_front(); busy++;
			}
			job.first->write(job.second);
			if (checkMode())
			{
				// I49-S4 check: the recycled image must write the same bytes as a fresh one (old path)
				Image<RFLOAT> fresh;
				fresh() = (*job.first)();
				fresh.setSamplingRateInHeader(job.first->samplingRateX());
				const FileName fn_chk = job.second + ".i49chk.mrc";
				fresh.write(fn_chk);
				std::ifstream a(job.second.c_str(), std::ios::binary), b(fn_chk.c_str(), std::ios::binary);
				std::string sa((std::istreambuf_iterator<char>(a)), std::istreambuf_iterator<char>());
				std::string sb((std::istreambuf_iterator<char>(b)), std::istreambuf_iterator<char>());
				// the MRC label (header bytes 224-1023) carries the write time; compare everything else
				bool same = (sa.size() == sb.size() && sa.size() >= 1024);
				if (same) same = (sa.compare(0, 224, sb, 0, 224) == 0) && (sa.compare(1024, std::string::npos, sb, 1024, std::string::npos) == 0);
				std::fprintf(stderr, "I49_WRITER_CHECK %s bytes=%zu identical_except_label=%d\n", job.second.c_str(), sa.size(), (int)same);
				std::remove(fn_chk.c_str());
			}
			{
				std::lock_guard<std::mutex> g(mu);
				busy--;
				if (poolOn() && pool.size() < 2) { pool.push_back(job.first); job.first = NULL; }
			}
			delete job.first;
			cv_done.notify_all();
		}
	}
	// An image to fill and push: a recycled one when available (same-shape copies then skip the allocation and
	// its page faults; MultidimArray::operator= keeps the buffer when the shape matches), else a new one.
	Image<RFLOAT> *acquire()
	{
		std::lock_guard<std::mutex> g(mu);
		if (pool.empty()) return new Image<RFLOAT>();
		Image<RFLOAT> *p = pool.back(); pool.pop_back();
		return p;
	}
	void push(Image<RFLOAT> *img, const FileName &fn)
	{
		{ std::lock_guard<std::mutex> g(mu); q.emplace_back(img, fn); }
		cv.notify_one();
	}
	void flush()
	{
		std::unique_lock<std::mutex> l(mu);
		cv_done.wait(l, [this] { return q.empty() && busy == 0; });
	}
};
inline Writer &writer() { static Writer w; return w; }
inline bool &asyncScope() { static thread_local bool s = false; return s; }
inline void flush() { if (enabled()) writer().flush(); }
} // namespace i49w

#endif
