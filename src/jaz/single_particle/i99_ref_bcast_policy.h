/***************************************************************************
 * I99 dispatch policy (header-only, no RELION/MPI dependencies).
 ***************************************************************************/
#ifndef JAZ_SINGLE_PARTICLE_I99_REF_BCAST_POLICY_H
#define JAZ_SINGLE_PARTICLE_I99_REF_BCAST_POLICY_H

#include <cstdlib>

// Leader-only reference transforms are on by default in MPI CTF refine and
// Bayesian polishing. RELION_I99_REF_BCAST=0 restores the old per-rank
// transform as a same-binary control and a safety fallback.
inline bool i99_reference_broadcast_on()
{
	const char *e = getenv("RELION_I99_REF_BCAST");
	return !(e != NULL && e[0] == '0');
}

#endif
