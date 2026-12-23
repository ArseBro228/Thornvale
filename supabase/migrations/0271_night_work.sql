-- v0.36.1 "A night's work": Auto-Battle and Auto-Gathering while you are away. Every hour of a night is worked out as if it were that hour:
-- its meal, its weather, its dark. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The end of a fight is saved in one piece
-- ---------------------------------------------------------------------------------------------------------------
-- battle_save wrote the result first and the state of the hero and the foe after it. Everything that reacts to the end of a fight (deeds for the growing nodes, a Mimic's new
-- Echoes, reserved mana) read the state from before the last turn. An Auto-Battle fight is saved only once, so there it read the state from before the FIRST turn:
-- no combo, no blow taken and no broken Poise ever counted, and a Mimic learned nothing. One update instead of up to four, too.
create or replace function public.battle_save(b public.battles) returns void language plpgsql security definer set search_path to 'public' as $$
#variable_conflict use_column
begin
  update public.battles x set
    status = b.status, turn = b.turn, hero_hp = b.hero_hp, monster_hp = b.monster_hp, monster_max_hp = b.monster_max_hp,
    swings_left = b.swings_left, swings_total = b.swings_total, speed_meter = b.speed_meter,
    skill_cd = b.skill_cd, skill_cds = b.skill_cds, bandages = b.bandages, guarding = b.guarding,
    stunned = b.stunned, m_weak_turns = b.m_weak_turns, m_weak_pct = b.m_weak_pct,
    mana = b.mana, shield = b.shield, dot_dmg = b.dot_dmg, dot_turns = b.dot_turns, dot_type = b.dot_type,
    log = b.log, hits = b.hits, crits = b.crits, dmg_dealt = b.dmg_dealt, dmg_taken = b.dmg_taken,
    best_hit = b.best_hit, xp = b.xp, gold = b.gold, loot_item = b.loot_item, ended_at = b.ended_at,
    pets = coalesce(b.pets, '[]'::jsonb), distance = b.distance, turn_at = b.turn_at, potions = b.potions,
    -- the big ones keep their stored form when nothing changed
    hero = case when x.hero is distinct from b.hero then b.hero else x.hero end,
    m_state = case when x.m_state is distinct from coalesce(b.m_state, '{}'::jsonb) then coalesce(b.m_state, '{}'::jsonb) else x.m_state end,
    h_state = case when x.h_state is distinct from coalesce(b.h_state, '{}'::jsonb) then coalesce(b.h_state, '{}'::jsonb) else x.h_state end,
    -- the next of a pack steps up
    monster_name = b.monster_name, monster_level = b.monster_level, monster_atk = b.monster_atk,
    m_dmg_type = b.m_dmg_type, m_res = b.m_res, monster_heavy = b.monster_heavy
  where x.id = b.id;
end $$;
revoke all on function public.battle_save(public.battles) from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. The clock of a night away
-- ---------------------------------------------------------------------------------------------------------------
-- A night away is worked out in one go when the player is back, and until now meals, moonlight and the weather were asked for at that moment: a meal eaten in the evening
-- did nothing for the whole night, and one dish that Auto-eat took in the morning worked for all of it. tv.at is the moment that is being worked out.
create or replace function public.play_now() returns timestamptz language sql stable as $$
  select coalesce(nullif(current_setting('tv.at', true), '')::timestamptz, now())
$$;
alter table public.character_meals add column if not exists since timestamptz not null default '-infinity';
create or replace function public.meal_since() returns trigger language plpgsql set search_path to 'public' as $$
begin new.since := public.play_now(); return new; end $$;
revoke all on function public.meal_since() from public, anon, authenticated;
drop trigger if exists meal_since on public.character_meals;
create trigger meal_since before insert or update of dish_id, until on public.character_meals for each row execute function public.meal_since();

-- Sets the clock for these heroes (null: back to now). What was remembered about them is dropped when a meal ends or night falls in between.
create or replace function public.play_at(ids uuid[], t timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare sig text;
begin
  if t is null or t >= now() then
    if coalesce(current_setting('tv.at', true), '') = '' then return; end if;
    perform set_config('tv.at', '', true); perform set_config('tv.at_sig', '', true);
    perform public.stats_forget();
    return;
  end if;
  perform set_config('tv.at', t::text, true);
  sig := concat_ws('|', public.world_night(t), (select string_agg(m.character_id::text || m.slot || m.dish_id, ',' order by m.character_id, m.slot)
                                                  from public.character_meals m where m.character_id = any (ids) and m.since <= t and m.until > t));
  if sig is distinct from current_setting('tv.at_sig', true) then
    perform set_config('tv.at_sig', sig, true);
    perform public.stats_forget();
  end if;
end $$;
revoke all on function public.play_at(uuid[], timestamptz) from public, anon, authenticated;
-- When the next meal of this hero begins or ends.
create or replace function public.meal_edge(cid uuid, t timestamptz) returns timestamptz language sql stable security definer set search_path to 'public' as $$
  select min(x.e) from public.character_meals m cross join lateral (values (m.since), (m.until)) x(e) where m.character_id = cid and x.e > t
$$;
revoke all on function public.meal_edge(uuid, timestamptz) from public, anon, authenticated;

select pg_temp.patch('public.food_fx(uuid, text)', 'm.until > now()', 'm.since <= public.play_now() and m.until > public.play_now()');
select pg_temp.patch('public.food_auto_eat(uuid, text)', 'm.slot = p_slot and m.until > now()', 'm.slot = p_slot and m.until > public.play_now()');
select pg_temp.patch('public.food_auto_eat(uuid, text)', 'd.id, now() + make_interval(mins => mins)', 'd.id, public.play_now() + make_interval(mins => mins)');
create or replace function public.food_fill(cid uuid, p_hunger numeric, p_thirst numeric) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters; t timestamptz := public.play_now();
begin
  select * into c from public.characters where id = cid;
  t := greatest(t, coalesce(c.food_at, t));   /* v0361: a dish of a night away */
  update public.characters
     set hp = public.hp_at(cid, greatest(t, hp_updated_at)), hp_updated_at = greatest(t, hp_updated_at),
         hunger = least(100, public.hero_hunger(c, t) + greatest(0, coalesce(p_hunger, 0))),
         thirst = least(100, public.hero_thirst(c, t) + greatest(0, coalesce(p_thirst, 0))),
         food_at = t
   where id = cid;
end $$;
revoke all on function public.food_fill(uuid, numeric, numeric) from public, anon, authenticated;
select pg_temp.patch('public.quench_gather(uuid)', 'public.hero_thirst(c) >=', 'public.hero_thirst(c, public.play_now()) >=');
select pg_temp.patch('public.battle_aid(public.battles)', 'public.world_night(now())', 'public.world_night(public.play_now())');
select pg_temp.patch('public.skill_moment(public.skills, integer, integer)', 'public.world_night(now())', 'public.world_night(public.play_now())');
select pg_temp.patch('public.web_dmg(uuid)', 'public.world_night(now())', 'public.world_night(public.play_now())');
select pg_temp.patch('public.gather_food(uuid, public.zones, integer, integer, jsonb)', '''y_food'', now())', '''y_food'', public.play_now())');
drop function if exists public.battle_save_core(public.battles);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Auto-Battle: what a fight taught, and when the quick way may start
-- ---------------------------------------------------------------------------------------------------------------
-- What a won fight adds to the deeds of a hero (the growing nodes of the web). Real fights and the ones worked out from a sample use the same words now;
-- before, the quick way guessed them and the real fights of Auto-Battle left most of them out.
create or replace function public.battle_deed_of(b public.battles, t timestamptz) returns jsonb language plpgsql stable set search_path to 'public' as $$
declare tl jsonb := coalesce(b.h_state -> 'tl', '{}'::jsonb); o jsonb := '{"wins": 1}';
begin
  if public.world_night(t) then o := o || '{"night": 1}'; end if;
  if b.kind = 'boss' then o := o || '{"boss": 1}'; end if;
  if b.group_id is not null then o := o || '{"party": 1}'; end if;
  if tl ? 'b' then o := o || jsonb_build_object('blows', tl -> 'b'); end if;
  if tl ? 'c' then o := o || jsonb_build_object('combos', tl -> 'c'); end if;
  if tl ? 'p' then o := o || jsonb_build_object('breaks', tl -> 'p'); end if;
  if b.crits > 0 then o := o || jsonb_build_object('crits', b.crits); end if;
  if b.hero_hp < b.hero_max_hp * 0.25 then o := o || '{"close": 1}'; end if;
  if b.dmg_taken <= 0 then o := o || '{"clean": 1}'; end if;
  if b.turn >= 10 then o := o || '{"long": 1}'; end if;
  return o;
end $$;
revoke all on function public.battle_deed_of(public.battles, timestamptz) from public, anon, authenticated;
create or replace function public.battle_deeds() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  if new.character_id is null or old.status <> 'active' or new.status <> 'won' then return new; end if;
  if new.hero ->> 'class' = 'mimic' then   /* v0350 */
    perform public.echo_learn(new.character_id, array(select jsonb_array_elements_text(coalesce(new.m_state -> 'sn', '[]'::jsonb))),
      (select m.traits from public.monsters m where m.id = new.monster_id), new.monster_id);
  end if;
  perform public.deeds_add(new.character_id, public.battle_deed_of(new, public.play_now()));
  perform public.gear_feed(new.character_id, 1);   /* v0348 */
  return new;
end $$;

-- The sample was thrown away whenever the hero's numbers moved by more than 5%, and they were read at the END of a fight, with everything the fight had added.
-- A Necromancer who ended one fight with a passive running and the next one without it never got past two fights: all night was played blow by blow
-- (forty times the work, and hundreds of requests after a long night). The sheet of the hero is compared now.
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)',
$a$  core := jsonb_build_object('atk', public.hn(b, 'atk'), 'matk', public.hn(b, 'matk'), 'def', public.hn(b, 'def'),
                             'max_hp', b.hero_max_hp, 'max_mana', b.max_mana, 'speed', public.hn(b, 'speed'),
                             'crit', public.hn(b, 'crit'), 'dodge', public.hn(b, 'dodge'), 'block', public.hn(b, 'block'),
                             'lifesteal', public.hn(b, 'lifesteal'), 'double', public.hn(b, 'double'), 'thorns', public.hn(b, 'thorns'));$a$,
$b$  core := (select jsonb_build_object('atk', s.atk, 'matk', s.matk, 'def', s.def, 'max_hp', s.max_hp, 'max_mana', s.max_mana, 'speed', s.speed,
                                     'crit', s.crit, 'dodge', s.dodge, 'double', s.double, 'lifesteal', s.gear_lifesteal + p.lifesteal, 'thorns', p.thorns)
             from public.char_stats(cid) s cross join public.perk_set(cid) p);   /* v0361: the sheet, not what a fight has added to it */$b$);
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)',
$a$public.clime_sig((select$a$,
$b$(select string_agg(cm.slot || cm.dish_id, ',' order by cm.slot) from public.character_meals cm where cm.character_id = cid and cm.since <= t and cm.until > t) /* v0361 */, public.clime_sig((select$b$);
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)',
$a$    'amb', case when b.ambush then true end,$a$,
$b$    'amb', case when b.ambush then true end,
    'dl', case when b.status = 'won' then public.battle_deed_of(b, t) - 'wins' - 'night' end,   /* v0361 */$b$);

select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)',
$a$  perform public.deeds_add(cid, jsonb_build_object('wins', n, 'blows', 4 * n, 'combos', n, 'crits', 2 * n, 'breaks', n / 3, 'long', n / 5, 'close', n / 12, 'clean', n / 10 /* v0349 */)   /* v0347 deeds */
    || case when public.world_night(now()) then jsonb_build_object('night', n) else '{}'::jsonb end
    || case when m.kind = 'boss' then jsonb_build_object('boss', n) else '{}'::jsonb end);
$a$, $b$  -- v0361: auto_ff counts the deeds, from the fights of the sample
$b$);
select pg_temp.patch('public.auto_ff(uuid, timestamptz)',
$a$  win := extract(epoch from least(now(), public.clime_until(c.action_zone, t)) - t);  /* v0271: one night, one weather */$a$,
$b$  win := extract(epoch from least(now(), public.clime_until(c.action_zone, t), public.meal_edge(cid, t)) - t);  /* v0271: one night, one weather; v0361: one meal */$b$);
select pg_temp.patch('public.auto_ff(uuid, timestamptz)',
$a$    -- Hired companions that came out of a won fight standing get the win.$a$,
$b$    -- v0361: the deeds of these fights, as the sample had them
    perform public.deeds_add(cid, jsonb_build_object('wins', n_won)
      || case when n_won > 0 and public.world_night(t) then jsonb_build_object('night', n_won) else '{}'::jsonb end
      || (select coalesce(jsonb_object_agg(q.k, q.n), '{}'::jsonb)
            from (select e.key as k, sum(e.value::bigint) as n
                    from unnest(idx) u(i) cross join lateral jsonb_each_text(coalesce(s.sample -> u.i -> 'dl', '{}'::jsonb)) e
                   group by 1) q));

    -- Hired companions that came out of a won fight standing get the win.$b$);

-- Every fight of a night away happens at its own hour.
select pg_temp.patch('public.sync_core_v0166()',
$a$      t := greatest(c.action_ends_at, now() - public.offline_cap());
      s := public.auto_style(c.id, c.auto_monster);$a$,
$b$      t := greatest(c.action_ends_at, now() - public.offline_cap());
      perform public.play_at(array[c.id], t);   /* v0361 */
      s := public.auto_style(c.id, c.auto_monster);$b$);
select pg_temp.patch('public.sync_core_v0166()',
$a$  perform set_config('tv.cs_on', '0', true);
  if fights > 0 then$a$,
$b$  perform public.play_at(null, null);   /* v0361 */
  perform set_config('tv.cs_on', '0', true);
  if fights > 0 then$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Auto-Gathering: hour by hour, and the dark counts
-- ---------------------------------------------------------------------------------------------------------------
-- A night at the vein was worked out with the weather, the drink and the hour of the moment the player came back: at noon a whole night was a day without ambushes.
-- It goes stretch by stretch now, and a stretch ends when the weather, the light or a drink changes. In the wild the dark drains whoever works there: with the game open
-- a hero fell after half an hour of night, with the game closed they worked until morning at zero health and fell only then. Now the work ends when they fall.
create or replace function public.dark_fall_at(cid uuid, a timestamptz, z timestamptz) returns timestamptz language plpgsql stable security definer set search_path to 'public' as $$
declare c public.characters; lo timestamptz := a; hi timestamptz; m timestamptz;
begin
  select * into c from public.characters where id = cid;
  if public.hero_gloom(c) <= 0 then return null; end if;
  for i in 1 .. 60 loop   -- light and weather change every few hours, and by day the wounds close again
    exit when lo >= z;
    hi := least(z, public.clime_until(c.location, lo));
    if public.hp_at(cid, hi) <= 0 then
      for k in 1 .. 24 loop
        exit when hi - lo <= interval '5 seconds';
        m := lo + (hi - lo) / 2;
        if public.hp_at(cid, m) > 0 then lo := m; else hi := m; end if;
      end loop;
      return hi;
    end if;
    lo := hi;
  end loop;
  return null;
end $$;
revoke all on function public.dark_fall_at(uuid, timestamptz, timestamptz) from public, anon, authenticated;

select pg_temp.patch('public.gather_finish_v0206(uuid)', 'x_stdy numeric := 0;  /* v0318 */', 'x_stdy numeric := 0;  /* v0318 */ seg timestamptz; fall timestamptz;  /* v0361 */');
select pg_temp.patch('public.gather_finish_v0206(uuid)',
$a$  at := greatest(coalesce(c.action_started_at, now()), now() - public.offline_cap());
$a$, $b$  /* v0361: this stretch of the night. Twelve hours count, up to the moment the hero fell if the dark was faster than the player */
  at := coalesce(c.action_started_at, now());
  if at < now() - public.offline_cap() then
    fall := public.dark_fall_at(cid, at, now());
    at := greatest(at, coalesce(fall, now()) - public.offline_cap());
  end if;
  perform public.play_at(array[cid], at);
  seg := least(now(), public.clime_until(z.id, at), public.meal_edge(cid, at));
  fall := public.dark_fall_at(cid, at, seg);
$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)', '''y_'' || z.gather, now())', '''y_'' || z.gather, public.play_now())');
select pg_temp.patch('public.gather_finish_v0206(uuid)', 'public.clime_fx(z.region, ''ambush'', now()) * case when public.world_night(now())', 'public.clime_fx(z.region, ''ambush'', public.play_now()) * case when public.world_night(public.play_now())');
select pg_temp.patch('public.gather_finish_v0206(uuid)',
$a$    exit when at + make_interval(secs => secs) > now();
    at := at$a$,
$b$    if fall is not null and at + make_interval(secs => secs) > fall then why := 'dark'; exit; end if;   /* v0361 */
    exit when at + make_interval(secs => secs) > now() or (at >= seg and seg < now());
    at := at$b$);
-- (the hero's health is written down as of the last try, not as of the start of the stretch)
select pg_temp.patch('public.gather_finish_v0206(uuid)', '  run := run || jsonb_build_object(''ended'', now(), ''why'', why);
', '  run := run || jsonb_build_object(''ended'', now(), ''why'', why);
  perform public.play_at(array[cid], at);   /* v0361 */
');
select pg_temp.patch('public.gather_finish(uuid)', '    exit when ok;
', '    continue when ok and exists (select 1 from public.characters ch where ch.id = cid and ch.action = ''gather'' and ch.action_ends_at <= now()
                                   and clock_timestamp() - statement_timestamp() < interval ''4 seconds'');   /* v0361: the next stretch */
    exit when ok;
');
select pg_temp.patch('public.gather_finish_v0206(uuid)', '  if why = ''ambush'' then run := run ||', '  if why = ''dark'' then run := run || jsonb_build_object(''dark_at'', fall); end if;   /* v0361 */
  if why = ''ambush'' then run := run ||');
select pg_temp.patch('public.gather_finish(uuid)', '  perform public.gather_fights_note(cid);
  if tries0', '  perform public.play_at(null, null);   /* v0361 */
  select gather_run into run from public.characters where id = cid;
  if run ? ''dark_at'' then   /* v0361: felled at work, and carried to the nearest hearth like anyone else */
    t := (run ->> ''dark_at'')::timestamptz;
    update public.characters set gather_run = run - ''dark_at'' where id = cid;
    if public.gloom_fall(cid, t < now() - interval ''5 minutes'') then
      update public.characters set hp_updated_at = least(now(), t) where id = cid;   -- and has rested there since
    end if;
  end if;
  perform public.gather_fights_note(cid);
  if tries0');
select pg_temp.patch('public.gather_finish(uuid)', '    b := public.battle_new(cid, amb, ''auto'', t, true);', '    perform public.play_at(array[cid], t);   /* v0361 */
    b := public.battle_new(cid, amb, ''auto'', t, true);');
select pg_temp.patch('public.gather_summary(jsonb, text)', '                    when ''beaten''', '                    when ''dark'' then ''The dark takes the last of your strength while you work. ''   /* v0361 */
                    when ''beaten''');

-- After every ambush of the night the hero's health was written down as it is now, not as it was then: whoever came back by day had never been hurt.
select pg_temp.patch('public.characters_gloom_stamp()', '  new.hp := public.hp_at(old.id, now());
  new.hp_updated_at := greatest(old.hp_updated_at, now());', '  new.hp := public.hp_at(old.id, public.play_now());
  new.hp_updated_at := greatest(old.hp_updated_at, public.play_now());   /* v0361 */');

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Group Auto-Battle: the same dark, the same weather
-- ---------------------------------------------------------------------------------------------------------------
-- The rest between two fights was counted as in a lit land. Beyond the hearth-light nobody heals that fast: the group went into the next fight half dead, or stood with nobody able to fight.
create or replace function public.party_auto_schedule(r public.party_autos, t0 timestamptz) returns timestamptz language plpgsql security definer set search_path to 'public' as $$
declare m record; st record; z public.zones; hp int; need int; rest numeric := 0; one numeric; walk numeric := 3; ends timestamptz;
begin
  select * into z from public.zones where id = r.zone_id;
  for m in select c as hero, c.id from public.characters c where c.group_auto = r.id loop
    select * into st from public.char_stats(m.id);
    hp := public.hp_at(m.id, t0);
    need := greatest(1, ceil(st.max_hp * r.rest_at / 100.0));
    one := public.rest_secs(m.hero, hp, need, st.max_hp, t0);   /* v0361: the camp fire against the dark */
    if one is null then
      perform public.party_auto_end(r.id, 'dark');
      return t0 + interval '1 day';
    end if;
    rest := greatest(rest, one);
    walk := greatest(walk, z.hunt_seconds * (1 - public.soft_up(public.perk_bonus(m.id, 'hunt_speed'), 0.40)) * public.clime_fx_zone(z.id, 'hunt', t0));
  end loop;
  ends := t0 + make_interval(secs => rest + walk);
  update public.party_autos set next_at = ends where id = r.id;
  update public.characters
     set action = 'group', action_zone = r.zone_id, action_started_at = t0, action_ends_at = ends
   where group_auto = r.id;
  return ends;
end $$;
revoke all on function public.party_auto_schedule(public.party_autos, timestamptz) from public, anon, authenticated;
select pg_temp.patch('public.party_auto_run(bigint, boolean)', '    res := public.party_auto_fight(r, t);', '    perform public.play_at((select array_agg(id) from public.characters where group_auto = rid), t);   /* v0361 */
    res := public.party_auto_fight(r, t);');
select pg_temp.patch('public.party_auto_run(bigint, boolean)', '  end loop;
  perform set_config(''tv.cs_on'', ''0'', true);', '  end loop;
  perform public.play_at(null, null);   /* v0361 */
  perform set_config(''tv.cs_on'', ''0'', true);');
select pg_temp.patch('public.party_auto_release(uuid, bigint, text)', '        when ''offline'' then', '        when ''dark'' then format(''Group Auto-Battle is over: the dark presses in faster than your camp fires can mend you. Fights %s, won %s. +%s XP, +%s gold for you.'', a.fights, a.won, a.xp, a.gold)   /* v0361 */
        when ''offline'' then');

-- ---------------------------------------------------------------------------------------------------------------
-- 6. The skills of a hero in a fight, faster
-- ---------------------------------------------------------------------------------------------------------------
-- The Sigils a hero owns and the rules of the tree were looked up again for every skill on every turn. Once is enough: a group's fight takes a third less time.
select pg_temp.patch('public.battle_skills(public.battles)', '#variable_conflict use_column
begin
  return query', '#variable_conflict use_column
declare v_own text[] := public.sigils_owned(b.character_id); v_rules text[] := public.hero_rules(b.character_id);   /* v0361: once, not for every skill */
begin
  return query');
select pg_temp.patch('public.battle_skills(public.battles)', 'on c.id = cs.character_id
    cross join lateral (select public.sigils_owned(b.character_id) owned, public.hero_rules(b.character_id) rules) o', 'on c.id = cs.character_id   /* v0361 */');
select pg_temp.patch('public.battle_skills(public.battles)', 'cs.sigils, o.owned,', 'cs.sigils, v_own,');
select pg_temp.patch('public.battle_skills(public.battles)', 'public.skill_ruled(k, o.rules)', 'public.skill_ruled(k, v_rules)');

-- ---------------------------------------------------------------------------------------------------------------
-- 7. The summary tells when and why it ended
-- ---------------------------------------------------------------------------------------------------------------
-- A run that ended at two in the morning was written down as ending when the player came back, so "so much an hour" was wrong; and a stop because of the dark was just "stopped".
select pg_temp.patch('public.auto_session_track()', 'update public.auto_sessions set ended_at = now(),
           end_reason = case when new.auto_monster is not null then ''switched''', 'update public.auto_sessions set ended_at = greatest(started_at, public.play_now()),   /* v0361 */
           end_reason = case when new.auto_monster is not null then ''switched''
                             when current_setting(''tv.auto_end'', true) = ''dark'' then ''dark''');
select pg_temp.patch('public.auto_schedule(uuid, timestamptz)', '  if rest is null then
    update public.characters', '  if rest is null then
    perform set_config(''tv.auto_end'', ''dark'', true);   /* v0361 */
    update public.characters');
select pg_temp.patch('public.auto_schedule(uuid, timestamptz)', '     where id = cid;
    perform public.write_log(', '     where id = cid;
    perform set_config(''tv.auto_end'', '''', true);   /* v0361 */
    perform public.write_log(');
select pg_temp.patch('public.party_auto_end(bigint, text)', 'ended_at = now()', 'ended_at = greatest(started_at, public.play_now())');
select pg_temp.patch('public.party_auto_release(uuid, bigint, text)', 'set ended_at = now()', 'set ended_at = greatest(started_at, public.play_now())');
-- ---- Ukrainian (written by scripts/l10n0271/gen.mjs) ----
-- Interface, patch notes and journal lines (29)
with t(k, uk, src) as (values
  (' · stopped: the dark took your strength', ' · зупинено: темрява забрала сили', ' · stopped: the dark took your strength'),
  ('After nightfall the dark wears you down here, also while you are away. When it takes the last of your strength, the work ends: you keep what you gathered and wake up by the nearest hearth.', 'Після настання ночі темрява тут виснажує вас, навіть коли вас немає у грі. Коли вона забере останні сили, робота скінчиться: зібране лишиться у вас, а прокинетеся ви біля найближчого вогнища.', 'After nightfall the dark wears you down here, also while you are away. When it takes the last of your strength, the work ends: you keep what you gathered and wake up by the nearest hearth.'),
  ('The dark takes {0} HP every 5 seconds here while you work. In about {1} it takes the last of your strength and the work ends: you keep what you gathered and wake up by the nearest hearth. A town''s own works are safe at any hour.', 'За роботою темрява забирає тут {0} HP що 5 секунд. Приблизно за {1} вона забере останні сили, і робота скінчиться: зібране лишиться у вас, а прокинетеся ви біля найближчого вогнища. Власні промисли міста безпечні о будь-якій годині.', 'The dark takes {0} HP every 5 seconds here while you work. In about {1} it takes the last of your strength and the work ends: you keep what you gathered and wake up by the nearest hearth. A town''s own works are safe at any hour.'),
  ('Your Resource Bag is full: gathering stopped.', 'Ваша торба ресурсів повна: збирання зупинено.', 'Your Resource Bag is full: gathering stopped.'),
  ('The dark took the last of your strength: gathering stopped.', 'Темрява забрала останні сили: збирання зупинено.', 'The dark took the last of your strength: gathering stopped.'),
  ('Gathering finished.', 'Збирання завершено.', 'Gathering finished.'),
  ('Haul: {0}.', 'Здобич: {0}.', 'Haul: {0}.'),
  ('Nothing found.', 'Нічого не знайдено.', 'Nothing found.'),
  ('Stopped by the dark: your camp fire could not keep up', 'Зупинено через темряву: табірне вогнище не встигало гоїти', 'Stopped by the dark: your camp fire could not keep up'),
  ('You left the group', 'Ви вийшли з групи', 'You left the group'),
  ('Too few members left', 'Лишилося замало учасників', 'Too few members left'),
  ('Nobody came back for 12 hours', 'Ніхто не повернувся за 12 годин', 'Nobody came back for 12 hours'),
  ('the dark was faster than the camp fires', 'темрява виявилася швидшою за табірні вогнища', 'the dark was faster than the camp fires'),
  ('Group Auto-Battle is over: the dark presses in faster than your camp fires can mend you. Fights {0}, won {1}. +{2} XP, +{3} gold for you.', 'Груповий автобій завершено: темрява тисне швидше, ніж ваші табірні вогнища встигають вас гоїти. Боїв {0}, перемог {1}. Вам +{2} досвіду, +{3} золота.', 'Group Auto-Battle is over: the dark presses in faster than your camp fires can mend you. Fights {0}, won {1}. +{2} XP, +{3} gold for you.'),
  ('The dark takes the last of your strength while you work.', 'Темрява забирає останні сили просто за роботою.', 'The dark takes the last of your strength while you work.'),
  ('The run <strong>ends</strong> when the leader stops it, when fewer than two members are left, when the group is beaten (unless the leader ticked "keep going"), when the dark presses in faster than the camp fires can mend you (v0.36.1: the group heals as slowly beyond the hearth-light as a hero alone), or when nobody of the group has opened the game for 12 hours. Any member can leave on their own; leaving the party leaves the run too.', 'Похід <strong>закінчується</strong>, коли його зупиняє лідер, коли лишається менше двох учасників, коли групу розбито (якщо лідер не позначив «продовжувати»), коли темрява тисне швидше, ніж табірні вогнища встигають вас гоїти (v0.36.1: поза світлом вогнища група гоїться так само повільно, як і герой наодинці), або коли ніхто з групи не відкривав гру 12 годин. Кожен учасник може вийти сам; хто виходить із загону, виходить і з походу.', 'The run <strong>ends</strong> when the leader stops it, when fewer than two members are left, when the group is beaten (unless the leader ticked "keep going"), when the dark presses in faster than the camp fires can mend you (v0.36.1: the group heals as slowly beyond the hearth-light as a hero alone), or when nobody of the group has opened the game for 12 hours. Any member can leave on their own; leaving the party leaves the run too.'),
  ('<strong>Auto-eat.</strong> A switch on the Eat & drink tab. With it on, when a fight starts and no meal is working you eat the strongest meal in your Larder, and when you start gathering with no drink working, the strongest drink. Auto-Battle eats too, also while you are away: each meal works for the hours it lasts (v0.36.1). It is off until you turn it on.', '<strong>Автоїжа.</strong> Перемикач на вкладці «Їжа й напої». Коли він увімкнений і бій починається без діючої страви, ви з''їдаєте найсильнішу страву з Комори, а коли починаєте збирати без діючого напою, випиваєте найсильніший напій. Автобій теж їсть, навіть коли вас немає у грі: кожна страва діє стільки годин, на скільки її вистачає (v0.36.1). Вимкнено, доки ви не ввімкнете.', '<strong>Auto-eat.</strong> A switch on the Eat & drink tab. With it on, when a fight starts and no meal is working you eat the strongest meal in your Larder, and when you start gathering with no drink working, the strongest drink. Auto-Battle eats too, also while you are away: each meal works for the hours it lasts (v0.36.1). It is off until you turn it on.'),
  ('<strong>Every hour counts as it was</strong> (v0.36.1): rain and drinks help for as long as they lasted, and out in the wild the night does what it always does. When the dark takes the last of your strength, the work ends there. You keep what you gathered, and the lamp-wardens carry you to the nearest hearth for nothing. For a whole night of work, choose a town''s own works or a guild''s works: they are safe at any hour.', '<strong>Кожна година рахується такою, якою була</strong> (v0.36.1): дощ і напої допомагають стільки, скільки тривали, а в дикій місцевості ніч робить те, що й завжди. Коли темрява забирає останні сили, робота на цьому закінчується. Зібране лишається у вас, а ліхтарники безкоштовно несуть вас до найближчого вогнища. Щоб працювати цілу ніч, обирайте власні промисли міста чи промисли гільдії: вони безпечні о будь-якій годині.', '<strong>Every hour counts as it was</strong> (v0.36.1): rain and drinks help for as long as they lasted, and out in the wild the night does what it always does. When the dark takes the last of your strength, the work ends there. You keep what you gathered, and the lamp-wardens carry you to the nearest hearth for nothing. For a whole night of work, choose a town''s own works or a guild''s works: they are safe at any hour.'),
  ('A Night''s Work', 'Нічна робота', 'A Night''s Work'),
  ('Auto-Battle, Group Auto-Battle and Auto-Gathering were taken apart and checked with all eighteen classes. The time you are away is now worked out hour by hour, each hour as it really was.', 'Автобій, груповий автобій та автозбирання розібрано до гвинтика й перевірено з усіма вісімнадцятьма класами. Час вашої відсутності тепер вираховується година за годиною, і кожна година така, якою була насправді.', 'Auto-Battle, Group Auto-Battle and Auto-Gathering were taken apart and checked with all eighteen classes. The time you are away is now worked out hour by hour, each hour as it really was.'),
  ('Auto-Battle: combos, blows taken and broken Poise count for your growing nodes. Until today most of them were lost. A Mimic learns new Echoes in Auto-Battle too.', 'Автобій: комбо, отримані удари й зламана стійка зараховуються вашим вузлам, що ростуть. Досі більшість із них губилася. Мімік тепер і в автобої вчить нові Відлуння.', 'Auto-Battle: combos, blows taken and broken Poise count for your growing nodes. Until today most of them were lost. A Mimic learns new Echoes in Auto-Battle too.'),
  ('Auto-Battle: a long night of a Necromancer or a Deathless is worked out in seconds, like everybody else''s. Until today it was replayed blow by blow when you came back.', 'Автобій: довга ніч Некроманта чи Безсмертного вираховується за лічені секунди, як і в усіх. Досі після вашого повернення її відтворювали удар за ударом.', 'Auto-Battle: a long night of a Necromancer or a Deathless is worked out in seconds, like everybody else''s. Until today it was replayed blow by blow when you came back.'),
  ('Meals and drinks work for the hours they last, also while you are away. Until today an evening meal did nothing for the night, and with Auto-eat one breakfast fed all of it.', 'Страви й напої діють стільки годин, на скільки їх вистачає, навіть коли вас немає у грі. Досі вечеря нічого не давала на ніч, а з автоїжею одного сніданку вистачало на всю.', 'Meals and drinks work for the hours they last, also while you are away. Until today an evening meal did nothing for the night, and with Auto-eat one breakfast fed all of it.'),
  ('Auto-Gathering: weather, drinks and ambushes count hour by hour, not as they are when you come back.', 'Автозбирання: погода, напої й засідки рахуються година за годиною, а не такими, якими є на мить вашого повернення.', 'Auto-Gathering: weather, drinks and ambushes count hour by hour, not as they are when you come back.'),
  ('Auto-Gathering in the wild: the dark now does what the guide always said, also while you are away. When it takes the last of your strength, the work ends. You keep what you gathered, and the lamp-wardens carry you to the nearest hearth for nothing. A town''s own works and a guild''s works are safe all night.', 'Автозбирання в дикій місцевості: темрява тепер робить те, що завжди обіцяв довідник, навіть коли вас немає у грі. Коли вона забирає останні сили, робота закінчується. Зібране лишається у вас, а ліхтарники безкоштовно несуть вас до найближчого вогнища. Власні промисли міста й промисли гільдії безпечні всю ніч.', 'Auto-Gathering in the wild: the dark now does what the guide always said, also while you are away. When it takes the last of your strength, the work ends. You keep what you gathered, and the lamp-wardens carry you to the nearest hearth for nothing. A town''s own works and a guild''s works are safe all night.'),
  ('The gathering panel warns you about the night, and in the dark it tells you how long your strength will last.', 'Панель збирання попереджає про ніч, а в темряві показує, на скільки вам вистачить сил.', 'The gathering panel warns you about the night, and in the dark it tells you how long your strength will last.'),
  ('Group Auto-Battle: beyond the hearth-light a group rests as slowly as a hero alone. When no camp fire can keep up with the dark, the run ends and says so.', 'Груповий автобій: поза світлом вогнища група відпочиває так само повільно, як і герой наодинці. Коли жодне табірне вогнище не встигає за темрявою, похід закінчується і пояснює чому.', 'Group Auto-Battle: beyond the hearth-light a group rests as slowly as a hero alone. When no camp fire can keep up with the dark, the run ends and says so.'),
  ('The Auto-Battle summary shows when a run really ended, and why. A group''s finished run no longer says "Still running".', 'Підсумок автобою показує, коли похід справді закінчився і чому. Завершений груповий похід більше не пише «Ще триває».', 'The Auto-Battle summary shows when a run really ended, and why. A group''s finished run no longer says "Still running".'),
  ('Fights are worked out faster, most of all for groups and for heroes with many skills.', 'Бої вираховуються швидше, найбільше для груп і для героїв із багатьма вміннями.', 'Fights are worked out faster, most of all for groups and for heroes with many skills.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.36.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
