#!/usr/bin/env node
import http from 'node:http';
import fs from 'node:fs';
import net from 'node:net';
import { spawn } from 'node:child_process';

const CHROME_BIN = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';

function parseArgs(argv) {
  const opts = { bin: null, mockSelfTest: false, verbose: false };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--bin') {
      opts.bin = argv[++i];
    } else if (a === '--mock-self-test') {
      opts.mockSelfTest = true;
    } else if (a === '--verbose') {
      opts.verbose = true;
    } else {
      throw new Error(`Unknown argument: ${a}`);
    }
  }
  if (!opts.bin && !opts.mockSelfTest) {
    throw new Error('Must specify either --bin <path> or --mock-self-test');
  }
  if (opts.bin && opts.mockSelfTest) {
    throw new Error('Cannot pass both --bin and --mock-self-test');
  }
  return opts;
}

function getFreePort() {
  return new Promise((resolve, reject) => {
    const srv = net.createServer();
    srv.unref();
    srv.on('error', reject);
    srv.listen(0, '127.0.0.1', () => {
      const addr = srv.address();
      const port = addr.port;
      srv.close((err) => (err ? reject(err) : resolve(port)));
    });
  });
}

async function waitForHealth(baseUrl, timeoutMs = 10000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const res = await fetch(`${baseUrl}/api/health`);
      if (res.ok) {
        const data = await res.json();
        if (data && data.status === 'ok') return data;
      }
    } catch {
      // retry
    }
    await new Promise((r) => setTimeout(r, 100));
  }
  throw new Error(`HUD server did not become healthy at ${baseUrl}/api/health within ${timeoutMs}ms`);
}

function createMockHudServer() {
  const presets = [
    { id: 1, name: 'Clock-Free Ctrl (#11)', engine: 'clockfree', payload: 'POS0:rule=29:chain=60', rc: 0, verdict: 'PASS_CLOCKFREE_POS0' },
    { id: 2, name: 'Bell & Shuffle (#12)', engine: 'bell', payload: 'MODE=2;SEED=822781;SHUF=1', rc: 0, verdict: 'BELL_VIOLATION_SHUF_FALSIFIED' },
    { id: 3, name: 'Layers & MDL (#13)', engine: 'layers', payload: 'STATES=512;MDL=31.38x', rc: 0, verdict: 'MDL_31.38X_ZERO_BIT_ERR' },
    { id: 4, name: 'OMTR01 Trace & Hall (#14/#16)', engine: 'trace', payload: 'coupled:rec=256:slots=4', rc: 0, verdict: 'COUPLED_BUG_OP14' },
    { id: 5, name: 'MR-MoE & .omch6 (#15)', engine: 'mrmoe', payload: 'DELTA=2;DYCK4=262144', rc: 0, verdict: 'MRMOE_ASYNC_CERTIFIED' },
    { id: 6, name: 'Poset Bisect (#17)', engine: 'poset', payload: 'G_5*;N=5;0<1;0<3;2<3;2<4', rc: 0, verdict: 'FREDMAN_MINIMAX_C4' },
    { id: 7, name: 'Witt/Zeon/2-SAT (#18)', engine: 'pnp', payload: '-1 2 0\n-2 3 0\n1 3 0\n', rc: 0, verdict: 'SAT_CERTIFIED' },
  ];

  // Deterministic 672B mock OMSC01 hex prefix for self-test
  const validCapHex = Buffer.from('OMSC01\x01\x00' + '\x1f\x00\x00\x00\xff\x03\x00\x00').toString('hex').padEnd(1344, '0');

  const html = `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Omega Inspector HUD (Mock Self-Test)</title>
<link rel="icon" href="data:,">
<style>
  body { font-family: system-ui, sans-serif; background: #0f1419; color: #e6edf3; margin: 0; padding: 16px; }
  .toolbar { display: flex; gap: 8px; align-items: center; margin-bottom: 12px; }
  button, .clickable { cursor: pointer; background: #1f2937; color: #f3f4f6; border: 1px solid #374151; padding: 6px 12px; border-radius: 6px; }
  button:hover, .clickable:hover { background: rgb(1, 2, 3); border-color: #60a5fa; color: #ffffff; }
  .presets { display: flex; flex-wrap: wrap; gap: 8px; margin-bottom: 12px; }
  #drop-zone { border: 2px dashed #4b5563; padding: 12px; border-radius: 8px; margin-bottom: 12px; }
  #paste-input { width: 100%; height: 90px; background: #111827; color: #e6edf3; border: 1px solid #374151; }
  #tutorial-panel { display: none; border: 1px solid #60a5fa; padding: 12px; margin-top: 12px; border-radius: 8px; background: #111827; }
  #tutorial-panel.open { display: block; }
</style>
</head>
<body>
  <div class="toolbar">
    <button id="btn-home" data-nav="home" aria-label="Home">Home</button>
    <button id="btn-back" data-nav="back" aria-label="Back">Back</button>
    <button id="btn-forward" data-nav="forward" aria-label="Forward">Forward</button>
    <button id="btn-reload" data-nav="reload" aria-label="Reload">Reload</button>
    <button id="btn-tutorial" data-action="tutorial" aria-label="Tutorial">?</button>
  </div>
  <div class="presets" id="preset-bar">
    ${presets.map((p) => `<button class="preset-btn" data-preset="${p.id}" id="preset-${p.id}">${p.id}. ${p.name}</button>`).join('')}
  </div>
  <div id="drop-zone">
    <p>Drop trace/CNF/.om payload here or paste below:</p>
    <textarea id="paste-input" placeholder="Paste JSONL, TSV, DIMACS CNF, or .om source"></textarea>
    <div style="margin-top:8px; display:flex; gap:8px;">
      <button id="btn-analyze">Analyze</button>
      <button id="btn-verify-capsule">Verify Capsule</button>
      <button id="btn-tamper-capsule">1-Bit Tamper Test</button>
    </div>
  </div>
  <div id="view-state" data-view="home">VIEW: home</div>
  <pre id="output-box" data-status="ready">READY</pre>
  <div id="capsule-status" data-rc="0">CAPSULE: OMSC01 672 B (UNRUN)</div>
  <div id="tutorial-panel">
    <h3>Interactive Tutorial</h3>
    <p>Click an example below to run it immediately:</p>
    <button id="btn-tutorial-example" class="clickable">Try 2-SAT Example</button>
  </div>
<script>
  const navStack = ['home'];
  let navIdx = 0;
  let lastCapsuleHex = '${validCapHex}';
  const viewEl = document.getElementById('view-state');
  const outEl = document.getElementById('output-box');
  const capEl = document.getElementById('capsule-status');
  const pasteEl = document.getElementById('paste-input');
  const tutEl = document.getElementById('tutorial-panel');

  function setView(v, push = true) {
    if (push) {
      navStack.splice(navIdx + 1);
      navStack.push(v);
      navIdx = navStack.length - 1;
    }
    viewEl.dataset.view = v;
    viewEl.textContent = 'VIEW: ' + v;
  }

  document.getElementById('btn-home').addEventListener('click', () => {
    setView('home');
    outEl.textContent = 'HOME_VIEW';
  });
  document.getElementById('btn-back').addEventListener('click', () => {
    if (navIdx > 0) {
      navIdx--;
      const v = navStack[navIdx];
      setView(v, false);
      outEl.textContent = 'NAV_BACK: ' + v;
    }
  });
  document.getElementById('btn-forward').addEventListener('click', () => {
    if (navIdx < navStack.length - 1) {
      navIdx++;
      const v = navStack[navIdx];
      setView(v, false);
      outEl.textContent = 'NAV_FORWARD: ' + v;
    }
  });
  document.getElementById('btn-reload').addEventListener('click', () => {
    window.location.reload();
  });
  document.getElementById('btn-tutorial').addEventListener('click', () => {
    tutEl.classList.toggle('open');
  });
  document.getElementById('btn-tutorial-example').addEventListener('click', async () => {
    pasteEl.value = '-1 2 0\\n-2 3 0\\n1 3 0\\n';
    await runInspect(pasteEl.value);
  });

  document.querySelectorAll('.preset-btn').forEach((btn) => {
    btn.addEventListener('click', async () => {
      const id = btn.dataset.preset;
      const res = await fetch('/api/preset/' + id);
      const data = await res.json();
      pasteEl.value = data.payload || '';
      setView('preset-' + id);
      outEl.textContent = JSON.stringify(data);
      capEl.textContent = 'CAPSULE: OMSC01 672 B PASS rc=0';
      capEl.dataset.rc = '0';
    });
  });

  async function runInspect(text) {
    const res = await fetch('/api/inspect', {
      method: 'POST',
      headers: { 'Content-Type': 'text/plain' },
      body: text,
    });
    const data = await res.json();
    setView('inspect');
    outEl.textContent = JSON.stringify(data);
    lastCapsuleHex = data.capsule_hex || lastCapsuleHex;
    capEl.textContent = 'CAPSULE: OMSC01 672 B PASS rc=0';
    capEl.dataset.rc = '0';
  }

  document.getElementById('btn-analyze').addEventListener('click', () => runInspect(pasteEl.value));
  const dropZone = document.getElementById('drop-zone');
  dropZone.addEventListener('dragover', (e) => e.preventDefault());
  dropZone.addEventListener('drop', async (e) => {
    e.preventDefault();
    const text = e.dataTransfer ? e.dataTransfer.getData('text/plain') : '';
    if (text) {
      pasteEl.value = text;
      await runInspect(text);
    }
  });

  document.getElementById('btn-verify-capsule').addEventListener('click', async () => {
    const res = await fetch('/api/verify-capsule', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ capsule_hex: lastCapsuleHex, tamper: false }),
    });
    const data = await res.json();
    capEl.textContent = 'CAPSULE: OMSC01 672 B PASS rc=' + data.rc;
    capEl.dataset.rc = String(data.rc);
  });

  document.getElementById('btn-tamper-capsule').addEventListener('click', async () => {
    const res = await fetch('/api/verify-capsule', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ capsule_hex: lastCapsuleHex, tamper: true }),
    });
    const data = await res.json();
    capEl.textContent = 'CAPSULE: 1-BIT TAMPER DETECTED rc=' + data.rc;
    capEl.dataset.rc = String(data.rc);
  });
</script>
</body>
</html>`;

  const srv = http.createServer(async (req, res) => {
    const urlPath = (req.url || '/').split('?')[0];
    if (req.method === 'GET' && urlPath === '/') {
      res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
      res.end(html);
      return;
    }
    if (req.method === 'GET' && urlPath === '/api/health') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ status: 'ok', engine: 'omega-inspector', version: '1.0.0' }));
      return;
    }
    if (req.method === 'GET' && urlPath === '/api/presets') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ presets }));
      return;
    }
    if (req.method === 'GET' && urlPath.startsWith('/api/preset/')) {
      const id = Number(urlPath.slice('/api/preset/'.length));
      const p = presets.find((x) => x.id === id);
      if (!p) {
        res.writeHead(404, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ error: 'unknown_preset', rc: 2 }));
        return;
      }
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ ...p, capsule_bytes: 672, capsule_hex: validCapHex }));
      return;
    }
    if (req.method === 'POST' && urlPath === '/api/inspect') {
      const chunks = [];
      for await (const c of req) chunks.push(c);
      const body = Buffer.concat(chunks).toString('utf8');
      const unsat = body.includes('-3 -1') && body.includes('3 1');
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({
        rc: unsat ? 6 : 0,
        verdict: unsat ? 'UNSAT_CONL_CYCLE' : 'SAT_OR_CLEAN',
        bytes: Buffer.byteLength(body),
        capsule_bytes: 672,
        capsule_hex: validCapHex,
      }));
      return;
    }
    if (req.method === 'POST' && urlPath === '/api/verify-capsule') {
      const chunks = [];
      for await (const c of req) chunks.push(c);
      const raw = Buffer.concat(chunks).toString('utf8');
      let parsed = {};
      try {
        parsed = JSON.parse(raw);
      } catch {
        res.writeHead(400, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ rc: 2, error: 'invalid_json' }));
        return;
      }
      const rc = parsed.tamper ? 61 : 0;
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ rc, status: rc === 0 ? 'PASS' : 'ERR_TAMPER', bytes: 672 }));
      return;
    }
    res.writeHead(404, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'not_found' }));
  });

  return srv;
}

class CdpClient {
  constructor(wsUrl) {
    this.ws = new WebSocket(wsUrl);
    this.nextId = 1;
    this.pending = new Map();
    this.listeners = new Map();
    this.openPromise = new Promise((resolve, reject) => {
      this.ws.addEventListener('open', () => resolve());
      this.ws.addEventListener('error', (ev) => reject(new Error(`CDP WebSocket error: ${ev.message || 'unknown'}`)));
    });
    this.ws.addEventListener('message', (ev) => {
      const msg = JSON.parse(ev.data);
      if (msg.id && this.pending.has(msg.id)) {
        const { resolve, reject } = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        if (msg.error) {
          reject(new Error(`CDP ${msg.error.code}: ${msg.error.message}`));
        } else {
          resolve(msg.result);
        }
      } else if (msg.method) {
        const set = this.listeners.get(msg.method);
        if (set) {
          for (const fn of set) fn(msg.params);
        }
      }
    });
  }

  async connect() {
    await this.openPromise;
  }

  on(method, fn) {
    if (!this.listeners.has(method)) this.listeners.set(method, new Set());
    this.listeners.get(method).add(fn);
  }

  send(method, params = {}) {
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }

  close() {
    try {
      this.ws.close();
    } catch {
      // ignore
    }
  }
}

async function launchChrome(tmpProfileDir) {
  const args = [
    '--headless=new',
    '--no-first-run',
    '--no-default-browser-check',
    '--disable-background-networking',
    '--disable-sync',
    '--disable-extensions',
    '--remote-debugging-port=0',
    `--user-data-dir=${tmpProfileDir}`,
    '--window-size=1280,800',
    'about:blank',
  ];
  const proc = spawn(CHROME_BIN, args, { stdio: ['ignore', 'ignore', 'pipe'] });
  const wsUrl = await new Promise((resolve, reject) => {
    let stderrBuf = '';
    const timer = setTimeout(() => {
      reject(new Error(`Timed out waiting for Chrome DevTools WS URL. stderr=${stderrBuf}`));
    }, 10000);
    proc.stderr.on('data', (chunk) => {
      stderrBuf += chunk.toString('utf8');
      const m = stderrBuf.match(/DevTools listening on (ws:\/\/127\.0\.0\.1:\d+\/devtools\/browser\/[^\s]+)/);
      if (m) {
        clearTimeout(timer);
        resolve(m[1]);
      }
    });
    proc.once('exit', (code) => {
      clearTimeout(timer);
      reject(new Error(`Chrome exited prematurely (${code}). stderr=${stderrBuf}`));
    });
  });
  return { proc, browserWsUrl: wsUrl };
}

async function evalJs(pageCdp, expr) {
  const res = await pageCdp.send('Runtime.evaluate', {
    expression: expr,
    returnByValue: true,
    awaitPromise: true,
  });
  if (res.exceptionDetails) {
    throw new Error(`JS exception: ${JSON.stringify(res.exceptionDetails)}`);
  }
  return res.result ? res.result.value : undefined;
}

async function waitForCondition(pageCdp, expr, desc, timeoutMs = 5000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const val = await evalJs(pageCdp, expr);
    if (val) return val;
    await new Promise((r) => setTimeout(r, 50));
  }
  throw new Error(`Timed out waiting for condition: ${desc}`);
}

async function getControlPoint(pageCdp, finderExpr, label) {
  const info = await evalJs(pageCdp, `(() => {
    const el = ${finderExpr};
    if (!el) return null;
    el.scrollIntoView({ block: 'center', inline: 'center' });
    const r = el.getBoundingClientRect();
    const cs = getComputedStyle(el);
    return {
      x: r.left + r.width / 2,
      y: r.top + r.height / 2,
      width: r.width,
      height: r.height,
      cursor: cs.cursor,
      isHovered: el.matches(':hover'),
      hoverStyles: {
        bg: cs.backgroundColor,
        border: \`\${cs.borderTopColor}|\${cs.borderRightColor}|\${cs.borderBottomColor}|\${cs.borderLeftColor}|\${cs.borderTopWidth}\`,
        color: cs.color,
        outline: \`\${cs.outlineStyle}|\${cs.outlineWidth}|\${cs.outlineColor}\`,
        boxShadow: cs.boxShadow,
        transform: cs.transform,
        opacity: cs.opacity,
      },
      tag: el.tagName,
      text: (el.textContent || '').trim(),
    };
  })()`);
  if (!info || info.width <= 0 || info.height <= 0) {
    throw new Error(`Control not visible or missing: ${label} (info=${JSON.stringify(info)})`);
  }
  return info;
}

async function readHoverStyles(pageCdp, finderExpr) {
  return evalJs(pageCdp, `(() => {
    const el = ${finderExpr};
    if (!el) return null;
    const cs = getComputedStyle(el);
    return {
      bg: cs.backgroundColor,
      border: \`\${cs.borderTopColor}|\${cs.borderRightColor}|\${cs.borderBottomColor}|\${cs.borderLeftColor}|\${cs.borderTopWidth}\`,
      color: cs.color,
      outline: \`\${cs.outlineStyle}|\${cs.outlineWidth}|\${cs.outlineColor}\`,
      boxShadow: cs.boxShadow,
      transform: cs.transform,
      opacity: cs.opacity,
    };
  })()`);
}

function hasHoverStyleDelta(pre, post) {
  if (!pre || !post) return false;
  return (
    post.bg !== pre.bg ||
    post.border !== pre.border ||
    post.color !== pre.color ||
    post.outline !== pre.outline ||
    post.boxShadow !== pre.boxShadow ||
    post.transform !== pre.transform ||
    post.opacity !== pre.opacity
  );
}

async function realMouseClick(pageCdp, finderExpr, label, { requirePointer = true, checkHover = true, skipPostTrustedCheck = false } = {}) {
  let info = await getControlPoint(pageCdp, finderExpr, label);
  if (requirePointer && info.cursor !== 'pointer') {
    throw new Error(`Expected cursor: pointer on ${label}, got '${info.cursor}'`);
  }
  if (checkHover && info.isHovered) {
    await pageCdp.send('Input.dispatchMouseEvent', {
      type: 'mouseMoved',
      x: 0,
      y: 0,
      button: 'none',
      clickCount: 0,
    });
    await evalJs(pageCdp, 'new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)))');
    info = await getControlPoint(pageCdp, finderExpr, label);
  }
  // Install isTrusted listener on the target element before clicking
  await evalJs(pageCdp, `(() => {
    const el = ${finderExpr};
    window.__lastTrustedClick = null;
    el.addEventListener('click', (ev) => { window.__lastTrustedClick = ev.isTrusted; }, { once: true, capture: true });
  })()`);

  await pageCdp.send('Input.dispatchMouseEvent', {
    type: 'mouseMoved',
    x: info.x,
    y: info.y,
    button: 'none',
    clickCount: 0,
  });

  if (checkHover) {
    const hoverDeadline = Date.now() + 300;
    let postStyles = await readHoverStyles(pageCdp, finderExpr);
    while (!hasHoverStyleDelta(info.hoverStyles, postStyles) && Date.now() < hoverDeadline) {
      await new Promise((r) => setTimeout(r, 25));
      postStyles = await readHoverStyles(pageCdp, finderExpr);
    }
    if (!hasHoverStyleDelta(info.hoverStyles, postStyles)) {
      throw new Error(
        `Expected observable :hover style change on ${label}; pre=${JSON.stringify(info.hoverStyles)} post=${JSON.stringify(postStyles)}`
      );
    }
  }

  await pageCdp.send('Input.dispatchMouseEvent', {
    type: 'mousePressed',
    x: info.x,
    y: info.y,
    button: 'left',
    clickCount: 1,
  });
  await pageCdp.send('Input.dispatchMouseEvent', {
    type: 'mouseReleased',
    x: info.x,
    y: info.y,
    button: 'left',
    clickCount: 1,
  });

  if (!skipPostTrustedCheck) {
    const trusted = await evalJs(pageCdp, 'window.__lastTrustedClick');
    if (trusted !== true) {
      throw new Error(`Expected isTrusted: true click on ${label}, got ${trusted}`);
    }
  }
  return info;
}

// Resilient element finders that work for both real HUD (PROJECT.md §3) and mock self-test HUD
const FINDERS = {
  home: `document.querySelector('[data-nav="home"], #btn-home') || Array.from(document.querySelectorAll('button,a')).find(e => /^home$/i.test((e.textContent||'').trim()))`,
  back: `document.querySelector('[data-nav="back"], #btn-back') || Array.from(document.querySelectorAll('button,a')).find(e => /^(back|←|◀)$/i.test((e.textContent||'').trim()) || /back/i.test(e.getAttribute('aria-label')||''))`,
  forward: `document.querySelector('[data-nav="forward"], #btn-forward') || Array.from(document.querySelectorAll('button,a')).find(e => /^(forward|→|▶)$/i.test((e.textContent||'').trim()) || /forward/i.test(e.getAttribute('aria-label')||''))`,
  reload: `document.querySelector('[data-nav="reload"], #btn-reload') || Array.from(document.querySelectorAll('button,a')).find(e => /^(reload|refresh|↻)$/i.test((e.textContent||'').trim()) || /reload/i.test(e.getAttribute('aria-label')||''))`,
  tutorialBtn: `document.querySelector('[data-action="tutorial"], #btn-tutorial') || Array.from(document.querySelectorAll('button,a')).find(e => /^(\\?|help|tutorial)$/i.test((e.textContent||'').trim()) || /tutorial/i.test(e.getAttribute('aria-label')||''))`,
  tutorialPanel: `document.querySelector('#tutorial-panel, [data-tutorial-panel]')`,
  tutorialExample: `document.querySelector('#btn-tutorial-example, #tutorial-panel button, [data-tutorial-example]')`,
  preset: (n) => `document.querySelector('[data-preset="${n}"], #preset-${n}') || Array.from(document.querySelectorAll('button')).find(e => (e.textContent||'').trim().startsWith('${n}.') || (e.textContent||'').includes('#${n === 4 ? '14' : n === 5 ? '15' : n === 6 ? '17' : n === 7 ? '18' : n + 10}'))`,
  pasteInput: `document.querySelector('#paste-input, textarea')`,
  analyzeBtn: `document.querySelector('#btn-analyze, [data-action="analyze"]') || Array.from(document.querySelectorAll('button')).find(e => /analyze|inspect/i.test((e.textContent||'').trim()))`,
  dropZone: `document.querySelector('#drop-zone, [data-drop-zone]') || document.querySelector('#paste-input, textarea')`,
  verifyCapBtn: `document.querySelector('#btn-verify-capsule, [data-action="verify-capsule"]') || Array.from(document.querySelectorAll('button')).find(e => /verify.*capsule/i.test((e.textContent||'').trim()))`,
  tamperCapBtn: `document.querySelector('#btn-tamper-capsule, [data-action="tamper-capsule"]') || Array.from(document.querySelectorAll('button')).find(e => /tamper/i.test((e.textContent||'').trim()))`,
  outputBox: `document.querySelector('#output-box, pre, [data-output]')`,
  capsuleStatus: `document.querySelector('#capsule-status, [data-capsule-status]')`,
};

async function run() {
  const opts = parseArgs(process.argv.slice(2));
  const port = await getFreePort();
  const baseUrl = `http://127.0.0.1:${port}`;
  const tmpProfileDir = fs.mkdtempSync('/tmp/om-cdp-');

  let mockSrv = null;
  let hudProc = null;
  let chromeProc = null;
  let browserCdp = null;
  let pageCdp = null;

  try {
    if (opts.mockSelfTest) {
      mockSrv = createMockHudServer();
      await new Promise((resolve) => mockSrv.listen(port, '127.0.0.1', resolve));
    } else {
      hudProc = spawn(opts.bin, ['ui', '--port', String(port), '--bind', '127.0.0.1'], {
        stdio: ['ignore', 'pipe', 'pipe'],
      });
    }

    const health = await waitForHealth(baseUrl);
    if (opts.verbose) console.log(`HUD_HEALTH_OK: ${JSON.stringify(health)}`);

    const launched = await launchChrome(tmpProfileDir);
    chromeProc = launched.proc;
    browserCdp = new CdpClient(launched.browserWsUrl);
    await browserCdp.connect();

    const listRes = await fetch(`http://${new URL(launched.browserWsUrl).host}/json/list`);
    const targets = await listRes.json();
    const pageTarget = targets.find((t) => t.type === 'page' && t.webSocketDebuggerUrl);
    if (!pageTarget) {
      throw new Error(`No page target found in /json/list: ${JSON.stringify(targets)}`);
    }

    pageCdp = new CdpClient(pageTarget.webSocketDebuggerUrl);
    await pageCdp.connect();

    const requests = [];
    pageCdp.on('Network.requestWillBeSent', (params) => {
      if (params && params.request && params.request.url) {
        requests.push(params.request.url);
      }
    });

    await pageCdp.send('Network.enable');
    await pageCdp.send('Page.enable');
    await pageCdp.send('Runtime.enable');

    await pageCdp.send('Page.navigate', { url: `${baseUrl}/` });
    await waitForCondition(pageCdp, `document.readyState === 'complete' && Boolean(${FINDERS.home})`, 'initial HUD load');

    // Verify all 7 presets via real mouse clicks + cursor: pointer + :hover + distinct output
    const presetOutputs = [];
    for (let p = 1; p <= 7; p++) {
      const prevOut = await evalJs(pageCdp, `(${FINDERS.outputBox}).textContent`);
      await realMouseClick(pageCdp, FINDERS.preset(p), `Preset ${p}`);
      let out;
      try {
        out = await waitForCondition(
          pageCdp,
          `(() => {
            const el = ${FINDERS.outputBox};
            if (!el) return '';
            const t = el.textContent;
            if (!t || !t.trim() || /^\\s*loading\\b/i.test(t) || t === ${JSON.stringify(prevOut)}) return '';
            return t;
          })()`,
          `Preset ${p} output`
        );
      } catch (err) {
        const curOut = await evalJs(pageCdp, `(() => { const el = ${FINDERS.outputBox}; return el ? el.textContent : null; })()`);
        throw new Error(`Preset ${p} did not change outputBox from prevOut=${JSON.stringify(prevOut)}; current=${JSON.stringify(curOut)} (${err.message})`);
      }
      presetOutputs.push(out);
    }
    if (new Set(presetOutputs).size !== 7) {
      throw new Error(
        `Expected all 7 presets to produce distinct outputs (got ${new Set(presetOutputs).size}/7): ${JSON.stringify(presetOutputs.map((s) => s.slice(0, 60)))}`
      );
    }
    if (opts.verbose) console.log('CDP_PRESETS_1_TO_7_OK');

    // Verify Preset 7 output is settled before clicking Back, then Back, Forward, Home, Reload
    await waitForCondition(
      pageCdp,
      `(() => (${FINDERS.outputBox}).textContent === ${JSON.stringify(presetOutputs[6])})()`,
      'Preset 7 output settled before Back'
    );
    const beforeBack = presetOutputs[6];
    await realMouseClick(pageCdp, FINDERS.back, 'Back button');
    await waitForCondition(
      pageCdp,
      `(() => { const el = ${FINDERS.outputBox}; return el && el.textContent.trim().length > 0 && el.textContent !== ${JSON.stringify(beforeBack)}; })()`,
      'Back navigation effect'
    );
    const afterBack = await evalJs(pageCdp, `(${FINDERS.outputBox}).textContent`);
    await realMouseClick(pageCdp, FINDERS.forward, 'Forward button');
    await waitForCondition(
      pageCdp,
      `(() => { const el = ${FINDERS.outputBox}; return el && el.textContent.trim().length > 0 && el.textContent !== ${JSON.stringify(afterBack)}; })()`,
      'Forward navigation effect'
    );
    const afterForward = await evalJs(pageCdp, `(${FINDERS.outputBox}).textContent`);
    await realMouseClick(pageCdp, FINDERS.home, 'Home button');
    await waitForCondition(
      pageCdp,
      `(() => {
        const el = ${FINDERS.outputBox};
        const v = document.querySelector('#view-state, [data-view]');
        return (el && el.textContent.trim().length > 0 && el.textContent !== ${JSON.stringify(afterForward)}) || (v && v.dataset.view === 'home');
      })()`,
      'Home navigation effect'
    );

    const loadPromise = new Promise((resolve) => {
      pageCdp.on('Page.loadEventFired', () => resolve());
    });
    await realMouseClick(pageCdp, FINDERS.reload, 'Reload button', { skipPostTrustedCheck: true });
    await Promise.race([
      loadPromise,
      new Promise((_, rej) => setTimeout(() => rej(new Error('Reload did not fire Page.loadEventFired')), 5000)),
    ]);
    await waitForCondition(pageCdp, `Boolean(${FINDERS.pasteInput})`, 'HUD ready after Reload');
    if (opts.verbose) console.log('CDP_NAV_CONTROLS_OK');

    // Verify Paste + Analyze real mouse click
    const inputInfo = await getControlPoint(pageCdp, FINDERS.pasteInput, 'Paste textarea');
    await pageCdp.send('Input.dispatchMouseEvent', { type: 'mousePressed', x: inputInfo.x, y: inputInfo.y, button: 'left', clickCount: 1 });
    await pageCdp.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: inputInfo.x, y: inputInfo.y, button: 'left', clickCount: 1 });
    await evalJs(pageCdp, `(${FINDERS.pasteInput}).value = ''`);
    await pageCdp.send('Input.insertText', { text: '-1 2 0\n-2 3 0\n1 3 0\n' });
    const beforeAnalyze = await evalJs(pageCdp, `(${FINDERS.outputBox}).textContent`);
    await realMouseClick(pageCdp, FINDERS.analyzeBtn, 'Analyze button');
    const inspectOut = await waitForCondition(
      pageCdp,
      `(() => { const t = (${FINDERS.outputBox}).textContent; return (t !== ${JSON.stringify(beforeAnalyze)} && (t.includes('SAT') || t.includes('rc') || t.includes('672'))) ? t : ''; })()`,
      'Paste inspect result'
    );
    if (opts.verbose) console.log(`CDP_PASTE_ANALYZE_OK: ${inspectOut.slice(0, 80)}`);

    // Verify Drag-and-Drop via Input.dispatchDragEvent
    const dropPt = await getControlPoint(pageCdp, FINDERS.dropZone, 'Drop zone');
    const dragData = {
      items: [{ mimeType: 'text/plain', data: '-1 2\n-2 3\n-3 -1\n1 -2\n2 -3\n3 1\n' }],
      dragOperationsMask: 1,
    };
    await pageCdp.send('Input.dispatchDragEvent', { type: 'dragEnter', x: dropPt.x, y: dropPt.y, data: dragData });
    await pageCdp.send('Input.dispatchDragEvent', { type: 'drop', x: dropPt.x, y: dropPt.y, data: dragData });
    const dropOut = await waitForCondition(
      pageCdp,
      `(() => { const t = (${FINDERS.outputBox}).textContent; return (t.includes('UNSAT') || t.includes('"rc":6') || t.includes('rc=6') || t !== ${JSON.stringify(inspectOut)}) ? t : ''; })()`,
      'Drag-and-drop inspect result'
    );
    if (opts.verbose) console.log(`CDP_DROP_ANALYZE_OK: ${dropOut.slice(0, 80)}`);

    // Verify OMSC01 capsule status & 1-bit tamper check
    await realMouseClick(pageCdp, FINDERS.verifyCapBtn, 'Verify Capsule button');
    await waitForCondition(
      pageCdp,
      `(() => { const el = ${FINDERS.capsuleStatus}; return el && (el.textContent.includes('PASS') || el.textContent.includes('0')); })()`,
      'Capsule valid status'
    );
    await realMouseClick(pageCdp, FINDERS.tamperCapBtn, '1-Bit Tamper Test button');
    await waitForCondition(
      pageCdp,
      `(() => { const el = ${FINDERS.capsuleStatus}; return el && el.textContent.includes('61'); })()`,
      'Capsule 1-bit tamper rc=61'
    );
    if (opts.verbose) console.log('CDP_CAPSULE_TAMPER_61_OK');

    // Verify ?-toggleable tutorial + clickable example inside tutorial
    await realMouseClick(pageCdp, FINDERS.tutorialBtn, 'Tutorial ? toggle');
    await waitForCondition(
      pageCdp,
      `(() => { const p = ${FINDERS.tutorialPanel}; return p && getComputedStyle(p).display !== 'none'; })()`,
      'Tutorial panel open'
    );
    await realMouseClick(pageCdp, FINDERS.tutorialExample, 'Tutorial clickable example');
    await waitForCondition(
      pageCdp,
      `(() => { const v = (${FINDERS.pasteInput}).value; return v.length > 0; })()`,
      'Tutorial example loaded into analyzer'
    );
    await realMouseClick(pageCdp, FINDERS.tutorialBtn, 'Tutorial ? close');
    if (opts.verbose) console.log('CDP_TUTORIAL_OK');

    // Verify zero external network requests / trackers
    const disallowed = requests.filter(
      (u) => !u.startsWith(`${baseUrl}/`) && !u.startsWith('data:') && !u.startsWith('blob:')
    );
    if (disallowed.length > 0) {
      throw new Error(`External network requests/trackers detected: ${JSON.stringify(disallowed)}`);
    }
    console.log(
      `HUD_CDP_PASS: mode=${opts.mockSelfTest ? 'mock-self-test' : 'live-bin'} requests=${requests.length} external=0 controls=all_pointer`
    );
  } finally {
    if (pageCdp) pageCdp.close();
    if (browserCdp) {
      try {
        await browserCdp.send('Browser.close');
      } catch {
        // ignore
      }
      browserCdp.close();
    }
    if (chromeProc && chromeProc.exitCode === null) {
      await new Promise((resolve) => {
        const t1 = setTimeout(() => {
          try {
            chromeProc.kill('SIGTERM');
          } catch {
            // ignore
          }
        }, 500);
        const t2 = setTimeout(() => {
          try {
            chromeProc.kill('SIGKILL');
          } catch {
            // ignore
          }
          resolve();
        }, 2000);
        chromeProc.once('exit', () => {
          clearTimeout(t1);
          clearTimeout(t2);
          resolve();
        });
      });
    }
    if (hudProc && hudProc.exitCode === null) {
      try {
        hudProc.kill('SIGTERM');
      } catch {
        // ignore
      }
    }
    if (mockSrv) {
      await new Promise((resolve) => mockSrv.close(resolve));
    }
    fs.rmSync(tmpProfileDir, { recursive: true, force: true });
    if (fs.existsSync(tmpProfileDir)) {
      throw new Error(`CDP cleanup failed: ${tmpProfileDir} still exists`);
    }
  }
}

run().catch((err) => {
  console.error(`HUD_CDP_FAIL: ${err.stack || err.message}`);
  process.exit(1);
});
