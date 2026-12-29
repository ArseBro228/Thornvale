-- The workbench says what XP the running job will give.
--
-- A trade's XP comes when the job ends (or is stopped), as before. The state now carries, on the job, what the whole job
-- will give: exact when the pattern cannot fail for this hero, else what it gives on average. Nothing about when or how
-- much XP is granted changes.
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

-- What craft_untaxed() and prof_gain() will count for this job, on average (`xp_due`; not `xp`: the client takes a record
-- with `xp` for a hero and would leave its name untranslated). `xp_sure`: nothing about it is left to luck.
create or replace function public.craft_shown(c public.characters) returns public.characters
language plpgsql stable security definer set search_path = public as $$
declare r public.recipes; n int; pl int; pf numeric; pa numeric := 1; p numeric; aim text; base text; xp1 numeric; xp numeric; rx numeric;
begin
  if c.action is distinct from 'craft' or not coalesce(c.craft_job ? 'recipe', false) then return c; end if;
  select * into r from public.recipes where id = c.craft_job ->> 'recipe';
  if r.id is null or r.prof is null then return c; end if;
  n := coalesce((c.craft_job ->> 'n')::int, 1);
  pl := public.prof_level(c.id, r.prof);
  pf := public.craft_fail_chance(pl, r.prof_level, public.train_bonus(c.id, 'craft_safe', r.prof) + public.tool_work_n(c.id, r.prof, 'steady'));
  aim := nullif(c.craft_job ->> 'aim', '');
  if aim is not null and r.out_kind = 'item' and r.kind <> 'ammo' then
    select rarity into base from public.item_templates where id = r.out_id;
    if public.rarity_rank(aim) > public.rarity_rank(base) then
      pa := public.craft_aim_chance(public.rarity_rank(aim) - public.rarity_rank(base), pl - coalesce(r.prof_level, 0));
    end if;
  end if;
  p := 1 - (1 - pf) * pa;   -- a piece comes to nothing
  xp1 := case when r.kind = 'material' then r.tier else 3 * r.tier end;
  xp := greatest(1, round(n * (p * xp1 / 3.0 + (1 - p) * xp1 * case when pf > 0 then 1.5 else 1 end)));
  xp := round(xp * (1 + public.train_bonus(c.id, 'prof_xp', r.prof) + public.food_fx(c.id, 'prof_xp') + public.tool_work_n(c.id, r.prof, 'learn')));
  rx := public.rested_work_x(c.id, public.play_now());
  if rx > 1 then xp := round(xp * rx); end if;
  c.craft_job := c.craft_job || jsonb_build_object('xp_due', xp::int, 'xp_sure', p <= 0 and rx <= 1);
  return c;
end $$;
revoke all on function public.craft_shown(public.characters) from public, anon, authenticated;

select pg_temp.patch('public.get_my_state_core()', 'row_to_json(c) as character,', 'row_to_json(public.craft_shown(c)) as character,   /* v0431 */');

-- ---- Ukrainian (written by npm run l10n -- 0362) ----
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

-- Interface, patch notes and journal lines (2)
with t(k, uk, src) as (values
  ('When the job ends: +{0} XP in {1}', 'Коли роботу буде закінчено: +{0} досвіду ({1})', 'When the job ends: +{0} XP in {1}'),
  ('When the job ends: about +{0} XP in {1}', 'Коли роботу буде закінчено: приблизно +{0} досвіду ({1})', 'When the job ends: about +{0} XP in {1}')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0362 migration'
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
