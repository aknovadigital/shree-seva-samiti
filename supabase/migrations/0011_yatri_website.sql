-- Bookings made on the yatri website: what was accepted and when, corrections asked by the office, and payment screenshots.
alter table bookings drop constraint bookings_source_check;
alter table bookings add constraint bookings_source_check check (source in ('website','android','office','telephone','whatsapp','volunteer','reference','other'));
alter table bookings add column terms_accepted_at timestamptz, add column terms_text text, add column correction_note text, add column corrected_at timestamptz;
alter table attachments drop constraint attachments_entity_check;
alter table attachments add constraint attachments_entity_check check (entity in ('booking','announcement','expense','vendor','hotel','bus','gallery','payment'));
