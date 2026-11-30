#!/usr/bin/env bash
# Tier 4: Real-World Application Workloads (>= 6 multi-feature E2E workflows) + Chrome CDP + Live Wiring.

run_tier4_for_target() {
  local target="$1"
  local fix="$E2E_FIXTURE_DIR"
  local work="$E2E_WORK_DIR"
  local sandbox_flag="--sandbox"
  if [ "$target" = "linux" ]; then
    sandbox_flag="--execpure"
  fi

  e2e_log "=== Tier 4 Real-World Application Workloads ($target) ==="

  # --- Workload 1: Distributed Fleet Trace Audit (DROP + op-14 retry + MDC + Hall UNSAT + OMSC01) ---
  local w1_cap="$work/w1_${target}.omp"
  local w1_tam="$work/w1_tam_${target}.omp"
  local w1_ok=1
  e2e_exec_target "$target" inspect "$fix/omtr/drop.omtr" --json >/dev/null 2>&1 || w1_ok=0
  e2e_exec_target "$target" inspect "$fix/omtr/retry_op14.omtr" --json >/dev/null 2>&1 || w1_ok=0
  e2e_exec_target "$target" inspect "$fix/omtr/mdc.omtr" --json >/dev/null 2>&1 || w1_ok=0
  e2e_exec_target "$target" inspect "$fix/omtr/hall.omtr" --json >/dev/null 2>&1
  [ $? -eq 6 ] || w1_ok=0
  e2e_exec_target "$target" bisect "$fix/omtr/coupled.omtr" "$sandbox_flag" --capsule-out "$w1_cap" --json >/dev/null 2>&1 || w1_ok=0
  if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/w1_${target}.omp")" > "$w1_cap" 2>/dev/null || w1_ok=0
  fi
  e2e_exec_target "$target" verify-capsule "$w1_cap" >/dev/null 2>&1 || w1_ok=0
  node "$E2E_DIR/gen_fixtures.mjs" --flip-bit "$w1_cap" "$w1_tam" 128 1 >/dev/null 2>&1 || w1_ok=0
  if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    tar -C "$work" -cf - "w1_tam_${target}.omp" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -" 2>/dev/null || w1_ok=0
  fi
  e2e_exec_target "$target" verify-capsule "$w1_tam" >/dev/null 2>&1
  [ $? -eq 61 ] || w1_ok=0
  if [ "$w1_ok" -eq 1 ]; then
    e2e_pass "W1_${target}_distributed_fleet_trace_audit_pipeline"
  else
    e2e_fail "W1_${target}_distributed_fleet_trace_audit_pipeline" "workload 1 step failed"
  fi

  # --- Workload 2: MR-MoE Async Causal-Lag + .omch6 Certified Head Pipeline ---
  local w2_cap="$work/w2_${target}.omp"
  local w2_ok=1
  e2e_exec_target "$target" inspect "$fix/engines/p15_mrmoe_async.txt" --engine mrmoe --json >/dev/null 2>&1 || w2_ok=0
  e2e_exec_target "$target" inspect "$fix/engines/p15_mrmoe_acausal.txt" --engine mrmoe --json >/dev/null 2>&1
  local w2_ac_rc=$?
  [ "$w2_ac_rc" -eq 4 ] || [ "$w2_ac_rc" -eq 5 ] || w2_ok=0
  e2e_exec_target "$target" inspect "$fix/omch6/valid_v4_d128_g64.omch6" --engine mrmoe --json >/dev/null 2>&1 || w2_ok=0
  e2e_exec_target "$target" inspect "$fix/omch6/corrupt_payload_1bit.omch6" --engine mrmoe --json >/dev/null 2>&1
  local w2_cor_rc=$?
  [ "$w2_cor_rc" -eq 2 ] || [ "$w2_cor_rc" -eq 4 ] || w2_ok=0
  e2e_exec_target "$target" bisect "$fix/omch6/valid_v2_d64_g16.omch6" "$sandbox_flag" --capsule-out "$w2_cap" --json >/dev/null 2>&1 || w2_ok=0
  e2e_exec_target "$target" verify-capsule "$w2_cap" >/dev/null 2>&1 || w2_ok=0
  if [ "$w2_ok" -eq 1 ]; then
    e2e_pass "W2_${target}_mrmoe_async_and_omch6_cert_pipeline"
  else
    e2e_fail "W2_${target}_mrmoe_async_and_omch6_cert_pipeline" "workload 2 step failed"
  fi

  # --- Workload 3: Bell Correlation + Marginal-Shuffle Falsifier + OMINSP01 Framing ---
  local w3_bin="$work/w3_${target}.ominsp"
  local w3_ok=1
  e2e_exec_target "$target" --gen-demo 2 >/dev/null 2>&1 || w3_ok=0
  e2e_exec_target "$target" inspect "$fix/engines/p12_bell_shuf.txt" --engine bell --binary > "$w3_bin" 2>/dev/null || w3_ok=0
  if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    tar -C "$work" -cf - "w3_${target}.ominsp" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -" 2>/dev/null || w3_ok=0
  fi
  e2e_exec_target "$target" inspect "$w3_bin" --json >/dev/null 2>&1 || w3_ok=0
  e2e_exec_target "$target" inspect "$fix/text/trace_valid_20.tsv" --engine bell --json >/dev/null 2>&1 || w3_ok=0
  if [ "$w3_ok" -eq 1 ]; then
    e2e_pass "W3_${target}_bell_shuf_prbx_ominsp_pipeline"
  else
    e2e_fail "W3_${target}_bell_shuf_prbx_ominsp_pipeline" "workload 3 step failed"
  fi

  # --- Workload 4: Clock-Free Controller (POS0/CYC0) + 512-State MDL + Paper #17 G_5* Active Bisect ---
  local w4_cap="$work/w4_${target}.omp"
  local w4_ok=1
  e2e_exec_target "$target" inspect "$fix/engines/p11_pos0.bin" --engine clockfree --json >/dev/null 2>&1 || w4_ok=0
  e2e_exec_target "$target" inspect "$fix/engines/p11_cyc0.bin" --engine clockfree --json >/dev/null 2>&1
  [ $? -eq 4 ] || w4_ok=0
  e2e_exec_target "$target" inspect "$fix/engines/p13_layers_mdl.txt" --engine layers --json >/dev/null 2>&1 || w4_ok=0
  e2e_exec_target "$target" bisect "$fix/engines/p17_g5_star.txt" "$sandbox_flag" --capsule-out "$w4_cap" --json >/dev/null 2>&1 || w4_ok=0
  e2e_exec_target "$target" verify-capsule "$w4_cap" >/dev/null 2>&1 || w4_ok=0
  if [ "$w4_ok" -eq 1 ]; then
    e2e_pass "W4_${target}_clockfree_mdl_and_g5_poset_bisect"
  else
    e2e_fail "W4_${target}_clockfree_mdl_and_g5_poset_bisect" "workload 4 step failed"
  fi

  # --- Workload 5: DIMACS CNF + .om Static Scan -> Gated Fix Manifest -> OMSC01 Tamper ---
  local w5_om="$work/w5_target_${target}.om"
  local w5_cap="$work/w5_${target}.omp"
  local w5_tam="$work/w5_tam_${target}.omp"
  cp "$fix/om_src/witt_blindspot.om" "$w5_om"
  local w5_sha_orig
  w5_sha_orig="$(e2e_sha256 "$w5_om")"
  if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    tar -C "$work" -cf - "w5_target_${target}.om" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -"
  fi
  local w5_ok=1
  e2e_exec_target "$target" inspect "$fix/text/cnf_sat_2sat.cnf" --engine pnp --json >/dev/null 2>&1 || w5_ok=0
  e2e_exec_target "$target" inspect "$fix/text/cnf_unsat_2sat.cnf" --engine pnp --json >/dev/null 2>&1
  [ $? -eq 6 ] || w5_ok=0
  e2e_exec_target "$target" scan "$fix/om_src/reg_pressure_12plus.om" --json >/dev/null 2>&1 || w5_ok=0
  e2e_exec_target "$target" scan "$w5_om" --json >/dev/null 2>&1 || w5_ok=0
  e2e_exec_target "$target" bisect "$w5_om" "$sandbox_flag" --capsule-out "$w5_cap" --json >/dev/null 2>&1 || w5_ok=0
  if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/w5_target_${target}.om")" > "$w5_om"
    ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/w5_${target}.omp")" > "$w5_cap"
  fi
  [ "$(e2e_sha256 "$w5_om")" = "$w5_sha_orig" ] || w5_ok=0
  e2e_exec_target "$target" verify-capsule "$w5_cap" >/dev/null 2>&1 || w5_ok=0
  node "$E2E_DIR/gen_fixtures.mjs" --flip-bit "$w5_cap" "$w5_tam" 128 1 >/dev/null 2>&1 || w5_ok=0
  if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    tar -C "$work" -cf - "w5_tam_${target}.omp" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -"
  fi
  e2e_exec_target "$target" verify-capsule "$w5_tam" >/dev/null 2>&1
  [ $? -eq 61 ] || w5_ok=0
  if [ "$w5_ok" -eq 1 ]; then
    e2e_pass "W5_${target}_cnf_om_scan_gated_bisect_tamper"
  else
    e2e_fail "W5_${target}_cnf_om_scan_gated_bisect_tamper" "workload 5 step failed"
  fi

  # --- Workload 6: Embedded Local HUD Real-Mouse Chrome CDP Session ---
  if [ "$target" = "macos" ]; then
    local cdp_args="--bin $E2E_MACOS_BIN"
    if [ "$E2E_VERBOSE" = "1" ]; then
      cdp_args="$cdp_args --verbose"
    fi
    if node "$E2E_DIR/hud_cdp_test.mjs" $cdp_args; then
      e2e_pass "W6_${target}_hud_real_mouse_cdp_session"
    else
      e2e_fail "W6_${target}_hud_real_mouse_cdp_session" "Chrome CDP real-mouse verification failed"
    fi
  else
    # Linux target: HTTP HUD end-to-end multi-step workload
    local w6_fail_before="$E2E_FAIL"
    if run_tier1_hud_checks "$target" "$fix" && [ "$E2E_FAIL" -eq "$w6_fail_before" ]; then
      e2e_pass "W6_${target}_hud_http_multi_step_session"
    else
      e2e_fail "W6_${target}_hud_http_multi_step_session" "Linux HTTP HUD checks failed"
    fi
  fi

  # --- Workload 7: Live System Integration Check (M3 wiring + XID_DELTA=0) ---
  if [ "$E2E_LIVE_WIRING" = "1" ]; then
    run_tier4_live_wiring_check "$target"
  else
    e2e_skip "W7_${target}_live_wiring_m3" "pass --live-wiring to verify omega-fleet/hop/omega-router + XID_DELTA=0"
  fi
}

run_tier4_live_wiring_check() {
  local target="$1"
  local live_out
  live_out="$(ssh -o ConnectTimeout=8 spark bash -s <<'REMOTE_W7_EOF'
    set -e
    dmesg_before="$(sudo -n dmesg)" || { echo "DMESG_UNAVAILABLE_BEFORE"; exit 1; }
    xid_before="$(printf '%s\n' "$dmesg_before" | awk '{if (tolower($0) ~ /xid/) c++} END{print c+0}')"
    # 1. omega-fleet :18500
    curl -sf "http://127.0.0.1:18500/api/v1/health" >/dev/null
    audit_json=$(curl -sf -X POST -H "Content-Type: application/json" -d '{"mode":"live"}' "http://127.0.0.1:18500/api/v1/droids/trace-audit")
    printf '%s' "$audit_json" | grep -q "mrmoe"
    printf '%s' "$audit_json" | grep -q "trace_records"
    # 2. omega-router :18090
    curl -sf "http://127.0.0.1:18090/health" >/dev/null
    curl -sf "http://127.0.0.1:18090/v1/models" >/dev/null
    curl -sf "http://127.0.0.1:18090/v1/inspector/trace" >/dev/null
    # 3. hop gate (if checked out on spark)
    if [ -x ~/hop/Omega/tests/check-inspector-mac.sh ]; then
      ~/hop/Omega/tests/check-inspector-mac.sh >/dev/null
    fi
    dmesg_after="$(sudo -n dmesg)" || { echo "DMESG_UNAVAILABLE_AFTER"; exit 1; }
    xid_after="$(printf '%s\n' "$dmesg_after" | awk '{if (tolower($0) ~ /xid/) c++} END{print c+0}')"
    xid_delta=$((xid_after - xid_before))
    [ "$xid_delta" -eq 0 ] || { echo "XID_DELTA=$xid_delta"; exit 1; }
    echo "LIVE_WIRING_PASS XID_DELTA=0"
REMOTE_W7_EOF
  2>&1)"
  if printf '%s' "$live_out" | grep -q 'LIVE_WIRING_PASS XID_DELTA=0'; then
    e2e_pass "W7_${target}_live_wiring_fleet_hop_router_xid0"
  else
    e2e_fail "W7_${target}_live_wiring_fleet_hop_router_xid0" "$live_out"
  fi
}
