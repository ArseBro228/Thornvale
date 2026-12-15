-- v0.22.18: the admin Localization tab loads its texts in small pieces.
--
-- The tab used to ask for everything in two statements: admin_tr_content() (every text of the game's data
-- tables, about 18,600 texts / 1.6 MB after the dungeons of v0.22.10) and admin_tr_rows(lang) (every saved
-- translation of a language, about 27,000 rows / 6 MB for Ukrainian). On a busy database either one could run
-- past the 8 second statement limit ("canceling statement due to statement timeout") and the tab never opened.
--
-- Now:
--   * the list of game texts lives in a table (tr_content_list). The tab reads it as it is, then asks
--     admin_tr_content_sync() to bring it up to date (only rows that changed are written) and gets back just
--     what changed: a new announcement, a guild's name on a land, a renamed item;
--   * admin_tr_content_page() and admin_tr_rows_page() hand out that list and a language's translations a few
--     thousand rows at a time, by key, so every statement is small;
--   * the English a translation was made from is sent only when it differs from the key (half the size).
--
-- NEW DATA TABLES WITH NAMES OR DESCRIPTIONS go into tr_content_rows() from now on (it holds the list of sources
-- that admin_tr_content() had). admin_tr_content() and admin_tr_rows(lang) stay for clients that have not
-- reloaded yet. Re-runnable.

-- The sources below are admin_tr_content() as it stands after 0167. If another migration added a source to it in
-- the meantime, stop here rather than lose that source: add it to tr_content_rows() below and update the check.
do $$
declare src text := (select prosrc from pg_proc where oid = 'public.admin_tr_content()'::regprocedure);
begin
  if position('tr_content_rows' in src) = 0 and md5(src) <> '33ad3b171f673a79d774fc81e6a4ae5c' then
    raise exception 'admin_tr_content() changed since 0170 was written: copy its new sources into tr_content_rows()';
  end if;
end $$;

-- Every translatable text from the game's data tables, each once: category, English text, where it is used.
create or replace function public.tr_content_rows() returns table (cat text, txt text, place text)
language sql stable security definer set search_path = public as $$
  with src(cat, txt, place) as (
    select 'Items', name, 'Item: ' || id from public.item_templates
    union all select 'Items', flavor, 'Item flavor: ' || name from public.item_templates
    union all select 'Items', name, 'Consumable: ' || id from public.consumables
    union all select 'Items', flavor, 'Consumable flavor: ' || name from public.consumables
    union all select 'Items', name, 'Resource: ' || id from public.resources
    union all select 'Items', name, 'Horse: ' || id from public.mounts
    union all select 'Items', flavor, 'Horse flavor: ' || name from public.mounts
    union all select 'Items', name, 'Recipe' from public.recipes
    union all select 'Items', name, 'Rune: ' || id from public.rune_kinds
    union all select 'Items', blurb, 'Rune: ' || name from public.rune_kinds
    union all select 'Items', name, 'Curse: ' || id from public.curses
    union all select 'Items', blurb, 'Curse: ' || name from public.curses
    union all select 'Items', name, 'Weapon type: ' || id from public.weapon_types
    union all select 'Items', blurb, 'Weapon type: ' || name from public.weapon_types
    union all select 'Skills', name, 'Skill: ' || id from public.skills
    union all select 'Skills', description, 'Skill: ' || name from public.skills
    union all select 'Skills', summon, 'Summon of skill: ' || name from public.skills
    union all select 'Skills', name, 'Sigil: ' || id from public.sigils
    union all select 'Skills', fits, 'Sigil fits: ' || name from public.sigils
    union all select 'Skills', description, 'Sigil: ' || name from public.sigils
    union all select 'Skill tree', name, 'Tree node: ' || id from public.perks
    union all select 'Skill tree', flavor, 'Tree node: ' || name from public.perks
    union all select 'Skill tree', rule, 'Tree node rule: ' || name from public.perks
    union all select 'Skill tree', branch, 'Tree branch' from public.perks
    union all select 'Skill tree', name, 'Mastery: ' || id from public.masteries
    union all select 'Skill tree', flavor, 'Mastery: ' || name from public.masteries
    union all select 'Skill tree', name, 'Subclass: ' || id from public.subclasses
    union all select 'Skill tree', description, 'Subclass: ' || name from public.subclasses
    union all select 'Skill tree', name, 'Class role' from public.class_roles
    union all select 'Skill tree', role, 'Class role: ' || name from public.class_roles
    union all select 'Skill tree', blurb, 'Class role: ' || name from public.class_roles
    union all select 'Skill tree', name, 'Training' from public.trainings
    union all select 'Skill tree', blurb, 'Training: ' || name from public.trainings
    union all select 'Skill tree', name, 'Proficiency: ' || id from public.proficiencies
    union all select 'Skill tree', blurb, 'Proficiency: ' || name from public.proficiencies
    union all select 'Monsters', name, 'Monster: ' || id from public.monsters
    union all select 'Monsters', flavor, 'Monster flavor: ' || name from public.monsters
    union all select 'Monsters', name, 'Monster move' from public.monster_moves
    union all select 'Monsters', blurb, 'Monster move: ' || name from public.monster_moves
    union all select 'Monsters', name, 'Monster trait' from public.monster_traits
    union all select 'Monsters', blurb, 'Monster trait: ' || name from public.monster_traits
    union all select 'Monsters', name, 'World boss' from public.world_boss
    union all select 'Places', name, 'Land: ' || id from public.regions
    union all select 'Places', description, 'Land: ' || name from public.regions
    union all select 'Places', ruler_name, 'Land ruler: ' || name from public.regions
    union all select 'Places', ruler_note, 'Land ruler: ' || name from public.regions
    union all select 'Places', owner_name, 'Land owner: ' || name from public.regions
    union all select 'Places', owner_note, 'Land owner: ' || name from public.regions
    union all select 'Places', name, 'Place: ' || id from public.zones
    union all select 'Places', description, 'Place: ' || name from public.zones
    union all select 'Places', name, 'Dungeon: ' || id from public.dungeons
    union all select 'Places', description, 'Dungeon: ' || name from public.dungeons
    union all select 'Places', f, 'Dungeon floor: ' || name from public.dungeons, unnest(floor_names) f
    union all select 'Places', name, 'City spot: ' || id from public.city_spots
    union all select 'Places', blurb, 'City spot: ' || name from public.city_spots
    union all select 'Places', name, 'City building' from public.city_facilities
    union all select 'Places', blurb, 'City building: ' || name from public.city_facilities
    union all select 'Places', name, 'Settlement type: ' || id from public.settlement_types
    union all select 'Places', blurb, 'Settlement type: ' || name from public.settlement_types
    union all select 'NPCs & quests', title, 'Quest: ' || id from public.quests
    union all select 'NPCs & quests', intro, 'Quest: ' || title from public.quests
    union all select 'Items', name, 'Keepsake: ' || id from public.story_relics
    union all select 'Items', flavor, 'Keepsake: ' || name from public.story_relics
    union all select 'Hero & races', name, 'Race: ' || id from public.races
    union all select 'Hero & races', blurb, 'Race: ' || name from public.races
    union all select 'Hero & races', lore, 'Race lore: ' || name from public.races
    union all select 'Hero & races', bonus, 'Race bonus: ' || name from public.races
    union all select 'Hero & races', drawback, 'Race drawback: ' || name from public.races
    union all select 'Hero & races', home, 'Race home: ' || name from public.races
    union all select 'Hero & races', name, 'Side: ' || id from public.sides
    union all select 'Hero & races', blurb, 'Side: ' || name from public.sides
    union all select 'Hero & races', lore, 'Side lore: ' || name from public.sides
    union all select 'Hero & races', advantage, 'Side advantage: ' || name from public.sides
    union all select 'Hero & races', drawback, 'Side drawback: ' || name from public.sides
    union all select 'Hero & races', later, 'Side later: ' || name from public.sides where later <> ''
    union all select 'Hero & races', dir, 'Side lands: ' || name from public.sides
    union all select 'Hero & races', suits, 'Side suits: ' || name from public.sides
    union all select 'Hero & races', name, 'War front: ' || id from public.war_fronts
    union all select 'Hero & races', why, 'War front: ' || name from public.war_fronts
    union all select 'NPCs & quests', name, 'Tavern companion' from public.mercenaries
    union all select 'NPCs & quests', blurb, 'Tavern companion: ' || name from public.mercenaries
    union all select 'Announcements', body, 'System channel message' from public.chat_messages where kind = 'system' and character_id is null
  ), clean as (
    select cat, txt, min(place) as place, min(ord) as ord
      from (select s.*, array_position(array['Items','Skills','Skill tree','Hero & races','Monsters','Places','NPCs & quests'], cat) as ord
              from src s) x
     where txt is not null and txt ~ '[A-Za-z]{2}'
     group by cat, txt
  ), one as (
    -- A text used in several categories is listed once, under its first.
    select distinct on (txt) cat, txt, place from clean order by txt, ord
  )
  select cat, txt, place from one
$$;
revoke execute on function public.tr_content_rows() from public, anon, authenticated;

-- The whole list in one answer, as before v0.22.18 (old clients, tests).
create or replace function public.admin_tr_content() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare who text := public.admin_check();
begin
  return (select coalesce(jsonb_agg(jsonb_build_array(cat, txt, place) order by cat, txt), '[]'::jsonb)
            from public.tr_content_rows());
end $$;
revoke execute on function public.admin_tr_content() from public, anon;
grant execute on function public.admin_tr_content() to authenticated;

-- The same list, stored. id = md5 of the text (a text is listed once), which is also the paging key.
create table if not exists public.tr_content_list (
  id    uuid primary key,
  cat   text not null,
  txt   text not null,
  place text not null default ''
);
alter table public.tr_content_list enable row level security;
revoke all on public.tr_content_list from anon, authenticated;

-- Brings tr_content_list up to date; only rows that changed are written. Returns
-- {n: texts in the list, changed: rows added, rewritten or removed,
--  added: [[category, text, where], ...], removed: [text, ...]}; the two lists are left out (null) when more than
-- 1000 rows changed, and the caller reads the list again instead.
create or replace function public.tr_content_sync() returns jsonb
language plpgsql security definer set search_path = public as $$
declare n integer; ch integer; added jsonb; removed jsonb;
begin
  perform pg_advisory_xact_lock(hashtext('tr_content_list'));
  with fresh as materialized (
    select md5(txt)::uuid as id, cat, txt, coalesce(place, '') as place from public.tr_content_rows()
  ), gone as (
    delete from public.tr_content_list l where not exists (select 1 from fresh f where f.id = l.id)
    returning l.txt
  ), put as (
    insert into public.tr_content_list (id, cat, txt, place)
    select id, cat, txt, place from fresh
    on conflict (id) do update set cat = excluded.cat, txt = excluded.txt, place = excluded.place
      where (public.tr_content_list.cat, public.tr_content_list.txt, public.tr_content_list.place)
            is distinct from (excluded.cat, excluded.txt, excluded.place)
    returning cat, txt, place
  )
  select (select count(*) from fresh), (select count(*) from gone) + (select count(*) from put),
         (select coalesce(jsonb_agg(jsonb_build_array(cat, txt, place)), '[]'::jsonb) from put),
         (select coalesce(jsonb_agg(txt), '[]'::jsonb) from gone)
    into n, ch, added, removed;
  return jsonb_build_object('n', n, 'changed', ch,
                            'added', case when ch <= 1000 then added end,
                            'removed', case when ch <= 1000 then removed end);
end $$;
revoke execute on function public.tr_content_sync() from public, anon, authenticated;

-- The tab calls this after it has shown the stored list, and puts the changes into what it shows.
create or replace function public.admin_tr_content_sync() returns jsonb
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check();
begin
  return public.tr_content_sync();
end $$;

-- One page of the list: {rows: [[category, text, where], ...], next: key of the last row (null = that was the
-- last page), total: on the first page, how many texts there are}.
create or replace function public.admin_tr_content_page(p_after uuid default null, p_limit integer default 3000)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  who text := public.admin_check();
  lim integer := least(greatest(coalesce(p_limit, 3000), 1), 5000);
  res jsonb;
  last_id uuid;
  n integer;
begin
  select coalesce(jsonb_agg(jsonb_build_array(x.cat, x.txt, x.place) order by x.id), '[]'::jsonb), max(x.id::text)::uuid, count(*)
    into res, last_id, n
    from (select * from public.tr_content_list l where p_after is null or l.id > p_after order by l.id limit lim) x;
  return jsonb_build_object('rows', res, 'next', case when n = lim then last_id end)
      || case when p_after is null then jsonb_build_object('total', (select count(*) from public.tr_content_list))
              else '{}'::jsonb end;
end $$;

-- One page of a language's translations, in key order:
-- {rows: [[section, key, text, English it was made from (null = same as the key), who, when], ...],
--  next: [section, key] of the last row (null = that was the last page), total: on the first page}.
create or replace function public.admin_tr_rows_page(p_lang text, p_after_s text default null,
                                                     p_after_k text default null, p_limit integer default 2500)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  who text := public.admin_check();
  lim integer := least(greatest(coalesce(p_limit, 2500), 1), 5000);
  res jsonb;
  nxt jsonb;
  n integer;
begin
  select coalesce(jsonb_agg(jsonb_build_array(x.section, x.key, x.text, nullif(x.source, x.key), x.updated_by, x.updated_at)
                            order by x.section, x.key), '[]'::jsonb),
         (array_agg(jsonb_build_array(x.section, x.key) order by x.section desc, x.key desc))[1], count(*)
    into res, nxt, n
    from (select * from public.translations t
           where t.lang = p_lang and (p_after_s is null or (t.section, t.key) > (p_after_s, coalesce(p_after_k, '')))
           order by t.section, t.key limit lim) x;
  return jsonb_build_object('rows', res, 'next', case when n = lim then nxt end)
      || case when p_after_s is null
              then jsonb_build_object('total', (select count(*) from public.translations where lang = p_lang))
              else '{}'::jsonb end;
end $$;

revoke execute on function public.admin_tr_content_sync(), public.admin_tr_content_page(uuid, integer),
  public.admin_tr_rows_page(text, text, text, integer) from public, anon;
grant execute on function public.admin_tr_content_sync(), public.admin_tr_content_page(uuid, integer),
  public.admin_tr_rows_page(text, text, text, integer) to authenticated;

-- Fill the list now: the tab shows the stored list first and brings it up to date afterwards.
select public.tr_content_sync();

-- ---- Ukrainian ----
-- The tab's new lines and this patch's notes. Goes to any language that looks Ukrainian (code uk/ua or the name).
-- Rows an admin already wrote are kept.
with t(k, uk) as (values
  ('The Localization tab loads in pieces', 'Вкладка «Локалізація» завантажується частинами'),
  ('The admin Localization tab opens again. It used to ask the server for every game text and every translation in two huge answers, and on a busy server those ran past the time limit ("canceling statement due to statement timeout"). Now the texts arrive in small pieces, and a line counts them as they load.', 'Вкладка «Локалізація» в адмін-панелі знову відкривається. Раніше вона просила в сервера всі тексти гри й усі переклади двома величезними відповідями, і на завантаженому сервері вони не вкладалися в ліміт часу («canceling statement due to statement timeout»). Тепер тексти надходять невеликими частинами, а рядок завантаження рахує, скільки вже отримано.'),
  ('If the server is too busy, the tab asks for smaller pieces and tries again by itself. If that fails too, it says so and offers to try again instead of loading forever.', 'Якщо сервер надто зайнятий, вкладка сама просить менші частини й пробує ще раз. Якщо й це не вдається, вона каже про це й пропонує спробувати ще раз замість нескінченного завантаження.'),
  ('Saving a translation no longer downloads the whole language again: the saved lines are updated in place and the list stays where it was.', 'Збереження перекладу більше не завантажує всю мову заново: збережені рядки оновлюються на місці, а список лишається там, де був.'),
  ('Loading texts: {0} of {1}', 'Завантаження текстів: {0} із {1}'),
  ('The texts did not load:', 'Тексти не завантажилися:'),
  ('Nothing is lost. If the server was too busy to answer in time, try again in a moment.', 'Нічого не втрачено. Якщо сервер був надто зайнятий, щоб відповісти вчасно, спробуй ще раз за мить.'),
  ('No answer from the server', 'Сервер не відповів')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.k, 'v0.22.18 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
