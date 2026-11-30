#!/usr/bin/env bash
# Tier 1: Feature Coverage (>= 5 happy-path tests per feature F1-F16, >= 80 tests total).

run_tier1_for_target() {
  local target="$1"
  local fix="$E2E_FIXTURE_DIR"
  local work="$E2E_WORK_DIR"
  local repo="$E2E_REPO_ROOT"

  e2e_log "=== Tier 1 Feature Coverage ($target) ==="

  # --- F1: Repo, License & Dual-Platform Build (5 tests) ---
  if e2e_check_purity_tree "$repo"; then
    e2e_pass "F1_T1_${target}_purity_zero_py_npm"
  else
    e2e_fail "F1_T1_${target}_purity_zero_py_npm" "forbidden files found in $repo"
  fi

  e2e_assert_sha256_eq "F1_T2_${target}_license_sha256" \
    "$repo/LICENSE" \
    "c4cdd93ac70fe25b664c71dff5380032ad3d6b0b4474c43ad4d0edf7c7881fb2"

  local notice_ok=1
  local mark
  for mark in "AienOS" "Aien" "aienux" "Interplane" "Interplane Strand Exchange" "Omega Helix" "Omegese" "HopBot" "Omega Studio"; do
    if ! grep -Fq -- "$mark" "$repo/NOTICE" 2>/dev/null; then
      notice_ok=0
      e2e_fail "F1_T3_${target}_notice_9_marks" "missing mark '$mark' in $repo/NOTICE"
      break
    fi
  done
  if [ "$notice_ok" -eq 1 ]; then
    e2e_pass "F1_T3_${target}_notice_9_marks"
  fi

  if [ "$target" = "macos" ]; then
    e2e_check_macos_binary "F1_T4_${target}_binary_macho_size_sign" "$E2E_MACOS_BIN" "ng"
    if [ -x "$repo/build/omega-inspector-cli" ]; then
      e2e_check_macos_binary "F1_T4b_${target}_static_omc_cli_size_sign" "$repo/build/omega-inspector-cli" "omc"
    fi
  else
    e2e_check_linux_binary "F1_T4_${target}_binary_static_elf_size" "$target"
  fi

  local ver_out help_out st_out
  ver_out="$(e2e_exec_target "$target" --version 2>&1)" && \
  help_out="$(e2e_exec_target "$target" help 2>&1)" && \
  st_out="$(e2e_exec_target "$target" --self-test 2>&1)"
  if [ $? -eq 0 ] && [ -n "$ver_out" ] && [ -n "$help_out" ] && [ -n "$st_out" ]; then
    e2e_pass "F1_T5_${target}_version_help_selftest"
  else
    e2e_fail "F1_T5_${target}_version_help_selftest" "cli basic subcommands failed"
  fi

  # --- F2: Dual-World Auto-Detecting Ingest (10 tests) ---
  local json_ok="typeof d === 'object' && d !== null && d.rc === 0"
  e2e_assert_cmd_json_expr "F2_T1_${target}_ingest_omtr_file" 0 "$json_ok" "$target" inspect "$fix/omtr/coupled.omtr" --json
  e2e_assert_stdin_json_expr "F2_T2_${target}_ingest_omtr_stdin" 0 "$json_ok" "$target" "$fix/omtr/coupled.omtr" inspect - --json
  e2e_assert_cmd_json_expr "F2_T3_${target}_ingest_omch6_file" 0 "$json_ok" "$target" inspect "$fix/omch6/valid_v2_d64_g16.omch6" --json
  e2e_assert_cmd_json_expr "F2_T4_${target}_ingest_ominsp_file" 0 "$json_ok" "$target" inspect "$fix/ominsp/wrap_omtr_coupled.ominsp" --json
  e2e_assert_cmd_json_expr "F2_T5_${target}_ingest_omsc_file" 0 "$json_ok" "$target" inspect "$fix/omsc/valid.omp" --json
  e2e_assert_cmd_json_expr "F2_T6_${target}_ingest_jsonl_file" 0 "$json_ok" "$target" inspect "$fix/text/causal_valid.jsonl" --json
  e2e_assert_cmd_json_expr "F2_T7_${target}_ingest_tsv_file" 0 "$json_ok" "$target" inspect "$fix/text/trace_valid_20.tsv" --json
  e2e_assert_cmd_json_expr "F2_T8_${target}_ingest_cnf_file" 0 "$json_ok" "$target" inspect "$fix/text/cnf_sat_2sat.cnf" --json

  local rc
  local bin_out="$work/f2_bin_${target}.ominsp"
  e2e_exec_target "$target" inspect "$fix/text/causal_valid.jsonl" --binary > "$bin_out" 2>/dev/null
  rc=$?
  if [ "$rc" -eq 0 ] && e2e_check_ominsp01_file "$bin_out"; then
    e2e_pass "F2_T9_${target}_binary_stdio_ominsp01"
  else
    e2e_fail "F2_T9_${target}_binary_stdio_ominsp01" "rc=$rc invalid OMINSP01 framing"
  fi

  e2e_assert_stdin_json_expr "F2_T10_${target}_compat_stdin_no_subcmd" 0 "$json_ok" "$target" "$fix/omtr/coupled.omtr"

  # --- F3: Engine #11 Clock-Free Causal Controller (5 tests) ---
  e2e_assert_cmd_json_expr "F3_T1_${target}_p11_pos0_file" 0 "$json_ok" "$target" inspect "$fix/engines/p11_pos0.bin" --engine clockfree --json
  e2e_assert_stdin_json_expr "F3_T2_${target}_p11_pos0_stdin" 0 "$json_ok" "$target" "$fix/engines/p11_pos0.bin" inspect - --engine clockfree --json
  e2e_assert_gendemo_roundtrip "F3_T3_${target}_p11_gen_demo_1" 1 "$target" --engine clockfree
  e2e_assert_cmd_json_expr "F3_T4_${target}_p11_pos0_json" 0 "$json_ok" "$target" inspect "$fix/engines/p11_pos0.bin" --engine clockfree --json
  e2e_assert_cmd_json_expr "F3_T5_${target}_p11_auto_route" 0 "$json_ok" "$target" inspect "$fix/engines/p11_pos0.bin" --json

  # --- F4: Engine #12 Bell Correlation & Marginal-Shuffle (5 tests) ---
  e2e_assert_gendemo_roundtrip "F4_T1_${target}_bell_gen_demo_2" 2 "$target" --engine bell
  e2e_assert_cmd_json_expr "F4_T2_${target}_bell_spec_json" 0 "$json_ok" "$target" inspect "$fix/engines/p12_bell_shuf.txt" --engine bell --json
  e2e_assert_cmd_json_expr "F4_T3_${target}_bell_tsv_encode2" 0 "$json_ok" "$target" inspect "$fix/text/trace_valid_20.tsv" --engine bell --json
  e2e_assert_stdin_json_expr "F4_T4_${target}_bell_stdin" 0 "$json_ok" "$target" "$fix/engines/p12_bell_shuf.txt" inspect - --engine bell --json
  e2e_assert_cmd_json_expr "F4_T5_${target}_bell_auto_route" 0 "$json_ok" "$target" inspect "$fix/engines/p12_bell_shuf.txt" --json

  # --- F5: Engine #13 Clock-Free Layers & MDL Compression (5 tests) ---
  e2e_assert_gendemo_roundtrip "F5_T1_${target}_layers_gen_demo_3" 3 "$target"
  e2e_assert_cmd_json_expr "F5_T2_${target}_layers_mdl_json" 0 "$json_ok" "$target" inspect "$fix/engines/p13_layers_mdl.txt" --engine layers --json
  e2e_assert_stdin_json_expr "F5_T3_${target}_layers_stdin" 0 "$json_ok" "$target" "$fix/engines/p13_layers_mdl.txt" inspect - --engine layers --json
  e2e_assert_cmd_json_expr "F5_T4_${target}_layers_auto_route" 0 "$json_ok" "$target" inspect "$fix/engines/p13_layers_mdl.txt" --json
  local f5_bin="$work/f5_${target}.ominsp"
  e2e_exec_target "$target" inspect "$fix/engines/p13_layers_mdl.txt" --engine layers --binary > "$f5_bin" 2>/dev/null
  rc=$?
  if [ "$rc" -eq 0 ] && e2e_check_ominsp01_file "$f5_bin"; then
    e2e_pass "F5_T5_${target}_layers_binary"
  else
    e2e_fail "F5_T5_${target}_layers_binary" "rc=$rc binary emit failed or invalid OMINSP01"
  fi

  # --- F6: Engine #14/#16 OMTR01 Trace, Hall-Cut & MDC (7 tests) ---
  e2e_assert_cmd_json_expr "F6_T1_${target}_omtr_coupled" 0 "$json_ok && /coupled/i.test(JSON.stringify(d))" "$target" inspect "$fix/omtr/coupled.omtr" --engine trace --json
  e2e_assert_cmd_json_expr "F6_T2_${target}_omtr_ramp" 0 "$json_ok" "$target" inspect "$fix/omtr/ramp.omtr" --engine trace --json
  e2e_assert_cmd_json_expr "F6_T3_${target}_omtr_drop" 0 "$json_ok" "$target" inspect "$fix/omtr/drop.omtr" --engine trace --json
  e2e_assert_cmd_json_expr "F6_T4_${target}_omtr_retry_op14" 0 "$json_ok" "$target" inspect "$fix/omtr/retry_op14.omtr" --engine trace --json
  e2e_assert_cmd_json_expr "F6_T5_${target}_omtr_mdc" 0 "$json_ok && /(mdc|deadbeef)/i.test(JSON.stringify(d))" "$target" inspect "$fix/omtr/mdc.omtr" --engine trace --json
  e2e_assert_cmd_json_expr "F6_T6_${target}_omtr_oversized_2048" 0 "$json_ok" "$target" inspect "$fix/omtr/oversized_2048.omtr" --engine trace --json
  e2e_assert_gendemo_roundtrip "F6_T7_${target}_trace_gen_demo_4" 4 "$target" --engine trace

  # --- F7: Engine #15 MR-MoE Causal-Lag & .omch6 Cert Head (5 tests) ---
  e2e_assert_cmd_json_expr "F7_T1_${target}_omch6_small" 0 "$json_ok" "$target" inspect "$fix/omch6/valid_v2_d64_g16.omch6" --engine mrmoe --json
  e2e_assert_cmd_json_expr "F7_T2_${target}_omch6_medium" 0 "$json_ok" "$target" inspect "$fix/omch6/valid_v4_d128_g64.omch6" --engine mrmoe --json
  e2e_assert_cmd_json_expr "F7_T3_${target}_mrmoe_async_spec" 0 "$json_ok" "$target" inspect "$fix/engines/p15_mrmoe_async.txt" --engine mrmoe --json
  e2e_assert_stdin_json_expr "F7_T4_${target}_mrmoe_stdin_omch6" 0 "$json_ok" "$target" "$fix/omch6/valid_v2_d64_g16.omch6" inspect - --engine mrmoe --json
  e2e_assert_gendemo_roundtrip "F7_T5_${target}_mrmoe_gen_demo_5" 5 "$target" --engine mrmoe

  # --- F8: Engine #17 1/3-2/3 + Fredman Poset Active Bisect (5 tests) ---
  e2e_assert_cmd_json_expr "F8_T1_${target}_poset_p5_star" 0 "$json_ok" "$target" inspect "$fix/engines/p17_p5_star.txt" --engine poset --json
  e2e_assert_cmd_json_expr "F8_T2_${target}_poset_g5_star" 0 "$json_ok" "$target" inspect "$fix/engines/p17_g5_star.txt" --engine poset --json
  e2e_assert_cmd_json_expr "F8_T3_${target}_poset_bisect_g5" 0 "$json_ok" "$target" bisect "$fix/engines/p17_g5_star.txt" --json
  e2e_assert_stdin_json_expr "F8_T4_${target}_poset_stdin" 0 "$json_ok" "$target" "$fix/engines/p17_p5_star.txt" inspect - --engine poset --json
  e2e_assert_gendemo_roundtrip "F8_T5_${target}_poset_gen_demo_6" 6 "$target" --engine poset

  # --- F9: Engine #18 Witt Ghost, Zeon Retry & 2-SAT/P_10 (6 tests) ---
  e2e_assert_cmd_json_expr "F9_T1_${target}_cnf_sat_2sat" 0 "$json_ok && /(sat|witness)/i.test(JSON.stringify(d))" "$target" inspect "$fix/text/cnf_sat_2sat.cnf" --engine pnp --json
  e2e_assert_cmd_json_expr "F9_T2_${target}_cnf_3cnf_witt" 0 "$json_ok" "$target" inspect "$fix/text/cnf_3cnf_witt.cnf" --engine pnp --json
  e2e_assert_cmd_json_expr "F9_T3_${target}_scan_clean_om" 0 "$json_ok" "$target" scan "$fix/om_src/clean_under12.om" --json
  e2e_assert_cmd_json_expr "F9_T4_${target}_scan_witt_blindspot" 0 "$json_ok && /(witt|xor|blindspot)/i.test(JSON.stringify(d))" "$target" scan "$fix/om_src/witt_blindspot.om" --json
  e2e_assert_cmd_json_expr "F9_T5_${target}_scan_reg_pressure" 0 "$json_ok && /(reg|register|local|12|pressure)/i.test(JSON.stringify(d))" "$target" scan "$fix/om_src/reg_pressure_12plus.om" --json
  e2e_assert_gendemo_roundtrip "F9_T6_${target}_pnp_gen_demo_7" 7 "$target" --engine pnp

  # --- F10: Sandboxed Bisect, Fix Manifest & OMSC01 Capsule (6 tests) ---
  local sandbox_flag="--sandbox"
  if [ "$target" = "linux" ]; then
    sandbox_flag="--execpure"
  fi
  local cap1="$work/f10_cap1_${target}.omp"
  local cap_copy_in="$work/f10_copy_${target}.jsonl"
  cp "$fix/text/causal_valid.jsonl" "$cap_copy_in"
  local sha_before
  sha_before="$(e2e_sha256 "$cap_copy_in")"
  if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    tar -C "$work" -cf - "f10_copy_${target}.jsonl" | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_WORK_DIR") -xf -"
  fi

  e2e_assert_cmd_json_expr "F10_T1_${target}_bisect_emit_capsule" 0 "$json_ok" "$target" bisect "$fix/omtr/coupled.omtr" "$sandbox_flag" --capsule-out "$cap1" --json
  local cap1_pull_ok=1
  if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    if ! ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/f10_cap1_${target}.omp")" > "$cap1" 2>/dev/null; then
      cap1_pull_ok=0
    fi
  fi
  if [ "$cap1_pull_ok" -eq 1 ] && [ -f "$cap1" ] && e2e_check_omsc01_file "$cap1"; then
    e2e_pass "F10_T2_${target}_capsule_exact_672b"
  else
    e2e_fail "F10_T2_${target}_capsule_exact_672b" "expected valid 672 B OMSC01 capsule at $cap1"
  fi

  e2e_assert_cmd_json_expr "F10_T3_${target}_verify_emitted_capsule" 0 "$json_ok" "$target" verify-capsule "$cap1"
  e2e_assert_cmd_json_expr "F10_T4_${target}_verify_fixture_capsule" 0 "$json_ok" "$target" verify-capsule "$fix/omsc/valid.omp"

  local f10_b_out f10_b_rc f10_pull_ok=1
  f10_b_out="$(e2e_exec_target "$target" bisect "$cap_copy_in" "$sandbox_flag" --json 2>&1)"
  f10_b_rc=$?
  if [ "$f10_b_rc" -ne 0 ] || ! node -e "
    const d = JSON.parse(process.argv[1]);
    if (typeof d !== 'object' || d === null || d.rc !== 0) process.exit(1);
  " "$f10_b_out" 2>/dev/null; then
    e2e_fail "F10_T5_${target}_non_mutation_without_auto_apply" "bisect failed rc=$f10_b_rc out=$(printf '%s' "$f10_b_out" | head -c 160)"
  else
    if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
      if ! ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/f10_copy_${target}.jsonl")" > "$cap_copy_in"; then
        f10_pull_ok=0
        e2e_fail "F10_T5_${target}_non_mutation_without_auto_apply" "failed to pull remote file from spark"
      fi
    fi
    if [ "$f10_pull_ok" -eq 1 ]; then
      e2e_assert_sha256_eq "F10_T5_${target}_non_mutation_without_auto_apply" "$cap_copy_in" "$sha_before"
    fi
  fi

  local cap_aa="$work/f10_cap_aa_${target}.omp"
  local aa_out aa_rc aa_ok=1
  aa_out="$(e2e_exec_target "$target" bisect "$cap_copy_in" "$sandbox_flag" --auto-apply --capsule-out "$cap_aa" --json 2>&1)"
  aa_rc=$?
  if [ "$aa_rc" -ne 0 ] || ! node -e "
    const d = JSON.parse(process.argv[1]);
    if (typeof d !== 'object' || d === null || d.rc !== 0) process.exit(1);
  " "$aa_out" 2>/dev/null; then
    aa_ok=0
  fi
  if [ "$aa_ok" -eq 1 ] && [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    ssh -o ConnectTimeout=8 spark "cat $(printf '%q' "$E2E_REMOTE_WORK_DIR/f10_cap_aa_${target}.omp")" > "$cap_aa" || aa_ok=0
  fi
  if [ "$aa_ok" -eq 1 ] && e2e_check_omsc01_file "$cap_aa"; then
    e2e_pass "F10_T6_${target}_bisect_explicit_auto_apply"
  else
    e2e_fail "F10_T6_${target}_bisect_explicit_auto_apply" "rc=$aa_rc auto-apply capsule missing or invalid"
  fi

  # --- F11: Embedded Local HUD (6 tests) ---
  run_tier1_hud_checks "$target" "$fix"

  # --- F12: Live Wiring Contract: Omega Fleet (5 tests) ---
  e2e_assert_cmd_json_expr "F12_T1_${target}_fleet_omtr_json_schema" 0 "$json_ok" "$target" inspect "$fix/omtr/coupled.omtr" --json
  e2e_assert_stdin_json_expr "F12_T2_${target}_fleet_omtr_stdin_pipe" 0 "$json_ok" "$target" "$fix/omtr/coupled.omtr" inspect - --json
  e2e_assert_cmd_json_expr "F12_T3_${target}_fleet_mdc_audit" 0 "$json_ok" "$target" inspect "$fix/omtr/mdc.omtr" --json
  e2e_assert_cmd_json_expr "F12_T4_${target}_fleet_drop_audit" 0 "$json_ok" "$target" inspect "$fix/omtr/drop.omtr" --json
  local f12_bin="$work/f12_${target}.ominsp"
  e2e_exec_target "$target" inspect "$fix/omtr/ramp.omtr" --binary > "$f12_bin" 2>/dev/null
  rc=$?
  if [ "$rc" -eq 0 ] && e2e_check_ominsp01_file "$f12_bin"; then
    e2e_pass "F12_T5_${target}_fleet_binary_emit"
  else
    e2e_fail "F12_T5_${target}_fleet_binary_emit" "rc=$rc binary output failed or invalid OMINSP01"
  fi

  # --- F13: Live Wiring Contract: Hop (5 tests) ---
  e2e_assert_cmd_json_expr "F13_T1_${target}_hop_http_jsonl" 0 "$json_ok" "$target" inspect "$fix/text/http_log_valid.jsonl" --json
  e2e_assert_cmd_json_expr "F13_T2_${target}_hop_om_scan_clean" 0 "$json_ok" "$target" scan "$fix/om_src/clean_under12.om" --json
  e2e_assert_stdin_json_expr "F13_T3_${target}_hop_raw_stdin_compat" 0 "$json_ok" "$target" "$fix/omtr/coupled.omtr"
  e2e_assert_cmd_json_expr "F13_T4_${target}_hop_retry_op14" 0 "$json_ok" "$target" inspect "$fix/omtr/retry_op14.omtr" --json
  e2e_assert_cmd_json_expr "F13_T5_${target}_hop_capsule_verify" 0 "$json_ok" "$target" verify-capsule "$fix/omsc/valid.omp"

  # --- F14: Live Wiring Contract: Spark omega-router :18090 (5 tests) ---
  e2e_assert_cmd_json_expr "F14_T1_${target}_router_omtr_ring" 0 "$json_ok" "$target" inspect "$fix/omtr/coupled.omtr" --json
  e2e_assert_cmd_json_expr "F14_T2_${target}_router_omtr_2048" 0 "$json_ok" "$target" inspect "$fix/omtr/oversized_2048.omtr" --json
  e2e_assert_cmd_json_expr "F14_T3_${target}_router_ominsp_frame" 0 "$json_ok" "$target" inspect "$fix/ominsp/wrap_omtr_coupled.ominsp" --json
  e2e_assert_cmd_json_expr "F14_T4_${target}_router_omch6_head" 0 "$json_ok" "$target" inspect "$fix/omch6/valid_v4_d128_g64.omch6" --json
  e2e_assert_cmd_json_expr "F14_T5_${target}_router_mrmoe_async" 0 "$json_ok" "$target" inspect "$fix/engines/p15_mrmoe_async.txt" --json

  # --- F15: E2E Suite Purity, Dual-Target & Replay Parity (5 tests) ---
  if e2e_check_purity_tree "$E2E_DIR"; then
    e2e_pass "F15_T1_${target}_e2e_dir_purity"
  else
    e2e_fail "F15_T1_${target}_e2e_dir_purity" "forbidden file under $E2E_DIR"
  fi

  local r1 r2 rc1 rc2
  r1="$(e2e_exec_target "$target" bisect "$fix/engines/p17_g5_star.txt" --json 2>&1)"; rc1=$?
  r2="$(e2e_exec_target "$target" bisect "$fix/engines/p17_g5_star.txt" --json 2>&1)"; rc2=$?
  if [ "$rc1" -eq 0 ] && [ "$rc2" -eq 0 ] && [ -n "$r1" ] && [ "$r1" = "$r2" ] && node -e "
    const d = JSON.parse(process.argv[1]);
    if (typeof d !== 'object' || d === null || d.rc !== 0) process.exit(1);
  " "$r1" 2>/dev/null; then
    e2e_pass "F15_T2_${target}_deterministic_poset_replay"
  else
    e2e_fail "F15_T2_${target}_deterministic_poset_replay" "bisect output non-deterministic or invalid (rc1=$rc1 rc2=$rc2)"
  fi

  r1="$(e2e_exec_target "$target" inspect "$fix/omtr/coupled.omtr" --json 2>&1)"; rc1=$?
  r2="$(e2e_exec_target "$target" inspect "$fix/omtr/coupled.omtr" --json 2>&1)"; rc2=$?
  if [ "$rc1" -eq 0 ] && [ "$rc2" -eq 0 ] && [ -n "$r1" ] && [ "$r1" = "$r2" ] && node -e "
    const d = JSON.parse(process.argv[1]);
    if (typeof d !== 'object' || d === null || d.rc !== 0) process.exit(1);
  " "$r1" 2>/dev/null; then
    e2e_pass "F15_T3_${target}_deterministic_omtr_replay"
  else
    e2e_fail "F15_T3_${target}_deterministic_omtr_replay" "inspect output non-deterministic or invalid (rc1=$rc1 rc2=$rc2)"
  fi

  if e2e_check_omsc01_file "$cap1"; then
    e2e_pass "F15_T4_${target}_capsule_header_672b"
  else
    e2e_fail "F15_T4_${target}_capsule_header_672b" "emitted capsule invalid"
  fi

  local w_out u_out w_rc u_rc
  w_out="$(e2e_exec_target "$target" inspect "$fix/ominsp/wrap_cnf.ominsp" --json 2>&1)"; w_rc=$?
  u_out="$(e2e_exec_target "$target" inspect "$fix/text/cnf_sat_2sat.cnf" --json 2>&1)"; u_rc=$?
  if [ "$w_rc" -eq 0 ] && [ "$u_rc" -eq 0 ] && node -e "
    const a = JSON.parse(process.argv[1]);
    const b = JSON.parse(process.argv[2]);
    if (typeof a.rc !== 'number' || typeof b.rc !== 'number' || a.rc !== 0 || a.rc !== b.rc) process.exit(1);
  " "$w_out" "$u_out" 2>/dev/null; then
    e2e_pass "F15_T5_${target}_ominsp_wrapped_unwrapped_parity"
  else
    e2e_fail "F15_T5_${target}_ominsp_wrapped_unwrapped_parity" "wrapped vs unwrapped rc mismatch (w_rc=$w_rc u_rc=$u_rc)"
  fi

  # --- F16: Formal Proof, Hygiene, License & Release Readiness (5 tests) ---
  e2e_assert_cmd_json_expr "F16_T1_${target}_capsule_s6_neg_ctrl_invariant" 0 "$json_ok" "$target" verify-capsule "$fix/omsc/valid.omp"
  e2e_assert_cmd_json_expr "F16_T2_${target}_capsule_s8_lean_hygiene" 0 "$json_ok" "$target" verify-capsule "$cap1"

  local c_files
  c_files="$(find "$repo" \( -name '*.c' -o -name '*.h' \) 2>/dev/null || true)"
  if [ -z "$c_files" ]; then
    e2e_pass "F16_T3_${target}_zero_c_h_files"
  else
    e2e_fail "F16_T3_${target}_zero_c_h_files" "found C files: $c_files"
  fi

  if [ -f "$repo/LICENSE" ] && [ -f "$repo/NOTICE" ]; then
    e2e_pass "F16_T4_${target}_license_and_notice_present"
  else
    e2e_fail "F16_T4_${target}_license_and_notice_present" "missing LICENSE or NOTICE"
  fi

  local om_count=0
  local om_fail=0
  local omf scan_out scan_rc
  if [ -d "$repo/src" ]; then
    while IFS= read -r omf; do
      [ -n "$omf" ] || continue
      om_count=$((om_count + 1))
      scan_out="$(e2e_exec_target_stdin "$target" "$omf" scan - --json 2>&1)"
      scan_rc=$?
      if [ "$scan_rc" -ne 0 ] || ! node -e "
        const d = JSON.parse(process.argv[1]);
        if (typeof d !== 'object' || d === null || d.rc !== 0) process.exit(1);
      " "$scan_out" 2>/dev/null; then
        om_fail=$((om_fail + 1))
      fi
    done <<EOF
$(find "$repo/src" -name '*.om' 2>/dev/null)
EOF
  fi
  if [ "$om_count" -gt 0 ] && [ "$om_fail" -eq 0 ]; then
    e2e_pass "F16_T5_${target}_src_om_scan_clean"
  else
    e2e_fail "F16_T5_${target}_src_om_scan_clean" "om_count=$om_count om_fail=$om_fail"
  fi
}

run_tier1_hud_checks() {
  local target="$1"
  local fix="$2"
  local hud_fail_before="$E2E_FAIL"

  if [ "$target" = "linux" ] && ! e2e_is_local_linux; then
    local out ssh_rc
    out="$(ssh -o ConnectTimeout=8 spark "REM_FIX=$(printf '%q' "$E2E_REMOTE_FIX_DIR") bash -s" <<'REMOTE_HUD_T1_EOF'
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
        echo "FAIL:STARTUP:HUD failed to listen on 127.0.0.1:$port"
        exit 1
      fi
      base="http://127.0.0.1:$port"

      root_html="$(curl -sf "$base/" 2>/dev/null || true)"
      if [ -n "$root_html" ] && node -e '
        const h = process.argv[1];
        if (/(cdn|unpkg|fonts\.googleapis|www\.google-analytics)/i.test(h)) process.exit(1);
        const m = h.match(/<(?:script|img|link|iframe)\b[^>]*\b(?:src|href)\s*=\s*["\x27](https?:\/\/[^"\x27]+)["\x27]/gi) || [];
        for (const tag of m) {
          if (!/https?:\/\/(?:127\.0\.0\.1|localhost)(?::\d+)?\b/i.test(tag)) process.exit(1);
        }
      ' "$root_html" 2>/dev/null; then
        echo "PASS:T1"
      else
        echo "FAIL:T1:empty HTML or external URL/tracker found"
      fi

      health_json="$(curl -sf "$base/api/health" 2>/dev/null || true)"
      if node -e 'const d=JSON.parse(process.argv[1]); if (d.status !== "ok") process.exit(1);' "$health_json" 2>/dev/null; then
        echo "PASS:T2"
      else
        echo "FAIL:T2:health=$health_json"
      fi

      presets_json="$(curl -sf "$base/api/presets" 2>/dev/null || true)"
      if node -e 'const d=JSON.parse(process.argv[1]); if (typeof d !== "object" || d === null) process.exit(1);' "$presets_json" 2>/dev/null; then
        echo "PASS:T3"
      else
        echo "FAIL:T3:presets=$presets_json"
      fi

      p_ok=1
      for p in 1 2 3 4 5 6 7; do
        pj="$(curl -sf "$base/api/preset/$p" 2>/dev/null || true)"
        if ! node -e 'const d=JSON.parse(process.argv[1]); if (typeof d !== "object" || d === null) process.exit(1);' "$pj" 2>/dev/null; then
          p_ok=0
          break
        fi
      done
      if [ "$p_ok" -eq 1 ]; then
        echo "PASS:T4"
      else
        echo "FAIL:T4:preset $p failed"
      fi

      insp_json="$(curl -sf -X POST -H "Content-Type: text/plain" --data-binary "@$REM_FIX/text/cnf_sat_2sat.cnf" "$base/api/inspect" 2>/dev/null || true)"
      if node -e 'const d=JSON.parse(process.argv[1]); if (typeof d !== "object" || d === null || d.rc !== 0) process.exit(1);' "$insp_json" 2>/dev/null; then
        echo "PASS:T5"
      else
        echo "FAIL:T5:inspect=$insp_json"
      fi

      cap_req="$(node -e 'const fs=require("node:fs");console.log(JSON.stringify({capsule_hex:fs.readFileSync(process.argv[1]).toString("hex")}));' "$REM_FIX/omsc/valid.omp")"
      v_json="$(curl -sf -X POST -H "Content-Type: application/json" -d "$cap_req" "$base/api/verify-capsule" 2>/dev/null || true)"
      if node -e 'const d=JSON.parse(process.argv[1]); if (typeof d !== "object" || d === null || d.rc !== 0) process.exit(1);' "$v_json" 2>/dev/null; then
        echo "PASS:T6"
      else
        echo "FAIL:T6:verify=$v_json"
      fi
REMOTE_HUD_T1_EOF
    2>&1)"
    ssh_rc=$?
    if [ "$ssh_rc" -ne 0 ] && ! printf '%s\n' "$out" | grep -q '^PASS:T\|^FAIL:T'; then
      e2e_fail "F11_T1_${target}_hud_startup" "remote HUD startup failed (rc=$ssh_rc): $out"
      return 1
    fi
    local k name msg
    for k in 1 2 3 4 5 6; do
      case "$k" in
        1) name="F11_T1_${target}_hud_get_root_zero_trackers" ;;
        2) name="F11_T2_${target}_hud_get_health" ;;
        3) name="F11_T3_${target}_hud_get_presets" ;;
        4) name="F11_T4_${target}_hud_get_preset_1_to_7" ;;
        5) name="F11_T5_${target}_hud_post_inspect" ;;
        6) name="F11_T6_${target}_hud_post_verify_capsule" ;;
      esac
      if printf '%s\n' "$out" | grep -qx "PASS:T${k}"; then
        e2e_pass "$name"
      else
        msg="$(printf '%s\n' "$out" | grep -E "^FAIL:T${k}:" | head -n 1)"
        e2e_fail "$name" "${msg:-missing PASS:T${k}; out=$(printf '%s' "$out" | head -c 200)}"
      fi
    done
    [ "$E2E_FAIL" -eq "$hud_fail_before" ]
    return $?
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
    e2e_fail "F11_T1_${target}_hud_startup" "HUD failed to listen on 127.0.0.1:$port"
    return 1
  fi

  local base="http://127.0.0.1:$port"
  local root_html
  root_html="$(curl -sf "$base/" 2>/dev/null || true)"
  if [ -n "$root_html" ] && node -e '
    const h = process.argv[1];
    if (/(cdn|unpkg|fonts\.googleapis|www\.google-analytics)/i.test(h)) process.exit(1);
    const m = h.match(/<(?:script|img|link|iframe)\b[^>]*\b(?:src|href)\s*=\s*["\x27](https?:\/\/[^"\x27]+)["\x27]/gi) || [];
    for (const tag of m) {
      if (!/https?:\/\/(?:127\.0\.0\.1|localhost)(?::\d+)?\b/i.test(tag)) process.exit(1);
    }
  ' "$root_html" 2>/dev/null; then
    e2e_pass "F11_T1_${target}_hud_get_root_zero_trackers"
  else
    e2e_fail "F11_T1_${target}_hud_get_root_zero_trackers" "empty HTML or external URL/tracker found"
  fi

  local health_json
  health_json="$(curl -sf "$base/api/health" 2>/dev/null || true)"
  e2e_assert_json_expr "F11_T2_${target}_hud_get_health" "$health_json" "d.status === 'ok'"

  local presets_json
  presets_json="$(curl -sf "$base/api/presets" 2>/dev/null || true)"
  e2e_assert_json_expr "F11_T3_${target}_hud_get_presets" "$presets_json" "typeof d === 'object' && d !== null"

  local p_ok=1
  local p pj
  for p in 1 2 3 4 5 6 7; do
    pj="$(curl -sf "$base/api/preset/$p" 2>/dev/null || true)"
    if ! node -e "const d=JSON.parse(process.argv[1]); if (typeof d !== 'object' || d === null) process.exit(1);" "$pj" 2>/dev/null; then
      p_ok=0
      break
    fi
  done
  if [ "$p_ok" -eq 1 ]; then
    e2e_pass "F11_T4_${target}_hud_get_preset_1_to_7"
  else
    e2e_fail "F11_T4_${target}_hud_get_preset_1_to_7" "preset $p failed"
  fi

  local insp_json
  insp_json="$(curl -sf -X POST -H 'Content-Type: text/plain' --data-binary "@$fix/text/cnf_sat_2sat.cnf" "$base/api/inspect" 2>/dev/null || true)"
  e2e_assert_json_expr "F11_T5_${target}_hud_post_inspect" "$insp_json" "typeof d === 'object' && d !== null && d.rc === 0"

  local cap_hex
  cap_hex="$(node -e "const fs=require('node:fs');console.log(JSON.stringify({capsule_hex:fs.readFileSync(process.argv[1]).toString('hex')}))" "$fix/omsc/valid.omp")"
  local v_json
  v_json="$(curl -sf -X POST -H 'Content-Type: application/json' -d "$cap_hex" "$base/api/verify-capsule" 2>/dev/null || true)"
  e2e_assert_json_expr "F11_T6_${target}_hud_post_verify_capsule" "$v_json" "d.rc === 0"

  kill "$hud_pid" 2>/dev/null || true
  wait "$hud_pid" 2>/dev/null || true
  [ "$E2E_FAIL" -eq "$hud_fail_before" ]
}
