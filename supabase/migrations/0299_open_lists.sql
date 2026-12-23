-- v0.39.1: two lists of the game that players could not read.
-- kin_spoils (what each kind of monster leaves, 0282) and sea_waters (the waters of the sea, 0278) have the policy
-- "content is public", but no SELECT for players: new tables on Supabase no longer get that by themselves. So the page
-- was refused, the sea stayed empty and the window of a monster did not say what it leaves. Safe to run again.

grant select on public.kin_spoils, public.sea_waters to anon, authenticated;
-- ---- Ukrainian (written by scripts/l10n0299/gen.mjs) ----
-- Interface, patch notes and journal lines (5)
with t(k, uk, src) as (values
  ('Clear Waters', 'Чисті води', 'Clear Waters'),
  ('Fixed: the waters of the sea did not load on the map, so a captain sailed without a chart.', 'Виправлено: води моря не завантажувалися на мапу, тож капітани пливли без карти.', 'Fixed: the waters of the sea did not load on the map, so a captain sailed without a chart.'),
  ('Fixed: the window of a monster tells you what materials it leaves.', 'Виправлено: вікно монстра показує, які матеріали з нього лишаються.', 'Fixed: the window of a monster tells you what materials it leaves.'),
  ('Fixed: a black screen for players who opened the game in the seconds in which a new version came out. If a file of the game is missing at the start, the game fetches it again and starts by itself.', 'Виправлено: чорний екран у тих, хто відкривав гру в ті секунди, коли виходила нова версія. Якщо на старті бракує якогось файлу гри, гра завантажує його знову й запускається сама.', 'Fixed: a black screen for players who opened the game in the seconds in which a new version came out. If a file of the game is missing at the start, the game fetches it again and starts by itself.'),
  ('The bar that tells you about a new version comes a minute later, when the new version has reached every server.', 'Смужка про вихід нової версії з''являється на хвилину пізніше, коли нова версія вже є на всіх серверах.', 'The bar that tells you about a new version comes a minute later, when the new version has reached every server.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.39.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
