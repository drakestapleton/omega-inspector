#!/usr/bin/env node
import fs from 'node:fs';
import path from 'node:path';

// Standalone opaque-box fixture generator & verifier for omega-inspector E2E tests.
// Zero external dependencies; uses BigInt & Buffer only.

const OMTR_CALIB_DEF = 5714315451691355185n; // 0x4f4d53a0a896cc31
const OMTR_MIX64_INIT = 1469598103934665603n; // 19 digits (omega_trace.om:197)
const FNV64_OFFSET = 0xcbf29ce484222325n; // 14695981039346656037n
const FNV64_PRIME = 0x100000001b3n; // 1099511628211n
const U64_MASK = 0xffffffffffffffffn;

// OMSC01 Goldilocks & SplitMix64 constants (omsci_core.om:28-34)
const GF_P = 0xffffffff00000001n;
const GENESIS_H = 0x4f4d534330310000n;
const OMSC_P1 = 0x243f6a8885a308d3n;
const OMSC_P2 = 0x13198a2e03707344n;

export function omtrMix64(buf, start = 0, end = buf.length) {
  let acc = OMTR_MIX64_INIT;
  for (let i = start; i < end; i++) {
    const x = (acc ^ BigInt(buf[i])) & U64_MASK;
    const lo = x & 0x7fffffffn;
    const hi = x >> 31n;
    acc = (((lo * 2654435761n) ^ hi ^ 0x9e3779b97f4a7c15n) & U64_MASK);
  }
  return acc;
}

export function fnv64(buf, start = 0, end = buf.length) {
  let h = FNV64_OFFSET;
  for (let i = start; i < end; i++) {
    h = (((h ^ BigInt(buf[i])) * FNV64_PRIME) & U64_MASK);
  }
  return h;
}

export function splitMix64(a, b) {
  let z = (a ^ ((b + 0x9e3779b97f4a7c15n) & U64_MASK)) & U64_MASK;
  z = ((z ^ (z >> 30n)) * 0xbf58476d1ce4e5b9n) & U64_MASK;
  z = ((z ^ (z >> 27n)) * 0x94d049bb133111ebn) & U64_MASK;
  z = (z ^ (z >> 31n)) & U64_MASK;
  return z;
}

function gfAdd(a, b) {
  return ((a % GF_P) + (b % GF_P)) % GF_P;
}

function gfMul(a, b) {
  return ((a % GF_P) * (b % GF_P)) % GF_P;
}

function packBxy(bkt, role, arm) {
  return ((bkt & 0xffff) | ((role & 0xff) << 16) | ((arm & 0xff) << 24)) >>> 0;
}

function packSsy(st, sym, cont) {
  return ((st & 0xffff) | ((sym & 0xff) << 16) | ((cont & 0xff) << 24)) >>> 0;
}

function buildOmtr(records, slots = 4, { calib = OMTR_CALIB_DEF, ver = 1, flags = 0 } = {}) {
  const n = records.length;
  const needBody = 24 + 24 * n;
  const buf = Buffer.alloc(needBody + 24);
  buf.write('OMTR01', 0, 6, 'ascii');
  buf.writeUInt16LE(ver, 6);
  buf.writeBigUInt64LE(calib, 8);
  buf.writeUInt32LE(n, 16);
  buf.writeUInt16LE(slots, 20);
  buf.writeUInt16LE(flags, 22);

  for (let i = 0; i < n; i++) {
    const off = 24 + i * 24;
    const [rid, hop, par, bxy, ckh, ssy] = records[i];
    buf.writeUInt32LE(rid >>> 0, off);
    buf.writeUInt32LE(hop >>> 0, off + 4);
    buf.writeUInt32LE(par >>> 0, off + 8);
    buf.writeUInt32LE(bxy >>> 0, off + 12);
    buf.writeUInt32LE(ckh >>> 0, off + 16);
    buf.writeUInt32LE(ssy >>> 0, off + 20);
  }

  buf.write('OMTRED', needBody, 6, 'ascii');
  buf.writeUInt16LE(256, needBody + 6);
  buf.writeBigUInt64LE(BigInt(needBody), needBody + 8);
  const mac = omtrMix64(buf, 0, needBody);
  buf.writeBigUInt64LE(mac, needBody + 16);
  return buf;
}

function genOmtrAbStream(mode) {
  const recs = [];
  for (let i = 0; i < 128; i++) {
    const ha = i * 2 + 1;
    const hb = ha + 1;
    let sym = i & 1;
    if (mode === 1) sym = i >= 64 ? 1 : 0;
    if (mode === 2 && i % 16 === 0) {
      recs.push([i, ha, 0, packBxy(1, 0, 0), 0, packSsy(0, 2, 0)]);
    } else {
      recs.push([i, ha, 0, packBxy(1, 0, 0), 0, packSsy(0, sym, 0)]);
      recs.push([i, hb, ha, packBxy(1, 1, 0), 0, packSsy(0, sym, 0)]);
    }
  }
  return buildOmtr(recs, 4);
}

function genOmtrRetry() {
  const recs = [];
  for (let i = 0; i < 32; i++) {
    const ha = i * 2 + 1;
    const hb = ha + 1;
    if ((i & 1) === 0) {
      recs.push([i, ha, 0, packBxy(1, 0, 1), 0, packSsy(0, 1, 0)]);
      recs.push([i, hb, ha, packBxy(1, 1, 0), 0, packSsy(0, 1, 0)]);
    } else {
      recs.push([i, ha, hb, packBxy(1, 0, 0), 0, packSsy(0, 0, 0)]);
      recs.push([i, hb, 0, packBxy(1, 1, 2), 0, packSsy(0, 0, 0)]);
    }
  }
  return buildOmtr(recs, 4);
}

function genOmtrMdc() {
  const recs = [
    [1, 10, 0, packBxy(1, 0, 0), 0xdeadbeef, packSsy(11, 0, 1)],
    [1, 11, 10, packBxy(1, 1, 0), 0, packSsy(11, 0, 1)],
    [2, 20, 0, packBxy(1, 0, 0), 0xdeadbeef, packSsy(22, 0, 2)],
    [2, 21, 20, packBxy(1, 1, 0), 0, packSsy(22, 0, 2)],
  ];
  return buildOmtr(recs, 4);
}

function genOmtrCycle() {
  const recs = [
    [1, 101, 103, packBxy(1, 2, 0), 0, packSsy(0, 2, 0)],
    [2, 102, 101, packBxy(1, 2, 0), 0, packSsy(0, 2, 0)],
    [3, 103, 102, packBxy(1, 2, 0), 0, packSsy(0, 2, 0)],
  ];
  return buildOmtr(recs, 4);
}

function genOmtrHall() {
  const recs = [
    [1, 1, 0, packBxy(1, 0, 0), 0, packSsy(0, 0, 0)],
    [1, 2, 1, packBxy(1, 1, 0), 0, packSsy(0, 0, 0)],
    [2, 3, 0, packBxy(1, 3, 0), 0, packSsy(7, 0, 0)],
    [3, 4, 0, packBxy(1, 3, 0), 0, packSsy(7, 0, 0)],
    [4, 5, 0, packBxy(1, 3, 0), 0, packSsy(7, 0, 0)],
    [5, 6, 0, packBxy(1, 3, 0), 0, packSsy(7, 0, 0)],
  ];
  return buildOmtr(recs, 3);
}

function genOmtrOversized2048() {
  const recs = [];
  for (let i = 0; i < 1024; i++) {
    const ha = i * 2 + 1;
    const hb = ha + 1;
    const bkt = i & 15;
    recs.push([i, ha, 0, packBxy(bkt, 0, 0), 0, packSsy(0, i & 1, 0)]);
    recs.push([i, hb, ha, packBxy(bkt, 1, 0), 0, packSsy(0, i & 1, 0)]);
  }
  return buildOmtr(recs, 16);
}

function buildOmch6(V, D, G, { srcOffset = 0n, kind = 0n, corruptPayload = false, overridePay = null } = {}) {
  const rb6 = (D * 6) / 8 + (D / G) * 2 + 8;
  const pay = overridePay !== null ? overridePay : V * rb6;
  const buf = Buffer.alloc(64 + V * rb6);
  buf.write('OMCH6W01', 0, 8, 'ascii');
  buf.writeBigUInt64LE(BigInt(V), 8);
  buf.writeBigUInt64LE(BigInt(D), 16);
  buf.writeBigUInt64LE(BigInt(G), 24);
  buf.writeBigUInt64LE(BigInt(pay), 32);
  buf.writeBigUInt64LE(srcOffset, 48);
  buf.writeBigUInt64LE(kind, 56);

  const codeBytes = (D * 6) / 8;
  const scaleBytes = (D / G) * 2;
  for (let r = 0; r < V; r++) {
    const rowOff = 64 + r * rb6;
    // Deterministic 6-bit codes centered around 32 (q_j = (r + j) % 7 - 3)
    for (let j = 0; j < D; j += 4) {
      const u0 = 32 + ((r + j) % 7) - 3;
      const u1 = 32 + ((r + j + 1) % 7) - 3;
      const u2 = 32 + ((r + j + 2) % 7) - 3;
      const u3 = 32 + ((r + j + 3) % 7) - 3;
      const bOff = rowOff + (j / 4) * 3;
      buf[bOff] = (u0 | ((u1 & 3) << 6)) & 0xff;
      buf[bOff + 1] = ((u1 >> 2) | ((u2 & 15) << 4)) & 0xff;
      buf[bOff + 2] = ((u2 >> 4) | (u3 << 2)) & 0xff;
    }
    // BF16 upper-16 group scales (~1.0f = 0x3f80)
    for (let g = 0; g < D / G; g++) {
      buf.writeUInt16LE(0x3f80, rowOff + codeBytes + g * 2);
    }
    // Cauchy-Schwarz/Higham certificates: err_f <= wn_f
    buf.writeFloatLE(0.125, rowOff + codeBytes + scaleBytes);
    buf.writeFloatLE(1.5, rowOff + codeBytes + scaleBytes + 4);
  }

  const digest = fnv64(buf, 64, buf.length);
  buf.writeBigUInt64LE(digest, 40);
  if (corruptPayload) {
    buf[64] ^= 0x01;
  }
  return buf;
}

function omscFrameHashAt(buf, off) {
  const w0 = buf.readBigUInt64LE(off);
  const w1 = buf.readBigUInt64LE(off + 8);
  const w2 = buf.readBigUInt64LE(off + 16);
  const w3 = buf.readBigUInt64LE(off + 24);
  const w4 = buf.readBigUInt64LE(off + 32);
  const w5 = buf.readBigUInt64LE(off + 40);
  const w6 = buf.readBigUInt64LE(off + 48);
  let h = splitMix64(w0, w1);
  h = splitMix64(h, w2);
  h = splitMix64(h, w3);
  h = splitMix64(h, w4);
  h = splitMix64(h, w5);
  h = splitMix64(h, w6);
  return h;
}

function omscRechainFrom(buf, start = 0) {
  let prev = GENESIS_H;
  if (start > 0) {
    prev = buf.readBigUInt64LE(32 + (start - 1) * 64 + 56);
  }
  for (let s = 0; s < 10; s++) {
    const off = 32 + s * 64;
    if (s >= start) {
      buf.writeBigUInt64LE(prev, off + 8);
      const fh = omscFrameHashAt(buf, off);
      buf.writeBigUInt64LE(fh, off + 56);
      prev = fh;
    } else {
      prev = buf.readBigUInt64LE(off + 56);
    }
  }
  let x0 = 1n;
  for (let s = 0; s < 10; s++) {
    const off = 32 + s * 64;
    const oLo = buf.readBigUInt64LE(off + 32);
    const oHi = buf.readBigUInt64LE(off + 40);
    x0 = gfAdd(gfMul(x0, OMSC_P1), gfAdd(oLo, oHi));
  }
  buf.writeBigUInt64LE(x0, 16);
  buf.writeBigUInt64LE(prev, 24);
}

function packMetrics(claims, ev, negCtrls, gates) {
  return (
    ((BigInt(claims) & 0xffffn) << 48n) |
    ((BigInt(ev) & 0xffffn) << 32n) |
    ((BigInt(negCtrls) & 0xffffn) << 16n) |
    (BigInt(gates) & 0xffffn)
  );
}

function packLean(thms, sorry, natdec, axOk) {
  return (
    ((BigInt(thms) & 0xffffffffn) << 32n) |
    ((BigInt(sorry) & 0xffffn) << 16n) |
    ((BigInt(natdec) & 0xffn) << 8n) |
    (BigInt(axOk) & 0xffn)
  );
}

function buildOmscValid() {
  const buf = Buffer.alloc(672);
  buf.write('OMSC01', 0, 6, 'ascii');
  buf.writeUInt16LE(1, 6);
  buf.writeUInt32LE(31, 8);
  buf.writeUInt32LE(1023, 12);

  for (let s = 0; s < 10; s++) {
    const off = 32 + s * 64;
    buf.writeBigUInt64LE(BigInt(s), off);
    buf.writeBigUInt64LE(BigInt(s + 1), off + 16);
    const metrics = s === 6 ? packMetrics(5n, 10n, 6n, 127n) : packMetrics(1n, 2n, 1n, 127n);
    buf.writeBigUInt64LE(metrics, off + 24);
    const oLo = (OMSC_P1 + BigInt(s) * 0x10101n) % GF_P;
    const oHi = (OMSC_P2 + BigInt(s) * 0x20202n) % GF_P;
    buf.writeBigUInt64LE(oLo, off + 32);
    buf.writeBigUInt64LE(oHi, off + 40);
    const lean = s === 8 ? packLean(12n, 0n, 0n, 1n) : packLean(0n, 0n, 0n, 1n);
    buf.writeBigUInt64LE(lean, off + 48);
  }
  omscRechainFrom(buf, 0);
  return buf;
}

function buildOminsp(payloadBuf, engineMask = 0x00ff, flags = 0) {
  const p = payloadBuf.length;
  const buf = Buffer.alloc(32 + p + 16);
  buf.write('OMINSP01', 0, 8, 'ascii');
  buf.writeUInt16LE(1, 8);
  buf.writeUInt16LE(engineMask, 10);
  buf.writeUInt32LE(flags, 12);
  buf.writeBigUInt64LE(BigInt(p), 16);
  payloadBuf.copy(buf, 32);
  const digest = fnv64(buf, 32, 32 + p);
  buf.writeBigUInt64LE(digest, 24);
  buf.write('OMINSPED', 32 + p, 8, 'ascii');
  const mac = omtrMix64(buf, 0, 32 + p);
  buf.writeBigUInt64LE(mac, 40 + p);
  return buf;
}

function u32Stream(arr) {
  const buf = Buffer.alloc(arr.length * 4);
  for (let i = 0; i < arr.length; i++) {
    buf.writeUInt32LE(arr[i] >>> 0, i * 4);
  }
  return buf;
}

function p11Nextval(x, r) {
  const mode = x >>> 6;
  const key = (r >>> (mode * 3)) & 7;
  const lo = x & 7;
  const hi = (x >>> 3) & 7;
  return (hi ^ key) | (lo << 3) | ((mode ^ 1) << 6);
}

function buildP11Pos0() {
  const nv = p11Nextval;
  const ops = [
    1, 4, 0,
    2, 9, nv(9, 29),
    2, 73, nv(73, 29),
    3,
    4, 0, 1,
    4, 1, 2,
    4, 2, 3,
    5,
    6, 0, 3,
    7, 0, 2, 4,
    7, 1, 5, 15,
    8, 10,
    9, 100, 120, 122, 112,
    10, 0, 1, 2,
    10, 1, 2, 2,
    10, 2, 3, 2,
    10, 3, 0, 2,
    11,
    12, 0, 1,
    13, 0,
    14, 0, 1, 2, 1, 0, 1, 0, 1, 1, 2, 2, 3, 3, 0,
    15, 2,
    16, 0, 0, 1, 2, 3,
    17, 0, 2, 2, 1, 0, nv(nv(1, 29), 29), nv(nv(2, 29), 29), nv(3, 29),
    18,
    20,
    0,
  ];
  return u32Stream(ops);
}

function buildP11Cyc0() {
  return u32Stream([1, 4, 0, 4, 0, 1, 4, 1, 0, 5, 0]);
}

function buildP11SkewConflict() {
  // Exchange op 9 where a1=100, b2=105, b3=120, a4=110 => lo=(120-110)=10 > hi=(105-100)=5 (skew conflict)
  return u32Stream([1, 4, 0, 9, 100, 105, 120, 110, 0]);
}

function writeFileEnsure(p, data) {
  fs.mkdirSync(path.dirname(p), { recursive: true });
  fs.writeFileSync(p, data);
}

export function generateAllFixtures(outDir) {
  fs.mkdirSync(outDir, { recursive: true });

  // 1. OMTR01
  const coupled = genOmtrAbStream(0);
  const ramp = genOmtrAbStream(1);
  const drop = genOmtrAbStream(2);
  const retry = genOmtrRetry();
  const mdc = genOmtrMdc();
  const cycle = genOmtrCycle();
  const hall = genOmtrHall();
  const over2048 = genOmtrOversized2048();

  writeFileEnsure(path.join(outDir, 'omtr/coupled.omtr'), coupled);
  writeFileEnsure(path.join(outDir, 'omtr/ramp.omtr'), ramp);
  writeFileEnsure(path.join(outDir, 'omtr/drop.omtr'), drop);
  writeFileEnsure(path.join(outDir, 'omtr/retry_op14.omtr'), retry);
  writeFileEnsure(path.join(outDir, 'omtr/mdc.omtr'), mdc);
  writeFileEnsure(path.join(outDir, 'omtr/cycle.omtr'), cycle);
  writeFileEnsure(path.join(outDir, 'omtr/hall.omtr'), hall);
  writeFileEnsure(path.join(outDir, 'omtr/oversized_2048.omtr'), over2048);

  // Malformed / boundary OMTR01
  writeFileEnsure(path.join(outDir, 'omtr/empty_0b.omtr'), Buffer.alloc(0));
  writeFileEnsure(path.join(outDir, 'omtr/truncated_71b.omtr'), coupled.subarray(0, 71));
  const badMagic = Buffer.from(coupled);
  badMagic.write('BADTR1', 0, 6, 'ascii');
  writeFileEnsure(path.join(outDir, 'omtr/bad_magic.omtr'), badMagic);
  const badVer = Buffer.from(coupled);
  badVer.writeUInt16LE(2, 6);
  writeFileEnsure(path.join(outDir, 'omtr/bad_ver.omtr'), badVer);
  const calibZero = buildOmtr([[1, 1, 0, packBxy(1, 0, 0), 0, 0]], 4, { calib: 0n });
  writeFileEnsure(path.join(outDir, 'omtr/calib_zero.omtr'), calibZero);
  const recZero = buildOmtr([], 4);
  writeFileEnsure(path.join(outDir, 'omtr/rec_zero.omtr'), recZero);
  const rec2049 = Buffer.from(coupled);
  rec2049.writeUInt32LE(2049, 16);
  writeFileEnsure(path.join(outDir, 'omtr/rec_2049.omtr'), rec2049);
  const badMac = Buffer.from(coupled);
  badMac[28] ^= 0x01;
  writeFileEnsure(path.join(outDir, 'omtr/bad_mac.omtr'), badMac);
  const badTrailer = Buffer.from(coupled);
  badTrailer.write('BADTRL', coupled.length - 24, 6, 'ascii');
  writeFileEnsure(path.join(outDir, 'omtr/bad_trailer.omtr'), badTrailer);
  const badCursor = Buffer.from(coupled);
  badCursor.writeBigUInt64LE(123n, coupled.length - 16);
  writeFileEnsure(path.join(outDir, 'omtr/bad_cursor.omtr'), badCursor);

  // 2. .omch6
  const omchValidSmall = buildOmch6(2, 64, 16); // 192 B
  const omchValidMed = buildOmch6(4, 128, 64); // 64 + 4*108 = 496 B
  const omchCorrupt = buildOmch6(2, 64, 16, { corruptPayload: true });
  const omchBadMagic = Buffer.from(omchValidSmall);
  omchBadMagic.write('BADCH6W0', 0, 8, 'ascii');
  const omchBadDims = Buffer.from(omchValidSmall);
  omchBadDims.writeBigUInt64LE(65n, 16); // D=65, G=16 -> D%G != 0
  const omchTrunc = omchValidSmall.subarray(0, 32);

  writeFileEnsure(path.join(outDir, 'omch6/valid_v2_d64_g16.omch6'), omchValidSmall);
  writeFileEnsure(path.join(outDir, 'omch6/valid_v4_d128_g64.omch6'), omchValidMed);
  writeFileEnsure(path.join(outDir, 'omch6/corrupt_payload_1bit.omch6'), omchCorrupt);
  writeFileEnsure(path.join(outDir, 'omch6/bad_magic.omch6'), omchBadMagic);
  writeFileEnsure(path.join(outDir, 'omch6/bad_dims.omch6'), omchBadDims);
  writeFileEnsure(path.join(outDir, 'omch6/truncated.omch6'), omchTrunc);

  // 3. OMSC01 (672 B + rc=61..66 negative controls + truncated)
  const omscValid = buildOmscValid();
  writeFileEnsure(path.join(outDir, 'omsc/valid.omp'), omscValid);

  const omsc61 = Buffer.from(omscValid);
  omsc61[32 + 2 * 64 + 32] ^= 0x01; // 1-bit flip in S2 witness
  writeFileEnsure(path.join(outDir, 'omsc/tamper_61.omp'), omsc61);

  const omsc62 = Buffer.from(omscValid);
  omsc62.writeBigUInt64LE(8n, 32 + 6 * 64); // S6 stage_id=8
  omscRechainFrom(omsc62, 6);
  writeFileEnsure(path.join(outDir, 'omsc/order_62.omp'), omsc62);

  const omsc63 = Buffer.from(omscValid);
  omsc63.writeBigUInt64LE(packMetrics(5n, 10n, 4n, 127n), 32 + 6 * 64 + 24); // neg_ctrls=4 < claims=5
  omscRechainFrom(omsc63, 6);
  writeFileEnsure(path.join(outDir, 'omsc/no_neg_ctrl_63.omp'), omsc63);

  const omsc64 = Buffer.from(omscValid);
  omsc64.writeBigUInt64LE(packLean(12n, 1n, 0n, 1n), 32 + 8 * 64 + 48); // sorry=1 at S8
  omscRechainFrom(omsc64, 8);
  writeFileEnsure(path.join(outDir, 'omsc/lean_hygiene_64.omp'), omsc64);

  const omsc65 = Buffer.from(omscValid);
  const s7Off = 32 + 7 * 64;
  omsc65.writeBigUInt64LE(omsc65.readBigUInt64LE(s7Off + 8) ^ 0xdeadbeefn, s7Off + 8);
  omsc65.writeBigUInt64LE(omscFrameHashAt(omsc65, s7Off), s7Off + 56);
  writeFileEnsure(path.join(outDir, 'omsc/chain_break_65.omp'), omsc65);

  const omsc66 = Buffer.from(omscValid);
  omsc66.writeUInt32LE(15, 8); // clear bit 4 (flags=15)
  writeFileEnsure(path.join(outDir, 'omsc/unsealed_pub_66.omp'), omsc66);

  writeFileEnsure(path.join(outDir, 'omsc/truncated_671b.omp'), omscValid.subarray(0, 671));

  // 4. OMINSP01
  const jsonlValid = [
    '{"req_id":1,"hop":1,"parent":0,"role":0,"bucket":1,"sym":0,"latency_ms":12}',
    '{"req_id":1,"hop":2,"parent":1,"role":1,"bucket":1,"sym":0,"latency_ms":14}',
    '{"req_id":2,"hop":3,"parent":0,"role":0,"bucket":2,"sym":1,"latency_ms":21}',
    '{"req_id":2,"hop":4,"parent":3,"role":1,"bucket":2,"sym":1,"latency_ms":22}',
  ].join('\n') + '\n';
  const cnfSat2Sat = '-1 2 0\n-2 3 0\n1 3 0\n';

  const ominspOmtr = buildOminsp(coupled, 0x0008);
  const ominspJsonl = buildOminsp(Buffer.from(jsonlValid, 'utf8'), 0x00ff);
  const ominspCnf = buildOminsp(Buffer.from(cnfSat2Sat, 'utf8'), 0x0040);
  const ominspTrunc = ominspOmtr.subarray(0, 20);
  const ominspBadFnv = Buffer.from(ominspJsonl);
  ominspBadFnv[24] ^= 0x01;
  const ominspBadMac = Buffer.from(ominspJsonl);
  ominspBadMac[ominspBadMac.length - 1] ^= 0x01;

  writeFileEnsure(path.join(outDir, 'ominsp/wrap_omtr_coupled.ominsp'), ominspOmtr);
  writeFileEnsure(path.join(outDir, 'ominsp/wrap_jsonl.ominsp'), ominspJsonl);
  writeFileEnsure(path.join(outDir, 'ominsp/wrap_cnf.ominsp'), ominspCnf);
  writeFileEnsure(path.join(outDir, 'ominsp/truncated.ominsp'), ominspTrunc);
  writeFileEnsure(path.join(outDir, 'ominsp/bad_fnv64.ominsp'), ominspBadFnv);
  writeFileEnsure(path.join(outDir, 'ominsp/bad_mac.ominsp'), ominspBadMac);

  // 5. Plain-text inputs (JSONL, TSV, DIMACS CNF)
  const httpLogValid = [
    '{"ts":1000,"method":"GET","path":"/api/v1/health","req_id":10,"hop":1,"parent":0,"status":200}',
    '{"ts":1005,"method":"POST","path":"/api/v1/droids/trace-audit","req_id":11,"hop":2,"parent":1,"status":200}',
    '{"ts":1010,"method":"GET","path":"/v1/models","req_id":12,"hop":3,"parent":0,"status":200}',
  ].join('\n') + '\n';
  const jsonlCycle = [
    '{"req_id":1,"hop":101,"parent":103,"role":2,"sym":2}',
    '{"req_id":2,"hop":102,"parent":101,"role":2,"sym":2}',
    '{"req_id":3,"hop":103,"parent":102,"role":2,"sym":2}',
  ].join('\n') + '\n';
  const jsonlRetry = [
    '{"req_id":1,"hop":1,"parent":0,"arm":1,"sym":1,"retry":true,"idempotent":false}',
    '{"req_id":1,"hop":2,"parent":1,"arm":0,"sym":1,"retry":true,"idempotent":false}',
  ].join('\n') + '\n';

  const tsvHeader = 'bx\tby\ta\tb\n';
  const tsvRows = [];
  for (let i = 0; i < 20; i++) {
    const bit = i & 1;
    tsvRows.push(`1\t1\t${bit}\t${bit}`);
  }
  const tsvValid = tsvHeader + tsvRows.join('\n') + '\n';
  const tsvShort = tsvHeader + tsvRows.slice(0, 15).join('\n') + '\n';

  const cnfUnsat2Sat = '-1 2\n-2 3\n-3 -1\n1 -2\n2 -3\n3 1\n';
  const cnf3CnfWitt = 'p cnf 4 4\n1 2 3 0\n-1 -2 3 0\n1 -2 -3 0\n-1 2 -4 0\n';
  const cnfEmptyComments = 'c empty dimacs fixture\np cnf 3 3\n';
  const cnfInvalidHuge = 'c invalid huge literal\np cnf 99 1\n999999 -999999 0\n';

  writeFileEnsure(path.join(outDir, 'text/causal_valid.jsonl'), jsonlValid);
  writeFileEnsure(path.join(outDir, 'text/http_log_valid.jsonl'), httpLogValid);
  writeFileEnsure(path.join(outDir, 'text/causal_cycle.jsonl'), jsonlCycle);
  writeFileEnsure(path.join(outDir, 'text/retry_op14.jsonl'), jsonlRetry);
  writeFileEnsure(path.join(outDir, 'text/malformed.jsonl'), '{"req_id":1, "unterminated": ');
  writeFileEnsure(path.join(outDir, 'text/empty.txt'), '');
  writeFileEnsure(path.join(outDir, 'text/trace_valid_20.tsv'), tsvValid);
  writeFileEnsure(path.join(outDir, 'text/trace_short_15.tsv'), tsvShort);
  writeFileEnsure(path.join(outDir, 'text/trace_malformed.tsv'), 'bx\tby\nonly_two\n');
  writeFileEnsure(path.join(outDir, 'text/cnf_sat_2sat.cnf'), cnfSat2Sat);
  writeFileEnsure(path.join(outDir, 'text/cnf_unsat_2sat.cnf'), cnfUnsat2Sat);
  writeFileEnsure(path.join(outDir, 'text/cnf_3cnf_witt.cnf'), cnf3CnfWitt);
  writeFileEnsure(path.join(outDir, 'text/cnf_empty_comments.cnf'), cnfEmptyComments);
  writeFileEnsure(path.join(outDir, 'text/cnf_invalid_huge.cnf'), cnfInvalidHuge);

  // 6. Engines #11, #12, #13, #15, #17 standalone fixtures
  writeFileEnsure(path.join(outDir, 'engines/p11_pos0.bin'), buildP11Pos0());
  writeFileEnsure(path.join(outDir, 'engines/p11_cyc0.bin'), buildP11Cyc0());
  writeFileEnsure(path.join(outDir, 'engines/p11_trunc.bin'), u32Stream([1, 4, 0, 2]).subarray(0, 13));
  writeFileEnsure(path.join(outDir, 'engines/p11_skew_conflict.bin'), buildP11SkewConflict());

  writeFileEnsure(
    path.join(outDir, 'engines/p12_bell_shuf.txt'),
    '# Paper 12 Bell + SHUF + PRBX\nMODE=2\nSEED=822781\nSHUF=1\nPRBX=1\n'
  );
  writeFileEnsure(
    path.join(outDir, 'engines/p13_layers_mdl.txt'),
    '# Paper 13 Clockfree Layers + MDL\nSTATES=512\nFIFO6=1\nMB8=1\nMDL=1\n'
  );
  writeFileEnsure(
    path.join(outDir, 'engines/p15_mrmoe_async.txt'),
    '# Paper 15 MR-MoE Async Causal Lag\nDELTA=2\nDYCK4=1\nFEISTEL=1\n'
  );
  writeFileEnsure(
    path.join(outDir, 'engines/p15_mrmoe_acausal.txt'),
    '# Paper 15 MR-MoE Acausal Zero-Lag\nDELTA=0\nDYCK4=1\n'
  );
  writeFileEnsure(
    path.join(outDir, 'engines/p17_p5_star.txt'),
    '# Paper 17 Poset P_5*\nN=5\n0<1\n0<3\n0<4\n1<3\n2<3\n2<4\n'
  );
  writeFileEnsure(
    path.join(outDir, 'engines/p17_g5_star.txt'),
    '# Paper 17 Poset G_5*\nN=5\n0<1\n0<3\n2<3\n2<4\n'
  );

  // 7. Static .om source fixtures for `omega-inspector scan <file.om>`
  const omClean = `om2
note Clean pure OM-2 sample (<12 locals, globals before first fn, acyclic)
global g_acc ulong 1

fn helper x ulong to ulong
  y = add x ulong 1
  ret y
end

fn main_ok a ulong b ulong to ulong
  s0 = helper a
  s1 = helper b
  s2 = add s0 s1
  put g_acc 0 s2
  ret s2
end
`;

  const omRegPressure = `om2
note Register-pressure sample (>= 12 live locals in single fn -> omc error 12 risk)
fn heavy_locals a ulong b ulong to ulong
  v0 = add a ulong 1
  v1 = add b ulong 2
  v2 = add v0 v1
  v3 = add v1 v2
  v4 = add v2 v3
  v5 = add v3 v4
  v6 = add v4 v5
  v7 = add v5 v6
  v8 = add v6 v7
  v9 = add v7 v8
  v10 = add v8 v9
  v11 = add v9 v10
  v12 = add v10 v11
  v13 = add v11 v12
  ret add v0 add v1 add v2 add v3 add v4 add v5 add v6 add v7 add v8 add v9 add v10 add v11 add v12 v13
end
`;

  const omRetryDigon = `om2
note Non-idempotent retry-digon cycle (G_779 Zeon trap: 0<->1 + 0->2->3->0)
global g_state ulong 1

fn step_b x ulong to ulong
  put g_state 0 add get g_state 0 ulong 1
  ret step_a x
end

fn step_c x ulong to ulong
  ret step_d x
end

fn step_d x ulong to ulong
  ret step_a x
end

fn step_a x ulong to ulong
  if eq x ulong 0
    ret step_b ulong 1
  end
  ret step_c ulong 0
end
`;

  const omWittBlindspot = `om2
note Witt-ghost XOR parity blindspot: (x0 & x1) ^ (x2 & x3)
fn guard_witt x0 ulong x1 ulong x2 ulong x3 ulong to ulong
  a = and x0 x1
  b = and x2 x3
  ret xor a b
end
`;

  const omInvalid = `om2
fn early_fn x ulong to ulong
  field = add x ulong 1
  ret field
end
global late_global_after_fn_should_warn_for_x18_x26_pinning_exceeding_63_bytes_len ulong 1
`;

  writeFileEnsure(path.join(outDir, 'om_src/clean_under12.om'), omClean);
  writeFileEnsure(path.join(outDir, 'om_src/reg_pressure_12plus.om'), omRegPressure);
  writeFileEnsure(path.join(outDir, 'om_src/retry_digon_cycle.om'), omRetryDigon);
  writeFileEnsure(path.join(outDir, 'om_src/witt_blindspot.om'), omWittBlindspot);
  writeFileEnsure(path.join(outDir, 'om_src/invalid_syntax.om'), omInvalid);
}

function assertEq(actual, expected, msg) {
  if (actual !== expected) {
    throw new Error(`VERIFY_FAIL: ${msg} (actual=${actual}, expected=${expected})`);
  }
}

function verifyOmtrFile(filePath, expectedRecs, { expectValid = true } = {}) {
  const buf = fs.readFileSync(filePath);
  if (!expectValid) return buf.length;
  assertEq(buf.subarray(0, 6).toString('ascii'), 'OMTR01', `${filePath} magic`);
  assertEq(buf.readUInt16LE(6), 1, `${filePath} ver`);
  const calib = buf.readBigUInt64LE(8);
  if (calib === 0n) throw new Error(`VERIFY_FAIL: ${filePath} calib_hash == 0`);
  const recN = buf.readUInt32LE(16);
  assertEq(recN, expectedRecs, `${filePath} rec_count`);
  const needBody = 24 + 24 * recN;
  assertEq(buf.length, needBody + 24, `${filePath} exact length`);
  assertEq(buf.subarray(needBody, needBody + 6).toString('ascii'), 'OMTRED', `${filePath} trailer magic`);
  assertEq(buf.readBigUInt64LE(needBody + 8), BigInt(needBody), `${filePath} cursor`);
  assertEq(buf.readBigUInt64LE(needBody + 16), omtrMix64(buf, 0, needBody), `${filePath} mix64 mac`);
  return buf.length;
}

function verifyOmch6File(filePath, expectedV, expectedD, expectedG) {
  const buf = fs.readFileSync(filePath);
  assertEq(buf.subarray(0, 8).toString('ascii'), 'OMCH6W01', `${filePath} magic`);
  const V = Number(buf.readBigUInt64LE(8));
  const D = Number(buf.readBigUInt64LE(16));
  const G = Number(buf.readBigUInt64LE(24));
  const pay = Number(buf.readBigUInt64LE(32));
  const digest = buf.readBigUInt64LE(40);
  assertEq(V, expectedV, `${filePath} V`);
  assertEq(D, expectedD, `${filePath} D`);
  assertEq(G, expectedG, `${filePath} G`);
  assertEq(D % G, 0, `${filePath} D % G`);
  const rb6 = (D * 6) / 8 + (D / G) * 2 + 8;
  assertEq(pay, V * rb6, `${filePath} payload_bytes`);
  assertEq(buf.length, 64 + pay, `${filePath} total length`);
  assertEq(digest, fnv64(buf, 64, buf.length), `${filePath} fnv64`);
}

function verifyOmscLocal(buf) {
  if (buf.length !== 672) return 61;
  if (buf.subarray(0, 6).toString('ascii') !== 'OMSC01') return 61;
  if (buf.readUInt16LE(6) !== 1) return 61;
  const flags = buf.readUInt32LE(8);
  if ((flags & 16) === 0) return 66;
  const mask = buf.readUInt32LE(12);
  if (mask !== 1023) return 62;
  let prev = GENESIS_H;
  let x0 = 1n;
  for (let s = 0; s < 10; s++) {
    const off = 32 + s * 64;
    if (buf.readBigUInt64LE(off) !== BigInt(s)) return 62;
    if (buf.readBigUInt64LE(off + 8) !== prev) return 65;
    if (buf.readBigUInt64LE(off + 16) !== BigInt(s + 1)) return 62;
    const fh = omscFrameHashAt(buf, off);
    if (buf.readBigUInt64LE(off + 56) !== fh) return 61;
    if (s === 6) {
      const m = buf.readBigUInt64LE(off + 24);
      const claims = (m >> 48n) & 0xffffn;
      const negCtrls = (m >> 16n) & 0xffffn;
      if (negCtrls === 0n || negCtrls < claims) return 63;
    }
    if (s === 8) {
      const lm = buf.readBigUInt64LE(off + 48);
      const thms = (lm >> 32n) & 0xffffffffn;
      const sorry = (lm >> 16n) & 0xffffn;
      const natdec = (lm >> 8n) & 0xffn;
      const axOk = lm & 0xffn;
      if (thms === 0n || sorry !== 0n || natdec !== 0n || axOk !== 1n) return 64;
    }
    const oLo = buf.readBigUInt64LE(off + 32);
    const oHi = buf.readBigUInt64LE(off + 40);
    x0 = gfAdd(gfMul(x0, OMSC_P1), gfAdd(oLo, oHi));
    prev = fh;
  }
  if (buf.readBigUInt64LE(16) !== x0) return 61;
  if (buf.readBigUInt64LE(24) !== prev) return 61;
  return 0;
}

function verifyOminspFile(filePath) {
  const buf = fs.readFileSync(filePath);
  assertEq(buf.subarray(0, 8).toString('ascii'), 'OMINSP01', `${filePath} magic`);
  assertEq(buf.readUInt16LE(8), 1, `${filePath} ver`);
  const p = Number(buf.readBigUInt64LE(16));
  assertEq(buf.length, 32 + p + 16, `${filePath} exact length`);
  assertEq(buf.readBigUInt64LE(24), fnv64(buf, 32, 32 + p), `${filePath} fnv64`);
  assertEq(buf.subarray(32 + p, 40 + p).toString('ascii'), 'OMINSPED', `${filePath} trailer`);
  assertEq(buf.readBigUInt64LE(40 + p), omtrMix64(buf, 0, 32 + p), `${filePath} mix64 mac`);
}

export function verifyAllFixtures(dir) {
  // OMTR01 valid
  verifyOmtrFile(path.join(dir, 'omtr/coupled.omtr'), 256);
  verifyOmtrFile(path.join(dir, 'omtr/ramp.omtr'), 256);
  verifyOmtrFile(path.join(dir, 'omtr/drop.omtr'), 248);
  verifyOmtrFile(path.join(dir, 'omtr/retry_op14.omtr'), 64);
  verifyOmtrFile(path.join(dir, 'omtr/mdc.omtr'), 4);
  verifyOmtrFile(path.join(dir, 'omtr/cycle.omtr'), 3);
  verifyOmtrFile(path.join(dir, 'omtr/hall.omtr'), 6);
  verifyOmtrFile(path.join(dir, 'omtr/oversized_2048.omtr'), 2048);

  // OMTR01 malformed sizes & bad MAC check
  assertEq(fs.statSync(path.join(dir, 'omtr/empty_0b.omtr')).size, 0, 'empty_0b size');
  assertEq(fs.statSync(path.join(dir, 'omtr/truncated_71b.omtr')).size, 71, 'truncated_71b size');
  const badMac = fs.readFileSync(path.join(dir, 'omtr/bad_mac.omtr'));
  const bodyEnd = badMac.length - 24;
  if (badMac.readBigUInt64LE(bodyEnd + 16) === omtrMix64(badMac, 0, bodyEnd)) {
    throw new Error('VERIFY_FAIL: bad_mac.omtr unexpectedly matched valid MAC');
  }

  // .omch6
  verifyOmch6File(path.join(dir, 'omch6/valid_v2_d64_g16.omch6'), 2, 64, 16);
  verifyOmch6File(path.join(dir, 'omch6/valid_v4_d128_g64.omch6'), 4, 128, 64);
  const corruptCh6 = fs.readFileSync(path.join(dir, 'omch6/corrupt_payload_1bit.omch6'));
  if (corruptCh6.readBigUInt64LE(40) === fnv64(corruptCh6, 64, corruptCh6.length)) {
    throw new Error('VERIFY_FAIL: corrupt_payload_1bit.omch6 unexpectedly matched fnv64');
  }

  // OMSC01 valid & all 6 negative controls (rc=61..66)
  const validOmscBuf = fs.readFileSync(path.join(dir, 'omsc/valid.omp'));
  const tamper61Buf = fs.readFileSync(path.join(dir, 'omsc/tamper_61.omp'));
  assertEq(verifyOmscLocal(validOmscBuf), 0, 'omsc valid');
  assertEq(verifyOmscLocal(tamper61Buf), 61, 'omsc tamper_61');
  let diffCount = 0;
  let diffOff = -1;
  for (let i = 0; i < validOmscBuf.length; i++) {
    if (validOmscBuf[i] !== tamper61Buf[i]) {
      diffCount++;
      diffOff = i;
    }
  }
  assertEq(diffCount, 1, 'tamper_61 differs by exactly 1 byte');
  assertEq(diffOff, 192, 'tamper_61 byte offset 192');
  assertEq(validOmscBuf[192] ^ tamper61Buf[192], 1, 'tamper_61 1-bit XOR 0x01');

  for (let s = 0; s < 10; s++) {
    const witnessOff = 32 + s * 64 + 32;
    const tamBuf = flipBitBuffer(validOmscBuf, witnessOff, 1);
    assertEq(verifyOmscLocal(tamBuf), 61, `omsc witness tamper s=${s} off=${witnessOff}`);
  }
  for (const hdrOff of [96, 160, 224]) {
    const hdrBuf = flipBitBuffer(validOmscBuf, hdrOff, 1);
    assertEq(verifyOmscLocal(hdrBuf), 62, `omsc stage_id tamper off=${hdrOff}`);
  }
  let rejectedZeroMask = false;
  try {
    flipBitBuffer(validOmscBuf, 192, 0);
  } catch {
    rejectedZeroMask = true;
  }
  assertEq(rejectedZeroMask, true, 'flipBitBuffer rejects zero mask');

  assertEq(verifyOmscLocal(fs.readFileSync(path.join(dir, 'omsc/order_62.omp'))), 62, 'omsc order_62');
  assertEq(verifyOmscLocal(fs.readFileSync(path.join(dir, 'omsc/no_neg_ctrl_63.omp'))), 63, 'omsc no_neg_ctrl_63');
  assertEq(verifyOmscLocal(fs.readFileSync(path.join(dir, 'omsc/lean_hygiene_64.omp'))), 64, 'omsc lean_hygiene_64');
  assertEq(verifyOmscLocal(fs.readFileSync(path.join(dir, 'omsc/chain_break_65.omp'))), 65, 'omsc chain_break_65');
  assertEq(verifyOmscLocal(fs.readFileSync(path.join(dir, 'omsc/unsealed_pub_66.omp'))), 66, 'omsc unsealed_pub_66');
  assertEq(fs.statSync(path.join(dir, 'omsc/truncated_671b.omp')).size, 671, 'omsc truncated_671b');

  // OMINSP01
  verifyOminspFile(path.join(dir, 'ominsp/wrap_omtr_coupled.ominsp'));
  verifyOminspFile(path.join(dir, 'ominsp/wrap_jsonl.ominsp'));
  verifyOminspFile(path.join(dir, 'ominsp/wrap_cnf.ominsp'));

  // Text & Engines & .om presence checks
  const required = [
    'text/causal_valid.jsonl',
    'text/http_log_valid.jsonl',
    'text/causal_cycle.jsonl',
    'text/retry_op14.jsonl',
    'text/malformed.jsonl',
    'text/empty.txt',
    'text/trace_valid_20.tsv',
    'text/trace_short_15.tsv',
    'text/trace_malformed.tsv',
    'text/cnf_sat_2sat.cnf',
    'text/cnf_unsat_2sat.cnf',
    'text/cnf_3cnf_witt.cnf',
    'text/cnf_empty_comments.cnf',
    'text/cnf_invalid_huge.cnf',
    'engines/p11_pos0.bin',
    'engines/p11_cyc0.bin',
    'engines/p11_trunc.bin',
    'engines/p11_skew_conflict.bin',
    'engines/p12_bell_shuf.txt',
    'engines/p13_layers_mdl.txt',
    'engines/p15_mrmoe_async.txt',
    'engines/p15_mrmoe_acausal.txt',
    'engines/p17_p5_star.txt',
    'engines/p17_g5_star.txt',
    'om_src/clean_under12.om',
    'om_src/reg_pressure_12plus.om',
    'om_src/retry_digon_cycle.om',
    'om_src/witt_blindspot.om',
    'om_src/invalid_syntax.om',
  ];
  for (const rel of required) {
    if (!fs.existsSync(path.join(dir, rel))) {
      throw new Error(`VERIFY_FAIL: missing fixture ${rel}`);
    }
  }
  return true;
}

function flipBitBuffer(srcBuf, byteOffset, bitMask = 1) {
  if (!Number.isInteger(byteOffset) || byteOffset < 0 || byteOffset >= srcBuf.length) {
    throw new Error(`flip-bit offset ${byteOffset} out of range (len=${srcBuf.length})`);
  }
  if (!Number.isInteger(bitMask) || (bitMask & 0xff) === 0) {
    throw new Error(`flip-bit mask ${bitMask} must be an integer with non-zero low byte`);
  }
  const out = Buffer.from(srcBuf);
  out[byteOffset] ^= (bitMask & 0xff);
  return out;
}

export function flipBit(inPath, outPath, byteOffset, bitMask = 1) {
  const buf = flipBitBuffer(fs.readFileSync(inPath), byteOffset, bitMask);
  fs.mkdirSync(path.dirname(outPath), { recursive: true });
  fs.writeFileSync(outPath, buf);
}

function main() {
  const args = process.argv.slice(2);
  if (args.length === 0) {
    console.error('Usage: gen_fixtures.mjs --out <dir> | --verify <dir> | --flip-bit <in> <out> <offset> [mask]');
    process.exit(2);
  }
  for (let i = 0; i < args.length; i++) {
    if (args[i] === '--out') {
      const dir = args[++i];
      if (!dir) process.exit(2);
      generateAllFixtures(dir);
      console.log(`FIXTURES_GENERATED: ${dir}`);
    } else if (args[i] === '--verify') {
      const dir = args[++i];
      if (!dir) process.exit(2);
      verifyAllFixtures(dir);
      console.log(`FIXTURES_VERIFIED: ${dir}`);
    } else if (args[i] === '--flip-bit') {
      const inPath = args[++i];
      const outPath = args[++i];
      const offStr = args[++i];
      if (!inPath || !outPath || offStr === undefined || offStr.startsWith('--') || !/^\d+$/.test(offStr)) {
        console.error('Invalid --flip-bit arguments');
        process.exit(2);
      }
      let maskStr = '1';
      if (i + 1 < args.length && !args[i + 1].startsWith('--')) {
        maskStr = args[++i];
      }
      if (!/^(0x[0-9a-fA-F]+|\d+)$/.test(maskStr)) {
        console.error(`Invalid --flip-bit mask: ${maskStr}`);
        process.exit(2);
      }
      const off = Number(offStr);
      const mask = Number(maskStr);
      if (!Number.isInteger(off) || !Number.isInteger(mask) || (mask & 0xff) === 0) {
        console.error(`Invalid --flip-bit offset=${offStr} mask=${maskStr}`);
        process.exit(2);
      }
      flipBit(inPath, outPath, off, mask);
      console.log(`FLIP_BIT_OK: ${outPath} offset=${off} mask=${mask}`);
    } else {
      console.error(`Unknown arg: ${args[i]}`);
      process.exit(2);
    }
  }
}

main();
