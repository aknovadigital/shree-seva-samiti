// Where everything is kept on Cloudflare: the small built-in storage of one Durable Object.
// PageFs holds the files of the PostgreSQL database in pages of 8 KB. files* holds photos, documents and exports.
import { BaseFilesystem, ERRNO_CODES } from '@electric-sql/pglite/basefs';
const PAGE = 8192, SPAN = 2 ** 20, KEEP = 700, FOLDER = 0o40700, PLAIN = 0o100600;
type Sql = { exec: (q: string, ...a: any[]) => { toArray(): any[]; one(): any } & Iterable<any> }; export type Storage = { sql: Sql; transactionSync: <T>(f: () => T) => T };
export let disk: Storage; export const useDisk = (s: Storage) => { disk = s; s.sql.exec(`create table if not exists nodes(path text primary key, id integer not null, folder integer not null, size integer not null, mode integer not null) without rowid`); s.sql.exec('create table if not exists pages(id integer primary key, data blob not null)'); s.sql.exec('create table if not exists files(path text not null, n integer not null, size integer not null, data blob not null, primary key(path, n)) without rowid'); s.sql.exec('create table if not exists facts(k text primary key, v text) without rowid'); };
const fail = (code: keyof typeof ERRNO_CODES) => Object.assign(new Error(code), { code: ERRNO_CODES[code] });
type Node = { id: number; folder: boolean; size: number; mode: number; at: number };

export class PageFs extends BaseFilesystem {
  nodes = new Map<string, Node>(); inside = new Map<string, Set<string>>(); fds = new Map<number, { path: string; node: Node }>(); pages = new Map<number, Uint8Array>(); dirty = new Set<number>(); changed = new Set<string>(); dropped: [number, number][] = []; next = 1; fd = 1; saved = 0;
  constructor() { super('data'); this.nodes.set('/', { id: 0, folder: true, size: 0, mode: FOLDER, at: Date.now() }); this.inside.set('/', new Set());
    for (const r of disk.sql.exec('select * from nodes order by path')) { this.put(r.path, { id: r.id, folder: !!r.folder, size: r.size, mode: r.mode, at: Date.now() }); this.next = Math.max(this.next, r.id + 1); } }
  key(p: string) { return p === '' || p === '/' ? '/' : '/' + p.split('/').filter(Boolean).join('/'); }
  up(p: string) { return p.slice(0, p.lastIndexOf('/')) || '/'; }
  put(p: string, n: Node) { const d = this.inside.get(this.up(p)); if (!d) throw fail('ENOENT'); this.nodes.set(p, n); d.add(p.slice(p.lastIndexOf('/') + 1)); if (n.folder && !this.inside.has(p)) this.inside.set(p, new Set()); }
  cut(p: string) { this.nodes.delete(p); this.inside.delete(p); this.inside.get(this.up(p))?.delete(p.slice(p.lastIndexOf('/') + 1)); this.changed.add(p); }
  get(p: string) { const n = this.nodes.get(this.key(p)); if (!n) throw fail('ENOENT'); return n; }
  of(fd: number) { const f = this.fds.get(fd); if (!f) throw fail('EBADF'); return f; }
  page(k: number) { let b = this.pages.get(k); if (b) { if (this.pages.size > KEEP / 2) { this.pages.delete(k); this.pages.set(k, b); } return b; }
    const r = disk.sql.exec('select data from pages where id=?', k).toArray()[0]; if (!r) return null; b = new Uint8Array(r.data); this.hold(k, b); return b; }
  hold(k: number, b: Uint8Array) { this.pages.set(k, b); if (this.pages.size > KEEP) for (const x of this.pages.keys()) { if (this.pages.size <= KEEP) break; if (!this.dirty.has(x)) this.pages.delete(x); } }
  /** Forgets the pages of a file from page n on. */
  forget(id: number, n: number) { const a = id * SPAN + n, z = (id + 1) * SPAN; for (const k of [...this.pages.keys()]) if (k >= a && k < z) { this.pages.delete(k); this.dirty.delete(k); } this.dropped.push([a, z]); }
  chmod(p: string, mode: number) { const n = this.get(p); if (n.mode !== mode) { n.mode = mode; this.changed.add(this.key(p)); } }
  close(fd: number) { this.fds.delete(fd); }
  stat(n: Node) { return { dev: 0, ino: n.id, mode: n.mode, nlink: 1, uid: 0, gid: 0, rdev: 0, size: n.size, blksize: PAGE, blocks: Math.ceil(n.size / 512), atime: n.at, mtime: n.at, ctime: n.at }; }
  fstat(fd: number) { return this.stat(this.of(fd).node); }
  lstat(p: string) { return this.stat(this.get(p)); }
  mkdir(p: string, o?: { recursive?: boolean; mode?: number }) { const k = this.key(p); if (this.nodes.has(k)) { if (o?.recursive) return; throw fail('EEXIST'); } if (o?.recursive && !this.nodes.has(this.up(k))) this.mkdir(this.up(k), o); this.put(k, { id: this.next++, folder: true, size: 0, mode: 0o40000 | ((o?.mode ?? 0o700) & 0o7777), at: Date.now() }); this.changed.add(k); }
  open(p: string) { const k = this.key(p), node = this.get(k); if (node.folder) throw fail('EISDIR'); this.fds.set(this.fd, { path: k, node }); return this.fd++; }
  readdir(p: string) { const n = this.inside.get(this.key(p)); if (!n) throw fail('ENOTDIR'); return ['.', '..', ...n]; }
  read(fd: number, buf: any, off: number, len: number, pos: number) { const { node } = this.of(fd), out = new Uint8Array(buf.buffer ?? buf, off, len), end = Math.min(node.size, pos + len); let done = 0;
    while (pos + done < end) { const at = pos + done, n = Math.floor(at / PAGE), o = at % PAGE, l = Math.min(PAGE - o, end - at), b = this.page(node.id * SPAN + n); if (b) out.set(b.subarray(o, o + l), done); else out.fill(0, done, done + l); done += l; } return done; }
  write(fd: number, buf: any, off: number, len: number, pos: number) { const f = this.of(fd); this.save(f.path, f.node, new Uint8Array(buf.buffer ?? buf, off, len), pos); return len; }
  save(p: string, node: Node, d: Uint8Array, pos: number) { let done = 0;
    while (done < d.length) { const at = pos + done, n = Math.floor(at / PAGE), o = at % PAGE, l = Math.min(PAGE - o, d.length - done), k = node.id * SPAN + n; let b = this.page(k); if (!b) this.hold(k, b = new Uint8Array(PAGE)); b.set(d.subarray(done, done + l), o); this.dirty.add(k); done += l; }
    node.at = Date.now(); if (pos + d.length > node.size) { node.size = pos + d.length; if (this.nodes.get(p) === node) this.changed.add(p); } if (this.dirty.size > KEEP * .6) this.flush(); }
  rename(a: string, b: string) { const x = this.key(a), y = this.key(b), n = this.get(x), old = this.nodes.get(y); if (old && !old.folder) this.forget(old.id, 0);
    const kids = n.folder ? [...this.nodes.keys()].filter(k => k.startsWith(x + '/')).sort() : [], moved = kids.map(k => [k, this.nodes.get(k)!] as const); for (const k of kids.reverse()) this.cut(k); this.cut(x); this.put(y, n); this.changed.add(y); for (const [k, m] of moved) { const t = y + k.slice(x.length); this.put(t, m); this.changed.add(t); } for (const f of this.fds.values()) if (f.path === x) f.path = y; }
  rmdir(p: string) { const k = this.key(p); if (!this.get(k).folder) throw fail('ENOTDIR'); if (this.inside.get(k)!.size) throw fail('ENOTEMPTY'); this.cut(k); }
  truncate(p: string, len = 0) { const k = this.key(p), n = this.get(k); if (n.folder) throw fail('EISDIR'); if (len === n.size) return; if (len < n.size) { this.forget(n.id, Math.ceil(len / PAGE)); if (len % PAGE) { const at = n.id * SPAN + Math.floor(len / PAGE), b = this.page(at); if (b) { b.fill(0, len % PAGE); this.dirty.add(at); } } } n.size = len; n.at = Date.now(); this.changed.add(k); }
  unlink(p: string) { const k = this.key(p), n = this.get(k); if (n.folder) throw fail('EISDIR'); this.forget(n.id, 0); this.cut(k); }
  utimes(p: string, _a: number, m: number) { this.get(p).at = m; }
  writeFile(p: string, data: any, o?: { mode?: number }) { const k = this.key(p); let n = this.nodes.get(k); if (n?.folder) throw fail('EISDIR'); if (!n) { n = { id: this.next++, folder: false, size: 0, mode: 0o100000 | ((o?.mode ?? 0o600) & 0o7777), at: Date.now() }; this.put(k, n); this.changed.add(k); } else if (n.size) this.truncate(k, 0); const d = typeof data === 'string' ? new TextEncoder().encode(data) : new Uint8Array(data); if (d.length) this.save(k, n, d, 0); }
  /** Saves all changes together, or none of them. PostgreSQL then always finds its files as they were at one moment. */
  flush() { if (!this.dirty.size && !this.changed.size && !this.dropped.length) return 0; const q = disk.sql; let rows = 0;
    disk.transactionSync(() => { for (const [a, z] of this.dropped) q.exec('delete from pages where id>=? and id<?', a, z);
      for (const k of this.dirty) { q.exec('insert or replace into pages(id,data) values (?,?)', k, this.pages.get(k)!); rows++; }
      for (const p of this.changed) { const n = this.nodes.get(p); if (n) q.exec('insert or replace into nodes values (?,?,?,?,?)', p, n.id, n.folder ? 1 : 0, n.size, n.mode); else q.exec('delete from nodes where path=?', p); rows++; } });
    this.dirty.clear(); this.changed.clear(); this.dropped = []; this.saved += rows; return rows; }
  async syncToFs() { this.flush(); }
}

/** Copies the ready empty database into the storage. If it is interrupted, it starts again. */
export async function firstCopy(body: ReadableStream<Uint8Array>) {
  const q = disk.sql; q.exec('delete from pages'); q.exec('delete from nodes'); const r = body.pipeThrough(new DecompressionStream('gzip')).getReader(); let have: Uint8Array = new Uint8Array(0);
  const take = async (n: number) => { if (have.length < n) { const parts = [have]; let l = have.length; while (l < n) { const { value, done } = await r.read(); if (done) throw new Error('The empty database is incomplete'); parts.push(value); l += value.length; } have = new Uint8Array(l); let o = 0; for (const p of parts) { have.set(p, o); o += p.length; } } const x = have.subarray(0, n); have = have.subarray(n); return x; };
  const h = new DataView((await take(8)).slice().buffer), list = JSON.parse(new TextDecoder().decode(await take(h.getUint32(0, true)))) as [string, number, number, number][], count = h.getUint32(4, true);
  for (let i = 0; i < count;) { const m = Math.min(100, count - i), b = await take(m * (8 + PAGE)); disk.transactionSync(() => { for (let j = 0; j < m; j++) { const o = j * (8 + PAGE), v = new DataView(b.buffer, b.byteOffset + o, 8); q.exec('insert or replace into pages(id,data) values (?,?)', v.getUint32(0, true) * SPAN + v.getUint32(4, true), b.slice(o + 8, o + 8 + PAGE)); } }); i += m; }
  disk.transactionSync(() => { list.forEach(([p, f, s, m], i) => q.exec('insert into nodes values (?,?,?,?,?)', p, i + 1, f, s, m)); q.exec(`insert or replace into facts values ('ready','1')`); });
}
export const fact = (k: string) => disk.sql.exec('select v from facts where k=?', k).toArray()[0]?.v as string | undefined;
