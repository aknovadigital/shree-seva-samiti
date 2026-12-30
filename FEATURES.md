# Features
**Tested**: checked by an automatic test or by running the real screen against the live server. **Implemented**: built, not covered by its own test. **Simulated**: works, but nothing leaves the system. **Production Configuration Required**: needs an outside account or key. **Pending**: not built.

## Asked for along the way
| Feature | Status |
|---|---|
| Per yatra: coaches, destinations, timetable, bus or no bus | Tested |
| Yatri numbers 1, 2, 3... in order across all forms, never reused | Tested |
| Every feature on or off for each login, downloads separately | Tested |
| Bus stickers (number, seat, name) as a zip | Tested. Sticker size is typed at export; the final size is awaited |
| Photo named after the yatri number | Tested |
| Gujarati, Hindi and English in the app | Tested. Text typed by the office shows as typed unless a translation is entered |
| Backup of a whole yatra, with its own permission | Tested |
| Accounts: received, refunds, JV, office expenses, vouchers, cash and bank book | Tested |
| Payment per person, and pending per person | Tested |
| Cancel: number kept, refund or JV, refund pending and done | Tested |
| Emptied berths, rooms and bus seats with a report | Tested |
| Live count of full tickets, minors and children; berths only for full tickets | Tested |
| Empty start: no yatra until the admin makes one; app form and payment show live in the admin panel | Tested |
| Ages: under 5 child, 5 to 9 minor, 10 and above full | Tested |

## Yatri website
| Item | Status |
|---|---|
| Home, yatra page, prices, route, cancellation charges, three languages, large letters | Ready |
| Login with mobile number (practice code only, no SMS) | Ready |
| Family form with photo and identity document for each person, saved on the phone until it is sent | Ready |
| Terms and cancellation charges accepted; the accepted text is kept with the form | Ready |
| Office asks for a correction, family corrects and sends again, office approves | Ready |
| Payment by UPI or bank with transaction number and screenshot; accountant accepts or refuses with a reason | Ready |
| Waiting list, Yatri card with QR code, receipts, form PDF, help | Ready |
| Super Admin adds photos: main photo, our work, each yatra, past yatras | Ready |
| Remove a finished yatra after a checked backup | Pending |
| Cloudflare version (same server, database and photos on the free plan) | Built and tested on this computer; waiting to be connected in the dashboard |

## Phone app (stopped, kept on `main`)
| Feature | Status |
|---|---|
| Languages, Senior Citizen Mode, guest, demo login, home for each stage | Tested |
| Yatra list and details, booking steps, saved draft, waiting list | Tested |
| My bookings, receipts, corrections, cancellation request | Tested |
| Identity document and yatri photo from the phone | Implemented. Camera needs a real phone |
| Yatri card with QR, offline copy, PDF | Tested |
| Live journey, find my train, bus and hotel with photos | Tested. Train and bus position are Simulated |
| Messages with photos, PDF, sound, video; read and acknowledge | Tested on the server; opening files needs a real phone |
| Emergency help, family status, lost and found, complaints, feedback, checklist, FAQ, invite friends, account deletion request | Tested as screens |
| Volunteer: duties, scan, mark by name, offline marks, expense with bill, bus breakdown | Tested. Camera scanning needs a real phone |
| Management: overview, search, approvals, payments, messages, emergencies, send a volunteer, control room | Tested |
| Phone notifications while the app is open | Implemented. Needs a real phone |
| Notifications while the app is closed | Production Configuration Required (Firebase) |
| Sharing a yatri's personal location | Pending |

## Admin panel
| Feature | Status |
|---|---|
| Dashboard, control room, search, dark mode, columns, saved filters | Tested |
| Bookings: new, edit, split, merge, replace, change category, waiting list, paper forms | Tested |
| Payments, refunds, ledger, receipts with DEMO mark | Tested. Online payment is Simulated |
| Railway: layout, automatic and manual berths, 22 to 16 coaches, publish, roll back | Tested |
| Hotels and buses: rooms, seats, drag and drop, replacement, breakdown | Tested |
| Food, volunteers, attendance, Yatri cards, reports in PDF and Excel | Tested |
| Announcements: audience, languages, schedule, files, delivery state | Tested. Push, WhatsApp, SMS and email are Simulated |
| Expenses, bills, cash with staff, repayment of own money, vendors, contracts | Tested |
| Excel import with checks | Tested |
| Staff roles, custom roles, activity record, settings | Tested |
| Demo control centre and resets | Tested |
| Separate dropping stations | Pending |
| Paid optional services per yatra (extra charges can be added as an adjustment) | Pending |
| Different berths for the return train journey | Pending |
| Extra fields and print margins on Yatri cards | Pending |
| Allocation weights changed on screen (fixed sensible weights are used) | Pending |

## For real use
| Item | Status |
|---|---|
| Real mobile code by SMS, staff password, two-step login, login history screen | Production Configuration Required |
| Payment gateway, WhatsApp, maps, real GPS | Production Configuration Required |
| Paid hosting, automatic daily backups, monitoring, security review, Play Store key | Production Configuration Required |

**Prices to confirm:** minor 60% and child 30% of the full ticket are assumed values. Change them in each yatra.
