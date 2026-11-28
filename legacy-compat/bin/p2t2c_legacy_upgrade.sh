#!/usr/bin/env bash
set -euo pipefail

compat_bin="$(cd "$(dirname "$0")" && pwd -P)"
compat_root="$(cd "$compat_bin/.." && pwd -P)"
repo_root="$(cd "$compat_root/.." && pwd -P)"

usage() {
  cat <<'EOF'
Usage:
  p2t2c_legacy_upgrade.sh --check --target PATH [--pre-close-work-id ID] [--no-cache]
  p2t2c_legacy_upgrade.sh --migrate-docs --target PATH --dry-run|--apply|--rollback REPORT [--decision-map FILE] [--json]
  p2t2c_legacy_upgrade.sh --upgrade-to <P2T2C_CN|P2T2C_EN|PATH> --target PATH [--dry-run|--apply]
  p2t2c_legacy_upgrade.sh --close --target PATH [p2t2c_close.sh args...]
  p2t2c_legacy_upgrade.sh --context --target PATH [p2t2c_context.pl args...]
  p2t2c_legacy_upgrade.sh --verify --target PATH [p2t2c_verify.pl args...]

Standalone compatibility helper for P2T2C 0.13 / 0.14.x legacy projects upgrading to 0.20.0+.
EOF
}

die() {
  echo "ERROR: legacy-compat: $*" >&2
  exit 2
}

action=""
target_dir=""
upgrade_to=""
upgrade_mode="dry-run"
pass_args=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --check)
      [[ -z "$action" ]] || die "choose exactly one action"
      action="check"
      shift
      ;;
    --migrate-docs)
      [[ -z "$action" ]] || die "choose exactly one action"
      action="migrate-docs"
      shift
      ;;
    --upgrade-to)
      [[ -z "$action" ]] || die "choose exactly one action"
      [[ $# -ge 2 ]] || die "--upgrade-to requires a release root (P2T2C_CN, P2T2C_EN, or path)"
      action="upgrade"
      upgrade_to="$2"
      shift 2
      ;;
    --close)
      [[ -z "$action" ]] || die "choose exactly one action"
      action="close"
      shift
      ;;
    --context)
      [[ -z "$action" ]] || die "choose exactly one action"
      action="context"
      shift
      ;;
    --verify)
      [[ -z "$action" ]] || die "choose exactly one action"
      action="verify"
      shift
      ;;
    --target)
      [[ $# -ge 2 ]] || die "--target requires a directory path"
      target_dir="$2"
      shift 2
      ;;
    -h|--help)
      if [[ -z "$action" ]]; then
        usage
        exit 0
      fi
      pass_args+=("$1")
      shift
      ;;
    *)
      if [[ "$action" == "upgrade" ]]; then
        case "$1" in
          --dry-run) upgrade_mode="dry-run" ;;
          --apply) upgrade_mode="apply" ;;
          *) die "unknown --upgrade-to option: $1" ;;
        esac
      else
        pass_args+=("$1")
      fi
      shift
      ;;
  esac
done

[[ -n "$action" ]] || { usage >&2; exit 2; }
[[ -n "$target_dir" ]] || die "--target PATH is required"
[[ -d "$target_dir" && ! -L "$target_dir" ]] || die "target directory not found or unsafe: $target_dir"
target_root="$(cd "$target_dir" && pwd -P)"

core_lib="$repo_root/P2T2C_EN/.p2t2c/lib"
export P2T2C_LEGACY_COMPAT_ROOT="$compat_root"
export PERL5LIB="$compat_root/lib:$core_lib${PERL5LIB:+:$PERL5LIB}"

detect_active_legacy_artifacts() {
  local root="$1"
  local found=()
  local f
  if [[ -d "$root/.p2t2c/runs" ]]; then
    while IFS= read -r f; do
      [[ -n "$f" ]] && found+=(".p2t2c/runs/$f")
    done < <(find "$root/.p2t2c/runs" -mindepth 1 -maxdepth 1 ! -name '.gitignore' -exec basename {} \; | LC_ALL=C sort)
  fi
  for pat in \
    "docs/change_packs/CPK-*.md" \
    "docs/closure/CR-*.md" \
    "docs/closure/evidence/EV-*.jsonl" \
    "docs/adr/ADR-*.md" \
    "docs/submit_proposals/SP-*.md" \
    "specs/*/spec.md" \
    "specs/*/work.md"
  do
    while IFS= read -r f; do
      [[ -n "$f" ]] && found+=("${f#"$root/"}")
    done < <(compgen -G "$root/$pat" || true)
  done
  if [[ "${#found[@]}" -gt 0 ]]; then
    printf '%s\n' "${found[@]}"
    return 0
  fi
  return 1
}

case "$action" in
  check)
    (cd "$target_root" && perl -I"$compat_root/lib" -I"$core_lib" "$compat_bin/check_p2t2c.pl" ${pass_args[@]+"${pass_args[@]}"})
    ;;
  migrate-docs)
    (cd "$target_root" && perl -I"$compat_root/lib" -I"$core_lib" "$compat_bin/p2t2c_docs_migrate.pl" ${pass_args[@]+"${pass_args[@]}"})
    ;;
  close)
    (cd "$target_root" && bash "$compat_bin/p2t2c_close.sh" ${pass_args[@]+"${pass_args[@]}"})
    ;;
  context)
    (cd "$target_root" && perl -I"$compat_root/lib" -I"$core_lib" "$compat_bin/p2t2c_context.pl" ${pass_args[@]+"${pass_args[@]}"})
    ;;
  verify)
    (cd "$target_root" && perl -I"$compat_root/lib" -I"$core_lib" "$compat_bin/p2t2c_verify.pl" ${pass_args[@]+"${pass_args[@]}"})
    ;;
  upgrade)
    if [[ "$upgrade_to" == "P2T2C_CN" || "$upgrade_to" == "P2T2C_EN" ]]; then
      release_root="$repo_root/$upgrade_to"
    else
      [[ -d "$upgrade_to" ]] || die "release root not found: $upgrade_to"
      release_root="$(cd "$upgrade_to" && pwd -P)"
    fi
    [[ -f "$release_root/.p2t2c/bin/p2t2c_upgrade.sh" ]] || die "missing upgrader in release root: $release_root"
    if legacy_hits="$(detect_active_legacy_artifacts "$target_root")"; then
      echo "ERROR: target project still contains active or unmigrated 0.13/0.14.x legacy artifacts:" >&2
      printf '%s\n' "$legacy_hits" | sed 's/^/  - /' >&2
      echo >&2
      echo "Complete these steps before upgrading to 0.20.0+:" >&2
      echo "  1. Close any open CPK/runs (e.g. legacy-compat/bin/p2t2c_legacy_upgrade.sh --close --target \"$target_root\" ...)." >&2
      echo "  2. Run --migrate-docs --target \"$target_root\" --dry-run (and --apply) to archive closed legacy docs into docs/reference/archive/." >&2
      echo "  3. Re-run --upgrade-to \"$upgrade_to\" --target \"$target_root\" --$upgrade_mode." >&2
      exit 4
    fi
    (cd "$target_root" && bash "$release_root/.p2t2c/bin/p2t2c_upgrade.sh" "--$upgrade_mode" --source "$release_root")
    ;;
esac
