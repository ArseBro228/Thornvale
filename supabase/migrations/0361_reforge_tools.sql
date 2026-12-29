-- Tools can be reforged, by the same rules as other gear.
--
-- A tool goes one tier up and keeps everything on it. It goes by the pattern of its own kind one tier up, at the General
-- Workshop where tools are made: twice the materials and gold, the trade's level for that pattern, and the +N as for any
-- piece. Its work lines grow with the tier as the best a line can be grows (work_base), as attributes grow on armor.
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

select pg_temp.patch('public.reforge_recipe(public.item_templates)', 'select * into o from public.recipes x where x.out_kind = ''item'' and x.out_id =',
  'if t.slot = ''tool'' then   /* v0431: a tool goes by the pattern of its kind, one tier up */
    select x.* into r from public.recipes x join public.item_templates p on p.id = x.out_id
     where x.out_kind = ''item'' and x.kind = ''tool'' and p.slot = ''tool'' and p.tool_kind = t.tool_kind and p.tool_tier = public.tpl_tier(t) + 1
     order by x.sort, x.id limit 1;
    return r;
  end if;
  select * into o from public.recipes x where x.out_kind = ''item'' and x.out_id =');

select pg_temp.patch('public.reforge_plan(uuid, bigint, boolean)', 'if public.level_tier(greatest(1, t.min_level)) >= 18 then', 'if public.tpl_tier(t) >= 18 then');
select pg_temp.patch('public.reforge_plan(uuid, bigint, boolean)', 'and q.kind in (''weapon'', ''armor'', ''jewelry''))', 'and q.kind in (''weapon'', ''armor'', ''jewelry'', ''tool''))');
select pg_temp.patch('public.reforge_plan(uuid, bigint, boolean)', '''tier'', public.level_tier(nt.min_level),', '''tier'', public.tpl_tier(nt),');

-- Tool templates are all of level 1; their tier says how far a line can go.
select pg_temp.patch('public.reforge_piece(public.inventory, public.item_templates, boolean)', 'l1 := greatest(1, ot.min_level); l2 := greatest(1, nt.min_level);',
  'l1 := case when ot.slot = ''tool'' then public.tier_level(public.tpl_tier(ot)) else greatest(1, ot.min_level) end;   /* v0431 */
  l2 := case when nt.slot = ''tool'' then public.tier_level(public.tpl_tier(nt)) else greatest(1, nt.min_level) end;');

select pg_temp.patch('public.reforge_item(bigint, text, boolean, text)', 'p_station not in (''melee'', ''ranged'', ''arcane'', ''jewelry'')',
  'p_station not in (''melee'', ''ranged'', ''arcane'', ''jewelry'', ''general'')');
select pg_temp.patch('public.reforge_item(bigint, text, boolean, text)', 'if (t.slot in (''necklace'', ''ring'', ''artifact'')) <> (p_station = ''jewelry'') then',
  'if (t.slot in (''necklace'', ''ring'', ''artifact'')) <> (p_station = ''jewelry'') or (t.slot = ''tool'') <> (p_station = ''general'') then');
select pg_temp.patch('public.reforge_item(bigint, text, boolean, text)', 'if (j -> ''item'' ->> ''min_level'')::int > shop.max_level then',
  'if (case when t.slot = ''tool'' then public.tier_level(r.tier) else (j -> ''item'' ->> ''min_level'')::int end) > shop.max_level then');

-- ---- Ukrainian (written by npm run l10n -- 0361) ----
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

-- Interface, patch notes and journal lines (6)
with t(k, uk, src) as (values
  ('Reforging takes a piece <strong>one tier up</strong>. It never fails, and you can do it again and again, up to the last tier. You find it in the <strong>Reforge</strong> tab: weapons, shields and armor at the Melee, Ranged and Arcane Workshop, rings, necklaces and artifacts at the Jewelry Workshop, tools at the General Workshop.', 'Перекування піднімає річ <strong>на один ранг</strong>. Воно завжди вдається, і робити це можна знову й знову, аж до останнього рангу. Шукай вкладку <strong>«Перекування»</strong>: зброя, щити й броня в майстернях зброї ближнього бою, дальнього бою й чародійства, персні, намиста й артефакти в ювелірній майстерні, інструменти в Загальній майстерні.', 'Reforging takes a piece <strong>one tier up</strong>. It never fails, and you can do it again and again, up to the last tier. You find it in the <strong>Reforge</strong> tab: weapons, shields and armor at the Melee, Ranged and Arcane Workshop, rings, necklaces and artifacts at the Jewelry Workshop, tools at the General Workshop.'),
  ('A tool becomes the tool of its kind one tier up and its work lines grow with it. It takes the profession level of the new tool.', 'Інструмент стає інструментом того самого виду на ранг вище, а його робочі рядки ростуть разом із ним. Потрібен той рівень професії, якого просить новий інструмент.', 'A tool becomes the tool of its kind one tier up and its work lines grow with it. It takes the profession level of the new tool.'),
  ('Belts, backpacks, mounts and camp gear cannot be reforged. In your own workshop there is no fee for the work, but it takes a workshop good enough for the new tier.', 'Пояси, наплічники, їздових тварин і табірне спорядження перекувати не можна. У власній майстерні за роботу не платять, але вона має бути достатньо доброю для нового рангу.', 'Belts, backpacks, mounts and camp gear cannot be reforged. In your own workshop there is no fee for the work, but it takes a workshop good enough for the new tier.'),
  ('tier {0}', 'ранг {0}', 'tier {0}'),
  ('Tier', 'Ранг', 'Tier'),
  ('Tool power', 'Сила інструмента', 'Tool power')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0361 migration'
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
