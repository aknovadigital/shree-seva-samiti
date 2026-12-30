import { serve } from '@hono/node-server';
import os from 'node:os';
import { config } from './config.ts';
import { defaultDb, migrate } from './db.ts';
import { seed } from './seed.ts';
import { createApp } from './app.ts';
import { tick } from './ops.ts';

import { restoreFiles } from './files.ts'; import { syncPermissions } from './access.ts';
const db = await defaultDb(); await migrate(db);
if (config.demo && !(await db.query('select 1 from profiles limit 1')).length) { console.log('First run: preparing the database...'); await seed(db, config.dataset); }
await db.query(`update background_jobs set status='failed', error='Server restarted' where status in ('queued','running')`);
await syncPermissions(db); const back = await restoreFiles(db); if (back) console.log(`Put back ${back} photos and documents.`);
const app = createApp(db); let busy = false;
setInterval(async () => { if (busy) return; busy = true; try { await tick(db); } catch (e) { console.error('Background task failed:', e); } finally { busy = false; } }, 2500).unref();
const server = serve({ fetch: app.fetch, port: config.port, hostname: '0.0.0.0' }, () => {
  const lan = Object.values(os.networkInterfaces()).flat().filter(i => i?.family === 'IPv4' && !i.internal).map(i => i!.address);
  console.log(`\n  Shree Seva Samiti  ${config.demo ? '[DEMO MODE]' : ''}\n  Yatri website:  http://localhost:${config.port}\n  Admin panel:    http://localhost:${config.port}/admin`);
  for (const ip of lan) console.log(`  Server address for phone app: http://${ip}:${config.port}`); console.log('  Android emulator address:     http://10.0.2.2:' + config.port + `\n  Demo code: ${config.demoCode === '123456' ? '123456' : 'the DEMO_CODE you chose'}. Press Ctrl+C to stop.\n`); });
for (const s of ['SIGINT', 'SIGTERM'] as const) process.on(s, () => { server.close(); void db.close().finally(() => process.exit(0)); });
