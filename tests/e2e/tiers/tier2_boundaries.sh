#!/usr/bin/env bash
# Tier 2: Boundary, Corner & Negative-Control Tests (>= 5 per feature F1-F16, >= 80 tests total).

run_tier2_for_target() {
  local target="$1"
  local fix="$E2E_FIXTURE_DIR"
  local work="$E2E_WORK_DIR"
  local repo="$E2E_REPO_ROOT"

  e2e_log "=== Tier 2 Boundary & Negative Controls ($target) ==="

  # --- F1: Repo, CLI Usage & Binary Boundary Tests (5 tests) ---
  e2e_assert_rc_match "F1_B1_${target}_unknown_subcommand_rc2" 2 "." "$target" no_such_subcommand_xyz
  e2e_assert_rc_match "F1_B2_${target}_missing_file_rc3" 3 "." "$target" inspect "$fix/does_not_exist_999.omtr"
  e2e_assert_rc_match "F1_B3_${target}_empty_input_rc2" 2 "." "$target" inspect "$fix/text/empty.txt"
  e2e_assert_rc_match "F1_B4_${target}_unknown_engine_rc2" 2 "." "$target" inspect "$fix/text/cnf_sat_2sat.cnf" --engine invalid_eng
  e2e_assert_rc_match "F1_B5_${target}_unknown_demo_rc2" 2 "." "$target" --gen-demo 99

  # --- F2: Dual-World Auto-Detecting Ingest Negative & Boundary Tests (8 tests) ---
  e2e_assert_rc_in "F2_B1_${target}_omtr_empty_0b_rc2_or_4" "2,4" "$target" inspect "$fix/omtr/empty_0b.omtr"
  e2e_assert_rc_match "F2_B2_${target}_omtr_truncated_71b_rc4" 4 "." "$target" inspect "$fix/omtr/truncated_71b.omtr"
  e2e_assert_rc_match "F2_B3_${target}_omtr_bad_magic_rc4" 4 "." "$target" inspect "$fix/omtr/bad_magic.omtr"
  e2e_assert_rc_in "F2_B4_${target}_omch6_truncated_rc2_or_4" "2,4" "$target" inspect "$fix/omch6/truncated.omch6"
  e2e_assert_rc_in "F2_B5_${target}_ominsp_truncated_rc2_or_4" "2,4" "$target" inspect "$fix/ominsp/truncated.ominsp"
  e2e_assert_rc_match "F2_B6_${target}_jsonl_malformed_rc2" 2 "." "$target" inspect "$fix/text/malformed.jsonl"
  e2e_assert_rc_match "F2_B7_${target}_tsv_short_15_rows_rc2" 2 "." "$target" inspect "$fix/text/trace_short_15.tsv"
  e2e_assert_rc_match "F2_B8_${target}_cnf_empty_comments_rc2" 2 "." "$target" inspect "$fix/text/cnf_empty_comments.cnf"

  # --- F3: Engine #11 Clock-Free Causal Controller Negative Tests (5 tests) ---
  e2e_assert_rc_match "F3_B1_${target}_p11_cyc0_cycle_rc4" 4 "." "$target" inspect "$fix/engines/p11_cyc0.bin" --engine clockfree
  e2e_assert_rc_match "F3_B2_${target}_p11_trunc_eof_rc2" 2 "." "$target" inspect "$fix/engines/p11_trunc.bin" --engine clockfree
  e2e_assert_rc_match "F3_B3_${target}_p11_skew_conflict_rc4" 4 "." "$target" inspect "$fix/engines/p11_skew_conflict.bin" --engine clockfree
  e2e_assert_stdin_rc_match "F3_B4_${target}_p11_cyc0_stdin_rc4" 4 "." "$target" "$fix/engines/p11_cyc0.bin" inspect - --engine clockfree
  e2e_assert_rc_match "F3_B5_${target}_p11_empty_rc2" 2 "." "$target" inspect "$fix/text/empty.txt" --engine clockfree

  # --- F4: Engine #12 Bell & Marginal-Shuffle Negative Tests (5 tests) ---
  e2e_assert_rc_match "F4_B1_${target}_bell_tsv_short_15_rc2" 2 "." "$target" inspect "$fix/text/trace_short_15.tsv" --engine bell
  e2e_assert_rc_match "F4_B2_${target}_bell_tsv_malformed_rc2" 2 "." "$target" inspect "$fix/text/trace_malformed.tsv" --engine bell
  e2e_assert_rc_match "F4_B3_${target}_bell_empty_rc2" 2 "." "$target" inspect "$fix/text/empty.txt" --engine bell
  e2e_assert_rc_match "F4_B4_${target}_bell_bad_omtr_mac_rc4" 4 "." "$target" inspect "$fix/omtr/bad_mac.omtr" --engine bell
  e2e_assert_rc_match "F4_B5_${target}_bell_missing_file_rc3" 3 "." "$target" inspect "$fix/no_bell_file.tsv" --engine bell

  # --- F5: Engine #13 Clock-Free Layers & MDL Negative Tests (5 tests) ---
  e2e_assert_rc_match "F5_B1_${target}_layers_empty_rc2" 2 "." "$target" inspect "$fix/text/empty.txt" --engine layers
  e2e_assert_rc_match "F5_B2_${target}_layers_cycle_jsonl_rc4" 4 "." "$target" inspect "$fix/text/causal_cycle.jsonl" --engine layers
  e2e_assert_rc_match "F5_B3_${target}_layers_malformed_jsonl_rc2" 2 "." "$target" inspect "$fix/text/malformed.jsonl" --engine layers
  e2e_assert_rc_match "F5_B4_${target}_layers_skew_conflict_rc4" 4 "." "$target" inspect "$fix/engines/p11_skew_conflict.bin" --engine layers
  e2e_assert_rc_match "F5_B5_${target}_layers_missing_file_rc3" 3 "." "$target" inspect "$fix/no_layers_file.txt" --engine layers

  # --- F6: Engine #14/#16 OMTR01 Wire & Cycle/Hall Negative Tests (7 tests) ---
  e2e_assert_rc_match "F6_B1_${target}_omtr_calib_zero_rc4" 4 "." "$target" inspect "$fix/omtr/calib_zero.omtr"
  e2e_assert_rc_match "F6_B2_${target}_omtr_rec_zero_rc4" 4 "." "$target" inspect "$fix/omtr/rec_zero.omtr"
  e2e_assert_rc_match "F6_B3_${target}_omtr_rec_2049_rc4" 4 "." "$target" inspect "$fix/omtr/rec_2049.omtr"
  e2e_assert_rc_match "F6_B4_${target}_omtr_bad_mac_rc4" 4 "." "$target" inspect "$fix/omtr/bad_mac.omtr"
  e2e_assert_rc_match "F6_B5_${target}_omtr_bad_trailer_rc4" 4 "." "$target" inspect "$fix/omtr/bad_trailer.omtr"
  e2e_assert_rc_match "F6_B6_${target}_omtr_deadlock_cycle_rc4" 4 "DEADLOCK|CYCLE|cycle" "$target" inspect "$fix/omtr/cycle.omtr"
  e2e_assert_rc_match "F6_B7_${target}_omtr_hall_unsat_rc6" 6 "HALL|hall" "$target" inspect "$fix/omtr/hall.omtr"

  # --- F7: Engine #15 MR-MoE & .omch6 Negative Tests (5 tests) ---
  e2e_assert_rc_in "F7_B1_${target}_omch6_corrupt_fnv_rc2_or_4" "2,4" "$target" inspect "$fix/omch6/corrupt_payload_1bit.omch6" --engine mrmoe
  e2e_assert_rc_in "F7_B2_${target}_omch6_bad_magic_rc2_or_4" "2,4" "$target" inspect "$fix/omch6/bad_magic.omch6" --engine mrmoe
  e2e_assert_rc_in "F7_B3_${target}_omch6_bad_dims_rc2_or_4" "2,4" "$target" inspect "$fix/omch6/bad_dims.omch6" --engine mrmoe
  e2e_assert_rc_in "F7_B4_${target}_omch6_trunc_rc2_or_4" "2,4" "$target" inspect "$fix/omch6/truncated.omch6" --engine mrmoe
  e2e_assert_rc_in "F7_B5_${target}_mrmoe_acausal_delta0_rc4_or_5" "4,5" "$target" inspect "$fix/engines/p15_mrmoe_acausal.txt" --engine mrmoe

  # --- F8: Engine #17 Poset Bisect Negative Tests (5 tests) ---
  e2e_assert_rc_match "F8_B1_${target}_poset_empty_rc2" 2 "." "$target" inspect "$fix/text/empty.txt" --engine poset
  e2e_assert_rc_match "F8_B2_${target}_poset_cycle_jsonl_rc4" 4 "." "$target" inspect "$fix/text/causal_cycle.jsonl" --engine poset
  e2e_assert_rc_match "F8_B3_${target}_poset_bisect_empty_rc2" 2 "." "$target" bisect "$fix/text/empty.txt"
  e2e_assert_rc_match "F8_B4_${target}_poset_bisect_missing_rc3" 3 "." "$target" bisect "$fix/missing_poset.txt"
  e2e_assert_rc_match "F8_B5_${target}_poset_bad_omtr_cursor_rc4" 4 "." "$target" inspect "$fix/omtr/bad_cursor.omtr"

  # --- F9: Engine #18 Witt/Zeon/2-SAT & .om Scan Negative Tests (6 tests) ---
  e2e_assert_rc_match "F9_B1_${target}_cnf_unsat_2sat_rc6" 6 "UNSAT|unsat|conflict" "$target" inspect "$fix/text/cnf_unsat_2sat.cnf" --engine pnp
  e2e_assert_rc_match "F9_B2_${target}_cnf_empty_comments_rc2" 2 "." "$target" inspect "$fix/text/cnf_empty_comments.cnf" --engine pnp
  e2e_assert_rc_match "F9_B3_${target}_cnf_invalid_huge_rc2" 2 "." "$target" inspect "$fix/text/cnf_invalid_huge.cnf" --engine pnp
  e2e_assert_rc_match "F9_B4_${target}_retry_op14_zeon_trap_rc5" 5 "." "$target" inspect "$fix/text/retry_op14.jsonl" --engine pnp
  local f9_b5_out f9_b5_rc
  f9_b5_out="$(e2e_exec_target "$target" scan "$fix/om_src/retry_digon_cycle.om" --json 2>&1)"
  f9_b5_rc=$?
  if { [ "$f9_b5_rc" -eq 0 ] || [ "$f9_b5_rc" -eq 5 ]; } && node -e "
    const d = JSON.parse(process.argv[1]);
    if (typeof d !== 'object' || d === null || typeof d.rc !== 'number' || (d.rc !== 0 && d.rc !== 5)) process.exit(1);
  " "$f9_b5_out" 2>/dev/null; then
    e2e_pass "F9_B5_${target}_scan_retry_digon_om"
  else
    e2e_fail "F9_B5_${target}_scan_retry_digon_om" "expected rc in [0,5] and JSON d.rc in {0,5}, got rc=$f9_b5_rc out=$(printf '%s' "$f9_b5_out" | head -c 160)"
  fi
  e2e_assert_rc_match "F9_B6_${target}_scan_missing_om_rc3" 3 "." "$target" scan "$fix/om_src/missing_file_999.om"

  # --- F10: OMSC01 Capsule Negative Controls rc=61..66 & Non-Mutation Gate (8 tests) ---
  e2e_assert_rc_match "F10_B1_${target}_omsc_tamper_61" 61 "." "$target" verify-capsule "$fix/omsc/tamper_61.omp"
  e2e_assert_rc_match "F10_B2_${target}_omsc_order_62" 62 "." "$target" verify-capsule "$fix/omsc/order_62.omp"
  e2e_assert_rc_match "F10_B3_${target}_omsc_no_neg_ctrl_63" 63 "." "$target" verify-capsule "$fix/omsc/no_neg_ctrl_63.omp"
  e2e_assert_rc_match "F10_B4_${target}_omsc_lean_hygiene_64" 64 "." "$target" verify-capsule "$fix/omsc/lean_hygiene_64.omp"
  e2e_assert_rc_match "F10_B5_${target}_omsc_chain_break_65" 65 "." "$target" verify-capsule "$fix/omsc/chain_break_65.omp"
  e2e_assert_rc_match "F10_B6_${target}_omsc_unsealed_pub_66" 66 "." "$target" verify-capsule "$fix/omsc/unsealed_pub_66.omp"
  e2e_assert_rc_match "F10_B7_${target}_omsc_truncated_671b_rc61" 61 "." "$target" verify-capsule "$fix/omsc/truncated_671b.omp"

  local protect_file="$work/f10_protected_${target}.om"
  cp "$fix/om_src/retry_digon_cycle.om" "$protect_file"
  local sha_prot
  sha_prot="$(e2e_sha256 "$protect_file")"
  if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    tar -C "$work" -cf - "f10_protected_${target}.om" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -"
  fi
  local b8_out b8_rc b8_pull_ok=1
  b8_out="$(e2e_exec_target "$target" bisect "$protect_file" --json 2>&1)"
  b8_rc=$?
  if [ "$b8_rc" -ne 0 ] || ! node -e "
    const d = JSON.parse(process.argv[1]);
    if (typeof d !== 'object' || d === null || d.rc !== 0) process.exit(1);
  " "$b8_out" 2>/dev/null; then
    e2e_fail "F10_B8_${target}_bisect_no_auto_apply_no_mutation" "bisect failed rc=$b8_rc out=$(printf '%s' "$b8_out" | head -c 160)"
  else
    if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
      if ! ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/f10_protected_${target}.om")" > "$protect_file"; then
        b8_pull_ok=0
        e2e_fail "F10_B8_${target}_bisect_no_auto_apply_no_mutation" "failed to pull remote file from spark"
      fi
    fi
    if [ "$b8_pull_ok" -eq 1 ]; then
      e2e_assert_sha256_eq "F10_B8_${target}_bisect_no_auto_apply_no_mutation" "$protect_file" "$sha_prot"
    fi
  fi

  # --- F11: Embedded Local HUD Negative API Tests (5 tests) ---
  run_tier2_hud_negative_checks "$target" "$fix"

  # --- F12: Omega Fleet Wire Contract Negative Tests (5 tests) ---
  e2e_assert_rc_match "F12_B1_${target}_fleet_bad_mac_rc4" 4 "." "$target" inspect "$fix/omtr/bad_mac.omtr" --json
  e2e_assert_rc_match "F12_B2_${target}_fleet_cycle_rc4" 4 "." "$target" inspect "$fix/omtr/cycle.omtr" --json
  e2e_assert_rc_match "F12_B3_${target}_fleet_hall_rc6" 6 "." "$target" inspect "$fix/omtr/hall.omtr" --json
  e2e_assert_rc_match "F12_B4_${target}_fleet_bad_ver_rc4" 4 "." "$target" inspect "$fix/omtr/bad_ver.omtr" --json
  e2e_assert_rc_match "F12_B5_${target}_fleet_trunc_71b_rc4" 4 "." "$target" inspect "$fix/omtr/truncated_71b.omtr" --json

  # --- F13: Hop Wire Contract Negative Tests (5 tests) ---
  e2e_assert_rc_match "F13_B1_${target}_hop_malformed_jsonl_rc2" 2 "." "$target" inspect "$fix/text/malformed.jsonl" --json
  e2e_assert_rc_match "F13_B2_${target}_hop_jsonl_cycle_rc4" 4 "." "$target" inspect "$fix/text/causal_cycle.jsonl" --json
  e2e_assert_stdin_rc_match "F13_B3_${target}_hop_empty_stdin_rc2" 2 "." "$target" "$fix/text/empty.txt" inspect - --json
  e2e_assert_rc_match "F13_B4_${target}_hop_scan_invalid_om" 0 "field|global|63|warn" "$target" scan "$fix/om_src/invalid_syntax.om" --json
  e2e_assert_rc_match "F13_B5_${target}_hop_capsule_tamper_61" 61 "." "$target" verify-capsule "$fix/omsc/tamper_61.omp"

  # --- F14: Spark omega-router Wire Contract Negative Tests (5 tests) ---
  e2e_assert_rc_match "F14_B1_${target}_router_ominsp_bad_fnv64_rc4" 4 "." "$target" inspect "$fix/ominsp/bad_fnv64.ominsp"
  e2e_assert_rc_match "F14_B2_${target}_router_ominsp_bad_mac_rc4" 4 "." "$target" inspect "$fix/ominsp/bad_mac.ominsp"
  e2e_assert_rc_match "F14_B3_${target}_router_ominsp_trunc_rc4" 4 "." "$target" inspect "$fix/ominsp/truncated.ominsp"
  e2e_assert_rc_match "F14_B4_${target}_router_omtr_rec_2049_rc4" 4 "." "$target" inspect "$fix/omtr/rec_2049.omtr"
  e2e_assert_rc_in "F14_B5_${target}_router_omch6_corrupt_rc2_or_4" "2,4" "$target" inspect "$fix/omch6/corrupt_payload_1bit.omch6"

  # --- F15: Dual-Target & Write Failure Boundary Tests (5 tests) ---
  e2e_assert_rc_match "F15_B1_${target}_capsule_out_unwritable_rc3" 3 "." "$target" bisect "$fix/omtr/coupled.omtr" --capsule-out "/nonexistent_dir_xyz/out.omp"
  e2e_assert_rc_match "F15_B2_${target}_verify_missing_capsule_rc3" 3 "." "$target" verify-capsule "$fix/omsc/does_not_exist.omp"
  e2e_assert_rc_match "F15_B3_${target}_verify_empty_capsule_rc61" 61 "." "$target" verify-capsule "$fix/text/empty.txt"
  e2e_assert_rc_nonzero "F15_B4_${target}_invalid_flag_nonzero" "$target" inspect "$fix/omtr/coupled.omtr" --unknown-flag-xyz
  e2e_assert_rc_match "F15_B5_${target}_bad_cursor_omtr_rc4" 4 "." "$target" inspect "$fix/omtr/bad_cursor.omtr"

  # --- F16: Formal Proof & Release Negative Controls (5 tests) ---
  e2e_assert_rc_match "F16_B1_${target}_negctrl_s6_no_redteam_63" 63 "." "$target" verify-capsule "$fix/omsc/no_neg_ctrl_63.omp"
  e2e_assert_rc_match "F16_B2_${target}_negctrl_s8_sorry_nonzero_64" 64 "." "$target" verify-capsule "$fix/omsc/lean_hygiene_64.omp"
  e2e_assert_rc_match "F16_B3_${target}_negctrl_s7_forged_prev_65" 65 "." "$target" verify-capsule "$fix/omsc/chain_break_65.omp"
  e2e_assert_rc_match "F16_B4_${target}_negctrl_unsealed_pub_66" 66 "." "$target" verify-capsule "$fix/omsc/unsealed_pub_66.omp"
  e2e_assert_rc_match "F16_B5_${target}_negctrl_stage_skip_62" 62 "." "$target" verify-capsule "$fix/omsc/order_62.omp"
}

run_tier2_hud_negative_checks() {
  local target="$1"
  local fix="$2"
  if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    local out ssh_rc
    out="$(ssh -o ConnectTimeout=8 spark "REM_FIX=$(printf '%q' "$E2E_REMOTE_FIX_DIR") bash -s" <<'REMOTE_HUD_T2_EOF'
      port=$(node -e 'const n=require("node:net");const s=n.createServer();s.listen(0,"127.0.0.1",()=>{console.log(s.address().port);s.close();})')
      ~/omega-inspector/build/omega-inspector-linux-arm64 ui --port "$port" --bind 127.0.0.1 >/dev/null 2>&1 &
      pid=$!
      trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true' EXIT
      ready=0
      i=0
      while [ "$i" -lt 40 ]; do
        if curl -sf "http://127.0.0.1:$port/api/health" >/dev/null 2>&1; then
          ready=1
          break
        fi
        i=$((i + 1))
        sleep 0.1
      done
      if [ "$ready" -ne 1 ]; then
        echo "FAIL:STARTUP:HUD failed to listen"
        exit 1
      fi
      base="http://127.0.0.1:$port"

      c99="$(curl -s -o /dev/null -w "%{http_code}" "$base/api/preset/99")"
      if [ "$c99" = "400" ] || [ "$c99" = "404" ]; then
        echo "PASS:B1"
      else
        echo "FAIL:B1:expected 400/404 got $c99"
      fi

      cinsp="$(curl -s -X POST -H "Content-Type: text/plain" --data-binary "" "$base/api/inspect" || true)"
      if node -e 'const d=JSON.parse(process.argv[1]); if (!(d.rc !== 0 || Boolean(d.error))) process.exit(1);' "$cinsp" 2>/dev/null; then
        echo "PASS:B2"
      else
        echo "FAIL:B2:empty_inspect=$cinsp"
      fi

      tam_req="$(node -e 'const fs=require("node:fs");console.log(JSON.stringify({capsule_hex:fs.readFileSync(process.argv[1]).toString("hex")}));' "$REM_FIX/omsc/tamper_61.omp")"
      t_resp="$(curl -s -X POST -H "Content-Type: application/json" -d "$tam_req" "$base/api/verify-capsule" || true)"
      if node -e 'const d=JSON.parse(process.argv[1]); if (d.rc !== 61) process.exit(1);' "$t_resp" 2>/dev/null; then
        echo "PASS:B3"
      else
        echo "FAIL:B3:tamper_resp=$t_resp"
      fi

      bad_v="$(curl -s -X POST -H "Content-Type: application/json" -d "{not_json" "$base/api/verify-capsule" || true)"
      if node -e 'const d=JSON.parse(process.argv[1]); if (!(d.rc !== 0 || Boolean(d.error))) process.exit(1);' "$bad_v" 2>/dev/null; then
        echo "PASS:B4"
      else
        echo "FAIL:B4:bad_json_resp=$bad_v"
      fi

      c404="$(curl -s -o /dev/null -w "%{http_code}" "$base/no_such_route")"
      if [ "$c404" = "404" ]; then
        echo "PASS:B5"
      else
        echo "FAIL:B5:expected 404 got $c404"
      fi
REMOTE_HUD_T2_EOF
    2>&1)"
    ssh_rc=$?
    if [ "$ssh_rc" -ne 0 ] && ! printf '%s\n' "$out" | grep -q '^PASS:B\|^FAIL:B'; then
      e2e_fail "F11_B1_${target}_hud_neg_startup" "remote HUD startup failed (rc=$ssh_rc): $out"
      return 1
    fi
    local k name msg
    for k in 1 2 3 4 5; do
      case "$k" in
        1) name="F11_B1_${target}_hud_invalid_preset_99" ;;
        2) name="F11_B2_${target}_hud_empty_post_inspect" ;;
        3) name="F11_B3_${target}_hud_tamper_verify_capsule_61" ;;
        4) name="F11_B4_${target}_hud_malformed_verify_json" ;;
        5) name="F11_B5_${target}_hud_unknown_route_404" ;;
      esac
      if printf '%s\n' "$out" | grep -qx "PASS:B${k}"; then
        e2e_pass "$name"
      else
        msg="$(printf '%s\n' "$out" | grep -E "^FAIL:B${k}:" | head -n 1)"
        e2e_fail "$name" "${msg:-missing PASS:B${k}; out=$(printf '%s' "$out" | head -c 200)}"
      fi
    done
    return
  fi

  local port
  port="$(e2e_get_free_port)"
  local hud_pid=""
  if [ "$target" = "macos" ]; then
    "$E2E_MACOS_BIN" ui --port "$port" --bind 127.0.0.1 >/dev/null 2>&1 &
    hud_pid=$!
  else
    "$E2E_LINUX_BIN" ui --port "$port" --bind 127.0.0.1 >/dev/null 2>&1 &
    hud_pid=$!
  fi

  local ready=0
  local i=0
  while [ "$i" -lt 40 ]; do
    if curl -sf "http://127.0.0.1:$port/api/health" >/dev/null 2>&1; then
      ready=1
      break
    fi
    i=$((i + 1))
    sleep 0.1
  done
  if [ "$ready" -ne 1 ]; then
    kill "$hud_pid" 2>/dev/null || true
    wait "$hud_pid" 2>/dev/null || true
    e2e_fail "F11_B1_${target}_hud_neg_startup" "HUD failed to listen"
    return
  fi

  local base="http://127.0.0.1:$port"
  local c99
  c99="$(curl -s -o /dev/null -w '%{http_code}' "$base/api/preset/99")"
  if [ "$c99" = "400" ] || [ "$c99" = "404" ]; then
    e2e_pass "F11_B1_${target}_hud_invalid_preset_99"
  else
    e2e_fail "F11_B1_${target}_hud_invalid_preset_99" "expected 400/404 got $c99"
  fi

  local empty_resp
  empty_resp="$(curl -s -X POST -H 'Content-Type: text/plain' --data-binary '' "$base/api/inspect")"
  e2e_assert_json_expr "F11_B2_${target}_hud_empty_post_inspect" "$empty_resp" "d.rc !== 0 || Boolean(d.error)"

  local tamper_hex
  tamper_hex="$(node -e "const fs=require('node:fs');console.log(JSON.stringify({capsule_hex:fs.readFileSync(process.argv[1]).toString('hex')}))" "$fix/omsc/tamper_61.omp")"
  local t_resp
  t_resp="$(curl -s -X POST -H 'Content-Type: application/json' -d "$tamper_hex" "$base/api/verify-capsule")"
  e2e_assert_json_expr "F11_B3_${target}_hud_tamper_verify_capsule_61" "$t_resp" "d.rc === 61"

  local bad_v
  bad_v="$(curl -s -X POST -H 'Content-Type: application/json' -d '{not_json' "$base/api/verify-capsule")"
  e2e_assert_json_expr "F11_B4_${target}_hud_malformed_verify_json" "$bad_v" "d.rc !== 0 || Boolean(d.error)"

  local c404
  c404="$(curl -s -o /dev/null -w '%{http_code}' "$base/no_such_route")"
  if [ "$c404" = "404" ]; then
    e2e_pass "F11_B5_${target}_hud_unknown_route_404"
  else
    e2e_fail "F11_B5_${target}_hud_unknown_route_404" "expected 404 got $c404"
  fi

  kill "$hud_pid" 2>/dev/null || true
  wait "$hud_pid" 2>/dev/null || true
}
