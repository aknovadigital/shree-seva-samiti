import { afterAll, beforeAll, expect, it } from 'vitest';
import sharp from 'sharp';
import { openDb, migrate, type Db, type Row } from '../src/db.ts';
import { seed } from '../src/seed.ts';
import { createApp } from '../src/app.ts';
let db: Db, app: ReturnType<typeof createApp>, Y: string; const tok: Row = {};
async function call(who: string, method: string, url: string, body?: any) {
  if (!tok[who]) tok[who] = (await (await app.request('/api/demo/login', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ key: who, otp: '123456' }) })).json()).token;
  const r = await app.request('/api' + url, { method, headers: { authorization: `Bearer ${tok[who]}`, ...(body && !(body instanceof FormData) ? { 'content-type': 'application/json' } : {}) }, body: body instanceof FormData ? body : body ? JSON.stringify(body) : undefined });
  return { status: r.status, body: (r.headers.get('content-type') ?? '').includes('json') ? await r.json() : Buffer.from(await r.arrayBuffer()) };
}
const ok = async (...a: Parameters<typeof call>) => { const r = await call(...a); expect(r.status, JSON.stringify(r.body).slice(0, 300)).toBe(200); return r.body; };
const send = (who: string, e: string, id: string, b: Buffer, name = 'x.bin') => { const f = new FormData(); f.set('file', new File([new Uint8Array(b)], name)); return call(who, 'POST', `/attachments/${e}/${id}`, f); };
const pdf = Buffer.from('%PDF-1.4 demo'); let png: Buffer;
beforeAll(async () => { db = await openDb({ url: process.env.TEST_DATABASE_URL }); if (db.kind === 'postgres') await db.exec('drop schema if exists app cascade; drop schema if exists demo_base cascade; drop schema public cascade; create schema public'); await migrate(db); await seed(db, 'small'); app = createApp(db); Y = (await db.query(`select id from yatras where code='VAC27'`))[0].id; png = await sharp({ create: { width: 30, height: 30, channels: 3, background: '#c84' } }).png().toBuffer(); }, 60000);
afterAll(() => db.close());

it('a message with a picture and a PDF reaches only its readers, and cannot change after sending', async () => {
  const mine = (await ok('yatri', 'GET', '/my/bookings')).find((b: Row) => b.yatra_id === Y);
  const a = await ok('super_admin', 'POST', '/announcements', { yatra_id: Y, title: 'Route map', body: 'See the picture', target_type: 'booking', target_id: mine.id, channels: ['inapp'], draft: true });
  expect((await send('super_admin', 'announcement', a.id, png, 'map.png')).status).toBe(200); expect((await send('super_admin', 'announcement', a.id, pdf, 'plan.pdf')).status).toBe(200); expect((await send('super_admin', 'announcement', a.id, Buffer.from('#!/bin/sh evil'), 'song.mp3')).status).toBe(400); expect((await send('yatri', 'announcement', a.id, png)).status).toBe(403);
  await ok('super_admin', 'POST', `/announcements/${a.id}/send`); const n = (await ok('yatri', 'GET', '/my/notices')).find((x: Row) => x.id === a.id); expect(n.files.map((f: Row) => f.mime)).toEqual(['image/png', 'application/pdf']);
  expect((await ok('yatri', 'GET', `/attachment/${n.files[0].id}/file`)).equals(png)).toBe(true); expect((await call('senior_yatri', 'GET', `/attachment/${n.files[0].id}/file`)).status).toBe(403); expect((await send('super_admin', 'announcement', a.id, png)).status).toBe(400); expect((await call('super_admin', 'DELETE', `/attachment/${n.files[0].id}`)).status).toBe(400);
});
it('vendor papers and booking forms stay with the logins allowed to see them', async () => {
  const v = (await ok('accountant', 'GET', `/list/vendors?yatra=${Y}`)).rows[0], b = (await ok('booking_staff', 'GET', `/list/bookings?yatra=${Y}`)).rows[0];
  const f = (await send('accountant', 'vendor', v.id, pdf, 'contract.pdf')).body; expect((await call('booking_staff', 'GET', `/attachment/${f.id}/file`)).status).toBe(403); expect((await call('yatri', 'GET', `/attachments/vendor/${v.id}`)).status).toBe(403);
  expect((await send('booking_staff', 'booking', b.id, png, 'form.png')).status).toBe(200); expect((await call('accountant', 'GET', `/attachments/booking/${b.id}`)).status).toBe(403); expect((await call('super_admin', 'GET', '/attachments/toString/x')).status).toBe(404); await ok('accountant', 'DELETE', `/attachment/${f.id}`); expect(await ok('accountant', 'GET', `/attachments/vendor/${v.id}`)).toEqual([]);
});
it('hotel and bus pictures appear on the Yatri card, gallery pictures are public', async () => {
  for (const [t, e] of [['hotels', 'hotel'], ['buses', 'bus']]) for (const r of await db.query(`select id from ${t} where yatra_id=$1`, [Y])) expect((await send('super_admin', e, r.id, png, 'p.png')).status).toBe(200);
  const s = (await ok('yatri', 'GET', '/my/cards')).find((c: Row) => c.yatra_id === Y).stays[0]; expect([!!s.hotel.photo, !!s.bus.photo]).toEqual([true, true]); await ok('yatri', 'GET', `/attachment/${s.hotel.photo}/file`);
  const g = await ok('super_admin', 'POST', '/item/gallery', { yatra_id: Y, album: 'Test', caption: 'Clip', published: true }), mp4 = Buffer.concat([Buffer.from([0, 0, 0, 24]), Buffer.from('ftypisom'), Buffer.alloc(20)]); expect((await send('super_admin', 'gallery', g.id, mp4, 'a.mp4')).status).toBe(200);
  const p = (await (await app.request('/api/public/gallery')).json()).find((x: Row) => x.id === g.id); expect([p.media_type, p.has_file]).toEqual(['video', true]); expect((await app.request(`/api/public/gallery/${g.id}/file`)).status).toBe(200); await ok('super_admin', 'PATCH', `/item/gallery/${g.id}`, { published: false }); expect((await app.request(`/api/public/gallery/${g.id}/file`)).status).toBe(404);
});
it('own money is repaid once, and cash given to staff is followed to the last rupee', async () => {
  const acc = () => ok('accountant', 'GET', `/accounts?yatra=${Y}`), who = (await ok('bus_incharge', 'GET', '/me')).id, ex = async (from: string, amt: number) => (await ok('bus_incharge', 'POST', '/my/expenses', { yatra_id: Y, spent_on: '2026-12-20', category: 'Water', amount_paise: amt, method: 'cash', description: 'Water', paid_from: from })).id, start = await acc();
  const own = await ex('own', 30000); expect((await send('bus_incharge', 'expense', own, png, 'bill.png')).status).toBe(200); expect((await send('coach_incharge', 'expense', own, png)).status).toBe(403); expect((await call('accountant', 'POST', `/expenses/${own}/repay`, {})).status).toBe(400);
  await ok('super_admin', 'POST', `/expenses/${own}/approve`); expect((await acc()).cash).toBe(start.cash); await ok('accountant', 'POST', `/expenses/${own}/repay`, { method: 'cash' }); expect((await acc()).cash).toBe(start.cash - 30000); expect((await call('accountant', 'POST', `/expenses/${own}/repay`, {})).status).toBe(400);
  await ok('accountant', 'POST', '/advances', { profile_id: who, kind: 'given', amount_paise: 100000, yatra_id: Y }); expect((await acc()).cash).toBe(start.cash - 30000); await ok('super_admin', 'POST', `/expenses/${await ex('advance', 40000)}/approve`);
  const row = async () => (await ok('accountant', 'GET', '/list/staff_cash')).rows.find((r: Row) => r.id === who); expect([(await row()).balance_paise, (await row()).owed_paise]).toEqual([60000, 0]); expect((await call('accountant', 'POST', '/advances', { profile_id: who, kind: 'returned', amount_paise: 60100 })).status).toBe(400); await ok('accountant', 'POST', '/advances', { profile_id: who, kind: 'returned', amount_paise: 60000 }); expect((await row()).balance_paise).toBe(0);
  expect((await call('bus_incharge', 'POST', '/advances', { profile_id: who, kind: 'given', amount_paise: 100 })).status).toBe(403); const s = await ok('accountant', 'GET', '/list/account_summary'); expect(s.sums.debit_paise).toBe(s.sums.credit_paise);
});
it('a bus breakdown reaches the control room and only the people on that bus', async () => {
  const t = (await db.query(`select trip_id from volunteer_assignments where profile_id=$1 and trip_id is not null limit 1`, [(await ok('bus_incharge', 'GET', '/me')).id]))[0].trip_id; expect((await call('coach_incharge', 'POST', `/trips/${t}/breakdown`, { note: 'x' })).status).toBe(403);
  const r = await ok('bus_incharge', 'POST', `/trips/${t}/breakdown`, { note: 'Flat tyre' }); expect((await ok('super_admin', 'GET', `/list/emergencies?yatra=${Y}`)).rows.some((e: Row) => e.ref === r.ref)).toBe(true); expect((await db.query('select tracking from bus_trips where id=$1', [t]))[0].tracking).toBe('delayed'); expect((await call('bus_incharge', 'POST', `/trips/${t}/breakdown`, {})).status).toBe(400);
  const ride = async (w: string) => (await ok(w, 'GET', '/my/cards')).filter((c: Row) => c.yatra_id === Y).map((c: Row) => c.stays[0].bus.trip_id), trip = (await ride('yatri')).find((x: string) => x !== t), told = async (w: string) => (await ok(w, 'GET', '/my/notices')).filter((n: Row) => n.title === 'Your bus is delayed').length;
  const others = []; for (const w of ['family_owner', 'senior_yatri']) others.push([w, (await ride(w)).includes(trip) ? 1 : 0, await told(w)] as const); expect(await told('yatri')).toBe(0); await ok('super_admin', 'POST', `/trips/${trip}/breakdown`, {}); expect(await told('yatri')).toBe(1); for (const [w, add, was] of others) expect(await told(w), w).toBe(was + add);
});
