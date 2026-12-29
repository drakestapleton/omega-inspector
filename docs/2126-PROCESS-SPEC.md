# 2126 Pure-Omega Engineering Process Specification (v1)

This specification defines the exact binary wire layouts, `OSC1IR` reuse boundary, mechanical Lean 4 lifting contract, binary IR mutant collider, capability-lease protocol, and two-tier autonomous landing protocol across the Omega and AIEN stack.

## 1. Architecture & Honest System Boundaries

1. **Zero-English Control, Verification, Lease, and Landing Planes:**
   All internal state transitions across intent specification (`OMIN01`), proof receipts (`OMRC01`), capability leases and telemetry (`OMFB01`), lowered IR verification/mutation (`OSC1IR`), and autonomous store landing (signed landing record v2) use fixed little-endian binary frames and cryptographic digests.
2. **Thin Edge Codecs for Human & LLM Boundaries:**
   - Local synthesis (`BCG-TR` on Spark GB10 `qwen3.6-35b-a3b-w4-mtp`) and frontier MCP harnesses sit behind a thin edge codec translating `OMIN01` + oracle diagnostics into model-native tokens/prompts and lowering candidate `.om` units into `OSC1IR` via `@ng front-ir`.
   - Public READMEs, papers, and release kits remain human-readable artifacts checked by `omega-receipt-lint` (until all Markdown/HTTP/HES/STARK checks are ported to pure `.om` with verified parity).
3. **Reuse Canonical `OSC1IR` (`omega-mv/seed/ng`):**
   - Do not invent a second binary IR. Reuse `omega-mv`'s canonical `OSC1IR` (`omega.ng.ir.v1`, version 9; `omega.ng.ir.v2`, version 10) produced by `@ng front-ir`, validated by `ngcheck`, and compiled by `@ng a64` / `@ng a64 macho`.
   - For `x86linux` targets (which `seed/ng/src/front.om` currently refuses with exit 64), `.om` remains the seed-bootstrap source compiled by pinned `omc`, while pure state-machine cores compile through `@ng front-ir` -> `OSC1IR` for mechanical Lean 4 lifting and binary IR mutation.
   - Keep `build/omega-inspector` strictly `< 204,800 B`; ship the Stage 1 pure-OM-2 binary process engine as the sibling static binary `build/omega-proc`.

---

## 2. Exact Binary Wire Layouts (Little-Endian)

### 2.1 `OMIN01` — Binary Intent Capsule (Fixed 256 Bytes)

| Offset | Size | Type | Field | Verification Rule |
|---|---|---|---|---|
| `0..7` | 8 | `[u8; 8]` | `magic` | Exact bytes `"OMIN01\0\0"` (`4f 4d 49 4e 30 31 00 00`) |
| `8..11` | 4 | `u32` | `version` | Must be `1` |
| `12..15` | 4 | `u32` | `cap_mask` | Non-zero target bitmask (`bit0=a64linux`, `bit1=x86linux`, `bit2=a64macos`, `bit3=gb10-sm121`) |
| `16..47` | 32 | `[u8; 32]` | `parent_head_sha256` | Parent git commit / parent `OMIN01` SHA-256 |
| `48..79` | 32 | `[u8; 32]` | `oracle_ir_sha256` | SHA-256 of the executable pure-Omega judge |
| `80..111` | 32 | `[u8; 32]` | `lean_inv_sha256` | SHA-256 of the required Lean 4 invariant obligations |
| `112..119` | 8 | `u64` | `mutant_class_mask` | Required mutation/fault classes (`bit0=pred_flip`, `bit1=const_off1`, `bit2=arith_swap`, `bit3=branch_invert`, `bit4=guard_drop`, `bit5=eagain_storm`, `bit6=emfile_inject`, `bit7=peer_kill`) |
| `120..127` | 8 | `u64` | `min_throughput_bps` | Minimum sustained throughput (bytes/sec) |
| `128..135` | 8 | `u64` | `max_p99_us` | Maximum p99 latency (microseconds) |
| `136..143` | 8 | `u64` | `max_rss_kib` | Maximum resident memory (KiB) |
| `144..151` | 8 | `u64` | `max_fd_delta` | Maximum open-FD delta (normally `0`) |
| `152..159` | 8 | `u64` | `max_xid_delta` | Maximum GPU XID error delta (must be `0` on GPU workloads) |
| `160..167` | 8 | `u64` | `min_mutants` | Minimum required `ngcheck`-valid IR mutants generated & killed (`>= 1`) |
| `168..175` | 8 | `u64` | `created_ns` | UTC creation timestamp (nanoseconds) |
| `176..223` | 48 | `[u8; 48]` | `reserved` | Must be all `0x00` |
| `224..255` | 32 | `[u8; 32]` | `self_sha256` | `SHA-256("OMIN01_SEAL_V1\0" \|\| frame[0..224])` |

Any length mismatch, non-zero reserved byte, `cap_mask == 0`, `min_mutants == 0`, or 1-bit tamper returns `rc = 61`.

### 2.2 `OMRC01` — Binary Proof-Receipt Capsule (Fixed 512 Bytes)

| Offset | Size | Type | Field | Verification Rule |
|---|---|---|---|---|
| `0..7` | 8 | `[u8; 8]` | `magic` | Exact bytes `"OMRC01\0\0"` (`4f 4d 52 43 30 31 00 00`) |
| `8..11` | 4 | `u32` | `version` | Must be `1` |
| `12..15` | 4 | `u32` | `flags` | Must be `0x0F` (`bit0=fresh_clone_ok`, `bit1=lean_verified`, `bit2=mutants_100pct`, `bit3=budget_met`) |
| `16..47` | 32 | `[u8; 32]` | `omin01_sha256` | SHA-256 of the governing 256-byte `OMIN01` capsule |
| `48..79` | 32 | `[u8; 32]` | `omir_sha256` | SHA-256 of canonical `OSC1IR` binary |
| `80..111` | 32 | `[u8; 32]` | `projected_om_sha256` | SHA-256 of the `.om` source/projection |
| `112..143` | 32 | `[u8; 32]` | `compiler_pin_sha256` | SHA-256 of pinned `omc`/`ng` compiler binary |
| `144..175` | 32 | `[u8; 32]` | `output_bin_sha256` | SHA-256 of compiled target binary |
| `176..207` | 32 | `[u8; 32]` | `lean_env_sha256` | SHA-256 of lifted Lean 4 proof + axiom-check receipt |
| `208..239` | 32 | `[u8; 32]` | `fresh_clone_sha256` | SHA-256 of fresh-clone gate tree / manifest |
| `240..247` | 8 | `u64` | `sorry_count` | Must be `0` (`rc = 64` otherwise) |
| `248..255` | 8 | `u64` | `axiom_mask` | Core axioms only (`<= 7`: `propext=1`, `Classical.choice=2`, `Quot.sound=4`; `rc = 64` otherwise) |
| `256..263` | 8 | `u64` | `mutants_generated` | Must be `>= 1` (`rc = 63` otherwise) |
| `264..271` | 8 | `u64` | `mutants_killed` | Must equal `mutants_generated` (`rc = 63` otherwise) |
| `272..279` | 8 | `u64` | `mutant_classes_hit` | Bitmask of mutant & fault classes actually generated & killed |
| `280..287` | 8 | `u64` | `meas_throughput_bps` | Measured sustained throughput (bytes/sec) |
| `288..295` | 8 | `u64` | `meas_p99_us` | Measured p99 latency (microseconds) |
| `296..303` | 8 | `u64` | `meas_rss_kib` | Measured max RSS (KiB) |
| `304..311` | 8 | `u64` | `meas_fd_delta` | Measured open-FD delta |
| `312..319` | 8 | `u64` | `meas_xid_delta` | Measured GPU XID error delta |
| `320..327` | 8 | `u64` | `sealed_ns` | UTC sealing timestamp (nanoseconds) |
| `328..383` | 56 | `[u8; 56]` | `reserved` | Must be all `0x00` |
| `384..415` | 32 | `[u8; 32]` | `signer_pubkey` | Raw 32-byte RFC 8032 Ed25519 public key |
| `416..447` | 32 | `[u8; 32]` | `payload_sha256` | `SHA-256("OMRC01_SEAL_V1\0" \|\| frame[0..416])` |
| `448..511` | 64 | `[u8; 64]` | `ed25519_sig` | RFC 8032 Ed25519 signature over `"OMRC01_SIG_V1\0" \|\| payload_sha256` (46 bytes) |

Verifier exit codes: `0` PASS, `61` tamper/malformed/reserved-nonzero, `62` Ed25519 signature or pubkey mismatch, `63` mutant-kill failure, `64` Lean `sorry != 0` or non-core axiom, `65` `OMIN01` digest/class/budget mismatch.

### 2.3 `OMFB01` — Binary Capability Lease & Telemetry Frame (Fixed 256 Bytes)

| Offset | Size | Type | Field | Description |
|---|---|---|---|---|
| `0..7` | 8 | `[u8; 8]` | `magic` | Exact bytes `"OMFB01\0\0"` (`4f 4d 46 42 30 31 00 00`) |
| `8..11` | 4 | `u32` | `version` | Must be `1` |
| `12..15` | 4 | `u32` | `op` | `1=ACQUIRE`, `2=RENEW`, `3=RELEASE`, `4=RECLAIM_DEAD`, `5=TELEMETRY`, `6=BUDGET_BREACH` |
| `16..19` | 4 | `u32` | `resource_id` | `1=gb10-sm121:18091`, `2=grace-cpu`, `3=exit-pool`, `4=remote-node` |
| `20..23` | 4 | `u32` | `holder_pid` | OS PID of lease holder (`0` if telemetry/remote) |
| `24..31` | 8 | `u64` | `seq` | Monotonic hash-chain sequence number |
| `32..39` | 8 | `u64` | `ts_ns` | Event UTC timestamp (nanoseconds) |
| `40..47` | 8 | `u64` | `expires_ns` | Lease expiry UTC timestamp (nanoseconds) |
| `48..79` | 32 | `[u8; 32]` | `prev_sha256` | SHA-256 of previous 256-byte `OMFB01` frame (32 zero bytes at `seq=0`) |
| `80..111` | 32 | `[u8; 32]` | `ref_sha256` | Linked `OMIN01` SHA-256 (for `BUDGET_BREACH` auto-emitted repair intent) or target hash |
| `112..119` | 8 | `u64` | `metric_throughput_bps` | Live measured throughput |
| `120..127` | 8 | `u64` | `metric_p99_us` | Live measured p99 latency |
| `128..135` | 8 | `u64` | `metric_rss_kib` | Live measured RSS |
| `136..143` | 8 | `u64` | `metric_temp_mc` | Live GPU temperature (mC) or FD delta |
| `144..151` | 8 | `u64` | `metric_xid_delta` | Live GPU XID error delta |
| `152..159` | 8 | `u64` | `holder_tag` | Numeric holder ID (aligned with `omdrv_lease_broker` holder IDs) |
| `160..191` | 32 | `[u8; 32]` | `signer_pubkey` | Raw 32-byte RFC 8032 Ed25519 public key |
| `192..255` | 64 | `[u8; 64]` | `ed25519_sig` | RFC 8032 Ed25519 signature over `"OMFB01_SIG_V1\0" \|\| SHA-256(frame[0..192])` |

---

## 3. Two-Tier Autonomous Landing (signed landing record v2)

- Existing signed landing record v1 records (`receipt` + `verdict` digests) remain verifiable forever for chain backward compatibility.
- New signed landing record v2 records retire `VERDICT_FILE` and carry `omrc01 <64-hex-sha256>` + `omin01 <64-hex-sha256>` directly.
- Before accepting any signed landing record v2 landing by a granted Spark engine subkey, `ipl` enforces:
  1. Valid active non-revoked `GRANT` signed by the root owner key (Mac owner key via `ssh -A`) covering the branch with `until > now + 120s`.
  2. Strict `OMRC01` binary verification (`sorry_count = 0`, `axiom_mask <= 7`, `mutants_killed == mutants_generated >= 1`, valid Ed25519 signature matching the granted engine subkey, and `OMIN01` physical budget compliance).
- Root actions (`init`, `grant`, `revoke`, `successor`, `mend`) and `/srv/aien-keep` Harness Lock updates remain strictly gated on the owner's Mac key / explicit same-session operator authorization.
