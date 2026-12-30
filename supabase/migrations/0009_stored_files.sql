-- Copy of private photos and documents, used only by a hosted server whose disk is emptied at every restart.
create table app.stored_files (path text primary key, data bytea not null, at timestamptz not null default now());
revoke all on app.stored_files from public;
