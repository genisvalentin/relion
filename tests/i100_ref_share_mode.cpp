#include "src/jaz/single_particle/i100_ref_share_policy.h"

#include <cstdio>
#include <cstdlib>

// I100 dispatch policy: one read-only projector copy per node is on by
// default; RELION_I100_NODE_SHARE=0 restores v18's per-rank broadcast copies.
int main(int argc, char** argv)
{
	const bool want = (argc > 1 && argv[1][0] == '0') ? false : true;

	unsetenv("RELION_I100_NODE_SHARE");
	if (i100_node_sharing_on() != true)
	{
		std::fputs("I100 default is not per-node sharing\n", stderr);
		return 1;
	}

	setenv("RELION_I100_NODE_SHARE", "0", 1);
	if (i100_node_sharing_on() != false)
	{
		std::fputs("I100 opt-out ignored\n", stderr);
		return 1;
	}

	setenv("RELION_I100_NODE_SHARE", "1", 1);
	if (i100_node_sharing_on() != true)
	{
		std::fputs("I100 explicit enable ignored\n", stderr);
		return 1;
	}

	setenv("RELION_I100_NODE_SHARE", want ? "1" : "0", 1);
	if (i100_node_sharing_on() != want)
	{
		std::fputs("I100 requested mode mismatch\n", stderr);
		return 1;
	}

	std::printf("I100 node-share policy PASS (requested=%d)\n", want ? 1 : 0);
	return 0;
}
