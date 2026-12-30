-- The picture itself is a private file named after the yatri number; the table only records that it exists.
alter table booking_passengers add column photo_at timestamptz;
