# Demo on Cloudflare (free plan)

The website, admin panel, database and photos run together in one Cloudflare account. Nothing is paid, and no card is needed.
Cloudflare takes the program from the `website` branch on GitHub and updates itself after every change there.

## Set it up once (about 10 minutes)

1. Open https://dash.cloudflare.com and sign in to the account.
2. In the menu choose **Workers & Pages**, then **Create application**, then **GitHub**.
3. Sign in to GitHub when asked, allow access to **shree-seva-samiti** only, and choose it.
4. Fill in:
   - Project name: `shree-seva-samiti` (exactly this)
   - Production branch: `website` (if this box is not shown, see below)
   - Build command: `npm run build:cloudflare`
   - Deploy command: `npx wrangler@4 deploy`
   - Switch **off** builds for other branches.
5. Press **Deploy** and wait a few minutes until it says the build succeeded.
6. Open the project, then **Settings**, **Variables and Secrets**, **Add**. Type: **Secret**. Name: `DEMO_CODE`. Value: 6 numbers of your own, not 123456. Save (Deploy).
7. Open the address shown on the project page. The admin panel is at the same address with `/admin` at the end.

**No box for the branch?** The first build then uses `main` and stops with an error. Nothing is published. Open the project, **Settings**, **Builds**, change the branch to `website`, and save. The next change in GitHub starts a new build.

**"Disconnected from your Git account"?** Press **Disconnect** on this project, then **Connect**, choose the repository again and fill in the two commands again, because the boxes are emptied.

`DEMO_CODE` is the login code for everyone. Do not send it in a chat or write it in GitHub. Give it only to people who may test.

## Limits of the free plan

- 100,000 requests a day. When any daily limit is reached, the website stops until 5:30 in the morning, Indian time.
- 5 GB for the database, photos and documents together.
- 128 MB memory, also on the paid plan. Very large backups or photo downloads may be too much for it.
- Cloudflare limits the processing time of each request. Lists as PDF, Yatri cards and backups need the most.
- Cloudflare may restart the program at any time. Everything already confirmed on the screen is kept (`npm run test:cloudflare` checks this).

Only fictional data belongs in the demo.

## For developers

- `npm run build:cloudflare` writes `dist/cloudflare`. `npx wrangler@4 dev --var DEMO_CODE:246810` runs it on this computer.
- One Durable Object (`scripts/cloudflare/worker.ts`) runs the same server as `npm start`. Its SQLite storage keeps the pages of the PostgreSQL files (`PageFs`) and the uploaded files (`scripts/cloudflare/store.ts`). All pages changed by one step are saved together.
- `database.mjs` lowers the memory the database reserves and packs an empty database with all migrations. New migrations run by themselves at the next start.
- Browser tests on this version: `E2E_CLOUDFLARE=1 npm run test:e2e`.
