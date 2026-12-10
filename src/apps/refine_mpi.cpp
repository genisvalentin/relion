/***************************************************************************
 *
 * Author: "Sjors H.W. Scheres"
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

#include <src/ml_optimiser_mpi.h>
#include "src/acc/acc_ctf_cache_job.h"
#include "src/i49_timer.h"
#include <fstream>
#include <sstream>
#include <string>
#include <unistd.h>

// I93-S0: seconds since this process was exec'd (/proc/self/stat field 22 vs /proc/uptime; 1/CLK_TCK resolution)
static double i93ProcessAgeSeconds()
{
	std::ifstream f("/proc/self/stat");
	std::string line;
	if (!std::getline(f, line)) return -1.;
	const size_t r = line.rfind(')');
	if (r == std::string::npos) return -1.;
	std::istringstream is(line.substr(r + 2));
	std::string tok;
	for (int field = 3; field <= 22 && (is >> tok); field++) {}
	double up = -1.;
	std::ifstream("/proc/uptime") >> up;
	return up - std::stod(tok) / (double) sysconf(_SC_CLK_TCK);
}

int main(int argc, char **argv)
{
	const double i93_age_main = i93ProcessAgeSeconds();
	MlOptimiserMpi optimiser;

	try
	{
		if (i49t::reg().enabled) i49t::reg().add("run: process exec -> main", i93_age_main);
		// Read in parameters from the command line
		{ I49_SCOPE("run: read() (MPI init, arguments)");
		optimiser.read(argc, argv);
		}

		// Set things up
		optimiser.initialise();

		// Iterate
		acc_ctf_cache::Job cache(optimiser.node->rank, !optimiser.node->isLeader());
		optimiser.iterate();
		cache.flush();
	}
	catch (RelionError XE)
	{
		std::cerr << XE;
		MPI_Abort(MPI_COMM_WORLD, RELION_EXIT_FAILURE);

		return RELION_EXIT_FAILURE;
	}

	return RELION_EXIT_SUCCESS;
}

