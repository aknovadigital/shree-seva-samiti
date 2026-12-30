// Photos and documents live in the private data folder. A hosted server loses that folder whenever it restarts,
// so with a separate PostgreSQL database a copy is also kept there and put back at start.
import fs from 'node:fs'; import path from 'node:path'; import { config } from './config.ts'; import type { Db } from './db.ts';
const rel = (at: string) => path.relative(config.dataDir, at).split(path.sep).join('/');
export async function keep(db: Db, at: string, buf: Buffer) { if (db.kind === 'postgres') await db.query('insert into app.stored_files(path,data) values ($1,$2) on conflict (path) do update set data=excluded.data, at=now()', [rel(at), buf]); }
export async function drop(db: Db, at: string) { if (db.kind === 'postgres') await db.query('delete from app.stored_files where path=$1', [rel(at)]); }
export async function restoreFiles(db: Db) {
  if (db.kind !== 'postgres') return 0; let n = 0;
  for (const { path: p } of await db.query('select path from app.stored_files')) { const at = path.resolve(config.dataDir, p); if (!at.startsWith(path.resolve(config.dataDir) + path.sep) || fs.existsSync(at)) continue; const [r] = await db.query('select data from app.stored_files where path=$1', [p]); fs.mkdirSync(path.dirname(at), { recursive: true }); fs.writeFileSync(at, r.data); n++; }
  return n;
}
