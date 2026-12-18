---
name: Bug or correctness regression
about: Report a reproducible fork bug with evidence and honest coverage.
title: '[Bug] '
labels: 'state:backlog,decision:pending,kind:bug'
assignees: ''
---

Read [CONTRIBUTING.md](https://github.com/tobiassonlab/relion/blob/relion-glasgow/CONTRIBUTING.md) and search open/closed issues first. Filing an issue is not an implementation claim. Never attach credentials, confidential raw data or an unlicensed fixture.

## Problem and minimal reproduction

Expected versus observed behavior, first failing step, affected code/log lines and user impact. Give an authorized minimal reproduction or explicitly describe missing access. Do not silently substitute another fixture.

## Exact identities

- Fork branch and full commit SHA; regression base/control if known:
- Executed binary path/version/SHA-256 and build recipe:
- Fixture ID/version and input/half-set/mask/restart manifest, or explicitly new/own data:
- Exact argv, cwd, scientific flags, relevant environment and observed backend/dispatch:

## Environment (your choice, report actual allocation)

OS/container/scheduler, CPU/GPU/architecture/driver, toolkit/compiler/MPI/libraries, memory/cores, ranks/threads/device mapping/binding and contention. A CPU build is not evidence of GPU runtime.

## Actual result and evidence

Separate refinement/postprocess/scorer exit codes, full relevant error/context, expected outputs versus observed artifacts, stable log/receipt links and hashes. For a quality regression, include both corrected masked FSC crossings/deltas, matched reference/mask/scorer and arithmetic checks. Record not-run/blocked tests honestly.

## Ownership and next action

Duplicate/parent/discovered-in links, proposed owning deliverable, reproduction or data/hardware blocker, safe fallback and requested next decision. Do not claim another issue's paths or run on shared resources without permission.
