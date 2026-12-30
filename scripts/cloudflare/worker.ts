// The whole website on Cloudflare. Pages are served directly; everything under /api goes to one object that holds the database, photos and live updates.
import { DurableObject } from 'cloudflare:workers'; import { fact, firstCopy, useDisk } from './store'; import { live } from './shims/pglite';
type Env = { SAMITI: any; ASSETS: { fetch(r: Request | string): Promise<Response> }; DEMO_CODE?: string };
const say = (status: number, message: string) => Response.json({ error: 'SETUP', message }, { status });

export class Samiti extends DurableObject<Env> {
  app?: Promise<{ fetch(r: Request): Response | Promise<Response> }>; last = 0; timer: any; busy = false; tick = async () => {};
  constructor(ctx: any, env: Env) { super(ctx, env); useDisk(ctx.storage); }
  async start() {
    const t0 = Date.now(); if (!fact('ready')) { const r = await this.env.ASSETS.fetch('https://assets/setup/empty-database.bin'); if (!r.ok || !r.body) throw new Error('The empty database was not found'); await firstCopy(r.body); }
    // The key that signs logins is made here once and never leaves this storage.
    if (!fact('login-key')) this.ctx.storage.sql.exec(`insert into facts values ('login-key',?)`, [...crypto.getRandomValues(new Uint8Array(32))].map(b => b.toString(16).padStart(2, '0')).join('')); process.env.JWT_SECRET = fact('login-key')!;
    const [D, S, A, O, X, C] = await Promise.all([import('../../services/development-backend/src/db.ts'), import('../../services/development-backend/src/seed.ts'), import('../../services/development-backend/src/app.ts'), import('../../services/development-backend/src/ops.ts'), import('../../services/development-backend/src/access.ts'), import('../../services/development-backend/src/config.ts')]);
    const db = await D.openDb({}); await D.migrate(db); if (C.config.demo && !(await db.query('select 1 from profiles limit 1')).length) await S.seed(db, C.config.dataset);
    await db.query(`update background_jobs set status='failed', error='Server restarted' where status in ('queued','running')`); await X.syncPermissions(db); this.tick = () => O.tick(db); console.log(`Ready in ${Date.now() - t0} ms`); return A.createApp(db);
  }
  /** Small background work every few seconds, only while someone is using the website. */
  beat() { this.last = Date.now(); this.timer ??= setInterval(async () => { if (Date.now() - this.last > 60_000) { clearInterval(this.timer); this.timer = undefined; return; } if (this.busy) return; this.busy = true; try { await this.tick(); } catch (e) { console.error('Background task failed:', e); } finally { this.busy = false; } }, 2500); }
  async fetch(r: Request) {
    try { this.app ??= this.start(); const app = await this.app; this.beat(); return await app.fetch(r); }
    catch (e: any) { console.error('Start failed', e?.stack ?? e); this.app = undefined; return say(503, 'The server is starting. Please try again in a moment.'); }
    finally { live.fs?.flush(); }
  }
}

export default { async fetch(r: Request, env: Env) {
  const u = new URL(r.url);
  if (u.pathname.startsWith('/api/') || u.pathname.startsWith('/assets-demo/')) {
    if (!/^\d{6}$/.test(env.DEMO_CODE ?? '') || env.DEMO_CODE === '123456') return say(503, 'Setup is not finished. In Cloudflare open this project, Settings, Variables and Secrets, and add the secret DEMO_CODE: 6 numbers of your own, not 123456.');
    const h = new Headers(r.headers); h.set('x-forwarded-for', r.headers.get('cf-connecting-ip') ?? 'unknown'); return env.SAMITI.get(env.SAMITI.idFromName('samiti'), { locationHint: 'apac' }).fetch(new Request(r, { headers: h })); }
  if (r.method !== 'GET' && r.method !== 'HEAD') return new Response('Not found', { status: 404 }); if (/\.[a-z0-9]+$/i.test(u.pathname)) return new Response('Not found', { status: 404 });
  // An address such as /yatra/123 or /admin/bookings opens the website, which then shows that page.
  return env.ASSETS.fetch(new URL(u.pathname === '/admin' || u.pathname.startsWith('/admin/') ? '/admin/' : '/', u).href);
} };
