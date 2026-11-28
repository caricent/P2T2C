#!/usr/bin/env bash
set -euo pipefail

if [[ $# -gt 0 ]]; then
  echo "ERROR: usage: check_release_parity.sh" >&2
  exit 2
fi

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
en="$repo_root/P2T2C_EN"
cn="$repo_root/P2T2C_CN"
errors=0

error() {
  echo "ERROR: $*" >&2
  errors=1
}

en_version="$(tr -d '[:space:]' < "$en/.p2t2c/VERSION")"
cn_version="$(tr -d '[:space:]' < "$cn/.p2t2c/VERSION")"
[[ "$en_version" == "$cn_version" ]] || error "release versions differ: EN=$en_version CN=$cn_version"
[[ "$en_version" == "0.20.0" ]] || error "expected release version 0.20.0, found $en_version"

changelog="$repo_root/CHANGELOG.md"
if [[ ! -f "$changelog" ]]; then
  error "missing root CHANGELOG.md"
elif ! grep -Eq "^## ${en_version}( |$)" "$changelog"; then
  error "CHANGELOG.md missing release heading for $en_version"
fi

managed_manifest=".p2t2c/managed-files.txt"
cmp -s "$en/$managed_manifest" "$cn/$managed_manifest" || error "managed-file inventories differ"

managed_paths() {
  awk '{ line=$0; gsub(/^[[:space:]]+|[[:space:]]+$/, "", line); if (line != "" && line !~ /^#/) print line }' "$1"
}

managed_files_equal() {
  cmp -s "$1" "$2"
}

while IFS= read -r rel; do
  [[ -f "$en/$rel" ]] || error "EN managed asset missing: $rel"
  [[ -f "$cn/$rel" ]] || error "CN managed asset missing: $rel"
  case "$rel" in
    .p2t2c/bin/*|.p2t2c/lib/*|.p2t2c/managed-files.txt|.p2t2c/managed-modes.txt|.p2t2c/VERSION)
      managed_files_equal "$en/$rel" "$cn/$rel" || error "language-neutral behavior differs: $rel"
      ;;
  esac
done < <(managed_paths "$en/$managed_manifest")

managed_count="$(managed_paths "$en/$managed_manifest" | wc -l | tr -d ' ')"
managed_unique_count="$(managed_paths "$en/$managed_manifest" | LC_ALL=C sort -u | wc -l | tr -d ' ')"
[[ "$managed_count" == "$managed_unique_count" ]] || error "managed-file inventory contains duplicate paths"
[[ "$managed_count" -ge 25 && "$managed_count" -le 30 ]] || error "managed-file count must be within 25..30 (got $managed_count)"

list_paths() {
  local root="$1"
  (
    cd "$root"
    find . -type f \
      ! -name '.DS_Store' \
      ! -path './.p2t2c/CHECKSUMS.sha256' \
      ! -path './.p2t2c/lock.sha256' \
      ! -path './.p2t2c/generated/*' \
      ! -path './.p2t2c/runs/*' \
      ! -path './.p2t2c/cache/*' \
      ! -path './.p2t2c/install/*' \
      ! -path './.p2t2c/upgrade/*' \
      ! -path './.p2t2c/docs-migrate/*' \
      ! -path './.p2t2c/documents/*' \
      ! -path './.p2t2c/prepared/*' \
      | LC_ALL=C sort
  )
}

path_diff="$(diff -u <(list_paths "$en") <(list_paths "$cn") || true)"
[[ -z "$path_diff" ]] || {
  echo "$path_diff" >&2
  error "managed release paths differ"
}

stable_manifest() {
  awk '
    /^language:/ { next }
    /^supported_languages:/ { skip_language=1; next }
    skip_language && /^  - / { skip_language=0; next }
    /^[[:space:]]+sha256:/ { next }
    /^[[:space:]]+topics:/ { next }
    /^[[:space:]]+aliases:/ { next }
    { print }
  ' "$1"
}

manifest_diff="$(diff -u <(stable_manifest "$en/docs/sot/manifest.yaml") <(stable_manifest "$cn/docs/sot/manifest.yaml") || true)"
[[ -z "$manifest_diff" ]] || {
  echo "$manifest_diff" >&2
  error "stable docs/sot manifest contract differs"
}

seed_manifest_diff="$(diff -u <(stable_manifest "$en/.p2t2c/templates/truth/manifest.example.yaml") <(stable_manifest "$cn/.p2t2c/templates/truth/manifest.example.yaml") || true)"
[[ -z "$seed_manifest_diff" ]] || {
  echo "$seed_manifest_diff" >&2
  error "stable manifest seed template contract differs"
}

rule_contract() {
  local root="$1"
  grep -hE '^## RULE-[A-Z0-9-]+' \
    "$root/docs/sot/governance/P2T2C_GOVERNANCE.md" \
    "$root/docs/sot/_history/governance/P2T2C_GOVERNANCE_HISTORY.md" \
    | grep -oE 'RULE-[A-Z0-9-]+' | LC_ALL=C sort
}

rule_diff="$(diff -u <(rule_contract "$en") <(rule_contract "$cn") || true)"
[[ -z "$rule_diff" ]] || {
  echo "$rule_diff" >&2
  error "stable governance Rule IDs differ"
}

decision_contract() {
  local root="$1"
  find "$root/docs/sot" -type f -name '*.md' ! -path '*/_history/*' ! -name '*_HISTORY.md' -exec grep -hE '^#{2,3} DEC-[A-Z0-9._-]+' {} + 2>/dev/null \
    | grep -oE 'DEC-[A-Z0-9._-]+' | LC_ALL=C sort || true
}

decision_diff="$(diff -u <(decision_contract "$en") <(decision_contract "$cn") || true)"
[[ -z "$decision_diff" ]] || {
  echo "$decision_diff" >&2
  error "stable current SOT Decision IDs differ"
}

frontmatter_contract() {
  local root="$1" file rel
  local -a roots=()
  local candidate
  for candidate in "$root/docs/proposals" "$root/docs/specs" "$root/.p2t2c/templates/core"; do
    [[ -d "$candidate" ]] && roots+=("$candidate")
  done
  [[ "${#roots[@]}" -gt 0 ]] || return 0
  while IFS= read -r file; do
    [[ "$(head -n 1 "$file" 2>/dev/null || true)" == "---" ]] || continue
    rel="${file#"$root/"}"
    printf '[%s]\n' "$rel"
    awk '
      NR == 1 && $0 == "---" { in_fm=1; next }
      in_fm && $0 == "---" { exit }
      in_fm && /^[A-Za-z0-9_]+:[[:space:]]*/ {
        key=$0; sub(/:.*/, "", key)
        if (key ~ /(_digest|_sha)$/) print key ": <opaque>"
        else print
      }
    ' "$file" | LC_ALL=C sort
  done < <(find "${roots[@]}" -type f -name '*.md' | LC_ALL=C sort)
}

frontmatter_diff="$(diff -u <(frontmatter_contract "$en") <(frontmatter_contract "$cn") || true)"
[[ -z "$frontmatter_diff" ]] || {
  echo "$frontmatter_diff" >&2
  error "stable artifact frontmatter keys or enum values differ"
}

stable_project_config() {
  awk '
    /^[[:space:]]*#/ { next }
    /^  (name|description|language):/ { next }
    { print }
  ' "$1"
}

project_config_diff="$(diff -u \
  <(stable_project_config "$en/.p2t2c/project_config.yaml") \
  <(stable_project_config "$cn/.p2t2c/project_config.yaml") || true)"
[[ -z "$project_config_diff" ]] || {
  echo "$project_config_diff" >&2
  error "release-root project configuration behavior differs"
}

project_overlay_diff="$(diff -u \
  <(stable_project_config "$en/.p2t2c/templates/project_config.example.yaml") \
  <(stable_project_config "$cn/.p2t2c/templates/project_config.example.yaml") || true)"
[[ -z "$project_overlay_diff" ]] || {
  echo "$project_overlay_diff" >&2
  error "new-install compact overlay behavior differs"
}

for root in "$en" "$cn"; do
  grep -q '^version: "0.20.0"$' "$root/.p2t2c/manifest.yaml" || error "$root manifest is not version 0.20.0"
  grep -q 'compact_status: "stable"' "$root/.p2t2c/manifest.yaml" || error "$root manifest does not mark compact_status stable"
  grep -q 'expand_status: "retired"' "$root/.p2t2c/manifest.yaml" || error "$root manifest does not mark expand_status retired"
  grep -q 'legacy_engine_location: "legacy-compat"' "$root/.p2t2c/manifest.yaml" || error "$root manifest does not point legacy engine to legacy-compat"
  grep -q 'sot_manifest_ownership: "project_owned_initialized_on_fresh_install_not_release_managed"' "$root/.p2t2c/manifest.yaml" || error "$root manifest does not declare project-owned SOT manifest"
  cmp -s "$root/docs/sot/manifest.yaml" "$root/.p2t2c/templates/truth/manifest.example.yaml" || error "$root docs/sot/manifest.yaml differs from manifest seed template"
  grep -q 'managed_files: ".p2t2c/managed-files.txt"' "$root/.p2t2c/manifest.yaml" || error "$root manifest does not declare managed-files.txt"
  grep -q 'managed_modes: ".p2t2c/managed-modes.txt"' "$root/.p2t2c/manifest.yaml" || error "$root manifest does not declare managed-modes.txt"
  grep -q 'new_work_profile: "p2t2c-core-v1"' "$root/.p2t2c/manifest.yaml" || error "$root manifest does not declare core-v1"
  grep -q 'core_actions: "explore,propose,apply,verify,archive"' "$root/.p2t2c/manifest.yaml" || error "$root manifest does not declare core actions"
  grep -q 'active_document_roots: "docs/proposals,docs/specs,docs/sot"' "$root/.p2t2c/manifest.yaml" || error "$root manifest does not declare active document roots"
  grep -q 'archive_runs_tests: false' "$root/.p2t2c/manifest.yaml" || error "$root manifest lets Archive run tests"
  grep -q 'verify_optional: true' "$root/.p2t2c/manifest.yaml" || error "$root manifest does not make Verify optional"
  grep -q 'release_smoke_suites: "contract,security,transaction,migration,locale,daily,all"' "$root/.p2t2c/manifest.yaml" || error "$root manifest does not declare split release smoke"
  grep -q 'source_checksums_required_before_apply: true' "$root/.p2t2c/manifest.yaml" || error "$root manifest does not require source checksum verification"
  grep -q 'profile: "p2t2c-core-v1"' "$root/.p2t2c/templates/project_config.example.yaml" || error "$root new-install config is not core-v1"
  grep -q 'profile: "p2t2c-core-v1"' "$root/.p2t2c/project_config.yaml" || error "$root release project config is not core-v1"
  if grep -qE '^(methodology|verification):' "$root/.p2t2c/templates/project_config.example.yaml"; then
    error "$root new-install config must not include legacy methodology or verification blocks"
  fi
  if grep -qE '^(methodology|verification):' "$root/.p2t2c/project_config.yaml"; then
    error "$root release project config must not include legacy methodology or verification blocks"
  fi
  [[ "$(wc -c < "$root/.p2t2c/templates/project_config.example.yaml" | tr -d ' ')" -lt 1024 ]] || error "$root project overlay is not compact"
  if managed_paths "$root/$managed_manifest" | grep -qx '.p2t2c/project_config.yaml'; then
    error "$root project-owned project_config.yaml must not be managed"
  fi
  if managed_paths "$root/$managed_manifest" | grep -qx 'docs/sot/manifest.yaml'; then
    error "$root project-owned docs/sot/manifest.yaml must not be managed"
  fi
  # Assert zero legacy 0.14.x files remain in main release roots
  for forbidden in \
    ".p2t2c/defaults.yaml" \
    ".p2t2c/bin/p2t2c_evidence.pl" \
    ".p2t2c/bin/p2t2c_context.pl" \
    ".p2t2c/bin/p2t2c_run.sh" \
    ".p2t2c/bin/p2t2c_close.pl" \
    ".p2t2c/bin/p2t2c_verify.pl" \
    ".p2t2c/bin/p2t2c_docs_migrate.pl" \
    ".p2t2c/lib/P2T2C/Checker.pm" \
    ".p2t2c/lib/P2T2C/DocsMigration.pm" \
    ".p2t2c/prompts" \
    ".p2t2c/schemas" \
    "docs/reference"
  do
    [[ ! -e "$root/$forbidden" ]] || error "$root must not ship retired legacy asset: $forbidden"
  done
  [[ -f "$root/.p2t2c/migrations/0.19.0-to-0.20.0.md" ]] || error "$root missing 0.19.0-to-0.20.0 migration"
  for core_skill in sot-authoring r2-decision spec-verify handoff; do
    [[ -f "$root/.p2t2c/skills/$core_skill/SKILL.md" ]] || error "$root missing core skill: $core_skill"
  done
  [[ -x "$root/.p2t2c/bin/p2t2c" ]] || error "$root unified CLI is missing or not executable"
  [[ -f "$root/.p2t2c/lib/P2T2C/Documents.pm" && -f "$root/.p2t2c/lib/P2T2C/SOT.pm" ]] || error "$root core libraries are missing"
  [[ -f "$root/docs/sot/_history/governance/P2T2C_GOVERNANCE_HISTORY.md" ]] || error "$root governance history is missing from docs/sot/_history/governance/"
  [[ ! -e "$root/docs/sot/governance/P2T2C_GOVERNANCE_HISTORY.md" ]] || error "$root legacy governance history path still exists"
  [[ -f "$root/docs/proposals/README.md" && -f "$root/docs/specs/README.md" ]] || error "$root core document roots are incomplete"
  default_mode="$(awk '$1 == "default" {print $2}' "$root/.p2t2c/managed-modes.txt")"
  while IFS= read -r rel; do
    expected_mode="$(awk -v path="$rel" -v fallback="$default_mode" '$1 ~ /^0[0-7][0-7][0-7]$/ && $2 == path {chosen=$1} END {if (length(chosen)>0) print chosen; else print fallback}' "$root/.p2t2c/managed-modes.txt")"
    actual_mode="$(perl -e '@s=stat($ARGV[0]); printf "%04o\n", $s[2]&07777' "$root/$rel")"
    [[ "$actual_mode" == "$expected_mode" ]] || error "$root managed mode differs: $rel expected=$expected_mode actual=$actual_mode"
  done < <(managed_paths "$root/$managed_manifest")
done

# Verify standalone legacy-compat archive and evals exist at repository root
[[ -f "$repo_root/legacy-compat/README.md" ]] || error "missing repository-level legacy-compat/README.md"
[[ -x "$repo_root/legacy-compat/bin/p2t2c_legacy_upgrade.sh" ]] || error "missing executable legacy-compat/bin/p2t2c_legacy_upgrade.sh"
[[ -f "$repo_root/legacy-compat/lib/P2T2C/DocsMigration.pm" && -f "$repo_root/legacy-compat/lib/P2T2C/Checker.pm" ]] || error "legacy-compat libraries are incomplete"
[[ -f "$repo_root/evals/cn/core-v2-scenarios.md" && -f "$repo_root/evals/en/core-v2-scenarios.md" ]] || error "repository-level evals/ are incomplete"

fixture="$repo_root/scripts/fixtures/p2t2c-0.14.1-release-roots.tar.gz"
fixture_expected="7c1491a3df3500c8a9cd31cd3f50257975654a40b86189bd50b9cfbee566e0f2"
if [[ ! -f "$fixture" ]] || [[ "$(shasum -a 256 "$fixture" | awk '{print $1}')" != "$fixture_expected" ]]; then
  error "0.14.1 release fixture missing or changed"
fi
fixture="$repo_root/scripts/fixtures/p2t2c-0.15.0-release-roots.tar.gz"
fixture_expected="258735e9f92a321e148a3a83af4503194f5709f815ecbb8c971572cac480e52f"
if [[ ! -f "$fixture" ]] || [[ "$(shasum -a 256 "$fixture" | awk '{print $1}')" != "$fixture_expected" ]]; then
  error "0.15.0 release fixture missing or changed"
fi
[[ -f "$repo_root/scripts/release_smoke_coverage.json" ]] || error "missing release smoke coverage manifest"

if [[ "$errors" -eq 0 ]]; then
  echo "P2T2C release parity checks passed (managed_files=$managed_count)."
else
  echo "P2T2C release parity checks failed."
fi
exit "$errors"
