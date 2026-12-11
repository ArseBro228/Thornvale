-- v0.16.6: the battle for the land (Arsen's ask, 2026-12-11). Safe to run twice.
-- All numbers are guesses to tune.
--
-- Until now a siege was only the garrison bar: when it reached 0 the land changed hands at once.
-- Now, when the walls of a GUILD-held land fall and anyone is left to defend it (members of the holding
-- guild standing in the land, or soldiers in any of its buildings), the siege goes on to a field battle:
--   * 5 minutes of muster (siege_muster): both guilds can still bring heroes into the land.
--   * Then everyone is counted. Attackers: every member of the besieging guild standing in the land.
--     Defenders: every member of the holding guild standing in the land, plus the REGIONAL GARRISON:
--     the soldiers of every building in the land, each building as one company. Castles raise the
--     soldiers' HP and archer towers their damage, as they do for raids.
--   * The battle is fought in rounds on the server and kept as a report (sieges.battle) to replay.
--   * Attackers win: the land and its buildings are theirs, and the garrisons are scattered (0 soldiers).
--     Defenders win: the siege fails, the land stays, and each building keeps only its surviving soldiers.
--   * Heroes keep the HP they ended with; the fallen get up at 1 HP. Nobody loses gold or gear.
-- Lands of the world's rulers (no guild) fall at once when their garrison breaks, as before.
--
-- Field numbers: a soldier has 8% of the HP of the land's guard and 35% of its attack; at most
-- 2 soldiers reach one attacker in a round; heroes hit heroes for 45% (as in the ring); 40 rounds, then
-- the side with more of its HP left holds the field (defenders on a tie).

alter table public.sieges
  add column if not exists breached_at timestamptz,
  add column if not exists battle_at   timestamptz,
  add column if not exists battle      jsonb;

create or replace function public.siege_muster() returns interval language sql immutable as $$ select interval '5 minutes' $$;
create or replace function public.siege_field_rounds() returns int language sql immutable as $$ select 40 $$;
create or replace function public.siege_soldier_hp() returns numeric language sql immutable as $$ select 0.08 $$;
create or replace function public.siege_soldier_atk() returns numeric language sql immutable as $$ select 0.35 $$;
create or replace function public.siege_frontage() returns int language sql immutable as $$ select 2 $$;

-- ---------------------------------------------------------------------------
-- Who stands on the field
-- ---------------------------------------------------------------------------

-- Members of a guild whose hero stands in a land and can still fight.
create or replace function public.siege_heroes(p_region text, p_guild uuid) returns setof uuid
language sql stable security definer set search_path = public as $$
  select c.id
    from public.guild_members gm
    join public.characters c on c.id = gm.character_id
    join public.zones z on z.id = c.location
   where gm.guild_id = p_guild and z.region = p_region and public.current_hp(c.id) >= 1
   order by c.level desc, c.name
$$;

-- The regional garrison: every building of the land that has soldiers.
create or replace function public.siege_companies(p_region text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'type', s.type, 'icon', t.icon, 'soldiers', s.soldiers)
                            order by s.soldiers desc, s.id), '[]'::jsonb)
    from public.settlements s join public.settlement_types t on t.id = s.type
   where s.region = p_region and s.soldiers > 0
$$;

-- The field as it stands now (for the muster countdown and for the land panel).
create or replace function public.siege_field(s public.sieges) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare comp jsonb := '[]'::jsonb; def jsonb := '[]'::jsonb; att jsonb := '[]'::jsonb;
begin
  if s.attacker is not null then
    select coalesce(jsonb_agg(jsonb_build_object('name', c.name, 'level', c.level) order by c.level desc, c.name), '[]'::jsonb) into att
      from public.characters c where c.id in (select public.siege_heroes(s.region, s.attacker));
  end if;
  if s.defender_kind = 'guild' and s.defender_ref is not null then
    select coalesce(jsonb_agg(jsonb_build_object('name', c.name, 'level', c.level) order by c.level desc, c.name), '[]'::jsonb) into def
      from public.characters c where c.id in (select public.siege_heroes(s.region, s.defender_ref::uuid));
    comp := public.siege_companies(s.region);
  end if;
  return jsonb_build_object('attackers', att, 'defenders', def, 'companies', comp,
    'soldiers', (select coalesce(sum((x ->> 'soldiers')::int), 0) from jsonb_array_elements(comp) x));
end $$;

-- ---------------------------------------------------------------------------
-- How a siege ends
-- ---------------------------------------------------------------------------

-- The land goes to the besiegers.
create or replace function public.siege_won(p_id bigint, p_how text) returns void
language plpgsql security definer set search_path = public as $$
declare s public.sieges; land text;
begin
  select * into s from public.sieges where id = p_id for update;
  if s.id is null or s.status <> 'pending' then return; end if;
  select name into land from public.regions where id = s.region;
  update public.sieges set status = 'won', resolved_at = now(), garrison_hp = 0 where id = s.id;
  -- The garrisons are scattered: the new holders hire their own.
  update public.settlements set soldiers = 0 where region = s.region and soldiers > 0;
  if s.attacker is null or not exists (select 1 from public.guilds where id = s.attacker) then return; end if;
  perform public.land_set_owner(s.region, s.attacker);
  perform public.system_chat(format('%s [%s] has taken %s! %s', s.attacker_name, s.attacker_tag, land, p_how));
  perform public.guild_note(s.attacker, format('%s is ours! %s', land, p_how));
  if s.defender_kind = 'guild' and exists (select 1 from public.guilds where id::text = s.defender_ref) then
    perform public.guild_note(s.defender_ref::uuid, format('We lost %s to %s. %s', land, s.attacker_name, p_how));
  end if;
  insert into public.adventure_log (character_id, kind, body)
    select gm.character_id, 'info', format('Your guild took %s in a siege.', land)
      from public.guild_members gm where gm.guild_id = s.attacker;
end $$;

-- The siege fails and the land stays with its holders.
create or replace function public.siege_lost(p_id bigint, p_how text) returns void
language plpgsql security definer set search_path = public as $$
declare s public.sieges; land text;
begin
  select * into s from public.sieges where id = p_id for update;
  if s.id is null or s.status <> 'pending' then return; end if;
  select name into land from public.regions where id = s.region;
  update public.sieges set status = 'failed', resolved_at = now() where id = s.id;
  perform public.system_chat(format('The siege of %s has failed. %s', land, p_how));
  if s.attacker is not null and exists (select 1 from public.guilds where id = s.attacker) then
    perform public.guild_note(s.attacker, format('Our siege of %s failed. %s', land, p_how));
  end if;
  if s.defender_kind = 'guild' and exists (select 1 from public.guilds where id::text = s.defender_ref) then
    perform public.guild_note(s.defender_ref::uuid, format('We held %s against %s. %s', land, s.attacker_name, p_how));
  end if;
end $$;

-- The walls are down. A guild's land with anyone left to defend it goes to the field; any other falls.
create or replace function public.siege_breach(p_id bigint, p_by text) returns boolean
language plpgsql security definer set search_path = public as $$
declare s public.sieges; land text; f jsonb; mins int := round(extract(epoch from public.siege_muster()) / 60)::int;
begin
  select * into s from public.sieges where id = p_id for update;
  if s.id is null or s.status <> 'pending' or s.breached_at is not null then return false; end if;
  select name into land from public.regions where id = s.region;
  f := public.siege_field(s);
  if s.defender_kind <> 'guild' or not exists (select 1 from public.guilds where id::text = s.defender_ref)
     or (jsonb_array_length(f -> 'defenders') = 0 and (f ->> 'soldiers')::int = 0) then
    update public.sieges set garrison_hp = 0 where id = s.id;
    perform public.siege_won(s.id, format('%s broke the last of the garrison.', p_by));
    return false;
  end if;
  update public.sieges set garrison_hp = 0, breached_at = now(), battle_at = now() + public.siege_muster() where id = s.id;
  perform public.system_chat(format('The walls of %s are down! %s broke through. The battle for the land begins in %s minutes.', land, p_by, mins));
  perform public.guild_note(s.attacker, format('%s broke the walls of %s! The battle for the land begins in %s minutes: every one of us standing in %s fights.',
    p_by, land, mins, land));
  perform public.guild_note(s.defender_ref::uuid, format('The walls of %s have fallen! The battle for the land begins in %s minutes. Be in %s: you fight beside the garrison (%s soldiers).',
    land, mins, land, f ->> 'soldiers'));
  return true;
end $$;

-- ---------------------------------------------------------------------------
-- The field battle
-- ---------------------------------------------------------------------------

create or replace function public.siege_battle(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.sieges; land text; g public.monsters; cid uuid; fj jsonb; st record;
  castle numeric; tower numeric; sold_hp numeric; sold_atk numeric; co record;
  -- units, as arrays (index = unit)
  u_name text[] := '{}'; u_side text[] := '{}'; u_kind text[] := '{}'; u_ref text[] := '{}';
  u_hp numeric[] := '{}'; u_max numeric[] := '{}'; u_atk numeric[] := '{}'; u_crit numeric[] := '{}';
  u_dodge numeric[] := '{}'; u_res numeric[] := '{}'; u_speed numeric[] := '{}'; u_each numeric[] := '{}';
  u_dealt numeric[] := '{}'; u_fell int[] := '{}'; u_men int[] := '{}'; u_level int[] := '{}';
  n int := 0; i int; j int; k int; rnd int := 0; hits int; dmg numeric; crit boolean; alive_a int[]; alive_d int[]; tgt int;
  a_hp numeric; d_hp numeric; a_max numeric := 0; d_max numeric := 0; lines text[]; rounds jsonb := '[]'::jsonb;
  budget int; men int; winner text; how text; units jsonb := '[]'::jsonb; a_n int := 0; d_n int := 0; sold_n int := 0;
  hp_now jsonb;
begin
  select * into s from public.sieges where id = p_id for update;
  if s.id is null or s.status <> 'pending' or s.breached_at is null or s.battle is not null then return null; end if;
  select name into land from public.regions where id = s.region;
  select * into g from public.monsters where id = 'guard_' || s.region;
  castle := public.land_castle_mult(s.region);
  tower := public.land_tower_mult(s.region);
  sold_hp := greatest(20, coalesce(g.hp, 400) * public.siege_soldier_hp() * castle);
  sold_atk := greatest(2, coalesce(g.atk, 20) * public.siege_soldier_atk() * tower);

  -- Heroes of both guilds standing in the land.
  for i in 1..2 loop
    for cid in select public.siege_heroes(s.region, case when i = 1 then s.attacker else s.defender_ref::uuid end) loop
      fj := public.pvp_fighter(cid, case when i = 1 then 'a' else 'd' end);
      n := n + 1;
      u_name[n] := fj ->> 'name'; u_side[n] := fj ->> 'side'; u_kind[n] := 'hero'; u_ref[n] := cid::text;
      u_hp[n] := (fj ->> 'hp')::numeric; u_max[n] := (fj ->> 'max')::numeric; u_atk[n] := (fj ->> 'atk')::numeric;
      u_crit[n] := (fj ->> 'crit')::numeric; u_dodge[n] := (fj ->> 'dodge')::numeric;
      u_res[n] := least(0.75, greatest(0, coalesce((fj -> 'res' ->> 'physical')::numeric, 0)));
      u_speed[n] := (fj ->> 'speed')::numeric; u_each[n] := 0; u_dealt[n] := 0; u_fell[n] := 0; u_men[n] := 1;
      u_level[n] := (select level from public.characters where id = cid);
      if i = 1 then a_n := a_n + 1; else d_n := d_n + 1; end if;
    end loop;
  end loop;
  -- The regional garrison: one company per building.
  for co in select x.* from jsonb_to_recordset(public.siege_companies(s.region)) as x(id bigint, name text, type text, soldiers int) loop
    n := n + 1;
    u_name[n] := 'Garrison of ' || co.name; u_side[n] := 'd'; u_kind[n] := 'company'; u_ref[n] := co.id::text;
    u_hp[n] := co.soldiers * sold_hp; u_max[n] := u_hp[n]; u_atk[n] := sold_atk; u_crit[n] := 0; u_dodge[n] := 0; u_res[n] := 0;
    u_speed[n] := 1; u_each[n] := sold_hp; u_dealt[n] := 0; u_fell[n] := 0; u_men[n] := co.soldiers; u_level[n] := coalesce(g.level, 1);
    sold_n := sold_n + co.soldiers;
  end loop;
  for i in 1..n loop
    if u_side[i] = 'a' then a_max := a_max + u_hp[i]; else d_max := d_max + u_hp[i]; end if;
  end loop;

  if a_n = 0 then
    winner := 'd'; how := 'The walls fell, but no besieger stood on the field when the battle was called.';
  elsif d_n = 0 and sold_n = 0 then
    winner := 'a'; how := 'Nobody was left to defend the land.';
  else
    while rnd < public.siege_field_rounds() loop
      rnd := rnd + 1;
      lines := '{}';
      alive_a := array(select x from generate_series(1, n) x where u_side[x] = 'a' and u_hp[x] > 0);
      alive_d := array(select x from generate_series(1, n) x where u_side[x] = 'd' and u_hp[x] > 0);
      exit when coalesce(array_length(alive_a, 1), 0) = 0 or coalesce(array_length(alive_d, 1), 0) = 0;
      -- Only so many soldiers can reach the besiegers at once.
      budget := public.siege_frontage() * array_length(alive_a, 1);
      for i in select x from generate_series(1, n) x order by random() loop
        continue when u_hp[i] <= 0;
        if u_kind[i] = 'hero' then
          hits := floor(u_speed[i])::int + case when random() < u_speed[i] - floor(u_speed[i]) then 1 else 0 end;
          hits := least(4, greatest(1, hits));
        else
          men := ceil(u_hp[i] / u_each[i])::int;
          hits := least(men, budget);
          budget := budget - hits;
        end if;
        for k in 1..hits loop
          if u_side[i] = 'a' then
            alive_d := array(select x from unnest(alive_d) x where u_hp[x] > 0);
            exit when coalesce(array_length(alive_d, 1), 0) = 0;
            tgt := alive_d[1 + floor(random() * array_length(alive_d, 1))::int];
          else
            alive_a := array(select x from unnest(alive_a) x where u_hp[x] > 0);
            exit when coalesce(array_length(alive_a, 1), 0) = 0;
            tgt := alive_a[1 + floor(random() * array_length(alive_a, 1))::int];
          end if;
          continue when random() < u_dodge[tgt];
          crit := random() < u_crit[i];
          dmg := u_atk[i] * (0.85 + random() * 0.3) * case when crit then 1.5 else 1 end;
          if u_kind[tgt] = 'hero' then
            dmg := dmg * (1 - u_res[tgt]) * case when u_kind[i] = 'hero' then 0.45 else 1 end;
          end if;
          dmg := least(u_hp[tgt], greatest(1, round(dmg)));
          u_hp[tgt] := u_hp[tgt] - dmg;
          u_dealt[i] := u_dealt[i] + dmg;
          if u_hp[tgt] <= 0 then
            u_fell[tgt] := rnd;
            if array_length(lines, 1) is null or array_length(lines, 1) < 8 then
              lines := lines || case when u_kind[tgt] = 'hero' then format('%s falls to %s.', u_name[tgt], u_name[i])
                                     else format('The %s is broken by %s.', lower(left(u_name[tgt], 1)) || substr(u_name[tgt], 2), u_name[i]) end;
            end if;
          end if;
        end loop;
      end loop;
      a_hp := 0; d_hp := 0;
      for i in 1..n loop
        if u_side[i] = 'a' then a_hp := a_hp + greatest(0, u_hp[i]); else d_hp := d_hp + greatest(0, u_hp[i]); end if;
      end loop;
      select coalesce(jsonb_agg(round(greatest(0, u_hp[x])) order by x), '[]'::jsonb) into hp_now from generate_series(1, n) x;
      rounds := rounds || jsonb_build_object('r', rnd, 'a', round(a_hp), 'd', round(d_hp), 'hp', hp_now, 'log', to_jsonb(lines));
      exit when a_hp <= 0 or d_hp <= 0;
    end loop;
    a_hp := 0; d_hp := 0;
    for i in 1..n loop
      if u_side[i] = 'a' then a_hp := a_hp + greatest(0, u_hp[i]); else d_hp := d_hp + greatest(0, u_hp[i]); end if;
    end loop;
    if d_hp <= 0 and a_hp > 0 then winner := 'a'; how := format('They won the battle for the land in %s rounds.', rnd);
    elsif a_hp <= 0 then winner := 'd'; how := format('The walls fell, but the defenders won the battle for the land in %s rounds.', rnd);
    elsif a_hp / greatest(1, a_max) > d_hp / greatest(1, d_max) then
      winner := 'a'; how := format('After %s rounds the besiegers held the field.', rnd);
    else
      winner := 'd'; how := format('The walls fell, but after %s rounds the defenders still held the field.', rnd);
    end if;
  end if;

  -- What it cost: heroes keep the HP they ended with (the fallen get up at 1), companies keep their survivors.
  for i in 1..n loop
    if u_kind[i] = 'hero' then
      perform public.set_hp(u_ref[i]::uuid, greatest(1, least(public.current_hp(u_ref[i]::uuid), round(u_hp[i])::int)));
      insert into public.adventure_log (character_id, kind, body)
      values (u_ref[i]::uuid, 'info', format('The battle for %s: %s You %s.', land,
        case when (winner = u_side[i]) then 'your side won.' else 'your side lost.' end,
        case when u_hp[i] > 0 then 'came through standing' else 'were struck down and got up at 1 HP' end));
    else
      update public.settlements set soldiers = least(soldiers, greatest(0, ceil(u_hp[i] / u_each[i])::int)) where id = u_ref[i]::bigint;
    end if;
    units := units || jsonb_build_object('name', u_name[i], 'side', u_side[i], 'kind', u_kind[i], 'level', u_level[i],
      'men', u_men[i], 'left', case when u_kind[i] = 'company' then greatest(0, ceil(u_hp[i] / u_each[i])::int) else (u_hp[i] > 0)::int end,
      'max', round(u_max[i]), 'hp', round(greatest(0, u_hp[i])), 'dealt', round(u_dealt[i]), 'fell', u_fell[i]);
  end loop;

  update public.sieges set battle = jsonb_build_object('winner', winner, 'how', how, 'rounds', rounds, 'units', units,
      'a_max', round(a_max), 'd_max', round(d_max), 'soldiers', sold_n, 'fought_at', now())
   where id = s.id;
  if winner = 'a' then perform public.siege_won(s.id, how); else perform public.siege_lost(s.id, how); end if;
  return jsonb_build_object('winner', winner, 'rounds', rnd);
end $$;

-- ---------------------------------------------------------------------------
-- The clock
-- ---------------------------------------------------------------------------

-- Moves every siege whose time has come. Safe to call often.
create or replace function public.siege_tick() returns void
language plpgsql security definer set search_path = public as $$
declare s public.sieges;
begin
  -- Battles whose muster is over.
  for s in select * from public.sieges where status = 'pending' and breached_at is not null and battle_at <= now()
            order by id for update skip locked loop
    perform public.siege_battle(s.id);
  end loop;
  -- Assaults that ran out of time with the walls standing.
  for s in select * from public.sieges where status = 'pending' and breached_at is null and ends_at <= now()
            order by id for update skip locked loop
    perform public.siege_lost(s.id, 'The garrison held.');
  end loop;
end $$;

-- Assault (attacking guild) or repair (defending guild) the garrison of the land you stand in.
create or replace function public.siege_strike() returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.guild_members; s public.sieges; here text; st record; side text;
  amt bigint; crit boolean := false; taken int := 0; my_hp int; lvl int; last timestamptz; won boolean := false; battle boolean := false;
begin
  perform public.siege_tick();
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select z.region into here from public.zones z where z.id = c.location;
  select * into s from public.sieges where region = here and status = 'pending' for update;
  if s.id is null then raise exception 'There is no siege in this land'; end if;
  if now() < s.starts_at then raise exception 'The assault has not opened yet'; end if;
  if s.breached_at is not null then raise exception 'The walls are down. The battle for the land decides it now'; end if;
  select * into m from public.guild_members where character_id = c.id;
  if m.guild_id is not null and m.guild_id = s.attacker then side := 'attack';
  elsif m.guild_id is not null and s.defender_kind = 'guild' and m.guild_id::text = s.defender_ref then side := 'defend';
  else raise exception 'Only the besieging guild%s can take part', case when s.defender_kind = 'guild' then ' and the defenders' else '' end;
  end if;
  if c.action is not null or c.auto_monster is not null then raise exception '%', public.busy_why(c); end if;
  if exists (select 1 from public.battles b where b.character_id = c.id and b.ended_at is null) then raise exception 'Finish your fight first'; end if;
  select last_at into last from public.siege_actions where siege_id = s.id and character_id = c.id;
  if last is not null and now() - last < public.siege_cooldown() then
    raise exception 'Catch your breath (% s)', ceil(extract(epoch from public.siege_cooldown() - (now() - last)));
  end if;
  my_hp := public.current_hp(c.id);
  if my_hp < 1 then raise exception 'You are too wounded. Rest a moment'; end if;

  select * into st from public.char_stats(c.id);
  amt := greatest(1, round(greatest(st.atk, st.matk) * 3 * (0.85 + random() * 0.3)))::bigint;
  if side = 'attack' then
    crit := random() < st.crit;
    if crit then amt := amt * 2; end if;
    amt := least(amt, s.garrison_hp);
    -- The walls strike back.
    select coalesce(max(z.min_level), 1) into lvl from public.zones z where z.region = s.region;
    if random() >= st.dodge then
      taken := greatest(1, round(lvl * 3 * public.land_tower_mult(s.region) * (1 - coalesce((st.res->>'physical')::numeric, 0)) * (0.85 + random() * 0.3)))::int;
      taken := greatest(0, least(taken, my_hp - 1));
    end if;
    perform public.set_hp(c.id, my_hp - taken);
    update public.sieges set garrison_hp = garrison_hp - amt where id = s.id;
  else
    amt := round(amt * 0.75)::bigint;
    amt := least(amt, s.garrison_max - s.garrison_hp);
    update public.sieges set garrison_hp = garrison_hp + amt where id = s.id;
  end if;
  insert into public.siege_actions (siege_id, character_id, name, side, amount, times, last_at)
  values (s.id, c.id, c.name, side, amt, 1, now())
  on conflict (siege_id, character_id) do update
    set amount = siege_actions.amount + excluded.amount, times = siege_actions.times + 1, last_at = now();

  if side = 'attack' and s.garrison_hp - amt <= 0 then
    battle := public.siege_breach(s.id, c.name);
    won := not battle;
  end if;
  return jsonb_build_object('side', side, 'amount', amt, 'crit', crit, 'taken', taken, 'won', won, 'battle', battle);
end $$;

-- No new soldiers once the walls are down: the garrison that fights is the one that was there.
create or replace function public.settlement_no_hire_in_battle() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.soldiers > old.soldiers and exists (select 1 from public.sieges
       where region = new.region and status = 'pending' and breached_at is not null) then
    raise exception 'The battle for the land is being fought. No new soldiers can be hired now';
  end if;
  return new;
end $$;
drop trigger if exists settlement_no_hire_in_battle on public.settlements;
create trigger settlement_no_hire_in_battle before update of soldiers on public.settlements
  for each row execute function public.settlement_no_hire_in_battle();

-- Every siege that is under way, plus those that ended in the last day, with the top names on each side.
create or replace function public.siege_state() returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; m public.guild_members;
begin
  perform public.siege_tick();
  c := public.my_character();
  select * into m from public.guild_members where character_id = c.id;
  return jsonb_build_object(
    'server_time', now(),
    'cost', public.siege_cost(), 'min_members', public.siege_min_members(),
    'warning_secs', extract(epoch from public.siege_warning())::int, 'window_secs', extract(epoch from public.siege_window())::int,
    'truce_secs', extract(epoch from public.siege_truce())::int, 'cooldown_secs', extract(epoch from public.siege_cooldown())::int,
    'muster_secs', extract(epoch from public.siege_muster())::int, 'frontage', public.siege_frontage(),
    'my_guild', m.guild_id, 'my_rank', m.rank,
    'my_last', (select max(a.last_at) from public.siege_actions a join public.sieges s on s.id = a.siege_id
                 where a.character_id = c.id and s.status = 'pending'),
    'truces', (select coalesce(jsonb_object_agg(x.region, x.until), '{}'::jsonb) from (
                 select region, max(coalesce(resolved_at, ends_at)) + public.siege_truce() as until
                   from public.sieges where status <> 'cancelled' group by region
                 having max(coalesce(resolved_at, ends_at)) + public.siege_truce() > now()) x),
    -- Regional garrisons of every guild land: the soldiers that would join a battle for it.
    'garrisons', (select coalesce(jsonb_object_agg(x.region, jsonb_build_object('soldiers', x.soldiers, 'buildings', x.buildings)), '{}'::jsonb)
                    from (select region, sum(soldiers) as soldiers, count(*) as buildings
                            from public.settlements where soldiers > 0 group by region) x),
    'sieges', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', s.id, 'region', s.region, 'attacker', s.attacker, 'attacker_name', s.attacker_name, 'attacker_tag', s.attacker_tag,
        'attacker_color', s.attacker_color, 'defender_kind', s.defender_kind, 'defender_ref', s.defender_ref,
        'defender_name', s.defender_name, 'declared_at', s.declared_at, 'starts_at', s.starts_at, 'ends_at', s.ends_at,
        'garrison_max', s.garrison_max, 'garrison_hp', s.garrison_hp, 'status', s.status, 'resolved_at', s.resolved_at,
        'breached_at', s.breached_at, 'battle_at', s.battle_at, 'battle', s.battle,
        'field', case when s.status = 'pending' then public.siege_field(s) end,
        'attackers', (select coalesce(jsonb_agg(jsonb_build_object('name', a.name, 'amount', a.amount, 'times', a.times) order by a.amount desc), '[]'::jsonb)
                        from (select * from public.siege_actions where siege_id = s.id and side = 'attack' order by amount desc limit 10) a),
        'defenders', (select coalesce(jsonb_agg(jsonb_build_object('name', a.name, 'amount', a.amount, 'times', a.times) order by a.amount desc), '[]'::jsonb)
                        from (select * from public.siege_actions where siege_id = s.id and side = 'defend' order by amount desc limit 10) a)
      ) order by s.id desc), '[]'::jsonb)
      from public.sieges s where s.status = 'pending' or s.resolved_at > now() - interval '24 hours'));
end $$;

-- Admins can move a siege on to its next stage, to test or to run an event:
-- warning -> the assault opens now; assault -> the walls fall now; muster -> the battle is fought now.
create or replace function public.admin_siege_step(p_id bigint) returns text
language plpgsql security definer set search_path = public as $$
declare who text := public.admin_check(); s public.sieges; land text; did text;
begin
  select * into s from public.sieges where id = p_id and status = 'pending' for update;
  if s.id is null then raise exception 'No such siege running'; end if;
  select name into land from public.regions where id = s.region;
  if s.breached_at is not null then
    update public.sieges set battle_at = now() where id = s.id;
    perform public.siege_battle(s.id);
    did := 'battle fought';
  elsif now() < s.starts_at then
    update public.sieges set starts_at = now(), ends_at = now() + public.siege_window() where id = s.id;
    perform public.system_chat(format('The assault on %s has opened early.', land));
    did := 'assault opened';
  else
    perform public.siege_breach(s.id, 'The keepers of Thornvale');
    did := 'walls broken';
  end if;
  perform public.admin_note_world(who, land, 'siege', did);
  return did;
end $$;

-- pg_cron, where there is one, moves sieges on every minute, so a battle is fought even if nobody is looking.
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    if exists (select 1 from cron.job where jobname = 'tv-siege-tick') then
      perform cron.unschedule('tv-siege-tick');
    end if;
    perform cron.schedule('tv-siege-tick', '* * * * *', 'select public.siege_tick()');
  end if;
exception when others then
  raise notice 'pg_cron not usable (%); sieges move on when someone looks', sqlerrm;
end $$;

revoke execute on function public.siege_muster(), public.siege_field_rounds(), public.siege_soldier_hp(), public.siege_soldier_atk(),
  public.siege_frontage(), public.siege_heroes(text, uuid), public.siege_companies(text), public.siege_field(public.sieges),
  public.siege_won(bigint, text), public.siege_lost(bigint, text), public.siege_breach(bigint, text), public.siege_battle(bigint),
  public.siege_tick(), public.settlement_no_hire_in_battle()
  from public, anon, authenticated;
revoke execute on function public.siege_strike(), public.siege_state(), public.admin_siege_step(bigint) from public, anon;
grant execute on function public.siege_strike(), public.siege_state(), public.admin_siege_step(bigint) to authenticated;

select public.system_chat('Sieges now end in a battle for the land: when the walls of a guild''s land fall, its members there and the whole regional garrison fight the besiegers for it.');

-- Guilds of 30 (were 20), and a guild of one can lay a siege (it took 3). Arsen's call, 2026-12-11.
create or replace function public.guild_max_members() returns int language sql immutable as $$ select 30 $$;
create or replace function public.siege_min_members() returns int language sql immutable as $$ select 1 $$;
