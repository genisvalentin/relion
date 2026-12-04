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

namespace i49w {
inline bool enabled()
{
	static const bool on = [] { const char *e = std::getenv("RELION_I49_ASYNCWRITE"); return !(e != NULL && e[0] == '0'); }();
	return on;
}
struct Writer {
	std::mutex mu;
	std::condition_variable cv, cv_done;
	std::deque<std::pair<Image<RFLOAT> *, FileName> > q;
	bool stop = false;
	int busy = 0;
	std::thread th;
	Writer() { th = std::thread([this] { run(); }); }
	~Writer()
	{
		{ std::lock_guard<std::mutex> g(mu); stop = true; }
		cv.notify_all();
		if (th.joinable()) th.join();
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
			delete job.first;
			{ std::lock_guard<std::mutex> g(mu); busy--; }
			cv_done.notify_all();
		}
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
