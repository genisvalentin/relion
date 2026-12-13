### all-mover local vs NOPRIOR (plan on the fly)
L4loc/all/rep1/run/run_it001_data.star
  vs L4np/np/rep1/run/run_it001_data.star
  rows=200 pose_differs=0 angles_differ=0
  _rlnNormCorrection: n_diff=3 max_abs=1e-06 median_abs=0
  _rlnLogLikeliContribution: n_diff=36 max_abs=0.000977 median_abs=0
  _rlnMaxValueProbDistribution: n_diff=26 max_abs=0.000121 median_abs=0
  _rlnD4MoverPrevAngleChange: n_diff=200 max_abs=999.697 median_abs=881.999
  _rlnD4MoverStreak: n_diff=160 max_abs=1 median_abs=1
L4loc/all/rep1/run/run_it001_data.star
  vs L4np/np2/rep1/run/run_it001_data.star
  rows=200 pose_differs=0 angles_differ=0
  _rlnLogLikeliContribution: n_diff=39 max_abs=0.000947 median_abs=0
  _rlnMaxValueProbDistribution: n_diff=27 max_abs=0.000121 median_abs=0
  _rlnD4MoverPrevAngleChange: n_diff=200 max_abs=999.697 median_abs=881.999
  _rlnD4MoverStreak: n_diff=160 max_abs=1 median_abs=1
### NOPRIOR otf floor
L4np/np/rep1/run/run_it001_data.star
  vs L4np/np2/rep1/run/run_it001_data.star
  rows=200 pose_differs=0 angles_differ=0
  _rlnNormCorrection: n_diff=3 max_abs=1e-06 median_abs=0
  _rlnLogLikeliContribution: n_diff=42 max_abs=0.000977 median_abs=0
  _rlnMaxValueProbDistribution: n_diff=26 max_abs=0.00012 median_abs=0
  _rlnD4MoverStreak: n_diff=0 max_abs=0 median_abs=0
### NOPRIOR otf vs native precomputed plan
L4np/np/rep1/run/run_it001_data.star
  vs L4np/npn/rep1/run/run_it001_data.star
  rows=200 pose_differs=1 angles_differ=1
  _rlnAnglePsi: n_diff=1 max_abs=179.146 median_abs=0
  _rlnAngleRot: n_diff=1 max_abs=119.033 median_abs=0
  _rlnAngleTilt: n_diff=1 max_abs=86.817 median_abs=0
  _rlnNormCorrection: n_diff=2 max_abs=7.4e-05 median_abs=0
  _rlnLogLikeliContribution: n_diff=52 max_abs=2.99609 median_abs=0
  _rlnMaxValueProbDistribution: n_diff=40 max_abs=0.049973 median_abs=0
  _rlnNrOfSignificantSamples: n_diff=4 max_abs=1 median_abs=0
  _rlnD4MoverStreak: n_diff=0 max_abs=0 median_abs=0
### local floor
L4loc/loc/rep1/run/run_it001_data.star
  vs L4loc/loc2/rep1/run/run_it001_data.star
  rows=200 pose_differs=0 angles_differ=0
  _rlnNormCorrection: n_diff=1 max_abs=1e-06 median_abs=0
  _rlnLogLikeliContribution: n_diff=49 max_abs=0.000489 median_abs=0
  _rlnMaxValueProbDistribution: n_diff=34 max_abs=0.000122 median_abs=0
  _rlnD4MoverStreak: n_diff=0 max_abs=0 median_abs=0
### part movers (res 0,1) vs np
L4loc/part/rep1/run/run_it001_data.star
  vs L4np/np/rep1/run/run_it001_data.star
  rows=80 pose_differs=0 angles_differ=0
  _rlnLogLikeliContribution: n_diff=18 max_abs=0.000489 median_abs=0
  _rlnMaxValueProbDistribution: n_diff=14 max_abs=0.000116 median_abs=0
  _rlnD4MoverPrevAngleChange: n_diff=80 max_abs=999.697 median_abs=886.823
  _rlnD4MoverStreak: n_diff=80 max_abs=1 median_abs=1
### part movers vs all
L4loc/part/rep1/run/run_it001_data.star
  vs L4loc/all/rep1/run/run_it001_data.star
  rows=80 pose_differs=0 angles_differ=0
  _rlnLogLikeliContribution: n_diff=14 max_abs=0.000488 median_abs=0
  _rlnMaxValueProbDistribution: n_diff=11 max_abs=0.000111 median_abs=0
  _rlnD4MoverStreak: n_diff=40 max_abs=1 median_abs=0.5
### part non-movers (res 2,3,4) vs loc
L4loc/part/rep1/run/run_it001_data.star
  vs L4loc/loc/rep1/run/run_it001_data.star
  rows=120 pose_differs=0 angles_differ=0
  _rlnNormCorrection: n_diff=2 max_abs=1e-06 median_abs=0
  _rlnLogLikeliContribution: n_diff=31 max_abs=0.000489 median_abs=0
  _rlnMaxValueProbDistribution: n_diff=16 max_abs=0.000122 median_abs=0
  _rlnD4MoverPrevAngleChange: n_diff=120 max_abs=999.807 median_abs=1.83981
  _rlnD4MoverStreak: n_diff=40 max_abs=2 median_abs=0
