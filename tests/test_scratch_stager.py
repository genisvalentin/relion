#!/usr/bin/env python3
"""POL-M09 ScratchMovieStager unit/stress test (ThreadSanitizer).

Compiles src/jaz/single_particle/scratch_stager.cpp with a stub ZIO::makeDir and
exercises: exact copies, look-ahead with two concurrent readers, retention across
passes, keep=0, wrong movie name, unscheduled micrograph, missing source,
destruction while copies are in flight (lost-wakeup regression), eviction of kept
copies latest-needed first under a space cap, tight space with two readers, and
the per-rank default share, each repeated.
"""
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

SRC = Path(__file__).resolve().parents[1]

TEST_CPP = r'''
#include <src/jaz/single_particle/scratch_stager.h>
#include <src/jaz/util/zio.h>
#include <sys/stat.h>
#include <cassert>
#include <cstdio>
#include <fstream>
#include <iostream>
#include <iterator>
#include <thread>
#include <atomic>
#include <set>
#include <dirent.h>

void ZIO::makeDir(const std::string& d) { ::mkdir(d.c_str(), 0755); }

static std::string slurp(const std::string& p)
{
	std::ifstream f(p, std::ios::binary);
	return std::string(std::istreambuf_iterator<char>(f), std::istreambuf_iterator<char>());
}

static int count(const std::string& s, const std::string& key)
{
	const size_t i = s.find(key);
	return i == std::string::npos ? -1 : std::atoi(s.c_str() + i + key.size());
}

static double num(const std::string& s, const std::string& key)
{
	const size_t i = s.find(key);
	return i == std::string::npos ? -1.0 : std::atof(s.c_str() + i + key.size());
}

// basenames of the staged copies currently on scratch ("000003_movie2.tif" -> "movie2.tif")
static std::set<std::string> onScratch(const std::string& dir)
{
	std::set<std::string> out;
	if (DIR* d = ::opendir(dir.c_str()))
	{
		while (dirent* e = ::readdir(d))
		{
			const std::string n = e->d_name;
			if (n.size() > 7 && n[6] == '_' && n.find(".part") == std::string::npos) out.insert(n.substr(7));
		}
		::closedir(d);
	}
	return out;
}

#define CHECK(c) do { if (!(c)) { std::cerr << "FAIL line " << __LINE__ << ": " #c << std::endl; std::exit(1); } } while (0)

int main(int argc, char** argv)
{
	const std::string work = argv[1];
	const int N = 6;
	std::vector<std::string> metas, movies;
	for (int i = 0; i < N; i++)
	{
		movies.push_back(work + "/src/movie" + std::to_string(i) + ".tif");
		metas.push_back(work + "/meta/movie" + std::to_string(i) + ".star");
	}
	const std::string scratch = work + "/scratch";
	ScratchMovieStager::Options o;
	o.dir = scratch; o.ahead = 2; o.keepGb = -1; o.reserveGb = 0;

	for (int rep = 0; rep < 40; rep++)
	{
		// 1. two concurrent readers over one pass, exact bytes
		{
			auto st = std::make_shared<ScratchMovieStager>(o, "t" + std::to_string(rep));
			st->setSchedule(metas, false);
			std::atomic<int> next(0);
			auto reader = [&]() {
				for (int i; (i = next++) < N; )
				{
					std::string path;
					auto lease = st->acquire(metas[i], movies[i], path);
					CHECK(lease && path != movies[i]);
					CHECK(slurp(path) == slurp(movies[i]));
				}
			};
			std::thread a(reader), b(reader);
			a.join(); b.join();
			const std::string s = st->summary();
			CHECK(count(s, "staged ") == N && count(s, "scratch hits ") == N);
		}
		// 2. retention: second pass re-uses every copy
		{
			auto st = std::make_shared<ScratchMovieStager>(o, "r" + std::to_string(rep));
			st->setSchedule(metas, true);
			for (int i = 0; i < N; i++) { std::string p; auto l = st->acquire(metas[i], movies[i], p); CHECK(l); }
			st->setSchedule(metas, false);
			for (int i = 0; i < N; i++) { std::string p; auto l = st->acquire(metas[i], movies[i], p); CHECK(l); CHECK(slurp(p) == slurp(movies[i])); }
			const std::string s = st->summary();
			CHECK(count(s, "staged ") == N && count(s, "scratch hits ") == 2 * N);
		}
		// 3. keep 0: second pass copies again
		{
			ScratchMovieStager::Options k = o; k.keepGb = 0;
			auto st = std::make_shared<ScratchMovieStager>(k, "k" + std::to_string(rep));
			st->setSchedule(metas, true);
			for (int i = 0; i < N; i++) { std::string p; auto l = st->acquire(metas[i], movies[i], p); CHECK(l); }
			st->setSchedule(metas, false);
			for (int i = 0; i < N; i++) { std::string p; auto l = st->acquire(metas[i], movies[i], p); CHECK(l); }
			CHECK(count(st->summary(), "staged ") == 2 * N);
		}
		// 4-6. wrong movie name, unscheduled, missing source: direct reads, no hang
		{
			auto st = std::make_shared<ScratchMovieStager>(o, "d" + std::to_string(rep));
			std::vector<std::string> sched = {metas[0], work + "/meta/missing.star"};
			st->setSchedule(sched, false);
			std::string p;
			auto l0 = st->acquire(metas[0], movies[1], p);
			CHECK(!l0 && p == movies[1]);
			auto l1 = st->acquire(metas[2], movies[2], p);
			CHECK(!l1 && p == movies[2]);
			auto l2 = st->acquire(sched[1], "/nonexistent.tif", p);
			CHECK(!l2 && p == "/nonexistent.tif");
		}
		// 7. destroy with copies queued/in flight; a lease outliving the owner
		{
			std::shared_ptr<void> held;
			std::string p;
			{
				ScratchMovieStager::Options b = o; b.ahead = N;
				auto st = std::make_shared<ScratchMovieStager>(b, "x" + std::to_string(rep));
				st->setSchedule(metas, true);
				held = st->acquire(metas[0], movies[0], p);
				CHECK(held);
			}
			CHECK(slurp(p) == slurp(movies[0]));
			held.reset();
		}
		// 8. limited space: copies kept for the next pass are evicted latest-needed
		//    first when prefetching needs room; the next pass re-stages exactly those.
		{
			uint64_t mov = 0;
			for (int i = 0; i < N; i++) mov = std::max<uint64_t>(mov, slurp(movies[i]).size());
			ScratchMovieStager::Options c = o; c.maxGb = 5.5 * mov / double(1ull << 30);
			const std::string tag = "c" + std::to_string(rep);
			auto st = std::make_shared<ScratchMovieStager>(c, tag);
			st->setSchedule(metas, true);
			for (int i = 0; i < N; i++) { std::string p; auto l = st->acquire(metas[i], movies[i], p); CHECK(l); }
			std::set<std::string> kept = onScratch(scratch + "/relion_polish_" + tag);
			CHECK(kept.count("movie0.tif") == 1 && kept.count("movie1.tif") == 1);   // earliest needed survive
			CHECK(kept.size() >= 2 && kept.size() < (size_t)N);
			st->setSchedule(metas, false);
			for (int i = 0; i < N; i++)
			{
				std::string p;
				auto l = st->acquire(metas[i], movies[i], p);
				CHECK(l && slurp(p) == slurp(movies[i]));
			}
			const std::string s = st->summary();
			CHECK(count(s, "staged ") == N + N - (int)kept.size());
			CHECK(count(s, "scratch hits ") == 2 * N && count(s, "direct reads ") == 0);
			CHECK(count(s, "evicted ") >= 1);
			CHECK(num(s, "peak ") <= num(s, " of ") + 1e-9);
		}
		// 9. tight space, two concurrent readers, kept copies: no stall, exact bytes,
		//    every read served either from scratch or from the original
		{
			uint64_t mov = 0;
			for (int i = 0; i < N; i++) mov = std::max<uint64_t>(mov, slurp(movies[i]).size());
			ScratchMovieStager::Options c = o; c.maxGb = 2.5 * mov / double(1ull << 30); c.ahead = 3;
			auto st = std::make_shared<ScratchMovieStager>(c, "g" + std::to_string(rep));
			for (int pass = 0; pass < 2; pass++)
			{
				st->setSchedule(metas, pass == 0);
				std::atomic<int> next(0);
				auto reader = [&]() {
					for (int i; (i = next++) < N; )
					{
						std::string path;
						auto lease = st->acquire(metas[i], movies[i], path);
						CHECK(slurp(path) == slurp(movies[i]));
						CHECK(lease ? path != movies[i] : path == movies[i]);
					}
				};
				std::thread a(reader), b(reader);
				a.join(); b.join();
			}
			const std::string s = st->summary();
			CHECK(count(s, "scratch hits ") + count(s, "direct reads ") == 2 * N);
			CHECK(num(s, "peak ") <= num(s, " of ") + 1e-9);
		}
		// 10. default capacity is an equal share of the free space per rank on the node
		{
			ScratchMovieStager::Options c = o; c.localRanks = 4;
			auto one = std::make_shared<ScratchMovieStager>(o, "s1_" + std::to_string(rep));
			auto four = std::make_shared<ScratchMovieStager>(c, "s4_" + std::to_string(rep));
			const double ratio = double(four->capacityBytes()) / double(one->capacityBytes());
			CHECK(ratio > 0.2 && ratio < 0.3);
		}
		struct stat sb;
		CHECK(::stat((scratch + "/relion_polish_t" + std::to_string(rep)).c_str(), &sb) != 0);
		CHECK(::stat((scratch + "/relion_polish_x" + std::to_string(rep)).c_str(), &sb) != 0);
	}
	std::cout << "PASS" << std::endl;
	return 0;
}
'''


class ScratchStagerTest(unittest.TestCase):
    def test_stager(self):
        work = Path(tempfile.mkdtemp(prefix='stager-test-'))
        try:
            (work / 'src').mkdir(); (work / 'meta').mkdir(); (work / 'scratch').mkdir()
            for i in range(6):
                movie = work / 'src' / f'movie{i}.tif'
                movie.write_bytes(os.urandom(3 * 1024 * 1024 + 4099 * i))
                (work / 'meta' / f'movie{i}.star').write_text(
                    f'\ndata_general\n\n_rlnImageSizeX 4096\n_rlnMicrographMovieName {movie}\n'
                    f'_rlnMicrographGainName  gain.mrc\n\ndata_global_shift\n\nloop_\n')
            (work / 'test.cpp').write_text(TEST_CPP)
            exe = work / 'test'

            def build_and_run(flags, prefix):
                subprocess.run(['g++', '-std=c++17', '-g', '-pthread'] + flags +
                               ['-I', str(SRC), str(work / 'test.cpp'),
                                str(SRC / 'src/jaz/single_particle/scratch_stager.cpp'), '-o', str(exe)],
                               check=True)
                p = subprocess.run(prefix + [str(exe), str(work)], stdout=subprocess.PIPE,
                                   stderr=subprocess.STDOUT, timeout=600,
                                   env=dict(os.environ, TSAN_OPTIONS='halt_on_error=1'))
                return p.returncode, p.stdout.decode(errors='replace')

            # ThreadSanitizer needs low mmap randomisation; disable ASLR for the run.
            setarch = ['setarch', os.uname().machine, '-R'] if shutil.which('setarch') else []
            rc, out = build_and_run(['-O1', '-fsanitize=thread'], setarch)
            if 'unexpected memory mapping' in out:
                print('ThreadSanitizer unusable on this kernel; running the plain build')
                rc, out = build_and_run(['-O2'], [])
            else:
                print('ThreadSanitizer build')
            p = subprocess.CompletedProcess([], rc)
            self.assertEqual(p.returncode, 0, out[-4000:])
            self.assertIn('PASS', out)
            self.assertNotIn('WARNING: ThreadSanitizer', out)
            self.assertEqual(list((work / 'scratch').iterdir()), [])
        finally:
            shutil.rmtree(work, ignore_errors=True)


if __name__ == '__main__':
    unittest.main()
