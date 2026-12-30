-- Pictures, PDFs, sound and short videos on any record: signed booking forms, bills, vendor contracts, messages, hotels, buses, gallery.
create table attachments (id uuid primary key default gen_random_uuid(), yatra_id uuid references yatras on delete cascade, entity text not null check (entity in ('booking','announcement','expense','vendor','hotel','bus','gallery')), entity_id uuid not null, file_id uuid not null references file_objects, note text, created_by uuid references profiles, created_at timestamptz not null default now());
create index on attachments (entity, entity_id);
alter table attachments enable row level security; revoke all on attachments from authenticated, anon;

-- Cash handed to a staff member or volunteer for spending, and cash given back. It stays the samiti's cash until it is spent.
create table staff_advances (id uuid primary key default gen_random_uuid(), yatra_id uuid references yatras, profile_id uuid not null references profiles, kind text not null check (kind in ('given','returned')), amount_paise bigint not null check (amount_paise > 0), given_on date not null default current_date, remarks text, created_by uuid references profiles, created_at timestamptz not null default now());
create index on staff_advances (profile_id);
alter table staff_advances enable row level security; revoke all on staff_advances from authenticated, anon;

-- Whose money paid an expense: the office, cash given earlier to the person, or the person's own money (to be repaid).
alter table expenses add column paid_from text not null default 'office' check (paid_from in ('office','advance','own')), add column repaid_at timestamptz;
