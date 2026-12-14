/***************************************************************************
 * I100 dispatch policy (header-only, no RELION/MPI dependencies).
 ***************************************************************************/
#ifndef JAZ_SINGLE_PARTICLE_I100_REF_SHARE_POLICY_H
#define JAZ_SINGLE_PARTICLE_I100_REF_SHARE_POLICY_H

#include <cstdlib>

// One read-only copy of the two Fourier projectors per shared-memory node is
// on by default in MPI CTF refine / Bayesian polishing.
// RELION_I100_NODE_SHARE=0 restores the v18 per-rank broadcast copies.
inline bool i100_node_sharing_on()
{
	const char *e = getenv("RELION_I100_NODE_SHARE");
	return !(e != NULL && e[0] == '0');
}

#endif
