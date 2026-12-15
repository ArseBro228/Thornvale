-- v0.26.0: a way off the beach.
-- The Wreck of the Gull (0163, v0.22.8) was added to the Vale without a path to anywhere, so a new hero
-- could fight there but never walk or travel away ("No path leads there from here"). It is now a short
-- walk up the shingle to Hearthmoor's gate. Re-runnable.

insert into public.zone_paths (a, b, seconds)
select 'gull_wreck', 'hearthmoor', 60
 where exists (select 1 from public.zones where id = 'gull_wreck')
   and not exists (select 1 from public.zone_paths p
                    where (p.a = 'gull_wreck' and p.b = 'hearthmoor') or (p.a = 'hearthmoor' and p.b = 'gull_wreck'));

-- ---- Ukrainian ----
with t(k, uk, src) as (values
  ('A way off the beach', 'Шлях із пляжу', 'A way off the beach'),
  ('New heroes could not leave the Wreck of the Gull: no path led from the beach anywhere else, so walking and travelling from there failed. The wreck is now a one-minute walk from Hearthmoor, and heroes already stuck there can walk to town at once.',
   'Нові герої не могли покинути Уламки «Чайки»: з пляжу не вела жодна стежка, тож ходити й мандрувати звідти не вдавалося. Тепер від уламків до Гартмура одна хвилина пішки, і герої, що застрягли там, можуть одразу піти до міста.',
   'New heroes could not leave the Wreck of the Gull: no path led from the beach anywhere else, so walking and travelling from there failed. The wreck is now a one-minute walk from Hearthmoor, and heroes already stuck there can walk to town at once.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.26.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
