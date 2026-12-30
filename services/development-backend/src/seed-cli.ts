import { config } from './config.ts'; import { defaultDb, migrate } from './db.ts'; import { seed, resetDemo } from './seed.ts';
if (!config.demo) throw new Error('Demo data tools are disabled outside demo mode.');
const db = await defaultDb(); await migrate(db); const t = Date.now();
if (process.argv.includes('--reset')) { await resetDemo(db, 'all', 'command line'); console.log('Demo data restored to its original state.'); }
else console.table(await seed(db, process.argv.includes('--small') ? 'small' : config.dataset));
console.log(`Done in ${((Date.now() - t) / 1000).toFixed(1)}s`); await db.close();
