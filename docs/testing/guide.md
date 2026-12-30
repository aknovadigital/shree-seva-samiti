# Testing guide
Login code: **123456** (or the code chosen for the online demo). All phone numbers start with `00000`.

The database starts empty. The numbered tests below need sample yatris: Demo control centre, *Use small dataset* (it replaces what you entered).

**Admin panel logins:** Gaurav (Super admin), Pratik (Organisation admin), Yatra manager, Booking staff, Accountant, Railway, Hotel and Bus coordinator.
**App logins:** *Yatri* (one person), *Family of six*, *Senior yatri* (large letters), and under Seva team: coach, bus and hotel in-charge, volunteer and the office roles.

Open the admin panel on the laptop and the app on the phone at the same time.

| # | Try this | You should see |
|---|---|---|
| 1 | Book six people, pay in three parts | Balance falls each time; the last receipt shows zero |
| 2 | Make a booking on the web, link it under *App access* | It appears in that yatri's app only |
| 3 | Cancel one of six | Five stay booked; the number is not used again |
| 4 | Railway: 22 coaches to 16, then back | A shortage list, a proposal, then everything restored |
| 5 | Allocate berths, publish | Every full ticket has one berth; minors and children have none |
| 6 | App: My hotel for each place | A different hotel and room at each destination |
| 7 | Volunteer scans a Yatri card on another phone | Green, sound and vibration; the count rises on the laptop |
| 8 | Flight mode, scan or mark people, close the app, open, internet on | Marks stay and are sent once |
| 9 | Book the last seats on two computers together | Only one succeeds; the other is offered the waiting list |
| 10 | Demo control centre: Duplicate payment | Counted once |
| 11 | Log in as bus in-charge | Only that bus; no money, no documents |
| 12 | Print Yatri cards | 2.5 x 4 inch cards, three scripts |
| 13 | Replace a bus by a smaller one | Affected yatris and proposed seats |
| 14 | Announcement to one bus | Only that bus gets it |
| 15 | App: Emergency help | Control room shows it at once; volunteer accepts; yatri sees the reply |
| 16 | Print all cards | 1,500 cards with progress |
| 17 | Demo control centre: start the journey | Day, place, plan and hotel change on phone and laptop |
| 18 | Reset demo data | Everything as at the start |

**Accounts:** in a form of five, add ₹10,000 for two people (₹5,000 each); *Pending by yatri* shows the other three fully pending. Cancel someone who paid: choose refund or give to another yatri (JV). Then see *Refunds pending*, *Refunds done*, *Moved (JV)*, and *Reports, Emptied by cancellation*.
**Feature switches:** Staff and permissions, choose a login, switch accounts off, log in as that person.

## Needs a real phone
Camera scanning, torch, vibration, sound, notifications, phone calls, maps, read aloud in Gujarati and Hindi (depends on the voices on the phone), and flight mode. These cannot be proved by automatic tests.

## Reset
Demo control centre, *Reset*, or **RESET DEMO DATA.bat** with the server closed.
