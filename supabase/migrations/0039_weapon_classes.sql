-- v0.5.7: weapon and armor categories, attribute requirements, two hands, mage gear, arrows and
-- market shops (Arsen's ask, stage 3 of the big overhaul). All numbers are guesses to tune.
--
-- Weapons (item_templates.wtype -> weapon_types):
--   one-handed: slash1 (swords), pierce1 (daggers), blunt1 (maces), pole1 (spears), wand
--   two-handed: slash2, pierce2, blunt2, pole2, qstaff (quarterstaff), staff (magic), bow
--   off-hand / not attacking: grimoire, plus shields (slot 'shield') and arrows (slot 'arrows').
--   Traits: slash = crit, pierce = ignores part of physical resistance, blunt = stun chance,
--   polearms/staves = reach (used by range combat in stage 4) and a little dodge,
--   two-handers hit much harder but swing slower. Wands and staves attack with arcane damage.
-- Hands:
--   * one one-hander, one-hander + shield, two one-handers, two shields, wand + grimoire,
--     two grimoires, a two-hander alone, a bow with arrows in the other hand.
--   * Two attacking weapons = one dual attack: ((slot 1 + slot 2) / 2) * 1.05.
--   * Two grimoires: no basic attack (Attack becomes Channel: +12% mana), spell bonus
--     ((g1 + g2) / 2) * 1.3. A single grimoire, wand or staff adds its spell bonus as is.
--   * Warden Warlord keystone (Warbringer, level 20) also grants Titan's Grip: two two-handers,
--     ((w1 + w2) / 2) * 1.35 at 10% slower attacks.
--   * A bow without arrows (or an empty quiver) hits for 60%. Arrows are used up, one per hit.
-- Armor (item_templates.armor_type): robe / light / medium / heavy, per piece worn:
--   robe +2% spell damage, light +0.6% dodge, medium +1% max HP, heavy -0.02 attack speed and
--   -0.5% dodge. Base armor of a piece: robe 50%, light 75%, medium 100%, heavy 135%.
-- Requirements: req_str / req_agi / req_int on weapons, shields and armor, checked when equipping
-- (gear you already wear stays on). Accessories have none.
-- Shops: four stalls in a new Market row of Hearthmoor (weapons, armor, bows and arrows, arcane).

-- ---------------------------------------------------------------------------
-- Columns and tables
-- ---------------------------------------------------------------------------
alter table public.item_templates
  add column wtype text,
  add column armor_type text check (armor_type in ('robe','light','medium','heavy')),
  add column req_str int not null default 0,
  add column req_agi int not null default 0,
  add column req_int int not null default 0,
  add column spell_power numeric not null default 0,
  add column atk_type text,
  add column ammo int not null default 0;

alter table public.item_templates drop constraint item_templates_slot_check;
alter table public.item_templates add constraint item_templates_slot_check
  check (slot in ('weapon','shield','arrows','head','shoulders','chest','hands','legs','feet',
                  'ring','necklace','artifact','backpack','tome','belt','mount'));

create table public.weapon_types (
  id         text primary key,
  name       text not null,
  family     text not null,
  hands      int  not null check (hands in (1, 2)),
  offensive  boolean not null default true,
  magic      boolean not null default false,
  crit       numeric not null default 0,
  dbl        numeric not null default 0,
  dodge      numeric not null default 0,
  pierce     numeric not null default 0,
  stun       numeric not null default 0,
  speed_mult numeric not null default 1,
  reach      int  not null default 1,
  blurb      text,
  sort       int  not null default 0
);
alter table public.weapon_types enable row level security;
create policy "content is public" on public.weapon_types for select using (true);
grant select on public.weapon_types to anon, authenticated;

insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort) values
  ('slash1',   'One-handed slashing', 'slash',    1, true,  false, 0.03, 0,    0,    0,    0,    1.00, 1, 'Swords, axes and cleavers. Reliable, and they find the gaps: +3% crit.', 1),
  ('slash2',   'Two-handed slashing', 'slash',    2, true,  false, 0.05, 0,    0,    0,    0,    0.90, 1, 'Greatswords and greataxes. Big, sweeping cuts: +5% crit, 10% slower.', 2),
  ('pierce1',  'One-handed piercing', 'pierce',   1, true,  false, 0,    0.03, 0,    0.15, 0,    1.00, 1, 'Daggers and rapiers. Quick, and they slip through armor: ignore 15% of physical resistance, +3% double strike.', 3),
  ('pierce2',  'Two-handed piercing', 'pierce',   2, true,  false, 0,    0,    0,    0.30, 0,    0.90, 1, 'Warpicks and estocs. Punch through plate: ignore 30% of physical resistance, 10% slower.', 4),
  ('blunt1',   'One-handed blunt',    'blunt',    1, true,  false, 0,    0,    0,    0,    0.05, 1.00, 1, 'Maces and cudgels. A good knock: 5% chance to stun.', 5),
  ('blunt2',   'Two-handed blunt',    'blunt',    2, true,  false, 0,    0,    0,    0,    0.10, 0.85, 1, 'Mauls and warhammers. Crushing: 10% chance to stun, 15% slower.', 6),
  ('pole1',    'One-handed polearm',  'polearm',  1, true,  false, 0,    0,    0.02, 0,    0,    1.00, 2, 'Short spears. Keep foes at arm''s length: +2% dodge, reach 2.', 7),
  ('pole2',    'Two-handed polearm',  'polearm',  2, true,  false, 0.02, 0,    0.02, 0,    0,    0.90, 3, 'Halberds and glaives. Long reach (3), +2% crit and dodge, 10% slower.', 8),
  ('qstaff',   'Quarterstaff',        'staff',    2, true,  false, 0,    0,    0.03, 0,    0.04, 0.95, 2, 'A plain fighting staff. +3% dodge, 4% stun, reach 2.', 9),
  ('bow',      'Bow',                 'bow',      2, true,  false, 0.02, 0,    0,    0,    0,    1.00, 6, 'Two-handed, but held in one hand: the other holds your arrows. +2% crit, reach 6. Needs arrows.', 10),
  ('wand',     'Wand',                'wand',     1, true,  true,  0,    0,    0,    0,    0,    1.00, 4, 'Strikes with arcane bolts and adds a little spell damage. Reach 4.', 11),
  ('staff',    'Magic staff',         'staff',    2, true,  true,  0,    0,    0,    0,    0,    0.90, 4, 'Two-handed. Arcane bolts and a big spell bonus. Reach 4.', 12),
  ('grimoire', 'Grimoire',            'grimoire', 1, false, true,  0,    0,    0,    0,    0,    1.00, 0, 'Does not attack. Adds spell damage. Two grimoires: no basic attack, but their spell bonuses combine x1.3.', 13);

create table public.shop_stock (
  npc     text not null,
  item_id text not null references public.item_templates(id),
  price   int  not null check (price > 0),
  sort    int  not null default 0,
  primary key (npc, item_id)
);
alter table public.shop_stock enable row level security;
create policy "content is public" on public.shop_stock for select using (true);
grant select on public.shop_stock to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Existing items get their categories
-- ---------------------------------------------------------------------------
update public.item_templates set wtype = 'bow' where id in
  ('hunting_bow','whisperwood_bow','longbow_of_reeds','wyrmbone_longbow','bow_22','bow_28','bow_34','skyrender_bow','bow_40','wyrmfire_bow');
update public.item_templates set wtype = 'wand' where id in ('ash_wand','hagthorn_wand','wand_22','wand_28','wand_40');
update public.item_templates set wtype = 'staff' where id in ('hazel_staff','scarecrow_staff','ember_staff','wand_34');
update public.item_templates set wtype = 'grimoire', atk = 0 where id = 'cultist_tome';
update public.item_templates set wtype = 'slash1' where id in
  ('rusty_sword','iron_cleaver','kingsthorn_blade','pale_cleaver','saltbones_cutlass','wardens_oath','sword_22','sword_28','pharaohs_sunblade');
update public.item_templates set wtype = 'slash2' where id in ('thornspire_greatsword','jarls_frostbrand','sword_34','sword_40');
update public.item_templates set wtype = 'pierce1' where id in ('cutpurse_dagger','serpent_fang','venomtail_stinger');
update public.item_templates set wtype = 'pierce2' where id in ('miners_pick');
update public.item_templates set wtype = 'blunt1' where id in ('oak_cudgel','bell_mace');
update public.item_templates set wtype = 'blunt2' where id in ('forgemaster_hammer');
update public.item_templates set wtype = 'pole1' where id in ('fen_spear');
update public.item_templates set wtype = 'pole2' where id in ('heartthorn_glaive');
update public.item_templates set wtype = 'slash1' where slot = 'weapon' and wtype is null;
-- Two-handers give up the off hand, so they hit harder now.
update public.item_templates set atk = round(atk * 1.25) where wtype in ('slash2','pierce2','blunt2','pole2');
update public.item_templates set spell_power = round(0.04 + 0.003 * min_level, 3) where wtype = 'wand';
update public.item_templates set spell_power = round(0.08 + 0.006 * min_level, 3) where wtype = 'staff';
update public.item_templates set spell_power = round(0.06 + 0.005 * min_level, 3) where wtype = 'grimoire';

update public.item_templates set armor_type = 'light' where id in
  ('quilted_vest','wolfhide_cloak','leather_22','leather_28','leather_34','leather_40');
update public.item_templates set armor_type = 'robe' where id in ('bramble_shawl','silence_mantle','chorus_robe');
update public.item_templates set armor_type = 'heavy' where id in
  ('granite_plate','drowned_plate','slagplate','wardenbriar_plate','plate_22','grub_carapace','plate_28');
update public.item_templates set armor_type = 'medium'
 where slot in ('head','shoulders','chest','hands','legs','feet') and armor_type is null
   and (def > 0 or id ~ '_t[0-9]$');

-- Requirement factors per category (x item level, rounded down).
create or replace function public.req_factors(p_wtype text, p_slot text, p_armor text)
returns table (k_str numeric, k_agi numeric, k_int numeric)
language sql immutable as $$
  select * from (values
    (case when p_slot = 'shield' then 0.8
          when p_armor = 'heavy' then 1.0 when p_armor = 'medium' then 0.45
          else case p_wtype when 'slash1' then 1.0 when 'slash2' then 1.4 when 'pierce2' then 0.7 when 'blunt1' then 1.1
                            when 'blunt2' then 1.5 when 'pole1' then 0.5 when 'pole2' then 0.8 when 'qstaff' then 0.4 else 0 end end,
     case when p_armor = 'light' then 0.8 when p_armor = 'medium' then 0.45
          else case p_wtype when 'pierce1' then 1.0 when 'pierce2' then 0.7 when 'pole1' then 0.5 when 'pole2' then 0.8
                            when 'qstaff' then 0.6 when 'bow' then 1.1 else 0 end end,
     case when p_armor = 'robe' then 0.8
          else case p_wtype when 'wand' then 1.0 when 'staff' then 1.4 when 'grimoire' then 1.2 else 0 end end)
  ) v(a, b, c)
$$;


-- ---------------------------------------------------------------------------
-- New gear for the shops (common, plain, cheaper than the best drops)
-- ---------------------------------------------------------------------------
create function pg_temp.val(l int) returns int language sql immutable as $$ select round(0.9 * l * l + 3 * l + 2)::int $$;

with tier(n, lvl, metal, wood, codex) as (values
  (1, 1, 'Bronze', 'Willow', 'Apprentice''s Grimoire'), (2, 5, 'Iron', 'Yew', 'Hedge Grimoire'),
  (3, 10, 'Steel', 'Ironwood', 'Scholar''s Grimoire'), (4, 15, 'Fenforged', 'Bogoak', 'Fenlight Grimoire'),
  (5, 20, 'Ashsteel', 'Emberwood', 'Ashen Codex'), (6, 25, 'Stormsteel', 'Stormwood', 'Storm Codex'),
  (7, 30, 'Thornsteel', 'Thornwood', 'Thorn Codex')),
kind(w, noun, mult, mat, npc, sort) as (values
  ('slash1', 'Sword', 1.00, 'metal', 'weaponsmith', 1), ('slash2', 'Greatsword', 1.55, 'metal', 'weaponsmith', 2),
  ('pierce1', 'Dagger', 0.85, 'metal', 'weaponsmith', 3), ('pierce2', 'Warpick', 1.50, 'metal', 'weaponsmith', 4),
  ('blunt1', 'Mace', 1.00, 'metal', 'weaponsmith', 5), ('blunt2', 'Maul', 1.60, 'metal', 'weaponsmith', 6),
  ('pole1', 'Spear', 0.95, 'metal', 'weaponsmith', 7), ('pole2', 'Halberd', 1.50, 'metal', 'weaponsmith', 8),
  ('qstaff', 'Quarterstaff', 1.20, 'wood', 'weaponsmith', 9), ('bow', 'Bow', 0.90, 'wood', 'fletcher', 1),
  ('wand', 'Wand', 0.55, 'wood', 'curios', 1), ('staff', 'Staff', 0.90, 'wood', 'curios', 2),
  ('grimoire', '', 0, 'codex', 'curios', 3))
insert into public.item_templates (id, name, slot, wtype, rarity, min_level, atk, intellect, spell_power, value, flavor)
select 'shop_' || k.w || '_' || t.n,
       case k.mat when 'metal' then t.metal || ' ' || k.noun when 'wood' then t.wood || ' ' || k.noun else t.codex end,
       'weapon', k.w, 'common', t.lvl,
       round((2 + 2.2 * t.lvl) * k.mult),
       case k.w when 'grimoire' then 1 + t.lvl / 5 when 'staff' then 1 + t.lvl / 6 when 'wand' then t.lvl / 6 else 0 end,
       case k.w when 'wand' then round(0.04 + 0.003 * t.lvl, 3) when 'staff' then round(0.08 + 0.006 * t.lvl, 3)
                when 'grimoire' then round(0.06 + 0.005 * t.lvl, 3) else 0 end,
       pg_temp.val(t.lvl),
       'Market-made. Plain, honest work.'
  from tier t cross join kind k
on conflict (id) do nothing;

with tier(n, lvl, metal) as (values (1, 1, 'Wooden'), (2, 5, 'Iron'), (3, 10, 'Steel'), (4, 15, 'Fenforged'),
  (5, 20, 'Ashsteel'), (6, 25, 'Stormsteel'), (7, 30, 'Thornsteel'))
insert into public.item_templates (id, name, slot, rarity, min_level, def, vit, value, flavor)
select 'shop_shield_' || t.n, t.metal || ' Shield', 'shield', 'common', t.lvl, round((1.5 * t.lvl + 2) * 0.5), t.lvl / 8,
       pg_temp.val(t.lvl), 'Market-made. Plain, honest work.'
  from tier t
on conflict (id) do nothing;

-- Armor sets: 4 types x 6 parts x 7 tiers.
with tier(n, lvl) as (values (1, 1), (2, 5), (3, 10), (4, 15), (5, 20), (6, 25), (7, 30)),
typ(a, mult, stat, mats) as (values
  ('robe',   0.50, 'intellect', array['Homespun','Linen','Woolwoven','Silkthread','Moonweave','Starlit','Thronewoven']),
  ('light',  0.75, 'agi',       array['Rawhide','Tanned','Ranger''s','Fenskin','Shadowhide','Stormleather','Thornleather']),
  ('medium', 1.00, 'vit',       array['Studded','Ringmail','Scale','Brigand''s','Ashscale','Wyrmscale','Thornscale']),
  ('heavy',  1.35, 'str',       array['Iron','Steel','Bastion','Knight''s','Ashplate','Stormplate','Throneplate'])),
part(slot, share, robe, light, medium, heavy) as (values
  ('head', 0.30, 'Hood', 'Cap', 'Coif', 'Helm'),
  ('shoulders', 0.25, 'Mantle', 'Spaulders', 'Shoulderguards', 'Pauldrons'),
  ('chest', 1.00, 'Robe', 'Jerkin', 'Hauberk', 'Breastplate'),
  ('hands', 0.20, 'Wraps', 'Gloves', 'Gauntlets', 'Gauntlets'),
  ('legs', 0.40, 'Leggings', 'Breeches', 'Chausses', 'Greaves'),
  ('feet', 0.20, 'Slippers', 'Boots', 'Boots', 'Sabatons'))
insert into public.item_templates (id, name, slot, armor_type, rarity, min_level, def, str, agi, intellect, vit, value, flavor)
select 'shop_' || y.a || '_' || p.slot || '_' || t.n,
       y.mats[t.n] || ' ' || case y.a when 'robe' then p.robe when 'light' then p.light when 'medium' then p.medium else p.heavy end,
       p.slot, y.a, 'common', t.lvl,
       greatest(1, round((1.5 * t.lvl + 2) * y.mult * p.share)),
       case when y.stat = 'str' then (case when p.slot = 'chest' then 1 + t.lvl / 6 else t.lvl / 10 end) else 0 end,
       case when y.stat = 'agi' then (case when p.slot = 'chest' then 1 + t.lvl / 6 else t.lvl / 10 end) else 0 end,
       case when y.stat = 'intellect' then (case when p.slot = 'chest' then 1 + t.lvl / 6 else t.lvl / 10 end) else 0 end,
       case when y.stat = 'vit' then (case when p.slot = 'chest' then 1 + t.lvl / 6 else t.lvl / 10 end) else 0 end,
       round(pg_temp.val(t.lvl) * case when p.slot = 'chest' then 1 else 0.4 end),
       'Market-made. Plain, honest work.'
  from tier t cross join typ y cross join part p
on conflict (id) do nothing;

-- Arrows: a quiver is one item; ammo = arrows in it, used one per hit.
insert into public.item_templates (id, name, slot, rarity, min_level, atk, atk_type, ammo, value, flavor) values
  ('arrows_rough',     'Quiver of Rough Arrows',      'arrows', 'common',   1,  1, null,        400, 6,   'Fletched with goose feathers and hope.'),
  ('arrows_broadhead', 'Quiver of Broadheads',        'arrows', 'common',   8,  4, null,        400, 25,  'Wide heads for wide wounds.'),
  ('arrows_fire',      'Quiver of Pitch Arrows',      'arrows', 'uncommon', 12, 4, 'fire',      300, 50,  'Light them, loose them, step back.'),
  ('arrows_barbed',    'Quiver of Barbed Arrows',     'arrows', 'common',   16, 9, null,        400, 75,  'They do not come out the way they went in.'),
  ('arrows_frost',     'Quiver of Rime Arrows',       'arrows', 'uncommon', 20, 8, 'frost',     300, 115, 'Heads of Rimefang ice that never quite melt.'),
  ('arrows_bodkin',    'Quiver of Bodkins',           'arrows', 'common',   24, 14, null,       400, 150, 'Narrow steel for narrow gaps in mail.'),
  ('arrows_storm',     'Quiver of Stormcrag Arrows',  'arrows', 'uncommon', 28, 12, 'lightning', 300, 215, 'The shafts hum before the storm does.'),
  ('arrows_thorn',     'Quiver of Thornheart Arrows', 'arrows', 'rare',     32, 20, null,       400, 300, 'Briarwood shafts that keep growing in the wound.')
on conflict (id) do nothing;

-- Requirements for every weapon, shield and armor piece (old and new).
update public.item_templates t
   set req_str = floor((f).k_str * t.min_level), req_agi = floor((f).k_agi * t.min_level), req_int = floor((f).k_int * t.min_level)
  from (select x.id, public.req_factors(x.wtype, x.slot, x.armor_type) f from public.item_templates x) q
 where q.id = t.id and (t.slot in ('weapon','shield') or t.armor_type is not null);

-- Stock. Shops ask three times what they pay you.
insert into public.shop_stock (npc, item_id, price, sort)
select case when t.wtype in ('bow') then 'fletcher' when t.wtype in ('wand','staff','grimoire') then 'curios'
            when t.slot = 'shield' or t.armor_type is not null then 'armorer' else 'weaponsmith' end,
       t.id, t.value * 3, t.min_level * 100 + coalesce((select w.sort from public.weapon_types w where w.id = t.wtype), 0)
  from public.item_templates t where t.id like 'shop\_%'
on conflict do nothing;
insert into public.shop_stock (npc, item_id, price, sort)
select 'fletcher', id, value * 3, min_level * 100 + 50 from public.item_templates where slot = 'arrows'
on conflict do nothing;

-- The market row in Hearthmoor.
alter table public.city_spots drop constraint city_spots_area_check;
alter table public.city_spots add constraint city_spots_area_check check (area in ('town','class_hall','market'));
alter table public.city_spots drop constraint city_spots_kind_check;
alter table public.city_spots add constraint city_spots_kind_check
  check (kind in ('gate','quests','apothecary','smith','auction','trainer','guild','stable','shop'));
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort) values
  ('hm_weapons', 'hearthmoor', 'Weaponsmith', 'shop', 'weaponsmith', 'market', 23, -4, 'Dunstan Hale''s racks: blades, maces, spears and worse.', 13),
  ('hm_armorer', 'hearthmoor', 'Armorer', 'shop', 'armorer', 'market', 25, 2, 'Mirela Coss sells robes, leathers, mail and plate, and shields to go with them.', 14),
  ('hm_fletcher', 'hearthmoor', 'Fletcher', 'shop', 'fletcher', 'market', 22, 5, 'Tamsin Reed''s bows and quivers. Arrows by the quiver, never by the piece.', 15),
  ('hm_curios', 'hearthmoor', 'Arcane curios', 'shop', 'curios', 'market', 26, -2, 'Old Ysolde''s cramped shop of wands, staves and grimoires.', 16)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- Hands
-- ---------------------------------------------------------------------------
create or replace function public.equip_slots_for(p_slot text) returns text[]
language sql immutable as $$
  select case p_slot
    when 'weapon' then array['hand1','hand2']
    when 'shield' then array['hand2','hand1']
    when 'arrows' then array['hand2','hand1']
    when 'ring' then array['ring1','ring2']
    when 'tome' then array[]::text[]
    else array[p_slot] end
$$;

create or replace function public.has_titan_grip(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.character_perks cp where cp.character_id = cid and cp.perk_id = 'wa_warlord' and cp.rank > 0)
$$;
update public.perks set rule = 'Titan''s Grip: you can wield two two-handed weapons, one in each hand. Together they hit for (first + second) / 2 x 1.35, at 10% slower attacks.'
 where id = 'wa_warlord';

-- How an item sits in the hands: 'two' (needs both), 'bow', 'arrows' or 'one'.
create or replace function public.grip_of(t public.item_templates, titan boolean) returns text
language sql immutable as $$
  select case when t.slot = 'arrows' then 'arrows' when t.wtype = 'bow' then 'bow'
              when (select w.hands from public.weapon_types w where w.id = t.wtype) = 2 and not titan then 'two'
              else 'one' end
$$;

-- Takes off whatever cannot be held together. keep = the item that must stay.
create or replace function public.hands_tidy(cid uuid, keep bigint default null) returns void
language plpgsql security definer set search_path = public as $$
declare titan boolean := public.has_titan_grip(cid); a record; b record; loser bigint;
begin
  for k in 1..2 loop
    a := null; b := null;
    select i.id, public.grip_of(t, titan) as g into a from public.inventory i join public.item_templates t on t.id = i.item_id
     where i.character_id = cid and i.equip_slot = 'hand1';
    select i.id, public.grip_of(t, titan) as g into b from public.inventory i join public.item_templates t on t.id = i.item_id
     where i.character_id = cid and i.equip_slot = 'hand2';
    loser := null;
    if a.id is not null and a.g = 'arrows' and b.g is distinct from 'bow' then loser := a.id;
    elsif b.id is not null and b.g = 'arrows' and a.g is distinct from 'bow' then loser := b.id;
    elsif a.id is not null and b.id is not null and
          (a.g = 'two' or b.g = 'two' or (a.g = 'bow' and b.g <> 'arrows') or (b.g = 'bow' and a.g <> 'arrows')) then
      loser := case when keep = a.id then b.id when keep = b.id then a.id else b.id end;
    end if;
    if loser is null then return; end if;
    update public.inventory set equip_slot = null where id = loser;
  end loop;
end $$;

-- Everything the hands, arrows and armor types add up to. Read by char_stats, battles and the client.
create or replace function public.gear_info(cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  r record; titan boolean := public.has_titan_grip(cid);
  offs numeric[] := '{}'; two_n int := 0; magic_n int := 0; grims numeric[] := '{}';
  raw numeric := 0; extra numeric := 0; sp numeric := 0; bow numeric; arrows numeric; arrows_left int; arrow_type text;
  crit numeric := 0; dbl numeric := 0; dodge numeric := 0; pierce numeric := 0; stun numeric := 0;
  smult numeric := 1; reach int := 1; atk numeric := 0; spell numeric; grip text; atype text := 'physical';
  n_robe int; n_light int; n_medium int; n_heavy int;
begin
  for r in
    select t.slot, t.wtype, t.atk_type, t.spell_power * i.quality_mult as sp, i.durability,
           round(t.atk * i.quality_mult) + coalesce((i.bonus ->> 'atk')::numeric, 0) as eff,
           w.hands, coalesce(w.offensive, false) as offensive, coalesce(w.magic, false) as magic,
           coalesce(w.crit, 0) as crit, coalesce(w.dbl, 0) as dbl, coalesce(w.dodge, 0) as dodge,
           coalesce(w.pierce, 0) as pierce, coalesce(w.stun, 0) as stun, coalesce(w.speed_mult, 1) as speed_mult,
           coalesce(w.reach, 1) as reach
      from public.inventory i join public.item_templates t on t.id = i.item_id
      left join public.weapon_types w on w.id = t.wtype
     where i.character_id = cid and i.equip_slot in ('hand1','hand2') and coalesce(i.durability, 1) > 0
  loop
    raw := raw + r.eff;
    if r.slot = 'arrows' then
      arrows := r.eff; arrow_type := r.atk_type; arrows_left := r.durability;
    elsif r.offensive then
      offs := offs || r.eff;
      if r.hands = 2 then two_n := two_n + 1; end if;
      if r.magic then magic_n := magic_n + 1; end if;
      if r.wtype = 'bow' then bow := r.eff; end if;
      crit := greatest(crit, r.crit); dbl := greatest(dbl, r.dbl); dodge := greatest(dodge, r.dodge);
      pierce := greatest(pierce, r.pierce); stun := greatest(stun, r.stun);
      smult := least(smult, r.speed_mult); reach := greatest(reach, r.reach);
      sp := sp + r.sp;
    elsif r.wtype = 'grimoire' then
      grims := grims || r.sp; extra := extra + r.eff;
    else
      extra := extra + r.eff;
    end if;
  end loop;

  if bow is not null then
    if arrows is null then atk := round(bow * 0.6); grip := 'bow_empty';
    else atk := bow + arrows; grip := 'bow'; atype := coalesce(arrow_type, 'physical'); end if;
  elsif cardinality(offs) = 2 then
    if two_n = 2 then atk := (offs[1] + offs[2]) / 2 * 1.35; smult := smult * 0.9; grip := 'titan';
    else atk := (offs[1] + offs[2]) / 2 * 1.05; grip := 'dual'; end if;
    if magic_n = 2 then atype := 'arcane'; end if;
  elsif cardinality(offs) = 1 then
    atk := offs[1]; grip := case when two_n = 1 then 'two' else 'one' end;
    if magic_n = 1 then atype := 'arcane'; end if;
  else
    grip := 'none';
  end if;

  if cardinality(grims) = 2 then spell := (grims[1] + grims[2]) / 2 * 1.3; grip := 'grimoires';
  else spell := sp + coalesce(grims[1], 0);
       if cardinality(grims) = 1 and grip in ('one','none') then grip := grip || '_grimoire'; end if;
  end if;

  select count(*) filter (where t.armor_type = 'robe'), count(*) filter (where t.armor_type = 'light'),
         count(*) filter (where t.armor_type = 'medium'), count(*) filter (where t.armor_type = 'heavy')
    into n_robe, n_light, n_medium, n_heavy
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equip_slot is not null and t.armor_type is not null and coalesce(i.durability, 1) > 0;

  return jsonb_build_object(
    'grip', grip, 'titan', titan, 'no_attack', grip = 'grimoires',
    'raw_atk', raw, 'atk', round(atk + extra), 'atk_type', atype,
    'spell_bonus', round(spell + 0.02 * n_robe, 3),
    'crit', crit, 'double', dbl, 'dodge', dodge + 0.006 * n_light - 0.005 * n_heavy,
    'pierce', pierce, 'stun', stun, 'reach', reach,
    'speed_mult', smult, 'speed_add', -0.02 * n_heavy, 'hp_pct', 0.01 * n_medium,
    'arrows', arrows_left,
    'armor', jsonb_build_object('robe', n_robe, 'light', n_light, 'medium', n_medium, 'heavy', n_heavy));
end $$;

-- Attribute requirements (with the gear you wear now).
create or replace function public.gear_req_error(cid uuid, t public.item_templates) returns text
language plpgsql stable security definer set search_path = public as $$
declare s record; miss text[] := '{}';
begin
  select * into s from public.char_stats(cid);
  if t.req_str > s.str then miss := miss || format('%s Strength', t.req_str); end if;
  if t.req_agi > s.agi then miss := miss || format('%s Agility', t.req_agi); end if;
  if t.req_int > s.intellect then miss := miss || format('%s Intellect', t.req_int); end if;
  if cardinality(miss) = 0 then return null; end if;
  return format('You need %s for the %s', array_to_string(miss, ' and '), t.name);
end $$;

create or replace function public.equip_item(p_inventory_id bigint, p_slot text default null) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.item_templates; places text[]; target text; p text; err text;
        titan boolean; g text; other text; bow_at text;
begin
  c := public.my_character();
  select it.* into t from public.inventory i join public.item_templates it on it.id = i.item_id
   where i.id = p_inventory_id and i.character_id = c.id;
  if t.id is null then raise exception 'Item not found'; end if;
  if t.slot = 'tome' then raise exception 'Tomes are read, not worn. Use one to learn a skill'; end if;
  if t.min_level > c.level then raise exception 'You need level % for that', t.min_level; end if;
  if c.action is not null then raise exception 'Finish your hunt first'; end if;
  err := public.gear_req_error(c.id, t);
  if err is not null then raise exception '%', err; end if;
  places := public.equip_slots_for(t.slot);
  titan := public.has_titan_grip(c.id);
  g := public.grip_of(t, titan);

  if g = 'arrows' then
    select i.equip_slot into bow_at from public.inventory i join public.item_templates it on it.id = i.item_id
     where i.character_id = c.id and i.equip_slot in ('hand1','hand2') and it.wtype = 'bow' limit 1;
    if bow_at is null then raise exception 'Arrows go next to a bow. Equip a bow first'; end if;
    target := case bow_at when 'hand1' then 'hand2' else 'hand1' end;
  elsif p_slot is not null then
    if not (p_slot = any (places)) then raise exception 'That does not fit there'; end if;
    target := p_slot;
  elsif g in ('two','bow') then
    target := 'hand1';
  else
    foreach p in array places loop
      if not exists (select 1 from public.inventory where character_id = c.id and equip_slot = p) then target := p; exit; end if;
    end loop;
    target := coalesce(target, places[1]);
  end if;

  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.inventory set equip_slot = null where id = p_inventory_id;
  update public.inventory set equip_slot = null where character_id = c.id and equip_slot = target;
  update public.inventory set equip_slot = target where id = p_inventory_id;
  if target in ('hand1','hand2') then perform public.hands_tidy(c.id, p_inventory_id); end if;
end $$;

revoke execute on function public.equip_item(bigint, text) from public, anon;
grant execute on function public.equip_item(bigint, text) to authenticated;

-- Arrows are used up: one per hit, when a fight ends.
create or replace function public.battle_use_arrows() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.status = 'active' and new.status <> 'active' and new.hits > 0
     and coalesce(new.hero -> 'gear' ->> 'grip', '') = 'bow' then
    update public.inventory i set durability = greatest(0, i.durability - new.hits)
      from public.item_templates t
     where t.id = i.item_id and t.slot = 'arrows' and i.character_id = new.character_id and i.equip_slot is not null;
  end if;
  return null;
end $$;
create trigger battle_use_arrows after update of status on public.battles
  for each row execute function public.battle_use_arrows();

-- A new quiver is full.
create or replace function public.inventory_arrows() returns trigger
language plpgsql as $$
declare n int;
begin
  select ammo into n from public.item_templates where id = new.item_id and slot = 'arrows';
  if n is not null then new.durability := coalesce(new.durability, n); new.max_durability := null; end if;
  return new;
end $$;
create trigger inventory_zz_arrows before insert on public.inventory
  for each row execute function public.inventory_arrows();

-- Wording for the basic attack.
create or replace function public.attack_label(b public.battles) returns text
language sql immutable as $$
  select case b.hero -> 'gear' ->> 'grip'
    when 'dual' then case when b.hero -> 'gear' ->> 'atk_type' = 'arcane' then 'Both wands flare' else 'You strike with both weapons' end
    when 'titan' then 'You swing both great weapons'
    when 'bow' then 'You loose an arrow'
    when 'bow_empty' then 'Out of arrows, you jab with your bow'
    else case when b.hero -> 'gear' ->> 'atk_type' = 'arcane' then 'Your arcane bolt strikes' else 'You strike' end end
$$;

-- ---------------------------------------------------------------------------
-- Patch older functions in place
-- ---------------------------------------------------------------------------
create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- char_stats: weapon attack from the hands formula, plus weapon and armor traits.
select pg_temp.patch('public.char_stats(uuid)'::regprocedure, 'g record;', 'g record; hi jsonb;');
select pg_temp.patch('public.char_stats(uuid)'::regprocedure,
  'select * into c from public.characters where id = cid;',
  'select * into c from public.characters where id = cid;
  hi := public.gear_info(cid);');
select pg_temp.patch('public.char_stats(uuid)'::regprocedure,
  'n_atk := g.atk + primary_stat * 2',
  'n_atk := greatest(0, g.atk - (hi ->> ''raw_atk'')::numeric + (hi ->> ''atk'')::numeric) + primary_stat * 2');
select pg_temp.patch('public.char_stats(uuid)'::regprocedure,
  '+ least(1, g.crit);', '+ least(1, g.crit) + (hi ->> ''crit'')::numeric;');
select pg_temp.patch('public.char_stats(uuid)'::regprocedure,
  'dodge := least(1, agi * 0.003) + least(1, g.dodge);',
  'dodge := greatest(0, least(1, agi * 0.003) + least(1, g.dodge) + (hi ->> ''dodge'')::numeric);');
select pg_temp.patch('public.char_stats(uuid)'::regprocedure,
  '+ least(1, g.dbl), 4));', '+ least(1, g.dbl) + (hi ->> ''double'')::numeric, 4));');
select pg_temp.patch('public.char_stats(uuid)'::regprocedure,
  'least(3.0, round(1 + least(10, agi * 0.02) + least(10, g.speed)
                       + least(0.50, public.perk_bonus(cid, ''double_strike'')), 2));',
  'least(3.0, greatest(0.3, round((hi ->> ''speed_mult'')::numeric * (1 + least(10, agi * 0.02) + least(10, g.speed)
                       + least(0.50, public.perk_bonus(cid, ''double_strike''))) + (hi ->> ''speed_add'')::numeric, 2)));');
select pg_temp.patch('public.char_stats(uuid)'::regprocedure,
  '+ public.perk_bonus(cid, ''hp_pct'') + g.hp_pct',
  '+ public.perk_bonus(cid, ''hp_pct'') + g.hp_pct + (hi ->> ''hp_pct'')::numeric');

-- Battles carry the gear info; spells get the spell bonus.
select pg_temp.patch(p.oid::regprocedure, $a$'name', c.name,$a$, $b$'name', c.name, 'gear', public.gear_info(cid),$b$)
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'battle_new';
select pg_temp.patch(p.oid::regprocedure, $a$'magic', public.magic_power(st.intellect),$a$,
  $b$'magic', round(public.magic_power(st.intellect) * (1 + coalesce((public.gear_info(cid) ->> 'spell_bonus')::numeric, 0)), 3),$b$)
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'battle_new';
select pg_temp.patch('public.get_my_state_core()'::regprocedure, $a$'magic_power', public.magic_power(st.intellect),$a$,
  $b$'magic_power', round(public.magic_power(st.intellect) * (1 + coalesce((public.gear_info(c.id) ->> 'spell_bonus')::numeric, 0)), 3),
    'gear', public.gear_info(c.id),$b$);

-- Piercing weapons ignore part of physical resistance.
select pg_temp.patch(p.oid::regprocedure, $a$r := public.m_res(b, dtype);$a$,
  $b$r := public.m_res(b, dtype);
  if r > 0 and coalesce(dtype, 'physical') = 'physical' then
    r := r * (1 - least(0.9, coalesce((b.hero -> 'gear' ->> 'pierce')::numeric, 0)));
  end if;$b$)
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'battle_hit';

-- Basic attack: Channel with two grimoires, arcane bolts from wands/staves, arrow types, stun.
select pg_temp.patch(p.oid::regprocedure,
  $a$  if act = 'attack' then
    b := public.battle_hit(b, 1, false, 'You strike');$a$,
  $b$  if act = 'attack' and coalesce((b.hero -> 'gear' ->> 'no_attack')::boolean, false) then
    -- Two grimoires: no basic attack. Channel instead.
    mana_gain := least(b.max_mana - b.mana, greatest(1, round(b.max_mana * 0.12))::int);
    b.mana := b.mana + greatest(0, mana_gain);
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', format('You channel through your grimoires (+%s mana).', greatest(0, mana_gain)));
  elsif act = 'attack' then
    b := public.battle_hit(b, 1, false, public.attack_label(b), coalesce(b.hero -> 'gear' ->> 'atk_type', 'physical'));
    if b.status = 'active' and not b.stunned and random() < coalesce((b.hero -> 'gear' ->> 'stun')::numeric, 0) then
      b.stunned := true;
      b.log := b.log || public.log_entry(b.turn, 'hero', format('Your blow stuns %s.', public.mthe(b)));
    end if;$b$)
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'battle_act_core';
select pg_temp.patch(p.oid::regprocedure,
  $a$'Double strike! You hit again');$a$,
  $b$'Double strike! You hit again', coalesce(b.hero -> 'gear' ->> 'atk_type', 'physical'));$b$)
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'battle_act_core';

-- New Rangers get a quiver with their bow; any class weapon tidies the hands.
select pg_temp.patch(p.oid::regprocedure,
  $a$insert into public.inventory (character_id, item_id, equipped) values (cid, public.class_weapon(cls), true);$a$,
  $b$insert into public.inventory (character_id, item_id, equipped) values (cid, public.class_weapon(cls), true);
  perform public.hands_tidy(cid, (select max(id) from public.inventory where character_id = cid and equip_slot in ('hand1','hand2')));
  if cls = 'ranger' then
    insert into public.inventory (character_id, item_id, equip_slot)
    select cid, 'arrows_rough', case when exists (select 1 from public.inventory where character_id = cid and equip_slot = 'hand2') then 'hand1' else 'hand2' end;
    perform public.hands_tidy(cid, (select max(id) from public.inventory where character_id = cid and equip_slot in ('hand1','hand2')));
  end if;$b$)
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'initiate_class';

-- ---------------------------------------------------------------------------
-- Shops
-- ---------------------------------------------------------------------------
create or replace function public.buy_item(p_item text, p_count int default 1) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.shop_stock; t public.item_templates; n int; total bigint;
begin
  select * into s from public.shop_stock where item_id = p_item;
  if s.item_id is null then raise exception 'Nobody here sells that'; end if;
  c := public.city_require('shop', s.npc);
  select * into t from public.item_templates where id = p_item;
  n := greatest(1, least(10, coalesce(p_count, 1)));
  total := s.price::bigint * n;
  if c.gold < total then raise exception '% costs % gold. You have %', t.name, total, c.gold; end if;
  if public.bag_used(c.id) + n > public.bag_capacity(c.id) then raise exception 'Your bag is full'; end if;
  update public.characters set gold = gold - total where id = c.id;
  insert into public.inventory (character_id, item_id, quality, rarity)
  select c.id, p_item, 'normal', t.rarity from generate_series(1, n);
  perform public.write_log(c.id, 'info', format('You bought %s%s for %s gold.',
    case when n > 1 then n || ' x ' else '' end, t.name, total));
  return n;
end $$;
revoke execute on function public.buy_item(text, int) from public, anon;
grant execute on function public.buy_item(text, int) to authenticated;

-- ---------------------------------------------------------------------------
-- Existing heroes: hands made valid, and every bow gets a starter quiver
-- ---------------------------------------------------------------------------
do $$
declare r record;
begin
  for r in select distinct i.character_id, max(i.id) filter (where t.wtype is not null) as keep
             from public.inventory i join public.item_templates t on t.id = i.item_id
            where i.equip_slot in ('hand1','hand2') group by i.character_id loop
    perform public.hands_tidy(r.character_id, r.keep);
  end loop;
  for r in select i.character_id, i.equip_slot from public.inventory i join public.item_templates t on t.id = i.item_id
            where t.wtype = 'bow' and i.equip_slot in ('hand1','hand2') loop
    update public.inventory set equip_slot = null
     where character_id = r.character_id and equip_slot = case r.equip_slot when 'hand1' then 'hand2' else 'hand1' end;
    insert into public.inventory (character_id, item_id, equip_slot)
    values (r.character_id, 'arrows_rough', case r.equip_slot when 'hand1' then 'hand2' else 'hand1' end);
  end loop;
end $$;

revoke execute on function public.hands_tidy(uuid, bigint), public.gear_req_error(uuid, public.item_templates),
  public.battle_use_arrows(), public.inventory_arrows() from public, anon, authenticated;
