/***************************************************************************
 *
 * Author: "Jasenko Zivanov"
 * MRC Laboratory of Molecular Biology
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * This complete copyright notice must be included in any revised version of the
 * source code. Additional authorship citations may be added, but existing
 * author citations must be preserved.
 ***************************************************************************/

#include "motion_estimator.h"
#include "motion_helper.h"
#include "gp_motion_fit.h"
#include "motion_refiner.h"
#include "m11_fit_timers.h"
#include "m11_fit_loader.h"
#include "m11_fit_kernels.h"
#include "m11_affinity.h"

#include <src/jaz/single_particle/micrograph_handler.h>
#include <src/jaz/single_particle/scratch_stager.h>
#include <src/jaz/single_particle/obs_model.h>
#include <src/jaz/single_particle/reference_map.h>
#include <src/jaz/single_particle/damage_helper.h>
#include <src/jaz/single_particle/img_proc/filter_helper.h>
#include <src/jaz/single_particle/fsc_helper.h>
#include <src/jaz/single_particle/stack_helper.h>
#include <src/jaz/single_particle/img_proc/image_op.h>
#include <src/jaz/single_particle/image_log.h>

#include <src/jaz/optimization/lbfgs.h>
#include <src/jaz/util/zio.h>

#include <atomic>
#include <cstdlib>
#include <memory>
#include <exception>
#include <mutex>
#include <system_error>
#include <thread>
#include <omp.h>
#include <sys/resource.h>

using namespace gravis;

MotionEstimator::MotionEstimator()
	:   paramsRead(false), ready(false),
	    mg_workers(1), cc_crop_radius(0), local_mpi_ranks(1), local_mpi_rank(0), mg_bind("auto")
{
}

void MotionEstimator::read(IOParser& parser, int argc, char *argv[])
{
	parser.addSection("Motion fit options (basic)");

	dosePerFrame = textToDouble(parser.getOption("--fdose", "Electron dose per frame (in e^-/A^2)", "-1"));
	sig_vel = textToDouble(parser.getOption("--s_vel", "Velocity sigma [Angst/dose]", "0.5"));
	sig_div = textToDouble(parser.getOption("--s_div", "Divergence sigma [Angst]", "5000.0"));
	sig_acc = textToDouble(parser.getOption("--s_acc", "Acceleration sigma [Angst/dose]", "2.0"));

	paramsFn = parser.getOption("--params_file", "File containing s_vel, s_div and s_acc (overrides command line parameters)", "");
	group = textToInteger(parser.getOption("--only_group", "Only align micrographs containing particles from this optics group (negative means off)", "-1")) - 1;
	all_groups = group < 0;

	diag = parser.checkOption("--diag", "Write out diagnostic data");

	parser.addSection("Motion fit options (advanced)");

	cc_pad = textToDouble(parser.getOption("--cc_pad", "Cross-correlation Fourier-padding", "1.0"));

	dmga = textToDouble(parser.getOption("--dmg_a", "Damage model, parameter a", " 3.40"));
	dmgb = textToDouble(parser.getOption("--dmg_b", "                        b", "-1.06"));
	dmgc = textToDouble(parser.getOption("--dmg_c", "                        c", "-0.54"));

	maxIters = textToInteger(parser.getOption("--max_iters", "Maximum number of iterations", "10000"));
	optEps = textToDouble(parser.getOption("--eps", "Terminate optimization after gradient length falls below this value", "1e-5"));

	no_whitening = parser.checkOption("--no_whiten", "Do not whiten the noise spectrum");
	unregGlob = parser.checkOption("--unreg_glob", "Do not regularize global component of motion");
	globOff = parser.checkOption("--glob_off", "Compute initial per-particle offsets");
	globOffMax = textToInteger(parser.getOption("--glob_off_max", "Maximum per-particle offset range [Pixels]", "10"));
	params_scaled_by_dose = !parser.checkOption("--absolute_params", "Do not scale input motion parameters by dose");

	debugOpt = parser.checkOption("--debug_opt", "Write optimization debugging info");

	global_init = parser.checkOption("--gi", "Initialize with global trajectories instead of loading them from metadata file");
	expKer = !parser.checkOption("--sq_exp_ker", "Use a square-exponential kernel instead of an exponential one");
	maxEDs = textToInteger(parser.getOption("--max_ed", "Maximum number of eigendeformations", "-1"));

	cutoffOut = parser.checkOption("--out_cut", "Do not consider frequencies beyond the 0.143-FSC threshold for alignment");
	mg_workers = textToInteger(parser.getOption("--mg_workers", "Concurrent micrograph worker pools per rank (0 = auto, 1 = off)", "1"));
	mg_bind = parser.getOption("--mg_bind", "Bind concurrent micrograph workers: auto (to one socket each, homogeneous multi-socket nodes only), cores (disjoint whole cores, any node), off", "auto");
	cc_crop_radius = textToInteger(parser.getOption("--cc_crop_radius", "Half-width [px] of cropped correlation maps around initial tracks (0 = full, -1 = auto: 64 on the fast path, full otherwise)", "-1"));

	paramsRead = true;
}

void MotionEstimator::init(
		int verb, int fc, int nr_omp_threads,
		bool debug, std::string outPath,
		ReferenceMap* reference,
		ObservationModel* obsModel,
		MicrographHandler* micrographHandler)
{
	if (!paramsRead)
	{
		REPORT_ERROR("ERROR: MotionEstimator::init: MotionEstimator has not read its cmd-line parameters.");
	}

	this->verb = verb;
	obsModel->getBoxSizes(s, sh);
	this->fc = fc;
	this->nr_omp_threads = nr_omp_threads;
	this->debug = debug;
	this->outPath = outPath;
	this->reference = reference;
	this->obsModel = obsModel;
	this->micrographHandler = micrographHandler;
	angpix = obsModel->getPixelSizes();

	s_ref = reference->s;
	sh_ref = s_ref/2 + 1;
	angpix_ref = reference->angpix;

	if (!global_init && micrographHandler->corrMicFn == "")
	{
		if (verb > 0)
		{
			std::cerr << " - Warning: in the absence of a corrected_micrographs.star file"
			          << " (--corr_mic), global paths are used for initialization." << std::endl;
		}

		global_init = true;
	}

	if (verb > 0 && cutoffOut)
	{
		std::cout << " + maximum frequency to consider: "
		          << (s_ref * angpix_ref)/(RFLOAT)reference->k_out << " A (" << reference->k_out << " ref. px)"
		          << std::endl;
	}

	if (paramsFn != "")
	{
		if (verb > 0)
		{
			std::cout << " + using parameters from: " << paramsFn << std::endl;
		}

		std::ifstream ifs(paramsFn);

		if (ifs.fail())
		{
			REPORT_ERROR("Unable to read " + paramsFn);
		}

		ifs >> sig_vel;
		ifs >> sig_div;
		ifs >> sig_acc;

		if (verb > 0)
		{
			std::cout << "   s_vel: " << sig_vel << ", s_div: " << sig_div
					  << ", s_acc: " << sig_acc << std::endl;
		}
	}

	if (debug) std::cout << "computing damage weights..." << std::endl;

	damageWeights.resize(obsModel->numberOfOpticsGroups());

	for (int g = 0; g < obsModel->numberOfOpticsGroups(); g++)
	{
		damageWeights[g] = computeDamageWeights(g);

		// @TODO: make filter flank width (around FSC=.143) a parameter (and greater than 3 pixels)
		for (int f = 0; f < fc; f++)
		{
			damageWeights[g][f].data.xinit = 0;
			damageWeights[g][f].data.yinit = 0;

			if (cutoffOut)
			{
				double conv_fact = (s[g] * angpix[g]) / (s_ref * angpix_ref);

				damageWeights[g][f] = FilterHelper::raisedCosEnvFreq2D(
					damageWeights[g][f],
					conv_fact * (reference->k_out - 1),
					conv_fact * (reference->k_out + 1));
			}
		}
	}

	ready = true;
}

void MotionEstimator::process(
		const std::vector<MetaDataTable>& mdts, long g_start, long g_end, bool do_update_FCC)
{
	if (!ready)
	{
		REPORT_ERROR("ERROR: MotionEstimator::process: MotionEstimator not initialized.");
	}

	int barstep = 1;
	int my_nr_micrographs = g_end - g_start + 1;
	if (my_nr_micrographs <= 0) return;

	int reqWorkers = mg_workers;
	if (const char* envW = std::getenv("RELION_POL_MG_WORKERS"))
	{
		if (envW[0] != '\0') reqWorkers = std::atoi(envW);
	}
	if (reqWorkers <= 0)
	{
		if (local_mpi_ranks <= 1 && nr_omp_threads >= 8)
		{
			reqWorkers = (nr_omp_threads >= 20) ? 4 : 2;
		}
		else
		{
			reqWorkers = 1;
		}
	}
	int activeWorkers = reqWorkers;
	// POL-M11: the stock rand()/rnd_gaus() defect repair (RELION_M11_STOCK_RNG=1,
	// the bitwise-reference mode) is process-global state in stock movie order:
	// it requires one micrograph worker
	{
		const char* sr = std::getenv("RELION_M11_STOCK_RNG");
		if (sr && std::string(sr) == "1" && activeWorkers > 1)
		{
			if (verb > 0)
			{
				std::cout << " + POL-M11: RELION_M11_STOCK_RNG=1 needs stock movie order; using 1 micrograph worker." << std::endl;
			}
			activeWorkers = 1;
		}
	}
	if (activeWorkers > my_nr_micrographs) activeWorkers = my_nr_micrographs;
	if (activeWorkers > nr_omp_threads) activeWorkers = nr_omp_threads;
	if (activeWorkers < 1) activeWorkers = 1;
	const int workerThreads = std::max(1, nr_omp_threads / activeWorkers);
	if (micrographHandler->stager && activeWorkers > 1)
	{
		// one staged movie per concurrent worker, plus one ahead
		micrographHandler->stager->ensureAhead(activeWorkers + 1);
	}

	// POL-M11: socket/core placement of the concurrent workers (threads only;
	// results do not depend on it)
	std::vector<m11::WorkerPlace> placement;
	std::string placeNote = "off";
	{
		std::string bindMode = mg_bind;
		if (const char* e = std::getenv("RELION_POL_MG_BIND"))
		{
			if (e[0] != '\0') bindMode = e;
		}
		const bool bindOff = (bindMode == "off" || bindMode == "0" || bindMode == "none" || bindMode == "false");
		const bool bindForce = (bindMode == "cores" || bindMode == "force");
		if (!bindOff && activeWorkers > 1)
		{
			placement = m11::planWorkerPlacement(activeWorkers, workerThreads,
			                                     local_mpi_ranks, local_mpi_rank, bindForce, placeNote);
		}
	}

	int reqCropRadius = cc_crop_radius;
	if (const char* envC = std::getenv("RELION_POL_CC_CROP_RADIUS"))
	{
		if (envC[0] != '\0') reqCropRadius = std::atoi(envC);
	}
	// POL-M11: auto (-1) = 64 px on the fast path, full maps on the exact path
	const bool m11Fast = m11FastSupported();
	const int fastCropRadius = reqCropRadius < 0 ? 64 : reqCropRadius;
	if (reqCropRadius < 0) reqCropRadius = 0;

	if (verb > 0)
	{
		std::cout << " + Performing loop over micrographs ... " << std::endl;
		std::cout << " + POL-M05: mg_workers=" << activeWorkers
		          << " (" << workerThreads << " threads/worker), cc_crop_radius="
		          << (m11Fast ? fastCropRadius : reqCropRadius) << std::endl;
		std::cout << " + POL-M11: " << (m11Fast ? "fast fit path (single-precision transforms)"
		          : (M11FitLoader::enabled() ? "exact fit path" : "stock fit path")) << std::endl;
		if (activeWorkers > 1)
		{
			if (placement.empty())
			{
				std::cout << " + POL-M11: worker placement: none (" << placeNote << ")" << std::endl;
			}
			else
			{
				std::cout << " + POL-M11: worker placement (" << placeNote << "):";
				for (size_t w = 0; w < placement.size(); w++)
				{
					std::cout << " w" << w << "=s" << placement[w].socket << ":" << placement[w].cores
					          << "c[" << m11::cpuListString(placement[w].cpus) << "]";
				}
				std::cout << std::endl;
			}
		}
		if (micrographHandler->saveMem)
		{
			std::cout << " + POL-M05: streaming fitting frames" << std::endl;
		}
		if (!debug) init_progress_bar(my_nr_micrographs);
	}

	m11::fitStats().reset();
	const auto m11Loop0 = std::chrono::steady_clock::now();
	struct rusage m11Ru0;
	getrusage(RUSAGE_SELF, &m11Ru0);
	const double m11Read0 = micrographHandler->timeRead, m11Extract0 = micrographHandler->timeExtract;

	std::atomic<long> next_g(g_start);
	std::atomic<long> nr_done(0);
	std::atomic<int> pctot(0);
	std::mutex io_mutex;

	auto processOne = [&](long g,
	                      MicrographHandler& localHandler,
	                      M11FitLoader& m11Loader,
	                      M11FastObs& m11Obs,
	                      std::vector<ParFourierTransformer>& fts,
	                      std::vector<Image<RFLOAT>>& tables,
	                      std::vector<Image<RFLOAT>>& weights0,
	                      std::vector<Image<RFLOAT>>& weights1,
	                      FileName& prevdir)
	{
		// Abort through the pipeline_control system
		if (pipeline_control_check_abort_job())
			exit(RELION_EXIT_ABORTED);

		const int pc = mdts[g].numberOfObjects();
		if (pc == 0) return;

		if (debug)
		{
			std::lock_guard<std::mutex> lock(io_mutex);
			std::cout << g << "/" << g_end << " (" << pc << " particles)" << std::endl;
		}

		// optics group representative of this micrograph
		// (only the pixel and box sizes have to be identical)
		// POL-M11: the group of the first particle (stock used group 0 even if
		// absent from this micrograph; identical whenever all groups share
		// box and pixel size)
		const int ogmg = obsModel->getOpticsGroup(mdts[g], 0);

		if (!obsModel->allPixelAndBoxSizesIdentical(mdts[g]))
		{
			std::lock_guard<std::mutex> lock(io_mutex);
			std::cerr << "WARNING: varying pixel or box sizes detected in "
					  << MotionRefiner::getOutputFileNameRoot(outPath, mdts[g])
					  << " - skipping micrograph." << std::endl;

			return;
		}

		if (!all_groups && !obsModel->containsGroup(mdts[g], group)) return;

		// Make sure output directory exists
		FileName newdir = MotionRefiner::getOutputFileNameRoot(outPath, mdts[g]);
		newdir = newdir.beforeLastOf("/");

		if (debug)
		{
			std::string mgName;
			mdts[g].getValue(EMDL_MICROGRAPH_NAME, mgName, 0);

			std::lock_guard<std::mutex> lock(io_mutex);
			std::cout << "    movie = " << mgName << std::endl;
		}

		if (newdir != prevdir)
		{
			std::lock_guard<std::mutex> lock(io_mutex);
			ZIO::makeDir(newdir);
			prevdir = newdir;
		}

		std::vector<d2Vector> positions(pc);
		bool m11LoadFailed = false;

		if (m11Fast)
		{
			std::vector<std::vector<d2Vector>> tracks;
			bool hasNaNs = false;

			const M11FastResult fr = m11FastFit(mdts[g], ogmg, localHandler, m11Loader, m11Obs,
			               workerThreads, fastCropRadius, do_update_FCC,
			               positions, tracks, hasNaNs,
			               tables[0], weights0[0], weights1[0]);
			m11LoadFailed = (fr == M11FastResult::LoadFailed);

			if (fr == M11FastResult::Done)
			{
				pctot.fetch_add(pc, std::memory_order_relaxed);
				std::string fn_root = MotionRefiner::getOutputFileNameRoot(outPath, mdts[g]);

				if (hasNaNs)
				{
					std::lock_guard<std::mutex> lock(io_mutex);
					std::cerr << "NaNs detected in " << fn_root
					          << "! Please inspect this movie." << std::endl;
				}

				{
					m11::Scope m11sWrite(m11::WRITE);
					if (do_update_FCC)
					{
						writeFCC(tables, weights0, weights1, fn_root);

						for (int i = 0; i < (int) tables.size(); i++)
						{
							tables[i].data.initZeros();
							weights0[i].data.initZeros();
							weights1[i].data.initZeros();
						}
					}
					writeTracks(tracks, angpix[ogmg], positions, fn_root, 30.0);
				}
				m11::fitStats().movies.fetch_add(1);
				m11::fitStats().particles.fetch_add(pc);

				long doneNow = nr_done.fetch_add(1) + 1;

				if (!debug && verb > 0 && doneNow % barstep == 0)
				{
					std::lock_guard<std::mutex> lock(io_mutex);
					progress_bar(doneNow);
				}
				return;
			}
		}

		std::vector<std::vector<Image<Complex>>> movie;
		std::vector<std::vector<Image<RFLOAT>>> movieCC;
		std::vector<std::vector<d2Vector>> initialTracks(pc, std::vector<d2Vector>(fc));
		std::vector<d2Vector> globComp(fc);
		std::vector<std::vector<t2Vector<int>>> cropOrigins;
		bool usedCrop = false;
		std::vector<double> sigma2;

		try
		{
			prepMicrographInternal(
				mdts[g], fts, damageWeights[ogmg], ogmg,
				localHandler, (m11LoadFailed ? NULL : &m11Loader), workerThreads, reqCropRadius,
				movie, movieCC, positions, initialTracks, globComp,
				cropOrigins, usedCrop, sigma2);
		}
		catch (RelionError e)
		{
			std::string mgName;
			mdts[g].getValue(EMDL_MICROGRAPH_NAME, mgName, 0);

			std::lock_guard<std::mutex> lock(io_mutex);
			std::cerr << " - Warning: unable to load raw movie frames for " << mgName << ". "
			          << " Possible reasons include lack of the metadata STAR file, "
			          << "the gain reference and/or the movie." << std::endl;

			return;
		}

		pctot.fetch_add(pc, std::memory_order_relaxed);

		const double sig_vel_px = normalizeSigVel(sig_vel, angpix[ogmg]);
		const double sig_acc_px = normalizeSigAcc(sig_acc, angpix[ogmg]);
		const double sig_div_px = normalizeSigDiv(sig_div, angpix[ogmg]);

		std::vector<std::vector<gravis::d2Vector>> tracks;

		if (pc > 1)
		{
			bool oob = false;
			m11::Scope m11sOpt(m11::OPT);
			tracks = optimizeInternal(
				movieCC, initialTracks,
				sig_vel_px, sig_acc_px, sig_div_px,
				positions, globComp, workerThreads,
				usedCrop ? &cropOrigins : NULL, &oob);

			if (usedCrop && oob)
			{
				if (verb > 0)
				{
					std::lock_guard<std::mutex> lock(io_mutex);
					std::cerr << " - POL-M05: cropped CC hit boundary on micrograph " << g
					          << "; retrying with full CC map." << std::endl;
				}
				movieCC.clear();
				movieCC.shrink_to_fit();
				m11Loader.releaseFrames();
				std::lock_guard<std::mutex> retryLock(m11::fullRetryMutex());
				m11::fitStats().retries.fetch_add(1);
				std::vector<Image<Complex>> preds = reference->predictAll(
					mdts[g], *obsModel, ReferenceMap::Own, workerThreads);
				if (!no_whitening)
				{
					#pragma omp parallel for num_threads(workerThreads)
					for (int p = 0; p < pc; p++)
					{
						MotionHelper::noiseNormalize(preds[p], sigma2, preds[p]);
					}
				}
				movieCC = MotionHelper::movieCC(movie, preds, damageWeights[ogmg], cc_pad, workerThreads);
				preds.clear();
				preds.shrink_to_fit();
				tracks = optimizeInternal(
					movieCC, initialTracks,
					sig_vel_px, sig_acc_px, sig_div_px,
					positions, globComp, workerThreads,
					NULL, NULL);
				// release the full maps before the next worker may allocate its own
				movieCC.clear();
				movieCC.shrink_to_fit();
			}
		}
		else
		{
			tracks = initialTracks;
		}

		// B1: release movieCC immediately after optimization, before FCC accumulation.
		movieCC.clear();
		movieCC.shrink_to_fit();
		cropOrigins.clear();
		cropOrigins.shrink_to_fit();

		std::string fn_root = MotionRefiner::getOutputFileNameRoot(outPath, mdts[g]);

		bool hasNaNs = false;

		// find NaNs:
		for (int p = 0; p < pc; p++)
		for (int f = 0; f < fc; f++)
		{
			if (!(tracks[p][f].x == tracks[p][f].x)
			 || !(tracks[p][f].y == tracks[p][f].y))
			{
				tracks[p][f] = d2Vector(0.0, 0.0);
				hasNaNs = true;
			}
		}

		if (hasNaNs)
		{
			std::lock_guard<std::mutex> lock(io_mutex);
			std::cerr << "NaNs detected in " << fn_root
			          << "! Please inspect this movie." << std::endl;
		}

		if (do_update_FCC)
		{
			{
				m11::Scope m11sFcc(m11::FCC);
				if (M11FitLoader::enabled())
				{
					m11::updateFCC(movie, tracks, mdts[g], reference, obsModel,
						s, angpix, s_ref, angpix_ref,
						tables[0], weights0[0], weights1[0], workerThreads);
				}
				else
				{
					updateFCC(movie, tracks, mdts[g], tables, weights0, weights1, workerThreads);
				}
			}
			m11::Scope m11sWrite(m11::WRITE);
			writeFCC(tables, weights0, weights1, fn_root);

			for (int i = 0; i < workerThreads; i++)
			{
				tables[i].data.initZeros();
				weights0[i].data.initZeros();
				weights1[i].data.initZeros();
			}
		}

		{
			m11::Scope m11sWrite(m11::WRITE);
			writeTracks(tracks, angpix[ogmg], positions, fn_root, 30.0);
		}
		m11::fitStats().movies.fetch_add(1);
		m11::fitStats().particles.fetch_add(pc);

		long doneNow = nr_done.fetch_add(1) + 1;

		if (!debug && verb > 0 && doneNow % barstep == 0)
		{
			std::lock_guard<std::mutex> lock(io_mutex);
			progress_bar(doneNow);
		}
	};

	if (activeWorkers == 1)
	{
		std::vector<ParFourierTransformer> fts(workerThreads);
		std::vector<Image<RFLOAT>> tables(workerThreads), weights0(workerThreads), weights1(workerThreads);
		if (do_update_FCC)
		{
			for (int i = 0; i < workerThreads; i++)
			{
				FscHelper::initFscTable(sh_ref, fc, tables[i], weights0[i], weights1[i]);
			}
		}
		FileName prevdir = "";
		M11FitLoader m11Loader;
		M11FastObs m11Obs;
		for (long g = g_start; g <= g_end; g++)
		{
			processOne(g, *micrographHandler, m11Loader, m11Obs, fts, tables, weights0, weights1, prevdir);
		}
	}
	else
	{
		// Launch each concurrent micrograph worker as its own std::thread so
		// its inner OpenMP regions execute at level 1 with a persistent
		// thread pool (avoiding libgomp nested level-2 pthread_create churn).
		// An exception escaping a std::thread calls std::terminate (the rank
		// aborts without RELION's report or MPI_Abort): capture the first one,
		// stop handing out micrographs, join, and rethrow on this thread.
		std::exception_ptr workerError;
		std::mutex errorMutex;
		auto recordError = [&](std::exception_ptr e)
		{
			{
				std::lock_guard<std::mutex> lock(errorMutex);
				if (!workerError) workerError = e;
			}
			next_g.store(g_end + 1);
		};

		std::vector<std::thread> workers;
		workers.reserve(activeWorkers);
		for (int w = 0; w < activeWorkers; w++)
		{
			try
			{
				workers.emplace_back([&, w]()
				{
					try
					{
						// bind before this thread starts its OpenMP team and
						// allocates (first touch) its private buffers
						if (w < (int) placement.size())
						{
							m11::bindThisThread(placement[w].cpus);
						}
						MicrographHandler localHandler = *micrographHandler;
						std::vector<ParFourierTransformer> fts(workerThreads);
						std::vector<Image<RFLOAT>> tables(workerThreads), weights0(workerThreads), weights1(workerThreads);
						if (do_update_FCC)
						{
							for (int i = 0; i < workerThreads; i++)
							{
								FscHelper::initFscTable(sh_ref, fc, tables[i], weights0[i], weights1[i]);
							}
						}
						FileName prevdir = "";
						M11FitLoader m11Loader;
						M11FastObs m11Obs;

						while (true)
						{
							long g = next_g.fetch_add(1);
							if (g > g_end) break;
							processOne(g, localHandler, m11Loader, m11Obs, fts, tables, weights0, weights1, prevdir);
						}
					}
					catch (const RelionError&)
					{
						recordError(std::current_exception());
					}
					catch (const std::exception& e)
					{
						recordError(std::make_exception_ptr(RelionError(
							std::string("POL-M05 micrograph worker failed: ") + e.what(), __FILE__, __LINE__)));
					}
					catch (...)
					{
						recordError(std::make_exception_ptr(RelionError(
							"POL-M05 micrograph worker failed with an unknown exception", __FILE__, __LINE__)));
					}
				});
			}
			catch (const std::system_error& e)
			{
				recordError(std::make_exception_ptr(RelionError(
					std::string("POL-M05: unable to start micrograph worker: ") + e.what(), __FILE__, __LINE__)));
				break;
			}
		}
		for (auto& t : workers) t.join();
		if (workerError) std::rethrow_exception(workerError);
	}

	if (!debug && verb > 0)
	{
		progress_bar(my_nr_micrographs);
	}

	if (verb > 0)
	{
		m11::FitStats& st = m11::fitStats();
		st.add(m11::DECODE, micrographHandler->timeRead - m11Read0);
		st.add(m11::EXTRACT, micrographHandler->timeExtract - m11Extract0);
		const double wall = std::chrono::duration<double>(std::chrono::steady_clock::now() - m11Loop0).count();
		const long long nm = std::max(1LL, st.movies.load());
		struct rusage m11Ru1;
		getrusage(RUSAGE_SELF, &m11Ru1);
		const double cpu = (m11Ru1.ru_utime.tv_sec - m11Ru0.ru_utime.tv_sec) + 1e-6 * (m11Ru1.ru_utime.tv_usec - m11Ru0.ru_utime.tv_usec)
		                 + (m11Ru1.ru_stime.tv_sec - m11Ru0.ru_stime.tv_sec) + 1e-6 * (m11Ru1.ru_stime.tv_usec - m11Ru0.ru_stime.tv_usec);
		std::printf(" + M11 fit loop: %lld movies, %lld particles, wall %.2f s (%.2f s/movie), cpu %.1f s/movie, L-BFGS evals %lld, full-CC retries %lld\n",
		            st.movies.load(), st.particles.load(), wall, wall / nm, cpu / nm, st.evals.load(), st.retries.load());
		std::printf(" + M11 fit phases [s/movie, summed over workers]:");
		for (int i = 0; i < m11::NPHASE; i++) std::printf(" %s %.3f", m11::phaseName(i), st.sec(i) / nm);
		std::printf("\n");
		std::fflush(stdout);
	}
}


void MotionEstimator::prepMicrograph(
		const MetaDataTable &mdt, std::vector<ParFourierTransformer>& fts,
		const std::vector<Image<RFLOAT>>& dmgWeight,
		int ogmg,
		std::vector<std::vector<Image<Complex>>>& movie,
		std::vector<std::vector<Image<RFLOAT>>>& movieCC,
		std::vector<d2Vector>& positions,
		std::vector<std::vector<d2Vector>>& initialTracks,
		std::vector<d2Vector>& globComp)
{
	std::vector<std::vector<t2Vector<int>>> unusedOrigins;
	bool unusedCrop = false;
	std::vector<double> unusedSigma2;
	prepMicrographInternal(
		mdt, fts, dmgWeight, ogmg,
		*micrographHandler, NULL, nr_omp_threads, 0,
		movie, movieCC, positions, initialTracks, globComp,
		unusedOrigins, unusedCrop, unusedSigma2);
}

void MotionEstimator::prepMicrographInternal(
		const MetaDataTable &mdt, std::vector<ParFourierTransformer>& fts,
		const std::vector<Image<RFLOAT>>& dmgWeight,
		int ogmg,
		MicrographHandler& mh,
		M11FitLoader* m11Loader,
		int nthreads,
		int cropRadius,
		std::vector<std::vector<Image<Complex>>>& movie,
		std::vector<std::vector<Image<RFLOAT>>>& movieCC,
		std::vector<d2Vector>& positions,
		std::vector<std::vector<d2Vector>>& initialTracks,
		std::vector<d2Vector>& globComp,
		std::vector<std::vector<t2Vector<int>>>& cropOrigins,
		bool& usedCrop,
		std::vector<double>& sigma2Out)
{
	const int pc = mdt.numberOfObjects();
	usedCrop = false;
	cropOrigins.clear();
	sigma2Out.clear();

	std::vector<std::vector<d2Vector>> myInitialTracks;
	std::vector<d2Vector> myGlobComp;

	for (int p = 0; p < pc; p++)
	{
		mdt.getValue(EMDL_IMAGE_COORD_X, positions[p].x, p);
		mdt.getValue(EMDL_IMAGE_COORD_Y, positions[p].y, p);
	}

	std::unique_ptr<m11::Scope> m11sLoad(new m11::Scope(m11::LOAD));
	bool m11Loaded = false;
	if (m11Loader != NULL && M11FitLoader::enabled())
	{
		// a failing M11 read falls back to the stock reader below, which then
		// reports/skips the micrograph exactly as stock does
		try
		{
			m11Loaded = m11Loader->load(mdt, mh, s[ogmg], angpix[ogmg], nthreads, movie);
		}
		catch (const RelionError&)
		{
			m11Loaded = false;
			movie.clear();
		}
	}
	if (m11Loaded)
	{
		// POL-M11 fused loader: observations already normalised.
	}
	else if (mh.saveMem)
	{
		// Keep Fourier observations for whitening and the post-fit FCC, but
		// never retain all corrected full-resolution movie frames at once.
		// The single-frame loader also permits particle-parallel extraction
		// and strip-parallel TIFF decoding on this path.
		movie.resize(pc);
		for (int p = 0; p < pc; p++) movie[p].resize(fc);
		for (int f = 0; f < fc; f++)
		{
			std::vector<std::vector<Image<Complex>>> frame =
				mh.loadMovie(mdt, s[ogmg], angpix[ogmg], fts,
					NULL, NULL, -1, mh.firstFrame + f);
			for (int p = 0; p < pc; p++) movie[p][f] = frame[p][0];
		}

		m11sLoad.reset(new m11::Scope(m11::NORM));
		// The multi-frame loader normally performs this normalization after
		// extraction. Keep the same per-particle frame order and scaling.
		#pragma omp parallel for num_threads(nthreads)
		for (int p = 0; p < pc; p++)
		{
			RFLOAT scale2 = StackHelper::computePower(movie[p], false);
			for (int f = 0; f < fc; f++)
				RawImage<Complex>(movie[p][f]) /= s[ogmg] * sqrt(scale2 / fc);
		}
	}
	else
	{
		movie = mh.loadMovie(mdt, s[ogmg], angpix[ogmg], fts);
	}
	m11sLoad.reset();
	{
		m11::Scope m11sTracks(m11::TRACKS);
		mh.loadInitialTracks(mdt, angpix[ogmg], positions, myInitialTracks, unregGlob, myGlobComp);
	}

	std::unique_ptr<m11::Scope> m11sPred(new m11::Scope(m11::PRED));
	std::vector<Image<Complex>> preds = reference->predictAll(
				mdt, *obsModel, ReferenceMap::Own, nthreads);
	m11sPred.reset();

	std::unique_ptr<m11::Scope> m11sWhiten(new m11::Scope(m11::WHITEN));
	const bool m11k = M11FitLoader::enabled();

	if (!no_whitening)
	{
		if (m11k)
		{
			sigma2Out = m11::powerSpectrum(movie, nthreads);
			m11::noiseNormalizeAll(preds, movie, sigma2Out, nthreads);
		}
		else
		{
			sigma2Out = StackHelper::powerSpectrum(movie);

			#pragma omp parallel for num_threads(nthreads)
			for (int p = 0; p < pc; p++)
			{
				MotionHelper::noiseNormalize(preds[p], sigma2Out, preds[p]);

				for (int f = 0; f < fc; f++)
				{
					MotionHelper::noiseNormalize(movie[p][f], sigma2Out, movie[p][f]);
				}
			}
		}
	}

	m11sWhiten.reset();
	std::unique_ptr<m11::Scope> m11sCC(new m11::Scope(m11::CC));
	const int s2 = (int)(cc_pad * s[ogmg]);
	const bool canCrop = (cropRadius > 0)
	                  && !global_init
	                  && (myInitialTracks.size() == (size_t)pc)
	                  && !globOff
	                  && !diag
	                  && (2 * cropRadius + 1 < s2);

	if (m11k)
	{
		movieCC = m11::movieCC(
			movie, preds, dmgWeight, cc_pad, nthreads,
			canCrop ? &myInitialTracks : NULL, canCrop ? &myGlobComp : NULL,
			canCrop ? cropRadius : 0, canCrop ? &cropOrigins : NULL);
		usedCrop = canCrop;
	}
	else if (canCrop)
	{
		movieCC = MotionHelper::movieCCCropped(
			movie, preds, dmgWeight, cc_pad, nthreads,
			myInitialTracks, myGlobComp, cropRadius, cropOrigins);
		usedCrop = true;
	}
	else
	{
		movieCC = MotionHelper::movieCC(movie, preds, dmgWeight, cc_pad, nthreads);
	}
	m11sCC.reset();

	if (global_init || myInitialTracks.size() == 0)
	{
		std::vector<Image<RFLOAT>> ccSum = MotionHelper::addCCs(movieCC);
		std::vector<gravis::d2Vector> globTrack = MotionHelper::getGlobalTrack(ccSum, cc_pad);
		std::vector<gravis::d2Vector> globOffsets;

		if (!globOff)
		{
			globOffsets = std::vector<d2Vector>(pc, d2Vector(0,0));
		}
		else
		{
			std::vector<std::vector<gravis::d2Vector>> initialTracks(pc, globTrack);

			globOffsets = MotionHelper::getGlobalOffsets(
						movieCC, initialTracks, cc_pad, 0.25 * s[ogmg],
						globOffMax, globOffMax, nthreads);
		}

		if (diag)
		{
			ImageLog::write(
				ccSum,
				MotionRefiner::getOutputFileNameRoot(outPath, mdt) + "_CCsum",
				ImageLog::CenterXY);
		}

		myInitialTracks.resize(pc);

		for (int p = 0; p < pc; p++)
		{
			myInitialTracks[p] = std::vector<d2Vector>(fc);

			for (int f = 0; f < fc; f++)
			{
				if (unregGlob)
				{
					myInitialTracks[p][f] = globOffsets[p];
				}
				else
				{
					myInitialTracks[p][f] = globTrack[f] + globOffsets[p];
				}
			}
		}

		myGlobComp = unregGlob? globTrack : std::vector<d2Vector>(fc, d2Vector(0,0));
	}
	else if (globOff)
	{
		std::vector<gravis::d2Vector> globOffsets;

		globOffsets = MotionHelper::getGlobalOffsets(
					movieCC, myInitialTracks, cc_pad, 0.25*s[ogmg], globOffMax, globOffMax, nthreads);

		for (int p = 0; p < pc; p++)
		{
			for (int f = 0; f < fc; f++)
			{
				myInitialTracks[p][f] += globOffsets[p];
			}
		}
	}

	for (int p = 0; p < pc; p++)
	{
		for (int f = 0; f < fc; f++)
		{
			initialTracks[p][f] = myInitialTracks[p][f];
		}
	}

	for (int f = 0; f < fc; f++)
	{
		globComp[f] = myGlobComp[f];
	}
}

std::vector<std::vector<d2Vector>> MotionEstimator::optimize(
		const std::vector<std::vector<Image<double>>>& movieCC,
		const std::vector<std::vector<gravis::d2Vector>>& inTracks,
		double sig_vel_px, double sig_acc_px, double sig_div_px,
		const std::vector<gravis::d2Vector>& positions,
		const std::vector<gravis::d2Vector>& globComp) const
{
	return optimizeInternal(
		movieCC, inTracks,
		sig_vel_px, sig_acc_px, sig_div_px,
		positions, globComp, nr_omp_threads, NULL, NULL);
}

std::vector<std::vector<d2Vector>> MotionEstimator::optimizeInternal(
		const std::vector<std::vector<Image<double>>>& movieCC,
		const std::vector<std::vector<gravis::d2Vector>>& inTracks,
		double sig_vel_px, double sig_acc_px, double sig_div_px,
		const std::vector<gravis::d2Vector>& positions,
		const std::vector<gravis::d2Vector>& globComp,
		int nthreads,
		const std::vector<std::vector<gravis::t2Vector<int>>>* cropOrigins,
		bool* outOfBounds) const
{
	if (outOfBounds) *outOfBounds = false;
	if (maxIters == 0) return inTracks;

	const double eps = 1e-20;

	if (sig_vel_px < eps)
	{
		sig_vel_px = eps;
	}

	if (sig_div_px < eps)
	{
		sig_div_px = eps;
	}

	const int pc = inTracks.size();

	if (pc == 0) return std::vector<std::vector<d2Vector>>(0);

	const int fc = inTracks[0].size();

	GpMotionFit gpmf(movieCC, cc_pad, sig_vel_px, sig_div_px, sig_acc_px,
					 maxEDs, positions, globComp, nthreads, expKer, cropOrigins);

	std::vector<double> initialCoeffs;

	gpmf.posToParams(inTracks, initialCoeffs);

	std::vector<double> optCoeffs = LBFGS::optimize(
				initialCoeffs, gpmf, debugOpt, maxIters, optEps);
	m11::fitStats().evals.fetch_add(gpmf.evaluations());

	if (outOfBounds) *outOfBounds = gpmf.hadCropOutOfBounds();

	std::vector<std::vector<d2Vector>> out(pc, std::vector<d2Vector>(fc));
	gpmf.paramsToPos(optCoeffs, out);

	for (int p = 0; p < pc; p++)
	for (int f = 0; f < fc; f++)
	{
		out[p][f] += globComp[f];
	}

	return out;
}

std::vector<std::vector<d2Vector>> MotionEstimator::optimize(
		const std::vector<std::vector<Image<float>>>& movieCC,
		const std::vector<std::vector<gravis::d2Vector>>& inTracks,
		double sig_vel_px, double sig_acc_px, double sig_div_px,
		const std::vector<gravis::d2Vector>& positions,
		const std::vector<gravis::d2Vector>& globComp) const
{
	const int pc = movieCC.size();
	const int fc = movieCC[0].size();
	const int w = movieCC[0][0].data.xdim;
	const int h = movieCC[0][0].data.ydim;

	std::vector<std::vector<Image<double>>> CCd(pc);

	#pragma omp parallel for num_threads(nr_omp_threads)
	for (int p = 0; p < pc; p++)
	{
		CCd[p].resize(fc);

		for (int f = 0; f < fc; f++)
		{
			CCd[p][f] = Image<double>(w,h);

			for (int y = 0; y < h; y++)
			for (int x = 0; x < w; x++)
			{
				CCd[p][f](y,x) = movieCC[p][f](y,x);
			}
		}
	}

	return optimize(CCd, inTracks, sig_vel_px, sig_acc_px, sig_div_px, positions, globComp);
}

std::vector<Image<RFLOAT>> MotionEstimator::computeDamageWeights(int opticsGroup)
{
	return DamageHelper::damageWeights(
		s[opticsGroup], angpix[opticsGroup], micrographHandler->firstFrame, fc,
		dosePerFrame, dmga, dmgb, dmgc);
}

void MotionEstimator::updateFCC(
		const std::vector<std::vector<Image<Complex>>>& movie,
		const std::vector<std::vector<d2Vector>>& tracks,
		const MetaDataTable& mdt,
		std::vector<Image<RFLOAT>>& tables,
		std::vector<Image<RFLOAT>>& weights0,
		std::vector<Image<RFLOAT>>& weights1,
		int nthreads)
{
	const int pc = mdt.numberOfObjects();
	const int nt = (nthreads > 0) ? nthreads : nr_omp_threads;

	#pragma omp parallel for num_threads(nt)
	for (int p = 0; p < pc; p++)
	{
		int threadnum = omp_get_thread_num();
		const int og = obsModel->getOpticsGroup(mdt, p);

		std::vector<Image<Complex>> obs = movie[p];

		for (int f = 0; f < fc; f++)
		{
			shiftImageInFourierTransform(obs[f](), obs[f](), s[og], -tracks[p][f].x, -tracks[p][f].y);
		}

		Image<Complex> pred = reference->predict(
				mdt, p, *obsModel, ReferenceMap::Opposite);

		const double scale = (s_ref * angpix_ref)/(s[og] * angpix[og]);

		FscHelper::updateFscTable(
			obs, pred, scale,
			tables[threadnum],
			weights0[threadnum], weights1[threadnum]);
	}
}

void MotionEstimator::writeFCC(
		const std::vector<Image<RFLOAT>>& fccData,
		const std::vector<Image<RFLOAT>>& fccWeight0,
		const std::vector<Image<RFLOAT>>& fccWeight1,
		std::string fn_root)
{
	
	Image<RFLOAT> fccDataSum(sh_ref,fc), fccWeight0Sum(sh_ref,fc), fccWeight1Sum(sh_ref,fc);
	fccDataSum.data.initZeros();
	fccWeight0Sum.data.initZeros();
	fccWeight1Sum.data.initZeros();

	for (int i = 0; i < fccData.size(); i++)
	{
		for (int y = 0; y < fc; y++)
		for (int x = 0; x < sh_ref; x++)
		{
			fccDataSum(y,x) += fccData[i](y,x);
			fccWeight0Sum(y,x) += fccWeight0[i](y,x);
			fccWeight1Sum(y,x) += fccWeight1[i](y,x);
		}
	}

	fccDataSum.write(fn_root + "_FCC_cc.mrc");
	fccWeight0Sum.write(fn_root + "_FCC_w0.mrc");
	fccWeight1Sum.write(fn_root + "_FCC_w1.mrc");
}

void MotionEstimator::writeTracks(
		const std::vector<std::vector<d2Vector>>& tracks,
		double angpix_mg,
		const std::vector<d2Vector>& positions,
		std::string fn_root, double visScale)
{
	const int pc = tracks.size();

	if (pc == 0) return;

	const int fc = tracks[0].size();

	MotionHelper::writeTracks(tracks, fn_root + "_tracks.star", angpix_mg);

	// plot EPS graph with all observed and fitted tracks
	std::vector<std::vector<gravis::d2Vector>> visTracks(pc);

	for (int p = 0; p < pc; p++)
	{
		visTracks[p] = std::vector<gravis::d2Vector>(fc);
	}

	std::vector<gravis::d2Vector> globalTrack(fc);

	for (int f = 0; f < fc; f++)
	{
		globalTrack[f] = d2Vector(0,0);

		for (int p = 0; p < pc; p++)
		{
			globalTrack[f] += tracks[p][f];
		}

		globalTrack[f] /= pc;

		for (int p = 0; p < pc; p++)
		{
			visTracks[p][f] = positions[p] + visScale * tracks[p][f];
		}
	}

	// Make a postscript with the tracks
	FileName fn_eps = fn_root + "_tracks.eps";
	CPlot2D *plot2D=new CPlot2D(fn_eps);
	plot2D->SetXAxisSize(600);
	plot2D->SetYAxisSize(600);
	plot2D->SetDrawLegend(false);
	plot2D->SetFlipY(true);

	// Global track in the middle
	CDataSet dataSet;
	dataSet.SetDrawMarker(false);
	dataSet.SetDatasetColor(0.0,0.0,1.0);
	dataSet.SetLineWidth(1.);

	const RFLOAT xcenterMg =  micrographHandler->micrograph_size.x / 2.0;
	const RFLOAT ycenterMg =  micrographHandler->micrograph_size.y / 2.0;

	const RFLOAT xcenterCoord = micrographHandler->movie_angpix * xcenterMg
			/ micrographHandler->coords_angpix;

	const RFLOAT ycenterCoord = micrographHandler->movie_angpix * ycenterMg
			/ micrographHandler->coords_angpix;

	for (int f = 0; f < fc; f++)
	{
		CDataPoint point(xcenterCoord + visScale * globalTrack[f].x,
						 ycenterCoord + visScale * globalTrack[f].y);
		dataSet.AddDataPoint(point);
	}

	plot2D->AddDataSet(dataSet);

	// Mark starting point global track
	CDataSet dataSetStart;
	dataSetStart.SetDrawMarker(true);
	dataSetStart.SetMarkerSize(2);
	dataSetStart.SetDatasetColor(1.0,0.0,0.0);
	CDataPoint point2(
				xcenterCoord + visScale * globalTrack[0].x,
				ycenterCoord + visScale * globalTrack[0].y);
	dataSetStart.AddDataPoint(point2);
	plot2D->AddDataSet(dataSetStart);

	// Now loop over all particles for local tracks
	for (int p = 0; p < pc; p++)
	{
		// Mark start of each track
		CDataSet patch_start;
		patch_start.SetDrawMarker(true);
		patch_start.SetMarkerSize(8);
		patch_start.SetDatasetColor(0.2,0.5,1.0);
		CDataPoint point3(visTracks[p][0].x, visTracks[p][0].y);
		patch_start.AddDataPoint(point3);
		plot2D->AddDataSet(patch_start);
	}

	// Now loop over all particles for local tracks
	for (int p = 0; p < pc; p++)
	{
		CDataSet fit;
		fit.SetDrawMarker(false);
		fit.SetDatasetColor(0.0,0.0,0.0);
		fit.SetLineWidth(0.5);

		for (int f = 0; f < fc; f++)
		{
			CDataPoint point(visTracks[p][f].x, visTracks[p][f].y);
			fit.AddDataPoint(point);
		}
		plot2D->AddDataSet(fit);
	}

	char title[256];
	snprintf(title, 255, "X (in pixels; trajectory scaled by %.0f)", visScale);
	plot2D->SetXAxisTitle(title);
	title[0] = 'Y';
	plot2D->SetYAxisTitle(title);

	plot2D->OutputPostScriptPlot(fn_eps);

	delete plot2D;

	// Compatibility with Jasenko's diagnostic .dat files
	// TONOTDO: remove this
	// Don't! It's the only way to plot tracks on top of each other.
	// We'll probably need this in the future.
	// (e.g. each time there is something wrong with the polynomial tracks)

	if (!diag) return;

	std::ofstream rawOut(fn_root + "_tracks.dat");
	std::ofstream visOut(fn_root + "_visTracks.dat");
	std::ofstream visOut15(fn_root + "_visTracks_first15.dat");

	for (int p = 0; p < pc; p++)
	{
		rawOut << "#particle " << p << std::endl;
		visOut << "#particle " << p << std::endl;
		visOut15 << "#particle " << p << std::endl;

		for (int f = 0; f < fc; f++)
		{
			rawOut << tracks[p][f].x << " " << tracks[p][f].y << std::endl;
			visOut << visTracks[p][f].x << " " << visTracks[p][f].y << std::endl;

			if (f < 15) visOut15 << visTracks[p][f].x << " " << visTracks[p][f].y << std::endl;
		}

		rawOut << std::endl;
		visOut << std::endl;
		visOut15 << std::endl;
	}

	std::ofstream glbOut(fn_root + "_globTrack.dat");

	for (int f = 0; f < fc; f++)
	{
		glbOut << globalTrack[f].x << " " << globalTrack[f].y << std::endl;
	}
}

bool MotionEstimator::isReady()
{
	return ready;
}

double MotionEstimator::getDosePerFrame()
{
	return dosePerFrame;
}

void MotionEstimator::proposeDosePerFrame(double dpf, std::string metaFn, int verb)
{
	if (dosePerFrame < 0)
	{
		if (metaFn == "")
		{
			REPORT_ERROR_STR("ERROR: No electron dose available. Please provide one "
							 << "through the command line (--fdose).");
		}
		else
		{
			dosePerFrame = dpf;

			if (verb > 0)
			{
				std::cout << " + Using dose per frame from " << metaFn << ": "
						  << dosePerFrame << " e/A^2" << std::endl;
			}
		}
	}
	else
	{
		if (verb > 0)
		{
			std::cout << " + Using dose per frame from cmd. line: "
					  << dosePerFrame << " e/A^2" << std::endl;
		}
	}
}

double MotionEstimator::getCCPad()
{
	return cc_pad;
}

std::vector<bool> MotionEstimator::findUnfinishedJobs(
		const std::vector<MetaDataTable> &mdts, std::string path)
{
	const int gc = mdts.size();

	std::vector<bool> out(gc);

	for (int g = 0; g < gc; g++)
	{
		std::string fn_root = MotionRefiner::getOutputFileNameRoot(path, mdts[g]);

		out[g] = !isJobFinished(fn_root);
	}

	return out;
}

double MotionEstimator::normalizeSigVel(double sig_vel, double angpix)
{
	return params_scaled_by_dose? dosePerFrame * sig_vel / angpix : sig_vel / angpix;
}

double MotionEstimator::normalizeSigDiv(double sig_div, double angpix)
{
	return sig_div / micrographHandler->coords_angpix;
}

double MotionEstimator::normalizeSigAcc(double sig_acc, double angpix)
{
	return params_scaled_by_dose? dosePerFrame * sig_acc / angpix : sig_acc / angpix;
}

int MotionEstimator::getVerbosity()
{
	return verb;
}

void MotionEstimator::setVerbosity(int v)
{
	verb = v;
}

bool MotionEstimator::isJobFinished(std::string filenameRoot)
{
	return exists(filenameRoot+"_tracks.star")
			&& exists(filenameRoot+"_FCC_cc.mrc")
			&& exists(filenameRoot+"_FCC_w0.mrc")
			&& exists(filenameRoot+"_FCC_w1.mrc");
}
