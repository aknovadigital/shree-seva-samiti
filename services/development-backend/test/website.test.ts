import { afterAll, beforeAll, expect, it } from 'vitest';
import sharp from 'sharp';
import { openDb, migrate, type Db, type Row } from '../src/db.ts';
import { resetDemo, seed } from '../src/seed.ts';
import { createApp } from '../src/app.ts';
let db: Db, app: ReturnType<typeof createApp>, y: Row, B: Row, big: Buffer; const tok: Row = {}, A = '0000011111', X = '0000022222';
async function call(who: string, method: string, url: string, body?: any) {
  if (!tok[who]) tok[who] = (await (await app.request('/api/demo/login', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ ...(/^\d/.test(who) ? { phone: who } : { key: who }), otp: '123456' }) })).json()).token;
  const r = await app.request('/api' + url, { method, headers: { ...(who ? { authorization: `Bearer ${tok[who]}` } : {}), ...(body && !(body instanceof FormData) ? { 'content-type': 'application/json' } : {}) }, body: body instanceof FormData ? body : body ? JSON.stringify(body) : undefined });
  return { status: r.status, body: (r.headers.get('content-type') ?? '').includes('json') ? await r.json() : Buffer.from(await r.arrayBuffer()) };
}
const ok = async (...a: Parameters<typeof call>) => { const r = await call(...a); expect(r.status, JSON.stringify(r.body).slice(0, 300)).toBe(200); return r.body; };
const form = (b: Buffer, d: Row = {}, name = 'x.jpg') => { const f = new FormData(); f.set('file', new File([new Uint8Array(b)], name)); for (const k in d) f.set(k, d[k]); return f; };
const open = async (url: string) => { const r = await app.request('/api' + url); return { status: r.status, body: Buffer.from(await r.arrayBuffer()) }; };
beforeAll(async () => {
  db = await openDb({ url: process.env.TEST_DATABASE_URL }); if (db.kind === 'postgres') await db.exec('drop schema if exists app cascade; drop schema if exists demo_base cascade; drop schema public cascade; create schema public'); await migrate(db); await seed(db, 'small'); app = createApp(db);
  big = await sharp({ create: { width: 2600, height: 1500, channels: 3, background: '#c84' } }).withExif({ IFD0: { Copyright: 'secret-place' } }).jpeg().toBuffer();
  y = JSON.parse((await open(`/public/yatras/${(await db.query(`select id from yatras where code='VAC27'`))[0].id}`)).body.toString()); await db.query(`update yatras set terms='Carry an identity card' where id=$1`, [y.id]);
});
afterAll(() => db.close());

it('a family sends the form on the website and the accepted terms are kept', async () => {
  const c = y.categories.find((c: Row) => c.available > 5), pax = (n: string, dob: string) => ({ full_name: n, dob, gender: 'female', relation: 'Self' }), d = { yatra_id: y.id, category_id: c.id, station_id: y.stations[0].id, contact_name: 'Test Family', phone: A, source: 'website', accept_terms: true, idempotency_key: crypto.randomUUID(), passengers: [pax('Test Mother', '1980-02-03'), pax('Test Small', '2019-01-01')] };
  expect((await call(A, 'POST', '/bookings', { ...d, accept_terms: false })).status).toBe(400); B = await ok(A, 'POST', '/bookings', d); expect((await ok(A, 'POST', '/bookings', d)).id).toBe(B.id);
  await db.query(`update yatras set terms='Changed later' where id=$1`, [y.id]); B = await ok(A, 'GET', `/bookings/${B.id}`); expect(B).toMatchObject({ source: 'website', status: 'pending_verification' }); expect(JSON.stringify(B.terms_text)).toContain('Carry an identity card'); expect(B.terms_accepted_at).toBeTruthy(); expect(B.passengers.map((p: Row) => p.ticket)).toEqual(['full', 'minor']);
});
it('photos and identity documents stay private to the family and allowed staff', async () => {
  const p = B.passengers[0]; await ok(A, 'POST', `/passengers/${p.id}/photo`, form(big)); await ok(A, 'POST', `/passengers/${p.id}/documents`, form(big, { kind: 'identity' })); const [d] = await ok(A, 'GET', `/passengers/${p.id}/documents`); await ok(A, 'GET', `/files/${d.file_id}`);
  for (const [m, u] of [['GET', `/files/${d.file_id}`], ['GET', `/passengers/${p.id}/documents`], ['GET', `/passengers/${p.id}/photo`], ['GET', `/bookings/${B.id}`], ['DELETE', `/passengers/${p.id}/documents/${d.id}`], ['PATCH', `/my/passengers/${p.id}`], ['POST', `/my/bookings/${B.id}/corrected`]]) expect((await call(X, m, u, m === 'PATCH' ? { full_name: 'Bad Name', dob: '1980-01-01', gender: 'male' } : undefined)).status, u).toBeGreaterThanOrEqual(403);
  expect((await call('accountant', 'GET', `/files/${d.file_id}`)).status).toBe(403); await ok(A, 'DELETE', `/passengers/${p.id}/documents/${d.id}`); expect(await ok(A, 'GET', `/passengers/${p.id}/documents`)).toEqual([]);
});
it('the office asks for a correction, the family corrects it and the office approves', async () => {
  const p = B.passengers[1]; expect((await call(A, 'POST', `/bookings/${B.id}/action/ask-correction`, { note: 'try this' })).status).toBeGreaterThanOrEqual(403); expect((await call('super_admin', 'POST', `/bookings/${B.id}/action/ask-correction`, { note: '' })).status).toBe(400); await ok('super_admin', 'POST', `/bookings/${B.id}/action/ask-correction`, { note: 'Birth date is wrong' });
  expect((await ok(A, 'GET', '/my/bookings')).find((b: Row) => b.id === B.id).correction_note).toBe('Birth date is wrong'); const seats = async () => JSON.parse((await open(`/public/yatras/${y.id}`)).body.toString()).categories.find((c: Row) => c.id === B.category_id).available, fix = (dob: string) => ok(A, 'PATCH', `/my/passengers/${p.id}`, { full_name: 'Test Small', gender: 'female', relation: 'Daughter', dob }), free = await seats(); await fix('2010-01-01'); expect(await seats()).toBe(free - 1); await fix('2019-01-01'); expect(await seats()).toBe(free); await fix('2010-01-01'); let b = await ok(A, 'GET', `/bookings/${B.id}`); expect(b.passengers[1].ticket).toBe('full'); expect(b.net_paise).toBeGreaterThan(B.net_paise);
  await ok(A, 'POST', `/my/bookings/${B.id}/corrected`); b = await ok('super_admin', 'GET', `/bookings/${B.id}`); expect(b.corrected_at).toBeTruthy(); await ok('super_admin', 'POST', `/bookings/${B.id}/action/approve`); expect((await call(A, 'PATCH', `/my/passengers/${p.id}`, { full_name: 'Too Late', gender: 'female', dob: '2010-01-01' })).status).toBe(409); B = await ok(A, 'GET', `/bookings/${B.id}`); expect(B.correction_note).toBeNull();
});
it('a reported payment counts only after the accountant accepts it', async () => {
  const pay = (n: number, ref: string, who = A) => call(who, 'POST', `/my/bookings/${B.id}/payment`, form(big, { amount_paise: String(n), method: 'upi', txn_ref: ref })), left = B.balance_paise; expect((await pay(100000, 'UTR100001', X)).status).toBeGreaterThanOrEqual(403); expect((await pay(left + 100, 'UTR100002')).status).toBe(400); expect((await pay(200000, 'UTR100003')).status).toBe(200); expect((await pay(left, 'UTR100004')).status).toBe(400);
  let b = await ok(A, 'GET', `/bookings/${B.id}`); expect(b.balance_paise).toBe(left); const [p] = b.payments; expect(p.status).toBe('pending'); await ok(A, 'GET', `/attachment/${p.proof}/file`); await ok('accountant', 'GET', `/attachment/${p.proof}/file`); expect((await call(X, 'GET', `/attachment/${p.proof}/file`)).status).toBe(403);
  expect((await call('accountant', 'POST', `/payments/${p.id}/reject`, {})).status).toBe(400); await ok('accountant', 'POST', `/payments/${p.id}/reject`, { reason: 'Not in the bank' }); expect((await ok(A, 'GET', `/bookings/${B.id}`)).payments[0]).toMatchObject({ status: 'rejected', reversal_reason: 'Not in the bank' });
  expect((await pay(300000, 'UTR100005')).status).toBe(200); b = await ok(A, 'GET', `/bookings/${B.id}`); await ok('accountant', 'POST', `/payments/${b.payments.find((x: Row) => x.status === 'pending').id}/verify`); b = await ok(A, 'GET', `/bookings/${B.id}`); expect(b.balance_paise).toBe(left - 300000); expect(b.payments.find((x: Row) => x.status === 'verified').receipt_no).toBeTruthy();
});
it('only the super admin changes website photos, and everyone can see them', async () => {
  for (const w of ['org_admin', 'booking_staff', A]) { expect((await call(w, 'GET', '/website')).status, w).toBe(403); expect((await call(w, 'POST', '/website', form(big, { place: 'hero' }))).status, w).toBe(403); }
  const add = (d: Row, b = big) => call('super_admin', 'POST', '/website', form(b, d)), h = (await add({ place: 'hero' })).body, w1 = (await add({ place: 'work', title: 'Food seva' })).body, w2 = (await add({ place: 'work', title: 'Medical camp' })).body, v = (await add({ place: 'yatra', yatra_id: y.id })).body;
  expect((await add({ place: 'other' })).status).toBe(400); expect((await add({ place: 'hero' }, Buffer.from('<svg/>'))).status).toBe(400); expect((await add({ place: 'hero' }, await sharp(big).resize(200).toBuffer())).status).toBe(400);
  const list = async () => JSON.parse((await open('/public/website')).body.toString()) as Row[]; expect((await list()).map(p => p.place)).toEqual(['hero', 'work', 'work', 'yatra']); expect(JSON.stringify(await list())).not.toContain('created_by');
  const l = await open(`/public/website/${h.id}/l`), m = await sharp(l.body).metadata(); expect([l.status, m.width, m.exif]).toEqual([200, 2000, undefined]); expect((await sharp((await open(`/public/website/${h.id}/s`)).body).metadata()).width).toBe(720); expect((await open('/public/website/..%2F..%2Fx/l')).status).toBe(404);
  await ok('super_admin', 'POST', `/website/${w2.id}/move`, { by: -1 }); await ok('super_admin', 'PATCH', `/website/${w1.id}`, { title_gu: 'અન્ન સેવા' }); expect((await list()).filter(p => p.place === 'work').map(p => [p.id, p.title_gu])).toEqual([[w2.id, null], [w1.id, 'અન્ન સેવા']]); await ok('super_admin', 'POST', `/website/${h.id}/photo`, form(big)); expect((await list())[0].version).toBe(2);
  await db.query(`update yatras set status='draft' where id=$1`, [y.id]); expect((await list()).some(p => p.id === v.id)).toBe(false); await db.query(`update yatras set status='registration_open' where id=$1`, [y.id]); await ok('super_admin', 'DELETE', `/website/${v.id}`); expect((await open(`/public/website/${v.id}/l`)).status).toBe(404);
});
it('clearing practice data works after an update and keeps website photos', async () => {
  await db.exec('alter table demo_base.bookings drop column correction_note'); await resetDemo(db, 'all', 'Test'); expect((await db.query('select count(*)::int n from website_photos'))[0].n).toBe(3); expect((await db.query('select count(*)::int n from bookings'))[0].n).toBeGreaterThan(0);
});
