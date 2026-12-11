#!/usr/bin/env python3
"""Check installed v16 no-alignment dispatch in a real MPI fixture log."""
import pathlib,re,sys
mode,path=sys.argv[1:];assert mode in ('gpu','cpu')
s=pathlib.Path(path).read_text(errors='replace')
assert 'EXIT_CODE 0' in s,'fixture did not complete'
ranks={int(x) for x in re.findall(r'I95_GPU rank=(\d+) enabled=1 mode=\d+ ref_dim=3 data_dim=2',s)}
if mode=='gpu':
    assert {1,2} <= ranks, f'missing GPU dispatch marker for followers: {ranks}'
    assert 'WARNING: you cannot use accelerators' not in s
else:
    assert not ranks,f'CPU/unsupported mode incorrectly enabled GPU: {ranks}'
    assert 'WARNING: you cannot use accelerators' in s or 'retaining the stock CPU path' in s
print('I95_DISPATCH_PASS',mode,sorted(ranks))
