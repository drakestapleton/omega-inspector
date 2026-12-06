#!/bin/sh
set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
BUILD_DIR="$ROOT/build"
FIX_DIR="$ROOT/tests/fixtures"
UNIT_DIR="$ROOT/tests/unit"
TMP_DIR="$BUILD_DIR/unit_tmp"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

BIN="$BUILD_DIR/omega-inspector"
if [ ! -x "$BIN" ]; then
  echo "FAIL: missing $BIN (run build.sh first)" >&2
  exit 1
fi

if [ "$(uname -s)" = "Darwin" ]; then
  SZ="$(stat -f%z "$BIN")"
else
  SZ="$(stat -c%s "$BIN")"
fi
if [ "$SZ" -ge 204800 ]; then
  echo "FAIL: binary size $SZ >= 204800" >&2
  exit 1
fi
echo "PASS binary_size=$SZ (< 204800)"

# 1. Pure-OM unit test binaries
for t in test_codec_ingest test_poset_bisect test_pnp_zeon_scan test_capsule; do
  sh "$ROOT/build.sh" test-unit "$UNIT_DIR/$t.om" "$TMP_DIR/$t" >/dev/null
  "$TMP_DIR/$t"
  echo "PASS unit/$t"
done

# 2. --self-test, help, --version, ui M1 rc=2
"$BIN" --self-test >/dev/null
echo "PASS cli/--self-test"
"$BIN" --version | grep -q "omega-inspector 1.0.0"
echo "PASS cli/--version"
"$BIN" help | grep -q "omega-inspector"
echo "PASS cli/help"

set +e
"$BIN" ui --bind 999.999.999.999 >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || { echo "FAIL ui invalid bind rc=$rc (expected 2)"; exit 1; }
echo "PASS cli/ui_invalid_bind_rc2"

# 3. Empty stdin -> rc=2, missing file -> rc=3
set +e
"$BIN" inspect - </dev/null >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || { echo "FAIL empty stdin rc=$rc"; exit 1; }
set +e
"$BIN" inspect "$TMP_DIR/nonexistent.bin" >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 3 ] || { echo "FAIL missing file rc=$rc"; exit 1; }
echo "PASS cli/empty_and_missing_io"

# 4. OMTR01 demos + 1-byte tamper rc=4
"$BIN" --gen-demo coupled | "$BIN" inspect - --json | grep -q '"verdict":"COUPLED_BUG"'
"$BIN" --gen-demo ramp | "$BIN" inspect - --json | grep -q '"blowup_permille":0'
"$BIN" --gen-demo drop | "$BIN" inspect - --json | grep -q '"drops":8'
"$BIN" --gen-demo retry | "$BIN" inspect - --json | grep -q '"cause":3'
"$BIN" --gen-demo mdc | "$BIN" inspect - --json | grep -q '"mdc_found":1'

set +e
"$BIN" --gen-demo cycle | "$BIN" inspect - >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 4 ] || { echo "FAIL cycle rc=$rc"; exit 1; }

set +e
"$BIN" --gen-demo hall | "$BIN" inspect - --strict >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 6 ] || { echo "FAIL hall strict rc=$rc"; exit 1; }

"$BIN" --gen-demo coupled > "$TMP_DIR/coupled.omtr"
python3 -c 'import sys; d=bytearray(open(sys.argv[1],"rb").read()); d[30]^=1; open(sys.argv[2],"wb").write(d)' "$TMP_DIR/coupled.omtr" "$TMP_DIR/coupled_bad.omtr"
set +e
"$BIN" inspect "$TMP_DIR/coupled_bad.omtr" >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 4 ] || { echo "FAIL omtr01 tamper rc=$rc"; exit 1; }
echo "PASS cli/omtr01_7modes_and_tamper"

# 5. .omch6, Bell Mode-3, Clock-free bin, OMINSP01 binary stdio roundtrip + tamper
"$BIN" --gen-demo mrmoe > "$TMP_DIR/demo.omch6"
"$BIN" inspect "$TMP_DIR/demo.omch6" --json | grep -q '"format":"omch6"'
python3 -c 'import sys; d=bytearray(open(sys.argv[1],"rb").read()); d[80]^=1; open(sys.argv[2],"wb").write(d)' "$TMP_DIR/demo.omch6" "$TMP_DIR/bad.omch6"
set +e
"$BIN" inspect "$TMP_DIR/bad.omch6" >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 4 ] || { echo "FAIL omch6 tamper rc=$rc"; exit 1; }

"$BIN" --gen-demo bell | "$BIN" inspect - --json | grep -q '"format":"bell_m3"'
"$BIN" --gen-demo clockfree | "$BIN" inspect - --json | grep -q '"format":"clk_bin"'

"$BIN" --gen-demo pnp --binary > "$TMP_DIR/pnp.ominsp"
"$BIN" inspect "$TMP_DIR/pnp.ominsp" --json | grep -q '"witt_ghost":1'
python3 -c 'import sys; d=bytearray(open(sys.argv[1],"rb").read()); d[33]^=1; open(sys.argv[2],"wb").write(d)' "$TMP_DIR/pnp.ominsp" "$TMP_DIR/bad.ominsp"
set +e
"$BIN" inspect "$TMP_DIR/bad.ominsp" >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 4 ] || { echo "FAIL ominsp01 tamper rc=$rc"; exit 1; }
echo "PASS cli/omch6_bell_clk_ominsp01"

# 6. Plain-text fixtures: JSONL, skew bad, HTTP, TSV (<16 vs >=16), CNF (2-SAT SAT/UNSAT, 3-CNF Witt)
"$BIN" inspect "$FIX_DIR/sample_events.jsonl" --json | grep -q '"skew_lo":-45'
"$BIN" inspect "$FIX_DIR/sample_events.jsonl" --json | grep -q '"skew_hi":-41'
set +e
"$BIN" inspect "$FIX_DIR/sample_skew_bad.jsonl" >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 4 ] || { echo "FAIL skew_bad rc=$rc"; exit 1; }

"$BIN" inspect "$FIX_DIR/sample_http.log" --json | grep -q '"format":"http"'
"$BIN" inspect "$FIX_DIR/sample_trace_rows.tsv" --json | grep -q '"events":20'
set +e
printf '0 0 0 0\n0 0 1 1\n' | "$BIN" inspect - >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || { echo "FAIL short tsv rc=$rc"; exit 1; }

"$BIN" inspect "$FIX_DIR/sample_2sat_sat.cnf" --json | grep -q '"sat":true'
set +e
"$BIN" inspect "$FIX_DIR/sample_2sat_unsat.cnf" --strict >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 6 ] || { echo "FAIL 2sat_unsat strict rc=$rc"; exit 1; }
"$BIN" inspect "$FIX_DIR/sample_3cnf_witt.cnf" --json | grep -q '"witt_ghost":1'
echo "PASS cli/text_fixtures"

# 7. Static .om scan + bisect + 672B OMSC01 capsule verification + 1-bit witness tamper rc=61
"$BIN" scan "$FIX_DIR/sample_clean.om" --strict | grep -q '"verdict":"CLEAN"'
set +e
"$BIN" scan "$FIX_DIR/sample_retry_trap.om" --strict > "$TMP_DIR/scan_bad.json"
rc=$?
set -e
[ "$rc" -eq 5 ] || { echo "FAIL scan_retry_trap strict rc=$rc"; exit 1; }
grep -q '"zeon_retry_trap":1' "$TMP_DIR/scan_bad.json"
grep -q '"decl_after_fn":1' "$TMP_DIR/scan_bad.json"
grep -q '"nested_new":1' "$TMP_DIR/scan_bad.json"
grep -q '"param_over6":1' "$TMP_DIR/scan_bad.json"

"$BIN" --gen-demo poset | "$BIN" bisect - --capsule-out "$TMP_DIR/bisect.omp" --json | grep -q '"shannon_trap_avoided":true'
[ "$(wc -c < "$TMP_DIR/bisect.omp")" -eq 672 ]
"$BIN" verify-capsule "$TMP_DIR/bisect.omp" | grep -q '"verdict":"PASS"'
python3 -c 'import sys; d=bytearray(open(sys.argv[1],"rb").read()); d[192]^=1; open(sys.argv[2],"wb").write(d)' "$TMP_DIR/bisect.omp" "$TMP_DIR/bisect_tamper.omp"
set +e
"$BIN" verify-capsule "$TMP_DIR/bisect_tamper.omp" >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 61 ] || { echo "FAIL capsule 1-bit witness tamper rc=$rc"; exit 1; }
echo "PASS cli/scan_bisect_capsule"

# 8. M1 Iteration 2 Regressions (long lines, verdicts, poset oracle, CNF reject, >=64 args, indirect retry, routing)
python3 -c 'import sys; sys.stdout.write("{\"req_id\":1,\"pad\":\"" + "a"*2500 + "\"}\n")' | "$BIN" inspect - --json | grep -q '"nodes":1'
python3 -c 'import sys; sys.stdout.write("note " + "a"*2500 + "\nfn main to int\nret 0\nend\n")' | "$BIN" scan - --json | grep -q '"verdict":"CLEAN"'

set +e
python3 -c 'import sys; sys.stdout.write("a"*5000 + "\n")' | "$BIN" inspect - >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || { echo "FAIL 5000-byte unknown line rc=$rc"; exit 1; }

printf '{"req_id":999999999999999999999999999999}\n' | "$BIN" inspect - --json | grep -q '"nodes":1'

set +e
printf '{"req_id":1,"parent":2}\n{"req_id":2,"parent":1}\n' | "$BIN" inspect - --json > "$TMP_DIR/jcyc.json"
rc=$?
set -e
[ "$rc" -eq 4 ] || { echo "FAIL jsonl cycle rc=$rc"; exit 1; }
grep -q '"verdict":"DEADLOCK_CYCLE"' "$TMP_DIR/jcyc.json"

set +e
printf 'GET /a req_id=1 t_lo=20 t_hi=10\n' | "$BIN" inspect - --json > "$TMP_DIR/hskew.json"
rc=$?
set -e
[ "$rc" -eq 4 ] || { echo "FAIL http skew rc=$rc"; exit 1; }
grep -q '"verdict":"SKEW_CONFLICT"' "$TMP_DIR/hskew.json"

set +e
printf 'GET /a req_id=1 parent=2\nGET /b req_id=2 parent=1\n' | "$BIN" inspect - --json > "$TMP_DIR/hcyc.json"
rc=$?
set -e
[ "$rc" -eq 4 ] || { echo "FAIL http cycle rc=$rc"; exit 1; }
grep -q '"verdict":"DEADLOCK_CYCLE"' "$TMP_DIR/hcyc.json"

printf '{"req_id":0}\n{"req_id":1}\n{"req_id":2}\n' | "$BIN" bisect - --json | grep -q '"minimax_depth":3'
printf '{"req_id":0}\n{"req_id":1}\n{"req_id":2}\n{"req_id":3}\n' | "$BIN" bisect - --json | grep -q '"minimax_depth":5'
printf '{"req_id":0}\n{"req_id":1}\n{"req_id":2}\n{"req_id":3}\n{"req_id":4}\n' | "$BIN" bisect - --json | grep -q '"minimax_depth":7'
printf '{"req_id":0}\n{"req_id":1,"parent":0}\n{"req_id":2,"parent":0}\n{"req_id":3,"parent":1}\n{"req_id":3,"parent":2}\n' | "$BIN" bisect - --json > "$TMP_DIR/diam.json"
grep -q '"c_lt":1,"c_gt":1,"minimax_depth":1,"best_split":1' "$TMP_DIR/diam.json"
printf '{"req_id":0}\n{"req_id":1,"parent":0}\n{"req_id":2}\n{"req_id":3,"parent":2}\n' | "$BIN" bisect - --json > "$TMP_DIR/two2.json"
grep -q '"c_lt":3,"c_gt":3,"minimax_depth":3,"best_split":3' "$TMP_DIR/two2.json"
printf '{"req_id":0}\n{"req_id":1,"parent":0}\n{"req_id":2}\n{"req_id":3,"parent":0}\n{"req_id":3,"parent":1}\n{"req_id":3,"parent":2}\n{"req_id":4}\n' | "$BIN" bisect - --json | grep -q '"minimax_depth":4'

# Build 4-req OMTR01 trace with arm-B cross-request parent edge (parb=hopa) -> n=4, linear_extensions=3
python3 -c '
import struct, sys
def tr_mix64(acc, b):
    x = acc ^ b
    lo = x & 0x7fffffff
    hi = x >> 31
    return ((lo * 2654435761) ^ (hi ^ 11400714819323198485)) & 0xffffffffffffffff
recs = [
    (0, 10, 0, 1, 0, 0),
    (1, 11, 0, 1, 0, 0),
    (1, 21, 10, 65537, 0, 0),
    (2, 12, 0, 1, 0, 0),
    (2, 22, 10, 65537, 0, 0),
    (3, 13, 0, 1, 0, 0),
    (3, 23, 21, 65537, 0, 0),
]
buf = bytearray()
buf += b"OMTR01" + struct.pack("<HQIHH", 1, 5714315451691355185, len(recs), 4, 0)
for r in recs:
    buf += struct.pack("<IIIIII", *r)
acc = 1469598103934665603
for byte in buf:
    acc = tr_mix64(acc, byte)
buf += b"OMTRED" + struct.pack("<HQQ", 256, len(buf), acc)
open(sys.argv[1], "wb").write(buf)
' "$TMP_DIR/parb_trace.omtr"
"$BIN" bisect "$TMP_DIR/parb_trace.omtr" --json > "$TMP_DIR/parb_bis.json"
grep -q '"n":4,"linear_extensions":3' "$TMP_DIR/parb_bis.json"

set +e
printf 'p cnf 4 4\n1 2 3 4 0\n-1 0\n-2 0\n-3 0\n' | "$BIN" inspect - --strict >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || { echo "FAIL 4-cnf rc=$rc"; exit 1; }

set +e
printf 'p cnf 13 2\n13 1 0\n-1 0\n' | "$BIN" inspect - --strict >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || { echo "FAIL var13 cnf rc=$rc"; exit 1; }

set +e
"$BIN" inspect $(python3 -c 'print(" ".join(["--json"]*70))') "$FIX_DIR/sample_clean.om" >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || { echo "FAIL 70-args rc=$rc"; exit 1; }

set +e
printf 'fn helper to void\n  arr = new uchar 4 0\n  w = write 1 arr 0 1\nend\nfn loop to void\n  while true\n    helper\n  end\nend\n' | "$BIN" scan - --strict > "$TMP_DIR/ind_scan.json"
rc=$?
set -e
[ "$rc" -eq 5 ] || { echo "FAIL indirect retry scan rc=$rc"; exit 1; }
grep -q '"zeon_retry_trap":1' "$TMP_DIR/ind_scan.json"

printf 'note: test comment\n1 2 0\n' | "$BIN" inspect - --json | grep -q '"format":"dimacs_cnf"'

set +e
python3 -c 'import sys; sys.stdout.buffer.write(b"3" + b"\x00"*36863)' | "$BIN" inspect - >/dev/null 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || { echo "FAIL trunc bell_m3 rc=$rc"; exit 1; }

echo "PASS cli/m1_i2_regressions"

# 9. OM-2 v2 static scanner upgrade (8 params, spill_regs, pre-flight e16/e11/e9/e25)
printf 'om2\nfn ok8 a ulong b ulong c ulong d ulong e ulong f ulong g ulong h ulong to ulong\n  v0 = add a b\n  v1 = add c d\n  v2 = add e f\n  v3 = add g h\n  v4 = add v0 v1\n  v5 = add v2 v3\n  v6 = add v4 v5\n  v7 = add v6 ulong 1\n  v8 = add v7 ulong 1\n  v9 = add v8 ulong 1\n  ret v9\nend\n' | "$BIN" scan - --strict --json > "$TMP_DIR/om2_ok8.json"
grep -q '"verdict":"CLEAN"' "$TMP_DIR/om2_ok8.json"
grep -q '"reg_over":0,"spill_regs":1' "$TMP_DIR/om2_ok8.json"

set +e
printf 'om2\nfn main to int\n  open = ulong 1\n  ret 0\nend\n' | "$BIN" scan - --strict --json > "$TMP_DIR/e16.json"
rc=$?
set -e
[ "$rc" -eq 5 ] || { echo "FAIL e16 reserved rc=$rc"; exit 1; }
grep -q '"err16_syntax":1' "$TMP_DIR/e16.json"
grep -q '"code":16,"line":3,"token":"open"' "$TMP_DIR/e16.json"

set +e
printf 'om2\nfn main to int\n  x = 42\n  ret 0\nend\n' | "$BIN" scan - --strict --json > "$TMP_DIR/e11.json"
rc=$?
set -e
[ "$rc" -eq 5 ] || { echo "FAIL e11 ambig rc=$rc"; exit 1; }
grep -q '"err11_ambig":1' "$TMP_DIR/e11.json"
grep -q '"code":11,"line":3,"token":"42"' "$TMP_DIR/e11.json"

set +e
printf 'om2\nfn f9 a view uchar * b view uchar * c view uchar * d ulong e ulong f ulong to ulong\n  ret d\nend\n' | "$BIN" scan - --strict --json > "$TMP_DIR/e9.json"
rc=$?
set -e
[ "$rc" -eq 5 ] || { echo "FAIL e9 om2 9-slot rc=$rc"; exit 1; }
grep -q '"err9_params":1' "$TMP_DIR/e9.json"
grep -q '"code":9,"line":2,"token":"f"' "$TMP_DIR/e9.json"

set +e
printf 'target a64macos\nom2\nfn main to int\n  p = fork\n  ret 0\nend\n' | "$BIN" scan - --strict --json > "$TMP_DIR/e25.json"
rc=$?
set -e
[ "$rc" -eq 5 ] || { echo "FAIL e25 macos rc=$rc"; exit 1; }
grep -q '"err25_target":1' "$TMP_DIR/e25.json"
grep -q '"code":25,"line":4,"token":"fork"' "$TMP_DIR/e25.json"

printf 'target a64macos\nom2\nfn main to int\n  t = realns\n  x = 3.14f64\n  ret 0\nend\n' | "$BIN" scan - --strict --json | grep -q '"verdict":"CLEAN"'
echo "PASS cli/om2_v2_preflight_scanner"
echo "ALL UNIT AND CLI SMOKE TESTS PASS"
