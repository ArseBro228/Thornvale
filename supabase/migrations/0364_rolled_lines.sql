-- The item card says what a rarity changes.
--
-- A legendary or mythical piece (a tool from epic) has its own lines rolled stronger. To show a line with and without that,
-- the card needs the lines the piece was rolled with, apart from what enchanting, runes, temper and heart added. They are
-- sent with an epic or better piece. Nothing about rolling or about any number changes.
--
-- It runs in one transaction and may be run again.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

create or replace function public.rolled_lines(i public.inventory) returns jsonb language sql immutable set search_path = public as $$
  select case when i.rarity in ('epic', 'legendary', 'mythical') then coalesce((
    select jsonb_object_agg(x.k, x.v) from (
      select b.key k, round(b.value::numeric - coalesce((i.ench ->> b.key)::numeric, 0) - coalesce((i.rune_bonus ->> b.key)::numeric, 0)
                            - coalesce((i.temper_bonus ->> b.key)::numeric, 0) - coalesce((i.heart_bonus ->> b.key)::numeric, 0), 4) v
        from jsonb_each_text(case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}'::jsonb end) b
       where b.key not like 'grand:%' and b.key not like 'word:%') x
     where x.v <> 0), '{}'::jsonb) end
$$;
revoke all on function public.rolled_lines(public.inventory) from public, anon, authenticated;

select pg_temp.patch('public.inv_row(public.inventory, public.item_templates, text)', '''temper_bonus'', i.temper_bonus, ''bonus'', i.bonus,',
  '''temper_bonus'', i.temper_bonus, ''bonus'', i.bonus, ''rolled'', public.rolled_lines(i),');
select pg_temp.patch('public.auction_entry(public.auction_listings)', '''temper_bonus'', i.temper_bonus, ''bonus'', i.bonus,',
  '''temper_bonus'', i.temper_bonus, ''bonus'', i.bonus, ''rolled'', public.rolled_lines(i),');
-- the kept copies of a bag are made anew when this one changes, too
select pg_temp.patch('public.inv_rules()', '''curse_lift_cost_v0110'']', '''curse_lift_cost_v0110'', ''rolled_lines'']');
-- ---- Ukrainian (written by npm run l10n -- 0364) ----
drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\{\{([^}]+)\}\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;
-- Twenty texts and more by one hand within a second came with a file (Localization tab): they are corrected like those of a migration.
drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;

-- Interface, patch notes and journal lines (12)
with t(k, uk, src) as (values
  ('What the rarity does: {0}', 'Що дає рідкісність: {0}', 'What the rarity does: {0}'),
  ('Work lines at this rarity: {0}.', 'Робочих рядків за такої рідкісності: {0}.', 'Work lines at this rarity: {0}.'),
  ('No work lines at this rarity.', 'За такої рідкісності робочих рядків немає.', 'No work lines at this rarity.'),
  ('{0} Rarity does not change the tool’s tier or power.', '{0} Ранг і силу інструмента рідкісність не змінює.', '{0} Rarity does not change the tool’s tier or power.'),
  ('Rarities above the pattern’s own {0}: {1}. Base stats +{2}%.', 'Щаблів вище за рідкісність креслення ({0}): {1}. Основні показники +{2}%.', 'Rarities above the pattern’s own {0}: {1}. Base stats +{2}%.'),
  ('Junk made of a better pattern: base stats −{0}%.', 'Мотлох із кращого креслення: основні показники −{0}%.', 'Junk made of a better pattern: base stats −{0}%.'),
  ('This is the pattern’s own rarity: base stats as they are.', 'Це рідкісність самого креслення: основні показники без змін.', 'This is the pattern’s own rarity: base stats as they are.'),
  ('(rounding leaves it the same)', '(після округлення не змінюється)', '(rounding leaves it the same)'),
  ('Random bonus lines at this rarity: {0}.', 'Випадкових бонусних рядків за такої рідкісності: {0}.', 'Random bonus lines at this rarity: {0}.'),
  ('No random bonus lines at this rarity.', 'За такої рідкісності випадкових бонусних рядків немає.', 'No random bonus lines at this rarity.'),
  ('Lines rolled at this rarity are {0}% stronger.', 'Рядки, що випадають за такої рідкісності, на {0}% сильніші.', 'Lines rolled at this rarity are {0}% stronger.'),
  ('Thornblessed: one rarity higher, one more line, and one of the lines is doubled.', 'Благословенний тернами: рідкісність на щабель вища, на один рядок більше, і один із рядків подвоєний.', 'Thornblessed: one rarity higher, one more line, and one of the lines is doubled.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0364 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

drop table if exists pg_temp.came_in_bulk;
notify pgrst, 'reload schema';
