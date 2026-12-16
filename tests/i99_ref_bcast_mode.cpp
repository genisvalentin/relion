#include "src/jaz/single_particle/i99_ref_bcast_policy.h"

#include <cstdio>
#include <cstdlib>

// I99 dispatch policy: leader-only reference transforms are on by default in
// MPI CTF refine / polishing; RELION_I99_REF_BCAST=0 restores the old
// per-rank transform as the same-binary control.
int main(int argc, char** argv)
{
	const bool want = (argc > 1 && argv[1][0] == '0') ? false : true;

	unsetenv("RELION_I99_REF_BCAST");
	if (i99_reference_broadcast_on() != true)
	{
		std::fputs("I99 default is not leader-only broadcast\n", stderr);
		return 1;
	}

	setenv("RELION_I99_REF_BCAST", "0", 1);
	if (i99_reference_broadcast_on() != false)
	{
		std::fputs("I99 opt-out ignored\n", stderr);
		return 1;
	}

	setenv("RELION_I99_REF_BCAST", "1", 1);
	if (i99_reference_broadcast_on() != true)
	{
		std::fputs("I99 explicit enable ignored\n", stderr);
		return 1;
	}

	// The requested mode for this invocation (used by the release gates to
	// pin default / opt-out in separate clean-environment runs).
	setenv("RELION_I99_REF_BCAST", want ? "1" : "0", 1);
	if (i99_reference_broadcast_on() != want)
	{
		std::fputs("I99 requested mode mismatch\n", stderr);
		return 1;
	}

	std::printf("I99 ref-broadcast policy PASS (requested=%d)\n", want ? 1 : 0);
	return 0;
}
