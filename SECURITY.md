# Security
- Passwords and keys are never kept in this repository. Settings are described in `.env.example`.
- **Demo login** works only with `DEMO_MODE=true`. The server refuses to start in production with it. On a public address choose your own `DEMO_CODE`; ten wrong codes lock an address for ten minutes.
- **Permissions** are checked on the server for every request, not only hidden on screen. The super admin can switch each feature on or off for one login. Database row security denies direct access by default.
- **QR codes** hold a random code only: no name, phone, health or money details. A lost card's code can be replaced.
- **Booking access**: knowing a mobile number does not open its bookings. The office links a booking to an account.
- **Payments** are simulated. Repeated messages from a gateway count once. Posted entries cannot be edited, only reversed.
- **Photos and documents** are private, need permission to open, and hidden photo details such as location are removed. Aadhaar is not asked for.
- **Audit log** records who changed what. Backups contain private data and need their own permission; keep them safe.
- **Reset** works only in demo mode.

Before real use: a real login service, separate production database with backups, private file storage, an own signing key for the app, a security review, and a privacy policy checked by a legal adviser. See `docs/deployment/production-roadmap.md`.
