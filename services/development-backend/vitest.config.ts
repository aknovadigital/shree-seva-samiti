import { defineConfig } from 'vitest/config';
// With one shared PostgreSQL database the test files must take turns.
export default defineConfig({ test: { include: ['test/**/*.test.ts'], testTimeout: 30000, hookTimeout: 60000, fileParallelism: !process.env.TEST_DATABASE_URL } });
