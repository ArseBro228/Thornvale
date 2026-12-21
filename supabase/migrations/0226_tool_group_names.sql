-- v0.31.7: Ukrainian for the tool group names in item filters (every crafting tool showed as "Tools") and the patch note.
-- Texts only; re-runnable.
with t(k, uk, src) as (values
  ('Pickaxes', 'Кайла', 'Pickaxes'),
  ('Woodaxes', 'Сокири лісоруба', 'Woodaxes'),
  ('Sickles', 'Серпи', 'Sickles'),
  ('Skinning knives', 'Ножі для свіжування', 'Skinning knives'),
  ('Smithing hammers', 'Ковальські молоти', 'Smithing hammers'),
  ('Carpenter''s saws', 'Теслярські пилки', 'Carpenter''s saws'),
  ('Tanner''s knives', 'Ножі шкіряника', 'Tanner''s knives'),
  ('Tailor''s needles', 'Кравецькі голки', 'Tailor''s needles'),
  ('Mortars and pestles', 'Ступки з товкачиками', 'Mortars and pestles'),
  ('Gem chisels', 'Різці для самоцвітів', 'Gem chisels'),
  ('Enchanter''s rods', 'Жезли зачарувальника', 'Enchanter''s rods'),
  ('Tools', 'Інструменти', 'Tools'),
  ('Tool filter fix', 'Виправлено фільтр інструментів', 'Tool filter fix'),
  ('Fixed: in the tool filters of the bag, the workshops and the auction house, every crafting tool (hammers, saws, needles, knives, mortars, chisels, rods) showed up as "Tools". Each kind now has its own name.', 'Виправлено: у фільтрах інструментів у сумці, майстернях і на аукціоні кожен ремісничий інструмент (молоти, пилки, голки, ножі, ступки, різці, жезли) показувався як «Інструменти». Тепер кожен вид має власну назву.', 'Fixed: in the tool filters of the bag, the workshops and the auction house, every crafting tool (hammers, saws, needles, knives, mortars, chisels, rods) showed up as "Tools". Each kind now has its own name.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.31.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
