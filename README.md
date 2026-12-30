# Shree Seva Samiti: yatra management

શ્રી સેવા સમિતિ · श्री सेवा समिति

A **yatri website** (families register, upload photos and identity documents, accept the terms, report payments) and an **admin panel** at `/admin`, working live on the same server.

This is the `website` branch. The earlier Android app and the Render setup stay on the `main` branch; their files are still here but are not needed for the website.
This is the **prototype**: every person, price and message is fictional. No real money, WhatsApp, SMS or emergency service is connected.

## Try it on your Windows computer

1. Install **Node.js 22 LTS** from https://nodejs.org (press Next until it finishes).
2. Download this project (green **Code** button, **Download ZIP**) and unzip it.
3. Double-click **START.bat**. The first start takes a few minutes. The website opens at http://localhost:8787 and the admin panel at http://localhost:8787/admin
4. The black window shows an address such as `http://192.168.1.10:8787`.
5. To see the website on a phone, connect the phone to the **same Wi-Fi** and open that address in its browser.
6. Login code everywhere: **123456**.

If the phone cannot connect, allow Node.js in Windows Firewall for *Private networks*. More help: [docs/deployment/local.md](docs/deployment/local.md).

## Put it online

The demo runs on the free plan of Cloudflare: [docs/deployment/cloudflare.md](docs/deployment/cloudflare.md). The older free setup on Render is described in [docs/deployment/online-demo.md](docs/deployment/online-demo.md).

## Commands

| What | Command |
|---|---|
| Start website, admin panel and server | `npm start` |
| Start again with an empty database | `npm run demo:init` |
| Bring the first data back | `npm run demo:reset` |
| Use fictional sample yatris | Set `DEMO_DATASET=small` or `large` before the first start, or use the Demo control centre |
| Build the APK | `npm run apk` or `npm run apk -- https://your-server` |
| Server tests | `npm test` |
| Browser tests | `npm run test:e2e` |
| App tests | `cd apps/mobile`, then `flutter test` |

## Where things are

`apps/yatri-web` yatri website (React) · `apps/mobile` Android app (Flutter, not used now) · `apps/admin-web` admin panel (React) · `services/development-backend` server · `supabase/migrations` database · `docs` guides · [FEATURES.md](FEATURES.md) what is ready · [PROGRESS.md](PROGRESS.md) · [SECURITY.md](SECURITY.md)
