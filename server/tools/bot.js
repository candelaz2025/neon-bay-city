// Test bot: joins a room, walks in a small circle in front of the first real player, takes PvP damage.
// Usage: node tools/bot.js [ws://localhost:8080/ws] [ROOM] [name]
'use strict';
const WebSocket = require('ws');

const url = process.argv[2] || 'ws://localhost:8080/ws';
const room = process.argv[3] || 'TEST';
const name = process.argv[4] || 'Bot';
const ws = new WebSocket(url);
let me = 0;
let target = null; // {id, p, r}
let hp = 100;
let deadUntil = 0;
let lastBy = 0;
let t0 = Date.now();
let myPos = null;

ws.on('open', () => ws.send(JSON.stringify({ t: 'join', v: 1, name, room, hero: 1, outfit: 2 })));
ws.on('message', (d) => {
  const m = JSON.parse(d);
  if (m.t === 'welcome') {
    me = m.id;
    console.log('joined', m.room, 'as', me, 'others', m.players.map((p) => p.name));
  } else if (m.t === 's') {
    if (!target || target.id === m.id) target = { id: m.id, p: m.p, r: m.r || 0, ap: m.ap || null };
  } else if (m.t === 'dmg') {
    hp -= m.dmg;
    lastBy = m.by;
    console.log(`hit by ${m.by} ${m.w} -${m.dmg} -> hp ${hp.toFixed(0)}`);
    if (hp <= 0 && !deadUntil) {
      ws.send(JSON.stringify({ t: 'died', by: lastBy, w: m.w }));
      deadUntil = Date.now() + 3000;
    }
  } else if (m.t === 'kill') {
    console.log('kill', m.killer, '->', m.victim, m.w, JSON.stringify(m.score));
  } else if (m.t === 'chat') {
    console.log('chat', m.name, m.text);
  } else if (m.t === 'error') {
    console.log('error', m.msg);
  }
});

setInterval(() => {
  if (!me || !target) return;
  if (deadUntil && Date.now() > deadUntil) {
    deadUntil = 0;
    hp = 100;
  }
  const r = target.r;
  let fx = -Math.sin(r), fz = -Math.cos(r);
  if (target.ap) {
    // stand on the player's aim line (they send their aim point while a gun is drawn)
    let dx = target.ap[0] - target.p[0], dz = target.ap[2] - target.p[2];
    let l = Math.hypot(dx, dz) || 1;
    // camera sits ~0.65 m over the right shoulder when aiming: start the line there
    const ox = target.p[0] + (-dz / l) * 0.65, oz = target.p[2] + (dx / l) * 0.65;
    dx = target.ap[0] - ox; dz = target.ap[2] - oz; l = Math.hypot(dx, dz) || 1;
    fx = dx / l; fz = dz / l;
    target.o = [ox, oz];
  }
  const ox = target.o ? target.o[0] : target.p[0], oz = target.o ? target.o[1] : target.p[2];
  const D = Number(process.env.DIST || 7);
  const cx = ox + fx * D, cz = oz + fz * D;
  const a = (Date.now() - t0) / 1000 * 0.9; // slow circle around a point 7 m in front
  const R = Number(process.env.RADIUS || 2);
  const x = cx + Math.cos(a) * R, z = cz + Math.sin(a) * R;
  const vx = -Math.sin(a), vz = Math.cos(a);
  myPos = [x, target.p[1], z];
  ws.send(JSON.stringify({
    t: 's', ts: Date.now() - t0, p: [x, target.p[1], z], r: Math.atan2(-vx, -vz), m: 0,
    a: deadUntil ? 'Idle' : 'Walk', as: 1.2, w: 0, o: 0, aim: 0, hp: Math.max(0, hp), hero: 1, of: 2,
    // CAR=1: pretend to drive a car (tests remote vehicle rendering)
    ...(process.env.CAR ? { m: 1, cr: Math.atan2(-vx, -vz), cv: ['car_sport', 'ff2a6d', 0.25, 9] } : {}),
  }));
}, 50);

// SHOOT=1: fire at the target every 0.7 s (pistol damage) so incoming PvP damage can be tested
if (process.env.SHOOT) {
  setInterval(() => {
    if (!me || !target || deadUntil) return;
    if (!myPos) return;
    const from = [myPos[0], myPos[1] + 1.4, myPos[2]];
    ws.send(JSON.stringify({ t: 'fx', k: 'shot', f: from, to: [target.p[0], target.p[1] + 1.2, target.p[2]], w: 'pistol' }));
    ws.send(JSON.stringify({ t: 'hit', id: target.id, dmg: 24, dir: [0, 0, 1], w: 'pistol' }));
  }, 700);
}
