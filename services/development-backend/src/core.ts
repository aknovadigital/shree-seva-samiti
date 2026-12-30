import { effective } from './access.ts';
import crypto from 'node:crypto';
import type { Db, Q, Row } from './db.ts';
import { config } from './config.ts';

export class Fail extends Error { status: number; code: string; constructor(status: number, code: string, message: string) { super(message); this.status = status; this.code = code; } }
export const bad = (m: string, code = 'INVALID') => new Fail(400, code, m);
export const missing = (what = 'Record') => new Fail(404, 'NOT_FOUND', `${what} not found`);
export interface Actor { id: string; name: string; staff: boolean; perms: Set<string>; roles: string[]; session: string }
/** 'a.view+b.view' needs both. */
export const need = (a: Actor, perm: string) => { if (!can(a, perm)) throw new Fail(403, 'FORBIDDEN', 'This feature is not switched on for your login'); };
export const can = (a: Actor, perm: string) => perm.split('+').every(p => a.perms.has(p));
export async function one<T = Row>(q: Q, sql: string, p: any[] = [], what?: string): Promise<T> { const r = (await q.query<T>(sql, p))[0]; if (!r) throw missing(what); return r; }
export const audit = (q: Q, a: Actor | null, action: string, entity: string, id?: string | null, detail?: any) => q.query('insert into audit_logs(actor_id,action,entity,entity_id,detail) values ($1,$2,$3,$4,$5)', [a?.id ?? null, action, entity, id ?? null, detail === undefined ? null : JSON.stringify(detail)]);

// ---- sessions: signed token + revocable server-side row ----
const b64 = (x: string | Buffer) => Buffer.from(x).toString('base64url');
const mac = (s: string) => crypto.createHmac('sha256', config.jwtSecret).update(s).digest('base64url');
export const sign = (claims: Row) => { const body = `${b64('{"alg":"HS256","typ":"JWT"}')}.${b64(JSON.stringify({ ...claims, exp: Math.floor(Date.now() / 1000) + 30 * 86400 }))}`; return `${body}.${mac(body)}`; };
export async function actorFrom(db: Db, token?: string | null): Promise<Actor> {
  const out = new Fail(401, 'SIGNED_OUT', 'Please sign in again'); if (!token) throw out;
  const [h, p, s] = token.split('.'), want = mac(`${h}.${p}`); if (!s || s.length !== want.length || !crypto.timingSafeEqual(Buffer.from(s), Buffer.from(want))) throw out;
  const c = JSON.parse(Buffer.from(p, 'base64url').toString()); if (c.exp < Date.now() / 1000) throw out;
  const r = (await db.query(`select p.id, p.full_name, p.is_staff, coalesce(array_agg(distinct r.key) filter (where r.key is not null),'{}') roles, coalesce(array_agg(distinct rp.permission) filter (where rp.permission is not null),'{}') perms, (select coalesce(jsonb_object_agg(o.permission,o.allowed),'{}') from profile_permissions o where o.profile_id=p.id) switches
    from sessions s join profiles p on p.id=s.profile_id and p.active left join user_roles u on u.profile_id=p.id left join roles r on r.id=u.role_id left join role_permissions rp on rp.role_id=r.id where s.id=$1 and s.revoked_at is null group by p.id`, [c.sid]))[0];
  if (!r) throw out;
  return { id: r.id, name: r.full_name, staff: r.is_staff, perms: r.is_staff ? effective(r.perms, r.switches) : new Set<string>(r.perms), roles: r.roles, session: c.sid };
}

// ---- realtime: clients receive topic names and refetch what they are allowed to see ----
type Listener = (topic: string) => void; const listeners = new Set<Listener>();
export const listen = (l: Listener) => { listeners.add(l); return () => listeners.delete(l); };
export const emit = (...topics: string[]) => { for (const t of topics) for (const l of listeners) l(t); };
