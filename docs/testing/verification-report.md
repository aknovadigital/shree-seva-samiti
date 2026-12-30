# Verification report, 30 December 2026
| Check | Result |
|---|---|
| Server tests, built-in database | 47 scenario tests and 5 file and staff cash tests passed |
| The same tests on PostgreSQL 16 | 47 and 5 passed |
| Admin panel in a real browser | 23 of 23 checks passed |
| Empty database in a real browser | 7 of 7 passed: every page, first yatra, first booking, a booking and payment sent the way the app sends them and shown live |
| App code check and unit tests | No problems; 11 of 11 passed |
| App screens against a live server | Every screen opened as guest, family, yatri (Gujarati), senior (Hindi, large letters), coach in-charge, bus in-charge and management at phone width, with no error or cut-off layout |
| App screens on an empty server | Every screen opened as guest, family, volunteers and management without an error |
| A booking and full payment tapped through in the app | Passed: details, category, person, terms, confirm, pay |
| APK | 1.0.1 built: 61.7 MB, Android 7 or newer, `in.shreesevasamiti.app`, signed with a test key |
| Online setup | Rehearsed from a fresh copy: build, start with a private code, 123456 refused, picture kept after a restart, about 175 MB memory |
| Move to another account | Rehearsed: database copied to a new owner, 158 bookings and a picture intact |

GitHub's own check had failed on yatra setup: a live update could wipe typed values. Fixed.

One browser run failed at the booking step while the computer was overloaded by other tests; the same check passed when run alone.

## Not checked
- **The APK was opened on two phones by the owner**, who found the blank booking page (fixed in 1.0.1). The build computer itself cannot run one. Camera, torch, sound, vibration, notifications, calls, maps, opening files and read-aloud need a real phone.
- The real Render website has not been used; only the same commands were run.
- Many people at once over the internet. Tests cover 1,500 yatris and simultaneous bookings on one computer.
