-- Photos the office puts on the public website. Not linked by a foreign key, so clearing practice bookings never removes them.
create table website_photos (
  id uuid primary key default gen_random_uuid(), place text not null check (place in ('hero','work','past','yatra')), yatra_id uuid,
  title text, title_hi text, title_gu text, text text, text_hi text, text_gu text, seq int not null default 0, version int not null default 1,
  created_by uuid, created_at timestamptz not null default now(), check ((place='yatra') = (yatra_id is not null)));
create index on website_photos (place, seq);
alter table website_photos enable row level security; revoke all on website_photos from authenticated, anon;
