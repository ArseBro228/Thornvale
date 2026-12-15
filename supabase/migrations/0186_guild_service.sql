-- v0.25.4 "Guild service" (stage 3 of Arsen's profession specialist design of 2026-12-15).
-- Re-runnable. Needs 0185 (the Specialist Charters).
--
-- * Most Guild service perks now work. They help the whole guild: for each perk the guild's best specialist counts
--   (perks of different professions that do the same thing add up).
--   - Siege walls: Wall Mender (repairs), Undermine / Countermine (assault strength), Palisades and Ward Stones
--     (garrison of guild-held lands), Wall Runes / Unbinding (damage the garrison takes), Rune of Haste (shorter
--     breather between strikes).
--   - Battle for the land: Standard Bearer and Siege Rations (HP), Field Forge (armor), Light Harness (dodge), Prism
--     Lenses (accuracy), Focusing Gems (spell power), Battlefield Herbs and Field Tonics (HP each round), Tents and
--     Camp Cook (mana), Antidotes (tenacity); Garrison Arms, Guild Colours, War Banner, Garrison Kitchens and Salted
--     Stores (the guild's settlement soldiers); Smoke Screens and Snare Lines (enemy companies).
--   - Guild cities: Gatehouse Smith (ingots) and Ore Tithe (gems and cut gems) lower project materials, Swift Raising
--     shortens building, Scaffolds lets one more project go up at ranks 5 and 10.
--   - Enterprises: Deep Shafts, Gem Tithe, Sawmill Foreman, Garden Steward and Fishing Fleet raise what guild mines,
--     sawmills, gardens and fishing huts bring home. Lair Hunter weakens the lair brood; Tanner's Trade gives the whole
--     guild more hides.
--   - Your own: Hunter's Cover (dodge in the battle for the land), Hearty Fare (dishes you eat last longer).
-- * Guild capstones that work now: Breaker of Gates (your assault strikes hit twice as hard), Collapse (your first
--   assault strike of a siege also tears down 10% of the garrison), Rune of Thorns (attackers of your guild's walls
--   take back 5% of the damage they deal), Outriders (your guild's away heroes fight the battle for the land with +15% HP).
-- * The rest (siege engines, fire pots, rallies, revives, sea crossings, muster, Work Orders and Supply Contracts at the
--   Guild Hall) arrive with stage 4 and are marked so.
-- All numbers are first guesses to tune.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Which guild perks are in force now (stage 2), and which wait for stage 4
-- ---------------------------------------------------------------------------------------------------------------
update public.charter_nodes n set stage = 2, effect = v.effect, per_rank = v.per_rank, blurb = coalesce(v.blurb, n.blurb)
  from (values
    ('smithing_g0', 'g_repair', 0.08, null),
    ('smithing_g1', 'g_sold_atk', 0.03, 'Each rank: your guild''s settlement soldiers hit 3% harder in the battle for the land.'),
    ('smithing_g2', 'g_metal', 0.04, 'Each rank: guild city projects need 4% fewer ingots.'),
    ('smithing_g3', 'g_armor', 0.02, null),
    ('smithing_k1', 'breaker', 1, 'Your assault strikes on a garrison hit twice as hard.'),
    ('mining_g0', 'g_assault', 0.03, 'Each rank: your guild''s assault strikes on a garrison hit 3% harder.'),
    ('mining_g1', 'g_counter', 0.08, null),
    ('mining_g2', 'g_yield_mine', 0.04, null),
    ('mining_g3', 'g_stone', 0.04, 'Each rank: guild city projects need 4% fewer gems and cut gems.'),
    ('mining_k1', 'collapse', 1, 'Your first assault strike of each siege also tears down 10% of the garrison at once.'),
    ('woodcutting_g0', 'g_build_time', 0.04, 'Each rank: guild city projects take 4% less time to build.'),
    ('woodcutting_g1', 'g_garrison', 0.03, 'Each rank: lands your guild holds have +3% garrison.'),
    ('woodcutting_g2', 'g_yield_sawmill', 0.04, null),
    ('woodcutting_g3', 'g_scaffold', 0.2, null),
    ('leatherworking_g1', 'g_dodge', 0.02, null),
    ('leatherworking_k1', 'g_outriders', 0.15, 'Your guild''s away heroes fight the battle for the land with +15% HP.'),
    ('tailoring_g0', 'g_comp_atk', 0.03, 'Each rank: your guild''s settlement companies in the battle for the land hit 3% harder.'),
    ('tailoring_g1', 'g_hp', 0.02, 'Each rank: your guild''s heroes in the battle for the land get +2% max HP.'),
    ('tailoring_g2', 'g_sold_atk', 0.02, null),
    ('tailoring_g3', 'g_mregen', 0.03, 'Each rank: your guild''s heroes regain 3% more mana each round of the battle for the land.'),
    ('alchemy_g1', 'g_regen', 0.005, 'Each rank: your guild''s heroes regain 0.5% HP each round of the battle for the land.'),
    ('alchemy_g2', 'g_smoke', 0.02, null),
    ('herbalism_g0', 'g_regen', 0.01, 'Each rank: your guild''s heroes regain 1% HP each round of the battle for the land.'),
    ('herbalism_g2', 'g_yield_garden', 0.04, null),
    ('herbalism_g3', 'g_tenacity', 0.03, 'Each rank: your guild''s heroes in the battle for the land shrug off poison, bleeding and stuns 3% more.'),
    ('gemcutting_g0', 'g_garrison', 0.03, 'Each rank: lands your guild holds have +3% garrison.'),
    ('gemcutting_g1', 'g_acc', 0.03, 'Each rank: your guild''s heroes in the battle for the land hit 3% more often.'),
    ('gemcutting_g2', 'g_magic', 0.02, 'Each rank: your guild''s casters deal 2% more spell damage in the battle for the land.'),
    ('gemcutting_g3', 'g_yield_gem', 0.03, 'Each rank: guild mines bring home 3% more gems.'),
    ('enchanting_g0', 'g_ward', 0.03, 'Each rank: your guild''s garrisons take 3% less damage from assault strikes.'),
    ('enchanting_g1', 'g_unbind', 0.04, 'Each rank: the enemy''s Wall Runes are 4% weaker against your guild.'),
    ('enchanting_g2', 'g_haste', 3, 'Each rank: your guild''s heroes may strike or repair 3 s sooner in a siege.'),
    ('enchanting_k1', 'g_thornwall', 0.05, null),
    ('cooking_g0', 'g_hp', 0.02, 'Each rank: your guild''s heroes in the battle for the land get +2% max HP.'),
    ('cooking_g1', 'g_sold_hp', 0.02, null),
    ('cooking_g2', 'food_time', 0.05, 'Each rank: dishes you eat last 5% longer.'),
    ('cooking_g3', 'g_mregen_add', 0.01, 'Each rank: your guild''s heroes regain 1% mana each round of the battle for the land.'),
    ('fishing_g0', 'g_yield_fishery', 0.04, null),
    ('fishing_g1', 'g_sold_hp', 0.01, null),
    ('skinning_g0', 'g_snare', 0.02, null),
    ('skinning_g1', 'g_lair', 0.03, 'Each rank: the lair brood your guild must beat to found an enterprise has 3% less HP.'),
    ('skinning_g2', 'g_hides', 0.04, 'Each rank: everyone in your guild has +4% chance of one more hide.'),
    ('skinning_g3', 'lb_dodge', 0.03, null)
  ) v(id, effect, per_rank, blurb)
 where n.id = v.id;
-- Engines, fire pots, rallies, revives, sea crossings and the like: stage 4.
-- Work Orders and Supply Contracts (orders at the Guild Hall) come with them.
update public.charter_nodes set stage = 4, effect = null where stage = 3;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Guild-wide bonus: the best specialist of the guild counts for each perk
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.guild_fx(p_guild uuid, eff text) returns numeric
language plpgsql stable security definer set search_path = public as $$
begin
  if p_guild is null then return 0; end if;
  return coalesce((select sum(mx) from (
    select max(n.per_rank * cn.rank) mx
      from public.guild_members gm
      join public.character_charter_nodes cn on cn.character_id = gm.character_id and cn.rank > 0
      join public.charter_nodes n on n.id = cn.node_id
     where gm.guild_id = p_guild and n.effect = eff and n.stage <= 2
     group by n.id) x), 0);
end $$;
revoke execute on function public.guild_fx(uuid, text) from public, anon, authenticated;

create or replace function public.guild_of(cid uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select guild_id from public.guild_members where character_id = cid limit 1
$$;
revoke execute on function public.guild_of(uuid) from public, anon, authenticated;

-- Tanner's Trade: more hides for the whole guild.
select pg_temp.patch('public.charter_bonus(uuid,text,text)',
  $a$  if eff = 'prof_xp' then$a$,
  $b$  if eff = 'gather_extra' and p_prof = 'skinning' then v := v + public.guild_fx(public.guild_of(cid), 'g_hides'); end if;  /* v0254 */
  if eff = 'prof_xp' then$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Siege walls
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.siege_strike()',
  $a$amt bigint; crit boolean := false;$a$,
  $b$amt bigint; crit boolean := false; dg uuid; cd interval; fx numeric;  /* v0254 */$b$);
select pg_temp.patch('public.siege_strike()',
  $a$  select last_at into last from public.siege_actions where siege_id = s.id and character_id = c.id;
  if last is not null and now() - last < public.siege_cooldown() then
    raise exception 'Catch your breath (% s)', ceil(extract(epoch from public.siege_cooldown() - (now() - last))) using detail = public.err_ev('e_catch_breath', jsonb_build_array(ceil(extract(epoch from public.siege_cooldown() - (now() - last)))));
  end if;$a$,
  $b$  select last_at into last from public.siege_actions where siege_id = s.id and character_id = c.id;
  dg := case when s.defender_kind = 'guild' then s.defender_ref::uuid end;  /* v0254 */
  cd := greatest(interval '5 seconds', public.siege_cooldown() - make_interval(secs => public.guild_fx(m.guild_id, 'g_haste')));  /* v0254 Rune of Haste */
  if last is not null and now() - last < cd then
    raise exception 'Catch your breath (% s)', ceil(extract(epoch from cd - (now() - last))) using detail = public.err_ev('e_catch_breath', jsonb_build_array(ceil(extract(epoch from cd - (now() - last)))));
  end if;$b$);
select pg_temp.patch('public.siege_strike()',
  $a$    if crit then amt := amt * 2; end if;$a$,
  $b$    if crit then amt := amt * 2; end if;
    /* v0254 guild service: Undermine vs Countermine, Wall Runes vs Unbinding, Breaker of Gates, Collapse */
    fx := (1 + public.guild_fx(s.attacker, 'g_assault') * (1 - public.soft_up(public.guild_fx(dg, 'g_counter'), 0.9)))
        * (1 - public.soft_up(public.guild_fx(dg, 'g_ward') * (1 - public.soft_up(public.guild_fx(s.attacker, 'g_unbind'), 0.9)), 0.6));
    if public.charter_any(c.id, 'breaker') > 0 then fx := fx * 2; end if;
    amt := greatest(1, round(amt * fx))::bigint;
    if last is null and public.charter_any(c.id, 'collapse') > 0 then amt := amt + round(s.garrison_max * 0.10)::bigint; end if;$b$);
select pg_temp.patch('public.siege_strike()',
  $a$    perform public.set_hp(c.id, my_hp - taken);$a$,
  $b$    taken := greatest(0, least(my_hp - 1, taken + round(amt * public.guild_fx(dg, 'g_thornwall'))::int));  /* v0254 Rune of Thorns */
    perform public.set_hp(c.id, my_hp - taken);$b$);
select pg_temp.patch('public.siege_strike()',
  $a$    amt := round(amt * 0.75)::bigint;$a$,
  $b$    amt := round(amt * 0.75 * (1 + public.guild_fx(m.guild_id, 'g_repair')))::bigint;  /* v0254 Wall Mender */$b$);

-- Palisades and Ward Stones: a bigger garrison for lands the guild holds.
select pg_temp.patch('public.siege_garrison(text,boolean)',
  $a$case when p_guild_held then 1$a$,
  $b$case when p_guild_held then 1 + public.guild_fx((select rg.owner_ref::uuid from public.regions rg where rg.id = p_region and rg.owner_kind = 'guild'), 'g_garrison')$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. The battle for the land
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.lb_fx(f jsonb, cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare g uuid := public.guild_of(cid); hm numeric;
begin
  if f is null then return f; end if;
  hm := 1 + public.guild_fx(g, 'g_hp') + case when coalesce((f ->> 'away')::boolean, false) then public.guild_fx(g, 'g_outriders') else 0 end;
  return f || jsonb_build_object(
    'hp', round(coalesce((f ->> 'hp')::numeric, 0) * hm), 'max', round(coalesce((f ->> 'max')::numeric, 0) * hm),
    'def', round(coalesce((f ->> 'def')::numeric, 0) * (1 + public.guild_fx(g, 'g_armor')), 2),
    'dodge', public.soft_up(coalesce((f ->> 'dodge')::numeric, 0) + public.guild_fx(g, 'g_dodge') + public.charter_any(cid, 'lb_dodge'), 0.6),
    'acc', coalesce((f ->> 'acc')::numeric, 0) + public.guild_fx(g, 'g_acc'),
    'magic', round(coalesce((f ->> 'magic')::numeric, 0) * (1 + public.guild_fx(g, 'g_magic')), 3),
    'regen', coalesce((f ->> 'regen')::numeric, 0) + public.guild_fx(g, 'g_regen'),
    'mregen', coalesce(nullif((f ->> 'mregen')::numeric, 0), 0.05) * (1 + public.guild_fx(g, 'g_mregen')) + public.guild_fx(g, 'g_mregen_add'),
    'tenacity', public.soft_up(coalesce((f ->> 'tenacity')::numeric, 0) + public.guild_fx(g, 'g_tenacity'), 0.6));
end $$;
revoke execute on function public.lb_fx(jsonb, uuid) from public, anon, authenticated;

-- Enemy companies: Snare Lines thin them, Smoke Screens spoil their aim.
create or replace function public.lb_company_fx(f jsonb, p_enemy uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare sn numeric := public.soft_up(public.guild_fx(p_enemy, 'g_snare'), 0.6); sm numeric := public.guild_fx(p_enemy, 'g_smoke');
begin
  if p_enemy is null or (sn = 0 and sm = 0) then return f; end if;
  return f || jsonb_build_object(
    'men', greatest(1, round((f ->> 'men')::numeric * (1 - sn))),
    'hp', greatest(1, round((f ->> 'hp')::numeric * (1 - sn))), 'max', greatest(1, round((f ->> 'max')::numeric * (1 - sn))),
    'acc', coalesce((f ->> 'acc')::numeric, 0) - sm);
end $$;
revoke execute on function public.lb_company_fx(jsonb, uuid) from public, anon, authenticated;

select pg_temp.patch('public.siege_battle(bigint)',
  $a$      fx := fx || jsonb_build_object('ai', true, 'away', true);
    end if;
    f := f || jsonb_build_array(fx);$a$,
  $b$      fx := fx || jsonb_build_object('ai', true, 'away', true);
    end if;
    fx := public.lb_fx(fx, u);  /* v0254 guild service */
    f := f || jsonb_build_array(fx);$b$);
select pg_temp.patch('public.siege_battle(bigint)',
  $a$  sold_atk := greatest(2, coalesce(g.atk, 20) * public.siege_soldier_atk() * tower);$a$,
  $b$  sold_atk := greatest(2, coalesce(g.atk, 20) * public.siege_soldier_atk() * tower);
  if s.defender_kind = 'guild' and s.defender_ref is not null then  /* v0254 the defenders' specialists */
    sold_hp := sold_hp * (1 + public.guild_fx(s.defender_ref::uuid, 'g_sold_hp'));
    sold_atk := sold_atk * (1 + public.guild_fx(s.defender_ref::uuid, 'g_sold_atk') + public.guild_fx(s.defender_ref::uuid, 'g_comp_atk'));
  end if;$b$);
select pg_temp.patch('public.siege_battle(bigint)',
  $a$    f := f || jsonb_build_array(public.siege_company_fighter(co, sold_hp, sold_atk, coalesce(g.level, 1)));$a$,
  $b$    f := f || jsonb_build_array(public.lb_company_fx(public.siege_company_fighter(co, sold_hp, sold_atk, coalesce(g.level, 1)), s.attacker));$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Guild cities and enterprises
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.city_res_mult(p_guild uuid, p_res text) returns numeric
language plpgsql stable security definer set search_path = public as $$
begin
  return 1 - public.soft_up(case when p_res like 'ingot\_%' then public.guild_fx(p_guild, 'g_metal')
                                 when p_res like 'gem\_%' or p_res like 'cutgem\_%' then public.guild_fx(p_guild, 'g_stone')
                                 else 0 end, 0.6);
end $$;
revoke execute on function public.city_res_mult(uuid, text) from public, anon, authenticated;

select pg_temp.patch('public.city_build_left(city_builds)',
  $a$greatest(0, r.value::bigint - coalesce((b.paid ->> r.key)::bigint, 0))$a$,
  $b$greatest(0, ceil(r.value::numeric * public.city_res_mult((select st.guild_id from public.settlements st where st.id = b.settlement_id), r.key))::bigint - coalesce((b.paid ->> r.key)::bigint, 0))$b$);
select pg_temp.patch('public.city_build_give(bigint,text,text,bigint,text)',
  $a$set ends_at = now() + make_interval(secs => f.build_secs)$a$,
  $b$set ends_at = now() + make_interval(secs => round(f.build_secs * (1 - public.soft_up(public.guild_fx(s.guild_id, 'g_build_time'), 0.6))))$b$);
select pg_temp.patch('public.city_build_start(bigint,text)',
  $a$if (select count(*) from public.city_builds where settlement_id = s.id) >= public.city_build_max() then$a$,
  $b$if (select count(*) from public.city_builds where settlement_id = s.id) >= public.city_build_max() + floor(public.guild_fx(s.guild_id, 'g_scaffold'))::int then  /* v0254 Scaffolds */$b$);

create or replace function public.enterprise_mult(p_guild uuid, p_type text, p_res text) returns numeric
language plpgsql stable security definer set search_path = public as $$
begin
  return 1 + case p_type
    when 'mine' then public.guild_fx(p_guild, 'g_yield_mine') + case when p_res like 'gem\_%' then public.guild_fx(p_guild, 'g_yield_gem') else 0 end
    when 'sawmill' then public.guild_fx(p_guild, 'g_yield_sawmill')
    when 'garden' then public.guild_fx(p_guild, 'g_yield_garden')
    when 'fishery' then public.guild_fx(p_guild, 'g_yield_fishery')
    else 0 end;
end $$;
revoke execute on function public.enterprise_mult(uuid, text, text) from public, anon, authenticated;

select pg_temp.patch('public.settlement_collect(bigint)',
  $a$      perform public.guild_res_add(s.guild_id, k, floor(v)::bigint);
      goods := goods + floor(v)::int;$a$,
  $b$      perform public.guild_res_add(s.guild_id, k, floor(v * public.enterprise_mult(s.guild_id, s.type, k))::bigint);  /* v0254 */
      goods := goods + floor(v * public.enterprise_mult(s.guild_id, s.type, k))::int;$b$);

-- Lair Hunter.
select pg_temp.patch('public.site_clear()',
  $a$monster_hp = round(monster_hp * public.site_lair_hp()), monster_max_hp = round(monster_max_hp * public.site_lair_hp())$a$,
  $b$monster_hp = round(monster_hp * public.site_lair_hp() * (1 - public.soft_up(public.guild_fx(m.guild_id, 'g_lair'), 0.6))),
         monster_max_hp = round(monster_max_hp * public.site_lair_hp() * (1 - public.soft_up(public.guild_fx(m.guild_id, 'g_lair'), 0.6)))$b$);

-- Hearty Fare.
select pg_temp.patch('public.eat_dish(bigint)',
  $a$make_interval(mins => d.minutes)$a$,
  $b$make_interval(mins => round(d.minutes * (1 + public.charter_any(c.id, 'food_time')))::int)$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 6. The perks still waiting say so
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.charter_rank_up(text)',
  $a$    raise exception 'That perk arrives with the guild update' using detail = public.err_ev('e_charter_later', '[]'::jsonb);$a$,
  $b$    raise exception 'That perk arrives with the siege engines update' using detail = public.err_ev('e_charter_soon', '[]'::jsonb);$b$);
select pg_temp.patch('public.charter_capstone(text)',
  $a$    raise exception 'That perk arrives with the guild update' using detail = public.err_ev('e_charter_later', '[]'::jsonb);$a$,
  $b$    raise exception 'That perk arrives with the siege engines update' using detail = public.err_ev('e_charter_soon', '[]'::jsonb);$b$);

-- A perk needs the nearest perk before it in its branch that is already in force (stage-4 perks are skipped), and a
-- capstone the last perk of its branch that is in force.
create or replace function public.charter_prev_slot(p_prof text, p_branch text, p_slot int) returns int
language sql stable security definer set search_path = public as $$
  select max(y.slot) from public.charter_nodes y where y.prof = p_prof and y.branch = p_branch and y.slot < p_slot and y.stage <= 2
$$;
revoke execute on function public.charter_prev_slot(text, text, int) from public, anon, authenticated;
select pg_temp.patch('public.charter_rank_up(text)',
  $a$  if n.slot > 0 then$a$,
  $b$  if public.charter_prev_slot(n.prof, n.branch, n.slot) is not null then  /* v0254 */$b$);
select pg_temp.patch('public.charter_rank_up(text)',
  $a$x.branch = n.branch and x.slot = n.slot - 1;$a$,
  $b$x.branch = n.branch and x.slot = public.charter_prev_slot(n.prof, n.branch, n.slot);$b$);
select pg_temp.patch('public.charter_capstone(text)',
  $a$x.branch = case when n.slot = 0 then 'mastery' else 'guild' end and x.slot = 3;$a$,
  $b$x.branch = case when n.slot = 0 then 'mastery' else 'guild' end
       and x.slot = public.charter_prev_slot(n.prof, case when n.slot = 0 then 'mastery' else 'guild' end, 99);$b$);
-- ---- Ukrainian (written by scripts/l10n0186/gen.mjs) ----
-- Interface, patch notes and journal lines (11)
with t(k, uk, src) as (values
  ('Works for your whole guild in sieges, the battle for the land, guild cities and enterprises. For each perk the guild''s best specialist counts.', 'Діє для всієї гільдії в облогах, битві за землю, містах і промислах гільдії. Для кожного вміння рахується найкращий фахівець гільдії.', 'Works for your whole guild in sieges, the battle for the land, guild cities and enterprises. For each perk the guild''s best specialist counts.'),
  ('Arrives with the siege engines update.', 'З’явиться з оновленням облогових машин.', 'Arrives with the siege engines update.'),
  ('<strong>Guild service</strong> perks work for the whole guild: for each perk the guild''s best specialist counts, and perks of different professions that do the same thing add up. They make siege repairs and assault strikes stronger, the garrisons of lands the guild holds bigger, the guild''s heroes and settlement soldiers tougher in the battle for the land, enemy companies weaker, guild city projects cheaper and quicker, and guild mines, sawmills, gardens and fishing huts richer.', 'Вміння <strong>Служби гільдії</strong> діють для всієї гільдії: для кожного вміння рахується найкращий фахівець гільдії, а вміння різних професій, що роблять те саме, додаються. Вони посилюють ремонти й штурмові удари в облогах, збільшують гарнізони земель гільдії, роблять героїв і вояків поселень гільдії міцнішими в битві за землю, послаблюють ворожі роти, здешевлюють і пришвидшують будови міста гільдії, а копальні, лісопилки, сади й рибальські хатини гільдії роблять багатшими.', '<strong>Guild service</strong> perks work for the whole guild: for each perk the guild''s best specialist counts, and perks of different professions that do the same thing add up. They make siege repairs and assault strikes stronger, the garrisons of lands the guild holds bigger, the guild''s heroes and settlement soldiers tougher in the battle for the land, enemy companies weaker, guild city projects cheaper and quicker, and guild mines, sawmills, gardens and fishing huts richer.'),
  ('Guild capstones that work now: <strong>Breaker of Gates</strong> (your assault strikes hit twice as hard), <strong>Collapse</strong> (your first assault strike of a siege also tears down 10% of the garrison), <strong>Rune of Thorns</strong> (attackers of your guild''s walls take back 5% of the damage they deal) and <strong>Outriders</strong> (your guild''s away heroes fight the battle for the land with +15% HP).', 'Гільдійні вершини, що вже діють: <strong>Трощитель брам</strong> (твої штурмові удари вдвічі сильніші), <strong>Обвал</strong> (твій перший штурмовий удар в облозі ще й знімає 10% гарнізону), <strong>Руна терну</strong> (нападники на мури твоєї гільдії отримують назад 5% завданої шкоди) і <strong>Роз’їзди</strong> (відсутні герої твоєї гільдії б’ються в битві за землю з +15% здоров’я).', 'Guild capstones that work now: <strong>Breaker of Gates</strong> (your assault strikes hit twice as hard), <strong>Collapse</strong> (your first assault strike of a siege also tears down 10% of the garrison), <strong>Rune of Thorns</strong> (attackers of your guild''s walls take back 5% of the damage they deal) and <strong>Outriders</strong> (your guild''s away heroes fight the battle for the land with +15% HP).'),
  ('Siege engines, fire pots, rallies, revives, Work Orders and Supply Contracts and a few more perks are marked and arrive with the siege engines update.', 'Облогові машини, вогняні горщики, згуртування, підняття полеглих, Замовлення й Контракти на постачання та ще кілька вмінь позначено — вони з’являться з оновленням облогових машин.', 'Siege engines, fire pots, rallies, revives, Work Orders and Supply Contracts and a few more perks are marked and arrive with the siege engines update.'),
  ('Guild service: most perks of the charters'' Guild service branch now work, for the whole guild. For each perk the guild''s best specialist counts, and perks of different professions that do the same thing add up.', 'Служба гільдії: більшість умінь гілки Служба гільдії тепер діють для всієї гільдії. Для кожного вміння рахується найкращий фахівець гільдії, а вміння різних професій, що роблять те саме, додаються.', 'Guild service: most perks of the charters'' Guild service branch now work, for the whole guild. For each perk the guild''s best specialist counts, and perks of different professions that do the same thing add up.'),
  ('Sieges: Wall Mender makes repairs stronger, Undermine makes assault strikes stronger (Countermine answers it), Wall Runes let the garrison take less (Unbinding answers it), Rune of Haste shortens the breather between strikes, and Palisades and Ward Stones give lands your guild holds a bigger garrison.', 'Облоги: Лагодій мурів посилює ремонти, Підкоп — штурмові удари (Контрпідкоп йому протидіє), Руни мурів зменшують шкоду гарнізону (Розв’язання їм протидіє), Руна поспіху скорочує перепочинок між ударами, а Частоколи й Камені-обереги збільшують гарнізон земель твоєї гільдії.', 'Sieges: Wall Mender makes repairs stronger, Undermine makes assault strikes stronger (Countermine answers it), Wall Runes let the garrison take less (Unbinding answers it), Rune of Haste shortens the breather between strikes, and Palisades and Ward Stones give lands your guild holds a bigger garrison.'),
  ('The battle for the land: your guild''s heroes get more HP, armor, dodge, accuracy, spell power, HP and mana each round and tenacity from Standard Bearer, Siege Rations, Field Forge, Light Harness, Prism Lenses, Focusing Gems, Battlefield Herbs, Field Tonics, Tents and Bedrolls, Camp Cook and Antidotes. Garrison Arms, Guild Colours, War Banner, Garrison Kitchens and Salted Stores make your settlement soldiers stronger; Snare Lines and Smoke Screens weaken the enemy''s.', 'Битва за землю: герої твоєї гільдії отримують більше здоров’я, броні, ухилення, влучності, сили чарів, здоров’я й мани щораунду та стійкості від Знаменосця, Облогових пайків, Польової кузні, Легкої збруї, Призматичних лінз, Фокусувальних самоцвітів, Трав поля бою, Польових тоніків, Наметів і підстилок, Табірного кухаря й Протиотрут. Зброя гарнізону, Барви гільдії, Бойовий стяг, Кухні гарнізону й Солоні запаси посилюють вояків твоїх поселень; Ряди сильців і Димові завіси послаблюють ворожих.', 'The battle for the land: your guild''s heroes get more HP, armor, dodge, accuracy, spell power, HP and mana each round and tenacity from Standard Bearer, Siege Rations, Field Forge, Light Harness, Prism Lenses, Focusing Gems, Battlefield Herbs, Field Tonics, Tents and Bedrolls, Camp Cook and Antidotes. Garrison Arms, Guild Colours, War Banner, Garrison Kitchens and Salted Stores make your settlement soldiers stronger; Snare Lines and Smoke Screens weaken the enemy''s.'),
  ('Guild cities and enterprises: Gatehouse Smith and Ore Tithe lower the ingots and gems projects need, Swift Raising builds faster, Scaffolds lets one more project go up at ranks 5 and 10; Deep Shafts, Gem Tithe, Sawmill Foreman, Garden Steward and Fishing Fleet make guild mines, sawmills, gardens and fishing huts bring home more. Lair Hunter weakens lair broods and Tanner''s Trade gives the whole guild more hides.', 'Міста й промисли гільдії: Коваль брами й Рудна десятина зменшують потребу будов у зливках і самоцвітах, Швидке зведення пришвидшує будівництво, Риштування на 5-му й 10-му рангах дозволяє вести ще одну будову; Глибокі шахти, Десятина самоцвітів, Десятник лісопилки, Доглядач саду й Рибальська флотилія збільшують те, що приносять копальні, лісопилки, сади й рибальські хатини гільдії. Мисливець на лігва послаблює виводки лігв, а Чинбарське ремесло дає всій гільдії більше шкур.', 'Guild cities and enterprises: Gatehouse Smith and Ore Tithe lower the ingots and gems projects need, Swift Raising builds faster, Scaffolds lets one more project go up at ranks 5 and 10; Deep Shafts, Gem Tithe, Sawmill Foreman, Garden Steward and Fishing Fleet make guild mines, sawmills, gardens and fishing huts bring home more. Lair Hunter weakens lair broods and Tanner''s Trade gives the whole guild more hides.'),
  ('Guild capstones that work now: Breaker of Gates, Collapse, Rune of Thorns and Outriders. Hunter''s Cover and Hearty Fare help you yourself.', 'Гільдійні вершини, що вже діють: Трощитель брам, Обвал, Руна терну й Роз’їзди. Мисливська схованка й Ситна їжа допомагають тобі самому.', 'Guild capstones that work now: Breaker of Gates, Collapse, Rune of Thorns and Outriders. Hunter''s Cover and Hearty Fare help you yourself.'),
  ('Siege engines, fire pots, rallies, revives, Work Orders and Supply Contracts and a few more perks are marked and come with the siege engines update. A perk no longer waits for a perk before it that is not in force yet.', 'Облогові машини, вогняні горщики, згуртування, підняття полеглих, Замовлення й Контракти на постачання та ще кілька вмінь позначено — вони прийдуть з оновленням облогових машин. Вміння більше не чекає на попереднє вміння, яке ще не діє.', 'Siege engines, fire pots, rallies, revives, Work Orders and Supply Contracts and a few more perks are marked and come with the siege engines update. A perk no longer waits for a perk before it that is not in force yet.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.25.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (1)
with t(k, uk, src) as (values
  ('e_charter_soon', 'Це вміння з’явиться з оновленням облогових машин', 'That perk arrives with the siege engines update')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.25.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (25)
with t(k, uk, src) as (values
  ('Each rank: your guild''s settlement companies in the battle for the land hit 3% harder.', 'Кожен ранг: роти поселень твоєї гільдії б’ють на 3% сильніше в битві за землю.', 'Each rank: your guild''s settlement companies in the battle for the land hit 3% harder.'),
  ('Each rank: guild mines bring home 3% more gems.', 'Кожен ранг: копальні гільдії приносять на 3% більше самоцвітів.', 'Each rank: guild mines bring home 3% more gems.'),
  ('Each rank: your guild''s casters deal 2% more spell damage in the battle for the land.', 'Кожен ранг: заклиначі твоєї гільдії завдають на 2% більше шкоди чарами в битві за землю.', 'Each rank: your guild''s casters deal 2% more spell damage in the battle for the land.'),
  ('Each rank: your guild''s heroes in the battle for the land shrug off poison, bleeding and stuns 3% more.', 'Кожен ранг: герої твоєї гільдії в битві за землю на 3% краще скидають отруту, кровотечу й оглушення.', 'Each rank: your guild''s heroes in the battle for the land shrug off poison, bleeding and stuns 3% more.'),
  ('Each rank: your guild''s heroes regain 1% mana each round of the battle for the land.', 'Кожен ранг: герої твоєї гільдії відновлюють 1% мани кожен раунд битви за землю.', 'Each rank: your guild''s heroes regain 1% mana each round of the battle for the land.'),
  ('Each rank: your guild''s heroes regain 0.5% HP each round of the battle for the land.', 'Кожен ранг: герої твоєї гільдії відновлюють 0,5% здоров’я кожен раунд битви за землю.', 'Each rank: your guild''s heroes regain 0.5% HP each round of the battle for the land.'),
  ('Each rank: guild city projects take 4% less time to build.', 'Кожен ранг: будови міста гільдії зводяться на 4% швидше.', 'Each rank: guild city projects take 4% less time to build.'),
  ('Each rank: the lair brood your guild must beat to found an enterprise has 3% less HP.', 'Кожен ранг: виводок лігва, який гільдія має здолати, щоб заснувати промисел, має на 3% менше здоров’я.', 'Each rank: the lair brood your guild must beat to found an enterprise has 3% less HP.'),
  ('Each rank: dishes you eat last 5% longer.', 'Кожен ранг: страви, які ти їси, діють на 5% довше.', 'Each rank: dishes you eat last 5% longer.'),
  ('Your assault strikes on a garrison hit twice as hard.', 'Твої штурмові удари по гарнізону вдвічі сильніші.', 'Your assault strikes on a garrison hit twice as hard.'),
  ('Each rank: guild city projects need 4% fewer gems and cut gems.', 'Кожен ранг: будови міста гільдії потребують на 4% менше самоцвітів і гранованих самоцвітів.', 'Each rank: guild city projects need 4% fewer gems and cut gems.'),
  ('Your guild''s away heroes fight the battle for the land with +15% HP.', 'Відсутні герої твоєї гільдії б’ються в битві за землю з +15% здоров’я.', 'Your guild''s away heroes fight the battle for the land with +15% HP.'),
  ('Your first assault strike of each siege also tears down 10% of the garrison at once.', 'Твій перший штурмовий удар у кожній облозі ще й одразу знімає 10% гарнізону.', 'Your first assault strike of each siege also tears down 10% of the garrison at once.'),
  ('Each rank: your guild''s garrisons take 3% less damage from assault strikes.', 'Кожен ранг: гарнізони твоєї гільдії отримують на 3% менше шкоди від штурмових ударів.', 'Each rank: your guild''s garrisons take 3% less damage from assault strikes.'),
  ('Each rank: guild city projects need 4% fewer ingots.', 'Кожен ранг: будови міста гільдії потребують на 4% менше зливків.', 'Each rank: guild city projects need 4% fewer ingots.'),
  ('Each rank: your guild''s assault strikes on a garrison hit 3% harder.', 'Кожен ранг: штурмові удари твоєї гільдії по гарнізону на 3% сильніші.', 'Each rank: your guild''s assault strikes on a garrison hit 3% harder.'),
  ('Each rank: your guild''s heroes may strike or repair 3 s sooner in a siege.', 'Кожен ранг: герої твоєї гільдії можуть бити чи лагодити в облозі на 3 с раніше.', 'Each rank: your guild''s heroes may strike or repair 3 s sooner in a siege.'),
  ('Each rank: your guild''s settlement soldiers hit 3% harder in the battle for the land.', 'Кожен ранг: вояки поселень твоєї гільдії б’ють на 3% сильніше в битві за землю.', 'Each rank: your guild''s settlement soldiers hit 3% harder in the battle for the land.'),
  ('Each rank: everyone in your guild has +4% chance of one more hide.', 'Кожен ранг: усі у твоїй гільдії мають +4% шансу на ще одну шкуру.', 'Each rank: everyone in your guild has +4% chance of one more hide.'),
  ('Each rank: your guild''s heroes in the battle for the land get +2% max HP.', 'Кожен ранг: герої твоєї гільдії в битві за землю отримують +2% макс. здоров’я.', 'Each rank: your guild''s heroes in the battle for the land get +2% max HP.'),
  ('Each rank: lands your guild holds have +3% garrison.', 'Кожен ранг: землі твоєї гільдії мають +3% гарнізону.', 'Each rank: lands your guild holds have +3% garrison.'),
  ('Each rank: your guild''s heroes in the battle for the land hit 3% more often.', 'Кожен ранг: герої твоєї гільдії в битві за землю влучають на 3% частіше.', 'Each rank: your guild''s heroes in the battle for the land hit 3% more often.'),
  ('Each rank: your guild''s heroes regain 1% HP each round of the battle for the land.', 'Кожен ранг: герої твоєї гільдії відновлюють 1% здоров’я кожен раунд битви за землю.', 'Each rank: your guild''s heroes regain 1% HP each round of the battle for the land.'),
  ('Each rank: your guild''s heroes regain 3% more mana each round of the battle for the land.', 'Кожен ранг: герої твоєї гільдії відновлюють на 3% більше мани кожен раунд битви за землю.', 'Each rank: your guild''s heroes regain 3% more mana each round of the battle for the land.'),
  ('Each rank: the enemy''s Wall Runes are 4% weaker against your guild.', 'Кожен ранг: ворожі Руни мурів на 4% слабші проти твоєї гільдії.', 'Each rank: the enemy''s Wall Runes are 4% weaker against your guild.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.25.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
