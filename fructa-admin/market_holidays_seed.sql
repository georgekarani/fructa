-- Optional: seed market.holidays without opening admin. The Config page offers
-- the same rows as the key's default (Market calendar, Public holidays).
-- Publish the snapshot afterwards so devices pick it up.
insert into public.app_config (key, value, description) values (
  'market.holidays',
  '[
    {"date": "2026-10-20", "name": "Mashujaa Day", "kind": "fixed", "confirmed": true},
    {"date": "2026-12-12", "name": "Jamhuri Day", "kind": "fixed", "confirmed": true},
    {"date": "2026-12-25", "name": "Christmas Day", "kind": "fixed", "confirmed": true},
    {"date": "2026-12-26", "name": "Boxing Day", "kind": "fixed", "confirmed": true},
    {"date": "2027-01-01", "name": "New Year''s Day", "kind": "fixed", "confirmed": true}
  ]'::jsonb,
  'NSE closed days on top of weekends; only confirmed rows close the market in the app'
);
