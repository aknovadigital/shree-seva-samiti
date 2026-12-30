-- Feature switches for one login. A row here overrides what the person's roles give.
create table profile_permissions (
  profile_id uuid not null references profiles on delete cascade, permission text not null references permissions on delete cascade,
  allowed boolean not null, set_by uuid references profiles on delete set null, set_at timestamptz not null default now(), primary key (profile_id, permission));
alter table profile_permissions enable row level security;
-- Switching off "view" switches off the whole feature.
create or replace function app.has_perm(p uuid, perm text) returns boolean language sql stable security definer set search_path=public as $$
  select not exists (select 1 from profile_permissions o where o.profile_id=p and not o.allowed and o.permission in (perm, split_part(perm,'.',1)||'.view'))
    and (exists (select 1 from user_roles u join role_permissions r on r.role_id=u.role_id where u.profile_id=p and r.permission=perm)
      or exists (select 1 from profile_permissions o where o.profile_id=p and o.allowed and o.permission=perm)) $$;
