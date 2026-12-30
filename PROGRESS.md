# Progress
## Now
All prototype modules are built. The APK builds, and the online setup was rehearsed from a fresh copy of this repository. Waiting for the owner to put the demo online and test on real phones. See `docs/testing/verification-report.md`.

## Next
1. Owner: put the demo online (`docs/deployment/online-demo.md`), then try the app on phones.
2. Owner: give the sticker size and confirm minor and child prices.
3. Fix what the phone test shows.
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
