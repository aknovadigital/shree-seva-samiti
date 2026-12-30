-- Running yatri number (1, 2, 3 ...) across the whole yatra, form number per booking, and bus on/off per destination.
alter table booking_passengers add column yatri_seq int;
alter table yatra_destinations add column bus_provided boolean not null default true;
update booking_passengers p set yatri_seq = x.n from (select id, row_number() over (partition by yatra_id order by yatri_no) n from booking_passengers) x where x.id = p.id;
create unique index yatri_seq_once on booking_passengers (yatra_id, yatri_seq);

-- Always the next number, whichever form the person is added to. Numbers of cancelled people are never given again.
create or replace function app.number_passenger() returns trigger language plpgsql as $$
begin
  if new.yatri_seq is null then
    perform pg_advisory_xact_lock(hashtextextended('yatri:' || new.yatra_id, 0));
    select coalesce(max(yatri_seq), 0) + 1 into new.yatri_seq from booking_passengers where yatra_id = new.yatra_id;
  end if;
  return new;
end $$;
create trigger number_passenger before insert on booking_passengers for each row execute function app.number_passenger();
create or replace function app.keep_yatri_seq() returns trigger language plpgsql as $$
begin raise exception 'A yatri number cannot be changed' using errcode = 'P0001'; end $$;
create trigger keep_yatri_seq before update of yatri_seq on booking_passengers for each row when (old.yatri_seq is not null and new.yatri_seq is distinct from old.yatri_seq) execute function app.keep_yatri_seq();

-- Form number: what the office typed, or the next free number when left empty.
update bookings b set form_no = x.n::text from (select id, row_number() over (partition by yatra_id order by ref) n from bookings) x where x.id = b.id and b.form_no is null
  and not exists (select 1 from bookings o where o.yatra_id = b.yatra_id and o.form_no = x.n::text);
create or replace function app.number_form() returns trigger language plpgsql as $$
begin
  new.form_no := nullif(trim(new.form_no), '');
  if new.form_no is null then
    perform pg_advisory_xact_lock(hashtextextended('form:' || new.yatra_id, 0));
    select coalesce(max(form_no::int), 0) + 1 into new.form_no from bookings where yatra_id = new.yatra_id and form_no ~ '^[0-9]{1,8}$';
  end if;
  return new;
end $$;
create trigger number_form before insert on bookings for each row execute function app.number_form();
create unique index form_no_once on bookings (yatra_id, form_no);
