#!/usr/bin/env python3
"""Create a disposable local CUDA 12.9.1 copy for glibc 2.41 compile testing.

The unmodified NVIDIA headers fail compiler identification because glibc 2.41
adds noexcept declarations for these four C23 functions. Match the host
exception specifier in the copy; no compiler or library binary is modified.
Prefer the stock toolkit on a supported host distribution.
"""
import hashlib
from pathlib import Path
import re
import subprocess
import sys

base = Path('/opt/relion-opt-tools/testbed/toolchains')
stock = base/'cuda-12.9.1'
local = base/'cuda-12.9.1-glibc241'
if subprocess.check_output(['getconf', 'GNU_LIBC_VERSION'], text=True).strip() != 'glibc 2.41':
    sys.exit('The testbed workaround is scoped to glibc 2.41')
header = Path('include/crt/math_functions.h')
original = (stock/header).read_bytes()
if hashlib.sha256(original).hexdigest() != '2f2189d1752d862e96122f985484c89e16bd03a485a01e1f114514f738a2ed4f':
    sys.exit('Stock CUDA header does not match the version-qualified input')
pattern = rb'(?m)^(extern __DEVICE_FUNCTIONS_DECL__ __device_builtin__ (?:double|float) +(?:sinpi|sinpif|cospi|cospif)\((?:double|float) x\));$'
changed, n = re.subn(pattern, rb'\1 __THROW;', original)
if n != 4 or hashlib.sha256(changed).hexdigest() != 'b18113e5cf9a80c137ecc8cc29884871ae7a96e274f3a682ff28598b55e7c4ac':
    sys.exit('Unexpected patched-header fingerprint')
if sys.argv[1:] == ['--verify']:
    if changed != (local/header).read_bytes() or not (local/'lib64/libcudadevrt.a').is_file():
        sys.exit('Local toolkit differs from the glibc 2.41 recipe')
    print(f'Verified CUDA 12.9.1 glibc 2.41 test toolkit: {local}')
    sys.exit(0)
if sys.argv[1:] or local.exists():
    sys.exit(f'Expected no arguments and a fresh toolkit path: {local}')
subprocess.run(['cp', '--reflink=auto', '-a', stock, local], check=True)
(local/header).write_bytes(changed)
if not (local/'lib64').exists():
    (local/'lib64').symlink_to('lib', target_is_directory=True)
print(f'CUDA 12.9.1 glibc 2.41 test toolkit: {local}')
