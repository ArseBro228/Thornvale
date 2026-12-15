-- v0.22.19: time away is worked out fast.
--
-- Until now every Auto-Battle fight a hero missed was replayed turn by turn when the player came back:
-- 60-140 ms of database work per fight, so a night away (thousands of fights) meant minutes of
-- "catching up" in 1.5-second batches, and a busy database for everyone else meanwhile.
--
-- 1. Passive bonuses (perk_bonus) are remembered while a backlog is replayed, like the stat sheet has
--    been since v0.14.9. They were looked up about 40 times per fight and took two thirds of its time.
-- 2. Auto-Battle keeps a sample of the hero's latest real fights against the monster it farms. When
--    the hero is far behind, a few fights are still played for real (they also check that gear, skills
--    and style are unchanged), and the rest of the backlog is worked out in blocks from that sample:
--    each missed fight goes like one of the sampled ones, picked at random. Loot, materials, food,
--    essence, quests, proficiency, wear, supplies and records are rolled for the whole block at once
--    with the same chances a single fight has. A block stops at a level-up, a defeat, or when supplies
--    run low, and real fights take over again.
-- 3. Auto-Gathering worked out a night in one call already, but looked up the same training bonus on
--    every attempt (0.9 s for 12 hours). Those lookups now happen once.
--
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. perk_bonus() is remembered during a replay
-- ---------------------------------------------------------------------------------------------------------------
do $$
begin
  if to_regprocedure('public.perk_bonus_calc(uuid,text)') is null then
    alter function public.perk_bonus(uuid, text) rename to perk_bonus_calc;
  end if;
end $$;

-- The front: inside a replay (tv.cs_on = '1') an answer is kept in tv.pb_val as {hero: {effect: value}}
-- until stats_forget() clears it. Change the formula in perk_bonus_calc (or what it calls), not here.
create or replace function public.perk_bonus(cid uuid, eff text) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare v text; j jsonb; r numeric;
begin
  if current_setting('tv.cs_on', true) = '1' then
    v := nullif(current_setting('tv.pb_val', true), '');
    j := coalesce(v::jsonb, '{}'::jsonb);
    r := (j -> cid::text ->> eff)::numeric;
    if r is not null then return r; end if;
    r := public.perk_bonus_calc(cid, eff);
    perform set_config('tv.pb_val',
      (j || jsonb_build_object(cid::text, coalesce(j -> cid::text, '{}'::jsonb) || jsonb_build_object(eff, r)))::text, true);
    return r;
  end if;
  return public.perk_bonus_calc(cid, eff);
end $$;

create or replace function public.stats_forget() returns void language sql as $$
  select set_config('tv.cs_val', '', true), set_config('tv.ps_val', '', true), set_config('tv.pb_val', '', true);
$$;

-- What a hero has learned changes the bonuses too: forget them when that happens mid-replay.
create or replace function public.perk_bonus_forget() returns trigger language plpgsql as $$
begin
  if current_setting('tv.cs_on', true) = '1' then perform public.stats_forget(); end if;
  return null;
end $$;
do $$
declare t text;
begin
  foreach t in array array['character_perks', 'character_masteries', 'character_trainings', 'character_meals'] loop
    if to_regclass('public.' || t) is not null then
      execute format('drop trigger if exists zz_perk_bonus_forget on public.%I', t);
      execute format('create trigger zz_perk_bonus_forget after insert or update or delete on public.%I
                      for each statement execute function public.perk_bonus_forget()', t);
    end if;
  end loop;
end $$;

-- The hero's state (what sync() answers with, on every poll and after every action) worked the stat sheet
-- out seven times over, about 170 bonus lookups. It now remembers them for the length of the answer.
do $$
begin
  if to_regprocedure('public.get_my_state_v02218()') is null then
    alter function public.get_my_state() rename to get_my_state_v02218;
  end if;
end $$;
create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare r json;
begin
  if current_setting('tv.cs_on', true) = '1' then return public.get_my_state_v02218(); end if;
  perform set_config('tv.cs_on', '1', true);
  perform public.stats_forget();
  r := public.get_my_state_v02218();
  perform set_config('tv.cs_on', '0', true);
  perform public.stats_forget();
  return r;
end $$;
revoke all on function public.get_my_state_v02218() from public, anon, authenticated;
grant execute on function public.get_my_state() to anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Auto-Battle: a sample of real fights, and blocks worked out from it
-- ---------------------------------------------------------------------------------------------------------------
alter table public.auto_sessions add column if not exists sample jsonb not null default '[]'::jsonb;
alter table public.auto_sessions add column if not exists sample_sig text;
alter table public.auto_sessions add column if not exists sample_ctx jsonb not null default '{}'::jsonb;
alter table public.auto_sessions add column if not exists est integer not null default 0;
comment on column public.auto_sessions.sample is 'v0.22.19: the latest real fights of this session (24 at most), what a fast-forward block draws from';
comment on column public.auto_sessions.sample_sig is 'v0.22.19: fingerprint of the hero (stats, gear, style) the sample was fought with; a change empties the sample';
comment on column public.auto_sessions.est is 'v0.22.19: how many of the fights were worked out from the sample instead of being played';

-- How many of n tries succeed, each with chance p.
create or replace function public.binom(n integer, p numeric) returns integer language sql volatile as $$
  select case when n <= 0 or p <= 0 then 0 when p >= 1 then n
              else (select count(*)::int from generate_series(1, n) g where random() < p) end
$$;

create or replace function public.auto_ff_min_sample() returns integer language sql immutable as $$ select 8 $$;
create or replace function public.auto_ff_max_block() returns integer language sql immutable as $$ select 600 $$;
create or replace function public.auto_ff_min_backlog() returns integer language sql immutable as $$ select 6 $$;

-- A real Auto-Battle fight goes into the session's sample. `nx` is when the next fight was set to start.
-- The sample is only good while the hero is the same: level, class, gear layout, skills, style and belt
-- as a fingerprint, and the main numbers within 5% of what they were when the sample began (a
-- proficiency level or two does not matter, a broken sword or a meal that ran out does).
create or replace function public.auto_sample_add(cid uuid, b public.battles, t timestamptz, nx timestamptz, style jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare sid bigint; sig text; e jsonb; core jsonb; a public.auto_sessions; same boolean;
begin
  if b.status not in ('won', 'lost', 'fled') then return; end if;
  select * into a from public.auto_sessions where character_id = cid and ended_at is null order by id desc limit 1;
  sid := a.id;
  if sid is null then return; end if;
  sig := md5(concat_ws('|', b.hero ->> 'level', b.hero ->> 'class', b.hero ->> 'subclass', b.hero ->> 'subclass2', b.hero ->> 'role',
                       style::text, b.hero ->> 'belt_id', b.hero ->> 'potion_id', b.hero ->> 'belt_uses',
                       b.hero -> 'gear' ->> 'grip', b.hero -> 'gear' ->> 'arrow_id', b.hero -> 'gear' ->> 'reach', b.hero -> 'web' ->> 'rules',
                       (select string_agg(cs.skill_id || coalesce(cs.sigils::text, ''), ',' order by cs.skill_id)
                          from public.character_skills cs where cs.character_id = cid and cs.equipped),
                       (select string_agg(cc.id::text, ',' order by cc.id) from public.character_companions cc where cc.character_id = cid and cc.active)));
  core := jsonb_build_object('atk', public.hn(b, 'atk'), 'matk', public.hn(b, 'matk'), 'def', public.hn(b, 'def'),
                             'max_hp', b.hero_max_hp, 'max_mana', b.max_mana, 'speed', public.hn(b, 'speed'),
                             'crit', public.hn(b, 'crit'), 'dodge', public.hn(b, 'dodge'), 'block', public.hn(b, 'block'),
                             'lifesteal', public.hn(b, 'lifesteal'), 'double', public.hn(b, 'double'), 'thorns', public.hn(b, 'thorns'));
  same := a.sample_sig is not distinct from sig and a.sample_ctx ? 'core'
          and not exists (select 1 from jsonb_each_text(core) x
                           where abs(x.value::numeric - coalesce((a.sample_ctx -> 'core' ->> x.key)::numeric, 0))
                                 > 0.05 * greatest(abs(coalesce((a.sample_ctx -> 'core' ->> x.key)::numeric, 0)), 0.2));
  e := jsonb_strip_nulls(jsonb_build_object(
    'm', b.monster_id, 'st', b.status,
    'secs', greatest(1, round(extract(epoch from nx - t)::numeric, 1)),
    'xp', case when b.status = 'won' then greatest(b.xp, 0) else 0 end,
    'gold', case when b.status = 'won' then greatest(b.gold, 0) else 0 end,
    -- what battle_conclude rolls gold from: [monster level, multiplier, pack gold, hero bonus]
    'g', case when b.status = 'won' then jsonb_build_array(b.monster_level,
           public.reward_mult(b.kind) * public.dungeon_mult(b.monster_id)
             * case when coalesce((b.m_state ->> 'phase')::int, 1) >= 2 then 1.5 else 1 end
             * case when exists (select 1 from public.monsters hm where hm.id = b.monster_id and 'hoarder' = any(hm.traits)) then 3 else 1 end,
           coalesce((b.m_state ->> 'pack_gold')::numeric, 0),
           1 + public.hn(b, 'gold_pct') + coalesce(public.neutral_bonus(cid, 'neutral_gold_pct'), 0)) end,
    'hp', greatest(b.hero_hp, 0), 'hits', b.hits, 'cr', b.crits, 'dd', b.dmg_dealt, 'dt', b.dmg_taken, 'bh', b.best_hit,
    'amb', case when b.ambush then true end,
    'uh', nullif(coalesce((b.hero -> 'used' ->> 'heal')::int, 0), 0),
    'um', nullif(coalesce((b.hero -> 'used' ->> 'mana')::int, 0), 0),
    'cw', case when b.status = 'won' then
            (select jsonb_agg(cc.id) from public.character_companions cc
              where cc.character_id = cid and cc.active
                and exists (select 1 from jsonb_array_elements(coalesce(b.pets, '[]'::jsonb)) p
                             where p ->> 'id' = 'hired_' || cc.id and coalesce((p ->> 'hp')::numeric, 0) > 0)) end));
  update public.auto_sessions s set
    sample = case when not same then jsonb_build_array(e)
                  else coalesce((select jsonb_agg(y.x order by y.o)
                                   from (select x, o from jsonb_array_elements(s.sample) with ordinality q(x, o)
                                          order by o desc limit 23) y), '[]'::jsonb) || e end,
    sample_sig = sig,
    sample_ctx = jsonb_build_object('belt', b.hero ->> 'belt_id', 'potion', b.hero ->> 'potion_id',
                                    'arrow', case when b.hero -> 'gear' ->> 'grip' = 'bow' then b.hero -> 'gear' ->> 'arrow_id' end,
                                    'loot_pct', public.hn(b, 'loot_pct'),
                                    'core', case when same then s.sample_ctx -> 'core' else core end)
  where s.id = sid;
end $$;

-- war_kill() for n kills at once.
create or replace function public.war_kills(cid uuid, p_zone text, n integer) returns void
language plpgsql security definer set search_path = public as $$
declare s text; f record; k public.war_contracts; before int;
begin
  if n <= 0 then return; end if;
  select side into s from public.characters where id = cid;
  if s is null then return; end if;
  for f in select fr.* from public.zones z join public.war_front_lands l on l.region = z.region join public.war_fronts fr on fr.id = l.front
            where z.id = p_zone and (s in (fr.a, fr.b) or s = 'ashcross') loop
    if s <> 'ashcross' then
      update public.war_fronts set pending = pending + n * case when f.a = s then public.war_kill_push() else -public.war_kill_push() end where id = f.id;
    end if;
    select done into before from public.war_contracts where character_id = cid and front = f.id and expires_at > now() and done < need and kind = 'kill';
    continue when before is null;
    update public.war_contracts set done = least(need, done + n) where character_id = cid and front = f.id and expires_at > now() and done < need and kind = 'kill'
      returning * into k;
    if k.character_id is not null and k.done >= k.need then
      update public.characters set gold = least(2000000000, gold::bigint + k.reward)::int where id = cid;
      delete from public.war_contracts where character_id = cid;
      if s = 'ashcross' then
        perform public.write_log(cid, 'info', format('Contract done on %s: Ashcross pays you %s gold.', f.name, k.reward));
      else
        update public.war_fronts set pending = pending + case when f.a = s then public.war_contract_push() else -public.war_contract_push() end where id = f.id;
        perform public.write_log(cid, 'info', format('War contract done on %s: the crown pays you %s gold.', f.name, k.reward));
      end if;
    end if;
  end loop;
end $$;

-- Everything n won fights against one monster bring besides XP and gold, rolled with the chances of a
-- single fight (battle_conclude and the battles triggers): gear drops and what auto-dismantle does with
-- them, quests, proficiency, food, hides or gems, essence, war fronts.
create or replace function public.auto_ff_wins(cid uuid, sid bigint, mid text, n integer, loot_pct numeric) returns void
language plpgsql security definer set search_path = public as $$
declare
  c public.characters; m public.monsters; z public.zones; tpl public.item_templates; inv public.inventory;
  f public.quest_failures; it record; cfg jsonb; chk jsonb; salv boolean; inv_id bigint; nm text; rar text;
  fate text; why text; rule text; y jsonb; found jsonb := '[]'::jsonb; left_n int := 0; told int := 0;
  mt int; sk int; n1 int; n2 int; n3 int; got int; rid text; pr text; kind text; fam text;
  bag_cap int; bag_now int; lmult numeric;
begin
  if n <= 0 then return; end if;
  select * into c from public.characters where id = cid;
  select * into m from public.monsters where id = mid;
  select * into z from public.zones where id = m.zone_id;
  mt := public.level_tier(coalesce(m.level, 1));
  perform set_config('tv.auto_session', sid::text || ':' || cid::text, true);   -- res_add() counts into the session

  -- Gear: each fight, every drop of the place and of the monster gets its chance, and one of those that came up is found.
  cfg := c.auto_salvage; salv := coalesce((cfg ->> 'on')::boolean, false);
  bag_cap := public.bag_capacity(cid); bag_now := public.bag_used(cid);
  lmult := (case when m.kind = 'aggressive' then 3 else 1 end) * (1 + coalesce(loot_pct, 0)) * public.dungeon_mult(mid);
  for it in
    select d.item_id from (
      select g, zl.item_id, row_number() over (partition by g order by random()) rn
        from generate_series(1, n) g
        cross join (select zl0.item_id, zl0.chance from public.zone_loot zl0 where zl0.zone_id = z.id
                    union all
                    select ml.item_id, ml.chance from public.monster_loot ml where ml.monster_id = mid and ml.chance is not null) zl
       where random() < least(0.9, zl.chance * lmult) + 0 * g   -- "+ 0 * g": rolled for every fight, not once per drop
    ) d where d.rn = 1
  loop
    select * into tpl from public.item_templates where id = it.item_id;
    if not salv and bag_now >= bag_cap then
      left_n := left_n + 1;
      found := found || jsonb_build_object('id', tpl.id, 'name', tpl.name, 'rarity', tpl.rarity, 'slot', tpl.slot,
                                           'salvaged', false, 'fate', 'left', 'why', 'bag full', 'monster', m.name);
      continue;
    end if;
    inv_id := public.roll_item(cid, tpl.id);
    select * into inv from public.inventory where id = inv_id;
    nm := public.inv_name(inv, tpl); rar := coalesce(inv.rarity, tpl.rarity);
    fate := 'kept'; why := null; rule := null; y := null;
    if salv then
      chk := public.auto_salvage_check(cid, inv, cfg);
      rule := chk ->> 'rule'; why := chk ->> 'keep';
      if rule is not null then
        begin
          y := public.dismantle_core(cid, inv.id, true);
          fate := 'dismantled';
        exception when others then
          rule := null; why := 'could not dismantle: ' || sqlerrm;
        end;
      end if;
    else
      why := 'auto-dismantle is off';
    end if;
    if fate = 'kept' and bag_now >= bag_cap then
      delete from public.inventory where id = inv.id;
      fate := 'left'; why := 'bag full'; left_n := left_n + 1;
    end if;
    if fate = 'kept' then
      bag_now := bag_now + 1;
      if told < 6 then
        told := told + 1;
        perform public.write_log(cid, 'loot', case when jsonb_typeof(inv.bonus) = 'object' and inv.bonus <> '{}'::jsonb
          then format('Loot: %s (%s, bonuses: %s).', nm, public.rarity_label(rar), (select count(*) from jsonb_object_keys(inv.bonus)))
          else format('Loot: %s (%s).', nm, public.rarity_label(rar)) end);
      end if;
      if rar in ('rare', 'epic') and not inv.enchanted then
        perform public.system_chat(format('%s found %s (%s) in %s!', c.name, nm, rar, z.name));
      end if;
    end if;
    found := found || jsonb_strip_nulls(jsonb_build_object('id', tpl.id, 'name', nm, 'rarity', rar, 'slot', tpl.slot,
               'salvaged', fate = 'dismantled', 'fate', fate, 'why', why, 'rule', rule, 'yield', y, 'monster', m.name));
  end loop;
  if left_n > 0 then
    perform public.write_log(cid, 'info', format('Your bag was full, so %s finds were left behind.', left_n));
  end if;
  if jsonb_array_length(found) > 0 then
    update public.auto_sessions a
       set items = a.items || coalesce((select jsonb_agg(x order by o) from jsonb_array_elements(found) with ordinality q(x, o)
                                         where o <= 300 - jsonb_array_length(a.items)), '[]'::jsonb)
     where a.id = sid;
  end if;

  -- Quests that count these kills.
  update public.character_quests cq
     set progress = least(q.need, cq.progress + n),
         status = case when cq.progress + n >= q.need then 'ready' else 'active' end
    from public.quests q
   where q.id = cq.quest_id and cq.character_id = cid and cq.status = 'active'
     and ((q.kind = 'kill' and q.target = mid) or (q.kind = 'zone' and q.target = z.id) or (q.kind = 'land' and q.target = z.region));
  -- Heroes this monster put on the board of the fallen are avenged, one per kill.
  for f in select * from public.quest_failures
            where monster_id = mid and avenged_by is null and character_id <> cid and created_at > now() - interval '24 hours'
            order by id limit n for update skip locked loop
    update public.quest_failures set avenged_by = c.name, avenged_at = now() where id = f.id;
    update public.characters set gold = least(2000000000, gold::bigint + f.purse)::int where id = cid;
    perform public.write_log(cid, 'win', format('You avenged %s, who fell to %s. The Watch pays you a purse of %s gold.',
      f.hero_name, case when f.monster_name like 'The %' then f.monster_name else 'the ' || f.monster_name end, f.purse));
    perform public.write_log(f.character_id, 'info', format('%s avenged you: %s is dead.', c.name,
      case when f.monster_name like 'The %' then f.monster_name else 'the ' || f.monster_name end));
  end loop;

  -- Practice with what you hold and wear.
  for pr in select distinct t.prof from public.inventory i join public.item_templates t on t.id = i.item_id
             where i.character_id = cid and i.equipped and t.slot = 'weapon' and t.prof is not null loop
    perform public.prof_gain(cid, pr, 2 * mt * n);
  end loop;
  for pr in select distinct t.prof from public.inventory i join public.item_templates t on t.id = i.item_id
             where i.character_id = cid and i.equipped and t.armor_type is not null and t.prof is not null loop
    perform public.prof_gain(cid, pr, mt * n);
  end loop;
  if not exists (select 1 from public.inventory i where i.character_id = cid and i.equip_slot in ('hand1', 'hand2')) then
    perform public.prof_gain(cid, 'unarmed', 2 * mt * n);
  end if;

  -- Food from the kill (monster_food).
  sk := public.prof_level(cid, 'skinning');
  kind := public.monster_food_kind(m.name);
  if kind is not null then
    n1 := public.binom(n, 0.30 + 0.002 * sk);
    n2 := public.binom(n - n1, 0.25);
    if n1 > 0 then
      select g.id into rid from public.ingredients g join public.resources r on r.id = g.id
       where g.source = 'monster' and g.family = 'meat' and r.tier <= mt order by r.tier desc limit 1;
      if rid is not null then perform public.res_add(cid, rid, n1); end if;
    end if;
    n3 := case when kind in ('venom', 'honey', 'egg', 'wyrm') then n2 else public.binom(n2, 0.5) end;
    foreach fam in array (case kind when 'venom' then array['venom'] when 'honey' then array['honey'] when 'egg' then array['egg']
                                    when 'wyrm' then array['fat'] else array['fat', 'bone'] end) loop
      got := case when fam = 'bone' and kind not in ('venom', 'honey', 'egg', 'wyrm') then n2 - n3 else n3 end;
      continue when got <= 0;
      rid := null;
      select g.id into rid from public.ingredients g join public.resources r on r.id = g.id
       where g.source = 'monster' and g.family = fam
       order by (r.tier <= mt) desc, case when r.tier <= mt then -r.tier else r.tier end limit 1;
      if rid is not null then perform public.res_add(cid, rid, got); end if;
    end loop;
  end if;

  -- Hides from beasts, gems from the rest (battle_material_drop).
  if coalesce(m.dmg_type, 'physical') in ('physical', 'poison') then
    n1 := public.binom(n, 0.35 + 0.003 * sk + 0.02 * public.tool_tier(cid, 'skinknife') + public.train_bonus(cid, 'gather_extra', 'skinning'));
    if n1 > 0 then
      got := public.res_add(cid, 'hide_' || mt, n1);
      if got > 0 then perform public.prof_gain(cid, 'skinning', 2 * mt * got); end if;
    end if;
  else
    n1 := public.binom(n, 0.25);
    if n1 > 0 then perform public.res_add(cid, 'gem_' || mt, n1); end if;
  end if;

  -- Essence (battle_essence_drop).
  if public.monster_is_magical(m.dmg_type) then
    n1 := n; n2 := n * case m.kind when 'boss' then 5 when 'aggressive' then 2 else 1 end;
  else
    n1 := public.binom(n, 0.15); n2 := n1;
  end if;
  if n2 > 0 and public.res_add(cid, 'essence_' || mt, n2) > 0 then
    perform public.prof_gain(cid, 'enchanting', mt * n1);
  end if;

  perform public.war_kills(cid, c.location, n);
  perform set_config('tv.auto_session', '', true);
end $$;

-- Works out a block of missed fights from the session's sample. `t` is when the next fight is due.
-- Null when there is nothing to work out (sample too small, hero not far behind, supplies too low):
-- the caller plays a real fight then. Otherwise {n, won, xp, gold, amb, next} and, when the block ended
-- in a defeat, lost = true with `at` = when it happened (the defeat itself is a real fight row).
create or replace function public.auto_ff(cid uuid, t timestamptz) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  c public.characters; s public.auto_sessions; b public.battles; f jsonb; r record; w record;
  ns int; cap int; win numeric; avg_secs numeric; ofs numeric := 0; last_off numeric := 0; k int;
  idx int[] := '{}'; n int := 0; n_won int := 0; n_fled int := 0; n_amb int := 0;
  xp_sum bigint := 0; gold_sum bigint := 0; xp_need bigint; last_hp int; levels int := 0;
  belt text; potion text; arrow text; heal_left int := 0; mana_left int := 0; arrows_left int := 0;
  uh int := 0; um int := 0; ar int := 0; lost jsonb; tl timestamptz;
begin
  select * into c from public.characters where id = cid;
  select * into s from public.auto_sessions where character_id = cid and ended_at is null order by id desc limit 1;
  if s.id is null or c.auto_monster is null then return null; end if;
  ns := jsonb_array_length(s.sample);
  if ns < public.auto_ff_min_sample() then return null; end if;
  -- Bosses are never farmed this way.
  if exists (select 1 from jsonb_array_elements(s.sample) x join public.monsters m on m.id = x ->> 'm' where m.kind = 'boss') then return null; end if;
  win := extract(epoch from now() - t);
  select avg((x ->> 'secs')::numeric) into avg_secs from jsonb_array_elements(s.sample) x;
  if win < public.auto_ff_min_backlog() * avg_secs then return null; end if;

  belt := s.sample_ctx ->> 'belt'; potion := s.sample_ctx ->> 'potion'; arrow := s.sample_ctx ->> 'arrow';
  if belt is not null then select coalesce(sum(qty), 0) into heal_left from public.character_consumables where character_id = cid and consumable_id = belt; end if;
  if potion is not null then select coalesce(sum(qty), 0) into mana_left from public.character_consumables where character_id = cid and consumable_id = potion; end if;
  if arrow is not null then select coalesce(sum(qty), 0) into arrows_left from public.character_arrows where character_id = cid and item_id = arrow; end if;
  xp_need := case when c.level >= public.max_level() then 9000000000000 else public.xp_to_next(c.level) - c.xp end;
  -- A small sample is trusted for a short block only.
  cap := least(public.auto_ff_max_block(), ns * ns);

  for i in 1 .. cap loop
    exit when ofs > win;                       -- the next fight is not due yet
    k := floor(random() * ns)::int;
    f := s.sample -> k;
    -- Supplies a fight like this one needs must be there; otherwise real fights show what running out is like.
    exit when coalesce((f ->> 'uh')::int, 0) > 0 and uh + (f ->> 'uh')::int > heal_left;
    exit when coalesce((f ->> 'um')::int, 0) > 0 and um + (f ->> 'um')::int > mana_left;
    exit when arrow is not null and ar + coalesce((f ->> 'hits')::int, 0) > arrows_left;
    if f ->> 'st' = 'lost' then lost := f; exit; end if;
    idx := idx || k; n := n + 1;
    uh := uh + coalesce((f ->> 'uh')::int, 0); um := um + coalesce((f ->> 'um')::int, 0);
    if arrow is not null then ar := ar + coalesce((f ->> 'hits')::int, 0); end if;
    last_hp := (f ->> 'hp')::int; last_off := ofs;
    ofs := ofs + (f ->> 'secs')::numeric;
    if f ->> 'st' = 'won' then
      xp_sum := xp_sum + (f ->> 'xp')::int;
      exit when xp_sum >= xp_need;             -- a level-up changes the hero: real fights take a new sample
    end if;
  end loop;
  if n = 0 and lost is null then return null; end if;

  if n > 0 then
    for r in
      select x.f ->> 'm' as m, count(*)::int as n,
             (count(*) filter (where x.f ->> 'st' = 'won'))::int as won,
             (count(*) filter (where x.f ->> 'st' = 'fled'))::int as fled,
             (count(*) filter (where (x.f ->> 'amb')::boolean))::int as amb,
             -- gold is rolled anew for every won fight, the way battle_conclude rolls it
             coalesce(sum(case when x.f ->> 'st' = 'won' then
               round((((x.f -> 'g' ->> 0)::int * 3 + floor(random() * ((x.f -> 'g' ->> 0)::int * 3 + 4)))
                      * (x.f -> 'g' ->> 1)::numeric + (x.f -> 'g' ->> 2)::numeric) * (x.f -> 'g' ->> 3)::numeric) end), 0)::bigint as gold,
             coalesce(sum((x.f ->> 'dd')::bigint), 0) as dd, coalesce(sum((x.f ->> 'dt')::bigint), 0) as dt,
             coalesce(sum((x.f ->> 'cr')::bigint), 0) as cr, coalesce(max((x.f ->> 'bh')::int), 0) as bh
        from unnest(idx) u(i) cross join lateral (select s.sample -> u.i as f) x
       group by 1
    loop
      n_won := n_won + r.won; n_fled := n_fled + r.fled; n_amb := n_amb + r.amb; gold_sum := gold_sum + r.gold;
      perform public.auto_ff_wins(cid, s.id, r.m, r.won, (s.sample_ctx ->> 'loot_pct')::numeric);
      insert into public.monster_records as mr (character_id, monster_id, fights, kills, deaths, fled, dmg_dealt, dmg_taken, crits, best_hit, last_win_at)
      values (cid, r.m, r.n, r.won, 0, r.fled, r.dd, r.dt, least(r.cr, 2000000000)::int, r.bh, case when r.won > 0 then now() end)
      on conflict (character_id, monster_id) do update set
        fights = mr.fights + excluded.fights, kills = mr.kills + excluded.kills, fled = mr.fled + excluded.fled,
        dmg_dealt = mr.dmg_dealt + excluded.dmg_dealt, dmg_taken = mr.dmg_taken + excluded.dmg_taken,
        crits = least(2000000000, mr.crits::bigint + excluded.crits)::int, best_hit = greatest(mr.best_hit, excluded.best_hit),
        last_win_at = coalesce(excluded.last_win_at, mr.last_win_at);
    end loop;

    -- Hired companions that came out of a won fight standing get the win.
    update public.character_companions cc set wins = cc.wins + q.n
      from (select (e.v)::bigint as id, count(*)::int as n
              from unnest(idx) u(i) cross join lateral jsonb_array_elements_text(coalesce(s.sample -> u.i -> 'cw', '[]'::jsonb)) e(v)
             group by 1) q
     where cc.id = q.id and cc.character_id = cid;

    update public.characters set gold = least(2000000000, gold::bigint + gold_sum)::int, kills = kills + n_won where id = cid;

    -- Wear: every worn piece has its 10% chance per fight.
    for w in
      with wear as (
        select i.id, (select count(*)::int from generate_series(1, n) g where random() < 0.10 + 0 * i.id) as lost
          from public.inventory i where i.character_id = cid and i.equipped and i.durability > 0)
      update public.inventory i set durability = greatest(0, i.durability - wear.lost)
        from wear, public.item_templates tp
       where wear.id = i.id and tp.id = i.item_id and wear.lost > 0
      returning i.durability, tp.name
    loop
      if w.durability = 0 then
        perform public.write_log(cid, 'loss', format('Your %s broke! It gives nothing until you repair it (Hero tab).', w.name));
      end if;
    end loop;

    if uh > 0 then update public.character_consumables set qty = greatest(0, qty - uh) where character_id = cid and consumable_id = belt; end if;
    if um > 0 then update public.character_consumables set qty = greatest(0, qty - um) where character_id = cid and consumable_id = potion; end if;
    if ar > 0 then update public.character_arrows set qty = greatest(0, qty - ar) where character_id = cid and item_id = arrow; end if;

    if xp_sum > 0 then
      levels := public.give_xp(cid, least(xp_sum, 2000000000)::int);
      if levels > 0 and (c.level + levels) / 5 > c.level / 5 then
        perform public.system_chat(format('%s reached level %s!', c.name, (c.level + levels) / 5 * 5));
      end if;
    end if;
    -- The hero stands as after the last of these fights (a level-up has healed them in full).
    update public.characters
       set hp = case when levels > 0 then hp else greatest(0, last_hp) end,
           hp_updated_at = least(now(), t + make_interval(secs => last_off)),
           action = 'hunt', action_started_at = t + make_interval(secs => last_off), action_ends_at = t + make_interval(secs => ofs)
     where id = cid;

    update public.auto_sessions set fights = fights + n, won = won + n_won, fled = fled + n_fled,
           ambushes = ambushes + n_amb, xp = xp + xp_sum, gold = gold + gold_sum, est = est + n
     where id = s.id;
  end if;

  if lost is not null then
    -- The defeat is a real fight row, so everything a defeat means happens the usual way.
    tl := t + make_interval(secs => ofs);
    b := public.battle_new(cid, lost ->> 'm', 'auto', tl, false);
    if b.status = 'active' then
      b.status := 'lost'; b.hero_hp := 0;
      b.log := b.log || public.log_ev(b.turn, 'info', 'l_auto_ff_lost', '[]'::jsonb,
                 'This fight was not played out turn by turn: it went the way of one you lost not long ago.');
      b := public.battle_conclude(b);
    end if;
    update public.battles set started_at = tl, ended_at = tl where id = b.id;
    update public.characters set hp_updated_at = least(now(), tl) where id = cid;
    update public.auto_sessions set est = est + 1 where id = s.id;
  end if;

  return jsonb_build_object('n', n, 'won', n_won, 'xp', xp_sum, 'gold', gold_sum, 'amb', n_amb,
                            'next', t + make_interval(secs => ofs), 'lost', lost is not null, 'at', tl,
                            'lost_status', case when lost is not null then b.status end);
end $$;

-- sync: after a real fight in the call, a far-behind hero's backlog goes in blocks.
select pg_temp.patch('public.sync_core_v0166()'::regprocedure,
  $$fights int := 0; wins int := 0;$$,
  $$ff jsonb; nx timestamptz; fresh int := 0;  /* v02219 */
  fights int := 0; wins int := 0;$$);
select pg_temp.patch('public.sync_core_v0166()'::regprocedure,
  $$      s := public.auto_style(c.id, c.auto_monster);
      select cs.max_hp into max_hp from public.char_stats(c.id) cs;$$,
  $$      s := public.auto_style(c.id, c.auto_monster);
      /* v02219: far behind, and the fight before this one was real: work a block out from the sample */
      ff := case when fresh >= 1 then public.auto_ff(c.id, t) end;
      if ff is not null then
        fresh := 0;
        fights := fights + (ff ->> 'n')::int; wins := wins + (ff ->> 'won')::int; ambushes := ambushes + (ff ->> 'amb')::int;
        xp := least(2000000000, xp::bigint + (ff ->> 'xp')::bigint)::int; gold := least(2000000000, gold::bigint + (ff ->> 'gold')::bigint)::int;
        if (ff ->> 'lost')::boolean then
          fights := fights + 1;
          if ff ->> 'lost_status' = 'lost' and not coalesce((s ->> 'keep_going')::boolean, false) then
            update public.characters set auto_monster = null where id = c.id;
            perform public.write_log(c.id, 'loss', 'Auto-combat stopped after a defeat.');
            exit;
          end if;
          if public.auto_schedule(c.id, (ff ->> 'at')::timestamptz) > now() then exit; end if;
        elsif (ff ->> 'next')::timestamptz > now() then
          exit;
        end if;
        continue;
      end if;
      select cs.max_hp into max_hp from public.char_stats(c.id) cs;$$);
select pg_temp.patch('public.sync_core_v0166()'::regprocedure,
  $$      if public.auto_schedule(c.id, t) > now() then exit; end if;$$,
  $$      nx := public.auto_schedule(c.id, t);  /* v02219 sample */
      perform public.auto_sample_add(c.id, b, t, nx, s);
      fresh := fresh + 1;
      if nx > now() then exit; end if;$$);

-- The session list the client reads does not carry the sample.
create or replace function public.auto_sessions_mine(p_limit integer default 5) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(s) - 'sample' - 'sample_sig' - 'sample_ctx' order by s.id desc), '[]'::jsonb) from (
    select a.* from public.auto_sessions a
     where a.character_id = (public.my_character()).id
     order by a.id desc limit least(greatest(p_limit, 1), 20)
  ) s
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Auto-Gathering: bonuses that cannot change during a run are looked up once
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $$  run jsonb; res jsonb; got int; st text; rich boolean; amb text; tithe int := 0;$$,
  $$  run jsonb; res jsonb; got int; st text; rich boolean; amb text; tithe int := 0;
  pl0 int; x_extra numeric; x_side numeric;  /* v02219 */$$);
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $$  at := greatest(coalesce(c.action_started_at, now()), now() - public.offline_cap());
$$,
  $$  at := greatest(coalesce(c.action_started_at, now()), now() - public.offline_cap());
  x_extra := public.train_bonus(cid, 'gather_extra', pr); x_side := public.side_fx(cid, 'gather_pct');  /* v02219: once per run */
$$);
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $$    pl := public.prof_level_of(xp);
    secs := public.gather_time_for(cid, pr, tier, pl, tt);
    exit when at + make_interval(secs => secs) > now();$$,
  $$    pl := public.prof_level_of(xp);
    if pl is distinct from pl0 then secs := public.gather_time_for(cid, pr, tier, pl, tt); pl0 := pl; end if;  /* v02219 */
    exit when at + make_interval(secs => secs) > now();$$);
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $$(random() < public.train_bonus(cid, 'gather_extra', pr))::int$$,
  $$(random() < x_extra)::int$$);
select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $$floor(n * public.side_fx(cid, 'gather_pct') + random())::int$$,
  $$floor(n * x_side + random())::int$$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Small lookups stop being planned anew on every call
-- ---------------------------------------------------------------------------------------------------------------
-- Most of the game's small helpers (perk_bonus, train_bonus, race_fx, prof_level, bag_capacity...) were
-- written as SQL functions. Postgres cannot fold a SECURITY DEFINER / SET search_path SQL function into
-- the query that calls it, and it plans the body from scratch on every call: about 1 ms of planning for
-- a lookup that takes 0.05 ms to run. One state refresh made about 170 such calls.
-- The same bodies inside a plpgsql shell keep their plan for the life of the connection. Nothing about
-- what they compute changes: the text of each body is kept as it is, wrapped as
--   return (select q.v from (<body>) q(v) limit 1);
-- ("limit 1" = a SQL function also returns the first row; "use_column" = a column wins over a parameter
-- of the same name, as in SQL functions.) Later migrations can still patch these functions by text.
create or replace function pg_temp.to_plpgsql(fn regprocedure, how text default 'scalar') returns boolean language plpgsql as $$
declare def text; src text; lang text; body text; ret text;
begin
  select p.prosrc, l.lanname, pg_get_function_result(p.oid) into src, lang, ret
    from pg_proc p join pg_language l on l.oid = p.prolang where p.oid = fn;
  if lang is distinct from 'sql' or src is null or btrim(src) = '' then return false; end if;
  def := pg_get_functiondef(fn);
  body := rtrim(btrim(src, E' \n\t\r'), ';');
  body := case how
    when 'scalar' then E'\n#variable_conflict use_column\nbegin\n  return (select q.v from (\n' || body || E'\n  ) q(v) limit 1);\nend\n'
    when 'setof'  then E'\n#variable_conflict use_column\nbegin\n  return query\n' || body || E';\nend\n'
    when 'row'    then E'\n#variable_conflict use_column\ndeclare r ' || ret || E';\nbegin\n  select q.* into r from (\n' || body
                       || E'\n  ) q limit 1;\n  if not found then return null; end if;\n  return r;\nend\n'
    when 'void'   then E'\n#variable_conflict use_column\nbegin\n' || body || E';\nend\n'
  end;
  if position(src in def) = 0 then return false; end if;
  def := replace(def, src, body);
  def := regexp_replace(def, '\mLANGUAGE sql\M', 'LANGUAGE plpgsql');
  begin
    execute def;
  exception when others then
    raise notice 'to_plpgsql: % left as it is (%)', fn, sqlerrm;
    return false;
  end;
  return true;
end $$;

do $$
declare f record; n int := 0;
begin
  -- Read-only helpers that return one plain value and cannot be folded into their caller.
  for f in
    select p.oid::regprocedure as fn
      from pg_proc p join pg_language l on l.oid = p.prolang join pg_type t on t.oid = p.prorettype
     where p.pronamespace = 'public'::regnamespace and l.lanname = 'sql' and p.prokind = 'f'
       and (p.prosecdef or p.proconfig is not null)
       and p.provolatile in ('s', 'i') and not p.proretset and t.typtype in ('b', 'd', 'e')
       and p.prorettype <> 'void'::regtype
       and p.prosrc ~* '^\s*(select|with)\M' and rtrim(btrim(p.prosrc, E' \n\t\r'), ';') !~ ';'
     order by p.proname
  loop
    if pg_temp.to_plpgsql(f.fn, 'scalar') then n := n + 1; end if;
  end loop;
  -- Hot ones of other shapes, by hand.
  if pg_temp.to_plpgsql('public.battle_skills(public.battles)', 'setof') then n := n + 1; end if;
  if pg_temp.to_plpgsql('public.my_character()', 'row') then n := n + 1; end if;
  if pg_temp.to_plpgsql('public.battle_save_core(public.battles)', 'void') then n := n + 1; end if;
  if pg_temp.to_plpgsql('public.write_log(uuid,text,text)', 'void') then n := n + 1; end if;
  if pg_temp.to_plpgsql('public.set_hp(uuid,integer)', 'void') then n := n + 1; end if;
  if pg_temp.to_plpgsql('public.system_chat(text)', 'void') then n := n + 1; end if;
  raise notice 'to_plpgsql: % functions now keep their plans', n;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Grants: all of this is server-only, except the session list the client already reads.
-- ---------------------------------------------------------------------------------------------------------------
revoke all on function public.perk_bonus(uuid, text), public.perk_bonus_calc(uuid, text), public.perk_bonus_forget(),
  public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb), public.war_kills(uuid, text, integer),
  public.auto_ff_wins(uuid, bigint, text, integer, numeric), public.auto_ff(uuid, timestamptz)
  from public, anon, authenticated;
grant execute on function public.perk_bonus(uuid, text), public.perk_bonus_calc(uuid, text) to service_role;
grant execute on function public.auto_sessions_mine(integer) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Ukrainian for the new texts (to any language that looks Ukrainian; rows an admin already wrote are kept)
-- ---------------------------------------------------------------------------------------------------------------
with t(k, uk, src) as (values
  ('<strong>Long absences are worked out, not replayed.</strong> The game remembers your hero''s latest real fights against the monster (24 at most). When you come back far behind, it plays a few fights turn by turn and works the rest out in blocks: each missed fight goes like one of the remembered ones, picked at random, and loot, materials, food, essence, quest kills, proficiency, wear and used supplies are rolled with the same chances as in a played fight. A block ends at a level-up, at a defeat, or when bandages, potions or arrows run low, and real fights take over. New gear, skills, a new style or a level start a fresh memory. The summary says how many fights were worked out.', '<strong>Довгу відсутність гра вираховує, а не розігрує заново.</strong> Гра пам''ятає останні справжні бої твого героя з цим монстром (щонайбільше 24). Коли ти повертаєшся з великим відставанням, вона розігрує кілька боїв хід за ходом, а решту вираховує блоками: кожен пропущений бій минає так, як один із запам''ятованих, обраний навмання, а здобич, матеріали, їжа, есенція, вбивства для завдань, досвід професій, знос і витрачені припаси розігруються з тими самими шансами, що й у зіграному бою. Блок закінчується на новому рівні, на поразці або коли бинти, зілля чи стріли добігають кінця, і далі знову йдуть справжні бої. Нове спорядження, уміння, інший стиль або новий рівень починають пам''ять з нуля. У підсумку сказано, скільки боїв було вирахувано.', '<strong>Long absences are worked out, not replayed.</strong> The game remembers your hero''s latest real fights against the monster (24 at most). When you come back far behind, it plays a few fights turn by turn and works the rest out in blocks: each missed fight goes like one of the remembered ones, picked at random, and loot, materials, food, essence, quest kills, proficiency, wear and used supplies are rolled with the same chances as in a played fight. A block ends at a level-up, at a defeat, or when bandages, potions or arrows run low, and real fights take over. New gear, skills, a new style or a level start a fresh memory. The summary says how many fights were worked out.'),
  ('A level-up, a defeat or supplies running low end the working-out, and real fights take over until the game knows how your hero fares now. Changing gear, skills or the Auto-Battle style does the same.', 'Новий рівень, поразка або нестача припасів зупиняють вирахування, і далі йдуть справжні бої, доки гра не знатиме, як твій герой б''ється тепер. Те саме стається, коли ти міняєш спорядження, уміння чи стиль Автобою.', 'A level-up, a defeat or supplies running low end the working-out, and real fights take over until the game knows how your hero fares now. Changing gear, skills or the Auto-Battle style does the same.'),
  ('Auto-Gathering after a long time away is worked out about ten times faster.', 'Автозбирання після довгої відсутності вираховується приблизно вдесятеро швидше.', 'Auto-Gathering after a long time away is worked out about ten times faster.'),
  ('Coming back after hours of Auto-Battle no longer means minutes of catching up. The game used to replay every missed fight turn by turn. Now it plays a few fights for real and works the rest out at once from your hero''s latest real fights, so a whole night arrives in a second or two.', 'Повернення після годин Автобою більше не означає хвилин надолужування. Раніше гра розігрувала кожен пропущений бій хід за ходом. Тепер вона грає кілька боїв по-справжньому, а решту вираховує одразу за останніми справжніми боями твого героя, тож ціла ніч надходить за секунду-дві.', 'Coming back after hours of Auto-Battle no longer means minutes of catching up. The game used to replay every missed fight turn by turn. Now it plays a few fights for real and works the rest out at once from your hero''s latest real fights, so a whole night arrives in a second or two.'),
  ('Everything answers faster. Every refresh of your hero (after each action and each timer) used to cost the server about nine times more work than needed; the same goes for starting a fight and for each Auto-Battle fight played for real.', 'Усе відповідає швидше. Кожне оновлення героя (після кожної дії й кожного таймера) коштувало серверу приблизно вдев''ятеро більше роботи, ніж треба; те саме стосувалося початку бою й кожного справжнього бою Автобою.', 'Everything answers faster. Every refresh of your hero (after each action and each timer) used to cost the server about nine times more work than needed; the same goes for starting a fight and for each Auto-Battle fight played for real.'),
  ('Keeps fighting, resting and auto-dismantling. The last 12 hours count. It stops on a defeat unless you told it to keep going. After a long time away only a few fights are played out turn by turn; the rest are worked out at once from your hero''s latest real fights, so you get everything within seconds.', 'Продовжує битися, відпочивати й авторозбирати здобич. Рахуються останні 12 годин. Зупиняється після поразки, якщо ти не звелів продовжувати. Після довгої відсутності лише кілька боїв розігруються хід за ходом, а решту гра вираховує одразу за останніми справжніми боями твого героя, тож усе надходить за лічені секунди.', 'Keeps fighting, resting and auto-dismantling. The last 12 hours count. It stops on a defeat unless you told it to keep going. After a long time away only a few fights are played out turn by turn; the rest are worked out at once from your hero''s latest real fights, so you get everything within seconds.'),
  ('The Auto-Battle summary says how many of the fights were worked out.', 'Підсумок Автобою показує, скільки боїв було вирахувано.', 'The Auto-Battle summary says how many of the fights were worked out.'),
  ('The new texts are in Ukrainian too.', 'Нові тексти є й українською.', 'The new texts are in Ukrainian too.'),
  ('The worked-out fights give what played fights give: XP, gold, gear drops (auto-dismantle rules still apply), hides, gems, food, essence, quest kills, proficiency, wear on your gear and used bandages, potions and arrows, all rolled with the same chances. Ambushes and defeats happen as often as they did in your recent fights.', 'Вирахувані бої дають те саме, що й зіграні: досвід, золото, спорядження (правила авторозбирання діють далі), шкури, самоцвіти, їжу, есенцію, вбивства для завдань, досвід професій, знос спорядження та витрачені бинти, зілля й стріли. Усе розігрується з тими самими шансами. Засідки й поразки трапляються так само часто, як у твоїх недавніх боях.', 'The worked-out fights give what played fights give: XP, gold, gear drops (auto-dismantle rules still apply), hides, gems, food, essence, quest kills, proficiency, wear on your gear and used bandages, potions and arrows, all rolled with the same chances. Ambushes and defeats happen as often as they did in your recent fights.'),
  ('Time away is worked out at once', 'Час відсутності вираховується одразу', 'Time away is worked out at once'),
  ('Your bag was full, so {0} finds were left behind.', 'Сумка була повна, тож залишено знахідок: {0}.', 'Your bag was full, so {0} finds were left behind.'),
  ('{0} of these fights happened while you were away and were worked out from your hero''s latest real fights, with the same chances for loot and materials.', '{0} із цих боїв відбулися, поки тебе не було; їх вирахувано за останніми справжніми боями твого героя, з тими самими шансами на здобич і матеріали.', '{0} of these fights happened while you were away and were worked out from your hero''s latest real fights, with the same chances for loot and materials.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.22.19 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

with t(k, uk, src) as (values
  ('l_auto_ff_lost', 'Цей бій не розігрувався хід за ходом: він минув так, як один із твоїх недавно програних.', 'This fight was not played out turn by turn: it went the way of one you lost not long ago.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.22.19 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

