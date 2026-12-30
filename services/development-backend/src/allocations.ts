import crypto from 'node:crypto';
import type { Db, Q, Row } from './db.ts';
import { insertMany } from './db.ts';
import { allocateBuses, allocateRooms, allocateTrain, type Pax } from './allocate.ts';
import { type Actor, audit, bad, emit, need, one } from './core.ts';
import { setting } from './bookings.ts';

export type Kind = 'train' | 'hotel' | 'bus';
const TABLE = { train: 'train_allocations', hotel: 'room_allocations', bus: 'bus_allocations' } as const, COLS = { train: 'berth_id,passenger_id,locked', hotel: 'stay_id,room_id,passenger_id,locked,checked_in_at,checked_out_at', bus: 'stay_id,trip_id,seat_no,passenger_id,locked' } as const;
const PERM = { train: 'railway', hotel: 'hotel', bus: 'bus' } as const;
const ELIGIBLE = `p.status='active' and b.status in ('confirmed','awaiting_payment','partially_cancelled')`;
const kindOk = (k: string): Kind => { if (!(k in TABLE)) throw bad('Unknown allocation type'); return k as Kind; };
const loadPax = async (q: Q, y: string): Promise<Pax[]> => (await q.query(`select p.id, p.booking_id booking, b.category_id category, p.age, p.senior, p.needs_assistance or p.medical_note is not null assist, p.berth_pref pref from booking_passengers p join bookings b on b.id=p.booking_id where p.yatra_id=$1 and ${ELIGIBLE} order by p.id`, [y])) as any;
const versions = async (q: Q, y: string, k: Kind) => { const r = await q.query(`select * from allocation_versions where yatra_id=$1 and kind=$2 and status in ('published','draft')`, [y, k]); return { published: r.find(v => v.status === 'published'), draft: r.find(v => v.status === 'draft') }; };
const newDraft = (q: Q, y: string, k: Kind, note: string, a: Actor) => one(q, `insert into allocation_versions(yatra_id,kind,version,status,note,created_by) values ($1,$2,(select coalesce(max(version),0)+1 from allocation_versions where yatra_id=$1 and kind=$2),'draft',$3,$4) returning *`, [y, k, note, a.id]);
async function dropDraft(q: Q, y: string, k: Kind) { const { draft } = await versions(q, y, k); if (draft) { await q.query(`delete from ${TABLE[k]} where version_id=$1`, [draft.id]); await q.query(`update allocation_versions set status='discarded' where id=$1`, [draft.id]); } }

/** keep: 'locked' re-plans everyone except locked seats; 'valid' moves only people whose place no longer exists. */
export async function autoAllocate(db: Db, a: Actor, y: string, kind: string, keep: 'locked' | 'valid' = 'locked', note = 'Automatic allocation') {
  const k = kindOk(kind); need(a, `${PERM[k]}.assign`); const t0 = Date.now();
  const out = await db.tx(async q => {
    await q.query('select 1 from yatras where id=$1 for update', [y]); const v = await versions(q, y, k), base = v.draft ?? v.published, pax = await loadPax(q, y), ids = new Set(pax.map(p => p.id));
    const old = base ? await q.query(`select * from ${TABLE[k]} where version_id=$1`, [base.id]) : [], stick = old.filter(o => ids.has(o.passenger_id) && (keep === 'valid' || o.locked)); const wasLocked = new Set(old.filter(o => o.locked).map(o => o.passenger_id + (o.stay_id ?? '')));
    const pubRows = v.published ? await q.query(`select * from ${TABLE[k]} where version_id=$1`, [v.published.id]) : [];
    if (v.draft) await dropDraft(q, y, k); const draft = await newDraft(q, y, k, note, a); let rows: Row[] = []; const report: any = { allocated: 0, unallocated: [], unmet: [], separated: [] }; const add = (r: any) => { report.allocated += r.allocated; for (const f of ['unallocated', 'unmet', 'separated']) report[f].push(...r[f]); };
    if (k === 'train') {
      const cat = new Map(pax.map(p => [p.id, p.category])), berths = (await q.query(`select b.id, c.id coach, c.seq "coachSeq", c.category_id category, b.bay, b.number, b.type from berths b join coaches c on c.id=b.coach_id join trains t on t.id=c.train_id where t.yatra_id=$1 and c.confirmed and b.state in ('available','assistance') order by c.seq,b.number`, [y])) as any[], ok = new Map(berths.map(b => [b.id, b]));
      const w = { family: Number(await setting(q, 'alloc_family') ?? 10), lower: Number(await setting(q, 'alloc_lower') ?? 8), preference: Number(await setting(q, 'alloc_preference') ?? 3) };
      const r = allocateTrain(pax, berths, new Map(stick.filter(s => ok.get(s.berth_id)?.category === cat.get(s.passenger_id)).map(s => [s.passenger_id, s.berth_id])), w); add(r.report); rows = [...r.result].map(([p, b]) => ({ version_id: draft.id, berth_id: b, passenger_id: p, locked: wasLocked.has(p) }));
    } else for (const s of await q.query('select * from yatra_destinations where yatra_id=$1 order by seq', [y])) {
      if (k === 'bus' && !s.bus_provided) continue; const mine = stick.filter(x => x.stay_id === s.id);
      if (k === 'hotel') { const rooms = (await q.query(`select r.id, r.hotel_id hotel, r.floor, r.capacity, h.has_lift lift, h.accessible from hotel_rooms r join hotels h on h.id=r.hotel_id where h.stay_id=$1 and r.available order by h.name, r.number`, [s.id])) as any[]; if (!rooms.length) continue; const ok = new Set(rooms.map(r => r.id)), info = new Map(mine.map(m => [m.passenger_id, m])); const r = allocateRooms(pax, rooms, new Map(mine.filter(m => ok.has(m.room_id)).map(m => [m.passenger_id, m.room_id])), (await setting(q, 'room_sharing')) !== false); add(r.report); for (const [p, room] of r.result) rows.push({ version_id: draft.id, stay_id: s.id, room_id: room, passenger_id: p, locked: wasLocked.has(p + s.id), checked_in_at: info.get(p)?.room_id === room ? info.get(p)!.checked_in_at : null }); }
      else { const trips = (await q.query(`select t.id, b.seats, b.number "order" from bus_trips t join buses b on b.id=t.bus_id where t.stay_id=$1 and b.status='active' order by b.number`, [s.id])) as any[], seats = new Map(trips.map(t => [t.id, t.seats])); if (!trips.length) continue; const r = allocateBuses(pax, trips, new Map(mine.filter(m => m.seat_no <= (seats.get(m.trip_id) ?? 0)).map(m => [m.passenger_id, { trip: m.trip_id, seat: m.seat_no }]))); add(r.report); for (const [p, x] of r.result) rows.push({ version_id: draft.id, stay_id: s.id, trip_id: x.trip, seat_no: x.seat, passenger_id: p, locked: wasLocked.has(p + s.id) }); }
    }
    await insertMany(q, TABLE[k], rows.map(r => ({ id: crypto.randomUUID(), ...r })));
    const place = (r: Row) => `${r.berth_id ?? r.room_id ?? r.trip_id + r.seat_no}`, now = new Map(rows.map(r => [r.passenger_id + (r.stay_id ?? ''), place(r)])), moved = pubRows.filter(r => now.get(r.passenger_id + (r.stay_id ?? '')) !== place(r)).map(r => r.passenger_id);
    Object.assign(report, { eligible: pax.length, moved: [...new Set(moved)], ms: Date.now() - t0 }); await q.query('update allocation_versions set report=$2 where id=$1', [draft.id, JSON.stringify(report)]); await audit(q, a, `${PERM[k]}.auto_allocate`, 'allocation', draft.id, { allocated: report.allocated, unallocated: report.unallocated.length }); return { id: draft.id, version: draft.version };
  });
  emit('allocations'); return out;
}

async function ensureDraft(q: Q, a: Actor, y: string, k: Kind) {
  await q.query('select 1 from yatras where id=$1 for update', [y]); const v = await versions(q, y, k); if (v.draft) return v.draft; const d = await newDraft(q, y, k, 'Manual changes', a);
  if (v.published) { await q.query('update allocation_versions set report=$2 where id=$1', [d.id, JSON.stringify({ ...v.published.report, moved: [] })]); await q.query(`insert into ${TABLE[k]}(version_id,${COLS[k]}) select $1,${COLS[k].split(',').map(c => 'a.' + c).join(',')} from ${TABLE[k]} a ${k === 'train' ? "join berths b on b.id=a.berth_id join coaches c on c.id=b.coach_id" : k === 'bus' ? 'join bus_trips t on t.id=a.trip_id join buses b on b.id=t.bus_id' : ''} where a.version_id=$2 ${k === 'train' ? "and c.confirmed and b.state in ('available','assistance')" : k === 'bus' ? 'and a.seat_no<=b.seats' : ''}`, [d.id, v.published.id]); }
  return d;
}
/** Manual move. If the target berth or seat is taken, the two passengers swap. */
export async function move(db: Db, a: Actor, y: string, kind: string, d: { passenger_id: string; berth_id?: string; room_id?: string; trip_id?: string; seat_no?: number; stay_id?: string; action?: 'assign' | 'unassign' | 'lock' | 'unlock' }) {
  const k = kindOk(kind); need(a, `${PERM[k]}.assign`); const T = TABLE[k];
  const r = await db.tx(async q => {
    const v = await ensureDraft(q, a, y, k), p = await one(q, `select p.id from booking_passengers p join bookings b on b.id=p.booking_id where p.id=$1 and p.yatra_id=$2 and ${ELIGIBLE}`, [d.passenger_id, y], 'Eligible passenger'); if (k !== 'train' && !d.stay_id) throw bad('Choose a destination');
    const sel = (id: string) => q.query(`select * from ${T} where version_id=$1 and passenger_id=$2 ${k === 'train' ? '' : 'and stay_id=$3'}`, k === 'train' ? [v.id, id] : [v.id, id, d.stay_id]).then(r => r[0]); const cur = await sel(p.id), act = d.action ?? 'assign';
    let other: Row | undefined; if (act === 'assign' && k === 'train') other = (await q.query(`select * from ${T} where version_id=$1 and berth_id=$2`, [v.id, d.berth_id]))[0]; if (act === 'assign' && k === 'bus') other = (await q.query(`select * from ${T} where version_id=$1 and trip_id=$2 and seat_no=$3`, [v.id, d.trip_id, d.seat_no]))[0];
    await q.query('insert into allocation_edits(version_id,before,note) values ($1,$2,$3)', [v.id, JSON.stringify({ passengers: [p.id, ...(other ? [other.passenger_id] : [])], stay_id: d.stay_id ?? null, rows: [cur, other].filter(Boolean) }), act]);
    if (act === 'lock' || act === 'unlock') { if (!cur) throw bad('Passenger has no place to lock'); await q.query(`update ${T} set locked=$2 where id=$1`, [cur.id, act === 'lock']); return; }
    if ([cur, other].some(x => x?.locked)) throw bad('This place is locked. Unlock it first.'); if (other?.passenger_id === p.id) return;
    if (cur) await q.query(`delete from ${T} where id=$1`, [cur.id]); if (other) await q.query(`delete from ${T} where id=$1`, [other.id]); if (act === 'unassign') return;
    const put = (id: string, t: Row) => k === 'train' ? q.query(`insert into ${T}(version_id,passenger_id,berth_id) values ($1,$2,$3)`, [v.id, id, t.berth_id]) : k === 'hotel' ? q.query(`insert into ${T}(version_id,passenger_id,stay_id,room_id) select $1,$2,$3,r.id from hotel_rooms r join hotels h on h.id=r.hotel_id and h.stay_id=$3 where r.id=$4 returning 1`, [v.id, id, d.stay_id, t.room_id]).then(r => { if (!r.length) throw bad('Room is at another destination'); }) : q.query(`insert into ${T}(version_id,passenger_id,stay_id,trip_id,seat_no) values ($1,$2,$3,$4,$5)`, [v.id, id, d.stay_id, t.trip_id, t.seat_no]);
    await put(p.id, d); if (other && cur) await put(other.passenger_id, cur); await audit(q, a, `${PERM[k]}.move`, 'allocation', v.id, d);
  });
  emit('allocations'); return r;
}
export async function undo(db: Db, a: Actor, y: string, kind: string) {
  const k = kindOk(kind); need(a, `${PERM[k]}.assign`); await db.tx(async q => { const { draft } = await versions(q, y, k), e = draft && (await q.query('delete from allocation_edits where id=(select max(id) from allocation_edits where version_id=$1) returning before', [draft.id]))[0]?.before; if (!e) throw bad('Nothing to undo'); await q.query(`delete from ${TABLE[k]} where version_id=$1 and passenger_id=any($2::uuid[]) ${e.stay_id ? 'and stay_id=$3' : ''}`, e.stay_id ? [draft!.id, e.passengers, e.stay_id] : [draft!.id, e.passengers]); for (const r of e.rows) await insertMany(q, TABLE[k], [r]); }); emit('allocations');
}
export async function finish(db: Db, a: Actor, y: string, kind: string, act: 'publish' | 'discard' | 'rollback', version?: string) {
  const k = kindOk(kind); need(a, act === 'discard' ? `${PERM[k]}.assign` : `${PERM[k]}.publish`);
  const r = await db.tx(async q => { await q.query('select 1 from yatras where id=$1 for update', [y]); const v = await versions(q, y, k); if (act === 'discard') { await dropDraft(q, y, k); return { moved: [] }; }
    const target = act === 'publish' ? v.draft : (await q.query(`select * from allocation_versions where id=$1 and yatra_id=$2 and kind=$3 and status='superseded'`, [version, y, k]))[0]; if (!target) throw bad(act === 'publish' ? 'There is no draft to publish' : 'Choose an earlier published version');
    const broken = k === 'train' ? `select count(*)::int n from train_allocations a join berths b on b.id=a.berth_id join coaches c on c.id=b.coach_id join booking_passengers p on p.id=a.passenger_id where a.version_id=$1 and (not c.confirmed or b.state in ('blocked','reserved','volunteer') or p.status<>'active')` : k === 'bus' ? `select count(*)::int n from bus_allocations a join bus_trips t on t.id=a.trip_id join buses b on b.id=t.bus_id join booking_passengers p on p.id=a.passenger_id where a.version_id=$1 and (a.seat_no>b.seats or p.status<>'active')` : `select count(*)::int n from room_allocations a join hotel_rooms r on r.id=a.room_id join booking_passengers p on p.id=a.passenger_id where a.version_id=$1 and (not r.available or p.status<>'active')`;
    const n = (await one(q, broken, [target.id])).n; if (n) throw bad(`${n} place(s) in this version are no longer valid. Run automatic allocation again.`, 'STALE_VERSION');
    if (v.published) await q.query(`update allocation_versions set status='superseded' where id=$1`, [v.published.id]); await q.query(`update allocation_versions set status='published', published_at=now(), published_by=$2 where id=$1`, [target.id, a.id]); await audit(q, a, `allocation.${act}`, 'allocation', target.id, { kind: k, version: target.version }); return { moved: target.report?.moved ?? [], version: target.version }; });
  emit('allocations', 'cards', 'dashboard'); return r;
}

/** Railway confirmed fewer coaches than requested. Nobody is cancelled: the result is a proposal for management. */
export async function setCoaches(db: Db, a: Actor, y: string, confirmed: number | null) {
  need(a, 'railway.edit'); const impact = await db.tx(async q => {
    const cs = await q.query(`select c.* from coaches c join trains t on t.id=c.train_id where t.yatra_id=$1 order by c.seq`, [y]); const drop = confirmed === null ? 0 : cs.length - confirmed; if (drop < 0 || (confirmed !== null && confirmed < 1)) throw bad(`Enter a number from 1 to ${cs.length}`);
    // Remove coaches in proportion to category size, always the last coach of a category first.
    const groups = Object.values(Object.groupBy(cs, c => c.category_id)) as Row[][], left = groups.map(g => [...g]), off = new Set<string>(); for (let i = 0; i < drop; i++) { const g = left.map((l, j) => ({ l, r: l.length / groups[j].length })).filter(x => x.l.length > 1 || left.every(l => l.length <= 1)).sort((a, b) => b.r - a.r || b.l.length - a.l.length)[0]; off.add(g.l.pop()!.id); }
    await q.query('update coaches set confirmed = not (id = any($2::uuid[])) where train_id in (select id from trains where yatra_id=$1)', [y, [...off]]);
    await q.query(`update travel_categories c set confirmed_capacity = coalesce((select count(*) from berths b join coaches k on k.id=b.coach_id where k.category_id=c.id and k.confirmed and b.state in ('available','assistance')),0) where yatra_id=$1`, [y]); await audit(q, a, 'railway.coaches', 'yatra', y, { confirmed: cs.length - drop, of: cs.length });
    return q.query(`select c.name category, c.confirmed_capacity capacity, app.seats_taken(c.id) passengers, greatest(0, app.seats_taken(c.id)-c.confirmed_capacity) shortage from travel_categories c where yatra_id=$1 order by code desc`, [y]); });
  await autoAllocate(db, a, y, 'train', 'valid', confirmed === null ? 'All coaches restored' : `Coaches reduced to ${confirmed}`); emit('dashboard'); return { impact };
}
export async function replaceBus(db: Db, a: Actor, y: string, d: { bus_id: string; seats: number; registration: string }) {
  need(a, 'bus.edit'); if (!(d.seats >= 1 && d.seats <= 70) || !d.registration) throw bad('Enter seats (1 to 70) and the registration number');
  const affected = await db.tx(async q => { const o = await one(q, `select * from buses where id=$1 and yatra_id=$2 and status<>'replaced' for update`, [d.bus_id, y], 'Bus'); await q.query(`update buses set status='replaced' where id=$1`, [o.id]); const n = await one(q, `insert into buses(yatra_id,number,registration,seats,category,driver_name,driver_phone,vendor_id) values ($1,$2,$3,$4,$5,$6,$7,$8) returning id`, [y, o.number, d.registration, d.seats, o.category, o.driver_name, o.driver_phone, o.vendor_id]); await q.query('update buses set replaced_by=$2 where id=$1', [o.id, n.id]); await q.query('update bus_trips set bus_id=$2 where bus_id=$1', [o.id, n.id]); await audit(q, a, 'bus.replace', 'bus', o.id, { number: o.number, from: o.seats, to: d.seats }); return q.query(`select distinct p.id, p.full_name, p.yatri_no, a.seat_no from bus_allocations a join allocation_versions v on v.id=a.version_id and v.status='published' join bus_trips t on t.id=a.trip_id join booking_passengers p on p.id=a.passenger_id where t.bus_id=$1 and a.seat_no>$2 order by p.yatri_no`, [n.id, d.seats]); });
  await autoAllocate(db, a, y, 'bus', 'valid', `Bus replaced with ${d.seats} seats`); return { affected };
}
export async function report(q: Q, a: Actor, y: string, kind: string) {
  const k = kindOk(kind); need(a, `${PERM[k]}.view`); const v = await versions(q, y, k), shown = v.draft ?? v.published, base = shown?.report ?? {};
  // Counts are taken from the actual places, so manual moves are always included.
  const T = TABLE[k], spot = { train: 'berth_id::text', hotel: 'room_id::text', bus: "trip_id::text||':'||seat_no" }[k], stay = k === 'train' ? 'null::uuid' : 'stay_id';
  const placed = shown ? (await one(q, `select count(*)::int n from ${T} where version_id=$1`, [shown.id])).n : 0;
  const need_ = k === 'train' ? 'select null::uuid stay_id' : k === 'hotel' ? 'select distinct h.stay_id from hotels h join yatra_destinations d on d.id=h.stay_id where d.yatra_id=$1' : 'select distinct t.stay_id from bus_trips t join yatra_destinations d on d.id=t.stay_id where d.yatra_id=$1 and d.bus_provided';
  const without = shown ? await q.query(`select distinct p.id from booking_passengers p join bookings b on b.id=p.booking_id cross join (${need_}) s where p.yatra_id=$1 and ${ELIGIBLE} and not exists (select 1 from ${T} a where a.version_id=$2 and a.passenger_id=p.id ${k === 'train' ? '' : 'and a.stay_id=s.stay_id'})`, [y, shown.id]) : [];
  const moves = v.draft ? await q.query(`select distinct passenger_id id from (select passenger_id, ${stay} st, ${spot} w from ${T} where version_id=$1 except select passenger_id, ${stay}, ${spot} from ${T} where version_id=$2) x`, [v.draft.id, v.published?.id ?? null]) : [];
  const why = new Map((base.unallocated ?? []).map((x: Row) => [x.passenger, x.reason])), r: Row = { ...base, allocated: placed, moved: moves.map(m => m.id), unallocated: without.map(w => ({ passenger: w.id, reason: why.get(w.id) ?? 'Place removed or not yet given' })) }; const ids = [...new Set([...(r.unallocated ?? []), ...(r.unmet ?? [])].map((x: Row) => x.passenger).concat(r.moved ?? []))], names = new Map((await q.query('select p.id, p.full_name, p.yatri_seq, p.yatri_no, p.age, b.ref from booking_passengers p join bookings b on b.id=p.booking_id where p.id=any($1::uuid[])', [ids])).map(p => [p.id, p])), refs = new Map((await q.query('select id, ref, contact_name from bookings where id=any($1::uuid[])', [(r.separated ?? []).map((s: Row) => s.booking)])).map(b => [b.id, b]));
  return { published: v.published && { id: v.published.id, version: v.published.version, at: v.published.published_at, note: v.published.note }, draft: v.draft && { id: v.draft.id, version: v.draft.version, note: v.draft.note }, edits: v.draft ? (await one(q, 'select count(*)::int n from allocation_edits where version_id=$1', [v.draft.id])).n : 0, allocated: r.allocated ?? 0, eligible: r.eligible, unallocated: (r.unallocated ?? []).map((x: Row) => ({ ...names.get(x.passenger), reason: x.reason })), unmet: (r.unmet ?? []).map((x: Row) => ({ ...names.get(x.passenger), reason: x.reason })), separated: (r.separated ?? []).map((x: Row) => ({ ...refs.get(x.booking), reason: x.reason })), moved: (r.moved ?? []).map((id: string) => names.get(id)).filter(Boolean),
    history: await q.query(`select v.id, v.version, v.status, v.note, v.published_at, p.full_name by_name from allocation_versions v left join profiles p on p.id=v.published_by where v.yatra_id=$1 and v.kind=$2 and v.status in ('published','superseded') order by version desc`, [y, k]) };
}
