// The phone as a gamepad for World Night Ride.
// phone page -> wss (tailscale serve, /ride) -> here (127.0.0.1:8789) -> DevTools port of the game's own Chrome.
// Or the tablet is the screen: it opens the game from here (https ...:8443 -> 127.0.0.1:8790, passed on unchanged from the
// game's site but for one script), draws it itself, and the phone's input goes to it for as long as it is open.
// That is another origin than /ride, /cat and the rest, so the game's own code can't reach those.
// Only the Tailscale login in ~/.config/cat-remote/allowed-login gets in. Only numbers from the phone go on.
import http from 'node:http';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { homedir } from 'node:os';
import { Readable } from 'node:stream';
import { pipeline } from 'node:stream/promises';

const PORT = 8789, SCREEN = 8790, SCREEN_HTTPS = 8443, CDP = 'http://127.0.0.1:9333/json', GAME = 'https://world-night-ride.pages.dev/';
const LOGIN = readFileSync(homedir() + '/.config/cat-remote/allowed-login', 'utf8').trim();
if (!LOGIN) throw new Error('allowed-login is empty');
const PAGE = readFileSync(new URL('./pad.html', import.meta.url));
let NAME = '';
while (!NAME) {
  try { NAME = JSON.parse(execFileSync('/usr/bin/tailscale', ['status', '--json', '--peers=false'])).Self.DNSName.replace(/\.$/, '').toLowerCase(); } catch {}
  if (!NAME) await new Promise(r => setTimeout(r, 3000));
}

// ---- the game's side: a made-up pad. Without news from the phone for 400 ms everything is let go
const SHIM = `(() => { if (window.__nr) return;
  // 60 pictures a second are enough; at 120 the laptop gets close to 100 degrees
  const raf = window.requestAnimationFrame.bind(window); let ok = -1e9;
  window.requestAnimationFrame = f => raf(function g(t) { if (t === ok || t - ok > 14) { ok = t; f(t); } else raf(g); });
  const real = navigator.getGamepads.bind(navigator), B = 17;
  const s = window.__nr = { t: -1e9, a: [0,0,0,0], b: Array(B).fill(0), set(a, b) { this.t = performance.now(); this.a = a; this.b = b; } };
  navigator.getGamepads = () => { const age = performance.now() - s.t; if (age > 15000) return real();
    const live = age < 400;
    return [{ id: 'Phone (STANDARD GAMEPAD)', index: 0, connected: true, mapping: 'standard', timestamp: s.t,
      axes: live ? s.a : [0,0,0,0], buttons: s.b.map(v => { v = live ? v : 0; return { value: v, pressed: v > .5, touched: v > 0 }; }) }]; };
})()`;
let cdp = null, id = 0, phone = null, screen = null;
const send = (method, params) => { if (cdp?.readyState === 1) cdp.send(JSON.stringify({ id: ++id, method, params })); };
async function link() {
  if (cdp) return;
  try {
    const p = (await (await fetch(CDP, { signal: AbortSignal.timeout(2000) })).json()).find(x => x.type === 'page' && x.url.startsWith(GAME));
    if (!p || cdp) return;
    const ws = cdp = new WebSocket(p.webSocketDebuggerUrl);
    ws.onopen = () => { send('Page.enable'); send('Page.addScriptToEvaluateOnNewDocument', { source: SHIM }); send('Runtime.evaluate', { expression: SHIM }); console.log('game linked'); tell(); };
    ws.onclose = ws.onerror = () => { if (cdp === ws) { cdp = null; tell(); } };
  } catch {}
}
setInterval(link, 1500); link();

const num = (v, lo, hi) => Number.isFinite(v) ? Math.round(Math.min(hi, Math.max(lo, v)) * 1000) / 1000 : 0;
function input(m) {
  if (!Array.isArray(m?.a) || !Array.isArray(m?.b)) return;
  const a = [0, 1, 2, 3].map(i => num(m.a[i], -1, 1)), b = Array.from({ length: 17 }, (_, i) => num(m.b[i], 0, 1));
  if (screen) { if (screen.writableLength < 4096) screen.write(frame(1, JSON.stringify([a, b]))); return; }
  send('Runtime.evaluate', { expression: `window.__nr?.set(${JSON.stringify(a)},${JSON.stringify(b)})` });
}
// a real key press, so that the browser lets the game play sound
const wake = () => { for (const type of ['keyDown', 'keyUp']) send('Input.dispatchKeyEvent', { type, code: 'ShiftLeft', key: 'Shift', windowsVirtualKeyCode: 16 }); };

// ---- who may come in
const allowed = (q, host, nav) => { const h = q.headers, site = h['sec-fetch-site'];
  return h['tailscale-user-login'] === LOGIN && (h.host || '').toLowerCase() === host
    && (h.origin === undefined || h.origin === 'https://' + host)
    && (['none', 'same-origin', undefined].includes(site) || nav && q.method === 'GET' && h['sec-fetch-mode'] === 'navigate' && h['sec-fetch-dest'] === 'document'); };
const out = (r, c, t, b) => { r.writeHead(c, { 'Content-Type': t + '; charset=utf-8', 'Cache-Control': 'no-store', 'X-Frame-Options': 'DENY' }); r.end(b); };

// ---- a small WebSocket server
const frame = (op, s) => { const d = Buffer.from(s); return Buffer.concat([d.length < 126 ? Buffer.from([0x80 | op, d.length]) : Buffer.from([0x80 | op, 126, d.length >> 8, d.length & 255]), d]); };
function accept(q, s, host, path, onText) {
  s.on('error', () => s.destroy());
  const key = q.headers['sec-websocket-key'];
  if (!allowed(q, host) || !q.headers.origin || !key || q.url.split('?')[0] !== path) { s.end('HTTP/1.1 403 Forbidden\r\nConnection: close\r\n\r\n'); return false; }
  s.setNoDelay(true); s.setTimeout(10000, () => s.destroy());
  s.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ' + createHash('sha1').update(key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64') + '\r\n\r\n');
  let buf = Buffer.alloc(0);
  s.on('data', d => {
    buf = Buffer.concat([buf, d]); const got = [];
    while (buf.length >= 6) {
      const op = buf[0] & 15; let n = buf[1] & 127, o = 2;
      if (!(buf[1] & 128) || n === 127) return s.destroy();
      if (n === 126) { if (buf.length < 8) break; n = buf.readUInt16BE(2); o = 4; }
      if (n > 2048) return s.destroy();
      if (buf.length < o + 4 + n) break;
      const m = buf.subarray(o, o + 4), p = Buffer.from(buf.subarray(o + 4, o + 4 + n)); for (let i = 0; i < n; i++) p[i] ^= m[i & 3];
      buf = buf.subarray(o + 4 + n);
      if (op === 8) return s.end(frame(8, ''));
      if (op === 9) s.write(frame(10, p.subarray(0, 125)));
      if (op === 1) try { got.push(JSON.parse(p)); } catch {}
    }
    if (got.length) onText?.(got);
  });
  return true;
}
const TAKEN = Buffer.from([0x0f, 0xa0]);      // close code 4000: another device took over

// ---- the phone's side; one phone at a time: the newest
function tell() { if (phone && !phone.destroyed) phone.write(frame(1, JSON.stringify({ game: screen ? 'tablet' : cdp?.readyState === 1 ? 'pc' : '' }))); }
const server = http.createServer((q, r) => {
  if (!allowed(q, NAME, true)) return out(r, 403, 'text/plain', '這個帳號不能使用');
  if (q.method === 'GET' && ['/', ''].includes(q.url.split('?')[0])) return out(r, 200, 'text/html', PAGE);
  if (q.method === 'GET' && q.url === '/preview') try { return out(r, 200, 'text/html', readFileSync(homedir() + '/.cache/night-ride-mock/preview.html')); } catch {}      // design drafts
  out(r, 404, 'text/plain', '沒有這個頁面');
});
server.on('upgrade', (q, s) => {
  if (!accept(q, s, NAME, '/ws', got => { let last = null; for (const m of got) if (m?.p) s.write(frame(1, JSON.stringify({ p: num(m.p, 0, 1e13) }))); else last = m; if (last && phone === s) input(last); })) return;
  if (phone && !phone.destroyed) phone.end(frame(8, TAKEN));
  phone = s; console.log('phone on'); if (!screen) wake(); tell();
  s.on('close', () => { if (phone === s) { input({ a: [0, 0, 0, 0], b: [] }); phone = null; console.log('phone off'); } });
});
server.listen(PORT, '127.0.0.1', () => console.log(`listening on 127.0.0.1:${PORT} for https://${NAME}/ride`));

// ---- the tablet's side
const HOST2 = `${NAME}:${SCREEN_HTTPS}`;
const CLIENT = SHIM + `;(() => { let ws, lock;
  const go = () => { if (document.hidden || ws && ws.readyState < 2) return; ws = new WebSocket('wss://' + location.host + '/__nr/ws');
    ws.onmessage = e => { const m = JSON.parse(e.data); window.__nr.set(m[0], m[1]); }; ws.onclose = e => { if (e.code !== 4000) setTimeout(go, 1000); }; };
  const awake = async () => { try { if (!lock || lock.released) lock = await navigator.wakeLock.request('screen'); } catch {} };
  document.addEventListener('visibilitychange', () => { if (document.hidden) ws?.close(); else { go(); awake(); } });
  addEventListener('pointerup', awake); setInterval(() => { if (ws?.readyState === 1) ws.send('0'); }, 3000); go(); })();`;
const tablet = http.createServer(async (q, r) => {
  if (!allowed(q, HOST2, true)) return out(r, 403, 'text/plain', '這個帳號不能使用');
  if (q.method !== 'GET' && q.method !== 'HEAD') return out(r, 405, 'text/plain', '不支援');
  if (q.url === '/__nr/pad.js') return out(r, 200, 'text/javascript', CLIENT);
  try {
    const u = new URL(q.url, GAME); if (u.origin !== new URL(GAME).origin) return out(r, 404, 'text/plain', '沒有這個頁面');
    const ask = {}; for (const k of ['if-none-match', 'if-modified-since', 'range']) if (q.headers[k]) ask[k] = q.headers[k];
    const html = u.pathname === '/' || u.pathname === '/index.html'; if (html) for (const k in ask) delete ask[k];
    const a = await fetch(u, { method: q.method, headers: ask }), h = {};
    for (const k of ['content-type', 'cache-control', 'etag', 'last-modified', 'content-range', 'accept-ranges']) if (a.headers.get(k)) h[k] = a.headers.get(k);
    if (html && a.ok) { delete h.etag; h['cache-control'] = 'no-store'; r.writeHead(a.status, h); return r.end((await a.text()).replace('<head>', '<head><script src="/__nr/pad.js"></script>')); }
    if (!a.headers.get('content-encoding') && a.headers.get('content-length')) h['content-length'] = a.headers.get('content-length');
    r.writeHead(a.status, h); if (!a.body || q.method === 'HEAD') return r.end();
    await pipeline(Readable.fromWeb(a.body), r);
  } catch (e) { if (!r.headersSent) out(r, 502, 'text/plain', '連不到遊戲網站'); else r.destroy(); }
});
tablet.on('upgrade', (q, s) => {
  if (!accept(q, s, HOST2, '/__nr/ws')) return;
  if (screen && !screen.destroyed) screen.end(frame(8, TAKEN));
  if (!screen) input({ a: [0, 0, 0, 0], b: [] });        // the computer's game lets go
  screen = s; console.log('tablet on'); tell();
  s.on('close', () => { if (screen === s) { screen = null; console.log('tablet off'); tell(); } });
});
tablet.listen(SCREEN, '127.0.0.1', () => console.log(`listening on 127.0.0.1:${SCREEN} for https://${HOST2}/`));
