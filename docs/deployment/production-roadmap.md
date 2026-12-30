# From prototype to real use
Nothing here is done until the prototype is tested and approved.

1. **Approve**: go through `docs/testing/guide.md` and write down changes.
2. **Accounts in the samiti's name**: domain, hosting, database, Google Play, SMS provider, payment gateway.
3. **Database**: a new Supabase or PostgreSQL project. Set `DATABASE_URL`; the migrations create everything. Daily backups on, and try restoring one.
4. **Login**: replace the demo code with a real SMS code login. `DEMO_MODE=false`, `APP_ENV=production`, a new long `JWT_SECRET`.
5. **Files**: move photos and documents to private storage such as Cloudflare R2.
6. **Payments**: connect the gateway behind the existing payment step, first in its test mode. Only the gateway's signed message may confirm a payment.
7. **Messages**: WhatsApp and SMS templates need approval by the provider. Phone notifications need Firebase.
8. **App**: own signing key, privacy policy page, Play Store test group, then release.
9. **Checks**: security review, load test with the expected number of people, trial journey with volunteers on real phones.
10. **Real data**: import with the Excel wizard, check totals against the present books, then open for everyone.

Hosting: `render.yaml` describes the free demo. For real use choose a paid server that never sleeps and a paid database with backups. Cloudflare can stand in front for the domain and protection.
