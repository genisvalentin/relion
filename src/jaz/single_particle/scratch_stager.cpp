#include "scratch_stager.h"

#include <src/error.h>
#include <src/jaz/util/zio.h>

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <climits>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <fstream>
#include <iostream>
#include <sstream>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <unistd.h>

namespace
{
double seconds(std::chrono::steady_clock::time_point a, std::chrono::steady_clock::time_point b)
{
	return std::chrono::duration<double>(b - a).count();
}

std::string baseName(const std::string& path)
{
	const size_t slash = path.find_last_of('/');
	return slash == std::string::npos ? path : path.substr(slash + 1);
}

uint64_t gib(double g)
{
	return g <= 0.0 ? 0 : static_cast<uint64_t>(g * double(1ull << 30));
}
}

ScratchMovieStager::ScratchMovieStager(const Options& opts, const std::string& tag)
	: opt(opts), stopping(false)
{
	opt.ahead = std::max(1, opt.ahead);
	opt.localRanks = std::max(1, opt.localRanks);
	root = opt.dir;
	while (root.size() > 1 && root.back() == '/') root.pop_back();
	root += "/relion_polish_" + tag;
	ZIO::makeDir(root);

	reserveBytes = gib(std::max(0.0, opt.reserveGb));
	if (opt.maxGb >= 0.0)
	{
		capBytes = gib(opt.maxGb);
	}
	else
	{
		// Equal share of the free space for every rank on the node, so that no
		// rank's kept copies can starve another rank's prefetch.
		const uint64_t free = freeBytes();
		capBytes = free > reserveBytes ? (free - reserveBytes) / opt.localRanks : 0;
	}

	worker = std::thread(&ScratchMovieStager::workerLoop, this);
}

ScratchMovieStager::~ScratchMovieStager()
{
	{
		// under the lock: the worker tests 'stopping' and then waits atomically
		std::lock_guard<std::mutex> lock(mu);
		stopping.store(true);
	}
	cvWork.notify_all();
	cvDone.notify_all();
	if (worker.joinable()) worker.join();

	for (auto& kv : entries)
	{
		if (!kv.second.local.empty())
		{
			::unlink(kv.second.local.c_str());
			::unlink((kv.second.local + ".part").c_str());
		}
	}
	::rmdir(root.c_str());
}

std::string ScratchMovieStager::movieNameFromStar(const std::string& metaFn)
{
	// Same value as Micrograph::getMovieFilename(): the _rlnMicrographMovieName
	// entry of the data_general block. The reader re-checks the exact string.
	std::ifstream in(metaFn);
	std::string line;
	while (std::getline(in, line))
	{
		std::istringstream ls(line);
		std::string label, value;
		if (!(ls >> label)) continue;
		if (label == "_rlnMicrographMovieName" && (ls >> value)) return value;
		if (label.compare(0, 5, "data_") == 0 && label != "data_general") break;
	}
	return "";
}

uint64_t ScratchMovieStager::freeBytes() const
{
	struct statvfs sv;
	if (::statvfs(root.c_str(), &sv) != 0) return 0;
	return static_cast<uint64_t>(sv.f_bavail) * sv.f_frsize;
}

uint64_t ScratchMovieStager::roomBytes() const
{
	const uint64_t free = freeBytes();
	const uint64_t global = free > reserveBytes ? free - reserveBytes : 0;
	const uint64_t own = capBytes > diskBytes ? capBytes - diskBytes : 0;
	return std::min(global, own);
}

void ScratchMovieStager::setSchedule(const std::vector<std::string>& metaFns, bool retainForNextPass)
{
	std::lock_guard<std::mutex> lock(mu);

	for (auto& kv : entries) kv.second.pos = -1;

	schedule = metaFns;
	for (long i = 0; i < (long)schedule.size(); i++)
	{
		Entry& e = entries[schedule[i]];
		e.metaFn = schedule[i];
		if (e.pos < 0) e.pos = i;
		if (e.state == Failed || e.state == Released) e.state = Pending;
		e.deferredEpoch = -1;
	}

	for (auto it = entries.begin(); it != entries.end(); )
	{
		Entry& e = it->second;
		if (e.pos < 0 && e.leases == 0 && e.waiters == 0 && e.state != Copying)
		{
			dropLocked(e);
			it = entries.erase(it);
		}
		else ++it;
	}

	highest = -1;
	retainPass = retainForNextPass;
	spaceEpoch++;
	cvWork.notify_all();
}

void ScratchMovieStager::ensureAhead(int ahead)
{
	std::lock_guard<std::mutex> lock(mu);
	opt.ahead = std::max(opt.ahead, ahead);
	cvWork.notify_all();
}

std::shared_ptr<void> ScratchMovieStager::acquire(
		const std::string& metaFn, const std::string& movieFn, std::string& readPath)
{
	readPath = movieFn;
	std::unique_lock<std::mutex> lock(mu);

	auto it = entries.find(metaFn);
	if (it == entries.end() || it->second.pos < 0)
	{
		nDirect++;
		return std::shared_ptr<void>();
	}

	Entry& e = it->second;
	highest = std::max(highest, e.pos);
	cvWork.notify_all();

	const auto t0 = std::chrono::steady_clock::now();
	while ((e.state == Pending || e.state == Copying) && !stopping.load())
	{
		e.waiters++;
		cvWork.notify_all();
		cvDone.wait(lock);
		e.waiters--;
	}
	waitSeconds += seconds(t0, std::chrono::steady_clock::now());

	if (e.state != Ready || e.source != movieFn)
	{
		nDirect++;
		return std::shared_ptr<void>();
	}

	e.leases++;
	nHits++;
	readPath = e.local;

	std::shared_ptr<ScratchMovieStager> self = shared_from_this();
	const std::string key = metaFn;
	return std::shared_ptr<void>(static_cast<void*>(this),
		[self, key](void*) { self->release(key); });
}

void ScratchMovieStager::release(const std::string& metaFn)
{
	std::lock_guard<std::mutex> lock(mu);
	auto it = entries.find(metaFn);
	if (it == entries.end()) return;
	Entry& e = it->second;
	if (--e.leases > 0) return;

	// Keep the copy for the next pass. There is no space test here: a kept copy
	// is evicted as soon as prefetching needs its room (makeRoom).
	const uint64_t keep = opt.keepGb < 0 ? UINT64_MAX : gib(opt.keepGb);
	if (retainPass && e.state == Ready && (e.retained || retainedBytes + e.bytes <= keep))
	{
		if (!e.retained)
		{
			e.retained = true;
			retainedBytes += e.bytes;
			nKept++;
		}
	}
	else
	{
		dropLocked(e);
	}
	cvWork.notify_all();
}

void ScratchMovieStager::dropLocked(Entry& e)
{
	if (e.state == Ready && !e.local.empty())
	{
		::unlink(e.local.c_str());
		diskBytes -= std::min(diskBytes, e.bytes);
		spaceEpoch++;
	}
	if (e.retained)
	{
		retainedBytes -= std::min(retainedBytes, e.bytes);
		e.retained = false;
	}
	// A copy dropped before its turn in this pass is staged again later.
	if (e.state == Ready) e.state = (e.pos > highest) ? Pending : Released;
}

ScratchMovieStager::Entry* ScratchMovieStager::nextToStage()
{
	// A reader waiting for a movie goes first.
	Entry* wanted = nullptr;
	for (auto& kv : entries)
	{
		Entry& e = kv.second;
		if (e.state == Pending && e.pos >= 0 && e.waiters > 0 && (!wanted || e.pos < wanted->pos))
		{
			wanted = &e;
		}
	}
	if (wanted) return wanted;

	// Otherwise the first of the next 'ahead' movies that are not on scratch yet.
	// Copies kept from the previous pass do not use up the look-ahead.
	int missing = 0;
	for (long i = highest + 1; i < (long)schedule.size(); i++)
	{
		auto it = entries.find(schedule[i]);
		if (it == entries.end() || it->second.pos != i) continue;
		Entry& e = it->second;
		if (e.state != Pending && e.state != Copying) continue;
		if (++missing > opt.ahead) break;
		if (e.state == Pending)
		{
			// deferred for lack of space: retry only after space was freed
			return e.deferredEpoch == spaceEpoch ? nullptr : &e;
		}
	}
	return nullptr;
}

bool ScratchMovieStager::makeRoom(Entry& e)
{
	if (roomBytes() >= e.bytes) return true;

	// In the pass that uses the kept copies, wait rather than evict while copies
	// needed before this movie are still on scratch: they are deleted after use,
	// which frees the room without losing a kept copy. A waiting reader cannot wait.
	if (!retainPass && e.waiters == 0)
	{
		for (auto& kv : entries)
		{
			const Entry& r = kv.second;
			if (&r != &e && r.state == Ready && r.pos >= 0 && r.pos < e.pos) return false;
		}
	}

	// Evict kept copies until the new one fits: the one needed latest first,
	// and in the pass that uses them only those needed after this movie.
	while (roomBytes() < e.bytes)
	{
		Entry* victim = nullptr;
		long victimRank = -1;
		for (auto& kv : entries)
		{
			Entry& r = kv.second;
			if (!r.retained || r.leases > 0 || r.state != Ready || &r == &e) continue;
			if (!retainPass && r.pos >= 0 && r.pos <= e.pos) continue;
			const long rank = r.pos < 0 ? LONG_MAX : r.pos;
			if (rank > victimRank)
			{
				victim = &r;
				victimRank = rank;
			}
		}
		if (!victim) return false;
		dropLocked(*victim);
		nEvicted++;
	}
	return true;
}

bool ScratchMovieStager::copyFile(Entry& e, std::string& error)
{
	const std::string part = e.local + ".part";
	const int in = ::open(e.source.c_str(), O_RDONLY);
	if (in < 0)
	{
		error = std::strerror(errno);
		return false;
	}
	::posix_fadvise(in, 0, 0, POSIX_FADV_SEQUENTIAL);

	const int out = ::open(part.c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0600);
	if (out < 0)
	{
		error = std::strerror(errno);
		::close(in);
		return false;
	}

	std::vector<char> buffer(8u << 20);
	uint64_t total = 0;
	bool ok = true;
	while (!stopping.load())
	{
		const ssize_t got = ::read(in, buffer.data(), buffer.size());
		if (got < 0)
		{
			if (errno == EINTR) continue;
			error = std::strerror(errno);
			ok = false;
			break;
		}
		if (got == 0) break;
		for (ssize_t done = 0; done < got; )
		{
			const ssize_t put = ::write(out, buffer.data() + done, got - done);
			if (put < 0)
			{
				if (errno == EINTR) continue;
				error = std::strerror(errno);
				ok = false;
				break;
			}
			done += put;
		}
		if (!ok) break;
		total += got;
	}
	if (stopping.load()) { ok = false; error = "stopped"; }

	// Leave the copy on the scratch disk, not in RAM: freshly written page cache
	// is held in large folios, and libtiff's per-handle mmaps then each map whole
	// folios, inflating the process RSS (seen as up to 4x the movie size with 4
	// decoder handles). After a flush and drop the reader faults it in through
	// normal readahead, like the original file. It also keeps dirty pages out of
	// the job's memory accounting.
	if (ok && ::fdatasync(out) != 0)
	{
		error = std::strerror(errno);
		ok = false;
	}
	if (ok) ::posix_fadvise(out, 0, 0, POSIX_FADV_DONTNEED);

	// The shared-storage pages are not needed again: the reader uses the copy.
	::posix_fadvise(in, 0, 0, POSIX_FADV_DONTNEED);
	::close(in);
	if (::close(out) != 0 && ok)
	{
		error = std::strerror(errno);
		ok = false;
	}
	if (ok && total != e.bytes)
	{
		error = "size changed while copying";
		ok = false;
	}
	if (ok && ::rename(part.c_str(), e.local.c_str()) != 0)
	{
		error = std::strerror(errno);
		ok = false;
	}
	if (!ok) ::unlink(part.c_str());
	return ok;
}

void ScratchMovieStager::workerLoop()
{
	std::unique_lock<std::mutex> lock(mu);

	while (!stopping.load())
	{
		Entry* next = nextToStage();
		if (!next)
		{
			cvWork.wait(lock);
			continue;
		}

		Entry& e = *next;
		e.state = Copying;
		const std::string metaFn = e.metaFn;
		lock.unlock();

		std::string source = movieNameFromStar(metaFn), error;
		struct stat st;
		const bool stageable = !source.empty() && source.find_first_of("@:") == std::string::npos &&
		                       ::stat(source.c_str(), &st) == 0 && S_ISREG(st.st_mode);

		lock.lock();
		e.source = source;
		bool ok = false;
		if (!stageable)
		{
			error = "not a plain movie file";
		}
		else
		{
			e.bytes = st.st_size;
			if (e.local.empty())
			{
				char prefix[32];
				std::snprintf(prefix, sizeof(prefix), "%06ld_", counter++);
				e.local = root + "/" + prefix + baseName(source);
			}

			if (!makeRoom(e))
			{
				// Wait for space if copies of ours will be freed as the readers move
				// on, unless a reader is already waiting for this movie (it then
				// reads the original instead of stalling).
				if (e.waiters == 0 && diskBytes > 0 && !stopping.load())
				{
					e.state = Pending;
					e.deferredEpoch = spaceEpoch;
					nDeferred++;
					continue;
				}
				error = "insufficient scratch space";
			}
			else
			{
				diskBytes += e.bytes;
				peakDisk = std::max(peakDisk, diskBytes);
				lock.unlock();
				const auto t0 = std::chrono::steady_clock::now();
				ok = copyFile(e, error);
				const double dt = seconds(t0, std::chrono::steady_clock::now());
				lock.lock();
				if (ok)
				{
					nStaged++;
					bytesStaged += e.bytes;
					copySeconds += dt;
				}
				else
				{
					diskBytes -= std::min(diskBytes, e.bytes);
					spaceEpoch++;
				}
			}
		}

		e.state = ok ? Ready : Failed;
		if (ok && e.pos < 0 && e.leases == 0 && e.waiters == 0)
		{
			dropLocked(e);   // schedule changed while copying
		}
		if (!ok)
		{
			nFailed++;
			if (nFailed <= 3)
			{
				std::cerr << " - POL-M09 scratch: not staging " << (source.empty() ? metaFn : source)
				          << " (" << error << "); reading it from its original location." << std::endl;
			}
		}
		cvDone.notify_all();
	}
}

std::string ScratchMovieStager::summary() const
{
	std::lock_guard<std::mutex> lock(mu);
	std::ostringstream s;
	s.setf(std::ios::fixed);
	s.precision(2);
	const double G = double(1ull << 30);
	s << "staged " << nStaged << " movies (" << bytesStaged / G << " GiB";
	if (copySeconds > 0) s << ", " << bytesStaged / copySeconds / 1e6 << " MB/s";
	s << "), scratch hits " << nHits << ", direct reads " << nDirect
	  << ", not staged " << nFailed << ", kept " << nKept << ", evicted " << nEvicted
	  << ", deferred " << nDeferred << ", peak " << peakDisk / G << " of " << capBytes / G
	  << " GiB, reader wait " << waitSeconds << " s";
	return s.str();
}
