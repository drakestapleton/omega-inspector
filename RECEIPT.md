# Verification Receipt — `omega-inspector` v1.0

- **Date:** `2026-11-30`
- **Language & Purity:** `100%` pure seeded `OM-2` (`0` `.c` files, `0` `.h` files, `0` `gcc`, `0` runtime Python, `0` `node_modules`).
- **License:** `Apache-2.0 WITH LLVM-exception` (`LICENSE` SHA-256 `c4cdd93ac70fe25b664c71dff5380032ad3d6b0b4474c43ad4d0edf7c7881fb2`) + 9-mark `NOTICE`.

## 1. Binary Budget & Artifact Digests

| Artifact | Platform | Compiler Path | Size (Bytes) | Budget (`< 204,800 B`) | Status |
|---|---|---|---|---|---|
| `build/omega-inspector` | macOS Apple Silicon ARM64 | `@ng front-ir \| @ng opt \| @ng a64 macho` | `198,928` | `5,872 B` margin | **PASS** |
| `build/omega-inspector-cli` | macOS Apple Silicon ARM64 | `omc` (`target a64macos`) | `198,896` | `5,904 B` margin | **PASS** |
| `build/omega-inspector-linux-arm64` | Linux AArch64 (Spark / Pi 5) | `~/canon/omega-mv/seed/out/omc` static ELF | `170,380` | `34,420 B` margin | **PASS** |

## 2. Three-Node Bit-Exact `672 B` `OMSC01` Capsule Parity

Command executed identically on all 3 hardware nodes:

```sh
omega-inspector --gen-demo poset | omega-inspector bisect - --capsule-out cap.omp --json
omega-inspector verify-capsule cap.omp
```

| Hardware Node | Architecture / OS | Capsule Size | SHA-256 | Tamper Control (`rc=61`) |
|---|---|---|---|---|
| MacBook Pro | Apple Silicon ARM64 / macOS | `672 B` | `b36e1dd5f6ff918c7d6cd558cca41a34895d3d6e1e23a52c2d52699624f43129` | **PASS** |
| DGX Spark | Grace ARM64 / Linux (Host CPU) | `672 B` | `b36e1dd5f6ff918c7d6cd558cca41a34895d3d6e1e23a52c2d52699624f43129` | **PASS** |
| Raspberry Pi 5 (`hub`) | Cortex-A76 ARM64 / Linux | `672 B` | `b36e1dd5f6ff918c7d6cd558cca41a34895d3d6e1e23a52c2d52699624f43129` | **PASS** |

## 3. Automated Test Suites & Real-Mouse Browser HUD Verification

- **Pure-`OM-2` Unit & CLI Smoke (`sh tests/unit/run_unit.sh`):**
  - macOS ARM64: `PASS` (`4/4` unit binaries + all CLI/fixture/tamper/regression checks).
  - DGX Spark Linux AArch64: `PASS` (`4/4` unit binaries + all CLI/fixture/tamper/regression checks).
- **4-Tier E2E Suite (`sh tests/e2e/run_e2e.sh`):**
  - `E2E_SUMMARY: PASS=204 FAIL=0 SKIP=1 (tier=all target=macos)` (`W7` live wiring executed separately below).
- **Real-Mouse Chrome CDP Browser HUD Check (`tests/e2e/hud_cdp_test.mjs`):**
  - `HUD_CDP_PASS: mode=live-bin requests=16 external=0 controls=all_pointer`
  - Exercised real mouse clicks on `Home`, `Back`, `Forward`, `Reload`, `?` tutorial + `2-SAT` example, all 7 presets (`1.CF`–`7.PNP`), drag-and-drop/paste `Analyze`, `Verify`, and `Tamper` (`rc=61`) with `0` console/page errors and `0` external network requests.

## 4. Live System Wiring & Host Telemetry (Zero Kernel Xid Events)

- **`omega-fleet` (`spark:git/omega-fleet.git` `55fbe4b`):** Wired `POST /api/v1/droids/trace-audit` on live Spark `fleetd` (`:18500`) to run `~/.local/bin/omega-inspector inspect /tmp/omega-fleet-state/live.omtr --json --capsule-out /tmp/omega-fleet-state/live.omp`. Live capsule verified `PASS` (`672 B`, `omh08_x0=0x6b78159de343c923`, `root_digest=0xcdc04a47d2d50548`).
- **`hop` (`spark:git/hop.git` `b05edac`):** Added `Omega/tests/check-inspector-mac.sh` (`HOP_OMEGA_INSPECTOR_GATE: PASS (scan + OMTR01 + 672B OMSC01 rc=61 tamper)`).
- **Spark `omega-router` (`127.0.0.1:18090`):** Live passive causal audit verified `PASS` (`672 B` capsule `omh08_x0=0x46039eb5a47fd4a2`, `root_digest=0x286b71d9f78a389b`) with `0` kernel Xid events before and `0` after (host-CPU passive audit only; no silicon kernel executed; `verdict: NOT_RUN` for GPU compute).

## 5. Formal Verification & Audit Gates

- **Lean 4.36.0 (`proofs/OmegaInspectorComposition.lean`):**
  - `12/12` theorems checked on Spark `Lean 4.36.0` (`LEAN_RC=0`, `0 sorry`, `0 native_decide`).
  - axioms: [propext, Classical.choice, Quot.sound] (`[]` axiom-free on 10 of 12 theorems; `[propext, Quot.sound]` on `skew_conflict_witness`; `[propext, Classical.choice, Quot.sound]` on `cristian_skew_consistent_iff`).
  - Broken-model negative controls refuted (`4/4`): `neg_control_tampered_capsule_rejected`, `neg_control_bad_wire_mac_rejected`, `neg_control_shannon_trap_rejected`, `neg_control_unapproved_mutation_rejected`.
- **Wolfram (`receipts/wolfram_omega_inspector_checks.md`):** `10/10` exact checks passed with `0` warnings.
- **Related Published Zenodo DOIs (Verified HTTP `200`):**
  - Paper #14 (`omega-trace`): https://doi.org/10.5281/zenodo.24665522
  - Paper #18 (`omega-pnp`): https://doi.org/10.5281/zenodo.24666789
