#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
suite="all"
language="both"
coverage_only=0
keep_smoke="${KEEP_P2T2C_SMOKE:-0}"
jobs=2
changed_from="HEAD"
changed_from_set=0
changed_paths=()
coverage_manifest="$repo_root/scripts/release_smoke_coverage.json"
case_registry="$repo_root/scripts/release_smoke_registry.tsv"
daily_map="$repo_root/scripts/release_smoke_daily_map.tsv"
fixture_0141_archive="$repo_root/scripts/fixtures/p2t2c-0.14.1-release-roots.tar.gz"
fixture_0141_digest="7c1491a3df3500c8a9cd31cd3f50257975654a40b86189bd50b9cfbee566e0f2"
fixture_015_archive="$repo_root/scripts/fixtures/p2t2c-0.15.0-release-roots.tar.gz"
fixture_015_digest="258735e9f92a321e148a3a83af4503194f5709f815ecbb8c971572cac480e52f"

usage() {
  cat <<'EOF'
Usage: release_smoke_test.sh [OPTIONS]

Options:
  --suite contract|security|transaction|migration|locale|daily|all
  --language en|cn|both       Only for migration or locale (default: both)
  --jobs 1..8                 Maximum suite/language workers (default: 2)
  --changed-from GIT_REF      Base for daily selection (default: HEAD)
  --changed-path PATH         Explicit daily-selection path; repeatable
  --coverage-only             Validate the smoke coverage manifest and fixtures
  --keep                      Keep isolated work and logs even after success

Without options, this runs the complete `all` release proof. Language-neutral
behavior runs once after parity; locale and migration use isolated EN/CN workers.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --suite)
      [[ $# -ge 2 ]] || { echo "ERROR: --suite requires a value" >&2; exit 2; }
      suite="$2"
      shift 2
      ;;
    --language)
      [[ $# -ge 2 ]] || { echo "ERROR: --language requires a value" >&2; exit 2; }
      language="$2"
      shift 2
      ;;
    --jobs)
      [[ $# -ge 2 ]] || { echo "ERROR: --jobs requires a value" >&2; exit 2; }
      jobs="$2"
      shift 2
      ;;
    --changed-from)
      [[ $# -ge 2 ]] || { echo "ERROR: --changed-from requires a value" >&2; exit 2; }
      changed_from="$2"
      changed_from_set=1
      shift 2
      ;;
    --changed-path)
      [[ $# -ge 2 ]] || { echo "ERROR: --changed-path requires a value" >&2; exit 2; }
      changed_paths+=("$2")
      shift 2
      ;;
    --coverage-only)
      coverage_only=1
      shift
      ;;
    --keep)
      keep_smoke=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

case "$suite" in contract|security|transaction|migration|locale|daily|all) ;; *) echo "ERROR: unknown suite: $suite" >&2; exit 2 ;; esac
case "$language" in en|cn|both) ;; *) echo "ERROR: unknown language: $language" >&2; exit 2 ;; esac
[[ "$jobs" =~ ^[1-8]$ ]] || { echo "ERROR: --jobs must be an integer from 1 to 8" >&2; exit 2; }
if [[ "$language" != "both" && "$suite" != "migration" && "$suite" != "locale" ]]; then
  echo "ERROR: --language is only valid with migration or locale" >&2
  exit 2
fi
if [[ "$suite" != "daily" && ( "$changed_from_set" -eq 1 || "${#changed_paths[@]}" -gt 0 ) ]]; then
  echo "ERROR: --changed-from/--changed-path require --suite daily" >&2
  exit 2
fi

tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/p2t2c-release-smoke.XXXXXX")"
negative_log="$tmp_root/expected-failure.log"

cleanup() {
  local status=$?
  if [[ "$keep_smoke" != "1" && "$status" -eq 0 ]]; then
    rm -rf "$tmp_root"
  else
    echo "Smoke work and logs: $tmp_root" >&2
  fi
}
trap cleanup EXIT

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

safe_tail() {
  local path="$1"
  [[ -f "$path" && ! -L "$path" ]] || { echo "[safe_tail unavailable: $path]"; return 0; }
  perl -e '
    use strict; use warnings; my $path=shift;
    open my $fh,"<:raw",$path or die "cannot read log\n"; local $/; my $raw=<$fh>//""; close $fh;
    $raw=~s/\e\][^\a]*(?:\a|\e\\)//g;
    $raw=~s/\e\[[0-?]*[ -\/]*[@-~]//g;
    $raw=~s/\r\n?/\n/g;
    $raw=~s/[^\x09\x0a\x20-\x7e]/?/g;
    my @lines=split /\n/,$raw,-1; pop @lines if @lines&&$lines[-1] eq "";
    @lines=@lines[-80..-1] if @lines>80;
    my $out=join("\n",@lines); $out.="\n" if length($out);
    $out=substr($out,length($out)-16384) if length($out)>16384;
    $out=~s/\A[^\n]*\n// if length($out)==16384&&$out=~/\n/;
    print $out;
  ' "$path"
}

sha256_file() {
  shasum -a 256 "$1" | awk '{print $1}'
}

permission_mode() {
  perl -e '@s=stat($ARGV[0]); @s or die "cannot stat $ARGV[0]: $!\n"; printf "%04o\n", $s[2] & 07777' "$1"
}

managed_paths() {
  awk '{ line=$0; gsub(/^[[:space:]]+|[[:space:]]+$/, "", line); if (line != "" && line !~ /^#/) print line }' "$1"
}

validate_registry_dispatcher_file() {
  local script_path="$1"
  perl -0777 -e '
    use strict; use warnings; my $path=shift;
    open my $fh,"<:raw",$path or exit 2; local $/; my $raw=<$fh>//""; close $fh;
    my ($body)=$raw=~/^run_registered_cases\(\) \{\r?\n(.*?)^\}\r?$/ms;
    exit 3 if !defined $body;
    my $handler_calls=()=$body=~/^[ \t]*"\$handler"[ \t]*$/mg;
    my $observed_records=()=$body=~/^[ \t]*printf[ \t]+\x27%s\\n\x27[ \t]+"\$id"[ \t]+>>[ \t]+"\$observed"[ \t]*$/mg;
    exit(($handler_calls==1&&$observed_records==1)?0:1);
  ' "$script_path"
}

refresh_source_metadata() {
  local root="$1" rel
  local checksum_tmp="$root/.p2t2c/CHECKSUMS.sha256.tmp"
  local lock_tmp="$root/.p2t2c/lock.sha256.tmp"
  : > "$checksum_tmp"
  chmod 0644 "$checksum_tmp"
  while IFS= read -r rel; do
    [[ "$rel" == ".p2t2c/CHECKSUMS.sha256" ]] || (cd "$root" && shasum -a 256 "$rel") >> "$checksum_tmp"
  done < <(managed_paths "$root/.p2t2c/managed-files.txt")
  chmod 0644 "$checksum_tmp"
  mv "$checksum_tmp" "$root/.p2t2c/CHECKSUMS.sha256"
  : > "$lock_tmp"
  chmod 0644 "$lock_tmp"
  while IFS= read -r rel; do
    (cd "$root" && shasum -a 256 "$rel") >> "$lock_tmp"
  done < <(managed_paths "$root/.p2t2c/managed-files.txt")
  chmod 0644 "$lock_tmp"
  mv "$lock_tmp" "$root/.p2t2c/lock.sha256"
}

check_refresh_source_metadata_umask_contract() {
  local fixture="$tmp_root/metadata-umask-selftest"
  local checksum_paths="$tmp_root/metadata-umask.checksum-paths"
  local checksum_expected="$tmp_root/metadata-umask.checksum-expected"
  local lock_paths="$tmp_root/metadata-umask.lock-paths"
  local lock_expected="$tmp_root/metadata-umask.lock-expected"
  mkdir -p "$fixture/.p2t2c"
  printf 'metadata fixture\n' > "$fixture/asset.txt"
  printf '%s\n' \
    '.p2t2c/CHECKSUMS.sha256' \
    '.p2t2c/managed-files.txt' \
    '.p2t2c/managed-modes.txt' \
    'asset.txt' > "$fixture/.p2t2c/managed-files.txt"
  printf '%s\n' '# Deterministic fixture mode policy.' 'default 0644' > "$fixture/.p2t2c/managed-modes.txt"
  : > "$fixture/.p2t2c/CHECKSUMS.sha256"

  (umask 077; refresh_source_metadata "$fixture")

  [[ "$(permission_mode "$fixture/.p2t2c/CHECKSUMS.sha256")" == "0644" ]] \
    || fail "refresh_source_metadata made CHECKSUMS mode depend on umask"
  [[ "$(permission_mode "$fixture/.p2t2c/lock.sha256")" == "0644" ]] \
    || fail "refresh_source_metadata made lock mode depend on umask"
  (cd "$fixture" && shasum -a 256 -c .p2t2c/CHECKSUMS.sha256 >/dev/null) \
    || fail "refresh_source_metadata produced invalid checksums under umask 077"
  (cd "$fixture" && shasum -a 256 -c .p2t2c/lock.sha256 >/dev/null) \
    || fail "refresh_source_metadata produced an invalid lock under umask 077"

  awk '{print $2}' "$fixture/.p2t2c/CHECKSUMS.sha256" > "$checksum_paths"
  managed_paths "$fixture/.p2t2c/managed-files.txt" | awk '$0 != ".p2t2c/CHECKSUMS.sha256"' > "$checksum_expected"
  diff -u "$checksum_expected" "$checksum_paths" || fail "refresh_source_metadata checksum inventory is incomplete"
  awk '{print $2}' "$fixture/.p2t2c/lock.sha256" > "$lock_paths"
  managed_paths "$fixture/.p2t2c/managed-files.txt" > "$lock_expected"
  diff -u "$lock_expected" "$lock_paths" || fail "refresh_source_metadata lock inventory is incomplete"
}

managed_state_digest() {
  local root="$1" rel
  {
    while IFS= read -r rel; do
      [[ -f "$root/$rel" ]] && printf '%s  %s  %s\n' "$(sha256_file "$root/$rel")" "$(permission_mode "$root/$rel")" "$rel"
    done < <(managed_paths "$root/.p2t2c/managed-files.txt")
    [[ -f "$root/.p2t2c/lock.sha256" ]] && printf '%s  %s  %s\n' "$(sha256_file "$root/.p2t2c/lock.sha256")" "$(permission_mode "$root/.p2t2c/lock.sha256")" ".p2t2c/lock.sha256"
    [[ -f "$root/.p2t2c/project_config.yaml" ]] && printf '%s  %s  %s\n' "$(sha256_file "$root/.p2t2c/project_config.yaml")" "$(permission_mode "$root/.p2t2c/project_config.yaml")" ".p2t2c/project_config.yaml"
  } | shasum -a 256 | awk '{print $1}'
}

target_inventory() {
  local root="$1"
  (cd "$root" && perl -Mstrict -Mwarnings -MFile::Find -MDigest::SHA=sha256_hex -MFcntl=:mode -e '
    my @rows;
    File::Find::find({no_chdir=>1,wanted=>sub {
      my $path=$File::Find::name; $path=~s{^\./}{}; return if $path eq ".";
      if ($path=~m{^\.p2t2c/(?:install|upgrade)(?:/|$)}) {$File::Find::prune=1 if -d $File::Find::name; return}
      my @st=lstat($File::Find::name); die "cannot lstat $path\n" if !@st;
      my $mode=sprintf("%04o",$st[2]&07777);
      if (S_ISDIR($st[2])) {push @rows,"D\t$mode\t$path"; return}
      if (S_ISREG($st[2])) {open my $fh,"<:raw",$File::Find::name or die "cannot read $path\n";local$/;my$raw=<$fh>//"";close$fh;push @rows,"F\t$mode\t".sha256_hex($raw)."\t$path";return}
      if (S_ISLNK($st[2])) {my$link=readlink($File::Find::name);push @rows,"L\t$mode\t".sha256_hex($link//"")."\t$path";return}
      push @rows,"O\t$mode\t$path";
    }},".");
    my $has_non_transaction_state=grep {/\t\.p2t2c\//} @rows;
    @rows=grep {$_!~/^D\t[0-7]{4}\t\.p2t2c$/} @rows if !$has_non_transaction_state;
    print join("\n",sort @rows),"\n";
  ')
}

assert_target_inventory_equal() {
  local before="$1" after="$2" label="$3"
  diff -u "$before" "$after" || fail "$label leaked target paths, bytes, or modes outside transaction reports"
}

validate_daily_map() {
  local pattern suites row_count=0 last_pattern="" suite_name seen_patterns=$'\n'
  local -a mapped=()
  while IFS=$'\t' read -r pattern suites; do
    [[ -z "$pattern" || "${pattern:0:1}" == "#" ]] && continue
    [[ -n "$suites" && "$suites" != *$'\t'* ]] || fail "invalid daily selector row"
    [[ "$seen_patterns" != *$'\n'"$pattern"$'\n'* ]] || fail "duplicate daily selector pattern: $pattern"
    seen_patterns+="$pattern"$'\n'; row_count=$((row_count+1)); last_pattern="$pattern"
    IFS=',' read -r -a mapped <<< "$suites"
    for suite_name in "${mapped[@]}"; do
      case "$suite_name" in contract|security|transaction|migration|locale) ;; *) fail "invalid daily selector suite: $suite_name" ;; esac
    done
  done < "$daily_map"
  [[ "$row_count" -gt 0 && "$last_pattern" == "*" ]] || fail "daily selector requires a final catch-all"
}

select_daily_suites_for_paths() {
  local path pattern suites suite_name matched
  local -a mapped=()
  local want_contract=0 want_security=0 want_transaction=0 want_migration=0 want_locale=0
  for path in "$@"; do
    [[ -n "$path" && "$path" != /* && "$path" != ../* && "$path" != */../* && "$path" != *$'\n'* ]] || fail "unsafe changed path: $path"
    matched=0
    while IFS=$'\t' read -r pattern suites; do
      [[ -z "$pattern" || "${pattern:0:1}" == "#" ]] && continue
      if [[ "$path" == $pattern ]]; then
        IFS=',' read -r -a mapped <<< "$suites"
        for suite_name in "${mapped[@]}"; do
          case "$suite_name" in
            contract) want_contract=1 ;; security) want_security=1 ;; transaction) want_transaction=1 ;;
            migration) want_migration=1 ;; locale) want_locale=1 ;;
          esac
        done
        matched=1; break
      fi
    done < "$daily_map"
    [[ "$matched" -eq 1 ]] || fail "changed path did not match daily selector: $path"
  done
  [[ "$want_contract" -eq 1 ]] && echo contract
  [[ "$want_security" -eq 1 ]] && echo security
  [[ "$want_transaction" -eq 1 ]] && echo transaction
  [[ "$want_migration" -eq 1 ]] && echo migration
  [[ "$want_locale" -eq 1 ]] && echo locale
}

collect_daily_paths() {
  local path
  if [[ "${#changed_paths[@]}" -gt 0 ]]; then return 0; fi
  git -C "$repo_root" rev-parse --verify "$changed_from^{commit}" >/dev/null 2>&1 || fail "invalid --changed-from ref: $changed_from"
  while IFS= read -r -d '' path; do changed_paths+=("$path"); done < <(git -C "$repo_root" diff --name-only -z "$changed_from" --)
  while IFS= read -r -d '' path; do changed_paths+=("$path"); done < <(git -C "$repo_root" ls-files --others --exclude-standard -z)
}

check_smoke_coverage() {
  local manifest_tmp="$tmp_root/coverage.manifest" registry_tmp="$tmp_root/coverage.registry"
  local id registered_suite scope handler mutated_dispatcher tail_input="$tmp_root/safe-tail.input" tail_output="$tmp_root/safe-tail.output"
  local inventory_fixture index
  [[ -f "$coverage_manifest" && -f "$case_registry" && -f "$daily_map" ]] || fail "missing smoke coverage, registry, or daily mapping"
  perl -MJSON::PP -0777 -e '
    my $p=shift; open my $fh,"<",$p or die "$p: $!\n"; my $d=decode_json(<$fh>);
    die "coverage schema_version must be 1\n" unless $d->{schema_version} == 1;
    my %suite=map { $_=>1 } qw(contract security transaction migration locale);
    my (%seen,%seen_suite);
    for my $c (@{$d->{cases}||[]}) {
      die "invalid coverage case\n" unless ref($c) eq "HASH" && $c->{id} && $suite{$c->{suite}||""};
      die "duplicate coverage case $c->{id}\n" if $seen{$c->{id}}++;
      die "invalid language_scope for $c->{id}\n" unless ($c->{language_scope}||"") =~ /^(?:repo_once|neutral_once|bilingual_parallel)$/;
      $seen_suite{$c->{suite}}=1; print join("\t",$c->{id},$c->{suite},$c->{language_scope}),"\n";
    }
    for my $s (keys %suite) { die "empty coverage suite $s\n" unless $seen_suite{$s}; }
  ' "$coverage_manifest" | LC_ALL=C sort > "$manifest_tmp"
  awk -F '\t' '
    BEGIN {ok=1}
    /^[[:space:]]*#/ || NF==0 {next}
    NF!=4 {print "invalid registry row: " $0 > "/dev/stderr"; ok=0; next}
    $1 !~ /^[a-z0-9][a-z0-9._-]+$/ {ok=0}
    $2 !~ /^(contract|security|transaction|migration|locale)$/ {ok=0}
    $3 !~ /^(repo_once|neutral_once|bilingual_parallel)$/ {ok=0}
    seen[$1]++ {print "duplicate registry case: " $1 > "/dev/stderr"; ok=0}
    {print $1 "\t" $2 "\t" $3}
    END {exit !ok}
  ' "$case_registry" | LC_ALL=C sort > "$registry_tmp" || fail "invalid smoke case registry"
  diff -u "$registry_tmp" "$manifest_tmp" || fail "smoke manifest differs from the executable registry"
  while IFS=$'\t' read -r id registered_suite scope handler; do
    [[ -z "$id" || "${id:0:1}" == "#" ]] && continue
    declare -F "$handler" >/dev/null || fail "registered smoke handler does not exist: $id -> $handler"
  done < "$case_registry"
  declare -F run_registered_cases >/dev/null || fail "registry dispatcher is missing"
  validate_registry_dispatcher_file "$repo_root/scripts/release_smoke_test.sh" \
    || fail "run_registered_cases body must invoke one registered handler and record one completed call"
  mutated_dispatcher="$tmp_root/release_smoke_without_handler.sh"
  perl -ne 'next if /^[ \t]*"\$handler"[ \t]*$/; print' "$repo_root/scripts/release_smoke_test.sh" > "$mutated_dispatcher"
  if validate_registry_dispatcher_file "$mutated_dispatcher"; then
    fail "dispatcher mutation deleting the real handler invocation was accepted"
  fi

  : > "$tail_input"
  for index in $(seq 1 100); do printf '\033[31mline-%03d\033[0m control=\001 %0200d\n' "$index" 0 >> "$tail_input"; done
  safe_tail "$tail_input" > "$tail_output"
  [[ "$(wc -l < "$tail_output" | tr -d ' ')" -le 80 ]] || fail "safe_tail exceeded 80 lines"
  [[ "$(wc -c < "$tail_output" | tr -d ' ')" -le 16384 ]] || fail "safe_tail exceeded 16 KiB"
  perl -0777 -e 'local$/;$_=<>;exit 1 if /\e|[^\x09\x0a\x20-\x7e]/' "$tail_output" || fail "safe_tail retained ANSI or control bytes"

  inventory_fixture="$tmp_root/inventory-selftest"; mkdir -p "$inventory_fixture/.p2t2c"
  printf 'mode-and-byte-sentinel\n' > "$inventory_fixture/.p2t2c/sentinel"
  chmod 0644 "$inventory_fixture/.p2t2c/sentinel"
  target_inventory "$inventory_fixture" > "$tmp_root/inventory.before"
  chmod 0600 "$inventory_fixture/.p2t2c/sentinel"
  target_inventory "$inventory_fixture" > "$tmp_root/inventory.after-mode"
  cmp -s "$tmp_root/inventory.before" "$tmp_root/inventory.after-mode" && fail "target inventory missed mode drift"
  chmod 0644 "$inventory_fixture/.p2t2c/sentinel"
  printf 'leaked file\n' > "$inventory_fixture/.p2t2c/leaked-file.txt"
  target_inventory "$inventory_fixture" > "$tmp_root/inventory.after-path"
  cmp -s "$tmp_root/inventory.before" "$tmp_root/inventory.after-path" && fail "target inventory missed path/byte leakage"

  check_refresh_source_metadata_umask_contract

  validate_daily_map
  [[ "$(select_daily_suites_for_paths 'P2T2C_EN/.p2t2c/bin/check_p2t2c.sh')" == $'contract\nsecurity\ntransaction' ]] || fail "daily selector engine mapping mismatch"
  [[ "$(select_daily_suites_for_paths 'scripts/fixtures/p2t2c-0.14.1-release-roots.tar.gz')" == "migration" ]] || fail "daily selector migration mapping mismatch"
  [[ "$(select_daily_suites_for_paths 'docs/unrelated.md')" == "contract" ]] || fail "daily selector catch-all mismatch"

  [[ -f "$fixture_0141_archive" && "$(sha256_file "$fixture_0141_archive")" == "$fixture_0141_digest" ]] || fail "0.14.1 release fixture missing or changed"
  if tar -tzf "$fixture_0141_archive" | grep -Eq '(^/|(^|/)\.\.(/|$))'; then fail "unsafe 0.14.1 archive path"; fi
  [[ "$(tar -xOzf "$fixture_0141_archive" P2T2C_EN/.p2t2c/VERSION | tr -d '[:space:]')" == "0.14.1" ]] || fail "frozen EN fixture is not 0.14.1"
  [[ "$(tar -xOzf "$fixture_0141_archive" P2T2C_CN/.p2t2c/VERSION | tr -d '[:space:]')" == "0.14.1" ]] || fail "frozen CN fixture is not 0.14.1"

  [[ -f "$fixture_015_archive" && "$(sha256_file "$fixture_015_archive")" == "$fixture_015_digest" ]] || fail "0.15.0 release fixture missing or changed"
  if tar -tzf "$fixture_015_archive" | grep -Eq '(^/|(^|/)\.\.(/|$))'; then fail "unsafe 0.15.0 archive path"; fi
  [[ "$(tar -xOzf "$fixture_015_archive" P2T2C_EN/.p2t2c/VERSION | tr -d '[:space:]')" == "0.15.0" ]] || fail "frozen EN fixture is not 0.15.0"
  [[ "$(tar -xOzf "$fixture_015_archive" P2T2C_CN/.p2t2c/VERSION | tr -d '[:space:]')" == "0.15.0" ]] || fail "frozen CN fixture is not 0.15.0"
}

run_transaction_safety_contracts() {
  local rel="$1" release_root="$2"
  local contract_scope="${3:-all}"
  local fixture_root="$tmp_root/$rel-transaction"
  local valid_source="$fixture_root/valid-source"
  local corrupt_source="$fixture_root/corrupt-source"
  local failing_source="$fixture_root/failing-source"
  local owned_source="$fixture_root/project-owned-source"
  local evidence_source="$fixture_root/evidence-owned-source"
  local runtime_source="$fixture_root/runtime-owned-source"
  local bad_mode_source="$fixture_root/bad-mode-source"
  local bad_policy_source="$fixture_root/bad-policy-source"
  local hardlink_source="$fixture_root/hardlink-source"
  local hardlink_upgrade_source="$fixture_root/hardlink-upgrade-source"
  local swap_source="$fixture_root/swap-source"
  local dest_swap_source="$fixture_root/dest-swap-source"
  local dest_swap_upgrade_source="$fixture_root/dest-swap-upgrade-source"
  local ancestor_swap_source="$fixture_root/ancestor-swap-source"
  local corrupt_target="$fixture_root/corrupt-target"
  local failed_install_target="$fixture_root/failed-install-target"
  local failed_upgrade_target="$fixture_root/failed-upgrade-target"
  local symlink_install_target="$fixture_root/symlink-install-target"
  local symlink_upgrade_target="$fixture_root/symlink-upgrade-target"
  local owned_install_target="$fixture_root/project-owned-install-target"
  local owned_upgrade_target="$fixture_root/project-owned-upgrade-target"
  local evidence_install_target="$fixture_root/evidence-owned-install-target"
  local mode_install_target="$fixture_root/mode-install-target"
  local mode_upgrade_target="$fixture_root/mode-upgrade-target"
  local hardlink_target="$fixture_root/hardlink-target"
  local source_hardlink_victim="$fixture_root/source-hardlink-victim"
  local target_hardlink_victim="$fixture_root/target-hardlink-victim"
  local upgrade_source_hardlink_victim="$fixture_root/upgrade-source-hardlink-victim"
  local upgrade_target_hardlink_victim="$fixture_root/upgrade-target-hardlink-victim"
  local hardlink_upgrade_target="$fixture_root/hardlink-upgrade-target"
  local swap_target="$fixture_root/source-swap-target"
  local dest_swap_target="$fixture_root/dest-swap-target"
  local dest_swap_victim="$fixture_root/dest-swap-victim"
  local dest_swap_parked="$fixture_root/dest-swap-parked"
  local dest_swap_upgrade_target="$fixture_root/dest-swap-upgrade-target"
  local dest_swap_upgrade_victim="$fixture_root/dest-swap-upgrade-victim"
  local dest_swap_upgrade_parked="$fixture_root/dest-swap-upgrade-parked"
  local ancestor_swap_target="$fixture_root/ancestor-swap-target"
  local ancestor_swap_victim="$fixture_root/ancestor-swap-victim"
  local ancestor_swap_parked="$fixture_root/ancestor-swap-parked"
  local after_rename_fail_target="$fixture_root/after-rename-fail-target"
  local after_rename_replace_target="$fixture_root/after-rename-replace-target"
  local install_victim="$fixture_root/install-broken-victim"
  local upgrade_sentinel="$fixture_root/upgrade-live-sentinel"
  local before_state after_state report sentinel_hash checker_mode_before mode_upgrade_dir victim_hash victim_mode runner_pid runner_status marker attempt
  local install_inventory_before="$fixture_root/failed-install.before" install_inventory_after="$fixture_root/failed-install.after"
  local upgrade_inventory_before="$fixture_root/failed-upgrade.before" upgrade_inventory_after="$fixture_root/failed-upgrade.after"
  local swap_inventory_before="$fixture_root/source-swap.before" swap_inventory_after="$fixture_root/source-swap.after"
  local victim_inventory_before="$fixture_root/dest-victim.before" victim_inventory_after="$fixture_root/dest-victim.after"
  local after_rename_inventory_before="$fixture_root/after-rename.before" after_rename_inventory_after="$fixture_root/after-rename.after"

  mkdir -p "$valid_source" "$corrupt_source" "$failing_source" "$owned_source" "$evidence_source" "$runtime_source" "$bad_mode_source" "$bad_policy_source" "$hardlink_source" "$hardlink_upgrade_source" "$swap_source" "$dest_swap_source" "$dest_swap_upgrade_source" "$ancestor_swap_source" \
    "$corrupt_target" "$failed_install_target" "$failed_upgrade_target" \
    "$symlink_install_target" "$symlink_upgrade_target" "$owned_install_target" "$owned_upgrade_target" "$evidence_install_target" \
    "$mode_install_target" "$mode_upgrade_target" "$hardlink_target" "$hardlink_upgrade_target" "$swap_target" "$dest_swap_target" "$dest_swap_victim" \
    "$dest_swap_upgrade_target" "$dest_swap_upgrade_victim" "$ancestor_swap_target" "$ancestor_swap_victim" \
    "$after_rename_fail_target" "$after_rename_replace_target"
  cp -pR "$release_root/." "$valid_source/"
  refresh_source_metadata "$valid_source"

  if [[ "$contract_scope" != "security" ]]; then
    cp -pR "$valid_source/." "$hardlink_source/"
    cp "$hardlink_source/P2T2C_README.md" "$source_hardlink_victim"
    rm -f "$hardlink_source/P2T2C_README.md"
    ln "$source_hardlink_victim" "$hardlink_source/P2T2C_README.md"
    refresh_source_metadata "$hardlink_source"
    victim_hash="$(sha256_file "$source_hardlink_victim")"; victim_mode="$(permission_mode "$source_hardlink_victim")"
    if bash "$hardlink_source/.p2t2c/bin/p2t2c_install.sh" --dry-run --target "$fixture_root/source-hardlink-target" >"$negative_log" 2>&1; then
      fail "$rel checksum-valid hardlinked source leaf was accepted"
    fi
    [[ "$(sha256_file "$source_hardlink_victim")" == "$victim_hash" && "$(permission_mode "$source_hardlink_victim")" == "$victim_mode" ]] \
      || fail "$rel rejected source hardlink changed its victim"

    mkdir -p "$hardlink_target/.p2t2c/bin"
    cp "$valid_source/.p2t2c/bin/check_p2t2c.sh" "$target_hardlink_victim"
    ln "$target_hardlink_victim" "$hardlink_target/.p2t2c/bin/check_p2t2c.sh"
    victim_hash="$(sha256_file "$target_hardlink_victim")"; victim_mode="$(permission_mode "$target_hardlink_victim")"
    if bash "$valid_source/.p2t2c/bin/p2t2c_install.sh" --dry-run --target "$hardlink_target" >"$negative_log" 2>&1; then
      fail "$rel hardlinked existing target leaf was accepted"
    fi
    [[ "$(sha256_file "$target_hardlink_victim")" == "$victim_hash" && "$(permission_mode "$target_hardlink_victim")" == "$victim_mode" ]] \
      || fail "$rel rejected target hardlink changed its victim"

    bash "$valid_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$hardlink_upgrade_target" >/dev/null
    cp -pR "$valid_source/." "$hardlink_upgrade_source/"
    cp "$hardlink_upgrade_source/P2T2C_README.md" "$upgrade_source_hardlink_victim"
    rm -f "$hardlink_upgrade_source/P2T2C_README.md"
    ln "$upgrade_source_hardlink_victim" "$hardlink_upgrade_source/P2T2C_README.md"
    refresh_source_metadata "$hardlink_upgrade_source"
    victim_hash="$(sha256_file "$upgrade_source_hardlink_victim")"; victim_mode="$(permission_mode "$upgrade_source_hardlink_victim")"
    if (cd "$hardlink_upgrade_target" && bash .p2t2c/bin/p2t2c_upgrade.sh --dry-run --source "$hardlink_upgrade_source") >"$negative_log" 2>&1; then
      fail "$rel upgrade accepted a checksum-valid hardlinked source leaf"
    fi
    [[ "$(sha256_file "$upgrade_source_hardlink_victim")" == "$victim_hash" && "$(permission_mode "$upgrade_source_hardlink_victim")" == "$victim_mode" ]] \
      || fail "$rel rejected upgrade source hardlink changed its victim"

    cp "$hardlink_upgrade_target/.p2t2c/bin/p2t2c" "$upgrade_target_hardlink_victim"
    rm -f "$hardlink_upgrade_target/.p2t2c/bin/p2t2c"
    ln "$upgrade_target_hardlink_victim" "$hardlink_upgrade_target/.p2t2c/bin/p2t2c"
    victim_hash="$(sha256_file "$upgrade_target_hardlink_victim")"; victim_mode="$(permission_mode "$upgrade_target_hardlink_victim")"
    if (cd "$hardlink_upgrade_target" && bash .p2t2c/bin/p2t2c_upgrade.sh --dry-run --source "$valid_source") >"$negative_log" 2>&1; then
      fail "$rel upgrade accepted a hardlinked existing target leaf"
    fi
    [[ "$(sha256_file "$upgrade_target_hardlink_victim")" == "$victim_hash" && "$(permission_mode "$upgrade_target_hardlink_victim")" == "$victim_mode" ]] \
      || fail "$rel rejected upgrade target hardlink changed its victim"

    cp -pR "$valid_source/." "$swap_source/"
    refresh_source_metadata "$swap_source"
    printf 'source-swap-target-sentinel\n' > "$swap_target/sentinel.txt"
    target_inventory "$swap_target" > "$swap_inventory_before"
    set +e
    P2T2C_TEST_PAUSE_AFTER_SOURCE_SNAPSHOT_REL="docs/specs/README.md" P2T2C_TEST_PAUSE_MS=1000 \
      bash "$swap_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$swap_target" >"$fixture_root/source-swap.log" 2>&1 &
    runner_pid=$!
    set -e
    marker=""
    for attempt in $(seq 1 5000); do
      if grep -q 'P2T2C_TEST_MARKER:after_source_snapshot' "$fixture_root/source-swap.log" 2>/dev/null; then marker=paused; break; fi
      sleep 0.01
    done
    [[ -n "$marker" ]] || { wait "$runner_pid" 2>/dev/null || true; fail "$rel source-swap fixture did not observe the transaction marker"; }
    mv "$swap_source/docs/specs/README.md" "$swap_source/docs/specs/README.before-swap.md"
    printf '# swapped after checksum freeze\n' > "$swap_source/docs/specs/README.md"
    chmod 0644 "$swap_source/docs/specs/README.md"
    set +e; wait "$runner_pid"; runner_status=$?; set -e
    [[ "$runner_status" -ne 0 ]] || fail "$rel checksum-frozen source swap unexpectedly installed"
    grep -Eqi 'frozen source|source.*changed|identity|snapshot' "$fixture_root/source-swap.log" \
      || fail "$rel source swap failed for an unrelated reason"
    target_inventory "$swap_target" > "$swap_inventory_after"
    assert_target_inventory_equal "$swap_inventory_before" "$swap_inventory_after" "$rel checksum-frozen source swap"

    printf 'after-rename-failure-sentinel\n' > "$after_rename_fail_target/sentinel.txt"
    target_inventory "$after_rename_fail_target" > "$after_rename_inventory_before"
    if P2T2C_TEST_FAIL_AFTER_RENAME_REL=".p2t2c/CHECKSUMS.sha256" \
      bash "$valid_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$after_rename_fail_target" >"$fixture_root/after-rename-fail.log" 2>&1; then
      fail "$rel controlled after-rename failure unexpectedly installed"
    fi
    target_inventory "$after_rename_fail_target" > "$after_rename_inventory_after"
    assert_target_inventory_equal "$after_rename_inventory_before" "$after_rename_inventory_after" "$rel controlled after-rename failure"

    printf 'after-rename-replacement-sentinel\n' > "$after_rename_replace_target/sentinel.txt"
    target_inventory "$after_rename_replace_target" > "$after_rename_inventory_before"
    set +e
    P2T2C_TEST_PAUSE_AFTER_RENAME_REL=".p2t2c/CHECKSUMS.sha256" P2T2C_TEST_PAUSE_MS=1000 \
      bash "$valid_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$after_rename_replace_target" >"$fixture_root/after-rename-replace.log" 2>&1 &
    runner_pid=$!
    set -e
    marker=""
    for attempt in $(seq 1 5000); do
      if grep -q 'P2T2C_TEST_MARKER:after_rename' "$fixture_root/after-rename-replace.log" 2>/dev/null; then marker=paused; break; fi
      sleep 0.01
    done
    [[ -n "$marker" ]] || { wait "$runner_pid" 2>/dev/null || true; fail "$rel after-rename replacement fixture missed marker"; }
    rm -f "$after_rename_replace_target/.p2t2c/CHECKSUMS.sha256"
    printf 'replacement after atomic rename\n' > "$after_rename_replace_target/.p2t2c/CHECKSUMS.sha256"
    chmod 0644 "$after_rename_replace_target/.p2t2c/CHECKSUMS.sha256"
    set +e; wait "$runner_pid"; runner_status=$?; set -e
    [[ "$runner_status" -ne 0 ]] || fail "$rel after-rename replacement unexpectedly installed"
    target_inventory "$after_rename_replace_target" > "$after_rename_inventory_after"
    assert_target_inventory_equal "$after_rename_inventory_before" "$after_rename_inventory_after" "$rel after-rename replacement"

    cp -pR "$valid_source/." "$dest_swap_source/"
    refresh_source_metadata "$dest_swap_source"
    printf 'destination-victim-sentinel\n' > "$dest_swap_victim/sentinel.txt"
    target_inventory "$dest_swap_victim" > "$victim_inventory_before"
    set +e
    P2T2C_TEST_PAUSE_BEFORE_DEST_IDENTITY_REL="docs/specs/README.md" P2T2C_TEST_PAUSE_MS=1000 \
      bash "$dest_swap_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$dest_swap_target" >"$fixture_root/dest-swap.log" 2>&1 &
    runner_pid=$!
    set -e
    marker=""
    for attempt in $(seq 1 5000); do
      if grep -q 'P2T2C_TEST_MARKER:before_dest_identity' "$fixture_root/dest-swap.log" 2>/dev/null; then marker=paused; break; fi
      sleep 0.005
    done
    [[ -n "$marker" ]] || { wait "$runner_pid" 2>/dev/null || true; fail "$rel destination-parent fixture did not observe specs parent"; }
    mv "$dest_swap_target/docs/specs" "$dest_swap_parked"
    ln -s "$dest_swap_victim" "$dest_swap_target/docs/specs"
    set +e; wait "$runner_pid"; runner_status=$?; set -e
    [[ "$runner_status" -ne 0 ]] || fail "$rel swapped destination parent unexpectedly installed"
    target_inventory "$dest_swap_victim" > "$victim_inventory_after"
    assert_target_inventory_equal "$victim_inventory_before" "$victim_inventory_after" "$rel destination-parent swap victim"
    [[ ! -e "$dest_swap_victim/README.md" ]] || fail "$rel destination-parent swap wrote through to victim"

    cp -pR "$valid_source/." "$ancestor_swap_source/"
    refresh_source_metadata "$ancestor_swap_source"
    printf 'ancestor-victim-sentinel\n' > "$ancestor_swap_victim/sentinel.txt"
    chmod 0640 "$ancestor_swap_victim/sentinel.txt"
    target_inventory "$ancestor_swap_victim" > "$victim_inventory_before"
    set +e
    P2T2C_TEST_PAUSE_BEFORE_DEST_IDENTITY_REL="docs/proposals/README.md" P2T2C_TEST_PAUSE_MS=1000 \
      bash "$ancestor_swap_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$ancestor_swap_target" >"$fixture_root/ancestor-swap.log" 2>&1 &
    runner_pid=$!
    set -e
    marker=""
    for attempt in $(seq 1 5000); do
      if grep -q 'P2T2C_TEST_MARKER:before_dest_identity' "$fixture_root/ancestor-swap.log" 2>/dev/null; then marker=paused; break; fi
      sleep 0.005
    done
    [[ -n "$marker" ]] || { wait "$runner_pid" 2>/dev/null || true; fail "$rel ancestor-swap fixture did not observe docs/proposals"; }
    mv "$ancestor_swap_target/docs" "$ancestor_swap_parked"
    ln -s "$ancestor_swap_victim" "$ancestor_swap_target/docs"
    set +e; wait "$runner_pid"; runner_status=$?; set -e
    [[ "$runner_status" -ne 0 ]] || fail "$rel swapped destination ancestor unexpectedly installed"
    target_inventory "$ancestor_swap_victim" > "$victim_inventory_after"
    assert_target_inventory_equal "$victim_inventory_before" "$victim_inventory_after" "$rel destination ancestor-swap victim"
    [[ ! -e "$ancestor_swap_victim/proposals/README.md" ]] || fail "$rel destination ancestor swap wrote through to victim"
    rm -f "$ancestor_swap_target/docs"
    mv "$ancestor_swap_parked" "$ancestor_swap_target/docs"

    bash "$valid_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$dest_swap_upgrade_target" >/dev/null
    cp -pR "$valid_source/." "$dest_swap_upgrade_source/"
    printf '\n# upgrade destination swap fixture\n' >> "$dest_swap_upgrade_source/docs/specs/README.md"
    refresh_source_metadata "$dest_swap_upgrade_source"
    printf 'upgrade-destination-victim-sentinel\n' > "$dest_swap_upgrade_victim/sentinel.txt"
    chmod 0640 "$dest_swap_upgrade_victim/sentinel.txt"
    target_inventory "$dest_swap_upgrade_victim" > "$victim_inventory_before"
    set +e
    (cd "$dest_swap_upgrade_target" && P2T2C_TEST_PAUSE_BEFORE_DEST_IDENTITY_REL="docs/specs/README.md" P2T2C_TEST_PAUSE_MS=1000 \
      bash .p2t2c/bin/p2t2c_upgrade.sh --apply --source "$dest_swap_upgrade_source") >"$fixture_root/dest-swap-upgrade.log" 2>&1 &
    runner_pid=$!
    set -e
    marker=""
    for attempt in $(seq 1 5000); do
      if grep -q 'P2T2C_TEST_MARKER:before_dest_identity' "$fixture_root/dest-swap-upgrade.log" 2>/dev/null; then marker=paused; break; fi
      sleep 0.005
    done
    [[ -n "$marker" ]] || { wait "$runner_pid" 2>/dev/null || true; fail "$rel upgrade destination-parent fixture did not observe specs backup"; }
    mv "$dest_swap_upgrade_target/docs/specs" "$dest_swap_upgrade_parked"
    ln -s "$dest_swap_upgrade_victim" "$dest_swap_upgrade_target/docs/specs"
    set +e; wait "$runner_pid"; runner_status=$?; set -e
    [[ "$runner_status" -ne 0 ]] || fail "$rel swapped upgrade destination parent unexpectedly applied"
    target_inventory "$dest_swap_upgrade_victim" > "$victim_inventory_after"
    assert_target_inventory_equal "$victim_inventory_before" "$victim_inventory_after" "$rel upgrade destination-parent swap victim"
    [[ ! -e "$dest_swap_upgrade_victim/README.md" ]] || fail "$rel upgrade destination-parent swap wrote through to victim"
    rm -f "$dest_swap_upgrade_target/docs/specs"
    mv "$dest_swap_upgrade_parked" "$dest_swap_upgrade_target/docs/specs"

    cp -pR "$valid_source/." "$corrupt_source/"
    printf '\ncorrupt source fixture\n' >> "$corrupt_source/P2T2C_README.md"
    printf 'sentinel\n' > "$corrupt_target/sentinel.txt"
    if bash "$corrupt_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$corrupt_target" >"$negative_log" 2>&1; then
      fail "$rel corrupt source unexpectedly installed"
    fi
    [[ ! -e "$corrupt_target/.p2t2c/manifest.yaml" ]] || fail "$rel corrupt source wrote managed target state"
    [[ "$(cat "$corrupt_target/sentinel.txt")" == "sentinel" ]] || fail "$rel corrupt source changed pre-existing target state"

    cp -pR "$valid_source/." "$failing_source/"
    printf '#!/usr/bin/env bash\nexit 1\n' > "$failing_source/.p2t2c/bin/check_p2t2c.sh"
    chmod 0755 "$failing_source/.p2t2c/bin/check_p2t2c.sh"
    refresh_source_metadata "$failing_source"
    mkdir -p "$failed_install_target/.p2t2c/bin"
    cp "$failing_source/.p2t2c/bin/check_p2t2c.sh" "$failed_install_target/.p2t2c/bin/check_p2t2c.sh"
    chmod 0644 "$failed_install_target/.p2t2c/bin/check_p2t2c.sh"
    target_inventory "$failed_install_target" > "$install_inventory_before"
    if bash "$failing_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$failed_install_target" >"$negative_log" 2>&1; then
      fail "$rel permanently failing checker install unexpectedly succeeded"
    fi
    [[ ! -e "$failed_install_target/.p2t2c/manifest.yaml" ]] || fail "$rel failed install retained managed files"
    [[ ! -e "$failed_install_target/.p2t2c/project_config.yaml" ]] || fail "$rel failed install retained project configuration"
    [[ ! -e "$failed_install_target/docs/sot/manifest.yaml" ]] || fail "$rel failed install retained seeded SOT manifest"
    [[ ! -e "$failed_install_target/.p2t2c/lock.sha256" ]] || fail "$rel failed install retained a generated lock"
    [[ -f "$failed_install_target/.p2t2c/bin/check_p2t2c.sh" && "$(permission_mode "$failed_install_target/.p2t2c/bin/check_p2t2c.sh")" == "0644" ]] \
      || fail "$rel failed install did not restore a pre-existing mode-only target"
    target_inventory "$failed_install_target" > "$install_inventory_after"
    assert_target_inventory_equal "$install_inventory_before" "$install_inventory_after" "$rel late install failure"
    report="$(find "$failed_install_target/.p2t2c/install" -type f -name install-report.md | head -n 1)"
    grep -q '^Status: FAILED_ROLLED_BACK$' "$report" || fail "$rel failed install report is not FAILED_ROLLED_BACK"

    bash "$valid_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$failed_upgrade_target" >/dev/null
    before_state="$(managed_state_digest "$failed_upgrade_target")"
    checker_mode_before="$(permission_mode "$failed_upgrade_target/.p2t2c/bin/check_p2t2c.sh")"
    if (cd "$failed_upgrade_target" && bash "$corrupt_source/.p2t2c/bin/p2t2c_upgrade.sh" --apply --source "$corrupt_source") >"$negative_log" 2>&1; then
      fail "$rel corrupt source upgrade unexpectedly succeeded"
    fi
    after_state="$(managed_state_digest "$failed_upgrade_target")"
    [[ "$before_state" == "$after_state" ]] || fail "$rel corrupt source upgrade changed target state before checksum rejection"
    target_inventory "$failed_upgrade_target" > "$upgrade_inventory_before"
    if (cd "$failed_upgrade_target" && bash "$failing_source/.p2t2c/bin/p2t2c_upgrade.sh" --apply --source "$failing_source") >"$negative_log" 2>&1; then
      fail "$rel permanently failing checker upgrade unexpectedly succeeded"
    fi
    after_state="$(managed_state_digest "$failed_upgrade_target")"
    [[ "$before_state" == "$after_state" ]] || fail "$rel failed upgrade did not restore the pre-apply managed state"
    [[ "$(permission_mode "$failed_upgrade_target/.p2t2c/bin/check_p2t2c.sh")" == "$checker_mode_before" ]] \
      || fail "$rel failed upgrade did not restore checker permission bits"
    target_inventory "$failed_upgrade_target" > "$upgrade_inventory_after"
    assert_target_inventory_equal "$upgrade_inventory_before" "$upgrade_inventory_after" "$rel late upgrade failure"
    report="$(find "$failed_upgrade_target/.p2t2c/upgrade" -type f -name upgrade-report.md | LC_ALL=C sort | awk 'END {print}')"
    grep -q '^Status: FAILED_ROLLED_BACK$' "$report" || fail "$rel failed upgrade report is not FAILED_ROLLED_BACK"

    cp -pR "$valid_source/." "$bad_mode_source/"
    chmod 0644 "$bad_mode_source/.p2t2c/bin/check_p2t2c.sh"
    refresh_source_metadata "$bad_mode_source"
    if bash "$bad_mode_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$fixture_root/bad-mode-target" >"$negative_log" 2>&1; then
      fail "$rel install accepted a checksum-valid source with wrong managed mode"
    fi
    grep -Eqi 'mode|0755|0644' "$negative_log" || fail "$rel bad source mode failed for an unrelated reason"

    cp -pR "$valid_source/." "$bad_policy_source/"
    perl -0pi -e 's/^default 0644$/default 0777/m' "$bad_policy_source/.p2t2c/managed-modes.txt"
    refresh_source_metadata "$bad_policy_source"
    if bash "$bad_policy_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$fixture_root/bad-policy-target" >"$negative_log" 2>&1; then
      fail "$rel install accepted an unsafe checksum-valid managed-mode policy"
    fi
    grep -Eqi 'mode|0644|0755' "$negative_log" || fail "$rel bad mode policy failed for an unrelated reason"

    mkdir -p "$mode_install_target/.p2t2c/bin"
    cp "$valid_source/.p2t2c/bin/check_p2t2c.sh" "$mode_install_target/.p2t2c/bin/check_p2t2c.sh"
    chmod 0644 "$mode_install_target/.p2t2c/bin/check_p2t2c.sh"
    bash "$valid_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$mode_install_target" >/dev/null
    [[ "$(permission_mode "$mode_install_target/.p2t2c/bin/check_p2t2c.sh")" == "0755" ]] \
      || fail "$rel fresh install did not repair identical-byte mode drift"

    bash "$valid_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$mode_upgrade_target" >/dev/null
    chmod 0644 "$mode_upgrade_target/.p2t2c/bin/p2t2c"
    (cd "$mode_upgrade_target" && bash .p2t2c/bin/p2t2c_upgrade.sh --apply --source "$valid_source") >/dev/null
    [[ "$(permission_mode "$mode_upgrade_target/.p2t2c/bin/p2t2c")" == "0755" ]] \
      || fail "$rel upgrade did not repair identical-byte mode drift"
    mode_upgrade_dir="$(find "$mode_upgrade_target/.p2t2c/upgrade" -mindepth 1 -maxdepth 1 -type d | LC_ALL=C sort | awk 'END {print}')"
    (cd "$mode_upgrade_target" && bash .p2t2c/bin/p2t2c_upgrade.sh --rollback "$mode_upgrade_dir") >/dev/null
    [[ "$(permission_mode "$mode_upgrade_target/.p2t2c/bin/p2t2c")" == "0644" ]] \
      || fail "$rel mode-only upgrade rollback did not restore the original mode"
  fi

  if [[ "$contract_scope" != "transaction" ]]; then
    ln -s "$install_victim" "$symlink_install_target/P2T2C_README.md"
    if bash "$valid_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$symlink_install_target" >"$negative_log" 2>&1; then
      fail "$rel install accepted a broken managed-file symlink"
    fi
    [[ ! -e "$install_victim" && ! -L "$install_victim" ]] || fail "$rel broken install symlink created its outside victim"
    [[ ! -e "$symlink_install_target/.p2t2c/manifest.yaml" ]] || fail "$rel broken install symlink wrote managed target state"

    bash "$valid_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$symlink_upgrade_target" >/dev/null
    cp "$symlink_upgrade_target/P2T2C_README.md" "$upgrade_sentinel"
    sentinel_hash="$(sha256_file "$upgrade_sentinel")"
    rm -f "$symlink_upgrade_target/P2T2C_README.md"
    ln -s "$upgrade_sentinel" "$symlink_upgrade_target/P2T2C_README.md"
    if (cd "$symlink_upgrade_target" && bash .p2t2c/bin/p2t2c_upgrade.sh --apply --source "$valid_source") >"$negative_log" 2>&1; then
      fail "$rel upgrade accepted a lock-matching live managed-file symlink"
    fi
    [[ "$(sha256_file "$upgrade_sentinel")" == "$sentinel_hash" ]] || fail "$rel rejected upgrade changed its outside symlink sentinel"

    cp -pR "$valid_source/." "$owned_source/"
    mkdir -p "$owned_source/docs/sot/product"
    printf '# Project-owned manifest injection fixture\n' > "$owned_source/docs/sot/product/INJECTED.md"
    printf '%s\n' 'docs/sot/product/INJECTED.md' >> "$owned_source/.p2t2c/managed-files.txt"
    refresh_source_metadata "$owned_source"
    printf 'sentinel\n' > "$owned_install_target/sentinel.txt"
    if bash "$owned_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$owned_install_target" >"$negative_log" 2>&1; then
      fail "$rel install accepted a checksum-valid project-owned managed path"
    fi
    [[ ! -e "$owned_install_target/.p2t2c/manifest.yaml" ]] || fail "$rel project-owned install injection wrote managed state"
    [[ "$(cat "$owned_install_target/sentinel.txt")" == "sentinel" ]] || fail "$rel project-owned install injection changed target state"

    bash "$valid_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$owned_upgrade_target" >/dev/null
    before_state="$(managed_state_digest "$owned_upgrade_target")"
    if (cd "$owned_upgrade_target" && bash .p2t2c/bin/p2t2c_upgrade.sh --apply --source "$owned_source") >"$negative_log" 2>&1; then
      fail "$rel upgrade accepted a checksum-valid project-owned managed path"
    fi
    after_state="$(managed_state_digest "$owned_upgrade_target")"
    [[ "$before_state" == "$after_state" ]] || fail "$rel project-owned upgrade injection changed target state"

    cp -pR "$valid_source/." "$evidence_source/"
    mkdir -p "$evidence_source/docs/closure/evidence"
    printf '{"injected":true}\n' > "$evidence_source/docs/closure/evidence/EV-injected-0000000000000000000000000000000000000000000000000000000000000000.jsonl"
    printf '%s\n' 'docs/closure/evidence/EV-injected-0000000000000000000000000000000000000000000000000000000000000000.jsonl' >> "$evidence_source/.p2t2c/managed-files.txt"
    refresh_source_metadata "$evidence_source"
    if bash "$evidence_source/.p2t2c/bin/p2t2c_install.sh" --apply --target "$evidence_install_target" >"$negative_log" 2>&1; then
      fail "$rel install accepted a project-owned evidence sidecar"
    fi
    [[ ! -e "$evidence_install_target/docs/closure/evidence/EV-injected-0000000000000000000000000000000000000000000000000000000000000000.jsonl" ]] \
      || fail "$rel evidence-sidecar injection wrote project-owned evidence"

    cp -pR "$valid_source/." "$runtime_source/"
    mkdir -p "$runtime_source/.p2t2c/cache"
    printf 'injected cache\n' > "$runtime_source/.p2t2c/cache/injected.json"
    printf '%s\n' '.p2t2c/cache/injected.json' >> "$runtime_source/.p2t2c/managed-files.txt"
    refresh_source_metadata "$runtime_source"
    before_state="$(managed_state_digest "$owned_upgrade_target")"
    if (cd "$owned_upgrade_target" && bash .p2t2c/bin/p2t2c_upgrade.sh --apply --source "$runtime_source") >"$negative_log" 2>&1; then
      fail "$rel upgrade accepted a release-managed runtime cache path"
    fi
    after_state="$(managed_state_digest "$owned_upgrade_target")"
    [[ "$before_state" == "$after_state" ]] || fail "$rel runtime-cache injection changed target state"
  fi
}

expect_checker_failure() {
  local target="$1" label="$2"
  if (cd "$target" && bash .p2t2c/bin/check_p2t2c.sh >"$negative_log" 2>&1); then
    fail "$label unexpectedly passed governance checks"
  fi
}

assert_installed_assets() {
  local release_root="$1" target="$2"
  local worker_key="$(basename "$target")"
  local expected="$tmp_root/$worker_key-managed.expected" actual="$tmp_root/$worker_key-managed.actual" rel count

  while IFS= read -r rel; do
    [[ -f "$target/$rel" ]] || fail "installed target missing managed asset: $rel"
    [[ "$(permission_mode "$target/$rel")" == "$(permission_mode "$release_root/$rel")" ]] \
      || fail "installed target mode differs from release source: $rel"
  done < <(managed_paths "$release_root/.p2t2c/managed-files.txt")

  managed_paths "$release_root/.p2t2c/managed-files.txt" > "$expected"
  count="$(wc -l < "$expected" | tr -d ' ')"
  [[ "$count" -eq 30 ]] || fail "expected 30 managed files, found $count"
  awk '{ print $2 }' "$target/.p2t2c/lock.sha256" > "$actual"
  diff -u "$expected" "$actual"

  [[ -f "$target/.p2t2c/project_config.yaml" ]] || fail "new install omitted project configuration"
  [[ -f "$target/docs/sot/manifest.yaml" ]] || fail "new install omitted seeded SOT manifest"
  [[ "$(tr -d '[:space:]' < "$target/.p2t2c/VERSION")" == "0.20.0" ]] || fail "new install did not install 0.20.0"
  grep -q 'profile: "p2t2c-core-v1"' "$target/.p2t2c/project_config.yaml" || fail "new install does not select the core workflow"
  ! grep -qE '^(methodology|verification):' "$target/.p2t2c/project_config.yaml" || fail "new install leaked legacy methodology/verification config"
  [[ "$(wc -c < "$target/.p2t2c/project_config.yaml" | tr -d ' ')" -lt 1024 ]] || fail "new install project overlay is not compact"
  [[ ! -e "$target/.p2t2c/defaults.yaml" && ! -e "$target/.p2t2c/runs" && ! -e "$target/.p2t2c/cache" && ! -e "$target/.p2t2c/prompts" && ! -e "$target/.p2t2c/schemas" && ! -e "$target/docs/reference" ]] \
    || fail "fresh install leaked retired legacy assets"
  [[ -x "$target/.p2t2c/bin/p2t2c" && -x "$target/.p2t2c/bin/check_p2t2c.sh" ]] || fail "new install omitted executable core CLI"
  [[ -f "$target/.p2t2c/lib/P2T2C/Documents.pm" && -f "$target/.p2t2c/lib/P2T2C/SOT.pm" ]] || fail "new install omitted core libraries"
  [[ -f "$target/docs/sot/_history/governance/P2T2C_GOVERNANCE_HISTORY.md" ]] || fail "new install omitted cold governance history"
  [[ ! -e "$target/docs/sot/governance/P2T2C_GOVERNANCE_HISTORY.md" ]] || fail "new install exposed legacy governance history path"
  for core_skill in sot-authoring r2-decision spec-verify handoff; do
    [[ -f "$target/.p2t2c/skills/$core_skill/SKILL.md" ]] || fail "new install omitted core skill: $core_skill"
  done
  [[ -f "$target/docs/proposals/README.md" && -f "$target/docs/specs/README.md" ]] || fail "new install omitted core document roots"
  [[ ! -d "$target/docs/change_packs" && ! -d "$target/docs/closure" && ! -d "$target/docs/adr" && ! -d "$target/specs" ]] \
    || fail "fresh install exposed a legacy document root"
  (cd "$target" && ./.p2t2c/bin/check_p2t2c.sh >/dev/null)
  (cd "$target" && ./.p2t2c/bin/p2t2c check >/dev/null)
  (cd "$target" && ./.p2t2c/bin/p2t2c_install.sh --help >/dev/null)
  (cd "$target" && ./.p2t2c/bin/p2t2c_upgrade.sh --help >/dev/null)
  (cd "$target" && ./.p2t2c/bin/p2t2c --help >/dev/null)
  (cd "$target" && ./.p2t2c/bin/p2t2c validate-docs --json) | grep -q '"state":"valid"' \
    || fail "fresh install core document validation failed"
  (cd "$target" && ./.p2t2c/bin/p2t2c sot lint --profile strict --json) | grep -q '"state":"passed"' \
    || fail "fresh install SOT lint failed"
}

run_parity_preflight() {
  bash "$repo_root/scripts/check_release_parity.sh"
}

copy_release_source() {
  local rel="$1" label="$2" destination
  destination="$tmp_root/$label-$rel-source"
  mkdir -p "$destination"
  cp -pR "$repo_root/$rel/." "$destination/"
  rm -rf "$destination/.p2t2c/cache" "$destination/.p2t2c/docs-migrate" "$destination/.p2t2c/upgrade" "$destination/.p2t2c/install" "$destination/.DS_Store"
  refresh_source_metadata "$destination"
  printf '%s\n' "$destination"
}

suite_target=""
suite_source=""
suite_rel=""
suite_release_root=""

run_registered_cases() {
  local wanted_suite="$1" wanted_scope="$2" id registered_suite registered_scope handler
  local key="${suite_rel:-repo}" expected observed
  expected="$tmp_root/registry-$wanted_suite-$wanted_scope-$key-$$.expected"
  observed="$tmp_root/registry-$wanted_suite-$wanted_scope-$key-$$.observed"
  : > "$expected"; : > "$observed"
  while IFS=$'\t' read -r id registered_suite registered_scope handler; do
    [[ -z "$id" || "${id:0:1}" == "#" ]] && continue
    [[ "$registered_suite" == "$wanted_suite" && "$registered_scope" == "$wanted_scope" ]] || continue
    printf '%s\n' "$id" >> "$expected"
    "$handler"
    printf '%s\n' "$id" >> "$observed"
  done < "$case_registry"
  [[ -s "$expected" ]] || fail "registry has no cases for $wanted_suite/$wanted_scope"
  diff -u "$expected" "$observed" || fail "registered case dispatch was incomplete for $wanted_suite/$wanted_scope"
}

case_contract_core_v1() { bash "$repo_root/scripts/core_workflow_smoke_test.sh" "$suite_source" documents; }
case_contract_compact_v2() { python3 "$repo_root/scripts/test_core_compact.py" "$suite_source" --suite contract; }
case_contract_sot_tooling() { python3 "$repo_root/scripts/test_sot_tooling.py" "$suite_source"; }

run_contract_suite() {
  suite_rel="P2T2C_EN"
  suite_source="$(copy_release_source "$suite_rel" contract)"
  run_registered_cases contract neutral_once
}

case_security_install_paths() { run_transaction_safety_contracts "$suite_rel" "$suite_source" security; }
case_security_compact_v2() { python3 "$repo_root/scripts/test_core_compact.py" "$suite_source" --suite security; }
case_security_docs_migrate() { bash "$repo_root/scripts/core_workflow_smoke_test.sh" "$suite_source" migration-security; }

run_security_suite() {
  suite_rel="P2T2C_EN"
  suite_source="$(copy_release_source "$suite_rel" security)"
  run_registered_cases security neutral_once
}

case_transaction_install_upgrade() { run_transaction_safety_contracts "$suite_rel" "$suite_source" transaction; }
case_transaction_compact_v2() { python3 "$repo_root/scripts/test_core_compact.py" "$suite_source" --suite transaction; }
case_transaction_docs_migrate() { bash "$repo_root/scripts/core_workflow_smoke_test.sh" "$suite_source" migration-transaction; }

run_transaction_suite() {
  suite_rel="P2T2C_EN"
  suite_source="$(copy_release_source "$suite_rel" transaction)"
  run_registered_cases transaction neutral_once
}

case_migration_015_core() { python3 "$repo_root/scripts/test_core_upgrade.py" "$suite_source"; }
case_migration_0141_legacy_compat() { python3 "$repo_root/scripts/test_legacy_compat.py" "$suite_source"; }

run_migration_worker() {
  suite_rel="$1"
  suite_source="$(copy_release_source "$suite_rel" migration)"
  run_registered_cases migration bilingual_parallel
}

case_locale_release_parity() { run_parity_preflight; }
case_locale_release_metadata() {
  make -C "$suite_release_root" check >/dev/null
  make -C "$suite_release_root" checksums >/dev/null
}
case_locale_fresh_install() {
  mkdir -p "$suite_target"
  make -C "$suite_release_root" p2t2c-install-dry-run TARGET="$suite_target" >/dev/null
  make -C "$suite_release_root" p2t2c-install TARGET="$suite_target" >/dev/null
  assert_installed_assets "$suite_release_root" "$suite_target"
}
case_locale_compact_config() {
  local config_backup="$tmp_root/locale-$suite_rel-project-config.backup"
  cp "$suite_target/.p2t2c/project_config.yaml" "$config_backup"
  printf '\tinvalid_tab_indent: true\n' > "$suite_target/.p2t2c/project_config.yaml"
  expect_checker_failure "$suite_target" "$suite_rel malformed project configuration"
  cp "$config_backup" "$suite_target/.p2t2c/project_config.yaml"
  (cd "$suite_target" && bash .p2t2c/bin/check_p2t2c.sh >/dev/null)
  mv "$suite_target/.p2t2c/project_config.yaml" "$suite_target/.p2t2c/project_config.saved.yaml"
  (cd "$suite_target" && bash .p2t2c/bin/check_p2t2c.sh >/dev/null)
  mv "$suite_target/.p2t2c/project_config.saved.yaml" "$suite_target/.p2t2c/project_config.yaml"
}

run_locale_worker() {
  suite_rel="$1"
  suite_release_root="$repo_root/$suite_rel"
  suite_target="$tmp_root/locale-$suite_rel-target"
  run_registered_cases locale bilingual_parallel
}

run_language_suite() {
  local worker="$1" label="$2" rel status=0 pid log i
  local -a rels=() pids=() labels=()
  case "$language" in en) rels=(P2T2C_EN) ;; cn) rels=(P2T2C_CN) ;; both) rels=(P2T2C_EN P2T2C_CN) ;; esac
  mkdir -p "$tmp_root/logs/$label"
  if [[ "$jobs" -eq 1 || "${#rels[@]}" -eq 1 ]]; then
    for rel in "${rels[@]}"; do
      log="$tmp_root/logs/$label/$rel.log"
      (trap - EXIT; "$worker" "$rel") >"$log" 2>&1 &
      pid=$!
      if wait "$pid"; then
        echo "PASS $label $rel"
      else
        status=1
        echo "FAIL $label $rel; log: $log" >&2
        safe_tail "$log" >&2
      fi
    done
  else
    for rel in "${rels[@]}"; do
      log="$tmp_root/logs/$label/$rel.log"
      (trap - EXIT; "$worker" "$rel") >"$log" 2>&1 &
      pids+=("$!")
      labels+=("$rel")
    done
    for ((i=0; i<${#pids[@]}; i++)); do
      log="$tmp_root/logs/$label/${labels[$i]}.log"
      if wait "${pids[$i]}"; then
        echo "PASS $label ${labels[$i]}"
      else
        status=1
        echo "FAIL $label ${labels[$i]}; log: $log" >&2
        safe_tail "$log" >&2
      fi
    done
  fi
  return "$status"
}

run_locale_suite() {
  suite_rel="repo"
  run_registered_cases locale repo_once
  run_language_suite run_locale_worker locale
}

run_migration_suite() {
  run_language_suite run_migration_worker migration
}

wait_current_pool() {
  local i child_log
  for ((i=0; i<${#pids[@]}; i++)); do
    child_log="$tmp_root/logs/$orchestration_label/${labels[$i]}.log"
    if wait "${pids[$i]}"; then
      echo "PASS ${labels[$i]}"
    else
      status=1
      echo "FAIL ${labels[$i]}; log: $child_log" >&2
      safe_tail "$child_log" >&2
    fi
  done
  pids=(); labels=(); count=0
}

selected_contains() {
  local wanted="$1" item
  shift
  for item in "$@"; do [[ "$item" == "$wanted" ]] && return 0; done
  return 1
}

start_child_suite() {
  local child_suite="$1" child_log="$tmp_root/logs/$orchestration_label/$1.log"
  local -a child_args=(--suite "$child_suite" --jobs "$jobs")
  [[ "$child_suite" == "migration" || "$child_suite" == "locale" ]] && child_args+=(--language both)
  [[ "$keep_smoke" == "1" ]] && child_args+=(--keep)
  bash "$repo_root/scripts/release_smoke_test.sh" "${child_args[@]}" >"$child_log" 2>&1 &
  pids+=("$!"); labels+=("$child_suite"); count=$((count+1))
}

run_selected_suites() {
  local orchestration_label="$1" child_suite status=0 count=0
  shift
  local -a selected=("$@") pids=() labels=()
  mkdir -p "$tmp_root/logs/$orchestration_label"

  for child_suite in contract security transaction; do
    selected_contains "$child_suite" "${selected[@]}" || continue
    start_child_suite "$child_suite"
    [[ "$count" -lt "$jobs" ]] || wait_current_pool
  done
  [[ "${#pids[@]}" -eq 0 ]] || wait_current_pool

  for child_suite in migration locale; do
    selected_contains "$child_suite" "${selected[@]}" || continue
    start_child_suite "$child_suite"
    wait_current_pool
  done
  return "$status"
}

run_all_suite() {
  if [[ "$jobs" -ge 3 ]]; then run_all_lanes; else run_selected_suites all contract security transaction migration locale; fi
}

run_lane() {
  local lane="$1" child_suite child_log="$tmp_root/logs/all/$1.log"
  shift
  : > "$child_log"
  for child_suite in "$@"; do
    local -a lane_args=(--suite "$child_suite" --jobs 1)
    [[ "$child_suite" == "migration" || "$child_suite" == "locale" ]] && lane_args+=(--language both)
    [[ "$keep_smoke" == "1" ]] && lane_args+=(--keep)
    bash "$repo_root/scripts/release_smoke_test.sh" "${lane_args[@]}" >> "$child_log" 2>&1
  done
}

run_all_lanes() {
  local status=0 index log
  local -a lane_pids=() lane_names=(transaction contract-migration security-locale)
  mkdir -p "$tmp_root/logs/all"
  (trap - EXIT; run_lane transaction transaction) & lane_pids+=("$!")
  (trap - EXIT; run_lane contract-migration contract migration) & lane_pids+=("$!")
  (trap - EXIT; run_lane security-locale security locale) & lane_pids+=("$!")
  for ((index=0; index<${#lane_pids[@]}; index++)); do
    log="$tmp_root/logs/all/${lane_names[$index]}.log"
    if wait "${lane_pids[$index]}"; then echo "PASS lane ${lane_names[$index]}"; else status=1; echo "FAIL lane ${lane_names[$index]}; log: $log" >&2; safe_tail "$log" >&2; fi
  done
  return "$status"
}

run_daily_suite() {
  local selected_text path
  local -a selected=()
  collect_daily_paths
  if [[ "${#changed_paths[@]}" -eq 0 ]]; then
    echo "P2T2C daily selector: no changed paths."
    return 0
  fi
  selected_text="$(select_daily_suites_for_paths "${changed_paths[@]}")"
  while IFS= read -r path; do [[ -n "$path" ]] && selected+=("$path"); done <<< "$selected_text"
  echo "P2T2C daily selector: ${selected[*]}"
  run_selected_suites daily "${selected[@]}"
}

check_smoke_coverage
if [[ "$coverage_only" -eq 1 ]]; then
  echo "P2T2C smoke coverage preflight passed."
  exit 0
fi

run_parity_preflight

if [[ "$suite" == "all" ]]; then
  run_all_suite
elif [[ "$suite" == "daily" ]]; then
  run_daily_suite
else
  mkdir -p "$tmp_root/logs"
  suite_log="$tmp_root/logs/$suite.log"
  case "$suite" in
    contract) suite_runner=run_contract_suite ;;
    security) suite_runner=run_security_suite ;;
    transaction) suite_runner=run_transaction_suite ;;
    migration) suite_runner=run_migration_suite ;;
    locale) suite_runner=run_locale_suite ;;
  esac
  (trap - EXIT; "$suite_runner") >"$suite_log" 2>&1 &
  suite_pid=$!
  if wait "$suite_pid"; then
    :
  else
    echo "FAIL $suite; log: $suite_log" >&2
    safe_tail "$suite_log" >&2
    exit 1
  fi
fi

echo "P2T2C release smoke suite '$suite' passed."
