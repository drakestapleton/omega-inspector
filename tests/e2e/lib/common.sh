#!/usr/bin/env bash
# Portable Bash 3.2+ E2E test library for omega-inspector.
# Zero zsh-isms, zero associative arrays, zero external dependencies beyond node/shasum/curl.

E2E_PASS=0
E2E_FAIL=0
E2E_SKIP=0

E2E_VERBOSE="${E2E_VERBOSE:-0}"
E2E_DRY_RUN="${E2E_DRY_RUN:-0}"
E2E_LIVE_WIRING="${E2E_LIVE_WIRING:-0}"

e2e_log() {
  if [ "$E2E_VERBOSE" = "1" ]; then
    printf '[INFO] %s\n' "$*" >&2
  fi
}

e2e_pass() {
  local name="$1"
  E2E_PASS=$((E2E_PASS + 1))
  if [ "$E2E_VERBOSE" = "1" ]; then
    printf '[PASS] %s\n' "$name"
  fi
}

e2e_fail() {
  local name="$1"
  local detail="${2:-assertion failed}"
  E2E_FAIL=$((E2E_FAIL + 1))
  printf '[FAIL] %s -- %s\n' "$name" "$detail" >&2
}

e2e_skip() {
  local name="$1"
  local reason="${2:-skipped}"
  E2E_SKIP=$((E2E_SKIP + 1))
  printf '[SKIP] %s -- %s\n' "$name" "$reason"
}

e2e_sha256() {
  local file="$1"
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$file" | awk '{print $1}'
  else
    sha256sum "$file" | awk '{print $1}'
  fi
}

e2e_file_bytes() {
  local file="$1"
  wc -c < "$file" | tr -d '[:space:]'
}

e2e_is_local_linux() {
  [ "$(uname -s)" = "Linux" ]
}

e2e_target_bin_path() {
  local target="$1"
  local repo_root="$2"
  if [ "$target" = "macos" ]; then
    printf '%s/build/omega-inspector\n' "$repo_root"
  elif [ "$target" = "linux" ]; then
    if e2e_is_local_linux; then
      printf '%s/build/omega-inspector-linux-arm64\n' "$repo_root"
    else
      printf '%s\n' '~/omega-inspector/build/omega-inspector-linux-arm64'
    fi
  else
    printf 'UNKNOWN_TARGET_%s\n' "$target"
    return 1
  fi
}

e2e_check_bin_exists() {
  local target="$1"
  local repo_root="$2"
  if [ "$target" = "macos" ]; then
    local p="$repo_root/build/omega-inspector"
    if [ -x "$p" ]; then
      return 0
    fi
    printf 'NOT_BUILT: %s\n' "$p" >&2
    return 1
  elif [ "$target" = "linux" ]; then
    if e2e_is_local_linux; then
      local p="$repo_root/build/omega-inspector-linux-arm64"
      if [ -x "$p" ]; then
        return 0
      fi
      printf 'NOT_BUILT: %s\n' "$p" >&2
      return 1
    else
      if ssh -o ConnectTimeout=8 -o BatchMode=yes spark 'test -x ~/omega-inspector/build/omega-inspector-linux-arm64' >/dev/null 2>&1; then
        return 0
      fi
      printf 'NOT_BUILT: spark:~/omega-inspector/build/omega-inspector-linux-arm64\n' >&2
      return 1
    fi
  fi
  return 1
}

# Run command on target: translates local E2E_FIXTURE_DIR paths to remote spark dir when target=linux from macOS
e2e_exec_target() {
  local target="$1"
  shift
  if [ "$target" = "macos" ]; then
    "$E2E_MACOS_BIN" "$@"
    return $?
  elif [ "$target" = "linux" ]; then
    if e2e_is_local_linux; then
      "$E2E_LINUX_BIN" "$@"
      return $?
    else
      local qargs=""
      local a
      for a in "$@"; do
        if [ -n "${E2E_REMOTE_FIX_DIR:-}" ] && [ -n "${E2E_FIXTURE_DIR:-}" ]; then
          a="${a//$E2E_FIXTURE_DIR/$E2E_REMOTE_FIX_DIR}"
        fi
        if [ -n "${E2E_REMOTE_WORK_DIR:-}" ] && [ -n "${E2E_WORK_DIR:-}" ]; then
          a="${a//$E2E_WORK_DIR/$E2E_REMOTE_WORK_DIR}"
        fi
        qargs="$qargs $(printf '%q' "$a")"
      done
      ssh -o ConnectTimeout=8 spark "~/omega-inspector/build/omega-inspector-linux-arm64 $qargs"
      return $?
    fi
  fi
  return 2
}

e2e_exec_target_stdin() {
  local target="$1"
  local stdin_file="$2"
  shift 2
  if [ "$target" = "macos" ]; then
    "$E2E_MACOS_BIN" "$@" < "$stdin_file"
    return $?
  elif [ "$target" = "linux" ]; then
    if e2e_is_local_linux; then
      "$E2E_LINUX_BIN" "$@" < "$stdin_file"
      return $?
    else
      local qargs=""
      local a
      for a in "$@"; do
        qargs="$qargs $(printf '%q' "$a")"
      done
      ssh -o ConnectTimeout=8 spark "~/omega-inspector/build/omega-inspector-linux-arm64 $qargs" < "$stdin_file"
      return $?
    fi
  fi
  return 2
}

e2e_sync_remote_fixtures() {
  if [ -n "${E2E_REMOTE_FIX_DIR:-}" ] && [ -n "${E2E_FIXTURE_DIR:-}" ]; then
    ssh -o ConnectTimeout=8 spark "mkdir -p $(printf '%q' "$E2E_REMOTE_FIX_DIR") $(printf '%q' "$E2E_REMOTE_WORK_DIR")" || return 1
    tar -C "$E2E_FIXTURE_DIR" -cf - . | ssh -o ConnectTimeout=8 spark "tar -C $(printf '%q' "$E2E_REMOTE_FIX_DIR") -xf -" || return 1
  fi
  return 0
}

e2e_cleanup_remote_fixtures() {
  if [ -n "${E2E_REMOTE_FIX_DIR:-}" ]; then
    ssh -o ConnectTimeout=8 spark "rm -rf $(printf '%q' "$E2E_REMOTE_FIX_DIR") $(printf '%q' "${E2E_REMOTE_WORK_DIR:-}")" >/dev/null 2>&1 || true
  fi
}

e2e_assert_rc_match() {
  local name="$1"
  local expected_rc="$2"
  local regex="$3"
  local target="$4"
  shift 4

  local out rc
  out="$(e2e_exec_target "$target" "$@" 2>&1)"
  rc=$?

  if [ "$rc" -ne "$expected_rc" ]; then
    e2e_fail "$name" "expected rc=$expected_rc got rc=$rc; out=$(printf '%s' "$out" | head -c 200)"
    return 1
  fi
  if [ -n "$regex" ]; then
    if ! printf '%s' "$out" | grep -E -q -- "$regex"; then
      e2e_fail "$name" "output missing /$regex/; out=$(printf '%s' "$out" | head -c 200)"
      return 1
    fi
  fi
  e2e_pass "$name"
  return 0
}

e2e_assert_stdin_rc_match() {
  local name="$1"
  local expected_rc="$2"
  local regex="$3"
  local target="$4"
  local stdin_file="$5"
  shift 5

  local out rc
  out="$(e2e_exec_target_stdin "$target" "$stdin_file" "$@" 2>&1)"
  rc=$?

  if [ "$rc" -ne "$expected_rc" ]; then
    e2e_fail "$name" "expected rc=$expected_rc got rc=$rc; out=$(printf '%s' "$out" | head -c 200)"
    return 1
  fi
  if [ -n "$regex" ]; then
    if ! printf '%s' "$out" | grep -E -q -- "$regex"; then
      e2e_fail "$name" "output missing /$regex/; out=$(printf '%s' "$out" | head -c 200)"
      return 1
    fi
  fi
  e2e_pass "$name"
  return 0
}

e2e_assert_rc_nonzero() {
  local name="$1"
  local target="$2"
  shift 2
  local out rc
  out="$(e2e_exec_target "$target" "$@" 2>&1)"
  rc=$?
  if [ "$rc" -ne 0 ]; then
    e2e_pass "$name"
    return 0
  else
    e2e_fail "$name" "expected non-zero rc, got rc=0; out=$(printf '%s' "$out" | head -c 160)"
    return 1
  fi
}

e2e_assert_rc_in() {
  local name="$1"
  local allowed_csv="$2"
  local target="$3"
  shift 3
  local out rc
  out="$(e2e_exec_target "$target" "$@" 2>&1)"
  rc=$?
  case ",$allowed_csv," in
    *,"$rc",*)
      e2e_pass "$name"
      return 0
      ;;
    *)
      e2e_fail "$name" "expected rc in [$allowed_csv] got rc=$rc; out=$(printf '%s' "$out" | head -c 160)"
      return 1
      ;;
  esac
}

e2e_assert_json_expr() {
  local name="$1"
  local json_text="$2"
  local js_expr="$3"

  local ok
  ok="$(node -e "
    const raw = process.argv[1];
    const expr = process.argv[2];
    let d;
    try { d = JSON.parse(raw); } catch (e) { console.error('JSON_PARSE_ERR:' + e.message); process.exit(2); }
    const fn = new Function('d', 'return Boolean(' + expr + ');');
    if (!fn(d)) { console.error('PREDICATE_FALSE:' + expr); process.exit(1); }
    console.log('OK');
  " "$json_text" "$js_expr" 2>&1)"
  if [ $? -eq 0 ]; then
    e2e_pass "$name"
    return 0
  else
    e2e_fail "$name" "$ok (json=$(printf '%s' "$json_text" | head -c 160))"
    return 1
  fi
}

e2e_assert_cmd_json_expr() {
  local name="$1"
  local expected_rc="$2"
  local js_expr="$3"
  local target="$4"
  shift 4

  local out rc
  out="$(e2e_exec_target "$target" "$@" 2>&1)"
  rc=$?
  if [ "$rc" -ne "$expected_rc" ]; then
    e2e_fail "$name" "expected rc=$expected_rc got rc=$rc; out=$(printf '%s' "$out" | head -c 200)"
    return 1
  fi
  e2e_assert_json_expr "$name" "$out" "$js_expr"
}

e2e_assert_stdin_json_expr() {
  local name="$1"
  local expected_rc="$2"
  local js_expr="$3"
  local target="$4"
  local stdin_file="$5"
  shift 5

  local out rc
  out="$(e2e_exec_target_stdin "$target" "$stdin_file" "$@" 2>&1)"
  rc=$?
  if [ "$rc" -ne "$expected_rc" ]; then
    e2e_fail "$name" "expected rc=$expected_rc got rc=$rc; out=$(printf '%s' "$out" | head -c 200)"
    return 1
  fi
  e2e_assert_json_expr "$name" "$out" "$js_expr"
}

e2e_assert_gendemo_roundtrip() {
  local name="$1"
  local demo_arg="$2"
  local target="$3"
  shift 3

  local demo_file="$E2E_WORK_DIR/demo_${demo_arg}_${target}.bin"
  local rc
  e2e_exec_target "$target" --gen-demo "$demo_arg" > "$demo_file" 2>/dev/null
  rc=$?
  if [ "$rc" -ne 0 ]; then
    e2e_fail "$name" "--gen-demo $demo_arg failed rc=$rc"
    return 1
  fi
  local sz
  sz="$(e2e_file_bytes "$demo_file")"
  if [ "$sz" -lt 16 ]; then
    e2e_fail "$name" "--gen-demo $demo_arg emitted only $sz bytes (expected >= 16)"
    return 1
  fi
  local out
  out="$(e2e_exec_target_stdin "$target" "$demo_file" inspect - "$@" --json 2>&1)"
  rc=$?
  if [ "$rc" -ne 0 ]; then
    e2e_fail "$name" "roundtrip inspect of --gen-demo $demo_arg failed rc=$rc; out=$(printf '%s' "$out" | head -c 200)"
    return 1
  fi
  e2e_assert_json_expr "$name" "$out" "typeof d === 'object' && d !== null && d.rc === 0"
}

e2e_check_ominsp01_file() {
  local file="$1"
  node -e "
    const fs = require('node:fs');
    const b = fs.readFileSync(process.argv[1]);
    if (b.length < 48) process.exit(1);
    if (b.subarray(0, 8).toString('ascii') !== 'OMINSP01') process.exit(1);
    const p = Number(b.readBigUInt64LE(16));
    if (b.length !== 32 + p + 16) process.exit(1);
    if (b.subarray(b.length - 16, b.length - 8).toString('ascii') !== 'OMINSPED') process.exit(1);
  " "$file" 2>/dev/null
}

e2e_check_omsc01_file() {
  local file="$1"
  node -e "
    const fs = require('node:fs');
    const b = fs.readFileSync(process.argv[1]);
    if (b.length !== 672) process.exit(1);
    if (b.subarray(0, 6).toString('ascii') !== 'OMSC01') process.exit(1);
  " "$file" 2>/dev/null
}

e2e_assert_sha256_eq() {
  local name="$1"
  local file="$2"
  local expected="$3"
  local actual
  actual="$(e2e_sha256 "$file")"
  if [ "$actual" = "$expected" ]; then
    e2e_pass "$name"
    return 0
  else
    e2e_fail "$name" "sha256 mismatch: expected=$expected actual=$actual"
    return 1
  fi
}

e2e_check_purity_tree() {
  local dir="$1"
  local bad
  bad="$(find "$dir" \( -name '*.py' -o -name 'package.json' -o -name 'node_modules' \) 2>/dev/null || true)"
  if [ -n "$bad" ]; then
    printf 'PURITY_VIOLATION:\n%s\n' "$bad" >&2
    return 1
  fi
  return 0
}

e2e_check_macos_binary() {
  local name="$1"
  local bin_path="$2"
  local mode="$3" # "ng" or "omc"
  if [ ! -x "$bin_path" ]; then
    e2e_fail "$name" "missing executable $bin_path"
    return 1
  fi
  local sz
  sz="$(e2e_file_bytes "$bin_path")"
  if [ "$sz" -ge 204800 ]; then
    e2e_fail "$name" "binary size $sz >= 204800 bytes"
    return 1
  fi
  local fdesc
  fdesc="$(file "$bin_path")"
  if ! printf '%s' "$fdesc" | grep -q 'Mach-O 64-bit executable arm64'; then
    e2e_fail "$name" "unexpected file type: $fdesc"
    return 1
  fi
  local otool_out
  otool_out="$(otool -L "$bin_path" | tail -n +2 | awk '{print $1}')"
  local line
  for line in $otool_out; do
    if [ "$line" != "/usr/lib/libSystem.B.dylib" ]; then
      e2e_fail "$name" "disallowed dylib dependency: $line"
      return 1
    fi
  done
  if ! codesign -vvv "$bin_path" >/dev/null 2>&1; then
    e2e_fail "$name" "codesign -vvv failed for $bin_path"
    return 1
  fi
  e2e_pass "$name"
  return 0
}

e2e_check_linux_binary() {
  local name="$1"
  local target="$2"
  local out rc
  if e2e_is_local_linux; then
    out="$(
      bin="$E2E_LINUX_BIN"
      [ -x "$bin" ] || { echo "MISSING_BIN"; exit 1; }
      sz=$(wc -c < "$bin" | tr -d '[:space:]')
      [ "$sz" -lt 204800 ] || { echo "SIZE_TOO_BIG:$sz"; exit 1; }
      file "$bin"
      ldd "$bin" 2>&1 || true
    )"
    rc=$?
  else
    out="$(ssh -o ConnectTimeout=8 spark '
      bin=~/omega-inspector/build/omega-inspector-linux-arm64
      [ -x "$bin" ] || { echo "MISSING_BIN"; exit 1; }
      sz=$(wc -c < "$bin" | tr -d "[:space:]")
      [ "$sz" -lt 204800 ] || { echo "SIZE_TOO_BIG:$sz"; exit 1; }
      file "$bin"
      ldd "$bin" 2>&1 || true
    ')"
    rc=$?
  fi
  if [ "$rc" -ne 0 ]; then
    e2e_fail "$name" "linux binary check failed: $out"
    return 1
  fi
  if ! printf '%s' "$out" | grep -q 'ELF 64-bit LSB executable' || ! printf '%s' "$out" | grep -q 'statically linked'; then
    e2e_fail "$name" "expected static ARM64 ELF, got: $out"
    return 1
  fi
  if ! printf '%s' "$out" | grep -q 'not a dynamic executable'; then
    e2e_fail "$name" "expected ldd 'not a dynamic executable', got: $out"
    return 1
  fi
  e2e_pass "$name"
  return 0
}

e2e_get_free_port() {
  node -e "
    const net = require('node:net');
    const s = net.createServer();
    s.listen(0, '127.0.0.1', () => {
      console.log(s.address().port);
      s.close();
    });
  "
}

e2e_http_get() {
  local url="$1"
  curl -sS --max-time 5 -w '\n%{http_code}' "$url"
}

e2e_http_post() {
  local url="$1"
  local content_type="$2"
  local body_file="$3"
  curl -sS --max-time 5 -X POST -H "Content-Type: $content_type" --data-binary "@$body_file" -w '\n%{http_code}' "$url"
}
