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
            'COLD_HISTORY_ONLY_SENTINEL\n\n'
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
        s_res_hist = self.run_sot('search', 'COLD_HISTORY_ONLY_SENTINEL')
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

    def test_impacted_drift_smart_search_and_lossless_retire(self):
        self.seed_sample_sot()
        # Add Chinese SOT doc with applies_to, aliases, verify and global INV doc
        auth_dir = self.root / 'docs/sot/auth'
        sec_dir = self.root / 'docs/sot/security'
        auth_dir.mkdir(parents=True, exist_ok=True)
        sec_dir.mkdir(parents=True, exist_ok=True)
        (sec_dir / 'SECURITY.md').write_text(
            '# Global Security\n\n'
            '## INV-SEC-001: Secret Hygiene\n\n'
            'Never emit plaintext tokens in logs.\n',
            encoding='utf-8',
        )
        (auth_dir / 'SESSION.md').write_text(
            '# 登录会话规范\n\n'
            '## INV-AUTH: 鉴权不变量\n\n'
            '所有受保护接口必须校验有效会话。\n\n'
            '## RULE-AUTH-001: 登录会话超时\n\n'
            '闲置 30 分钟后会话必须过期失效。\n\n'
            '## RULE-AUTH-002: 旧版 Cookie 兜底\n\n'
            '历史旧版 Cookie 兼容逻辑。\n',
            encoding='utf-8',
        )
        self.run_sot('sync', code=0)

        # Attach applies_to, aliases, verify to manifest entries and confirm refresh-manifest/sync preserves them
        m_path = self.root / 'docs/sot/manifest.yaml'
        m_text = m_path.read_text(encoding='utf-8')
        m_text = m_text.replace(
            '    topics: ["Global Security"]\n',
            '    topics: ["Global Security"]\n    applies_to: ["**"]\n',
        )
        m_text = m_text.replace(
            '    topics: ["登录会话规范"]\n',
            '    topics: ["登录会话规范"]\n'
            '    applies_to: ["src/auth/**", "db/migrations/*auth*"]\n'
            '    aliases: ["鉴权", "session", "token"]\n'
            '    verify: ["pytest tests/auth"]\n',
        )
        m_path.write_text(m_text, encoding='utf-8')
        self.run_checker(code=0)
        # Re-running sync must preserve applies_to, aliases, verify
        (auth_dir / 'SESSION.md').write_text(
            (auth_dir / 'SESSION.md').read_text(encoding='utf-8') + '\n补充说明：刷新令牌轮换。\n',
            encoding='utf-8',
        )
        self.run_sot('sync', code=0)
        m_after = m_path.read_text(encoding='utf-8')
        self.assertIn('applies_to: ["src/auth/**", "db/migrations/*auth*"]', m_after)
        self.assertIn('aliases: ["鉴权", "session", "token"]', m_after)
        self.assertIn('verify: ["pytest tests/auth"]', m_after)

        # Smart search: matches alias + CJK 2-gram fuzzy fallback ("登录态超时" -> "登录会话超时")
        s_alias = self.run_sot('search', 'token')
        self.assertGreaterEqual(s_alias['total_matches'], 1)
        self.assertEqual(s_alias['match_mode'], 'exact')
        self.assertTrue(any(m['path'] == 'docs/sot/auth/SESSION.md' for m in s_alias['matches']))

        s_cjk = self.run_sot('search', '登录态超时')
        self.assertGreaterEqual(s_cjk['total_matches'], 1)
        self.assertEqual(s_cjk['match_mode'], 'fuzzy')
        self.assertEqual(s_cjk['matches'][0]['id'], 'RULE-AUTH-001')

        # Impacted lookup: domain match + global INV match + unmapped path + verify commands + --with-clauses
        imp = self.run_sot('impacted', 'src/auth/login.py', 'src/other/util.py', '--with-clauses')
        matched_paths = [d['path'] for d in imp['matched_documents']]
        self.assertIn('docs/sot/auth/SESSION.md', matched_paths)
        self.assertIn('docs/sot/security/SECURITY.md', matched_paths)
        self.assertEqual(imp['verify_commands'], ['pytest tests/auth'])
        self.assertEqual(imp['unmapped_paths'], ['src/other/util.py'])
        clause_ids = [c['id'] for c in imp['clauses']]
        self.assertIn('INV-SEC-001', clause_ids)
        self.assertIn('INV-AUTH', clause_ids)
        self.assertIn('RULE-AUTH-001', clause_ids)
        # Invariants appear before regular rules in --with-clauses output
        self.assertLess(clause_ids.index('INV-AUTH'), clause_ids.index('RULE-AUTH-001'))

        # Drift check inside a real git repo: detects unreviewed domain edits and fails on dangling code-to-SOT refs
        subprocess.run(['git', 'init', '-q'], cwd=self.root, check=True)
        subprocess.run(['git', 'config', 'user.name', 'p2t2c-test'], cwd=self.root, check=True)
        subprocess.run(['git', 'config', 'user.email', 'p2t2c@example.invalid'], cwd=self.root, check=True)
        code_file = self.root / 'src/auth/login.py'
        code_file.parent.mkdir(parents=True, exist_ok=True)
        code_file.write_text('# Implements: RULE-AUTH-001\ndef login():\n    return True\n', encoding='utf-8')
        subprocess.run(['git', 'add', '.'], cwd=self.root, check=True)
        subprocess.run(['git', 'commit', '-qm', 'baseline'], cwd=self.root, check=True)

        # Modify mapped code without updating SOT -> review_needed (exit 0)
        code_file.write_text('# Implements: RULE-AUTH-001\ndef login():\n    return False\n', encoding='utf-8')
        dr_rev = self.run_sot('drift', code=0)
        self.assertEqual(dr_rev['state'], 'review_needed')
        self.assertEqual([d['sot_path'] for d in dr_rev['review_domains']], ['docs/sot/auth/SESSION.md'])
        self.assertEqual(dr_rev['dangling_code_references'], [])

        # Introduce dangling code-to-SOT reference -> failed (exit 1)
        code_file.write_text('# Implements: RULE-AUTH-999\ndef login():\n    return False\n', encoding='utf-8')
        dr_fail = self.run_sot('drift', code=1)
        self.assertEqual(dr_fail['state'], 'failed')
        self.assertEqual(dr_fail['dangling_code_references'][0]['id'], 'RULE-AUTH-999')

        # Restore valid code ref and test lossless retire
        code_file.write_text('# Implements: RULE-AUTH-001\ndef login():\n    return True\n', encoding='utf-8')
        # Add an active reference to RULE-AUTH-002 from PRODUCT.md -> retire must block with zero writes!
        prod = self.root / 'docs/sot/product/PRODUCT.md'
        prod_orig = prod.read_text(encoding='utf-8')
        prod.write_text(prod_orig + '\nDepends on RULE-AUTH-002.\n', encoding='utf-8')
        self.run_sot('sync', code=0)
        hist_target = 'docs/sot/_history/auth/SESSION_HISTORY.md'
        blocked = self.run_sot('retire', 'RULE-AUTH-002', '--to', hist_target, '--apply', code=1)
        self.assertEqual(blocked['state'], 'blocked_by_references')
        self.assertFalse((self.root / hist_target).exists())
        self.assertIn('RULE-AUTH-002', (auth_dir / 'SESSION.md').read_text(encoding='utf-8'))

        # Clear active bare reference, dry-run writes nothing, then --apply moves verbatim and syncs
        prod.write_text(prod_orig, encoding='utf-8')
        self.run_sot('sync', code=0)
        dry = self.run_sot('retire', 'RULE-AUTH-002', '--to', hist_target, '--replaced-by', 'RULE-AUTH-001', '--dry-run', code=0)
        self.assertEqual(dry['state'], 'dry_run')
        self.assertFalse((self.root / hist_target).exists())

        retired = self.run_sot('retire', 'RULE-AUTH-002', '--to', hist_target, '--replaced-by', 'RULE-AUTH-001', '--apply', code=0)
        self.assertEqual(retired['state'], 'retired')
        self.assertTrue((self.root / hist_target).is_file())
        hist_text = (self.root / hist_target).read_text(encoding='utf-8')
        self.assertIn('## RULE-AUTH-002: 旧版 Cookie 兜底', hist_text)
        self.assertIn('Replaced-by: `RULE-AUTH-001`', hist_text)
        self.assertNotIn('RULE-AUTH-002', (auth_dir / 'SESSION.md').read_text(encoding='utf-8'))
        self.assertIn('RULE-AUTH-001', (auth_dir / 'SESSION.md').read_text(encoding='utf-8'))
        self.run_checker(code=0)
        self.assertEqual(self.run_sot('lint', '--profile', 'strict', code=0)['state'], 'passed')


if __name__ == '__main__':
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(SotToolingTests)
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    raise SystemExit(0 if result.wasSuccessful() else 1)
