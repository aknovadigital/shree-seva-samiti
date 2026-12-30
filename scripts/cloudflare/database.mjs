// Prepares the database program for Cloudflare: less reserved memory, no code created while running, and a ready empty database.
import { createHash } from 'node:crypto'; import fs from 'node:fs'; import path from 'node:path'; import { gzipSync } from 'node:zlib';
export const PAGE = 8192, ENGINE = [['shared_buffers', '4MB'], ['wal_buffers', '256kB'], ['work_mem', '2MB'], ['maintenance_work_mem', '8MB'], ['max_connections', '5'], ['wal_init_zero', 'off'], ['wal_recycle', 'off'], ['min_wal_size', '32MB'], ['max_wal_size', '48MB'], ['autovacuum', 'off']].flatMap(([k, v]) => ['-c', `${k}=${v}`]);
const sha = b => createHash('sha256').update(b).digest('hex').slice(0, 16);
/** The program asks for 128 MB before it starts. It needs far less, and Cloudflare allows 128 MB for everything together. */
export function smaller(wasm, pages = 512) {
  const b = Buffer.from(wasm); let p = 8; const n = () => { let r = 0, s = 0, x; do { x = b[p++]; r += (x & 127) * 2 ** s; s += 7; } while (x & 128); return r; }, skip = () => { const l = n(); p += l; };
  while (p < b.length) { const id = b[p++], size = n(), end = p + size; if (id === 2) for (let c = n(); c--;) { skip(); skip(); const kind = b[p++]; if (kind === 0) n(); else if (kind === 1) { p++; const f = b[p++]; n(); if (f & 1) n(); } else if (kind === 3) p += 2; else if (kind === 2) { p++; const at = p, old = n(); if (p - at !== 2 || pages < 128 || pages > old) throw new Error('The database program changed; check smaller()'); b[at] = (pages & 127) | 128; b[at + 1] = pages >> 7; return b; } else break; } p = end; }
  throw new Error('No memory setting found in the database program');
}
/** Runs the migrations once and packs the finished empty database. Also collects every small program the database makes at run time, because Cloudflare does not allow that. */
export async function prepare(root, out) {
  const dist = path.join(root, 'node_modules/@electric-sql/pglite/dist'), wasm = smaller(fs.readFileSync(path.join(dist, 'pglite.wasm'))), parts = new Map(), Real = WebAssembly.Module;
  WebAssembly.Module = new Proxy(Real, { construct(T, [b]) { const u = Buffer.from(b.buffer ?? b, b.byteOffset ?? 0, b.byteLength); parts.set(sha(u), Buffer.from(u)); return new T(b); } });
  const inst = WebAssembly.instantiate; WebAssembly.instantiate = (b, i) => { if (!(b instanceof Real)) { const u = Buffer.from(b.buffer ?? b, b.byteOffset ?? 0, b.byteLength); parts.set(sha(u), Buffer.from(u)); } return inst(b, i); };
  const { PGlite } = await import(path.join(dist, 'index.js')), module = await WebAssembly.compile(wasm);
  const lite = await PGlite.create({ pgliteWasmModule: module, initialMemory: 512 * 65536, startParams: [...PGlite.defaultStartParams, ...ENGINE] });
  await lite.exec('create schema if not exists app; create table if not exists app.migrations (name text primary key, at timestamptz default now())'); const dir = path.join(root, 'supabase/migrations');
  for (const f of fs.readdirSync(dir).filter(f => f.endsWith('.sql')).sort()) await lite.transaction(async t => { await t.exec(fs.readFileSync(path.join(dir, f), 'utf8')); await t.query('insert into app.migrations(name) values ($1)', [f]); });
  await lite.exec('vacuum'); await lite.exec('checkpoint'); const FS = lite.Module.FS, base = '/pglite/data', nodes = [], pages = [];
  const walk = p => { for (const n of FS.readdir(base + p).sort()) { if (n === '.' || n === '..' || n === 'postmaster.pid') continue; const at = `${p}/${n}`, s = FS.stat(base + at), folder = FS.isDir(s.mode), id = nodes.length + 1; nodes.push([at, folder ? 1 : 0, folder ? 0 : s.size, s.mode]); if (folder) walk(at); else { const d = Buffer.from(FS.readFile(base + at)); for (let i = 0; i < d.length; i += PAGE) { const b = d.subarray(i, i + PAGE); if (b.some(x => x)) pages.push([id, i / PAGE, b]); } } } }; walk('');
  // Layout: length of the list, the list, then every page that is not empty: file (4), page (4), 8192 bytes.
  const list = Buffer.from(JSON.stringify(nodes)), head = Buffer.alloc(8); head.writeUInt32LE(list.length, 0); head.writeUInt32LE(pages.length, 4);
  fs.writeFileSync(path.join(out, 'empty-database.bin'), gzipSync(Buffer.concat([head, list, ...pages.flatMap(([f, n, b]) => { const h = Buffer.alloc(8); h.writeUInt32LE(f, 0); h.writeUInt32LE(n, 4); return [h, b, Buffer.alloc(PAGE - b.length)]; })]), { level: 9 }));
  fs.writeFileSync(path.join(out, 'pglite.wasm'), wasm); fs.copyFileSync(path.join(dist, 'pglite.data'), path.join(out, 'pglite.bin')); for (const [k, b] of parts) fs.writeFileSync(path.join(out, `part-${k}.wasm`), b);
  WebAssembly.Module = Real; WebAssembly.instantiate = inst; await lite.close(); return { parts: [...parts].map(([k, b]) => [k, b.length]), files: nodes.length, pages: pages.length };
}
