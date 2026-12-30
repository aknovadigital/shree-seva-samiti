// Photos on the public website: main photo, the work of the samiti, past yatras and each yatra. Everyone can see them.
import crypto from 'node:crypto'; import fs from 'node:fs'; import path from 'node:path'; import sharp from 'sharp'; import { z } from 'zod';
import { config } from './config.ts'; import type { Db, Row } from './db.ts'; import { audit, bad, emit, missing, need, one, type Actor } from './core.ts'; import { drop, keep } from './files.ts';
const at = (id: string, size: string) => path.join(config.dataDir, 'private', 'website', `${id}-${size}.jpg`);
const words = z.object(Object.fromEntries(['title', 'title_hi', 'title_gu'].map(k => [k, z.string().trim().max(120).nullable().optional()]).concat(['text', 'text_hi', 'text_gu'].map(k => [k, z.string().trim().max(1000).nullable().optional()]))) as Record<string, z.ZodType<string | null | undefined>>);
const COLS = 'id, place, yatra_id, title, title_hi, title_gu, text, text_hi, text_gu, seq, version';
/** Two sizes are made once: one for lists and one for a full screen. Hidden details such as the location are removed. */
async function store(db: Db, id: string, buf: Buffer) {
  let out: [string, Buffer][];
  try { const m = await sharp(buf, { limitInputPixels: 80e6 }).metadata(); if (!['jpeg', 'png', 'webp', 'heif'].includes(m.format ?? '')) throw 0; if (Math.max(m.width ?? 0, m.height ?? 0) < 600) throw bad('This photo is too small for the website. Choose one at least 600 pixels wide.');
    out = await Promise.all(([['l', 2000], ['s', 720]] as const).map(async ([k, n]) => [k, await sharp(buf, { limitInputPixels: 80e6 }).rotate().resize(n, n, { fit: 'inside', withoutEnlargement: true }).flatten({ background: '#fff' }).jpeg({ quality: 80, mozjpeg: true }).toBuffer()])); }
  catch (e) { if (e instanceof Error && 'status' in e) throw e; throw bad('This file is not a photo we can read. Use a JPG or PNG picture.'); }
  fs.mkdirSync(path.dirname(at(id, 'l')), { recursive: true }); for (const [k, b] of out) { fs.writeFileSync(at(id, k), b); await keep(db, at(id, k), b); }
}
export const list = (db: Db) => db.query(`select ${COLS} from website_photos w where place<>'yatra' or exists (select 1 from yatras y where y.id=w.yatra_id and y.public_visible and y.status not in ('draft','archived')) order by seq, created_at`);
export const all = (db: Db, a: Actor) => { need(a, 'website.view'); return db.query(`select ${COLS} from website_photos order by seq, created_at`); };
export async function add(db: Db, a: Actor, buf: Buffer, d: Row) {
  need(a, 'website.edit'); if (!['hero', 'work', 'past', 'yatra'].includes(d.place)) throw bad('Choose where the photo belongs'); const y = d.place === 'yatra' ? (await one(db, 'select id from yatras where id=$1', [d.yatra_id], 'Yatra')).id : null, w = words.parse({ title: d.title || null, text: d.text || null });
  if ((await one(db, 'select count(*)::int n from website_photos where place=$1 and yatra_id is not distinct from $2', [d.place, y])).n >= (d.place === 'hero' ? 6 : 60)) throw bad(d.place === 'hero' ? 'The home page can have up to 6 main photos' : 'This place already has 60 photos');
  const id = crypto.randomUUID(); await store(db, id, buf); await db.query('insert into website_photos(id,place,yatra_id,title,text,seq,created_by) values ($1,$2,$3,$4,$5,(select coalesce(max(seq),0)+1 from website_photos),$6)', [id, d.place, y, w.title, w.text, a.id]);
  await audit(db, a, 'website.photo_added', 'website', id, { place: d.place }); emit('website'); return { id };
}
export async function change(db: Db, a: Actor, id: string, d: Row) { need(a, 'website.edit'); const w = words.parse(d), k = Object.keys(w).filter(x => x in d); await one(db, 'select 1 from website_photos where id=$1', [id], 'Photo'); if (k.length) await db.query(`update website_photos set ${k.map((c, i) => `${c}=$${i + 2}`).join(',')} where id=$1`, [id, ...k.map(x => (w as Row)[x] || null)]); await audit(db, a, 'website.photo_changed', 'website', id, null); emit('website'); return { ok: true }; }
export async function replace(db: Db, a: Actor, id: string, buf: Buffer) { need(a, 'website.edit'); await one(db, 'select 1 from website_photos where id=$1', [id], 'Photo'); await store(db, id, buf); await db.query('update website_photos set version=version+1 where id=$1', [id]); await audit(db, a, 'website.photo_changed', 'website', id, null); emit('website'); return { ok: true }; }
/** Swaps a photo with the one before or after it in the same place. */
export async function shift(db: Db, a: Actor, id: string, by: number) {
  need(a, 'website.edit'); await db.tx(async q => { const p = await one(q, 'select * from website_photos where id=$1', [id], 'Photo'), l = await q.query('select id, seq from website_photos where place=$1 and yatra_id is not distinct from $2 order by seq, created_at', [p.place, p.yatra_id]), i = l.findIndex(x => x.id === id), o = l[i + (by < 0 ? -1 : 1)]; if (o) { await q.query('update website_photos set seq=$2 where id=$1', [id, o.seq]); await q.query('update website_photos set seq=$2 where id=$1', [o.id, p.seq]); } }); emit('website'); return { ok: true };
}
export async function remove(db: Db, a: Actor, id: string) { need(a, 'website.edit'); await one(db, 'delete from website_photos where id=$1 returning id', [id], 'Photo'); for (const s of ['l', 's']) { fs.rmSync(at(id, s), { force: true }); await drop(db, at(id, s)); } await audit(db, a, 'website.photo_removed', 'website', id, null); emit('website'); return { ok: true }; }
export function open(id: string, size: string) { if (!/^[0-9a-f-]{36}$/.test(id) || !fs.existsSync(at(id, size))) throw missing('Photo'); return fs.readFileSync(at(id, size)); }
