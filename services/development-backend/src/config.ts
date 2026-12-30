import path from 'node:path';
import { fileURLToPath } from 'node:url';
export const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');
const env = process.env;
export const config = {
  appEnv: env.APP_ENV ?? 'development',
  demo: (env.DEMO_MODE ?? 'true') === 'true',
  port: Number(env.PORT ?? 8787),
  databaseUrl: env.DATABASE_URL,
  dataDir: path.resolve(ROOT, env.DATA_DIR ?? '.data'),
  jwtSecret: env.JWT_SECRET ?? 'development-only-secret',
  dataset: (env.DEMO_DATASET ?? 'large') as 'small' | 'large',
};
// Demo login and simulators must be impossible to enable by accident in production.
if (config.appEnv === 'production') {
  if (config.demo) throw new Error('DEMO_MODE must be "false" when APP_ENV=production. Refusing to start.');
  if (!env.JWT_SECRET || env.JWT_SECRET.length < 32) throw new Error('JWT_SECRET (32+ characters) is required in production.');
}
