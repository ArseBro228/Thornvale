-- ---------------------------------------------------------------------------------------------------------------
-- 2. The lands
-- ---------------------------------------------------------------------------------------------------------------
-- A land one can only sail to: the islands and the far lands. Contracts, trade news and road bandits leave them out, and whoever is stranded there can pay a pilot.
create or replace function public.isle_land(p_region text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.regions r where r.id = p_region and (r.continent like 'isle\_%' or r.continent in ('whalefall', 'sunless', 'worldsend')))
$$;
revoke all on function public.isle_land(text) from public, anon, authenticated;

-- The heart beats. beat of a land: its number on the great body. beat of a road: how it is shifted against the others; without one it is always open.
alter table public.regions add column if not exists beat int;
alter table public.region_roads add column if not exists beat int;

insert into public.regions (id, name, description, min_level, x, y, entry, open, sort, terrain, owner_kind, owner_name, owner_ref,
                            owner_note, owner_color, owner_since, contestable, ruler_kind, ruler_name, ruler_ref, ruler_note, ruler_color, side, continent, beat)
select l.id, l.name, l.description, l.lvl, l.x, l.y, null, true, 1200 + l.n, l.terrain,
       'monster', m.name, m.id, m.flavor, '#a88f7a', now(), false,
       'monster', m.name, m.id, m.flavor, '#a88f7a', null, 'whalefall', l.n
  from tv_wf_land l join tv_wf_mon m on m.id = l.boss
on conflict (id) do update set name = excluded.name, description = excluded.description, min_level = excluded.min_level, terrain = excluded.terrain, beat = excluded.beat;

insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select l.place, l.place_name, l.place_desc, l.lvl, 30, 2100 + row_number() over (order by l.lvl, l.id), false, l.id from tv_wf_land l
on conflict (id) do nothing;
update public.regions r set entry = l.place from tv_wf_land l where r.id = l.id and r.entry is null;

-- The monsters. A usual monster of level 70 is the measure (the middle of those of levels 66 to 70, as everywhere +6% health and +4.5% attack a level); a giant has three to five and a half
-- times its health and hits two to four times as hard, because three heroes at least stand before it. The vermin is a usual monster of its level.
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor, dmg_type, resist, reach, move, traits, moves, move_every, phase2, pack, pack_max, pack_chance, tricks)
select m.id, m.zone, m.name, m.lvl, greatest(1, round(b.hp * m.hpf * f.hp))::int, greatest(1, round(b.atk * m.atkf * f.atk))::int,
       m.kind, null, m.flavor, m.dmg, m.resist, 1, 1, m.traits, m.moves, 2,
       case when m.kind = 'boss' then jsonb_build_object('hp', case when m.lvl >= 80 then 0.8 else 0.6 end, 'atk', 1.15, 'every', 2, 'moves', to_jsonb(m.moves), 'traits', '["enrage"]'::jsonb, 'text', m.rage) end,
       null, 0, 0, m.tricks
  from tv_wf_mon m
  cross join lateral (select percentile_cont(0.5) within group (order by x.hp * power(1.06, 70 - x.level)) hp, percentile_cont(0.5) within group (order by x.atk * power(1.045, 70 - x.level)) atk
                        from public.monsters x join public.zones z on z.id = x.zone_id
                       where x.kind = 'normal' and z.dungeon is null and x.level between 66 and 70 and x.zone_id not like 'ip\_%' and x.zone_id not like 'wp\_%') b
  cross join lateral (select case when m.kind = 'aggressive' then power(1.06, m.lvl - 70) else (3.0 + (m.lvl - 71) * 2.5 / 9) * case when m.kind <> 'boss' then 1 when m.lvl >= 80 then 2 else 1.4 end end hp,
                             case when m.kind = 'aggressive' then power(1.045, m.lvl - 70) else (2.2 + (m.lvl - 71) * 2.0 / 9) * case when m.kind = 'boss' then 1.1 else 1 end end atk) f
on conflict (id) do nothing;
update public.monsters m set kin = t.kin from tv_wf_mon t where m.id = t.id and m.kin is distinct from t.kin;

-- The harbour, and four villages with a fire.
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region)
select v.id, v.name, v.description, 1, 10, 970, true, v.region from tv_wf_home v where v.size = 'city'
on conflict (id) do nothing;
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, trade)
select v.id, v.name, v.description, 70, 60, 5450 + row_number() over (order by v.id)::int, false, v.region, v.size from tv_wf_home v where v.size <> 'city'
on conflict (id) do nothing;
insert into public.trade_posts (zone, size, makes, needs) select v.id, v.size, v.makes, v.needs from tv_wf_home v on conflict (zone) do nothing;
insert into public.hearths (zone, radius) select v.id, 0 from tv_wf_home v on conflict (zone) do nothing;
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
select v.id || substr(s.id, length('varrow_landing') + 1), v.id, s.name, s.kind, s.npc, s.area, s.x, s.y, s.blurb, s.sort, s.station
  from public.city_spots s cross join tv_wf_home v where s.city = 'varrow_landing' and v.size = 'city' and s.kind <> 'embassy'   -- no caravan gets here
on conflict (id) do nothing;
insert into public.sea_ports (city, region) select v.id, v.region from tv_wf_home v where v.size = 'city' on conflict (city) do update set region = excluded.region;
select pg_temp.patch('public.grocer_tier(text)', $a$when 'last_wharf' then 13$a$, $b$when 'last_wharf' then 13 when 'ribharbour' then 15$b$);

-- What the body is made of can be dug, cut and picked: the materials of item level 75.
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water, site)
select 'g_' || g.kind || '_' || l.id, g.name, g.description, l.lvl, 60, 5600 + row_number() over (order by l.lvl, l.id, g.kind), false, l.id, g.kind, 16, case when g.kind = 'water' then g.water end, 'wild'
  from tv_wf_land l join tv_wf_dig g on g.land = l.id
on conflict (id) do nothing;
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, water, site)
select 'g_water_' || v.id, v.name || ' Wharf', 'Planks laid over a rib, with rings for the boats. The guards throw stones at whatever comes out of the water. Bring a fishing rod.', 1, 60, 5510, false, v.region, 'water', 15, 'sea', 'safe'
  from tv_wf_home v where v.size = 'city'
on conflict (id) do nothing;

insert into public.zone_paths (a, b, seconds)
select x.a, x.b, x.s from (
  select r.entry a, z.id b, case when z.city then 90 when z.trade is not null then 90 else 75 end s
    from tv_wf_land l join public.regions r on r.id = l.id join public.zones z on z.region = l.id and z.id <> r.entry and z.settlement is null
   where (z.gather is not null and coalesce(z.site, '') <> 'safe') or z.trade is not null or z.city
  union all select v.id, 'g_water_' || v.id, 60 from tv_wf_home v where v.size = 'city') x
 where not exists (select 1 from public.zone_paths p where (p.a = x.a and p.b = x.b) or (p.b = x.a and p.a = x.b));

insert into public.region_roads (a, b, seconds, kind, fare, beat)
select t.a, t.b, t.seconds, 'road', 0, t.beat from tv_wf_road t
 where not exists (select 1 from public.region_roads r where (r.a = t.a and r.b = t.b) or (r.a = t.b and r.b = t.a));

-- Where a boat can be pulled up. The waters around the body belong to the outer ocean, however near they are.
update public.sea_waters w set shore = (select array_agg(distinct x order by x) from unnest(w.shore || t.shore) x), kind = greatest(w.kind, 2)
  from tv_wf_water t where t.id = w.id and (not t.shore <@ w.shore or w.kind < 2);

-- Not an island, not a kingdom: nobody asks here who began it.
-- (pvp_area: a land with a continent that is no group of islands is open.)
select pg_temp.patch('public.road_bandit(uuid)', $a$and m.zone_id not like 'ip\_%'$a$, $b$and m.zone_id not like 'ip\_%' and m.zone_id not like 'wp\_%'$b$);

-- Heroes stay level 70, the lands go on: nobody is too low for a place because of the number on it.
select pg_temp.patch('public.party_start_fight_v0215(text)', 'ch.level >= z.min_level', 'ch.level >= public.wear_level(z.min_level)');
select pg_temp.patch('public.party_auto_start_v0215(text, jsonb)', 'ch.level >= z.min_level', 'ch.level >= public.wear_level(z.min_level)');
-- A giant does not leap out of the dark, off the road or from behind a rock. Its vermin does.
select pg_temp.patch('public.ambush_pick_at(uuid, text, numeric, timestamptz)', $a$and mo.phase2 is null$a$, $b$and mo.phase2 is null and cardinality(mo.tricks) = 0$b$);
select pg_temp.patch('public.night_watch(uuid)', $a$and mo.phase2 is null$a$, $b$and mo.phase2 is null and cardinality(mo.tricks) = 0$b$);
select pg_temp.patch('public.site_ambusher(uuid, text)', $a$and mo.kind in ('normal', 'aggressive')$a$, $b$and mo.kind in ('normal', 'aggressive') and cardinality(mo.tricks) = 0$b$);
select pg_temp.patch('public.road_ambusher(text, text)', $a$and m.kind <> 'boss'$a$, $b$and m.kind <> 'boss' and cardinality(m.tricks) = 0$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The heart beats every three hours. A third of the roads closes, and somewhere something buried comes up.
-- ---------------------------------------------------------------------------------------------------------------
insert into public.combat_tune (key, val, note) values ('beat_rich', 1, 'how much more is found where the ground has opened (1 = twice as much)') on conflict (key) do nothing;
create or replace function public.beat_no(t timestamptz) returns bigint language sql immutable set search_path to 'public' as $$ select floor(extract(epoch from t) / 10800)::bigint $$;
create or replace function public.beat_until(t timestamptz) returns timestamptz language sql immutable set search_path to 'public' as $$ select to_timestamp((public.beat_no(t) + 1) * 10800.0) $$;
-- Seconds until a road is open again (0 = it is open). A closed road opens with the next beat.
create or replace function public.beat_wait(p_beat int, t timestamptz) returns numeric language sql immutable set search_path to 'public' as $$
  select case when p_beat is not null and (public.beat_no(t) + p_beat) % 3 = 0 then extract(epoch from public.beat_until(t) - t) else 0 end
$$;
-- Has the ground of this land opened? In 11 of the 121 lands at a time.
create or replace function public.beat_open(p_beat int, t timestamptz) returns boolean language sql immutable set search_path to 'public' as $$
  select p_beat is not null and (p_beat * 7 + public.beat_no(t) * 5) % 11 = 0
$$;
create or replace function public.beat_rich(p_region text, t timestamptz) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
begin
  return case when public.beat_open((select r.beat from public.regions r where r.id = p_region), t) then public.ct('beat_rich') else 0 end;
end $$;
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)', $a$cur text; secs numeric;$a$, $b$cur text; bt int; hold numeric := 0; secs numeric;$b$);
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)', $a$select rr.seconds into secs from$a$, $b$select rr.seconds, rr.beat into secs, bt from$b$);
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)', $a$  ends := p_at + make_interval(secs => secs);$a$, $b$  hold := public.beat_wait(bt, p_at); secs := secs + hold;   /* the heart: a closed road is waited for */
  ends := p_at + make_interval(secs => secs);$b$);
select pg_temp.patch('public.journey_leg_untolled(uuid, text, timestamptz)', $a$  perform public.write_log(cid, 'info', case when ms = 0$a$, $b$  if hold > 0 then perform public.write_log(cid, 'info', format('The way to %s is closed. You sit down and wait for the next beat of the heart.', r.name)); end if;
  perform public.write_log(cid, 'info', case when ms = 0$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)', $a$public.clime_fx_zone(z.id, 'y_' || z.gather, public.play_now()) - 1;$a$, $b$public.clime_fx_zone(z.id, 'y_' || z.gather, public.play_now()) - 1 + public.beat_rich(z.region, public.play_now());$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)', $a$seg := least(now(), public.clime_until(z.id, at), public.meal_edge(cid, at));$a$, $b$seg := least(now(), public.clime_until(z.id, at), public.meal_edge(cid, at), case when exists (select 1 from public.regions rb where rb.id = z.region and rb.beat is not null) then public.beat_until(at) end);$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. What is found
-- ---------------------------------------------------------------------------------------------------------------
-- The tier of what a monster leaves. Item levels 75, 80 and 90 come from the far lands and from nowhere else.
create or replace function public.foe_tier(p_monster text, p_level int) returns int language plpgsql stable security definer set search_path to 'public' as $$
begin
  return coalesce((select case r.continent when 'whalefall' then 16 when 'sunless' then 17 when 'worldsend' then 18 end
                     from public.monsters m join public.zones z on z.id = m.zone_id join public.regions r on r.id = z.region where m.id = p_monster), public.level_tier(least(coalesce(p_level, 1), 74)));
end $$;
select pg_temp.patch('public.battle_material_drop()', $a$tier := public.level_tier(coalesce(new.monster_level, 1));$a$, $b$tier := public.foe_tier(new.monster_id, new.monster_level);$b$);
select pg_temp.patch('public.battle_material_drop()', $a$tier, new.kind, 1))$a$, $b$tier, new.kind, case when new.m_state ? 'gi' then 3 else 1 end))$b$);
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', $a$mt := public.level_tier(coalesce(m.level, 1));$a$, $b$mt := public.foe_tier(m.id, m.level);$b$);
select pg_temp.patch('public.monster_food(public.battles)', $a$mt int := public.level_tier(coalesce(b.monster_level, 1));$a$, $b$mt int := public.foe_tier(b.monster_id, b.monster_level);$b$);
select pg_temp.patch('public.battle_conclude(public.battles)', $a$public.dungeon_mult(b.monster_id) /* v02210 dungeons */$a$, $b$public.dungeon_mult(b.monster_id) /* v02210 dungeons */ * case when b.m_state ? 'gi' then public.ct('giant_pay') else 1 end /* giants */$b$);
-- The hoards under the dungeons kept the materials of item level 75 until there was a land for them.
select pg_temp.patch('public.deep_hoard(uuid, integer, integer)', $a$when p_floor >= 4 then 17 else 16 end;$a$, $b$when p_floor >= 4 then 17 else 15 end;$b$);
select pg_temp.patch('public.deep_hoard(uuid, integer, integer)', $a$case tier when 16 then 12$a$, $b$case tier when 15 then 12$b$);

-- Named pieces of item level 75: one for each kind of giant, one for each part of the body, and what the Heart keeps.
do $$
declare r record; t public.item_templates; base public.item_templates;
begin
  for r in select * from tv_wf_item u where not exists (select 1 from public.item_templates i where i.id = u.id) order by id loop
    base := null;
    select it.* into base from public.item_templates it
     where it.min_level = 75 and it.base_id is null and it.slot = r.slot and coalesce(it.wtype, it.armor_type, '') = r.typ and it.id ~ '^(shop|craft)_'
     order by it.id ~ '^shop_(heavy|medium|light|robe)_' desc, it.id <> 'shop_spiked_16' desc, it.rarity = 'trash' desc, it.id limit 1;
    if base.id is null then raise exception 'whalefall: no plain piece for % (% %)', r.id, r.slot, r.typ; end if;
    t := jsonb_populate_record(base, jsonb_build_object('id', r.id, 'name', r.name, 'rarity', r.rarity, 'min_level', 75, 'flavor', r.flavor, 'str', 0, 'dex', 0, 'agi', 0, 'intellect', 0, 'spirit', 0, 'vit', 0, 'resolve', 0, 'value', 1, 'made_value', 0)
      || (select coalesce(jsonb_object_agg(key, value::int), '{}'::jsonb) from jsonb_each_text(r.seed)));
    insert into public.item_templates select t.* on conflict (id) do nothing;
    perform public.named_item_fit(r.id);
    update public.item_templates set value = greatest(1, round(value * 0.7)) where id = r.id;
  end loop;
end $$;
insert into public.monster_loot (monster_id, item_id, chance)
select m.id, i.id, case m.kind when 'boss' then null when 'normal' then 0.03 else 0.02 end
  from tv_wf_mon m join tv_wf_item i on (m.kind <> 'boss' and i.kind = m.name) or (m.kind = 'boss' and m.lvl < 80 and i.kind = m.part) or (m.lvl = 80 and m.kind = 'boss' and i.kind = 'heart')
on conflict (monster_id, item_id) do nothing;
-- A lord may also leave a plain piece of the tier; every place hides one of its part of the body.
insert into public.monster_loot (monster_id, item_id, chance)
select m.id, i.id, null from tv_wf_mon m join public.item_templates i on i.min_level = 75 and i.base_id is null and i.id like 'shop\_%' and abs(hashtext(m.id || i.id)) % 12 = 0
 where m.kind = 'boss' and m.lvl < 80
on conflict (monster_id, item_id) do nothing;
insert into public.zone_loot (zone_id, item_id, chance)
select l.place, i.id, 0.006 from tv_wf_land l join tv_wf_item i on i.kind = l.part
on conflict (zone_id, item_id) do nothing;
insert into public.zone_loot (zone_id, item_id, chance)
select l.place, i.id, 0.012 from tv_wf_land l join public.item_templates i on i.min_level = 75 and i.base_id is null and i.id like 'shop\_%' and abs(hashtext(l.place || i.id)) % 10 = 0
on conflict (zone_id, item_id) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Work for a party: the board of Ribharbour
-- ---------------------------------------------------------------------------------------------------------------
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select 'land_' || r.id, 'board', 'Bounty: ' || r.name,
       'Ribharbour pays for every beast that is put down in ' || r.name || '. Five will do. Do not go alone: the clerk has stopped writing down the names of those who did.',
       70, 'land', r.id, 5, least(74, r.min_level), public.quest_gold('land', 5, least(74, r.min_level), false) * 3, public.quest_xp('land', 15, 70, false), true, 100 + r.min_level, r.id
  from public.regions r join tv_wf_land l on l.id = r.id
on conflict (id) do nothing;
insert into public.quests (id, npc, title, intro, min_level, kind, target, need, target_level, reward_gold, reward_xp, repeatable, sort, land)
select 'wanted_' || b.id, 'board', 'Wanted: ' || b.name, format('%s holds %s. Bring a party, and bring somebody who can heal. Ribharbour pays for the proof.', b.name, l.name),
       70, 'kill', b.id, 1, b.level, public.quest_gold('kill', 1, 74, true) * 2, public.quest_xp('kill', 1, 70, true), true, 200 + b.level, l.id
  from tv_wf_land l join public.monsters b on b.id = l.boss
on conflict (id) do nothing;

-- @placegen

select public.gloom_rebuild();
select public.war_refresh_lands();
select public.tr_content_sync();

-- What only the server may call.
do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace
     and p.proname in ('is_giant', 'group_hp', 'group_strikes', 'gi_set', 'gi_hit', 'gi_others', 'gi_rises', 'giant_hurt', 'giant_let_go', 'giant_free', 'giant_act', 'giant_plan',
                       'beat_no', 'beat_until', 'beat_wait', 'beat_open', 'beat_rich', 'foe_tier') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
