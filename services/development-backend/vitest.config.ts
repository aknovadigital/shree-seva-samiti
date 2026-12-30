import { defineConfig } from 'vitest/config';
// With one shared PostgreSQL database the test files must take turns.
export default defineConfig({ test: { fileParallelism: !process.env.TEST_DATABASE_URL } });
