-- Shree Seva Samiti: core schema. Runs on Supabase, PostgreSQL 15+ and PGlite.
-- Money is always integer paise (bigint). Reference numbers come from app.next_ref().
create schema if not exists app;

create table organisations (id uuid primary key default gen_random_uuid(), name text not null, name_hi text not null, name_gu text not null);
create table organisation_settings (key text primary key, value jsonb not null, label text not null, section text not null default 'general', sensitive boolean not null default false);
create table counters (key text primary key, value bigint not null default 0);

-- ---------- access ----------
create table profiles (
  id uuid primary key default gen_random_uuid(), full_name text not null, phone text, email text,
  lang text not null default 'en' check (lang in ('en','hi','gu')), senior_mode boolean not null default false,
  is_staff boolean not null default false, active boolean not null default true,
  demo_key text unique, prefs jsonb not null default '{}');
create table roles (id uuid primary key default gen_random_uuid(), key text not null unique, name text not null, system boolean not null default false);
create table permissions (key text primary key, module text not null, action text not null);
create table role_permissions (role_id uuid references roles on delete cascade, permission text references permissions on delete cascade, primary key (role_id, permission));
create table user_roles (profile_id uuid references profiles on delete cascade, role_id uuid references roles on delete cascade, primary key (profile_id, role_id));
create table sessions (id uuid primary key default gen_random_uuid(), profile_id uuid not null references profiles on delete cascade, device text, last_seen timestamptz default now(), revoked_at timestamptz);
create table user_consents (id uuid primary key default gen_random_uuid(), profile_id uuid not null references profiles on delete cascade, kind text not null, version text not null, granted boolean not null);

-- ---------- yatras ----------
create table yatras (
  id uuid primary key default gen_random_uuid(), code text not null unique, name text not null, description text not null default '',
  status text not null default 'draft' check (status in ('draft','published','registration_open','registration_paused','registration_closed','preparing','in_progress','completed','cancelled','archived')),
  start_date date not null, end_date date not null, reg_open date, reg_close date, payment_deadline date,
  min_advance_paise bigint not null default 0 check (min_advance_paise >= 0), child_max_age int not null default 11,
  cancellation_rules jsonb not null default '[]', included text[] not null default '{}', excluded text[] not null default '{}',
  instructions text not null default '', terms text not null default '', cover text, public_visible boolean not null default true,
  check (end_date >= start_date));
create table destinations (id uuid primary key default gen_random_uuid(), name text not null unique, name_hi text, name_gu text, state text, lat numeric(9,6), lng numeric(9,6), motif text);
create table yatra_destinations (id uuid primary key default gen_random_uuid(), yatra_id uuid not null references yatras on delete cascade, destination_id uuid not null references destinations, seq int not null, from_day int not null, to_day int not null, overnight boolean not null default true, unique (yatra_id, seq));
create table boarding_stations (id uuid primary key default gen_random_uuid(), name text not null unique, code text not null);
create table yatra_boarding_stations (yatra_id uuid references yatras on delete cascade, station_id uuid references boarding_stations, seq int not null, departs_at timestamptz not null, platform text, primary key (yatra_id, station_id));
create table travel_categories (
  id uuid primary key default gen_random_uuid(), yatra_id uuid not null references yatras on delete cascade, code text not null, name text not null,
  adult_paise bigint not null check (adult_paise >= 0), child_paise bigint not null check (child_paise >= 0),
  planned_capacity int not null check (planned_capacity >= 0), confirmed_capacity int not null check (confirmed_capacity >= 0), unique (yatra_id, code));
create table itinerary_days (id uuid primary key default gen_random_uuid(), yatra_id uuid not null references yatras on delete cascade, day_no int not null, date date not null, title text not null, title_hi text, title_gu text, yatra_destination_id uuid references yatra_destinations on delete set null, unique (yatra_id, day_no));
create table itinerary_activities (id uuid primary key default gen_random_uuid(), day_id uuid not null references itinerary_days on delete cascade, at_time time not null, kind text not null default 'general', title text not null, title_hi text, title_gu text, location text, delay_minutes int not null default 0);
create index on itinerary_activities (day_id);

-- ---------- bookings ----------
create table booking_holds (id uuid primary key default gen_random_uuid(), yatra_id uuid not null references yatras on delete cascade, category_id uuid not null references travel_categories on delete cascade, seats int not null check (seats > 0), expires_at timestamptz not null, profile_id uuid references profiles on delete cascade);
create table bookings (
  id uuid primary key default gen_random_uuid(), ref text not null unique, yatra_id uuid not null references yatras,
  category_id uuid not null references travel_categories, station_id uuid not null references boarding_stations,
  form_no text, source text not null check (source in ('android','office','telephone','whatsapp','volunteer','reference','other')),
  reference_person text, contact_name text not null, phone text not null, address text, city text, state text,
  status text not null check (status in ('draft','pending_verification','awaiting_payment','confirmed','waiting_list','partially_cancelled','cancelled','completed')),
  payment_status text not null default 'unpaid' check (payment_status in ('unpaid','partial','paid','overpaid','refunded')),
  charges_paise bigint not null default 0, discount_paise bigint not null default 0 check (discount_paise >= 0),
  cancellation_paise bigint not null default 0 check (cancellation_paise >= 0), received_paise bigint not null default 0,
  net_paise bigint generated always as (charges_paise - discount_paise + cancellation_paise) stored,
  balance_paise bigint generated always as (charges_paise - discount_paise + cancellation_paise - received_paise) stored,
  link_group uuid, merged_into uuid references bookings, preferences jsonb not null default '{}', notes text, booked_at timestamptz not null default now());
create index on bookings (yatra_id, status); create index on bookings (phone); create index on bookings (category_id);
create table passenger_profiles (id uuid primary key default gen_random_uuid(), owner_id uuid not null references profiles on delete cascade, full_name text not null, dob date not null, gender text not null check (gender in ('male','female','other')), relation text, phone text, assistance text, diet text, berth_pref text);
create table booking_passengers (
  id uuid primary key default gen_random_uuid(), booking_id uuid not null references bookings, yatra_id uuid not null references yatras,
  seq int not null, yatri_no text not null unique, full_name text not null, dob date not null, age int not null check (age between 0 and 120),
  gender text not null check (gender in ('male','female','other')), phone text, relation text, emergency_name text, emergency_phone text,
  senior boolean generated always as (age >= 60) stored, guardian text,
  needs_assistance boolean not null default false, medical_note text, id_doc_type text, id_doc_masked text,
  diet text not null default 'regular', berth_pref text not null default 'any', room_pref text,
  fare_paise bigint not null check (fare_paise >= 0), status text not null default 'active' check (status in ('active','cancelled','replaced')),
  source_profile_id uuid references passenger_profiles on delete set null, replaced_by uuid references booking_passengers, unique (booking_id, seq));
create index on booking_passengers (yatra_id, status); create index on booking_passengers (booking_id); create index on booking_passengers (lower(full_name));
create table booking_access (booking_id uuid references bookings on delete cascade, profile_id uuid references profiles on delete cascade, access text not null check (access in ('owner','family','delegate')), revoked_at timestamptz, primary key (booking_id, profile_id));
create index on booking_access (profile_id);
create table passenger_documents (id uuid primary key default gen_random_uuid(), passenger_id uuid not null references booking_passengers on delete cascade, kind text not null, file_id uuid);
create table booking_adjustments (id uuid primary key default gen_random_uuid(), booking_id uuid not null references bookings, kind text not null check (kind in ('discount','cancellation_charge','split','merge','other')), amount_paise bigint not null, reason text not null, approved_by uuid references profiles);
create table booking_status_history (id uuid primary key default gen_random_uuid(), booking_id uuid not null references bookings on delete cascade, from_status text, to_status text, note text, by_id uuid references profiles);
create index on booking_status_history (booking_id);
create table waiting_list (id uuid primary key default gen_random_uuid(), booking_id uuid not null unique references bookings on delete cascade, yatra_id uuid not null references yatras, category_id uuid not null references travel_categories, number int not null, seats int not null, priority int not null default 0, priority_reason text, status text not null default 'waiting' check (status in ('waiting','promoted','removed')), pay_by timestamptz, unique (yatra_id, number));
create table change_requests (id uuid primary key default gen_random_uuid(), booking_id uuid not null references bookings on delete cascade, passenger_id uuid references booking_passengers, kind text not null check (kind in ('cancellation','correction','replacement','refund')), detail text not null default '', status text not null default 'pending' check (status in ('pending','approved','rejected')), decided_by uuid references profiles, decision_note text);

-- ---------- finance ----------
create table financial_accounts (id uuid primary key default gen_random_uuid(), code text not null unique, name text not null, kind text not null check (kind in ('asset','liability','income','expense')));
create table journal_entries (id uuid primary key default gen_random_uuid(), yatra_id uuid references yatras, entry_date date not null, memo text not null, source_type text not null, source_id uuid not null, unique (source_type, source_id));
create table journal_lines (id uuid primary key default gen_random_uuid(), entry_id uuid not null references journal_entries, account_id uuid not null references financial_accounts, debit_paise bigint not null default 0 check (debit_paise >= 0), credit_paise bigint not null default 0 check (credit_paise >= 0), check ((debit_paise = 0) <> (credit_paise = 0)));
create index on journal_lines (entry_id);
create table payments (
  id uuid primary key default gen_random_uuid(), ref text not null unique, booking_id uuid not null references bookings, yatra_id uuid not null references yatras,
  amount_paise bigint not null check (amount_paise > 0), method text not null check (method in ('cash','upi','bank','cheque','online','other')),
  status text not null check (status in ('pending','verified','rejected','failed','reversed')), txn_ref text, account_code text not null default 'CASH',
  paid_at timestamptz not null default now(), received_by uuid references profiles, remarks text, reversal_reason text);
create index on payments (booking_id); create index on payments (yatra_id, paid_at);
create unique index payments_txn_unique on payments (method, txn_ref) where txn_ref is not null and status in ('pending','verified');
create table receipts (id uuid primary key default gen_random_uuid(), receipt_no text not null unique, payment_id uuid not null unique references payments, total_paise bigint not null, received_paise bigint not null, balance_paise bigint not null);
create table payment_attempts (id uuid primary key default gen_random_uuid(), order_ref text not null unique, booking_id uuid not null references bookings, profile_id uuid references profiles, amount_paise bigint not null check (amount_paise > 0), status text not null default 'created' check (status in ('created','pending','success','failed','cancelled')), payment_id uuid references payments);
create table payment_webhooks (id uuid primary key default gen_random_uuid(), event_id text not null unique, order_ref text not null, outcome text not null, deliveries int not null default 1);
create table refunds (id uuid primary key default gen_random_uuid(), ref text not null unique, booking_id uuid not null references bookings, yatra_id uuid not null references yatras, amount_paise bigint not null check (amount_paise > 0), reason text not null, status text not null default 'requested' check (status in ('requested','approved','paid','rejected')), method text, approved_by uuid references profiles, paid_at timestamptz);
create table vendors (id uuid primary key default gen_random_uuid(), name text not null, business_name text, category text not null, phone text, address text, bank_details text, gstin text, agreed_paise bigint not null default 0 check (agreed_paise >= 0), yatra_id uuid references yatras);
create table vendor_payments (id uuid primary key default gen_random_uuid(), vendor_id uuid not null references vendors, yatra_id uuid references yatras, amount_paise bigint not null check (amount_paise > 0), kind text not null default 'part' check (kind in ('advance','part','final')), method text not null default 'bank', paid_on date not null default current_date, remarks text);
create table expenses (id uuid primary key default gen_random_uuid(), ref text not null unique, yatra_id uuid not null references yatras, destination_id uuid references destinations, spent_on date not null, category text not null, amount_paise bigint not null check (amount_paise > 0), vendor_id uuid references vendors, method text not null default 'cash', description text not null default '', bill_file_id uuid, submitted_by uuid references profiles, status text not null default 'pending' check (status in ('pending','approved','rejected')), approved_by uuid references profiles, paid boolean not null default false);
create index on expenses (yatra_id, category);

-- ---------- allocation (versioned) ----------
create table allocation_versions (id uuid primary key default gen_random_uuid(), yatra_id uuid not null references yatras on delete cascade, kind text not null check (kind in ('train','hotel','bus')), version int not null, status text not null check (status in ('draft','published','superseded','discarded')), note text, report jsonb not null default '{}', published_at timestamptz, published_by uuid references profiles, unique (yatra_id, kind, version));
create unique index one_published on allocation_versions (yatra_id, kind) where status = 'published';
create unique index one_draft on allocation_versions (yatra_id, kind) where status = 'draft';
create table allocation_edits (id bigint generated always as identity primary key, version_id uuid not null references allocation_versions on delete cascade, before jsonb not null, note text);

create table trains (id uuid primary key default gen_random_uuid(), yatra_id uuid not null unique references yatras on delete cascade, name text not null, number text not null, delay_minutes int not null default 0);
create table coaches (id uuid primary key default gen_random_uuid(), train_id uuid not null references trains on delete cascade, category_id uuid not null references travel_categories, code text not null, seq int not null, layout text not null check (layout in ('SL','3A','3E','2A')), confirmed boolean not null default true, unique (train_id, code), unique (train_id, seq));
create table berths (id uuid primary key default gen_random_uuid(), coach_id uuid not null references coaches on delete cascade, number int not null, type text not null check (type in ('LB','MB','UB','SL','SM','SU')), bay int not null, state text not null default 'available' check (state in ('available','reserved','blocked','volunteer','assistance')), unique (coach_id, number));
create table train_allocations (id uuid primary key default gen_random_uuid(), version_id uuid not null references allocation_versions on delete cascade, berth_id uuid not null references berths, passenger_id uuid not null references booking_passengers, locked boolean not null default false, unique (version_id, berth_id), unique (version_id, passenger_id));
create index on train_allocations (passenger_id);

create table hotels (id uuid primary key default gen_random_uuid(), yatra_id uuid not null references yatras on delete cascade, stay_id uuid not null references yatra_destinations on delete cascade, name text not null, address text, lat numeric(9,6), lng numeric(9,6), manager text, phone text, reception_phone text, floors int not null default 1, has_lift boolean not null default false, accessible boolean not null default false, check_in timestamptz, check_out timestamptz, vendor_id uuid references vendors, instructions text);
create table hotel_rooms (id uuid primary key default gen_random_uuid(), hotel_id uuid not null references hotels on delete cascade, number text not null, floor int not null, room_type text not null default 'Standard', ac boolean not null default false, capacity int not null check (capacity between 1 and 12), extra_beds int not null default 0, available boolean not null default true, unique (hotel_id, number));
create table room_allocations (id uuid primary key default gen_random_uuid(), version_id uuid not null references allocation_versions on delete cascade, stay_id uuid not null references yatra_destinations on delete cascade, room_id uuid not null references hotel_rooms, passenger_id uuid not null references booking_passengers, locked boolean not null default false, checked_in_at timestamptz, checked_out_at timestamptz, unique (version_id, stay_id, passenger_id));
create index on room_allocations (version_id, room_id); create index on room_allocations (passenger_id);

create table buses (id uuid primary key default gen_random_uuid(), yatra_id uuid not null references yatras on delete cascade, number int not null, registration text not null, seats int not null check (seats between 1 and 70), category text not null default 'Non-AC Seater', driver_name text, driver_phone text, vendor_id uuid references vendors, status text not null default 'active' check (status in ('active','breakdown','replaced')), replaced_by uuid references buses);
create unique index bus_number_active on buses (yatra_id, number) where status <> 'replaced';
create table bus_trips (id uuid primary key default gen_random_uuid(), stay_id uuid not null references yatra_destinations on delete cascade, bus_id uuid not null references buses, departs_at timestamptz, pickup text, parking text, tracking text not null default 'parked' check (tracking in ('approaching','parked','departed','delayed','unavailable')), unique (stay_id, bus_id));
create table bus_allocations (id uuid primary key default gen_random_uuid(), version_id uuid not null references allocation_versions on delete cascade, stay_id uuid not null references yatra_destinations on delete cascade, trip_id uuid not null references bus_trips, seat_no int not null check (seat_no > 0), passenger_id uuid not null references booking_passengers, locked boolean not null default false, unique (version_id, trip_id, seat_no), unique (version_id, stay_id, passenger_id));
create index on bus_allocations (passenger_id);

-- ---------- operations ----------
create table volunteer_assignments (id uuid primary key default gen_random_uuid(), profile_id uuid not null references profiles on delete cascade, yatra_id uuid not null references yatras on delete cascade, duty text not null check (duty in ('coach','bus','hotel','food','medical','general')), coach_id uuid references coaches on delete cascade, trip_id uuid references bus_trips on delete cascade, hotel_id uuid references hotels on delete cascade, from_day int not null default 1, to_day int not null default 99, status text not null default 'assigned' check (status in ('assigned','completed')));
create index on volunteer_assignments (profile_id);
create table passenger_qr_credentials (id uuid primary key default gen_random_uuid(), passenger_id uuid not null references booking_passengers on delete cascade, token text not null unique, revoked_at timestamptz);
create unique index one_live_card on passenger_qr_credentials (passenger_id) where revoked_at is null;
create table attendance_checkpoints (id uuid primary key default gen_random_uuid(), yatra_id uuid not null references yatras on delete cascade, seq int not null, name text not null, kind text not null check (kind in ('train','bus','bus_return','hotel_in','hotel_out','darshan','meal','custom')), stay_id uuid references yatra_destinations on delete cascade, day_no int not null, active boolean not null default true);
create table attendance_records (id uuid primary key default gen_random_uuid(), checkpoint_id uuid not null references attendance_checkpoints on delete cascade, passenger_id uuid not null references booking_passengers, status text not null check (status in ('present','excused','travelling_separately','medical_assistance','reported_missing')), method text not null default 'qr' check (method in ('qr','manual')), scanned_at timestamptz not null, by_id uuid references profiles, note text, unique (checkpoint_id, passenger_id));
create table attendance_scan_events (op_id uuid primary key, checkpoint_id uuid references attendance_checkpoints on delete cascade, passenger_id uuid references booking_passengers, result text not null, warning text, scanned_at timestamptz not null, by_id uuid references profiles, device text, offline boolean not null default false);
create table meal_schedules (id uuid primary key default gen_random_uuid(), yatra_id uuid not null references yatras on delete cascade, day_no int not null, meal text not null check (meal in ('breakfast','lunch','snacks','dinner','special','water')), at_time time not null, location text, menu text, actual_qty int, vendor_id uuid references vendors, unique (yatra_id, day_no, meal));
create table emergency_requests (id uuid primary key default gen_random_uuid(), ref text not null unique, yatra_id uuid not null references yatras, passenger_id uuid references booking_passengers, raised_by uuid references profiles, kind text not null check (kind in ('sos','medical','missing','assistance')), detail text, lat numeric(9,6), lng numeric(9,6), priority int not null default 1, status text not null default 'open' check (status in ('open','acknowledged','assigned','in_progress','resolved')), assigned_to uuid references profiles, resolved_at timestamptz, op_id uuid unique);
create table incident_updates (id uuid primary key default gen_random_uuid(), emergency_id uuid not null references emergency_requests on delete cascade, status text not null, note text, by_id uuid references profiles);
create table notification_templates (id uuid primary key default gen_random_uuid(), key text not null unique, title text not null, title_hi text not null, title_gu text not null, body text not null, body_hi text not null, body_gu text not null);
create table announcements (id uuid primary key default gen_random_uuid(), yatra_id uuid references yatras on delete cascade, title text not null, title_hi text, title_gu text, body text not null, body_hi text, body_gu text, target_type text not null check (target_type in ('all','yatra','destination','coach','bus','hotel','booking','passenger','volunteers','staff')), target_id uuid, channels text[] not null default '{inapp}', priority text not null default 'normal' check (priority in ('normal','high','emergency')), pinned boolean not null default false, needs_ack boolean not null default false, category text not null default 'general', status text not null default 'draft' check (status in ('draft','scheduled','sent')), send_at timestamptz, sent_at timestamptz);
create table announcement_recipients (announcement_id uuid references announcements on delete cascade, profile_id uuid references profiles on delete cascade, read_at timestamptz, ack_at timestamptz, primary key (announcement_id, profile_id));
create index on announcement_recipients (profile_id);
create table notification_deliveries (id uuid primary key default gen_random_uuid(), announcement_id uuid not null references announcements on delete cascade, channel text not null, recipient text not null, status text not null default 'queued' check (status in ('queued','sent','delivered','failed','read')), attempts int not null default 0, error text);
create index on notification_deliveries (announcement_id, status);
create table support_tickets (id uuid primary key default gen_random_uuid(), ref text not null unique, profile_id uuid references profiles, yatra_id uuid references yatras, kind text not null default 'support' check (kind in ('support','complaint','account_deletion')), subject text not null, body text not null default '', status text not null default 'open' check (status in ('open','in_progress','resolved','closed')), reply text);
create table lost_found_items (id uuid primary key default gen_random_uuid(), yatra_id uuid not null references yatras, kind text not null check (kind in ('lost','found')), item text not null, detail text, location text, contact text, reported_by uuid references profiles, status text not null default 'open' check (status in ('open','matched','returned')));
create table feedback (id uuid primary key default gen_random_uuid(), yatra_id uuid not null references yatras, profile_id uuid not null references profiles, rating int not null check (rating between 1 and 5), comment text, unique (yatra_id, profile_id));
create table gallery_media (id uuid primary key default gen_random_uuid(), yatra_id uuid references yatras on delete cascade, album text not null, caption text, media_type text not null default 'image' check (media_type in ('image','video')), motif text, file_id uuid, published boolean not null default true);

-- ---------- system ----------
create table file_objects (id uuid primary key default gen_random_uuid(), name text not null, mime text not null, size int not null check (size <= 10485760), scope text not null check (scope in ('public','private')), path text not null, owner_id uuid references profiles);
create table audit_logs (id bigint generated always as identity primary key, at timestamptz not null default now(), actor_id uuid references profiles on delete set null, action text not null, entity text not null, entity_id text, detail jsonb);
create index on audit_logs (at desc); create index on audit_logs (entity, entity_id);
create table background_jobs (id uuid primary key default gen_random_uuid(), kind text not null, params jsonb not null default '{}', status text not null default 'queued' check (status in ('queued','running','done','failed')), progress int not null default 0, total int not null default 0, file_path text, file_name text, error text, owner_id uuid references profiles);
create table import_jobs (id uuid primary key default gen_random_uuid(), kind text not null, yatra_id uuid references yatras, file_name text not null, sha256 text not null, rows jsonb not null, status text not null default 'staged' check (status in ('staged','committed','discarded')), summary jsonb not null default '{}', owner_id uuid references profiles);
create table idempotency_keys (key text primary key, profile_id uuid, response jsonb not null);

-- ---------- development only ----------
create table simulation_state (id int primary key default 1 check (id = 1), yatra_id uuid references yatras, phase text not null default 'registration_open', day_no int not null default 0, sim_time time not null default '09:00', clock_from timestamptz not null default now(), paused boolean not null default true, speed int not null default 60, stay_id uuid references yatra_destinations on delete set null, network_down boolean not null default false, fail_notifications boolean not null default false, revision bigint not null default 1);
create table demo_reset_history (id uuid primary key default gen_random_uuid(), scope text not null, by_name text, at timestamptz not null default now());
