# Progress
## Now
Branch `website`: the yatri website is built and tested with the admin panel (registration, photos, identity documents, terms, correction, approval, payment with screenshot, Yatri card, help, photos managed by the Super Admin). It has no online address yet. The mobile app and Render are stopped and stay on `main`.

## Next
1. Button to remove a finished yatra, only after its backup was downloaded and checked.
2. Move everything to Cloudflare (owner approves the monthly cost first), then real login codes by SMS.
3. Owner: write the terms of each yatra, give the sticker size, confirm minor and child prices.
4. The *Pending* rows of `FEATURES.md`.
5. After the owner approves the prototype: `docs/deployment/production-roadmap.md`.

## Found by the owner on real phones
- 30 December: the booking page turned blank when a yatra was opened without coaches and fares. Fixed in app 1.0.1: the app says booking will start soon, registration cannot be opened until coaches with fares and a boarding station exist, and the admin panel shows what is missing.

## Done
- Server: bookings, person-wise accounts, allocations, attendance, messages, reports, imports, backup, demo control.
- Admin panel: every module in the menu.
- App: yatri, volunteer and management sides in three languages.
- Empty start with the logins Gaurav (Super Admin) and Pratik (Organisation Admin). Live updates no longer wipe what is being typed in yatra setup. Opening registration shows the yatra in the app.
- Before that: files on records, cash with staff, repayments, bus breakdown, saved filters, identity documents, money per person in the app, fix for being logged out by a late reply right after login.

## Rules to remember
Read `CLAUDE.md` first. No real money, messages, personal details or production database before the owner approves.
