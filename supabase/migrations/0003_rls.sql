-- Row Level Security. Every table is default-deny; only the reads below are opened to signed-in users.
-- All writes go through the backend, which checks permissions first and runs as the table owner.
do $$ begin
  if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
  if not exists (select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
end $$;
create or replace function app.my_bookings() returns setof uuid language sql stable security definer set search_path=public as $$
  select booking_id from booking_access where profile_id = app.uid() and revoked_at is null $$;
grant usage on schema public, app to authenticated, anon;
do $$ declare t record; begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' loop
    execute format('alter table %I enable row level security', t.relname);
    execute format('revoke all on %I from authenticated, anon', t.relname);
  end loop; end $$;
do $$ declare t text; begin
  foreach t in array array['yatras','destinations','yatra_destinations','boarding_stations','yatra_boarding_stations','travel_categories','itinerary_days','itinerary_activities','bookings','booking_passengers','payments','receipts','refunds','passenger_profiles','announcement_recipients','emergency_requests','profiles','expenses','vendors','audit_logs','passenger_documents'] loop
    execute format('grant select on %I to authenticated', t); end loop; end $$;
grant select on yatras to anon;
create policy public_yatras on yatras for select using (public_visible and status not in ('draft','archived') or app.has_perm(app.uid(),'yatra.view'));
do $$ declare t text; begin foreach t in array array['destinations','yatra_destinations','boarding_stations','yatra_boarding_stations','travel_categories','itinerary_days','itinerary_activities'] loop
  execute format('create policy reference_read on %I for select to authenticated using (true)', t); end loop; end $$;
create policy own_profile on profiles for select to authenticated using (id = app.uid() or app.has_perm(app.uid(),'staff.view'));
create policy booking_read on bookings for select to authenticated using (app.has_perm(app.uid(),'booking.view') or id in (select app.my_bookings()));
create policy passenger_read on booking_passengers for select to authenticated using (id in (select app.visible_passengers(app.uid())));
create policy document_read on passenger_documents for select to authenticated using (app.has_perm(app.uid(),'document.view'));
create policy payment_read on payments for select to authenticated using (app.has_perm(app.uid(),'payment.view') or booking_id in (select app.my_bookings()));
create policy refund_read on refunds for select to authenticated using (app.has_perm(app.uid(),'refund.view') or booking_id in (select app.my_bookings()));
create policy receipt_read on receipts for select to authenticated using (exists (select 1 from payments p where p.id=payment_id));
create policy saved_family on passenger_profiles for select to authenticated using (owner_id = app.uid());
create policy own_notices on announcement_recipients for select to authenticated using (profile_id = app.uid());
create policy sos_read on emergency_requests for select to authenticated using (raised_by = app.uid() or assigned_to = app.uid() or app.has_perm(app.uid(),'emergency.view'));
create policy expense_read on expenses for select to authenticated using (submitted_by = app.uid() or app.has_perm(app.uid(),'expense.view'));
create policy vendor_read on vendors for select to authenticated using (app.has_perm(app.uid(),'vendor.view'));
create policy audit_read on audit_logs for select to authenticated using (app.has_perm(app.uid(),'audit.view'));
