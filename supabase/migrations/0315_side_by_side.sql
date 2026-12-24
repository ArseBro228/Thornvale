-- v0.40.8 Side by Side: a defeat costs once, a party does not stand still for a hero who is not there, and healing power
-- reaches everybody a heal reaches. Safe to run again.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. A defeat: one loss, one line, and it says where the hero wakes
-- ------------------------------------------------------------------------------------------------
-- Until now the fight left a beaten hero at 0 HP in the wild, and the next request took that for a fall to the dark: a
-- second loss and a second line, also by day. Now the defeat itself brings the hero to the hearth.

-- Where somebody who falls here is carried: the town of the land, else its nearest hearth (the same places as in gloom_fall).
create or replace function public.hearth_for(p_zone text) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select z.id from public.zones z where z.region = h.region and (z.city or z.trade is not null) order by z.city desc, z.id limit 1),
                  (select z.id from public.zones z join public.regions r on r.hearth = z.id where r.id = h.region))
    from public.zones h where h.id = p_zone
$$;

create or replace function public.hero_to_hearth(cid uuid, dest text) returns void
language plpgsql security definer set search_path = public as $$
declare m int;
begin
  select max_hp into m from public.char_stats(cid);
  update public.characters
     set location = dest, city_spot = null, walk_to = null, walk_route = '{}', route = '{}', road_from = null,
         action = null, action_zone = null, action_started_at = null, action_ends_at = null,
         gather_left = null, gather_auto = false, travel_left = null, road_ambush_at = null, road_ambush_monster = null, prowl_at = null,
         hp = greatest(1, m / 10), hp_updated_at = now(),
         discovered = case when dest = any(discovered) then discovered else discovered || dest end
   where id = cid;   -- (auto_monster is left to Auto-Battle: it counts the fight first and then stops)
end $$;

-- What becomes of a hero who has just lost. The gold is taken already (b.gold); battle_conclude() saves the row after this.
create or replace function public.hero_beaten(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare c public.characters; mouth text; dest text; line text;
begin
  perform public.set_hp(b.character_id, 0);
  perform public.dungeon_carried_out(b.character_id, b.monster_id);
  select * into c from public.characters where id = b.character_id;
  select d.entry into mouth from public.monsters m join public.zones z on z.id = m.zone_id join public.dungeons d on d.id = z.dungeon where m.id = b.monster_id;
  dest := case when c.group_auto is null and public.hero_gloom(c) > 0 then public.hearth_for(c.location) end;
  if dest is null then null;   -- by a hearth, a very young hero, or a Group Auto-Battle: they rest where they are
  elsif c.location = mouth then
    -- A dungeon has its own rule: the hero wakes at its mouth, and the dark leaves them alone for as long as a bandage takes.
    update public.characters set hp = greatest(1, (select max_hp from public.char_stats(c.id)) / 10), hp_updated_at = now(),
           ward_until = greatest(coalesce(ward_until, now()), now() + interval '5 minutes') where id = c.id;
    b.h_state := b.h_state || jsonb_build_object('wake', mouth);
  elsif b.mode = 'manual' and exists (select 1 from public.party_fights g where g.id = b.group_id and g.status = 'active') then
    -- The others still fight: the hero lies there until it is over (party_fallen_home).
    b.h_state := b.h_state || jsonb_build_object('wake', dest, 'lie', c.location);
    line := case when b.gold < 0 then format('%s (lv %s) beat you and you drop %s gold. You lie where you fell until the fight is over, then you wake at the hearth of %s.',
                                             public.mthe(b), b.monster_level, -b.gold, (select name from public.zones where id = dest))
                 else format('%s (lv %s) beat you. You lie where you fell until the fight is over, then you wake at the hearth of %s.',
                             public.mthe(b), b.monster_level, (select name from public.zones where id = dest)) end;
  elsif b.mode = 'auto' and c.auto_monster is not null and coalesce((public.auto_style(c.id, c.auto_monster) ->> 'keep_going')::boolean, false) then
    perform public.set_hp(c.id, 1);   -- told to go on after a defeat: rests at the fire of the hunt
  else
    perform public.hero_to_hearth(c.id, dest);
    b.h_state := b.h_state || jsonb_build_object('wake', dest);
    line := case when b.gold < 0 then format('%s (lv %s) beat you. You drop %s gold and wake at the hearth of %s.',
                                             public.mthe(b), b.monster_level, -b.gold, (select name from public.zones where id = dest))
                 else format('%s (lv %s) beat you. You wake at the hearth of %s.', public.mthe(b), b.monster_level, (select name from public.zones where id = dest)) end;
  end if;
  if line is null then
    line := format('%s (lv %s) beat you. You crawl back to safety and drop %s gold.', public.mthe(b), b.monster_level, -b.gold);
  end if;
  perform public.write_log(c.id, 'loss', line);
  return b;
end $$;

select pg_temp.patch('public.battle_conclude(public.battles)', $a$    perform public.set_hp(c.id, 0);
    perform public.dungeon_carried_out(c.id, b.monster_id);   /* v02210 dungeons */
    perform public.write_log(c.id, 'loss', format('%s (lv %s) beat you. You crawl back to safety and drop %s gold.',
      public.mthe(b), b.monster_level, -b.gold));$a$, $b$    b := public.hero_beaten(b);   /* v0408: one loss, one line */$b$);
-- On the road the same: "you limp back" only where nobody carries the hero.
select pg_temp.patch('public.battle_conclude(public.battles)', $a$    perform public.write_log(c.id, 'loss', 'Beaten on the road, you limp back the way you came.');$a$,
  $b$    if public.zone_gloom(c.location) <= 0 or c.level < 3 or not public.clime_on() /* v0408 */ then perform public.write_log(c.id, 'loss', 'Beaten on the road, you limp back the way you came.'); end if;$b$);

-- Those who fell while their party fought on: when it is over they wake at the hearth, unless they have got up by themselves.
create or replace function public.party_fallen_home(gid bigint) returns void
language plpgsql security definer set search_path = public as $$
declare b record; c public.characters;
begin
  for b in select id, character_id, h_state from public.battles where group_id = gid and status = 'lost' and h_state ? 'lie' order by id for update loop
    select * into c from public.characters where id = b.character_id for update;
    if c.action is null and c.auto_monster is null and c.group_auto is null and c.hp <= 0 and c.location = b.h_state ->> 'lie' then
      perform public.hero_to_hearth(c.id, b.h_state ->> 'wake');
      update public.battles set h_state = h_state - 'lie' where id = b.id;
    else
      update public.battles set h_state = h_state - 'lie' - 'wake' where id = b.id;
    end if;
  end loop;
end $$;
select pg_temp.patch('public.party_finish(public.party_fights, text)', $a$  update public.battles set log = kept where group_id = g.id;$a$,
  $b$  update public.battles set log = kept where group_id = g.id;
  perform public.party_fallen_home(g.id);   /* v0408 */$b$);

create or replace function public.lies_in_fight(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.battles b join public.party_fights g on g.id = b.group_id
                  where b.character_id = cid and b.status = 'lost' and b.h_state ? 'lie' and g.status = 'active')
$$;
select pg_temp.patch('public.night_watch(uuid, boolean)', $a$  -- felled by the dark
$a$, $b$  if c.hp <= 0 and public.lies_in_fight(cid) then return; end if;   /* v0408: their party still fights over them */
  -- felled by the dark
$b$);
-- And whoever was beaten a moment ago has paid already.
select pg_temp.patch('public.gloom_fall(uuid, boolean)', $a$  loss := case when p_away or $a$,
  $b$  loss := case when p_away or exists (select 1 from public.battles where character_id = cid and status = 'lost' and ended_at > now() - interval '10 minutes') /* v0408 */ or $b$);

-- ------------------------------------------------------------------------------------------------
-- 2. Heals and shields for others count healing power, as they do for the healer
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.battle_use_skill_v0188(public.battles, public.skills)', $a$        raw := a.hero_max_hp * sk.heal_pct * (1 + hp);$a$,
  $b$        raw := a.hero_max_hp * sk.heal_pct * (1 + hp + public.hn(b, 'heal_pow') /* v0408 */);$b$);
select pg_temp.patch('public.battle_use_skill_v0188(public.battles, public.skills)', $a$round(a.hero_max_hp::numeric * sk.shield_pct * (1 + hp))$a$,
  $b$round(a.hero_max_hp::numeric * sk.shield_pct * (1 + hp + public.hn(b, 'heal_pow') /* v0408 */))$b$);
select pg_temp.patch('public.order_do(public.battles, text, text)', $a$greatest(1, round(a.hero_max_hp * x)))::int$a$,
  $b$greatest(1, round(a.hero_max_hp * x * (1 + public.hn(b, 'heal_pow')) /* v0408 */)))::int$b$);
select pg_temp.patch('public.hour_back(public.battles, integer)', $a$round(o.hero_max_hp * x * k))::int$a$,
  $b$round(o.hero_max_hp * x * k * (1 + public.hn(b, 'heal_pow')) /* v0408 */))::int$b$);
select pg_temp.patch('public.attack_boss(text)', $a$    hpow := greatest(0, public.perk_bonus(c.id, 'heal_power'));$a$,
  $b$    hpow := greatest(0, public.perk_bonus(c.id, 'heal_power') + st.heal_pow);   /* v0408: as in every fight */$b$);

-- ------------------------------------------------------------------------------------------------
-- 3. A party fight goes on without those who are not there
-- ------------------------------------------------------------------------------------------------
-- h_state.away counts the turns in a row whose time ran out on a hero. From the second on the others no longer wait:
-- when everybody who is there is done, instinct plays for the rest. Any act of their own brings the hero back.
create or replace function public.hero_away(h jsonb) returns boolean
language sql immutable set search_path = public as $$ select coalesce((h ->> 'away')::int, 0) >= 2 $$;

-- Instinct plays what is left of one hero's turn, with their own Auto-Battle settings, as in a fight alone.
create or replace function public.party_instinct(g public.party_fights, b public.battles) returns public.party_fights
language plpgsql security definer set search_path = public as $$
declare s jsonb := public.auto_style(b.character_id, b.monster_id); act text;
begin
  for i in 1 .. 10 loop
    b := public.party_pull(b, g);
    act := case when public.hs_n(b, 'daze') > 0 then 'guard'
                else public.battle_auto_pick(b, case when public.hs_n(b, 'silence') > 0 then s || '{"skill": false}'::jsonb else s end) end;
    begin
      g := public.party_hero_act(g, b, act);
    exception when others then
      g := public.party_hero_act(g, b, 'skip');
    end;
    exit when g.status <> 'active';
    select * into b from public.battles where id = b.id;
    exit when b.status <> 'active' or b.swings_left <= 0;
  end loop;
  return g;
end $$;

select pg_temp.patch('public.party_timeout(public.party_fights)', $a$    g.log := g.log || jsonb_build_object('t', g.turn, 'w', 'info', 'n', b.character_id,
                                         'x', format('%s hesitates, and instinct takes over.', b.hero ->> 'name'));
    steps := 0;
    select * into b from public.battles where id = b.id;   /* v0354 */
    loop
      steps := steps + 1;
      b := public.party_pull(b, g);
      sid := case when public.hs_n(b, 'silence') > 0 or public.hs_n(b, 'daze') > 0 then null else public.pick_skill(b) end;
      g := public.party_hero_act(g, b, case when public.hs_n(b, 'daze') > 0 then 'guard' else coalesce('skill:' || sid, 'attack') end);
      exit when g.status <> 'active' or steps >= 10;
      select * into b from public.battles where id = b.id;
      exit when b.status <> 'active' or b.swings_left <= 0;
    end loop;$a$, $b$    /* v0408: how often in a row; the others wait for the first two such turns only */
    steps := coalesce((b.h_state ->> 'away')::int, 0) + 1;
    if steps = 2 then
      g.log := g.log || (public.log_ev(g.turn, 'info', 'l_party_away', jsonb_build_array(b.hero ->> 'name'),
                 format('%s is away. Nobody waits for them any more: instinct plays until they are back.', b.hero ->> 'name')) || jsonb_build_object('n', b.character_id));
    elsif steps < 2 then
      g.log := g.log || jsonb_build_object('t', g.turn, 'w', 'info', 'n', b.character_id,
                                           'x', format('%s hesitates, and instinct takes over.', b.hero ->> 'name'));
    end if;
    update public.battles set h_state = h_state || jsonb_build_object('away', steps) where id = b.id returning * into b;
    g := public.party_instinct(g, b);$b$);
select pg_temp.patch('public.party_timeout(public.party_fights)', $a$declare b public.battles; sid text; steps int;$a$, $b$declare b public.battles; steps int;$b$);

select pg_temp.patch('public.party_after_action(public.party_fights)', $a$ SET search_path TO 'public'
AS $function$
begin$a$, $b$ SET search_path TO 'public'
AS $function$
declare b public.battles;
begin$b$);
select pg_temp.patch('public.party_after_action(public.party_fights)', $a$  if not exists (select 1 from public.battles where group_id = g.id and status = 'active' and swings_left > 0) then$a$,
  $b$  /* v0408: everybody who is here is done, only those who are away are not */
  if exists (select 1 from public.battles where group_id = g.id and status = 'active' and not public.hero_away(h_state))
     and not exists (select 1 from public.battles where group_id = g.id and status = 'active' and swings_left > 0 and not public.hero_away(h_state)) then
    for b in select * from public.battles where group_id = g.id and status = 'active' and swings_left > 0 order by id for update loop
      select * into b from public.battles where id = b.id;   -- as the ones before have left it
      g := public.party_instinct(g, b);
      if g.status <> 'active' then return g; end if;
    end loop;
  end if;
  if not exists (select 1 from public.battles where group_id = g.id and status = 'active' and swings_left > 0) then$b$);

-- Turns whose time has long run out are played one after another by their own clock, for a moment at most; the rest
-- waits for the next look at the fight. The turn that runs when all is caught up begins now, with its whole time.
create or replace function public.party_catch_up(g public.party_fights) returns public.party_fights
language plpgsql security definer set search_path = public as $$
declare dl timestamptz := g.turn_ends_at; t0 timestamptz := clock_timestamp(); mx interval := make_interval(secs => greatest(1, public.ct('turn_max')));
begin
  while g.status = 'active' and dl <= now() loop
    g.turn_ends_at := dl;
    g := public.party_timeout(g);
    dl := dl + mx;
    if g.status = 'active' and dl <= now() and clock_timestamp() - t0 > interval '500 milliseconds' then
      g.turn_ends_at := dl; exit;
    end if;
  end loop;
  return g;
end $$;
-- The clock of a turn that lies in the past is a debt (see above) and stays; a new turn always gets the whole time.
select pg_temp.patch('public.party_fights_turn_len()', $a$new.turn_ends_at is distinct from old.turn_ends_at then$a$,
  $b$new.turn_ends_at is distinct from old.turn_ends_at and new.turn_ends_at > now() /* v0408 */ then$b$);
select pg_temp.patch('public.party_state(bigint, integer, text)', $a$g := public.party_timeout(g);$a$, $b$g := public.party_catch_up(g);$b$);

-- The fight a hero stands (or lies) in, moved along by their own requests. Whoever holds it just now does that anyway.
create or replace function public.party_fight_settle(cid uuid) returns void
language plpgsql security definer set search_path = public as $$
declare g public.party_fights;
begin
  select f.* into g from public.party_fights f
   where f.id in (select b.group_id from public.battles b where b.character_id = cid and b.mode = 'manual' and (b.status = 'active' or b.h_state ? 'lie'))
     and f.status = 'active' and f.turn_ends_at <= now()
   order by f.id desc limit 1 for update skip locked;
  if g.id is null then return; end if;
  perform public.party_fight_save(public.party_catch_up(g));
end $$;
select pg_temp.patch('public.sync()', $a$      perform public.chat_ban_check();  /* v0201 bans */$a$,
  $b$      perform public.chat_ban_check();  /* v0201 bans */
      if cid is not null then perform public.party_fight_settle(cid); end if;   /* v0408: before the hero's own row is held */$b$);

-- And the background work (once a minute) finishes the fights nobody looks at, so that nobody is kept in one.
create or replace function public.party_fights_late() returns int
language plpgsql security definer set search_path = public as $$
declare g public.party_fights; n int := 0; seen bigint[] := '{}'; t0 timestamptz := clock_timestamp();
begin
  loop
    select f.* into g from public.party_fights f
     where f.status = 'active' and f.turn_ends_at < now() - interval '45 seconds' and f.id <> all (seen)
       and exists (select 1 from public.battles b where b.group_id = f.id and b.status = 'active' and b.mode = 'manual')
     order by f.turn_ends_at limit 1 for update skip locked;
    exit when g.id is null;
    seen := seen || g.id; n := n + 1;
    begin
      perform public.party_fight_save(public.party_catch_up(g));
    exception when others then
      perform public.tick_fail('party fight ' || g.id, sqlerrm);   -- one bad fight does not hold up the others
    end;
    exit when clock_timestamp() - t0 > interval '3 seconds';
  end loop;
  return n;
end $$;
select pg_temp.patch('public.party_fights_sweep(integer)', $a$begin
  delete from public.party_fights$a$, $b$begin
  perform public.party_fights_late();   /* v0408 */
  delete from public.party_fights$b$);
create index if not exists party_fights_active on public.party_fights (turn_ends_at) where status = 'active';

select pg_temp.patch('public.party_fight_json(bigint, uuid, integer)', $a$'done', b.status = 'active' and b.swings_left <= 0,$a$,
  $b$'done', b.status = 'active' and b.swings_left <= 0, 'away', b.status = 'active' and public.hero_away(b.h_state) /* v0408 */,$b$);

-- ------------------------------------------------------------------------------------------------
-- 4. An own act: never spent on a later turn than the one it was meant for
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.fight_action_v0177(text)', $a$    if g.status = 'active' and g.turn_ends_at <= now() then
      g := public.party_timeout(g);
      select * into b from public.battles where id = b.id;$a$, $b$    t0 := g.turn;
    if g.status = 'active' and g.turn_ends_at <= now() then
      g := public.party_catch_up(g);   /* v0408 */
      select * into b from public.battles where id = b.id;$b$);
select pg_temp.patch('public.fight_action_v0177(text)', $a$    if p_action <> 'tick' and g.status = 'active' and b.status = 'active' then
      g := public.party_hero_act(g, b, p_action);
      g := public.party_after_action(g);
    end if;$a$, $b$    if p_action <> 'tick' and b.h_state ? 'away' then   /* v0408: back again */
      update public.battles set h_state = h_state - 'away' where id = b.id returning * into b;
    end if;
    if p_action <> 'tick' and g.status = 'active' and b.status = 'active' and g.turn = t0 /* v0408: a click that comes too late is not the next turn's */ then
      g := public.party_hero_act(g, b, p_action);
      g := public.party_after_action(g);
    end if;$b$);

-- A hero who fell or left keeps seeing how their party fares, until it is over or they do something else.
select pg_temp.patch('public.party_state(bigint, integer, text)', $a$       and b.ended_at > now() - interval '2 minutes' order by b.id desc limit 1;$a$,
  $b$       and (b.ended_at > now() - interval '2 minutes' /* v0408 */ or (b.mode = 'manual' and not exists (select 1 from public.battles n where n.character_id = c.id and n.id > b.id)
            and exists (select 1 from public.party_fights x where x.id = b.group_id and (x.status = 'active' or x.ended_at > now() - interval '2 minutes'))))
     order by b.id desc limit 1;$b$);

-- ------------------------------------------------------------------------------------------------
-- 5. A call for help takes the shared row first, like every other act of a party fight
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.call_for_help()', $a$  select * into b from public.battles where character_id = c.id and status = 'active' for update;$a$,
  $b$  perform 1 from public.party_fights where id = (select group_id from public.battles where character_id = c.id and status = 'active') for update;   /* v0408 */
  select * into b from public.battles where character_id = c.id and status = 'active' for update;$b$);

-- ------------------------------------------------------------------------------------------------
-- 6. "from The Shift Boss", not "from the The Shift Boss"
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.battle_material_drop()', $a$      perform public.write_log(new.character_id, 'loot', format('You gather %s %s from the %s.', x ->> 'n', (select name from public.resources where id = x ->> 'id'), new.monster_name));$a$,
  $b$      perform public.write_log(new.character_id, 'loot', case when new.monster_name like 'The %' /* v0408 */
        then format('You gather %s %s from %s.', x ->> 'n', (select name from public.resources where id = x ->> 'id'), new.monster_name)
        else format('You gather %s %s from the %s.', x ->> 'n', (select name from public.resources where id = x ->> 'id'), new.monster_name) end);$b$);
select pg_temp.patch('public.monster_food(public.battles)', $a$    perform public.write_log(b.character_id, 'loot', format('You take %s from the %s.', (select name from public.resources where id = rid), b.monster_name));$a$,
  $b$    perform public.write_log(b.character_id, 'loot', case when b.monster_name like 'The %' /* v0408 */
      then format('You take %s from %s.', (select name from public.resources where id = rid), b.monster_name)
      else format('You take %s from the %s.', (select name from public.resources where id = rid), b.monster_name) end);$b$);

revoke all on function public.hearth_for(text), public.hero_to_hearth(uuid, text), public.hero_beaten(public.battles), public.party_fallen_home(bigint),
  public.lies_in_fight(uuid), public.hero_away(jsonb), public.party_instinct(public.party_fights, public.battles), public.party_catch_up(public.party_fights),
  public.party_fight_settle(uuid), public.party_fights_late() from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------
-- The Ukrainian texts of this version
-- ---------------------------------------------------------------------------------------------------------
with t(sec, k, uk, src) as (values
  ('ui', 'Side by Side', 'Пліч-о-пліч', 'Side by Side'),
  ('ui', 'Party fights look new on the phone: every hero has a tile with the whole name, health and mana, and your own bar stands on the buttons. Tap a hero, and your heals and shields go there.', 'Бій загону на телефоні виглядає по-новому: у кожного героя є плитка з повним іменем, здоров’ям і маною, а ваша смуга стоїть просто над кнопками. Торкніться героя, і ваше лікування та щити підуть йому.', 'Party fights look new on the phone: every hero has a tile with the whole name, health and mana, and your own bar stands on the buttons. Tap a hero, and your heals and shields go there.'),
  ('ui', 'In a big party you see the five who are worst off at once, and All opens everybody. The picture now shows the whole party, not only four heroes.', 'У великому загоні одразу видно п’ятьох, кому найгірше, а «Усі» відкриває весь загін. На картині тепер стоїть увесь загін, а не лише четверо героїв.', 'In a big party you see the five who are worst off at once, and All opens everybody. The picture now shows the whole party, not only four heroes.'),
  ('ui', 'On a computer the log stands beside the fight, and Attack and Defend are always in sight.', 'На комп’ютері журнал бою стоїть поруч із боєм, а «Атака» і «Захист» завжди на видноті.', 'On a computer the log stands beside the fight, and Attack and Defend are always in sight.'),
  ('ui', 'A defeat costs you once. In a land under the gloom you wake at its hearth, and the result of the fight says where. In a party you lie where you fell until the fight is over.', 'Поразка коштує лише один раз. У землі під мороком ви прокидаєтеся біля її вогнища, і підсумок бою каже, де саме. У загоні ви лежите там, де впали, доки бій не скінчиться.', 'A defeat costs you once. In a land under the gloom you wake at its hearth, and the result of the fight says where. In a party you lie where you fell until the fight is over.'),
  ('ui', 'A party no longer waits for a hero who is away: after two missed turns instinct plays for them at once, until they are back.', 'Загін більше не чекає на героя, якого немає: після двох пропущених ходів за нього одразу діє інстинкт, доки він не повернеться.', 'A party no longer waits for a hero who is away: after two missed turns instinct plays for them at once, until they are back.'),
  ('ui', 'Heals and shields you give to others now grow with your healing power, as your own always did.', 'Лікування і щити для інших тепер зростають із вашою силою лікування, як і ваші власні.', 'Heals and shields you give to others now grow with your healing power, as your own always did.'),
  ('ui', 'The picture never cuts off the coming attack or the distance any more, and skill names are not broken inside a word.', 'Картина більше не обрізає ані майбутній удар, ані відстань, а назви вмінь не розриваються посеред слова.', 'The picture never cuts off the coming attack or the distance any more, and skill names are not broken inside a word.'),
  ('ui', 'You lost {0} gold.', 'Ви втратили {0} золота.', 'You lost {0} gold.'),
  ('ui', 'You need to rest.', 'Вам треба відпочити.', 'You need to rest.'),
  ('ui', 'Your help goes to {0}. Tap to help yourself again.', 'Ваша допомога йде до {0}. Торкніться, щоб знову допомагати собі.', 'Your help goes to {0}. Tap to help yourself again.'),
  ('ui', 'Your help goes to yourself', 'Ваша допомога йде вам', 'Your help goes to yourself'),
  ('ui', 'Heals, shields, mana and blessings for one go to the hero you tap. Companions and summons only take healing. Party skills always reach everyone.', 'Лікування, щити, мана й благословення для одного йдуть герою, якого ви торкнулися. Супутники й прикликані істоти приймають лише лікування. Вміння загону завжди діють на всіх.', 'Heals, shields, mana and blessings for one go to the hero you tap. Companions and summons only take healing. Party skills always reach everyone.'),
  ('ui', 'You lie where you fell until the fight is over, then you wake in {0}.', 'Ви лежите там, де впали, доки бій не скінчиться, а тоді прокинетеся тут: {0}.', 'You lie where you fell until the fight is over, then you wake in {0}.'),
  ('ui', 'You got away.', 'Ви вийшли з бою.', 'You got away.'),
  ('ui', 'You wake in {0}.', 'Ви прокидаєтеся тут: {0}.', 'You wake in {0}.'),
  ('ui', 'Your party fights on: {0} has {1}% of its health left, {2} of {3} heroes stand.', 'Ваш загін б’ється далі: {0} має ще {1}% здоров’я, на ногах героїв: {2} з {3}.', 'Your party fights on: {0} has {1}% of its health left, {2} of {3} heroes stand.'),
  ('ui', 'Your party won without you.', 'Ваш загін переміг без вас.', 'Your party won without you.'),
  ('ui', 'The fight of your party is over too, and nobody won it.', 'Бій вашого загону теж скінчився, і перемоги немає.', 'The fight of your party is over too, and nobody won it.'),
  ('ui', 'outside their body', 'поза тілом', 'outside their body'),
  ('ui', 'away: instinct plays', 'немає поруч: діє інстинкт', 'away: instinct plays'),
  ('ui', 'tap: help yourself again', 'торкніться: знову допомагати собі', 'tap: help yourself again'),
  ('ui', 'tap: your heals and shields go here', 'торкніться: ваше лікування і щити підуть сюди', 'tap: your heals and shields go here'),
  ('ui', 'Everybody in the party', 'Увесь загін', 'Everybody in the party'),
  ('ui', 'All {0}', 'Усі: {0}', 'All {0}'),
  ('ui', 'Tap a hero: your heals and shields go there.', 'Торкніться героя: ваше лікування і щити підуть йому.', 'Tap a hero: your heals and shields go there.'),
  ('ui', 'Each gets {0}% of the usual share.', 'Кожен отримує {0}% звичайної частки.', 'Each gets {0}% of the usual share.'),
  ('ui', '{0} (lv {1}) beat you and you drop {2} gold. You lie where you fell until the fight is over, then you wake at the hearth of {3}.', '{0} (рів. {1}) перемагає вас, і ви губите {2} золота. Ви лежите там, де впали, доки бій не скінчиться, а тоді прокинетеся біля вогнища: {3}.', '{0} (lv {1}) beat you and you drop {2} gold. You lie where you fell until the fight is over, then you wake at the hearth of {3}.'),
  ('ui', '{0} (lv {1}) beat you. You drop {2} gold and wake at the hearth of {3}.', '{0} (рів. {1}) перемагає вас. Ви губите {2} золота і прокидаєтеся біля вогнища: {3}.', '{0} (lv {1}) beat you. You drop {2} gold and wake at the hearth of {3}.'),
  ('ui', '{0} (lv {1}) beat you. You lie where you fell until the fight is over, then you wake at the hearth of {2}.', '{0} (рів. {1}) перемагає вас. Ви лежите там, де впали, доки бій не скінчиться, а тоді прокинетеся біля вогнища: {2}.', '{0} (lv {1}) beat you. You lie where you fell until the fight is over, then you wake at the hearth of {2}.'),
  ('ui', '{0} (lv {1}) beat you. You wake at the hearth of {2}.', '{0} (рів. {1}) перемагає вас. Ви прокидаєтеся біля вогнища: {2}.', '{0} (lv {1}) beat you. You wake at the hearth of {2}.'),
  ('ui', 'You gather {0} {1} from {2}.', 'Ви збираєте {0} {1}: {2}.', 'You gather {0} {1} from {2}.'),
  ('ui', 'You take {0} from {1}.', 'Ви берете {0}: {1}.', 'You take {0} from {1}.'),
  ('ui', '<strong>Help an ally</strong>: a heal, shield, mana or blessing for one (not a party skill, no damage) can go to someone else. In a solo or party fight, tap the hero (or your companion: only for healing) before you cast; the line above your skills says <strong>💚→</strong> and the name. Tap again to help yourself. Your skill then does nothing for you. In the ring and the battle for the land, tap the ally''s card.', '<strong>Допомога союзнику</strong>: лікування, щит, ману чи благословення для одного (не вміння загону й без шкоди) можна віддати іншому. В одиночному бою чи бою загону торкніться героя (або свого супутника: лише для лікування), перш ніж застосувати вміння; рядок над уміннями показує <strong>💚→</strong> та ім’я. Торкніться ще раз, щоб допомагати собі. Тоді вміння нічого не дає вам. На арені та в битві за землю торкніться картки союзника.', '<strong>Help an ally</strong>: a heal, shield, mana or blessing for one (not a party skill, no damage) can go to someone else. In a solo or party fight, tap the hero (or your companion: only for healing) before you cast; the line above your skills says <strong>💚→</strong> and the name. Tap again to help yourself. Your skill then does nothing for you. In the ring and the battle for the land, tap the ally''s card.'),
  ('ui', '<strong>The turn clock.</strong> Every turn lasts at least <strong>2 seconds</strong> and at most <strong>30 seconds</strong>, in every kind of fight: solo, party, the ring and the battle for a land. The bar above the buttons empties as the turn runs; for the first moments of a turn it says <em>Get ready</em> and the buttons wait. When the 30 seconds run out your hero <strong>fights on instinct</strong> with your Auto-Battle settings for that monster, and the next turn begins. A fight you leave open goes on the same way while you are away, one instinct turn every 30 seconds. In a party the others wait for you only twice: after two missed turns you are marked 💤, and your hero acts on instinct as soon as the others are done, until you press a button again.', '<strong>Годинник ходу.</strong> Кожен хід триває щонайменше <strong>2 секунди</strong> і щонайбільше <strong>30 секунд</strong> у будь-якому бою: сам на сам, у загоні, на арені й у битві за землю. Смуга над кнопками порожніє, поки йде хід; у перші миті ходу вона каже <em>Приготуйтеся</em>, і кнопки чекають. Коли 30 секунд минають, ваш герой <strong>б’ється інстинктивно</strong> з вашими налаштуваннями автобою для цього монстра, і починається наступний хід. Бій, який ви лишили, триває так само й без вас: один інстинктивний хід кожні 30 секунд. У загоні інші чекають на вас лише двічі: після двох пропущених ходів ви отримуєте позначку 💤, і ваш герой діє інстинктивно, щойно інші закінчать, доки ви знову не натиснете кнопку.', '<strong>The turn clock.</strong> Every turn lasts at least <strong>2 seconds</strong> and at most <strong>30 seconds</strong>, in every kind of fight: solo, party, the ring and the battle for a land. The bar above the buttons empties as the turn runs; for the first moments of a turn it says <em>Get ready</em> and the buttons wait. When the 30 seconds run out your hero <strong>fights on instinct</strong> with your Auto-Battle settings for that monster, and the next turn begins. A fight you leave open goes on the same way while you are away, one instinct turn every 30 seconds. In a party the others wait for you only twice: after two missed turns you are marked 💤, and your hero acts on instinct as soon as the others are done, until you press a button again.'),
  ('ui', '<strong>Defeat</strong>: you lose 10% of the gold you carry and are left at 0 HP until you rest, bandage or drink a potion. You keep your items and XP. In a land under the gloom you are carried to its hearth, which costs nothing more; in a party you lie where you fell until the others are done.', '<strong>Поразка</strong>: ви втрачаєте 10% золота, яке несете, і лишаєтеся з 0 ОЗ, доки не відпочинете, не перев’яжетеся чи не вип’єте зілля. Речі й досвід лишаються у вас. У землі під мороком вас несуть до її вогнища, і це більше нічого не коштує; у загоні ви лежите там, де впали, доки інші не закінчать.', '<strong>Defeat</strong>: you lose 10% of the gold you carry and are left at 0 HP until you rest, bandage or drink a potion. You keep your items and XP. In a land under the gloom you are carried to its hearth, which costs nothing more; in a party you lie where you fell until the others are done.'),
  ('ui', 'In party fights each hero''s tile shows their companions, and the log names whose wolf bit.', 'У бою загону на плитці кожного героя видно його супутників, а журнал каже, чий вовк укусив.', 'In party fights each hero''s tile shows their companions, and the log names whose wolf bit.'),
  ('ui', 'In a party fight every other hero has a tile with their name, HP and mana, red when they are badly hurt, and a sign: ✓ ready, 🛡 defending, 💤 away, ✖ fallen. On a phone a big party shows the five worst off first; <strong>All</strong> opens everybody.', 'У бою загону в кожного іншого героя є плитка з іменем, здоров’ям і маною, червона, коли йому зовсім зле, і знак: ✓ готовий, 🛡 захищається, 💤 немає поруч, ✖ поліг. На телефоні великий загін показує спершу п’ятьох, кому найгірше; <strong>Усі</strong> відкриває весь загін.', 'In a party fight every other hero has a tile with their name, HP and mana, red when they are badly hurt, and a sign: ✓ ready, 🛡 defending, 💤 away, ✖ fallen. On a phone a big party shows the five worst off first; <strong>All</strong> opens everybody.'),
  ('code', 'l_party_away', '{0} не з вами. На цього героя більше ніхто не чекає: діє інстинкт, доки герой не повернеться.', '{0} is away. Nobody waits for them any more: instinct plays until they are back.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, t.sec, t.k, t.uk, t.src, 'v0.40.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
