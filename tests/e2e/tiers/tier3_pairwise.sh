#!/usr/bin/env bash
# Tier 3: Cross-Feature Pairwise Combinatorial Tests (>= 16 tests).

_tier3_is_json_rc0() {
  node -e "
    const d = JSON.parse(process.argv[1]);
    if (typeof d !== 'object' || d === null || d.rc !== 0) process.exit(1);
  " "$1" 2>/dev/null
}

run_tier3_for_target() {
  local target="$1"
  local fix="$E2E_FIXTURE_DIR"
  local work="$E2E_WORK_DIR"
  local sandbox_flag="--sandbox"
  if [ "$target" = "linux" ]; then
    sandbox_flag="--execpure"
  fi
  local json_ok="typeof d === 'object' && d !== null && d.rc === 0"

  e2e_log "=== Tier 3 Pairwise Combinatorial Tests ($target) ==="

  # P1: OMTR01 -> bisect -> OMSC01 -> verify-capsule rc=0 -> flip-bit -> rc=61
  local p1_cap="$work/p1_${target}.omp"
  local p1_tam="$work/p1_tam_${target}.omp"
  local p1_out p1_rc p1_vout p1_vrc
  p1_out="$(e2e_exec_target "$target" bisect "$fix/omtr/coupled.omtr" "$sandbox_flag" --capsule-out "$p1_cap" --json 2>&1)"; p1_rc=$?
  if [ "$p1_rc" -eq 0 ] && _tier3_is_json_rc0 "$p1_out"; then
    local p1_pull_ok=1
    if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
      ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/p1_${target}.omp")" > "$p1_cap" || p1_pull_ok=0
    fi
    if [ "$p1_pull_ok" -eq 1 ] && e2e_check_omsc01_file "$p1_cap"; then
      p1_vout="$(e2e_exec_target "$target" verify-capsule "$p1_cap" 2>&1)"; p1_vrc=$?
      if [ "$p1_vrc" -eq 0 ] && _tier3_is_json_rc0 "$p1_vout"; then
        node "$E2E_DIR/gen_fixtures.mjs" --flip-bit "$p1_cap" "$p1_tam" 192 1 >/dev/null
        if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
          tar -C "$work" -cf - "p1_tam_${target}.omp" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -"
        fi
        e2e_assert_cmd_json_expr "P1_${target}_omtr_bisect_capsule_1bit_tamper_61" 61 "typeof d === 'object' && d !== null && d.rc === 61" "$target" verify-capsule "$p1_tam"
      else
        e2e_fail "P1_${target}_omtr_bisect_capsule_1bit_tamper_61" "fresh capsule failed verify-capsule (rc=$p1_vrc)"
      fi
    else
      e2e_fail "P1_${target}_omtr_bisect_capsule_1bit_tamper_61" "emitted capsule missing or invalid OMSC01"
    fi
  else
    e2e_fail "P1_${target}_omtr_bisect_capsule_1bit_tamper_61" "bisect failed (rc=$p1_rc)"
  fi

  # P2: JSONL -> inspect --binary (OMINSP01) -> inspect --json roundtrip
  local p2_bin="$work/p2_${target}.ominsp"
  if e2e_exec_target "$target" inspect "$fix/text/causal_valid.jsonl" --binary > "$p2_bin" 2>/dev/null && e2e_check_ominsp01_file "$p2_bin"; then
    if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
      tar -C "$work" -cf - "p2_${target}.ominsp" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -"
    fi
    e2e_assert_cmd_json_expr "P2_${target}_jsonl_ominsp_roundtrip" 0 "$json_ok" "$target" inspect "$p2_bin" --json
  else
    e2e_fail "P2_${target}_jsonl_ominsp_roundtrip" "binary emit failed or invalid OMINSP01"
  fi

  # P3: DIMACS CNF -> inspect --binary (OMINSP01) -> inspect --json roundtrip
  local p3_bin="$work/p3_${target}.ominsp"
  if e2e_exec_target "$target" inspect "$fix/text/cnf_sat_2sat.cnf" --binary > "$p3_bin" 2>/dev/null && e2e_check_ominsp01_file "$p3_bin"; then
    if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
      tar -C "$work" -cf - "p3_${target}.ominsp" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -"
    fi
    e2e_assert_cmd_json_expr "P3_${target}_cnf_ominsp_roundtrip" 0 "$json_ok" "$target" inspect "$p3_bin" --json
  else
    e2e_fail "P3_${target}_cnf_ominsp_roundtrip" "binary emit failed or invalid OMINSP01"
  fi

  # P4: .om scan -> bisect -> OMSC01 capsule -> verify-capsule
  local p4_cap="$work/p4_${target}.omp"
  local p4_sout p4_bout p4_src p4_brc p4_pull_ok=1
  p4_sout="$(e2e_exec_target "$target" scan "$fix/om_src/clean_under12.om" --json 2>&1)"; p4_src=$?
  p4_bout="$(e2e_exec_target "$target" bisect "$fix/om_src/clean_under12.om" "$sandbox_flag" --capsule-out "$p4_cap" --json 2>&1)"; p4_brc=$?
  if [ "$p4_src" -eq 0 ] && _tier3_is_json_rc0 "$p4_sout" && [ "$p4_brc" -eq 0 ] && _tier3_is_json_rc0 "$p4_bout"; then
    if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
      ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/p4_${target}.omp")" > "$p4_cap" || p4_pull_ok=0
    fi
    if [ "$p4_pull_ok" -eq 1 ] && e2e_check_omsc01_file "$p4_cap"; then
      e2e_assert_cmd_json_expr "P4_${target}_om_scan_bisect_capsule" 0 "$json_ok" "$target" verify-capsule "$p4_cap"
    else
      e2e_fail "P4_${target}_om_scan_bisect_capsule" "emitted capsule missing or invalid OMSC01"
    fi
  else
    e2e_fail "P4_${target}_om_scan_bisect_capsule" "scan (rc=$p4_src) or bisect (rc=$p4_brc) failed"
  fi

  # P5: .omch6 + MR-MoE -> bisect -> verify-capsule
  local p5_cap="$work/p5_${target}.omp"
  local p5_iout p5_bout p5_irc p5_brc p5_pull_ok=1
  p5_iout="$(e2e_exec_target "$target" inspect "$fix/omch6/valid_v2_d64_g16.omch6" --engine mrmoe --json 2>&1)"; p5_irc=$?
  p5_bout="$(e2e_exec_target "$target" bisect "$fix/omch6/valid_v2_d64_g16.omch6" "$sandbox_flag" --capsule-out "$p5_cap" --json 2>&1)"; p5_brc=$?
  if [ "$p5_irc" -eq 0 ] && _tier3_is_json_rc0 "$p5_iout" && [ "$p5_brc" -eq 0 ] && _tier3_is_json_rc0 "$p5_bout"; then
    if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
      ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/p5_${target}.omp")" > "$p5_cap" || p5_pull_ok=0
    fi
    if [ "$p5_pull_ok" -eq 1 ] && e2e_check_omsc01_file "$p5_cap"; then
      e2e_assert_cmd_json_expr "P5_${target}_omch6_mrmoe_bisect_capsule" 0 "$json_ok" "$target" verify-capsule "$p5_cap"
    else
      e2e_fail "P5_${target}_omch6_mrmoe_bisect_capsule" "emitted capsule missing or invalid OMSC01"
    fi
  else
    e2e_fail "P5_${target}_omch6_mrmoe_bisect_capsule" "omch6 inspect (rc=$p5_irc) or bisect (rc=$p5_brc) failed"
  fi

  # P6: Paper #17 G_5* poset -> bisect -> OMSC01 -> tamper rc=61
  local p6_cap="$work/p6_${target}.omp"
  local p6_tam="$work/p6_tam_${target}.omp"
  local p6_out p6_rc p6_pull_ok=1
  p6_out="$(e2e_exec_target "$target" bisect "$fix/engines/p17_g5_star.txt" "$sandbox_flag" --capsule-out "$p6_cap" --json 2>&1)"; p6_rc=$?
  if [ "$p6_rc" -eq 0 ] && _tier3_is_json_rc0 "$p6_out"; then
    if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
      ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/p6_${target}.omp")" > "$p6_cap" || p6_pull_ok=0
    fi
    if [ "$p6_pull_ok" -eq 1 ] && e2e_check_omsc01_file "$p6_cap"; then
      node "$E2E_DIR/gen_fixtures.mjs" --flip-bit "$p6_cap" "$p6_tam" 256 1 >/dev/null
      if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
        tar -C "$work" -cf - "p6_tam_${target}.omp" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -"
      fi
      e2e_assert_cmd_json_expr "P6_${target}_poset_g5_bisect_tamper_61" 61 "typeof d === 'object' && d !== null && d.rc === 61" "$target" verify-capsule "$p6_tam"
    else
      e2e_fail "P6_${target}_poset_g5_bisect_tamper_61" "emitted capsule missing or invalid OMSC01"
    fi
  else
    e2e_fail "P6_${target}_poset_g5_bisect_tamper_61" "poset bisect failed (rc=$p6_rc)"
  fi

  # P7: Paper #11 POS0 -> clockfree --binary -> inspect roundtrip
  local p7_bin="$work/p7_${target}.ominsp"
  if e2e_exec_target "$target" inspect "$fix/engines/p11_pos0.bin" --engine clockfree --binary > "$p7_bin" 2>/dev/null && e2e_check_ominsp01_file "$p7_bin"; then
    if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
      tar -C "$work" -cf - "p7_${target}.ominsp" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -"
    fi
    e2e_assert_cmd_json_expr "P7_${target}_p11_clockfree_binary_roundtrip" 0 "$json_ok" "$target" inspect "$p7_bin" --json
  else
    e2e_fail "P7_${target}_p11_clockfree_binary_roundtrip" "p11 binary emit failed or invalid OMINSP01"
  fi

  # P8: TSV -> Bell engine -> bisect capsule -> verify
  local p8_cap="$work/p8_${target}.omp"
  local p8_iout p8_bout p8_irc p8_brc p8_pull_ok=1
  p8_iout="$(e2e_exec_target "$target" inspect "$fix/text/trace_valid_20.tsv" --engine bell --json 2>&1)"; p8_irc=$?
  p8_bout="$(e2e_exec_target "$target" bisect "$fix/text/trace_valid_20.tsv" "$sandbox_flag" --capsule-out "$p8_cap" --json 2>&1)"; p8_brc=$?
  if [ "$p8_irc" -eq 0 ] && _tier3_is_json_rc0 "$p8_iout" && [ "$p8_brc" -eq 0 ] && _tier3_is_json_rc0 "$p8_bout"; then
    if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
      ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/p8_${target}.omp")" > "$p8_cap" || p8_pull_ok=0
    fi
    if [ "$p8_pull_ok" -eq 1 ] && e2e_check_omsc01_file "$p8_cap"; then
      e2e_assert_cmd_json_expr "P8_${target}_tsv_bell_bisect_capsule" 0 "$json_ok" "$target" verify-capsule "$p8_cap"
    else
      e2e_fail "P8_${target}_tsv_bell_bisect_capsule" "emitted capsule missing or invalid OMSC01"
    fi
  else
    e2e_fail "P8_${target}_tsv_bell_bisect_capsule" "tsv bell inspect (rc=$p8_irc) or bisect (rc=$p8_brc) failed"
  fi

  # P9: Paper #13 Layers -> --binary -> inspect roundtrip
  local p9_bin="$work/p9_${target}.ominsp"
  if e2e_exec_target "$target" inspect "$fix/engines/p13_layers_mdl.txt" --engine layers --binary > "$p9_bin" 2>/dev/null && e2e_check_ominsp01_file "$p9_bin"; then
    if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
      tar -C "$work" -cf - "p9_${target}.ominsp" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -"
    fi
    e2e_assert_cmd_json_expr "P9_${target}_layers_mdl_binary_roundtrip" 0 "$json_ok" "$target" inspect "$p9_bin" --json
  else
    e2e_fail "P9_${target}_layers_mdl_binary_roundtrip" "layers binary emit failed or invalid OMINSP01"
  fi

  # P10: drop.omtr + mdc.omtr bisect non-mutation pair
  local p10_copy="$work/p10_drop_${target}.omtr"
  cp "$fix/omtr/drop.omtr" "$p10_copy"
  local p10_sha
  p10_sha="$(e2e_sha256 "$p10_copy")"
  if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    tar -C "$work" -cf - "p10_drop_${target}.omtr" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -"
  fi
  local p10_out p10_rc p10_pull_ok=1
  p10_out="$(e2e_exec_target "$target" bisect "$p10_copy" "$sandbox_flag" --json 2>&1)"; p10_rc=$?
  if [ "$p10_rc" -ne 0 ] || ! _tier3_is_json_rc0 "$p10_out"; then
    e2e_fail "P10_${target}_drop_bisect_non_mutation" "bisect failed (rc=$p10_rc)"
  else
    if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
      if ! ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/p10_drop_${target}.omtr")" > "$p10_copy"; then
        p10_pull_ok=0
        e2e_fail "P10_${target}_drop_bisect_non_mutation" "failed to pull remote file from spark"
      fi
    fi
    if [ "$p10_pull_ok" -eq 1 ]; then
      e2e_assert_sha256_eq "P10_${target}_drop_bisect_non_mutation" "$p10_copy" "$p10_sha"
    fi
  fi

  # P11: Hall UNSAT (OMTR01) & 2-SAT UNSAT (CNF) exit code parity (rc=6)
  local rc_hall rc_cnf
  e2e_exec_target "$target" inspect "$fix/omtr/hall.omtr" --json >/dev/null 2>&1; rc_hall=$?
  e2e_exec_target "$target" inspect "$fix/text/cnf_unsat_2sat.cnf" --json >/dev/null 2>&1; rc_cnf=$?
  if [ "$rc_hall" -eq 6 ] && [ "$rc_cnf" -eq 6 ]; then
    e2e_pass "P11_${target}_hall_and_2sat_unsat_rc6_parity"
  else
    e2e_fail "P11_${target}_hall_and_2sat_unsat_rc6_parity" "rc_hall=$rc_hall rc_cnf=$rc_cnf"
  fi

  # P12: OMTR01 cycle & P11 CYC0 closed-loop refusal parity (rc=4)
  local rc_omtr_c rc_p11_c
  e2e_exec_target "$target" inspect "$fix/omtr/cycle.omtr" --json >/dev/null 2>&1; rc_omtr_c=$?
  e2e_exec_target "$target" inspect "$fix/engines/p11_cyc0.bin" --engine clockfree --json >/dev/null 2>&1; rc_p11_c=$?
  if [ "$rc_omtr_c" -eq 4 ] && [ "$rc_p11_c" -eq 4 ]; then
    e2e_pass "P12_${target}_omtr_and_p11_cycle_rc4_parity"
  else
    e2e_fail "P12_${target}_omtr_and_p11_cycle_rc4_parity" "rc_omtr_c=$rc_omtr_c rc_p11_c=$rc_p11_c"
  fi

  # P13: .om scan Witt blindspot + 3-CNF Witt kernel pair
  local p13_sout p13_iout p13_src p13_irc
  p13_sout="$(e2e_exec_target "$target" scan "$fix/om_src/witt_blindspot.om" --json 2>&1)"; p13_src=$?
  p13_iout="$(e2e_exec_target "$target" inspect "$fix/text/cnf_3cnf_witt.cnf" --engine pnp --json 2>&1)"; p13_irc=$?
  if [ "$p13_src" -eq 0 ] && _tier3_is_json_rc0 "$p13_sout" && [ "$p13_irc" -eq 0 ] && _tier3_is_json_rc0 "$p13_iout"; then
    e2e_pass "P13_${target}_witt_om_scan_plus_3cnf"
  else
    e2e_fail "P13_${target}_witt_om_scan_plus_3cnf" "witt pair failed (scan_rc=$p13_src inspect_rc=$p13_irc)"
  fi

  # P14: Register-pressure differential (clean_under12 vs reg_pressure_12plus)
  local s_clean s_heavy rc_clean rc_heavy
  s_clean="$(e2e_exec_target "$target" scan "$fix/om_src/clean_under12.om" --json 2>&1)"; rc_clean=$?
  s_heavy="$(e2e_exec_target "$target" scan "$fix/om_src/reg_pressure_12plus.om" --json 2>&1)"; rc_heavy=$?
  if [ "$rc_clean" -eq 0 ] && [ "$rc_heavy" -eq 0 ] && _tier3_is_json_rc0 "$s_clean" && _tier3_is_json_rc0 "$s_heavy" && [ "$s_clean" != "$s_heavy" ]; then
    e2e_pass "P14_${target}_scan_register_pressure_differential"
  else
    e2e_fail "P14_${target}_scan_register_pressure_differential" "clean and heavy scans failed or did not differ"
  fi

  # P15: OMSC01 inspect auto-detect + verify-capsule parity
  local o_insp_cap o_ver_cap rc_insp_cap rc_ver_cap
  o_insp_cap="$(e2e_exec_target "$target" inspect "$fix/omsc/valid.omp" --json 2>&1)"; rc_insp_cap=$?
  o_ver_cap="$(e2e_exec_target "$target" verify-capsule "$fix/omsc/valid.omp" 2>&1)"; rc_ver_cap=$?
  if [ "$rc_insp_cap" -eq 0 ] && [ "$rc_ver_cap" -eq 0 ] && _tier3_is_json_rc0 "$o_insp_cap" && _tier3_is_json_rc0 "$o_ver_cap"; then
    e2e_pass "P15_${target}_omsc_inspect_and_verify_parity"
  else
    e2e_fail "P15_${target}_omsc_inspect_and_verify_parity" "rc_insp=$rc_insp_cap rc_ver=$rc_ver_cap"
  fi

  # P16: OMINSP01-wrapped OMTR01 vs raw OMTR01 parity
  local o_wrap o_raw rc_wrap rc_raw
  o_wrap="$(e2e_exec_target "$target" inspect "$fix/ominsp/wrap_omtr_coupled.ominsp" --json 2>&1)"; rc_wrap=$?
  o_raw="$(e2e_exec_target "$target" inspect "$fix/omtr/coupled.omtr" --json 2>&1)"; rc_raw=$?
  if [ "$rc_wrap" -eq 0 ] && [ "$rc_raw" -eq 0 ] && node -e "
    const a = JSON.parse(process.argv[1]);
    const b = JSON.parse(process.argv[2]);
    if (typeof a.rc !== 'number' || typeof b.rc !== 'number' || a.rc !== 0 || a.rc !== b.rc) process.exit(1);
  " "$o_wrap" "$o_raw" 2>/dev/null; then
    e2e_pass "P16_${target}_ominsp_omtr_wrapped_parity"
  else
    e2e_fail "P16_${target}_ominsp_omtr_wrapped_parity" "wrapped vs raw OMTR01 mismatch (rc_wrap=$rc_wrap rc_raw=$rc_raw)"
  fi

  # P17: HUD /api/inspect -> extract capsule_hex -> /api/verify-capsule -> 1-bit flip -> rc=61
  if [ "$target" = "macos" ] || e2e_is_local_linux; then
    local port hud_pid=""
    port="$(e2e_get_free_port)"
    if [ "$target" = "macos" ]; then
      "$E2E_MACOS_BIN" ui --port "$port" --bind 127.0.0.1 >/dev/null 2>&1 &
    else
      "$E2E_LINUX_BIN" ui --port "$port" --bind 127.0.0.1 >/dev/null 2>&1 &
    fi
    hud_pid=$!
    local i=0 ready=0
    while [ "$i" -lt 40 ]; do
      if curl -sf "http://127.0.0.1:$port/api/health" >/dev/null 2>&1; then ready=1; break; fi
      i=$((i + 1)); sleep 0.1
    done
    if [ "$ready" -eq 1 ]; then
      local insp_r
      insp_r="$(curl -sf -X POST -H 'Content-Type: text/plain' --data-binary "@$fix/text/cnf_sat_2sat.cnf" "http://127.0.0.1:$port/api/inspect" 2>/dev/null || true)"
      if node -e "
        const d = JSON.parse(process.argv[1]);
        if (!d.capsule_hex || d.capsule_hex.length !== 1344) process.exit(1);
      " "$insp_r" 2>/dev/null; then
        local v_ok v_tam
        v_ok="$(node -e "const d=JSON.parse(process.argv[1]);console.log(JSON.stringify({capsule_hex:d.capsule_hex}));" "$insp_r")"
        v_tam="$(node -e "
          const d=JSON.parse(process.argv[1]);
          const b=Buffer.from(d.capsule_hex,'hex');
          b[192] ^= 1;
          console.log(JSON.stringify({capsule_hex:b.toString('hex')}));
        " "$insp_r")"
        local r_ok r_tam
        r_ok="$(curl -sf -X POST -H 'Content-Type: application/json' -d "$v_ok" "http://127.0.0.1:$port/api/verify-capsule" 2>/dev/null || true)"
        r_tam="$(curl -sf -X POST -H 'Content-Type: application/json' -d "$v_tam" "http://127.0.0.1:$port/api/verify-capsule" 2>/dev/null || true)"
        if node -e "
          const a = JSON.parse(process.argv[1]);
          const b = JSON.parse(process.argv[2]);
          if (a.rc !== 0 || b.rc !== 61) process.exit(1);
        " "$r_ok" "$r_tam" 2>/dev/null; then
          e2e_pass "P17_${target}_hud_inspect_capsule_tamper_roundtrip"
        else
          e2e_fail "P17_${target}_hud_inspect_capsule_tamper_roundtrip" "verify rc mismatch: ok=$r_ok tam=$r_tam"
        fi
      else
        e2e_fail "P17_${target}_hud_inspect_capsule_tamper_roundtrip" "inspect did not emit 672B capsule_hex"
      fi
    else
      e2e_fail "P17_${target}_hud_inspect_capsule_tamper_roundtrip" "HUD failed startup"
    fi
    kill "$hud_pid" 2>/dev/null || true
    wait "$hud_pid" 2>/dev/null || true
  else
    local rem_out rem_rc
    rem_out="$(ssh -o ConnectTimeout=8 spark "REM_FIX=$(printf '%q' "$E2E_REMOTE_FIX_DIR") bash -s" <<'REMOTE_P17_EOF'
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
        echo "HUD_STARTUP_FAIL"
        exit 1
      fi
      base="http://127.0.0.1:$port"
      insp_r="$(curl -sf -X POST -H "Content-Type: text/plain" --data-binary "@$REM_FIX/text/cnf_sat_2sat.cnf" "$base/api/inspect" 2>/dev/null || true)"
      if ! node -e 'const d=JSON.parse(process.argv[1]); if (!d.capsule_hex || d.capsule_hex.length !== 1344) process.exit(1);' "$insp_r" 2>/dev/null; then
        echo "INSPECT_CAPSULE_HEX_FAIL:$insp_r"
        exit 1
      fi
      v_ok="$(node -e 'const d=JSON.parse(process.argv[1]);console.log(JSON.stringify({capsule_hex:d.capsule_hex}));' "$insp_r")"
      v_tam="$(node -e 'const d=JSON.parse(process.argv[1]);const b=Buffer.from(d.capsule_hex,"hex");b[192]^=1;console.log(JSON.stringify({capsule_hex:b.toString("hex")}));' "$insp_r")"
      r_ok="$(curl -sf -X POST -H "Content-Type: application/json" -d "$v_ok" "$base/api/verify-capsule" 2>/dev/null || true)"
      r_tam="$(curl -sf -X POST -H "Content-Type: application/json" -d "$v_tam" "$base/api/verify-capsule" 2>/dev/null || true)"
      if node -e 'const a=JSON.parse(process.argv[1]);const b=JSON.parse(process.argv[2]);if (a.rc !== 0 || b.rc !== 61) process.exit(1);' "$r_ok" "$r_tam" 2>/dev/null; then
        echo "P17_REMOTE_OK"
      else
        echo "VERIFY_RC_MISMATCH:ok=$r_ok tam=$r_tam"
        exit 1
      fi
REMOTE_P17_EOF
    2>&1)"
    rem_rc=$?
    if [ "$rem_rc" -eq 0 ] && printf '%s\n' "$rem_out" | grep -qx 'P17_REMOTE_OK'; then
      e2e_pass "P17_${target}_hud_inspect_capsule_tamper_roundtrip"
    else
      e2e_fail "P17_${target}_hud_inspect_capsule_tamper_roundtrip" "remote HUD inspect/verify tamper failed (rc=$rem_rc): $rem_out"
    fi
  fi

  # P18: Explicit --auto-apply + --capsule-out -> verify-capsule
  local p18_in="$work/p18_in_${target}.jsonl"
  local p18_cap="$work/p18_cap_${target}.omp"
  cp "$fix/text/causal_valid.jsonl" "$p18_in"
  if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    tar -C "$work" -cf - "p18_in_${target}.jsonl" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -"
  fi
  local p18_out p18_rc p18_pull_ok=1
  p18_out="$(e2e_exec_target "$target" bisect "$p18_in" "$sandbox_flag" --auto-apply --capsule-out "$p18_cap" --json 2>&1)"; p18_rc=$?
  if [ "$p18_rc" -eq 0 ] && _tier3_is_json_rc0 "$p18_out"; then
    if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
      ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/p18_cap_${target}.omp")" > "$p18_cap" || p18_pull_ok=0
    fi
    if [ "$p18_pull_ok" -eq 1 ] && e2e_check_omsc01_file "$p18_cap"; then
      e2e_assert_cmd_json_expr "P18_${target}_auto_apply_capsule_verify" 0 "$json_ok" "$target" verify-capsule "$p18_cap"
    else
      e2e_fail "P18_${target}_auto_apply_capsule_verify" "emitted capsule missing or invalid OMSC01"
    fi
  else
    e2e_fail "P18_${target}_auto_apply_capsule_verify" "bisect --auto-apply failed (rc=$p18_rc)"
  fi
}
