// Cloudflare may stop the program at any moment. This stops it with force in the middle of work, many times, and checks that nothing confirmed was lost.
import { spawn } from 'node:child_process'; import { mkdtempSync, rmSync } from 'node:fs'; import { tmpdir } from 'node:os'; import path from 'node:path';
const root = path.resolve(import.meta.dirname, '..'), dir = mkdtempSync(path.join(tmpdir(), 'sss-stop-')), PORT = Number(process.env.E2E_PORT ?? 8896), B = `http://localhost:${PORT}/api`, CODE = '246810', ROUNDS = 6; let srv, failed = 0;
const up = async () => { srv = spawn(process.env.WRANGLER ?? 'npx', [...process.env.WRANGLER ? [] : ['--yes', 'wrangler@4'], 'dev', '--port', String(PORT), '--ip', '127.0.0.1', '--inspector-port', String(PORT + 1000), '--persist-to', dir, '--var', `DEMO_CODE:${CODE}`], { cwd: root, env: { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false', HTTPS_PROXY: '', HTTP_PROXY: '', https_proxy: '', http_proxy: '' }, stdio: 'ignore', detached: true }); for (let i = 0; i < 160; i++) { try { if ((await fetch(B + '/health')).ok) return; } catch {} await new Promise(r => setTimeout(r, 250)); } throw new Error('The server did not start again'); };
const kill = async () => { process.kill(-srv.pid, 'SIGKILL'); await new Promise(r => setTimeout(r, 400)); };
const call = async (t, m, p, b) => { const r = await fetch(B + p, { method: m, headers: { ...(t && { authorization: 'Bearer ' + t }), 'content-type': 'application/json' }, body: b && JSON.stringify(b) }), d = await r.json(); if (!r.ok) throw Object.assign(new Error(`${p}: ${d.message}`), { status: r.status }); return d; };
try {
  await up(); const token = (await call(0, 'POST', '/demo/login', { key: 'super_admin', otp: CODE })).token, sure = []; let n = 0;
  for (let round = 1; round <= ROUNDS; round++) {
    let on = true; const work = Array.from({ length: 4 }, async () => { while (on) { const code = `T${++n}`; try { const r = await call(token, 'POST', '/yatras', { name: `Test ${code}`, code, start_date: '2028-01-01', days: 3 }); sure.push([code, r.id]); } catch (e) { if (e.status) throw e; return; } } });
    await new Promise(r => setTimeout(r, 500 + round * 137)); await kill(); on = false; await Promise.all(work); await up(); const list = (await call(token, 'GET', '/demo/state')).yatras, codes = new Set(list.map(y => y.label.replace('Test ', ''))), lost = sure.filter(([c]) => !codes.has(c)); if (lost.length) { failed++; console.log(`FAIL  round ${round}: lost ${lost.length} of ${sure.length}`); } else console.log(`PASS  Stop ${round}: all ${sure.length} confirmed records are there`);
  }
} catch (e) { failed++; console.log('FAIL  ' + e.message); } finally { try { await kill(); } catch {} rmSync(dir, { recursive: true, force: true }); }
process.exit(failed ? 1 : 0);
