> **RELION optimization fork:** [contributor handbook](CONTRIBUTING.md) · [agent contract](AGENTS.md) · [benchmark fixtures](benchmarks/README.md) · [build instructions](README-opt.md) · [development history](README-GitHub.md) · [releases](https://github.com/tobiassonlab/relion/releases). This is not an upstream RELION release. This fork is maintained to support users of the Scottish Centre for Macromolecular Imaging (SCMI) and local users; the integration branch is `relion-glasgow`, and `master` mirrors upstream `3dem/relion`.

RELION 5.1.1
============

RELION (for REgularised LIkelihood OptimisatioN) is a stand-alone computer
program for Maximum A Posteriori refinement of (multiple) 3D reconstructions
or 2D class averages in cryo-electron microscopy. It is developed in the
research group of Sjors Scheres at the MRC Laboratory of Molecular Biology.

If RELION is useful in your work, please cite our papers.

Comprehensive documentation of RELION and tutorials are stored [here](https://relion.readthedocs.io/).

## Performance of this fork

The current **v16** release includes the following locally qualified optimizations. GPU-path measurements used an **RTX 2000 Ada Laptop GPU, 8 GB**; execution layouts differ by workload.

| Workload | Reported result | Measurement scope |
|---|---|---|
| Beta-galactosidase full refinement | **~10.4×**: 601.0 s → 57.8 / 57.6 s | Optimized n3/j8 vs pinned n3/j4 historical baseline; strict corrected masked FSC gates passed. |
| Multi-body ribosome refinement | **2.24× observed**: 1,715.2 s → 766.4 s | Single integration run, not a repeated timing claim; per-body quality gates passed. |
| 3D classification without alignment | **3.90×** vs native CPU: 749.1 / 744.8 s → 192.2 / 190.5 s | 6,000 particles, K4, 25 iterations; CPU baselines are from earlier sessions. |
| CPU polishing frame recombination | **20.65 s → 12.80 s** | Single-rank/j8, one movie with proxy metadata; stage-level result, not a whole-job speedup. |

These are retained qualification results, not new benchmarks of every release. v16's archive check observed 57.9 s refinement and 190.6 s classification; its multi-body check was a one-update smoke. Classification passed native-repeat gates, not bitwise CPU/GPU equality; minor-class differences remain under investigation. **No universal, P100 or cluster speedup is claimed.** See the [release notes and limitations](docs/development/06-Releases.md).

Implemented strategies include A2 per-particle coarse batching with likelihood rescoring, reduced allocation/transfer overhead, GPU reconstruction and multi-body subtraction, and parallel CPU polishing. Read the [implemented changes and opt-outs](README-opt.md), [successful strategies and lessons learned](docs/development/07-Handoff-10x.md), and [benchmark contracts](benchmarks/README.md). Contributors and agents should start with [CONTRIBUTING.md](CONTRIBUTING.md) and [AGENTS.md](AGENTS.md).

## Installation

For the CUDA-optimized distribution and architecture-specific defaults, see
[RELION optimization v16](README-opt.md).

See our [installation instructions](https://relion.readthedocs.io/en/release-5.1/Installation.html).

You will have to set up a Python environment to use Python modules (e.g. Blush, ModelAngelo and DynaMight).
Thus, please read the above instructions carefully even if you are familiar with earlier versions.

## Class Ranker

The default model for the class ranker has been trained and tested in Python 3.9.12 with Pytorch 1.10.0 and Numpy 1.20.0.
If you wish to retrain the class ranker model with your own data, please refer to [this repo](https://github.com/3dem/relion-classranker).
