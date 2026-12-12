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

  # 5. OSC1IR v2 (version=10) contract lifting + pure_mem theorem + fail-closed negative controls
  cat > "$TMP/v2_pure.om" <<'EOF'
om2
@pure
@exact
@hard_deadline 250
@power 15000
fn leaf_add a ulong b ulong to ulong
  ret add a b
end

@pure
@tol 4
@deadline 500
fn chain_pure x ulong to ulong
  r = leaf_add x ulong 7
  ret add r x
end

fn main to int
  v = chain_pure ulong 5
  if ne v ulong 17
    ret 1
  end
  ret 0
end
EOF
  { printf '@ng front-ir\n'; cat "$TMP/v2_pure.om"; } | "$NG" > "$TMP/v2_pure.oir"
  "$NGCHECK" < "$TMP/v2_pure.oir" >/dev/null
  "$PROC" ir-canon "$TMP/v2_pure.oir" | grep -q "version=10 "
  "$PROC" ir-lift "$TMP/v2_pure.oir" "$TMP/V2PureLifted.lean" --module V2PureLifted >/dev/null
  cat >> "$TMP/V2PureLifted.lean" <<'EOF'

namespace V2PureLifted
theorem v2_contracts_exact :
    fn_0_pure = true ∧ fn_0_precisionTier = 1 ∧ fn_0_hardDeadline = true ∧
    fn_0_errBound = 0 ∧ fn_0_deadlineUs = 250 ∧ fn_0_powerMw = 15000 ∧
    fn_1_pure = true ∧ fn_1_precisionTier = 2 ∧ fn_1_hardDeadline = false ∧
    fn_1_errBound = 4 ∧ fn_1_deadlineUs = 500 ∧ fn_1_powerMw = 0 ∧
    fn_2_pure = false := by
  decide

#print axioms v2_contracts_exact
#print axioms fn_0_pure_mem
#print axioms fn_1_pure_mem
end V2PureLifted
EOF
  "$LEAN" -DwarningAsError=true "$TMP/V2PureLifted.lean" > "$TMP/v2_lean.out" 2>&1
  if grep -Eq "sorryAx|Lean.ofReduceBool|Lean.trustCompiler" "$TMP/v2_lean.out"; then
    cat "$TMP/v2_lean.out" >&2
    echo "FAIL: forbidden Lean axiom in v2 test" >&2
    exit 1
  fi

  # Negative control 5a: NONCANONICAL v2 contract byte tamper (flip precision_tier=1 & err_bound!=0) -> rc=4
  python3 -c '
import sys, struct
d = bytearray(open(sys.argv[1], "rb").read())
idx = d.index(b"\x01\x01\x01\x00") # fn_0 contract: pur=1, prc=1, hd=1, rsv=0
d[idx + 4] = 9 # non-zero err_bound with precision_tier=1 -> NONCANONICAL
open(sys.argv[2], "wb").write(d)
' "$TMP/v2_pure.oir" "$TMP/v2_bad_contract.oir"
  set +e; "$PROC" ir-canon "$TMP/v2_bad_contract.oir" >/dev/null 2>&1; rc=$?; set -e
  [ "$rc" -eq 4 ] || { echo "FAIL v2 bad contract rc=$rc" >&2; exit 1; }

  # Negative control 5b: forged @pure on function with store (global write) -> rc=4
  cat > "$TMP/v2_impure.om" <<'EOF'
om2
global g ulong 1
@power 100
fn bump x ulong to ulong
  put g 0 x
  ret get g 0
end
fn main to int
  ret int bump ulong 1
end
EOF
  { printf '@ng front-ir\n'; cat "$TMP/v2_impure.om"; } | "$NG" > "$TMP/v2_impure.oir"
  "$NGCHECK" < "$TMP/v2_impure.oir" >/dev/null
  python3 -c '
import sys
d = bytearray(open(sys.argv[1], "rb").read())
idx = d.index(b"\x00\x00\x00\x00" + (0).to_bytes(8,"little") + (0).to_bytes(8,"little") + (100).to_bytes(8,"little"))
d[idx] = 1 # forge purity_flag=1 on mutating function
open(sys.argv[2], "wb").write(d)
' "$TMP/v2_impure.oir" "$TMP/v2_forged_pure.oir"
  set +e; "$PROC" ir-canon "$TMP/v2_forged_pure.oir" >/dev/null 2>&1; rc=$?; set -e
  [ "$rc" -eq 4 ] || { echo "FAIL v2 forged @pure rc=$rc" >&2; exit 1; }

  # Negative control 5c: unhandled opcodes in ir-lift (host=110, alloca=50) fail closed (rc=4, zero output file)
  cat > "$TMP/unsup_host.om" <<'EOF'
om2
fn main to int
  p = getpid
  ret int p
end
EOF
  { printf '@ng front-ir\n'; cat "$TMP/unsup_host.om"; } | "$NG" > "$TMP/unsup_host.oir"
  "$NGCHECK" < "$TMP/unsup_host.oir" >/dev/null
  rm -f "$TMP/UnsupHost.lean"
  set +e; "$PROC" ir-lift "$TMP/unsup_host.oir" "$TMP/UnsupHost.lean" 2>"$TMP/unsup.err"; rc=$?; set -e
  [ "$rc" -eq 4 ] || { echo "FAIL unsup host ir-lift rc=$rc" >&2; exit 1; }
  grep -q "IR_LIFT_UNSUPPORTED op=110" "$TMP/unsup.err" || { echo "FAIL missing host unsup diagnostic" >&2; exit 1; }
  [ ! -e "$TMP/UnsupHost.lean" ] || { echo "FAIL incomplete lean written on host unsup error" >&2; exit 1; }

  cat > "$TMP/unsup_alloca.om" <<'EOF'
om2
fn main to int
  p = new uchar 8 0
  ret int get p 0
end
EOF
  { printf '@ng front-ir\n'; cat "$TMP/unsup_alloca.om"; } | "$NG" > "$TMP/unsup_alloca.oir"
  "$NGCHECK" < "$TMP/unsup_alloca.oir" >/dev/null
  rm -f "$TMP/UnsupAlloca.lean"
  set +e; "$PROC" ir-lift "$TMP/unsup_alloca.oir" "$TMP/UnsupAlloca.lean" 2>"$TMP/unsup2.err"; rc=$?; set -e
  [ "$rc" -eq 4 ] || { echo "FAIL unsup alloca ir-lift rc=$rc" >&2; exit 1; }
  grep -q "IR_LIFT_UNSUPPORTED op=50" "$TMP/unsup2.err" || { echo "FAIL missing alloca unsup diagnostic" >&2; exit 1; }
  [ ! -e "$TMP/UnsupAlloca.lean" ] || { echo "FAIL incomplete lean written on alloca unsup error" >&2; exit 1; }

  # Also test pure unhandled opcode (fsqrt=26 in lf_emit_pure_op) via valid ngcheck module
  python3 -c '
import sys, struct
hdr = b"OSC1IR\x00\x09omega.ng.ir.v1\x00\x00"
types = struct.pack("<I", 0)
globs = struct.pack("<I", 0)
fns = struct.pack("<I", 2)
fn0 = struct.pack("<BBIIII", 0, 0, 1, 14, 14, 1) + struct.pack("<II", 0, 2) + struct.pack("<BII", 26, 14, 1) + struct.pack("<BIII", 63, 0, 0, 2)
fn1 = struct.pack("<BBIII", 2, 0, 0, 8, 1) + struct.pack("<II", 0, 2) + struct.pack("<BIQ", 1, 8, 0) + struct.pack("<BIII", 63, 0, 0, 1)
open(sys.argv[1], "wb").write(hdr + types + globs + fns + fn0 + fn1)
' "$TMP/unsup_pure26.oir"
  "$NGCHECK" < "$TMP/unsup_pure26.oir" >/dev/null
  rm -f "$TMP/UnsupPure.lean"
  set +e; "$PROC" ir-lift "$TMP/unsup_pure26.oir" "$TMP/UnsupPure.lean" 2>"$TMP/unsup3.err"; rc=$?; set -e
  [ "$rc" -eq 4 ] || { echo "FAIL unsup pure26 ir-lift rc=$rc" >&2; exit 1; }
  grep -q "IR_LIFT_UNSUPPORTED op=26" "$TMP/unsup3.err" || { echo "FAIL missing pure26 unsup diagnostic" >&2; exit 1; }
  [ ! -e "$TMP/UnsupPure.lean" ] || { echo "FAIL incomplete lean written on pure26 unsup error" >&2; exit 1; }
  echo "PASS proc/osc1ir_v2_contracts_and_failclosed_lift"
fi

echo "ALL OMEGA-PROC STAGE 1 TESTS PASS"
