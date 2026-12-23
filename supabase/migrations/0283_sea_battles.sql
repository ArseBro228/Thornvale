-- "Battles at Sea" (Arsen, 2026-12-23: "somehow provide new system to have your own ships, sea battles and etc, that combined with sea travels").
-- Guns for every ship, the Brig, a build with a hidden hold, corsairs and sea monsters among the things the lookout sees, and battles in turns with four posts, one for every
-- hero aboard. Boarding is an ordinary party fight on their deck. Re-runnable; stands on 0278_ships.sql.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Guns, the Brig and the Sly build
-- ---------------------------------------------------------------------------------------------------------------
alter table public.ship_hulls add column if not exists guns int not null default 0;
update public.ship_hulls h set guns = v.n, open = h.open or h.id = 'brig'
  from (values ('skiff', 2), ('cutter', 4), ('brig', 10), ('frigate', 24), ('galleon', 32)) v(id, n) where v.id = h.id;

-- hidden: the part of the loss that the hidden hold saves when somebody beats the ship.
alter table public.ship_builds add column if not exists hidden numeric not null default 0;
insert into public.ship_builds (id, sort, name, blurb, pace, hold, hp, rough, hidden) values
  ('sly', 5, 'Sly', 'A second hold behind the first: whoever beats you finds only a tenth of the cargo. 4% faster, 10% less room, 8% less hull.', 1.04, 0.9, 0.92, 0, 0.6)
on conflict (id) do update set sort = excluded.sort, name = excluded.name, blurb = excluded.blurb, pace = excluded.pace, hold = excluded.hold, hp = excluded.hp, rough = excluded.rough, hidden = excluded.hidden;

-- guns: how many of them fit, as a part of what the hull carries. blow: how hard one hits. far: how well they hit side by side, one, two and three steps away.
create table if not exists public.ship_guns (id text primary key, sort int not null, name text not null, blurb text not null, guns numeric not null, blow numeric not null, far numeric[] not null);
insert into public.ship_guns (id, sort, name, blurb, guns, blow, far) values
  ('cannon', 1, 'Cannons', 'Good at every distance, best from near.', 1, 1, '{1.3,1.15,0.9,0.6}'),
  ('long', 2, 'Long guns', 'A fifth fewer of them, but they hit from far away as well as from near.', 0.8, 1.2, '{1,1.1,1.25,1.2}'),
  ('smasher', 3, 'Smashers', 'Short and few, and terrible from near. From far away they mostly scare the fish.', 0.7, 1.55, '{1.45,1.2,0.65,0.25}')
on conflict (id) do update set sort = excluded.sort, name = excluded.name, blurb = excluded.blurb, guns = excluded.guns, blow = excluded.blow, far = excluded.far;

-- What the metal of the guns does, on top of its tier. The words are those of its temper.
--   dmg, round, chain, grape: more of everything, of that shot · near, far: more from near, from far · first: the first volley · twice: a volley is sometimes fired again
--   clear: ink and smoke do not spoil the aim · side: more from turning the side · mend: hull that comes back every turn · blind: they hit less · board: better boarders
--   fear: a hit in the hull costs them a sailor too · burn: the shot burns for two turns
create table if not exists public.ship_gun_natures (id text primary key references public.resources (id), word text not null, does text not null, fx jsonb not null default '{}'::jsonb);
insert into public.ship_gun_natures (id, word, does, fx)
select v.id, coalesce((select t.word from public.tempers t where t.id = v.id), v.word), v.does, v.fx::jsonb from (values
  ('ingot_1', 'Lively', 'Quick to load: one volley in eight is fired twice.', '{"twice": 0.12}'),
  ('ingot_2', 'Honest', '6% more damage.', '{"dmg": 0.06}'),
  ('ingot_3', 'Pure', 'Burns without smoke: ink and fog do not spoil the aim.', '{"clear": 1, "dmg": 0.02}'),
  ('ingot_4', 'Heavy', 'Round shot does 12% more.', '{"round": 0.12}'),
  ('ingot_5', 'True', '14% more from two steps away or further.', '{"far": 0.14}'),
  ('ingot_6', 'Angry', 'The first volley of a battle does half as much again.', '{"first": 0.5}'),
  ('ingot_7', 'Barbed', 'Chain shot tears 16% more.', '{"chain": 0.16}'),
  ('ingot_8', 'Hungry', 'Grapeshot takes 16% more.', '{"grape": 0.16}'),
  ('ingot_9', 'Swift', 'Turning the side gives a third more.', '{"side": 0.15}'),
  ('ingot_10', 'Living', 'The recoil settles the planks: 1 hull comes back every turn.', '{"mend": 1}'),
  ('ingot_11', 'Merciless', 'A hit in the hull costs them a sailor as well.', '{"fear": 1}'),
  ('ingot_12', 'Moonlit', '12% more from one step away or side by side.', '{"near": 0.12}'),
  ('ingot_13', 'Radiant', 'The flash blinds their gunners: they hit 8% less.', '{"blind": 0.08}'),
  ('ingot_14', 'Proud', 'Your boarders fight better when these guns stand behind them.', '{"board": 0.1, "dmg": 0.03}'),
  ('ingot_15', 'Steadfast', '10% more damage.', '{"dmg": 0.1}'),
  ('ingot_16', 'Primal', 'Round shot does 10% more, and a hit costs them a sailor as well.', '{"round": 0.1, "fear": 1}'),
  ('ingot_17', 'Shrouded', 'The shot burns: a hit in the hull goes on hurting for two turns.', '{"burn": 3}'),
  ('ingot_18', 'Titanic', '10% more damage, and one volley in eight is fired twice.', '{"dmg": 0.1, "twice": 0.12}')) v(id, word, does, fx)
 where exists (select 1 from public.resources r where r.id = v.id)
on conflict (id) do update set word = excluded.word, does = excluded.does, fx = excluded.fx;

insert into public.combat_tune (key, val) values
  ('ship_gun_bars', 3),         -- ingots for one gun
  ('ship_gun_gold', 0.1),       -- gold for a new set of guns, as a part of the shipwrights' gold
  ('ship_turn', 45),            -- seconds for the orders of one turn of a battle
  ('ship_shy', 1.4)             -- corsairs keep away from a ship that much stronger than they are
on conflict (key) do nothing;

alter table public.ships add column if not exists guns text references public.ship_guns (id);
alter table public.ships add column if not exists gun_metal text references public.resources (id);
-- What the mates do when they are attacked and nobody is awake: get away, or fight it out.
alter table public.ships add column if not exists mood text not null default 'run';
do $$ begin
  alter table public.ships drop constraint if exists ships_mood_check; alter table public.ships add constraint ships_mood_check check (mood in ('run', 'fight'));
  alter table public.ships drop constraint if exists ships_state_check; alter table public.ships add constraint ships_state_check check (state in ('building', 'docked', 'anchored', 'sailing', 'coming', 'battle'));
end $$;

alter table public.sea_log add column if not exists fights int not null default 0;
alter table public.sea_log add column if not exists wins int not null default 0;

-- The guns of a ship: how many, how hard all of them together hit, and what their metal does.
create or replace function public.ship_broadside(s public.ships) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('kind', g.id, 'metal', s.gun_metal, 'n', q.n, 'blow', round(q.n * g.blow * (6 + 1.6 * public.tier_pow(r.tier)))::int, 'far', to_jsonb(g.far), 'fx', coalesce(x.fx, '{}'::jsonb))
    from public.ship_guns g join public.ship_hulls h on h.id = s.hull join public.resources r on r.id = s.gun_metal left join public.ship_gun_natures x on x.id = s.gun_metal
    cross join lateral (select greatest(1, round(h.guns * g.guns))::int n) q
   where g.id = s.guns
$$;
create or replace function public.ship_gun_count(p_hull text, p_kind text) returns integer language sql stable security definer set search_path to 'public' as $$
  select greatest(1, round(h.guns * g.guns))::int from public.ship_hulls h, public.ship_guns g where h.id = p_hull and g.id = p_kind
$$;

-- A new set of guns for a ship in this harbour. Half of the old metal comes back.
create or replace function public.ship_arm(p_ship bigint, p_kind text, p_metal text) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.port_hero('shipyard'); s public.ships := public.ship_docked(c, p_ship); h public.ship_hulls; g public.ship_guns; back int; bars numeric := public.ct('ship_gun_bars');
begin
  select * into g from public.ship_guns where id = p_kind;
  if g.id is null or not exists (select 1 from public.ship_gun_natures where id = p_metal) then raise exception 'The shipwrights do not build that' using detail = public.err_ev('e_ship_unknown', '[]'::jsonb); end if;
  if s.guns = p_kind and s.gun_metal = p_metal then raise exception 'It is made of that already' using detail = public.err_ev('e_ship_same', '[]'::jsonb); end if;
  select * into h from public.ship_hulls where id = s.hull;
  perform public.ship_pay(c, ceil(h.gold * public.ct('ship_gun_gold'))::bigint);
  perform public.ship_need(c, jsonb_build_object(p_metal, ceil(public.ship_gun_count(s.hull, p_kind) * bars)::int));
  update public.ships set guns = p_kind, gun_metal = p_metal where id = s.id;
  back := case when s.guns is null then 0 else floor(public.ship_gun_count(s.hull, s.guns) * bars / 2) end;
  if back > 0 then perform set_config('tv.restore', 'on', true); perform public.res_add(c.id, s.gun_metal, back); perform set_config('tv.restore', '', true); end if;
  perform public.write_log(c.id, 'info', format('%s has guns now: %s × %s, cast from %s.', s.name, public.ship_gun_count(s.hull, p_kind), g.name, (select name from public.resources where id = p_metal)));
end $$;
select pg_temp.patch('public.ship_break(bigint)', $a$  perform set_config('tv.restore', '', true);
  if early$a$, $b$  if s.guns is not null then perform public.res_add(c.id, s.gun_metal, floor(public.ship_gun_count(s.hull, s.guns) * public.ct('ship_gun_bars') / 2)::int); end if;   /* sea battles */
  perform set_config('tv.restore', '', true);
  if early$b$);

create or replace function public.ship_mood(p_ship bigint, p_mood text) returns void language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); s public.ships := public.ship_of(c.id, p_ship);
begin
  if p_mood is null or p_mood not in ('run', 'fight') then raise exception 'The shipwrights do not build that' using detail = public.err_ev('e_ship_unknown', '[]'::jsonb); end if;
  update public.ships set mood = p_mood where id = s.id;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Who else is out there
-- ---------------------------------------------------------------------------------------------------------------
-- hull, sails, crew: what they start with (a ship at the level of its water has 100, 100 and 40). On a beast they are its body, its limbs and its rage. might: how hard they hit.
-- plans: what they do side by side ("0"), one, two and three steps away, and how often.
create table if not exists public.sea_foes (
  id text primary key, sort text not null check (sort in ('corsair', 'beast')), name text not null, blurb text not null, limb text not null default 'Sails',
  lo int not null, hi int not null, kinds int[] not null, hull int not null, sails int not null, crew int not null, might numeric not null, speed numeric not null, haul numeric not null,
  plans jsonb not null
);
insert into public.sea_foes (id, sort, name, blurb, limb, lo, hi, kinds, hull, sails, crew, might, speed, haul, plans) values
  ('corsair_sloop', 'corsair', 'Corsair Sloop', 'Small, quick and rude. Most of the crew learned to sail last week and to rob the week before.', 'Sails', 1, 29, '{1,2,3,4}', 150, 100, 60, 1.55, 1.1, 1,
    '{"3": {"chase": 55, "chain": 45}, "2": {"chase": 40, "round": 32, "chain": 28}, "1": {"round": 52, "grape": 26, "chase": 22}, "0": {"boardme": 45, "round": 33, "grape": 22}}'),
  ('corsair_brig', 'corsair', 'Corsair Brig', 'Two masts, ten guns and a cook who used to be a bishop. They know what they are doing.', 'Sails', 30, 54, '{1,2,3,4}', 158, 105, 64, 1.62, 1, 2,
    '{"3": {"chase": 50, "chain": 50}, "2": {"round": 40, "chase": 30, "chain": 30}, "1": {"round": 54, "grape": 28, "chase": 18}, "0": {"boardme": 48, "round": 32, "grape": 20}}'),
  ('corsair_frigate', 'corsair', 'Corsair Frigate', 'A king''s ship once. The king still sends letters asking for it back.', 'Sails', 55, 100, '{1,2,3,4}', 160, 110, 68, 1.5, 1.05, 3,
    '{"3": {"chase": 40, "chain": 40, "round": 20}, "2": {"round": 50, "chase": 22, "chain": 28}, "1": {"round": 58, "grape": 28, "chase": 14}, "0": {"boardme": 45, "round": 35, "grape": 20}}'),
  ('saltback', 'beast', 'Saltback Turtle', 'An island with opinions. It does not hate ships, it only wants to be alone, and it is very sure about that.', 'Flippers', 30, 100, '{2,3}', 185, 85, 66, 1.45, 0.7, 2,
    '{"3": {"rise": 60, "wave": 40}, "2": {"rise": 50, "wave": 50}, "1": {"ram": 50, "shell": 28, "wave": 22}, "0": {"snap": 42, "ram": 30, "shell": 28}}'),
  ('long_serpent', 'beast', 'Long Serpent', 'Sailors measure it in ships. So far the record is seven, and nobody has seen the tail.', 'Coils', 35, 100, '{2,3,4}', 172, 115, 68, 1.3, 1.2, 2,
    '{"3": {"rise": 60, "spit": 40}, "2": {"rise": 40, "spit": 35, "dive": 25}, "1": {"grab": 42, "spit": 30, "dive": 28}, "0": {"crush": 42, "bite": 38, "dive": 20}}'),
  ('kraken', 'beast', 'Kraken', 'Eight arms, one temper. It thinks your ship is a nut, and it is right.', 'Arms', 50, 100, '{3,4}', 178, 95, 74, 1.22, 0.9, 3,
    '{"3": {"rise": 75, "wave": 25}, "2": {"rise": 75, "wave": 25}, "1": {"grab": 45, "wave": 30, "ink": 25}, "0": {"crush": 68, "wave": 17, "ink": 15}}'),
  ('lantern_whale', 'beast', 'Lantern Whale', 'It carries a light in its mouth and a song in its throat. Ships that follow either of them are not seen again.', 'Tail', 60, 100, '{4}', 195, 105, 84, 1.45, 1, 4,
    '{"3": {"rise": 50, "sing": 50}, "2": {"rise": 40, "sing": 25, "breach": 35}, "1": {"breach": 45, "ram": 38, "sing": 17}, "0": {"ram": 58, "breach": 42}}')
on conflict (id) do update set sort = excluded.sort, name = excluded.name, blurb = excluded.blurb, limb = excluded.limb, lo = excluded.lo, hi = excluded.hi, kinds = excluded.kinds, hull = excluded.hull,
  sails = excluded.sails, crew = excluded.crew, might = excluded.might, speed = excluded.speed, haul = excluded.haul, plans = excluded.plans;

create table if not exists public.sea_names (id int primary key, name text not null);
insert into public.sea_names (id, name)
select o, n from unnest(array['Tax Evasion', 'The Unpaid Debt', 'Mother''s Regret', 'Red Widow', 'Black Herring', 'Laughing Shark', 'Second Opinion', 'The Long Excuse', 'Merry Orphan', 'Bad Weather',
  'Last Invoice', 'Crooked Smile', 'Honest Mistake', 'Hangman''s Holiday', 'Salted Grudge', 'No Witnesses', 'The Polite Knife', 'Drowned Choir', 'Widow''s Discount', 'Nobody''s Fault']) with ordinality q(n, o)
on conflict (id) do update set name = excluded.name;

alter table public.ship_guns enable row level security;
alter table public.ship_gun_natures enable row level security;
alter table public.sea_foes enable row level security;
alter table public.sea_names enable row level security;
revoke all on public.ship_guns, public.ship_gun_natures, public.sea_foes, public.sea_names from public, anon, authenticated;

-- The captains you meet when you board: ordinary enemies of an ordinary fight, on a deck that is nowhere on the map.
insert into public.zones (id, name, description, min_level, hunt_seconds, sort, city, region, gather, gather_tier, site)
values ('corsair_deck', 'Corsair Deck', 'Tar, powder and people who are not happy to see you.', 1, 60, 299000, false, null, null, 1, 'safe')
on conflict (id) do update set name = excluded.name, description = excluded.description, sort = excluded.sort;
insert into public.monsters (id, zone_id, name, level, hp, atk, kind, flavor, dmg_type, resist, reach, move, traits, moves, move_every, kin) values
  ('corsair_captain_10', 'corsair_deck', 'Captain Butterknife', 10, 1000, 74, 'normal', 'Started with a spoon. The crew says the promotion went to his head.', 'physical', '{"physical": 0.1, "lightning": -0.2}', 1, 2, '{}', '{pierce,windup,guard}', 2, 'folk'),
  ('corsair_captain_20', 'corsair_deck', 'Captain Halfbeard', 20, 6300, 180, 'normal', 'Lost the other half in a bet. He is still looking for the man.', 'physical', '{"physical": 0.1, "lightning": -0.2}', 1, 2, '{}', '{sunder,pierce,windup,guard}', 2, 'folk'),
  ('corsair_captain_30', 'corsair_deck', 'Captain Ada Crowe', 30, 21000, 345, 'normal', 'Reads the law to her prisoners, and then explains which parts she does not agree with.', 'physical', '{"physical": 0.12, "lightning": -0.2}', 2, 2, '{}', '{flurry,bleed,pierce,windup,guard}', 2, 'folk'),
  ('corsair_captain_40', 'corsair_deck', 'Captain One-Boot', 40, 37500, 620, 'normal', 'Nobody asks about the other boot. Somebody did once.', 'physical', '{"physical": 0.15, "lightning": -0.2}', 2, 2, '{retribution}', '{enfeeble,flurry,pierce,windup,rally}', 2, 'folk'),
  ('corsair_captain_50', 'corsair_deck', 'Captain Silk', 50, 59000, 980, 'normal', 'Never raises his voice. The guns do it for him.', 'physical', '{"physical": 0.15, "lightning": -0.2}', 3, 2, '{retribution}', '{burn,flurry,pierce,windup,guard}', 2, 'folk'),
  ('corsair_captain_60', 'corsair_deck', 'Captain Morrow', 60, 125000, 1280, 'normal', 'Promises everybody that tomorrow will be better. It is always the same tomorrow.', 'physical', '{"physical": 0.15, "lightning": -0.2}', 3, 2, '{retribution}', '{burn,flurry,pierce,windup,guard,rally}', 2, 'folk'),
  ('corsair_captain_70', 'corsair_deck', 'Captain Nobody', 70, 160000, 2200, 'normal', 'Who took nine ships in one night? Ask anyone. They will tell you the name.', 'physical', '{"physical": 0.15, "lightning": -0.2}', 3, 2, '{retribution,tenacity}', '{burn,flurry,pierce,windup,guard,rally}', 2, 'folk')
on conflict (id) do update set zone_id = excluded.zone_id, name = excluded.name, level = excluded.level, hp = excluded.hp, atk = excluded.atk, kind = excluded.kind, flavor = excluded.flavor, dmg_type = excluded.dmg_type,
  resist = excluded.resist, reach = excluded.reach, move = excluded.move, traits = excluded.traits, moves = excluded.moves, move_every = excluded.move_every, kin = excluded.kin;

-- Each captain has one thing nobody else has, cut to the same numbers as every other named drop.
do $$
declare r record; t public.item_templates; base public.item_templates;
begin
  for r in select v.*, seed::jsonb sj from (values
      ('sig_corsair_captain_10', 'Butterknife', 'weapon', 'pierce1', 10, '{"dex": 2, "agi": 1}', 'Still smells a little of jam. Nobody laughs at it twice.', 'corsair_captain_10'),
      ('sig_corsair_captain_20', 'Razor for Half a Beard', 'weapon', 'slash1', 20, '{"agi": 2, "str": 1}', 'Used on one side only, so half of it is as sharp as on the first day.', 'corsair_captain_20'),
      ('sig_corsair_captain_30', 'Ada Crowe''s Gavel', 'weapon', 'blunt1', 30, '{"str": 2, "resolve": 1}', 'Case closed. So is the door, the hatch, and one of your eyes.', 'corsair_captain_30'),
      ('sig_corsair_captain_40', 'The Other Boot', 'feet', 'heavy', 40, '{"vit": 2, "resolve": 1}', 'It has been waiting for somebody with the right foot.', 'corsair_captain_40'),
      ('sig_corsair_captain_50', 'Gloves of Captain Silk', 'hands', 'light', 50, '{"dex": 2, "agi": 1}', 'Not a stain on them, and that is the worrying part.', 'corsair_captain_50'),
      ('sig_corsair_captain_60', 'Morrow''s Hourglass', 'artifact', '', 60, '{"spirit": 2, "intellect": 2}', 'The sand runs up. It is always nearly tomorrow.', 'corsair_captain_60'),
      ('sig_corsair_captain_70', 'Nobody''s Face', 'head', 'light', 70, '{"agi": 2, "dex": 2}', 'A mask. From the inside it looks like you.', 'corsair_captain_70')) v(id, name, slot, typ, lvl, seed, flavor, monster) loop
    if not exists (select 1 from public.item_templates i where i.id = r.id) then
      base := null;
      if r.typ <> '' then
        select it.* into base from public.item_templates it
         where it.slot = r.slot and it.rarity = 'trash' and coalesce(it.wtype, it.armor_type, '') = r.typ and exists (select 1 from public.shop_stock s where s.item_id = it.id)
         order by (it.min_level <= r.lvl) desc, abs(it.min_level - r.lvl), it.id limit 1;
      end if;
      t := jsonb_populate_record(coalesce(base, null::public.item_templates),
        jsonb_build_object('id', r.id, 'name', r.name, 'slot', r.slot, 'rarity', 'rare', 'min_level', r.lvl, 'flavor', r.flavor, 'str', 0, 'dex', 0, 'agi', 0, 'intellect', 0, 'spirit', 0, 'vit', 0, 'resolve', 0,
          'atk', coalesce(base.atk, 0), 'def', coalesce(base.def, 0), 'value', 1, 'made_value', 0)
        || case when base.id is null then jsonb_build_object('speed', 0, 'capacity', 0, 'belt_uses', 0, 'belt_carry', 0, 'mount_speed', 0, 'req_str', 0, 'req_agi', 0, 'req_int', 0, 'req_dex', 0, 'spell_power', 0, 'ammo', 0,
               'prof_level', 0, 'spikes', 0, 'res_capacity', 0, 'mods', '{}'::jsonb) else '{}'::jsonb end || r.sj);
      insert into public.item_templates select t.* on conflict (id) do nothing;
      perform public.named_item_fit(r.id);
    end if;
    insert into public.monster_loot (monster_id, item_id, chance) select r.monster, r.id, 0.12
     where not exists (select 1 from public.monster_loot l where l.monster_id = r.monster and l.item_id = r.id);
  end loop;
end $$;

-- storm, calm (no wind), shoal (fish), sail (corsairs), beast (a sea monster), wreck, or nothing. As before; the new sights take the place of an empty sea.
create or replace function public.sea_sight(p_water int, t timestamptz, p_wreck numeric default 0) returns text language plpgsql stable security definer set search_path to 'public' as $$
declare w public.sea_waters; r numeric; s numeric; n numeric;
begin
  select * into w from public.sea_waters where id = p_water;
  if w.id is null or exists (select 1 from public.sea_ports p where p.region = any(w.shore)) then return null; end if;
  r := public.sea_roll('sight|' || p_water || '|' || public.sea_block(p_water, t));
  s := (array[0.05, 0.11, 0.15, 0.18])[w.kind];
  n := s + 0.13 + (array[0.05, 0.06, 0.06, 0.06])[w.kind];
  return case when r < s then 'storm' when r < s + 0.05 then 'calm' when r < s + 0.13 then 'shoal'
              when r < n then 'sail' when r < n + (array[0, 0.02, 0.045, 0.06])[w.kind] then 'beast'
              when r >= 1 - 0.03 * (1 + p_wreck) then 'wreck' end;
end $$;

-- Who it is, on a water with a sail or a beast. The same for every ship that comes by in these two hours.
create or replace function public.sea_foe_at(p_water int, t timestamptz, p_sight text, out foe text, out level int, out name text) language plpgsql stable security definer set search_path to 'public' as $$
declare w public.sea_waters; k text := p_water || '|' || public.sea_block(p_water, t); f public.sea_foes; n int;
begin
  select * into w from public.sea_waters where id = p_water;
  select count(*) into n from public.sea_foes x where x.sort = case p_sight when 'sail' then 'corsair' else 'beast' end and w.kind = any(x.kinds) and w.level between x.lo and x.hi;
  if n = 0 then return; end if;
  select * into f from public.sea_foes x where x.sort = case p_sight when 'sail' then 'corsair' else 'beast' end and w.kind = any(x.kinds) and w.level between x.lo and x.hi
   order by x.id offset floor(n * public.sea_roll('foe|' || k))::int limit 1;
  foe := f.id; level := w.level;
  name := case when f.sort = 'beast' then f.name else (select m.name from public.sea_names m where m.id = 1 + floor((select count(*) from public.sea_names) * public.sea_roll('name|' || k))::int) end;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The battles
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.sea_battles (
  id bigint generated always as identity primary key,
  ship_id bigint not null references public.ships (id) on delete cascade,
  water int not null references public.sea_waters (id), block bigint not null,
  foe text not null references public.sea_foes (id), level int not null, foe_name text not null,
  status text not null default 'active' check (status in ('active', 'boarding', 'over')),
  st jsonb not null,                          -- how it stands: see sea_play()
  posts jsonb not null default '{}'::jsonb,   -- {"helm": hero, "guns": hero, …}: a post nobody has is held by the mates
  orders jsonb not null default '{}'::jsonb, ready uuid[] not null default '{}', missed int not null default 0,
  turn_ends_at timestamptz, fight_id bigint,
  sailors int not null, hull numeric not null,   -- at the start
  route int[] not null default '{}', dock_at text, mine boolean not null default false, away boolean not null default false,
  loot jsonb not null default '{}'::jsonb, started_at timestamptz not null, ended_at timestamptz,
  unique (ship_id, water, block)
);
create unique index if not exists sea_battles_live on public.sea_battles (ship_id) where status <> 'over';
create index if not exists sea_battles_ended on public.sea_battles (ship_id, ended_at desc);
alter table public.sea_battles enable row level security;
revoke all on public.sea_battles from public, anon, authenticated;

-- A ship as it should be at a level: its broadside and its hull.
create or replace function public.sea_par(p_level int, out blow numeric, out hp numeric) language plpgsql immutable set search_path to 'public' as $$
declare a numeric[] := array[14, 18, 48, 62, 130, 195, 245, 300]; b numeric[] := array[50, 62, 120, 145, 210, 265, 305, 345]; i int := least(6, greatest(0, p_level / 10)); r numeric := least(1, greatest(0, p_level / 10.0 - i));
begin
  blow := a[i + 1] + (a[i + 2] - a[i + 1]) * r; hp := b[i + 1] + (b[i + 2] - b[i + 1]) * r;
end $$;

-- This ship against a foe of a level. give: how much harder its guns hit than those of a usual ship; take: how much more it suffers; pace: how fast it is beside them; worth: everything together, 1 = equal.
create or replace function public.sea_match(s public.ships, p_level int, p_foe text) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare sp jsonb := public.ship_spec(s.hull, s.build, s.parts); g jsonb := public.ship_broadside(s); f public.sea_foes; pb numeric; ph numeric; a numeric; b numeric; hull numeric; v numeric;
begin
  select * into f from public.sea_foes where id = p_foe;
  select blow, hp into pb, ph from public.sea_par(p_level);
  hull := public.ship_hp(s, sp, now()) / greatest(1, (sp ->> 'hp')::numeric);
  a := case when g is null then 0 else least(2.2, greatest(0.4, sqrt((g ->> 'blow')::numeric / pb))) end;
  b := least(2, greatest(0.5, sqrt(ph / greatest(1, (sp ->> 'hp')::numeric))));
  v := 2.2 / (sp ->> 'pace')::numeric * (0.5 + 0.5 * least(1, s.sailors::numeric / greatest(1, (sp ->> 'sailors')::int))) / f.speed;
  return jsonb_build_object('give', round(a, 3), 'take', round(b, 3), 'pace', round(v, 3), 'worth', round(a / b * (0.3 + 0.7 * hull) * (0.6 + 0.4 * least(1, s.sailors::numeric / greatest(1, (sp ->> 'sailors')::int))) / f.might * 1.5, 2));
end $$;

-- How well a hero does at a post, 0.05 to 0.25: the attribute that belongs to it, and what they know about the sea.
create or replace function public.sea_skill(cid uuid, p_post text, p_level int) returns numeric language sql stable security definer set search_path to 'public' as $$
  select round((0.05 + 0.15 * (1 - exp(-(case p_post when 'helm' then s.agi when 'guns' then s.dex when 'deck' then s.spirit else s.str end)::numeric / greatest(5, p_level))) + 0.05 * public.sail_level(cid) / 100), 3)
    from public.char_stats(cid) s
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. One turn
-- ---------------------------------------------------------------------------------------------------------------
-- st: d distance (0 side by side … 3), turn, mh ms mc our hull, sails, crew (m0: the crew we started with), fh fs fc theirs (xh xs xc: at the start), plan: what they are about to do,
--   ink our aim is spoiled · dive, shell they are hard to hit · held it holds us · hook we hold them · burn turns of fire · sleep our sailors listen to the song
--   give, take, pace: sea_match() · might, sort, foe · far, fx: our guns · sk: how good the people at the posts are · save: the figurehead can still save us · odds of boarding · end
-- end: taken (boarded), struck (no crew left), sunk, dead (a beast), calmed (a beast that has had enough), fled (we got away), gone (they did), lost.
create or replace function public.sea_odds(st jsonb) returns numeric language sql immutable set search_path to 'public' as $$
  select round(least(0.95, greatest(0.05, 0.4 + ((st ->> 'mc')::numeric - (st ->> 'fc')::numeric * 0.9) / 60 + coalesce((st -> 'sk' ->> 'board')::numeric, 0) + coalesce((st -> 'fx' ->> 'board')::numeric, 0))), 2)
$$;

-- What they do next. They tell you, so that you can answer it.
create or replace function public.sea_plan(st jsonb) returns text language plpgsql volatile security definer set search_path to 'public' as $$
declare f public.sea_foes; w jsonb; k text; v numeric; sum numeric := 0; r numeric; h numeric := (st ->> 'fh')::numeric / (st ->> 'xh')::numeric;
begin
  select * into f from public.sea_foes where id = st ->> 'foe';
  if f.sort = 'corsair' then
    if h < 0.3 and (st ->> 'd')::int > 1 and public.rnd() < 0.4 then return 'patch'; end if;
    if h < 0.25 and (st ->> 'fs')::numeric > 45 and public.rnd() < 0.35 then return 'flee'; end if;
  end if;
  w := f.plans -> (st ->> 'd');
  if (st ->> 'fc')::numeric <= (st ->> 'mc')::numeric * 0.75 then w := w - 'boardme'; end if;
  if (st ->> 'fs')::numeric <= 15 then w := w - 'grab' - 'crush'; end if;
  for k, v in select key, value::numeric from jsonb_each_text(w) loop sum := sum + v; end loop;
  r := public.rnd() * sum;
  for k, v in select key, value::numeric from jsonb_each_text(w) order by key loop
    r := r - v;
    if r <= 0 then return k; end if;
  end loop;
  return case f.sort when 'corsair' then 'round' else 'wave' end;
end $$;

-- What the mates would do. p_mood: fight, or run (get away as whole as possible).
create or replace function public.sea_mates(st jsonb, p_mood text) returns jsonb language plpgsql immutable set search_path to 'public' as $$
declare d int := (st ->> 'd')::int; mh numeric := (st ->> 'mh')::numeric; ms numeric := (st ->> 'ms')::numeric; fs numeric := (st ->> 'fs')::numeric; fc numeric := (st ->> 'fc')::numeric;
  p text := st ->> 'plan'; ship boolean := st ->> 'sort' = 'corsair'; far numeric[] := coalesce((select array_agg(x::numeric) from jsonb_array_elements_text(st -> 'far') x), '{1,1,1,1}');
  hard boolean := p in ('round', 'crush', 'ram', 'bite', 'breach', 'boardme', 'grab'); aimed boolean := p in ('round', 'ram', 'breach', 'grab', 'chain', 'spit', 'wave'); held boolean := (st ->> 'held')::boolean;
  h text; g text; k text; m text; best int;
begin
  if p_mood = 'run' then
    h := case when held or (hard and aimed and d < 3 and ms < 60) then 'dodge' else 'away' end;
    g := case when held and fs > 15 then 'chain' when ship and fs > 40 then 'chain' when d <= 1 then 'grape' else 'round' end;
  else
    best := case when far[3] > far[1] then 2 else 1 end;
    h := case when held or (hard and aimed) then 'dodge' when d > best then 'close' else 'side' end;
    g := case when held and fs > 15 then 'chain' when ship and d = 3 and fs > 70 then 'chain' when d <= 1 and fc < (st ->> 'xc')::numeric * 0.45 then 'grape' else 'round' end;
  end if;
  k := case when hard and mh < 75 then 'brace' when mh < 60 then 'fix' when ms < 40 then 'mend' when mh < 93 then 'fix' else 'brace' end;
  m := case when p in ('boardme', 'snap') and d = 0 then 'repel' when ship and d = 0 and p_mood = 'fight' and public.sea_odds(st) >= 0.65 then 'board' else 'shoot' end;
  return jsonb_build_object('helm', h, 'guns', g, 'deck', k, 'board', m);
end $$;

-- Why an order cannot be given now; null when it can. The same rules stand in src/lib/seabattle.ts.
create or replace function public.sea_cannot(st jsonb, p_post text, p_order text) returns text language plpgsql immutable set search_path to 'public' as $$
declare d int := (st ->> 'd')::int; beast boolean := st ->> 'sort' = 'beast';
begin
  if not coalesce(p_order = any (case p_post when 'helm' then array['close', 'side', 'dodge', 'away'] when 'guns' then array['round', 'chain', 'grape'] when 'deck' then array['fix', 'mend', 'brace']
                                             when 'board' then array['shoot', 'repel', 'hook', 'board'] end), false) then return 'unknown'; end if;
  return case when p_post = 'helm' and p_order = 'close' and d = 0 then 'near'
              when p_post = 'helm' and p_order = 'away' and (st ->> 'held')::boolean then 'held'
              when p_post = 'guns' and jsonb_typeof(st -> 'far') is distinct from 'array' then 'unarmed'
              when p_post = 'guns' and p_order = 'grape' and d > 1 then 'far'
              when p_post = 'board' and p_order in ('hook', 'board') and beast then 'beast'
              when p_post = 'board' and p_order in ('shoot', 'hook') and d > 1 then 'far'
              when p_post = 'board' and p_order = 'board' and d > 0 then 'side' end;
end $$;

create or replace function public.sea_play(st jsonb, o jsonb) returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare
  d int := (st ->> 'd')::int; t int := (st ->> 'turn')::int;
  mh numeric := (st ->> 'mh')::numeric; ms numeric := (st ->> 'ms')::numeric; mc numeric := (st ->> 'mc')::numeric;
  fh numeric := (st ->> 'fh')::numeric; fs numeric := (st ->> 'fs')::numeric; fc numeric := (st ->> 'fc')::numeric;
  ink boolean := (st ->> 'ink')::boolean; dive boolean := (st ->> 'dive')::boolean; shell boolean := (st ->> 'shell')::boolean; held boolean := (st ->> 'held')::boolean; hook boolean := (st ->> 'hook')::boolean;
  sleep boolean := (st ->> 'sleep')::boolean; burn int := (st ->> 'burn')::int; save boolean := (st ->> 'save')::boolean;
  give numeric := (st ->> 'give')::numeric; take numeric := (st ->> 'take')::numeric; pace numeric := (st ->> 'pace')::numeric; might numeric := (st ->> 'might')::numeric;
  beast boolean := st ->> 'sort' = 'beast'; armed boolean := jsonb_typeof(st -> 'far') is not distinct from 'array'; fx jsonb := coalesce(st -> 'fx', '{}'::jsonb); p text := st ->> 'plan'; nm text := st ->> 'name';
  skh numeric := coalesce((st -> 'sk' ->> 'helm')::numeric, 0); skg numeric := coalesce((st -> 'sk' ->> 'guns')::numeric, 0); skd numeric := coalesce((st -> 'sk' ->> 'deck')::numeric, 0); skb numeric := coalesce((st -> 'sk' ->> 'board')::numeric, 0);
  h text := coalesce(o ->> 'helm', 'side'); g text := coalesce(o ->> 'guns', 'round'); k text := coalesce(o ->> 'deck', 'fix'); m text := coalesce(o ->> 'board', 'shoot');
  l jsonb := '[]'::jsonb; shots jsonb := '[]'::jsonb; fin text; n numeric; x numeric; hits text[] := '{}'; q text; part text; how text; twice boolean; ours int[] := '{0,0,0}'; far numeric;
begin
  if h = 'close' and d = 0 then h := 'side'; end if;
  if g = 'grape' and d > 1 then g := 'round'; end if;
  if m = 'board' and (d > 0 or beast) or m = 'hook' and (d > 1 or beast) then m := 'shoot'; end if;

  -- 1. The helm. A ship with torn sails answers only every other time.
  if h in ('close', 'away') then
    if held then h := 'side'; l := l || public.log_ev(t, 'loss', 'l_sea_held', '[]'::jsonb, 'It holds the ship. The rudder bends and nothing moves.');
    elsif ms < 30 and public.rnd() < 0.5 then l := l || public.log_ev(t, 'loss', 'l_sea_rags', '[]'::jsonb, 'Your sails are in rags. The ship does not answer the helm.');
    elsif h = 'close' then d := d - 1; l := l || public.log_ev(t, 'hero', 'l_sea_close', '[]'::jsonb, 'You close in.');
    elsif d = 3 then
      if ms * pace > fs * 1.12 or public.rnd() < 0.25 then
        fin := 'fled'; l := l || public.log_ev(t, 'info', 'l_sea_fled', '[]'::jsonb, 'You slip over the horizon. No loot, and nothing worse either.');
      else l := l || public.log_ev(t, 'info', 'l_sea_keep_up', '[]'::jsonb, 'They have more sail than you, and they keep up.'); end if;
    else d := d + 1; hook := false; l := l || public.log_ev(t, 'hero', 'l_sea_away', '[]'::jsonb, 'You pull away.'); end if;
  elsif h = 'side' then l := l || public.log_ev(t, 'hero', 'l_sea_side', '[]'::jsonb, 'You turn the side to them.');
  else l := l || public.log_ev(t, 'hero', 'l_sea_weave', '[]'::jsonb, 'You weave through the waves.'); end if;

  -- 2. The boarding party.
  if fin is null and m = 'hook' then
    d := 0; hook := true; l := l || public.log_ev(t, 'hero', 'l_sea_hook', '[]'::jsonb, 'Hooks fly, ropes creak: they are not going anywhere.');
  elsif fin is null and m = 'board' then
    if public.rnd() < public.sea_odds(st) then
      fin := 'taken'; fc := 0; l := l || public.log_ev(t, 'win', 'l_sea_taken', '[]'::jsonb, 'Your boarders take the deck, and with it the ship and the whole cargo.');
    else
      mc := mc - 10; fc := greatest(1, fc - 8); d := 1; hook := false; l := l || public.log_ev(t, 'loss', 'l_sea_thrown', '[]'::jsonb, 'Thrown back! The ropes are cut, and the ships drift apart.');
    end if;
  elsif fin is null and m = 'shoot' and d <= 1 then
    n := least(fc, round(2.6 * (1 + 2 * skb) * (0.7 + 0.6 * public.rnd()))); fc := fc - n;
    l := l || case when beast then public.log_ev(t, 'hero', 'l_sea_harpoon', jsonb_build_array(n), format('Harpoons fly: its rage drops by %s.', n)) else public.log_ev(t, 'hero', 'l_sea_muskets', jsonb_build_array(n), format('Muskets from the rigging: they lose %s sailors.', n)) end;
  end if;

  -- 3. The guns, after whatever still burns from the last volley.
  if fin is null and burn > 0 and fh > 0 then
    n := least(fh, coalesce((fx ->> 'burn')::numeric, 3)); fh := fh - n; burn := burn - 1;
    l := l || case when beast then public.log_ev(t, 'hero', 'l_sea_burn_b', jsonb_build_array(n), format('The shot in its side still burns: %s.', n)) else public.log_ev(t, 'hero', 'l_sea_burn', jsonb_build_array(n), format('The fire in their hull eats on: %s.', n)) end;
  end if;
  if fin is null and armed and not (beast and fc <= 0) then
    part := case g when 'round' then 'hull' when 'chain' then 'sails' else 'crew' end;
    far := (st -> 'far' ->> d)::numeric;
    twice := fx ? 'twice' and public.rnd() < (fx ->> 'twice')::numeric;
    n := case g when 'round' then 12 when 'chain' then 17 else 7.5 end * far * give * (1 + skg) * (0.85 + 0.3 * public.rnd())
         * case when h = 'side' then 1.45 + coalesce((fx ->> 'side')::numeric, 0) + skh * 0.5 else 1 end
         * case when ink and not fx ? 'clear' then 0.5 else 1 end * case when dive then 0.4 else 1 end * case when shell then 0.5 else 1 end
         * (1 + coalesce((fx ->> 'dmg')::numeric, 0) + coalesce((fx ->> g)::numeric, 0) + case when d <= 1 then coalesce((fx ->> 'near')::numeric, 0) else coalesce((fx ->> 'far')::numeric, 0) end
              + case when t = 1 then coalesce((fx ->> 'first')::numeric, 0) else 0 end) * case when twice then 2 else 1 end;
    n := greatest(1, round(n)); shots := shots || jsonb_build_array(jsonb_build_array('me', g));
    if part = 'hull' then
      n := least(fh, n); fh := fh - n;
      l := l || case when beast then public.log_ev(t, 'hero', 'l_sea_round_b', jsonb_build_array(n), format('Round shot: %s off its body.', n)) else public.log_ev(t, 'hero', 'l_sea_round', jsonb_build_array(n), format('Round shot: %s off their hull.', n)) end;
      if fx ? 'fear' and fc > 0 then fc := fc - 1; end if;
      if fx ? 'burn' then burn := 2; end if;
    elsif part = 'sails' then
      n := least(fs, n); fs := fs - n;
      l := l || case when beast then public.log_ev(t, 'hero', 'l_sea_chain_b', jsonb_build_array(n), format('Chain shot: %s off what it swims and grabs with.', n)) else public.log_ev(t, 'hero', 'l_sea_chain', jsonb_build_array(n), format('Chain shot: %s off their sails.', n)) end;
    else
      n := least(fc, n); fc := fc - n;
      l := l || case when beast then public.log_ev(t, 'hero', 'l_sea_grape_b', jsonb_build_array(n), format('Grapeshot stings: its rage drops by %s.', n)) else public.log_ev(t, 'hero', 'l_sea_grape', jsonb_build_array(n), format('Grapeshot: they lose %s sailors.', n)) end;
    end if;
    if twice then l := l || public.log_ev(t, 'hero', 'l_sea_twice', '[]'::jsonb, 'The gunners are quick today: that was two volleys.'); end if;
  end if;
  ink := false; dive := false; shell := false;

  -- 4. The deck.
  if fin is null then
    x := (1 + 2 * skd) * case when sleep then 0.4 else 1 end;
    if k = 'fix' then n := least(100 - mh, round(8 * x)); mh := mh + n; if n > 0 then l := l || public.log_ev(t, 'heal', 'l_sea_fix', jsonb_build_array(n), format('Planks and tar: +%s hull.', n)); end if;
    elsif k = 'mend' then n := least(100 - ms, round(15 * x)); ms := ms + n; if n > 0 then l := l || public.log_ev(t, 'heal', 'l_sea_mend', jsonb_build_array(n), format('Needles and canvas: +%s sails.', n)); end if;
    end if;
    if fx ? 'mend' and mh < 100 then mh := least(100, mh + (fx ->> 'mend')::numeric); end if;
    if held and fs <= 15 then held := false; l := l || public.log_ev(t, 'win', 'l_sea_letgo', '[]'::jsonb, 'It lets go of the ship.'); end if;
    if fh <= 0 then
      fin := case when beast then 'dead' else 'sunk' end;
      l := l || case when beast then public.log_ev(t, 'win', 'l_sea_dead', jsonb_build_array(nm), format('%s is dead. What it has swallowed floats up.', nm)) else public.log_ev(t, 'win', 'l_sea_sunk', jsonb_build_array(nm), format('%s goes down. You fish half of her cargo out of the water.', nm)) end;
    elsif fc <= 0 then
      fin := case when beast then 'calmed' else 'struck' end;
      l := l || case when beast then public.log_ev(t, 'win', 'l_sea_calmed', jsonb_build_array(nm), format('%s has had enough and sinks into the deep. It leaves half of what it carried.', nm)) else public.log_ev(t, 'win', 'l_sea_struck', jsonb_build_array(nm), format('%s strikes her flag. The whole cargo is yours, and the ship too.', nm)) end;
    end if;
  end if;
  sleep := false;

  -- 5. They do what they said they would.
  if fin is null then
    if p in ('chase', 'rise', 'dive') then
      if d > 0 and (fs >= 25 or public.rnd() < 0.5) then d := case when p = 'chase' and not beast then d - 1 else greatest(1, d - 1) end; end if;
    end if;
    if p = 'chase' then hits := array['hull:12:gun']; l := l || public.log_ev(t, 'foe', 'l_sea_f_chase', '[]'::jsonb, 'They set every sail and fire from the bow.');
    elsif p = 'round' then hits := array['hull:26:gun']; l := l || public.log_ev(t, 'foe', 'l_sea_f_round', '[]'::jsonb, 'Their whole side goes off at your hull.');
    elsif p = 'chain' then hits := array['sails:24:gun', 'hull:5:gun']; l := l || public.log_ev(t, 'foe', 'l_sea_f_chain', '[]'::jsonb, 'Chain shot howls through your sails.');
    elsif p = 'grape' then hits := array['crew:' || case when d > 1 then 4 else 8 end || ':gun']; l := l || public.log_ev(t, 'foe', 'l_sea_f_grape', '[]'::jsonb, 'Grapeshot sweeps your deck.');
    elsif p = 'boardme' then
      if d = 0 then
        hits := array['crew:' || case when m = 'repel' then round(11 * (0.45 - skb)) else 11 end || ':body']; n := least(fc - 1, case when m = 'repel' then 9 else 5 end); fc := fc - n;
        l := l || case when m = 'repel' then public.log_ev(t, 'hero', 'l_sea_repel', jsonb_build_array(n), format('They swing over, and your boarders are waiting: they lose %s sailors.', n)) else public.log_ev(t, 'foe', 'l_sea_f_board', '[]'::jsonb, 'They swing over to your deck!') end;
      else l := l || public.log_ev(t, 'info', 'l_sea_f_missed', '[]'::jsonb, 'Their hooks fall into the water.'); end if;
    elsif p = 'patch' then n := least((st ->> 'xh')::numeric - fh, 12); fh := fh + n; l := l || public.log_ev(t, 'foe', 'l_sea_f_patch', jsonb_build_array(n), format('They patch their hull: +%s.', n));
    elsif p = 'flee' then
      if hook then l := l || public.log_ev(t, 'info', 'l_sea_f_stuck', '[]'::jsonb, 'They want to run, but your ropes hold.');
      elsif d >= 3 then fin := 'gone'; l := l || public.log_ev(t, 'info', 'l_sea_f_gone', jsonb_build_array(nm), format('%s runs, and gets away.', nm));
      else d := d + 1; l := l || public.log_ev(t, 'info', 'l_sea_f_flee', '[]'::jsonb, 'They turn away and run.'); end if;
    elsif p = 'rise' then l := l || public.log_ev(t, 'foe', 'l_sea_f_rise', '[]'::jsonb, 'A shadow under the water comes closer.');
    elsif p = 'grab' then
      if d <= 1 and fs > 15 then d := 0; held := true; hits := array['hull:14:sea']; l := l || public.log_ev(t, 'foe', 'l_sea_f_grab', '[]'::jsonb, 'It wraps itself round the ship.');
      else l := l || public.log_ev(t, 'info', 'l_sea_f_empty', '[]'::jsonb, 'It closes on empty water.'); end if;
    elsif p = 'crush' then
      if d = 0 and fs > 15 then hits := array['hull:26:body']; l := l || public.log_ev(t, 'foe', 'l_sea_f_crush', '[]'::jsonb, 'It squeezes, and the planks scream.');
      else l := l || public.log_ev(t, 'info', 'l_sea_f_empty', '[]'::jsonb, 'It closes on empty water.'); end if;
    elsif p = 'wave' then hits := array['hull:9:sea', 'sails:10:sea', 'crew:5:sea']; l := l || public.log_ev(t, 'foe', 'l_sea_f_wave', '[]'::jsonb, 'It beats the water into a wall.');
    elsif p = 'ink' then ink := true; hits := array['hull:9:body']; l := l || public.log_ev(t, 'foe', 'l_sea_f_ink', '[]'::jsonb, 'Ink everywhere. Your next volley will go wide.');
    elsif p = 'ram' then
      if d <= 1 then hits := array['hull:23:sea']; l := l || public.log_ev(t, 'foe', 'l_sea_f_ram', '[]'::jsonb, 'It rams the ship.');
      else d := d - 1; l := l || public.log_ev(t, 'foe', 'l_sea_f_rise', '[]'::jsonb, 'A shadow under the water comes closer.'); end if;
    elsif p = 'shell' then shell := true; n := least((st ->> 'xh')::numeric - fh, 6); fh := fh + n; l := l || public.log_ev(t, 'foe', 'l_sea_f_shell', '[]'::jsonb, 'It pulls everything into its shell. Your next volley will mostly make noise.');
    elsif p = 'snap' then hits := array['crew:' || case when m = 'repel' then 5 else 10 end || ':body']; l := l || public.log_ev(t, 'foe', 'l_sea_f_snap', '[]'::jsonb, 'A beak the size of a door snaps at your deck.');
    elsif p = 'spit' then hits := array['sails:22:sea', 'hull:5:sea']; l := l || public.log_ev(t, 'foe', 'l_sea_f_spit', '[]'::jsonb, 'It spits something that eats canvas.');
    elsif p = 'bite' then hits := array['hull:17:body', 'crew:5:body']; l := l || public.log_ev(t, 'foe', 'l_sea_f_bite', '[]'::jsonb, 'It bites a piece out of the rail, and somebody with it.');
    elsif p = 'dive' then dive := true; held := false; l := l || public.log_ev(t, 'foe', 'l_sea_f_dive', '[]'::jsonb, 'It dives. Your next volley will hit mostly water.');
    elsif p = 'breach' then hits := array['hull:18:sea', 'sails:12:sea']; l := l || public.log_ev(t, 'foe', 'l_sea_f_breach', '[]'::jsonb, 'It leaps out of the water and comes down beside you.');
    elsif p = 'sing' then sleep := true; hits := array['crew:5:body']; l := l || public.log_ev(t, 'foe', 'l_sea_f_sing', '[]'::jsonb, 'It sings. Half of your sailors stand at the rail and listen.');
    end if;
    foreach q in array hits loop
      part := split_part(q, ':', 1); n := split_part(q, ':', 2)::numeric; how := split_part(q, ':', 3);
      if how = 'gun' then shots := shots || jsonb_build_array(jsonb_build_array('foe', case part when 'hull' then 'round' when 'sails' then 'chain' else 'grape' end)); end if;
      n := n * might * (0.85 + 0.3 * public.rnd()) * case when k = 'brace' then 0.65 * (1 - skd * case when sleep then 0.4 else 1 end) else 1 end
             * case when how = 'body' then 1 when h = 'dodge' then 0.55 * (1 - skh) when h = 'side' then 1.22 else 1 end
             * case when how = 'gun' then (array[1.2, 1.1, 0.9, 0.65])[d + 1] * (1 - coalesce((fx ->> 'blind')::numeric, 0)) else 1 end
             * case part when 'hull' then take when 'sails' then sqrt(take) else 1 end;
      n := greatest(1, round(n));
      if part = 'hull' then n := least(mh, n); mh := mh - n; ours[1] := ours[1] + n; elsif part = 'sails' then n := least(ms, n); ms := ms - n; ours[2] := ours[2] + n; else n := least(mc, n); mc := mc - n; ours[3] := ours[3] + n; end if;
    end loop;
    if ours[1] > 0 then l := l || public.log_ev(t, 'loss', 'l_sea_lost_hull', jsonb_build_array(ours[1]), format('You lose %s hull.', ours[1])); end if;
    if ours[2] > 0 then l := l || public.log_ev(t, 'loss', 'l_sea_lost_sails', jsonb_build_array(ours[2]), format('You lose %s sails.', ours[2])); end if;
    if ours[3] > 0 then l := l || public.log_ev(t, 'loss', 'l_sea_lost_crew', jsonb_build_array(ours[3]), format('You lose %s crew.', ours[3])); end if;
  end if;
  if fin is null and mh <= 0 and save then save := false; mh := 10; l := l || public.log_ev(t, 'heal', 'l_sea_save', '[]'::jsonb, 'The last plank holds. The figurehead looks pleased with itself.'); end if;
  if fin is null and (mh <= 0 or mc <= 0) then
    fin := 'lost'; l := l || case when mh <= 0 then public.log_ev(t, 'loss', 'l_sea_beaten', '[]'::jsonb, 'The ship is beaten. She lies on her side, and they take what they like.') else public.log_ev(t, 'loss', 'l_sea_nobody', '[]'::jsonb, 'Nobody is left to hold a rope. They take what they like.') end;
  end if;

  st := st || jsonb_build_object('d', d, 'turn', t + case when fin is null then 1 else 0 end, 'mh', greatest(0, mh), 'ms', greatest(0, ms), 'mc', greatest(0, mc), 'fh', greatest(0, fh), 'fs', greatest(0, fs), 'fc', greatest(0, fc),
    'ink', ink, 'dive', dive, 'shell', shell, 'held', held, 'hook', hook and d = 0, 'burn', burn, 'sleep', sleep, 'save', save, 'end', fin, 'shots', shots, 'said', p, 'did', jsonb_build_object('helm', h, 'guns', case when armed then g end, 'deck', k, 'board', m),
    'log', coalesce((select jsonb_agg(e order by i) from (select e, i, count(*) over () c from jsonb_array_elements(coalesce(st -> 'log', '[]'::jsonb) || l) with ordinality z(e, i)) z where i > c - 60), '[]'::jsonb));
  return st || jsonb_build_object('plan', case when fin is null then public.sea_plan(st) end);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. From the first shot to the last
-- ---------------------------------------------------------------------------------------------------------------
-- Heroes aboard who are at their screens.
create or replace function public.sea_awake(sid bigint) returns uuid[] language sql stable security definer set search_path to 'public' as $$
  select coalesce(array_agg(c.id order by (c.id = s.owner_id) desc, a.since), '{}')
    from public.ships s join public.ship_aboard a on a.ship_id = s.id join public.characters c on c.id = a.character_id where s.id = sid and c.seen_at > now() - interval '3 minutes'
$$;

create or replace function public.sea_poke(sid bigint, cid uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare o uuid;
begin
  for o in select a.character_id from public.ship_aboard a where a.ship_id = sid and a.character_id is distinct from cid loop perform public.poke(o, 'ship'); end loop;
end $$;

-- Everybody whose post changed hands: the numbers of the people who stand there now.
create or replace function public.sea_skills(p_posts jsonb, p_level int) returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_object_agg(key, public.sea_skill(value::uuid, key, p_level)), '{}'::jsonb) from jsonb_each_text(p_posts)
$$;

-- The ship (locked, at anchor on its water) meets them at a moment. If nobody aboard is awake, the mates see to it at once.
create or replace function public.sea_begin(sid bigint, p_foe text, p_level int, p_name text, t timestamptz, p_mine boolean, p_route int[] default '{}', p_dock text default null) returns void
language plpgsql security definer set search_path to 'public' as $$
declare s public.ships; sp jsonb; f public.sea_foes; g jsonb; mx numeric; crew numeric; st jsonb; ids uuid[]; awake uuid[]; posts jsonb := '{}'::jsonb; bid bigint; cid uuid; i int := 0; wn text;
begin
  select * into s from public.ships where id = sid;
  select * into f from public.sea_foes where id = p_foe;
  sp := public.ship_spec(s.hull, s.build, s.parts); mx := (sp ->> 'hp')::numeric; g := public.ship_broadside(s);
  awake := case when t > now() - interval '2 minutes' then public.sea_awake(sid) else '{}' end;
  select coalesce(array_agg(a.character_id order by (a.character_id = s.owner_id) desc, a.character_id = any(awake) desc, a.since), '{}') into ids from public.ship_aboard a where a.ship_id = sid;
  -- One post for every hero who is awake: the captain at the helm, then the guns, the deck, the boarders.
  foreach cid in array awake loop i := i + 1; if i <= 4 then posts := posts || jsonb_build_object((array['helm', 'guns', 'deck', 'board'])[i], cid); end if; end loop;
  crew := round(least(50, 40 * least(1, s.sailors::numeric / greatest(1, (sp ->> 'sailors')::int)) + 3 * cardinality(ids)));
  st := jsonb_build_object('d', case when p_mine then 3 else 2 end, 'turn', 1, 'mh', greatest(1, round(100 * public.ship_hp(s, sp, t) / mx)), 'ms', 100, 'mc', crew, 'm0', crew,
    'fh', f.hull, 'fs', f.sails, 'fc', f.crew, 'xh', f.hull, 'xs', f.sails, 'xc', f.crew, 'ink', false, 'dive', false, 'shell', false, 'held', false, 'hook', false, 'burn', 0, 'sleep', false,
    'save', sp -> 'fx' ? 'save' and coalesce((s.used ->> 'save')::timestamptz, '-infinity') < t - interval '1 day', 'might', f.might, 'sort', f.sort, 'foe', f.id, 'name', p_name, 'log', '[]'::jsonb,
    'far', g -> 'far', 'fx', coalesce(g -> 'fx', '{}'::jsonb), 'sk', public.sea_skills(posts, p_level)) || public.sea_match(s, p_level, p_foe);
  st := st || jsonb_build_object('plan', public.sea_plan(st));
  insert into public.sea_battles (ship_id, water, block, foe, level, foe_name, st, posts, turn_ends_at, sailors, hull, route, dock_at, mine, away, started_at)
  values (sid, s.water, public.sea_block(s.water, t), f.id, p_level, p_name, st, posts, t + make_interval(secs => public.ct('ship_turn') + 15), s.sailors, (st ->> 'mh')::numeric, coalesce(p_route, '{}'), p_dock, p_mine, cardinality(awake) = 0, t)
  returning id into bid;
  update public.ships set state = 'battle', route = '{}', dock_at = null, used = used where id = sid;
  select name into wn from public.zones where id = 'sea_' || s.water;
  foreach cid in array ids loop
    perform public.gather_stop_for(cid);
    update public.characters set action = 'sail', action_zone = 'sea_' || s.water, action_started_at = t, action_ends_at = null where id = cid;
    perform public.write_log(cid, 'info', case when p_mine then format('%s goes after %s (%s, lv %s) at %s.', s.name, p_name, f.name, p_level, wn)
      when f.sort = 'beast' then format('Something big rises beside %s at %s: %s (lv %s)!', s.name, wn, p_name, p_level)
      else format('Corsairs! %s (%s, lv %s) comes straight at %s near %s.', p_name, f.name, p_level, s.name, wn) end);
  end loop;
  if cardinality(awake) = 0 then perform public.sea_alone(bid, t); else perform public.sea_poke(sid, null); end if;
end $$;

-- The mates fight it out without anybody watching.
create or replace function public.sea_alone(bid bigint, t timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare b public.sea_battles; v_mood text; v jsonb;
begin
  select * into b from public.sea_battles where id = bid;
  select mood into v_mood from public.ships where id = b.ship_id;
  v := b.st;
  for i in 1 .. 60 loop
    exit when v ->> 'end' is not null;
    -- Even brave mates know when it is time to go.
    v := public.sea_play(v, public.sea_mates(v, case when v_mood = 'fight' and (v ->> 'mh')::numeric >= 30 then 'fight' else 'run' end));
  end loop;
  if v ->> 'end' is null then v := v || '{"end": "fled"}'::jsonb; end if;
  update public.sea_battles set st = v, away = true where id = bid;
  perform public.sea_finish(bid, t + make_interval(mins => 5));
end $$;

-- A beaten ship is towed to the nearest port. It is never lost, but part of the cargo is.
create or replace function public.ship_towed(sid bigint, t timestamptz, p_why text) returns integer language plpgsql security definer set search_path to 'public' as $$
declare s public.ships; w public.sea_waters; sp jsonb; port text; x numeric; cid uuid; before int; gone int;
begin
  select * into s from public.ships where id = sid;
  select * into w from public.sea_waters where id = s.water;
  sp := public.ship_spec(s.hull, s.build, s.parts);
  select p.city into port from public.sea_ports p join public.regions r on r.id = p.region order by power(r.x - w.x, 2) + power(r.y - w.y, 2) limit 1;
  x := public.ct('ship_tow') * (1 - least(0.9, coalesce((sp -> 'fx' ->> 'tow')::numeric, 0)))
       * case when p_why = 'battle' then 1 - coalesce((select b.hidden from public.ship_builds b where b.id = s.build), 0) else 1 end;
  select coalesce(sum(qty), 0) into before from public.ship_goods where ship_id = sid;
  update public.ship_goods set qty = greatest(1, qty - ceil(qty * x)::int) where ship_id = sid;
  select before - coalesce(sum(qty), 0) into gone from public.ship_goods where ship_id = sid;
  update public.ships set hp = (sp ->> 'hp')::numeric * 0.1, hp_at = t, rations = 0 where id = sid;
  for cid in select a.character_id from public.ship_aboard a where a.ship_id = sid order by 1 loop
    perform public.write_log(cid, 'loss', case when p_why = 'battle' then format('%s is beaten. Fishermen tow what is left of her to %s, and %s of the cargo are gone.', s.name, (select name from public.zones where id = port), gone)
      else format('%s takes on water faster than you can bail. Fishermen tow it to %s, and part of the cargo stays with the sea.', s.name, (select name from public.zones where id = port)) end);
  end loop;
  perform public.ship_in_port(sid, port, t);
  return gone;
end $$;

-- It is over: the hull, the crew, the loot, and the voyage goes on.
create or replace function public.sea_finish(bid bigint, t timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare b public.sea_battles; s public.ships; f public.sea_foes; sp jsonb; mx numeric; fin text; part numeric; mh numeric; ids uuid[]; cid uuid; room int; n int; r record; res jsonb := '{}'::jsonb; coins int; gain int; before int; after int; lv int; hx int;
  v_tier int; won boolean; gone int := 0; lost_men int; nm text; go boolean;
begin
  select * into b from public.sea_battles where id = bid;
  select * into s from public.ships where id = b.ship_id;
  select * into f from public.sea_foes where id = b.foe;
  sp := public.ship_spec(s.hull, s.build, s.parts); mx := (sp ->> 'hp')::numeric; fin := b.st ->> 'end'; nm := b.foe_name;
  part := case when fin in ('taken', 'struck', 'dead') then 1 when fin in ('sunk', 'calmed') then 0.5 else 0 end; won := part > 0;
  mh := (b.st ->> 'mh')::numeric;
  -- After a victory there is time for the worst holes, and theirs have good planks.
  if won and mh < b.hull then mh := mh + (b.hull - mh) * 0.35; end if;
  lost_men := round(b.sailors * (1 - least(1, (b.st ->> 'mc')::numeric / greatest(1, (b.st ->> 'm0')::numeric))) * case when fin = 'lost' then 0.6 else 1 end);
  update public.ships set state = 'anchored', hp = mx * mh / 100, hp_at = t, sailors = greatest(0, sailors - lost_men),
         used = case when sp -> 'fx' ? 'save' and not (b.st ->> 'save')::boolean and coalesce((used ->> 'save')::timestamptz, '-infinity') < b.started_at - interval '1 day' then used || jsonb_build_object('save', b.started_at) else used end
   where id = s.id returning * into s;
  select coalesce(array_agg(a.character_id order by a.character_id), '{}') into ids from public.ship_aboard a where a.ship_id = s.id;
  coins := 0;
  if won then
    v_tier := public.level_tier(b.level); room := public.ship_room(s);
    -- Materials of these waters. What does not fit into the hold goes back to the sea.
    for r in select q.id, greatest(1, round((case when q.kind in ('ore', 'wood', 'hide', 'gem', 'herb', 'rag') then 15 else 5 end) * f.haul * part * (0.8 + 0.4 * public.rnd())))::int n
               from (select x.id, x.kind from public.resources x where x.tier = v_tier and x.kind = any (case when f.sort = 'beast' then array['hide', 'gem', 'herb', 'leather', 'cutgem'] else array['ore', 'wood', 'hide', 'gem', 'herb', 'rag', 'ingot', 'plank', 'leather', 'cloth'] end)
                      order by public.rnd() limit 3) q loop
      n := least(room, r.n); room := room - n;
      if n > 0 then
        insert into public.ship_goods (ship_id, resource_id, qty) values (s.id, r.id, n) on conflict (ship_id, resource_id) do update set qty = ship_goods.qty + excluded.qty;
        res := res || jsonb_build_object(r.id, n);
      end if;
      gone := gone + r.n - n;
    end loop;
    coins := round(b.level * (5 + b.level / 5.0) * part * (0.8 + 0.4 * public.rnd()) / greatest(1, cardinality(ids)))::int;
  end if;
  foreach cid in array ids loop
    gain := round((case when won then 90 * f.haul when fin = 'lost' then 30 else 15 end) * case when b.away then 0.5 else 1 end * (1 + coalesce((sp -> 'fx' ->> 'xp')::numeric, 0)))::int;
    select l.xp into before from public.sea_log l where l.character_id = cid; before := coalesce(before, 0);
    insert into public.sea_log (character_id, xp, fights, wins) values (cid, gain, 1, won::int)
    on conflict (character_id) do update set xp = least(public.prof_xp_for(100), sea_log.xp + gain), fights = sea_log.fights + 1, wins = sea_log.wins + excluded.wins returning xp into after;
    hx := 0;
    if won then
      select level into lv from public.characters where id = cid;
      hx := round((b.level * 12 + 6) * (2 + 2 * f.haul) * part * public.xp_gap(lv, b.level) * case when b.away then 0.5 else 1 end)::int;
      update public.characters set gold = least(2000000000, gold::bigint + coins)::int where id = cid;
      if hx > 0 then perform public.give_xp(cid, hx); end if;
    end if;
    perform public.write_log(cid, case when won then 'win' when fin = 'lost' then 'loss' else 'info' end, case fin
      when 'taken' then format('You take %s by storm (%s turns). +%s XP, +%s gold each, and her cargo goes into your hold.', nm, b.st ->> 'turn', hx, coins)
      when 'struck' then format('%s strikes her flag (%s turns). +%s XP, +%s gold each, and her cargo goes into your hold.', nm, b.st ->> 'turn', hx, coins)
      when 'sunk' then format('%s sinks (%s turns). +%s XP, +%s gold each, and half of her cargo floats.', nm, b.st ->> 'turn', hx, coins)
      when 'dead' then format('You kill it: %s (%s turns). +%s XP, +%s gold each, and what it swallowed goes into your hold.', nm, b.st ->> 'turn', hx, coins)
      when 'calmed' then format('%s has had enough of you (%s turns). +%s XP, +%s gold each.', nm, b.st ->> 'turn', hx, coins)
      when 'gone' then format('%s gets away from you.', nm)
      when 'lost' then format('%s beats you (%s turns).', nm, b.st ->> 'turn')
      else format('You get away from %s.', nm) end);
    if public.prof_level_of(after) > public.prof_level_of(before) then perform public.write_log(cid, 'info', format('Sailing rises to %s.', public.prof_level_of(after))); end if;
    update public.characters set action = null, action_zone = null, action_started_at = null, action_ends_at = null where id = cid and action = 'sail';
  end loop;
  if fin = 'dead' and b.level >= 50 then
    perform public.system_chat(format('The crew of %s has killed a sea monster: %s (lv %s)!', s.name, nm, b.level));
  end if;
  if fin = 'lost' then gone := public.ship_towed(s.id, t, 'battle'); end if;
  go := fin <> 'lost' and cardinality(b.route) > 0 and mh >= 25;
  update public.sea_battles set status = 'over', ended_at = t, turn_ends_at = null, orders = '{}', ready = '{}',
         loot = jsonb_build_object('res', res, 'gold', coins, 'gone', gone, 'men', lost_men, 'xp', coalesce(hx, 0), 'sailing', gain, 'on', go, 'port', case when fin = 'lost' then (select city from public.ships where id = s.id) end) where id = bid;
  delete from public.sea_battles where ship_id = s.id and status = 'over' and ended_at < t - interval '2 days';
  if go then
    update public.ships set route = b.route, dock_at = b.dock_at where id = s.id;
    perform public.ship_leg(s.id, t);
  elsif fin <> 'lost' then
    foreach cid in array ids loop perform public.write_log(cid, 'info', format('%s drops anchor at %s.', s.name, (select name from public.zones where id = 'sea_' || b.water))); end loop;
  end if;
  perform public.sea_poke(s.id, null);
end $$;

-- Everybody aboard who can fight goes over the rail: an ordinary fight, in a group if there are several. False if nobody can.
create or replace function public.sea_storm(bid bigint) returns boolean language plpgsql security definer set search_path to 'public' as $$
declare b public.sea_battles; m public.monsters; ids uuid[]; n int; hp int; g public.party_fights; x public.battles; cid uuid; nm text;
begin
  select * into b from public.sea_battles where id = bid;
  select coalesce(array_agg(c.id order by c.id), '{}') into ids from public.characters c
   where c.id = any(public.sea_awake(b.ship_id)) and c.action = 'sail' and c.auto_monster is null and public.current_hp(c.id) >= 1
     and not exists (select 1 from public.battles y where y.character_id = c.id and y.status = 'active');
  n := cardinality(ids);
  if n = 0 then return false; end if;
  select * into m from public.monsters where zone_id = 'corsair_deck' order by abs(level - b.level), level limit 1;
  -- Every sailor the guns took off their deck is one less behind their captain.
  hp := least(2000000000, round(m.hp * (1 + 0.75 * (n - 1)) * (0.45 + 0.55 * (b.st ->> 'fc')::numeric / (b.st ->> 'xc')::numeric)))::int;
  insert into public.party_fights (party_id, monster_id, monster_name, monster_level, kind, monster_hp, monster_max_hp, monster_heavy, m_dmg_type, m_res, strikes, turn, turn_ends_at, log, zone_id)
  values (null, m.id, m.name, m.level, m.kind, hp, hp, m.heavy_every, m.dmg_type, m.resist, case when n >= 3 then 2 else 1 end, 1, now() + public.party_turn_time(),
          jsonb_build_array(public.log_ev(1, 'info', 'l_sea_storm', jsonb_build_array(b.foe_name, m.name, m.level), format('You swing over to %s. %s (lv %s) is waiting for you.', b.foe_name, m.name, m.level))), 'sea_' || b.water)
  returning * into g;
  foreach cid in array ids loop
    update public.characters set action = 'fight', action_zone = 'sea_' || b.water, action_ends_at = null where id = cid;
    x := public.battle_new(cid, m.id, 'manual');
    update public.battles set group_id = g.id, monster_hp = hp, monster_max_hp = hp, xp_share = 1, gold_share = 0.75, log = g.log where id = x.id;
  end loop;
  update public.sea_battles set status = 'boarding', fight_id = g.id, turn_ends_at = null, orders = '{}', ready = '{}', missed = 0 where id = bid;
  return true;
end $$;

-- The fight on their deck is over.
create or replace function public.sea_stormed(bid bigint, t timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare b public.sea_battles; g public.party_fights; v jsonb; k numeric; mc numeric; l jsonb;
begin
  select * into b from public.sea_battles where id = bid;
  select * into g from public.party_fights where id = b.fight_id;
  v := b.st;
  update public.characters c set action = 'sail', action_zone = 'sea_' || b.water, action_started_at = t, action_ends_at = null
    from public.ship_aboard a where a.ship_id = b.ship_id and c.id = a.character_id and c.action is null;
  if g.status = 'won' then
    v := v || jsonb_build_object('end', 'taken', 'fc', 0, 'log', (v -> 'log') || public.log_ev((v ->> 'turn')::int, 'win', 'l_sea_taken', '[]'::jsonb, 'Your boarders take the deck, and with it the ship and the whole cargo.'));
    update public.sea_battles set st = v where id = bid;
    perform public.sea_finish(bid, t);
    return;
  end if;
  -- What was done to their captain counts: the deck is emptier than before.
  k := coalesce(g.monster_hp::numeric / greatest(1, g.monster_max_hp), 1);
  mc := greatest(0, (v ->> 'mc')::numeric - case when g.status = 'lost' then 10 else 5 end);
  l := public.log_ev((v ->> 'turn')::int, 'loss', 'l_sea_thrown', '[]'::jsonb, 'Thrown back! The ropes are cut, and the ships drift apart.');
  v := v || jsonb_build_object('mc', mc, 'fc', greatest(2, round((v ->> 'fc')::numeric * (0.4 + 0.6 * k))), 'd', 1, 'hook', false, 'turn', (v ->> 'turn')::int + 1, 'log', (v -> 'log') || l, 'shots', '[]'::jsonb,
                                 'end', case when mc <= 0 then 'lost' end);
  v := v || jsonb_build_object('plan', case when mc > 0 then public.sea_plan(v) end);
  update public.sea_battles set st = v, status = 'active', fight_id = null, turn_ends_at = t + make_interval(secs => public.ct('ship_turn')) where id = bid;
  if mc <= 0 then perform public.sea_finish(bid, t); end if;
end $$;

-- One turn is played with the orders that were given; the mates see to the rest.
create or replace function public.sea_step(bid bigint, t timestamptz) returns void language plpgsql security definer set search_path to 'public' as $$
declare b public.sea_battles; o jsonb; v jsonb; k text;
begin
  select * into b from public.sea_battles where id = bid;
  o := public.sea_mates(b.st, 'fight');
  if o ->> 'board' = 'board' then o := o || '{"board": "shoot"}'::jsonb; end if;   -- nobody storms a ship without being asked
  for k in select key from jsonb_each_text(b.orders) loop
    if public.sea_cannot(b.st, k, b.orders ->> k) is null then o := o || jsonb_build_object(k, b.orders ->> k); end if;
  end loop;
  if o ->> 'board' = 'board' and t > now() - interval '1 minute' and public.sea_storm(bid) then return; end if;
  v := public.sea_play(b.st, o);
  update public.sea_battles set st = v, orders = '{}', ready = '{}', missed = case when b.orders = '{}'::jsonb then missed + 1 else 0 end, turn_ends_at = t + make_interval(secs => public.ct('ship_turn')) where id = bid;
  if v ->> 'end' is not null then perform public.sea_finish(bid, t); end if;
end $$;

-- Brings the battle of a ship (locked) up to now.
create or replace function public.sea_settle(sid bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare b public.sea_battles; g public.party_fights;
begin
  for i in 1 .. 8 loop
    select * into b from public.sea_battles where ship_id = sid and status <> 'over' for update;
    if b.id is null then update public.ships set state = 'anchored' where id = sid and state = 'battle'; return; end if;
    if b.status = 'boarding' then
      select * into g from public.party_fights where id = b.fight_id for update;
      -- Everybody has left their screens in the middle of the fight: instinct ends it.
      if g.status = 'active' and g.turn_ends_at < now() - interval '3 minutes' then
        for j in 1 .. 60 loop
          update public.party_fights set turn_ends_at = now() - interval '1 second' where id = g.id returning * into g;
          g := public.party_timeout(g); perform public.party_fight_save(g);
          exit when g.status <> 'active';
        end loop;
      end if;
      if g.status = 'active' then return; end if;
      perform public.sea_stormed(b.id, now());
      return;
    end if;
    if b.turn_ends_at > now() then return; end if;
    if b.missed >= 2 then perform public.sea_alone(b.id, b.turn_ends_at); return; end if;
    perform public.sea_step(b.id, b.turn_ends_at);
  end loop;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 6. The voyage learns about them
-- ---------------------------------------------------------------------------------------------------------------
-- The ship reaches the water it was heading for. As in 0278, but somebody may be waiting there.
create or replace function public.ship_arrive(sid bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare s public.ships; w public.sea_waters; sp jsonb; t timestamptz; mx numeric; now_hp numeric; hurt numeric; sight text; u jsonb; miles numeric; cid uuid; gain int; before int; after int;
  first boolean; wn text; ends boolean; need int; x numeric; foe record;
begin
  select * into s from public.ships where id = sid;
  select * into w from public.sea_waters where id = s.to_water;
  sp := public.ship_spec(s.hull, s.build, s.parts); mx := (sp ->> 'hp')::numeric; t := s.arrives_at; u := s.used;
  miles := sqrt(power(w.x - s.from_x, 2) + power(w.y - s.from_y, 2));
  now_hp := public.ship_hp(s, sp, t);
  hurt := mx * 0.004 * w.kind * (1 - public.soft_up(coalesce((sp -> 'fx' ->> 'wear')::numeric, 0), 0.7));
  sight := public.sea_sight(w.id, t);
  if sight = 'storm' and sp -> 'fx' ? 'calm' and coalesce((u ->> 'calm')::timestamptz, '-infinity') < t - interval '1 day' then
    u := u || jsonb_build_object('calm', t); sight := 'sung';
  end if;
  if sight = 'storm' then
    -- A ship that is only just good enough for the water suffers more in it.
    need := (array[13, 36, 52, 68])[w.kind];
    hurt := hurt + mx * (0.05 + 0.03 * w.kind) * (0.7 + 0.6 * public.rnd()) * greatest(0.5, least(1.2, 1.2 - 0.03 * ((sp ->> 'rough')::int - need)))
                      * (1 - public.soft_up(coalesce((sp -> 'fx' ->> 'storm')::numeric, 0), 0.7));
  end if;
  now_hp := now_hp - hurt;
  if now_hp <= 0 and sp -> 'fx' ? 'save' and coalesce((u ->> 'save')::timestamptz, '-infinity') < t - interval '1 day' then
    u := u || jsonb_build_object('save', t); now_hp := mx * 0.1;
  end if;
  select name into wn from public.zones where id = 'sea_' || w.id;
  ends := cardinality(s.route) = 0 or now_hp < mx * 0.25;
  update public.ships set water = w.id, city = null, state = 'anchored', to_water = null, from_x = null, from_y = null, started_at = null, arrives_at = null, hp = greatest(0, now_hp), hp_at = t, used = u,
         route = case when ends then '{}' else s.route end where id = sid;
  for cid in select a.character_id from public.ship_aboard a where a.ship_id = sid order by 1 loop
    x := 1 + coalesce((sp -> 'fx' ->> 'xp')::numeric, 0);
    gain := round(10 * miles * (0.75 + 0.25 * w.kind) * x * case when sight = 'storm' then 1.5 else 1 end)::int;
    select l.xp, w.id <> all(l.seen) into before, first from public.sea_log l where l.character_id = cid;
    first := coalesce(first, true); before := coalesce(before, 0);
    if first then gain := gain + 10 * w.kind; end if;
    insert into public.sea_log (character_id, xp, miles, storms, seen) values (cid, gain, miles, (sight is not distinct from 'storm')::int, array[w.id])
    on conflict (character_id) do update set xp = least(public.prof_xp_for(100), sea_log.xp + gain), miles = sea_log.miles + excluded.miles, storms = sea_log.storms + excluded.storms,
      seen = case when first then sea_log.seen || w.id else sea_log.seen end
    returning xp into after;
    if public.prof_level_of(after) > public.prof_level_of(before) then perform public.write_log(cid, 'info', format('Sailing rises to %s.', public.prof_level_of(after))); end if;
    if sight = 'storm' then perform public.write_log(cid, 'loss', format('A storm over %s. %s loses %s hull.', wn, s.name, round(hurt)));
    elsif sight = 'sung' then perform public.write_log(cid, 'info', format('A storm waits over %s, and the mermaid of %s sings it to sleep.', wn, s.name)); end if;
    update public.characters set location = 'sea_' || w.id, city_spot = null, action = null, action_zone = null, action_started_at = null, action_ends_at = null where id = cid;
  end loop;

  if now_hp <= 0 then perform public.ship_towed(sid, t, 'sea'); return; end if;
  -- Beyond the home waters corsairs do not wait for an invitation, and in the dark water neither do the beasts. A strong ship they leave alone.
  if (sight = 'sail' and w.kind >= 2 or sight = 'beast' and w.kind >= 3)
     and not exists (select 1 from public.sea_battles b where b.ship_id = sid and b.water = w.id and b.block = public.sea_block(w.id, t)) then
    select * into foe from public.sea_foe_at(w.id, t, sight);
    if foe.foe is not null and (sight = 'beast' or (public.sea_match((select y from public.ships y where y.id = sid), foe.level, foe.foe) ->> 'worth')::numeric < public.ct('ship_shy')) then
      perform public.sea_begin(sid, foe.foe, foe.level, foe.name, t, false, case when ends then '{}' else s.route end, s.dock_at);
      return;
    end if;
  end if;
  if not ends then perform public.ship_leg(sid, t);
  elsif s.dock_at is not null and cardinality(s.route) = 0 then perform public.ship_in_port(sid, s.dock_at, t);
  else
    update public.ships set dock_at = null, hungry = false where id = sid;
    for cid in select a.character_id from public.ship_aboard a where a.ship_id = sid order by 1 loop
      perform public.write_log(cid, 'info', case when cardinality(s.route) > 0 then format('The hull groans. %s stops at %s before it gets worse.', s.name, wn) else format('%s drops anchor at %s.', s.name, wn) end);
    end loop;
  end if;
end $$;

select pg_temp.patch('public.ship_settle(bigint)', $a$  if s.state = 'sailing' and s.arrives_at <= now() then$a$, $b$  if s.state = 'battle' then
    perform 1 from public.characters c join public.ship_aboard a on a.character_id = c.id where a.ship_id = sid order by c.id for update of c;
    perform public.sea_settle(sid);
    select * into s from public.ships where id = sid;
  end if;
  if s.state = 'sailing' and s.arrives_at <= now() then$b$);
-- A boarding fight of its own turns is left alone until it is over, so that nobody waits for a lock.
select pg_temp.patch('public.ship_settle_hero(uuid)', $a$or (s.state = 'sailing' and s.arrives_at <= now())) order by 1$a$, $b$or (s.state = 'sailing' and s.arrives_at <= now())
                    or (s.state = 'battle' and exists (select 1 from public.sea_battles b left join public.party_fights g on g.id = b.fight_id where b.ship_id = s.id and b.status <> 'over'
                                                         and (b.turn_ends_at <= now() or (b.status = 'boarding' and (g.id is null or g.status <> 'active' or g.turn_ends_at < now() - interval '3 minutes')))))) order by 1$b$);
select pg_temp.patch('public.ship_settle_hero(uuid)', $a$on s.id = a.ship_id and s.state = 'sailing' where$a$, $b$on s.id = a.ship_id and s.state in ('sailing', 'battle') where$b$);

-- What can be seen from these waters, so many waters far: {"12": {"k": "storm", "until": …}}. A sail or a beast also tells who it is, unless this ship has met them.
create or replace function public.sea_watch(p_from int[], p_far int, p_wreck numeric, cid uuid) returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare a int[] := p_from; b int[] := p_from; own public.ships;
begin
  for i in 1 .. least(4, p_far) loop
    b := coalesce((select array_agg(distinct n) from public.sea_waters w, unnest(w.near) n where w.id = any(b) and n <> all(a)), '{}');
    a := a || b;
  end loop;
  select x.* into own from public.ship_aboard o join public.ships x on x.id = o.ship_id where o.character_id = cid;
  return coalesce((select jsonb_object_agg(q.id, jsonb_build_object('k', q.k, 'until', to_timestamp((public.sea_block(q.id, now()) + 1) * 7200 - q.id * 613))
                       || case when q.k in ('sail', 'beast') then (select jsonb_build_object('foe', f.foe, 'lv', f.level, 'name', f.name, 'worth', case when own.id is not null then public.sea_match(own, f.level, f.foe) -> 'worth' end) from public.sea_foe_at(q.id, now(), q.k) f) else '{}'::jsonb end)
                     from (select x.id, public.sea_sight(x.id, now(), p_wreck) k from unnest(a) x(id)) q
                    where q.k is not null
                      and not (q.k = 'wreck' and exists (select 1 from public.sea_wrecks s where s.character_id = cid and s.water = q.id and s.block = public.sea_block(q.id, now())))
                      and not (q.k in ('sail', 'beast') and exists (select 1 from public.sea_battles e where e.ship_id = own.id and e.water = q.id and e.block = public.sea_block(q.id, now())))), '{}'::jsonb);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 7. What the players do
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.sea_battle_json(b public.sea_battles, cid uuid) returns json language sql stable security definer set search_path to 'public' as $$
  select case when b.id is null then null else json_build_object('id', b.id, 'status', b.status, 'ship', b.ship_id, 'ship_name', s.name, 'captain', s.owner_id, 'water', b.water, 'level', b.level, 'mine', b.mine, 'away', b.away,
    'foe', json_build_object('id', f.id, 'sort', f.sort, 'title', f.name, 'name', b.foe_name, 'limb', f.limb, 'blurb', f.blurb),
    'st', (b.st - 'sk') || jsonb_build_object('log', coalesce((select jsonb_agg(e order by i) from jsonb_array_elements(b.st -> 'log') with ordinality z(e, i) where (e ->> 't')::int >= (b.st ->> 'turn')::int - 2), '[]'::jsonb), 'odds', public.sea_odds(b.st)),
    'skill', b.st -> 'sk', 'mates', case when b.status = 'active' then public.sea_mates(b.st, 'fight') end, 'armed', jsonb_typeof(b.st -> 'far') is not distinct from 'array', 'guns', (select g.name from public.ship_guns g where g.id = s.guns),
    'posts', coalesce((select json_object_agg(p.key, json_build_object('id', c.id, 'name', c.name, 'ready', c.id = any(b.ready), 'awake', c.seen_at > now() - interval '3 minutes')) from jsonb_each_text(b.posts) p join public.characters c on c.id = p.value::uuid), '{}'::json),
    'orders', b.orders, 'ready', cid = any(b.ready), 'turn_ends_at', b.turn_ends_at, 'fight', b.fight_id, 'fighting', exists (select 1 from public.battles x where x.group_id = b.fight_id and x.character_id = cid),
    'loot', b.loot, 'started_at', b.started_at, 'ended_at', b.ended_at) end
    from public.ships s, public.sea_foes f where s.id = b.ship_id and f.id = b.foe
$$;

-- The battle this hero is in, brought up to now; or the last one of the ship they were on, for a while.
create or replace function public.sea_battle() returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); sid bigint; b public.sea_battles;
begin
  if c.id is null then return null; end if;
  perform public.ship_settle_hero(c.id);
  select ship_id into sid from public.ship_aboard where character_id = c.id;
  select * into b from public.sea_battles where ship_id = sid and status <> 'over';
  if b.id is null then
    select x.* into b from public.sea_battles x join public.ships s on s.id = x.ship_id
     where x.status = 'over' and x.ended_at > now() - interval '6 hours' and (x.ship_id = sid or s.owner_id = c.id or x.posts @> any (select jsonb_build_object(p, c.id) from unnest(array['helm', 'guns', 'deck', 'board']) p))
     order by x.ended_at desc limit 1;
  end if;
  return public.sea_battle_json(b, c.id);
end $$;

create or replace function public.sea_my_battle(c public.characters) returns public.sea_battles language plpgsql security definer set search_path to 'public' as $$
declare sid bigint; b public.sea_battles;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select ship_id into sid from public.ship_aboard where character_id = c.id;
  if sid is not null then perform public.ship_settle(sid); end if;
  select * into b from public.sea_battles where ship_id = sid and status <> 'over' for update;
  if b.id is null then raise exception 'The battle is over' using detail = public.err_ev('e_sea_over', '[]'::jsonb); end if;
  return b;
end $$;

-- The orders of this hero for this turn: {"helm": "close", …}. Their own post, and for the captain every post that nobody has. The turn is played as soon as everybody at a post has spoken.
create or replace function public.sea_order(p_turn int, p_orders jsonb) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); b public.sea_battles := public.sea_my_battle(c); cap boolean; k text; v text; no text; holder uuid; awake uuid[];
begin
  if b.status <> 'active' or (b.st ->> 'turn')::int <> p_turn then return public.sea_battle_json(b, c.id); end if;   -- that turn has been played
  cap := exists (select 1 from public.ships where id = b.ship_id and owner_id = c.id);
  awake := public.sea_awake(b.ship_id) || c.id;
  for k, v in select key, value from jsonb_each_text(coalesce(p_orders, '{}'::jsonb)) loop
    holder := (b.posts ->> k)::uuid;
    if not (coalesce(holder = c.id, false) or (cap and (holder is null or holder <> all(awake)))) then
      raise exception 'Somebody else stands at that post' using detail = public.err_ev('e_sea_post', '[]'::jsonb);
    end if;
    no := public.sea_cannot(b.st, k, v);
    if no is not null and no <> 'unarmed' then raise exception 'That order cannot be given now' using detail = public.err_ev('e_sea_order', '[]'::jsonb); end if;
    if no is null then b.orders := b.orders || jsonb_build_object(k, v); end if;
  end loop;
  update public.sea_battles set orders = b.orders, ready = array_append(array_remove(ready, c.id), c.id) where id = b.id returning * into b;
  if not exists (select 1 from unnest(awake) a where a <> all(b.ready) and (exists (select 1 from jsonb_each_text(b.posts) p where p.value = a::text) or a = (select owner_id from public.ships where id = b.ship_id))) then
    perform public.sea_step(b.id, now());
    select * into b from public.sea_battles where id = b.id;
  end if;
  perform public.sea_poke(b.ship_id, c.id);
  return public.sea_battle_json(b, c.id);
end $$;

-- Walks over to another post that nobody has. A post holds one hero, and a hero holds one post.
create or replace function public.sea_post(p_post text) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); b public.sea_battles := public.sea_my_battle(c); v jsonb; k text;
begin
  if p_post is null or p_post not in ('helm', 'guns', 'deck', 'board') then raise exception 'That order cannot be given now' using detail = public.err_ev('e_sea_order', '[]'::jsonb); end if;
  if (b.posts ->> p_post)::uuid <> c.id and (b.posts ->> p_post)::uuid = any(public.sea_awake(b.ship_id)) then raise exception 'Somebody else stands at that post' using detail = public.err_ev('e_sea_post', '[]'::jsonb); end if;
  v := b.posts;
  for k in select key from jsonb_each_text(b.posts) where value = c.id::text loop v := v - k; end loop;
  v := v || jsonb_build_object(p_post, c.id);
  update public.sea_battles set posts = v, st = st || jsonb_build_object('sk', public.sea_skills(v, b.level)), orders = orders - p_post, ready = array_remove(ready, c.id) where id = b.id returning * into b;
  perform public.sea_poke(b.ship_id, c.id);
  return public.sea_battle_json(b, c.id);
end $$;

-- The captain goes after a sail, or a beast, on the water where the ship lies.
create or replace function public.sea_attack() returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.sea_hero(); s public.ships; k text; f record; b public.sea_battles;
begin
  select x.* into s from public.ship_aboard a join public.ships x on x.id = a.ship_id where a.character_id = c.id;
  if s.id is null or s.owner_id <> c.id then raise exception 'That is not your ship' using detail = public.err_ev('e_ship_not_yours', '[]'::jsonb); end if;
  if s.state <> 'anchored' then raise exception 'You are not at anchor' using detail = public.err_ev('e_ship_not_anchored', '[]'::jsonb); end if;
  k := public.sea_sight(s.water, now());
  if k is null or k not in ('sail', 'beast') or exists (select 1 from public.sea_battles x where x.ship_id = s.id and x.water = s.water and x.block = public.sea_block(s.water, now())) then
    raise exception 'There is nobody here to fight' using detail = public.err_ev('e_sea_nobody', '[]'::jsonb);
  end if;
  perform 1 from public.characters x join public.ship_aboard a on a.character_id = x.id where a.ship_id = s.id order by x.id for update of x;
  if exists (select 1 from public.ship_aboard a join public.battles y on y.character_id = a.character_id and y.status = 'active' where a.ship_id = s.id) then
    raise exception 'Somebody aboard is in a fight' using detail = public.err_ev('e_sea_busy', '[]'::jsonb);
  end if;
  select * into f from public.sea_foe_at(s.water, now(), k);
  update public.characters set seen_at = now() where id = c.id;
  perform public.sea_begin(s.id, f.foe, f.level, f.name, now(), true);
  select * into b from public.sea_battles where ship_id = s.id order by id desc limit 1;
  return public.sea_battle_json(b, c.id);
end $$;

-- What the shipyard's book says about guns, and who is out there.
select pg_temp.patch('public.ship_catalog()', $a$    'ports', (select$a$, $b$    'guns', (select json_agg(row_to_json(g) order by g.sort) from public.ship_guns g),
    'gun_natures', (select json_agg(json_build_object('id', n.id, 'word', n.word, 'does', n.does, 'fx', n.fx, 'name', r.name, 'tier', r.tier, 'pow', public.tier_pow(r.tier)) order by r.tier) from public.ship_gun_natures n join public.resources r on r.id = n.id),
    'foes', (select json_agg(json_build_object('id', f.id, 'sort', f.sort, 'name', f.name, 'blurb', f.blurb, 'lo', f.lo, 'hi', f.hi, 'kinds', f.kinds) order by f.sort desc, f.lo) from public.sea_foes f),
    'ports', (select$b$);
select pg_temp.patch('public.ship_json(public.ships,public.characters)', $a$    'open_to', s.open_to,$a$, $b$    'guns', public.ship_broadside(s), 'mood', s.mood, 'open_to', s.open_to,$b$);
select pg_temp.patch('public.ship_state()', $a$on_ship.state in ('anchored', 'sailing') then$a$, $b$on_ship.state in ('anchored', 'sailing', 'battle') then$b$);
select pg_temp.patch('public.ship_state()', $a$'wrecks', coalesce(l.wrecks, 0),$a$, $b$'wrecks', coalesce(l.wrecks, 0), 'fights', coalesce(l.fights, 0), 'wins', coalesce(l.wins, 0),$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 8. Who may call what, and what is translated
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare f regprocedure; begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'public'::regnamespace
             and p.proname in ('ship_broadside', 'ship_gun_count', 'ship_arm', 'ship_mood', 'ship_towed', 'ship_arrive', 'sea_sight', 'sea_watch', 'sea_foe_at', 'sea_par', 'sea_match', 'sea_skill', 'sea_skills', 'sea_odds', 'sea_plan', 'sea_mates',
               'sea_cannot', 'sea_play', 'sea_awake', 'sea_poke', 'sea_begin', 'sea_alone', 'sea_finish', 'sea_storm', 'sea_stormed', 'sea_step', 'sea_settle', 'sea_battle_json', 'sea_battle', 'sea_my_battle', 'sea_order', 'sea_post', 'sea_attack') loop
    execute format('revoke all on function %s from public, anon, authenticated', f);
  end loop;
end $$;
grant execute on function public.ship_arm(bigint, text, text), public.ship_mood(bigint, text), public.sea_battle(), public.sea_order(int, jsonb), public.sea_post(text), public.sea_attack() to authenticated;

select pg_temp.patch('public.tr_content_rows()', $a$    union all select 'Places', name, 'Ship build: ' || id from public.ship_builds$a$, $b$    union all select 'Places', name, 'Guns: ' || id from public.ship_guns   /* sea battles */
    union all select 'Places', blurb, 'Guns: ' || name from public.ship_guns
    union all select 'Places', word, 'Gun metal: ' || id from public.ship_gun_natures
    union all select 'Places', does, 'Gun metal: ' || id from public.ship_gun_natures
    union all select 'Monsters', name, 'At sea: ' || id from public.sea_foes
    union all select 'Monsters', blurb, 'At sea: ' || name from public.sea_foes
    union all select 'Monsters', limb, 'At sea: ' || name from public.sea_foes
    union all select 'Monsters', name, 'Corsair ship' from public.sea_names
    union all select 'Places', name, 'Ship build: ' || id from public.ship_builds$b$);

-- ---- Ukrainian (written by scripts/l10n0283/gen.mjs) ----
-- Interface, patch notes and journal lines (242)
with t(k, uk, src) as (values
  ('<strong>Hulls:</strong> the <strong>Skiff</strong> (2 heroes, 2,000 gold, 30 planks, 2 hours), from Sailing 15 the <strong>Cutter</strong> (4 heroes, 10,000 gold, 90 planks, 8 hours), and from Sailing 35 the <strong>Brig</strong> (4 heroes, 45,000 gold, 260 planks, 24 hours). The Frigate and the Galleon come later.', '<strong>Корпуси:</strong> <strong>Ялик</strong> (2 герої, 2 000 золота, 30 дощок, 2 години), з Мореплавства 15 <strong>Куттер</strong> (4 герої, 10 000 золота, 90 дощок, 8 годин), а з Мореплавства 35 <strong>Бриг</strong> (4 герої, 45 000 золота, 260 дощок, 24 години). Фрегат і Галеон з’являться пізніше.', '<strong>Hulls:</strong> the <strong>Skiff</strong> (2 heroes, 2,000 gold, 30 planks, 2 hours), from Sailing 15 the <strong>Cutter</strong> (4 heroes, 10,000 gold, 90 planks, 8 hours), and from Sailing 35 the <strong>Brig</strong> (4 heroes, 45,000 gold, 260 planks, 24 hours). The Frigate and the Galleon come later.'),
  ('<strong>Builds:</strong> Even, Slim (faster, less room), Broad (more room, slower), Deep (more hull, takes rougher water, a little slower) and Sly (a hidden hold: whoever beats you finds only a tenth of the cargo).', '<strong>Будова:</strong> Рівний, Вузький (швидший, менше місця), Широкий (більше місця, повільніший), Глибокий (міцніший корпус, витримує неспокійнішу воду, трохи повільніший) і Хитрий (потайний трюм: хто вас переможе, знайде лише десяту частину вантажу).', '<strong>Builds:</strong> Even, Slim (faster, less room), Broad (more room, slower), Deep (more hull, takes rougher water, a little slower) and Sly (a hidden hold: whoever beats you finds only a tenth of the cargo).'),
  ('<strong>Guns</strong> are cast at the Shipyard for a finished ship: three ingots for each gun and a tenth of the price of the hull. A Skiff carries 2, a Cutter 4, a Brig 10. <strong>Cannons</strong> are good at every distance, <strong>long guns</strong> are fewer but hit from far away, <strong>smashers</strong> are fewer still and terrible from near. A better tier of metal hits harder, and each of the 18 metals does something of its own. New guns give half of the old metal back.', '<strong>Гармати</strong> відливають на Корабельні для готового корабля: три зливки на кожну гармату й десята частина ціни корпусу. Ялик несе 2, Куттер 4, Бриг 10. <strong>Гармати</strong> добрі на будь-якій відстані, <strong>довгих гармат</strong> менше, зате вони б’ють здалеку, <strong>трощильниць</strong> ще менше, і зблизька вони страшні. Метал кращого рангу б’є сильніше, і кожен із 18 металів робить щось своє. Нові гармати повертають половину старого металу.', '<strong>Guns</strong> are cast at the Shipyard for a finished ship: three ingots for each gun and a tenth of the price of the hull. A Skiff carries 2, a Cutter 4, a Brig 10. <strong>Cannons</strong> are good at every distance, <strong>long guns</strong> are fewer but hit from far away, <strong>smashers</strong> are fewer still and terrible from near. A better tier of metal hits harder, and each of the 18 metals does something of its own. New guns give half of the old metal back.'),
  ('<strong>The lookout</strong> sees the waters around the ship. A <strong>storm</strong> ⛈ tears at the hull, but Sailing grows faster in it. In a water without <strong>wind</strong> 〰 the ship takes a third longer. Over a <strong>shoal</strong> 🐟 you catch twice as many extra fish. A <strong>wreck</strong> ⚓ can be searched once by every hero, for gold and materials. A <strong>strange sail</strong> 🏴 or <strong>something big under the water</strong> 🐙 is somebody to fight (see Battles at sea). All of them last up to two hours.', '<strong>Дозорець</strong> бачить води довкола корабля. <strong>Буря</strong> ⛈ шматує корпус, але Мореплавство в ньому росте швидше. У воді без <strong>вітру</strong> 〰 корабель іде на третину довше. Над <strong>косяком</strong> 🐟 ви ловите вдвічі більше додаткової риби. <strong>Уламки</strong> ⚓ кожен герой може обшукати один раз: там золото й матеріали. <strong>Чуже вітрило</strong> 🏴 або <strong>щось велике під водою</strong> 🐙 означає, що є з ким битися (див. «Морські битви»). Усе це триває до двох годин.', '<strong>The lookout</strong> sees the waters around the ship. A <strong>storm</strong> ⛈ tears at the hull, but Sailing grows faster in it. In a water without <strong>wind</strong> 〰 the ship takes a third longer. Over a <strong>shoal</strong> 🐟 you catch twice as many extra fish. A <strong>wreck</strong> ⚓ can be searched once by every hero, for gold and materials. A <strong>strange sail</strong> 🏴 or <strong>something big under the water</strong> 🐙 is somebody to fight (see Battles at sea). All of them last up to two hours.'),
  ('<strong>The hold</strong> carries materials beside your Resource Bag: 500 in an Even Skiff, 1,500 in a Cutter, 4,000 in a Brig. Load and unload it in a harbour or from the beach.', '<strong>Трюм</strong> везе матеріали окремо від вашої Сумки ресурсів: 500 у рівному Ялику, 1 500 у Куттері, 4 000 у Бригу. Завантажуйте й розвантажуйте його в гавані або з берега.', '<strong>The hold</strong> carries materials beside your Resource Bag: 500 in an Even Skiff, 1,500 in a Cutter, 4,000 in a Brig. Load and unload it in a harbour or from the beach.'),
  ('⚔ Battles at sea', '⚔ Морські битви', '⚔ Battles at sea'),
  ('<strong>Who is out there.</strong> The chart shows corsairs 🏴 and sea beasts 🐙 near your ship, with their level. Tap one to read who it is and how strong it is beside your ship. In home waters they leave you alone. From the outer ocean on corsairs attack every ship that is not much stronger than theirs, and in the dark water the beasts do too. The quickest way goes around them when it can. To attack somebody yourself, sail into that water, drop anchor and press <strong>Attack</strong>.', '<strong>Хто там плаває.</strong> Карта показує корсарів 🏴 і морських звірів 🐙 поблизу вашого корабля та їхній рівень. Торкніться позначки, щоб прочитати, хто це і наскільки він сильний проти вашого корабля. У домашніх водах вас не чіпають. Починаючи із зовнішнього океану корсари нападають на кожен корабель, який не набагато сильніший за їхній, а в темній воді так роблять і звірі. Найшвидший шлях обминає їх, коли може. Щоб напасти самому, запливіть у ту воду, киньте якір і натисніть <strong>Напасти</strong>.', '<strong>Who is out there.</strong> The chart shows corsairs 🏴 and sea beasts 🐙 near your ship, with their level. Tap one to read who it is and how strong it is beside your ship. In home waters they leave you alone. From the outer ocean on corsairs attack every ship that is not much stronger than theirs, and in the dark water the beasts do too. The quickest way goes around them when it can. To attack somebody yourself, sail into that water, drop anchor and press <strong>Attack</strong>.'),
  ('<strong>Turns.</strong> A turn lasts up to 45 seconds. You always read first what the other side is about to do, and how much of it your orders would let through. Then every post gets one order, and everything happens at once: the helm, the boarders, the guns, the deck, and last the other side.', '<strong>Ходи.</strong> Хід триває до 45 секунд. Ви завжди спершу читаєте, що збирається зробити противник і скільки з того пропустять ваші накази. Потім кожен пост отримує один наказ, і все стається разом: стерно, абордажники, гармати, палуба, а останнім діє противник.', '<strong>Turns.</strong> A turn lasts up to 45 seconds. You always read first what the other side is about to do, and how much of it your orders would let through. Then every post gets one order, and everything happens at once: the helm, the boarders, the guns, the deck, and last the other side.'),
  ('<strong>Helm:</strong> a Broadside makes your volley almost half as strong again, but they hit you a fifth harder. Weave halves what comes at the ship. Close in and Pull away change the distance, and from three steps away you can escape if you have more sail than they do.', '<strong>Стерно:</strong> «Бортом» робить ваш залп майже наполовину сильнішим, але й вам дістається на п’яту частину більше. «Петляти» вдвічі зменшує те, що летить у корабель. «Ближче» і «Далі» змінюють відстань, а з трьох кроків можна втекти, якщо у вас більше вітрил, ніж у них.', '<strong>Helm:</strong> a Broadside makes your volley almost half as strong again, but they hit you a fifth harder. Weave halves what comes at the ship. Close in and Pull away change the distance, and from three steps away you can escape if you have more sail than they do.'),
  ('<strong>Guns:</strong> round shot breaks the hull, chain shot tears sails (or the arms of a beast), grapeshot takes sailors (or the rage of a beast) and works only from one step away or nearer.', '<strong>Гармати:</strong> ядра ламають корпус, ланцюги рвуть вітрила (або щупальця звіра), картеч забирає матросів (або лють звіра) і діє лише за крок або ближче.', '<strong>Guns:</strong> round shot breaks the hull, chain shot tears sails (or the arms of a beast), grapeshot takes sailors (or the rage of a beast) and works only from one step away or nearer.'),
  ('<strong>Deck:</strong> patch the hull, mend the sails, or brace, which takes a third off everything they do.', '<strong>Палуба:</strong> латати корпус, лагодити вітрила або триматися, що зменшує на третину все, що вам роблять.', '<strong>Deck:</strong> patch the hull, mend the sails, or brace, which takes a third off everything they do.'),
  ('<strong>Boarders:</strong> muskets take a few sailors, Repel throws back whoever swings over, Hooks pull the ships together, and Storm takes you over to their deck. There all heroes who are awake aboard fight the corsair captain in an ordinary party fight. The fewer sailors they have left, the weaker the captain is. Each of the seven captains can drop a piece that nobody else has.', '<strong>Абордажники:</strong> мушкети забирають кілька матросів, «Відбити» скидає тих, хто перестрибує до вас, «Гаки» стягують кораблі докупи, а «Штурм» веде вас на їхню палубу. Там усі герої на борту, які зараз у грі, б’ються з капітаном корсарів у звичайному бою гурту. Що менше в них лишилося матросів, то слабший капітан. Кожен із семи капітанів може залишити річ, якої немає ні в кого іншого.', '<strong>Boarders:</strong> muskets take a few sailors, Repel throws back whoever swings over, Hooks pull the ships together, and Storm takes you over to their deck. There all heroes who are awake aboard fight the corsair captain in an ordinary party fight. The fewer sailors they have left, the weaker the captain is. Each of the seven captains can drop a piece that nobody else has.'),
  ('<strong>How it ends.</strong> Sink a ship, and half of its cargo floats. Storm it, or leave it without a crew, and you get all of it. A dead beast leaves everything it swallowed, one that has had enough leaves half. The materials go into your hold, so sail with room to spare. Everybody aboard shares the gold and gets XP and Sailing.', '<strong>Чим це закінчується.</strong> Потопіть корабель, і половина вантажу спливе. Візьміть його штурмом або залиште без команди, і отримаєте все. Мертвий звір лишає все, що проковтнув, а той, з якого досить, половину. Матеріали йдуть у ваш трюм, тож пливіть із запасом місця. Усі на борту ділять золото й отримують досвід і Мореплавство.', '<strong>How it ends.</strong> Sink a ship, and half of its cargo floats. Storm it, or leave it without a crew, and you get all of it. A dead beast leaves everything it swallowed, one that has had enough leaves half. The materials go into your hold, so sail with room to spare. Everybody aboard shares the gold and gets XP and Sailing.'),
  ('<strong>Friends.</strong> Each hero stands at one post and gives its order, and does better there than the mates: Agility helps at the helm, Dexterity at the guns, Spirit on the deck, Strength with the boarders. The captain commands every post that has no hero. Whoever says nothing in time leaves the order to the mates.', '<strong>Друзі.</strong> Кожен герой стоїть на одному посту, віддає там наказ і робить це краще за матросів: біля стерна допомагає Спритність, біля гармат Вправність, на палубі Дух, з абордажниками Сила. Капітан командує всіма постами, де немає героя. Хто не встиг сказати вчасно, лишає наказ матросам.', '<strong>Friends.</strong> Each hero stands at one post and gives its order, and does better there than the mates: Agility helps at the helm, Dexterity at the guns, Spirit on the deck, Strength with the boarders. The captain commands every post that has no hero. Whoever says nothing in time leaves the order to the mates.'),
  ('<strong>While you are away</strong> the mates see to it. You choose on the Ship tab whether they try to get away or fight. They are not as good as you.', '<strong>Поки вас немає,</strong> усе роблять матроси. На вкладці «Корабель» ви обираєте, тікати їм чи битися. До вас їм далеко.', '<strong>While you are away</strong> the mates see to it. You choose on the Ship tab whether they try to get away or fight. They are not as good as you.'),
  ('<strong>If you lose,</strong> the ship is towed to the nearest port with a tenth of its hull, and a quarter of the cargo is gone. The ship is never lost, and your hero is unhurt.', '<strong>Якщо ви програли,</strong> корабель буксирують до найближчого порту з десятою частиною корпусу, а чверть вантажу зникає. Сам корабель не втратити ніколи, і ваш герой цілий.', '<strong>If you lose,</strong> the ship is towed to the nearest port with a tenth of its hull, and a quarter of the cargo is gone. The ship is never lost, and your hero is unhurt.'),
  ('A battle at sea: {0}', 'Морська битва: {0}', 'A battle at sea: {0}'),
  ('Back to the battle', 'Назад до битви', 'Back to the battle'),
  ('A battle at sea', 'Морська битва', 'A battle at sea'),
  ('{0}lv {1}{2}{3}', '{0}рів. {1}{2}{3}', '{0}lv {1}{2}{3}'),
  ('How a battle works', 'Як проходить битва', 'How a battle works'),
  ('Three things can break on a ship:', 'На кораблі можуть зламатися три речі:', 'Three things can break on a ship:'),
  ('the hull, the sails and the crew. Break the hull and she sinks: you fish out half of her cargo. Take the crew and she strikes her flag, or storm her deck: the whole cargo is yours. A beast has a body, something it grabs with, and rage.', 'корпус, вітрила й команда. Проламайте корпус, і корабель потоне: ви виловите половину вантажу. Лишіть його без команди, і він спустить прапор, або візьміть палубу штурмом: увесь вантаж ваш. У звіра є тіло, те, чим він хапає, і лють.', 'the hull, the sails and the crew. Break the hull and she sinks: you fish out half of her cargo. Take the crew and she strikes her flag, or storm her deck: the whole cargo is yours. A beast has a body, something it grabs with, and rage.'),
  ('You always see what comes next.', 'Ви завжди бачите, що буде далі.', 'You always see what comes next.'),
  ('Every turn each post gets one order, then everything happens at once: the helm, the boarders, the guns, the deck, and at last what they said they would do.', 'Щоходу кожен пост отримує один наказ, а потім усе стається разом: стерно, абордажники, гармати, палуба, і наостанок те, що обіцяв противник.', 'Every turn each post gets one order, then everything happens at once: the helm, the boarders, the guns, the deck, and at last what they said they would do.'),
  ('Heroes make a difference.', 'Герої багато важать.', 'Heroes make a difference.'),
  ('A post with a hero does better than one with mates, up to a quarter. Posts without a hero listen to the captain. Whoever says nothing in time leaves it to the mates.', 'Пост із героєм працює краще, ніж із матросами, до чверті. Пости без героя слухають капітана. Хто не встиг сказати вчасно, лишає справу матросам.', 'A post with a hero does better than one with mates, up to a quarter. Posts without a hero listen to the captain. Whoever says nothing in time leaves it to the mates.'),
  ('A beaten ship is towed to the nearest port. It is never lost, but a part of its cargo is.', 'Переможений корабель буксирують до найближчого порту. Його не втратити ніколи, а от частину вантажу так.', 'A beaten ship is towed to the nearest port. It is never lost, but a part of its cargo is.'),
  ('Nobody aboard was awake, so the mates saw to it.', 'На борту нікого не було в грі, тож усе зробили матроси.', 'Nobody aboard was awake, so the mates saw to it.'),
  ('💰 {0} gold', '💰 {0} золота', '💰 {0} gold'),
  ('+{0} Sailing', '+{0} Мореплавства', '+{0} Sailing'),
  ('The materials are in the hold.', 'Матеріали в трюмі.', 'The materials are in the hold.'),
  ('{0}{1} did not fit and went back to the sea.', '{0}{1} не вмістилося й повернулося в море.', '{0}{1} did not fit and went back to the sea.'),
  ('{0} of the cargo are gone.', '{0} вантажу зникло.', '{0} of the cargo are gone.'),
  ('{0} will not come back.', '{0} не повернеться.', '{0} will not come back.'),
  ('You are in {0}. The shipyard repairs the hull.', 'Ви тут: {0}. Корабельня полагодить корпус.', 'You are in {0}. The shipyard repairs the hull.'),
  ('The voyage goes on.', 'Плавання триває.', 'The voyage goes on.'),
  ('The ship lies at anchor.', 'Корабель стоїть на якорі.', 'The ship lies at anchor.'),
  ('Go on', 'Далі', 'Go on'),
  ('Your friends fight on the enemy deck. The ships lie side by side until that is over.', 'Ваші друзі б’ються на ворожій палубі. Кораблі стоять борт до борту, доки це не скінчиться.', 'Your friends fight on the enemy deck. The ships lie side by side until that is over.'),
  ('With these orders:', 'З такими наказами:', 'With these orders:'),
  ('With these orders nothing hurts you.', 'З такими наказами вам нічого не буде.', 'With these orders nothing hurts you.'),
  ('Then: {0}.', 'Потім: {0}.', 'Then: {0}.'),
  ('What to do about it', 'Що з цим робити', 'What to do about it'),
  ('the mates', 'матроси', 'the mates'),
  ('A hero at a post does better than the mates', 'Герой на посту справляється краще за матросів', 'A hero at a post does better than the mates'),
  ('stand here', 'стати тут', 'stand here'),
  ('This ship has no guns. The shipyard of any port casts some.', 'На цьому кораблі немає гармат. Їх відливає Корабельня в будь-якому порту.', 'This ship has no guns. The shipyard of any port casts some.'),
  ('Waiting for {0}…', 'Чекаємо: {0}…', 'Waiting for {0}…'),
  ('Choose a post, or watch.', 'Оберіть пост або дивіться.', 'Choose a post, or watch.'),
  ('⚔ Back to the battle: {0}', '⚔ Назад до битви: {0}', '⚔ Back to the battle: {0}'),
  ('hull', 'корпус', 'hull'),
  ('sails', 'вітрила', 'sails'),
  ('crew', 'команда', 'crew'),
  ('body', 'тіло', 'body'),
  ('rage', 'лють', 'rage'),
  ('+{0}% volley', '+{0}% залп', '+{0}% volley'),
  ('half harm', 'пів шкоди', 'half harm'),
  ('escape', 'утеча', 'escape'),
  ('+{0} hull', '+{0} корпус', '+{0} hull'),
  ('+{0} sails', '+{0} вітрила', '+{0} sails'),
  ('a third less', 'на третину менше', 'a third less'),
  ('a deck fight', 'бій на палубі', 'a deck fight'),
  ('now!', 'зараз!', 'now!'),
  ('no need', 'не треба', 'no need'),
  ('Crew', 'Команда', 'Crew'),
  ('Rage', 'Лють', 'Rage'),
  ('Map', 'Мапа', 'Map'),
  ('Look at the map', 'До мапи', 'Look at the map'),
  ('You got away from it', 'Ви втекли від нього', 'You got away from it'),
  ('Harpoons', 'Гарпуни', 'Harpoons'),
  ('Give the orders', 'Віддати накази', 'Give the orders'),
  ('Give the order', 'Віддати наказ', 'Give the order'),
  ('{0}lv {1}', '{0}рів. {1}', '{0}lv {1}'),
  ('Attacks every ship that comes into this water.', 'Нападає на кожен корабель, що запливає в цю воду.', 'Attacks every ship that comes into this water.'),
  ('Leaves you alone as long as you leave it alone.', 'Не чіпає вас, доки ви не чіпаєте його.', 'Leaves you alone as long as you leave it alone.'),
  ('The ship is in a battle.', 'Корабель у битві.', 'The ship is in a battle.'),
  ('⚔ Back to the battle', '⚔ Назад до битви', '⚔ Back to the battle'),
  ('⚔ Attack', '⚔ Напасти', '⚔ Attack'),
  ('This ship has no guns.', 'На цьому кораблі немає гармат.', 'This ship has no guns.'),
  ('{0} is the captain and decides whether to attack.', 'Капітан тут {0}, і нападати чи ні, вирішує капітан.', '{0} is the captain and decides whether to attack.'),
  ('⚔ {0} will attack you on the way.', '⚔ Дорогою на вас нападуть: {0}.', '⚔ {0} will attack you on the way.'),
  ('{0}, lv {1}{2}', '{0}, рів. {1}{2}', '{0}, lv {1}{2}'),
  ('When somebody attacks and nobody aboard is awake, the mates', 'Якщо хтось нападе, а на борту нікого немає в грі, матроси', 'When somebody attacks and nobody aboard is awake, the mates'),
  ('try to get away', 'тікають', 'try to get away'),
  ('fight', 'б’ються', 'fight'),
  ('{0} is much stronger than your ship. If you are beaten, the ship is towed to a port and a part of the cargo is gone. Attack all the same?', '{0} набагато сильніший за ваш корабель. Якщо ви програєте, корабель відбуксирують до порту, а частина вантажу зникне. Усе одно напасти?', '{0} is much stronger than your ship. If you are beaten, the ship is towed to a port and a part of the cargo is gone. Attack all the same?'),
  ('Guns', 'Гармати', 'Guns'),
  ('{0} of them', '{0} шт.', '{0} of them'),
  ('A better tier hits harder, and every metal has its own nature.', 'Кращий ранг б’є сильніше, і кожен метал має свою вдачу.', 'A better tier hits harder, and every metal has its own nature.'),
  ('Metal of the guns', 'Метал гармат', 'Metal of the guns'),
  ('A volley of all {0}', 'Залп усіх {0}', 'A volley of all {0}'),
  ('Volleys', 'Залпи', 'Volleys'),
  ('How hard all guns together hit at each distance. How much of a ship that is depends on the level of the other side: better guns are for wilder waters.', 'Як сильно б’ють усі гармати разом на кожній відстані. Скільки корабля це знесе, залежить від рівня противника: кращі гармати для диких вод.', 'How hard all guns together hit at each distance. How much of a ship that is depends on the level of the other side: better guns are for wilder waters.'),
  ('The line shows the guns it has now.', 'Риска показує теперішні гармати.', 'The line shows the guns it has now.'),
  ('These are the guns it has.', 'Саме такі гармати на ньому й стоять.', 'These are the guns it has.'),
  ('Cast them', 'Відлити', 'Cast them'),
  ('Cast new guns for {0}? The old ones are melted down, and you get {1} × {2} back.', 'Відлити нові гармати для корабля «{0}»? Старі переплавлять, і ви отримаєте назад {1} × {2}.', 'Cast new guns for {0}? The old ones are melted down, and you get {1} × {2} back.'),
  ('In a battle at {0}', 'У битві: {0}', 'In a battle at {0}'),
  ('Lost when beaten', 'Втрата в разі поразки', 'Lost when beaten'),
  ('{0}{1} won of {2}', '{0}{1} виграно з {2}', '{0}{1} won of {2}'),
  ('. It grows with every mile under sail, faster in rough water and storms, and with every battle.', '. Воно росте з кожною милею під вітрилами, швидше в неспокійній воді та бурях, і з кожною битвою.', '. It grows with every mile under sail, faster in rough water and storms, and with every battle.'),
  ('room for {0}', 'місця на {0}', 'room for {0}'),
  ('battle|battles', 'битву|битви|битв', 'battle|battles'),
  ('Battles at Sea', 'Морські битви', 'Battles at Sea'),
  ('The lookout has more to report. Corsairs and sea beasts are on the chart now, with their level and how strong they are beside your ship.', 'Дозорець бачить більше. На карті тепер є корсари й морські звірі, з рівнем і з тим, наскільки вони сильні проти вашого корабля.', 'The lookout has more to report. Corsairs and sea beasts are on the chart now, with their level and how strong they are beside your ship.'),
  ('In home waters they leave you alone, and you choose whether to attack. Further out the corsairs come after you, and in the dark water the beasts do too.', 'У домашніх водах вас не чіпають, і ви самі вирішуєте, чи нападати. Далі від берега корсари женуться за вами, а в темній воді й звірі.', 'In home waters they leave you alone, and you choose whether to attack. Further out the corsairs come after you, and in the dark water the beasts do too.'),
  ('A battle is fought in turns, and you always see what the other side is about to do. Hull, sails and crew can break, and there are four posts to answer from: the helm, the guns, the deck and the boarders.', 'Битва йде ходами, і ви завжди бачите, що збирається зробити противник. Зламатися можуть корпус, вітрила й команда, а відповідати можна з чотирьох постів: стерно, гармати, палуба й абордажники.', 'A battle is fought in turns, and you always see what the other side is about to do. Hull, sails and crew can break, and there are four posts to answer from: the helm, the guns, the deck and the boarders.'),
  ('Sail with friends and everybody takes a post. A hero at a post does better than the mates.', 'Пливіть із друзями, і кожен стане на свій пост. Герой на посту справляється краще за матросів.', 'Sail with friends and everybody takes a post. A hero at a post does better than the mates.'),
  ('Sink a ship and half of its cargo floats. Storm its deck and fight the captain there, and all of it is yours. Seven corsair captains each have a piece that nobody else drops.', 'Потопіть корабель, і половина вантажу спливе. Візьміть палубу штурмом і здолайте там капітана, і все буде ваше. Кожен із семи капітанів корсарів має річ, якої не лишає ніхто інший.', 'Sink a ship and half of its cargo floats. Storm its deck and fight the captain there, and all of it is yours. Seven corsair captains each have a piece that nobody else drops.'),
  ('Four beasts wait in the deep: the Saltback Turtle, the Long Serpent, the Kraken and the Lantern Whale.', 'На глибині чекають четверо звірів: Солоноспина Черепаха, Довгий Змій, Кракен і Кит-Ліхтар.', 'Four beasts wait in the deep: the Saltback Turtle, the Long Serpent, the Kraken and the Lantern Whale.'),
  ('The Shipyard casts guns now: cannons, long guns and smashers, from any of the 18 metals. Each metal does something of its own.', 'Корабельня тепер відливає гармати, довгі гармати й трощильниці з будь-якого з 18 металів. Кожен метал робить щось своє.', 'The Shipyard casts guns now: cannons, long guns and smashers, from any of the 18 metals. Each metal does something of its own.'),
  ('New hull: the Brig, from Sailing 35. Four heroes, ten guns, and room for 4,000 materials.', 'Новий корпус: Бриг, з Мореплавства 35. Чотири герої, десять гармат і місце на 4 000 матеріалів.', 'New hull: the Brig, from Sailing 35. Four heroes, ten guns, and room for 4,000 materials.'),
  ('New build: Sly. It has a hidden hold, and whoever beats you finds only a tenth of the cargo.', 'Нова будова: Хитрий. Має потайний трюм, і хто вас переможе, знайде лише десяту частину вантажу.', 'New build: Sly. It has a hidden hold, and whoever beats you finds only a tenth of the cargo.'),
  ('While you are away the mates look after the ship. Tell them on the Ship tab whether to run or to fight.', 'Поки вас немає, за кораблем глядять матроси. На вкладці «Корабель» скажіть їм, тікати чи битися.', 'While you are away the mates look after the ship. Tell them on the Ship tab whether to run or to fight.'),
  ('A beaten ship is still never lost. It is towed to the nearest port, and a quarter of its cargo is gone.', 'Переможений корабель, як і раніше, не втратити ніколи. Його буксирують до найближчого порту, а чверть вантажу зникає.', 'A beaten ship is still never lost. It is towed to the nearest port, and a quarter of its cargo is gone.'),
  ('New page in the guide, under World & travel: Battles at sea.', 'Нова сторінка в довіднику, у розділі «Світ і подорожі»: Морські битви.', 'New page in the guide, under World & travel: Battles at sea.'),
  ('They come one step nearer. Pull away, or be glad about it.', 'Вони стануть на крок ближче. Відійдіть або радійте.', 'They come one step nearer. Pull away, or be glad about it.'),
  ('This hurts. Weave, or brace, or both.', 'Це боляче. Петляйте, тримайтеся або і те, і те.', 'This hurts. Weave, or brace, or both.'),
  ('Without sails the ship stops answering the helm. Weaving helps.', 'Без вітрил корабель перестає слухатися стерна. Петляти допомагає.', 'Without sails the ship stops answering the helm. Weaving helps.'),
  ('It is only bad from near. Weave, or keep your distance.', 'Погано це лише зблизька. Петляйте або тримайтеся здалеку.', 'It is only bad from near. Weave, or keep your distance.'),
  ('Let the boarders repel them, or leave: only side by side it works.', 'Нехай абордажники їх відіб’ють, або відійдіть: це діє лише борт до борту.', 'Let the boarders repel them, or leave: only side by side it works.'),
  ('Nothing comes your way. A broadside is what they need now.', 'До вас нічого не летить. Саме час стати до них бортом.', 'Nothing comes your way. A broadside is what they need now.'),
  ('Close in, or throw hooks. If they get far enough, their cargo goes with them.', 'Підійдіть ближче або кидайте гаки. Якщо вони відійдуть досить далеко, вантаж піде з ними.', 'Close in, or throw hooks. If they get far enough, their cargo goes with them.'),
  ('Nothing comes your way yet. A good moment for the guns.', 'До вас ще нічого не летить. Гарна мить для гармат.', 'Nothing comes your way yet. A good moment for the guns.'),
  ('Two steps away it closes on empty water. If it holds you, chain shot makes it let go.', 'За два кроки воно схопить порожню воду. Якщо вже тримає, відпустить від ланцюгів.', 'Two steps away it closes on empty water. If it holds you, chain shot makes it let go.'),
  ('Weaving does not help in its grip. Brace, and shoot chain at what holds you.', 'У його обіймах петляти марно. Тримайтеся і бийте ланцюгами в те, що вас тримає.', 'Weaving does not help in its grip. Brace, and shoot chain at what holds you.'),
  ('A little of everything. Weaving takes most of it.', 'Усього потроху. Петляти рятує від більшої частини.', 'A little of everything. Weaving takes most of it.'),
  ('Your next volley will go wide, so shoot well now.', 'Наступний залп піде повз, тож влучайте зараз.', 'Your next volley will go wide, so shoot well now.'),
  ('Be two steps away, or weave and brace.', 'Будьте за два кроки, або петляйте й тримайтеся.', 'Be two steps away, or weave and brace.'),
  ('The next volley will do half. Patch what you can then.', 'Наступний залп зробить половину. Тоді й латайте, що зможете.', 'The next volley will do half. Patch what you can then.'),
  ('Let the boarders repel it.', 'Нехай абордажники його відіб’ють.', 'Let the boarders repel it.'),
  ('Weaving helps, and so does a needle afterwards.', 'Допомагає петляти, а потім голка з ниткою.', 'Weaving helps, and so does a needle afterwards.'),
  ('Weaving does not help this close. Brace.', 'Так близько петляти марно. Тримайтеся.', 'Weaving does not help this close. Brace.'),
  ('The next volley will hit mostly water. Patch what you can then.', 'Наступний залп влучить здебільшого у воду. Тоді й латайте, що зможете.', 'The next volley will hit mostly water. Patch what you can then.'),
  ('Hull and sails both. Weave.', 'І корпус, і вітрила. Петляйте.', 'Hull and sails both. Weave.'),
  ('Next turn half of the deck will stand and listen. Patch now, not then.', 'Наступного ходу половина палуби стоятиме й слухатиме. Латайте зараз, а не тоді.', 'Next turn half of the deck will stand and listen. Patch now, not then.'),
  ('The ship is yours', 'Корабель ваш', 'The ship is yours'),
  ('Your boarders took the deck. The whole cargo goes into your hold, and a prize crew sails her home to be sold.', 'Ваші абордажники взяли палубу. Увесь вантаж іде у ваш трюм, а призова команда веде корабель на продаж.', 'Your boarders took the deck. The whole cargo goes into your hold, and a prize crew sails her home to be sold.'),
  ('They strike the flag', 'Вони спускають прапор', 'They strike the flag'),
  ('Nobody is left who wants to go on. The whole cargo goes into your hold, and a prize crew sails her home to be sold.', 'Битися далі вже ніхто не хоче. Увесь вантаж іде у ваш трюм, а призова команда веде корабель на продаж.', 'Nobody is left who wants to go on. The whole cargo goes into your hold, and a prize crew sails her home to be sold.'),
  ('She goes down', 'Корабель іде на дно', 'She goes down'),
  ('Half of her cargo floats, and your sailors fish it out.', 'Половина вантажу спливає, і ваші матроси її виловлюють.', 'Half of her cargo floats, and your sailors fish it out.'),
  ('The beast is dead', 'Звір мертвий', 'The beast is dead'),
  ('What it has swallowed over the years floats up around you.', 'Довкола вас спливає все, що він проковтнув за роки.', 'What it has swallowed over the years floats up around you.'),
  ('It has had enough', 'З нього досить', 'It has had enough'),
  ('It sinks into the deep and leaves half of what it carried.', 'Він іде на глибину й лишає половину того, що мав.', 'It sinks into the deep and leaves half of what it carried.'),
  ('You got away', 'Ви втекли', 'You got away'),
  ('No loot, and nothing worse either.', 'Без здобичі, зате й без лиха.', 'No loot, and nothing worse either.'),
  ('They got away', 'Вони втекли', 'They got away'),
  ('And their cargo with them.', 'І їхній вантаж із ними.', 'And their cargo with them.'),
  ('You are beaten', 'Вас переможено', 'You are beaten'),
  ('Fishermen tow what is left of the ship to the nearest port. It is never lost, but part of the cargo is.', 'Рибалки буксирують те, що лишилося від корабля, до найближчого порту. Його не втратити ніколи, а от частину вантажу так.', 'Fishermen tow what is left of the ship to the nearest port. It is never lost, but part of the cargo is.'),
  ('Helm', 'Стерно', 'Helm'),
  ('Decides how far apart you are, and how much of what they throw hits the ship. Agility helps here.', 'Вирішує, як далеко ви одне від одного і скільки з того, що летить, влучить у корабель. Тут допомагає Спритність.', 'Decides how far apart you are, and how much of what they throw hits the ship. Agility helps here.'),
  ('Three kinds of shot for three things that can break. Dexterity helps here.', 'Три види набоїв для трьох речей, які можна зламати. Тут допомагає Вправність.', 'Three kinds of shot for three things that can break. Dexterity helps here.'),
  ('Deck', 'Палуба', 'Deck'),
  ('Keeps the ship together. Spirit helps here.', 'Тримає корабель цілим. Тут допомагає Дух.', 'Keeps the ship together. Spirit helps here.'),
  ('Boarders', 'Абордаж', 'Boarders'),
  ('Muskets, hooks and the way over to their deck. Strength helps here.', 'Мушкети, гаки й дорога на їхню палубу. Тут допомагає Сила.', 'Muskets, hooks and the way over to their deck. Strength helps here.'),
  ('Broadside', 'Бортом', 'Broadside'),
  ('Turns the side to them, so that all guns bear: your volley does almost half as much again. But they hit you a fifth harder too.', 'Розвертає корабель бортом, щоб стріляли всі гармати: ваш залп майже наполовину сильніший. Але й вам дістається на п’яту частину більше.', 'Turns the side to them, so that all guns bear: your volley does almost half as much again. But they hit you a fifth harder too.'),
  ('Weave', 'Петляти', 'Weave'),
  ('Guns, waves and rams do only half to you. It does not help when something already holds the ship.', 'Гармати, хвилі й тарани шкодять удвічі менше. Не допомагає, коли корабель уже хтось тримає.', 'Guns, waves and rams do only half to you. It does not help when something already holds the ship.'),
  ('Close in', 'Ближче', 'Close in'),
  ('One step nearer.', 'На крок ближче.', 'One step nearer.'),
  ('Pull away', 'Далі', 'Pull away'),
  ('One step further. From three steps away you escape, if your sails are better than theirs.', 'На крок далі. З трьох кроків ви втечете, якщо ваші вітрила кращі за їхні.', 'One step further. From three steps away you escape, if your sails are better than theirs.'),
  ('Round shot', 'Ядра', 'Round shot'),
  ('Breaks the hull. A sunken ship leaves half of its cargo, a dead beast leaves everything.', 'Ламають корпус. Потоплений корабель лишає половину вантажу, мертвий звір лишає все.', 'Breaks the hull. A sunken ship leaves half of its cargo, a dead beast leaves everything.'),
  ('Chain shot', 'Ланцюги', 'Chain shot'),
  ('Tears sails, or the arms of a beast. Without them nobody catches you, runs from you or holds you.', 'Рвуть вітрила або щупальця звіра. Без них ніхто вас не наздожене, не втече від вас і не втримає.', 'Tears sails, or the arms of a beast. Without them nobody catches you, runs from you or holds you.'),
  ('Grapeshot', 'Картеч', 'Grapeshot'),
  ('Takes sailors, or the rage of a beast. A ship without a crew strikes its flag and leaves you all of its cargo. Only from one step away or nearer.', 'Забирає матросів або лють звіра. Корабель без команди спускає прапор і лишає вам увесь вантаж. Лише за крок або ближче.', 'Takes sailors, or the rage of a beast. A ship without a crew strikes its flag and leaves you all of its cargo. Only from one step away or nearer.'),
  ('Patch the hull', 'Латати корпус', 'Patch the hull'),
  ('Planks and tar.', 'Дошки й смола.', 'Planks and tar.'),
  ('Mend the sails', 'Лагодити вітрила', 'Mend the sails'),
  ('Needles and canvas. With sails in rags the ship often does not answer the helm.', 'Голки й полотно. З подертими вітрилами корабель часто не слухається стерна.', 'Needles and canvas. With sails in rags the ship often does not answer the helm.'),
  ('Brace', 'Триматися', 'Brace'),
  ('Everybody holds on to something: everything they do to you is a third weaker.', 'Усі за щось тримаються: усе, що вам роблять, на третину слабше.', 'Everybody holds on to something: everything they do to you is a third weaker.'),
  ('Muskets', 'Мушкети', 'Muskets'),
  ('A few sailors, or a little of the rage of a beast, from one step away or nearer.', 'Кілька матросів або трохи люті звіра, за крок або ближче.', 'A few sailors, or a little of the rage of a beast, from one step away or nearer.'),
  ('Repel', 'Відбити', 'Repel'),
  ('When they swing over, most of them do not come back. Also good against beaks.', 'Коли вони перестрибують до вас, більшість не повертається. Помагає і проти дзьобів.', 'When they swing over, most of them do not come back. Also good against beaks.'),
  ('Hooks', 'Гаки', 'Hooks'),
  ('Pulls the ships together, from one step away or nearer, and holds them there.', 'Стягують кораблі докупи, за крок або ближче, і тримають їх так.', 'Pulls the ships together, from one step away or nearer, and holds them there.'),
  ('Storm', 'Штурм', 'Storm'),
  ('Side by side only. All heroes at their posts fight the captain on the enemy deck. The fewer sailors are left, the weaker the captain is. Win, and the ship and the whole cargo are yours.', 'Лише борт до борту. Усі герої з постів б’ються з капітаном на ворожій палубі. Що менше там матросів, то слабший капітан. Переможіть, і корабель з усім вантажем ваш.', 'Side by side only. All heroes at their posts fight the captain on the enemy deck. The fewer sailors are left, the weaker the captain is. Win, and the ship and the whole cargo are yours.'),
  ('Side by side', 'Борт до борту', 'Side by side'),
  ('It holds you', 'Воно вас тримає', 'It holds you'),
  ('No guns', 'Немає гармат', 'No guns'),
  ('Too far away', 'Задалеко', 'Too far away'),
  ('Not a ship', 'Не корабель', 'Not a ship'),
  ('One step away', 'За крок', 'One step away'),
  ('Two steps away', 'За два кроки', 'Two steps away'),
  ('Three steps away', 'За три кроки', 'Three steps away'),
  ('One step', 'Один крок', 'One step'),
  ('Two steps', 'Два кроки', 'Two steps'),
  ('Three steps', 'Три кроки', 'Three steps'),
  ('They set every sail to catch you, and fire from the bow.', 'Вони ставлять усі вітрила, щоб вас наздогнати, і стріляють з носа.', 'They set every sail to catch you, and fire from the bow.'),
  ('They aim their whole side at your hull.', 'Вони цілять усім бортом у ваш корпус.', 'They aim their whole side at your hull.'),
  ('They load chain shot for your sails.', 'Вони заряджають ланцюги для ваших вітрил.', 'They load chain shot for your sails.'),
  ('They load grapeshot for your crew.', 'Вони заряджають картеч для вашої команди.', 'They load grapeshot for your crew.'),
  ('They get ready to swing over to your deck!', 'Вони готуються перестрибнути на вашу палубу!', 'They get ready to swing over to your deck!'),
  ('They patch their hull.', 'Вони латають корпус.', 'They patch their hull.'),
  ('They have had enough and turn to run.', 'З них досить, вони розвертаються тікати.', 'They have had enough and turn to run.'),
  ('It swims closer.', 'Воно підпливає ближче.', 'It swims closer.'),
  ('It reaches for the ship.', 'Воно тягнеться до корабля.', 'It reaches for the ship.'),
  ('It squeezes the hull.', 'Воно стискає корпус.', 'It squeezes the hull.'),
  ('It beats the water into a wall.', 'Воно збиває воду в стіну.', 'It beats the water into a wall.'),
  ('It clouds the sea with ink.', 'Воно каламутить море чорнилом.', 'It clouds the sea with ink.'),
  ('It is about to ram you.', 'Воно от-от вас протаранить.', 'It is about to ram you.'),
  ('It pulls everything into its shell.', 'Воно ховає все в панцир.', 'It pulls everything into its shell.'),
  ('It snaps at the people on your deck.', 'Воно клацає дзьобом на людей на вашій палубі.', 'It snaps at the people on your deck.'),
  ('It spits something that eats canvas.', 'Воно плює чимось, що роз’їдає полотно.', 'It spits something that eats canvas.'),
  ('It opens its mouth beside your rail.', 'Воно роззявляє пащу біля вашого борту.', 'It opens its mouth beside your rail.'),
  ('It dives, and comes up beside you.', 'Воно пірнає й виринає поруч із вами.', 'It dives, and comes up beside you.'),
  ('It is about to leap out of the water.', 'Воно от-от вистрибне з води.', 'It is about to leap out of the water.'),
  ('It begins to sing.', 'Воно починає співати.', 'It begins to sing.'),
  ('You are much stronger', 'Ви набагато сильніші', 'You are much stronger'),
  ('You are stronger', 'Ви сильніші', 'You are stronger'),
  ('About your equal', 'Приблизно рівня вам', 'About your equal'),
  ('Stronger than you', 'Сильніше за вас', 'Stronger than you'),
  ('Much stronger than you', 'Набагато сильніше за вас', 'Much stronger than you'),
  ('A strange sail', 'Чуже вітрило', 'A strange sail'),
  ('Corsairs. In home waters they only watch you, further out they attack.', 'Корсари. У домашніх водах вони лише дивляться, а далі від берега нападають.', 'Corsairs. In home waters they only watch you, further out they attack.'),
  ('Something big under the water', 'Щось велике під водою', 'Something big under the water'),
  ('A sea beast. In dark water it attacks what sails over it.', 'Морський звір. У темній воді нападає на все, що пливе над ним.', 'A sea beast. In dark water it attacks what sails over it.'),
  ('{0} beats you ({1} turns).', 'Вас перемагає {0} (ходів: {1}).', '{0} beats you ({1} turns).'),
  ('{0} gets away from you.', 'Від вас тікає {0}.', '{0} gets away from you.'),
  ('{0} goes after {1} ({2}, lv {3}) at {4}.', '«{0}» женеться за противником: {1} ({2}, рів. {3}). Місце: {4}.', '{0} goes after {1} ({2}, lv {3}) at {4}.'),
  ('{0} has guns now: {1} × {2}, cast from {3}.', 'На кораблі «{0}» тепер є гармати: {1} × {2}, метал: {3}.', '{0} has guns now: {1} × {2}, cast from {3}.'),
  ('{0} has had enough of you ({1} turns). +{2} XP, +{3} gold each.', '{0}: з нього досить (ходів: {1}). +{2} досвіду, +{3} золота кожному.', '{0} has had enough of you ({1} turns). +{2} XP, +{3} gold each.'),
  ('{0} is beaten. Fishermen tow what is left of her to {1}, and {2} of the cargo are gone.', '«{0}» переможено. Рибалки буксирують те, що лишилося, до порту: {1}. Зникло вантажу: {2}.', '{0} is beaten. Fishermen tow what is left of her to {1}, and {2} of the cargo are gone.'),
  ('{0} sinks ({1} turns). +{2} XP, +{3} gold each, and half of her cargo floats.', '{0} тоне (ходів: {1}). +{2} досвіду, +{3} золота кожному, і половина вантажу спливає.', '{0} sinks ({1} turns). +{2} XP, +{3} gold each, and half of her cargo floats.'),
  ('{0} strikes her flag ({1} turns). +{2} XP, +{3} gold each, and her cargo goes into your hold.', '{0} спускає прапор (ходів: {1}). +{2} досвіду, +{3} золота кожному, і вантаж іде у ваш трюм.', '{0} strikes her flag ({1} turns). +{2} XP, +{3} gold each, and her cargo goes into your hold.'),
  ('Corsairs! {0} ({1}, lv {2}) comes straight at {3} near {4}.', 'Корсари! {0} ({1}, рів. {2}) іде просто на корабель «{3}». Місце: {4}.', 'Corsairs! {0} ({1}, lv {2}) comes straight at {3} near {4}.'),
  ('Something big rises beside {0} at {1}: {2} (lv {3})!', 'Біля корабля «{0}» підіймається щось велике, місце: {1}. Це {2} (рів. {3})!', 'Something big rises beside {0} at {1}: {2} (lv {3})!'),
  ('The crew of {0} has killed a sea monster: {1} (lv {2})!', 'Команда корабля «{0}» здолала морське чудовисько: {1} (рів. {2})!', 'The crew of {0} has killed a sea monster: {1} (lv {2})!'),
  ('You get away from {0}.', 'Ви втекли, противник: {0}.', 'You get away from {0}.'),
  ('You kill it: {0} ({1} turns). +{2} XP, +{3} gold each, and what it swallowed goes into your hold.', 'Ви вбили звіра: {0} (ходів: {1}). +{2} досвіду, +{3} золота кожному, і все, що він проковтнув, іде у ваш трюм.', 'You kill it: {0} ({1} turns). +{2} XP, +{3} gold each, and what it swallowed goes into your hold.'),
  ('You take {0} by storm ({1} turns). +{2} XP, +{3} gold each, and her cargo goes into your hold.', 'Ви взяли штурмом: {0} (ходів: {1}). +{2} досвіду, +{3} золота кожному, і вантаж іде у ваш трюм.', 'You take {0} by storm ({1} turns). +{2} XP, +{3} gold each, and her cargo goes into your hold.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.37.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (66)
with t(k, uk, src) as (values
  ('e_sea_busy', 'Хтось на борту зараз б’ється', 'Somebody aboard is in a fight'),
  ('e_sea_nobody', 'Тут немає з ким битися', 'There is nobody here to fight'),
  ('e_sea_order', 'Такий наказ зараз не віддати', 'That order cannot be given now'),
  ('e_sea_over', 'Битва скінчилася', 'The battle is over'),
  ('e_sea_post', 'На цьому посту стоїть хтось інший', 'Somebody else stands at that post'),
  ('l_sea_away', 'Ви відходите далі.', 'You pull away.'),
  ('l_sea_beaten', 'Корабель переможено. Він лежить на боці, і вони беруть, що схочуть.', 'The ship is beaten. She lies on her side, and they take what they like.'),
  ('l_sea_burn', 'Вогонь у їхньому корпусі їсть далі: {0}.', 'The fire in their hull eats on: {0}.'),
  ('l_sea_burn_b', 'Ядро в його боці досі пече: {0}.', 'The shot in its side still burns: {0}.'),
  ('l_sea_calmed', '{0}: з нього досить, він іде на глибину. Лишає половину того, що мав.', '{0} has had enough and sinks into the deep. It leaves half of what it carried.'),
  ('l_sea_chain', 'Ланцюги: їхні вітрила −{0}.', 'Chain shot: {0} off their sails.'),
  ('l_sea_chain_b', 'Ланцюги: −{0} тому, чим воно пливе й хапає.', 'Chain shot: {0} off what it swims and grabs with.'),
  ('l_sea_close', 'Ви підходите ближче.', 'You close in.'),
  ('l_sea_dead', '{0}: звір мертвий. Спливає все, що він проковтнув.', '{0} is dead. What it has swallowed floats up.'),
  ('l_sea_f_bite', 'Воно відкушує шмат борту, а з ним і декого.', 'It bites a piece out of the rail, and somebody with it.'),
  ('l_sea_f_board', 'Вони перестрибують на вашу палубу!', 'They swing over to your deck!'),
  ('l_sea_f_breach', 'Воно вистрибує з води й падає поруч із вами.', 'It leaps out of the water and comes down beside you.'),
  ('l_sea_f_chain', 'Ланцюги виють крізь ваші вітрила.', 'Chain shot howls through your sails.'),
  ('l_sea_f_chase', 'Вони ставлять усі вітрила й стріляють з носа.', 'They set every sail and fire from the bow.'),
  ('l_sea_f_crush', 'Воно стискає, і дошки кричать.', 'It squeezes, and the planks scream.'),
  ('l_sea_f_dive', 'Воно пірнає. Ваш наступний залп влучить здебільшого у воду.', 'It dives. Your next volley will hit mostly water.'),
  ('l_sea_f_empty', 'Воно хапає порожню воду.', 'It closes on empty water.'),
  ('l_sea_f_flee', 'Вони відвертають і тікають.', 'They turn away and run.'),
  ('l_sea_f_gone', '{0} тікає, і успішно.', '{0} runs, and gets away.'),
  ('l_sea_f_grab', 'Воно обвиває корабель.', 'It wraps itself round the ship.'),
  ('l_sea_f_grape', 'Картеч змітає вашу палубу.', 'Grapeshot sweeps your deck.'),
  ('l_sea_f_ink', 'Усюди чорнило. Ваш наступний залп піде повз.', 'Ink everywhere. Your next volley will go wide.'),
  ('l_sea_f_missed', 'Їхні гаки падають у воду.', 'Their hooks fall into the water.'),
  ('l_sea_f_patch', 'Вони латають корпус: +{0}.', 'They patch their hull: +{0}.'),
  ('l_sea_f_ram', 'Воно таранить корабель.', 'It rams the ship.'),
  ('l_sea_f_rise', 'Тінь під водою підпливає ближче.', 'A shadow under the water comes closer.'),
  ('l_sea_f_round', 'Увесь їхній борт гримить у ваш корпус.', 'Their whole side goes off at your hull.'),
  ('l_sea_f_shell', 'Воно ховає все в панцир. Ваш наступний залп буде здебільшого гучним.', 'It pulls everything into its shell. Your next volley will mostly make noise.'),
  ('l_sea_f_sing', 'Воно співає. Половина ваших матросів стоїть біля борту й слухає.', 'It sings. Half of your sailors stand at the rail and listen.'),
  ('l_sea_f_snap', 'Дзьоб завбільшки з двері клацає над вашою палубою.', 'A beak the size of a door snaps at your deck.'),
  ('l_sea_f_spit', 'Воно плює чимось, що роз’їдає полотно.', 'It spits something that eats canvas.'),
  ('l_sea_f_stuck', 'Вони хочуть тікати, але ваші канати тримають.', 'They want to run, but your ropes hold.'),
  ('l_sea_f_wave', 'Воно збиває воду в стіну.', 'It beats the water into a wall.'),
  ('l_sea_fix', 'Дошки й смола: корпус +{0}.', 'Planks and tar: +{0} hull.'),
  ('l_sea_fled', 'Ви зникаєте за обрієм. Без здобичі, зате й без лиха.', 'You slip over the horizon. No loot, and nothing worse either.'),
  ('l_sea_grape', 'Картеч: вони втрачають матросів, {0}.', 'Grapeshot: they lose {0} sailors.'),
  ('l_sea_grape_b', 'Картеч жалить: його лють −{0}.', 'Grapeshot stings: its rage drops by {0}.'),
  ('l_sea_harpoon', 'Летять гарпуни: його лють −{0}.', 'Harpoons fly: its rage drops by {0}.'),
  ('l_sea_held', 'Воно тримає корабель. Стерно гнеться, і нічого не рухається.', 'It holds the ship. The rudder bends and nothing moves.'),
  ('l_sea_hook', 'Летять гаки, риплять канати: нікуди вони вже не дінуться.', 'Hooks fly, ropes creak: they are not going anywhere.'),
  ('l_sea_keep_up', 'У них більше вітрил, ніж у вас, і вони не відстають.', 'They have more sail than you, and they keep up.'),
  ('l_sea_letgo', 'Воно відпускає корабель.', 'It lets go of the ship.'),
  ('l_sea_lost_crew', 'Ваша команда −{0}.', 'You lose {0} crew.'),
  ('l_sea_lost_hull', 'Ваш корпус −{0}.', 'You lose {0} hull.'),
  ('l_sea_lost_sails', 'Ваші вітрила −{0}.', 'You lose {0} sails.'),
  ('l_sea_mend', 'Голки й полотно: вітрила +{0}.', 'Needles and canvas: +{0} sails.'),
  ('l_sea_muskets', 'Мушкети зі снастей: вони втрачають матросів, {0}.', 'Muskets from the rigging: they lose {0} sailors.'),
  ('l_sea_nobody', 'Нікому вже тримати канат. Вони беруть, що схочуть.', 'Nobody is left to hold a rope. They take what they like.'),
  ('l_sea_rags', 'Ваші вітрила подерті. Корабель не слухається стерна.', 'Your sails are in rags. The ship does not answer the helm.'),
  ('l_sea_repel', 'Вони перестрибують, а ваші абордажники вже чекають: вони втрачають матросів, {0}.', 'They swing over, and your boarders are waiting: they lose {0} sailors.'),
  ('l_sea_round', 'Ядра: їхній корпус −{0}.', 'Round shot: {0} off their hull.'),
  ('l_sea_round_b', 'Ядра: його тіло −{0}.', 'Round shot: {0} off its body.'),
  ('l_sea_save', 'Остання дошка тримає. Носова фігура дуже собою задоволена.', 'The last plank holds. The figurehead looks pleased with itself.'),
  ('l_sea_side', 'Ви стаєте до них бортом.', 'You turn the side to them.'),
  ('l_sea_storm', 'Ви перестрибуєте на корабель: {0}. {1} (рів. {2}) вже чекає на вас.', 'You swing over to {0}. {1} (lv {2}) is waiting for you.'),
  ('l_sea_struck', '{0} спускає прапор. Увесь вантаж ваш, і корабель теж.', '{0} strikes her flag. The whole cargo is yours, and the ship too.'),
  ('l_sea_sunk', '{0} іде на дно. Ви виловлюєте половину вантажу.', '{0} goes down. You fish half of her cargo out of the water.'),
  ('l_sea_taken', 'Ваші абордажники беруть палубу, а з нею корабель і весь вантаж.', 'Your boarders take the deck, and with it the ship and the whole cargo.'),
  ('l_sea_thrown', 'Відкинуто! Канати перерізано, і кораблі розходяться.', 'Thrown back! The ropes are cut, and the ships drift apart.'),
  ('l_sea_twice', 'Гармаші сьогодні швидкі: це було два залпи.', 'The gunners are quick today: that was two volleys.'),
  ('l_sea_weave', 'Ви петляєте між хвилями.', 'You weave through the waves.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.37.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (94)
with t(k, uk, src) as (values
  ('10% more damage.', 'На 10% більше шкоди.', '10% more damage.'),
  ('10% more damage, and one volley in eight is fired twice.', 'На 10% більше шкоди, і кожен восьмий залп гримить двічі.', '10% more damage, and one volley in eight is fired twice.'),
  ('12% more from one step away or side by side.', 'На 12% більше за крок або борт до борту.', '12% more from one step away or side by side.'),
  ('14% more from two steps away or further.', 'На 14% більше за два кроки й далі.', '14% more from two steps away or further.'),
  ('6% more damage.', 'На 6% більше шкоди.', '6% more damage.'),
  ('Ada Crowe''s Gavel', 'Суддівський молоток Ади Кроу', 'Ada Crowe''s Gavel'),
  ('A fifth fewer of them, but they hit from far away as well as from near.', 'Їх на п’яту частину менше, зате здалеку вони б’ють не гірше, ніж зблизька.', 'A fifth fewer of them, but they hit from far away as well as from near.'),
  ('A hit in the hull costs them a sailor as well.', 'Влучання в корпус коштує їм ще й матроса.', 'A hit in the hull costs them a sailor as well.'),
  ('A king''s ship once. The king still sends letters asking for it back.', 'Колись королівський корабель. Король досі пише листи й просить його повернути.', 'A king''s ship once. The king still sends letters asking for it back.'),
  ('A mask. From the inside it looks like you.', 'Маска. Зсередини схожа на вас.', 'A mask. From the inside it looks like you.'),
  ('An island with opinions. It does not hate ships, it only wants to be alone, and it is very sure about that.', 'Острів із власною думкою. Кораблів вона не ненавидить, просто хоче побути сама, і в цьому цілком певна.', 'An island with opinions. It does not hate ships, it only wants to be alone, and it is very sure about that.'),
  ('Arms', 'Щупальця', 'Arms'),
  ('A second hold behind the first: whoever beats you finds only a tenth of the cargo. 4% faster, 10% less room, 8% less hull.', 'Другий трюм за першим: хто вас переможе, знайде лише десяту частину вантажу. На 4% швидший, на 10% менше місця, на 8% слабший корпус.', 'A second hold behind the first: whoever beats you finds only a tenth of the cargo. 4% faster, 10% less room, 8% less hull.'),
  ('Bad Weather', 'Негода', 'Bad Weather'),
  ('Black Herring', 'Чорний оселедець', 'Black Herring'),
  ('Burns without smoke: ink and fog do not spoil the aim.', 'Горить без диму: чорнило й туман не збивають приціл.', 'Burns without smoke: ink and fog do not spoil the aim.'),
  ('Butterknife', 'Ніж для масла', 'Butterknife'),
  ('Cannons', 'Гармати', 'Cannons'),
  ('Captain Ada Crowe', 'Капітанка Ада Кроу', 'Captain Ada Crowe'),
  ('Captain Butterknife', 'Капітан Ніж-для-Масла', 'Captain Butterknife'),
  ('Captain Halfbeard', 'Капітан Півборода', 'Captain Halfbeard'),
  ('Captain Morrow', 'Капітан Завтра', 'Captain Morrow'),
  ('Captain Nobody', 'Капітан Ніхто', 'Captain Nobody'),
  ('Captain One-Boot', 'Капітан Один-Чобіт', 'Captain One-Boot'),
  ('Captain Silk', 'Капітан Шовк', 'Captain Silk'),
  ('Case closed. So is the door, the hatch, and one of your eyes.', 'Справу закрито. А також двері, люк і одне ваше око.', 'Case closed. So is the door, the hatch, and one of your eyes.'),
  ('Chain shot tears 16% more.', 'Ланцюги рвуть на 16% більше.', 'Chain shot tears 16% more.'),
  ('Coils', 'Кільця', 'Coils'),
  ('Corsair Brig', 'Корсарський бриг', 'Corsair Brig'),
  ('Corsair Deck', 'Палуба корсарів', 'Corsair Deck'),
  ('Corsair Frigate', 'Корсарський фрегат', 'Corsair Frigate'),
  ('Corsair Sloop', 'Корсарський шлюп', 'Corsair Sloop'),
  ('Crooked Smile', 'Крива усмішка', 'Crooked Smile'),
  ('Drowned Choir', 'Хор утоплеників', 'Drowned Choir'),
  ('Eight arms, one temper. It thinks your ship is a nut, and it is right.', 'Вісім щупалець, один норов. Думає, що ваш корабель горіх, і має рацію.', 'Eight arms, one temper. It thinks your ship is a nut, and it is right.'),
  ('Flippers', 'Ласти', 'Flippers'),
  ('Gloves of Captain Silk', 'Рукавички Капітана Шовка', 'Gloves of Captain Silk'),
  ('Good at every distance, best from near.', 'Добрі на будь-якій відстані, найкращі зблизька.', 'Good at every distance, best from near.'),
  ('Grapeshot takes 16% more.', 'Картеч забирає на 16% більше.', 'Grapeshot takes 16% more.'),
  ('Hangman''s Holiday', 'Вихідний ката', 'Hangman''s Holiday'),
  ('Honest Mistake', 'Чесна помилка', 'Honest Mistake'),
  ('It carries a light in its mouth and a song in its throat. Ships that follow either of them are not seen again.', 'Носить світло в пащі й пісню в горлі. Кораблів, які пливуть за одним чи другою, більше не бачать.', 'It carries a light in its mouth and a song in its throat. Ships that follow either of them are not seen again.'),
  ('It has been waiting for somebody with the right foot.', 'Він давно чекає на когось із потрібною ногою.', 'It has been waiting for somebody with the right foot.'),
  ('Kraken', 'Кракен', 'Kraken'),
  ('Lantern Whale', 'Кит-Ліхтар', 'Lantern Whale'),
  ('Last Invoice', 'Останній рахунок', 'Last Invoice'),
  ('Laughing Shark', 'Усміхнена акула', 'Laughing Shark'),
  ('Long guns', 'Довгі гармати', 'Long guns'),
  ('Long Serpent', 'Довгий Змій', 'Long Serpent'),
  ('Lost the other half in a bet. He is still looking for the man.', 'Другу половину програв на парі. Досі шукає того чоловіка.', 'Lost the other half in a bet. He is still looking for the man.'),
  ('Merry Orphan', 'Веселий сирота', 'Merry Orphan'),
  ('Morrow''s Hourglass', 'Пісочний годинник Капітана Завтра', 'Morrow''s Hourglass'),
  ('Mother''s Regret', 'Материн жаль', 'Mother''s Regret'),
  ('Never raises his voice. The guns do it for him.', 'Ніколи не підвищує голосу. За нього це роблять гармати.', 'Never raises his voice. The guns do it for him.'),
  ('Nobody asks about the other boot. Somebody did once.', 'Про другий чобіт ніхто не питає. Один якось спитав.', 'Nobody asks about the other boot. Somebody did once.'),
  ('Nobody''s Face', 'Обличчя Нікого', 'Nobody''s Face'),
  ('Nobody''s Fault', 'Нічия провина', 'Nobody''s Fault'),
  ('Not a stain on them, and that is the worrying part.', 'На них жодної плями, і саме це насторожує.', 'Not a stain on them, and that is the worrying part.'),
  ('No Witnesses', 'Без свідків', 'No Witnesses'),
  ('Promises everybody that tomorrow will be better. It is always the same tomorrow.', 'Обіцяє всім, що завтра буде краще. Це завтра завжди те саме.', 'Promises everybody that tomorrow will be better. It is always the same tomorrow.'),
  ('Quick to load: one volley in eight is fired twice.', 'Швидко заряджати: кожен восьмий залп гримить двічі.', 'Quick to load: one volley in eight is fired twice.'),
  ('Razor for Half a Beard', 'Бритва на пів бороди', 'Razor for Half a Beard'),
  ('Reads the law to her prisoners, and then explains which parts she does not agree with.', 'Читає полоненим закон, а потім пояснює, з якими статтями не згодна.', 'Reads the law to her prisoners, and then explains which parts she does not agree with.'),
  ('Red Widow', 'Руда вдова', 'Red Widow'),
  ('Round shot does 10% more, and a hit costs them a sailor as well.', 'Ядра шкодять на 10% більше, і влучання коштує їм ще й матроса.', 'Round shot does 10% more, and a hit costs them a sailor as well.'),
  ('Round shot does 12% more.', 'Ядра шкодять на 12% більше.', 'Round shot does 12% more.'),
  ('Sailors measure it in ships. So far the record is seven, and nobody has seen the tail.', 'Моряки міряють його кораблями. Поки що рекорд сім, а хвоста ніхто не бачив.', 'Sailors measure it in ships. So far the record is seven, and nobody has seen the tail.'),
  ('Sails', 'Вітрила', 'Sails'),
  ('Saltback Turtle', 'Солоноспина Черепаха', 'Saltback Turtle'),
  ('Salted Grudge', 'Солона образа', 'Salted Grudge'),
  ('Short and few, and terrible from near. From far away they mostly scare the fish.', 'Короткі, їх мало, а зблизька вони страшні. Здалеку здебільшого лякають рибу.', 'Short and few, and terrible from near. From far away they mostly scare the fish.'),
  ('Sly', 'Хитрий', 'Sly'),
  ('Small, quick and rude. Most of the crew learned to sail last week and to rob the week before.', 'Малий, швидкий і нечемний. Більшість команди навчилася плавати минулого тижня, а грабувати позаминулого.', 'Small, quick and rude. Most of the crew learned to sail last week and to rob the week before.'),
  ('Smashers', 'Трощильниці', 'Smashers'),
  ('Started with a spoon. The crew says the promotion went to his head.', 'Починав із ложки. Команда каже, що підвищення вдарило йому в голову.', 'Started with a spoon. The crew says the promotion went to his head.'),
  ('Still smells a little of jam. Nobody laughs at it twice.', 'Досі трохи пахне варенням. Двічі з нього ніхто не сміється.', 'Still smells a little of jam. Nobody laughs at it twice.'),
  ('Tail', 'Хвіст', 'Tail'),
  ('Tar, powder and people who are not happy to see you.', 'Смола, порох і люди, які вам не раді.', 'Tar, powder and people who are not happy to see you.'),
  ('Tax Evasion', 'Ухиляння від податків', 'Tax Evasion'),
  ('The first volley of a battle does half as much again.', 'Перший залп битви наполовину сильніший.', 'The first volley of a battle does half as much again.'),
  ('The flash blinds their gunners: they hit 8% less.', 'Спалах засліплює їхніх гармашів: вони б’ють на 8% слабше.', 'The flash blinds their gunners: they hit 8% less.'),
  ('The Long Excuse', 'Довга відмовка', 'The Long Excuse'),
  ('The Other Boot', 'Другий чобіт', 'The Other Boot'),
  ('The Polite Knife', 'Чемний ніж', 'The Polite Knife'),
  ('The recoil settles the planks: 1 hull comes back every turn.', 'Віддача вкладає дошки на місце: щоходу повертається 1 корпусу.', 'The recoil settles the planks: 1 hull comes back every turn.'),
  ('The sand runs up. It is always nearly tomorrow.', 'Пісок тече вгору. Завжди майже завтра.', 'The sand runs up. It is always nearly tomorrow.'),
  ('The shot burns: a hit in the hull goes on hurting for two turns.', 'Ядро горить: влучання в корпус болить ще два ходи.', 'The shot burns: a hit in the hull goes on hurting for two turns.'),
  ('The Unpaid Debt', 'Несплачений борг', 'The Unpaid Debt'),
  ('Turning the side gives a third more.', 'Стріляти бортом вигідніше ще на третину.', 'Turning the side gives a third more.'),
  ('Two masts, ten guns and a cook who used to be a bishop. They know what they are doing.', 'Дві щогли, десять гармат і кухар, який колись був єпископом. Вони знають, що роблять.', 'Two masts, ten guns and a cook who used to be a bishop. They know what they are doing.'),
  ('Used on one side only, so half of it is as sharp as on the first day.', 'Нею голили лише один бік, тож половина гостра, як першого дня.', 'Used on one side only, so half of it is as sharp as on the first day.'),
  ('Who took nine ships in one night? Ask anyone. They will tell you the name.', 'Хто за одну ніч узяв дев’ять кораблів? Спитайте будь-кого. Вам назвуть ім’я.', 'Who took nine ships in one night? Ask anyone. They will tell you the name.'),
  ('Widow''s Discount', 'Удовина знижка', 'Widow''s Discount'),
  ('Your boarders fight better when these guns stand behind them.', 'Ваші абордажники б’ються краще, коли за ними стоять ці гармати.', 'Your boarders fight better when these guns stand behind them.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.37.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
