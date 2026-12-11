-- 0112 (v0.16.5): the Item Quality system.
-- Re-runnable; needs 0107-0111. Arsen: develop quality fully, with ways to raise the chance of
-- better quality through upgrades and Master training, everything shown in the character's stats.
--
-- * Quality (the "make") is rolled for every piece of gear: crude x0.85, normal x1, fine x1.1,
--   superior x1.2, masterwork x1.3 on its base stats. The plain chances stay 15 / 50 / 25 / 9 / 1 %
--   and still apply to drops, shop carts and everything that is not crafted.
-- * Crafted gear rolls with a quality bonus q (0 .. 1.5). The five chances are weighted
--     crude 15 x (1 - q), normal 50 x (1 - q/2), fine 25 x (1 + q), superior 9 x (1 + 2q), masterwork 1 x (1 + 4q)
--   (never below zero) and shared out again to 100%. q = 0.5: 7 / 36 / 36 / 17 / 3 %; q = 1: 0 / 23 / 47 / 25 / 5 %.
-- * q for a pattern is the sum of
--     skill:    +1% for every profession level above the pattern's, at most +30%
--     tool:     +4% per tier of the profession's crafting tool you wear
--     upgrades: +2% per Smith upgrade level of that tool, at most +20%
--     Master:   Fine Finish, a new lesson with the six item-making Masters, +6% a rank, 5 ranks
--   capped at 150% in all.
-- * Exceptional work is still at least superior. A failed piece left as Junk is still crude.
-- Every number is a first guess.

create or replace function public.quality_weights(q numeric) returns numeric[]
language sql immutable as $$
  select array[greatest(0, 15 * (1 - x)), greatest(0, 50 * (1 - x / 2)), 25 * (1 + x), 9 * (1 + 2 * x), 1 * (1 + 4 * x)]
    from (select least(1.5, greatest(0, coalesce(q, 0))) as x) s
$$;

-- Turns a roll in [0,1) into a quality, for a quality bonus q.
create or replace function public.quality_roll(r numeric, q numeric) returns text
language plpgsql immutable as $$
declare w numeric[] := public.quality_weights(q); tot numeric; acc numeric := 0;
  names text[] := array['crude', 'normal', 'fine', 'superior', 'masterwork'];
begin
  tot := w[1] + w[2] + w[3] + w[4] + w[5];
  for i in 1 .. 5 loop
    acc := acc + w[i] / tot;
    if r < acc then return names[i]; end if;
  end loop;
  return 'masterwork';
end $$;

-- The bonus in force while a crafted piece is being rolled (set by craft_untaxed, transaction-local).
create or replace function public.quality_bonus_now() returns numeric
language sql stable as $$
  select coalesce(nullif(current_setting('tv.quality_bonus', true), '')::numeric, 0)
$$;

-- What a hero brings to a profession's quality, apart from the skill above a pattern.
create or replace function public.craft_quality_parts(cid uuid, p_prof text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
           'level', public.prof_level(cid, p_prof),
           'train', tr, 'tool_tier', tt, 'tool', 0.04 * tt, 'upgrade_lv', up, 'upgrade', least(0.20, 0.02 * up),
           'base', least(1.5, tr + 0.04 * tt + least(0.20, 0.02 * up)))
    from (select public.train_bonus(cid, 'craft_quality', p_prof) as tr,
                 public.tool_tier(cid, public.prof_tool(p_prof)) as tt,
                 coalesce((select max(i.upgrade) from public.inventory i
                            where i.character_id = cid and i.equip_slot = 'tool_' || public.prof_tool(p_prof)), 0) as up) s
$$;
revoke all on function public.craft_quality_parts(uuid, text) from public, anon, authenticated;

create or replace function public.craft_quality_bonus(cid uuid, p_prof text, p_need int) returns numeric
language sql stable security definer set search_path = public as $$
  select case when p_prof is null then 0 else
    least(1.5, (p ->> 'base')::numeric + least(0.30, 0.01 * greatest(0, (p ->> 'level')::int - coalesce(p_need, 0)))) end
    from (select public.craft_quality_parts(cid, p_prof) as p) s
$$;
revoke all on function public.craft_quality_bonus(uuid, text, int) from public, anon, authenticated;

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); n int;
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  n := (length(src) - length(replace(src, a, ''))) / length(a);
  if n <> 1 then raise exception 'patch: % contains the anchor % times: %', fn, n, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.roll_item(uuid, text)'::regprocedure,
  '  q := case when r < 0.15 then ''crude'' when r < 0.65 then ''normal'' when r < 0.90 then ''fine''
            when r < 0.99 then ''superior'' else ''masterwork'' end;',
  '  q := public.quality_roll(r, public.quality_bonus_now());   -- v0165');
select pg_temp.patch('public.craft_untaxed(text, integer)'::regprocedure,
  '  perform set_config(''tv.rarity_floor'', coalesce(aim, ''''), true);
',
  '  perform set_config(''tv.rarity_floor'', coalesce(aim, ''''), true);
  perform set_config(''tv.quality_bonus'', case when r.out_kind = ''item'' and r.prof is not null
    then public.craft_quality_bonus(c.id, r.prof, r.prof_level)::text else '''' end, true);   -- v0165
');
select pg_temp.patch('public.craft_untaxed(text, integer)'::regprocedure,
  '  perform set_config(''tv.rarity_floor'', '''', true);
',
  '  perform set_config(''tv.rarity_floor'', '''', true);
  perform set_config(''tv.quality_bonus'', '''', true);
');
select pg_temp.patch('public.profession_sheet()'::regprocedure,
  '    ''bonus'', coalesce(',
  '    ''quality'', (select jsonb_object_agg(p, public.craft_quality_parts(c.id, p))
                    from unnest(array[''smithing'', ''woodworking'', ''leatherworking'', ''tailoring'', ''gemcutting'', ''enchanting'']) p),
    ''bonus'', coalesce(');

-- The new lesson: Fine Finish, with every Master whose craft makes gear.
insert into public.trainings (id, master, kind, name, blurb, effect, per_rank, max_rank, cost, req_level, req_step, sort)
select p || '_quality', p, 'prof', 'Fine Finish',
       'What you make comes out in a better make more often: fewer crude pieces, more fine, superior and masterwork ones.',
       'craft_quality', 0.06, 5, 300, 10, 12, 6
  from unnest(array['smithing', 'woodworking', 'leatherworking', 'tailoring', 'gemcutting', 'enchanting']) p
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank,
  max_rank = excluded.max_rank, cost = excluded.cost, req_level = excluded.req_level, req_step = excluded.req_step, sort = excluded.sort;

select 'patch' as patch;
