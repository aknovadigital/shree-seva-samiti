import { PGlite } from '@electric-sql/pglite';
import pg from 'pg';
import fs from 'node:fs';
import path from 'node:path';
import { config, ROOT } from './config.ts';

export type Row = Record<string, any>;
export interface Q { query<T = Row>(sql: string, params?: any[]): Promise<T[]>; exec(sql: string): Promise<void> }
export interface Db extends Q { tx<T>(fn: (q: Q) => Promise<T>): Promise<T>; close(): Promise<void>; kind: 'pglite' | 'postgres' }

const iso = (v: string) => new Date(v.replace(' ', 'T').replace(/([+-]\d\d)$/, '$1:00')).toISOString();
const parsers: Record<number, (v: string) => any> = { 1082: v => v, 1083: v => v.slice(0, 5), 1184: iso, 20: Number, 1700: Number };

export async function openDb(target: { url?: string; dir?: string }): Promise<Db> {
  if (target.url) {
    for (const [oid, fn] of Object.entries(parsers)) pg.types.setTypeParser(Number(oid), fn as any);
    const pool = new pg.Pool({ connectionString: target.url, max: 12 });
    const wrap = (c: pg.Pool | pg.PoolClient): Q => ({ query: async (s, p) => (await c.query(s, p)).rows as any, exec: async s => void (await c.query(s)) });
    return { ...wrap(pool), kind: 'postgres', close: () => pool.end(), async tx(fn) {
      const c = await pool.connect();
      try { await c.query('begin'); const r = await fn(wrap(c)); await c.query('commit'); return r; }
      catch (e) { await c.query('rollback'); throw e; } finally { c.release(); } } };
  }
  if (target.dir) fs.mkdirSync(target.dir, { recursive: true });
  const lite = await PGlite.create({ dataDir: target.dir, parsers, relaxedDurability: true });
  const wrap = (c: any): Q => ({ query: async (s, p) => (await c.query(s, p)).rows, exec: async s => void (await c.exec(s)) });
  return { ...wrap(lite), kind: 'pglite', close: () => lite.close(), tx: fn => lite.transaction(t => fn(wrap(t))) as any };
}

export async function migrate(db: Db) {
  await db.exec('create schema if not exists app; create table if not exists app.migrations (name text primary key, at timestamptz default now())');
  const done = new Set((await db.query('select name from app.migrations')).map(r => r.name));
  const dir = path.join(ROOT, 'supabase/migrations');
  for (const f of fs.readdirSync(dir).filter(f => f.endsWith('.sql')).sort()) {
    if (done.has(f)) continue;
    await db.tx(async q => { await q.exec(fs.readFileSync(path.join(dir, f), 'utf8')); await q.query('insert into app.migrations(name) values ($1)', [f]); });
  }
}
export const defaultDb = () => openDb({ url: config.databaseUrl, dir: path.join(config.dataDir, 'db') });

/** Bulk insert through JSON: one round trip, only the columns supplied. */
export async function insertMany(q: Q, table: string, rows: Row[], chunk = 2000) {
  if (!rows.length) return;
  const cols = [...new Set(rows.flatMap(r => Object.keys(r)))];
  const list = cols.map(c => `"${c}"`).join(',');
  for (let i = 0; i < rows.length; i += chunk)
    await q.query(`insert into ${table} (${list}) select ${list} from jsonb_populate_recordset(null::${table}, $1::jsonb)`, [JSON.stringify(rows.slice(i, i + chunk))]);
}
