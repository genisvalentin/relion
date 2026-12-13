import importlib.util
import json
import pathlib
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

CHECK = pathlib.Path(__file__).resolve().parents[1] / 'check.py'


class LinkCheckTests(unittest.TestCase):
    def test_missing_local_target_is_reported(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            (root / 'guide.md').write_text('[missing](not-here.md)\n')
            result = subprocess.run(
                [sys.executable, str(CHECK), '--root', tmp, '--links-only', 'guide.md'],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assertIn('not-here.md', result.stdout)

    def test_duplicate_fixture_id_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            source_root = CHECK.parents[2]
            catalog = json.loads((source_root / 'benchmarks/fixtures.json').read_text())
            catalog['fixtures'] = [catalog['fixtures'][0], catalog['fixtures'][0]]
            (root / 'catalog.json').write_text(json.dumps(catalog))
            result = subprocess.run(
                [sys.executable, str(CHECK), '--root', str(source_root),
                 '--catalog', str(root / 'catalog.json')],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assertIn('duplicate fixture ID FIX-BG-L2', result.stdout)

    def test_default_mode_checks_required_entry_documents(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            (root / 'catalog.json').write_text(json.dumps({'fixtures': []}))
            result = subprocess.run(
                [sys.executable, str(CHECK), '--root', tmp, '--catalog', 'catalog.json'],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assertIn('CONTRIBUTING.md: missing document', result.stdout)

    def test_unknown_recipe_is_reported(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            (root / 'catalog.json').write_text(json.dumps({'fixtures': [
                {'id': 'FIX-TEST', 'source_note': 'note.md', 'recipes': ['missing-recipe.sh']}]}))
            result = subprocess.run(
                [sys.executable, str(CHECK), '--root', tmp, '--catalog', 'catalog.json'],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 1, result.stderr)
            self.assertIn('missing-recipe.sh', result.stdout)

    def test_unfilled_receipt_template_is_not_evidence(self):
        root = CHECK.parents[2]
        result = subprocess.run(
            [sys.executable, str(CHECK), '--links-only', '--receipt',
             str(root / 'benchmarks/receipt-template.json')],
            capture_output=True, text=True)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn('candidate_sha', result.stdout)

    def synthetic_receipt(self):
        # Deliberately synthetic metadata for schema tests; never published as run evidence.
        root = CHECK.parents[2]
        receipt = json.loads((root / 'benchmarks/receipt-template.json').read_text())
        receipt['issue'] = 1
        receipt['experiment_id'] = 'synthetic-unit-test-not-a-real-run'
        receipt['started_utc'] = receipt['ended_utc'] = '2000-01-01T00:00:00Z'
        receipt['source'] = dict(candidate_sha='a' * 40, base_sha='b' * 40,
                                 control_sha='c' * 40, clean=True)
        receipt['binary']['sha256'] = 'd' * 64
        receipt['inputs'][0]['sha256'] = 'e' * 64
        return receipt

    def test_nonfinite_receipt_measurement_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            receipt = self.synthetic_receipt()
            receipt['measurements'] = [dict(metric='test', value=float('nan'),
                                             unit='test', scope='synthetic')]
            path = pathlib.Path(tmp) / 'receipt.json'
            path.write_text(json.dumps(receipt))
            result = subprocess.run(
                [sys.executable, str(CHECK), '--links-only', '--receipt', str(path)],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 1, result.stdout)
            self.assertIn('non-finite', result.stdout)

    def test_invalid_fixture_status_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = CHECK.parents[2]
            catalog = json.loads((root / 'benchmarks/fixtures.json').read_text())
            catalog['fixtures'][0]['status'] = 'invented-status'
            path = pathlib.Path(tmp) / 'catalog.json'
            path.write_text(json.dumps(catalog))
            result = subprocess.run(
                [sys.executable, str(CHECK), '--catalog', str(path)],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 1, result.stdout)
            self.assertIn('invented-status', result.stdout)

    def test_receipt_clean_flag_must_be_boolean(self):
        with tempfile.TemporaryDirectory() as tmp:
            receipt = self.synthetic_receipt()
            receipt['source']['clean'] = 1
            path = pathlib.Path(tmp) / 'receipt.json'
            path.write_text(json.dumps(receipt))
            result = subprocess.run(
                [sys.executable, str(CHECK), '--links-only', '--receipt', str(path)],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 1, result.stdout)
            self.assertIn('clean', result.stdout)

    def test_numeric_overflow_in_receipt_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            receipt = self.synthetic_receipt()
            receipt['measurements'] = [dict(metric='test', value=1.234,
                                             unit='test', scope='synthetic')]
            path = pathlib.Path(tmp) / 'receipt.json'
            path.write_text(json.dumps(receipt).replace('"value": 1.234', '"value": 1e999'))
            result = subprocess.run(
                [sys.executable, str(CHECK), '--links-only', '--receipt', str(path)],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 1, result.stdout)
            self.assertIn('non-finite', result.stdout)

    def test_valid_local_links_do_not_require_network(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            (root / 'target.md').write_text('# Target\n')
            (root / 'guide.md').write_text(
                '[local](target.md#target) [external](https://example.invalid/no-fetch)\n')
            result = subprocess.run(
                [sys.executable, str(CHECK), '--root', tmp, '--links-only', 'guide.md'],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_outside_repository_link_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            (root / 'guide.md').write_text('[outside](../not-owned.md)\n')
            result = subprocess.run(
                [sys.executable, str(CHECK), '--root', tmp, '--links-only', 'guide.md'],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 1, result.stdout)
            self.assertIn('outside-repository', result.stdout)

    def test_synthetic_not_run_receipt_passes_structure_only(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = pathlib.Path(tmp) / 'receipt.json'
            path.write_text(json.dumps(self.synthetic_receipt()))
            result = subprocess.run(
                [sys.executable, str(CHECK), '--links-only', '--receipt', str(path)],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn('not scientific validation', result.stdout)

    def test_catalog_version_must_not_be_a_boolean(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = CHECK.parents[2]
            catalog = json.loads((root / 'benchmarks/fixtures.json').read_text())
            catalog['catalog_version'] = True
            path = pathlib.Path(tmp) / 'catalog.json'
            path.write_text(json.dumps(catalog))
            result = subprocess.run(
                [sys.executable, str(CHECK), '--catalog', str(path)],
                capture_output=True, text=True)
            self.assertEqual(result.returncode, 1, result.stdout)
            self.assertIn('catalog_version', result.stdout)

    def test_links_work_without_python39_path_api(self):
        # Simulate the missing method, not a claim of a native Python 3.8 test run.
        spec = importlib.util.spec_from_file_location('collaboration_check', CHECK)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            (root / 'target.md').write_text('# Target\n')
            (root / 'guide.md').write_text('[target](target.md)\n')
            with patch.object(pathlib.Path, 'is_relative_to', create=True,
                              side_effect=AttributeError('not available before Python 3.9')):
                try:
                    errors = module.check_links(root, ['guide.md'])
                except AttributeError as error:
                    self.fail(str(error))
            self.assertEqual(errors, [])

    def test_no_selected_checks_cannot_report_pass(self):
        result = subprocess.run([sys.executable, str(CHECK), '--links-only'],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn('no checks selected', result.stdout)

    def test_empty_markdown_target_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            for target in ('', '<>'):
                with self.subTest(target=target):
                    (root / 'guide.md').write_text('[empty](' + target + ')\n')
                    result = subprocess.run(
                        [sys.executable, str(CHECK), '--root', tmp, '--links-only', 'guide.md'],
                        capture_output=True, text=True)
                    self.assertEqual(result.returncode, 1, result.stdout)
                    self.assertIn('empty target', result.stdout)


if __name__ == '__main__':
    unittest.main()
