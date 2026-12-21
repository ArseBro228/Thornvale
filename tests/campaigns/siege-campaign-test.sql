-- Full siege campaign on the test server, rolled back at the end (the result comes back as the error text).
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
  land text := 'lisle_fens';
  z text; ga uuid; gd uuid; u uuid; h uuid; j jsonb; wid bigint; sid bigint; fid bigint;
  ua uuid[] := '{}'; ha uuid[] := '{}'; ud uuid[] := '{}'; hd uuid[] := '{}';
  t0 bigint; t1 bigint; i int; out text[] := '{}'; st text; stamp0 text; stamp1 text; nm text;
begin
  perform set_config('tv.rng_pg', '1', true);
  select id into z from public.zones where region = land and not city and settlement is null order by id limit 1;
  delete from public.sieges where region = land;
  insert into public.guilds (name, tag, side, independent, treasury) values ('Zq Sun Lances', 'ZQSL', 'valdremar', false, 100000) returning id into ga;
  insert into public.guilds (name, tag, side, independent, treasury) values ('Zq Frost Hold', 'ZQFH', 'kaldmark', false, 100000) returning id into gd;
  for i in 1..5 loop
    insert into auth.users (id) values (gen_random_uuid()) returning id into u;
    nm := case when i <= 3 then 'Zqlance' else 'Zqfrost' end || chr(96 + i);
    j := pg_temp.as_hero(u, format('select to_jsonb(public.create_character(p_name => %L, p_class => null))', nm));
    if j ? 'err' then raise exception 'create_character: %', j; end if;
    h := (j #>> '{}')::uuid;
    insert into public.guild_members (guild_id, character_id, rank)
      values (case when i <= 3 then ga else gd end, h, case when i in (1, 4) then 'leader' else 'member' end);
    update public.characters set level = 40, gold = 100000, seen_at = now(), location = z, action = null, action_ends_at = null,
      discovered = array(select distinct unnest(discovered || array[z])) where id = h;
    if i <= 3 then ua := ua || u; ha := ha || h; else ud := ud || u; hd := hd || h; end if;
  end loop;
  update public.regions set owner_kind = 'guild', owner_ref = gd::text, owner_name = 'Zq Frost Hold', owner_since = now() - interval '5 days' where id = land;
  out := out || ('heroes 3 v 2 at ' || z);

  -- 1. Declare war: 3 h mobilisation, one claim.
  j := pg_temp.as_hero(ua[1], format('select to_jsonb(public.war_quote(p_guild => %L))', gd));
  out := out || ('quote base ' || (j ->> 'base') || ', blocked ' || coalesce(j ->> 'blocked', 'no'));
  select treasury into t0 from public.guilds where id = ga;
  j := pg_temp.as_hero(ua[1], format('select to_jsonb(public.war_declare(p_guild => %L, p_claims => array[%L], p_hours => 3))', gd, land));
  if j ? 'err' then raise exception 'war_declare: %', j; end if;
  wid := (j #>> '{}')::bigint;
  select treasury into t1 from public.guilds where id = ga;
  out := out || format('war %s declared, cost %s, relation %s', wid, t0 - t1, public.guild_relation(ga, gd));
  stamp0 := public.war_stamp(hd[1])::text;
  j := pg_temp.as_hero(ud[1], 'select to_jsonb(public.war_state())');
  out := out || format('defender sees status %s, opens in %s min', j #>> '{wars,0,status}',
                       round(extract(epoch from ((j #>> '{wars,0,opens_at}')::timestamptz - now())) / 60));

  -- 2. Siege during mobilisation is refused.
  j := pg_temp.as_hero(ua[1], format('select to_jsonb(public.siege_declare(p_region => %L))', land));
  out := out || ('siege while mobilising: ' || coalesce(j ->> 'err', 'ALLOWED (bad)'));

  -- 3. Mobilisation ends.
  update public.guild_wars set opens_at = now() - interval '1 second' where id = wid;
  perform public.war_settle();
  out := out || ('after settle: ' || (select status from public.guild_wars where id = wid));

  -- 4. Siege: 30 min notice.
  j := pg_temp.as_hero(ua[1], format('select to_jsonb(public.siege_declare(p_region => %L))', land));
  if j ? 'err' then raise exception 'siege_declare: %', j; end if;
  select id into sid from public.sieges where region = land order by id desc limit 1;
  out := out || format('siege %s, battle in %s min', sid, (select round(extract(epoch from ends_at - now()) / 60) from public.sieges where id = sid));
  stamp1 := public.war_stamp(hd[1])::text;
  out := out || ('war badge stamp changed: ' || (stamp0 is distinct from stamp1));
  j := pg_temp.as_hero(ud[1], 'select to_jsonb(public.war_state())');
  out := out || ('defender war_state sieges: ' || jsonb_array_length(coalesce(j -> 'sieges', '[]')));

  -- 5. Defender hires crown soldiers.
  select treasury into t0 from public.guilds where id = gd;
  j := pg_temp.as_hero(ud[1], format('select to_jsonb(public.siege_crown_hire(p_siege => %s, p_soldiers => 10))', sid));
  if j ? 'err' then raise exception 'crown hire: %', j; end if;
  select treasury into t1 from public.guilds where id = gd;
  out := out || format('crown soldiers 10 hired for %s', t0 - t1);

  -- 6. Battle at minute 30.
  update public.sieges set ends_at = now() - interval '1 second' where id = sid;
  perform public.siege_tick();
  select id into fid from public.pvp_fights where siege_id = sid order by id desc limit 1;
  if fid is null then raise exception 'no battle began: %', (select to_jsonb(s) from public.sieges s where id = sid); end if;
  select format('battle %s: %s fighters (%s), underdog %s', fid, jsonb_array_length(state -> 'f'),
                (select string_agg(x ->> 'side' || ':' || coalesce(x ->> 'name', '?'), ', ') from jsonb_array_elements(state -> 'f') x),
                coalesce(state ->> 'ud', '0'))
    into st from public.pvp_fights where id = fid;
  out := out || st;

  -- 7. A late defender arrives (joins at round 11).
  insert into auth.users (id) values (gen_random_uuid()) returning id into u;
  j := pg_temp.as_hero(u, 'select to_jsonb(public.create_character(p_name => ''Zqfrostlate'', p_class => null))');
  h := (j #>> '{}')::uuid;
  insert into public.guild_members (guild_id, character_id, rank) values (gd, h, 'member');
  update public.characters set level = 40, seen_at = now(), location = z, action = null where id = h;

  -- 8. Play the battle out: every turn left to run out.
  for i in 1..3000 loop
    exit when (select status from public.pvp_fights where id = fid) is distinct from 'active';
    update public.pvp_fights set turn_ends_at = now() - interval '1 second' where id = fid;
    perform public.pvp_settle(fid);
  end loop;
  select format('battle over after %s settles: status %s, round %s, fighters %s, late hero on field %s, winner %s',
                i, status, state ->> 'round', jsonb_array_length(state -> 'f'),
                exists (select 1 from jsonb_array_elements(state -> 'f') x where x ->> 'id' = h::text), coalesce(winner::text, '-'))
    into st from public.pvp_fights where id = fid;
  out := out || st;
  select format('siege status %s; land owner %s; score a %s d %s; events %s; crown front pending %s',
                (select status from public.sieges where id = sid),
                (select owner_name from public.regions where id = land),
                w.score_a, w.score_d,
                (select string_agg(kind || '+' || pts, ' ') from public.war_events e where e.war_id = wid),
                (select string_agg(id || '=' || pending, ' ') from public.war_fronts where id like '%war' and pending <> 0))
    into st from public.guild_wars w where w.id = wid;
  out := out || st;

  -- 9. Peace by offer with terms; the other side accepts.
  select treasury into t0 from public.guilds where id = gd;
  j := pg_temp.as_hero(ua[1], format('select to_jsonb(public.war_peace(p_war => %s, p_terms => %L::jsonb))', wid, '{"gold": 1000, "payer": "d"}'));
  out := out || ('peace offered: ' || j::text);
  out := out || ('relation still ' || public.guild_relation(ga, gd));
  j := pg_temp.as_hero(ud[1], format('select to_jsonb(public.war_peace_answer(p_war => %s, p_accept => true))', wid));
  select treasury into t1 from public.guilds where id = gd;
  out := out || format('accepted: %s; relation %s; defender paid %s; glory a %s d %s; stars a %s',
                       j::text, public.guild_relation(ga, gd), t0 - t1,
                       (select glory from public.guilds where id = ga), (select glory from public.guilds where id = gd),
                       public.guild_stars((select glory from public.guilds where id = ga)));
  raise exception 'SIEGETEST %', array_to_string(out, E' || ');
end $$;
