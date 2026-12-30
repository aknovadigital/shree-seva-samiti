# One web address for the phone app and the admin panel
The server, the admin panel and the database run together. The phone app talks to the same address, so a change on one side shows on the other at once.
This is for the **demo with fictional data only**. Do not enter real yatri details here.

## Put it online on Render (free)
1. Open https://dashboard.render.com and choose **Sign in with GitHub**. Use the GitHub account that has the `shree-seva-samiti` repository.
2. Choose **New**, then **Blueprint**. Allow Render to see the `shree-seva-samiti` repository and select it. Render reads `render.yaml` and lists one web service and one database, both on the free plan.
3. It asks for **DEMO_CODE**. Type any 6 digits only you know. Everyone who tests needs this code to log in.
4. Press **Apply** and wait until the web service shows **Live** (several minutes the first time).
5. Open the address Render shows at the top of the service, for example `https://shree-seva-samiti-demo.onrender.com`. That is the admin panel.
6. The demo APK already looks for `https://shree-seva-samiti-demo.onrender.com`. If Render gave another address, type it in the app: login page, **Server address**, save. To build another address in: `npm run apk -- https://your-address`.

## The first day
The database starts **empty**: no yatra, booking or payment. Only the logins, the settings and the lists of places and stations are there.
1. Admin panel: sign in as **Gaurav (Super Admin)** or **Pratik (Organisation Admin)** with your code.
2. **Yatras**, **New yatra**. Add destinations, boarding stations, coaches with fares, and the timetable.
3. Set the status to **Registration open**. The yatra now shows in the phone app.
4. Phone: log in with any 10-digit number and the same code, fill the form and pay (simulated). The booking and the payment appear in the admin panel at once.

To start again: **Demo control centre**, **Empty everything**.

## Limits of the free plan
- The server sleeps after 15 quiet minutes. The next visit takes about a minute.
- The free database is deleted 30 days after it is made, with 14 days to upgrade. Make a copy before that (below) or start again empty.
- Anyone who has the address **and** the code can log in as any demo person. Change `DEMO_CODE` in Render under Environment whenever you like.

## Low-cost hosting for real use
One small rented server can run everything. Example, prices seen in December 2026, before tax: DigitalOcean Bangalore, 1 GB memory and 25 GB disk, $6 a month plus 30% for daily backups, $7.80 in total. The Samiti must then look after updates, so automatic updates and a tested second backup are needed before real yatri data goes in.

## Why not plain Cloudflare
Cloudflare's free Workers cannot run this server: it needs PostgreSQL and about 170 MB of memory. Cloudflare Containers can run it, on the paid Workers plan ($5 a month at the time of writing), and still needs a PostgreSQL database elsewhere. Cloudflare remains the plan for the domain name, protection and file storage in production.

## Move everything to the Shree Seva Samiti account
Nothing is tied to one company or account: the code is in GitHub and all data, photos and documents are in the one PostgreSQL database. This move was rehearsed: bookings and pictures arrived complete.

1. **Code.** In GitHub: repository **Settings**, **Transfer ownership**, to the Samiti's GitHub account.
2. **New server.** Log in to Render with the Samiti's account and follow the steps above. Choose a new DEMO_CODE.
3. **Data, only if you want to keep what was entered.** Copy each database's *External Database URL* from Render. On a computer with the PostgreSQL tools (version 17 or newer; it must not be older than the database):

```bash
pg_dump --no-owner --no-privileges -Fc "OLD_DATABASE_URL" -f move.dump
```

```bash
pg_restore --clean --if-exists --no-owner --no-privileges -d "NEW_DATABASE_URL" move.dump
```

   Suspend the new web service in Render before the second command and resume it afterwards. Keep `move.dump` private and delete it when the move is checked.
4. **App.** Type the new address in the app, or build the APK again with it.
5. Check a booking, a photo and a payment on both sides, then delete the old service.
