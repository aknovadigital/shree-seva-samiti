// Builds the demo APK. Usage: npm run apk            (server address is typed in the app)
//                            npm run apk -- https://your-server.example   (address built in)
import { spawnSync } from 'node:child_process'; import { copyFileSync, existsSync, mkdirSync, statSync } from 'node:fs'; import path from 'node:path';
const root = path.resolve(import.meta.dirname, '..'), mobile = path.join(root, 'apps/mobile'), server = process.argv[2], win = process.platform === 'win32';
if (server && !/^https?:\/\/[^\s/]+$/.test(server)) { console.error('The server address must look like https://name.example or http://192.168.1.10:8787'); process.exit(1); }
const run = (args, env = {}) => spawnSync(win ? 'flutter.bat' : 'flutter', args, { cwd: mobile, stdio: 'inherit', shell: win, env: { ...process.env, ...env } });
if (run(['--version']).status !== 0) { console.error('\nFlutter was not found. See docs/deployment/android.md, "Build it yourself".'); process.exit(1); }
if (run(['pub', 'get']).status !== 0) process.exit(1);
const r = run(['build', 'apk', '--release', '--target-platform', 'android-arm64,android-arm', '--dart-define=APP_ENV=demo', ...(server ? [`--dart-define=SERVER_URL=${server}`] : [])], { ORG_GRADLE_PROJECT_appEnv: 'demo' });
const from = path.join(mobile, 'build/app/outputs/flutter-apk/app-release.apk'); if (r.status !== 0 || !existsSync(from)) { console.error('\nThe APK was not created. Read the first error above.'); process.exit(1); }
mkdirSync(path.join(root, 'release'), { recursive: true }); const to = path.join(root, 'release/shree-seva-samiti-demo.apk'); copyFileSync(from, to); console.log(`\nAPK ready: ${to} (${(statSync(to).size / 1e6).toFixed(1)} MB)`);
