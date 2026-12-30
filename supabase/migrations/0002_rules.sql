-- Timestamps + author columns on every business table, plus invariants the application can never bypass.
create or replace function app.touch() returns trigger language plpgsql as $$ begin new.updated_at := now(); return new; end $$;
do $$ declare t record; begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' loop
    execute format('alter table %I add column if not exists created_at timestamptz not null default now()', t.relname);
    execute format('alter table %I add column if not exists updated_at timestamptz not null default now()', t.relname);
    execute format('alter table %I add column if not exists created_by uuid', t.relname);
    execute format('create trigger touch before update on %I for each row execute function app.touch()', t.relname);
  end loop; end $$;

-- Concurrency-safe numbering: the row lock taken by the upsert serialises callers.
create or replace function app.next_no(k text) returns bigint language sql as $$
  insert into counters(key,value) values (k,1) on conflict (key) do update set value = counters.value + 1 returning value $$;
create or replace function app.next_ref(prefix text, yr int) returns text language sql as $$
  select prefix || '-' || yr || '-' || lpad(app.next_no(prefix || '-' || yr)::text, 6, '0') $$;

create or replace function app.seats_taken(cat uuid) returns int language sql stable as $$
  select count(*)::int from booking_passengers p join bookings b on b.id = p.booking_id
  where b.category_id = cat and p.status = 'active' and b.status in ('pending_verification','awaiting_payment','confirmed','partially_cancelled','completed') $$;
create or replace function app.seats_held(cat uuid, except_profile uuid default null) returns int language sql stable as $$
  select coalesce(sum(seats),0)::int from booking_holds where category_id = cat and expires_at > now() and (except_profile is null or profile_id is distinct from except_profile) $$;
-- Locks the category row, so two transactions can never both see the last seat.
create or replace function app.claim_seats(cat uuid, n int, prof uuid) returns void language plpgsql as $$
declare cap int; free int; begin
  select confirmed_capacity into cap from travel_categories where id = cat for update;
  free := cap - app.seats_taken(cat) - app.seats_held(cat, prof);
  if free < n then raise exception 'NO_CAPACITY: only % seat(s) left', greatest(free,0) using errcode = 'P0001'; end if;
end $$;

-- Single source of truth for booking balances.
create or replace function app.recalc_booking(b uuid) returns void language plpgsql as $$
declare rec bigint; begin
  select coalesce((select sum(amount_paise) from payments where booking_id=b and status='verified'),0)
       - coalesce((select sum(amount_paise) from refunds where booking_id=b and status='paid'),0)
       + coalesce((select sum(amount_paise) from booking_adjustments where booking_id=b and kind in ('split','merge')),0) into rec; -- zero-sum transfers between bookings
  update bookings set
    charges_paise = coalesce((select sum(fare_paise) from booking_passengers where booking_id=b and status='active'),0)
                  + coalesce((select sum(amount_paise) from booking_adjustments where booking_id=b and kind='other'),0),
    discount_paise = coalesce((select sum(amount_paise) from booking_adjustments where booking_id=b and kind='discount'),0),
    cancellation_paise = coalesce((select sum(amount_paise) from booking_adjustments where booking_id=b and kind='cancellation_charge'),0),
    received_paise = rec where id=b;
  update bookings set payment_status = case
    when received_paise <= 0 and exists (select 1 from refunds where booking_id=b and status='paid') then 'refunded'
    when received_paise <= 0 then 'unpaid' when balance_paise > 0 then 'partial' when balance_paise < 0 then 'overpaid' else 'paid' end where id=b;
end $$;

create or replace function app.is_reset() returns boolean language sql stable as $$ select coalesce(current_setting('app.demo_reset', true),'') = 'on' $$;
create or replace function app.immutable_ledger() returns trigger language plpgsql as $$ begin
  if app.is_reset() then return coalesce(new, old); end if;
  raise exception 'LEDGER_IMMUTABLE: posted financial records cannot be changed; post a reversal' using errcode='P0001'; end $$;
create trigger ledger_guard before update or delete on journal_lines for each row execute function app.immutable_ledger();
create trigger ledger_guard before update or delete on journal_entries for each row execute function app.immutable_ledger();
create or replace function app.payment_guard() returns trigger language plpgsql as $$ begin
  if app.is_reset() then return coalesce(new, old); end if;
  if tg_op = 'DELETE' then raise exception 'LEDGER_IMMUTABLE: payments cannot be deleted' using errcode='P0001'; end if;
  if new.amount_paise <> old.amount_paise or new.booking_id <> old.booking_id or (old.status='verified' and new.status not in ('verified','reversed')) or old.status = 'reversed'
    then raise exception 'LEDGER_IMMUTABLE: post a reversal instead' using errcode='P0001'; end if;
  return new; end $$;
create trigger payment_guard before update or delete on payments for each row execute function app.payment_guard();
create or replace function app.balanced() returns trigger language plpgsql as $$ begin
  if (select sum(debit_paise)-sum(credit_paise) from journal_lines where entry_id=new.entry_id) <> 0
    then raise exception 'UNBALANCED: journal entry does not balance' using errcode='P0001'; end if; return null; end $$;
create constraint trigger balanced after insert on journal_lines deferrable initially deferred for each row execute function app.balanced();

create or replace function app.room_guard() returns trigger language plpgsql as $$
declare cap int; used int; begin
  if app.is_reset() then return new; end if;
  select capacity + extra_beds into cap from hotel_rooms where id=new.room_id for update;
  select count(*) into used from room_allocations where version_id=new.version_id and room_id=new.room_id and id<>new.id;
  if used >= cap then raise exception 'ROOM_FULL: room is already at capacity' using errcode='P0001'; end if; return new; end $$;
create trigger room_guard before insert or update of room_id on room_allocations for each row execute function app.room_guard();
create or replace function app.berth_guard() returns trigger language plpgsql as $$ begin
  if app.is_reset() then return new; end if;
  if not exists (select 1 from berths b join coaches c on c.id=b.coach_id join booking_passengers p on p.id=new.passenger_id join bookings k on k.id=p.booking_id
     where b.id=new.berth_id and c.confirmed and b.state in ('available','assistance') and c.category_id=k.category_id and p.status='active')
  then raise exception 'BERTH_INVALID: berth is blocked, unconfirmed or in another travel category' using errcode='P0001'; end if; return new; end $$;
create trigger berth_guard before insert or update of berth_id on train_allocations for each row execute function app.berth_guard();
create or replace function app.seat_guard() returns trigger language plpgsql as $$ begin
  if app.is_reset() then return new; end if;
  if not exists (select 1 from bus_trips t join buses b on b.id=t.bus_id where t.id=new.trip_id and t.stay_id=new.stay_id and new.seat_no<=b.seats)
  then raise exception 'SEAT_INVALID: seat does not exist on this bus' using errcode='P0001'; end if; return new; end $$;
create trigger seat_guard before insert or update of seat_no, trip_id on bus_allocations for each row execute function app.seat_guard();
create or replace function app.audit_guard() returns trigger language plpgsql as $$ begin
  if app.is_reset() then return old; end if; raise exception 'AUDIT_IMMUTABLE' using errcode='P0001'; end $$;
create trigger audit_guard before delete on audit_logs for each row execute function app.audit_guard();

-- ---------- permission helpers ----------
create or replace function app.uid() returns uuid language sql stable as $$ select nullif(nullif(current_setting('request.jwt.claims', true),'')::jsonb->>'sub','')::uuid $$;
create or replace function app.has_perm(p uuid, perm text) returns boolean language sql stable security definer set search_path=public as $$
  select exists (select 1 from user_roles u join role_permissions r on r.role_id=u.role_id where u.profile_id=p and r.permission=perm) $$;
-- Passengers a person may see: everything with passenger.view, own/family bookings, or passengers on an assigned duty.
create or replace function app.visible_passengers(p uuid) returns setof uuid language sql stable security definer set search_path=public as $$
  select bp.id from booking_passengers bp where app.has_perm(p,'passenger.view')
  union select bp.id from booking_passengers bp join booking_access a on a.booking_id=bp.booking_id where a.profile_id=p and a.revoked_at is null
  union select ta.passenger_id from volunteer_assignments v join berths b on b.coach_id=v.coach_id join train_allocations ta on ta.berth_id=b.id join allocation_versions av on av.id=ta.version_id and av.status='published' where v.profile_id=p and v.duty='coach' and v.status='assigned'
  union select ba.passenger_id from volunteer_assignments v join bus_allocations ba on ba.trip_id=v.trip_id join allocation_versions av on av.id=ba.version_id and av.status='published' where v.profile_id=p and v.duty='bus' and v.status='assigned'
  union select ra.passenger_id from volunteer_assignments v join hotel_rooms r on r.hotel_id=v.hotel_id join room_allocations ra on ra.room_id=r.id join allocation_versions av on av.id=ra.version_id and av.status='published' where v.profile_id=p and v.duty='hotel' and v.status='assigned' $$;
