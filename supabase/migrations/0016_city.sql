-- v0.2.5: the Starting City (Hearthmoor).
--   * Belt: a dedicated consumable slot. Consumables live in their own pouch (no bag space);
--     the one on your belt is what the Bandage button uses, up to 3 per fight.
--   * Apothecary: buy consumables.
--   * Smith: repair (as before) and upgrade gear +1 to +5.
--   * Quest givers: three NPC quest chains and a repeatable bounty board.
--   * Auction house (level 5+): list items for a price, buy other players' items.
--
-- Hooks into combat through triggers on public.battles, so the battle functions that other
-- migrations redefine keep working: the belt is read when a battle row is created, used-up
-- charges are taken from the pouch when bandages drops, and quest kills are counted when a
-- battle turns from active to won. The only battle function redefined here is battle_act,
-- and only its bandage branch changed (heal and mana come from the belt snapshot).

-- ---------------------------------------------------------------------------
-- Content: consumables
-- ---------------------------------------------------------------------------

create table public.consumables (
  id        text primary key,
  name      text not null,
  heal_pct  numeric not null,          -- share of max HP restored
  mana_pct  numeric not null default 0, -- share of max mana restored
  price     int not null,
  min_level int not null default 1,
  flavor    text,
  sort      int not null default 0
);

insert into public.consumables (id, name, heal_pct, mana_pct, price, min_level, sort, flavor) values
('bandage',          'Bandage',          0.30, 0,    4,   1,  1, 'Clean linen and a prayer.'),
('herbal_poultice',  'Herbal Poultice',  0.40, 0,    15,  6,  2, 'Old Mag''s recipe. Smells worse than the wound.'),
('healing_draught',  'Healing Draught',  0.50, 0,    40,  12, 3, 'Red as a robin and twice as cheerful.'),
('briarblood_tonic', 'Briarblood Tonic', 0.45, 0.30, 80,  18, 4, 'Brewed from the thorns. It bites back, then it mends.'),
('elder_salve',      'Elder Salve',      0.65, 0,    150, 26, 5, 'The elders kept this for themselves. Now it is for sale.'),
('kings_elixir',     'King''s Elixir',   0.70, 0.50, 300, 34, 6, 'Once poured only for crowned heads. Gold opens every door.');

create table public.character_consumables (
  character_id  uuid not null references public.characters(id) on delete cascade,
  consumable_id text not null references public.consumables(id),
  qty           int  not null default 0 check (qty >= 0),
  primary key (character_id, consumable_id)
);

-- Which consumable sits on the belt.
create table public.character_belt (
  character_id  uuid primary key references public.characters(id) on delete cascade,
  consumable_id text references public.consumables(id)
);

create or replace function public.belt_per_fight() returns int language sql immutable as $$ select 3 $$;
create or replace function public.pouch_max() returns int language sql immutable as $$ select 99 $$;

-- Every hero starts with 20 bandages on the belt (existing heroes too).
create or replace function public.starter_belt() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.character_consumables (character_id, consumable_id, qty) values (new.id, 'bandage', 20)
    on conflict do nothing;
  insert into public.character_belt (character_id, consumable_id) values (new.id, 'bandage')
    on conflict do nothing;
  return new;
end $$;
create trigger starter_belt after insert on public.characters
  for each row execute function public.starter_belt();

insert into public.character_consumables (character_id, consumable_id, qty)
  select id, 'bandage', 20 from public.characters on conflict do nothing;
insert into public.character_belt (character_id, consumable_id)
  select id, 'bandage' from public.characters on conflict do nothing;

-- ---------------------------------------------------------------------------
-- Belt in battle
-- ---------------------------------------------------------------------------

-- New battle: charges = what is on the belt (max 3), and the belt's effect goes in the hero snapshot.
create or replace function public.battle_belt_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare k public.consumables; q int;
begin
  select cs.* into k from public.character_belt b join public.consumables cs on cs.id = b.consumable_id
   where b.character_id = new.character_id;
  if k.id is null then
    new.bandages := 0;
    return new;
  end if;
  select coalesce(qty, 0) into q from public.character_consumables
   where character_id = new.character_id and consumable_id = k.id;
  new.bandages := least(public.belt_per_fight(), coalesce(q, 0));
  new.hero := coalesce(new.hero, '{}'::jsonb) || jsonb_build_object(
    'belt_id', k.id, 'belt_name', k.name, 'belt_heal', k.heal_pct, 'belt_mana', k.mana_pct);
  return new;
end $$;
create trigger battle_belt_on_insert before insert on public.battles
  for each row execute function public.battle_belt_on_insert();

-- Charges used in the fight come out of the pouch.
create or replace function public.battle_belt_on_update() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.bandages < old.bandages and new.hero ->> 'belt_id' is not null then
    update public.character_consumables
       set qty = greatest(0, qty - (old.bandages - new.bandages))
     where character_id = new.character_id and consumable_id = new.hero ->> 'belt_id';
  end if;
  return new;
end $$;
create trigger battle_belt_on_update after update of bandages on public.battles
  for each row execute function public.battle_belt_on_update();

-- Same as 0010, except the bandage branch: heal (and mana) come from the belt.
-- Kept identical to 0017's version (party fights: group_id), because 0017 went live before this one. group_id is read via to_jsonb so this also works on a database without 0017.
create or replace function public.battle_act(b public.battles, act text) returns public.battles
language plpgsql security definer set search_path = public as $$
declare heal int; mana_gain int; chance numeric; sk public.skills; sid text;
begin
  if b.status <> 'active' then raise exception 'This fight is over'; end if;
  if to_jsonb(b) ->> 'group_id' is not null and b.swings_left <= 0 then raise exception 'Wait for your party to finish the turn'; end if;
  if act = 'defend' then act := 'guard'; end if;
  if act = 'skill' then
    sid := public.pick_skill(b);
    if sid is null then raise exception 'No skill is ready (or not enough mana)'; end if;
    act := 'skill:' || sid;
  end if;

  if act = 'attack' then
    b := public.battle_hit(b, 1, false, 'You strike');
    if b.status = 'active' and random() < public.hn(b, 'double') then
      b := public.battle_hit(b, 1, false, 'Double strike! You hit again');
    end if;
    b.swings_left := b.swings_left - 1;

  elsif act like 'skill:%' then
    sid := substr(act, 7);
    select * into sk from public.battle_skills(b) s where s.id = sid;
    if sk.id is null then raise exception 'That skill is not equipped'; end if;
    if coalesce((b.skill_cds ->> sid)::int, 0) > 0 then
      raise exception '% is ready in % turns', sk.name, (b.skill_cds ->> sid)::int;
    end if;
    b := public.battle_use_skill(b, sk);

  elsif act = 'guard' then
    b.guarding := true;
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', 'You defend.');
  elsif act = 'skip' then
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', 'You wait.');
  elsif act = 'bandage' then
    -- Same as the Starting City's 0016: heal (and mana) come from the belt item, 30% HP by default.
    if b.bandages < 1 then raise exception 'Nothing left on your belt for this fight'; end if;
    heal := least(b.hero_max_hp - b.hero_hp,
                  round(b.hero_max_hp * coalesce((b.hero ->> 'belt_heal')::numeric, 0.3))::int);
    mana_gain := least(b.max_mana - b.mana,
                       round(b.max_mana * coalesce((b.hero ->> 'belt_mana')::numeric, 0))::int);
    b.hero_hp := b.hero_hp + heal;
    b.mana := b.mana + greatest(0, mana_gain);
    b.bandages := b.bandages - 1;
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero',
      case when coalesce(b.hero ->> 'belt_id', 'bandage') = 'bandage'
           then format('You bind your wounds (+%s HP).', heal)
           else format('You use a %s (+%s HP%s).', b.hero ->> 'belt_name', heal,
                       case when mana_gain > 0 then format(', +%s mana', mana_gain) else '' end) end);
  elsif act = 'flee' then
    chance := least(0.9, 0.5 + public.hn(b, 'dodge'));
    b.swings_left := 0;
    if random() < chance then
      b.status := 'fled';
      b.log := b.log || public.log_entry(b.turn, 'hero', 'You slip away into the thorns.');
    else
      b.log := b.log || public.log_entry(b.turn, 'hero', 'You try to run, but it cuts you off.');
    end if;
  else
    raise exception 'Unknown action';
  end if;

  if b.status = 'active' and b.swings_left <= 0 and to_jsonb(b) ->> 'group_id' is null then
    b := public.battle_monster_turn(b);
  end if;
  return b;
end $$;

-- ---------------------------------------------------------------------------
-- Apothecary and belt
-- ---------------------------------------------------------------------------

create or replace function public.buy_consumable(p_id text, p_qty int) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; k public.consumables; have int; cost bigint;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into k from public.consumables where id = p_id;
  if k.id is null then raise exception 'Unknown item'; end if;
  if c.level < k.min_level then raise exception 'You need level % for that', k.min_level; end if;
  if p_qty is null or p_qty < 1 or p_qty > public.pouch_max() then raise exception 'Pick an amount'; end if;
  select coalesce(qty, 0) into have from public.character_consumables where character_id = c.id and consumable_id = k.id;
  if coalesce(have, 0) + p_qty > public.pouch_max() then
    raise exception 'You can carry at most % of each', public.pouch_max();
  end if;
  cost := k.price::bigint * p_qty;
  if c.gold < cost then raise exception 'That costs % gold', cost; end if;
  update public.characters set gold = gold - cost where id = c.id;
  insert into public.character_consumables (character_id, consumable_id, qty) values (c.id, k.id, p_qty)
    on conflict (character_id, consumable_id) do update set qty = character_consumables.qty + p_qty;
  -- An empty belt takes what you just bought.
  insert into public.character_belt (character_id, consumable_id) values (c.id, k.id)
    on conflict (character_id) do update set consumable_id = coalesce(character_belt.consumable_id, excluded.consumable_id);
  perform public.write_log(c.id, 'info', format('Bought %s %s for %s gold.', p_qty, k.name, cost));
end $$;

create or replace function public.equip_belt(p_id text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if p_id is not null and not exists (select 1 from public.consumables where id = p_id) then
    raise exception 'Unknown item';
  end if;
  insert into public.character_belt (character_id, consumable_id) values (c.id, p_id)
    on conflict (character_id) do update set consumable_id = excluded.consumable_id;
end $$;

-- ---------------------------------------------------------------------------
-- Smith: upgrades +1 to +5. Each level adds 8% to the item's base stats.
-- ---------------------------------------------------------------------------

alter table public.inventory add column upgrade int not null default 0;

create or replace function public.upgrade_max() returns int language sql immutable as $$ select 5 $$;
create or replace function public.upgrade_step() returns numeric language sql immutable as $$ select 0.08 $$;

create or replace function public.upgrade_cost(i public.inventory, t public.item_templates) returns int
language sql immutable as $$
  select case when i.upgrade >= public.upgrade_max() or t.slot = 'tome' then 0
              else least(2000000000, greatest(10 * (i.upgrade + 1),
                     ceil(public.inv_value(i, t)::numeric * 0.6 * (i.upgrade + 1))))::int end
$$;

-- Same as 0007, plus the upgrade level ("Fine Iron Cleaver +2").
create or replace function public.inv_name(i public.inventory, t public.item_templates) returns text
language sql immutable as $$
  select concat_ws(' ', case when i.enchanted then 'Thornblessed' end,
                   case when i.quality <> 'normal' then initcap(i.quality) end, t.name,
                   case when i.upgrade > 0 then '+' || i.upgrade end)
$$;

create or replace function public.upgrade_item(p_inventory_id bigint) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; i public.inventory; t public.item_templates; cost int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Finish your fight first';
  end if;
  select * into i from public.inventory where id = p_inventory_id and character_id = c.id for update;
  if i.id is null then raise exception 'Item not found'; end if;
  select * into t from public.item_templates where id = i.item_id;
  if t.slot = 'tome' then raise exception 'Tomes cannot be upgraded'; end if;
  if i.upgrade >= public.upgrade_max() then raise exception 'Already at +%', public.upgrade_max(); end if;
  cost := public.upgrade_cost(i, t);
  if c.gold < cost then raise exception 'Upgrading costs % gold', cost; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.characters set gold = gold - cost where id = c.id;
  update public.inventory set upgrade = upgrade + 1, quality_mult = quality_mult + public.upgrade_step()
   where id = i.id returning * into i;
  perform public.write_log(c.id, 'loot', format('The smith hammers your gear into %s for %s gold.',
    public.inv_name(i, t), cost));
  return i.upgrade;
end $$;

-- ---------------------------------------------------------------------------
-- Quests
-- ---------------------------------------------------------------------------

create table public.quests (
  id            text primary key,
  npc           text not null,          -- captain, mag, wren, board
  title         text not null,
  intro         text not null,
  min_level     int  not null default 1,
  max_level     int,                    -- bounties stop showing above this level
  requires      text references public.quests(id),
  kind          text not null check (kind in ('kill','zone')),
  target        text not null,          -- monster id (kill) or zone id (zone)
  need          int  not null,
  target_level  int  not null,          -- used for the reward size
  reward_gold   int,
  reward_xp     int,
  reward_item   text references public.item_templates(id),
  reward_consumable text references public.consumables(id),
  reward_qty    int not null default 0,
  repeatable    boolean not null default false,
  sort          int not null default 0
);

create table public.character_quests (
  character_id uuid not null references public.characters(id) on delete cascade,
  quest_id     text not null references public.quests(id),
  status       text not null check (status in ('active','ready','claimed')),
  progress     int  not null default 0,
  accepted_at  timestamptz not null default now(),
  claimed_at   timestamptz,
  times_done   int not null default 0,
  primary key (character_id, quest_id)
);

insert into public.quests (id, npc, title, intro, min_level, max_level, requires, kind, target, need, target_level,
                           reward_item, reward_consumable, reward_qty, repeatable, sort) values
-- Captain Brannoc of the Watch
('cap_rats',    'captain', 'Rats in the Grain', 'The thornrats are into the granary again. Thin them out before winter does it for us.', 1, null, null, 'kill', 'thornrat', 6, 1, null, 'bandage', 5, false, 1),
('cap_wolves',  'captain', 'Bramble Wolves', 'Wolves with thorns in their fur have been taking sheep from the hollow. Take some of theirs.', 2, null, 'cap_rats', 'kill', 'bramble_wolf', 6, 2, 'wolfhide_cloak', null, 0, false, 2),
('cap_mother',  'captain', 'Mother of Thorns', 'Everything in Mossy Hollow grows from one root. Cut it, and the hollow breathes again.', 4, null, 'cap_wolves', 'kill', 'mother_bramble', 1, 5, 'antler_charm', null, 0, false, 3),
('cap_road',    'captain', 'Clear the Mill Road', 'Bandits on the mill road. The carts have stopped coming. Make them start again.', 6, null, 'cap_mother', 'kill', 'bandit_bruiser', 8, 7, null, 'herbal_poultice', 5, false, 4),
('cap_ghast',   'captain', 'The Miller''s Ghast', 'The old miller still grinds at night. Whatever he grinds now, it is not grain.', 8, null, 'cap_road', 'kill', 'millers_ghast', 1, 9, 'road_warden_mail', null, 0, false, 5),
('cap_colossus','captain', 'Stone Giant', 'Something in the quarry wears the mountain as armor. Break it.', 11, null, 'cap_ghast', 'kill', 'quarry_colossus', 1, 12, 'quarry_bulwark', null, 0, false, 6),
('cap_warden',  'captain', 'The Thornwarden', 'It guards the spire the way I guard this city. One of us has to go.', 17, null, 'cap_colossus', 'kill', 'thornwarden', 1, 18, 'wardens_oath', null, 0, false, 7),
('cap_khan',    'captain', 'Ash and Embers', 'The Charred Khan rides again. The steppe needs a better ruler. Fewer would do.', 25, null, 'cap_warden', 'kill', 'the_charred_khan', 1, 26, null, 'elder_salve', 5, false, 8),
-- Old Mag, the herbalist
('mag_hollow',  'mag', 'Moss and Marrow', 'I need moss from the hollow, and the beasts sit on all of it. Shoo them off for me, dear.', 1, null, null, 'zone', 'mossy_hollow', 10, 2, null, 'bandage', 10, false, 1),
('mag_toads',   'mag', 'Toadskins', 'Mire toad skin makes the finest poultice. The toads disagree. Do not ask them.', 4, null, 'mag_hollow', 'kill', 'mire_toad', 8, 5, 'toadskin_gloves', 'herbal_poultice', 3, false, 2),
('mag_fen',     'mag', 'Fen Lilies', 'The good lilies only grow where the fen is angriest. Make it a little less angry.', 8, null, 'mag_toads', 'zone', 'weeping_fen', 12, 9, null, 'herbal_poultice', 10, false, 3),
('mag_witch',   'mag', 'Rival Brewers', 'The bog witches sell bad medicine and give my trade a bad name. Close their shops.', 9, null, 'mag_fen', 'kill', 'bog_witch', 6, 9, 'witch_eye', null, 0, false, 4),
('mag_heart',   'mag', 'Heartwood Sap', 'Briarblood comes from the heart of the briars. Bring me peace there long enough to tap it.', 16, null, 'mag_witch', 'zone', 'heart_of_briars', 15, 18, null, 'briarblood_tonic', 6, false, 5),
('mag_mire',    'mag', 'Glasswater', 'The mire shows things that are not there yet. I would like to see less of them.', 26, null, 'mag_heart', 'zone', 'glasswater', 15, 28, null, 'elder_salve', 6, false, 6),
-- Sister Wren of the drowned chapel
('wren_shades', 'wren', 'Restless Shades', 'The Whisperwood shades are the dead we never buried. Give them rest. A blade will do.', 3, null, null, 'kill', 'whispering_shade', 6, 3, 'wisp_lantern', null, 0, false, 1),
('wren_ghouls', 'wren', 'Grave Robbers', 'Ghouls on the road are digging up the travellers we did bury. Put them back under.', 5, null, 'wren_shades', 'kill', 'road_ghoul', 8, 6, null, 'herbal_poultice', 4, false, 2),
('wren_chapel', 'wren', 'The Drowned Chapel', 'My old chapel lies under the water now, and its faithful still come to prayers. Free them.', 11, null, 'wren_ghouls', 'zone', 'drowned_chapel', 12, 13, 'tide_rosary', null, 0, false, 3),
('wren_morwen', 'wren', 'Morwen of the Fen', 'Morwen was a healer once. She drowned saving a child. Now she drowns children. End it.', 13, null, 'wren_chapel', 'kill', 'morwen', 1, 13, null, 'healing_draught', 6, false, 4),
('wren_barrow', 'wren', 'The Barrow Watch', 'The old kings'' guards never stopped their watch. Relieve them.', 23, null, 'wren_morwen', 'zone', 'hollowcrown', 15, 25, null, 'elder_salve', 4, false, 5),
('wren_king',   'wren', 'Uncrowned', 'The Barrow King still wears his crown. Take it off him, and his head if it comes too.', 28, null, 'wren_barrow', 'kill', 'the_barrow_king', 1, 29, null, 'kings_elixir', 3, false, 6),
-- Bounty board: repeatable, once every 20 hours
('bounty_hollow', 'board', 'Bounty: Mossy Hollow',     'The Watch pays for every beast culled near the city.', 1, 8, null, 'zone', 'mossy_hollow', 15, 2, null, null, 0, true, 1),
('bounty_road',   'board', 'Bounty: Old Mill Road',    'Keep the road open for the carts.', 4, 12, null, 'zone', 'old_mill_road', 15, 6, null, null, 0, true, 2),
('bounty_quarry', 'board', 'Bounty: Sunken Quarry',    'The quarrymen want to go back to work.', 7, 15, null, 'zone', 'sunken_quarry', 15, 9, null, null, 0, true, 3),
('bounty_chapel', 'board', 'Bounty: Drowned Chapel',   'Sister Wren pays from the alms box.', 11, 19, null, 'zone', 'drowned_chapel', 15, 13, null, null, 0, true, 4),
('bounty_spire',  'board', 'Bounty: Thornspire Ruins', 'The spire grows a little every night.', 13, 21, null, 'zone', 'thornspire', 15, 15, null, null, 0, true, 5),
('bounty_heart',  'board', 'Bounty: Heart of the Briars', 'Cut back the briars at the root.', 16, 24, null, 'zone', 'heart_of_briars', 15, 18, null, null, 0, true, 6),
('bounty_steppe', 'board', 'Bounty: Ashen Steppe',     'Embers on the wind. Put out what you can.', 20, 28, null, 'zone', 'ashen_steppe', 15, 22, null, null, 0, true, 7),
('bounty_barrow', 'board', 'Bounty: Hollowcrown Barrow', 'The dead keep walking out of the barrows.', 23, 31, null, 'zone', 'hollowcrown', 15, 25, null, null, 0, true, 8),
('bounty_glass',  'board', 'Bounty: Glasswater Mire',  'Nobody wants to see what the mire shows.', 26, 34, null, 'zone', 'glasswater', 15, 28, null, null, 0, true, 9),
('bounty_wither', 'board', 'Bounty: The Witherdeep',   'Something grows where nothing should.', 29, 37, null, 'zone', 'witherdeep', 15, 31, null, null, 0, true, 10),
('bounty_gallows','board', 'Bounty: Gallows Peak',     'The ropes sway. Make them stop.', 32, null, null, 'zone', 'gallows_peak', 15, 34, null, null, 0, true, 11),
('bounty_throne', 'board', 'Bounty: The Briar Throne', 'The root of every thorn. Every kill counts.', 36, null, null, 'zone', 'briar_throne', 15, 38, null, null, 0, true, 12);

-- Rewards: worth about half of what the kills themselves pay (one boss counts as six kills).
update public.quests q set
  reward_xp   = round(x.kills * (q.target_level * 12 + 6) * case when q.repeatable then 0.5 else 0.75 end),
  reward_gold = round(x.kills * (q.target_level * 4.5 + 2) * case when q.repeatable then 0.6 else 0.75 end)
  from (select q2.id, case when m.kind = 'boss' then 6 * q2.need else q2.need end as kills
          from public.quests q2 left join public.monsters m on q2.kind = 'kill' and m.id = q2.target) x
 where x.id = q.id;

create or replace function public.quest_max_active() returns int language sql immutable as $$ select 6 $$;
create or replace function public.bounty_cooldown() returns interval language sql immutable as $$ select interval '20 hours' $$;

-- Counts a won fight toward every matching active quest.
create or replace function public.battle_quest_progress() returns trigger
language plpgsql security definer set search_path = public as $$
declare zid text;
begin
  if new.status = 'won' and old.status = 'active' then
    select zone_id into zid from public.monsters where id = new.monster_id;
    update public.character_quests cq
       set progress = least(q.need, cq.progress + 1),
           status = case when cq.progress + 1 >= q.need then 'ready' else 'active' end
      from public.quests q
     where q.id = cq.quest_id and cq.character_id = new.character_id and cq.status = 'active'
       and ((q.kind = 'kill' and q.target = new.monster_id) or (q.kind = 'zone' and q.target = zid));
  end if;
  return new;
end $$;
create trigger battle_quest_progress after update of status on public.battles
  for each row execute function public.battle_quest_progress();

create or replace function public.accept_quest(p_id text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; q public.quests; cq public.character_quests;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into q from public.quests where id = p_id;
  if q.id is null then raise exception 'Unknown quest'; end if;
  if c.level < q.min_level then raise exception 'You need level %', q.min_level; end if;
  if q.max_level is not null and c.level > q.max_level then raise exception 'That bounty is beneath you now'; end if;
  if q.requires is not null and not exists (select 1 from public.character_quests
      where character_id = c.id and quest_id = q.requires and times_done > 0) then
    raise exception 'Finish the earlier quest first';
  end if;
  if (select count(*) from public.character_quests where character_id = c.id and status in ('active','ready'))
     >= public.quest_max_active() then
    raise exception 'You can carry at most % quests at once', public.quest_max_active();
  end if;
  select * into cq from public.character_quests where character_id = c.id and quest_id = q.id;
  if cq.status in ('active','ready') then raise exception 'You already have that quest'; end if;
  if cq.status = 'claimed' and not q.repeatable then raise exception 'Already done'; end if;
  if cq.status = 'claimed' and cq.claimed_at + public.bounty_cooldown() > now() then
    raise exception 'The board has nothing new yet. Come back later';
  end if;
  insert into public.character_quests (character_id, quest_id, status, progress, accepted_at)
  values (c.id, q.id, 'active', 0, now())
  on conflict (character_id, quest_id) do update set status = 'active', progress = 0, accepted_at = now();
end $$;

create or replace function public.abandon_quest(p_id text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  delete from public.character_quests where character_id = c.id and quest_id = p_id and status = 'active' and times_done = 0;
  update public.character_quests set status = 'claimed'
   where character_id = c.id and quest_id = p_id and status = 'active' and times_done > 0;
end $$;

create or replace function public.claim_quest(p_id text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; q public.quests; cq public.character_quests; t public.item_templates; inv_id bigint;
        inv public.inventory; bits text[] := '{}';
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into q from public.quests where id = p_id;
  select * into cq from public.character_quests where character_id = c.id and quest_id = p_id for update;
  if cq.status is distinct from 'ready' then raise exception 'That quest is not finished yet'; end if;
  if q.reward_item is not null and public.bag_used(c.id) >= public.bag_capacity(c.id) then
    raise exception 'Make room in your bag first';
  end if;
  update public.character_quests set status = 'claimed', claimed_at = now(), times_done = times_done + 1
   where character_id = c.id and quest_id = p_id;
  update public.characters set gold = gold + q.reward_gold where id = c.id;
  bits := bits || format('%s gold', q.reward_gold) || format('%s XP', q.reward_xp);
  if q.reward_item is not null then
    select * into t from public.item_templates where id = q.reward_item;
    inv_id := public.roll_item(c.id, q.reward_item);
    select * into inv from public.inventory where id = inv_id;
    bits := bits || public.inv_name(inv, t);
  end if;
  if q.reward_consumable is not null and q.reward_qty > 0 then
    insert into public.character_consumables (character_id, consumable_id, qty)
    values (c.id, q.reward_consumable, least(public.pouch_max(), q.reward_qty))
    on conflict (character_id, consumable_id)
      do update set qty = least(public.pouch_max(), character_consumables.qty + excluded.qty);
    bits := bits || format('%s %s', q.reward_qty, (select name from public.consumables where id = q.reward_consumable));
  end if;
  perform public.write_log(c.id, 'level', format('Quest done: %s. Reward: %s.', q.title, array_to_string(bits, ', ')));
  perform public.give_xp(c.id, q.reward_xp);
end $$;

-- ---------------------------------------------------------------------------
-- Auction house
-- ---------------------------------------------------------------------------

create or replace function public.auction_level() returns int language sql immutable as $$ select 5 $$;
create or replace function public.auction_max_listings() returns int language sql immutable as $$ select 10 $$;
create or replace function public.auction_duration() returns interval language sql immutable as $$ select interval '48 hours' $$;
-- Listing fee 2% (min 1 gold, kept even if it does not sell) and a 5% cut when it sells.
create or replace function public.auction_fee(price int) returns int language sql immutable as $$
  select greatest(1, ceil(price * 0.02))::int $$;
create or replace function public.auction_cut(price int) returns int language sql immutable as $$
  select ceil(price * 0.05)::int $$;

create table public.auction_listings (
  id          bigint generated always as identity primary key,
  seller_id   uuid not null references public.characters(id) on delete cascade,
  seller_name text not null,
  item        jsonb not null,          -- the whole inventory row while it is for sale
  item_id     text not null references public.item_templates(id),
  name        text not null,
  slot        text not null,
  rarity      text not null,
  min_level   int  not null,
  price       int  not null check (price between 1 and 100000000),
  status      text not null default 'open' check (status in ('open','sold','returned')),
  buyer_name  text,
  created_at  timestamptz not null default now(),
  expires_at  timestamptz not null,
  closed_at   timestamptz
);
create index auction_open on public.auction_listings (status, expires_at);
create index auction_seller on public.auction_listings (seller_id, status);

-- One listing (or bag item) in the same shape the client uses for inventory.
create or replace function public.auction_entry(l public.auction_listings) returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'id', l.id, 'price', l.price, 'seller', l.seller_name, 'status', l.status, 'buyer', l.buyer_name,
    'created_at', l.created_at, 'expires_at', l.expires_at, 'closed_at', l.closed_at,
    'expired', l.status = 'open' and l.expires_at <= now(),
    'entry', json_build_object(
      'id', l.id, 'equipped', false, 'item', row_to_json(t), 'name', public.inv_name(i, t),
      'quality', i.quality, 'quality_mult', i.quality_mult, 'rarity', coalesce(i.rarity, t.rarity),
      'bonus', i.bonus, 'durability', i.durability, 'max_durability', i.max_durability,
      'enchanted', i.enchanted, 'locked', false, 'upgrade', i.upgrade, 'acquired_at', i.acquired_at,
      'value', public.inv_value(i, t), 'repair_cost', public.repair_cost(i, t)))
  from public.item_templates t, jsonb_populate_record(null::public.inventory, l.item) i
  where t.id = l.item_id
$$;

-- Puts an inventory row back (same id) into a hero's bag.
create or replace function public.auction_restore(l public.auction_listings, cid uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into public.inventory overriding system value
  select * from jsonb_populate_record(null::public.inventory,
    l.item || jsonb_build_object('character_id', cid, 'equipped', false, 'locked', false, 'acquired_at', now()));
end $$;

create or replace function public.auction_list(p_inventory_id bigint, p_price int) returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters; i public.inventory; t public.item_templates; fee int; lid bigint;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.level < public.auction_level() then raise exception 'The auction house opens to you at level %', public.auction_level(); end if;
  if p_price is null or p_price < 1 or p_price > 100000000 then raise exception 'Set a price from 1 to 100,000,000 gold'; end if;
  if (select count(*) from public.auction_listings where seller_id = c.id and status = 'open') >= public.auction_max_listings() then
    raise exception 'You can have at most % items for sale (collect expired ones too)', public.auction_max_listings();
  end if;
  select * into i from public.inventory where id = p_inventory_id and character_id = c.id for update;
  if i.id is null then raise exception 'Item not found'; end if;
  if i.equipped then raise exception 'Take it off first'; end if;
  if i.locked then raise exception 'That item is locked. Unlock it first'; end if;
  select * into t from public.item_templates where id = i.item_id;
  fee := public.auction_fee(p_price);
  if c.gold < fee then raise exception 'The listing fee is % gold', fee; end if;
  update public.characters set gold = gold - fee where id = c.id;
  insert into public.auction_listings (seller_id, seller_name, item, item_id, name, slot, rarity, min_level, price, expires_at)
  values (c.id, c.name, to_jsonb(i), t.id, public.inv_name(i, t), t.slot, coalesce(i.rarity, t.rarity), t.min_level,
          p_price, now() + public.auction_duration())
  returning id into lid;
  delete from public.inventory where id = i.id;
  perform public.write_log(c.id, 'info', format('You put %s up for auction at %s gold (fee %s).', public.inv_name(i, t), p_price, fee));
  return lid;
end $$;

create or replace function public.auction_buy(p_listing bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; l public.auction_listings; cut int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.level < public.auction_level() then raise exception 'The auction house opens to you at level %', public.auction_level(); end if;
  select * into l from public.auction_listings where id = p_listing for update;
  if l.id is null or l.status <> 'open' or l.expires_at <= now() then raise exception 'That item is no longer for sale'; end if;
  if l.seller_id = c.id then raise exception 'That is your own listing'; end if;
  if c.gold < l.price then raise exception 'It costs % gold', l.price; end if;
  if public.bag_used(c.id) >= public.bag_capacity(c.id) then raise exception 'Your bag is full'; end if;
  cut := public.auction_cut(l.price);
  update public.characters set gold = gold - l.price where id = c.id;
  update public.characters set gold = gold + (l.price - cut) where id = l.seller_id;
  update public.auction_listings set status = 'sold', buyer_name = c.name, closed_at = now() where id = l.id;
  perform public.auction_restore(l, c.id);
  perform public.write_log(c.id, 'loot', format('You bought %s from %s for %s gold.', l.name, l.seller_name, l.price));
  perform public.write_log(l.seller_id, 'loot', format('%s bought your %s. You get %s gold (%s auction cut).',
    c.name, l.name, l.price - cut, cut));
end $$;

-- Takes back an open listing early, or collects one that expired.
create or replace function public.auction_cancel(p_listing bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; l public.auction_listings;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into l from public.auction_listings where id = p_listing and seller_id = c.id for update;
  if l.id is null or l.status <> 'open' then raise exception 'That listing is closed'; end if;
  if public.bag_used(c.id) >= public.bag_capacity(c.id) then raise exception 'Make room in your bag first'; end if;
  update public.auction_listings set status = 'returned', closed_at = now() where id = l.id;
  perform public.auction_restore(l, c.id);
end $$;

-- Browse: open listings, newest first by default. p_sort: new, cheap, dear, level.
create or replace function public.auction_browse(p_search text default null, p_slot text default null,
                                                 p_sort text default 'new', p_page int default 0) returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  return coalesce((select json_agg(public.auction_entry(x.rec) order by x.rn) from (
    select l as rec, row_number() over (order by
        case when p_sort = 'cheap' then l.price end asc,
        case when p_sort = 'dear' then l.price end desc,
        case when p_sort = 'level' then l.min_level end desc,
        l.id desc) rn
      from public.auction_listings l
     where l.status = 'open' and l.expires_at > now()
       and (p_slot is null or p_slot = '' or l.slot = p_slot)
       and (p_search is null or p_search = '' or l.name ilike '%' || replace(replace(p_search, '%', ''), '_', '') || '%')
     order by rn
     offset greatest(0, p_page) * 30 limit 30) x), '[]'::json);
end $$;

-- ---------------------------------------------------------------------------
-- Everything the City tab needs in one call
-- ---------------------------------------------------------------------------

create or replace function public.get_city_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  return json_build_object(
    'belt', (select consumable_id from public.character_belt where character_id = c.id),
    'belt_per_fight', public.belt_per_fight(),
    'pouch_max', public.pouch_max(),
    'pouch', coalesce((select json_object_agg(consumable_id, qty) from public.character_consumables
                        where character_id = c.id and qty > 0), '{}'::json),
    'shop', coalesce((select json_agg(k order by k.sort) from public.consumables k), '[]'::json),
    'upgrade_max', public.upgrade_max(),
    'upgrade_step', public.upgrade_step(),
    'upgrades', coalesce((select json_object_agg(i.id, json_build_object('upgrade', i.upgrade, 'cost', public.upgrade_cost(i, t)))
                            from public.inventory i join public.item_templates t on t.id = i.item_id
                           where i.character_id = c.id), '{}'::json),
    'quests', coalesce((select json_agg(json_build_object(
        'id', q.id, 'npc', q.npc, 'title', q.title, 'intro', q.intro, 'min_level', q.min_level,
        'kind', q.kind, 'target', q.target, 'need', q.need, 'repeatable', q.repeatable,
        'reward_gold', q.reward_gold, 'reward_xp', q.reward_xp,
        'reward_item', (select name from public.item_templates where id = q.reward_item),
        'reward_consumable', (select name from public.consumables where id = q.reward_consumable),
        'reward_qty', q.reward_qty,
        'status', cq.status, 'progress', coalesce(cq.progress, 0), 'times_done', coalesce(cq.times_done, 0),
        'available_at', case when q.repeatable and cq.status = 'claimed' then cq.claimed_at + public.bounty_cooldown() end)
        order by q.npc, q.sort)
      from public.quests q
      left join public.character_quests cq on cq.quest_id = q.id and cq.character_id = c.id
      where (cq.status in ('active','ready'))
         or (q.min_level <= c.level + 2 and (q.max_level is null or c.level <= q.max_level)
             and (q.requires is null or exists (select 1 from public.character_quests p
                   where p.character_id = c.id and p.quest_id = q.requires and p.times_done > 0))
             and (cq.status is null or q.repeatable))), '[]'::json),
    'quest_max_active', public.quest_max_active(),
    'auction_level', public.auction_level(),
    'auction_max_listings', public.auction_max_listings(),
    'my_listings', coalesce((select json_agg(public.auction_entry(l) order by l.id desc)
        from (select * from public.auction_listings where seller_id = c.id
                 and (status = 'open' or closed_at > now() - interval '3 days')
               order by id desc limit 30) l), '[]'::json)
  );
end $$;

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

alter table public.consumables enable row level security;
alter table public.quests enable row level security;
alter table public.character_consumables enable row level security;
alter table public.character_belt enable row level security;
alter table public.character_quests enable row level security;
alter table public.auction_listings enable row level security;
create policy "content is public" on public.consumables for select using (true);
create policy "content is public" on public.quests for select using (true);
grant select on public.consumables, public.quests to anon, authenticated;

revoke execute on function public.starter_belt(), public.battle_belt_on_insert(), public.battle_belt_on_update(),
  public.battle_quest_progress(), public.battle_act(public.battles, text),
  public.auction_entry(public.auction_listings), public.auction_restore(public.auction_listings, uuid)
  from public, anon, authenticated;
revoke execute on function public.buy_consumable(text, int), public.equip_belt(text), public.upgrade_item(bigint),
  public.accept_quest(text), public.abandon_quest(text), public.claim_quest(text),
  public.auction_list(bigint, int), public.auction_buy(bigint), public.auction_cancel(bigint),
  public.auction_browse(text, text, text, int), public.get_city_state()
  from public, anon;
grant execute on function public.buy_consumable(text, int), public.equip_belt(text), public.upgrade_item(bigint),
  public.accept_quest(text), public.abandon_quest(text), public.claim_quest(text),
  public.auction_list(bigint, int), public.auction_buy(bigint), public.auction_cancel(bigint),
  public.auction_browse(text, text, text, int), public.get_city_state()
  to authenticated;
