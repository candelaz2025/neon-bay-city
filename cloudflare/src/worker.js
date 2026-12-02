// Neon Bay City on Cloudflare: static game files (Workers assets) + one Durable Object per room.
// Same JSON protocol as server/server.js, so the game client works with either backend.
import { DurableObject } from 'cloudflare:workers';

const PROTOCOL = 1;
const WEAPON_PVP = {
  pistol: { dmg: 24, range: 95 },
  smg: { dmg: 10, range: 75 },
  shotgun: { dmg: 12, range: 36 },
  rifle: { dmg: 18, range: 145 },
  fist: { dmg: 12, range: 3 },
  kick: { dmg: 20, range: 3 },
  car: { dmg: 70, range: 12 },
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

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === '/ws') {
      if (request.headers.get('Upgrade') !== 'websocket') return new Response('expected websocket', { status: 426 });
      const room = cleanRoom(url.searchParams.get('room'));
      const stub = env.ROOMS.get(env.ROOMS.idFromName(room));
      return stub.fetch(request);
    }
    if (url.pathname === '/healthz') {
      return Response.json({ ok: true, backend: 'cloudflare' });
    }
    return env.ASSETS.fetch(request);
  },
};

export class Room extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.max = Number(env.MAX_PER_ROOM || 8);
    this.clients = new Map(); // ws -> client (rebuilt from attachments after hibernation)
    this.nextId = 1;
    this.epoch = 0;
    for (const ws of this.ctx.getWebSockets()) {
      const c = ws.deserializeAttachment();
      if (c) {
        c.ws = ws;
        this.clients.set(ws, c);
        this.nextId = Math.max(this.nextId, c.id + 1);
        if (c.epoch) this.epoch = c.epoch;
      }
    }
  }

  async fetch(request) {
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    this.ctx.acceptWebSocket(server);
    return new Response(null, { status: 101, webSocket: client });
  }

  // ---------------------------------------------------------------- helpers
  players() {
    return [...this.clients.values()].filter((c) => c.joined);
  }
  save(c) {
    const { ws, pos, hitTimes, chatTimes, ...keep } = c;
    c.ws.serializeAttachment(keep);
  }
  send(c, msg) {
    try {
      c.ws.send(JSON.stringify(msg));
    } catch {}
  }
  broadcast(msg, except) {
    const data = JSON.stringify(msg);
    for (const c of this.players()) {
      if (c !== except) {
        try {
          c.ws.send(data);
        } catch {}
      }
    }
  }
  info(c) {
    return { id: c.id, name: c.name, hero: c.hero, outfit: c.outfit, kills: c.kills, deaths: c.deaths };
  }

  // ---------------------------------------------------------------- websocket events
  async webSocketMessage(ws, data) {
    let msg;
    try {
      msg = JSON.parse(typeof data === 'string' ? data : new TextDecoder().decode(data));
    } catch {
      return;
    }
    if (!msg || typeof msg.t !== 'string') return;
    let c = this.clients.get(ws);
    const now = Date.now();

    if (msg.t === 'ping') {
      ws.send(JSON.stringify({ t: 'pong', c: msg.c }));
      return;
    }
    if (msg.t === 'join') {
      if (c && c.joined) return;
      if (num(msg.v) !== PROTOCOL) {
        ws.send(JSON.stringify({ t: 'error', msg: 'เวอร์ชันเกมไม่ตรงกับเซิร์ฟเวอร์ — รีเฟรชหน้าเว็บ' }));
        return;
      }
      if (this.players().length >= this.max) {
        ws.send(JSON.stringify({ t: 'error', msg: `ห้องเต็มแล้ว (${this.max} คน)` }));
        return;
      }
      if (!this.players().length) this.epoch = now;
      c = {
        ws, id: this.nextId++, joined: true, epoch: this.epoch,
        name: cleanName(msg.name), hero: num(msg.hero) === 1 ? 1 : 0,
        outfit: Math.max(0, Math.min(9, Math.floor(num(msg.outfit)))),
        kills: 0, deaths: 0, hp: 100, pos: null,
        room: cleanRoom(msg.room),
      };
      this.clients.set(ws, c);
      this.save(c);
      this.send(c, {
        t: 'welcome', id: c.id, room: c.room, elapsed: (now - this.epoch) / 1000,
        players: this.players().filter((p) => p !== c).map((p) => this.info(p)), max: this.max,
      });
      this.broadcast({ t: 'join', ...this.info(c) }, c);
      return;
    }
    if (!c || !c.joined) return;

    switch (msg.t) {
      case 's': {
        const p = vec(msg.p);
        if (!p) return;
        c.pos = p;
        c.hp = num(msg.hp, 100);
        msg.id = c.id;
        this.broadcast(msg, c);
        return;
      }
      case 'profile': {
        c.name = cleanName(msg.name);
        c.hero = num(msg.hero) === 1 ? 1 : 0;
        c.outfit = Math.max(0, Math.min(9, Math.floor(num(msg.outfit))));
        this.save(c);
        this.broadcast({ t: 'profile', ...this.info(c) }, c);
        return;
      }
      case 'fx':
        msg.id = c.id;
        this.broadcast(msg, c);
        return;
      case 'hit': {
        const target = this.players().find((p) => p.id === num(msg.id, -1));
        const w = WEAPON_PVP[msg.w] ? msg.w : 'pistol';
        const spec = WEAPON_PVP[w];
        if (!target || target === c || !c.pos || !target.pos || target.hp <= 0) return;
        c.hitTimes = (c.hitTimes || []).filter((t) => now - t < 1000);
        if (c.hitTimes.length >= 24) return;
        c.hitTimes.push(now);
        if (dist(c.pos, target.pos) > spec.range + 12) return;
        const dmg = Math.max(1, Math.min(spec.dmg, num(msg.dmg, spec.dmg)));
        this.send(target, { t: 'dmg', by: c.id, dmg, dir: vec(msg.dir) || [0, 0, 0], w });
        this.send(c, { t: 'hitok', id: target.id });
        return;
      }
      case 'died': {
        c.deaths += 1;
        c.hp = 0;
        const killer = this.players().find((p) => p.id === num(msg.by, -1));
        if (killer && killer !== c) {
          killer.kills += 1;
          this.save(killer);
        }
        this.save(c);
        this.broadcast({
          t: 'kill', killer: killer && killer !== c ? killer.id : 0, victim: c.id, w: String(msg.w || ''),
          score: this.players().map((p) => [p.id, p.kills, p.deaths]),
        });
        return;
      }
      case 'chat': {
        const text = String(msg.text || '').replace(/[\u0000-\u001f]/g, '').trim().slice(0, 140);
        if (!text) return;
        c.chatTimes = (c.chatTimes || []).filter((t) => now - t < 5000);
        if (c.chatTimes.length >= 6) return;
        c.chatTimes.push(now);
        this.broadcast({ t: 'chat', id: c.id, name: c.name, text });
        return;
      }
    }
  }

  async webSocketClose(ws) {
    this.leave(ws);
  }
  async webSocketError(ws) {
    this.leave(ws);
  }
  leave(ws) {
    const c = this.clients.get(ws);
    this.clients.delete(ws);
    try {
      ws.close(1000, 'bye');
    } catch {}
    if (c && c.joined) this.broadcast({ t: 'leave', id: c.id });
  }
}
