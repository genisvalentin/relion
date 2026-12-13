#!/bin/bash
#SBATCH --nodes=1
#SBATCH --ntasks=5
#SBATCH --exclusive
#SBATCH --partition=XXXqueueXXX
#SBATCH --gres=gpu:p100:4
#SBATCH --mem=0
#SBATCH --error=XXXerrfileXXX
#SBATCH --output=XXXoutfileXXX

set -e

# Keep any site-required module setup here. Do not add a sixth MPI rank.
# RELION GUI: 5 MPI processes, 7 threads, GPU IDs 0:1:2:3.
if [[ 'XXXmpinodesXXX' != 5 || 'XXXthreadsXXX' != 7 ]]; then
    printf '%s\n' 'This RELION template requires 5 MPI processes and 7 threads.' >&2
    exit 2
fi

if [[ -z ${SLURM_JOB_ID:-} ]]; then
    printf '%s\n' 'Submit the rendered script with sbatch; do not run it at the shell prompt.' >&2
    exit 2
fi

# Budget four 7-thread followers and at least one CPU's worth of leader headroom.
# This is a shared CPU budget, not a per-rank binding or a physical-core count.
allocation_re='^([0-9]{1,9})(\(x1\))?$'
if [[ ${SLURM_JOB_CPUS_PER_NODE:-} =~ $allocation_re ]]; then
    allocated=$((10#${BASH_REMATCH[1]}))
else
    allocated=0
fi
if (( allocated < 29 )); then
    printf 'Expected a single-node allocation of at least 29 CPUs; SLURM_JOB_CPUS_PER_NODE=%s\n' "${SLURM_JOB_CPUS_PER_NODE:-unset}" >&2
    exit 2
fi
printf 'Slurm job %s: nodes=%s; %s allocated CPUs; 5 MPI ranks; RELION --j 7\n' "$SLURM_JOB_ID" "${SLURM_JOB_NODELIST:-${HOSTNAME:-unknown}}" "$allocated"

# Same step layout as the 10-thread template. GRES is requested per node.
unset SLURM_CPUS_PER_TASK SLURM_TRES_PER_TASK SLURM_EXACT
srun --mpi=pmi2 --nodes=1 --ntasks=5 XXXcommandXXX
