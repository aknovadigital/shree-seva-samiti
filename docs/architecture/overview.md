# How it fits together
```
Android app (Flutter)  ─┐
                        ├─ HTTPS ─ Server (Node, Hono) ─ PostgreSQL
Admin panel (React)    ─┘             └ private files (photos, documents, backups)
```
- **Live**: the server sends a small "bookings changed" signal on an open connection (`/api/events`). Screens then fetch what the person may see.
- **Offline**: the app keeps the card, train, bus and hotel details in a small database on the phone. Attendance scans are decided on the phone, stored, and sent later. Each scan has its own id, so sending twice counts once.
- **Allocation** (berths, rooms, bus seats) is made as a draft, checked, then published. An older version can be brought back.
- **Simulators** stand in for the payment gateway, messages, bus GPS and the journey clock.
- **Age groups**: child under 5, minor 5 to 9, full ticket from 10. Only full tickets take a berth.
