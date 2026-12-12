#!/bin/sh
set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
BUILD_DIR="$ROOT/build"
mkdir -p "$BUILD_DIR"

MODE="${1:-auto}"
UNAME_S="$(uname -s)"

if [ "$MODE" = "auto" ]; then
  if [ "$UNAME_S" = "Darwin" ]; then
    MODE="macos"
  else
    MODE="linux"
  fi
fi

OS_MACOS_NG="$ROOT/src/os/os_macos_ng.om"
OS_MACOS_OMC="$ROOT/src/os/os_macos_omc.om"
OS_LINUX="$ROOT/src/os/os_linux.om"

REST_LIST="
$ROOT/src/core/codec.om
$ROOT/src/core/ingest.om
$ROOT/src/core/eng_clockfree.om
$ROOT/src/core/eng_bell_mrmoe.om
$ROOT/src/core/eng_trace_hall.om
$ROOT/src/core/eng_poset_bisect.om
$ROOT/src/core/eng_pnp_zeon.om
$ROOT/src/core/capsule.om
"

file_size() {
  if [ "$UNAME_S" = "Darwin" ]; then
    stat -f%z "$1"
  else
    stat -c%s "$1"
  fi
}

ensure_ng_macos() {
  NG_BIN="${NG_BIN:-$BUILD_DIR/.ng-macos}"
  if [ -x "$NG_BIN" ]; then
    return 0
  fi
  omc_bin="${OMC:-$HOME/.local/bin/omc}"
  mv_dir="${OMEGA_MV_DIR:-$HOME/workspace/omega-mv}"
  if [ ! -x "$omc_bin" ]; then
    echo "ERROR: omc not executable at $omc_bin" >&2
    exit 1
  fi
  if [ ! -f "$mv_dir/seed/ng/ng.units" ]; then
    echo "ERROR: missing $mv_dir/seed/ng/ng.units (set OMEGA_MV_DIR or NG_BIN)" >&2
    exit 1
  fi
  tmp_ng_src="$BUILD_DIR/.ng_bootstrap.om.tmp"
  {
    printf 'target a64macos\n'
    while read -r _ p; do
      [ -n "$p" ] && cat "$mv_dir/$p"
    done < "$mv_dir/seed/ng/ng.units"
  } > "$tmp_ng_src"
  "$omc_bin" < "$tmp_ng_src" > "$NG_BIN.tmp"
  rm -f "$tmp_ng_src"
  chmod +x "$NG_BIN.tmp"
  codesign -s - -f "$NG_BIN.tmp" >/dev/null
  mv -f "$NG_BIN.tmp" "$NG_BIN"
  echo "BOOTSTRAPPED $NG_BIN ($(file_size "$NG_BIN") bytes)"
}

compile_ng_macos() {
  out_bin="$1"
  ensure_ng_macos
  tmp_src="$BUILD_DIR/.ng_src.om.tmp"
  tmp_ir="$BUILD_DIR/.ng_ir.tmp"
  tmp_opt="$BUILD_DIR/.ng_opt.tmp"
  tmp_bin="$out_bin.tmp"

  {
    printf 'target macos\nom2\n'
    cat "$ROOT/src/core/defs.om" "$OS_MACOS_NG" $REST_LIST "$ROOT/src/core/hud_html.om" "$ROOT/src/core/app.om"
  } > "$tmp_src"

  set +e
  { printf '@ng front-ir\n'; cat "$tmp_src"; } | "$NG_BIN" > "$tmp_ir"
  rc1=$?
  set -e
  if [ "$rc1" -ne 0 ]; then
    rm -f "$tmp_src" "$tmp_ir" "$tmp_opt" "$tmp_bin"
    echo "ERROR: @ng front-ir failed (rc=$rc1)" >&2
    exit "$rc1"
  fi

  set +e
  { printf '@ng opt\n'; cat "$tmp_ir"; } | "$NG_BIN" > "$tmp_opt"
  rc2=$?
  set -e
  if [ "$rc2" -ne 0 ]; then
    rm -f "$tmp_src" "$tmp_ir" "$tmp_opt" "$tmp_bin"
    echo "ERROR: @ng opt failed (rc=$rc2)" >&2
    exit "$rc2"
  fi

  set +e
  { printf '@ng a64 macho\n'; cat "$tmp_opt"; } | "$NG_BIN" > "$tmp_bin"
  rc3=$?
  set -e
  rm -f "$tmp_src" "$tmp_ir" "$tmp_opt"
  if [ "$rc3" -ne 0 ]; then
    rm -f "$tmp_bin"
    echo "ERROR: @ng a64 macho failed (rc=$rc3)" >&2
    exit "$rc3"
  fi

  chmod +x "$tmp_bin"
  codesign --force --sign - "$tmp_bin" >/dev/null
  sz="$(file_size "$tmp_bin")"
  mv -f "$tmp_bin" "$out_bin"
  echo "BUILT $out_bin (${sz} bytes, @ng a64 macho)"
  if [ "$sz" -ge 204800 ]; then
    echo "ERROR: binary $out_bin >= 204800 bytes ($sz)" >&2
    exit 1
  fi
}

compile_omc() {
  plat="$1"
  out_bin="$2"
  include_app="$3"
  include_hud="$4"
  extra_om="${5:-}"

  if [ "$plat" = "macos" ]; then
    omc_bin="${OMC:-$HOME/.local/bin/omc}"
    os_shim="$OS_MACOS_OMC"
    hdr="target a64macos
om2"
  else
    if [ -n "${OMC:-}" ]; then
      omc_bin="$OMC"
    elif [ -x "$HOME/omega-mv/seed/out/omc" ]; then
      omc_bin="$HOME/omega-mv/seed/out/omc"
    elif [ -x "$HOME/canon/omega-mv/seed/out/omc" ]; then
      omc_bin="$HOME/canon/omega-mv/seed/out/omc"
    else
      omc_bin="$HOME/.local/bin/omc"
    fi
    os_shim="$OS_LINUX"
    hdr="om2"
  fi

  if [ ! -x "$omc_bin" ]; then
    echo "ERROR: omc not executable at $omc_bin" >&2
    exit 1
  fi

  tmp_src="$BUILD_DIR/.concat_unit.om.tmp"
  tmp_bin="$out_bin.tmp"

  {
    printf '%s\n' "$hdr"
    cat "$ROOT/src/core/defs.om" "$os_shim" $REST_LIST
    if [ "$include_hud" = "1" ]; then
      cat "$ROOT/src/core/hud_html.om"
    fi
    if [ "$include_app" = "1" ]; then
      cat "$ROOT/src/core/app.om"
    fi
    if [ -n "$extra_om" ]; then
      cat "$extra_om"
    fi
  } > "$tmp_src"

  set +e
  "$omc_bin" < "$tmp_src" > "$tmp_bin"
  rc=$?
  set -e
  if [ "$rc" -ne 0 ]; then
    rm -f "$tmp_bin"
    echo "ERROR: omc failed (rc=$rc) on $tmp_src" >&2
    exit "$rc"
  fi
  rm -f "$tmp_src"

  chmod +x "$tmp_bin"
  if [ "$plat" = "macos" ]; then
    codesign -s - -f "$tmp_bin" >/dev/null
  fi
  sz="$(file_size "$tmp_bin")"

  mv -f "$tmp_bin" "$out_bin"
  echo "BUILT $out_bin (${sz} bytes)"
  if [ "$sz" -ge 204800 ]; then
    echo "ERROR: binary $out_bin >= 204800 bytes ($sz)" >&2
    exit 1
  fi
}

compile_proc() {
  plat="$1"
  out_bin="$2"
  if [ "$plat" = "macos" ]; then
    omc_bin="${OMC:-$HOME/.local/bin/omc}"
    hdr="target a64macos
om2"
  else
    if [ -n "${OMC:-}" ]; then
      omc_bin="$OMC"
    elif [ -x "$HOME/omega-mv/seed/out/omc" ]; then
      omc_bin="$HOME/omega-mv/seed/out/omc"
    elif [ -x "$HOME/canon/omega-mv/seed/out/omc" ]; then
      omc_bin="$HOME/canon/omega-mv/seed/out/omc"
    else
      omc_bin="$HOME/.local/bin/omc"
    fi
    hdr="om2"
  fi
  if [ ! -x "$omc_bin" ]; then
    echo "ERROR: omc not executable at $omc_bin" >&2
    exit 1
  fi
  tmp_src="$BUILD_DIR/.proc_unit.om.tmp"
  tmp_bin="$out_bin.tmp"
  {
    printf '%s\n' "$hdr"
    cat "$ROOT/src/proc/crypto/sha256.om" \
        "$ROOT/src/proc/crypto/sha512.om" \
        "$ROOT/src/proc/crypto/ed25519.om" \
        "$ROOT/src/proc/crypto/ed_sign.om" \
        "$ROOT/src/proc/proc_defs.om" \
        "$ROOT/src/proc/proc_io.om" \
        "$ROOT/src/proc/proc_capsules.om" \
        "$ROOT/src/proc/proc_ir.om" \
        "$ROOT/src/proc/osc1ir_evolve.om" \
        "$ROOT/src/proc/proc_main.om"
  } > "$tmp_src"
  set +e
  "$omc_bin" < "$tmp_src" > "$tmp_bin"
  rc=$?
  set -e
  if [ "$rc" -ne 0 ]; then
    rm -f "$tmp_bin"
    echo "ERROR: omc failed (rc=$rc) on $tmp_src" >&2
    exit "$rc"
  fi
  rm -f "$tmp_src"
  chmod +x "$tmp_bin"
  if [ "$plat" = "macos" ]; then
    codesign -s - -f "$tmp_bin" >/dev/null
  fi
  sz="$(file_size "$tmp_bin")"
  mv -f "$tmp_bin" "$out_bin"
  echo "BUILT $out_bin (${sz} bytes)"
  if [ "$sz" -ge 204800 ]; then
    echo "ERROR: binary $out_bin >= 204800 bytes ($sz)" >&2
    exit 1
  fi
}

if [ "$MODE" = "test-unit" ]; then
  test_om="${2:?usage: build.sh test-unit <test.om> <out_bin>}"
  out_bin="${3:?usage: build.sh test-unit <test.om> <out_bin>}"
  if [ "$UNAME_S" = "Darwin" ]; then
    plat="macos"
  else
    plat="linux"
  fi
  compile_omc "$plat" "$out_bin" 0 0 "$test_om"
  exit 0
fi

if [ "$MODE" = "proc" ]; then
  if [ "$UNAME_S" = "Darwin" ]; then
    compile_proc "macos" "$BUILD_DIR/omega-proc"
  else
    compile_proc "linux" "$BUILD_DIR/omega-proc-linux-arm64"
    cp -f "$BUILD_DIR/omega-proc-linux-arm64" "$BUILD_DIR/omega-proc"
  fi
  exit 0
fi

if [ "$MODE" = "macos" ]; then
  compile_ng_macos "$BUILD_DIR/omega-inspector"
  compile_omc "macos" "$BUILD_DIR/omega-inspector-cli" 1 0
  compile_proc "macos" "$BUILD_DIR/omega-proc"
elif [ "$MODE" = "macos-cli" ]; then
  compile_omc "macos" "$BUILD_DIR/omega-inspector-cli" 1 0
elif [ "$MODE" = "linux" ]; then
  compile_omc "linux" "$BUILD_DIR/omega-inspector-linux-arm64" 1 1
  compile_proc "linux" "$BUILD_DIR/omega-proc-linux-arm64"
  if [ "$UNAME_S" != "Darwin" ]; then
    cp -f "$BUILD_DIR/omega-inspector-linux-arm64" "$BUILD_DIR/omega-inspector"
    cp -f "$BUILD_DIR/omega-proc-linux-arm64" "$BUILD_DIR/omega-proc"
  fi
else
  echo "Usage: $0 [auto|macos|macos-cli|linux|proc|test-unit <test.om> <out_bin>]" >&2
  exit 2
fi
