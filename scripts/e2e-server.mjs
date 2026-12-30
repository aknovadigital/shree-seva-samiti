// Starts a private, temporary server for a browser test. With E2E_CLOUDFLARE=1 it is the Cloudflare version (run "npm run build:cloudflare" first).
import { spawn } from 'node:child_process'; import { mkdtempSync, rmSync } from 'node:fs'; import { tmpdir } from 'node:os'; import path from 'node:path';
const root = path.resolve(import.meta.dirname, '..'), cloud = process.env.E2E_CLOUDFLARE === '1'; export const CODE = cloud ? '246810' : '123456';
export async function startServer(port, dataset) {
  const dir = mkdtempSync(path.join(tmpdir(), 'sss-e2e-')), group = cloud && process.platform !== 'win32';
  const srv = cloud ? spawn(process.env.WRANGLER ?? 'npx', [...process.env.WRANGLER ? [] : ['--yes', 'wrangler@4'], 'dev', '--port', String(port), '--ip', '127.0.0.1', '--inspector-port', String(port + 1000), '--persist-to', dir, '--var', `DEMO_CODE:${CODE}`, '--var', `DEMO_DATASET:${dataset}`], { cwd: root, env: { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false', HTTPS_PROXY: '', HTTP_PROXY: '', https_proxy: '', http_proxy: '' }, stdio: 'ignore', detached: group, shell: process.platform === 'win32' })
    : spawn(process.execPath, ['--import', 'tsx', 'src/server.ts'], { cwd: path.join(root, 'services/development-backend'), env: { ...process.env, PORT: String(port), DATA_DIR: dir, DEMO_DATASET: dataset, DATABASE_URL: '' }, stdio: ['ignore', 'ignore', 'inherit'] });
  const stop = async () => { try { group ? process.kill(-srv.pid) : srv.kill(); } catch {} await new Promise(r => setTimeout(r, 500)); try { rmSync(dir, { recursive: true, force: true }); } catch {} };
  for (let i = 0; ; i++) { try { if ((await fetch(`http://localhost:${port}/api/health`)).ok) return { stop }; } catch {} if (i > 160) { await stop(); throw new Error('Server did not start'); } await new Promise(r => setTimeout(r, 250)); }
}
