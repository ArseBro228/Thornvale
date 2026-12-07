-- v0.2.2: the road to level 40.
-- Leveling is much slower, perk points come every 2 levels, six new places and 42
-- new monsters reach level 42, 28 new items, 18 new skills, and fights far below your
-- level give little XP. Every hero starts again from level 1 (Arsen's decision).

-- ---------------------------------------------------------------------------
-- Leveling
-- ---------------------------------------------------------------------------

-- XP to the next level. Level 1: 140, level 10: ~12,800, level 20: ~71,700, level 39: ~380,000.
-- About 13,000 same-level wins to reach 40.
create or replace function public.xp_to_next(lvl int) returns int
language sql immutable as $$ select round(40 * power(lvl, 2.5) + 100)::int $$;

-- Monsters far below you are not worth much; monsters above you are worth more.
--   3+ levels below: -15% per level past 2, down to 10%. Above: +8% per level, up to +40%.
create or replace function public.xp_gap(hero_lvl int, mon_lvl int) returns numeric
language sql immutable as $$
  select case when hero_lvl - mon_lvl > 2 then greatest(0.1, 1 - 0.15 * (hero_lvl - mon_lvl - 2))
              when mon_lvl > hero_lvl then least(1.4, 1 + 0.08 * (mon_lvl - hero_lvl))
              else 1 end
$$;

-- One perk point every 2 levels from level 5 (18 by level 40).
create or replace function public.perk_points_total(lvl int) returns int
language sql immutable as $$ select greatest(0, (lvl - 3) / 2) $$;

-- Max level 40
create or replace function public.give_xp(cid uuid, amount int) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; gained int := 0;
begin
  select * into c from public.characters where id = cid for update;
  c.xp := c.xp + amount;
  while c.level < 40 and c.xp >= public.xp_to_next(c.level) loop
    c.xp := c.xp - public.xp_to_next(c.level);
    c.level := c.level + 1;
    gained := gained + 1;
  end loop;
  if c.level >= 40 then c.xp := least(c.xp, public.xp_to_next(40)); end if;
  update public.characters
     set xp = c.xp, level = c.level, stat_points = stat_points + gained * 5
   where id = cid;
  if gained > 0 then
    update public.characters set hp = (select max_hp from public.char_stats(cid)), hp_updated_at = now()
     where id = cid;  -- full heal on level up
    perform public.write_log(cid, 'level', format('You reached level %s! +%s stat points.', c.level, gained * 5));
  end if;
  return gained;
end $$;

-- Perk tiers: tier 2 needs 2 points spent, tier 3 needs 4, the capstone needs 7.
create or replace function public.learn_perk(p_perk text)
returns void language plpgsql security definer set search_path = public as $$
declare c public.characters; p public.perks; spent int; in_tree int; cur int; need_lvl int; need_pts int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into p from public.perks where id = p_perk;
  if p.id is null then raise exception 'Unknown perk'; end if;
  if c.subclass is distinct from p.subclass_id then raise exception 'That perk is not on your path'; end if;
  select coalesce(sum(rank),0) into spent from public.character_perks where character_id = c.id;
  if spent >= public.perk_points_total(c.level) then raise exception 'No perk points left'; end if;
  select coalesce(rank,0) into cur from public.character_perks where character_id = c.id and perk_id = p.id;
  cur := coalesce(cur, 0);
  if cur >= p.max_rank then raise exception 'Already at max rank'; end if;
  need_lvl := case p.tier when 1 then 5 when 2 then 10 when 3 then 15 else 20 end;
  need_pts := case p.tier when 1 then 0 when 2 then 2 when 3 then 4 else 7 end;
  in_tree := spent;  -- every point is in the hero's single tree
  if c.level < need_lvl then raise exception 'Tier % needs level %', p.tier, need_lvl; end if;
  if in_tree < need_pts then raise exception 'Tier % needs % points spent in your tree', p.tier, need_pts; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  insert into public.character_perks (character_id, perk_id, rank) values (c.id, p.id, 1)
  on conflict (character_id, perk_id) do update set rank = character_perks.rank + 1;
end $$;

-- Rewards: XP depends on the level gap.
create or replace function public.battle_conclude(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare
  c public.characters; z public.zones; loot public.item_templates; levels int; rec public.monster_records;
  mult numeric := public.reward_mult(b.kind); inv_id bigint; inv public.inventory; w record;
begin
  if b.ended_at is not null then return b; end if;
  select * into c from public.characters where id = b.character_id;
  select z2.* into z from public.zones z2 join public.monsters m on m.zone_id = z2.id where m.id = b.monster_id;
  b.ended_at := now();
  update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null
   where id = c.id;

  if b.status = 'won' then
    b.xp := greatest(1, round((b.monster_level * 12 + 6) * mult * (1 + public.hn(b, 'xp_pct'))
                             * public.xp_gap(c.level, b.monster_level)));
    b.gold := round((b.monster_level * 3 + floor(random() * (b.monster_level * 3 + 4))) * mult
                    * (1 + public.hn(b, 'gold_pct')));
    perform public.set_hp(c.id, b.hero_hp);
    update public.characters set gold = gold + b.gold, kills = kills + 1 where id = c.id;
    if b.mode = 'manual' then
      perform public.write_log(c.id, 'win', format('You defeated %s%s (lv %s) in %s turns. +%s XP, +%s gold.',
        case when b.kind = 'boss' or b.monster_name like 'The %' then '' else 'a ' end,
        b.monster_name, b.monster_level, b.turn, b.xp, b.gold));
    end if;
    if b.kind = 'boss' then
      select t.* into loot from public.monster_loot ml join public.item_templates t on t.id = ml.item_id
       where ml.monster_id = b.monster_id order by random() limit 1;
    else
      select t.* into loot from public.zone_loot zl join public.item_templates t on t.id = zl.item_id
       where zl.zone_id = z.id
         and random() < least(0.9, zl.chance * (case when b.kind = 'aggressive' then 3 else 1 end)
                                   * (1 + public.hn(b, 'loot_pct')))
       order by random() limit 1;
    end if;
    if loot.id is not null and public.bag_used(c.id) >= public.bag_capacity(c.id) then
      perform public.write_log(c.id, 'info', format('Your bag is full, so you leave the %s behind.', loot.name));
      loot := null;
    end if;
    if loot.id is not null then
      b.loot_item := loot.id;
      inv_id := public.roll_item(c.id, loot.id);
      select * into inv from public.inventory where id = inv_id;
      perform public.write_log(c.id, 'loot', format('Loot: %s (%s%s).', public.inv_name(inv, loot),
        coalesce(inv.rarity, loot.rarity),
        case when jsonb_typeof(inv.bonus) = 'object' and inv.bonus <> '{}'::jsonb
             then format(', %s bonus', (select count(*) from jsonb_object_keys(inv.bonus))) else '' end));
      if coalesce(inv.rarity, loot.rarity) in ('rare','epic') and not inv.enchanted then
        perform public.system_chat(format('%s found %s (%s) in %s!', c.name, public.inv_name(inv, loot),
          coalesce(inv.rarity, loot.rarity), z.name));
      end if;
    end if;
    if b.kind = 'boss' then
      perform public.system_chat(format('%s defeated %s in %s!', c.name, b.monster_name, z.name));
    end if;
    levels := public.give_xp(c.id, b.xp);
    if levels > 0 and (c.level + levels) / 5 > c.level / 5 then
      perform public.system_chat(format('%s reached level %s!', c.name, (c.level + levels) / 5 * 5));
    end if;
  elsif b.status = 'lost' then
    b.gold := -(c.gold / 10);
    update public.characters set gold = gold + b.gold where id = c.id;
    perform public.set_hp(c.id, 0);
    perform public.write_log(c.id, 'loss', format('%s (lv %s) beat you. You crawl back to safety and drop %s gold.',
      public.mthe(b), b.monster_level, -b.gold));
  else
    perform public.set_hp(c.id, b.hero_hp);
    if b.mode = 'manual' then
      perform public.write_log(c.id, 'info', format('You and %s part ways.',
        case when b.kind = 'boss' or b.monster_name like 'The %' then b.monster_name else 'the ' || b.monster_name end));
    end if;
  end if;

  -- Wear: each equipped weapon and armor has a 10% chance to lose 1 durability per fight.
  for w in
    update public.inventory i set durability = durability - 1
      from public.item_templates t
     where t.id = i.item_id and i.character_id = c.id and i.equipped and i.durability > 0 and random() < 0.10
    returning i.durability, t.name
  loop
    if w.durability = 0 then
      perform public.write_log(c.id, 'loss', format('Your %s broke! It gives nothing until you repair it (Hero tab).', w.name));
    end if;
  end loop;

  insert into public.monster_records as r (character_id, monster_id, fights, kills, deaths, fled,
                                           dmg_dealt, dmg_taken, crits, best_hit, last_win_at)
  values (c.id, b.monster_id, 1, (b.status = 'won')::int, (b.status = 'lost')::int, (b.status = 'fled')::int,
          b.dmg_dealt, b.dmg_taken, b.crits, b.best_hit, case when b.status = 'won' then now() end)
  on conflict (character_id, monster_id) do update set
    fights = r.fights + 1, kills = r.kills + excluded.kills, deaths = r.deaths + excluded.deaths,
    fled = r.fled + excluded.fled, dmg_dealt = r.dmg_dealt + excluded.dmg_dealt,
    dmg_taken = r.dmg_taken + excluded.dmg_taken, crits = r.crits + excluded.crits,
    best_hit = greatest(r.best_hit, excluded.best_hit),
    last_win_at = coalesce(excluded.last_win_at, r.last_win_at)
  returning * into rec;
  if b.status = 'won' and b.kind = 'normal' and rec.kills = public.auto_unlock_kills() then
    perform public.write_log(c.id, 'level', format('Auto-combat unlocked against the %s.', b.monster_name));
  end if;

  perform public.battle_save(b);
  delete from public.battles where character_id = c.id and status <> 'active' and id not in
    (select id from public.battles where character_id = c.id order by id desc limit 30);
  return b;
end $$;

-- ---------------------------------------------------------------------------
-- Six new places, 42 monsters, 28 items
-- ---------------------------------------------------------------------------

insert into public.zones (id, name, description, min_level, hunt_seconds, sort) values
('ashen_steppe', 'The Ashen Steppe', 'A grey plain where the thorns burned and grew back blacker. The wind carries embers that never cool.', 20, 30, 9),
('hollowcrown', 'Hollowcrown Barrow', 'Burial mounds of the old kings. The crowns are still down there, and so are the kings.', 23, 32, 10),
('glasswater', 'Glasswater Mire', 'The water is clear as glass and shows you things that are not there yet.', 26, 34, 11),
('witherdeep', 'The Witherdeep', 'A ravine where nothing living has grown for a hundred years. Something grows there now.', 29, 36, 12),
('gallows_peak', 'Gallows Peak', 'The old justice of the valley was done here. The ropes still sway when there is no wind.', 32, 38, 13),
('briar_throne', 'The Briar Throne', 'The root of every thorn in the valley. It has a heart, and the heart has a will.', 36, 40, 14);

insert into public.monsters (id, zone_id, name, level, hp, atk, kind, heavy_every, flavor) values
('cinder_hound', 'ashen_steppe', 'Cinder Hound', 20, 1560, 92, 'normal', null, 'Its breath smells of the fire that made it.'),
('ash_wraith', 'ashen_steppe', 'Ash Wraith', 21, 1343, 118, 'normal', null, 'A shape in the smoke that keeps its shape a little too long.'),
('blackthorn_brute', 'ashen_steppe', 'Blackthorn Brute', 22, 2252, 89, 'normal', null, 'Twice a man''s height and none of a man''s mercy.'),
('ember_crow', 'ashen_steppe', 'Ember Crow', 23, 2121, 112, 'normal', null, 'A flock of them looks like a fire that learned to fly.'),
('steppe_reaver', 'ashen_steppe', 'Steppe Reaver', 24, 2059, 131, 'normal', null, 'Riders who chose the thorns over the valley. The thorns chose back.'),
('scorched_stalker', 'ashen_steppe', 'Scorched Stalker', 25, 2962, 152, 'aggressive', null, 'It hunts by the warmth of your blood. It is always hungry.'),
('the_charred_khan', 'ashen_steppe', 'The Charred Khan', 26, 8396, 161, 'boss', 3, 'He led a horde across the steppe. He still does, though the horde is ash.'),
('barrow_guard', 'hollowcrown', 'Barrow Guard', 23, 1929, 112, 'normal', null, 'Sworn to the king forever. Forever turned out to be literal.'),
('grave_moth', 'hollowcrown', 'Grave Moth', 24, 1647, 143, 'normal', null, 'Wings like old shrouds. Its dust makes you forget your name.'),
('crypt_crawler', 'hollowcrown', 'Crypt Crawler', 25, 2742, 108, 'normal', null, 'Too many legs, all of them quiet.'),
('bone_harper', 'hollowcrown', 'Bone Harper', 26, 2565, 134, 'normal', null, 'It plays a dirge on its own ribs. Listen too long and you dance.'),
('hollow_knight', 'hollowcrown', 'Hollow Knight', 27, 2475, 156, 'normal', null, 'Armor with nothing inside but a grudge.'),
('tomb_lurker', 'hollowcrown', 'Tomb Lurker', 28, 3538, 179, 'aggressive', null, 'It waits by open graves for whoever comes to rob them.'),
('the_barrow_king', 'hollowcrown', 'The Barrow King', 29, 9975, 189, 'boss', 3, 'He was buried with his crown, his sword and his hatred. He kept all three.'),
('mirror_eel', 'glasswater', 'Mirror Eel', 26, 2332, 134, 'normal', null, 'You see yourself in its skin, a moment before it bites.'),
('mire_hag', 'glasswater', 'Mire Hag', 27, 1980, 170, 'normal', null, 'She offers to tell your future. She is the future.'),
('glass_golem', 'glasswater', 'Glass Golem', 28, 3276, 127, 'normal', null, 'Beautiful, clear, and very, very sharp.'),
('drowned_seer', 'glasswater', 'Drowned Seer', 29, 3048, 157, 'normal', null, 'It saw its own death in the water and walked in anyway.'),
('glass_strangler', 'glasswater', 'Reed Strangler', 30, 2925, 182, 'normal', null, 'The reeds move against the wind. Then they move against you.'),
('shard_serpent', 'glasswater', 'Shard Serpent', 31, 4162, 209, 'aggressive', null, 'It sheds glass instead of skin, and the glass remembers how to cut.'),
('the_glass_widow', 'glasswater', 'The Glass Widow', 32, 11681, 219, 'boss', 3, 'She watches the whole mire through its water. Now she watches you.'),
('wither_beast', 'witherdeep', 'Wither Beast', 29, 2771, 157, 'normal', null, 'Thin as a fence post, strong as a cart horse.'),
('blight_spitter', 'witherdeep', 'Blight Spitter', 30, 2340, 199, 'normal', null, 'What it spits makes the ground sick for a year.'),
('dread_root', 'witherdeep', 'Dread Root', 31, 3854, 148, 'normal', null, 'A root that grew a mouth because it needed one.'),
('pale_weaver', 'witherdeep', 'Pale Weaver', 32, 3569, 183, 'normal', null, 'Its webs hold whole travellers, still breathing.'),
('husk_warden', 'witherdeep', 'Husk Warden', 33, 3411, 210, 'normal', null, 'The rangers who guarded the deep never came back. Their armor did.'),
('wither_drake', 'witherdeep', 'Wither Drake', 34, 4833, 240, 'aggressive', null, 'A drake with no fire left, only hunger.'),
('the_rot_sovereign', 'witherdeep', 'The Rot Sovereign', 35, 13514, 251, 'boss', 3, 'Everything in the deep belongs to it. Including whatever walks in.'),
('hanged_shade', 'gallows_peak', 'Hanged Shade', 32, 3245, 183, 'normal', null, 'It still has the rope. It would like you to have it.'),
('gibbet_crow', 'gallows_peak', 'Gibbet Crow', 33, 2728, 230, 'normal', null, 'Fat on the old justice, hungry for new.'),
('executioner', 'gallows_peak', 'Thorned Executioner', 34, 4475, 170, 'normal', null, 'A hood, an axe, and no memory of any other trade.'),
('storm_harpy', 'gallows_peak', 'Storm Harpy', 35, 4129, 209, 'normal', null, 'It rides the lightning that always hits the peak.'),
('gallows_golem', 'gallows_peak', 'Gallows Golem', 36, 3931, 240, 'normal', null, 'Built from the old gibbets. The ropes still hang from its arms.'),
('rope_fiend', 'gallows_peak', 'Rope Fiend', 37, 5552, 274, 'aggressive', null, 'It drops from above. You never think to look up.'),
('the_hanging_judge', 'gallows_peak', 'The Hanging Judge', 38, 15472, 285, 'boss', 3, 'He sentenced half the valley. He has not finished with the other half.'),
('thorn_herald', 'briar_throne', 'Thorn Herald', 36, 3931, 219, 'normal', null, 'It announces you to the throne. The throne is not pleased.'),
('briar_titan', 'briar_throne', 'Briar Titan', 37, 3290, 274, 'normal', null, 'A walking thicket the size of a mill.'),
('heartwood_sentinel', 'briar_throne', 'Heartwood Sentinel', 38, 5372, 202, 'normal', null, 'Older than the valley, and it remembers when the valley was a forest.'),
('crimson_dryad', 'briar_throne', 'Crimson Dryad', 39, 4936, 248, 'normal', null, 'The thorns gave her a body. She does not want to give it back.'),
('throne_wyrm', 'briar_throne', 'Throne Wyrm', 40, 4680, 283, 'normal', null, 'It coils around the throne''s roots and feeds them.'),
('rootborn_horror', 'briar_throne', 'Rootborn Horror', 41, 6584, 321, 'aggressive', null, 'Born under the throne, where light has never been.'),
('the_thornfather', 'briar_throne', 'The Thornfather', 42, 18280, 334, 'boss', 3, 'The first seed. The last king. Everything that ever pricked you came from him.');

insert into public.item_templates (id, name, slot, rarity, min_level, atk, def, str, agi, intellect, vit, value, speed, flavor) values
('sword_22', 'Ashforged Blade', 'weapon', 'rare', 22, 57, 0, 4, 0, 0, 2, 436, 0, null),
('wand_22', 'Cinderglass Wand', 'weapon', 'rare', 22, 26, 0, 0, 0, 7, 2, 436, 0, null),
('bow_22', 'Emberwood Longbow', 'weapon', 'rare', 22, 35, 0, 0, 5, 0, 0, 436, 0.21, null),
('plate_22', 'Ashplate Hauberk', 'armor', 'rare', 22, 0, 35, 2, 0, 0, 4, 436, 0, null),
('leather_22', 'Smokeweave Jerkin', 'armor', 'rare', 22, 0, 20, 0, 3, 2, 2, 436, 0, null),
('ring_22', 'Ring of Embers', 'trinket', 'rare', 22, 0, 0, 3, 3, 3, 0, 436, 0, null),
('charm_22', 'Steppe Fetish', 'trinket', 'rare', 22, 0, 3, 0, 0, 2, 5, 436, 0, null),
('sword_28', 'Barrowking''s Sword', 'weapon', 'rare', 28, 73, 0, 5, 0, 0, 3, 706, 0, null),
('wand_28', 'Seer''s Glass Rod', 'weapon', 'rare', 28, 34, 0, 0, 0, 9, 2, 706, 0, null),
('bow_28', 'Gravewood Bow', 'weapon', 'rare', 28, 45, 0, 0, 7, 0, 0, 706, 0.24, null),
('plate_28', 'Hollow Knight''s Plate', 'armor', 'rare', 28, 0, 45, 3, 0, 0, 5, 706, 0, null),
('leather_28', 'Mirehide Coat', 'armor', 'rare', 28, 0, 25, 0, 4, 3, 3, 706, 0, null),
('ring_28', 'Drowned Signet', 'trinket', 'rare', 28, 0, 0, 4, 4, 4, 0, 706, 0, null),
('charm_28', 'Bone Harp Charm', 'trinket', 'rare', 28, 0, 4, 0, 0, 3, 7, 706, 0, null),
('sword_34', 'Witherfang Greatsword', 'weapon', 'epic', 34, 88, 0, 6, 0, 0, 4, 1665, 0, null),
('wand_34', 'Rotheart Staff', 'weapon', 'epic', 34, 41, 0, 0, 0, 11, 3, 1665, 0, null),
('bow_34', 'Paleweb Recurve', 'weapon', 'epic', 34, 54, 0, 0, 8, 0, 0, 1665, 0.27, null),
('plate_34', 'Husk Warden Mail', 'armor', 'epic', 34, 0, 54, 4, 0, 0, 6, 1665, 0, null),
('leather_34', 'Stormfeather Mantle', 'armor', 'epic', 34, 0, 31, 0, 5, 4, 4, 1665, 0, null),
('ring_34', 'Gallows Ring', 'trinket', 'epic', 34, 0, 0, 5, 5, 5, 0, 1665, 0, null),
('charm_34', 'Judge''s Seal', 'trinket', 'epic', 34, 0, 5, 0, 0, 4, 8, 1665, 0, null),
('sword_40', 'Thornfather''s Edge', 'weapon', 'epic', 40, 104, 0, 8, 0, 0, 5, 2304, 0, null),
('wand_40', 'Heartwood Scepter', 'weapon', 'epic', 40, 48, 0, 0, 0, 13, 4, 2304, 0, null),
('bow_40', 'Briarthrone Warbow', 'weapon', 'epic', 40, 64, 0, 0, 10, 0, 0, 2304, 0.3, null),
('plate_40', 'Throne-root Aegis', 'armor', 'epic', 40, 0, 64, 5, 0, 0, 8, 2304, 0, null),
('leather_40', 'Crimson Dryad''s Shroud', 'armor', 'epic', 40, 0, 36, 0, 6, 5, 5, 2304, 0, null),
('ring_40', 'First Seed', 'trinket', 'epic', 40, 0, 0, 6, 6, 6, 0, 2304, 0, null),
('charm_40', 'Crown of Thorns', 'trinket', 'epic', 40, 0, 6, 0, 0, 5, 10, 2304, 0, null);

insert into public.zone_loot (zone_id, item_id, chance) values
('ashen_steppe', 'sword_22', 0.035),
('ashen_steppe', 'wand_22', 0.035),
('ashen_steppe', 'bow_22', 0.035),
('ashen_steppe', 'plate_22', 0.035),
('ashen_steppe', 'leather_22', 0.035),
('ashen_steppe', 'ring_22', 0.035),
('ashen_steppe', 'charm_22', 0.035),
('hollowcrown', 'sword_22', 0.035),
('hollowcrown', 'wand_22', 0.035),
('hollowcrown', 'bow_22', 0.035),
('hollowcrown', 'plate_22', 0.035),
('hollowcrown', 'leather_22', 0.035),
('hollowcrown', 'ring_22', 0.035),
('hollowcrown', 'charm_22', 0.035),
('glasswater', 'sword_28', 0.035),
('glasswater', 'wand_28', 0.035),
('glasswater', 'bow_28', 0.035),
('glasswater', 'plate_28', 0.035),
('glasswater', 'leather_28', 0.035),
('glasswater', 'ring_28', 0.035),
('glasswater', 'charm_28', 0.035),
('witherdeep', 'sword_28', 0.035),
('witherdeep', 'wand_28', 0.035),
('witherdeep', 'bow_28', 0.035),
('witherdeep', 'plate_28', 0.035),
('witherdeep', 'leather_28', 0.035),
('witherdeep', 'ring_28', 0.035),
('witherdeep', 'charm_28', 0.035),
('witherdeep', 'sword_34', 0.02),
('witherdeep', 'wand_34', 0.02),
('witherdeep', 'bow_34', 0.02),
('witherdeep', 'plate_34', 0.02),
('witherdeep', 'leather_34', 0.02),
('witherdeep', 'ring_34', 0.02),
('witherdeep', 'charm_34', 0.02),
('gallows_peak', 'sword_34', 0.02),
('gallows_peak', 'wand_34', 0.02),
('gallows_peak', 'bow_34', 0.02),
('gallows_peak', 'plate_34', 0.02),
('gallows_peak', 'leather_34', 0.02),
('gallows_peak', 'ring_34', 0.02),
('gallows_peak', 'charm_34', 0.02),
('briar_throne', 'sword_40', 0.02),
('briar_throne', 'wand_40', 0.02),
('briar_throne', 'bow_40', 0.02),
('briar_throne', 'plate_40', 0.02),
('briar_throne', 'leather_40', 0.02),
('briar_throne', 'ring_40', 0.02),
('briar_throne', 'charm_40', 0.02);

insert into public.monster_loot (monster_id, item_id) values
('the_charred_khan', 'sword_22'),
('the_charred_khan', 'wand_22'),
('the_charred_khan', 'bow_22'),
('the_charred_khan', 'plate_22'),
('the_charred_khan', 'leather_22'),
('the_charred_khan', 'ring_22'),
('the_charred_khan', 'charm_22'),
('the_charred_khan', 'ancient_tome'),
('the_barrow_king', 'sword_28'),
('the_barrow_king', 'wand_28'),
('the_barrow_king', 'bow_28'),
('the_barrow_king', 'plate_28'),
('the_barrow_king', 'leather_28'),
('the_barrow_king', 'ring_28'),
('the_barrow_king', 'charm_28'),
('the_barrow_king', 'ancient_tome'),
('the_glass_widow', 'sword_28'),
('the_glass_widow', 'wand_28'),
('the_glass_widow', 'bow_28'),
('the_glass_widow', 'plate_28'),
('the_glass_widow', 'leather_28'),
('the_glass_widow', 'ring_28'),
('the_glass_widow', 'charm_28'),
('the_glass_widow', 'ancient_tome'),
('the_rot_sovereign', 'sword_34'),
('the_rot_sovereign', 'wand_34'),
('the_rot_sovereign', 'bow_34'),
('the_rot_sovereign', 'plate_34'),
('the_rot_sovereign', 'leather_34'),
('the_rot_sovereign', 'ring_34'),
('the_rot_sovereign', 'charm_34'),
('the_rot_sovereign', 'ancient_tome'),
('the_hanging_judge', 'sword_34'),
('the_hanging_judge', 'wand_34'),
('the_hanging_judge', 'bow_34'),
('the_hanging_judge', 'plate_34'),
('the_hanging_judge', 'leather_34'),
('the_hanging_judge', 'ring_34'),
('the_hanging_judge', 'charm_34'),
('the_hanging_judge', 'ancient_tome'),
('the_thornfather', 'sword_40'),
('the_thornfather', 'wand_40'),
('the_thornfather', 'bow_40'),
('the_thornfather', 'plate_40'),
('the_thornfather', 'leather_40'),
('the_thornfather', 'ring_40'),
('the_thornfather', 'charm_40'),
('the_thornfather', 'ancient_tome');


-- ---------------------------------------------------------------------------
-- Every monster gets much stronger (Arsen: "make the enemies much stronger").
-- ---------------------------------------------------------------------------

-- The old places (levels 1-21) get the biggest boost; the new ones were built tough already.
update public.monsters set
  hp  = round(hp  * case when zone_id in ('ashen_steppe','hollowcrown','glasswater','witherdeep','gallows_peak','briar_throne')
                         then case when kind = 'boss' then 1.3 else 1.35 end
                         else case when kind = 'boss' then 1.6 else 1.7 end end),
  atk = round(atk * case when zone_id in ('ashen_steppe','hollowcrown','glasswater','witherdeep','gallows_peak','briar_throne')
                         then 1.15
                         else case when kind = 'boss' then 1.3 else 1.5 end end);

-- Wardens are the wall: +6 max HP per level on top of the usual (they fell behind at high levels).
create or replace function public.char_stats(cid uuid)
returns table (str int, agi int, intellect int, vit int, atk int, def int,
               max_hp int, crit numeric, dodge numeric, speed numeric, double numeric,
               gear_lifesteal numeric)
language plpgsql stable security definer set search_path = public as $$
declare
  c public.characters;
  g record;
  primary_stat int;
begin
  select * into c from public.characters where id = cid;
  -- Broken gear (durability 0) gives nothing.
  select coalesce(sum(round(t.atk * i.quality_mult) + coalesce((i.bonus->>'atk')::int, 0)), 0) atk,
         coalesce(sum(round(t.def * i.quality_mult) + coalesce((i.bonus->>'def')::int, 0)), 0) def,
         coalesce(sum(round(t.str * i.quality_mult) + coalesce((i.bonus->>'str')::int, 0)), 0) str,
         coalesce(sum(round(t.agi * i.quality_mult) + coalesce((i.bonus->>'agi')::int, 0)), 0) agi,
         coalesce(sum(round(t.intellect * i.quality_mult) + coalesce((i.bonus->>'intellect')::int, 0)), 0) intellect,
         coalesce(sum(round(t.vit * i.quality_mult) + coalesce((i.bonus->>'vit')::int, 0)), 0) vit,
         coalesce(sum(t.speed + coalesce((i.bonus->>'speed')::numeric, 0)), 0) speed,
         coalesce(sum(coalesce((i.bonus->>'hp_pct')::numeric, 0)), 0) hp_pct,
         coalesce(sum(coalesce((i.bonus->>'crit')::numeric, 0)), 0) crit,
         coalesce(sum(coalesce((i.bonus->>'dodge')::numeric, 0)), 0) dodge,
         coalesce(sum(coalesce((i.bonus->>'double')::numeric, 0)), 0) dbl,
         coalesce(sum(coalesce((i.bonus->>'lifesteal')::numeric, 0)), 0) lifesteal
    into g
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0;

  str := c.str + g.str; agi := c.agi + g.agi;
  intellect := c.intellect + g.intellect; vit := c.vit + g.vit;
  primary_stat := case c.class when 'warden' then str when 'arcanist' then intellect else agi end;

  atk := g.atk + primary_stat * 2 + c.level
         + case c.class when 'arcanist' then (intellect * 0.4)::int else 0 end;
  def := g.def + vit / 2 + case c.class when 'warden' then str / 3 else 0 end;
  max_hp := 40 + vit * 8 + c.level * 5 + case c.class when 'warden' then 20 + c.level * 6 else 0 end;
  crit := 0.03 + agi * 0.005 + case c.class when 'ranger' then 0.05 else 0 end + g.crit;
  dodge := agi * 0.003 + g.dodge;

  atk    := round(atk    * (1 + public.perk_bonus(cid, 'atk_pct')));
  def    := round(def    * (1 + public.perk_bonus(cid, 'def_pct')));
  max_hp := round(max_hp * (1 + public.perk_bonus(cid, 'hp_pct') + g.hp_pct));
  crit   := least(0.50, crit  + public.perk_bonus(cid, 'crit'));
  dodge  := least(0.35, dodge + public.perk_bonus(cid, 'dodge'));
  speed  := least(3.0, round(1 + agi * 0.02 + g.speed
                       + least(0.50, public.perk_bonus(cid, 'double_strike')), 2));
  -- Chance that a basic attack lands twice: 2% + 0.25% per Agility + gear, max 35%.
  double := least(0.35, round(0.02 + agi * 0.0025 + g.dbl, 4));
  gear_lifesteal := g.lifesteal;
  return next;
end $$;

-- ---------------------------------------------------------------------------
-- New skills: late universal skills, path capstones (lv 32) and class capstones (lv 38)
-- ---------------------------------------------------------------------------

insert into public.skills (id, scope, class, subclass, name, description, min_level, cooldown, sort, kind, mana, tome,
                           mult, hits, crit, stun, heal_pct, mana_pct, weak_pct, weak_turns, exec_below, exec_mult,
                           dot_pct, dot_turns, guard, drain_pct, shield_pct) values
('whirlwind',   'universal', null, null, 'Whirlwind', 'Five spinning cuts of 50% damage.', 22, 6, 17, 'physical', 35, false,
  0.5, 5, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('meditation',  'universal', null, null, 'Meditation', 'Recover 15% of your max HP and 30% of your mana. Costs no mana.', 24, 8, 18, 'support', 0, false,
  0, 1, false, false, 0.15, 0.3, 0, 0, 0, 0, 0, 0, false, 0, 0),
('sunder',      'universal', null, null, 'Sunder', 'Hit for 130% damage; it deals 25% less damage for 4 turns.', 26, 5, 19, 'physical', 28, false,
  1.3, 1, false, false, 0, 0, 0.25, 4, 0, 0, 0, 0, false, 0, 0),
('vampiric_strike','universal', null, null, 'Vampiric Strike', 'Hit for 180% damage and drain 50% of it as HP.', 30, 6, 20, 'physical', 40, true,
  1.8, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.5, 0),
('stoneskin',   'universal', null, null, 'Stoneskin', 'A shield that absorbs damage equal to 45% of your max HP.', 34, 8, 21, 'support', 35, false,
  0, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.45),
('doom',        'universal', null, null, 'Doom', 'A curse: 120% magic damage every turn for 5 turns.', 38, 9, 22, 'magic', 50, true,
  0, 1, false, false, 0, 0, 0, 0, 0, 0, 1.2, 5, false, 0, 0),
('last_bastion','subclass', null, 'bulwark', 'Last Bastion', 'Defend, recover 20% of your max HP and raise a shield worth 80%.', 32, 9, 22, 'support', 55, true,
  0, 1, false, false, 0.2, 0, 0, 0, 0, 0, 0, 0, true, 0, 0.8),
('crown_of_thorns','subclass', null, 'thornguard', 'Crown of Thorns', 'Three lashes of 90% damage that drain 40% as HP, and a shield worth 25%.', 32, 8, 22, 'physical', 50, true,
  0.9, 3, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0.4, 0.25),
('warlords_fury','subclass', null, 'warbringer', 'Warlord''s Fury', 'Four furious blows of 110% damage.', 32, 8, 22, 'physical', 55, true,
  1.1, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('meteor',      'subclass', null, 'emberwright', 'Meteor', 'Call down a meteor for 450% magic damage.', 32, 8, 22, 'magic', 65, true,
  4.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('soul_harvest','subclass', null, 'hexweaver', 'Soul Harvest', 'Hit for 250% magic damage and drain all of it as HP.', 32, 9, 22, 'magic', 60, true,
  2.5, 1, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 1.0, 0),
('ancient_wrath','subclass', null, 'rootcaller', 'Ancient Wrath', 'The old wood strikes three times for 120% magic damage and holds it fast.', 32, 8, 22, 'magic', 60, true,
  1.2, 3, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('heartseeker', 'subclass', null, 'sharpshooter', 'Heartseeker', 'A critical shot of 300%, or 600% if it is below 50% HP.', 32, 9, 22, 'physical', 60, true,
  3.0, 1, true, false, 0, 0, 0, 0, 0.5, 6.0, 0, 0, false, 0, 0),
('death_lotus', 'subclass', null, 'shadowstalker', 'Death Lotus', 'Eight blinding cuts of 45% damage, then a shield worth 20%.', 32, 8, 22, 'physical', 55, true,
  0.45, 8, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.2),
('alphas_call', 'subclass', null, 'beastmaster', 'Alpha''s Call', 'The whole pack attacks: five bites of 90%; it deals 40% less damage for 3 turns.', 32, 9, 22, 'physical', 60, true,
  0.9, 5, false, false, 0, 0, 0.4, 3, 0, 0, 0, 0, false, 0, 0),
('titans_grip', 'class', 'warden', null, 'Titan''s Grip', 'Hit for 300% damage, stun, and raise a shield worth 30%.', 38, 9, 7, 'physical', 65, true,
  3.0, 1, false, true, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0.3),
('cataclysm',   'class', 'arcanist', null, 'Cataclysm', 'Four waves of 150% magic damage.', 38, 9, 7, 'magic', 80, true,
  1.5, 4, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0),
('storm_of_arrows','class', 'ranger', null, 'Storm of Arrows', 'Eight arrows of 60% damage. Each can crit.', 38, 9, 7, 'physical', 70, false,
  0.6, 8, false, false, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0);
update public.skills set unlock_gold = public.skill_cost(min_level) where unlock_gold = 0 and min_level > 1;

-- ---------------------------------------------------------------------------
-- Paths into the new places
-- ---------------------------------------------------------------------------

insert into public.zone_paths (a, b, seconds) values
('heart_of_briars', 'ashen_steppe', 150),
('ashen_steppe', 'hollowcrown', 150),
('ashen_steppe', 'glasswater', 180),
('hollowcrown', 'glasswater', 150),
('glasswater', 'witherdeep', 180),
('hollowcrown', 'witherdeep', 210),
('witherdeep', 'gallows_peak', 180),
('gallows_peak', 'briar_throne', 240);


-- ---------------------------------------------------------------------------
-- Everyone starts again at level 1 (names, accounts and admin rights stay)
-- ---------------------------------------------------------------------------

delete from public.battles;
delete from public.monster_records;
delete from public.character_perks;
delete from public.character_skills;
delete from public.inventory;
delete from public.adventure_log;

update public.characters c set
  level = 1, xp = 0, gold = 10, stat_points = 0, subclass = null, kills = 0,
  str = s.v[1], agi = s.v[2], intellect = s.v[3], vit = s.v[4],
  action = null, action_zone = null, action_ends_at = null, action_started_at = null,
  auto_monster = null, last_boss_hit = null,
  location = 'mossy_hollow', discovered = '{mossy_hollow}', hp_updated_at = now()
from (values ('warden', array[7,3,2,7]), ('arcanist', array[2,4,8,4]), ('ranger', array[3,8,2,5])) as s(cls, v)
where s.cls = c.class;

insert into public.inventory (character_id, item_id, equipped)
select id, case class when 'warden' then 'rusty_sword' when 'arcanist' then 'ash_wand' else 'hunting_bow' end, true
  from public.characters;
insert into public.character_skills (character_id, skill_id, equipped)
select c.id, s.id, true from public.characters c
  join public.skills s on s.scope = 'class' and s.class = c.class and s.min_level = 1;
update public.characters c set hp = (select max_hp from public.char_stats(c.id));
insert into public.adventure_log (character_id, kind, body)
select id, 'info', 'The thorns have grown deeper. You wake in Mossy Hollow with nothing but your name and your old weapon. The road to level 40 starts again.'
  from public.characters;
select public.system_chat('The valley has changed. Every hero starts again at level 1. The road now runs to level 40.');

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function public.give_xp(uuid, int), public.battle_conclude(public.battles), public.char_stats(uuid)
  from public, anon, authenticated;
revoke execute on function public.learn_perk(text) from public, anon;
grant execute on function public.learn_perk(text) to authenticated;
