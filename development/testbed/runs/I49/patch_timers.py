#!/usr/bin/env python3
"""I49 instrumentation: insert env-gated I49_SCOPE timers (src/i49_timer.h) at the serial phases.
Each replacement must match exactly once; aborts otherwise."""
import sys, re
ROOT = sys.argv[1]

def patch(path, edits, include='#include "src/i49_timer.h"\n'):
    p = f'{ROOT}/{path}'
    s = open(p).read()
    for old, new in edits:
        n = s.count(old)
        if n != 1:
            sys.exit(f'{path}: pattern found {n} times:\n{old}')
        s = s.replace(old, new)
    if include and include not in s:
        # after the first #include line
        i = s.index('#include')
        s = s[:i] + include + s[i:]
    open(p, 'w').write(s)
    print(f'patched {path}: {len(edits)} edits')

if 'I49_SCOPE' not in open(f'{ROOT}/src/ml_optimiser_mpi.cpp').read(): patch('src/ml_optimiser_mpi.cpp', [
    ('\t\texpectation();\n\t\tacc_ctf_cache::Job::end_expectation();',
     '\t\t{ I49_SCOPE("it: expectation()"); expectation(); }\n\t\tacc_ctf_cache::Job::end_expectation();'),
    ('\n\n\t\tMPI_Barrier(MPI_COMM_WORLD);\n\n\t\tif (do_skip_maximization)',
     '\n\n\t\t{ I49_SCOPE("it: barrier after E"); MPI_Barrier(MPI_COMM_WORLD); }\n\n\t\tif (do_skip_maximization)'),
    ('\t\telse\n\t\t\tcombineAllWeightedSums();',
     '\t\telse\n\t\t{ I49_SCOPE("it: combineAllWeightedSums"); combineAllWeightedSums(); }'),
    ('\t\tsymmetriseReconstructions();\n\n\t\tif ( (verb > 0) && (node->isLeader()) && (fn_local_symmetry_masks',
     '\t\t{ I49_SCOPE("it: symmetriseReconstructions"); symmetriseReconstructions(); }\n\n\t\tif ( (verb > 0) && (node->isLeader()) && (fn_local_symmetry_masks'),
    ('\t\t\tif (low_resol_join_halves > 0.)\n\t\t\t\tjoinTwoHalvesAtLowResolution();',
     '\t\t\tif (low_resol_join_halves > 0.)\n\t\t\t{ I49_SCOPE("it: joinTwoHalvesAtLowResolution"); joinTwoHalvesAtLowResolution(); }'),
    ('\t\t\t\treconstructUnregularisedMapAndCalculateSolventCorrectedFSC();\n\t\t\telse\n\t\t\t\tcompareTwoHalves();',
     '\t\t\t{ I49_SCOPE("it: unregularised map + solvent-corrected FSC"); reconstructUnregularisedMapAndCalculateSolventCorrectedFSC(); }\n\t\t\telse\n\t\t\t{ I49_SCOPE("it: compareTwoHalves"); compareTwoHalves(); }'),
    ('\t\tmaximization();\n\n\t\t// Make sure all nodes have the same resolution',
     '\t\t{ I49_SCOPE("it: maximization()"); maximization(); }\n\n\t\t// Make sure all nodes have the same resolution'),
    ('        if (do_solvent && !has_converged)\n        \tsolventFlatten();',
     '        if (do_solvent && !has_converged)\n        { I49_SCOPE("it: solventFlatten"); solventFlatten(); }'),
    ('        updateCurrentResolution();\n#ifdef TIMING\n        timer.toc(TIMING_UPDATERES);',
     '        { I49_SCOPE("it: updateCurrentResolution"); updateCurrentResolution(); }\n#ifdef TIMING\n        timer.toc(TIMING_UPDATERES);'),
    ('\t\t\tMlOptimiser::write(DO_WRITE_SAMPLING, DONT_WRITE_DATA, DO_WRITE_OPTIMISER, DO_WRITE_MODEL, node->rank);\n\t\t}\n\t\telse if (node->isLeader())',
     '\t\t\tI49_SCOPE("it: write (model, follower)");\n\t\t\tMlOptimiser::write(DO_WRITE_SAMPLING, DONT_WRITE_DATA, DO_WRITE_OPTIMISER, DO_WRITE_MODEL, node->rank);\n\t\t}\n\t\telse if (node->isLeader())'),
    ('\t\tMlOptimiser::expectationSetup();',
     '\t\t{ I49_SCOPE("E: expectationSetup"); MlOptimiser::expectationSetup(); }'),
    ('\t\tmalloc_trim(0);',
     '\t\t{ I49_SCOPE("E: malloc_trim"); malloc_trim(0); }'),
    ('\t\t\t\t\texpectationSomeParticles(JOB_FIRST, JOB_LAST);',
     '\t\t\t\t\t{ I49_SCOPE("E: expectationSomeParticles"); expectationSomeParticles(JOB_FIRST, JOB_LAST); }'),
])

patch('src/ml_optimiser.cpp', [
    ('    mymodel.setFourierTransformMaps(!fix_tau, nr_threads, strict_lowres_exp, my_fourier_mask);\n\n    // Initialise all weighted sums to zero\n    wsum_model.initZeros();',
     '    { I49_SCOPE("E: setFourierTransformMaps"); mymodel.setFourierTransformMaps(!fix_tau, nr_threads, strict_lowres_exp, my_fourier_mask); }\n\n    // Initialise all weighted sums to zero\n    { I49_SCOPE("E: wsum_model.initZeros"); wsum_model.initZeros(); }'),
])

# function-level scopes
def fscope(path, signature_regex, name):
    p = f'{ROOT}/{path}'
    s = open(p).read()
    m = list(re.finditer(signature_regex, s))
    if len(m) != 1:
        sys.exit(f'{path}: signature {signature_regex} found {len(m)} times')
    i = s.index('{', m[0].end() - 1) + 1
    s = s[:i] + f'\n\tI49_SCOPE("{name}");' + s[i:]
    if '#include "src/i49_timer.h"' not in s:
        j = s.index('#include'); s = s[:j] + '#include "src/i49_timer.h"\n' + s[j:]
    open(p, 'w').write(s)
    print(f'scoped {path}: {name}')

fscope('src/ml_optimiser.cpp', r'\nvoid MlOptimiser::maximizationOtherParameters\(\)\s*\{', 'M: maximizationOtherParameters')
fscope('src/backprojector.cpp', r'\nvoid BackProjector::updateSSNRarrays\([^)]*\)\s*\{', 'BP: updateSSNRarrays')
fscope('src/backprojector.cpp', r'\nvoid BackProjector::enforceHermitianSymmetry\(\)\s*\{', 'BP: enforceHermitianSymmetry')
fscope('src/backprojector.cpp', r'\nvoid BackProjector::applyPointGroupSymmetry\([^)]*\)\s*\{', 'BP: applyPointGroupSymmetry')
fscope('src/projector.cpp', r'\nvoid Projector::computeFourierTransformMap\([^)]*\)\s*\{', 'P: computeFourierTransformMap')

# reconstruct sub-phases (skip_gridding path)
patch('src/backprojector.cpp', [
    ('\tRCTIC(ReconTimer,ReconS_1);\n\tconst int max_r2 = ROUND(r_max * padding_factor) * ROUND(r_max * padding_factor);',
     '\tI49_SCOPE("BP: reconstruct (total)");\n\ti49t::Scope *i49_prep = new i49t::Scope("rc: decenter/regularise/divide");\n\tRCTIC(ReconTimer,ReconS_1);\n\tconst int max_r2 = ROUND(r_max * padding_factor) * ROUND(r_max * padding_factor);'),
    ('\tRCTIC(ReconTimer,ReconS_17);\n\twindowToOridimRealSpace(transformer, vol_out, printTimes);\n\tRCTOC(ReconTimer,ReconS_17);',
     '\tdelete i49_prep; i49_prep = nullptr;\n\tRCTIC(ReconTimer,ReconS_17);\n\t{ I49_SCOPE("rc: windowToOridimRealSpace (iFFT+mask)"); windowToOridimRealSpace(transformer, vol_out, printTimes); }\n\tRCTOC(ReconTimer,ReconS_17);'),
    ('\tgriddingCorrect(vol_out);\n\n\tRCTOC(ReconTimer,ReconS_18);',
     '\t{ I49_SCOPE("rc: griddingCorrect"); griddingCorrect(vol_out); }\n\n\tRCTOC(ReconTimer,ReconS_18);'),
], include='#include "src/i49_timer.h"\n')
print('ok')
