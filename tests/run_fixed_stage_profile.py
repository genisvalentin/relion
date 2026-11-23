#!/usr/bin/env python3
"""Run the pinned C1 L3 fixture. Invoke under testbed flock and gpu_lock.sh."""
import argparse
import hashlib
import os
from pathlib import Path
import shlex
import subprocess as sp
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("testbed", type=Path)
    parser.add_argument("project", type=Path, help="beta-gal PrecalculatedResults directory")
    ns = parser.parse_args()
    root = ns.testbed.resolve()
    build = root / "builds/T1-fixed-profile"
    assert (build / "build-native.log").read_text().splitlines()[-1] == "BUILD_EXIT=0"
    binary = build / "bin/relion_refine_mpi"
    anchor = root / "runs/L3x/C1_code_only/run_optimiser.star"
    with anchor.open() as inp:
        args = shlex.split(next(line[2:] for line in inp if line.startswith("# --o ")))
    assert args[args.index("--j") + 1] == "4" and args[args.index("--gpu") + 1] == "0"
    assert all((ns.project / args[args.index(opt) + 1]).is_file() for opt in ("--i", "--ref"))
    out = root / "runs/T1-fixed-profile/L3"
    out.mkdir(exist_ok=False)
    args[args.index("--o") + 1] = str(out / "run")
    cmd = ["mpirun", "--allow-run-as-root", "-n", "3", str(binary), *args]
    # A private nonexistent pipe path cannot join a default or running MPS daemon.
    env = dict(os.environ, RELION_FIXED_STAGE_PROFILE=str(out / "fixed"),
               CUDA_MPS_PIPE_DIRECTORY=str(out / "no-mps"),
               LD_LIBRARY_PATH="/opt/cuda/current/lib64:" + os.environ.get("LD_LIBRARY_PATH", ""))
    apps = sp.check_output(["nvidia-smi", "--query-compute-apps=pid,process_name",
                            "--format=csv,noheader"], text=True).strip()
    if apps:
        raise RuntimeError("GPU not idle: " + apps)
    with binary.open("rb") as inp:
        print("BINARY_SHA256", hashlib.file_digest(inp, "sha256").hexdigest(), flush=True)
    print("MPS_PIPE", env["CUDA_MPS_PIPE_DIRECTORY"], "CMD", shlex.join(cmd), flush=True)
    with (out / "gpu.csv").open("w") as telemetry:
        logger = sp.Popen(["nvidia-smi", "--query-gpu=timestamp,clocks.sm,temperature.gpu,"
                           "power.draw,utilization.gpu,memory.used", "--format=csv", "-lms", "500"],
                          stdout=telemetry)
        try:
            start = time.monotonic()
            result = sp.run(cmd, cwd=ns.project, env=env)
            print(f"WALL_SECONDS {time.monotonic() - start:.3f}\nEXIT_CODE {result.returncode}", flush=True)
            result.check_returncode()
        finally:
            logger.terminate()
            logger.wait()


if __name__ == "__main__":
    main()
