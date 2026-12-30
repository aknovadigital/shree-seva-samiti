# Shree Seva Samiti: yatra management

શ્રી સેવા સમિતિ · श्री सेवा समिति

One Android app (yatris, families, volunteers, management) and one web admin panel, working live on the same server.
This is the **prototype**: every person, price and message is fictional. No real money, WhatsApp, SMS or emergency service is connected.

## Try it on your Windows computer

1. Install **Node.js 22 LTS** from https://nodejs.org (press Next until it finishes).
2. Download this project (green **Code** button, **Download ZIP**) and unzip it.
3. Double-click **START.bat**. The first start takes a few minutes. The admin panel opens at http://localhost:8787
4. The black window shows a line **Server address for phone app**, for example `http://192.168.1.10:8787`.
5. Install the APK on the phone, connect the phone to the **same Wi-Fi**, open the app, tap **Server address** on the login page and type that address.
6. Login code everywhere: **123456**.

If the phone cannot connect, allow Node.js in Windows Firewall for *Private networks*. More help: [docs/deployment/local.md](docs/deployment/local.md).

## Put it online

[docs/deployment/online-demo.md](docs/deployment/online-demo.md) gives one web address for the phone and the admin panel.

## Commands

| What | Command |
|---|---|
| Start server and admin panel | `npm start` |
| Start again with an empty database | `npm run demo:init` |
| Bring the first data back | `npm run demo:reset` |
| Use fictional sample yatris | Set `DEMO_DATASET=small` or `large` before the first start, or use the Demo control centre |
| Build the APK | `npm run apk` or `npm run apk -- https://your-server` |
| Server tests | `npm test` |
| Browser tests | `npm run test:e2e` |
| App tests | `cd apps/mobile`, then `flutter test` |

## Where things are

`apps/mobile` Android app (Flutter) · `apps/admin-web` admin panel (React) · `services/development-backend` server · `supabase/migrations` database · `docs` guides · [FEATURES.md](FEATURES.md) what is ready · [PROGRESS.md](PROGRESS.md) · [SECURITY.md](SECURITY.md)
