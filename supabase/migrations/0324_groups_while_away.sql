-- A Group Auto-Battle whose heroes are all away.
--
-- Every fight of a group was fought blow by blow in the job of the minute, for up to twelve hours after the last of its players had left. A hero alone has
-- something better since v0.22.19: after enough real fights auto_ff() works the next ones out from them. Here it is for groups.
--
--   1. While one of the heroes is at the game nothing changes: every fight is fought when it is due, for everybody to see.
--   2. When all have been away for five minutes, the job of the minute looks at the group only now and then (party_autos.look_at). Each look fights one fight for
--      real and works out the others since the last look from the latest real ones (party_auto_ff), in one transaction. Whoever comes back finds everything settled
--      with the first request. Fights that nobody can have seen, because the server stood still, are worked out the same way.
--   3. What a block of worked-out fights gives is written by one function, for a hero alone and for a hero of a group: auto_ff_book().
--   4. Whoever stops, leaves or is called away has the fights up to that moment first.
--   5. A card of an augur that is played on an ally leaves the hand once.
--
-- It runs in one transaction and may be run again. Runs that are going on go on: look_at is empty for them, so the job looks at them at once.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

alter table public.party_autos add column if not exists look_at timestamptz, add column if not exists known boolean not null default false;
comment on column public.party_autos.look_at is 'when the job of the minute looks again at a group whose heroes are all away';
comment on column public.party_autos.known is 'the latest real fights show how the next ones go: they may be worked out without another real one first';
insert into public.combat_tune (key, val, note) values
  ('group_look_mins', 12, 'Group Auto-Battle: minutes between two looks at a group whose heroes are all away'),
  ('group_min_sample', 3, 'Group Auto-Battle: real fights under the same circumstances before others are worked out from them') on conflict (key) do nothing;

-- ------------------------------------------------------------------------------------------------
-- 1. What a real fight leaves in the sample
-- ------------------------------------------------------------------------------------------------

-- The part of a won fight's XP that was paid for the rest of the pack. Size and rarity raise the pay of the monster that was attacked, not this.
create or replace function public.battle_pack_xp(b public.battles) returns integer
language plpgsql stable security definer set search_path to 'public' as $function$
declare p numeric := coalesce((b.m_state ->> 'pack_xp')::numeric, 0);
begin
  if p <= 0 or b.status <> 'won' then return null; end if;
  return round(b.xp * p / ((b.monster_level * 12 + 6) * public.reward_mult(b.kind) * public.dungeon_mult(b.monster_id) * case when b.m_state ? 'gi' then public.ct('giant_pay') else 1 end
                           * case when coalesce((b.m_state ->> 'phase')::int, 1) >= 2 then 1.5 else 1 end * coalesce((b.variant ->> 'pay')::numeric, 1) + p))::int;
end $function$;

-- What a fight writes into the oath book of an oathsworn: {oath: {k: kept in a fight that was won, s, b: as the fight counted them}}.
create or replace function public.oath_deed_of(b public.battles) returns jsonb
language plpgsql stable set search_path to 'public' as $function$
declare cm jsonb := public.b_cm(b);
begin
  if b.hero ->> 'class' is distinct from 'oathsworn' or cm is null or not cm ? 'kn' then return null; end if;
  return (select jsonb_object_agg(q.id, q.v) from (
    select x.id, jsonb_strip_nulls(jsonb_build_object('k', sum(x.k), 's', sum(x.s), 'b', sum(x.b))) v
      from (select o.id, 1 k, null::int s, null::int b from jsonb_array_elements_text(case when b.status = 'won' then coalesce(cm -> 'o', '[]') else '[]' end) o(id)
            union all
            select e.key, null, (e.value ->> 0)::int, (e.value ->> 1)::int from jsonb_each(coalesce(cm -> 'bk', '{}')) e) x
     group by x.id) q);
end $function$;
create or replace function public.oath_book_add(cid uuid, d jsonb) returns void
language plpgsql security definer set search_path to 'public' as $function$
declare b0 jsonb; bk jsonb; x record;
begin
  if cid is null or d is null or d = '{}'::jsonb then return; end if;
  select oath_book into b0 from public.characters where id = cid;
  bk := coalesce(b0, '{}'::jsonb) || (
    select jsonb_object_agg(e.key, coalesce(b0 -> e.key, '{}'::jsonb) || (select coalesce(jsonb_object_agg(n.key, coalesce((b0 -> e.key ->> n.key)::int, 0) + n.value::int), '{}'::jsonb) from jsonb_each_text(e.value) n))
      from jsonb_each(d) e);
  if bk is not distinct from b0 then return; end if;
  update public.characters set oath_book = bk where id = cid;
  for x in select o.id, o.name from public.oaths o where d ? o.id and public.oath_stars(bk, o.id) > public.oath_stars(b0, o.id) loop
    perform public.write_log(cid, 'level', format('Your oath %s has %s of 3 stars in the oath book now.', x.name, public.oath_stars(bk, x.id)));
  end loop;
end $function$;
create or replace function public.oath_deed(b public.battles) returns void
language plpgsql security definer set search_path to 'public' as $function$
begin
  perform public.oath_book_add(b.character_id, public.oath_deed_of(b));   /* v0324: the same for fights that are worked out */
end $function$;
revoke all on function public.battle_pack_xp(public.battles), public.oath_deed_of(public.battles), public.oath_book_add(uuid, jsonb), public.oath_deed(public.battles) from public, anon, authenticated;

-- The fights of a group: where it hunts, its share, and what auto_ff() does not need.
--   f = the fight they shared, lv = the hero's level in it, d = how long it lasted, ms and mp = the mana before and after it, px = the pack's part of the XP, sg = what a thief ran away with; ob = the oath book
-- A level more changes next to nothing in a fight, and what it changes in the pay is known (party_auto_ff): in a group, where somebody rises every quarter of an hour,
-- it does not start the sample over. The rule of the five per cent on the stat sheet does when it adds up. The same for a companion's level, in steps of three.
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)', $a$sig := md5(concat_ws('|', b.hero ->> 'level',$a$, $b$sig := md5(concat_ws('|', case when b.group_id is null then b.hero ->> 'level' end,$b$);
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)', $a$where mo.id = (select ch.auto_monster from public.characters ch where ch.id = cid)$a$, $b$where mo.id = coalesce((select ch.auto_monster from public.characters ch where ch.id = cid), b.monster_id)$b$);
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)', $a$cc.rarity || ':' || cc.level || ':'$a$, $b$cc.rarity || ':' || case when b.group_id is null then cc.level else cc.level / 3 end || ':'$b$);
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)', $a$           public.reward_mult(b.kind) * public.dungeon_mult(b.monster_id)
$a$, $b$           public.reward_mult(b.kind) * public.dungeon_mult(b.monster_id) * case when b.m_state ? 'gi' then public.ct('giant_pay') else 1 end   /* v0324 */
$b$);
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)', $a$where ch.id = cid)), b.monster_level)) end,  /* v0270 */$a$, $b$where ch.id = cid)), b.monster_level) * coalesce(b.gold_share, 1)) end,  /* v0270, v0324 */$b$);
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)', $a$    'um', nullif(coalesce((b.hero -> 'used' ->> 'mana')::int, 0), 0),
$a$, $b$    'um', nullif(coalesce((b.hero -> 'used' ->> 'mana')::int, 0), 0),
    'ob', public.oath_deed_of(b),   /* v0324 */
    'f', b.group_id, 'lv', case when b.group_id is not null then (b.hero ->> 'level')::int end, 'd', case when b.group_id is not null then round(extract(epoch from b.ended_at - b.started_at)::numeric, 1) end,
    'ms', case when b.group_id is not null then (b.h_state ->> 'ms')::int end, 'mp', case when b.group_id is not null then greatest(0, least(coalesce(b.max_mana, 0), coalesce(b.mana, 0) + coalesce((b.h_state ->> 'reserve')::int, 0))) end,
    'px', case when b.group_id is not null then public.battle_pack_xp(b) end, 'sg', case when b.group_id is not null and b.status <> 'won' then nullif((b.m_state ->> 'stolen')::bigint, 0) end,
$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. What worked-out fights give
-- ------------------------------------------------------------------------------------------------

-- The wins against one monster. For a hero of a group: the chance of gear as group_farm_mult() has it, everything else that is found and learned as party_share() has it.
-- Giants and the dark leave more, as in a real fight.
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', $a$  bag_cap int; bag_now int; lmult numeric;
$a$, $b$  bag_cap int; bag_now int; lmult numeric; gn int := 1; share numeric := 1; tries int;   /* v0324 */
$b$);
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', $a$  mt := public.foe_tier(m.id, m.level);
$a$, $b$  mt := public.foe_tier(m.id, m.level);
  if c.group_auto is not null then   /* v0324 */
    select count(*) into gn from public.characters x where x.group_auto = c.group_auto;
    share := public.party_share(gn);
  end if;
$b$);
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', $a$public.dungeon_mult(mid) * public.drop_gap(c.level, m.level);$a$, $b$public.dungeon_mult(mid) * public.drop_gap(c.level, m.level) * case when gn > 1 then public.group_farm_mult(gn) else 1 end;$b$);
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', $a$perform public.prof_gain(cid, pr, 2 * public.tier_xp(mt) * n);$a$, $b$perform public.prof_gain(cid, pr, greatest(1, round(2 * public.tier_xp(mt) * share))::int * n);$b$);
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', $a$perform public.prof_gain(cid, pr, public.tier_xp(mt) * n);$a$, $b$perform public.prof_gain(cid, pr, greatest(1, round(public.tier_xp(mt) * share))::int * n);$b$);
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', $a$perform public.prof_gain(cid, 'unarmed', 2 * public.tier_xp(mt) * n);$a$, $b$perform public.prof_gain(cid, 'unarmed', greatest(1, round(2 * public.tier_xp(mt) * share))::int * n);$b$);
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', $a$    n1 := public.binom(n, 0.30 + 0.002 * sk);
    n2 := public.binom(n - n1, 0.25);
$a$, $b$    tries := case when share < 1 then public.binom(n, share) else n end;
    n1 := public.binom(tries, 0.30 + 0.002 * sk);
    n2 := public.binom(tries - n1, 0.25);
$b$);
select pg_temp.patch('public.auto_ff_wins(uuid, bigint, text, integer, numeric)', $a$  perform public.spoils_take(cid, mid, m.dmg_type, mt, m.kind, n);
$a$, $b$  tries := public.dark_tries(n * case when public.m_state_new(m) ? 'gi' then 3 else 1 end, mid, public.play_now());
  if share < 1 then tries := floor(tries * share + public.rnd()); end if;
  perform public.spoils_take(cid, mid, m.dmg_type, mt, m.kind, tries);
$b$);

-- Everything that a block of worked-out fights leaves with a hero except where and how the hero stands afterwards: wins with all they give, records, deeds, companions, gold, wear, what was
-- used up, XP and the session. p_sample, p_ctx = the real fights they were drawn from (auto_sample_add); idx = which of them, one by one; pays, loots = the size and rarity rolled for each;
-- uh, um, ar = healing, mana and arrows used; p_worn = the points each piece loses ({inventory id: points}), for a caller that had to know them before; otherwise they are rolled here.
create or replace function public.auto_ff_book(cid uuid, sid bigint, p_sample jsonb, p_ctx jsonb, t timestamptz, idx int[], pays numeric[], loots numeric[], xp_sum bigint, uh int, um int, ar int, p_worn jsonb default null,
  out n_won int, out n_fled int, out n_amb int, out gold_sum bigint, out levels int)
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare c public.characters; r record; w record; n int := cardinality(idx); share numeric := 1; k int; got int; need int;
begin
  n_won := 0; n_fled := 0; n_amb := 0; gold_sum := 0; levels := 0;
  if uh > 0 then update public.character_consumables set qty = greatest(0, qty - uh) where character_id = cid and consumable_id = p_ctx ->> 'belt'; end if;
  if um > 0 then update public.character_consumables set qty = greatest(0, qty - um) where character_id = cid and consumable_id = p_ctx ->> 'potion'; end if;
  if ar > 0 then update public.character_arrows set qty = greatest(0, qty - ar) where character_id = cid and item_id = p_ctx ->> 'arrow'; end if;
  if n = 0 then return; end if;
  select * into c from public.characters where id = cid;
  if c.group_auto is not null then share := public.party_share((select count(*)::int from public.characters x where x.group_auto = c.group_auto)); end if;

  for r in
    select x.f ->> 'm' as m, count(*)::int as n,
           (count(*) filter (where x.f ->> 'st' = 'won'))::int as won,
           (count(*) filter (where x.f ->> 'st' = 'fled'))::int as fled,
           (count(*) filter (where (x.f ->> 'amb')::boolean))::int as amb,
           -- gold is rolled anew for every won fight, the way battle_conclude rolls it
           coalesce(sum(case when x.f ->> 'st' = 'won' then
             round((public.kill_coins((x.f -> 'g' ->> 0)::int) /* v0364 */
                    * (x.f -> 'g' ->> 1)::numeric * u.pay + (x.f -> 'g' ->> 2)::numeric) * (x.f -> 'g' ->> 3)::numeric) end), 0)::bigint as gold,
           coalesce(sum((x.f ->> 'dd')::bigint), 0) as dd, coalesce(sum((x.f ->> 'dt')::bigint), 0) as dt,
           coalesce(sum((x.f ->> 'cr')::bigint), 0) as cr, coalesce(max((x.f ->> 'bh')::int), 0) as bh,
           coalesce(avg(u.loot) filter (where x.f ->> 'st' = 'won'), 1) as loot
      from unnest(idx, pays, loots) u(i, pay, loot) cross join lateral (select p_sample -> u.i as f) x
     group by 1
  loop
    n_won := n_won + r.won; n_fled := n_fled + r.fled; n_amb := n_amb + r.amb; gold_sum := gold_sum + r.gold;
    perform public.auto_ff_wins(cid, sid, r.m, r.won, (1 + coalesce((p_ctx ->> 'loot_pct')::numeric, 0)) * r.loot - 1);
    perform set_config('tv.auto_session', sid::text || ':' || cid::text, true);   -- the session's list has these too
    k := case when share < 1 then floor(r.won * share + public.rnd())::int else r.won end;
    perform public.oath_drop_many(cid, r.m, k);   /* v02226 */
    perform public.charter_drop_many(cid, r.m, k);   /* v0252 */
    perform set_config('tv.auto_session', '', true);
    insert into public.monster_records as mr (character_id, monster_id, fights, kills, deaths, fled, dmg_dealt, dmg_taken, crits, best_hit, last_win_at)
    values (cid, r.m, r.n, r.won, 0, r.fled, r.dd, r.dt, least(r.cr, 2000000000)::int, r.bh, case when r.won > 0 then now() end)
    on conflict (character_id, monster_id) do update set
      fights = mr.fights + excluded.fights, kills = mr.kills + excluded.kills, fled = mr.fled + excluded.fled,
      dmg_dealt = mr.dmg_dealt + excluded.dmg_dealt, dmg_taken = mr.dmg_taken + excluded.dmg_taken,
      crits = least(2000000000, mr.crits::bigint + excluded.crits)::int, best_hit = greatest(mr.best_hit, excluded.best_hit),
      last_win_at = coalesce(excluded.last_win_at, mr.last_win_at)
    returning mr.kills into got;
    need := (select public.auto_unlock_kills(mo.id) from public.monsters mo where mo.id = r.m and mo.kind = 'normal');
    if got >= need and got - r.won < need then perform public.write_log(cid, 'level', format('Auto-combat unlocked against the %s.', (select mo.name from public.monsters mo where mo.id = r.m))); end if;
  end loop;

  -- v0361: the deeds of these fights, as the sample had them
  perform public.deeds_add(cid, jsonb_build_object('wins', n_won)
    || case when n_won > 0 and public.hero_night(cid, t) then jsonb_build_object('night', n_won) else '{}'::jsonb end
    || (select coalesce(jsonb_object_agg(q.k, q.n), '{}'::jsonb)
          from (select e.key as k, sum(e.value::bigint) as n
                  from unnest(idx) u(i) cross join lateral jsonb_each_text(coalesce(p_sample -> u.i -> 'dl', '{}'::jsonb)) e
                 group by 1) q));
  if c.class = 'oathsworn' then
    perform public.oath_book_add(cid, (select jsonb_object_agg(q.id, q.v) from (
      select x.id, jsonb_object_agg(x.k, x.n) v from (
        select e.key id, y.key k, sum(y.value::int) n from unnest(idx) u(i) cross join lateral jsonb_each(coalesce(p_sample -> u.i -> 'ob', '{}'::jsonb)) e cross join lateral jsonb_each_text(e.value) y group by 1, 2) x
       group by x.id) q));
  end if;

  -- Hired companions that came out of a won fight standing get the win.
  update public.character_companions cc set wins = cc.wins + q.n
    from (select (e.v)::bigint as id, count(*)::int as n
            from unnest(idx) u(i) cross join lateral jsonb_array_elements_text(coalesce(p_sample -> u.i -> 'cw', '[]'::jsonb)) e(v)
           group by 1) q
   where cc.id = q.id and cc.character_id = cid;
  -- v02226: companion XP, full for those that stood, half for those that fell.
  perform public.companion_give_xp(q.id, q.xp::bigint)
     from (select (e.v)::bigint as id, sum(coalesce((p_sample -> u.i ->> 'xp')::bigint, 0) / case when e.f then 1 else 2 end) as xp
             from unnest(idx) u(i)
             cross join lateral (select v, true as f from jsonb_array_elements_text(coalesce(p_sample -> u.i -> 'cw', '[]'::jsonb)) v
                                 union all
                                 select v, false from jsonb_array_elements_text(coalesce(p_sample -> u.i -> 'cf', '[]'::jsonb)) v) e
            group by 1) q
    where exists (select 1 from public.character_companions cc where cc.id = q.id and cc.character_id = cid);

  update public.characters set gold = least(2000000000, gold::bigint + gold_sum)::int, kills = kills + n_won where id = cid;
  -- v02229: packmates and helpers slain in the worked-out fights count too.
  perform public.kill_credit(cid, (select coalesce(jsonb_object_agg(kk.k, kk.n), '{}'::jsonb)
                                     from (select xe.key as k, sum(xe.value::int) as n
                                             from unnest(idx) u(i)
                                             cross join lateral jsonb_each_text(coalesce(p_sample -> u.i -> 'x', '{}'::jsonb)) xe
                                            group by 1) kk));

  -- Wear: every worn piece has its 10% chance per fight.
  for w in
    with wear as (
      select i.id, case when p_worn is null then (select count(*)::int from generate_series(1, n) g where public.rnd() < 0.10 + 0 * i.id) else coalesce((p_worn ->> i.id::text)::int, 0) end as lost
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

  if xp_sum > 0 then
    levels := public.give_xp(cid, least(xp_sum, 2000000000)::int);
    if levels > 0 and (c.level + levels) / 5 > c.level / 5 then
      perform public.system_chat(format('%s reached level %s!', c.name, (c.level + levels) / 5 * 5));
    end if;
  end if;
  update public.auto_sessions set fights = fights + n, won = won + n_won, fled = fled + n_fled,
         ambushes = ambushes + n_amb, xp = xp + xp_sum, gold = gold + gold_sum, est = est + n
   where id = sid;
end $function$;
revoke all on function public.auto_ff_book(uuid, bigint, jsonb, jsonb, timestamptz, int[], numeric[], numeric[], bigint, int, int, int, jsonb) from public, anon, authenticated;

-- auto_ff() keeps the drawing of the fights and hands the booking over. The part that moves is the one of 0321: had somebody changed it since, that change would belong into auto_ff_book().
do $do$
declare src text := pg_get_functiondef('public.auto_ff(uuid, timestamptz)'::regprocedure); a int; z int;
begin
  if position('auto_ff_book' in src) > 0 then return; end if;
  a := position('    for r in' || chr(10) || '      select x.f ->> ''m'' as m' in src);
  z := position('    -- The hero stands as after the last of these fights' in src);
  if a = 0 or z < a or md5(substr(src, a, z - a)) <> 'e3973da6a9c289172aa25c0353c613ac' then raise exception 'auto_ff is not the one of 0321: %', md5(substr(src, a, z - a)); end if;
  src := left(src, a - 1) || $new$    select * into r from public.auto_ff_book(cid, s.id, s.sample, s.sample_ctx, t, idx, pays, loots, xp_sum, uh, um, ar);   /* v0324 */
    n_won := r.n_won; n_fled := r.n_fled; n_amb := r.n_amb; gold_sum := r.gold_sum; levels := r.levels;
$new$ || substr(src, z);
  src := replace(src, $x$
    update public.auto_sessions set fights = fights + n, won = won + n_won, fled = fled + n_fled,
           ambushes = ambushes + n_amb, xp = xp + xp_sum, gold = gold + gold_sum, est = est + n
     where id = s.id;
$x$, '');
  execute replace(src, 'f jsonb; r record; w record;', 'f jsonb; r record;');
end $do$;

-- ------------------------------------------------------------------------------------------------
-- 3. The group
-- ------------------------------------------------------------------------------------------------

-- The fight a group has just fought, for the sample of everybody who was in it (p_mana = {hero: the mana before it}). What changes the next fights starts the sample over: who fights, how they fight,
-- whether there is something on the belts.
create or replace function public.party_auto_sample(rid bigint, t timestamptz, p_mana jsonb) returns void
language plpgsql security definer set search_path to 'public' as $function$
declare r public.party_autos; b public.battles; ids uuid[];
begin
  select * into r from public.party_autos where id = rid;
  select array_agg(x.character_id order by x.character_id) into ids from public.battles x where x.group_id = r.last_fight;
  for b in select x.* from public.battles x where x.group_id = r.last_fight order by x.character_id loop
    b.h_state := b.h_state || jsonb_build_object('ms', p_mana -> b.character_id::text);
    perform public.auto_sample_add(b.character_id, b, t, r.next_at, public.group_style(b.character_id) || jsonb_build_object('rest', r.rest_at, 'with', ids,
      'belt', (select jsonb_agg(k.consumable_id order by k.consumable_id) from public.character_consumables k
                where k.character_id = b.character_id and k.qty > 0 and k.consumable_id in (b.hero ->> 'belt_id', b.hero ->> 'potion_id'))));
  end loop;
end $function$;

-- Works out the next fights of a group from the latest ones that all its heroes remember (auto_sample_add) and settles them: from t on, for as long as fights are due before upto, one night, one
-- weather and one meal lasts. One draw is one fight for everybody: its length, who fell, what it cost. Mana goes on from fight to fight: a hero who spends more than comes back between two fights sinks for a
-- quarter of an hour before he needs his first tonic, and the few real fights would hardly show it. Size and rarity of the monster are rolled anew for each hero, as in a real fight, and so are gold and finds.
-- A block ends with a hero who fell (that defeat is a real row and costs what a defeat costs) or rose a level, and with whatever changes the fights after it: a broken piece, an empty belt or quiver,
-- the next night, weather or meal. A level more is known well enough for a while: one a hero, then a real fight has to come.
-- p_rest = somebody waits to stop or leave and there is no time for more real fights: one that all remember is enough, however much has changed since.
-- null = nothing worked out, the next fight has to be a real one; 'ok' = all that was due; 'go' = somebody fell or rose, the next block may follow at once; 'stop' = a real fight has to show what has changed.
drop function if exists public.party_auto_ff(public.party_autos, timestamptz, timestamptz);
create or replace function public.party_auto_ff(r public.party_autos, t timestamptz, upto timestamptz, p_rest boolean default false) returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  hs uuid[]; sid bigint[]; ctx jsonb[]; smp jsonb[]; lv int[]; need bigint[]; nh int; fs bigint[]; m int; win numeric; mean numeric; cap int;
  brews int[]; tonics int[]; tonic numeric[]; quiver int[]; mm numeric[]; mn numeric[]; dry numeric[]; ml numeric[]; ud int[]; full_in numeric := public.mana_regen_secs(); uh int[]; um int[]; ar int[]; xs bigint[]; piece bigint[]; worn_at int[]; crack int; luck boolean;
  idx int[] := '{}'; pays numeric[] := '{}'; loots numeric[] := '{}'; ix int[]; py numeric[]; lo numeric[];
  n int := 0; k int; wins int := 0; f jsonb; v jsonb; pay numeric; px numeric; ofs numeric := 0; last numeric := 0; halt boolean := false; rise boolean := false; beat boolean; fell int[] := '{}';
  broken int; edge timestamptz; ts timestamptz; te timestamptz; nx timestamptz; gid bigint; bk record; b public.battles; names text;
begin
  select array_agg(c.id order by c.id), array_agg(s.id order by c.id), array_agg(s.sample_ctx order by c.id), array_agg(c.level order by c.id),
         array_agg(case when c.level >= public.max_level() then 9000000000000 else public.xp_to_next(c.level) - c.xp end order by c.id)
    into hs, sid, ctx, lv, need
    from public.characters c join public.auto_sessions s on s.character_id = c.id and s.group_run = r.id and s.ended_at is null where c.group_auto = r.id;
  nh := cardinality(hs);
  if nh is distinct from (select count(*)::int from public.characters where group_auto = r.id) then return null; end if;
  select array_agg(q.f order by q.f) into fs from (
    select (x.e ->> 'f')::bigint f from public.auto_sessions s cross join lateral jsonb_array_elements(s.sample) x(e) where s.id = any (sid) and x.e ? 'f' group by 1 having count(*) = nh) q;
  m := coalesce(cardinality(fs), 0);
  if m = 0 or not p_rest and (m < public.ct('group_min_sample') or exists (select 1 from unnest(sid, lv) u(id, lv) join public.auto_sessions s on s.id = u.id where u.lv > (s.sample -> -1 ->> 'lv')::int + 1)) then return null; end if;
  -- Per hero the fights all remember, in one order, with the pay of the hero's level now (xp_gap).
  select array_agg(q.s order by q.o) into smp from (
    select u.o, jsonb_agg(case when g.x = 1 then x.e else x.e || jsonb_build_object('xp', round((x.e ->> 'xp')::numeric * g.x), 'px', round((x.e ->> 'px')::numeric * g.x),
                                                                                   'g', jsonb_set(x.e -> 'g', '{3}', to_jsonb((x.e -> 'g' ->> 3)::numeric * g.x))) end order by (x.e ->> 'f')::bigint) s
      from unnest(sid, lv) with ordinality u(id, lv, o) join public.auto_sessions s on s.id = u.id cross join lateral jsonb_array_elements(s.sample) x(e)
      cross join lateral (select coalesce(public.xp_gap(u.lv, (x.e -> 'g' ->> 0)::int) / nullif(public.xp_gap((x.e ->> 'lv')::int, (x.e -> 'g' ->> 0)::int), 0), 1) x) g
     where (x.e ->> 'f')::bigint = any (fs) group by u.o) q;

  edge := least(public.clime_until(r.zone_id, t), (select min(public.meal_edge(x.id, t)) from unnest(hs) x(id)));
  win := extract(epoch from least(upto, edge) - t);
  select avg((x.e ->> 'secs')::numeric) into mean from jsonb_array_elements(smp[1]) x(e);
  if win < 2 * mean then return null; end if;
  -- A small sample is trusted for a short block only: 9 fights after 3, 16 after 4. (Three are enough here: in a group something breaks or runs out much more often than alone, and a real fight costs more.)
  cap := least(public.auto_ff_max_block(), case when p_rest then 100 else m * m end, ceil(1.5 * win / mean)::int + 10);

  select array_agg(coalesce((select sum(q.qty) from public.character_consumables q where q.character_id = u.id and q.consumable_id = u.c ->> 'belt'), 0)::int order by u.o),
         array_agg(coalesce((select sum(q.qty) from public.character_consumables q where q.character_id = u.id and q.consumable_id = u.c ->> 'potion'), 0)::int order by u.o),
         array_agg(case when u.c ->> 'arrow' is not null then coalesce((select sum(q.qty) from public.character_arrows q where q.character_id = u.id and q.item_id = u.c ->> 'arrow'), 0)::int end order by u.o),
         array_agg((u.c -> 'core' ->> 'max_mana')::numeric order by u.o), array_agg(public.mana_at(u.id, t)::numeric order by u.o),
         array_agg(case when (public.group_style(u.id) ->> 'potions')::boolean is not false then   -- what one tonic gives; null = he drinks none, or has none
           (select nullif(round(k.mana_pct * (u.c -> 'core' ->> 'max_mana')::numeric), 0) from public.consumables k join public.character_consumables q on q.consumable_id = k.id and q.character_id = u.id and q.qty > 0 where k.id = u.c ->> 'potion' and k.mana_pct > 0) end order by u.o)
    into brews, tonics, quiver, mm, mn, tonic from unnest(hs, ctx) with ordinality u(id, c, o);
  uh := array_fill(0, array[nh]); um := uh; ar := uh; ud := uh; dry := mn; ml := mn; xs := array_fill(0::bigint, array[nh]);
  -- Wear is rolled first (10% per worn piece and fight): with the fight that breaks a piece the block ends.
  select coalesce(array_agg(x.id), '{}'), coalesce(array_agg(x.g), '{}'), min(x.g) filter (where x.k = x.durability) into piece, worn_at, crack
    from (select w.*, row_number() over (partition by w.id order by w.g) k
            from (select i.id, i.durability, g from public.inventory i cross join generate_series(1, cap) g
                   where i.character_id = any (hs) and i.equipped and i.durability > 0 and public.rnd() < 0.10 + 0 * (i.id + g) offset 0) w) x;
  luck := exists (select 1 from public.monsters x where x.id = r.monster_id and x.kind in ('normal', 'aggressive') and x.phase2 is null);

  while n < cap and ofs <= win and not (halt or rise) and cardinality(fell) = 0 and n is distinct from crack loop
    k := floor(public.rnd() * m)::int;
    for h in 1 .. nh loop   -- what a fight like this one uses up must be there; otherwise a real fight shows what running out is like
      f := smp[h] -> k;
      dry[h] := mn[h] + (f ->> 'mp')::int - (f ->> 'ms')::int - coalesce((f ->> 'um')::int * tonic[h], 0);   -- the mana after it without a tonic; below 30 % he drinks (party_auto_pick)
      ud[h] := case when dry[h] < 0.3 * mm[h] then coalesce(ceil((0.3 * mm[h] - dry[h]) / tonic[h]), 0) else 0 end;
      halt := halt or uh[h] + coalesce((f ->> 'uh')::int, 0) > greatest(brews[h], uh[h]) or um[h] + ud[h] > greatest(tonics[h], um[h])
              or (quiver[h] is not null and ar[h] + coalesce((f ->> 'hits')::int, 0) > quiver[h]);
    end loop;
    exit when halt;
    n := n + 1; idx := idx || k; last := ofs; ofs := ofs + (f ->> 'secs')::numeric; beat := false;
    for h in 1 .. nh loop
      f := smp[h] -> k; pay := 1; v := null;
      uh[h] := uh[h] + coalesce((f ->> 'uh')::int, 0); um[h] := um[h] + ud[h];
      ml[h] := least(mm[h], greatest(0, dry[h] + coalesce(ud[h] * tonic[h], 0))); mn[h] := least(mm[h], ml[h] + (f ->> 'secs')::numeric * mm[h] / full_in);
      if f ->> 'st' = 'won' then
        beat := true;
        if luck then v := public.mvar_roll((f -> 'g' ->> 0)::int); pay := (v ->> 'pay')::numeric; end if;
        px := coalesce((f ->> 'px')::numeric, 0);
        xs[h] := xs[h] + greatest(1, round(((f ->> 'xp')::numeric - px) * pay / coalesce((f ->> 'vp')::numeric, 1) + px))::int;
        rise := rise or xs[h] >= need[h];
      elsif f ->> 'st' = 'lost' then
        fell := fell || h;
      end if;
      if quiver[h] is not null and f ->> 'st' <> 'lost' then ar[h] := ar[h] + coalesce((f ->> 'hits')::int, 0); end if;
      pays := pays || pay; loots := loots || coalesce((v ->> 'loot')::numeric, 1);
    end loop;
    wins := wins + beat::int;
  end loop;
  if n = 0 then return null; end if;

  select count(*) into broken from public.inventory i where i.character_id = any (hs) and i.equipped and i.durability <= 0;
  ts := t + make_interval(secs => last); te := ts + make_interval(secs => coalesce((smp[1] -> idx[n] ->> 'd')::numeric, 0)); nx := t + make_interval(secs => ofs);
  if cardinality(fell) > 0 then perform public.play_at(hs, ts); end if;
  if cardinality(fell) = nh then   -- beaten: a fight of its own for the group to look at
    select string_agg(c.name, ', ' order by c.id = r.leader_id desc, c.name) into names from public.characters c where c.id = any (hs);
    insert into public.party_fights (party_id, monster_id, monster_name, monster_level, kind, monster_hp, monster_max_hp, m_dmg_type, m_res, m_state, status, zone_id, log, created_at, ended_at)
    select r.party_id, x.id, x.name, x.level, x.kind, public.group_hp(x, nh), public.group_hp(x, nh), x.dmg_type, x.resist, '{"ff": true}', 'lost', r.zone_id,
           jsonb_build_array(public.log_ev(1, 'info', 'l_group_auto_battle_face', jsonb_build_array(names, case when x.name like 'The %' then '' else 'a ' end, x.name, x.level),
                               format('Group Auto-Battle: %s face %s%s (lv %s).', names, case when x.name like 'The %' then '' else 'a ' end, x.name, x.level)),
                             public.log_ev(1, 'info', 'l_auto_ff_lost', '[]'::jsonb, 'This fight was not played out turn by turn: it went the way of one you lost not long ago.')), ts, te
      from public.monsters x where x.id = r.monster_id returning id into gid;
  end if;
  for h in 1 .. nh loop
    k := n - (h = any (fell))::int;   -- the fight a hero fell in is not one of the block
    select coalesce(array_agg(idx[g] order by g), '{}'), coalesce(array_agg(pays[(g - 1) * nh + h] order by g), '{}'), coalesce(array_agg(loots[(g - 1) * nh + h] order by g), '{}') into ix, py, lo from generate_series(1, k) g;
    select * into bk from public.auto_ff_book(hs[h], sid[h], smp[h], ctx[h], t, ix, py, lo, xs[h], uh[h], um[h], ar[h],
      (select coalesce(jsonb_object_agg(q.id, q.n), '{}'::jsonb) from (select x.id, count(*) n from unnest(piece, worn_at) x(id, g) where x.g <= k group by 1) q));
    f := smp[h] -> idx[n];
    if h = any (fell) then
      b := public.battle_new(hs[h], r.monster_id, 'auto', ts, false);
      if b.status = 'active' then
        b.status := 'lost'; b.hero_hp := 0; b.hits := coalesce((f ->> 'hits')::int, 0); b.crits := coalesce((f ->> 'cr')::int, 0); b.best_hit := coalesce((f ->> 'bh')::int, 0);
        b.dmg_dealt := coalesce((f ->> 'dd')::int, 0); b.dmg_taken := coalesce((f ->> 'dt')::int, 0);
        b.m_state := b.m_state || jsonb_strip_nulls(jsonb_build_object('slain', f -> 'x', 'stolen', f -> 'sg'));
        b.log := b.log || public.log_ev(b.turn, 'info', 'l_auto_ff_lost', '[]'::jsonb, 'This fight was not played out turn by turn: it went the way of one you lost not long ago.');
        b := public.battle_conclude(b);
      end if;
      update public.battles set started_at = ts, ended_at = te, group_id = gid where id = b.id;
      perform public.oath_book_add(hs[h], f -> 'ob');
      update public.auto_sessions set est = est + 1 where id = sid[h];
    end if;
    -- Everybody stands as after the last of these fights (a level-up has healed in full).
    update public.characters
       set hp = case when h = any (fell) or bk.levels > 0 then hp else greatest(0, (f ->> 'hp')::int) end, hp_updated_at = least(now(), te),
           mana = case when bk.levels > 0 then null else round(ml[h]) end, mana_updated_at = least(now(), ts),
           action = 'group', action_zone = r.zone_id, action_started_at = least(now(), te), action_ends_at = nx
     where id = hs[h];
  end loop;
  update public.party_autos p set fights = p.fights + n, won = p.won + wins, lost = p.lost + (gid is not null)::int, next_at = nx, last_fight = coalesce(gid, p.last_fight) where p.id = r.id;
  return case when halt or nx > edge or n = cap or broken < (select count(*) from public.inventory i where i.character_id = any (hs) and i.equipped and i.durability <= 0) then 'stop'
              when rise or cardinality(fell) > 0 then 'go' else 'ok' end;
end $function$;

-- When a player of the group was last at the game. Test heroes that live on the server do not count: they are always there.
create or replace function public.party_auto_seen(r public.party_autos) returns timestamptz
language plpgsql stable security definer set search_path to 'public' as $function$
begin
  return coalesce((select max(c.seen_at) from public.characters c where c.group_auto = r.id
                      and not exists (select 1 from public.lab_bots b where b.character_id = c.id and b.live is not null)), r.started_at);
end $function$;

-- The heroes of a group are held in one strength from the first moment to the last. Whoever only refers to one of them (his visit is noted, somebody writes to
-- him) does not wait for the fights, and the fights do not wait for him.
select pg_temp.patch('public.give_xp_v0206(uuid, integer)', $a$from public.characters where id = cid for update;$a$, $b$from public.characters where id = cid for no key update;$b$);

-- The fights of a group that are due, one after another, in one transaction with the run and its heroes locked: whoever comes second finds the clock (next_at)
-- moved on. While a player of the group is at the game every fight is fought. When all have been away for five minutes, or a fight is overdue by more than three
-- (the server stood still, or a big group cannot keep up), nobody has seen it: then the fights after a real one are worked out (party_auto_ff), up to now.
--   p_wait = somebody is about to stop or leave and holds the party and the run; p_job = the job of the minute
drop function if exists public.party_auto_run(bigint, boolean);
create or replace function public.party_auto_run(rid bigint, p_wait boolean default false, p_job boolean default false) returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  r public.party_autos; t timestamptz; res text; way text; t0 timestamptz := clock_timestamp(); i int := 0; n int; ids uuid[];
  seen timestamptz; quiet boolean; unseen boolean; free boolean; again int := 0; big boolean; most numeric; stop_at timestamptz; mana jsonb; pid bigint; rest boolean;
begin
  -- Locks in one order: the party, its run, its heroes. Whoever stops or leaves waits for the first two (party_auto_settle); everybody else comes back later.
  select party_id into pid from public.party_autos where id = rid;
  perform 1 from public.parties where id = pid for key share skip locked;
  if not found and exists (select 1 from public.parties where id = pid) then return; end if;
  select * into r from public.party_autos where id = rid for update skip locked;
  if r.id is null or r.status <> 'active' then return; end if;

  select array_agg(c.id order by c.id) into ids from public.characters c where c.group_auto = rid;
  seen := public.party_auto_seen(r); quiet := seen <= now() - public.nearby_window();
  unseen := quiet or r.next_at < now() - interval '3 minutes';
  if unseen then
    if p_job and quiet then   -- one of them is busy with something: next minute
      select count(*) into n from (select 1 from public.characters where id = any (ids) order by id for no key update skip locked) x;
      if n < cardinality(ids) then return; end if;
    else
      perform public.heroes_lock(ids);
    end if;
  end if;
  big := not p_job and not p_wait and cardinality(ids) > public.ct('party_auto_self');   -- a big group fights only in the job of the minute
  free := r.known and not (p_job and quiet);   -- a look of the job begins with a real fight; whoever comes back or is called away does not wait for one
  most := case when p_job and quiet then 1 when p_wait then 3 else 2.5 end;   -- seconds

  loop
    i := i + 1;
    select * into r from public.party_autos where id = rid;
    exit when r.status <> 'active' or r.next_at > now() or i > 300;
    if (select count(*) from public.characters where group_auto = rid) < 2 then
      perform public.party_auto_end(rid, 'alone'); exit;
    end if;
    stop_at := seen + public.offline_cap();
    if r.next_at >= stop_at then   -- nobody came back for too long: that moment is when it ends
      perform public.play_at(ids, stop_at);
      perform public.party_auto_end(rid, 'offline'); exit;
    end if;
    if i % 10 = 1 then
      perform set_config('tv.cs_on', '1', true);
      perform public.stats_forget();
    end if;
    unseen := quiet or r.next_at < now() - interval '3 minutes';
    t := case when quiet then r.next_at else greatest(r.next_at, now() - public.offline_cap()) end;
    perform public.play_at(ids, t);   /* v0361 */

    rest := p_wait and clock_timestamp() - t0 > make_interval(secs => most);   -- he does not want to wait any longer: the rest from what is known, so that nobody loses a fight
    way := case when unseen and (free or rest) then public.party_auto_ff(r, t, least(now(), stop_at), rest) end;
    if way is not null then
      perform public.stats_forget();
      again := again + 1; free := way = 'ok' or (way = 'go' and again < 12);
      if not r.keep_going and exists (select 1 from public.party_autos where id = rid and lost > r.lost) then
        perform public.party_auto_end(rid, 'defeat'); exit;
      end if;
      continue;
    end if;

    free := false;
    exit when big or (i > 1 and clock_timestamp() - t0 > make_interval(secs => most));
    if unseen or seen < now() - interval '1 minute' then select jsonb_object_agg(x, public.mana_at(x, t)) into mana from unnest(ids) x; end if;
    res := public.party_auto_fight(r, t);
    if res = 'lost' and not r.keep_going then
      perform public.party_auto_end(rid, 'defeat'); exit;
    end if;
    perform public.party_auto_schedule(r, coalesce((select pf.ended_at from public.party_autos pa join public.party_fights pf on pf.id = pa.last_fight
                                                    where pa.id = rid), t));   /* v02224 from the fight's end */
    -- What it shows is remembered while nobody is looking, and from a minute before that on: a group that is left alone goes on without a break.
    if (unseen or seen < now() - interval '1 minute') and exists (select 1 from public.party_autos where id = rid and last_fight is distinct from r.last_fight) then
      perform public.party_auto_sample(rid, t, mana);
      free := true; again := 0;
    end if;
  end loop;
  perform public.play_at(null, null);   /* v0361 */
  perform set_config('tv.cs_on', '0', true);
  perform public.stats_forget();
  -- All away: the next look in a while; sooner when fights are left over, but not so soon that catching up takes much of the server.
  update public.party_autos a set known = free,
         look_at = case when not (p_job and quiet) then a.look_at
                        when a.next_at > now() then now() + make_interval(mins => public.ct('group_look_mins')::int)
                        else now() + make_interval(secs => least(900, greatest(60, 240 * extract(epoch from clock_timestamp() - t0)))) end
   where a.id = rid and a.status = 'active' and (a.known is distinct from free or (p_job and quiet));
end $function$;

-- The next group the job of the minute has to see to. Groups whose heroes are all away come first when it is time for a look, but only as long as p_quiet: the
-- job begins no further look when half a second is over.
create or replace function public.party_auto_due(p_seen bigint[], p_quiet boolean default true) returns bigint
language plpgsql stable security definer set search_path to 'public' as $function$
begin
  return (select a.id from public.party_autos a cross join lateral (select public.party_auto_seen(a) <= now() - public.nearby_window() as quiet) q
           where a.status = 'active' and a.next_at <= now() and a.id <> all (p_seen)
             and (not q.quiet or (p_quiet and coalesce(a.look_at, '-infinity') <= now()))
           order by q.quiet desc, a.next_at limit 1);
end $function$;

create or replace function public.party_auto_tick() returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare rid bigint; seen bigint[] := '{}'; t0 timestamptz := clock_timestamp();
begin
  loop
    rid := public.party_auto_due(seen, clock_timestamp() - t0 < interval '0.5 seconds');
    exit when rid is null or clock_timestamp() - t0 > interval '40 seconds';
    seen := seen || rid;
    begin   /* v0397 */
      perform public.party_auto_run(rid, false, true);
    exception when others then perform public.tick_fail('group ' || rid, sqlerrm); end;
  end loop;
  return cardinality(seen);
end $function$;
select pg_temp.patch('public.minute_run()', $a$    select a.id into rid from public.party_autos a where a.status = 'active' and a.next_at <= now() and a.id <> all (seen) order by a.next_at limit 1;
$a$, $b$    rid := public.party_auto_due(seen, clock_timestamp() - t < interval '0.5 seconds');   /* v0324 */
$b$);
select pg_temp.patch('public.minute_run()', $a$format('select public.party_auto_run(%s, false)', rid)$a$, $b$format('select public.party_auto_run(%s, false, true)', rid)$b$);

-- A hero of the group asks. A group that cannot go on must not keep its heroes from playing (the job of the minute reports it), and a test hero that lives on the
-- server does not wake a group that nobody looks at.
create or replace function public.party_auto_look(rid bigint) returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r public.party_autos;
begin
  select * into r from public.party_autos where id = rid;
  if r.status is distinct from 'active' or r.next_at > now()
     or (not r.known and (select count(*) from public.characters where group_auto = rid) > public.ct('party_auto_self')) then return; end if;
  if public.party_auto_seen(r) <= now() - public.nearby_window()
     and exists (select 1 from public.lab_bots b join public.characters c on c.id = b.character_id where c.user_id = auth.uid() and b.live is not null) then return; end if;
  begin
    perform public.party_auto_run(rid, false);
  exception when others then perform public.tick_fail('group ' || rid, sqlerrm); end;
end $function$;

-- Before somebody stops, leaves or is called away: the fights that nobody has seen yet, up to now. The party and the run are his from here on, also when there
-- is nothing to do: whatever happens to the heroes comes after that.
create or replace function public.party_auto_settle(rid bigint) returns void
language plpgsql security definer set search_path to 'public' as $function$
declare r public.party_autos;
begin
  perform 1 from public.parties p where p.id = (select a.party_id from public.party_autos a where a.id = rid) for key share;
  select * into r from public.party_autos where id = rid for update;
  if r.status = 'active' and r.next_at < now() - interval '1 minute'
     and (r.next_at < now() - interval '3 minutes' or public.party_auto_seen(r) <= now() - public.nearby_window()) then
    begin
      perform public.party_auto_run(rid, true);
    exception when others then perform public.tick_fail('group ' || rid, sqlerrm); end;
  end if;
end $function$;
select pg_temp.patch('public.party_auto_stop()', $a$  select * into r from public.party_autos where id = c.group_auto for update;
$a$, $b$  perform public.party_auto_settle(c.group_auto);   /* v0324 */
  select * into r from public.party_autos where id = c.group_auto for update;
  if r.status <> 'active' then return public.party_auto_json(r.party_id, c.id); end if;
$b$);
select pg_temp.patch('public.party_auto_on_leave()', $a$  if rid is null then return old; end if;
$a$, $b$  if rid is null then return old; end if;
  perform public.party_auto_settle(rid);   /* v0324 */
$b$);
select pg_temp.patch('public.siege_battle(bigint)', $a$    select group_auto into rid from public.characters where id = u;
    if rid is not null then
$a$, $b$    perform public.party_auto_settle(x.group_auto) from public.characters x where x.id = u and x.group_auto is not null;   /* v0324 */
    select group_auto into rid from public.characters where id = u;
    if rid is not null then
$b$);
revoke all on function public.party_auto_sample(bigint, timestamptz, jsonb), public.party_auto_ff(public.party_autos, timestamptz, timestamptz, boolean), public.party_auto_seen(public.party_autos),
  public.party_auto_run(bigint, boolean, boolean), public.party_auto_due(bigint[], boolean), public.party_auto_tick(), public.party_auto_look(bigint), public.party_auto_settle(bigint) from public, anon, authenticated;

-- ------------------------------------------------------------------------------------------------
-- 4. The cards of an augur
-- ------------------------------------------------------------------------------------------------
-- "skill:<card>@a:<ally>" is dealt with as a whole by the function below; the card left the hand here already and was then not found in it.
select pg_temp.patch('public.battle_act_v0356(public.battles, text)', $a$act like 'target:%' or act = 'flee' then return public.battle_act_v0355(b, act); end if;$a$, $b$act like 'target:%' or act like '%@%' or act = 'flee' then return public.battle_act_v0355(b, act); end if;   /* v0324 */$b$);

-- ---- Ukrainian (written by scripts/l10n0324/gen.mjs) ----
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

-- Interface, patch notes and journal lines (2)
with t(k, uk, src) as (values
  ('Nobody of your group was there to see {0} of these fights, so they were worked out from the group''s latest real fights, with the same chances for loot and materials.', '{0} із цих боїв ніхто з твоєї групи не бачив, тож їх вирахувано за останніми справжніми боями групи, з тими самими шансами на здобич і матеріали.', 'Nobody of your group was there to see {0} of these fights, so they were worked out from the group''s latest real fights, with the same chances for loot and materials.'),
  ('<strong>When all of you are away</strong>, the server plays one fight of the group now and then and works the others out from the group''s latest real fights, as it does for a hero alone (see Auto-Battle). XP, gold, loot, materials, wear and used supplies come out as if every fight were played. As soon as one of you opens the game, every fight is played again. Each summary says how many fights were worked out.', '<strong>Коли нікого з вас немає в грі</strong>, сервер час від часу розігрує один бій групи, а решту вираховує за останніми справжніми боями групи, так само як для героя, що б’ється наодинці (див. «Автобій»). Досвід, золото, здобич, матеріали, знос і витрачені припаси виходять такі, наче розіграно кожен бій. Щойно хтось із вас відкриє гру, знову розігрується кожен бій. У підсумку в кожного видно, скільки боїв вирахувано.', '<strong>When all of you are away</strong>, the server plays one fight of the group now and then and works the others out from the group''s latest real fights, as it does for a hero alone (see Auto-Battle). XP, gold, loot, materials, wear and used supplies come out as if every fight were played. As soon as one of you opens the game, every fight is played again. Each summary says how many fights were worked out.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.42.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
