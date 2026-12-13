# Duplicate I70 queue run (2026-12-10 02:30-02:39) - not evidence
A second `queue.sh` launch (queued before a context handoff, waiting on another job) ran after `mb-r1` had been
completed and swept. It rebuilt `builds/I60MB`, skipped every run as done, and re-ran posecmp/check.py on the swept
outputs: posecmp could not find `run_it001_data.star` and check.py found no model STARs, so it printed `I70_CHECK FAIL`.
Those files were moved here. The valid record is `runs/I70/queue-r1.out` (I70_CHECK PASS, 0 changed poses), excerpted in
`mb-r1/check-and-posecmp-from-queue-r1.txt`.
