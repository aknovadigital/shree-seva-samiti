# Database
Files in `supabase/migrations`: 1 tables, 2 rules (numbers, seats, ledger), 3 row security, 4 yatra setup, 5 feature switches, 6 photos, 7 money of each person, 8 age groups, 9 file copies for a hosted server.

| Area | Main tables |
|---|---|
| Yatra | `yatras`, `yatra_destinations`, `itinerary_days`, `travel_categories`, `yatra_boarding_stations` |
| Booking | `bookings`, `booking_passengers` (`yatri_seq` is the unique number), `waiting_list`, `booking_access` |
| Money | `payments`, `passenger_money`, `money_transfers` (JV), `refunds`, `expenses`, `vendor_payments`, `vouchers`, `journal_entries` |
| Travel | `trains`, `coaches`, `berths`, `hotels`, `hotel_rooms`, `buses`, `bus_trips`, `allocation_versions`, the three allocation tables, `cancelled_places` |
| Journey | `attendance_checkpoints`, `attendance_records`, `volunteer_assignments`, `emergency_requests`, `announcements` |
| Access | `profiles`, `roles`, `permissions`, `profile_permissions`, `audit_logs` |

The database itself refuses: two people on one berth, a room over capacity, more bookings than seats, a berth for a minor or child, the same yatri number twice, and any change to a posted ledger entry.
