#!/bin/bash
# Start/stop the CUDA MPS daemon used by the testbed (lets several RELION follower processes share the GPU concurrently).
export CUDA_MPS_PIPE_DIRECTORY=/tmp/mps CUDA_MPS_LOG_DIRECTORY=/tmp/mpslog
mkdir -p $CUDA_MPS_PIPE_DIRECTORY $CUDA_MPS_LOG_DIRECTORY
case "$1" in
  start) nvidia-cuda-mps-control -d ;;
  stop)  echo quit | nvidia-cuda-mps-control ;;
esac
