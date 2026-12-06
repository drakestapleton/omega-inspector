#!/bin/sh
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# omega-inspector-hook.sh -- Fast pure-OM-2 pre-commit & repo audit gate.
#
# Modes:
#   omega-inspector-hook.sh --staged          Scan git-staged .om files (pre-commit mode)
#   omega-inspector-hook.sh --repo [dir]      Scan all .om files in a repo (Makefile/CI mode)
#   omega-inspector-hook.sh <file.om ...>     Scan explicit .om files
#
# Policy:
#   - Hard-fails (rc=1) on definite hazards: zeon_retry_trap > 0, unbounded_while > 0,
#     nested_new > 0, or long_ident > 0.
#   - Reports advisory findings (reg_over, param_over6, decl_after_fn, eager_bounds,
#     witt_xor_guard, call_cycles) without blocking legacy multi-unit files unless
#     OMEGA_INSPECTOR_STRICT=1 is set.
#   - Set OMEGA_INSPECTOR_SKIP=1 to bypass during WIP commits.
set -eu

if [ "${OMEGA_INSPECTOR_SKIP:-0}" = "1" ]; then
  exit 0
fi

INSP="${OMEGA_INSPECTOR:-$HOME/.local/bin/omega-inspector}"
if [ ! -x "$INSP" ]; then
  INSP="$(command -v omega-inspector 2>/dev/null || true)"
fi
if [ -z "$INSP" ] || [ ! -x "$INSP" ]; then
  echo "[omega-inspector-hook] SKIP: omega-inspector binary not found (install via brew or ~/.local/bin/omega-inspector)" >&2
  exit 0
fi

STRICT="${OMEGA_INSPECTOR_STRICT:-0}"
MODE="${1:-}"

extract_num() {
  # extract_num <json> <key>
  printf '%s' "$1" | sed -n "s/.*\"$2\":\([0-9][0-9]*\).*/\1/p" | head -n 1
}

SCAN_TOTAL=0
SCAN_CLEAN=0
SCAN_ADVISORY=0
SCAN_BLOCKED=0

scan_one() {
  f="$1"
  [ -f "$f" ] || return 0
  case "$f" in
    *.om) ;;
    *) return 0 ;;
  esac
  # Skip deliberate negative-control / mutant fixtures during --repo / --staged scans
  if [ "$MODE" = "--repo" ] || [ "$MODE" = "--staged" ]; then
    case "$f" in
      */tests/fixtures/*|*/mutant/*|*/mutant-fuse/*|*/build/*) return 0 ;;
    esac
  fi

  SCAN_TOTAL=$((SCAN_TOTAL + 1))
  set +e
  out="$("$INSP" scan "$f" --strict --json 2>/dev/null)"
  rc=$?
  set -e

  if [ "$rc" -eq 0 ]; then
    SCAN_CLEAN=$((SCAN_CLEAN + 1))
    return 0
  fi

  zeon="$(extract_num "$out" zeon_retry_trap)"
  unb="$(extract_num "$out" unbounded_while)"
  nnew="$(extract_num "$out" nested_new)"
  lident="$(extract_num "$out" long_ident)"
  regov="$(extract_num "$out" reg_over)"
  spill="$(extract_num "$out" spill_regs)"
  pover="$(extract_num "$out" param_over6)"
  ebnd="$(extract_num "$out" eager_bounds)"
  witt="$(extract_num "$out" witt_xor_guard)"
  cycs="$(extract_num "$out" call_cycles)"
  daf="$(extract_num "$out" decl_after_fn)"
  e16="$(extract_num "$out" err16_syntax)"
  e11="$(extract_num "$out" err11_ambig)"
  e9="$(extract_num "$out" err9_params)"
  e25="$(extract_num "$out" err25_target)"

  zeon="${zeon:-0}"; unb="${unb:-0}"; nnew="${nnew:-0}"; lident="${lident:-0}"
  regov="${regov:-0}"; spill="${spill:-0}"; pover="${pover:-0}"; ebnd="${ebnd:-0}"
  witt="${witt:-0}"; cycs="${cycs:-0}"; daf="${daf:-0}"
  e16="${e16:-0}"; e11="${e11:-0}"; e9="${e9:-0}"; e25="${e25:-0}"

  if [ "$zeon" -gt 0 ] || [ "$unb" -gt 0 ] || [ "$nnew" -gt 0 ] || [ "$lident" -gt 0 ] || [ "$e16" -gt 0 ] || [ "$e11" -gt 0 ] || [ "$e9" -gt 0 ] || [ "$e25" -gt 0 ]; then
    SCAN_BLOCKED=$((SCAN_BLOCKED + 1))
    echo "[omega-inspector] BLOCK $f: zeon_retry_trap=$zeon unbounded_while=$unb nested_new=$nnew long_ident=$lident err16=$e16 err11=$e11 err9=$e9 err25=$e25" >&2
    return 0
  fi

  if [ "$STRICT" = "1" ]; then
    SCAN_BLOCKED=$((SCAN_BLOCKED + 1))
    echo "[omega-inspector] BLOCK(strict) $f: rc=$rc reg_over=$regov spill_regs=$spill param_over6=$pover eager_bounds=$ebnd witt_xor=$witt cycles=$cycs decl_after_fn=$daf" >&2
    return 0
  fi

  SCAN_ADVISORY=$((SCAN_ADVISORY + 1))
  if [ "${OMEGA_INSPECTOR_VERBOSE:-0}" = "1" ]; then
    echo "[omega-inspector] NOTE $f: reg_over=$regov spill_regs=$spill param_over6=$pover eager_bounds=$ebnd witt_xor=$witt cycles=$cycs decl_after_fn=$daf" >&2
  fi
  return 0
}

if [ "$MODE" = "--staged" ]; then
  FILES="$(git diff --cached --name-only --diff-filter=ACMR -- '*.om' 2>/dev/null || true)"
  if [ -z "$FILES" ]; then
    exit 0
  fi
  OLD_IFS="$IFS"
  IFS='
'
  for f in $FILES; do
    IFS="$OLD_IFS"
    scan_one "$f"
    IFS='
'
  done
  IFS="$OLD_IFS"
elif [ "$MODE" = "--repo" ]; then
  TARGET="${2:-.}"
  LIST_FILE="$(mktemp /tmp/oi_scan_list.XXXXXX)"
  trap 'rm -f "$LIST_FILE"' EXIT
  find "$TARGET" -maxdepth 4 -name '*.om' ! -path '*/.git/*' ! -path '*/build/*' ! -path '*/tests/fixtures/*' | sort > "$LIST_FILE"
  while IFS= read -r f; do
    [ -n "$f" ] && scan_one "$f"
  done < "$LIST_FILE"
else
  for f in "$@"; do
    scan_one "$f"
  done
fi

echo "[omega-inspector] scanned=$SCAN_TOTAL clean=$SCAN_CLEAN advisory=$SCAN_ADVISORY blocked=$SCAN_BLOCKED"
if [ "$SCAN_BLOCKED" -gt 0 ]; then
  echo "[omega-inspector] FAIL: fix blocked .om hazards above (or set OMEGA_INSPECTOR_SKIP=1 for WIP bypass)." >&2
  exit 1
fi
exit 0
