import type { Db, Q } from './db.ts'; import { Fail, audit, bad, emit, one, type Actor } from './core.ts'; import { ROLES, allPermissions } from './permissions.ts';
// Which features one login may use. Only the master admin (Super Admin) changes these.
const master = (a: Actor) => { if (!a.roles.includes('super_admin')) throw new Fail(403, 'FORBIDDEN', 'Only the Super Admin can switch features on or off'); };
export const isMaster = async (q: Q, id: string) => (await q.query(`select 1 from user_roles u join roles r on r.id=u.role_id where u.profile_id=$1 and r.key='super_admin'`, [id])).length > 0;
/** Nobody below the master admin may change the master admin's account or roles. */
export const protectMaster = async (q: Q, a: Actor, id: string) => { if (!a.roles.includes('super_admin') && await isMaster(q, id)) throw new Fail(403, 'FORBIDDEN', 'Only a Super Admin can change this account'); };
export function effective(role: string[], over: Record<string, boolean>) { const s = new Set(role); for (const [p, on] of Object.entries(over)) on ? s.add(p) : s.delete(p); for (const [p, on] of Object.entries(over)) if (!on && p.endsWith('.view')) for (const x of [...s]) if (x.startsWith(p.slice(0, -4))) s.delete(x); return s; }
export async function getAccess(q: Q, a: Actor, id: string) {
  master(a); const p = await one(q, 'select id, full_name, is_staff from profiles where id=$1', [id], 'Person'); const role = (await q.query('select distinct r.permission from user_roles u join role_permissions r on r.role_id=u.role_id where u.profile_id=$1', [id])).map(r => r.permission), over = Object.fromEntries((await q.query('select permission, allowed from profile_permissions where profile_id=$1', [id])).map(r => [r.permission, r.allowed]));
  return { id, name: p.full_name, locked: id === a.id || await isMaster(q, id), role, allowed: [...effective(role, over)], permissions: await q.query('select key, module, action from permissions order by module, action') };
}
export async function setAccess(db: Db, a: Actor, id: string, allowed: unknown) {
  master(a); if (!Array.isArray(allowed) || allowed.some(p => !allPermissions.includes(p))) throw bad('Unknown feature'); const want = new Set<string>(allowed);
  await db.tx(async q => { const p = await one(q, 'select is_staff from profiles where id=$1 for update', [id], 'Person'); if (!p.is_staff) throw bad('Features can only be set for staff logins'); if (await isMaster(q, id)) throw bad('The Super Admin always has every feature');
    const role = new Set((await q.query('select distinct r.permission from user_roles u join role_permissions r on r.role_id=u.role_id where u.profile_id=$1', [id])).map(r => r.permission)), diff = allPermissions.filter(x => want.has(x) !== role.has(x));
    await q.query('delete from profile_permissions where profile_id=$1', [id]); for (const x of diff) await q.query('insert into profile_permissions(profile_id,permission,allowed,set_by) values ($1,$2,$3,$4)', [id, x, want.has(x), a.id]);
    await audit(q, a, 'permission.features', 'profile', id, { off: diff.filter(x => !want.has(x)), on: diff.filter(x => want.has(x)) }); }); emit('access', 'staff'); return { ok: true };
}
/** Databases made by an older version receive new permissions without losing any staff changes. */
export async function syncPermissions(q: Q) {
  const have = new Set((await q.query('select key from permissions')).map(r => r.key)); if (!have.size) return;
  await q.query(`insert into organisation_settings(key,value,label,section) values ('bus_sticker_mm','50','Bus sticker size (mm, square)','Documents') on conflict (key) do nothing`);
  await q.query(`insert into financial_accounts(code,name,kind) values ('VENDOR','Vendor payments','expense'),('OFFICE','Office expenses','expense'),('DONATION','Donations','income'),('OTHER_INCOME','Other income','income'),('TRANSFER','Transfers between yatras','liability'),('FUND','Samiti fund (opening balance)','liability'),('DEPOSIT','Deposits given','asset'),('LOAN','Loans taken','liability') on conflict (code) do nothing`);
  for (const p of allPermissions.filter(p => !have.has(p))) { const [m, act] = p.split('.'); await q.query('insert into permissions(key,module,action) values ($1,$2,$3)', [p, m, act]); await q.query(`insert into role_permissions(role_id,permission) select id,$1 from roles where key=any($2::text[]) on conflict do nothing`, [p, Object.entries(ROLES).filter(([, r]) => r.permissions.includes(p)).map(([k]) => k)]); if (act === 'export') await q.query(`insert into role_permissions(role_id,permission) select r.id,$1 from roles r where not r.system and exists (select 1 from role_permissions x where x.role_id=r.id and x.permission='report.export') and exists (select 1 from role_permissions x where x.role_id=r.id and x.permission=$2) on conflict do nothing`, [p, `${m}.view`]); }
}
