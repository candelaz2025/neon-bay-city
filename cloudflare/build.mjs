// Copies the Godot web export (../server/public) into ./public for Cloudflare.
// Workers static assets allow at most 25 MiB per file, so the big .wasm / .pck are stored gzip-compressed
// and split into parts; a tiny script injected into index.html reassembles + decompresses them in the browser.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';

const SRC = path.resolve('../server/public');
const OUT = path.resolve('./public');
const PART = 20 * 1024 * 1024; // 20 MiB per part (limit is 25 MiB)
const BIG = 5 * 1024 * 1024;
const TYPES = { '.wasm': 'application/wasm', '.pck': 'application/octet-stream' };

fs.rmSync(OUT, { recursive: true, force: true });
fs.mkdirSync(OUT, { recursive: true });

const split = {};
for (const name of fs.readdirSync(SRC)) {
  if (name.endsWith('.br') || name.endsWith('.gz')) continue;
  const src = path.join(SRC, name);
  const ext = path.extname(name);
  const st = fs.statSync(src);
  if (st.size > BIG && TYPES[ext]) {
    const gz = zlib.gzipSync(fs.readFileSync(src), { level: 9 });
    const parts = [];
    for (let i = 0, off = 0; off < gz.length; i++, off += PART) {
      const pn = `${name}.gz.${i}`;
      fs.writeFileSync(path.join(OUT, pn), gz.subarray(off, off + PART));
      parts.push(pn);
    }
    split[name] = { parts, size: st.size, type: TYPES[ext] };
    console.log(`${name}: ${(st.size / 1e6).toFixed(1)} MB -> gzip ${(gz.length / 1e6).toFixed(1)} MB in ${parts.length} part(s)`);
  } else {
    fs.copyFileSync(src, path.join(OUT, name));
  }
}

const loader = `<script>
// Neon Bay City: reassemble gzip-split game files (Cloudflare 25 MiB asset limit)
(function () {
  var SPLIT = ${JSON.stringify(split)};
  var orig = window.fetch.bind(window);
  window.fetch = function (input, init) {
    var url = typeof input === 'string' ? input : (input && input.url) || '';
    var file = url.split('?')[0].split('/').pop();
    var e = SPLIT[file];
    if (!e || typeof DecompressionStream === 'undefined') return orig(input, init);
    var base = url.slice(0, url.lastIndexOf(file));
    var pending = e.parts.map(function (p) { return orig(base + p, { cache: 'default' }); });
    var i = 0, reader = null;
    var joined = new ReadableStream({
      pull: async function (ctrl) {
        for (;;) {
          if (!reader) {
            if (i >= pending.length) { ctrl.close(); return; }
            var r = await pending[i++];
            if (!r.ok) throw new Error('HTTP ' + r.status + ' for ' + e.parts[i - 1]);
            reader = r.body.getReader();
          }
          var chunk = await reader.read();
          if (chunk.done) { reader = null; continue; }
          ctrl.enqueue(chunk.value);
          return;
        }
      }
    });
    var body = joined.pipeThrough(new DecompressionStream('gzip'));
    return Promise.resolve(new Response(body, { status: 200, headers: { 'Content-Type': e.type, 'Content-Length': String(e.size) } }));
  };
})();
</script>`;

const htmlPath = path.join(OUT, 'index.html');
let html = fs.readFileSync(htmlPath, 'utf8');
html = html.replace('<head>', '<head>\n' + loader);
fs.writeFileSync(htmlPath, html);
fs.writeFileSync(path.join(OUT, '_headers'), [
  '/*.gz.*',
  '  Cache-Control: public, max-age=86400',
  '/index.html',
  '  Cache-Control: no-cache',
  '',
].join('\n'));
console.log('build done ->', OUT);
