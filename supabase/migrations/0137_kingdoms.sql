-- v0.20.0: kingdoms (world overhaul, stage 4).
--
-- Seven sides: six kingdoms at war and the neutral Free City of Ashcross. Every hero picks a side once
-- (free); changing later costs 500 gold per level and then waits 7 days. Each side has its own perks and
-- drawbacks (sides.fx). Perks that need later stages (open-world PvP, kingdom wars, neutral lands, home
-- roads) are stored now and switch on in those updates; the side cards say which.
--
-- Guilds: a guild belongs to its founder's side and only takes heroes of that side, unless it is
-- independent. A leader can declare independence (5,000 gold; free for guilds founded before this update
-- until Dec 27) and an independent guild can rejoin its leader's kingdom after 7 days for 5,000 gold when
-- every member belongs to it. Guilds founded by Ashcross heroes are independent from day one.
-- Re-runnable.

create table if not exists public.sides (
  id        text primary key,
  name      text not null,
  kind      text not null check (kind in ('kingdom', 'neutral')),
  dir       text not null,
  capital   text not null,
  towns     text not null,
  home_race text,
  color     text not null,
  crest     text not null,
  blurb     text not null,
  lore      text not null,
  advantage text not null,
  drawback  text not null,
  later     text not null default '',
  suits     text not null,
  fx        jsonb not null default '{}',
  sort      int not null default 0
);
alter table public.sides enable row level security;
drop policy if exists sides_read on public.sides;
create policy sides_read on public.sides for select using (true);
grant select on public.sides to anon, authenticated;

insert into public.sides (id, name, kind, dir, capital, towns, home_race, color, crest, blurb, lore, advantage, drawback, later, suits, fx, sort) values
('kaldmark', 'Kaldmark', 'kingdom', 'North: ice, storm peaks and fjords', 'Skarnhold', 'Rimeholt, Gallowsund', 'hrim', '#7fb2d9', '🪓',
 'A council of jarls descended from the empire''s northern legions.',
 'Honour is paid in blood and silver in Kaldmark. Its jarls believe the Crown of Vael belongs to whoever can hold it, and they mean to hold it. They are at war with Duskmere, whose dead crews sink their longships, and with Valdremar over the Iron Diadem.',
 'Shieldwall: +5% damage and HP in open-world PvP and siege battles, and a gold bounty for every enemy-kingdom hero you defeat.',
 'Poor trade: shop prices +10%, auction listing fee +2% of the price.',
 'The Shieldwall bonus and bounties start with open-world PvP.',
 'Fighters who want PvP and sieges',
 '{"pvp_pct":0.05,"pvp_bounty":1,"shop_pct":0.10,"auction_fee_add":0.02}', 1),
('duskmere', 'Duskmere', 'kingdom', 'North-east: drowned coast, fog isles and black reefs', 'Saltgrave', 'Wreckhollow, Pale Harbour', 'thornblood', '#5f8f86', '⚓',
 'Sea-lords who drowned with their fleet in the Thornfall and came back.',
 'Duskmere''s lords rule from sunken palaces and deal in salvage and souls. They are the only kingdom that shelters Thornblood openly. They raid Kaldmark''s ships and fight Sunreach for the pearl reefs of the north-east coast.',
 'Death''s bargain: losing a fight costs you no gold, and +10% shadow resistance.',
 'Pale bodies: healing power -10%.',
 '',
 'Players who push hard and die often',
 '{"no_death_gold":1,"res_shadow":0.10,"heal_pow":-0.10}', 2),
('sunreach', 'Sunreach Dominion', 'kingdom', 'East: desert, crystal fields and coast', 'Aurelis', 'Saltreach, Glasswater', 'human', '#e0b24a', '☀',
 'Merchant princes and crystal sages who own the sea routes.',
 'In Sunreach everything has a price, including loyalty. Its sages believe the Heartstone can be regrown from its shards, and they are buying every shard they can find. They owe Varnholt fifty years of weapons and refuse to pay, and they fight Duskmere for the reefs.',
 'Merchant charter: shop prices -10%, auction listing fee halved, postage free.',
 'Hired armies: -5% HP in open-world PvP and sieges, and crown garrisons 15% weaker.',
 'The PvP and garrison drawbacks start with open-world PvP and the kingdom wars.',
 'Traders, collectors and auction players',
 '{"shop_pct":-0.10,"auction_fee_mult":0.5,"free_postage":1,"pvp_hp_pct":-0.05,"garrison_pct":-0.15}', 3),
('varnholt', 'Varnholt', 'kingdom', 'South-east: volcanoes, ash and caverns', 'Emberdeep', 'Cinderfall, Grimgate', 'stonekin', '#d9733f', '⚒',
 'A forge-kingdom under the volcanoes, ruled by the Anvil Throne.',
 'Varnholt''s ember-iron is the only metal that burns the Thorn, and its smiths never let anyone forget it. It armed Sunreach for fifty years and was never paid, and it holds the line against the Thornwild with the Covenant, each blaming the other when it breaks.',
 'Forge-crown: crafting about 15% faster, Smith upgrades 10% cheaper.',
 'Mountain-bred: travel on roads between lands 10% slower.',
 '',
 'Crafters and tanks',
 '{"craft_speed":0.15,"smith_pct":-0.10,"road_pct":0.10}', 4),
('sylvarran', 'Sylvarran Covenant', 'kingdom', 'West: fens, fungal woods and fog', 'Lirethal', 'Mossgrave, Fenhollow', 'sylvan', '#6fae5f', '🌿',
 'Druids and grove-wardens who grow living walls instead of building stone ones.',
 'The Covenant believes the Thorn can be tamed rather than burned, which every other kingdom calls heresy. Valdremar''s knights burn its forests, and the Covenant hangs them from the trees. It guards the Thornwild border beside Varnholt.',
 'Living groves: gathering yields 15% more, alchemy about 15% faster, healing power +5%.',
 'Mistrusted: 10% less gold from monsters.',
 '',
 'Gatherers, alchemists and healers',
 '{"gather_pct":0.15,"alchemy_speed":0.15,"heal_pow":0.05,"gold_pct":-0.10}', 5),
('valdremar', 'Valdremar', 'kingdom', 'North-west: green highlands and old imperial roads', 'Crownwatch', 'Oathford, Greymantle', 'human', '#b0485a', '⚜',
 'Knights who still keep imperial law and mean to restore the Empire.',
 'Valdremar believes the Empire of Vael must be restored, by force if needed. Its roads are the best in the world and its courts burn heretics. It wars with the Covenant over the burning of the groves and with Kaldmark over the Iron Diadem.',
 'Oathsworn: +5% max HP and +10% healing power, and travel 10% faster on its own roads.',
 'Crown tithe: 5% of gold from monsters goes to the crown.',
 'The faster travel on its own roads starts with the new world map.',
 'Healers, tanks and steady questers',
 '{"hp_pct":0.05,"heal_pow":0.10,"own_road_pct":-0.10,"gold_pct":-0.05}', 6),
('ashcross', 'Free City of Ashcross', 'neutral', 'Centre: the crater rim around the dead Heartstone', 'Ashcross', 'Waystone, Lastlight', null, '#a89f91', '⚖',
 'A free city of exiles, deserters and traders, bound by the Accord of Ashes.',
 'No crown, no allies, no laws outside the walls. Ashcross was built on the crater rim after the crowns agreed that none of them may hold the lands around the dead Heartstone. Every kingdom suspects it of trading with the others, and its people say the Heartstone still hums at night.',
 'Free trade and rich lands: +10% XP and gold in the neutral lands, no crown tax, and only neutrals can take the Ashcross bounty contracts. Guilds are independent from day one.',
 'No protection: no kingdom to shield you and no allies; anyone may attack you outside cities.',
 'The neutral lands, contracts and open-world PvP arrive with the new world map and open-world PvP.',
 'Risk-takers and solo players',
 '{"neutral_xp_pct":0.10,"neutral_gold_pct":0.10}', 7)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, dir = excluded.dir, capital = excluded.capital,
  towns = excluded.towns, home_race = excluded.home_race, color = excluded.color, crest = excluded.crest, blurb = excluded.blurb,
  lore = excluded.lore, advantage = excluded.advantage, drawback = excluded.drawback, later = excluded.later,
  suits = excluded.suits, fx = excluded.fx, sort = excluded.sort;

alter table public.characters add column if not exists side text references public.sides(id);
alter table public.characters add column if not exists side_since timestamptz;
comment on column public.characters.side is 'v0.20.0: the hero''s kingdom or the neutral state (null until chosen once with choose_side).';

alter table public.guilds add column if not exists side text references public.sides(id);
alter table public.guilds add column if not exists independent boolean not null default false;
alter table public.guilds add column if not exists side_changed_at timestamptz;
alter table public.guilds add column if not exists free_independence_until timestamptz;
comment on column public.guilds.side is 'v0.20.0: the kingdom the guild belongs to (its founder''s side); ignored while independent.';

-- Guilds that exist now: free independence for two weeks; they take their side when their leader picks one.
update public.guilds set free_independence_until = timestamptz '2026-12-27 23:59:59+00'
 where free_independence_until is null and created_at < now();

create or replace function public.side_change_cost(p_level int) returns int language sql immutable as $$ select 500 * greatest(1, p_level) $$;
create or replace function public.side_change_days() returns int language sql immutable as $$ select 7 $$;
create or replace function public.guild_independence_cost() returns int language sql immutable as $$ select 5000 $$;

-- A side number for a hero (0 for no side or no such number).
create or replace function public.side_fx(cid uuid, k text) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select case when jsonb_typeof(s.fx -> k) = 'number' then (s.fx ->> k)::numeric end
                     from public.characters c join public.sides s on s.id = c.side where c.id = cid), 0)
$$;

-- Race numbers and side numbers share the stat hooks that v0.19.6 put in (attributes, HP, gold, XP,
-- resistances, healing power, bag, mounts, walking): race_fx now adds the side's number.
create or replace function public.race_fx(cid uuid, k text) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce((select case when jsonb_typeof(r.fx -> k) = 'number' then (r.fx ->> k)::numeric end
                     from public.characters c join public.races r on r.id = c.race where c.id = cid), 0)
       + case when k = 'pt_per10' then 0 else public.side_fx(cid, k) end
$$;

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------ perks in the economy
-- Losing a fight: Duskmere drops no gold.
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
$a$    b.gold := -(c.gold / 10);$a$,
$b$    b.gold := case when public.side_fx(c.id, 'no_death_gold') > 0 then 0 else -(c.gold / 10) end;  /* v0200 side */$b$);

-- Crafting speed (Varnholt) and alchemy speed (Covenant).
select pg_temp.patch(p.oid::regprocedure,
$a$public.train_bonus(c.id, 'craft_speed', r.prof) end);$a$,
$b$public.train_bonus(c.id, 'craft_speed', r.prof) end
                            + public.side_fx(c.id, 'craft_speed') + case when r.prof = 'alchemy' then public.side_fx(c.id, 'alchemy_speed') else 0 end);  /* v0200 side */$b$)
  from pg_proc p where p.proname = 'craft' and p.pronamespace = 'public'::regnamespace;

-- Gathering yield (Covenant).
select pg_temp.patch('public.gather_finish(uuid)'::regprocedure,
$a$      n := least(n, free);$a$,
$b$      n := least(n + floor(n * public.side_fx(cid, 'gather_pct') + random())::int, free);  /* v0200 side */$b$);

-- Road travel between lands (Varnholt slower).
select pg_temp.patch(p.oid::regprocedure,
$a$* (1 - ms));$a$,
$b$* (1 - ms) * greatest(0.5, 1 + public.side_fx(cid, 'road_pct')));  /* v0200 side */$b$)
  from pg_proc p where p.proname = 'journey_leg_untolled' and p.pronamespace = 'public'::regnamespace;

-- Smith upgrades (Varnholt cheaper).
create or replace function public.upgrade_cost(i public.inventory, t public.item_templates) returns int
language sql stable as $$
  select least(2147483647, ceil(public.upgrade_cost_v0110(i, t)::numeric * 2.0
                                * greatest(0.5, 1 + public.side_fx(i.character_id, 'smith_pct'))))::int
$$;

-- Auction listing fee (Kaldmark +2 points, Sunreach halved).
create or replace function public.side_auction_fee(cid uuid, p_price int) returns int
language sql stable security definer set search_path = public as $$
  select greatest(1, ceil(public.auction_fee(p_price)
                          * coalesce(nullif(public.side_fx(cid, 'auction_fee_mult'), 0), 1)
                          + p_price::numeric * public.side_fx(cid, 'auction_fee_add')))::int
$$;
select pg_temp.patch(p.oid::regprocedure, $a$fee := public.auction_fee(p_price);$a$, $b$fee := public.side_auction_fee(c.id, p_price);  /* v0200 side */$b$)
  from pg_proc p where p.proname = 'auction_list_core' and p.pronamespace = 'public'::regnamespace;
select pg_temp.patch('public.auction_list_resource(text,integer,integer)'::regprocedure,
$a$fee := public.auction_fee(total::int);$a$, $b$fee := public.side_auction_fee(c.id, total::int);  /* v0200 side */$b$);

-- Shop prices (Kaldmark +10%, Sunreach -10%): settled after the purchase, before the city tax.
create or replace function public.side_shop(cid uuid, spent bigint) returns void
language plpgsql security definer set search_path = public as $$
declare d bigint; g bigint;
begin
  if spent <= 0 then return; end if;
  d := round(spent * public.side_fx(cid, 'shop_pct'));
  if d = 0 then return; end if;
  select gold into g from public.characters where id = cid for update;
  if d > 0 and g < d then
    raise exception 'Your kingdom''s traders add % gold to that price', d using detail = public.err_ev('e_side_shop_extra', jsonb_build_array(d));
  end if;
  update public.characters set gold = gold - d where id = cid;
end $$;

create or replace function public.buy_item(p_item text, p_count integer default 1) returns integer
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); g0 bigint; r int; spent bigint;
begin
  perform public.city_gate_check(c.id);
  g0 := c.gold;
  r := public.buy_item_untaxed(p_item, p_count);
  spent := g0 - (select gold from public.characters where id = c.id);
  perform public.side_shop(c.id, spent);  /* v0200 side */
  perform public.city_tax(c.id, spent, 'shop_tax');
  return r;
end $$;

create or replace function public.buy_consumable(p_id text, p_qty integer) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); g0 bigint; spent bigint;
begin
  perform public.city_gate_check(c.id);
  g0 := c.gold;
  perform public.buy_consumable_untaxed(p_id, p_qty);
  spent := g0 - (select gold from public.characters where id = c.id);
  perform public.side_shop(c.id, spent);  /* v0200 side */
  perform public.city_tax(c.id, spent, 'shop_tax');
end $$;

-- Postage (Sunreach free).
select pg_temp.patch('public.mail_send(text,text,text,text,bigint[],jsonb,integer)'::regprocedure,
$a$  fee := case when parcel then public.mail_parcel_fee(stacks) else public.mail_letter_fee() end;$a$,
$b$  fee := case when parcel then public.mail_parcel_fee(stacks) else public.mail_letter_fee() end;
  if public.side_fx(c.id, 'free_postage') > 0 then fee := 0; end if;  /* v0200 side */$b$);
select pg_temp.patch('public.mail_state()'::regprocedure,
$a$'keep_days', public.mail_keep_days());$a$,
$b$'keep_days', public.mail_keep_days(), 'free_postage', public.side_fx(c.id, 'free_postage') > 0);$b$);

-- ------------------------------------------------------------------ choosing and changing sides
create or replace function public.side_set(c public.characters, p_side text) returns void
language plpgsql security definer set search_path = public as $$
declare s public.sides; g public.guilds; m public.guild_members;
begin
  select * into s from public.sides where id = p_side;
  update public.characters set side = s.id, side_since = now() where id = c.id;
  -- A guild that has no side yet takes its leader's side.
  select gm.* into m from public.guild_members gm where gm.character_id = c.id;
  if m.character_id is not null and m.rank = 'leader' then
    update public.guilds set side = s.id, independent = independent or s.kind = 'neutral'
     where id = m.guild_id and side is null;
  end if;
end $$;

create or replace function public.choose_side(p_side text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); s public.sides;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.side is not null then raise exception 'You already chose your side' using detail = public.err_ev('e_side_already_chosen', '[]'::jsonb); end if;
  select * into s from public.sides where id = p_side;
  if s.id is null then raise exception 'There is no such side' using detail = public.err_ev('e_unknown_side', '[]'::jsonb); end if;
  perform public.side_set(c, s.id);
  perform public.write_log(c.id, 'info', case when s.kind = 'neutral' then format('You swore to no crown. You are a free citizen of %s.', s.name)
                                         else format('You swore your oath to %s.', s.name) end);
end $$;

-- Change sides later: 500 gold per level, at most once every 7 days, from any city. A kingdom guild of
-- another side is left; a guild leader has to hand the guild on or make it independent first.
create or replace function public.change_side(p_side text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); s public.sides; cost int; m public.guild_members; g public.guilds;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.side is null then raise exception 'Choose your side first' using detail = public.err_ev('e_choose_side_first', '[]'::jsonb); end if;
  select * into s from public.sides where id = p_side;
  if s.id is null then raise exception 'There is no such side' using detail = public.err_ev('e_unknown_side', '[]'::jsonb); end if;
  if s.id = c.side then raise exception 'You already belong to %', s.name using detail = public.err_ev('e_side_same', jsonb_build_array(s.name)); end if;
  if not exists (select 1 from public.zones where id = c.location and city) and not exists (select 1 from public.settlements where zone = c.location and type in ('village', 'city')) then
    raise exception 'You can change sides only in a city' using detail = public.err_ev('e_side_change_city', '[]'::jsonb);
  end if;
  if c.side_since is not null and c.side_since > now() - make_interval(days => public.side_change_days()) then
    raise exception 'You can change sides again in % days', ceil(extract(epoch from (c.side_since + make_interval(days => public.side_change_days()) - now())) / 86400)
      using detail = public.err_ev('e_side_change_wait', jsonb_build_array(ceil(extract(epoch from (c.side_since + make_interval(days => public.side_change_days()) - now())) / 86400)));
  end if;
  cost := public.side_change_cost(c.level);
  if c.gold < cost then raise exception 'Changing sides costs % gold', cost using detail = public.err_ev('e_side_change_cost', jsonb_build_array(cost)); end if;
  select gm.* into m from public.guild_members gm where gm.character_id = c.id;
  if m.character_id is not null then
    select * into g from public.guilds where id = m.guild_id;
    if not g.independent and g.side is distinct from s.id then
      if m.rank = 'leader' then
        raise exception 'Hand your guild to someone else or make it independent first' using detail = public.err_ev('e_side_change_leader', '[]'::jsonb);
      end if;
      delete from public.guild_members where character_id = c.id;
      perform public.guild_note(g.id, format('%s left the guild to join %s.', c.name, s.name));
    end if;
  end if;
  update public.characters set gold = gold - cost where id = c.id;
  perform public.side_set(c, s.id);
  perform public.write_log(c.id, 'info', format('You left %s for %s, for %s gold.', (select name from public.sides where id = c.side), s.name, cost));
end $$;

create or replace function public.admin_set_side(p_char uuid, p_side text) returns void
language plpgsql security definer set search_path = public as $$
declare who uuid := public.admin_require(); c public.characters;
begin
  select * into c from public.characters where id = p_char;
  if c.id is null then raise exception 'No such hero' using detail = public.err_ev('e_no_such_hero', '[]'::jsonb); end if;
  if p_side is not null and not exists (select 1 from public.sides where id = p_side) then
    raise exception 'There is no such side' using detail = public.err_ev('e_unknown_side', '[]'::jsonb);
  end if;
  if p_side is null then
    update public.characters set side = null, side_since = null where id = c.id;
  else
    perform public.side_set(c, p_side);
    update public.characters set side_since = null where id = c.id;   -- an admin change doesn't start the 7 days
  end if;
  perform public.admin_note(who, c, 'side', format('side %s -> %s', coalesce(c.side, 'none'), coalesce(p_side, 'none')));
end $$;

-- ------------------------------------------------------------------ kingdom guilds
-- Who may join: an independent guild or a guild with no side yet takes anyone; a kingdom guild only its own side.
create or replace function public.guild_side_ok(p_guild uuid, p_char uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select g.independent or g.side is null or g.side is not distinct from c.side
                     from public.guilds g, public.characters c where g.id = p_guild and c.id = p_char), false)
$$;

select pg_temp.patch('public.guild_join_now(uuid,uuid)'::regprocedure,
$a$  select count(*) into n from public.guild_members where guild_id = p_guild;$a$,
$b$  if not public.guild_side_ok(p_guild, p_char) then  /* v0200 sides */
    raise exception '% only takes heroes of %', (select name from public.guilds where id = p_guild), (select s.name from public.guilds g join public.sides s on s.id = g.side where g.id = p_guild)
      using detail = public.err_ev('e_guild_other_side', jsonb_build_array((select name from public.guilds where id = p_guild), (select s.name from public.guilds g join public.sides s on s.id = g.side where g.id = p_guild)));
  end if;
  select count(*) into n from public.guild_members where guild_id = p_guild;$b$);

select pg_temp.patch('public.guild_invite(uuid)'::regprocedure,
$a$  if exists (select 1 from public.guild_members where character_id = t.id) then raise exception '% is already in a guild'$a$,
$b$  if not public.guild_side_ok(m.guild_id, t.id) then  /* v0200 sides */
    raise exception '% belongs to another side', t.name using detail = public.err_ev('e_hero_other_side', jsonb_build_array(t.name));
  end if;
  if exists (select 1 from public.guild_members where character_id = t.id) then raise exception '% is already in a guild'$b$);

select pg_temp.patch('public.guild_found(text,text,text)'::regprocedure,
$a$  insert into public.guilds (name, tag, motto, founded_in) values (nm, tg, left(btrim(coalesce(p_motto, '')), 140), c.location)
    returning id into g;$a$,
$b$  if c.side is null then raise exception 'Choose your side first' using detail = public.err_ev('e_choose_side_first', '[]'::jsonb); end if;  /* v0200 sides */
  insert into public.guilds (name, tag, motto, founded_in, side, independent)
  values (nm, tg, left(btrim(coalesce(p_motto, '')), 140), c.location, c.side, (select kind = 'neutral' from public.sides where id = c.side))
    returning id into g;$b$);

-- Members show their side in the guild roster.
select pg_temp.patch('public.my_guild()'::regprocedure,
$a$jsonb_build_object('id', x.id, 'name', x.name, 'level', x.level, 'class', x.class,
                  'rank', gm.rank,$a$,
$b$jsonb_build_object('id', x.id, 'name', x.name, 'level', x.level, 'class', x.class, 'side', x.side,
                  'rank', gm.rank,$b$);
select pg_temp.patch('public.my_guild()'::regprocedure,
$a$    'my_requests', '[]'::jsonb);$a$,
$b$    'my_requests', '[]'::jsonb,
    'independence_cost', case when g.free_independence_until > now() then 0 else public.guild_independence_cost() end,
    'rejoin_at', case when g.independent and g.side_changed_at is not null then g.side_changed_at + make_interval(days => public.side_change_days()) end);$b$);

-- The guild list shows each guild's side.
select pg_temp.patch('public.guild_list(text)'::regprocedure,
$a$'open', g.open,
      'created_at', g.created_at,$a$,
$b$'open', g.open,
      'created_at', g.created_at, 'side', g.side, 'independent', g.independent,$b$);

-- The leader breaks away from the kingdom.
create or replace function public.guild_declare_independence() returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('leader'); g public.guilds; cost int; who text;
begin
  select * into g from public.guilds where id = m.guild_id for update;
  if g.independent then raise exception 'Your guild is already independent' using detail = public.err_ev('e_guild_already_independent', '[]'::jsonb); end if;
  cost := case when g.free_independence_until > now() then 0 else public.guild_independence_cost() end;
  if cost > 0 and g.treasury < cost and (select gold from public.characters where id = m.character_id) < cost then
    raise exception 'Breaking away costs % gold (from the treasury or your purse)', cost using detail = public.err_ev('e_guild_independence_cost', jsonb_build_array(cost));
  end if;
  if cost > 0 then
    if g.treasury >= cost then update public.guilds set treasury = treasury - cost where id = g.id;
    else update public.characters set gold = gold - cost where id = m.character_id; end if;
  end if;
  update public.guilds set independent = true, side_changed_at = now() where id = g.id;
  select name into who from public.characters where id = m.character_id;
  perform public.guild_note(g.id, format('%s declared the guild independent. It answers to no crown now.', who));
  perform public.system_chat(format('%s [%s] broke away from %s and is now independent.', g.name, g.tag,
    coalesce((select name from public.sides where id = g.side), 'its kingdom')));
end $$;

-- An independent guild swears to its leader's kingdom (7 days after breaking away, 5,000 gold, all members of that side).
create or replace function public.guild_join_kingdom() returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('leader'); g public.guilds; c public.characters; s public.sides; odd int;
begin
  select * into g from public.guilds where id = m.guild_id for update;
  select * into c from public.characters where id = m.character_id;
  select * into s from public.sides where id = c.side;
  if not g.independent then raise exception 'Your guild already serves a kingdom' using detail = public.err_ev('e_guild_not_independent', '[]'::jsonb); end if;
  if s.id is null or s.kind <> 'kingdom' then raise exception 'You must belong to a kingdom to swear your guild to it' using detail = public.err_ev('e_guild_need_kingdom', '[]'::jsonb); end if;
  if g.side_changed_at is not null and g.side_changed_at > now() - make_interval(days => public.side_change_days()) then
    raise exception 'Your guild can swear to a kingdom again % days after breaking away', public.side_change_days()
      using detail = public.err_ev('e_guild_rejoin_wait', jsonb_build_array(public.side_change_days()));
  end if;
  select count(*) into odd from public.guild_members gm join public.characters x on x.id = gm.character_id
   where gm.guild_id = g.id and x.side is distinct from s.id;
  if odd > 0 then
    raise exception '% members don''t belong to %', odd, s.name using detail = public.err_ev('e_guild_members_other_side', jsonb_build_array(odd, s.name));
  end if;
  if g.treasury < public.guild_independence_cost() and c.gold < public.guild_independence_cost() then
    raise exception 'Swearing to a kingdom costs % gold (from the treasury or your purse)', public.guild_independence_cost()
      using detail = public.err_ev('e_guild_rejoin_cost', jsonb_build_array(public.guild_independence_cost()));
  end if;
  if g.treasury >= public.guild_independence_cost() then update public.guilds set treasury = treasury - public.guild_independence_cost() where id = g.id;
  else update public.characters set gold = gold - public.guild_independence_cost() where id = c.id; end if;
  update public.guilds set independent = false, side = s.id, side_changed_at = now(), free_independence_until = null where id = g.id;
  perform public.guild_note(g.id, format('%s swore the guild to %s.', c.name, s.name));
  perform public.system_chat(format('%s [%s] swore its banners to %s.', g.name, g.tag, s.name));
end $$;

revoke execute on function public.side_fx(uuid, text), public.side_set(public.characters, text), public.guild_side_ok(uuid, uuid),
  public.side_shop(uuid, bigint), public.side_auction_fee(uuid, integer) from public, anon, authenticated;
revoke execute on function public.choose_side(text), public.change_side(text), public.admin_set_side(uuid, text),
  public.guild_declare_independence(), public.guild_join_kingdom() from public, anon;
grant execute on function public.choose_side(text), public.change_side(text), public.admin_set_side(uuid, text),
  public.guild_declare_independence(), public.guild_join_kingdom() to authenticated;

-- ------------------------------------------------------------------ translations
select pg_temp.patch('public.admin_tr_content()'::regprocedure,
$a$      union all select 'NPCs & quests', name, 'Tavern companion' from public.mercenaries$a$,
$b$      union all select 'Hero & races', name, 'Side: ' || id from public.sides
      union all select 'Hero & races', blurb, 'Side: ' || name from public.sides
      union all select 'Hero & races', lore, 'Side lore: ' || name from public.sides
      union all select 'Hero & races', advantage, 'Side advantage: ' || name from public.sides
      union all select 'Hero & races', drawback, 'Side drawback: ' || name from public.sides
      union all select 'Hero & races', later, 'Side later: ' || name from public.sides where later <> ''
      union all select 'Hero & races', dir, 'Side lands: ' || name from public.sides
      union all select 'Hero & races', suits, 'Side suits: ' || name from public.sides
      union all select 'NPCs & quests', name, 'Tavern companion' from public.mercenaries$b$);
