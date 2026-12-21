-- A player kingdom from the pledge to its fall on the test server, rolled back at the end (the result comes back as the error text).
create or replace function pg_temp.as_hero(uid uuid, q text) returns jsonb language plpgsql as $f$
declare r jsonb;
begin
  begin
    execute 'set local role authenticated';
    perform set_config('request.jwt.claim.sub', uid::text, true);
    perform set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
    execute q into r;
    execute 'reset role';
    return coalesce(r, 'null'::jsonb);
  exception when others then
    execute 'reset role';
    return jsonb_build_object('err', sqlerrm);
  end;
end $f$;

do $$
declare
  lands text[] := '{}'; olds jsonb; z text; capz text; gs uuid[] := '{}'; us uuid[] := '{}'; hs uuid[] := '{}'; u uuid; h uuid; g uuid;
  j jsonb; i int; out text[] := '{}'; st text; aid bigint; city bigint; sid text; wid bigint; sg bigint; fid bigint; t0 bigint; nm text; n int;
  heroes text[] := array['Zqmonarch', 'Zqvassal', 'Zqtakera', 'Zqtakerb', 'Zqtakerc', 'Zqwanderer'];
begin
  perform set_config('tv.rng_pg', '1', true);
  update public.combat_tune set val = 0 where key in ('quiet_from', 'quiet_to');
  -- 8 joined lands held by no guild.
  select array_agg(id) into lands from (select 'cl_mistvia' id) x;
  for i in 1..60 loop
    exit when cardinality(lands) >= 8;
    select r.id into st from public.regions r
      where r.contestable and r.open and r.owner_kind is distinct from 'guild' and not (r.id = any (lands))
        and exists (select 1 from public.region_roads rr where rr.kind = 'road' and ((rr.a = r.id and rr.b = any (lands)) or (rr.b = r.id and rr.a = any (lands))))
      order by r.id limit 1;
    lands := lands || st;
  end loop;
  select jsonb_object_agg(id, side) into olds from public.regions where id = any (lands);

  insert into public.guilds (name, tag, side, independent, treasury, glory) values ('Zq Crown Seekers', 'ZQCS', null, true, 500000, 300) returning id into g; gs := gs || g;
  insert into public.guilds (name, tag, side, independent, treasury) values ('Zq Loyal Banner', 'ZQLB', null, true, 100000) returning id into g; gs := gs || g;
  insert into public.guilds (name, tag, side, independent, treasury) values ('Zq Crown Takers', 'ZQCT', 'kaldmark', false, 500000) returning id into g; gs := gs || g;
  for i in 1..6 loop
    insert into auth.users (id) values (gen_random_uuid()) returning id into u;
    j := pg_temp.as_hero(u, format('select to_jsonb(public.create_character(p_name => %L, p_class => null))', heroes[i]));
    if j ? 'err' then raise exception 'create_character: %', j; end if;
    h := (j #>> '{}')::uuid;
    us := us || u; hs := hs || h;
    if i <= 5 then
      insert into public.guild_members (guild_id, character_id, rank) values (gs[least(i, 3)], h, case when i <= 3 then 'leader' else 'member' end);
    end if;
    update public.characters set level = 60, gold = 200000, seen_at = now(), action = null, side = case when i between 3 and 6 then 'kaldmark' else 'ashcross' end,
      side_since = null, location = 'skarnhold' where id = h;
  end loop;
  insert into public.guild_upgrades (guild_id, upgrade) values (gs[1], 'royal_charter');
  insert into public.alliances (name, founder, ends_at) values ('Zq League', gs[1], now() + interval '7 days') returning id into aid;
  insert into public.alliance_members (alliance_id, guild_id) values (aid, gs[1]), (aid, gs[2]);
  for i in 1..8 loop
    update public.regions set owner_kind = 'guild', owner_ref = gs[case when i <= 5 then 1 else 2 end]::text,
      owner_name = case when i <= 5 then 'Zq Crown Seekers' else 'Zq Loyal Banner' end, owner_since = now() - interval '5 days' where id = lands[i];
  end loop;
  insert into public.settlements (region, guild_id, type, name, x, y) select r.id, gs[1], 'city', 'Zq Seat', r.x + 0.2, r.y from public.regions r where r.id = lands[1] returning id into city;
  perform public.guild_res_add(gs[1], resource_id, qty) from public.kingdom_regalia;

  -- 1. The ally pledges, the leader proclaims, day 7 comes.
  j := pg_temp.as_hero(us[1], format('select public.kingdom_proclaim(%L, %s, %L)', 'Zqland', city, 'forge'));
  out := out || ('proclaim with 5 own lands: ' || coalesce(j ->> 'err', 'ALLOWED (bad)'));
  j := pg_temp.as_hero(us[2], format('select public.kingdom_pledge(%L)', gs[1]));
  if j ? 'err' then raise exception 'pledge: %', j; end if;
  j := pg_temp.as_hero(us[1], format('select public.kingdom_proclaim(%L, %s, %L)', 'Zqland', city, 'forge'));
  if j ? 'err' then raise exception 'proclaim: %', j; end if;
  update public.kingdom_foundings set ends_at = now() - interval '1 second' where guild_id = gs[1];
  perform public.war_settle();
  select side into sid from public.guilds where id = gs[1];
  out := out || format('crowned %s, vassal side %s, crown lands %s, vassal hero %s', sid, (select side from public.guilds where id = gs[2]),
                       public.crown_size(sid), (select side from public.characters where id = hs[2]));

  -- 2. A hero of Kaldmark joins; the war board and Royal Court are in the capital.
  j := pg_temp.as_hero(us[6], format('select to_jsonb(public.change_side(%L)::text)', sid));
  out := out || ('wanderer joins: ' || coalesce(j ->> 'err', (select side from public.characters where id = hs[6])));
  select zone into capz from public.settlements where id = city;
  update public.characters set location = capz where id = hs[6];
  j := pg_temp.as_hero(us[6], 'select public.war_board()');
  out := out || format('at capital %s, courts %s', j ->> 'at_capital', (select count(*) from public.city_spots where kind = 'court' and npc = sid));

  -- 3. Treasury and upkeep.
  j := pg_temp.as_hero(us[6], 'select public.kingdom_deposit(4500)');
  j := pg_temp.as_hero(us[1], 'select public.kingdom_tax(10)');
  update public.crowns set upkeep_at = now() where side_id = sid;
  perform public.war_settle();
  out := out || format('treasury after a day %s, tax %s', (select treasury from public.crowns where side_id = sid), (select tax from public.crowns where side_id = sid));
  for i in 1..3 loop update public.crowns set upkeep_at = now() where side_id = sid; perform public.war_settle(); end loop;
  out := out || format('3 unpaid days: lands %s', public.crown_size(sid));

  -- 4. Fronts.
  update public.crowns set fronts_at = now() where side_id = sid;
  perform public.war_settle();
  out := out || ('fronts: ' || coalesce((select string_agg(name, ', ') from public.war_fronts where a = sid), 'none'));

  -- 5. The War of the crown.
  st := format('select to_jsonb(public.war_declare(p_guild => %L, p_claims => array[%L], p_hours => 3))', gs[1], lands[1]);
  j := pg_temp.as_hero(us[3], st);
  out := out || ('claim at 7 lands: ' || coalesce(j ->> 'err', 'ALLOWED (bad)'));
  for i in 1..3 loop update public.crowns set upkeep_at = now() where side_id = sid; perform public.war_settle(); end loop;
  j := pg_temp.as_hero(us[3], st);
  if j ? 'err' then raise exception 'war_declare at % lands: %', public.crown_size(sid), j; end if;
  wid := (j #>> '{}')::bigint;
  update public.guild_wars set opens_at = now() - interval '1 second' where id = wid;
  perform public.war_settle();
  select x.id into z from public.zones x where x.region = lands[1] and x.settlement is null and not x.city order by x.id limit 1;
  update public.characters set location = z, action = null, seen_at = now() where id = any (hs);
  j := pg_temp.as_hero(us[3], format('select to_jsonb(public.siege_declare(p_region => %L))', lands[1]));
  if j ? 'err' then raise exception 'siege_declare: %', j; end if;
  sg := (j #>> '{}')::bigint;
  out := out || format('siege of the capital at %s lands: battle in %s min, crown soldiers %s, walls %s', public.crown_size(sid),
    (select round(extract(epoch from ends_at - now()) / 60) from public.sieges where id = sg), (select crown_soldiers from public.sieges where id = sg),
    (select garrison_max from public.sieges where id = sg));
  -- The attackers are made strong enough to win: this checks the way there, not the balance.
  update public.sieges set ends_at = now() - interval '1 second', crown_soldiers = 1, garrison_hp = 1 where id = sg;
  perform public.siege_tick();
  select id into fid from public.pvp_fights where siege_id = sg order by id desc limit 1;
  if fid is null then raise exception 'no battle: %', (select to_jsonb(s) from public.sieges s where id = sg); end if;
  select string_agg(x ->> 'side' || ':' || coalesce(x ->> 'name', '?'), ', ') into st from public.pvp_fights p, jsonb_array_elements(p.state -> 'f') x where p.id = fid;
  out := out || ('field ' || st);
  update public.pvp_fights p set state = jsonb_set(state, '{f}', (select jsonb_agg(case when x ->> 'side' = 'b' then x || '{"hp": 1}' else x end order by o)
    from jsonb_array_elements(p.state -> 'f') with ordinality e(x, o))) where id = fid;
  for i in 1..1500 loop
    exit when (select status from public.pvp_fights where id = fid) is distinct from 'active';
    update public.pvp_fights set turn_ends_at = now() - interval '1 second' where id = fid;
    perform public.pvp_settle(fid);
  end loop;
  out := out || format('battle %s, siege %s', (select status from public.pvp_fights where id = fid), (select status from public.sieges where id = sg));
  update public.crowns set treasury = 1234 where side_id = sid;
  select treasury into t0 from public.guilds where id = gs[3];
  perform public.war_settle();
  select count(*) into n from public.regions r where r.id = any (lands) and r.side is distinct from (olds ->> r.id);
  out := out || format('kingdom %s; city of %s; treasury +%s; glory %s; royal guild %s independent %s; wanderer %s; lands with a wrong side %s; fronts left %s',
    (select kind from public.sides where id = sid), (select x.name from public.settlements s join public.guilds x on x.id = s.guild_id where s.id = city),
    (select treasury from public.guilds where id = gs[3]) - t0, (select glory from public.guilds where id = gs[3]),
    (select side from public.guilds where id = gs[1]), (select independent from public.guilds where id = gs[1]),
    (select side from public.characters where id = hs[6]), n, (select count(*) from public.war_fronts where a = sid));
  update public.characters set location = 'skarnhold', gold = 0, action = null where id = hs[6];
  j := pg_temp.as_hero(us[6], 'select to_jsonb(public.change_side(''varnholt'')::text)');
  out := out || ('free move: ' || coalesce(j ->> 'err', (select side from public.characters where id = hs[6])));
  raise exception 'KINGDOMTEST %', array_to_string(out, E' || ');
end $$;
