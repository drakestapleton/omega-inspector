#!/bin/sh
set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
PROC="$ROOT/build/omega-proc"
INSP="$ROOT/build/omega-inspector"
NG="${NG:-$HOME/workspace/p2126/bin/ng}"
NGCHECK="${NGCHECK:-$HOME/workspace/p2126/bin/ngcheck}"
LEAN="${LEAN:-$HOME/.elan/bin/lean}"

[ -x "$PROC" ] || { echo "FAIL: missing $PROC (run build.sh first)" >&2; exit 1; }

TMP="$(mktemp -d /tmp/omega-proc-test.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

# 1. Size & static ELF check + built-in self-test
SZ="$(stat -c%s "$PROC")"
[ "$SZ" -lt 204800 ] || { echo "FAIL: omega-proc size $SZ >= 204800" >&2; exit 1; }
"$PROC" self-test | grep -q "OMEGA_PROC_SELFTEST_PASS"
echo "PASS proc/self-test (size=$SZ B)"

# 2. Static .om hazard scan on all new src/proc/proc_*.om files
if [ -x "$INSP" ]; then
  for f in "$ROOT"/src/proc/proc_*.om; do
    "$INSP" scan "$f" --strict --json | grep -q '"verdict":"CLEAN"' || {
      echo "FAIL: omega-inspector scan --strict failed on $f" >&2
      "$INSP" scan "$f" --strict --json >&2
      exit 1
    }
  done
  echo "PASS proc/static_om_scan_strict"
fi

# 3. CLI keygen, sha256, OMIN01, OMRC01, OMFB01 + negative controls
"$PROC" keygen "$TMP/eng.seed" "$TMP/eng.pub" | grep -q "^KEYGEN_OK pub="
"$PROC" keygen "$TMP/other.seed" "$TMP/other.pub" | grep -q "^KEYGEN_OK pub="
[ "$(stat -c%s "$TMP/eng.seed")" -eq 32 ]
[ "$(stat -c%s "$TMP/eng.pub")" -eq 32 ]

ZERO64="0000000000000000000000000000000000000000000000000000000000000000"
"$PROC" emit-omin "$TMP/t.omin" \
  --cap-mask 5 --parent "$ZERO64" --oracle "$ZERO64" --lean-inv "$ZERO64" \
  --mutant-mask 0x1f --min-bps 1000000 --max-p99-us 5000 --max-rss-kib 4096 \
  --max-fd-delta 0 --max-xid-delta 0 --min-mutants 4 | grep -q "^OMIN01_PASS sha256="
[ "$(stat -c%s "$TMP/t.omin")" -eq 256 ]
"$PROC" verify-omin "$TMP/t.omin" | grep -q "^OMIN01_PASS sha256="
OMIN_SHA="$("$PROC" sha256 "$TMP/t.omin")"
SYS_SHA="$(sha256sum "$TMP/t.omin" | awk '{print $1}')"
[ "$OMIN_SHA" = "$SYS_SHA" ]

# 1-bit tamper on OMIN01 -> rc=61
python3 -c 'import sys; d=bytearray(open(sys.argv[1],"rb").read()); d[120]^=1; open(sys.argv[2],"wb").write(d)' "$TMP/t.omin" "$TMP/t_bad.omin"
set +e; "$PROC" verify-omin "$TMP/t_bad.omin" >/dev/null 2>&1; rc=$?; set -e
[ "$rc" -eq 61 ] || { echo "FAIL omin tamper rc=$rc" >&2; exit 1; }

# OMRC01 emit + verify + negative controls
"$PROC" emit-omrc "$TMP/t.omrc" --seed "$TMP/eng.seed" \
  --omin-sha "$OMIN_SHA" --omir-sha "$ZERO64" --om-sha "$ZERO64" \
  --compiler-sha "$ZERO64" --bin-sha "$ZERO64" --lean-sha "$ZERO64" --clone-sha "$ZERO64" \
  --sorry 0 --axioms 7 --mut-gen 10 --mut-kill 10 --mut-hit 0x1f \
  --bps 2500000 --p99-us 1200 --rss-kib 1024 --fd-delta 0 --xid-delta 0 | grep -q "^OMRC01_PASS sha256="
[ "$(stat -c%s "$TMP/t.omrc")" -eq 512 ]
"$PROC" verify-omrc "$TMP/t.omrc" --pubkey "$TMP/eng.pub" --intent "$TMP/t.omin" | grep -q "^OMRC01_PASS sha256="

# Negative control: wrong pubkey -> rc=62
set +e; "$PROC" verify-omrc "$TMP/t.omrc" --pubkey "$TMP/other.pub" --intent "$TMP/t.omin" >/dev/null 2>&1; rc=$?; set -e
[ "$rc" -eq 62 ] || { echo "FAIL omrc wrong pubkey rc=$rc" >&2; exit 1; }

# Negative control: 1-bit tamper on OMRC01 body -> rc=61
python3 -c 'import sys; d=bytearray(open(sys.argv[1],"rb").read()); d[280]^=1; open(sys.argv[2],"wb").write(d)' "$TMP/t.omrc" "$TMP/t_bad_body.omrc"
set +e; "$PROC" verify-omrc "$TMP/t_bad_body.omrc" --pubkey "$TMP/eng.pub" --intent "$TMP/t.omin" >/dev/null 2>&1; rc=$?; set -e
[ "$rc" -eq 61 ] || { echo "FAIL omrc body tamper rc=$rc" >&2; exit 1; }

# Negative control: 1-bit tamper on OMRC01 signature -> rc=62
python3 -c 'import sys; d=bytearray(open(sys.argv[1],"rb").read()); d[470]^=1; open(sys.argv[2],"wb").write(d)' "$TMP/t.omrc" "$TMP/t_bad_sig.omrc"
set +e; "$PROC" verify-omrc "$TMP/t_bad_sig.omrc" --pubkey "$TMP/eng.pub" --intent "$TMP/t.omin" >/dev/null 2>&1; rc=$?; set -e
[ "$rc" -eq 62 ] || { echo "FAIL omrc sig tamper rc=$rc" >&2; exit 1; }

# Negative control: OMFB01 emit + verify + tamper
"$PROC" emit-omfb "$TMP/t.omfb" --seed "$TMP/eng.seed" --op 1 --resource 1 --pid 1234 --seq 1 --ttl-ns 60000000000 --holder-tag 302 | grep -q "^OMFB01_PASS sha256="
[ "$(stat -c%s "$TMP/t.omfb")" -eq 256 ]
"$PROC" verify-omfb "$TMP/t.omfb" --pubkey "$TMP/eng.pub" | grep -q "^OMFB01_PASS sha256="
python3 -c 'import sys; d=bytearray(open(sys.argv[1],"rb").read()); d[24]^=1; open(sys.argv[2],"wb").write(d)' "$TMP/t.omfb" "$TMP/t_bad.omfb"
set +e; "$PROC" verify-omfb "$TMP/t_bad.omfb" --pubkey "$TMP/eng.pub" >/dev/null 2>&1; rc=$?; set -e
[ "$rc" -eq 62 ] || { echo "FAIL omfb tamper rc=$rc" >&2; exit 1; }
echo "PASS proc/capsules_cli_and_negative_controls"

# 4. Real OSC1IR -> Lean 4.36.0 mechanical lifting + 100% IR mutant kills
if [ -x "$NG" ] && [ -x "$NGCHECK" ] && [ -x "$LEAN" ]; then
  cat > "$TMP/clamp.om" <<'EOF'
om2
fn admit_slot active ulong delta ulong cap ulong to ulong
  nxt = add active delta
  if lt nxt cap
    ret ulong 1
  end
  ret ulong 0
end

fn main to int
  if ne admit_slot ulong 3 ulong 4 ulong 10 ulong 1
    ret 1
  end
  if ne admit_slot ulong 6 ulong 4 ulong 10 ulong 0
    ret 2
  end
  if ne admit_slot ulong 9 ulong 4 ulong 10 ulong 0
    ret 3
  end
  if ne admit_slot ulong 0 ulong 0 ulong 0 ulong 0
    ret 4
  end
  if ne admit_slot ulong 0 ulong 1 ulong 2 ulong 1
    ret 5
  end
  ret 0
end
EOF
  { printf '@ng front-ir\n'; cat "$TMP/clamp.om"; } | "$NG" > "$TMP/clamp.oir"
  NGC_SHA="$("$NGCHECK" < "$TMP/clamp.oir" | awk '{print $2}')"
  CAN_SHA="$("$PROC" ir-canon "$TMP/clamp.oir" | sed -n 's/.*sha256=\([0-9a-f]*\).*/\1/p')"
  [ "$NGC_SHA" = "$CAN_SHA" ] || { echo "FAIL sha mismatch $NGC_SHA != $CAN_SHA" >&2; exit 1; }

  "$PROC" ir-lift "$TMP/clamp.oir" "$TMP/ClampLifted.lean" --module ClampLifted >/dev/null
  cat >> "$TMP/ClampLifted.lean" <<'EOF'

namespace ClampLifted
theorem fn0_admit_spec (st : State) (active delta cap : UInt64) :
    (fn_0 16 st active delta cap).2 = if active + delta < cap then 1 else 0 := by
  simp only [fn_0, fn_0_exec, envSet, b2u, u2b]
  by_cases h : active + delta < cap <;> simp [h]

theorem fn0_no_trap (st : State) (active delta cap : UInt64) :
    (fn_0 16 st active delta cap).1.trapped = st.trapped := by
  simp only [fn_0, fn_0_exec, envSet, b2u, u2b]
  by_cases h : active + delta < cap <;> simp [h]

#print axioms fn0_admit_spec
#print axioms fn0_no_trap
end ClampLifted
EOF
  "$LEAN" "$TMP/ClampLifted.lean" > "$TMP/lean.out" 2>&1
  if grep -q "warning:" "$TMP/lean.out"; then
    cat "$TMP/lean.out" >&2
    echo "FAIL: unexpected Lean warnings" >&2
    exit 1
  fi
  if grep -Eq "sorryAx|Lean.ofReduceBool|Lean.trustCompiler" "$TMP/lean.out"; then
    cat "$TMP/lean.out" >&2
    echo "FAIL: forbidden Lean axiom detected" >&2
    exit 1
  fi
  echo "PASS proc/osc1ir_to_lean4_zero_sorry_core_axioms"

  # Mutate fn 0 (clamp_add) across all 5 IR mutant classes and require 100% kills!
  mkdir -p "$TMP/muts"
  "$PROC" ir-mutate "$TMP/clamp.oir" "$TMP/muts" --fn 0 > "$TMP/muts.tsv"
  valid=0
  killed=0
  for mf in "$TMP/muts"/*.oir; do
    if "$NGCHECK" < "$mf" >/dev/null 2>&1; then
      valid=$((valid + 1))
      { printf '@ng a64\n'; cat "$mf"; } | "$NG" > "${mf}.bin" 2>/dev/null || { killed=$((killed + 1)); continue; }
      chmod +x "${mf}.bin"
      set +e
      "${mf}.bin" >/dev/null 2>&1
      rc=$?
      set -e
      if [ "$rc" -ne 0 ]; then
        killed=$((killed + 1))
      else
        echo "FAIL: mutant survived: $mf" >&2
        exit 1
      fi
    fi
  done
  [ "$valid" -ge 4 ] || { echo "FAIL: too few valid mutants ($valid)" >&2; exit 1; }
  [ "$killed" -eq "$valid" ] || { echo "FAIL: $killed/$valid killed" >&2; exit 1; }
  echo "PASS proc/osc1ir_mutant_collider ($killed/$valid killed = 100%)"
fi

echo "ALL OMEGA-PROC STAGE 1 TESTS PASS"
