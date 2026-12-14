/***************************************************************************
 * I99: single-rank reference transform for MPI CTF refine / polishing.
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2 of the License, or
 * (at your option) any later version.
 ***************************************************************************/

#ifndef JAZ_SINGLE_PARTICLE_REFERENCE_MAP_MPI_H
#define JAZ_SINGLE_PARTICLE_REFERENCE_MAP_MPI_H

#include <src/mpi.h>
#include <src/jaz/single_particle/reference_map.h>

#include <cstdlib>
#include <iostream>

// "Transforming references ..." builds two padded Fourier projectors from the
// half maps. ReferenceMap::load used to do this on every MPI rank, duplicating
// the real-space maps, mask, FFT scratch, FFTW plans and the projectors N times
// per node, which is what gets multi-rank jobs killed. Only the leader performs
// the transform; the resulting Fourier volumes are broadcast to the followers.
//
// The follower still loads its own reference headers and FSC weights (cheap,
// no map voxels) so that nothing else in the calling programs changes.
// RELION_I99_REF_BCAST=0 restores the previous per-rank transform as a
// same-binary control and a safety fallback.
inline bool i99_reference_broadcast_on()
{
	const char *e = getenv("RELION_I99_REF_BCAST");
	return !(e != NULL && e[0] == '0');
}

inline void loadAndDistributeReference(
		ReferenceMap& reference, MpiNode* node,
		int verb, bool debug, bool buildProjectors)
{
	if (!i99_reference_broadcast_on() || node == NULL || node->size < 2)
	{
		reference.load(verb, debug, buildProjectors);
		return;
	}

	const bool leader = node->isLeader();

	// Leader: full load (maps, mask, 3D FFTs). Followers: headers + FSC only.
	reference.load(verb, debug, buildProjectors && leader);

	// Distribute the projector geometry first, then the Fourier volumes.
	// The scalars are exactly those set by Projector::computeFourierTransformMap
	// (padding_factor is adjusted to the even padoridim there).
	for (int h = 0; h < 2; h++)
	{
		Projector& p = reference.projectors[h];

		int geom[4] = {0, 0, 0, 0}; // r_max, pad_size, ref_dim, data_dim
		float pf = 0.f;
		if (leader)
		{
			geom[0] = p.r_max;
			geom[1] = p.pad_size;
			geom[2] = p.ref_dim;
			geom[3] = p.data_dim;
			pf = p.padding_factor;
		}
		node->relion_MPI_Bcast(geom, 4, MPI_INT, 0, MPI_COMM_WORLD);
		node->relion_MPI_Bcast(&pf, 1, MPI_FLOAT, 0, MPI_COMM_WORLD);

		if (!leader && buildProjectors)
		{
			// Same construction as ReferenceMap::load, then initialiseData(s)
			// reproduces r_max, pad_size and the data array dimensions without
			// ever allocating the padded real-space volume or an FFTW plan.
			p = Projector(reference.s, TRILINEAR, pf, 10, 2);
			p.padding_factor = pf;
			p.ref_dim = geom[2];
			p.data_dim = geom[3];
			p.initialiseData(reference.s);
		}

		if (buildProjectors &&
			(p.r_max != geom[0] || p.pad_size != geom[1] ||
			 p.ref_dim != geom[2] || p.data_dim != geom[3]))
		{
			REPORT_ERROR("I99: reference projector geometry differs between MPI ranks");
		}

		if (buildProjectors)
		{
			const std::ptrdiff_t bytes =
				(std::ptrdiff_t) MULTIDIM_SIZE(p.data) * (std::ptrdiff_t) sizeof(Complex);
			node->relion_MPI_Bcast(MULTIDIM_ARRAY(p.data), bytes, MPI_BYTE, 0, MPI_COMM_WORLD);
		}
	}

	if (leader && verb > 0)
	{
		std::cout << " + Reference projectors built on rank 0 and broadcast to "
				  << node->size << " ranks."
				  << (buildProjectors ? "" : " (no transforms needed)") << std::endl;
	}
}

#endif // JAZ_SINGLE_PARTICLE_REFERENCE_MAP_MPI_H
