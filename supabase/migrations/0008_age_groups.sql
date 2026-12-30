-- Child: under 5. Minor: 5 to 9. Full ticket: 10 and above. The limits can be changed for each yatra.
-- Only full tickets get a berth and count against the berths of a coach.
alter table yatras add column minor_max_age int not null default 9, add column minor_bus_seat boolean not null default true;
alter table yatras alter column child_max_age set default 4; update yatras set child_max_age=4;
alter table yatras add constraint age_limits check (child_max_age between 0 and 30 and minor_max_age >= child_max_age and minor_max_age <= 30);
alter table travel_categories add column minor_paise bigint check (minor_paise >= 0); update travel_categories set minor_paise=child_paise;
create function app.default_minor_fare() returns trigger language plpgsql as $$ begin new.minor_paise := coalesce(new.minor_paise, new.child_paise); return new; end $$;
create trigger default_minor_fare before insert or update on travel_categories for each row execute function app.default_minor_fare();
alter table booking_passengers add column ticket text not null default 'full' check (ticket in ('full','minor','child'));
create function app.ticket_for(y uuid, age int) returns text language sql stable as $$ select case when age <= child_max_age then 'child' when age <= minor_max_age then 'minor' else 'full' end from yatras where id=y $$;
create function app.set_ticket() returns trigger language plpgsql as $$ begin new.ticket := app.ticket_for(new.yatra_id, new.age); return new; end $$;
create trigger set_ticket before insert or update of age on booking_passengers for each row execute function app.set_ticket();
update booking_passengers set age=age;
create index on booking_passengers (yatra_id, ticket);

create or replace function app.seats_taken(cat uuid) returns int language sql stable as $$
  select count(*)::int from booking_passengers p join bookings b on b.id = p.booking_id
  where b.category_id = cat and p.status = 'active' and p.ticket = 'full' and b.status in ('pending_verification','awaiting_payment','confirmed','partially_cancelled','completed') $$;
create function app.no_berth_guard() returns trigger language plpgsql as $$ begin
  if (select ticket from booking_passengers where id=new.passenger_id) <> 'full' then raise exception 'NO_BERTH: minors and children do not get a berth' using errcode='P0001'; end if; return new; end $$;
delete from train_allocations t using booking_passengers p where p.id=t.passenger_id and p.ticket<>'full';
create trigger no_berth_guard before insert or update of passenger_id on train_allocations for each row execute function app.no_berth_guard();

-- A minor or child without a place of their own travels with the family, so the volunteer of that coach or bus must see them too.
create or replace function app.visible_passengers(p uuid) returns setof uuid language sql stable security definer set search_path=public as $$
  with own as (select bp.id from booking_passengers bp where app.has_perm(p,'passenger.view')
    union select bp.id from booking_passengers bp join booking_access a on a.booking_id=bp.booking_id where a.profile_id=p and a.revoked_at is null),
  seat as (select ta.passenger_id id from volunteer_assignments v join berths b on b.coach_id=v.coach_id join train_allocations ta on ta.berth_id=b.id join allocation_versions av on av.id=ta.version_id and av.status='published' where v.profile_id=p and v.duty='coach' and v.status='assigned'
    union select ba.passenger_id from volunteer_assignments v join bus_allocations ba on ba.trip_id=v.trip_id join allocation_versions av on av.id=ba.version_id and av.status='published' where v.profile_id=p and v.duty='bus' and v.status='assigned')
  select id from own union select id from seat
  union select k.id from booking_passengers k join (select distinct x.booking_id from seat join booking_passengers x on x.id=seat.id) f on f.booking_id=k.booking_id where k.ticket<>'full' and k.status='active'
  union select ra.passenger_id from volunteer_assignments v join hotel_rooms r on r.hotel_id=v.hotel_id join room_allocations ra on ra.room_id=r.id join allocation_versions av on av.id=ra.version_id and av.status='published' where v.profile_id=p and v.duty='hotel' and v.status='assigned' $$;
