// Neon Bay City — online server
// Serves the Godot web build from ./public and runs WebSocket rooms on /ws.
'use strict';

const http = require('http');
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const { WebSocketServer } = require('ws');

const PORT = Number(process.env.PORT || 8080);
const PUBLIC = path.join(__dirname, 'public');
const MAX_PER_ROOM = Number(process.env.MAX_PER_ROOM || 8);
const PROTOCOL = 1;

// ---------------------------------------------------------------- static files
const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript',
  '.wasm': 'application/wasm',
  '.pck': 'application/octet-stream',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
  '.json': 'application/json',
  '.css': 'text/css',
  '.svg': 'image/svg+xml',
};
const COMPRESSIBLE = new Set(['.html', '.js', '.wasm', '.pck', '.json', '.css', '.svg']);

// Use a pre-compressed sibling only if it is at least as new as the original file.
function fresh(file, suffix, st) {
  try {
    return fs.statSync(file + suffix).mtimeMs >= st.mtimeMs;
  } catch {
    return false;
  }
}

function pickEncoding(req, file, st) {
  const ae = String(req.headers['accept-encoding'] || '');
  if (/\bbr\b/.test(ae) && fresh(file, '.br', st)) return 'br';
  if (/\bgzip\b/.test(ae) && fresh(file, '.gz', st)) return 'gzip';
  return null;
}

function serveStatic(req, res) {
  let urlPath = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  if (urlPath === '/') urlPath = '/index.html';
  const file = path.normalize(path.join(PUBLIC, urlPath));
  if (!file.startsWith(PUBLIC + path.sep)) {
    res.writeHead(403).end();
    return;
  }
  fs.stat(file, (err, st) => {
    if (err || !st.isFile()) {
      res.writeHead(404, { 'Content-Type': 'text/plain' }).end('not found');
      return;
    }
    const ext = path.extname(file).toLowerCase();
    const enc = COMPRESSIBLE.has(ext) ? pickEncoding(req, file, st) : null;
    const src = enc === 'br' ? file + '.br' : enc === 'gzip' ? file + '.gz' : file;
    const sst = enc ? fs.statSync(src) : st;
    const etag = `"${st.size.toString(16)}-${Math.floor(st.mtimeMs).toString(16)}${enc ? '-' + enc : ''}"`;
    const headers = {
      'Content-Type': MIME[ext] || 'application/octet-stream',
      'Content-Length': sst.size,
      ETag: etag,
      Vary: 'Accept-Encoding',
      'Cache-Control': ext === '.html' ? 'no-cache' : 'public, max-age=3600',
      'X-Content-Type-Options': 'nosniff',
    };
    if (enc) headers['Content-Encoding'] = enc;
    if (req.headers['if-none-match'] === etag) {
      res.writeHead(304, { ETag: etag }).end();
      return;
    }
    res.writeHead(200, headers);
    if (req.method === 'HEAD') {
      res.end();
      return;
    }
    fs.createReadStream(src).pipe(res);
  });
}

// Pre-compress big assets once (Brotli + gzip). Skips files that are already up to date.
function precompress() {
  if (!fs.existsSync(PUBLIC)) return;
  for (const name of fs.readdirSync(PUBLIC)) {
    const ext = path.extname(name).toLowerCase();
    if (!COMPRESSIBLE.has(ext)) continue;
    const file = path.join(PUBLIC, name);
    const st = fs.statSync(file);
    if (!st.isFile() || st.size < 1024) continue;
    const data = fs.readFileSync(file);
    const jobs = [
      ['.br', () => zlib.brotliCompressSync(data, {
        params: {
          [zlib.constants.BROTLI_PARAM_QUALITY]: st.size > 20e6 ? 7 : 11,
          [zlib.constants.BROTLI_PARAM_SIZE_HINT]: st.size,
        },
      })],
      ['.gz', () => zlib.gzipSync(data, { level: 9 })],
    ];
    for (const [suffix, fn] of jobs) {
      const out = file + suffix;
      if (fs.existsSync(out) && fs.statSync(out).mtimeMs >= st.mtimeMs) continue;
      const t0 = Date.now();
      const buf = fn();
      fs.writeFileSync(out, buf);
      console.log(`[compress] ${name}${suffix} ${(st.size / 1e6).toFixed(1)}MB -> ${(buf.length / 1e6).toFixed(1)}MB (${Date.now() - t0}ms)`);
    }
  }
}

// ---------------------------------------------------------------- rooms
const rooms = new Map(); // code -> { code, epoch, players: Map<id, client> }
let nextId = 1;

const WEAPON_PVP = {
  // max damage per pellet, range (m), max pellets per shot, min ms between shots
  pistol: { dmg: 24, range: 95, pellets: 1 },
  smg: { dmg: 10, range: 75, pellets: 1 },
  shotgun: { dmg: 12, range: 36, pellets: 8 },
  rifle: { dmg: 18, range: 145, pellets: 1 },
  fist: { dmg: 12, range: 3, pellets: 1 },
  kick: { dmg: 20, range: 3, pellets: 1 },
  car: { dmg: 70, range: 12, pellets: 1 },
};

function cleanName(s) {
  s = String(s || '').replace(/[\u0000-\u001f<>[\]{}\\]/g, '').trim().slice(0, 16);
  return s || 'Player';
}
function cleanRoom(s) {
  s = String(s || '').toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 8);
  return s || 'NEON';
}
function num(v, d = 0) {
  v = Number(v);
  return Number.isFinite(v) ? v : d;
}
function vec(a) {
  return Array.isArray(a) && a.length === 3 ? a.map((x) => num(x)) : null;
}
function dist(a, b) {
  return Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
}

function send(c, msg) {
  if (c.ws.readyState === 1) c.ws.send(JSON.stringify(msg));
}
function broadcast(room, msg, except) {
  const data = JSON.stringify(msg);
  for (const p of room.players.values()) {
    if (p !== except && p.ws.readyState === 1) p.ws.send(data);
  }
}
function publicInfo(c) {
  return { id: c.id, name: c.name, hero: c.hero, outfit: c.outfit, kills: c.kills, deaths: c.deaths };
}

function leave(c) {
  const room = c.room;
  if (!room) return;
  room.players.delete(c.id);
  c.room = null;
  broadcast(room, { t: 'leave', id: c.id });
  if (room.players.size === 0) rooms.delete(room.code);
  console.log(`[room ${room.code}] - ${c.name} (${room.players.size} left)`);
}

function handle(c, msg) {
  const now = Date.now();
  switch (msg.t) {
    case 'join': {
      if (c.room) return;
      if (num(msg.v) !== PROTOCOL) {
        send(c, { t: 'error', msg: 'เวอร์ชันเกมไม่ตรงกับเซิร์ฟเวอร์ — รีเฟรชหน้าเว็บ' });
        return;
      }
      const code = cleanRoom(msg.room);
      let room = rooms.get(code);
      if (!room) {
        room = { code, epoch: now, players: new Map() };
        rooms.set(code, room);
      }
      if (room.players.size >= MAX_PER_ROOM) {
        send(c, { t: 'error', msg: `ห้อง ${code} เต็มแล้ว (${MAX_PER_ROOM} คน)` });
        return;
      }
      c.name = cleanName(msg.name);
      c.hero = num(msg.hero) === 1 ? 1 : 0;
      c.outfit = Math.max(0, Math.min(9, Math.floor(num(msg.outfit))));
      c.room = room;
      room.players.set(c.id, c);
      send(c, {
        t: 'welcome',
        id: c.id,
        room: code,
        elapsed: (now - room.epoch) / 1000,
        players: [...room.players.values()].filter((p) => p !== c).map(publicInfo),
        max: MAX_PER_ROOM,
      });
      broadcast(room, { t: 'join', ...publicInfo(c) }, c);
      console.log(`[room ${code}] + ${c.name} (${room.players.size})`);
      return;
    }
    case 'ping':
      send(c, { t: 'pong', c: msg.c });
      return;
  }
  const room = c.room;
  if (!room) return;
  switch (msg.t) {
    case 's': {
      // state: relay as-is with sender id; remember position for hit validation
      const p = vec(msg.p);
      if (!p) return;
      c.pos = p;
      c.hp = num(msg.hp, 100);
      msg.id = c.id;
      broadcast(room, msg, c);
      return;
    }
    case 'profile': {
      c.name = cleanName(msg.name);
      c.hero = num(msg.hero) === 1 ? 1 : 0;
      c.outfit = Math.max(0, Math.min(9, Math.floor(num(msg.outfit))));
      broadcast(room, { t: 'profile', ...publicInfo(c) }, c);
      return;
    }
    case 'fx': {
      msg.id = c.id;
      broadcast(room, msg, c);
      return;
    }
    case 'hit': {
      const target = room.players.get(num(msg.id, -1));
      const w = WEAPON_PVP[msg.w] ? msg.w : 'pistol';
      const spec = WEAPON_PVP[w];
      if (!target || target === c || !c.pos || !target.pos) return;
      // rate limit: at most ~24 damage events per second per shooter
      c.hitTimes = (c.hitTimes || []).filter((t) => now - t < 1000);
      if (c.hitTimes.length >= 24) return;
      c.hitTimes.push(now);
      if (dist(c.pos, target.pos) > spec.range + 12) return;
      if (target.hp <= 0) return;
      const dmg = Math.max(1, Math.min(spec.dmg, num(msg.dmg, spec.dmg)));
      send(target, { t: 'dmg', by: c.id, dmg, dir: vec(msg.dir) || [0, 0, 0], w });
      send(c, { t: 'hitok', id: target.id });
      return;
    }
    case 'died': {
      c.deaths += 1;
      c.hp = 0;
      const killer = room.players.get(num(msg.by, -1));
      if (killer && killer !== c) killer.kills += 1;
      broadcast(room, {
        t: 'kill',
        killer: killer && killer !== c ? killer.id : 0,
        victim: c.id,
        w: String(msg.w || ''),
        score: [...room.players.values()].map((p) => [p.id, p.kills, p.deaths]),
      });
      return;
    }
    case 'chat': {
      const text = String(msg.text || '').replace(/[\u0000-\u001f]/g, '').trim().slice(0, 140);
      if (!text) return;
      c.chatTimes = (c.chatTimes || []).filter((t) => now - t < 5000);
      if (c.chatTimes.length >= 6) return;
      c.chatTimes.push(now);
      broadcast(room, { t: 'chat', id: c.id, name: c.name, text });
      return;
    }
  }
}

// ---------------------------------------------------------------- boot
precompress();
if (process.argv.includes('--precompress-only')) process.exit(0);

const server = http.createServer((req, res) => {
  if (req.url === '/healthz') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ ok: true, rooms: rooms.size, players: [...rooms.values()].reduce((n, r) => n + r.players.size, 0) }));
    return;
  }
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    res.writeHead(405).end();
    return;
  }
  serveStatic(req, res);
});

const wss = new WebSocketServer({ server, path: '/ws', maxPayload: 16 * 1024 });
wss.on('connection', (ws) => {
  const c = { id: nextId++, ws, room: null, name: 'Player', hero: 0, outfit: 0, kills: 0, deaths: 0, pos: null, hp: 100 };
  ws.on('message', (data) => {
    let msg;
    try {
      msg = JSON.parse(data);
    } catch {
      return;
    }
    if (msg && typeof msg.t === 'string') handle(c, msg);
  });
  ws.on('close', () => leave(c));
  ws.on('error', () => leave(c));
});

// drop dead connections
setInterval(() => {
  for (const ws of wss.clients) {
    if (ws.isAliveFlag === false) {
      ws.terminate();
      continue;
    }
    ws.isAliveFlag = false;
    ws.once('pong', () => (ws.isAliveFlag = true));
    ws.ping();
  }
}, 15000);

server.listen(PORT, () => console.log(`Neon Bay City server on http://localhost:${PORT}  (ws path /ws)`));
