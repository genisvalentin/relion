## Update wall (s) and arm receipts

| point | P wall | P update | C update | C/P | T update | H update (turns off) | valid P/C/T/H | AC (all samples) |
|---|---:|---:|---:|---:|---:|---:|---|---|
| U1 | 109.9 | 100.9 | 97.1 | 0.963 | 101.7 | - | True/True/True/- | True/True/True/- |
| U7 | 101.9 | 93.6 | 86.8 | 0.928 | 87.3 | - | True/True/True/- | True/True/True/- |
| U12 | 189.9 | 181.3 | 199.6 | 1.100 | 173.1 | - | True/True/True/- | True/True/True/- |
| J14 | 971.8 | 963.2 | 971.1 | 1.008 | 1031.4 | - | True/True/True/- | True/True/True/- |

## U1 (C arm): serial phases per rank, wall s (iteration 1; init = iteration 0)

| phase | rank 0 | rank 1 | rank 2 |
|---|---:|---:|---:|
| I: Bcast sigma2_noise (waits for rank 1) |  (init 0.06) |  (init 0.00) |  (init 0.00) |
| I: initial write |  (init 0.06) |  (init 1.01) |  (init 0.97) |
| I: initialiseGeneral |  (init 4.98) |  (init 4.87) |  (init 4.89) |
| I: initialiseReferences |  (init 0.78) |  (init 0.84) |  (init 0.84) |
| I: initialiseWorkLoad |  (init 0.00) |  (init 0.17) |  (init 0.15) |
| I: sampling.initialise |  (init 0.01) |  (init 0.01) |  (init 0.01) |
| I: wsum_model.initialise |  (init 0.00) |  (init 0.00) |  (init 0.00) |
| W: MlOptimiser::write (total) | 0.06 (init 0.06) | 0.84 (init 1.01) | 0.77 (init 0.97) |
| run: initialise() |  (init 7.24) |  (init 8.15) |  (init 8.13) |
| fsc: barrier before leader FSC | 0.11 [b0 0.00, b1 0.11, b2 0.00] | 0.11 [b0 0.00, b1 0.11, b2 0.00] | 0.02 [b0 0.01, b1 0.00, b2 0.00] |
| fsc: leader getFSC | 8.15 [b0 2.75, b1 2.60, b2 2.80] |  |  |
| fsc: leader randomizePhasesBeyond | 6.93 [b0 2.36, b1 2.19, b2 2.37] |  |  |
| fsc: leader read half maps | 1.11 [b0 0.38, b1 0.36, b2 0.37] |  |  |
| fsc: leader solvent-corrected FSC (total) | 16.82 [b0 5.69, b1 5.35, b2 5.78] |  |  |
| BP: applyPointGroupSymmetry | 0.00 | 0.00 | 0.00 |
| BP: enforceHermitianSymmetry | 0.00 | 0.00 | 0.00 |
| E: barrier after angular errors | 0.00 | 0.00 | 0.00 |
| E: barrier after set-up | 6.00 | 0.00 | 0.25 |
| E: barrier before tunable objects | 0.14 | 0.01 | 0.00 |
| E: calculateExpectedAngularErrors | 0.87 | 0.87 | 0.87 |
| it: barrier after E | 0.00 | 0.00 | 0.00 |
| it: combineAllWeightedSums |  | 0.00 |  |
| it: expectation() | 75.54 | 75.54 | 75.54 |
| it: maximization() | 1.40 | 1.40 | 1.40 |
| it: solventFlatten | 0.00 | 0.00 | 0.00 |
| it: symmetriseReconstructions | 0.00 | 0.00 | 0.00 |
| it: unregularised map + solvent-corrected FSC | 19.18 | 19.18 | 19.18 |
| it: updateCurrentResolution | 0.00 | 0.00 | 0.00 |
| run: iterate() | 97.92 | 96.96 | 97.01 |
| I: initialiseSigma2Noise |  |  (init 0.00) |  |
| W: MlModel::write (total) |  | 0.84 (init 1.01) | 0.77 (init 0.97) |
| W: model maps (copy + write) |  | 0.83 (init 1.00) | 0.76 (init 0.96) |
| BP: reconstruct (total) |  | 1.14 [b0 0.44, b1 0.35, b2 0.35] | 1.11 [b0 0.42, b1 0.34, b2 0.35] |
| BP: updateSSNRarrays |  | 0.03 [b0 0.01, b1 0.01, b2 0.01] | 0.02 [b0 0.01, b1 0.01, b2 0.01] |
| E: projector setMdlDim + initMdl (upload) |  | 0.13 [b0 0.02, b1 0.02, b2 0.02, b3 0.01, b4 0.01, b5 0.01, b6 0.01, b7 0.01, b8 0.01] | 0.14 [b0 0.02, b1 0.02, b2 0.02, b3 0.01, b4 0.01, b5 0.01, b6 0.01, b7 0.01, b8 0.02] |
| P: body mask x Iref + selfTranslate (host) |  | 4.94 [b0 0.51, b1 0.53, b2 0.60, b3 0.54, b4 0.53, b5 0.59, b6 0.57, b7 0.54, b8 0.52] | 4.70 [b0 0.56, b1 0.48, b2 0.55, b3 0.51, b4 0.51, b5 0.53, b6 0.54, b7 0.52, b8 0.50] |
| P: computeFourierTransformMap |  | 0.89 [b0 0.13, b1 0.17, b2 0.10, b3 0.08, b4 0.08, b5 0.08, b6 0.08, b7 0.08, b8 0.08] | 0.86 [b0 0.13, b1 0.17, b2 0.08, b3 0.08, b4 0.08, b5 0.08, b6 0.08, b7 0.08, b8 0.09] |
| acc: estimate per body/class |  | 0.87 [b0 0.22, b1 0.26, b2 0.39] |  |
| fsc: follower write unfil half map |  | 0.40 [b0 0.11, b1 0.17, b2 0.12] | 0.46 [b0 0.12, b1 0.21, b2 0.12] |
| rc: GPU chain (I49) |  | 1.14 [b0 0.44, b1 0.35, b2 0.35] | 1.11 [b0 0.42, b1 0.34, b2 0.35] |
| E: GPU bundle + setupFixedSizedObjects |  | 0.13 | 0.14 |
| E: GPU device sync after set-up |  | 0.00 | 0.00 |
| E: GPU optimiser create + resetData |  | 0.00 | 0.00 |
| E: GPU setupTunableSizedObjects |  | 0.00 | 0.00 |
| E: H10 wait for GPU turn |  | 33.44 |  |
| E: expectationSetup |  | 5.99 | 5.74 |
| E: expectationSetupCheckMemory |  | 0.00 | 0.00 |
| E: expectationSomeParticles |  | 35.01 | 33.37 |
| E: follower wait for job reply |  | 0.04 | 0.04 |
| E: malloc_trim |  | 0.00 | 0.00 |
| E: setFourierTransformMaps |  | 5.95 | 5.70 |
| E: teardown delete optimisers + bundles |  | 0.00 | 0.00 |
| E: teardown getMdlData + host sum |  | 0.03 | 0.03 |
| E: teardown syncAllBackprojects |  | 0.00 | 0.00 |
| E: wsum_model.initZeros |  | 0.04 | 0.04 |
| M: maximizationOtherParameters |  | 0.00 | 0.00 |
| it: write (model, follower) |  | 0.84 | 0.77 |

### U1 follower 1: particle-loop worker time by stage and body (thread-summed s; loop wall 35.0 s, --j 2)

| stage | body 0 | body 1 | body 2 | total | cpu/wall |
|---|---:|---:|---:|---:|---:|
| priors | 2.92 | 2.82 | 2.87 | 8.61 | 1.00 |
| image read | 0.20 | 0.19 | 0.18 | 0.56 | 1.00 |
| image mask/normalise/FFT | 2.35 | 1.68 | 1.68 | 5.71 | 1.00 |
| image power spectrum | 0.08 | 0.08 | 0.08 | 0.24 | 1.00 |
| CTF | 0.11 | 0.03 | 0.03 | 0.17 | 1.00 |
| image rest (aberration/MTF/window) | 0.04 | 0.04 | 0.03 | 0.11 | 1.01 |
| sub: other-body projection | 2.04 | 2.05 | 2.02 | 6.11 | 1.00 |
| sub: shift + sum | 1.09 | 1.06 | 1.07 | 3.21 | 1.00 |
| sub: CTF/aberration/MTF | 0.02 | 0.02 | 0.02 | 0.07 | 1.00 |
| sub: unmasked subtract | 0.02 | 0.02 | 0.02 | 0.07 | 1.01 |
| sub: mask iFFT/mask/FFT pair | 4.56 | 4.43 | 4.42 | 13.41 | 1.00 |
| sub: masked subtract + residual shifts | 0.09 | 0.08 | 0.08 | 0.25 | 1.00 |
| coarse diff2 | 0.40 | 0.38 | 0.38 | 1.17 | 1.00 |
| coarse weights | 1.33 | 1.31 | 1.53 | 4.17 | 1.00 |
| fine setup | 0.05 | 0.09 | 0.47 | 0.61 | 1.00 |
| fine diff2 | 0.44 | 0.50 | 1.29 | 2.22 | 0.99 |
| fine weights | 0.56 | 0.73 | 3.10 | 4.39 | 1.00 |
| wsum: shifted images | 0.02 | 0.02 | 0.03 | 0.07 | 1.00 |
| wsum: init | 0.00 | 0.00 | 0.00 | 0.01 | 1.00 |
| wsum: collect2 + metadata | 0.11 | 0.13 | 0.18 | 0.42 | 1.00 |
| wsum: host prep | 0.17 | 0.17 | 0.19 | 0.53 | 0.99 |
| wsum: eulers + sorted weights | 0.04 | 0.07 | 0.36 | 0.48 | 0.99 |
| wsum: wavg + BP (launch + sync) | 0.72 | 1.54 | 12.15 | 14.41 | 0.86 |
| wsum: post loops | 0.01 | 0.01 | 0.01 | 0.02 | 1.00 |
| wsum: dLL | 0.01 | 0.01 | 0.01 | 0.04 | 1.01 |
| wsum: critical section | 0.00 | 0.00 | 0.01 | 0.02 | 1.00 |
| *(parent) getFourierTransformsAndCtfs* | 13.55 | 12.55 | 12.55 | 38.65 | |
| *(parent) storeWeightedSums* | 1.11 | 1.97 | 12.97 | 16.05 | |

Per-particle total 67.46 s over 3000 particles; leaf stages 67.08 s (99.4%); worker capacity 2 x loop wall = 70.0 s.

Groups: other-body subtraction 23.1 s (34.5%), weighted sums + BP 16.0 s (23.8%), priors 8.6 s (12.8%), fine scoring 7.2 s (10.8%), image read/prep/FFT 6.5 s (9.7%), coarse scoring 5.3 s (8.0%), CTF + aberration (image) 0.3 s (0.4%)

### U1 follower 2: particle-loop worker time by stage and body (thread-summed s; loop wall 33.4 s, --j 2)

| stage | body 0 | body 1 | body 2 | total | cpu/wall |
|---|---:|---:|---:|---:|---:|
| priors | 2.78 | 2.72 | 2.73 | 8.24 | 1.00 |
| image read | 0.19 | 0.18 | 0.17 | 0.54 | 1.00 |
| image mask/normalise/FFT | 2.16 | 1.52 | 1.62 | 5.30 | 1.00 |
| image power spectrum | 0.08 | 0.08 | 0.08 | 0.24 | 1.00 |
| CTF | 0.10 | 0.03 | 0.03 | 0.17 | 1.00 |
| image rest (aberration/MTF/window) | 0.04 | 0.03 | 0.03 | 0.11 | 1.01 |
| sub: other-body projection | 1.96 | 1.95 | 1.94 | 5.85 | 1.00 |
| sub: shift + sum | 1.05 | 1.03 | 1.04 | 3.12 | 1.00 |
| sub: CTF/aberration/MTF | 0.02 | 0.02 | 0.02 | 0.07 | 1.00 |
| sub: unmasked subtract | 0.02 | 0.02 | 0.02 | 0.07 | 1.01 |
| sub: mask iFFT/mask/FFT pair | 4.40 | 4.28 | 4.24 | 12.93 | 1.00 |
| sub: masked subtract + residual shifts | 0.08 | 0.08 | 0.08 | 0.25 | 1.00 |
| coarse diff2 | 0.38 | 0.36 | 0.36 | 1.11 | 1.00 |
| coarse weights | 1.22 | 1.20 | 1.46 | 3.88 | 1.00 |
| fine setup | 0.04 | 0.08 | 0.46 | 0.59 | 1.00 |
| fine diff2 | 0.42 | 0.48 | 1.24 | 2.15 | 0.99 |
| fine weights | 0.54 | 0.78 | 2.89 | 4.21 | 1.00 |
| wsum: shifted images | 0.02 | 0.02 | 0.03 | 0.06 | 1.00 |
| wsum: init | 0.00 | 0.00 | 0.00 | 0.01 | 1.00 |
| wsum: collect2 + metadata | 0.11 | 0.13 | 0.17 | 0.41 | 1.00 |
| wsum: host prep | 0.17 | 0.17 | 0.18 | 0.51 | 0.99 |
| wsum: eulers + sorted weights | 0.04 | 0.07 | 0.34 | 0.45 | 1.00 |
| wsum: wavg + BP (launch + sync) | 0.78 | 1.51 | 11.17 | 13.45 | 0.89 |
| wsum: post loops | 0.01 | 0.01 | 0.01 | 0.02 | 1.00 |
| wsum: dLL | 0.01 | 0.01 | 0.01 | 0.03 | 1.00 |
| wsum: critical section | 0.00 | 0.00 | 0.01 | 0.02 | 1.00 |
| *(parent) getFourierTransformsAndCtfs* | 12.95 | 11.99 | 12.05 | 36.99 | |
| *(parent) storeWeightedSums* | 1.16 | 1.94 | 11.93 | 15.02 | |

Per-particle total 64.13 s over 3000 particles; leaf stages 63.78 s (99.4%); worker capacity 2 x loop wall = 66.7 s.

Groups: other-body subtraction 22.3 s (34.9%), weighted sums + BP 15.0 s (23.5%), priors 8.2 s (12.9%), fine scoring 6.9 s (10.9%), image read/prep/FFT 6.1 s (9.5%), coarse scoring 5.0 s (7.8%), CTF + aberration (image) 0.3 s (0.4%)

### U1: counters by body (followers 1+2, iteration 1)

| counter | b0 | b1 | b2 | b3+ / none | ranks |
|---|---:|---:|---:|---:|---|
| acc_reuse_on | 1 | 1 | 1 |  | 1 |
| bb3_dense | 55296000 | 55296000 | 55296000 |  | 1,2 |
| bb3_touched | 12095 | 28874 | 115939 |  | 1,2 |
| bp_calls_bp8 | 6000 | 6000 | 6000 |  | 1,2 |
| bp_calls_total | 6000 | 6000 | 6000 |  | 1,2 |
| bp_orient | 120664 | 391032 | 3007672 |  | 1,2 |
| bp_split_ranges | 13832 | 27439 | 36000 |  | 1,2 |
| bp_trans | 312000 | 312000 | 312000 |  | 1,2 |
| bproj_bytes | 32459280 | 32459280 | 32459280 |  | 1,2 |
| coarse_dirpsi | 840000 | 840000 | 840000 |  | 1,2 |
| coarse_samples | 10920000 | 10920000 | 10920000 |  | 1,2 |
| coarse_trans | 78000 | 78000 | 78000 |  | 1,2 |
| fd1 | 6000 | 6000 | 6000 |  | 1,2 |
| fd1_shiftlist | 6000 | 6000 | 6000 |  | 1,2 |
| fd3 | 6000 | 6000 | 6000 |  | 1,2 |
| fine_elide | 6000 | 6000 | 6000 |  | 1,2 |
| fine_orient | 120664 | 391032 | 3007672 |  | 1,2 |
| fine_samples | 6274528 | 20333664 | 156398944 |  | 1,2 |
| h11_recv |  |  |  | 302 | 0 |
| h11_sleeps |  |  |  | 442006 | 0 |
| h14_img_inactive | 6000 | 6000 | 6000 |  | 1,2 |
| h14_wdiff_on | 6000 | 6000 | 6000 |  | 1,2 |
| h7s10_off | 6000 | 6000 | 6000 |  | 1,2 |
| i49_recon_gpu | 4 | 4 | 4 |  | 1,2 |
| i49_symm_none |  |  |  | 9 | 0,1,2 |
| part_body | 6000 | 6000 | 6000 |  | 1,2 |
| prior_calls | 6000 | 6000 | 6000 | 2 | 1,2 |
| prior_dirs_kept | 168000 | 168000 | 168000 | 56 | 1,2 |
| prior_ndir_grid | 18432000 | 18432000 | 18432000 | 6144 | 1,2 |
| prior_psis_kept | 30000 | 30000 | 30000 | 10 | 1,2 |
| prior_stock_scan | 6000 | 6000 | 6000 | 2 | 1,2 |
| proj_upload_bytes | 43279040 | 43279040 | 43279040 | 259674240 | 1,2 |
| proj_voxels | 2704940 | 2704940 | 2704940 | 16229640 | 1,2 |
| sub_maskfft | 6000 | 6000 | 6000 |  | 1,2 |
| sub_maskfft_pix | 497664000 | 497664000 | 497664000 |  | 1,2 |
| sub_proj | 12000 | 12000 | 12000 |  | 1,2 |
| sub_proj_pix | 112608000 | 112608000 | 112608000 |  | 1,2 |
| sub_proj_variant | 12000 | 12000 | 12000 |  | 1,2 |
| sub_repeat_variant |  | 6000 | 6000 |  | 1,2 |
| sub_src_pose_changed |  |  | 6000 |  | 1,2 |
| sub_target_img | 6000 | 6000 | 6000 |  | 1,2 |
| sub_unmasked | 6000 | 6000 | 6000 |  | 1,2 |

### U1: notes

- r0 it0 t=0.0s: `bodies	nr_bodies=3	ppref_entries=9	norm_body_mask_overlap=0`
- r0 it0 t=0.0s: `overlap	target=0	source=1	ppref=3	variant=1`
- r0 it0 t=0.0s: `overlap	target=0	source=2	ppref=4	variant=1`
- r0 it0 t=0.0s: `overlap	target=1	source=0	ppref=5	variant=1`
- r0 it0 t=0.0s: `overlap	target=1	source=2	ppref=6	variant=1`
- r0 it0 t=0.0s: `overlap	target=2	source=0	ppref=7	variant=1`
- r0 it0 t=0.0s: `overlap	target=2	source=1	ppref=8	variant=1`
- r0 it1 t=7.9s: `i59	defer=0	accasync=1`
- r0 it1 t=8.7s: `body_state	body=0	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r0 it1 t=8.7s: `body_state	body=1	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r0 it1 t=8.7s: `body_state	body=2	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r0 it1 t=8.7s: `estep	current_size=136	healpix_order=4	psi_step=3.75	offset_step=3.36675	offset_range=6.7335	h10_turns_this_iter=1	h10_prev=-1	h10_next=-1	has_converged=0	h13_host_threads=2`
- r0 it1 t=8.7s: `mem	E-step start	host_rss_MiB=2397	host_hwm_MiB=3482	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it1 t=8.9s: `mem	after pool set-up	host_rss_MiB=2397	host_hwm_MiB=3482	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it1 t=96.6s: `mem	before maximization	host_rss_MiB=2397	host_hwm_MiB=3493	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it1 t=98.0s: `mem	after maximization	host_rss_MiB=2397	host_hwm_MiB=3493	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it1 t=98.0s: `i49_maskcache	not reached: solventFlatten returns before the cache for nr_bodies>1`
- r1 it0 t=0.0s: `bodies	nr_bodies=3	ppref_entries=9	norm_body_mask_overlap=0`
- r1 it0 t=0.0s: `overlap	target=0	source=1	ppref=3	variant=1`
- r1 it0 t=0.0s: `overlap	target=0	source=2	ppref=4	variant=1`
- r1 it0 t=0.0s: `overlap	target=1	source=0	ppref=5	variant=1`
- r1 it0 t=0.0s: `overlap	target=1	source=2	ppref=6	variant=1`
- r1 it0 t=0.0s: `overlap	target=2	source=0	ppref=7	variant=1`
- r1 it0 t=0.0s: `overlap	target=2	source=1	ppref=8	variant=1`
- r1 it1 t=8.0s: `i59	defer=0	accasync=1`
- r1 it1 t=8.9s: `body_state	body=0	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r1 it1 t=8.9s: `body_state	body=1	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r1 it1 t=8.9s: `body_state	body=2	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r1 it1 t=8.9s: `estep	current_size=136	healpix_order=4	psi_step=3.75	offset_step=3.36675	offset_range=6.7335	h10_turns_this_iter=1	h10_prev=2	h10_next=-1	has_converged=0	h13_host_threads=2`
- r1 it1 t=8.9s: `mem	E-step start	host_rss_MiB=2875	host_hwm_MiB=3653	dev_free_MiB=7574	dev_total_MiB=7810`
- r1 it1 t=8.9s: `h14_imgcache	active=0	preread=0	nr_bodies=3	gpus=1`
- r1 it1 t=9.0s: `pool	bundle=0	threads_on_device=2	free_share_MiB=3507	required_free_MiB=977	pool_MiB=2530	ppref_entries=9	bpref_entries=3`
- r1 it1 t=9.0s: `mem	after pool set-up	host_rss_MiB=2932	host_hwm_MiB=3653	dev_free_MiB=1922	dev_total_MiB=7810`
- r1 it1 t=77.6s: `mem	before E-step teardown	host_rss_MiB=2963	host_hwm_MiB=3653	dev_free_MiB=4718	dev_total_MiB=7810`
- r1 it1 t=96.8s: `mem	before maximization	host_rss_MiB=2948	host_hwm_MiB=3653	dev_free_MiB=7558	dev_total_MiB=7810`
- r1 it1 t=98.2s: `mem	after maximization	host_rss_MiB=2948	host_hwm_MiB=3653	dev_free_MiB=7558	dev_total_MiB=7810`
- r1 it1 t=98.2s: `i49_maskcache	not reached: solventFlatten returns before the cache for nr_bodies>1`
- r2 it0 t=0.0s: `bodies	nr_bodies=3	ppref_entries=9	norm_body_mask_overlap=0`
- r2 it0 t=0.0s: `overlap	target=0	source=1	ppref=3	variant=1`
- r2 it0 t=0.0s: `overlap	target=0	source=2	ppref=4	variant=1`
- r2 it0 t=0.0s: `overlap	target=1	source=0	ppref=5	variant=1`
- r2 it0 t=0.0s: `overlap	target=1	source=2	ppref=6	variant=1`
- r2 it0 t=0.0s: `overlap	target=2	source=0	ppref=7	variant=1`
- r2 it0 t=0.0s: `overlap	target=2	source=1	ppref=8	variant=1`
- r2 it1 t=8.0s: `i59	defer=0	accasync=1`
- r2 it1 t=8.9s: `body_state	body=0	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r2 it1 t=8.9s: `body_state	body=1	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r2 it1 t=8.9s: `body_state	body=2	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r2 it1 t=8.9s: `estep	current_size=136	healpix_order=4	psi_step=3.75	offset_step=3.36675	offset_range=6.7335	h10_turns_this_iter=1	h10_prev=-1	h10_next=1	has_converged=0	h13_host_threads=2`
- r2 it1 t=8.9s: `mem	E-step start	host_rss_MiB=2874	host_hwm_MiB=3653	dev_free_MiB=7574	dev_total_MiB=7810`
- r2 it1 t=8.9s: `h14_imgcache	active=0	preread=0	nr_bodies=3	gpus=1`
- r2 it1 t=9.0s: `pool	bundle=0	threads_on_device=2	free_share_MiB=3479	required_free_MiB=977	pool_MiB=2502	ppref_entries=9	bpref_entries=3`
- r2 it1 t=9.0s: `mem	after pool set-up	host_rss_MiB=2931	host_hwm_MiB=3653	dev_free_MiB=1922	dev_total_MiB=7810`
- r2 it1 t=42.5s: `mem	before E-step teardown	host_rss_MiB=2959	host_hwm_MiB=3653	dev_free_MiB=1914	dev_total_MiB=7810`
- r2 it1 t=96.7s: `mem	before maximization	host_rss_MiB=2944	host_hwm_MiB=3653	dev_free_MiB=7558	dev_total_MiB=7810`
- r2 it1 t=98.1s: `mem	after maximization	host_rss_MiB=2944	host_hwm_MiB=3653	dev_free_MiB=7558	dev_total_MiB=7810`
- r2 it1 t=98.1s: `i49_maskcache	not reached: solventFlatten returns before the cache for nr_bodies>1`

Header: r0 rank=0 wall_s=99.035 host_hwm_MiB=3493 ru_maxrss_MiB=3493 utime_s=30.056 stime_s=8.047; r1 rank=1 wall_s=99.216 host_hwm_MiB=3653 ru_maxrss_MiB=3653 utime_s=94.802 stime_s=8.841; r2 rank=2 wall_s=99.198 host_hwm_MiB=3653 ru_maxrss_MiB=3653 utime_s=125.859 stime_s=8.556

## U7 (C arm): serial phases per rank, wall s (iteration 7; init = iteration 0)

| phase | rank 0 | rank 1 | rank 2 |
|---|---:|---:|---:|
| I: Bcast sigma2_noise (waits for rank 1) |  (init 0.00) |  (init 0.00) |  (init 0.00) |
| I: initial write |  (init 0.06) |  (init 0.69) |  (init 0.69) |
| I: initialiseGeneral |  (init 0.00) |  (init 0.00) |  (init 0.00) |
| I: initialiseReferences |  (init 0.00) |  |  |
| I: initialiseWorkLoad |  (init 0.00) |  (init 0.10) |  (init 0.10) |
| I: sampling.initialise |  (init 0.00) |  (init 0.00) |  (init 0.00) |
| I: wsum_model.initialise |  (init 0.00) |  (init 0.00) |  (init 0.00) |
| W: MlOptimiser::write (total) | 0.05 (init 0.06) | 0.68 (init 0.69) | 0.70 (init 0.69) |
| run: initialise() |  (init 1.40) |  (init 2.42) |  (init 2.42) |
| fsc: barrier before leader FSC | 0.02 [b0 0.02, b1 0.00] | 0.02 [b0 0.02, b1 0.00] | 0.02 [b0 0.00, b1 0.02] |
| fsc: leader getFSC | 5.41 [b0 2.68, b1 2.73] |  |  |
| fsc: leader randomizePhasesBeyond | 4.55 [b0 2.33, b1 2.21] |  |  |
| fsc: leader read half maps | 0.68 [b0 0.34, b1 0.34] |  |  |
| fsc: leader solvent-corrected FSC (total) | 11.06 [b0 5.57, b1 5.50] |  |  |
| BP: applyPointGroupSymmetry | 0.00 | 0.00 | 0.00 |
| BP: enforceHermitianSymmetry |  | 0.00 | 0.00 |
| E: barrier after angular errors | 0.00 | 0.00 | 0.00 |
| E: barrier after set-up | 5.85 | 0.00 | 0.04 |
| E: barrier before tunable objects | 0.55 | 0.00 | 0.01 |
| E: calculateExpectedAngularErrors | 1.85 | 1.85 | 1.85 |
| it: barrier after E | 0.01 | 0.00 | 0.00 |
| it: combineAllWeightedSums | 0.00 | 0.00 | 0.00 |
| it: expectation() | 72.46 | 72.46 | 72.46 |
| it: maximization() | 1.08 | 1.08 | 1.08 |
| it: solventFlatten | 0.00 | 0.00 | 0.00 |
| it: symmetriseReconstructions | 0.00 | 0.00 | 0.00 |
| it: unregularised map + solvent-corrected FSC | 12.55 | 12.55 | 12.55 |
| it: updateCurrentResolution | 0.00 | 0.00 | 0.00 |
| run: iterate() | 87.42 | 86.79 | 86.79 |
| I: initialiseSigma2Noise |  |  (init 0.00) |  |
| W: MlModel::write (total) |  | 0.68 (init 0.68) | 0.69 (init 0.68) |
| W: model maps (copy + write) |  | 0.65 (init 0.66) | 0.67 (init 0.66) |
| BP: reconstruct (total) |  | 0.87 [b0 0.47, b1 0.40] | 0.89 [b0 0.50, b1 0.40] |
| BP: updateSSNRarrays |  | 0.06 [b0 0.03, b1 0.02] | 0.06 [b0 0.03, b1 0.03] |
| E: projector setMdlDim + initMdl (upload) |  | 0.55 [b0 0.07, b1 0.06, b2 0.06, b3 0.06, b4 0.06, b5 0.06, b6 0.06, b7 0.06, b8 0.06] | 0.54 [b0 0.07, b1 0.06, b2 0.06, b3 0.06, b4 0.06, b5 0.06, b6 0.06, b7 0.06, b8 0.06] |
| P: body mask x Iref + selfTranslate (host) |  | 4.27 [b0 0.49, b1 0.47, b2 0.47, b3 0.47, b4 0.48, b5 0.48, b6 0.49, b7 0.46, b8 0.46] | 4.28 [b0 0.49, b1 0.47, b2 0.46, b3 0.47, b4 0.48, b5 0.47, b6 0.48, b7 0.47, b8 0.47] |
| P: computeFourierTransformMap |  | 1.38 [b0 0.24, b1 0.16, b2 0.18, b3 0.15, b4 0.14, b5 0.14, b6 0.13, b7 0.12, b8 0.13] | 1.33 [b0 0.24, b1 0.16, b2 0.17, b3 0.14, b4 0.14, b5 0.13, b6 0.12, b7 0.11, b8 0.12] |
| acc: estimate per body/class |  | 1.85 [b0 0.30, b1 0.46, b2 1.08] |  |
| fsc: follower write unfil half map |  | 0.18 [b0 0.09, b1 0.09] | 0.18 [b0 0.09, b1 0.10] |
| rc: GPU chain (I49) |  | 0.87 [b0 0.47, b1 0.40] | 0.89 [b0 0.50, b1 0.40] |
| E: GPU bundle + setupFixedSizedObjects |  | 0.55 | 0.54 |
| E: GPU device sync after set-up |  | 0.00 | 0.00 |
| E: GPU optimiser create + resetData |  | 0.00 | 0.00 |
| E: GPU setupTunableSizedObjects |  | 0.00 | 0.00 |
| E: H10 wait for GPU turn |  | 30.90 |  |
| E: expectationSetup |  | 5.85 | 5.81 |
| E: expectationSetupCheckMemory |  | 0.00 | 0.00 |
| E: expectationSomeParticles |  | 33.10 | 30.83 |
| E: follower wait for job reply |  | 0.04 | 0.04 |
| E: malloc_trim |  | 0.00 | 0.00 |
| E: setFourierTransformMaps |  | 5.73 | 5.68 |
| E: teardown delete optimisers + bundles |  | 0.00 | 0.00 |
| E: teardown getMdlData + host sum |  | 0.14 | 0.18 |
| E: teardown syncAllBackprojects |  | 0.00 | 0.00 |
| E: updateAngularSampling |  | 0.00 | 0.00 |
| E: wsum_model.initZeros |  | 0.12 | 0.12 |
| M: maximizationOtherParameters |  | 0.00 | 0.00 |
| it: write (model, follower) |  | 0.68 | 0.70 |

### U7 follower 1: particle-loop worker time by stage and body (thread-summed s; loop wall 33.1 s, --j 2)

| stage | body 0 | body 1 | total | cpu/wall |
|---|---:|---:|---:|---:|
| priors | 9.82 | 9.75 | 19.57 | 1.00 |
| image read | 0.18 | 0.18 | 0.36 | 1.00 |
| image mask/normalise/FFT | 1.46 | 1.41 | 2.87 | 0.99 |
| image power spectrum | 0.07 | 0.08 | 0.15 | 1.00 |
| CTF | 0.22 | 0.07 | 0.29 | 1.00 |
| image rest (aberration/MTF/window) | 0.08 | 0.07 | 0.15 | 1.00 |
| sub: other-body projection | 5.10 | 5.13 | 10.23 | 1.00 |
| sub: shift + sum | 2.38 | 2.38 | 4.76 | 1.00 |
| sub: CTF/aberration/MTF | 0.05 | 0.05 | 0.10 | 1.00 |
| sub: unmasked subtract | 0.05 | 0.05 | 0.11 | 1.00 |
| sub: mask iFFT/mask/FFT pair | 4.45 | 4.44 | 8.89 | 1.00 |
| sub: masked subtract + residual shifts | 1.73 | 1.84 | 3.57 | 1.00 |
| coarse diff2 | 0.82 | 0.82 | 1.64 | 1.00 |
| coarse weights | 1.87 | 1.87 | 3.74 | 1.00 |
| fine setup | 0.04 | 0.05 | 0.08 | 1.00 |
| fine diff2 | 0.78 | 0.79 | 1.57 | 1.00 |
| fine weights | 0.82 | 1.21 | 2.03 | 1.00 |
| wsum: shifted images | 0.05 | 0.05 | 0.10 | 1.00 |
| wsum: init | 0.00 | 0.00 | 0.01 | 1.01 |
| wsum: collect2 + metadata | 0.12 | 0.12 | 0.25 | 1.00 |
| wsum: host prep | 0.44 | 0.43 | 0.87 | 0.96 |
| wsum: eulers + sorted weights | 0.04 | 0.05 | 0.08 | 0.99 |
| wsum: wavg + BP (launch + sync) | 0.44 | 0.99 | 1.43 | 0.95 |
| wsum: post loops | 0.01 | 0.01 | 0.01 | 1.03 |
| wsum: dLL | 0.02 | 0.02 | 0.05 | 1.00 |
| wsum: critical section | 0.00 | 0.00 | 0.01 | 1.01 |
| *(parent) getFourierTransformsAndCtfs* | 25.65 | 25.49 | 51.14 | |
| *(parent) storeWeightedSums* | 1.15 | 1.70 | 2.86 | |

Per-particle total 63.21 s over 3000 particles; leaf stages 62.94 s (99.6%); worker capacity 2 x loop wall = 66.2 s.

Groups: other-body subtraction 27.7 s (44.0%), priors 19.6 s (31.1%), coarse scoring 5.4 s (8.6%), fine scoring 3.7 s (5.9%), image read/prep/FFT 3.4 s (5.4%), weighted sums + BP 2.8 s (4.5%), CTF + aberration (image) 0.4 s (0.7%)

### U7 follower 2: particle-loop worker time by stage and body (thread-summed s; loop wall 30.8 s, --j 2)

| stage | body 0 | body 1 | total | cpu/wall |
|---|---:|---:|---:|---:|
| priors | 9.43 | 9.34 | 18.76 | 1.00 |
| image read | 0.17 | 0.17 | 0.34 | 1.00 |
| image mask/normalise/FFT | 1.42 | 1.38 | 2.80 | 1.00 |
| image power spectrum | 0.07 | 0.07 | 0.15 | 1.00 |
| CTF | 0.21 | 0.06 | 0.27 | 1.00 |
| image rest (aberration/MTF/window) | 0.08 | 0.08 | 0.16 | 1.01 |
| sub: other-body projection | 4.80 | 4.80 | 9.60 | 1.00 |
| sub: shift + sum | 2.15 | 2.13 | 4.28 | 1.00 |
| sub: CTF/aberration/MTF | 0.05 | 0.05 | 0.09 | 1.00 |
| sub: unmasked subtract | 0.05 | 0.05 | 0.10 | 1.00 |
| sub: mask iFFT/mask/FFT pair | 4.01 | 3.96 | 7.97 | 1.00 |
| sub: masked subtract + residual shifts | 1.61 | 1.66 | 3.27 | 1.00 |
| coarse diff2 | 0.75 | 0.73 | 1.48 | 1.00 |
| coarse weights | 1.99 | 1.99 | 3.98 | 1.00 |
| fine setup | 0.03 | 0.04 | 0.08 | 1.00 |
| fine diff2 | 0.70 | 0.72 | 1.42 | 1.00 |
| fine weights | 0.83 | 1.26 | 2.09 | 1.00 |
| wsum: shifted images | 0.05 | 0.05 | 0.09 | 1.00 |
| wsum: init | 0.00 | 0.00 | 0.01 | 1.00 |
| wsum: collect2 + metadata | 0.12 | 0.12 | 0.24 | 1.00 |
| wsum: host prep | 0.43 | 0.42 | 0.85 | 0.93 |
| wsum: eulers + sorted weights | 0.03 | 0.04 | 0.07 | 1.00 |
| wsum: wavg + BP (launch + sync) | 0.45 | 1.02 | 1.47 | 0.89 |
| wsum: post loops | 0.01 | 0.01 | 0.01 | 1.00 |
| wsum: dLL | 0.02 | 0.02 | 0.05 | 1.00 |
| wsum: critical section | 0.00 | 0.00 | 0.01 | 1.00 |
| *(parent) getFourierTransformsAndCtfs* | 24.08 | 23.79 | 47.87 | |
| *(parent) storeWeightedSums* | 1.13 | 1.71 | 2.84 | |

Per-particle total 59.88 s over 3000 particles; leaf stages 59.63 s (99.6%); worker capacity 2 x loop wall = 61.7 s.

Groups: other-body subtraction 25.3 s (42.4%), priors 18.8 s (31.5%), coarse scoring 5.5 s (9.1%), fine scoring 3.6 s (6.0%), image read/prep/FFT 3.3 s (5.5%), weighted sums + BP 2.8 s (4.7%), CTF + aberration (image) 0.4 s (0.7%)

### U7: counters by body (followers 1+2, iteration 7)

| counter | b0 | b1 | b2 | b3+ / none | ranks |
|---|---:|---:|---:|---:|---|
| acc_reuse_on | 1 | 1 | 1 |  | 1 |
| bb3_dense | 221184000 | 221184000 |  |  | 1,2 |
| bb3_touched | 7110 | 12188 |  |  | 1,2 |
| bp_calls_bp8 | 6000 | 6000 |  |  | 1,2 |
| bp_calls_total | 6000 | 6000 |  |  | 1,2 |
| bp_orient | 59136 | 119696 |  |  | 1,2 |
| bp_split_ranges | 6000 | 6000 |  |  | 1,2 |
| bp_trans | 600000 | 600000 |  |  | 1,2 |
| bproj_bytes | 119815200 | 119815200 | 119815200 |  | 1,2 |
| coarse_dirpsi | 1071018 | 1071660 |  |  | 1,2 |
| coarse_samples | 26775450 | 26791500 |  |  | 1,2 |
| coarse_trans | 150000 | 150000 |  |  | 1,2 |
| fd1 | 6000 | 6000 |  |  | 1,2 |
| fd1_shiftlist | 6000 | 6000 |  |  | 1,2 |
| fd3 | 6000 | 6000 |  |  | 1,2 |
| fine_elide | 6000 | 6000 |  |  | 1,2 |
| fine_orient | 59136 | 119696 |  |  | 1,2 |
| fine_samples | 5913600 | 11969600 |  |  | 1,2 |
| h11_recv |  |  |  | 302 | 0 |
| h11_sleeps |  |  |  | 410544 | 0 |
| h14_img_inactive | 6000 | 6000 |  |  | 1,2 |
| h14_wdiff_on | 6000 | 6000 |  |  | 1,2 |
| h7s10_off | 6000 | 6000 |  |  | 1,2 |
| i49_recon_gpu | 4 | 4 |  |  | 1,2 |
| i49_symm_none |  |  |  | 6 | 0,1,2 |
| mstep_body_fixed_skip |  |  | 6 |  | 0,1,2 |
| part_body | 6000 | 6000 |  |  | 1,2 |
| part_body_fixed_skip |  |  | 6000 |  | 1,2 |
| prior_calls | 6000 | 6000 |  | 2 | 1,2 |
| prior_dirs_kept | 178503 | 178610 |  | 56 | 1,2 |
| prior_ndir_grid | 73728000 | 73728000 |  | 24576 | 1,2 |
| prior_psis_kept | 36000 | 36000 |  | 10 | 1,2 |
| prior_stock_scan | 6000 | 6000 |  | 2 | 1,2 |
| proj_upload_bytes | 159753600 | 159753600 | 159753600 | 958521600 | 1,2 |
| proj_voxels | 9984600 | 9984600 | 9984600 | 59907600 | 1,2 |
| sub_maskfft | 6000 | 6000 |  |  | 1,2 |
| sub_maskfft_pix | 497664000 | 497664000 |  |  | 1,2 |
| sub_proj | 12000 | 12000 |  |  | 1,2 |
| sub_proj_pix | 272208000 | 272208000 |  |  | 1,2 |
| sub_proj_variant | 12000 | 12000 |  |  | 1,2 |
| sub_repeat_variant |  | 6000 |  |  | 1,2 |
| sub_src_fixed | 6000 | 6000 |  |  | 1,2 |
| sub_target_img | 6000 | 6000 |  |  | 1,2 |
| sub_unmasked | 6000 | 6000 |  |  | 1,2 |

### U7: notes

- r0 it0 t=0.0s: `bodies	nr_bodies=3	ppref_entries=9	norm_body_mask_overlap=0`
- r0 it0 t=0.0s: `overlap	target=0	source=1	ppref=3	variant=1`
- r0 it0 t=0.0s: `overlap	target=0	source=2	ppref=4	variant=1`
- r0 it0 t=0.0s: `overlap	target=1	source=0	ppref=5	variant=1`
- r0 it0 t=0.0s: `overlap	target=1	source=2	ppref=6	variant=1`
- r0 it0 t=0.0s: `overlap	target=2	source=0	ppref=7	variant=1`
- r0 it0 t=0.0s: `overlap	target=2	source=1	ppref=8	variant=1`
- r0 it7 t=7.9s: `i59	defer=0	accasync=1`
- r0 it7 t=9.7s: `body_state	body=0	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r0 it7 t=9.7s: `body_state	body=1	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r0 it7 t=9.7s: `body_state	body=2	fixed=1	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r0 it7 t=9.7s: `estep	current_size=212	healpix_order=5	psi_step=1.875	offset_step=0.791437	offset_range=2.34223	h10_turns_this_iter=1	h10_prev=-1	h10_next=-1	has_converged=0	h13_host_threads=2`
- r0 it7 t=9.7s: `mem	E-step start	host_rss_MiB=2404	host_hwm_MiB=3486	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it7 t=10.3s: `mem	after pool set-up	host_rss_MiB=2404	host_hwm_MiB=3486	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it7 t=87.1s: `mem	before maximization	host_rss_MiB=2405	host_hwm_MiB=3502	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it7 t=88.1s: `mem	after maximization	host_rss_MiB=2405	host_hwm_MiB=3502	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it7 t=88.1s: `i49_maskcache	not reached: solventFlatten returns before the cache for nr_bodies>1`
- r1 it0 t=0.0s: `bodies	nr_bodies=3	ppref_entries=9	norm_body_mask_overlap=0`
- r1 it0 t=0.0s: `overlap	target=0	source=1	ppref=3	variant=1`
- r1 it0 t=0.0s: `overlap	target=0	source=2	ppref=4	variant=1`
- r1 it0 t=0.0s: `overlap	target=1	source=0	ppref=5	variant=1`
- r1 it0 t=0.0s: `overlap	target=1	source=2	ppref=6	variant=1`
- r1 it0 t=0.0s: `overlap	target=2	source=0	ppref=7	variant=1`
- r1 it0 t=0.0s: `overlap	target=2	source=1	ppref=8	variant=1`
- r1 it7 t=8.3s: `i59	defer=0	accasync=1`
- r1 it7 t=10.1s: `body_state	body=0	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r1 it7 t=10.1s: `body_state	body=1	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r1 it7 t=10.1s: `body_state	body=2	fixed=1	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r1 it7 t=10.1s: `estep	current_size=212	healpix_order=5	psi_step=1.875	offset_step=0.791437	offset_range=2.34223	h10_turns_this_iter=1	h10_prev=2	h10_next=-1	has_converged=0	h13_host_threads=2`
- r1 it7 t=10.1s: `mem	E-step start	host_rss_MiB=3631	host_hwm_MiB=3631	dev_free_MiB=7574	dev_total_MiB=7810`
- r1 it7 t=10.1s: `h14_imgcache	active=0	preread=0	nr_bodies=3	gpus=1`
- r1 it7 t=10.7s: `pool	bundle=0	threads_on_device=2	free_share_MiB=2831	required_free_MiB=977	pool_MiB=1854	ppref_entries=9	bpref_entries=3`
- r1 it7 t=10.7s: `mem	after pool set-up	host_rss_MiB=3631	host_hwm_MiB=3706	dev_free_MiB=1860	dev_total_MiB=7810`
- r1 it7 t=74.8s: `mem	before E-step teardown	host_rss_MiB=3734	host_hwm_MiB=3734	dev_free_MiB=4746	dev_total_MiB=7810`
- r1 it7 t=87.5s: `mem	before maximization	host_rss_MiB=3656	host_hwm_MiB=4019	dev_free_MiB=7558	dev_total_MiB=7810`
- r1 it7 t=88.5s: `mem	after maximization	host_rss_MiB=3656	host_hwm_MiB=4019	dev_free_MiB=7558	dev_total_MiB=7810`
- r1 it7 t=88.5s: `i49_maskcache	not reached: solventFlatten returns before the cache for nr_bodies>1`
- r2 it0 t=0.0s: `bodies	nr_bodies=3	ppref_entries=9	norm_body_mask_overlap=0`
- r2 it0 t=0.0s: `overlap	target=0	source=1	ppref=3	variant=1`
- r2 it0 t=0.0s: `overlap	target=0	source=2	ppref=4	variant=1`
- r2 it0 t=0.0s: `overlap	target=1	source=0	ppref=5	variant=1`
- r2 it0 t=0.0s: `overlap	target=1	source=2	ppref=6	variant=1`
- r2 it0 t=0.0s: `overlap	target=2	source=0	ppref=7	variant=1`
- r2 it0 t=0.0s: `overlap	target=2	source=1	ppref=8	variant=1`
- r2 it7 t=8.3s: `i59	defer=0	accasync=1`
- r2 it7 t=10.1s: `body_state	body=0	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r2 it7 t=10.1s: `body_state	body=1	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r2 it7 t=10.1s: `body_state	body=2	fixed=1	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r2 it7 t=10.1s: `estep	current_size=212	healpix_order=5	psi_step=1.875	offset_step=0.791437	offset_range=2.34223	h10_turns_this_iter=1	h10_prev=-1	h10_next=1	has_converged=0	h13_host_threads=2`
- r2 it7 t=10.1s: `mem	E-step start	host_rss_MiB=3628	host_hwm_MiB=3631	dev_free_MiB=7574	dev_total_MiB=7810`
- r2 it7 t=10.1s: `h14_imgcache	active=0	preread=0	nr_bodies=3	gpus=1`
- r2 it7 t=10.7s: `pool	bundle=0	threads_on_device=2	free_share_MiB=2922	required_free_MiB=977	pool_MiB=1945	ppref_entries=9	bpref_entries=3`
- r2 it7 t=10.7s: `mem	after pool set-up	host_rss_MiB=3628	host_hwm_MiB=3703	dev_free_MiB=1860	dev_total_MiB=7810`
- r2 it7 t=41.6s: `mem	before E-step teardown	host_rss_MiB=3728	host_hwm_MiB=3728	dev_free_MiB=1852	dev_total_MiB=7810`
- r2 it7 t=87.5s: `mem	before maximization	host_rss_MiB=3651	host_hwm_MiB=4014	dev_free_MiB=7558	dev_total_MiB=7810`
- r2 it7 t=88.5s: `mem	after maximization	host_rss_MiB=3651	host_hwm_MiB=4014	dev_free_MiB=7558	dev_total_MiB=7810`
- r2 it7 t=88.5s: `i49_maskcache	not reached: solventFlatten returns before the cache for nr_bodies>1`

Header: r0 rank=0 wall_s=89.021 host_hwm_MiB=3502 ru_maxrss_MiB=3502 utime_s=24.878 stime_s=6.197; r1 rank=1 wall_s=89.461 host_hwm_MiB=4019 ru_maxrss_MiB=4019 utime_s=87.659 stime_s=7.547; r2 rank=2 wall_s=89.471 host_hwm_MiB=4014 ru_maxrss_MiB=4014 utime_s=114.968 stime_s=7.469

## U12 (C arm): serial phases per rank, wall s (iteration 12; init = iteration 0)

| phase | rank 0 | rank 1 | rank 2 |
|---|---:|---:|---:|
| I: Bcast sigma2_noise (waits for rank 1) |  (init 0.00) |  (init 0.00) |  (init 0.00) |
| I: initial write |  (init 0.07) |  (init 1.09) |  (init 1.04) |
| I: initialiseGeneral |  (init 0.05) |  (init 0.05) |  (init 0.05) |
| I: initialiseWorkLoad |  (init 0.00) |  (init 0.11) |  (init 0.11) |
| I: sampling.initialise |  (init 0.05) |  (init 0.05) |  (init 0.05) |
| I: wsum_model.initialise |  (init 0.00) |  (init 0.00) |  (init 0.00) |
| W: MlOptimiser::write (total) | 0.05 (init 0.07) | 0.98 (init 1.09) | 1.02 (init 1.04) |
| run: initialise() |  (init 1.51) |  (init 2.97) |  (init 2.91) |
| fsc: barrier before leader FSC | 0.00 | 0.00 | 0.00 |
| fsc: leader getFSC | 2.55 |  |  |
| fsc: leader randomizePhasesBeyond | 2.31 |  |  |
| fsc: leader read half maps | 0.34 |  |  |
| fsc: leader solvent-corrected FSC (total) | 5.39 |  |  |
| BP: applyPointGroupSymmetry | 0.00 | 0.00 | 0.00 |
| BP: enforceHermitianSymmetry |  | 0.00 | 0.00 |
| E: barrier after angular errors | 0.00 | 0.00 | 0.00 |
| E: barrier after set-up | 5.83 | 0.12 | 0.00 |
| E: barrier before tunable objects | 0.58 | 0.00 | 0.00 |
| E: calculateExpectedAngularErrors | 1.61 | 1.61 | 1.61 |
| it: barrier after E | 0.01 | 0.00 | 0.00 |
| it: combineAllWeightedSums | 0.00 | 0.00 | 0.00 |
| it: expectation() | 191.64 | 191.65 | 191.65 |
| it: maximization() | 0.63 | 0.64 | 0.64 |
| it: solventFlatten | 0.00 | 0.00 | 0.00 |
| it: symmetriseReconstructions | 0.00 | 0.00 | 0.00 |
| it: unregularised map + solvent-corrected FSC | 6.18 | 6.17 | 6.17 |
| it: updateCurrentResolution | 0.00 | 0.00 | 0.00 |
| run: iterate() | 200.51 | 199.48 | 199.54 |
| I: initialiseSigma2Noise |  |  (init 0.00) |  |
| W: MlModel::write (total) |  | 0.84 (init 0.94) | 0.87 (init 0.89) |
| W: model maps (copy + write) |  | 0.64 (init 0.72) | 0.65 (init 0.66) |
| BP: reconstruct (total) |  | 0.50 | 0.50 |
| BP: updateSSNRarrays |  | 0.05 | 0.04 |
| E: projector setMdlDim + initMdl (upload) |  | 0.58 [b0 0.08, b1 0.07, b2 0.07, b3 0.06, b4 0.06, b5 0.06, b6 0.06, b7 0.06, b8 0.06] | 0.58 [b0 0.08, b1 0.07, b2 0.07, b3 0.06, b4 0.06, b5 0.05, b6 0.05, b7 0.07, b8 0.06] |
| P: body mask x Iref + selfTranslate (host) |  | 4.37 [b0 0.54, b1 0.50, b2 0.45, b3 0.47, b4 0.47, b5 0.50, b6 0.48, b7 0.49, b8 0.47] | 4.36 [b0 0.53, b1 0.54, b2 0.49, b3 0.48, b4 0.45, b5 0.50, b6 0.47, b7 0.46, b8 0.45] |
| P: computeFourierTransformMap |  | 1.10 [b0 0.22, b1 0.11, b2 0.11, b3 0.11, b4 0.11, b5 0.11, b6 0.11, b7 0.11, b8 0.11] | 1.24 [b0 0.23, b1 0.12, b2 0.15, b3 0.11, b4 0.16, b5 0.11, b6 0.11, b7 0.12, b8 0.13] |
| acc: estimate per body/class |  | 1.61 [b0 0.29, b1 0.46, b2 0.87] |  |
| fsc: follower write unfil half map |  | 0.09 | 0.09 |
| rc: GPU chain (I49) |  | 0.50 | 0.50 |
| E: GPU bundle + setupFixedSizedObjects |  | 0.58 | 0.58 |
| E: GPU device sync after set-up |  | 0.00 | 0.00 |
| E: GPU optimiser create + resetData |  | 0.00 | 0.00 |
| E: GPU setupTunableSizedObjects |  | 0.00 | 0.00 |
| E: H10 wait for GPU turn |  | 82.23 |  |
| E: expectationSetup |  | 5.71 | 5.83 |
| E: expectationSetupCheckMemory |  | 0.05 | 0.04 |
| E: expectationSomeParticles |  | 101.12 | 82.17 |
| E: follower wait for job reply |  | 0.03 | 0.03 |
| E: malloc_trim |  | 0.00 | 0.00 |
| E: setFourierTransformMaps |  | 5.57 | 5.69 |
| E: teardown delete optimisers + bundles |  | 0.00 | 0.00 |
| E: teardown getMdlData + host sum |  | 0.16 | 0.16 |
| E: teardown syncAllBackprojects |  | 0.00 | 0.00 |
| E: updateAngularSampling |  | 0.00 | 0.00 |
| E: wsum_model.initZeros |  | 0.14 | 0.14 |
| M: maximizationOtherParameters |  | 0.00 | 0.00 |
| it: write (model, follower) |  | 0.98 | 1.02 |

### U12 follower 1: particle-loop worker time by stage and body (thread-summed s; loop wall 101.1 s, --j 2)

| stage | body 0 | total | cpu/wall |
|---|---:|---:|---:|
| priors | 170.22 | 170.22 | 1.00 |
| image read | 0.29 | 0.29 | 1.00 |
| image mask/normalise/FFT | 2.91 | 2.91 | 0.99 |
| image power spectrum | 0.09 | 0.09 | 1.00 |
| CTF | 0.24 | 0.24 | 1.00 |
| image rest (aberration/MTF/window) | 0.13 | 0.13 | 1.01 |
| sub: other-body projection | 7.02 | 7.02 | 1.00 |
| sub: shift + sum | 2.41 | 2.41 | 1.00 |
| sub: CTF/aberration/MTF | 0.06 | 0.06 | 1.00 |
| sub: unmasked subtract | 0.07 | 0.07 | 1.00 |
| sub: mask iFFT/mask/FFT pair | 4.32 | 4.32 | 1.00 |
| sub: masked subtract + residual shifts | 1.74 | 1.74 | 1.00 |
| coarse diff2 | 0.89 | 0.89 | 1.00 |
| coarse weights | 1.51 | 1.51 | 1.00 |
| fine setup | 0.07 | 0.07 | 1.00 |
| fine diff2 | 0.70 | 0.70 | 1.00 |
| fine weights | 0.70 | 0.70 | 1.00 |
| wsum: shifted images | 0.05 | 0.05 | 1.00 |
| wsum: init | 0.01 | 0.01 | 1.00 |
| wsum: collect2 + metadata | 0.13 | 0.13 | 1.00 |
| wsum: host prep | 0.50 | 0.50 | 0.99 |
| wsum: eulers + sorted weights | 0.06 | 0.06 | 1.00 |
| wsum: wavg + BP (launch + sync) | 1.05 | 1.05 | 0.98 |
| wsum: post loops | 0.01 | 0.01 | 1.00 |
| wsum: dLL | 0.04 | 0.04 | 1.00 |
| wsum: critical section | 0.01 | 0.01 | 1.00 |
| *(parent) getFourierTransformsAndCtfs* | 189.54 | 189.54 | |
| *(parent) storeWeightedSums* | 1.86 | 1.86 | |

Per-particle total 195.38 s over 3000 particles; leaf stages 195.20 s (99.9%); worker capacity 2 x loop wall = 202.2 s.

Groups: priors 170.2 s (87.2%), other-body subtraction 15.6 s (8.0%), image read/prep/FFT 3.3 s (1.7%), coarse scoring 2.4 s (1.2%), weighted sums + BP 1.8 s (0.9%), fine scoring 1.5 s (0.8%), CTF + aberration (image) 0.4 s (0.2%)

### U12 follower 2: particle-loop worker time by stage and body (thread-summed s; loop wall 82.2 s, --j 2)

| stage | body 0 | total | cpu/wall |
|---|---:|---:|---:|
| priors | 136.37 | 136.37 | 1.00 |
| image read | 0.27 | 0.27 | 1.00 |
| image mask/normalise/FFT | 2.76 | 2.76 | 1.00 |
| image power spectrum | 0.08 | 0.08 | 1.00 |
| CTF | 0.22 | 0.22 | 1.00 |
| image rest (aberration/MTF/window) | 0.13 | 0.13 | 1.01 |
| sub: other-body projection | 6.64 | 6.64 | 1.00 |
| sub: shift + sum | 2.23 | 2.23 | 1.00 |
| sub: CTF/aberration/MTF | 0.05 | 0.05 | 1.00 |
| sub: unmasked subtract | 0.06 | 0.06 | 1.00 |
| sub: mask iFFT/mask/FFT pair | 4.02 | 4.02 | 1.00 |
| sub: masked subtract + residual shifts | 1.62 | 1.62 | 1.00 |
| coarse diff2 | 0.80 | 0.80 | 1.00 |
| coarse weights | 1.57 | 1.57 | 1.00 |
| fine setup | 0.06 | 0.06 | 1.00 |
| fine diff2 | 0.62 | 0.62 | 1.00 |
| fine weights | 0.72 | 0.72 | 1.00 |
| wsum: shifted images | 0.05 | 0.05 | 1.00 |
| wsum: init | 0.01 | 0.01 | 1.00 |
| wsum: collect2 + metadata | 0.12 | 0.12 | 1.00 |
| wsum: host prep | 0.47 | 0.47 | 0.99 |
| wsum: eulers + sorted weights | 0.05 | 0.05 | 1.00 |
| wsum: wavg + BP (launch + sync) | 1.05 | 1.05 | 0.97 |
| wsum: post loops | 0.01 | 0.01 | 1.00 |
| wsum: dLL | 0.03 | 0.03 | 1.00 |
| wsum: critical section | 0.01 | 0.01 | 1.00 |
| *(parent) getFourierTransformsAndCtfs* | 154.50 | 154.50 | |
| *(parent) storeWeightedSums* | 1.82 | 1.82 | |

Per-particle total 160.18 s over 3000 particles; leaf stages 160.02 s (99.9%); worker capacity 2 x loop wall = 164.3 s.

Groups: priors 136.4 s (85.2%), other-body subtraction 14.6 s (9.1%), image read/prep/FFT 3.1 s (1.9%), coarse scoring 2.4 s (1.5%), weighted sums + BP 1.8 s (1.1%), fine scoring 1.4 s (0.9%), CTF + aberration (image) 0.3 s (0.2%)

### U12: counters by body (followers 1+2, iteration 12)

| counter | b0 | b1 | b2 | b3+ / none | ranks |
|---|---:|---:|---:|---:|---|
| acc_reuse_on | 1 | 1 | 1 |  | 1 |
| bb3_dense | 3538944000 |  |  |  | 1,2 |
| bb3_touched | 19492 |  |  |  | 1,2 |
| bp_calls_bp8 | 6000 |  |  |  | 1,2 |
| bp_calls_total | 6000 |  |  |  | 1,2 |
| bp_orient | 236552 |  |  |  | 1,2 |
| bp_split_ranges | 6000 |  |  |  | 1,2 |
| bp_trans | 216000 |  |  |  | 1,2 |
| bproj_bytes | 130112424 | 130112424 | 130112424 |  | 1,2 |
| coarse_dirpsi | 1073706 |  |  |  | 1,2 |
| coarse_samples | 9663354 |  |  |  | 1,2 |
| coarse_trans | 54000 |  |  |  | 1,2 |
| fd1 | 6000 |  |  |  | 1,2 |
| fd1_shiftlist | 6000 |  |  |  | 1,2 |
| fd3 | 6000 |  |  |  | 1,2 |
| fine_elide | 6000 |  |  |  | 1,2 |
| fine_orient | 236552 |  |  |  | 1,2 |
| fine_samples | 8515872 |  |  |  | 1,2 |
| h11_recv |  |  |  | 302 | 0 |
| h11_sleeps |  |  |  | 1186121 | 0 |
| h14_img_inactive | 6000 |  |  |  | 1,2 |
| h14_wdiff_on | 6000 |  |  |  | 1,2 |
| h7s10_off | 6000 |  |  |  | 1,2 |
| i49_recon_gpu | 4 |  |  |  | 1,2 |
| i49_symm_none |  |  |  | 3 | 0,1,2 |
| mstep_body_fixed_skip |  | 6 | 6 |  | 0,1,2 |
| part_body | 6000 |  |  |  | 1,2 |
| part_body_fixed_skip |  | 6000 | 6000 |  | 1,2 |
| prior_calls | 6000 |  |  | 2 | 1,2 |
| prior_dirs_kept | 178951 |  |  | 56 | 1,2 |
| prior_ndir_grid | 1179648000 |  |  | 393216 | 1,2 |
| prior_psis_kept | 36000 |  |  | 10 | 1,2 |
| prior_stock_scan | 6000 |  |  | 2 | 1,2 |
| proj_upload_bytes | 173483232 | 173483232 | 173483232 | 1040899392 | 1,2 |
| proj_voxels | 10842702 | 10842702 | 10842702 | 65056212 | 1,2 |
| sub_maskfft | 6000 |  |  |  | 1,2 |
| sub_maskfft_pix | 497664000 |  |  |  | 1,2 |
| sub_proj | 12000 |  |  |  | 1,2 |
| sub_proj_pix | 287760000 |  |  |  | 1,2 |
| sub_proj_variant | 12000 |  |  |  | 1,2 |
| sub_src_fixed | 12000 |  |  |  | 1,2 |
| sub_target_img | 6000 |  |  |  | 1,2 |
| sub_unmasked | 6000 |  |  |  | 1,2 |

### U12: notes

- r0 it0 t=0.0s: `bodies	nr_bodies=3	ppref_entries=9	norm_body_mask_overlap=0`
- r0 it0 t=0.0s: `overlap	target=0	source=1	ppref=3	variant=1`
- r0 it0 t=0.0s: `overlap	target=0	source=2	ppref=4	variant=1`
- r0 it0 t=0.0s: `overlap	target=1	source=0	ppref=5	variant=1`
- r0 it0 t=0.0s: `overlap	target=1	source=2	ppref=6	variant=1`
- r0 it0 t=0.0s: `overlap	target=2	source=0	ppref=7	variant=1`
- r0 it0 t=0.0s: `overlap	target=2	source=1	ppref=8	variant=1`
- r0 it12 t=8.4s: `i59	defer=0	accasync=1`
- r0 it12 t=10.0s: `body_state	body=0	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r0 it12 t=10.0s: `body_state	body=1	fixed=1	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r0 it12 t=10.0s: `body_state	body=2	fixed=1	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r0 it12 t=10.0s: `estep	current_size=218	healpix_order=7	psi_step=0.46875	offset_step=0.655763	offset_range=0.983644	h10_turns_this_iter=1	h10_prev=-1	h10_next=-1	has_converged=0	h13_host_threads=2`
- r0 it12 t=10.0s: `mem	E-step start	host_rss_MiB=2441	host_hwm_MiB=3533	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it12 t=10.6s: `mem	after pool set-up	host_rss_MiB=2441	host_hwm_MiB=3533	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it12 t=200.4s: `mem	before maximization	host_rss_MiB=2442	host_hwm_MiB=3539	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it12 t=201.0s: `mem	after maximization	host_rss_MiB=2442	host_hwm_MiB=3539	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it12 t=201.0s: `i49_maskcache	not reached: solventFlatten returns before the cache for nr_bodies>1`
- r1 it0 t=0.0s: `bodies	nr_bodies=3	ppref_entries=9	norm_body_mask_overlap=0`
- r1 it0 t=0.0s: `overlap	target=0	source=1	ppref=3	variant=1`
- r1 it0 t=0.0s: `overlap	target=0	source=2	ppref=4	variant=1`
- r1 it0 t=0.0s: `overlap	target=1	source=0	ppref=5	variant=1`
- r1 it0 t=0.0s: `overlap	target=1	source=2	ppref=6	variant=1`
- r1 it0 t=0.0s: `overlap	target=2	source=0	ppref=7	variant=1`
- r1 it0 t=0.0s: `overlap	target=2	source=1	ppref=8	variant=1`
- r1 it12 t=8.8s: `i59	defer=0	accasync=1`
- r1 it12 t=10.4s: `body_state	body=0	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r1 it12 t=10.4s: `body_state	body=1	fixed=1	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r1 it12 t=10.4s: `body_state	body=2	fixed=1	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r1 it12 t=10.4s: `estep	current_size=218	healpix_order=7	psi_step=0.46875	offset_step=0.655763	offset_range=0.983644	h10_turns_this_iter=1	h10_prev=2	h10_next=-1	has_converged=0	h13_host_threads=2`
- r1 it12 t=10.4s: `mem	E-step start	host_rss_MiB=3747	host_hwm_MiB=3778	dev_free_MiB=7574	dev_total_MiB=7810`
- r1 it12 t=10.5s: `h14_imgcache	active=0	preread=0	nr_bodies=3	gpus=1`
- r1 it12 t=11.1s: `pool	bundle=0	threads_on_device=2	free_share_MiB=2795	required_free_MiB=977	pool_MiB=1818	ppref_entries=9	bpref_entries=3`
- r1 it12 t=11.1s: `mem	after pool set-up	host_rss_MiB=3789	host_hwm_MiB=3829	dev_free_MiB=1862	dev_total_MiB=7810`
- r1 it12 t=194.5s: `mem	before E-step teardown	host_rss_MiB=3859	host_hwm_MiB=3859	dev_free_MiB=4746	dev_total_MiB=7810`
- r1 it12 t=200.8s: `mem	before maximization	host_rss_MiB=3775	host_hwm_MiB=4138	dev_free_MiB=7558	dev_total_MiB=7810`
- r1 it12 t=201.4s: `mem	after maximization	host_rss_MiB=3775	host_hwm_MiB=4138	dev_free_MiB=7558	dev_total_MiB=7810`
- r1 it12 t=201.4s: `i49_maskcache	not reached: solventFlatten returns before the cache for nr_bodies>1`
- r2 it0 t=0.0s: `bodies	nr_bodies=3	ppref_entries=9	norm_body_mask_overlap=0`
- r2 it0 t=0.0s: `overlap	target=0	source=1	ppref=3	variant=1`
- r2 it0 t=0.0s: `overlap	target=0	source=2	ppref=4	variant=1`
- r2 it0 t=0.0s: `overlap	target=1	source=0	ppref=5	variant=1`
- r2 it0 t=0.0s: `overlap	target=1	source=2	ppref=6	variant=1`
- r2 it0 t=0.0s: `overlap	target=2	source=0	ppref=7	variant=1`
- r2 it0 t=0.0s: `overlap	target=2	source=1	ppref=8	variant=1`
- r2 it12 t=8.8s: `i59	defer=0	accasync=1`
- r2 it12 t=10.4s: `body_state	body=0	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r2 it12 t=10.4s: `body_state	body=1	fixed=1	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r2 it12 t=10.4s: `body_state	body=2	fixed=1	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r2 it12 t=10.4s: `estep	current_size=218	healpix_order=7	psi_step=0.46875	offset_step=0.655763	offset_range=0.983644	h10_turns_this_iter=1	h10_prev=-1	h10_next=1	has_converged=0	h13_host_threads=2`
- r2 it12 t=10.4s: `mem	E-step start	host_rss_MiB=3744	host_hwm_MiB=3778	dev_free_MiB=7574	dev_total_MiB=7810`
- r2 it12 t=10.5s: `h14_imgcache	active=0	preread=0	nr_bodies=3	gpus=1`
- r2 it12 t=11.1s: `pool	bundle=0	threads_on_device=2	free_share_MiB=2884	required_free_MiB=977	pool_MiB=1907	ppref_entries=9	bpref_entries=3`
- r2 it12 t=11.1s: `mem	after pool set-up	host_rss_MiB=3786	host_hwm_MiB=3826	dev_free_MiB=1862	dev_total_MiB=7810`
- r2 it12 t=93.3s: `mem	before E-step teardown	host_rss_MiB=3863	host_hwm_MiB=3863	dev_free_MiB=1854	dev_total_MiB=7810`
- r2 it12 t=200.8s: `mem	before maximization	host_rss_MiB=3779	host_hwm_MiB=4142	dev_free_MiB=7558	dev_total_MiB=7810`
- r2 it12 t=201.4s: `mem	after maximization	host_rss_MiB=3779	host_hwm_MiB=4142	dev_free_MiB=7558	dev_total_MiB=7810`
- r2 it12 t=201.4s: `i49_maskcache	not reached: solventFlatten returns before the cache for nr_bodies>1`

Header: r0 rank=0 wall_s=202.221 host_hwm_MiB=3539 ru_maxrss_MiB=3539 utime_s=22.015 stime_s=5.767; r1 rank=1 wall_s=202.692 host_hwm_MiB=4138 ru_maxrss_MiB=4138 utime_s=214.796 stime_s=7.393; r2 rank=2 wall_s=202.701 host_hwm_MiB=4142 ru_maxrss_MiB=4142 utime_s=278.038 stime_s=7.082

## J14 (C arm): serial phases per rank, wall s (iteration 14; init = iteration 0)

| phase | rank 0 | rank 1 | rank 2 |
|---|---:|---:|---:|
| I: Bcast sigma2_noise (waits for rank 1) |  (init 0.00) |  (init 0.00) |  (init 0.00) |
| I: initial write |  (init 0.05) |  (init 0.95) |  (init 0.98) |
| I: initialiseGeneral |  (init 0.04) |  (init 0.05) |  (init 0.05) |
| I: initialiseWorkLoad |  (init 0.00) |  (init 0.08) |  (init 0.08) |
| I: sampling.initialise |  (init 0.04) |  (init 0.05) |  (init 0.05) |
| I: wsum_model.initialise |  (init 0.00) |  (init 0.00) |  (init 0.00) |
| W: MlOptimiser::write (total) | 0.07 (init 0.05) | 1.16 (init 0.95) |  (init 0.98) |
| run: initialise() |  (init 1.41) |  (init 2.77) |  (init 2.80) |
| fsc: barrier before leader FSC | 0.06 [b0 0.00, b1 0.00, b2 0.06] | 0.06 [b0 0.00, b1 0.00, b2 0.06] | 0.05 [b0 0.01, b1 0.04, b2 0.00] |
| fsc: leader getFSC | 8.69 [b0 2.95, b1 2.88, b2 2.86] |  |  |
| fsc: leader randomizePhasesBeyond | 7.30 [b0 2.35, b1 2.43, b2 2.52] |  |  |
| fsc: leader read half maps | 1.24 [b0 0.44, b1 0.39, b2 0.41] |  |  |
| fsc: leader solvent-corrected FSC (total) | 17.99 [b0 6.00, b1 5.95, b2 6.04] |  |  |
| BP: applyPointGroupSymmetry | 0.00 | 0.00 | 0.00 |
| BP: enforceHermitianSymmetry | 0.00 | 0.00 | 0.00 |
| E: barrier after angular errors | 0.00 | 0.00 | 0.00 |
| E: barrier after set-up | 5.82 | 0.08 | 0.00 |
| E: barrier before tunable objects | 1.27 | 0.04 | 0.00 |
| E: calculateExpectedAngularErrors | 2.73 | 2.73 | 2.73 |
| it: barrier after E | 0.02 | 0.00 | 0.00 |
| it: combineAllWeightedSums | 0.00 | 0.00 | 0.00 |
| it: combineWeightedSumsTwoRandomHalves | 1.88 | 3.22 | 3.21 |
| it: expectation() | 939.47 | 939.49 | 939.48 |
| it: maximization() | 6.00 | 4.66 | 4.66 |
| it: symmetriseReconstructions | 0.00 | 0.00 | 0.00 |
| it: unregularised map + solvent-corrected FSC | 21.37 | 21.37 | 21.37 |
| it: updateCurrentResolution | 0.00 | 0.00 | 0.00 |
| it: writeTemporaryDataAndWeightArrays | 1.35 | 1.35 | 1.35 |
| run: iterate() | 972.18 | 971.28 | 971.24 |
| I: initialiseSigma2Noise |  |  (init 0.00) |  |
| W: MlModel::write (total) |  | 1.02 (init 0.82) |  (init 0.85) |
| W: model maps (copy + write) |  | 0.77 (init 0.62) |  (init 0.62) |
| BP: reconstruct (total) |  | 2.16 [b0 0.85, b1 0.67, b2 0.65] | 1.72 [b0 0.68, b1 0.52, b2 0.52] |
| BP: updateSSNRarrays |  | 0.25 [b0 0.08, b1 0.08, b2 0.08] |  |
| E: projector setMdlDim + initMdl (upload) |  | 1.23 [b0 0.17, b1 0.14, b2 0.13, b3 0.13, b4 0.13, b5 0.13, b6 0.13, b7 0.14, b8 0.13] | 1.27 [b0 0.18, b1 0.15, b2 0.13, b3 0.14, b4 0.13, b5 0.13, b6 0.14, b7 0.14, b8 0.13] |
| P: body mask x Iref + selfTranslate (host) |  | 3.93 [b0 0.45, b1 0.42, b2 0.42, b3 0.45, b4 0.44, b5 0.44, b6 0.42, b7 0.46, b8 0.43] | 3.92 [b0 0.49, b1 0.44, b2 0.44, b3 0.44, b4 0.41, b5 0.46, b6 0.43, b7 0.41, b8 0.40] |
| P: computeFourierTransformMap |  | 1.46 [b0 0.22, b1 0.15, b2 0.15, b3 0.16, b4 0.16, b5 0.16, b6 0.16, b7 0.15, b8 0.15] | 1.56 [b0 0.22, b1 0.17, b2 0.18, b3 0.17, b4 0.16, b5 0.17, b6 0.17, b7 0.16, b8 0.16] |
| acc: estimate per body/class |  | 2.73 [b0 0.43, b1 0.74, b2 1.56] |  |
| fsc: follower write unfil half map |  | 0.35 [b0 0.14, b1 0.09, b2 0.11] | 0.35 [b0 0.13, b1 0.11, b2 0.10] |
| rc: GPU chain (I49) |  | 2.16 [b0 0.85, b1 0.67, b2 0.65] | 1.72 [b0 0.68, b1 0.52, b2 0.52] |
| E: GPU bundle + setupFixedSizedObjects |  | 1.23 | 1.27 |
| E: GPU device sync after set-up |  | 0.00 | 0.00 |
| E: GPU optimiser create + resetData |  | 0.00 | 0.00 |
| E: GPU setupTunableSizedObjects |  | 0.00 | 0.00 |
| E: H10 wait for GPU turn |  | 450.39 |  |
| E: expectationSetup |  | 5.74 | 5.82 |
| E: expectationSetupCheckMemory |  | 0.04 | 0.04 |
| E: expectationSomeParticles |  | 478.71 | 450.32 |
| E: follower wait for job reply |  | 0.05 | 0.04 |
| E: malloc_trim |  | 0.00 | 0.00 |
| E: setFourierTransformMaps |  | 5.45 | 5.54 |
| E: teardown delete optimisers + bundles |  | 0.00 | 0.00 |
| E: teardown getMdlData + host sum |  | 0.42 | 0.38 |
| E: teardown syncAllBackprojects |  | 0.00 | 0.00 |
| E: updateAngularSampling |  | 0.00 | 0.00 |
| E: wsum_model.initZeros |  | 0.29 | 0.28 |
| M: maximizationOtherParameters |  | 0.00 | 0.00 |
| it: write (model, follower) |  | 1.16 |  |

### J14 follower 1: particle-loop worker time by stage and body (thread-summed s; loop wall 478.7 s, --j 2)

| stage | body 0 | body 1 | body 2 | total | cpu/wall |
|---|---:|---:|---:|---:|---:|
| priors | 143.48 | 143.93 | 141.80 | 429.21 | 1.00 |
| image read | 0.31 | 0.29 | 0.27 | 0.88 | 1.00 |
| image mask/normalise/FFT | 26.68 | 36.23 | 23.08 | 85.99 | 1.00 |
| image power spectrum | 0.00 | 0.00 | 0.00 | 0.01 | 0.97 |
| CTF | 0.41 | 0.15 | 0.14 | 0.70 | 1.00 |
| image rest (aberration/MTF/window) | 0.37 | 0.34 | 0.32 | 1.03 | 1.00 |
| sub: other-body projection | 13.74 | 13.30 | 12.56 | 39.60 | 1.00 |
| sub: shift + sum | 4.31 | 4.29 | 4.35 | 12.94 | 1.00 |
| sub: CTF/aberration/MTF | 0.11 | 0.11 | 0.11 | 0.32 | 1.00 |
| sub: unmasked subtract | 0.13 | 0.13 | 0.12 | 0.38 | 1.00 |
| sub: mask iFFT/mask/FFT pair | 4.58 | 4.52 | 4.47 | 13.56 | 1.00 |
| sub: masked subtract + residual shifts | 3.36 | 3.50 | 3.84 | 10.69 | 1.00 |
| coarse diff2 | 1.39 | 1.36 | 1.34 | 4.10 | 1.00 |
| coarse weights | 2.92 | 6.22 | 9.82 | 18.96 | 1.00 |
| fine setup | 0.07 | 0.30 | 1.00 | 1.38 | 1.00 |
| fine diff2 | 1.09 | 1.73 | 4.40 | 7.23 | 1.00 |
| fine weights | 1.60 | 11.99 | 64.24 | 77.83 | 1.00 |
| wsum: shifted images | 0.11 | 0.12 | 0.18 | 0.40 | 1.00 |
| wsum: init | 0.01 | 0.01 | 0.01 | 0.02 | 1.00 |
| wsum: collect2 + metadata | 0.15 | 0.18 | 0.69 | 1.02 | 1.00 |
| wsum: host prep | 0.88 | 0.88 | 1.09 | 2.84 | 0.98 |
| wsum: eulers + sorted weights | 0.06 | 0.25 | 0.93 | 1.24 | 1.00 |
| wsum: wavg + BP (launch + sync) | 5.63 | 22.04 | 192.07 | 219.74 | 0.96 |
| wsum: post loops | 0.01 | 0.01 | 0.02 | 0.04 | 1.00 |
| wsum: dLL | 0.05 | 0.05 | 0.06 | 0.17 | 1.00 |
| wsum: critical section | 0.01 | 0.01 | 0.01 | 0.03 | 1.00 |
| *(parent) getFourierTransformsAndCtfs* | 197.54 | 206.85 | 191.12 | 595.51 | |
| *(parent) storeWeightedSums* | 6.93 | 23.56 | 195.10 | 225.59 | |

Per-particle total 930.91 s over 3000 particles; leaf stages 930.31 s (99.9%); worker capacity 2 x loop wall = 957.4 s.

Groups: priors 429.2 s (46.1%), weighted sums + BP 225.5 s (24.2%), image read/prep/FFT 86.9 s (9.3%), fine scoring 86.4 s (9.3%), other-body subtraction 77.5 s (8.3%), coarse scoring 23.1 s (2.5%), CTF + aberration (image) 1.7 s (0.2%)

### J14 follower 2: particle-loop worker time by stage and body (thread-summed s; loop wall 450.3 s, --j 2)

| stage | body 0 | body 1 | body 2 | total | cpu/wall |
|---|---:|---:|---:|---:|---:|
| priors | 122.52 | 122.95 | 121.08 | 366.55 | 1.00 |
| image read | 0.29 | 0.28 | 0.26 | 0.83 | 1.00 |
| image mask/normalise/FFT | 34.89 | 31.78 | 29.41 | 96.08 | 1.00 |
| image power spectrum | 0.00 | 0.00 | 0.00 | 0.01 | 0.97 |
| CTF | 0.38 | 0.14 | 0.13 | 0.66 | 1.00 |
| image rest (aberration/MTF/window) | 0.36 | 0.32 | 0.30 | 0.98 | 1.00 |
| sub: other-body projection | 12.85 | 12.60 | 11.69 | 37.15 | 1.00 |
| sub: shift + sum | 3.64 | 3.64 | 3.63 | 10.91 | 1.00 |
| sub: CTF/aberration/MTF | 0.10 | 0.09 | 0.09 | 0.28 | 1.00 |
| sub: unmasked subtract | 0.12 | 0.12 | 0.11 | 0.35 | 1.00 |
| sub: mask iFFT/mask/FFT pair | 3.93 | 3.88 | 3.83 | 11.65 | 1.00 |
| sub: masked subtract + residual shifts | 2.80 | 2.91 | 3.21 | 8.92 | 1.00 |
| coarse diff2 | 1.22 | 1.19 | 1.16 | 3.56 | 1.00 |
| coarse weights | 2.59 | 6.10 | 11.24 | 19.93 | 1.00 |
| fine setup | 0.06 | 0.25 | 0.82 | 1.14 | 1.00 |
| fine diff2 | 0.95 | 1.72 | 4.36 | 7.03 | 1.00 |
| fine weights | 1.57 | 10.67 | 68.92 | 81.15 | 1.00 |
| wsum: shifted images | 0.09 | 0.10 | 0.15 | 0.34 | 1.00 |
| wsum: init | 0.01 | 0.01 | 0.01 | 0.02 | 1.00 |
| wsum: collect2 + metadata | 0.13 | 0.17 | 0.84 | 1.15 | 1.00 |
| wsum: host prep | 0.80 | 0.81 | 0.98 | 2.60 | 0.97 |
| wsum: eulers + sorted weights | 0.05 | 0.21 | 0.81 | 1.07 | 0.99 |
| wsum: wavg + BP (launch + sync) | 3.84 | 22.86 | 198.12 | 224.83 | 0.96 |
| wsum: post loops | 0.01 | 0.01 | 0.02 | 0.03 | 1.00 |
| wsum: dLL | 0.05 | 0.05 | 0.06 | 0.16 | 1.00 |
| wsum: critical section | 0.01 | 0.01 | 0.01 | 0.03 | 1.00 |
| *(parent) getFourierTransformsAndCtfs* | 181.94 | 178.77 | 173.81 | 534.53 | |
| *(parent) storeWeightedSums* | 5.02 | 24.25 | 201.03 | 230.30 | |

Per-particle total 877.93 s over 3000 particles; leaf stages 877.41 s (99.9%); worker capacity 2 x loop wall = 900.6 s.

Groups: priors 366.5 s (41.8%), weighted sums + BP 230.2 s (26.2%), image read/prep/FFT 96.9 s (11.0%), fine scoring 89.3 s (10.2%), other-body subtraction 69.3 s (7.9%), coarse scoring 23.5 s (2.7%), CTF + aberration (image) 1.6 s (0.2%)

### J14: counters by body (followers 1+2, iteration 14)

| counter | b0 | b1 | b2 | b3+ / none | ranks |
|---|---:|---:|---:|---:|---|
| acc_reuse_on | 1 | 1 | 1 |  | 1 |
| bb3_dense | 3538944000 | 3538944000 | 3538944000 |  | 1,2 |
| bb3_touched | 19306 | 94928 | 179321 |  | 1,2 |
| bp_calls_bp8 | 6000 | 6000 | 6000 |  | 1,2 |
| bp_calls_total | 6000 | 6000 | 6000 |  | 1,2 |
| bp_orient | 232424 | 2134592 | 7990192 |  | 1,2 |
| bp_split_ranges | 6000 | 6000 | 6000 |  | 1,2 |
| bp_trans | 216000 | 216000 | 216000 |  | 1,2 |
| bproj_bytes | 296722224 | 296722224 | 296722224 |  | 1,2 |
| coarse_dirpsi | 1053540 | 1114530 | 1075033 |  | 1,2 |
| coarse_samples | 9481860 | 10030770 | 9675297 |  | 1,2 |
| coarse_trans | 54000 | 54000 | 54000 |  | 1,2 |
| fd1 | 6000 | 6000 | 6000 |  | 1,2 |
| fd1_shiftlist | 6000 | 6000 | 6000 |  | 1,2 |
| fd3 | 6000 | 6000 | 6000 |  | 1,2 |
| fine_elide | 6000 | 6000 | 6000 |  | 1,2 |
| fine_orient | 232424 | 2134592 | 7990192 |  | 1,2 |
| fine_samples | 8367264 | 76845312 | 287646912 |  | 1,2 |
| h11_recv |  |  |  | 302 | 0 |
| h11_sleeps |  |  |  | 6023218 | 0 |
| h14_img_inactive | 6000 | 6000 | 6000 |  | 1,2 |
| h14_wdiff_on | 6000 | 6000 | 6000 |  | 1,2 |
| h7s10_off | 6000 | 6000 | 6000 |  | 1,2 |
| i49_recon_gpu | 5 | 5 | 5 |  | 1,2 |
| i49_symm_none |  |  |  | 9 | 0,1,2 |
| part_body | 6000 | 6000 | 6000 |  | 1,2 |
| prior_calls | 6000 | 6000 | 6000 | 2 | 1,2 |
| prior_dirs_kept | 175590 | 185755 | 179323 | 56 | 1,2 |
| prior_ndir_grid | 1179648000 | 1179648000 | 1179648000 | 393216 | 1,2 |
| prior_psis_kept | 36000 | 36000 | 35970 | 10 | 1,2 |
| prior_stock_scan | 6000 | 6000 | 6000 | 2 | 1,2 |
| proj_upload_bytes | 395629632 | 395629632 | 395629632 | 2373777792 | 1,2 |
| proj_voxels | 24726852 | 24726852 | 24726852 | 148361112 | 1,2 |
| sub_maskfft | 6000 | 6000 | 6000 |  | 1,2 |
| sub_maskfft_pix | 497664000 | 497664000 | 497664000 |  | 1,2 |
| sub_proj | 12000 | 12000 | 12000 |  | 1,2 |
| sub_proj_pix | 501120000 | 501120000 | 501120000 |  | 1,2 |
| sub_proj_variant | 12000 | 12000 | 12000 |  | 1,2 |
| sub_repeat_variant |  | 6000 | 6000 |  | 1,2 |
| sub_src_pose_changed |  |  | 6000 |  | 1,2 |
| sub_target_img | 6000 | 6000 | 6000 |  | 1,2 |
| sub_unmasked | 6000 | 6000 | 6000 |  | 1,2 |

### J14: notes

- r0 it0 t=0.0s: `bodies	nr_bodies=3	ppref_entries=9	norm_body_mask_overlap=0`
- r0 it0 t=0.0s: `overlap	target=0	source=1	ppref=3	variant=1`
- r0 it0 t=0.0s: `overlap	target=0	source=2	ppref=4	variant=1`
- r0 it0 t=0.0s: `overlap	target=1	source=0	ppref=5	variant=1`
- r0 it0 t=0.0s: `overlap	target=1	source=2	ppref=6	variant=1`
- r0 it0 t=0.0s: `overlap	target=2	source=0	ppref=7	variant=1`
- r0 it0 t=0.0s: `overlap	target=2	source=1	ppref=8	variant=1`
- r0 it14 t=8.2s: `i59	defer=0	accasync=1`
- r0 it14 t=10.9s: `body_state	body=0	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r0 it14 t=10.9s: `body_state	body=1	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r0 it14 t=10.9s: `body_state	body=2	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r0 it14 t=10.9s: `estep	current_size=288	healpix_order=7	psi_step=0.46875	offset_step=0.655763	offset_range=0.983644	h10_turns_this_iter=1	h10_prev=-1	h10_next=-1	has_converged=1	h13_host_threads=2`
- r0 it14 t=10.9s: `mem	E-step start	host_rss_MiB=2441	host_hwm_MiB=3533	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it14 t=12.2s: `mem	after pool set-up	host_rss_MiB=2441	host_hwm_MiB=3533	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it14 t=966.4s: `mem	before maximization	host_rss_MiB=2442	host_hwm_MiB=3538	dev_free_MiB=-1	dev_total_MiB=-1`
- r0 it14 t=972.4s: `mem	after maximization	host_rss_MiB=2442	host_hwm_MiB=3538	dev_free_MiB=-1	dev_total_MiB=-1`
- r1 it0 t=0.0s: `bodies	nr_bodies=3	ppref_entries=9	norm_body_mask_overlap=0`
- r1 it0 t=0.0s: `overlap	target=0	source=1	ppref=3	variant=1`
- r1 it0 t=0.0s: `overlap	target=0	source=2	ppref=4	variant=1`
- r1 it0 t=0.0s: `overlap	target=1	source=0	ppref=5	variant=1`
- r1 it0 t=0.0s: `overlap	target=1	source=2	ppref=6	variant=1`
- r1 it0 t=0.0s: `overlap	target=2	source=0	ppref=7	variant=1`
- r1 it0 t=0.0s: `overlap	target=2	source=1	ppref=8	variant=1`
- r1 it14 t=8.6s: `i59	defer=0	accasync=1`
- r1 it14 t=11.4s: `body_state	body=0	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r1 it14 t=11.4s: `body_state	body=1	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r1 it14 t=11.4s: `body_state	body=2	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r1 it14 t=11.4s: `estep	current_size=288	healpix_order=7	psi_step=0.46875	offset_step=0.655763	offset_range=0.983644	h10_turns_this_iter=1	h10_prev=2	h10_next=-1	has_converged=1	h13_host_threads=2`
- r1 it14 t=11.4s: `mem	E-step start	host_rss_MiB=5180	host_hwm_MiB=5208	dev_free_MiB=7574	dev_total_MiB=7810`
- r1 it14 t=11.4s: `h14_imgcache	active=0	preread=0	nr_bodies=3	gpus=1`
- r1 it14 t=12.7s: `pool	bundle=0	threads_on_device=2	free_share_MiB=1608	required_free_MiB=977	pool_MiB=631	ppref_entries=9	bpref_entries=3`
- r1 it14 t=12.7s: `mem	after pool set-up	host_rss_MiB=5180	host_hwm_MiB=5367	dev_free_MiB=1734	dev_total_MiB=7810`
- r1 it14 t=941.9s: `mem	before E-step teardown	host_rss_MiB=5348	host_hwm_MiB=5367	dev_free_MiB=4530	dev_total_MiB=7810`
- r1 it14 t=968.2s: `mem	before maximization	host_rss_MiB=5160	host_hwm_MiB=6181	dev_free_MiB=7558	dev_total_MiB=7810`
- r1 it14 t=972.9s: `mem	after maximization	host_rss_MiB=5160	host_hwm_MiB=6181	dev_free_MiB=7558	dev_total_MiB=7810`
- r2 it0 t=0.0s: `bodies	nr_bodies=3	ppref_entries=9	norm_body_mask_overlap=0`
- r2 it0 t=0.0s: `overlap	target=0	source=1	ppref=3	variant=1`
- r2 it0 t=0.0s: `overlap	target=0	source=2	ppref=4	variant=1`
- r2 it0 t=0.0s: `overlap	target=1	source=0	ppref=5	variant=1`
- r2 it0 t=0.0s: `overlap	target=1	source=2	ppref=6	variant=1`
- r2 it0 t=0.0s: `overlap	target=2	source=0	ppref=7	variant=1`
- r2 it0 t=0.0s: `overlap	target=2	source=1	ppref=8	variant=1`
- r2 it14 t=8.6s: `i59	defer=0	accasync=1`
- r2 it14 t=11.4s: `body_state	body=0	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r2 it14 t=11.4s: `body_state	body=1	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r2 it14 t=11.4s: `body_state	body=2	fixed=0	sigma_tilt=10	sigma_psi=10	sigma_offset=2.7`
- r2 it14 t=11.4s: `estep	current_size=288	healpix_order=7	psi_step=0.46875	offset_step=0.655763	offset_range=0.983644	h10_turns_this_iter=1	h10_prev=-1	h10_next=1	has_converged=1	h13_host_threads=2`
- r2 it14 t=11.4s: `mem	E-step start	host_rss_MiB=5174	host_hwm_MiB=5207	dev_free_MiB=7574	dev_total_MiB=7810`
- r2 it14 t=11.4s: `h14_imgcache	active=0	preread=0	nr_bodies=3	gpus=1`
- r2 it14 t=12.7s: `pool	bundle=0	threads_on_device=2	free_share_MiB=1391	required_free_MiB=977	pool_MiB=414	ppref_entries=9	bpref_entries=3`
- r2 it14 t=12.7s: `mem	after pool set-up	host_rss_MiB=5174	host_hwm_MiB=5361	dev_free_MiB=1734	dev_total_MiB=7810`
- r2 it14 t=463.1s: `mem	before E-step teardown	host_rss_MiB=5342	host_hwm_MiB=5361	dev_free_MiB=1726	dev_total_MiB=7810`
- r2 it14 t=968.2s: `mem	before maximization	host_rss_MiB=5154	host_hwm_MiB=5664	dev_free_MiB=7558	dev_total_MiB=7810`
- r2 it14 t=972.9s: `mem	after maximization	host_rss_MiB=5154	host_hwm_MiB=5664	dev_free_MiB=7558	dev_total_MiB=7810`

Header: r0 rank=0 wall_s=973.830 host_hwm_MiB=3538 ru_maxrss_MiB=3538 utime_s=56.772 stime_s=13.530; r1 rank=1 wall_s=974.417 host_hwm_MiB=6181 ru_maxrss_MiB=6181 utime_s=967.974 stime_s=14.230; r2 rank=2 wall_s=974.419 host_hwm_MiB=5664 ru_maxrss_MiB=5664 utime_s=1384.668 stime_s=12.409

## Memory peaks (memmon, MiB)

| point-arm | rank: host peak RSS / GPU process peak | device used peak | cgroup peak |
|---|---|---:|---:|
| U1-P | r0: 3490 / 0 (none); r1: 3655 / 2922 (pid); r2: 3655 / 2922 (pid) | 5869 | 13616 |
| U1-C | r0: 3493 / 0 (none); r1: 3653 / 2950 (pid); r2: 3653 / 2922 (pid) | 5897 | 17119 |
| U1-T | r0: 3490 / 0 (none); r1: 4400 / 2922 (none,pid); r2: 4402 / 2950 (none,pid) | 5897 | 18697 |
| U7-P | r0: 3498 / 0 (none); r1: 4013 / 2922 (none,pid); r2: 4016 / 3012 (none,pid) | 5959 | 17942 |
| U7-C | r0: 3503 / 0 (none); r1: 4019 / 2922 (none,pid); r2: 4014 / 3012 (none,pid) | 5959 | 18808 |
| U7-T | r0: 3498 / 0 (none); r1: 5005 / 2922 (none,pid); r2: 5029 / 3012 (none,pid) | 5959 | 19120 |
| U12-P | r0: 3539 / 0 (none); r1: 4237 / 2922 (none,pid); r2: 4271 / 2956 (none,pid) | 5903 | 18213 |
| U12-C | r0: 3539 / 0 (none); r1: 4138 / 2922 (none,pid); r2: 4142 / 3010 (none,pid) | 5957 | 17361 |
| U12-T | r0: 3539 / 0 (none); r1: 5178 / 3010 (none,pid); r2: 5245 / 2922 (none,pid) | 5957 | 18761 |
| J14-P | r0: 3538 / 0 (none); r1: 6192 / 2922 (none,pid); r2: 5670 / 3138 (none,pid) | 6085 | 19165 |
| J14-C | r0: 3538 / 0 (none); r1: 6181 / 3138 (none,pid); r2: 5664 / 2922 (none,pid) | 6085 | 18109 |
| J14-T | r0: 3533 / 0 (none); r1: 7068 / 3138 (none,pid); r2: 6494 / 2922 (none,pid) | 6085 | 16881 |

## U1 (T arm): GPU-busy union inside each follower's particle loop


**follower 1, iteration 1**: loop 37.6 s, busy union 17.0 s (45%), 3000 particle ranges.

| body | stage at launch | GPU share s |
|---|---|---:|
| 2 | sws: wavg+BP launch + sync | 10.22 |
| 2 | getAllSquaredDifferencesFine | 2.04 |
| 1 | sws: wavg+BP launch + sync | 0.96 |
| 1 | getAllSquaredDifferencesFine | 0.35 |
| 0 | ft: mask/normalise/FFT | 0.34 |
| 2 | ft: mask/normalise/FFT | 0.34 |
| 1 | ft: mask/normalise/FFT | 0.33 |
| 0 | sws: wavg+BP launch + sync | 0.28 |
| 0 | getAllSquaredDifferencesFine | 0.24 |
| 2 | getAllSquaredDifferencesCoarse | 0.22 |
| 0 | getAllSquaredDifferencesCoarse | 0.22 |
| 1 | getAllSquaredDifferencesCoarse | 0.21 |
| 2 | cub::DeviceRadixSort | 0.11 |
| 0 | sws: host prep (trans/Fimg/ctf/minvsig) | 0.11 |

| kernel / copy | share s | sum s | n |
|---|---:|---:|---:|
| cuda_kernel_backproject3D_bp8 | 9.84 | 10.33 | 9000 |
| cuda_kernel_diff2_fine_pre_g | 2.10 | 2.21 | 9000 |
| cuda_kernel_wavg_tiled | 1.53 | 1.57 | 9000 |
| [memcpy H2D] | 1.37 | 1.48 | 297021 |
| diff2_coarse_v3_kernel | 0.39 | 0.55 | 9000 |
| [memcpy D2H] | 0.25 | 0.27 | 99000 |
| DeviceRadixSortSingleTileKernel | 0.20 | 0.22 | 16587 |
| DeviceReduceSingleTileKernel | 0.11 | 0.12 | 72000 |
| regular_fft | 0.09 | 0.11 | 18000 |
| prep_kernel | 0.08 | 0.11 | 9000 |
| regular_fft_r2c | 0.08 | 0.10 | 18000 |
| [memset] | 0.06 | 0.08 | 71478 |

Copies (MiB): body 0 D2D 1898, body 0 D2H 444, body 0 H2D 2208, body 1 D2D 1898, body 1 D2H 450, body 1 H2D 2403, body 2 D2D 1898, body 2 D2H 536, body 2 H2D 4370

**follower 2, iteration 1**: loop 35.2 s, busy union 16.6 s (47%), 3000 particle ranges.

| body | stage at launch | GPU share s |
|---|---|---:|
| 2 | sws: wavg+BP launch + sync | 9.98 |
| 2 | getAllSquaredDifferencesFine | 1.99 |
| 1 | sws: wavg+BP launch + sync | 0.95 |
| 1 | getAllSquaredDifferencesFine | 0.35 |
| 0 | ft: mask/normalise/FFT | 0.33 |
| 2 | ft: mask/normalise/FFT | 0.33 |
| 1 | ft: mask/normalise/FFT | 0.33 |
| 0 | sws: wavg+BP launch + sync | 0.27 |
| 0 | getAllSquaredDifferencesFine | 0.24 |
| 1 | getAllSquaredDifferencesCoarse | 0.22 |
| 0 | getAllSquaredDifferencesCoarse | 0.21 |
| 2 | getAllSquaredDifferencesCoarse | 0.21 |
| 2 | cub::DeviceRadixSort | 0.11 |
| 1 | sws: host prep (trans/Fimg/ctf/minvsig) | 0.10 |

| kernel / copy | share s | sum s | n |
|---|---:|---:|---:|
| cuda_kernel_backproject3D_bp8 | 9.63 | 10.09 | 9000 |
| cuda_kernel_diff2_fine_pre_g | 2.06 | 2.16 | 9000 |
| cuda_kernel_wavg_tiled | 1.49 | 1.52 | 9000 |
| [memcpy H2D] | 1.34 | 1.45 | 297019 |
| diff2_coarse_v3_kernel | 0.39 | 0.54 | 9000 |
| [memcpy D2H] | 0.24 | 0.27 | 99000 |
| DeviceRadixSortSingleTileKernel | 0.20 | 0.22 | 16660 |
| DeviceReduceSingleTileKernel | 0.11 | 0.12 | 72000 |
| regular_fft | 0.09 | 0.10 | 18000 |
| prep_kernel | 0.08 | 0.11 | 9000 |
| regular_fft_r2c | 0.08 | 0.10 | 18000 |
| [memset] | 0.06 | 0.08 | 71040 |

Copies (MiB): body 0 D2D 1898, body 0 D2H 444, body 0 H2D 2209, body 1 D2D 1898, body 1 D2H 450, body 1 H2D 2403, body 2 D2D 1898, body 2 D2H 533, body 2 H2D 4336

## U7 (T arm): GPU-busy union inside each follower's particle loop


**follower 1, iteration 7**: loop 33.9 s, busy union 7.7 s (23%), 3000 particle ranges.

| body | stage at launch | GPU share s |
|---|---|---:|
| 1 | getAllSquaredDifferencesCoarse | 1.49 |
| 0 | getAllSquaredDifferencesCoarse | 1.49 |
| 1 | getAllSquaredDifferencesFine | 0.96 |
| 1 | sws: wavg+BP launch + sync | 0.81 |
| 0 | getAllSquaredDifferencesFine | 0.59 |
| 0 | ft: mask/normalise/FFT | 0.46 |
| 1 | ft: mask/normalise/FFT | 0.46 |
| 0 | sws: wavg+BP launch + sync | 0.30 |
| 1 | sws: host prep (trans/Fimg/ctf/minvsig) | 0.19 |
| 0 | sws: host prep (trans/Fimg/ctf/minvsig) | 0.19 |
| 1 | cub::DeviceRadixSort | 0.11 |
| 0 | cub::DeviceRadixSort | 0.10 |
| 1 | convertToWeights(fine) | 0.07 |
| 1 | convertToWeights(coarse) | 0.06 |

| kernel / copy | share s | sum s | n |
|---|---:|---:|---:|
| diff2_coarse_v3_kernel | 2.38 | 2.48 | 6000 |
| cuda_kernel_diff2_fine_pre_g | 1.27 | 1.39 | 6000 |
| [memcpy H2D] | 1.09 | 1.16 | 198021 |
| cuda_kernel_backproject3D_bp8 | 0.87 | 0.92 | 6000 |
| prep_kernel | 0.33 | 0.37 | 6000 |
| [memcpy D2H] | 0.31 | 0.33 | 66000 |
| DeviceRadixSortSingleTileKernel | 0.21 | 0.22 | 12000 |
| cuda_kernel_wavg_tiled | 0.16 | 0.17 | 6000 |
| DeviceReduceSingleTileKernel | 0.09 | 0.09 | 48000 |
| regular_fft | 0.08 | 0.08 | 12000 |
| cuda_kernel_h14_shell_sums | 0.07 | 0.08 | 6000 |
| regular_fft_r2c | 0.06 | 0.07 | 12000 |

Copies (MiB): body 0 D2D 1898, body 0 D2H 1062, body 0 H2D 4086, body 1 D2D 1898, body 1 D2H 1064, body 1 H2D 4165

**follower 2, iteration 7**: loop 31.8 s, busy union 7.5 s (24%), 3000 particle ranges.

| body | stage at launch | GPU share s |
|---|---|---:|
| 0 | getAllSquaredDifferencesCoarse | 1.48 |
| 1 | getAllSquaredDifferencesCoarse | 1.47 |
| 1 | getAllSquaredDifferencesFine | 0.90 |
| 1 | sws: wavg+BP launch + sync | 0.79 |
| 0 | getAllSquaredDifferencesFine | 0.56 |
| 0 | ft: mask/normalise/FFT | 0.47 |
| 1 | ft: mask/normalise/FFT | 0.46 |
| 0 | sws: wavg+BP launch + sync | 0.29 |
| 0 | sws: host prep (trans/Fimg/ctf/minvsig) | 0.19 |
| 1 | sws: host prep (trans/Fimg/ctf/minvsig) | 0.18 |
| 1 | cub::DeviceRadixSort | 0.10 |
| 0 | cub::DeviceRadixSort | 0.10 |
| 1 | convertToWeights(fine) | 0.06 |
| 1 | convertToWeights(coarse) | 0.06 |

| kernel / copy | share s | sum s | n |
|---|---:|---:|---:|
| diff2_coarse_v3_kernel | 2.36 | 2.52 | 6000 |
| cuda_kernel_diff2_fine_pre_g | 1.19 | 1.41 | 6000 |
| [memcpy H2D] | 1.08 | 1.19 | 198019 |
| cuda_kernel_backproject3D_bp8 | 0.84 | 0.92 | 6000 |
| prep_kernel | 0.33 | 0.38 | 6000 |
| [memcpy D2H] | 0.32 | 0.34 | 66000 |
| DeviceRadixSortSingleTileKernel | 0.20 | 0.23 | 12000 |
| cuda_kernel_wavg_tiled | 0.16 | 0.18 | 6000 |
| DeviceReduceSingleTileKernel | 0.08 | 0.10 | 48000 |
| regular_fft | 0.08 | 0.08 | 12000 |
| cuda_kernel_h14_shell_sums | 0.07 | 0.08 | 6000 |
| regular_fft_r2c | 0.06 | 0.07 | 12000 |

Copies (MiB): body 0 D2D 1898, body 0 D2H 1062, body 0 H2D 4085, body 1 D2D 1898, body 1 D2H 1064, body 1 H2D 4161

## U12 (T arm): GPU-busy union inside each follower's particle loop


**follower 1, iteration 12**: loop 81.3 s, busy union 3.7 s (5%), 3000 particle ranges.

| body | stage at launch | GPU share s |
|---|---|---:|
| 0 | sws: wavg+BP launch + sync | 0.96 |
| 0 | getAllSquaredDifferencesCoarse | 0.87 |
| 0 | getAllSquaredDifferencesFine | 0.66 |
| 0 | ft: mask/normalise/FFT | 0.57 |
| 0 | sws: host prep (trans/Fimg/ctf/minvsig) | 0.30 |
| 0 | cub::DeviceRadixSort | 0.11 |
| 0 | convertToWeights(coarse) | 0.06 |
| 0 | convertToWeights(fine) | 0.06 |
| 0 | ft: powerClass | 0.03 |
| 0 | cub::DeviceScan::InclusiveSum | 0.02 |
| 0 | sws: collect2 + setMetadata | 0.02 |
| 0 | cub::DeviceSelect::If | 0.02 |
| 0 | cub::DeviceReduce::ArgMax | 0.01 |
| 0 | cub::DeviceReduce::Min | 0.01 |

| kernel / copy | share s | sum s | n |
|---|---:|---:|---:|
| [memcpy H2D] | 0.85 | 0.87 | 99019 |
| cuda_kernel_backproject3D_bp8 | 0.69 | 0.70 | 3000 |
| diff2_coarse_v3_kernel | 0.59 | 0.61 | 3000 |
| cuda_kernel_diff2_fine_pre_g | 0.46 | 0.47 | 3000 |
| [memcpy D2H] | 0.23 | 0.23 | 33000 |
| cuda_kernel_wavg_tiled | 0.22 | 0.23 | 3000 |
| DeviceRadixSortSingleTileKernel | 0.11 | 0.11 | 6000 |
| prep_kernel | 0.06 | 0.07 | 3000 |
| DeviceReduceSingleTileKernel | 0.05 | 0.05 | 24000 |
| regular_fft | 0.04 | 0.04 | 6000 |
| cuda_kernel_h14_shell_sums | 0.04 | 0.04 | 3000 |
| regular_fft_r2c | 0.03 | 0.03 | 6000 |

Copies (MiB): body 0 D2D 1898, body 0 D2H 1116, body 0 H2D 4399

**follower 2, iteration 12**: loop 76.1 s, busy union 3.6 s (5%), 3000 particle ranges.

| body | stage at launch | GPU share s |
|---|---|---:|
| 0 | sws: wavg+BP launch + sync | 0.93 |
| 0 | getAllSquaredDifferencesCoarse | 0.83 |
| 0 | getAllSquaredDifferencesFine | 0.64 |
| 0 | ft: mask/normalise/FFT | 0.57 |
| 0 | sws: host prep (trans/Fimg/ctf/minvsig) | 0.29 |
| 0 | cub::DeviceRadixSort | 0.10 |
| 0 | convertToWeights(fine) | 0.06 |
| 0 | convertToWeights(coarse) | 0.06 |
| 0 | ft: powerClass | 0.03 |
| 0 | cub::DeviceScan::InclusiveSum | 0.02 |
| 0 | sws: collect2 + setMetadata | 0.02 |
| 0 | cub::DeviceSelect::If | 0.01 |
| 0 | cub::DeviceReduce::ArgMax | 0.01 |
| 0 | cub::DeviceReduce::Min | 0.01 |

| kernel / copy | share s | sum s | n |
|---|---:|---:|---:|
| [memcpy H2D] | 0.84 | 0.89 | 99019 |
| cuda_kernel_backproject3D_bp8 | 0.67 | 0.70 | 3000 |
| diff2_coarse_v3_kernel | 0.57 | 0.63 | 3000 |
| cuda_kernel_diff2_fine_pre_g | 0.44 | 0.49 | 3000 |
| [memcpy D2H] | 0.23 | 0.24 | 33000 |
| cuda_kernel_wavg_tiled | 0.22 | 0.23 | 3000 |
| DeviceRadixSortSingleTileKernel | 0.10 | 0.11 | 6000 |
| prep_kernel | 0.06 | 0.07 | 3000 |
| DeviceReduceSingleTileKernel | 0.05 | 0.05 | 24000 |
| regular_fft | 0.04 | 0.04 | 6000 |
| cuda_kernel_h14_shell_sums | 0.04 | 0.04 | 3000 |
| regular_fft_r2c | 0.03 | 0.03 | 6000 |

Copies (MiB): body 0 D2D 1898, body 0 D2H 1116, body 0 H2D 4397

## J14 (T arm): GPU-busy union inside each follower's particle loop


**follower 1, iteration 14**: loop 503.5 s, busy union 280.3 s (56%), 3000 particle ranges.

| body | stage at launch | GPU share s |
|---|---|---:|
| 2 | sws: wavg+BP launch + sync | 184.74 |
| 2 | getAllSquaredDifferencesFine | 58.77 |
| 1 | sws: wavg+BP launch + sync | 19.65 |
| 1 | getAllSquaredDifferencesFine | 5.91 |
| 0 | sws: wavg+BP launch + sync | 1.73 |
| 2 | getAllSquaredDifferencesCoarse | 1.21 |
| 0 | getAllSquaredDifferencesCoarse | 1.20 |
| 1 | getAllSquaredDifferencesCoarse | 1.19 |
| 0 | getAllSquaredDifferencesFine | 0.97 |
| 0 | ft: mask/normalise/FFT | 0.69 |
| 1 | ft: mask/normalise/FFT | 0.68 |
| 2 | ft: mask/normalise/FFT | 0.66 |
| 2 | sws: host prep (trans/Fimg/ctf/minvsig) | 0.57 |
| 0 | sws: host prep (trans/Fimg/ctf/minvsig) | 0.50 |

| kernel / copy | share s | sum s | n |
|---|---:|---:|---:|
| cuda_kernel_backproject3D_bp8 | 138.82 | 140.16 | 9000 |
| cuda_kernel_wavg_tiled | 67.05 | 67.29 | 9000 |
| cuda_kernel_diff2_fine_pre_g | 63.86 | 64.17 | 9000 |
| [memcpy H2D] | 4.56 | 4.79 | 297017 |
| diff2_coarse_v3_kernel | 2.48 | 2.73 | 9000 |
| [memcpy D2H] | 1.10 | 1.27 | 90000 |
| prep_kernel | 0.27 | 0.31 | 9000 |
| DeviceRadixSortSingleTileKernel | 0.21 | 0.22 | 14524 |
| cuda_kernel_shift_images_2d_list | 0.19 | 0.19 | 9000 |
| cuda_kernel_h14_shell_sums | 0.14 | 0.16 | 9000 |
| [memcpy D2D] | 0.13 | 0.19 | 45000 |
| DeviceReduceSingleTileKernel | 0.12 | 0.13 | 72000 |

Copies (MiB): body 0 D2D 3810, body 0 D2H 1931, body 0 H2D 6838, body 1 D2D 3810, body 1 D2H 1983, body 1 H2D 7841, body 2 D2D 3810, body 2 D2H 2480, body 2 H2D 11036

**follower 2, iteration 14**: loop 483.0 s, busy union 280.2 s (58%), 3000 particle ranges.

| body | stage at launch | GPU share s |
|---|---|---:|
| 2 | sws: wavg+BP launch + sync | 183.93 |
| 2 | getAllSquaredDifferencesFine | 58.56 |
| 1 | sws: wavg+BP launch + sync | 20.43 |
| 1 | getAllSquaredDifferencesFine | 6.08 |
| 0 | sws: wavg+BP launch + sync | 1.70 |
| 1 | getAllSquaredDifferencesCoarse | 1.22 |
| 0 | getAllSquaredDifferencesCoarse | 1.20 |
| 2 | getAllSquaredDifferencesCoarse | 1.20 |
| 0 | getAllSquaredDifferencesFine | 0.97 |
| 0 | ft: mask/normalise/FFT | 0.70 |
| 1 | ft: mask/normalise/FFT | 0.69 |
| 2 | ft: mask/normalise/FFT | 0.66 |
| 2 | sws: host prep (trans/Fimg/ctf/minvsig) | 0.56 |
| 0 | sws: host prep (trans/Fimg/ctf/minvsig) | 0.50 |

| kernel / copy | share s | sum s | n |
|---|---:|---:|---:|
| cuda_kernel_backproject3D_bp8 | 139.06 | 140.54 | 9000 |
| cuda_kernel_wavg_tiled | 66.75 | 67.03 | 9000 |
| cuda_kernel_diff2_fine_pre_g | 63.80 | 64.13 | 9000 |
| [memcpy H2D] | 4.58 | 4.84 | 297021 |
| diff2_coarse_v3_kernel | 2.50 | 2.82 | 9000 |
| [memcpy D2H] | 1.09 | 1.25 | 90000 |
| prep_kernel | 0.27 | 0.31 | 9000 |
| DeviceRadixSortSingleTileKernel | 0.21 | 0.22 | 14533 |
| cuda_kernel_shift_images_2d_list | 0.18 | 0.19 | 9000 |
| cuda_kernel_h14_shell_sums | 0.14 | 0.17 | 9000 |
| [memcpy D2D] | 0.13 | 0.19 | 45000 |
| DeviceReduceSingleTileKernel | 0.12 | 0.13 | 72000 |

Copies (MiB): body 0 D2D 3810, body 0 D2H 1931, body 0 H2D 6836, body 1 D2D 3810, body 1 D2H 1983, body 1 H2D 7841, body 2 D2D 3810, body 2 D2H 2482, body 2 H2D 11040
