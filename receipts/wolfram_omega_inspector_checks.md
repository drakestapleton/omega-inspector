# Wolfram Language Verification Receipt — `omega-inspector` v1.0

- **Tool:** `WolframLanguageEvaluator` (stateless kernel, `0` warnings)
- **Date:** `2026-11-30`
- **Scope:** Exact arithmetic, prime-field, derangement, poset minimax, Cristian skew, and binary-budget verification for `omega-inspector` v1.0.

## Verified Results

| Check | Exact Expression | Wolfram Output | Status |
|---|---|---|---|
| Goldilocks prime modulus | `p = 2^64 - 2^32 + 1`, `PrimeQ[p]` | `18446744069414584321`, `True` | PASS |
| `< 200 KiB` budget | `200 * 1024` | `204800` bytes | PASS |
| macOS ARM64 NG binary | `204800 - 198928` | `198928` B (`5872` B headroom) | PASS |
| Linux AArch64 ELF binary | `204800 - 170380` | `170380` B (`34420` B headroom) | PASS |
| `OMSC01` proof capsule | `64 + 128 + 416 + 64` | `672` bytes exact | PASS |
| `k=16` local derangement | `pi(i) = Mod[5 i + 3, 16]` | `isBij16 = True`, `fixedPts16 = 0` | PASS |
| `G_5*` linear extensions | `0<1, 0<3, 2<3, 2<4` | `16` linear extensions | PASS |
| `G_5*` Shannon-trap separation | `{0,2}` vs `{1,4}` | Both `(8,8)`; `{0,2}` depth `4` vs `{1,4}` trap depth `5` | PASS |
| Hall capacity mask ceiling | `2^16 - 1` | `65535` (`16` slots) | PASS |
| Cristian skew conflict witness | `lo = 120 - 110`, `hi = 105 - 100` | `lo = 10 > hi = 5` (`True`) | PASS |
