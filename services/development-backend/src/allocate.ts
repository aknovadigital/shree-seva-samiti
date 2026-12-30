/** Deterministic allocation engines. Pure functions: same input, same result. No database access. */
export interface Pax { id: string; booking: string; category: string; age: number; senior: boolean; assist: boolean; pref: string; name?: string }
export interface Berth { id: string; coach: string; coachSeq: number; category: string; bay: number; number: number; type: string }
export interface Weights { family: number; lower: number; preference: number }
export interface Report { allocated: number; unallocated: { passenger: string; reason: string }[]; unmet: { passenger: string; reason: string }[]; separated: { booking: string; reason: string }[] }
export const defaultWeights: Weights = { family: 10, lower: 8, preference: 3 };

const LOWER = new Set(['LB', 'SL']);
const prefTypes: Record<string, string[]> = { lower: ['LB', 'SL'], middle: ['MB', 'SM'], upper: ['UB', 'SU'], side_lower: ['SL'], side_upper: ['SU'], any: [] };
const needsLower = (p: Pax) => p.senior || p.assist;
const groupBy = <T,>(xs: T[], k: (x: T) => string) => { const m = new Map<string, T[]>(); for (const x of xs) { const a = m.get(k(x)); a ? a.push(x) : m.set(k(x), [x]); } return m; };
/** Largest families first, then those needing help; booking id breaks ties so output is stable. */
const families = (pax: Pax[]) => [...groupBy(pax, p => p.booking).entries()].sort((a, b) => b[1].length - a[1].length || b[1].filter(needsLower).length - a[1].filter(needsLower).length || (a[0] < b[0] ? -1 : 1));

function seat(members: Pax[], berths: Berth[], w: Weights) {
  const free = [...berths], pairs: [Pax, Berth][] = []; let cost = 0;
  const order = [...members].sort((a, b) => Number(needsLower(b)) - Number(needsLower(a)) || Number(b.pref !== 'any') - Number(a.pref !== 'any') || b.age - a.age);
  for (const p of order) {
    const score = (b: Berth) => (needsLower(p) ? (LOWER.has(b.type) ? 0 : w.lower * (['UB', 'SU'].includes(b.type) ? 1.5 : 1)) : LOWER.has(b.type) ? 0.5 : 0) + (p.pref !== 'any' && !prefTypes[p.pref]?.includes(b.type) ? w.preference : 0);
    let bi = 0, bs = Infinity;
    free.forEach((b, i) => { const s = score(b); if (s < bs) { bs = s; bi = i; } });
    pairs.push([p, free.splice(bi, 1)[0]]); cost += bs;
  }
  const bays = pairs.map(x => x[1].bay);
  return { pairs, cost: cost + w.family * (Math.max(...bays) - Math.min(...bays)) / Math.max(1, members.length / 6) };
}

export function allocateTrain(pax: Pax[], berths: Berth[], locked: Map<string, string>, w: Weights = defaultWeights) {
  const result = new Map(locked), report: Report = { allocated: 0, unallocated: [], unmet: [], separated: [] };
  const byId = new Map(berths.map(b => [b.id, b])), taken = new Set(locked.values());
  const coaches = new Map([...groupBy(berths.filter(b => !taken.has(b.id)), b => b.coach)].map(([k, v]) => [k, v.sort((a, b) => a.number - b.number)]));
  const place = (pairs: [Pax, Berth][]) => { for (const [p, b] of pairs) { result.set(p.id, b.id); const l = coaches.get(b.coach)!; l.splice(l.indexOf(b), 1); } };
  const best = (m: Pax[]) => {
    let win: ReturnType<typeof seat> | null = null;
    for (const list of coaches.values()) {
      if (!list.length || list[0].category !== m[0].category || list.length < m.length) continue;
      for (const start of new Set(list.map(b => b.bay))) {
        const from = list.filter(b => b.bay >= start); if (from.length < m.length) break;
        const lastBay = from[m.length - 1].bay;
        for (const extra of [0, 1]) {
          const c = seat(m, from.filter(b => b.bay <= lastBay + extra), w); c.cost += list[0].coachSeq * 0.01 + start * 0.001;
          if (!win || c.cost < win.cost) win = c;
        }
      }
    }
    return win;
  };
  for (const [booking, all] of families(pax)) {
    let rest = all.filter(p => !result.has(p.id)); if (!rest.length) continue;
    const whole = best(rest);
    if (whole) { place(whole.pairs); continue; }
    // Split only when no single coach fits; keep guardians with minors in the first (largest) group.
    rest.sort((a, b) => a.age - b.age); rest = [...rest.filter(p => p.age < 18), ...rest.filter(p => p.age >= 18).reverse()];
    let placed = 0;
    while (rest.length) {
      const room = Math.max(0, ...[...coaches.values()].filter(l => l[0]?.category === rest[0].category).map(l => l.length));
      if (!room) break;
      const part = rest.splice(0, Math.min(room, rest.length)); place(best(part)!.pairs); placed += part.length;
    }
    if (placed) report.separated.push({ booking, reason: rest.length ? `Only ${placed} of ${all.length} members could be seated` : 'No single coach had enough free berths' });
    for (const p of rest) report.unallocated.push({ passenger: p.id, reason: 'No confirmed berth left in this travel category' });
  }
  for (const p of pax) { const b = byId.get(result.get(p.id) ?? ''); if (!b) continue; report.allocated++;
    if (needsLower(p) && !LOWER.has(b.type)) report.unmet.push({ passenger: p.id, reason: `${p.assist ? 'Needs assistance' : 'Senior citizen'}: lower berth not available (got ${b.type})` });
    else if (p.pref !== 'any' && !prefTypes[p.pref]?.includes(b.type)) report.unmet.push({ passenger: p.id, reason: `Asked for ${p.pref.replace('_', ' ')} berth, got ${b.type}` }); }
  return { result, report };
}

export interface Room { id: string; hotel: string; floor: number; capacity: number; lift: boolean; accessible: boolean }
export function allocateRooms(pax: Pax[], rooms: Room[], locked: Map<string, string>, allowSharing = true) {
  const result = new Map(locked), report: Report = { allocated: 0, unallocated: [], unmet: [], separated: [] };
  const left = new Map(rooms.map(r => [r.id, r.capacity])), rm = new Map(rooms.map(r => [r.id, r]));
  for (const id of locked.values()) left.set(id, (left.get(id) ?? 0) - 1);
  const hotels = [...groupBy(rooms, r => r.hotel).entries()];
  const waiting: [string, Pax[]][] = [];
  for (const [booking, all] of families(pax)) {
    const m = all.filter(p => !result.has(p.id)); if (!m.length) continue;
    const care = m.some(needsLower); let win: { cost: number; rooms: Room[] } | null = null;
    for (const [, list] of hotels) {
      const empty = list.filter(r => left.get(r.id) === r.capacity); let need = m.length; const pick: Room[] = [];
      while (need > 0) {
        const c = empty.filter(r => !pick.includes(r)); if (!c.length) break;
        const cost = (r: Room) => (r.capacity >= need ? (r.capacity - need) * 4 : 20 - r.capacity) + (pick.length ? Math.abs(pick[0].floor - r.floor) * 2 : 0) + (care && r.floor > 0 ? (r.lift ? 1 : 5) + r.floor * .3 : 0) + (!care && r.floor === 0 ? 3 : 0);
        const r = c.reduce((a, b) => cost(b) < cost(a) ? b : a); pick.push(r); need -= r.capacity;
      }
      if (need > 0) continue;
      const cost = pick.length * 3 - need * 4 + (care ? pick.reduce((s, r) => s + (r.floor > 0 && !r.lift ? 5 : 0), 0) : 0);
      if (!win || cost < win.cost) win = { cost, rooms: pick };
    }
    if (!win) { waiting.push([booking, m]); continue; }
    // Oldest and youngest first, so children share with an adult rather than sitting alone in the last room.
    const order = [...m].sort((a, b) => b.age - a.age), mixed: Pax[] = []; while (order.length) { mixed.push(order.shift()!); if (order.length) mixed.push(order.pop()!); }
    let i = 0; for (const r of win.rooms) while (left.get(r.id)! > 0 && i < mixed.length) { result.set(mixed[i++].id, r.id); left.set(r.id, left.get(r.id)! - 1); }
  }
  for (const [booking, m] of waiting) {
    const used = new Set<string>();
    for (const p of m) { const r = allowSharing ? rooms.find(r => used.has(r.id) && left.get(r.id)! > 0) ?? rooms.find(r => left.get(r.id)! > 0) : undefined;
      if (!r) { report.unallocated.push({ passenger: p.id, reason: allowSharing ? 'No bed left at this destination' : 'No private room left; sharing is off' }); continue; }
      used.add(r.id); result.set(p.id, r.id); left.set(r.id, left.get(r.id)! - 1); }
    if (used.size) report.separated.push({ booking, reason: 'Sharing rooms with another family: please review' });
  }
  for (const p of pax) { const r = rm.get(result.get(p.id) ?? ''); if (!r) continue; report.allocated++; if (needsLower(p) && r.floor > 0 && !r.lift) report.unmet.push({ passenger: p.id, reason: `Needs lift or ground floor, got floor ${r.floor}` }); }
  return { result, report };
}

export interface Trip { id: string; seats: number; order: number }
export function allocateBuses(pax: Pax[], trips: Trip[], locked: Map<string, { trip: string; seat: number }>) {
  const result = new Map(locked), report: Report = { allocated: 0, unallocated: [], unmet: [], separated: [] };
  const free = new Map(trips.map(t => [t.id, Array.from({ length: t.seats }, (_, i) => i + 1)]));
  for (const l of locked.values()) free.set(l.trip, (free.get(l.trip) ?? []).filter(s => s !== l.seat));
  const give = (p: Pax, trip: string) => result.set(p.id, { trip, seat: free.get(trip)!.shift()! });
  const ts = [...trips].sort((a, b) => a.order - b.order);
  for (const [booking, all] of families(pax)) {
    const m = all.filter(p => !result.has(p.id)).sort((a, b) => Number(needsLower(b)) - Number(needsLower(a))); if (!m.length) continue;
    const home = all.map(p => result.get(p.id)?.trip).find(t => t && free.get(t)!.length >= m.length);
    const t = home ?? ts.find(t => free.get(t.id)!.length >= m.length)?.id;
    if (t) { m.forEach(p => give(p, t)); continue; }
    let split = false;
    for (const p of m) { const any = ts.find(t => free.get(t.id)!.length); if (any) { give(p, any.id); split = true; } else report.unallocated.push({ passenger: p.id, reason: 'No bus seat left at this destination' }); }
    if (split) report.separated.push({ booking, reason: 'No single bus had enough seats' });
  }
  report.allocated = pax.filter(p => result.has(p.id)).length;
  return { result, report };
}
