/***************************************************************************
 * I99/I100: single-rank reference transform and per-node read-only projector
 * sharing for MPI CTF refine / polishing.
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
#include <src/jaz/single_particle/i99_ref_bcast_policy.h>
#include <src/jaz/single_particle/i100_ref_share_policy.h>

#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#include <cstdio>
#include <cstring>
#include <iostream>
#include <string>

// "Transforming references ..." builds two padded Fourier projectors from the
// half maps. ReferenceMap::load used to do this on every MPI rank (I99), and
// v18 still gave every rank its own copy of the resulting volumes (I100).
// Only the leader performs the transform, writing the two Fourier volumes
// directly into a cache file; every rank then maps that file read-only. All
// ranks on a node therefore share ONE physical (page-cache) copy instead of
// each holding 2 * pad_size^3/2 * sizeof(Complex) bytes.
//
// The follower still loads its own reference headers and FSC weights (cheap,
// no map voxels) so that nothing else in the calling programs changes.
// RELION_I99_REF_BCAST=0 restores the old per-rank transform (v17 and earlier);
// RELION_I100_NODE_SHARE=0 restores v18's per-rank broadcast copies. Any
// file/mmap failure also falls back to that path.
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

	// Phase 1: headers + FSC/geometry on every rank (tiny; no map voxels).
	// This gives every rank the projector geometry before the cache file is
	// created, so the leader can build straight into the mapping.
	reference.load(0, debug, false);

	const int s = reference.s;
	int padoridim = ROUND(reference.paddingFactor * s);
	padoridim += padoridim % 2;
	const float pf = (float) padoridim / (float) s;
	const int r_max = s/2;
	const int pad_size = 2 * (ROUND(pf * r_max) + 1) + 1;
	const int sh = pad_size/2 + 1;
	const std::ptrdiff_t elements = (std::ptrdiff_t) pad_size * pad_size * sh;
	const std::ptrdiff_t volumeBytes = elements * (std::ptrdiff_t) sizeof(Complex);
	const std::ptrdiff_t totalBytes = 2 * volumeBytes;

	// Keep the mapping alive for the whole process: projector data arrays alias
	// it. The backing file is unlinked once every rank has mapped it.
	static void* sharedMap = NULL;
	static std::ptrdiff_t sharedSize = 0;
	char pathBuf[1024] = {0};
	int localOk = 0;

	if (i100_node_sharing_on() && buildProjectors)
	{
		if (leader)
		{
			// Put the cache next to the postprocess STAR, i.e. on the project's
			// (shared) filesystem rather than node-local /dev/shm or /tmp.
			std::string dir = ".";
			const std::string& f = reference.fscFn;
			const std::string::size_type slash = f.find_last_of('/');
			if (slash != std::string::npos && slash > 0) dir = f.substr(0, slash);
			std::snprintf(pathBuf, sizeof(pathBuf), "%s/.relion_refproj_%d_%d_%d.cache",
			              dir.c_str(), (int) getpid(), s, pad_size);
		}
		node->relion_MPI_Bcast(pathBuf, sizeof(pathBuf), MPI_CHAR, 0, MPI_COMM_WORLD);

		int fd = -1;
		void* map = NULL;
		if (leader)
		{
			fd = ::open(pathBuf, O_RDWR | O_CREAT | O_TRUNC, 0660);
			if (fd >= 0 && ::ftruncate(fd, (off_t) totalBytes) == 0)
				map = ::mmap(NULL, totalBytes, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
		}
		// The leader must create and size the file before anyone opens it.
		MPI_Barrier(MPI_COMM_WORLD);
		if (!leader)
		{
			fd = ::open(pathBuf, O_RDONLY);
			if (fd >= 0)
			{
				struct stat st;
				if (::fstat(fd, &st) == 0 && st.st_size >= (off_t) totalBytes)
					map = ::mmap(NULL, totalBytes, PROT_READ, MAP_SHARED, fd, 0);
			}
		}
		if (fd >= 0) ::close(fd); // the mapping survives close()
		if (map != NULL && map != MAP_FAILED)
		{
			sharedMap = map;
			sharedSize = totalBytes;
			localOk = 1;
		}
	}

	int globalOk = 0;
	MPI_Allreduce(&localOk, &globalOk, 1, MPI_INT, MPI_MIN, MPI_COMM_WORLD);

	if (globalOk)
	{
		Complex* ext[2] = {(Complex*) sharedMap,
		                   (Complex*)((char*) sharedMap + volumeBytes)};
		if (leader)
		{
			// Build directly into the mapping: no second projector allocation,
			// so the leader's node never sees two copies.
			reference.load(verb, debug, buildProjectors, ext);
			::msync(sharedMap, sharedSize, MS_SYNC); // make it visible to other nodes
		}
		MPI_Barrier(MPI_COMM_WORLD);

		// Unlink only after every rank has mapped; mappings remain valid.
		if (leader) ::unlink(pathBuf);

		if (!leader)
		{
			for (int h = 0; h < 2; h++)
			{
				Projector& p = reference.projectors[h];
				p.ori_size       = s;
				p.r_max          = r_max;
				p.pad_size       = pad_size;
				p.ref_dim        = 3;
				p.data_dim       = 2;
				p.padding_factor = pf;
				p.interpolator   = TRILINEAR;
				p.r_min_nn       = 10;

				// alias() copies the shape, points data at the shared mapping
				// and sets destroyData=false. No rank frees mapped memory.
				MultidimArray<Complex> view;
				view.data = ext[h];
				view.destroyData = false;
				view.mmapOn = false;
				view.mFd = 0;
				view.ndim = 1;
				view.zdim = pad_size;
				view.ydim = pad_size;
				view.xdim = sh;
				view.yxdim = view.ydim * view.xdim;
				view.zyxdim = view.zdim * view.yxdim;
				view.nzyxdim = view.zyxdim;
				view.nzyxdimAlloc = view.nzyxdim;
				view.setXmippOrigin();
				view.xinit = 0;
				p.data.alias(view);
			}
		}

		if (leader && verb > 0)
			std::cout << " + Reference projectors built on rank 0 and shared read-only by "
			          << node->size << " ranks." << std::endl;
		return;
	}

	// Sharing unavailable/failed: release whatever was created and fall back.
	if (leader && pathBuf[0] != '\0') ::unlink(pathBuf);
	if (sharedMap != NULL && sharedMap != MAP_FAILED)
	{
		::munmap(sharedMap, sharedSize);
		sharedMap = NULL;
	}

	// v18 fallback: one transform, but one projector copy per rank.
	if (leader) reference.load(verb, debug, buildProjectors);

	if (buildProjectors)
	{
		int geom[4] = {0,0,0,0};
		float pfLeader = 0.f;
		if (leader)
		{
			geom[0] = reference.projectors[0].r_max;
			geom[1] = reference.projectors[0].pad_size;
			geom[2] = reference.projectors[0].ref_dim;
			geom[3] = reference.projectors[0].data_dim;
			pfLeader = reference.projectors[0].padding_factor;
		}
		node->relion_MPI_Bcast(geom, 4, MPI_INT, 0, MPI_COMM_WORLD);
		node->relion_MPI_Bcast(&pfLeader, 1, MPI_FLOAT, 0, MPI_COMM_WORLD);

		for (int h = 0; h < 2; h++)
		{
			Projector& p = reference.projectors[h];
			if (!leader)
			{
				p = Projector(s, TRILINEAR, pfLeader, 10, 2);
				p.padding_factor = pfLeader;
				p.ref_dim = geom[2];
				p.data_dim = geom[3];
				p.initialiseData(s);
			}
			if (p.r_max != geom[0] || p.pad_size != geom[1] ||
			    p.ref_dim != geom[2] || p.data_dim != geom[3])
				REPORT_ERROR("I99: reference projector geometry differs between MPI ranks");

			node->relion_MPI_Bcast(MULTIDIM_ARRAY(p.data),
			                       (std::ptrdiff_t) MULTIDIM_SIZE(p.data) * (std::ptrdiff_t) sizeof(Complex),
			                       MPI_BYTE, 0, MPI_COMM_WORLD);
		}
	}

	if (leader && verb > 0)
		std::cout << " + Reference projectors built on rank 0 and broadcast to "
		          << node->size << " ranks."
		          << (buildProjectors ? "" : " (no transforms needed)") << std::endl;
}

#endif // JAZ_SINGLE_PARTICLE_REFERENCE_MAP_MPI_H
