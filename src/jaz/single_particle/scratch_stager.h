#ifndef SCRATCH_STAGER_H
#define SCRATCH_STAGER_H

// POL-M09: NEON-style movie prefetch adapted to node-local scratch.
//
// NEON reads the next movie into RAM one micrograph ahead (and disables this
// under --sbs). Here a background thread copies upcoming movies from shared
// storage to a node-local scratch directory, so the slow network read
// overlaps with fitting/recombination and every later (per-frame) access is
// local. Copies needed again in the next pass (fitting -> recombination) are
// retained within a disk budget, so each such movie is read from shared
// storage once. Process RSS is unchanged (file copy through an 8 MiB buffer).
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
			int ahead = 2;             // movies to stage beyond the latest one in use
			double keepGb = -1.0;      // retained copies for the next pass (-1: up to the reserve)
			double reserveGb = 10.0;   // never let free scratch space drop below this
		};

		ScratchMovieStager(const Options& opts, const std::string& tag);
		~ScratchMovieStager();

		ScratchMovieStager(const ScratchMovieStager&) = delete;
		ScratchMovieStager& operator=(const ScratchMovieStager&) = delete;

		// Upcoming micrographs (metadata STAR names) for this rank, in processing order.
		// retainForNextPass: keep finished copies (budget permitting) for a later pass.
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
		};

		void workerLoop();
		bool copyFile(Entry& e, std::string& error);
		void release(const std::string& metaFn);
		void dropLocked(Entry& e);
		uint64_t freeBytes() const;
		static std::string movieNameFromStar(const std::string& metaFn);

		Options opt;
		std::string root;
		mutable std::mutex mu;
		std::condition_variable cvWork, cvDone;
		std::thread worker;
		std::atomic<bool> stopping;

		std::map<std::string, Entry> entries;   // keyed by metadata STAR name
		std::vector<std::string> schedule;
		long highest = -1;                      // highest schedule position acquired
		bool retainPass = false;
		uint64_t retainedBytes = 0;
		long counter = 0;

		// statistics
		long nStaged = 0, nHits = 0, nDirect = 0, nFailed = 0;
		uint64_t bytesStaged = 0;
		double copySeconds = 0.0, waitSeconds = 0.0;
};

#endif
