import { z } from 'zod';
import type { Db, Q, Row } from './db.ts';
import { insertMany } from './db.ts';
import { type Actor, audit, bad, can, emit, Fail, need, one } from './core.ts';
import crypto from 'node:crypto';

export const newToken = () => 'SSS1.' + crypto.randomBytes(18).toString('base64url');
const str = z.string().trim();
export const paxSchema = z.object({
  full_name: str.min(2, 'Enter the passenger name').max(80), dob: str.regex(/^\d{4}-\d\d-\d\d$/).optional(), age: z.coerce.number().int().min(0).max(120).optional(), gender: z.enum(['male', 'female', 'other']),
  phone: str.optional().nullable(), relation: str.optional().nullable(), emergency_name: str.optional().nullable(), emergency_phone: str.optional().nullable(), guardian: str.optional().nullable(),
  needs_assistance: z.boolean().optional(), medical_note: str.optional().nullable(), id_doc_type: str.optional().nullable(), id_doc_ref: str.optional().nullable(), diet: str.optional(), berth_pref: str.optional(), room_pref: str.optional().nullable(), source_profile_id: z.string().uuid().optional().nullable() });
export const bookingSchema = z.object({
  yatra_id: z.string().uuid(), category_id: z.string().uuid(), station_id: z.string().uuid(), contact_name: str.min(2, 'Enter the main contact'), phone: str.min(6, 'Enter a phone number'), address: str.optional(), city: str.optional(), state: str.optional(),
  source: z.enum(['android', 'office', 'telephone', 'whatsapp', 'volunteer', 'reference', 'other']).default('office'), form_no: str.optional().nullable(), reference_person: str.optional().nullable(), notes: str.optional().nullable(),
  discount_paise: z.number().int().min(0).default(0), passengers: z.array(paxSchema).min(1, 'Add at least one passenger').max(20), waitlist: z.boolean().default(false), save_family: z.boolean().default(false), idempotency_key: str.min(8), accept_terms: z.boolean().optional() });

const ageOn = (dob: string, on: string) => { const [a, b] = [dob, on].map(d => d.split('-').map(Number)); return b[0] - a[0] - (b[1] < a[1] || (b[1] === a[1] && b[2] < a[2]) ? 1 : 0); };
const mask = (s?: string | null) => (s ? 'X'.repeat(Math.max(0, s.length - 4)) + s.slice(-4) : null);
export const setting = async (q: Q, key: string) => (await q.query('select value from organisation_settings where key=$1', [key]))[0]?.value;
export const status = async (q: Q, a: Actor | null, id: string, to: string, note?: string) => { const b = await one(q, 'select status from bookings where id=$1 for update', [id], 'Booking'); if (b.status === to) return; await q.query('update bookings set status=$2 where id=$1', [id, to]); await q.query('insert into booking_status_history(booking_id,from_status,to_status,note,by_id) values ($1,$2,$3,$4,$5)', [id, b.status, to, note ?? null, a?.id ?? null]); };
/** Own (or shared) booking, or staff with booking.view. */
/** The person's own or family booking, as opposed to one seen because of a staff role. */
export const isOwn = async (q: Q, a: Actor, id: string) => (await q.query('select 1 from booking_access where booking_id=$1 and profile_id=$2 and revoked_at is null', [id, a.id])).length > 0;
export async function canSee(q: Q, a: Actor, id: string) { if (can(a, 'booking.view')) return; if (!(await q.query('select 1 from booking_access where booking_id=$1 and profile_id=$2 and revoked_at is null', [id, a.id])).length) throw new Fail(404, 'NOT_FOUND', 'Booking not found'); }

async function addPax(q: Q, b: Row, y: Row, cat: Row, list: z.infer<typeof paxSchema>[], from: number, a: Actor) {
  const rows = list.map((p, i) => {
    const dob = p.dob ?? (p.age !== undefined ? `${Number(y.start_date.slice(0, 4)) - p.age}-01-01` : null); if (!dob) throw bad(`Enter date of birth or age for ${p.full_name}`);
    const age = ageOn(dob, y.start_date); if (age < 0 || age > 120) throw bad(`Check the date of birth for ${p.full_name}`);
    if (age < 18 && !p.guardian && from + i > 1) p.guardian = b.contact_name;
    const { id_doc_ref, age: _, ...rest } = p;
    return { ...rest, id: crypto.randomUUID(), booking_id: b.id, yatra_id: y.id, seq: from + i, yatri_no: `${b.ref}-${String(from + i).padStart(2, '0')}`, dob, age, phone: p.phone || null, needs_assistance: p.needs_assistance ?? false, medical_note: p.medical_note || null, diet: p.diet || 'regular', berth_pref: p.berth_pref || (age >= 60 ? 'lower' : 'any'), id_doc_masked: mask(id_doc_ref), fare_paise: age <= y.child_max_age ? cat.child_paise : cat.adult_paise, created_by: a.id };
  });
  await insertMany(q, 'booking_passengers', rows);
  await insertMany(q, 'passenger_qr_credentials', rows.map(r => ({ id: crypto.randomUUID(), passenger_id: r.id, token: newToken() })));
  return rows;
}

export async function createBooking(db: Db, a: Actor, raw: unknown) {
  const d = bookingSchema.parse(raw); if (!can(a, 'booking.create')) { d.source = 'android'; d.discount_paise = 0; if (!d.accept_terms) throw bad('Please accept the terms'); }
  const r = await db.tx(async q => {
    // The key is claimed first, so a double tap or retry returns the first booking instead of making another.
    const mine = await q.query(`insert into idempotency_keys(key,profile_id,response) values ($1,$2,'{}') on conflict do nothing returning key`, [`${a.id}:${d.idempotency_key}`, a.id]);
    if (!mine.length) return (await one(q, 'select response from idempotency_keys where key=$1', [`${a.id}:${d.idempotency_key}`])).response;
    const y = await one(q, 'select * from yatras where id=$1', [d.yatra_id], 'Yatra');
    if (!can(a, 'booking.create') && y.status !== 'registration_open') throw new Fail(409, 'REGISTRATION_CLOSED', 'Registration is not open for this yatra');
    const cat = await one(q, 'select * from travel_categories where id=$1 and yatra_id=$2', [d.category_id, y.id], 'Travel category'); await one(q, 'select 1 from yatra_boarding_stations where yatra_id=$1 and station_id=$2', [y.id, d.station_id], 'Boarding station');
    let st = can(a, 'booking.approve') ? 'awaiting_payment' : 'pending_verification';
    await q.query('savepoint seats'); try { await q.query('select app.claim_seats($1,$2,$3)', [cat.id, d.passengers.length, a.id]); }
    catch (e: any) { if (!String(e.message).includes('NO_CAPACITY') || !d.waitlist) throw e; await q.query('rollback to savepoint seats'); st = 'waiting_list'; }
    const prefix = (await setting(q, 'booking_prefix')) || 'SSS', yr = Number(y.start_date.slice(0, 4));
    const b = await one(q, `insert into bookings(ref,yatra_id,category_id,station_id,form_no,source,reference_person,contact_name,phone,address,city,state,status,notes,created_by) values (app.next_ref($1,$2),$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16) returning *`,
      [prefix, yr, y.id, cat.id, d.station_id, d.form_no || null, d.source, d.reference_person || null, d.contact_name, d.phone, d.address ?? null, d.city ?? null, d.state ?? null, st, d.notes ?? null, a.id]);
    const pax = await addPax(q, b, y, cat, d.passengers, 1, a);
    await q.query('insert into booking_status_history(booking_id,to_status,note,by_id) values ($1,$2,$3,$4)', [b.id, st, 'Booking created', a.id]);
    if (!a.staff) await q.query(`insert into booking_access(booking_id,profile_id,access) values ($1,$2,'owner')`, [b.id, a.id]);
    if (d.discount_paise) await q.query(`insert into booking_adjustments(booking_id,kind,amount_paise,reason,approved_by) values ($1,'discount',$2,'Discount at booking',$3)`, [b.id, d.discount_paise, a.id]);
    if (st === 'waiting_list') await q.query(`insert into waiting_list(booking_id,yatra_id,category_id,number,seats) values ($1,$2,$3,(select coalesce(max(number),0)+1 from waiting_list where yatra_id=$2),$4)`, [b.id, y.id, cat.id, pax.length]);
    if (d.save_family && !a.staff) for (const p of pax.filter(p => !p.source_profile_id)) await q.query(`insert into passenger_profiles(owner_id,full_name,dob,gender,relation,phone,diet,berth_pref) select $1,$2,$3,$4,$5,$6,$7,$8 where not exists (select 1 from passenger_profiles where owner_id=$1 and lower(full_name)=lower($2) and dob=$3)`, [a.id, p.full_name, p.dob, p.gender, p.relation ?? null, p.phone, p.diet, p.berth_pref]);
    await q.query('delete from booking_holds where profile_id=$1 and category_id=$2', [a.id, cat.id]); await q.query('select app.recalc_booking($1)', [b.id]);
    const res = { id: b.id, ref: b.ref, status: st, ...(await one(q, 'select net_paise, balance_paise from bookings where id=$1', [b.id])) };
    await q.query('update idempotency_keys set response=$2 where key=$1', [`${a.id}:${d.idempotency_key}`, JSON.stringify(res)]); await audit(q, a, 'booking.create', 'booking', b.id, { ref: b.ref, passengers: pax.length, status: st }); return res;
  });
  emit('bookings', 'dashboard'); return r;
}

export async function hold(db: Db, a: Actor, d: { category_id: string; seats: number }) {
  return db.tx(async q => { const mins = Number((await setting(q, 'hold_minutes')) ?? 15); await q.query('select app.claim_seats($1,$2,$3)', [d.category_id, d.seats, a.id]); await q.query('delete from booking_holds where profile_id=$1', [a.id]);
    return one(q, `insert into booking_holds(yatra_id,category_id,seats,expires_at,profile_id) select yatra_id,id,$2,now()+make_interval(mins=>$3),$4 from travel_categories where id=$1 returning id,seats,expires_at`, [d.category_id, d.seats, mins, a.id]); });
}

const ledger = async (q: Q, yatra: string, memo: string, type: string, src: string, dr: string, cr: string, amt: number) => {
  const e = await one(q, 'insert into journal_entries(yatra_id,entry_date,memo,source_type,source_id) values ($1,current_date,$2,$3,$4) returning id', [yatra, memo, type, src]);
  await q.query(`insert into journal_lines(entry_id,account_id,debit_paise,credit_paise) select $1,id,case when code=$2 then $4::bigint else 0 end,case when code=$3 then $4::bigint else 0 end from financial_accounts where code in ($2,$3)`, [e.id, dr, cr, amt]); };
export { ledger };

export async function cancellationQuote(q: Q, passengerId: string) {
  const r = await one(q, 'select p.*, y.start_date, y.cancellation_rules rules, b.ref, b.status bstatus, b.contact_name from booking_passengers p join bookings b on b.id=p.booking_id join yatras y on y.id=p.yatra_id where p.id=$1', [passengerId], 'Passenger');
  const days = Math.max(0, Math.round((Date.parse(r.start_date) - Date.now()) / 864e5)), rule = [...r.rules].sort((a: Row, b: Row) => b.days_before - a.days_before).find((x: Row) => days >= x.days_before) ?? { percent: 0 };
  return { passenger: r, days, percent: rule.percent, charge_paise: Math.round(r.fare_paise * rule.percent / 100) };
}
export async function cancelPassenger(db: Db, a: Actor, id: string, o: { reason?: string; charge_paise?: number }) {
  need(a, 'booking.cancel');
  await db.tx(async q => {
    const c = await cancellationQuote(q, id), p = c.passenger; await q.query('select 1 from bookings where id=$1 for update', [p.booking_id]); if ((await one(q, 'select status from booking_passengers where id=$1', [id])).status !== 'active') throw bad('This passenger is already cancelled');
    const fee = Math.min(p.fare_paise, Math.max(0, o.charge_paise ?? c.charge_paise)), was = await placement(q, id);
    await q.query(`update booking_passengers set status='cancelled' where id=$1`, [id]); await q.query('update passenger_qr_credentials set revoked_at=now() where passenger_id=$1 and revoked_at is null', [id]); await free(q, id);
    if (fee) { const x = await one(q, `insert into booking_adjustments(booking_id,kind,amount_paise,reason,approved_by) values ($1,'cancellation_charge',$2,$3,$4) returning id`, [p.booking_id, fee, `${p.full_name}: ${o.reason || 'cancelled'}`, a.id]); await ledger(q, p.yatra_id, `Cancellation charge ${p.ref}`, 'cancellation', x.id, 'ADVANCE', 'CANCEL_INCOME', fee); }
    const left = (await one(q, `select count(*)::int n from booking_passengers where booking_id=$1 and status='active'`, [p.booking_id])).n;
    if (p.bstatus !== 'waiting_list' || !left) await status(q, a, p.booking_id, left ? 'partially_cancelled' : 'cancelled', `${p.full_name} cancelled`); if (!left) await q.query(`update waiting_list set status='removed' where booking_id=$1`, [p.booking_id]);
    await q.query(`update change_requests set status='approved', decided_by=$2 where passenger_id=$1 and kind='cancellation' and status='pending'`, [id, a.id]);
    await q.query('select app.recalc_booking($1)', [p.booking_id]); await audit(q, a, 'passenger.cancel', 'booking', p.booking_id, { passenger: p.yatri_no, fee, reason: o.reason, was });
  });
  emit('bookings', 'dashboard', 'allocations');
}
const placement = async (q: Q, id: string) => (await q.query(`select c.code||'-'||b.number berth from train_allocations t join berths b on b.id=t.berth_id join coaches c on c.id=b.coach_id join allocation_versions v on v.id=t.version_id where t.passenger_id=$1 and v.status='published'`, [id]))[0]?.berth;
const LIVE = `(select id from allocation_versions where status in ('published','draft'))`;
const free = async (q: Q, id: string) => { for (const t of ['train_allocations', 'room_allocations', 'bus_allocations']) await q.query(`delete from ${t} where passenger_id=$1 and version_id in ${LIVE}`, [id]); };

export async function editBooking(db: Db, a: Actor, id: string, act: string, d: any) {
  need(a, act === 'approve' ? 'booking.approve' : 'booking.edit');
  const res = await db.tx(async q => {
    const b = await one(q, 'select * from bookings where id=$1 for update', [id], 'Booking'), y = await one(q, 'select * from yatras where id=$1', [b.yatra_id]); let out: any = { ok: true };
    const active = () => q.query(`select * from booking_passengers where booking_id=$1 and status='active' order by seq`, [id]);
    if (['cancelled', 'completed'].includes(b.status) && act !== 'update') throw bad(`A ${b.status} booking cannot be changed`);
    if (act === 'update') { const f = z.object({ contact_name: str.min(2), phone: str.min(6), address: str.nullable(), city: str.nullable(), state: str.nullable(), form_no: str.nullable(), reference_person: str.nullable(), notes: str.nullable(), station_id: z.string().uuid() }).partial().parse(d), k = Object.keys(f); if (k.length) await q.query(`update bookings set ${k.map((c, i) => `${c}=$${i + 2}`).join(',')} where id=$1`, [id, ...Object.values(f)]); }
    else if (act === 'approve') { if (b.status === 'waiting_list') throw bad('Promote this booking from the waiting list'); await status(q, a, id, (await active()).length && b.status === 'partially_cancelled' ? 'partially_cancelled' : 'confirmed', d?.note ?? 'Approved'); }
    else if (act === 'add-passengers') { const list = z.array(paxSchema).min(1).parse(d.passengers); if (b.status !== 'waiting_list') await q.query('select app.claim_seats($1,$2,$3)', [b.category_id, list.length, a.id]); else await q.query('update waiting_list set seats=seats+$2 where booking_id=$1', [id, list.length]); const m = (await one(q, 'select coalesce(max(seq),0) m from booking_passengers where booking_id=$1', [id])).m; await addPax(q, b, y, await one(q, 'select * from travel_categories where id=$1', [b.category_id]), list, m + 1, a); }
    else if (act === 'change-category') { const c = await one(q, 'select * from travel_categories where id=$1 and yatra_id=$2', [d.category_id, b.yatra_id], 'Category'), pax = await active(); if (c.id === b.category_id) return out; if (b.status !== 'waiting_list') await q.query('select app.claim_seats($1,$2,$3)', [c.id, pax.length, a.id]); else await q.query('update waiting_list set category_id=$2 where booking_id=$1', [id, c.id]); await q.query('update bookings set category_id=$2 where id=$1', [id, c.id]); await q.query(`update booking_passengers set fare_paise=case when age<=$2 then $3::bigint else $4::bigint end where booking_id=$1 and status='active'`, [id, y.child_max_age, c.child_paise, c.adult_paise]); await q.query(`delete from train_allocations where passenger_id in (select id from booking_passengers where booking_id=$1) and version_id in ${LIVE}`, [id]); }
    else if (act === 'discount') { need(a, 'payment.approve'); if (!(d.amount_paise > 0) || !d.reason) throw bad('Enter an amount and a reason'); if (d.amount_paise > b.net_paise) throw bad('Discount is more than the booking amount'); await q.query(`insert into booking_adjustments(booking_id,kind,amount_paise,reason,approved_by) values ($1,'discount',$2,$3,$4)`, [id, d.amount_paise, d.reason, a.id]); }
    else if (act === 'replace-passenger') { const old = await one(q, `select * from booking_passengers where id=$1 and booking_id=$2 and status='active'`, [d.passenger_id, id], 'Passenger'), m = (await one(q, 'select max(seq) m from booking_passengers where booking_id=$1', [id])).m; await q.query(`update booking_passengers set status='replaced' where id=$1`, [old.id]); const [n] = await addPax(q, b, y, await one(q, 'select * from travel_categories where id=$1', [b.category_id]), [paxSchema.parse(d.passenger)], m + 1, a); await q.query('update booking_passengers set replaced_by=$2 where id=$1', [old.id, n.id]); await q.query('update passenger_qr_credentials set revoked_at=now() where passenger_id=$1 and revoked_at is null', [old.id]); for (const t of ['train_allocations', 'room_allocations', 'bus_allocations']) await q.query(`update ${t} set passenger_id=$2 where passenger_id=$1 and version_id in ${LIVE}`, [old.id, n.id]); }
    else if (act === 'split') { const ids: string[] = d.passenger_ids ?? [], pax = await active(), move = pax.filter(p => ids.includes(p.id)); if (!move.length || move.length === pax.length) throw bad('Choose some, but not all, passengers to move'); if (b.status === 'waiting_list') throw bad('Waiting list bookings cannot be split'); const group = b.link_group ?? crypto.randomUUID(), sum = (l: Row[]) => l.reduce((s, p) => s + p.fare_paise, 0), share = Math.min(b.received_paise, Math.round(Math.max(0, b.received_paise) * sum(move) / sum(pax)));
      const n = await one(q, `insert into bookings(ref,yatra_id,category_id,station_id,source,contact_name,phone,address,city,state,status,link_group,created_by) values (app.next_ref($1,$2),$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14) returning id,ref`, [(await setting(q, 'booking_prefix')) || 'SSS', Number(y.start_date.slice(0, 4)), b.yatra_id, b.category_id, b.station_id, b.source, d.contact_name || move[0].full_name, d.phone || move[0].phone || b.phone, b.address, b.city, b.state, b.status, group, a.id]);
      for (const [i, p] of move.entries()) await q.query('update booking_passengers set booking_id=$2, seq=$3 where id=$1', [p.id, n.id, i + 1]); await q.query('update bookings set link_group=$2 where id=$1', [id, group]);
      if (share) for (const [bid, amt, why] of [[id, -share, `Moved to ${n.ref}`], [n.id, share, `Moved from ${b.ref}`]] as const) await q.query(`insert into booking_adjustments(booking_id,kind,amount_paise,reason,approved_by) values ($1,'split',$2,$3,$4)`, [bid, amt, why, a.id]); await q.query('select app.recalc_booking($1)', [n.id]); out = n; }
    else if (act === 'merge') { const o = await one(q, 'select * from bookings where ref=$1 for update', [d.ref], 'Booking to merge'); if (o.id === id || o.yatra_id !== b.yatra_id || o.category_id !== b.category_id || o.status === 'waiting_list' || b.status === 'waiting_list' || ['cancelled', 'completed'].includes(o.status)) throw bad('Bookings must be active, in the same yatra and in the same category'); let m = (await one(q, 'select max(seq) m from booking_passengers where booking_id=$1', [id])).m; for (const p of await q.query(`select id from booking_passengers where booking_id=$1 and status='active' order by seq`, [o.id])) await q.query('update booking_passengers set booking_id=$2, seq=$3 where id=$1', [p.id, id, ++m]);
      // Charges already raised on the old booking stay there; only the money left over moves across.
      const carry = o.received_paise - o.cancellation_paise; if (carry) for (const [bid, amt, why] of [[o.id, -carry, `Merged into ${b.ref}`], [id, carry, `Merged from ${o.ref}`]] as const) await q.query(`insert into booking_adjustments(booking_id,kind,amount_paise,reason,approved_by) values ($1,'merge',$2,$3,$4)`, [bid, amt, why, a.id]);
      if (o.discount_paise) { await q.query(`insert into booking_adjustments(booking_id,kind,amount_paise,reason,approved_by) values ($1,'discount',$2,$3,$4),($5,'discount',$6,$7,$4)`, [id, o.discount_paise, `Discount from ${o.ref}`, a.id, o.id, -o.discount_paise, `Discount moved to ${b.ref}`]); }
      await q.query('update bookings set merged_into=$2 where id=$1', [o.id, id]); await status(q, a, o.id, 'cancelled', `Merged into ${b.ref}`); await q.query('insert into booking_access(booking_id,profile_id,access) select $1,profile_id,\'family\' from booking_access where booking_id=$2 on conflict do nothing', [id, o.id]); await q.query('select app.recalc_booking($1)', [o.id]); }
    else if (act === 'link') { const p = await one(q, `select id, full_name from profiles where regexp_replace(coalesce(phone,''),'\\D','','g')=regexp_replace($1,'\\D','','g') and not is_staff`, [d.phone], 'Yatri account'); await q.query('insert into booking_access(booking_id,profile_id,access) values ($1,$2,$3) on conflict (booking_id,profile_id) do update set revoked_at=null', [id, p.id, d.access ?? 'owner']); out = p; }
    else if (act === 'unlink') await q.query('update booking_access set revoked_at=now() where booking_id=$1 and profile_id=$2', [id, d.profile_id]);
    else if (act === 'reissue-card') { await one(q, 'select 1 from booking_passengers where id=$1 and booking_id=$2', [d.passenger_id, id], 'Passenger'); await q.query('update passenger_qr_credentials set revoked_at=now() where passenger_id=$1 and revoked_at is null', [d.passenger_id]); await q.query('insert into passenger_qr_credentials(passenger_id,token) values ($1,$2)', [d.passenger_id, newToken()]); }
    else throw bad('Unknown action');
    await q.query('select app.recalc_booking($1)', [id]); await audit(q, a, `booking.${act}`, 'booking', id, d); return out;
  });
  emit('bookings', 'dashboard', 'allocations'); return res;
}

export async function editPassenger(db: Db, a: Actor, id: string, d: any) {
  need(a, 'passenger.edit'); const f: Row = z.object({ full_name: str.min(2), phone: str.nullable(), gender: z.enum(['male', 'female', 'other']), relation: str.nullable(), emergency_name: str.nullable(), emergency_phone: str.nullable(), needs_assistance: z.boolean(), diet: str, berth_pref: str, room_pref: str.nullable(), medical_note: str.nullable() }).partial().parse(d);
  if ('medical_note' in f) need(a, 'medical.edit'); const k = Object.keys(f); if (!k.length) return;
  await db.tx(async q => { const old = await one(q, `select ${k.join(',')}, booking_id from booking_passengers where id=$1`, [id], 'Passenger'); await q.query(`update booking_passengers set ${k.map((c, i) => `${c}=$${i + 2}`).join(',')} where id=$1`, [id, ...Object.values(f)]); await audit(q, a, 'passenger.edit', 'booking', old.booking_id, { passenger: id, fields: k }); }); emit('bookings');
}

export async function promote(db: Db, a: Actor, id: string, days = 5) {
  need(a, 'booking.approve'); await db.tx(async q => { const w = await one(q, `select * from waiting_list where id=$1 and status='waiting' for update`, [id], 'Waiting list entry'); await q.query('select app.claim_seats($1,$2,null)', [w.category_id, w.seats]); await q.query(`update waiting_list set status='promoted', pay_by=now()+make_interval(days=>$2) where id=$1`, [id, days]); await status(q, a, w.booking_id, 'awaiting_payment', `Promoted from waiting list #${w.number}`); await audit(q, a, 'waitlist.promote', 'booking', w.booking_id); }); emit('bookings', 'dashboard');
}

// ---------- money ----------
const post = async (q: Q, a: Actor | null, p: Row) => {
  const b = await one(q, 'select * from bookings where id=$1 for update', [p.booking_id]); await q.query('select app.recalc_booking($1)', [b.id]);
  const now = await one(q, 'select * from bookings where id=$1', [b.id]);
  await q.query('insert into receipts(receipt_no,payment_id,total_paise,received_paise,balance_paise) values (app.next_ref($1,$2),$3,$4,$5,$6)', [(await setting(q, 'receipt_prefix')) || 'RCP', Number(p.ref.split('-')[1]), p.id, now.net_paise, now.received_paise, now.balance_paise]);
  await ledger(q, p.yatra_id, `Receipt ${b.ref}`, 'payment', p.id, p.account_code, 'ADVANCE', p.amount_paise);
  if (b.status === 'awaiting_payment') { const m = await one(q, 'select min_advance_paise * (select count(*) from booking_passengers where booking_id=$2 and status=\'active\') need from yatras where id=$1', [b.yatra_id, b.id]); if (now.received_paise >= Math.min(m.need, now.net_paise)) await status(q, a, b.id, 'confirmed', 'Advance received'); } };
export async function recordPayment(db: Db, a: Actor, d: any) {
  need(a, 'payment.create'); const f = z.object({ booking_id: z.string().uuid(), amount_paise: z.number().int().positive('Enter an amount'), method: z.enum(['cash', 'upi', 'bank', 'cheque', 'other']), txn_ref: str.optional().nullable(), remarks: str.optional().nullable(), paid_at: str.optional() }).parse(d);
  if (f.method !== 'cash' && !f.txn_ref) throw bad('Enter the transaction or cheque number');
  const r = await db.tx(async q => { const b = await one(q, 'select b.*, y.start_date from bookings b join yatras y on y.id=b.yatra_id where b.id=$1 for update of b', [f.booking_id], 'Booking'); if (b.status === 'cancelled') throw bad('This booking is cancelled'); const pend = f.method === 'cheque';
    const p = await one(q, `insert into payments(ref,booking_id,yatra_id,amount_paise,method,status,txn_ref,account_code,paid_at,received_by,remarks) values (app.next_ref('PAY',$1),$2,$3,$4,$5,$6,$7,$8,coalesce($9::timestamptz,now()),$10,$11) returning *`, [Number(b.start_date.slice(0, 4)), b.id, b.yatra_id, f.amount_paise, f.method, pend ? 'pending' : 'verified', f.txn_ref || null, f.method === 'cash' ? 'CASH' : 'BANK', f.paid_at || null, a.id, f.remarks ?? null]);
    if (!pend) await post(q, a, p); await audit(q, a, 'payment.create', 'payment', p.id, { ref: p.ref, amount: f.amount_paise, booking: b.ref }); return { id: p.id, ref: p.ref, status: p.status }; });
  emit('payments', 'bookings', 'dashboard'); return r;
}
export async function decidePayment(db: Db, a: Actor, id: string, act: 'verify' | 'reject' | 'reverse', reason?: string) {
  need(a, act === 'reverse' ? 'payment.cancel' : 'payment.approve'); await db.tx(async q => { const p = await one(q, 'select * from payments where id=$1 for update', [id], 'Payment');
    if (act === 'reverse') { if (p.status !== 'verified') throw bad('Only verified payments can be reversed'); if (!reason) throw bad('Enter a reason'); await q.query(`update payments set status='reversed', reversal_reason=$2 where id=$1`, [id, reason]); await ledger(q, p.yatra_id, `Reversal ${p.ref}`, 'payment_reversal', id, 'ADVANCE', p.account_code, p.amount_paise); await q.query('select app.recalc_booking($1)', [p.booking_id]); }
    else { if (p.status !== 'pending') throw bad('This payment is already decided'); await q.query('update payments set status=$2 where id=$1', [id, act === 'verify' ? 'verified' : 'rejected']); if (act === 'verify') await post(q, a, p); }
    await audit(q, a, `payment.${act}`, 'payment', id, { ref: p.ref, reason }); }); emit('payments', 'bookings', 'dashboard');
}
export async function createOrder(db: Db, a: Actor, booking_id: string, amount: number) {
  return db.tx(async q => { await canSee(q, a, booking_id); const b = await one(q, 'select * from bookings where id=$1', [booking_id]); if (!Number.isInteger(amount) || amount <= 0 || amount > b.balance_paise) throw bad('Enter an amount up to the remaining balance'); if (['cancelled', 'waiting_list'].includes(b.status)) throw bad('This booking cannot be paid now'); return one(q, `insert into payment_attempts(order_ref,booking_id,profile_id,amount_paise) values ($1,$2,$3,$4) returning order_ref, amount_paise, status`, ['order_demo_' + crypto.randomBytes(9).toString('hex'), booking_id, a.id, amount]); });
}
/** Gateway callback (simulated). Safe to deliver any number of times: one event id, one collection. */
export async function webhook(db: Db, e: { event_id: string; order_ref: string; outcome: string }) {
  if (!['success', 'failed', 'pending', 'cancelled'].includes(e.outcome) || !e.event_id) throw bad('Unknown payment result');
  const r = await db.tx(async q => { const ev = await one(q, `insert into payment_webhooks(event_id,order_ref,outcome) values ($1,$2,$3) on conflict (event_id) do update set deliveries=payment_webhooks.deliveries+1 returning deliveries`, [e.event_id, e.order_ref, e.outcome]);
    const o = await one(q, 'select * from payment_attempts where order_ref=$1 for update', [e.order_ref], 'Payment order'); if (ev.deliveries > 1 || o.status === 'success') return { duplicate: true, status: o.status, payment_id: o.payment_id };
    if (e.outcome !== 'success') { await q.query('update payment_attempts set status=$2 where id=$1', [o.id, e.outcome]); return { duplicate: false, status: e.outcome }; }
    const b = await one(q, 'select b.*, y.start_date from bookings b join yatras y on y.id=b.yatra_id where b.id=$1', [o.booking_id]);
    const p = await one(q, `insert into payments(ref,booking_id,yatra_id,amount_paise,method,status,txn_ref,account_code,remarks) values (app.next_ref('PAY',$1),$2,$3,$4,'online','verified',$5,'ONLINE','Simulated online payment') returning *`, [Number(b.start_date.slice(0, 4)), b.id, b.yatra_id, o.amount_paise, o.order_ref]);
    await post(q, null, p); await q.query(`update payment_attempts set status='success', payment_id=$2 where id=$1`, [o.id, p.id]); await audit(q, null, 'payment.online', 'payment', p.id, { ref: p.ref }); return { duplicate: false, status: 'success', payment_id: p.id }; });
  emit('payments', 'bookings', 'dashboard'); return r;
}
export async function requestRefund(db: Db, a: Actor, d: any) {
  need(a, 'refund.create'); const r = await db.tx(async q => { const b = await one(q, 'select b.*, y.start_date from bookings b join yatras y on y.id=b.yatra_id where b.id=$1 for update of b', [d.booking_id], 'Booking'); const open = (await one(q, `select coalesce(sum(amount_paise),0) n from refunds where booking_id=$1 and status in ('requested','approved')`, [b.id])).n, max = Math.max(0, -b.balance_paise) - open;
    if (!Number.isInteger(d.amount_paise) || d.amount_paise <= 0 || d.amount_paise > max) throw bad(`Refund can be at most ₹${max / 100}. Only money above the booking amount can be refunded.`); return one(q, `insert into refunds(ref,booking_id,yatra_id,amount_paise,reason) values (app.next_ref('RFD',$1),$2,$3,$4,$5) returning id, ref`, [Number(b.start_date.slice(0, 4)), b.id, b.yatra_id, d.amount_paise, d.reason || 'Refund']); }); emit('payments'); return r;
}
export async function decideRefund(db: Db, a: Actor, id: string, act: 'approve' | 'reject' | 'pay', method = 'bank') {
  need(a, act === 'pay' ? 'refund.refund' : 'refund.approve'); await db.tx(async q => { const r = await one(q, 'select * from refunds where id=$1 for update', [id], 'Refund'); if (r.status !== (act === 'pay' ? 'approved' : 'requested')) throw bad(`This refund is already ${r.status}`);
    if (act !== 'pay') await q.query('update refunds set status=$2, approved_by=$3 where id=$1', [id, act === 'approve' ? 'approved' : 'rejected', a.id]);
    else { const b = await one(q, 'select balance_paise from bookings where id=$1 for update', [r.booking_id]); if (-b.balance_paise < r.amount_paise) throw bad('The booking no longer has this much extra money'); await q.query(`update refunds set status='paid', method=$2, paid_at=now() where id=$1`, [id, method]); await ledger(q, r.yatra_id, `Refund ${r.ref}`, 'refund', id, 'ADVANCE', method === 'cash' ? 'CASH' : 'BANK', r.amount_paise); await q.query('select app.recalc_booking($1)', [r.booking_id]); }
    await audit(q, a, `refund.${act}`, 'refund', id, { ref: r.ref, amount: r.amount_paise }); }); emit('payments', 'bookings', 'dashboard');
}
export async function decideExpense(db: Db, a: Actor, id: string, ok: boolean) {
  need(a, 'expense.approve'); await db.tx(async q => { const e = await one(q, 'select * from expenses where id=$1 for update', [id], 'Expense'); if (e.status !== 'pending') throw bad('Already decided'); if (e.submitted_by === a.id && !a.roles.includes('super_admin')) throw bad('Someone else must approve your own expense'); await q.query('update expenses set status=$2, approved_by=$3, paid=$4 where id=$1', [id, ok ? 'approved' : 'rejected', a.id, ok]); if (ok) await ledger(q, e.yatra_id, e.description || e.category, 'expense', id, 'EXPENSE', e.method === 'cash' ? 'CASH' : 'BANK', e.amount_paise); await audit(q, a, ok ? 'expense.approve' : 'expense.reject', 'expense', id, { ref: e.ref }); }); emit('expenses', 'dashboard');
}
export async function payVendor(db: Db, a: Actor, d: any) {
  need(a, 'vendor.edit'); if (!Number.isInteger(d.amount_paise) || d.amount_paise <= 0) throw bad('Enter an amount'); await db.tx(async q => { const v = await one(q, 'select * from vendors where id=$1', [d.vendor_id], 'Vendor'), p = await one(q, `insert into vendor_payments(vendor_id,yatra_id,amount_paise,kind,method,remarks,created_by) values ($1,$2,$3,$4,$5,$6,$7) returning id`, [v.id, v.yatra_id, d.amount_paise, d.kind ?? 'part', d.method ?? 'bank', d.remarks ?? null, a.id]); await ledger(q, v.yatra_id, `Vendor ${v.name}`, 'vendor_payment', p.id, 'PAYABLE', d.method === 'cash' ? 'CASH' : 'BANK', d.amount_paise); await audit(q, a, 'vendor.pay', 'vendor', v.id, { amount: d.amount_paise }); }); emit('expenses');
}
