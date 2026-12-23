-- "Six Hearts": rare finds of the lands, without a tier. One heart goes into one piece of gear and gives it an element.
-- A weapon with a heart strikes with that element now and then and leaves the foe open for a combo; armor with a heart resists it and feeds blows of it.
-- Hearts turn up while gathering and on the monsters of their lands, twice as often in their own weather, and a weapon strikes twice as often in it too.
-- Re-runnable. How it works: docs/DEVELOPMENT.md, "The six hearts".
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The hearts
-- ---------------------------------------------------------------------------------------------------------------
do $$ begin
  if not exists (select 1 from pg_constraint where conrelid = 'public.resources'::regclass and conname = 'resources_kind_check' and pg_get_constraintdef(oid) ~ '''heart''') then
    alter table public.resources drop constraint resources_kind_check;
    alter table public.resources add constraint resources_kind_check
      check (kind in ('ore', 'gem', 'wood', 'herb', 'hide', 'rag', 'ingot', 'cutgem', 'plank', 'leather', 'cloth', 'essence', 'food', 'oath', 'charter', 'cargo', 'heart'));
  end if;
end $$;
-- A heart has no tier. The column wants one, so it says 1, and nobody shows it.
insert into public.resources (id, name, kind, tier, value, sort) values
  ('heart_fire', 'Live Coal', 'heart', 1, 100, 931), ('heart_frost', 'Rime Shard', 'heart', 1, 100, 932), ('heart_lightning', 'Storm Glass', 'heart', 1, 100, 933),
  ('heart_poison', 'Venom Rose', 'heart', 1, 100, 934), ('heart_shadow', 'Night Pearl', 'heart', 1, 100, 935), ('heart_arcane', 'Prism Splinter', 'heart', 1, 100, 936)
on conflict (id) do nothing;

/** element: what it strikes with and resists. lands: regions.terrain where it is found (meadow has none; the open sea counts as coast). weather: weather_kinds that double it.
    src/lib/hearts.ts mirrors this table; tests/db/hearts.test.mjs compares them. */
create table if not exists public.hearts (
  id text primary key references public.resources(id) on delete cascade,
  element text not null unique, lands text[] not null, weather text[] not null
);
alter table public.hearts enable row level security;
drop policy if exists "content is public" on public.hearts;
create policy "content is public" on public.hearts for select using (true);
insert into public.hearts (id, element, lands, weather) values
  ('heart_fire', 'fire', '{volcano,ash}', '{heat,ashfall}'),
  ('heart_frost', 'frost', '{ice,mountain}', '{snow,blizzard}'),
  ('heart_lightning', 'lightning', '{storm,highland}', '{storm}'),
  ('heart_poison', 'poison', '{fungal,fen}', '{rain}'),
  ('heart_shadow', 'shadow', '{coast,fog,wither,cavern}', '{fog}'),
  ('heart_arcane', 'arcane', '{desert,crystal}', '{bright,sandstorm}')
on conflict (id) do update set element = excluded.element, lands = excluded.lands, weather = excluded.weather;

alter table public.inventory add column if not exists heart text;
alter table public.inventory add column if not exists heart_bonus jsonb;

/** The last word of a piece with a heart: "Iron Sword of Rime". */
create or replace function public.heart_word(p_heart text) returns text language sql immutable set search_path to 'public' as $$
  select case p_heart when 'heart_fire' then 'Embers' when 'heart_frost' then 'Rime' when 'heart_lightning' then 'Thunder' when 'heart_poison' then 'Rot'
                      when 'heart_shadow' then 'Night' when 'heart_arcane' then 'Prisms' end
$$;
/** What a heart gives a piece. A weapon: a part of its blow as a strike of the element, one blow in five. Armor and shields: resistance, and a little more damage of the element.
    It grows with the tier of the piece. One-handed weapons get 60%, small pieces of armor half, the same shares a temper has. */
create or replace function public.heart_line(p_heart text, t public.item_templates) returns jsonb language plpgsql stable set search_path to 'public' as $$
declare h public.hearts; g numeric := (public.tier_pow(public.level_tier(greatest(1, t.min_level))) - 1) / 9.0; x numeric;
begin
  select * into h from public.hearts where id = p_heart;
  if h.id is null or public.temper_family(t) is null then return '{}'::jsonb; end if;
  if t.slot = 'weapon' then
    x := case when (select w.hands from public.weapon_types w where w.id = t.wtype) = 2 then 1 else 0.6 end;
    return jsonb_build_object('strike:' || h.element, round((0.2 + 0.2 * g) * x, 4));
  end if;
  x := case when t.slot in ('chest', 'legs', 'shield') then 1 else 0.5 end;
  return jsonb_build_object('res_' || h.element, round((0.05 + 0.09 * g) * x, 4), 'dmg_' || h.element, round((0.006 + 0.009 * g) * x, 4));
end $$;
/** Writes the heart of a piece into its bonuses and takes the old one out, as temper_sync() does with tempers. */
create or replace function public.heart_sync(p_inv bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare i public.inventory; t public.item_templates; b jsonb; nb jsonb; k text; v numeric;
begin
  select * into i from public.inventory where id = p_inv for update;
  if i.id is null then return; end if;
  select * into t from public.item_templates where id = i.item_id;
  b := case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}'::jsonb end;
  for k, v in select key, value::numeric from jsonb_each_text(coalesce(i.heart_bonus, '{}'::jsonb)) loop
    if b ? k then
      if abs((b ->> k)::numeric - v) < 0.00005 then b := b - k;
      else b := b || jsonb_build_object(k, round((b ->> k)::numeric - v, 4)); end if;
    end if;
  end loop;
  nb := public.heart_line(i.heart, t);
  for k, v in select key, value::numeric from jsonb_each_text(nb) loop
    b := b || jsonb_build_object(k, round(coalesce((b ->> k)::numeric, 0) + v, 4));
  end loop;
  update public.inventory set bonus = b, heart_bonus = nullif(nb, '{}'::jsonb) where id = p_inv;
end $$;
/** Sets a heart into a piece and takes it out of the bag. The caller has checked that there is one. Setting it is an enchanter's work and teaches Enchanting, but asks for no skill. */
create or replace function public.heart_put(cid uuid, p_inv bigint, p_heart text) returns void language plpgsql security definer set search_path to 'public' as $$
declare lv int;
begin
  select greatest(1, t.min_level) into lv from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = p_inv and i.character_id = cid;
  if lv is null then return; end if;
  perform public.res_take(cid, p_heart, 1);
  update public.inventory set heart = p_heart where id = p_inv;
  perform public.heart_sync(p_inv);
  perform public.prof_gain(cid, 'enchanting', 2 * public.tier_xp(public.level_tier(lv)));
end $$;
/** Raises the reason why this heart cannot go into this kind of piece. */
create or replace function public.heart_check(p_heart text, p_name text, t public.item_templates) returns void language plpgsql stable security definer set search_path to 'public' as $$
begin
  if t.id is null or public.temper_family(t) is null or not exists (select 1 from public.hearts where id = p_heart) then
    raise exception '% takes no heart', p_name using detail = public.err_ev('e_heart_none', jsonb_build_array(p_name));
  end if;
end $$;
revoke all on function public.heart_word(text), public.heart_line(text, public.item_templates), public.heart_sync(bigint), public.heart_put(uuid, bigint, text),
  public.heart_check(text, text, public.item_templates) from public, anon, authenticated;

/** Sets a heart into a finished piece at one of the three gear workshops, for the fee a temper costs. A piece has one heart; a new one takes the place of the old, which is lost. */
create or replace function public.heart_item(p_inv bigint, p_heart text, p_station text) returns text language plpgsql security definer set search_path to 'public' as $$
declare c public.characters; i public.inventory; t public.item_templates; have bigint; fee int; rn text; shop public.home_shop_grades;
begin
  if p_station is null or p_station not in ('melee', 'ranged', 'arcane') then
    raise exception 'No workshop has a pattern for that' using detail = public.err_ev('e_no_workshop_has_pattern', '[]'::jsonb);
  end if;
  c := public.craft_require(p_station);
  perform public.city_gate_check(c.id);
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  select * into i from public.inventory where id = p_inv and character_id = c.id for update;
  if i.id is null then raise exception 'That item is not in your bag' using detail = public.err_ev('e_that_item_not_in', '[]'::jsonb); end if;
  select * into t from public.item_templates where id = i.item_id;
  perform public.heart_check(p_heart, t.name, t);
  if i.heart = p_heart then raise exception '% has that heart already', t.name using detail = public.err_ev('e_heart_same', jsonb_build_array(t.name)); end if;
  fee := public.temper_fee(t);
  select * into shop from public.home_shop_grades where grade = public.own_shop_grade(c.id, p_station);
  if shop.grade is not null then
    if greatest(1, t.min_level) > shop.max_level then
      raise exception 'Your workshop is not good enough for this pattern yet' using detail = public.err_ev('e_shop_grade', '[]'::jsonb);
    end if;
    fee := ceil(fee * public.shop_pct(c.id, p_station))::int;
  end if;
  select name into rn from public.resources where id = p_heart;
  select coalesce(sum(qty), 0) into have from public.character_resources where character_id = c.id and resource_id = p_heart;
  if have < 1 then raise exception 'You need % × % (you have %)', 1, rn, have using detail = public.err_ev('e_need_have', jsonb_build_array(1, rn, have)); end if;
  if c.gold < fee then raise exception 'The workshop asks % gold for the work. You have %', fee, c.gold using detail = public.err_ev('e_workshop_asks_gold_for', jsonb_build_array(fee, c.gold)); end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.characters set gold = gold - fee where id = c.id;
  perform public.shop_earn(c.id, p_station, fee);
  perform public.heart_put(c.id, i.id, p_heart);
  perform public.city_tax(c.id, fee, 'craft_tax');
  select * into i from public.inventory where id = i.id;
  perform public.write_log(c.id, 'loot', format('You set a %s into your gear: %s.', rn, public.inv_name(i, t)));
  return public.heart_word(p_heart);
end $$;
revoke all on function public.heart_item(bigint, text, text) from public, anon;
grant execute on function public.heart_item(bigint, text, text) to authenticated;
insert into public.play_rules (fn, kind) values ('heart_item', 'act') on conflict (fn) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Where hearts are found
-- ---------------------------------------------------------------------------------------------------------------
/** The heart of a place, and whether its own weather is over it now. Underground there is no weather. */
create or replace function public.heart_of(z public.zones, out id text, out hot boolean) language plpgsql stable set search_path to 'public' as $$
declare tr text; wx text[];
begin
  select r.terrain into tr from public.regions r where r.id = z.region;
  if tr is null and z.region is null and z.id like 'sea\_%' then tr := 'coast'; end if;
  select h.id, h.weather into heart_of.id, wx from public.hearts h where tr = any (h.lands);
  hot := heart_of.id is not null and z.dungeon is null and z.region is not null and public.weather_at(z.region, public.play_now()) = any (wx);
end $$;
/** n chances to find the heart of a place. Returns {"id": …, "n": …}, or null when there was none or no room for it. */
create or replace function public.heart_find(cid uuid, z public.zones, n integer, p_chance numeric) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare h record; got int;
begin
  if coalesce(n, 0) <= 0 or coalesce(p_chance, 0) <= 0 then return null; end if;
  select * into h from public.heart_of(z);
  if h.id is null then return null; end if;
  got := public.binom(n, least(1, p_chance * case when h.hot then 2 else 1 end));
  if got <= 0 then return null; end if;
  got := public.res_add(cid, h.id, got);
  if coalesce(got, 0) <= 0 then return null; end if;
  return jsonb_build_object('id', h.id, 'n', got);
end $$;
/** How often a monster carries the heart of its land: guardians and other bosses 1 in 4, ambushers 1 in 50, the rest 1 in 100. */
create or replace function public.heart_kill_chance(p_kind text) returns numeric language sql immutable set search_path to 'public' as $$
  select case p_kind when 'boss' then 0.25 when 'aggressive' then 0.02 else 0.01 end
$$;
/** One in 40 finds. Who works faster than 18 seconds a try does not find more hearts an hour for it, or the best tool in the first woods would be the way to get them. */
create or replace function public.heart_gather(cid uuid, z public.zones, hits integer, secs numeric, res jsonb) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare x jsonb := public.heart_find(cid, z, hits, 0.025 * least(1, coalesce(secs, 18) / 18.0));
begin
  if x is null then return res; end if;
  return coalesce(res, '{}'::jsonb) || jsonb_build_object(x ->> 'id', coalesce((res ->> (x ->> 'id'))::int, 0) + (x ->> 'n')::int);
end $$;
revoke all on function public.heart_of(public.zones), public.heart_find(uuid, public.zones, integer, numeric), public.heart_kill_chance(text),
  public.heart_gather(uuid, public.zones, integer, numeric, jsonb) from public, anon, authenticated;
select pg_temp.patch('public.gather_finish_v0206(uuid)', $a$  res := public.gather_food(cid, z, main, hits, res);$a$,
  $b$  if hits > 0 then res := public.heart_gather(cid, z, hits, secs, res); end if;   /* hearts */
  res := public.gather_food(cid, z, main, hits, res);$b$);
select pg_temp.patch('public.spoils_take(uuid, text, text, integer, text, integer)', $a$pr text; res jsonb := '[]'::jsonb;$a$, $b$pr text; res jsonb := '[]'::jsonb; zn public.zones; hx jsonb;$b$);
select pg_temp.patch('public.spoils_take(uuid, text, text, integer, text, integer)', $a$    res := res || jsonb_build_array(jsonb_build_object('id', rid, 'n', got));
  end loop;
$a$, $b$    res := res || jsonb_build_array(jsonb_build_object('id', rid, 'n', got));
  end loop;
  /* hearts: of the land the monster lives in, less often from one far below the hero */
  select z.* into zn from public.monsters m join public.zones z on z.id = m.zone_id where m.id = p_monster;
  hx := public.heart_find(cid, zn, n, public.heart_kill_chance(p_kind) * public.drop_gap((select c.level from public.characters c where c.id = cid), (select m.level from public.monsters m where m.id = p_monster)));
  if hx is not null then res := res || jsonb_build_array(hx); end if;
$b$);

/** A piece from a boss has a heart already, one time in four: of the element the boss strikes with, or else of its land. */
create or replace function public.heart_luck(p_inv bigint, p_monster text) returns void language plpgsql security definer set search_path to 'public' as $$
declare m public.monsters; z public.zones; h text; t public.item_templates;
begin
  select tp.* into t from public.inventory i join public.item_templates tp on tp.id = i.item_id where i.id = p_inv;
  if t.id is null or public.temper_family(t) is null or public.rnd() >= 0.25 then return; end if;
  select * into m from public.monsters where id = p_monster;
  select id into h from public.hearts where element = m.dmg_type;
  if h is null then
    select * into z from public.zones where id = m.zone_id;
    select x.id into h from public.heart_of(z) x;
  end if;
  if h is null then return; end if;
  update public.inventory set heart = h where id = p_inv;
  perform public.heart_sync(p_inv);
end $$;
revoke all on function public.heart_luck(bigint, text) from public, anon, authenticated;
select pg_temp.patch('public.battle_conclude(public.battles)', $a$      inv_id := public.roll_item(c.id, loot.id);
$a$, $b$      inv_id := public.roll_item(c.id, loot.id);
      if b.kind = 'boss' then perform public.heart_luck(inv_id, b.monster_id); end if;   /* hearts */
$b$);
select pg_temp.patch('public.dungeon_floor_cleared(uuid, text)', $a$    inv_id := public.roll_item(cid, item);
$a$, $b$    inv_id := public.roll_item(cid, item);
    perform public.heart_luck(inv_id, m.id);   /* hearts */
$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. What a heart does in a fight
-- ---------------------------------------------------------------------------------------------------------------
-- Armor: more damage of its element. The resistance is one every sheet knows already.
select pg_temp.patch('public.perk_bonus_v0195(uuid, text)', $a$'def_pct', 'mana_pct' /* v0364 temper */)$a$,
  $b$'def_pct', 'mana_pct' /* v0364 temper */, 'dmg_fire', 'dmg_frost', 'dmg_lightning', 'dmg_poison', 'dmg_shadow', 'dmg_arcane' /* hearts */)$b$);
/** The elements of the hero's weapons that have their weather over them where the hero stands: {"hx": ["lightning"]}. Read when a fight begins. */
create or replace function public.heart_sky(cid uuid, w jsonb) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare z public.zones; wx text; r jsonb;
begin
  if w is null or not (w ?| array['strike:fire', 'strike:frost', 'strike:lightning', 'strike:poison', 'strike:shadow', 'strike:arcane']) then return '{}'::jsonb; end if;
  select x.* into z from public.characters c join public.zones x on x.id = c.location where c.id = cid;
  if z.region is null or z.dungeon is not null then return '{}'::jsonb; end if;
  wx := public.weather_at(z.region, public.play_now());
  select jsonb_agg(h.element) into r from public.hearts h where wx = any (h.weather) and w ? ('strike:' || h.element);
  return case when r is null then '{}'::jsonb else jsonb_build_object('hx', r) end;
end $$;
revoke all on function public.heart_sky(uuid, jsonb) from public, anon, authenticated;
select pg_temp.patch('public.web_dmg(uuid)', $a$'n', public.world_night(public.play_now())) end   /* v0347 */$a$, $b$'n', public.world_night(public.play_now())) end || public.heart_sky(cid, w)   /* v0347, hearts */$b$);

/** One blow in five (two in five in the heart's own weather) the weapon strikes once more with its element, for a part of that blow. A foe with no open state gets the one of the element. */
create or replace function public.heart_strike(b public.battles, mult numeric) returns public.battles language plpgsql security definer set search_path to 'public' as $$
declare w jsonb := b.hero -> 'web'; el text; v numeric; r numeric; dmg int; st text; sn text; hn text;
begin
  for el, v in select substr(e.key, 8), e.value::numeric from jsonb_each_text(w -> 'w') e where e.key like 'strike:%' order by e.key loop
    exit when b.status <> 'active' or b.monster_hp <= 0;
    continue when v <= 0 or public.rnd() >= case when w -> 'hx' ? el then 0.4 else 0.2 end;
    r := public.m_res(b, el);
    if r > 0 then r := r * (1 - public.soft_up(public.hn(b, 'spen'), 0.9)); end if;
    dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * mult * v * public.web_mult(w, el, public.hero_reach(b) >= 3) * public.hero_range_mult(b) * (0.85 + public.rnd() * 0.3) * (1 - r)
                                        * (1 - least(0.9, public.hs_n(b, 'enfeeble_p'))))))::int;
    if public.ms_has(b.m_state, 'unbreakable') then dmg := least(dmg, greatest(1, ceil(b.monster_max_hp * 0.12))::int); end if;
    dmg := least(dmg, b.monster_hp);
    b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + dmg)::int;
    b.monster_hp := b.monster_hp - dmg;
    select x.name into hn from public.hearts h join public.resources x on x.id = h.id where h.element = el;
    sn := null;
    if b.monster_hp > 0 and public.combo_live(b.m_state -> 'cs', b.turn) is null then
      st := public.combo_state_of(el);
      select s.name into sn from public.combo_states s where s.id = st;
      b.m_state := coalesce(b.m_state, '{}'::jsonb) || jsonb_build_object('cs', coalesce(b.m_state -> 'cs', '{}'::jsonb)
        || jsonb_build_object(st, jsonb_build_object('t', b.turn + public.ct('combo_turns')::int, 'by', b.character_id)));
    end if;
    if sn is null then
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_heart', jsonb_build_array(hn, dmg, public.dmg_word(el), public.res_note(r)), format('%s in your weapon flares up: %s%s%s.', hn, dmg, public.dmg_word(el), public.res_note(r)));
    else
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_heart_opens', jsonb_build_array(hn, dmg, public.dmg_word(el), public.res_note(r), public.mthe(b), sn),
        format('%s in your weapon flares up: %s%s%s. %s is left %s.', hn, dmg, public.dmg_word(el), public.res_note(r), public.mthe(b), sn));
    end if;
    if b.monster_hp <= 0 then b := public.battle_m_down(b); end if;
  end loop;
  return b;
end $$;
/** The same in the ring. */
create or replace function public.heart_strike_p(p public.pvp_fights, ai integer, ti integer, mult numeric) returns public.pvp_fights language plpgsql security definer set search_path to 'public' as $$
declare w jsonb := p.state -> 'f' -> ai -> 'web'; rd int := coalesce((p.state ->> 'round')::int, 0); el text; v numeric; t jsonb; st text; hn text;
begin
  for el, v in select substr(e.key, 8), e.value::numeric from jsonb_each_text(w -> 'w') e where e.key like 'strike:%' order by e.key loop
    t := p.state -> 'f' -> ti;
    exit when p.status <> 'active' or t ->> 'out' is not null;
    continue when v <= 0 or public.rnd() >= case when w -> 'hx' ? el then 0.4 else 0.2 end;
    select x.name into hn from public.hearts h join public.resources x on x.id = h.id where h.element = el;
    p := public.pvp_hit_v0345(p, ai, ti, mult * v * public.web_mult(w, el, coalesce(public.pvp_fn(p.state -> 'f' -> ai, 'reach'), 1) >= 3), false, format('%s strikes', hn), el, true);
    t := p.state -> 'f' -> ti;
    if p.status = 'active' and t ->> 'out' is null and public.combo_live(case when jsonb_typeof(t -> 'cs') = 'object' then t -> 'cs' end, rd) is null then
      st := public.combo_state_of(el);
      p := public.pvp_put(p, ti, jsonb_build_object('cs', coalesce(case when jsonb_typeof(t -> 'cs') = 'object' then t -> 'cs' end, '{}'::jsonb)
        || jsonb_build_object(st, jsonb_build_object('t', rd + public.ct('combo_turns')::int, 'by', p.state -> 'f' -> ai ->> 'id'))));
    end if;
  end loop;
  return p;
end $$;
revoke all on function public.heart_strike(public.battles, numeric), public.heart_strike_p(public.pvp_fights, integer, integer, numeric) from public, anon, authenticated;
select pg_temp.patch('public.battle_hit(public.battles, numeric, boolean, text, text)', $a$  if b.hits = h1 and b.status = 'active' and b.hero ->> 'class' = 'hourkeeper' then   /* v0355 */$a$,
  $b$  if b.hits > h1 and b.status = 'active' and b.monster_hp > 0
     and w -> 'w' ?| array['strike:fire', 'strike:frost', 'strike:lightning', 'strike:poison', 'strike:shadow', 'strike:arcane'] then
    b := public.heart_strike(b, mult * case when b.crits > cr0 then 2 + public.hn(b, 'crit_dmg') else 1 end);   /* hearts */
  end if;
  if b.hits = h1 and b.status = 'active' and b.hero ->> 'class' = 'hourkeeper' then   /* v0355 */$b$);
select pg_temp.patch('public.pvp_hit(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', $a$  p := public.pvp_hit_v0345(p, ai, ti, mult, force_crit, label, dtype, p_pet);
$a$, $b$  p := public.pvp_hit_v0345(p, ai, ti, mult, force_crit, label, dtype, p_pet);
  if not p_pet and p.status = 'active' and p.state -> 'f' -> ti ->> 'out' is null and public.pvp_fn(p.state -> 'f' -> ai, 'hits') > h0
     and p.state -> 'f' -> ai -> 'web' -> 'w' ?| array['strike:fire', 'strike:frost', 'strike:lightning', 'strike:poison', 'strike:shadow', 'strike:arcane'] then
    p := public.heart_strike_p(p, ai, ti, mult);   /* hearts */
  end if;
$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. A heart while the piece is made
-- ---------------------------------------------------------------------------------------------------------------
-- Like a temper: every piece that comes out gets one and uses one up; a piece that fails uses none.
select pg_temp.patch('public.craft_untaxed(text, integer)', $a$tu int := 0; tpl public.item_templates;   /* v0364 temper */$a$,
  $b$tu int := 0; tpl public.item_templates;   /* v0364 temper */
  hrt text := nullif(current_setting('tv.heart', true), '');   /* hearts */$b$);
select pg_temp.patch('public.craft_untaxed(text, integer)', $a$  gold1 := ceil(r.gold * cm * (1 - fee)$a$, $b$  if hrt is not null then   /* hearts */
    select * into tpl from public.item_templates where id = r.out_id and r.out_kind = 'item';
    perform public.heart_check(hrt, r.name, tpl);
    select coalesce(sum(qty), 0) into have from public.character_resources where character_id = c.id and resource_id = hrt;
    if have < n then
      raise exception 'You need % × % (you have %)', n, (select name from public.resources where id = hrt), have using detail = public.err_ev('e_need_have', jsonb_build_array(n, (select name from public.resources where id = hrt), have));
    end if;
  end if;
  gold1 := ceil(r.gold * cm * (1 - fee)$b$);
select pg_temp.patch('public.craft_untaxed(text, integer)', $a$      if tmp is not null then perform public.temper_put(c.id, inv_id, tmp); end if;   /* v0364 temper */
$a$, $b$      if tmp is not null then perform public.temper_put(c.id, inv_id, tmp); end if;   /* v0364 temper */
      if hrt is not null then perform public.heart_put(c.id, inv_id, hrt); end if;   /* hearts */
$b$);
select pg_temp.patch('public.craft_untaxed(text, integer)', $a$'temper', tmp /* v0364 */)$a$, $b$'temper', tmp /* v0364 */, 'heart', hrt /* hearts */)$b$);
select pg_temp.patch('public.craft_untaxed(text, integer)', $a$      || case when exc > 0 then format(' Exceptional: %s.', exc) else '' end$a$,
  $b$      || case when hrt is not null and ok > 0 then format(' With a heart: %s.', (select x.name from public.resources x where x.id = hrt)) else '' end   /* hearts */
      || case when exc > 0 then format(' Exceptional: %s.', exc) else '' end$b$);
select pg_temp.patch('public.craft_finish(uuid, boolean)', $a$      perform set_config('tv.temper', coalesce(j ->> 'temper', ''), true);   -- v0364$a$,
  $b$      perform set_config('tv.temper', coalesce(j ->> 'temper', ''), true);   -- v0364
      perform set_config('tv.heart', coalesce(j ->> 'heart', ''), true);   -- hearts$b$);
select pg_temp.patch('public.craft_finish(uuid, boolean)', $a$perform set_config('tv.temper', '', true);
$a$, $b$perform set_config('tv.temper', '', true); perform set_config('tv.heart', '', true);
$b$);

-- craft_start gets a fifth word. The calls of older pages with three or four find it too.
drop function if exists public.craft_start(text, integer, text, text);
create or replace function public.craft_start(p_recipe text, p_times integer default 1, p_aim text default null, p_temper text default null, p_heart text default null) returns integer
 language plpgsql security definer set search_path to 'public' as $$
declare cid uuid := (select id from public.my_character()); res integer; tmp text := nullif(p_temper, ''); hrt text := nullif(p_heart, '');
begin
  perform set_config('tv.temper', coalesce(tmp, ''), true); perform set_config('tv.heart', coalesce(hrt, ''), true);
  res := public.craft_start_v0206(p_recipe, p_times, p_aim);
  perform set_config('tv.temper', '', true); perform set_config('tv.heart', '', true);
  if tmp is not null or hrt is not null then
    update public.characters set craft_job = craft_job || jsonb_strip_nulls(jsonb_build_object('temper', tmp, 'heart', hrt)) where id = cid and action = 'craft';
  end if;
  -- v0342: craft_finish counts the work, when it is done
  perform public.quest_state_check(cid);
  return res;
end $$;
revoke all on function public.craft_start(text, integer, text, text, text) from public, anon;
grant execute on function public.craft_start(text, integer, text, text, text) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. What a piece with a heart is called, shows and leaves
-- ---------------------------------------------------------------------------------------------------------------
-- "Fine Pure Iron Sword of Rime +2"; a name that has an "of" already goes on with "and": "Crown of Thorns and Rime".
select pg_temp.patch('public.inv_name(public.inventory, public.item_templates)', $a$ /* v0364 */, t.name,$a$,
  $b$ /* v0364 */, t.name, case when i.heart is not null then case when t.name like '% of %' then 'and ' else 'of ' end || public.heart_word(i.heart) end /* hearts */,$b$);
select pg_temp.patch(f, $a$'temper', i.temper, 'temper_bonus', i.temper_bonus,$a$, $b$'heart', i.heart, 'heart_bonus', i.heart_bonus, 'temper', i.temper, 'temper_bonus', i.temper_bonus,$b$)
  from unnest(array['public.get_my_state_core()', 'public.admin_hero(uuid)', 'public.auction_entry(public.auction_listings)', 'public.trade_item_json(public.inventory)']::regprocedure[]) f;
-- The Junk Dealer pays for the piece, not for its heart.
select pg_temp.patch('public.inv_value(public.inventory, public.item_templates)', $a$where i.temper_bonus is null or i.temper_bonus -> k is distinct from i.bonus -> k))$a$,
  $b$where (i.temper_bonus is null or i.temper_bonus -> k is distinct from i.bonus -> k) and (i.heart_bonus is null or i.heart_bonus -> k is distinct from i.bonus -> k)))$b$);
select pg_temp.patch('public.junk_pay(public.inventory, public.item_templates)', $a$where i.temper_bonus is null or i.temper_bonus -> k is distinct from i.bonus -> k))$a$,
  $b$where (i.temper_bonus is null or i.temper_bonus -> k is distinct from i.bonus -> k) and (i.heart_bonus is null or i.heart_bonus -> k is distinct from i.bonus -> k)))$b$);
-- Taking a piece apart saves its heart one time in two, and Auto-Dismantle leaves such a piece alone.
select pg_temp.patch('public.dismantle_core(uuid, bigint, boolean)', $a$  if public.res_used(cid) + (select sum(value::int) from jsonb_each_text(y))$a$,
  $b$  if i.heart is not null and public.rnd() < 0.5 then y := y || jsonb_build_object(i.heart, 1); end if;   /* hearts */
  if public.res_used(cid) + (select sum(value::int) from jsonb_each_text(y))$b$);
select pg_temp.patch('public.auto_salvage_check(uuid, public.inventory, jsonb)', $a$  if i.temper is not null then return jsonb_build_object('keep', 'tempered'); end if;   /* v0364 */$a$,
  $b$  if i.temper is not null then return jsonb_build_object('keep', 'tempered'); end if;   /* v0364 */
  if i.heart is not null then return jsonb_build_object('keep', 'hearted'); end if;   /* hearts */$b$);
-- A town order takes the plainest pieces first.
select pg_temp.patch('public.town_order_pick(public.town_orders)', $a$(i.temper is not null and o.temper is null)$a$, $b$((i.temper is not null and o.temper is null) or i.heart is not null)$b$);

-- ---- Ukrainian (written by scripts/l10n0285/gen.mjs) ----
-- Interface, patch notes and journal lines (110)
with t(k, uk, src) as (values
  ('Live Coal', 'Жива жарина', 'Live Coal'),
  ('Rime Shard', 'Скалка інею', 'Rime Shard'),
  ('Storm Glass', 'Грозове скло', 'Storm Glass'),
  ('Venom Rose', 'Отруйна троянда', 'Venom Rose'),
  ('Night Pearl', 'Нічна перлина', 'Night Pearl'),
  ('Prism Splinter', 'Скалка призми', 'Prism Splinter'),
  ('Heart of Embers', 'Серце жару', 'Heart of Embers'),
  ('Heart of Rime', 'Серце інею', 'Heart of Rime'),
  ('Heart of Thunder', 'Серце грому', 'Heart of Thunder'),
  ('Heart of Rot', 'Серце гнилі', 'Heart of Rot'),
  ('Heart of Night', 'Серце ночі', 'Heart of Night'),
  ('Heart of Prisms', 'Серце призм', 'Heart of Prisms'),
  ('Strikes of fire', 'Удари вогнем', 'Strikes of fire'),
  ('Fire damage', 'Шкода вогнем', 'Fire damage'),
  ('+{0} fire damage', '+{0} шкоди вогнем', '+{0} fire damage'),
  ('with fire', 'вогнем', 'with fire'),
  ('Strikes of frost', 'Удари морозом', 'Strikes of frost'),
  ('Frost damage', 'Шкода морозом', 'Frost damage'),
  ('+{0} frost damage', '+{0} шкоди морозом', '+{0} frost damage'),
  ('with frost', 'морозом', 'with frost'),
  ('Strikes of lightning', 'Удари блискавкою', 'Strikes of lightning'),
  ('Lightning damage', 'Шкода блискавкою', 'Lightning damage'),
  ('+{0} lightning damage', '+{0} шкоди блискавкою', '+{0} lightning damage'),
  ('with lightning', 'блискавкою', 'with lightning'),
  ('Strikes of poison', 'Удари отрутою', 'Strikes of poison'),
  ('Poison damage', 'Шкода отрутою', 'Poison damage'),
  ('+{0} poison damage', '+{0} шкоди отрутою', '+{0} poison damage'),
  ('with poison', 'отрутою', 'with poison'),
  ('Strikes of shadow', 'Удари темрявою', 'Strikes of shadow'),
  ('Shadow damage', 'Шкода темрявою', 'Shadow damage'),
  ('+{0} shadow damage', '+{0} шкоди темрявою', '+{0} shadow damage'),
  ('with shadow', 'темрявою', 'with shadow'),
  ('Strikes of arcane', 'Удари таємною магією', 'Strikes of arcane'),
  ('Arcane damage', 'Шкода таємною магією', 'Arcane damage'),
  ('+{0} arcane damage', '+{0} шкоди таємною магією', '+{0} arcane damage'),
  ('with arcane power', 'таємною магією', 'with arcane power'),
  ('one blow in five strikes again {1} for {0} of it', 'кожен п''ятий удар б''є ще раз {1} на {0} своєї сили', 'one blow in five strikes again {1} for {0} of it'),
  ('Hearts', 'Серця', 'Hearts'),
  ('Heart', 'Серце', 'Heart'),
  ('has a heart', 'має серце', 'has a heart'),
  ('heart of the land', 'серце краю', 'heart of the land'),
  ('volcanoes and ash lands', 'вулкани й попелясті землі', 'volcanoes and ash lands'),
  ('ice and mountains', 'льоди й гори', 'ice and mountains'),
  ('storm lands and highlands', 'грозові землі й нагір''я', 'storm lands and highlands'),
  ('fungus woods and fens', 'грибні ліси й болота', 'fungus woods and fens'),
  ('coasts, the open sea, fog, withered lands and caverns', 'узбережжя, відкрите море, туманні й зів''ялі землі, печери', 'coasts, the open sea, fog, withered lands and caverns'),
  ('deserts and crystal lands', 'пустелі й кристалічні землі', 'deserts and crystal lands'),
  ('in a heatwave or ashfall', 'у спеку чи попелопад', 'in a heatwave or ashfall'),
  ('in snow or a blizzard', 'у сніг чи хуртовину', 'in snow or a blizzard'),
  ('in a thunderstorm', 'у грозу', 'in a thunderstorm'),
  ('in the rain', 'у дощ', 'in the rain'),
  ('in fog', 'у туман', 'in fog'),
  ('under bright skies or in a sandstorm', 'за ясного неба чи в піщану бурю', 'under bright skies or in a sandstorm'),
  ('now and then, and twice as often in this weather', 'інколи, а за такої погоди вдвічі частіше', 'now and then, and twice as often in this weather'),
  ('now and then, twice as often {0}', 'інколи, удвічі частіше {0}', 'now and then, twice as often {0}'),
  (' He pays nothing extra for a temper or a heart.', ' За гарт і серце він не доплачує.', ' He pays nothing extra for a temper or a heart.'),
  ('its element', 'її стихія', 'its element'),
  ('🔨 Dismantles into {0}{1}', '🔨 Розбирається на: {0}{1}', '🔨 Dismantles into {0}{1}'),
  ('🔨 Dismantles into {0}{1}.', '🔨 Розбирається на: {0}{1}.', '🔨 Dismantles into {0}{1}.'),
  (', and {0} one time in two', ', а в половині випадків і {0}', ', and {0} one time in two'),
  ('Hearts are rare finds without a tier: any of them goes into any weapon, shield or piece of armor. A weapon with a heart strikes again with its element now and then and leaves the foe open for a combo. Armor with a heart resists the element and makes your own blows of it a little stronger.', 'Серця — рідкісні знахідки без рангу: будь-яке можна вставити в будь-яку зброю, щит чи частину броні. Зброя із серцем інколи б''є ще раз своєю стихією й залишає ворога відкритим для комбо. Броня із серцем опирається стихії та трохи посилює ваші власні удари нею.', 'Hearts are rare finds without a tier: any of them goes into any weapon, shield or piece of armor. A weapon with a heart strikes again with its element now and then and leaves the foe open for a combo. Armor with a heart resists the element and makes your own blows of it a little stronger.'),
  ('You find them while you gather, about one in 40 finds, and on the monsters of the same lands. In its own weather a heart is found twice as often, and a weapon strikes with it twice as often.', 'Вони трапляються під час збирання, приблизно в одній знахідці з 40, і на монстрах тих самих країв. За своєї погоди серце трапляється вдвічі частіше, і зброя б''є ним удвічі частіше.', 'You find them while you gather, about one in 40 finds, and on the monsters of the same lands. In its own weather a heart is found twice as often, and a weapon strikes with it twice as often.'),
  ('One heart goes into one piece. A finished piece can get one later, or another one: open "Temper and heart" above.', 'В одну річ іде одне серце. Готовій речі можна дати серце й пізніше або замінити його: відкрийте «Гарт і серце» вгорі.', 'One heart goes into one piece. A finished piece can get one later, or another one: open "Temper and heart" above.'),
  ('No heart', 'Без серця', 'No heart'),
  ('One can be set into it later.', 'Серце можна вставити й пізніше.', 'One can be set into it later.'),
  ('found in {0}', 'де шукати: {0}', 'found in {0}'),
  ('You have nothing that takes a temper or a heart. Weapons, shields and armor do; jewelry and tools do not.', 'У вас немає нічого, що можна загартувати чи наділити серцем. Для цього годяться зброя, щити й броня, а прикраси та інструменти ні.', 'You have nothing that takes a temper or a heart. Weapons, shields and armor do; jewelry and tools do not.'),
  ('Set a heart into it', 'Вставити серце', 'Set a heart into it'),
  ('one heart, no skill needed', 'одне серце, навичка не потрібна', 'one heart, no skill needed'),
  ('The old heart is lost.', 'Старе серце буде втрачено.', 'The old heart is lost.'),
  ('its heart now', 'її серце зараз', 'its heart now'),
  ('Set the {0}', 'Вставити: {0}', 'Set the {0}'),
  ('Pick a heart', 'Оберіть серце', 'Pick a heart'),
  ('Temper and heart', 'Гарт і серце', 'Temper and heart'),
  ('Found in {0}, while gathering and on monsters. It has no tier: set it into any weapon, shield or piece of armor at the Melee, Ranged or Arcane Workshop, and the piece gets its element.', 'Де шукати: {0}. Трапляється під час збирання й на монстрах. Рангу не має: вставте його в будь-яку зброю, щит чи частину броні в майстерні зброї ближнього бою, дальнього бою чи чародійства, і річ отримає його стихію.', 'Found in {0}, while gathering and on monsters. It has no tier: set it into any weapon, shield or piece of armor at the Melee, Ranged or Arcane Workshop, and the piece gets its element.'),
  ('{0}{1} gold each at the Junk Dealer', '{0}{1} зол. за штуку в Лахмітника', '{0}{1} gold each at the Junk Dealer'),
  ('{0} {1} {2} material resource {3}', '{0} {1} {2} матеріал ресурс {3}', '{0} {1} {2} material resource {3}'),
  ('{0}, from level {1}', '{0}, від рівня {1}', '{0}, from level {1}'),
  ('Gathering in its lands ({0})', 'Збирання в його краях ({0})', 'Gathering in its lands ({0})'),
  ('In {0}: about one find in 40 brings one as well, and twice as many {1}. Any place to gather will do, whatever its tier.', 'Де: {0}. Приблизно одна знахідка з 40 приносить і його, а {1} їх удвічі більше. Годиться будь-яке місце для збирання, хоч би якого рангу.', 'In {0}: about one find in 40 brings one as well, and twice as many {1}. Any place to gather will do, whatever its tier.'),
  ('Monsters of its lands', 'Монстри його країв', 'Monsters of its lands'),
  ('One in 100 carries one, an ambusher one in 50, a boss one in 4. Monsters far below your level hardly ever do.', 'Його має один монстр зі 100, один із 50 монстрів із засідки й один бос із 4. Монстри, набагато слабші за ваш рівень, майже ніколи його не мають.', 'One in 100 carries one, an ambusher one in 50, a boss one in 4. Monsters far below your level hardly ever do.'),
  ('Set it into a weapon at the Melee, Ranged or Arcane Workshop: one blow in five strikes again with the element and leaves the foe open for a combo. Twice as often {0}.', 'Вставте його у зброю в майстерні ближнього бою, дальнього бою чи чародійства: кожен п''ятий удар б''є ще раз цією стихією й залишає ворога відкритим для комбо. Удвічі частіше {0}.', 'Set it into a weapon at the Melee, Ranged or Arcane Workshop: one blow in five strikes again with the element and leaves the foe open for a combo. Twice as often {0}.'),
  ('Shields and armor', 'Щити й броня', 'Shields and armor'),
  ('They resist the element, and your own blows of it get a little stronger.', 'Вони опираються стихії, а ваші власні удари нею стають трохи сильнішими.', 'They resist the element, and your own blows of it get a little stronger.'),
  ('Heart · no tier', 'Серце · без рангу', 'Heart · no tier'),
  ('<strong>When</strong>: while the piece is made, in the forge window, or later in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop. A piece from a shop or from a monster can be tempered too, and every one of the three benches takes every piece.', '<strong>Коли</strong>: поки річ робиться, у вікні кузні, або пізніше на вкладці <strong>«Гарт і серце»</strong> у майстернях зброї ближнього бою, дальнього бою й чародійства. Гартувати можна й річ із крамниці чи з монстра, і кожен із трьох верстатів бере будь-яку річ.', '<strong>When</strong>: while the piece is made, in the forge window, or later in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop. A piece from a shop or from a monster can be tempered too, and every one of the three benches takes every piece.'),
  ('✺ The six hearts: a piece with an element', '✺ Шість сердець: річ зі стихією', '✺ The six hearts: a piece with an element'),
  ('A <strong>heart</strong> is a rare find of the lands. It has no tier: the same heart is good in a piece of level 5 and in one of level 90. One heart goes into one weapon, shield or piece of armor and gives it an element.', '<strong>Серце</strong> — рідкісна знахідка країв. Рангу воно не має: те саме серце годиться і для речі 5 рівня, і для речі 90 рівня. Одне серце йде в одну зброю, щит чи частину броні й дає їй стихію.', 'A <strong>heart</strong> is a rare find of the lands. It has no tier: the same heart is good in a piece of level 5 and in one of level 90. One heart goes into one weapon, shield or piece of armor and gives it an element.'),
  ('Where you find it', 'Де шукати', 'Where you find it'),
  ('What doubles it', 'Коли вдвічі частіше', 'What doubles it'),
  ('<strong>In a weapon:</strong> about one blow in five strikes a second time with the element, for 20% of the blow with a two-handed weapon of the first tier and 40% with one of the last (one-handed weapons 60% of that). The resistance or the weak spot of the foe counts for the second strike. If no state is open on the foe, it opens one that your next skill can cash in: see Combat, Skill combos.', '<strong>У зброї:</strong> приблизно кожен п''ятий удар б''є вдруге цією стихією: на 20% удару для дворучної зброї першого рангу й на 40% для останнього (одноручна отримує 60% від цього). Для другого удару враховується опір або слабке місце ворога. Якщо на ворогові немає відкритого стану, удар відкриває його, і ваше наступне вміння може його розрядити: див. «Бій», «Комбо вмінь».', '<strong>In a weapon:</strong> about one blow in five strikes a second time with the element, for 20% of the blow with a two-handed weapon of the first tier and 40% with one of the last (one-handed weapons 60% of that). The resistance or the weak spot of the foe counts for the second strike. If no state is open on the foe, it opens one that your next skill can cash in: see Combat, Skill combos.'),
  ('<strong>In armor or a shield:</strong> resistance to the element, 5% at the first tier and 14% at the last, and 0.6% to 1.5% more damage with your own blows of that element. Small pieces give half.', '<strong>У броні чи щиті:</strong> опір стихії, 5% на першому рангу й 14% на останньому, а також від 0,6% до 1,5% більше шкоди від ваших власних ударів цією стихією. Малі частини дають половину.', '<strong>In armor or a shield:</strong> resistance to the element, 5% at the first tier and 14% at the last, and 0.6% to 1.5% more damage with your own blows of that element. Small pieces give half.'),
  ('<strong>Weather:</strong> in its own weather a heart in a weapon strikes twice as often, and you find that heart twice as often. Underground and in dungeons there is no weather.', '<strong>Погода:</strong> за своєї погоди серце у зброї б''є вдвічі частіше, і знаходите ви його теж удвічі частіше. Під землею та в підземеллях погоди немає.', '<strong>Weather:</strong> in its own weather a heart in a weapon strikes twice as often, and you find that heart twice as often. Underground and in dungeons there is no weather.'),
  ('<strong>Finding them:</strong> while you gather, about one find in 40 has a heart with it (faster hands do not find more of them in an hour). A monster carries the heart of its land one time in 100, an ambusher one in 50, a boss one in 4. Meadows have none. You can also buy and sell them at the Auction House.', '<strong>Де взяти:</strong> під час збирання приблизно одна знахідка з 40 приносить і серце (швидші руки не знаходять їх більше за годину). Монстр має серце свого краю один раз зі 100, монстр із засідки — один із 50, бос — один із 4. На луках їх немає. Їх також можна купувати й продавати в Аукціонному домі.', '<strong>Finding them:</strong> while you gather, about one find in 40 has a heart with it (faster hands do not find more of them in an hour). A monster carries the heart of its land one time in 100, an ambusher one in 50, a boss one in 4. Meadows have none. You can also buy and sell them at the Auction House.'),
  ('<strong>Setting it:</strong> while you craft a piece, in the forge window, it costs nothing extra. Later you do it in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop, for the same fee as a temper. It asks for no skill and teaches a little Enchanting.', '<strong>Як вставити:</strong> поки ви робите річ, у вікні кузні, це нічого не коштує. Пізніше це роблять на вкладці <strong>«Гарт і серце»</strong> у майстернях зброї ближнього бою, дальнього бою й чародійства за ту саму плату, що й гарт. Навичка не потрібна, а Зачарування трохи зростає.', '<strong>Setting it:</strong> while you craft a piece, in the forge window, it costs nothing extra. Later you do it in the <strong>Temper and heart</strong> tab of the Melee, Ranged and Arcane Workshop, for the same fee as a temper. It asks for no skill and teaches a little Enchanting.'),
  ('<strong>One piece, one heart.</strong> A new one takes the place of the old, and the old one is lost. Dismantling a piece saves its heart one time in two. Auto-dismantle and the orders of the town leave such pieces alone.', '<strong>Одна річ — одне серце.</strong> Нове заступає старе, а старе втрачається. Розбирання речі зберігає її серце в половині випадків. Авторозбирання та замовлення міста таких речей не чіпають.', '<strong>One piece, one heart.</strong> A new one takes the place of the old, and the old one is lost. Dismantling a piece saves its heart one time in two. Auto-dismantle and the orders of the town leave such pieces alone.'),
  ('<strong>Pieces that already have one:</strong> shops never sell them, but gear from bosses and from dungeon chests has a heart one time in four. You see it in the name: <em>Iron Sword of Rime</em>.', '<strong>Речі, що вже мають серце:</strong> у крамницях їх не буває, але спорядження з босів і зі скринь підземель має серце в одному випадку з чотирьох. Це видно з назви: <em>Залізний меч · серце інею</em>.', '<strong>Pieces that already have one:</strong> shops never sell them, but gear from bosses and from dungeon chests has a heart one time in four. You see it in the name: <em>Iron Sword of Rime</em>.'),
  ('Six Hearts', 'Шість сердець', 'Six Hearts'),
  ('Six new rare finds: Live Coal, Rime Shard, Storm Glass, Venom Rose, Night Pearl and Prism Splinter. They are hearts, and they have no tier. Set one into a weapon, a shield or a piece of armor, and the piece gets an element.', 'Шість нових рідкісних знахідок: Жива жарина, Скалка інею, Грозове скло, Отруйна троянда, Нічна перлина та Скалка призми. Це серця, і рангу вони не мають. Вставте серце у зброю, щит чи частину броні, і річ отримає стихію.', 'Six new rare finds: Live Coal, Rime Shard, Storm Glass, Venom Rose, Night Pearl and Prism Splinter. They are hearts, and they have no tier. Set one into a weapon, a shield or a piece of armor, and the piece gets an element.'),
  ('A weapon with a heart strikes a second time with its element, about one blow in five. The second strike can also open a combo state, so a hero without any fire skill can now set a foe alight.', 'Зброя із серцем б''є вдруге своєю стихією, приблизно кожен п''ятий удар. Другий удар може ще й відкрити стан для комбо, тож тепер підпалити ворога можна й без вогняних умінь.', 'A weapon with a heart strikes a second time with its element, about one blow in five. The second strike can also open a combo state, so a hero without any fire skill can now set a foe alight.'),
  ('Armor and shields with a heart resist the element, up to 14% for the big pieces of the last tier, and make your own blows of that element a little stronger.', 'Броня й щити із серцем опираються стихії, до 14% для великих частин останнього рангу, і трохи посилюють ваші власні удари цією стихією.', 'Armor and shields with a heart resist the element, up to 14% for the big pieces of the last tier, and make your own blows of that element a little stronger.'),
  ('Every heart has its lands. You find it there while you gather, about one find in 40, and on the monsters of that land: rarely on common ones, one time in four on bosses. The card of a place tells you which heart it has.', 'Кожне серце має свої краї. Там воно трапляється під час збирання, приблизно в одній знахідці з 40, і на монстрах того краю: на звичайних рідко, на босах — в одному випадку з чотирьох. Картка місця підкаже, яке серце там є.', 'Every heart has its lands. You find it there while you gather, about one find in 40, and on the monsters of that land: rarely on common ones, one time in four on bosses. The card of a place tells you which heart it has.'),
  ('Weather matters. In a thunderstorm Storm Glass strikes twice as often, and you find twice as much of it. Each heart has weather of its own.', 'Погода має значення. У грозу Грозове скло б''є вдвічі частіше, і знаходите ви його вдвічі більше. Кожне серце має свою погоду.', 'Weather matters. In a thunderstorm Storm Glass strikes twice as often, and you find twice as much of it. Each heart has weather of its own.'),
  ('Choose a heart in the forge window while you craft a piece, or set it later in the Temper and heart tab of the Melee, Ranged and Arcane Workshop. Any old piece can get one.', 'Оберіть серце у вікні кузні, поки робите річ, або вставте його пізніше на вкладці «Гарт і серце» у майстернях зброї ближнього бою, дальнього бою й чародійства. Годиться й будь-яка стара річ.', 'Choose a heart in the forge window while you craft a piece, or set it later in the Temper and heart tab of the Melee, Ranged and Arcane Workshop. Any old piece can get one.'),
  ('Gear from bosses and from dungeon chests comes with a heart one time in four. You see it in the name, as in Iron Sword of Rime. Shops sell only plain pieces.', 'Спорядження з босів і зі скринь підземель має серце в одному випадку з чотирьох. Це видно з назви, як-от «Залізний меч · серце інею». Крамниці продають лише прості речі.', 'Gear from bosses and from dungeon chests comes with a heart one time in four. You see it in the name, as in Iron Sword of Rime. Shops sell only plain pieces.'),
  ('Hearts can be sold, traded and auctioned like any other material. Dismantling a piece saves its heart one time in two, and auto-dismantle never touches a piece that has one.', 'Серця можна продавати, обмінювати й виставляти на аукціон, як і будь-який інший матеріал. Розбирання речі зберігає її серце в половині випадків, а авторозбирання ніколи не чіпає речей із серцем.', 'Hearts can be sold, traded and auctioned like any other material. Dismantling a piece saves its heart one time in two, and auto-dismantle never touches a piece that has one.'),
  ('The guide has a new page under Gathering & crafting: The six hearts.', 'У довіднику нова сторінка в розділі «Збиральництво й ремесла»: «Шість сердець».', 'The guide has a new page under Gathering & crafting: The six hearts.'),
  ('With a heart: {0}.', 'Із серцем: {0}.', 'With a heart: {0}.'),
  ('You set a {0} into your gear: {1}.', 'Ви вставляєте серце «{0}» у спорядження: {1}.', 'You set a {0} into your gear: {1}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.37.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (4)
with t(k, uk, src) as (values
  ('e_heart_none', '{0}: серце сюди не вставити', '{0} takes no heart'),
  ('e_heart_same', '{0}: таке серце вже є', '{0} has that heart already'),
  ('l_heart', '{0} у вашій зброї спалахує, шкода: {1}{2}{3}.', '{0} in your weapon flares up: {1}{2}{3}.'),
  ('l_heart_opens', '{0} у вашій зброї спалахує, шкода: {1}{2}{3}. {4}: стан «{5}».', '{0} in your weapon flares up: {1}{2}{3}. {4} is left {5}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.37.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (6)
with t(k, uk, src) as (values
  ('Live Coal', 'Жива жарина', 'Live Coal'),
  ('Rime Shard', 'Скалка інею', 'Rime Shard'),
  ('Storm Glass', 'Грозове скло', 'Storm Glass'),
  ('Venom Rose', 'Отруйна троянда', 'Venom Rose'),
  ('Night Pearl', 'Нічна перлина', 'Night Pearl'),
  ('Prism Splinter', 'Скалка призми', 'Prism Splinter')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.37.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
