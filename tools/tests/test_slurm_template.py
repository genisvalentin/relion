"""Exercise the rendered RELION queue template without a Slurm installation."""
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
import unittest


TEMPLATE = Path(os.environ.get('RELION_TEST_QUEUE_TEMPLATE',
    Path(__file__).resolve().parents[1] / 'slurm/relion-p100-5mpi-7threads.sbatch'))


class TestP100QueueTemplate(unittest.TestCase):
    def launch(self, cpus, ranks='5', threads='7', job_id='1', step_exit=0):
        text = TEMPLATE.read_text()
        placeholders = {
            'mpinodes': ranks, 'threads': threads, 'queue': 'gpu',
            'errfile': 'run.err', 'outfile': 'run.out',
            'command': f'`which relion_refine_mpi` --j {threads} --gpu 0:1:2:3',
        }
        for key, value in placeholders.items():
            text = text.replace(f'XXX{key}XXX', value)
        with TemporaryDirectory() as directory:
            tmp = Path(directory)
            script = tmp / 'run_submit.script'
            script.write_text(text)
            stub = tmp / 'srun'
            stub.write_text('#!/bin/bash\n'
                            'printf "%s\\n" "$@" > invoked\n'
                            'if [[ -v SLURM_CPUS_PER_TASK || -v SLURM_TRES_PER_TASK || -v SLURM_EXACT ]]; then exit 98; fi\n'
                            'exit "$STEP_EXIT"\n')
            # An absolute path from the GUI's backtick command, not a real MPI execution.
            exe = tmp / 'relion_refine_mpi'
            exe.touch()
            stub.chmod(0o755)
            exe.chmod(0o755)
            env = {'PATH': f'{tmp}:/usr/bin:/bin', 'STEP_EXIT': str(step_exit),
                   'SLURM_CPUS_PER_TASK': '7', 'SLURM_TRES_PER_TASK': 'cpu=7',
                   'SLURM_EXACT': '1', 'SLURM_JOB_NODELIST': 'node123'}
            if cpus is not None:
                env['SLURM_JOB_CPUS_PER_NODE'] = cpus
            if job_id is not None:
                env['SLURM_JOB_ID'] = job_id
            subprocess.run(['bash', '-n', script], cwd=tmp, env=env, check=True)
            result = subprocess.run(['bash', script], cwd=tmp, env=env, capture_output=True, text=True)
            args = (tmp / 'invoked').read_text().splitlines() if (tmp / 'invoked').exists() else None
            if args:
                self.assertEqual(args[3], str(exe))
                args[3] = exe.name
            return result, args

    def test_accepts_32_cpus_with_five_mpi_ranks(self):
        for cpus in ('32', '32(x1)', '29', '40'):
            with self.subTest(cpus=cpus):
                result, args = self.launch(cpus)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(args, ['--mpi=pmi2', '--nodes=1', '--ntasks=5',
                                        'relion_refine_mpi', '--j', '7', '--gpu', '0:1:2:3'])
                self.assertIn('node123', result.stdout)

    def test_rejects_invalid_or_small_allocations_before_srun(self):
        for cpus in ('28', '32(x2)', '32,32', '32(x1),32', '32junk', None):
            with self.subTest(cpus=cpus):
                result, args = self.launch(cpus)
                self.assertEqual(result.returncode, 2)
                self.assertIn('SLURM_JOB_CPUS_PER_NODE=', result.stderr)
                self.assertIsNone(args)

    def test_rejects_wrong_gui_values_or_non_batch_use(self):
        for kwargs in ({'threads': '10'}, {'ranks': '6'}, {'job_id': None}):
            with self.subTest(kwargs=kwargs):
                result, args = self.launch('40', **kwargs)
                self.assertEqual(result.returncode, 2)
                self.assertIsNone(args)

    def test_propagates_srun_failure(self):
        result, args = self.launch('32', step_exit=17)
        self.assertIsNotNone(args)
        self.assertEqual(result.returncode, 17)

    def test_requests_one_exclusive_node_and_four_p100s(self):
        directives = set(line.removeprefix('#SBATCH ') for line in TEMPLATE.read_text().splitlines()
                         if line.startswith('#SBATCH '))
        self.assertEqual(directives, {'--nodes=1', '--ntasks=5', '--exclusive', '--partition=XXXqueueXXX',
                                      '--gres=gpu:p100:4', '--mem=0', '--error=XXXerrfileXXX', '--output=XXXoutfileXXX'})
