#!/usr/bin/env python3
"""End-to-end tests for repository-level legacy-compat/ archive and upgrader on frozen 0.14.1."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tarfile
import tempfile
import unittest

PARSER = argparse.ArgumentParser()
PARSER.add_argument('release_root', type=Path)
ARGS = PARSER.parse_args()
SOURCE = ARGS.release_root.resolve()
REPO_ROOT = Path(__file__).resolve().parent.parent
LEGACY_CLI = REPO_ROOT / 'legacy-compat/bin/p2t2c_legacy_upgrade.sh'
ARCHIVE_0141 = REPO_ROOT / 'scripts/fixtures/p2t2c-0.14.1-release-roots.tar.gz'
ARCHIVE_0141_SHA = '7c1491a3df3500c8a9cd31cd3f50257975654a40b86189bd50b9cfbee566e0f2'


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


class LegacyCompatTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='p2t2c-legacy-compat-')
        self.base = Path(self.temp.name)
        self.assertEqual(digest(ARCHIVE_0141), ARCHIVE_0141_SHA)
        frozen = self.base / 'frozen'
        frozen.mkdir()
        with tarfile.open(ARCHIVE_0141) as archive:
            for member in archive.getmembers():
                self.assertFalse(Path(member.name).is_absolute())
                self.assertNotIn('..', Path(member.name).parts)
                self.assertTrue(member.isfile() or member.isdir())
            archive.extractall(frozen)
        for item in [frozen, *frozen.rglob('*')]:
            mode = item.stat().st_mode & 0o777
            item.chmod(mode & ~0o022)
        manifest = (SOURCE / '.p2t2c/manifest.yaml').read_text(encoding='utf-8')
        self.release_name = 'P2T2C_CN' if 'language: "zh-CN"' in manifest else 'P2T2C_EN'
        self.old = frozen / self.release_name
        self.root = self.base / 'legacy-project'
        self.root.mkdir()
        self.cmd(['bash', str(self.old / '.p2t2c/bin/p2t2c_install.sh'), '--apply', '--target', str(self.root)])
        self.assertEqual((self.root / '.p2t2c/VERSION').read_text().strip(), '0.14.1')

    def tearDown(self):
        self.temp.cleanup()

    def cmd(self, args, code=0, cwd=None):
        proc = subprocess.run(args, cwd=cwd or self.root, text=True, capture_output=True, timeout=120)
        self.assertEqual(proc.returncode, code, (args, proc.stdout[-4000:], proc.stderr[-4000:]))
        return proc

    def seed_legacy_artifacts(self):
        (self.root / 'docs/submit_proposals').mkdir(parents=True, exist_ok=True)
        (self.root / 'specs/900-legacy').mkdir(parents=True, exist_ok=True)
        (self.root / 'docs/adr').mkdir(parents=True, exist_ok=True)
        (self.root / 'docs/change_packs').mkdir(parents=True, exist_ok=True)
        (self.root / 'docs/closure').mkdir(parents=True, exist_ok=True)
        (self.root / 'docs/sot/product').mkdir(parents=True, exist_ok=True)

        (self.root / 'docs/submit_proposals/SP-20200101-legacy.md').write_text(
            '# SP-20200101-legacy\n\n## Intent\n\n- Legacy work referencing docs/adr/ADR-900-legacy.md.\n',
            encoding='utf-8',
        )
        (self.root / 'specs/900-legacy/spec.md').write_text(
            '---\nartifact: execution_spec\nchange_pack: docs/change_packs/CPK-900-legacy.md\n---\n# Legacy spec\n',
            encoding='utf-8',
        )
        (self.root / 'specs/900-legacy/plan.md').write_text('# Legacy plan\n', encoding='utf-8')
        (self.root / 'specs/900-legacy/tasks.md').write_text('# Legacy tasks\n', encoding='utf-8')
        (self.root / 'docs/adr/ADR-900-legacy.md').write_text('# ADR-900\n\nHistorical choice.\n', encoding='utf-8')
        (self.root / 'docs/change_packs/CPK-900-legacy.md').write_text(
            '---\nartifact: change_pack\nschema_version: 2\nid: CPK-900-legacy\nrisk: R1\n'
            'source: user_instruction\ntruth_change: false\ngate_a: not_required\nstatus: applied\n---\n',
            encoding='utf-8',
        )
        (self.root / 'docs/closure/CR-900-legacy.md').write_text(
            '---\nartifact: closure_report\nschema_version: 2\nid: CR-900-legacy\nrisk: R1\n'
            'change_pack: docs/change_packs/CPK-900-legacy.md\nexecution_pack: specs/900-legacy\n'
            'truth_drift: none\ndecision: CLOSE\nverification_policy: fresh_pass\n---\n\n'
            '# CR-900-legacy\n\n## Verification Evidence\n\n| Command | Result |\n|---|---|\n| `fixture` | Pass |\n\n'
            '## Remaining Risks\n\n- None.\n',
            encoding='utf-8',
        )
        prod = self.root / 'docs/sot/product/PRODUCT.md'
        prod.write_text(
            '# Product Truth\n\n## DEC-900: Legacy Decision\n\nStatus: Active\nSource: docs/adr/ADR-900-legacy.md\n',
            encoding='utf-8',
        )
        prod_sha = digest(prod)
        manifest = self.root / 'docs/sot/manifest.yaml'
        manifest.write_text(
            manifest.read_text(encoding='utf-8').replace(
                '\nadrs: []',
                f'\n  - path: "docs/sot/product/PRODUCT.md"\n    sha256: "{prod_sha}"\n'
                '    rule_ids: []\n    decision_ids: ["DEC-900"]\n    topics: ["product"]\n\nadrs: []',
            ),
            encoding='utf-8',
        )
        (self.root / 'ACTIVE.md').write_text('See docs/adr/ADR-900-legacy.md.\n', encoding='utf-8')
        (self.root / 'decision-map.json').write_text(
            '{"docs/adr/ADR-900-legacy.md":"docs/sot/product/PRODUCT.md#DEC-900"}\n',
            encoding='utf-8',
        )
        (self.root / '.p2t2c/runs/CPK-active-run').mkdir(parents=True, exist_ok=True)
        (self.root / '.p2t2c/runs/CPK-active-run/marker').write_text('active\n', encoding='utf-8')

    def test_0141_active_legacy_blocked_then_migrated_and_upgraded_to_020(self):
        self.seed_legacy_artifacts()
        before_version = (self.root / '.p2t2c/VERSION').read_bytes()
        before_cpk = (self.root / 'docs/change_packs/CPK-900-legacy.md').read_bytes()
        before_adr = (self.root / 'docs/adr/ADR-900-legacy.md').read_bytes()

        # 1. Main 0.20.0 upgrader must refuse both --dry-run and --apply with zero overwrites
        dry = self.cmd(['bash', str(SOURCE / '.p2t2c/bin/p2t2c_upgrade.sh'), '--dry-run', '--source', str(SOURCE)], code=1)
        self.assertIn('legacy-compat', dry.stdout + dry.stderr)
        apply_blocked = self.cmd(['bash', str(SOURCE / '.p2t2c/bin/p2t2c_upgrade.sh'), '--apply', '--source', str(SOURCE)], code=1)
        self.assertIn('Legacy compatibility report', apply_blocked.stdout)
        reports = sorted((self.root / '.p2t2c/upgrade').glob('*/upgrade-report.md'))
        self.assertTrue(reports)
        self.assertIn('Status: LEGACY_COMPAT_REQUIRED', reports[-1].read_text(encoding='utf-8'))
        self.assertEqual((self.root / '.p2t2c/VERSION').read_bytes(), before_version)
        self.assertEqual((self.root / 'docs/change_packs/CPK-900-legacy.md').read_bytes(), before_cpk)

        # 2. Standalone legacy upgrader also blocks while active run / unmigrated docs exist
        self.cmd(['bash', str(LEGACY_CLI), '--upgrade-to', str(SOURCE), '--target', str(self.root), '--dry-run'], code=4)

        # 3. Clear active run, validate legacy artifacts via --check
        (self.root / '.p2t2c/runs/CPK-active-run/marker').unlink()
        (self.root / '.p2t2c/runs/CPK-active-run').rmdir()
        self.cmd(['bash', str(LEGACY_CLI), '--check', '--target', str(self.root)], code=0)

        # 4. Dry-run -> Apply -> Rollback -> Re-apply docs-migrate via legacy-compat/
        dry_mig = self.cmd(['bash', str(LEGACY_CLI), '--migrate-docs', '--target', str(self.root),
                            '--dry-run', '--decision-map', 'decision-map.json', '--json'], code=0)
        self.assertEqual(json.loads(dry_mig.stdout)['status'], 'planned')
        self.assertTrue((self.root / 'docs/change_packs/CPK-900-legacy.md').is_file())

        applied_mig = self.cmd(['bash', str(LEGACY_CLI), '--migrate-docs', '--target', str(self.root),
                                '--apply', '--decision-map', 'decision-map.json', '--json'], code=0)
        report_rel = json.loads(applied_mig.stdout)['report']
        self.assertEqual((self.root / 'docs/reference/archive/change_packs/CPK-900-legacy.md').read_bytes(), before_cpk)
        self.assertEqual((self.root / 'docs/reference/archive/adr/ADR-900-legacy.md').read_bytes(), before_adr)
        self.assertIn('docs/sot/product/PRODUCT.md#DEC-900', (self.root / 'ACTIVE.md').read_text(encoding='utf-8'))

        # Rollback round-trip restores legacy bytes cleanly
        rolled = self.cmd(['bash', str(LEGACY_CLI), '--migrate-docs', '--target', str(self.root),
                           '--rollback', report_rel, '--json'], code=0)
        self.assertEqual(json.loads(rolled.stdout)['status'], 'rolled_back')
        self.assertEqual((self.root / 'docs/change_packs/CPK-900-legacy.md').read_bytes(), before_cpk)
        self.assertEqual((self.root / 'docs/adr/ADR-900-legacy.md').read_bytes(), before_adr)

        # Re-apply docs-migrate so project is cleanly ready for 0.20.0 upgrade
        self.cmd(['bash', str(LEGACY_CLI), '--migrate-docs', '--target', str(self.root),
                  '--apply', '--decision-map', 'decision-map.json', '--json'], code=0)

        # 5. Cleanly upgrade the migrated 0.14.1 project to 0.20.0!
        self.cmd(['bash', str(LEGACY_CLI), '--upgrade-to', str(SOURCE), '--target', str(self.root), '--dry-run'], code=0)
        self.cmd(['bash', str(LEGACY_CLI), '--upgrade-to', str(SOURCE), '--target', str(self.root), '--apply'], code=0)

        self.assertEqual((self.root / '.p2t2c/VERSION').read_text().strip(), '0.20.0')
        # Archived legacy originals remain byte-exact; retired managed files removed
        self.assertEqual((self.root / 'docs/reference/archive/change_packs/CPK-900-legacy.md').read_bytes(), before_cpk)
        self.assertEqual((self.root / 'docs/reference/archive/adr/ADR-900-legacy.md').read_bytes(), before_adr)
        self.assertFalse((self.root / '.p2t2c/defaults.yaml').exists())
        self.assertFalse((self.root / '.p2t2c/bin/p2t2c_evidence.pl').exists())
        self.assertFalse((self.root / '.p2t2c/prompts').exists())
        self.assertFalse((self.root / '.p2t2c/schemas').exists())
        # Core 0.20.0 check and CLI work cleanly on the upgraded project
        self.cmd(['bash', '.p2t2c/bin/check_p2t2c.sh'], code=0)
        created = self.cmd([str(self.root / '.p2t2c/bin/p2t2c'), 'create', '--id', 'SP-20261128-post-legacy', '--shape', 'compact', '--json'], code=0)
        self.assertEqual(json.loads(created.stdout)['state'], 'created')


if __name__ == '__main__':
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(LegacyCompatTests)
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    raise SystemExit(0 if result.wasSuccessful() else 1)
