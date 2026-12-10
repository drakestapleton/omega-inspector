# `omega-inspector` — Fail-Closed Epistemic Gatekeeper (`OMSC01`)

**The fail-closed epistemic gatekeeper for an AlphaZero-style deterministic self-play habitat on bare silicon: audits 672-byte `OMSC01` proof capsules, runs static `.om` hazard scanning, and computes exact minimax poset bisection in a single `< 200 KiB` pure seeded `OM-2` binary.**

## Machine-Native Epistemic Gatekeeper

In a closed-loop compounding system where autonomous agents write code, run silicon experiments, and emit formal receipts without human babysitting, every artifact must clear a deterministic, fail-closed gatekeeper before it can compound. `omega-inspector` replaces log guesswork and manual review with seven exact mathematical engines compiled into one zero-dependency native binary (`198,928` bytes on Apple Silicon macOS; `170,380` bytes static ELF on Linux AArch64—zero C, zero `gcc`, zero `libc` runtime on Linux, zero Python, zero `node_modules`).

Point `omega-inspector` at any `.om` source file, native Omega wire telemetry (`OMTR01`, `.omch6`, `OMINSP01`), or plain-text trace (`JSONL`, HTTP logs, `TSV`, `DIMACS CNF`): it statically rejects `.om` register-pressure, Zeon retry-trap, and grammar hazards before compilation, separates true causal coupling from shared load spikes without synchronized clocks, computes optimal minimax poset bisect plans without falling into the greedy Shannon-entropy trap, and seals every verdict in a 672-byte `OMSC01` proof capsule (where flipping even 1 bit fails closed with exit code `61`).

### Non-Negotiable Epistemic Floor

- **Lean 4:** `0 sorry`, `0 native_decide`, `-DwarningAsError=true`, standard core axioms only (`[propext, Classical.choice, Quot.sound]`), plus `4/4` refuted broken-model negative controls.
- **Mutation & Tamper Kills:** 1-bit `OMSC01` capsule tamper (`rc=61`), bad wire MAC, Shannon-trap refusal, and unapproved mutation refusal are mandatory load-bearing gates.
- **Multi-Node Parity & Honest Boundaries:** 3-node bit-exact `672 B` `.omp` parity across Apple Silicon, DGX Spark, and Pi 5 (`b36e1dd5...`), zero kernel Xid delta on passive host audits, and explicit `NOT_RUN` labeling wherever GPU compute is not exercised.

### Quick Examples

```sh
# 1. Inspect a live JSONL/HTTP log, TSV, DIMACS CNF, or OMTR01 trace (auto-detected)
omega-inspector inspect ./service.jsonl --json --capsule-out audit.omp

# 2. Scan a pure Omega (.om) file for Zeon retry traps, register pressure, and grammar hazards
omega-inspector scan ./worker.om --strict

# 3. Compute the optimal minimax bisect plan (never mutates live files unless --auto-apply is passed)
omega-inspector --gen-demo poset | omega-inspector bisect - --capsule-out bisect.omp --json

# 4. Verify the 672-byte proof capsule (1-bit tamper returns rc=61)
omega-inspector verify-capsule bisect.omp

# 5. Open the embedded local mouse-first HUD (zero external requests, zero trackers)
omega-inspector ui --port 18510
# Then open http://127.0.0.1:18510

# 6. Install the pre-commit hook across your local pure-Omega git repos
sh scripts/install-hooks.sh
```

## Unified Architecture (7 Engines in `< 200 KiB` Pure Seeded `OM-2`)

| Engine | Paper / Foundation | What It Detects or Certifies |
|---|---|---|
| **Clock-Free Causal Controller** | Paper #11 | Cycle-free causal DAGs & exact Cristian integer skew bounds (`lo <= hi`; conflict `rc=4`) |
| **Bell / SHUF / PRBX** | Paper #12 | Separates true cross-service coupling from shared-load confounders (`seed=822781`) |
| **Clock-Free Layers & MDL** | Paper #13 | Exact finite-state FIFO-6 / mailbox-8 / MDL compressibility verification |
| **Trace, `k=16` Derangement, Hall-Cut & MDC** | Papers #14 & #16 | `OMTR01` wire authenticity, `k=16` affine shuffle (`5i+3 mod 16`), DROP join, op-14 retry orientation, Hall capacity bottlenecks (`<= 16` slots), MDC cache-coherence bugs |
| **MR-MoE Async Cascade & `.omch6`** | Paper #15 | Multi-rate `1:1/1:4/1:16` causal lag vs acausal refusal (`DELTA=0`) + `.omch6` quantization audit |
| **1/3–2/3 + Fredman Minimax Poset Bisect** | Paper #17 | Exact linear-extension bisection avoiding the `G_5*` Shannon-entropy trap (`{0,2}` depth `4` vs `{1,4}` depth `5`) |
| **P vs NP Zeon/Witt Certificate & Static `.om` Scan** | Paper #18 | Exact 2-SAT solver, Witt 3-CNF ghost detection, and static `.om` Zeon retry-trap / register-pressure scanner |

## Build & Install

### macOS Apple Silicon (Zero Apple Signing Fee)

```sh
# From source (requires pinned pure-Omega omc at ~/.local/bin/omc)
sh build.sh macos
install -m 755 build/omega-inspector ~/.local/bin/omega-inspector
codesign -s - -f ~/.local/bin/omega-inspector
```

Or via the Interplane Homebrew tap (`drakestapleton/omega`):

```sh
brew tap drakestapleton/omega https://interplane.io/drakestapleton/homebrew-omega.git
brew install omega-inspector
```

### Linux AArch64 (DGX Spark / Raspberry Pi 5)

```sh
sh build.sh linux
install -m 755 build/omega-inspector-linux-arm64 ~/.local/bin/omega-inspector
```

## Verification Summary (See [RECEIPT.md](RECEIPT.md))

| Gate | Result | Evidence |
|---|---|---|
| Binary size budget (`< 204,800 B`) | **PASS** (`198,928 B` macOS NG; `170,380 B` Linux ELF) | `sh build.sh macos` / `sh build.sh linux` |
| Pure-`OM-2` unit & CLI smoke suite | **PASS** (100% on macOS & DGX Spark) | `sh tests/unit/run_unit.sh` |
| 4-Tier E2E suite (`tier1`–`tier4`) | **PASS** (`204/204`, `0` failures) | `sh tests/e2e/run_e2e.sh` |
| Real-mouse Chrome CDP HUD check | **PASS** (`requests=16`, `external=0`, `controls=all_pointer`) | `tests/e2e/hud_cdp_test.mjs` |
| 3-Node bit-exact `672 B` `.omp` parity | **PASS** (`b36e1dd5f6ff918c7d6cd558cca41a34895d3d6e1e23a52c2d52699624f43129`) | MacBook ARM64 + DGX Spark + Pi 5 `hub` |
| Live production wiring (`omega-fleet`, `hop`, `omega-router`) | **PASS** (host-CPU passive audit; `0` new kernel Xid events; verified `672 B` live capsules) | `omega-fleet` `55fbe4b`, `hop` `b05edac`, `:18090` |
| Lean 4.36.0 composition proof | **PASS** (`12/12` theorems, `0 sorry`, `0 native_decide`, axioms: [propext, Classical.choice, Quot.sound], `4` broken-model negative controls refuted) | [proofs/OmegaInspectorComposition.lean](proofs/OmegaInspectorComposition.lean) |
| Wolfram symbolic/numeric verification | **PASS** (`0` warnings) | [receipts/wolfram_omega_inspector_checks.md](receipts/wolfram_omega_inspector_checks.md) |

## License & Trade Names

Licensed under **Apache-2.0 WITH LLVM-exception** (see [LICENSE](LICENSE)). Trade-name reservations are listed in [NOTICE](NOTICE).
