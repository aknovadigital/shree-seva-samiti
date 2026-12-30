import type { Q, Row } from './db.ts';
import { protectMaster } from './access.ts'; import { Fail, type Actor, audit, bad, can, emit, missing, need, one } from './core.ts';
import { REFS, RESOURCES, type Resource } from './resources.ts';
export const colsFor = (a: Actor, r: Resource) => r.cols.filter(c => !c.perm || can(a, c.perm));
const get = (n: string) => RESOURCES[n] ?? (() => { throw missing('List'); })();
const HIDE = /_paise$|^payment_status$/; export const ACCOUNTS = 'payment.view+refund.view+expense.view+vendor.view';
export interface ListQuery { yatra?: string; q?: string; from?: string; to?: string; sort?: string; page?: number; size?: number; filters?: Record<string, string> }
export function build(a: Actor, name: string, o: ListQuery) {
  const r = get(name); need(a, r.perm); const p: any[] = [], w: string[] = [], bind = (v: any) => `$${p.push(v)}`; const inner = new Set([...r.sql.matchAll(/\b(\w+)\b/g)].map(m => m[1]));
  if (r.yatra && o.yatra) w.push(`t.yatra_id=${bind(o.yatra)}::uuid`);
  if (o.q?.trim()) for (const word of o.q.trim().split(/\s+/).slice(0, 5)) if (r.search.length) w.push(`(${r.search.map(s => `t."${s}"::text ilike ${bind(`%${word.replace(/[%_\\]/g, '\\$&')}%`)}`).join(' or ')})`);
  for (const [k, v] of Object.entries(o.filters ?? {})) { if (!/^[a-z_]+$/.test(k) || !inner.has(k) && !r.cols.some(c => c.key === k)) throw bad(`Unknown filter ${k}`); const col = r.cols.find(c => c.key === k); if (col?.perm) need(a, col.perm); else if (!col && HIDE.test(k)) throw bad(`Unknown filter ${k}`); w.push(`t."${k}"::text = any(string_to_array(${bind(v)}, ','))`); }
  if (r.date && o.from) w.push(`t."${r.date}">=${bind(o.from)}::date`); if (r.date && o.to) w.push(`t."${r.date}"<${bind(o.to)}::date+1`);
  // Without access to accounts, the audit log leaves out money records and amounts.
  if (name === 'audit' && !can(a, ACCOUNTS)) w.push(`not (t.entity = any(array['payment','refund','expense','vendor','expenses','vendors','payments','report'])) and t.detail !~* '(paise|amount|balance)'`);
  let sort = r.sort.split(',').map(s => { const [k, d] = s.trim().split(' '); return `t."${k}"${d ? ' ' + d : ''}`; }).join(','); if (o.sort) { const [k, d] = o.sort.split(':'); if (colsFor(a, r).some(c => c.key === k)) sort = `t."${k}" ${d === 'desc' ? 'desc nulls last' : 'asc'}`; }
  return { r, from: `from (${r.sql}) t ${w.length ? 'where ' + w.join(' and ') : ''}`, sort, params: p, cols: colsFor(a, r) };
}
export async function list(q: Q, a: Actor, name: string, o: ListQuery) {
  const b = build(a, name, o), size = Math.min(500, Math.max(1, o.size ?? 50)), page = Math.max(1, o.page ?? 1); const money = b.cols.filter(c => c.type === 'money' && c.key !== 'running_paise');
  const [rows, tot] = await Promise.all([q.query(`select t.* ${b.from} order by ${b.sort} limit ${size} offset ${(page - 1) * size}`, b.params), q.query(`select count(*)::int total ${money.map(m => `, sum(t."${m.key}")::bigint "${m.key}"`).join('')} ${b.from}`, b.params)]);
  const hidden = b.r.cols.filter(c => !b.cols.includes(c)).map(c => c.key); if (!can(a, 'medical.view')) hidden.push('medical_note'); if (!can(a, 'vendor.sensitive')) hidden.push('bank_details'); for (const r of rows) { for (const h of hidden) delete r[h]; for (const k of Object.keys(r)) if (HIDE.test(k) && !b.cols.some(c => c.key === k)) delete r[k]; } const { total, ...sums } = tot[0]; return { rows, total, sums, page, size };
}
export const all = async (q: Q, a: Actor, name: string, o: ListQuery) => { const b = build(a, name, o); return { title: b.r.title, cols: b.cols, rows: await q.query(`select ${b.cols.map(c => `t."${c.key}"`).join(',')} ${b.from} order by ${b.sort}`, b.params) }; };
/** A download needs the general download switch and the download switch of that feature. */
export const canDownload = (a: Actor, r: Resource) => can(a, 'report.export') && r.perm.split('+').every(p => can(a, p.replace(/\.\w+$/, '.export')));
export const needDownload = (a: Actor, name: string) => { const r = get(name); need(a, r.perm); if (!canDownload(a, r)) throw new Fail(403, 'FORBIDDEN', 'Downloads are not switched on for your login'); };
export const meta = (a: Actor) => Object.fromEntries(Object.entries(RESOURCES).filter(([, r]) => can(a, r.perm)).map(([k, r]) => [k, { title: r.title, report: r.report, download: canDownload(a, r), date: !!r.date, yatra: !!r.yatra, cols: colsFor(a, r), fields: r.edit && can(a, r.edit.perm) ? r.edit.fields.filter(f => !f.perm || can(a, f.perm)) : undefined, remove: !!r.edit?.remove && can(a, r.edit.perm) }]));
export const refs = async (q: Q, name: string, yatra?: string) => { const s = REFS[name]; if (!s) throw missing('Options'); return q.query(s, s.includes('$1') ? [yatra ?? null] : []); };
export async function save(q: Q, a: Actor, name: string, id: string | null, d: Row, yatra?: string) {
  const r = get(name), e = r.edit; if (!e) throw bad('This list cannot be edited here'); need(a, e.perm); if (name === 'staff' && id) await protectMaster(q, a, id); const v: Row = {};
  for (const f of e.fields) { if (!(f.key in d)) { if (!id && f.required) throw bad(`Enter ${f.label.toLowerCase()}`); continue; } if (f.perm) need(a, f.perm); let x = d[f.key]; if (x === '') x = null; if (f.required && (x === null || x === undefined)) throw bad(`Enter ${f.label.toLowerCase()}`); if (x !== null && ['number', 'money'].includes(f.type)) { x = Number(x); if (!Number.isFinite(x) || (f.type === 'money' && (!Number.isInteger(x) || x < 0))) throw bad(`Check ${f.label.toLowerCase()}`); } if (x !== null && f.type === 'select' && f.options && !f.options.includes(x)) throw bad(`Check ${f.label.toLowerCase()}`); v[f.key] = x; }
  if (id) { if (e.table === 'expenses' && (await one(q, 'select status from expenses where id=$1', [id])).status !== 'pending') throw bad('Approved expenses cannot be edited'); const k = Object.keys(v); if (k.length) await q.query(`update ${e.table} set ${k.map((c, i) => `"${c}"=$${i + 2}`).join(',')} where id=$1`, [id, ...Object.values(v)]); }
  else { Object.assign(v, e.defaults, { created_by: a.id }); if (r.yatra) { if (!yatra) throw bad('Choose a yatra first'); v.yatra_id = yatra; } if (e.ref) v.ref = (await one(q, 'select app.next_ref($1, extract(year from now())::int) r', [e.ref])).r; if (e.table === 'expenses') v.submitted_by = a.id; const k = Object.keys(v); id = (await one(q, `insert into ${e.table}(${k.map(x => `"${x}"`).join(',')}) values (${k.map((_, i) => `$${i + 1}`).join(',')}) returning id`, Object.values(v))).id; }
  await audit(q, a, `${name}.save`, name, id, Object.keys(v)); emit(name, 'dashboard'); return { id };
}
export async function remove(q: Q, a: Actor, name: string, id: string) { const e = get(name).edit; if (!e?.remove) throw bad('Records here cannot be deleted'); need(a, e.perm); await q.query(`delete from ${e.table} where id=$1`, [id]); await audit(q, a, `${name}.delete`, name, id); emit(name); }
