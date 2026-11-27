#!/usr/bin/env python3
"""Contract and guardrail tests for 0.17 SOT architecture, native CLI, and tiered lint policy."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

PARSER = argparse.ArgumentParser()
PARSER.add_argument('release_root', type=Path)
ARGS = PARSER.parse_args()
SOURCE = ARGS.release_root.resolve()


class SotToolingTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.base_temp = tempfile.TemporaryDirectory(prefix='p2t2c-sot-base-')
        cls.base_root = Path(cls.base_temp.name)
        proc = subprocess.run(
            ['bash', str(SOURCE / '.p2t2c/bin/p2t2c_install.sh'), '--apply', '--target', str(cls.base_root)],
            text=True, capture_output=True, timeout=120,
        )
        if proc.returncode != 0:
            raise AssertionError((proc.stdout[-3000:], proc.stderr[-3000:]))

    @classmethod
    def tearDownClass(cls):
        cls.base_temp.cleanup()

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='p2t2c-sot-test-')
        self.root = Path(self.temp.name) / 'project'
        shutil.copytree(self.base_root, self.root)
        self.cli = self.root / '.p2t2c/bin/p2t2c'

    def tearDown(self):
        self.temp.cleanup()

    def run_sot(self, *args, code=0, as_json=True):
        cmd = [str(self.cli), 'sot', *args]
        if as_json:
            cmd.append('--json')
        proc = subprocess.run(cmd, cwd=self.root, text=True, capture_output=True, timeout=30)
        self.assertEqual(proc.returncode, code, (cmd, proc.stdout, proc.stderr))
        self.assertNotIn('Use of uninitialized', proc.stderr)
        self.assertNotIn('Wide character', proc.stderr)
        return json.loads(proc.stdout) if (as_json and proc.stdout.strip()) else proc.stdout

    def run_checker(self, code=0):
        proc = subprocess.run(['bash', '.p2t2c/bin/check_p2t2c.sh'], cwd=self.root,
                              text=True, capture_output=True, timeout=30)
        self.assertEqual(proc.returncode, code, (proc.stdout, proc.stderr))
        return proc

    def seed_sample_sot(self):
        arch_dir = self.root / 'docs/sot/architecture'
        prod_dir = self.root / 'docs/sot/product'
        hist_dir = self.root / 'docs/sot/_history/product'
        res_dir = self.root / 'docs/sot/prompts'
        for d in (arch_dir, prod_dir, hist_dir, res_dir):
            d.mkdir(parents=True, exist_ok=True)

        (arch_dir / 'ARCHITECTURE.md').write_text(
            '# System Architecture\n\n'
            '## INV-ARCH: Architecture Global Invariants\n\n'
            '1. Never log raw secrets.\n'
            '2. Unknown protocol versions must fail closed.\n\n'
            '## RULE-ARCH-118-001: Storage Versioning\n\n'
            'Storage schemas evolve independently. See `DEC-PROD-115-005` and `RULE-PROD-103B-001`.\n\n'
            '### RULE-ARCH-118-002: Migration Rollback Safety\n\n'
            'Migrations must preserve prior bytes on failure. Historical rationale in '
            '[OLD_HISTORY.md](../_history/product/OLD_HISTORY.md#DEC-OLD-001).\n'
            '```text\nRULE-FAKE-999-999 inside code fence must be ignored.\n```\n',
            encoding='utf-8',
        )
        (prod_dir / 'PRODUCT.md').write_text(
            '# Product Behavior\n\n'
            '<a id="RULE-PROD-103B-001"></a>\n\n'
            '## RULE-PROD-103B-001: Checkout Currency\n\n'
            'Amounts use integer minor units.\n\n'
            '<a id="DEC-PROD-115-005"></a>\n\n'
            '## DEC-PROD-115-005: Keep Minor-Unit Integers\n\n'
            'Date: 2026-11-28\n\n'
            'Avoids floating-point rounding drift.\n',
            encoding='utf-8',
        )
        (hist_dir / 'OLD_HISTORY.md').write_text(
            '# Retired Product History\n\n'
            '## RULE-PROD-103B-001: Retired Duplicate ID Allowed In Cold History\n\n'
            'Status: Superseded\n\n'
            '## DEC-OLD-001: Retired Old Choice\n\n'
            'Status: Superseded\n',
            encoding='utf-8',
        )
        # Exact resource file > 25KB must be exempt from prose budget & default search
        (res_dir / 'PROMPT_COMMON_RESOURCES.md').write_text(
            '# Prompt Exact Resources\n\n' + ('RESOURCE_PAYLOAD_TOKEN ' * 1500) + '\n',
            encoding='utf-8',
        )
        res = self.run_sot('refresh-manifest')
        self.assertEqual(res['state'], 'updated')
        self.assertEqual(len(res['added']), 3)

    def test_multisegment_ids_search_outline_read_and_index(self):
        self.seed_sample_sot()
        # Checker passes with multi-segment RULE/DEC/INV, _history duplicate ID, exact resource, and fenced fake ID
        self.run_checker(code=0)
        self.assertEqual(self.run_sot('refresh-manifest', '--check')['state'], 'current')

        # Search skips _history/ and *_RESOURCES.md
        s_res = self.run_sot('search', 'Storage')
        self.assertGreaterEqual(s_res['total_matches'], 1)
        self.assertEqual(s_res['matches'][0]['id'], 'RULE-ARCH-118-001')
        s_res_resource = self.run_sot('search', 'RESOURCE_PAYLOAD_TOKEN')
        self.assertEqual(s_res_resource['total_matches'], 0)
        s_res_hist = self.run_sot('search', 'Retired Duplicate')
        self.assertEqual(s_res_hist['total_matches'], 0)

        # Outline reports exact units without HTML markers
        o_res = self.run_sot('outline', 'docs/sot/architecture/ARCHITECTURE.md')
        unit_ids = [u['id'] for u in o_res['units']]
        self.assertIn('INV-ARCH', unit_ids)
        self.assertIn('RULE-ARCH-118-001', unit_ids)
        self.assertIn('RULE-ARCH-118-002', unit_ids)

        # Compact batch read deduplicates shared INV-ARCH & parent, splits RULE vs DEC dependencies
        r_res = self.run_sot('read', 'RULE-ARCH-118-001', 'RULE-ARCH-118-002', '--compact')
        emitted_ids = [c['id'] for c in r_res['clauses']]
        self.assertEqual(emitted_ids.count('INV-ARCH'), 1)
        self.assertEqual(emitted_ids.count('RULE-ARCH-118-001'), 1)
        self.assertEqual(emitted_ids.count('RULE-ARCH-118-002'), 1)
        self.assertEqual([d['id'] for d in r_res['rule_dependencies']], ['RULE-PROD-103B-001'])
        self.assertEqual([d['id'] for d in r_res['decision_dependencies']], ['DEC-PROD-115-005'])
        self.assertEqual(r_res['unresolved_references'], [])

        # --no-inv suppresses automatic invariant attachment
        r_no_inv = self.run_sot('read', 'RULE-ARCH-118-001', '--no-inv')
        self.assertNotIn('INV-ARCH', [c['id'] for c in r_no_inv['clauses']])

        # Adjacent trailing <a id="..."></a> anchor does not leak into previous clause or dependencies
        r_prod = self.run_sot('read', 'RULE-PROD-103B-001', '--compact')
        self.assertNotIn('DEC-PROD-115-005', r_prod['clauses'][-1]['text'])
        self.assertEqual(r_prod['decision_dependencies'], [])

        # Derived index generation, freshness check, and Checker non-warning
        idx_res = self.run_sot('index')
        self.assertEqual(idx_res['path'], 'docs/sot/INDEX.md')
        self.assertEqual(idx_res['state'], 'generated')
        idx_text = (self.root / 'docs/sot/INDEX.md').read_text(encoding='utf-8')
        self.assertTrue(idx_text.startswith('# DERIVED / DO NOT EDIT'))
        self.assertIn('ARCHITECTURE.md', idx_text)
        self.assertIn('PROMPT_COMMON_RESOURCES.md', idx_text)
        self.assertEqual(self.run_sot('index', '--check')['state'], 'current')
        chk = self.run_checker(code=0)
        self.assertNotIn('UNINDEXED_PROJECT_TRUTH: docs/sot/INDEX.md', chk.stderr)

    def test_core_integrity_blocks_dangling_refs_superseded_and_history_r2(self):
        self.seed_sample_sot()
        prod = self.root / 'docs/sot/product/PRODUCT.md'
        original = prod.read_text(encoding='utf-8')

        # Dangling bare active reference fails both checker and sot lint
        prod.write_text(original + '\nSee RULE-MISSING-404-001 for details.\n', encoding='utf-8')
        self.run_sot('refresh-manifest')
        chk = self.run_checker(code=1)
        self.assertIn('dangling active SOT reference RULE-MISSING-404-001', chk.stderr)
        lint = self.run_sot('lint', code=1)
        self.assertTrue(any('RULE-MISSING-404-001' in e for e in lint['errors']))

        # Active Status: Superseded fails both checker and sot lint
        prod.write_text(original + '\n## RULE-PROD-999-001: Old\n\nStatus: Superseded\n', encoding='utf-8')
        self.run_sot('refresh-manifest')
        chk = self.run_checker(code=1)
        self.assertIn('Superseded status', chk.stderr)
        lint = self.run_sot('lint', code=1)
        self.assertTrue(any('Superseded status' in e for e in lint['errors']))

        # Restore valid SOT and verify R2 truth_ref targeting docs/sot/_history/ is rejected
        prod.write_text(original, encoding='utf-8')
        self.run_sot('refresh-manifest')
        self.run_checker(code=0)
        proc = subprocess.run(
            [str(self.cli), 'create', '--id', 'SP-20261128-hist-r2', '--risk', 'R2',
             '--truth-ref', 'docs/sot/_history/product/OLD_HISTORY.md', '--json'],
            cwd=self.root, text=True, capture_output=True, timeout=30,
        )
        self.assertEqual(proc.returncode, 0, proc.stdout)
        sp = self.root / 'docs/proposals/SP-20261128-hist-r2.md'
        hist_sha = subprocess.check_output(
            ['shasum', '-a', '256', str(self.root / 'docs/sot/_history/product/OLD_HISTORY.md')], text=True
        ).split()[0]
        sp_text = sp.read_text(encoding='utf-8')
        sp_text = sp_text.replace('status: proposed', 'status: approved')
        sp_text = sp_text.replace('decision: pending', 'decision: approved')
        sp_text = sp_text.replace('decision_ref: none', 'decision_ref: user-20261128')
        sp_text = sp_text.replace('truth_digest: none', f'truth_digest: {hist_sha}')
        sp.write_text(sp_text, encoding='utf-8')
        val = subprocess.run(
            [str(self.cli), 'validate-docs', '--proposal', 'SP-20261128-hist-r2', '--json'],
            cwd=self.root, text=True, capture_output=True, timeout=30,
        )
        self.assertNotEqual(val.returncode, 0)
        self.assertIn('cannot target history', val.stdout)

    def test_tiered_sot_policy_and_archive_decoupling(self):
        self.seed_sample_sot()
        bloated = self.root / 'docs/sot/product/BLOATED.md'
        bloated.write_text(
            '# Bloated Doc\n\n'
            '> 472后继：临时堆叠横幅\n\n'
            '## RULE-PROD-500-001: Oversized Clause\n\n'
            'Status: Partially superseded\n\n'
            'Trace call_0123456789abcdef legacy_term_ban\n\n'
            + ('A' * 26000) + '\n',
            encoding='utf-8',
        )
        self.run_sot('refresh-manifest')

        # Default policy is advisory: exit 0 with warnings
        adv = self.run_sot('lint', code=0)
        self.assertEqual(adv['state'], 'warnings')
        self.assertEqual(adv['profile'], 'advisory')
        joined_w = '\n'.join(adv['warnings'])
        self.assertIn('exceeds budget', joined_w)
        self.assertIn('Partially superseded', joined_w)
        self.assertIn('stacked amendment banner', joined_w)
        self.assertIn('temporary noise pattern', joined_w)

        # Archive remains decoupled from sot lint warnings
        subprocess.run(
            [str(self.cli), 'create', '--id', 'SP-20261128-decoupled', '--shape', 'compact', '--risk', 'R1', '--json'],
            cwd=self.root, check=True, capture_output=True, text=True,
        )
        sp = self.root / 'docs/proposals/SP-20261128-decoupled.md'
        t = sp.read_text(encoding='utf-8')
        t = t.replace('work_status: planned', 'work_status: in_progress')
        t = t.replace('Known blockers: present', 'Known blockers: none')
        t = t.replace('Summary: pending', 'Summary: Verified decoupled archive.')
        sp.write_text(t, encoding='utf-8')
        arch = subprocess.run(
            [str(self.cli), 'archive', '--proposal', 'SP-20261128-decoupled', '--json'],
            cwd=self.root, text=True, capture_output=True, timeout=30,
        )
        self.assertEqual(arch.returncode, 0, arch.stdout)
        self.assertEqual(json.loads(arch.stdout)['state'], 'completed')

        # Strict policy via .p2t2c/sot_policy.yaml turns all anti-entropy warnings + custom forbidden terms + stale index into errors
        (self.root / '.p2t2c/sot_policy.yaml').write_text(
            'schema_version: 1\n'
            'sot_policy:\n'
            '  mode: strict\n'
            '  active_prose_char_budget: 25000\n'
            '  budget_exempt_paths: []\n'
            '  forbid_partially_superseded: true\n'
            '  forbid_stacked_amendments: true\n'
            '  forbid_temp_noise_patterns:\n'
            '    - "call_[0-9a-f]{10,}"\n'
            '  derived_index_path: "docs/sot/INDEX.md"\n'
            '  custom_forbidden_terms:\n'
            '    - "legacy_term_ban"\n',
            encoding='utf-8',
        )
        strict = self.run_sot('lint', code=1)
        self.assertEqual(strict['state'], 'failed')
        joined_e = '\n'.join(strict['errors'])
        self.assertIn('exceeds budget', joined_e)
        self.assertIn('Partially superseded', joined_e)
        self.assertIn('stacked amendment banner', joined_e)
        self.assertIn('temporary noise pattern', joined_e)
        self.assertIn("forbidden term 'legacy_term_ban'", joined_e)
        self.assertIn('derived SOT index is stale', joined_e)

        # Profile override --profile off silences policy checks (while keeping core errors active)
        off = self.run_sot('lint', '--profile', 'off', code=0)
        self.assertEqual(off['state'], 'passed')
        self.assertEqual(off['warnings'], [])

    def test_sot_sync_and_read_with_deps_budget(self):
        self.seed_sample_sot()
        # read --with-deps expands depth-1 RULE dependency in one call while leaving DEC on demand
        r1 = self.run_sot('read', 'RULE-ARCH-118-001', '--compact', '--with-deps')
        ids = [c['id'] for c in r1['clauses']]
        self.assertIn('INV-ARCH', ids)
        self.assertIn('RULE-ARCH-118-001', ids)
        self.assertIn('RULE-PROD-103B-001', ids)
        self.assertNotIn('DEC-PROD-115-005', ids)
        self.assertEqual(r1['with_deps'], 1)
        self.assertEqual(r1['rule_dependencies'], [])
        self.assertEqual([d['id'] for d in r1['decision_dependencies']], ['DEC-PROD-115-005'])
        self.assertEqual(r1['truncated_dependencies'], [])

        # Tight --max-chars budget skips expanding dependency and reports it cleanly
        r_budget = self.run_sot('read', 'RULE-ARCH-118-001', '--compact', '--with-deps', '1', '--max-chars', '20')
        self.assertNotIn('RULE-PROD-103B-001', [c['id'] for c in r_budget['clauses']])
        self.assertEqual([d['id'] for d in r_budget['truncated_dependencies']], ['RULE-PROD-103B-001'])

        # sot sync refreshes manifest + derived index and validates core integrity in one step
        (self.root / '.p2t2c/sot_policy.yaml').write_text(
            'schema_version: 1\nsot_policy:\n  mode: advisory\n  derived_index_path: "docs/sot/INDEX.md"\n',
            encoding='utf-8',
        )
        prod = self.root / 'docs/sot/product/PRODUCT.md'
        prod.write_text(prod.read_text(encoding='utf-8') + '\n## RULE-PROD-200-001: Refund Window\n\nRefunds within 7 days.\n', encoding='utf-8')
        chk_stale = self.run_sot('sync', '--check', code=1)
        self.assertEqual(chk_stale['state'], 'stale')
        synced = self.run_sot('sync', code=0)
        self.assertEqual(synced['state'], 'synced')
        self.assertEqual(synced['manifest']['state'], 'updated')
        self.assertEqual(synced['index']['state'], 'generated')
        self.assertEqual(self.run_sot('sync', '--check', code=0)['state'], 'current')

        # Core integrity failure makes sot sync exit 1 with state=failed
        prod.write_text(prod.read_text(encoding='utf-8') + '\nBroken ref RULE-GHOST-404.\n', encoding='utf-8')
        failed = self.run_sot('sync', code=1)
        self.assertEqual(failed['state'], 'failed')
        self.assertTrue(any('RULE-GHOST-404' in e for e in failed['errors']))


if __name__ == '__main__':
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(SotToolingTests)
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    raise SystemExit(0 if result.wasSuccessful() else 1)
