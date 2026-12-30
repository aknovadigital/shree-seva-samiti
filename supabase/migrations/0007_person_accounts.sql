-- Accounts for each yatri: who paid, who still owes, money moved to another yatri (JV), office expenses,
-- vouchers, and a record of every berth, room and bus seat emptied by a cancellation.
alter table booking_passengers add column cancel_fee_paise bigint not null default 0 check (cancel_fee_paise >= 0), add column cancelled_at timestamptz, add column cancel_reason text;
alter table payments add column people jsonb;
alter table refunds add column passenger_id uuid references booking_passengers, add column remarks text, add column txn_ref text;
alter table expenses alter column yatra_id drop not null; -- no yatra means an office expense

create table money_transfers (id uuid primary key default gen_random_uuid(), ref text not null unique, yatra_id uuid not null references yatras, to_yatra_id uuid not null references yatras,
  from_booking_id uuid not null references bookings, from_passenger_id uuid not null references booking_passengers, to_booking_id uuid not null references bookings, to_passenger_id uuid not null references booking_passengers,
  amount_paise bigint not null check (amount_paise > 0), reason text not null, reverses uuid unique references money_transfers, created_at timestamptz not null default now(), created_by uuid references profiles, check (from_passenger_id <> to_passenger_id));
create index on money_transfers (from_booking_id); create index on money_transfers (to_booking_id); create index on money_transfers (yatra_id);
-- Every rupee of a booking belongs to one person of that booking.
create table passenger_money (id uuid primary key default gen_random_uuid(), passenger_id uuid not null references booking_passengers on delete cascade, amount_paise bigint not null check (amount_paise <> 0),
  kind text not null check (kind in ('payment','payment_reversal','refund','transfer','auto')), source_id uuid, created_at timestamptz not null default now());
create index on passenger_money (passenger_id); create index on passenger_money (source_id);
create table cancelled_places (id uuid primary key default gen_random_uuid(), yatra_id uuid not null references yatras on delete cascade, passenger_id uuid not null references booking_passengers on delete cascade,
  kind text not null check (kind in ('train','hotel','bus')), destination text, place text not null, seat text not null, detail text, place_id uuid not null, seat_no int, emptied_at timestamptz not null default now());
create index on cancelled_places (yatra_id);
create table vouchers (id uuid primary key default gen_random_uuid(), ref text not null unique, yatra_id uuid references yatras, voucher_date date not null, debit_code text not null references financial_accounts(code), credit_code text not null references financial_accounts(code),
  amount_paise bigint not null check (amount_paise > 0), remarks text not null, reverses uuid unique references vouchers, created_at timestamptz not null default now(), created_by uuid references profiles, check (debit_code <> credit_code));
do $$ declare t text; begin foreach t in array array['money_transfers','passenger_money','cancelled_places','vouchers'] loop
  execute format('alter table %I enable row level security', t); execute format('revoke all on %I from authenticated, anon', t); end loop;
  foreach t in array array['money_transfers','vouchers'] loop execute format('create trigger ledger_guard before update or delete on %I for each row execute function app.immutable_ledger()', t); end loop; end $$;

-- What each person owes, has paid, and has free to refund or move.
create view person_accounts with (security_invoker = true) as
with d as (select p.id, p.booking_id, p.yatra_id, p.status, p.fare_paise, p.cancel_fee_paise,
    sum(p.fare_paise) filter (where p.status='active') over (partition by p.booking_id) total,
    sum(case when p.status='active' then p.fare_paise else 0 end) over (partition by p.booking_id order by p.seq, p.id) upto,
    b.charges_paise - b.discount_paise net from booking_passengers p join bookings b on b.id=p.booking_id),
 due as (select id, booking_id, yatra_id, case status when 'active' then case when total > 0 then round(net::numeric*upto/total) - round(net::numeric*(upto-fare_paise)/total) else 0 end when 'cancelled' then cancel_fee_paise else 0 end::bigint due_paise from d),
 paid as (select passenger_id, sum(amount_paise)::bigint n from passenger_money group by 1),
 held as (select passenger_id, sum(amount_paise)::bigint n from refunds where status in ('requested','approved') and passenger_id is not null group by 1)
select due.id, due.booking_id, due.yatra_id, due.due_paise, coalesce(paid.n,0)::bigint paid_paise, (due.due_paise - coalesce(paid.n,0))::bigint balance_paise,
  coalesce(held.n,0)::bigint refund_open_paise, greatest(coalesce(paid.n,0) - due.due_paise - coalesce(held.n,0), 0)::bigint free_paise
from due left join paid on paid.passenger_id=due.id left join held on held.passenger_id=due.id;

-- Money that nobody was named for is shared by what each person still owes. Money taken out comes first from people with extra.
create or replace function app.settle_people(b uuid, k text, src uuid) returns void language plpgsql as $$
declare diff bigint; pend bigint; part bigint; places int; begin
  select (select received_paise from bookings where id=b) - coalesce(sum(m.amount_paise),0) into diff from passenger_money m join booking_passengers p on p.id=m.passenger_id where p.booking_id=b;
  if diff = 0 then return; end if;
  if diff > 0 then
    select coalesce(sum(balance_paise),0) into pend from person_accounts where booking_id=b and balance_paise > 0; part := least(diff, pend);
    -- Shared in whole rupees whenever every balance is in whole rupees.
    select case when part % 100 = 0 and bool_and(balance_paise % 100 = 0) then -2 else 0 end into places from person_accounts where booking_id=b and balance_paise > 0;
    if part > 0 then insert into passenger_money(passenger_id,amount_paise,kind,source_id) select id, n, k, src from (select a.id, round(part::numeric*sum(balance_paise) over w/pend, places) - round(part::numeric*(sum(balance_paise) over w - balance_paise)/pend, places) n from person_accounts a join booking_passengers p on p.id=a.id where a.booking_id=b and balance_paise > 0 window w as (order by p.seq, a.id)) x where n <> 0; end if;
    if diff > part then insert into passenger_money(passenger_id,amount_paise,kind,source_id) select id, diff-part, k, src from booking_passengers where booking_id=b and status<>'replaced' order by status, seq limit 1; end if;
  else
    diff := -diff; select coalesce(sum(-balance_paise),0) into pend from person_accounts where booking_id=b and balance_paise < 0; part := least(diff, pend);
    if part > 0 then insert into passenger_money(passenger_id,amount_paise,kind,source_id) select id, -n, k, src from (select a.id, round(part::numeric*sum(-balance_paise) over w/pend) - round(part::numeric*(sum(-balance_paise) over w + balance_paise)/pend) n from person_accounts a join booking_passengers p on p.id=a.id where a.booking_id=b and balance_paise < 0 window w as (order by p.seq, a.id)) x where n <> 0; end if;
    diff := diff - part; if diff > 0 then select coalesce(sum(paid_paise),0) into pend from person_accounts where booking_id=b and paid_paise > 0;
      if pend > 0 then insert into passenger_money(passenger_id,amount_paise,kind,source_id) select id, -n, k, src from (select a.id, round(diff::numeric*sum(paid_paise) over w/pend) - round(diff::numeric*(sum(paid_paise) over w - paid_paise)/pend) n from person_accounts a join booking_passengers p on p.id=a.id where a.booking_id=b and paid_paise > 0 window w as (order by p.seq, a.id)) x where n <> 0; end if; end if;
  end if; end $$;

drop function app.recalc_booking(uuid);
create function app.recalc_booking(b uuid, k text default 'auto', src uuid default null) returns void language plpgsql as $$
declare rec bigint; fares bigint; begin
  select coalesce((select sum(amount_paise) from payments where booking_id=b and status='verified'),0)
       - coalesce((select sum(amount_paise) from refunds where booking_id=b and status='paid'),0)
       + coalesce((select sum(amount_paise) from money_transfers where to_booking_id=b),0) - coalesce((select sum(amount_paise) from money_transfers where from_booking_id=b),0)
       + coalesce((select sum(amount_paise) from booking_adjustments where booking_id=b and kind in ('split','merge')),0) into rec; -- zero-sum moves between bookings
  fares := coalesce((select sum(fare_paise) from booking_passengers where booking_id=b and status='active'),0) + coalesce((select sum(amount_paise) from booking_adjustments where booking_id=b and kind='other'),0);
  update bookings set charges_paise = fares,
    -- A discount can never be more than the fares left after a cancellation, or it would be refunded as money.
    discount_paise = greatest(0, least(fares, coalesce((select sum(amount_paise) from booking_adjustments where booking_id=b and kind='discount'),0))),
    cancellation_paise = coalesce((select sum(amount_paise) from booking_adjustments where booking_id=b and kind='cancellation_charge'),0),
    received_paise = rec where id=b;
  update bookings set payment_status = case
    when received_paise <= 0 and exists (select 1 from refunds where booking_id=b and status='paid') then 'refunded'
    when received_paise <= 0 then 'unpaid' when balance_paise > 0 then 'partial' when balance_paise < 0 then 'overpaid' else 'paid' end where id=b;
  perform app.settle_people(b, k, src);
end $$;

-- Records made before this version.
update booking_passengers p set cancelled_at=coalesce(p.updated_at, now()), cancel_fee_paise=coalesce((select sum(amount_paise) from booking_adjustments a where a.booking_id=p.booking_id and a.kind='cancellation_charge'),0) / greatest(1,(select count(*) from booking_passengers x where x.booking_id=p.booking_id and x.status='cancelled')) where p.status='cancelled';
insert into financial_accounts(code,name,kind) select * from (values ('VENDOR','Vendor payments','expense'),('OFFICE','Office expenses','expense'),('DONATION','Donations','income'),('OTHER_INCOME','Other income','income'),('TRANSFER','Transfers between yatras','liability'),('FUND','Samiti fund (opening balance)','liability'),('DEPOSIT','Deposits given','asset'),('LOAN','Loans taken','liability')) v where exists (select 1 from financial_accounts) on conflict (code) do nothing;
select app.recalc_booking(id) from bookings;
