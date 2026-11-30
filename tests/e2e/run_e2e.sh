#!/usr/bin/env bash
set -u

E2E_DIR="$(cd "$(dirname "$0")" && pwd)"
E2E_REPO_ROOT="$(cd "$E2E_DIR/../.." && pwd)"
export E2E_DIR E2E_REPO_ROOT

# Default flags
TIER="all"
TARGET="macos"
E2E_DRY_RUN=0
E2E_LIVE_WIRING=0
E2E_VERBOSE=0

usage() {
  cat <<'EOF'
Usage: run_e2e.sh [--tier <1|2|3|4|all>] [--target <macos|linux|both>] [--dry-run] [--live-wiring] [--verbose]
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --tier)
      [ $# -ge 2 ] || { usage >&2; exit 2; }
      TIER="$2"
      shift 2
      ;;
    --target)
      [ $# -ge 2 ] || { usage >&2; exit 2; }
      TARGET="$2"
      shift 2
      ;;
    --dry-run|--suite-self-check)
      E2E_DRY_RUN=1
      shift
      ;;
    --live-wiring)
      E2E_LIVE_WIRING=1
      shift
      ;;
    --verbose)
      E2E_VERBOSE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Unknown option: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

case "$TIER" in
  1|2|3|4|all) ;;
  *) printf 'Invalid --tier: %s\n' "$TIER" >&2; exit 2 ;;
esac

case "$TARGET" in
  macos|linux|both) ;;
  *) printf 'Invalid --target: %s\n' "$TARGET" >&2; exit 2 ;;
esac

export E2E_DRY_RUN E2E_LIVE_WIRING E2E_VERBOSE

# shellcheck source=lib/common.sh
. "$E2E_DIR/lib/common.sh"
# shellcheck source=tiers/tier1_features.sh
. "$E2E_DIR/tiers/tier1_features.sh"
# shellcheck source=tiers/tier2_boundaries.sh
. "$E2E_DIR/tiers/tier2_boundaries.sh"
# shellcheck source=tiers/tier3_pairwise.sh
. "$E2E_DIR/tiers/tier3_pairwise.sh"
# shellcheck source=tiers/tier4_workloads.sh
. "$E2E_DIR/tiers/tier4_workloads.sh"

E2E_MACOS_BIN="$E2E_REPO_ROOT/build/omega-inspector"
E2E_LINUX_BIN="$E2E_REPO_ROOT/build/omega-inspector-linux-arm64"
export E2E_MACOS_BIN E2E_LINUX_BIN

RUN_TMP_BASE="${TMPDIR:-/tmp}"
RUN_TMP_BASE="${RUN_TMP_BASE%/}"
mkdir -p "$RUN_TMP_BASE"
E2E_RUN_ROOT="$(mktemp -d "${RUN_TMP_BASE}/om-e2e-XXXXXX")"
E2E_FIXTURE_DIR="$E2E_RUN_ROOT/fixtures"
E2E_WORK_DIR="$E2E_RUN_ROOT/work"
mkdir -p "$E2E_FIXTURE_DIR" "$E2E_WORK_DIR"
export E2E_FIXTURE_DIR E2E_WORK_DIR

E2E_REMOTE_FIX_DIR=""
E2E_REMOTE_WORK_DIR=""
if [ "$E2E_DRY_RUN" -eq 0 ] && { [ "$TARGET" = "linux" ] || [ "$TARGET" = "both" ]; } && ! e2e_is_local_linux; then
  E2E_REMOTE_FIX_DIR="/tmp/om-e2e-rem-$$/fixtures"
  E2E_REMOTE_WORK_DIR="/tmp/om-e2e-rem-$$/work"
  export E2E_REMOTE_FIX_DIR E2E_REMOTE_WORK_DIR
fi

cleanup() {
  e2e_cleanup_remote_fixtures
  rm -rf "$E2E_RUN_ROOT"
}
trap cleanup EXIT

count_tier_cases() {
  local f="$1"
  local pat="$2"
  grep -Ec "$pat" "$f" 2>/dev/null || echo 0
}

run_dry_run() {
  printf '=== omega-inspector E2E Dry-Run ===\n'

  # 1. bash -n on all .sh files
  local shf
  for shf in "$E2E_DIR/run_e2e.sh" "$E2E_DIR/lib/common.sh" "$E2E_DIR/tiers/tier1_features.sh" "$E2E_DIR/tiers/tier2_boundaries.sh" "$E2E_DIR/tiers/tier3_pairwise.sh" "$E2E_DIR/tiers/tier4_workloads.sh"; do
    bash -n "$shf" || { printf 'SYNTAX_FAIL: %s\n' "$shf" >&2; exit 1; }
    e2e_log "bash -n OK: $shf"
  done

  # 2. node --check on all .mjs files
  local jsf
  for jsf in "$E2E_DIR/gen_fixtures.mjs" "$E2E_DIR/hud_cdp_test.mjs"; do
    node --check "$jsf" || { printf 'NODE_CHECK_FAIL: %s\n' "$jsf" >&2; exit 1; }
    e2e_log "node --check OK: $jsf"
  done

  # 3. Purity check
  e2e_check_purity_tree "$E2E_DIR" || exit 1
  e2e_log "Purity check OK (0 .py, package.json, node_modules)"

  # 4. Generate & verify standalone fixtures in temp dir
  node "$E2E_DIR/gen_fixtures.mjs" --out "$E2E_FIXTURE_DIR" || exit 1
  node "$E2E_DIR/gen_fixtures.mjs" --verify "$E2E_FIXTURE_DIR" || exit 1

  # 5. CDP harness --mock-self-test
  local cdp_flags="--mock-self-test"
  if [ "$E2E_VERBOSE" = "1" ]; then
    cdp_flags="$cdp_flags --verbose"
  fi
  node "$E2E_DIR/hud_cdp_test.mjs" $cdp_flags || exit 1

  # 6. Case counts per tier + NOT_BUILT diagnostics
  local c1 c2 c3 c4
  c1="$(grep -Eo 'F[0-9]+_T[0-9]+' "$E2E_DIR/tiers/tier1_features.sh" | sort -u | wc -l | tr -d ' ')"
  c2="$(grep -Eo 'F[0-9]+_B[0-9]+' "$E2E_DIR/tiers/tier2_boundaries.sh" | sort -u | wc -l | tr -d ' ')"
  c3="$(count_tier_cases "$E2E_DIR/tiers/tier3_pairwise.sh" '^[[:space:]]*#[[:space:]]*P[0-9]+:')"
  c4="$(count_tier_cases "$E2E_DIR/tiers/tier4_workloads.sh" '^[[:space:]]*#[[:space:]]*--- Workload [0-9]+:')"
  printf 'CASE_COUNTS: tier1=%s tier2=%s tier3=%s tier4=%s\n' "$c1" "$c2" "$c3" "$c4"

  if [ "$TARGET" = "macos" ] || [ "$TARGET" = "both" ]; then
    e2e_check_bin_exists macos "$E2E_REPO_ROOT" || true
  fi
  if [ "$TARGET" = "linux" ] || [ "$TARGET" = "both" ]; then
    e2e_check_bin_exists linux "$E2E_REPO_ROOT" || true
  fi

  printf 'DRY_RUN_PASS\n'
  exit 0
}

if [ "$E2E_DRY_RUN" -eq 1 ]; then
  run_dry_run
fi

# Normal execution: fail loud with NOT_BUILT if any requested target binary is missing
TARGETS=""
if [ "$TARGET" = "macos" ]; then
  e2e_check_bin_exists macos "$E2E_REPO_ROOT" || exit 1
  TARGETS="macos"
elif [ "$TARGET" = "linux" ]; then
  e2e_check_bin_exists linux "$E2E_REPO_ROOT" || exit 1
  TARGETS="linux"
else
  e2e_check_bin_exists macos "$E2E_REPO_ROOT" || exit 1
  e2e_check_bin_exists linux "$E2E_REPO_ROOT" || exit 1
  TARGETS="macos linux"
fi

# Generate & verify fixtures
node "$E2E_DIR/gen_fixtures.mjs" --out "$E2E_FIXTURE_DIR" || exit 1
node "$E2E_DIR/gen_fixtures.mjs" --verify "$E2E_FIXTURE_DIR" || exit 1

if [ -n "$E2E_REMOTE_FIX_DIR" ]; then
  e2e_sync_remote_fixtures || { printf 'REMOTE_SYNC_FAIL\n' >&2; exit 1; }
fi

for tgt in $TARGETS; do
  case "$TIER" in
    1) run_tier1_for_target "$tgt" ;;
    2) run_tier2_for_target "$tgt" ;;
    3) run_tier3_for_target "$tgt" ;;
    4) run_tier4_for_target "$tgt" ;;
    all)
      run_tier1_for_target "$tgt"
      run_tier2_for_target "$tgt"
      run_tier3_for_target "$tgt"
      run_tier4_for_target "$tgt"
      ;;
  esac
done

printf 'E2E_SUMMARY: PASS=%d FAIL=%d SKIP=%d (tier=%s target=%s)\n' "$E2E_PASS" "$E2E_FAIL" "$E2E_SKIP" "$TIER" "$TARGET"
if [ "$E2E_FAIL" -ne 0 ]; then
  exit 1
fi
exit 0
