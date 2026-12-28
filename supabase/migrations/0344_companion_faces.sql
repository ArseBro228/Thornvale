-- 0344: a companion hired in a tavern says who it is, so that it stands in a fight and in a duel with its painted face and not with a sign.
--   hired_pets(): `merc` = the id in public.mercenaries. pvp_live_json(): the same for everybody in the ring, and `id` for the wolf and the thornling,
--   which have a painting too.
-- A fight that has begun keeps its companions as they were: they have their sign until it ends.
-- One transaction, may be run again, no row of a player is touched.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.hired_pets(uuid, jsonb)', $a$'kind', 'companion', 'hired', true,$a$, $b$'kind', 'companion', 'hired', true, 'merc', r.id,$b$);
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)', $a$'part', x -> 'part' /* v0351 */$a$, $b$'part', x -> 'part' /* v0351 */, 'merc', x -> 'merc', 'id', case when x ->> 'id' in ('wolf', 'thornling') then x -> 'id' end$b$);
-- ---- Ukrainian (written by npm run l10n -- 0344) ----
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

-- Interface, patch notes and journal lines (1)
with t(k, uk, src) as (values
  ('Your headgear covers your face. Take it off to show the portrait you chose.', 'Головний убір закриває тобі обличчя. Зніми його, щоб показати обраний портрет.', 'Your headgear covers your face. Take it off to show the portrait you chose.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0344 migration'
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
