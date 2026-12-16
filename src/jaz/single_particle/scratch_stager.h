#ifndef SCRATCH_STAGER_H
#define SCRATCH_STAGER_H

// POL-M09/M10: NEON-style movie prefetch adapted to node-local scratch.
//
// NEON reads the next movie into RAM one micrograph ahead (and disables this
// under --sbs). Here a background thread copies upcoming movies from shared
// storage to a node-local scratch directory, so the slow network read
// overlaps with fitting/recombination and every later (per-frame) access is
// local. Copies needed again in the next pass (fitting -> recombination) are
// kept as long as space allows; when prefetching needs room, kept copies are
// evicted in order of latest next use. Process RSS is unchanged (file copy
// through an 8 MiB buffer, flushed and dropped from the page cache).
// Readers only ever get a byte-identical copy of the exact file they asked
// for; anything else falls back to the original path.

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <map>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

class ScratchMovieStager : public std::enable_shared_from_this<ScratchMovieStager>
{
	public:

		struct Options
		{
			std::string dir;           // parent scratch directory (must exist or be creatable)
			int ahead = 2;             // missing movies kept in flight beyond the one in use
			double keepGb = -1.0;      // copies kept for the next pass (-1: as many as space allows)
			double reserveGb = 10.0;   // never let free scratch space drop below this
			double maxGb = -1.0;       // this rank's scratch use (-1: equal share of the free space)
			int localRanks = 1;        // ranks sharing the node (and its scratch disk)
		};

		ScratchMovieStager(const Options& opts, const std::string& tag);
		~ScratchMovieStager();

		ScratchMovieStager(const ScratchMovieStager&) = delete;
		ScratchMovieStager& operator=(const ScratchMovieStager&) = delete;

		// Upcoming micrographs (metadata STAR names) for this rank, in processing order.
		// retainForNextPass: keep finished copies for a later pass (space permitting).
		void setSchedule(const std::vector<std::string>& metaFns, bool retainForNextPass);

		// Raise the look-ahead (e.g. to K+1 for K concurrent micrograph workers).
		void ensureAhead(int ahead);

		// Called once per micrograph by a reader. Sets readPath to the staged copy
		// (waiting for an in-flight or queued copy) or to movieFn when unavailable.
		// The copy stays valid while the returned lease is held.
		std::shared_ptr<void> acquire(const std::string& metaFn, const std::string& movieFn,
		                              std::string& readPath);

		std::string summary() const;
		const std::string& directory() const { return root; }
		uint64_t capacityBytes() const { return capBytes; }

	private:

		enum State { Pending, Copying, Ready, Released, Failed };

		struct Entry
		{
			std::string metaFn, source, local;
			uint64_t bytes = 0;
			long pos = -1;        // position in the current schedule, -1 if not scheduled
			State state = Pending;
			int leases = 0;
			int waiters = 0;
			bool retained = false;
			long deferredEpoch = -1;   // space epoch at which staging was deferred
		};

		void workerLoop();
		Entry* nextToStage();
		bool makeRoom(Entry& e);
		bool copyFile(Entry& e, std::string& error);
		void release(const std::string& metaFn);
		void dropLocked(Entry& e);
		uint64_t freeBytes() const;
		uint64_t roomBytes() const;
		static std::string movieNameFromStar(const std::string& metaFn);

		Options opt;
		std::string root;
		uint64_t capBytes = 0, reserveBytes = 0;
		mutable std::mutex mu;
		std::condition_variable cvWork, cvDone;
		std::thread worker;
		std::atomic<bool> stopping;

		std::map<std::string, Entry> entries;   // keyed by metadata STAR name
		std::vector<std::string> schedule;
		long highest = -1;                      // highest schedule position acquired
		bool retainPass = false;
		uint64_t retainedBytes = 0, diskBytes = 0;
		long counter = 0, spaceEpoch = 0;

		// statistics
		long nStaged = 0, nHits = 0, nDirect = 0, nFailed = 0, nKept = 0, nEvicted = 0, nDeferred = 0;
		uint64_t bytesStaged = 0, peakDisk = 0;
		double copySeconds = 0.0, waitSeconds = 0.0;
};

#endif
