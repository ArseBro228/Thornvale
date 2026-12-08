-- v0.3.1: the belt is real gear.
--   * New equipment slot "belt". Belts are items like any other: they drop as loot with a rolled
--     quality and rarity, sell, go to auction, and the Smith upgrades them +1..+5.
--   * A belt decides how many consumables you can use in one fight (uses) and how many of each
--     consumable you can carry in your pouch (carry). Better, rarer and upgraded belts give more.
--       uses  = belt uses + 1 per 2 upgrade levels + 1 if legendary or mythical (max 99)
--       carry = belt carry x quality/rarity/upgrade multiplier + 4 per upgrade level (max 9999)
--     With no belt: 1 use per fight, carry 20 of each.
--   * Every hero gets a Worn Belt (3 uses, carry 30), equipped, so nobody loses the old 3 per fight.
--   * Nothing already in a pouch is taken away: the carry limit only stops new purchases and
--     rewards from going over it. Admins are not limited (test items).
--
-- What sits on the belt (character_belt.consumable_id) and the Belt button in fights are unchanged.
-- No battle_* function is redefined: only the battles insert trigger reads the new uses.

-- ---------------------------------------------------------------------------
-- 1. Belt items
-- ---------------------------------------------------------------------------

alter table public.item_templates drop constraint item_templates_slot_check;
alter table public.item_templates add constraint item_templates_slot_check
  check (slot in ('weapon','armor','trinket','backpack','tome','belt'));
alter table public.item_templates add column belt_uses int not null default 0;   -- consumables per fight
alter table public.item_templates add column belt_carry int not null default 0;  -- pouch size per consumable

insert into public.item_templates (id, name, slot, rarity, min_level, value, belt_uses, belt_carry, flavor) values
('worn_belt',            'Worn Belt',             'belt', 'common',    1,  5,  3, 30,  'Two notches past where it started. It has seen worse wounds than yours.'),
('leather_belt',         'Leather Belt',          'belt', 'common',    3,  12, 3, 45,  'Good cowhide and a brass buckle. Nothing fancy, nothing missing.'),
('herbalists_sash',      'Herbalist''s Sash',     'belt', 'uncommon',  6,  30, 4, 40,  'Little loops for little bottles. Old Mag would approve.'),
('field_medics_belt',    'Field Medic''s Belt',   'belt', 'uncommon',  10, 60, 4, 60,  'Worn by the Watch surgeons. The stains never quite came out.'),
('bandolier',            'Bandolier',             'belt', 'rare',      14, 120, 5, 70, 'Crossed over the chest so a hand always finds a bottle.'),
('wardens_girdle',       'Warden''s Girdle',      'belt', 'rare',      20, 220, 5, 90, 'Thick enough to turn a knife. Deep enough to hold a week of salves.'),
('alchemists_bandolier', 'Alchemist''s Bandolier','belt', 'epic',      26, 400, 6, 120,'Every vial in its own padded sleeve. Nothing rattles, nothing breaks.'),
('briarwoven_girdle',    'Briarwoven Girdle',     'belt', 'epic',      32, 650, 6, 150,'Woven from tamed thorns. They hold your potions the way roots hold the earth.'),
('kings_baldric',        'King''s Baldric',       'belt', 'legendary', 36, 1000, 7, 200,'Taken from the barrow of a king who planned to fight on after death.');

insert into public.zone_loot (zone_id, item_id, chance) values
('mossy_hollow',    'leather_belt',         0.02),
('whisperwood',     'leather_belt',         0.02),
('old_mill_road',   'herbalists_sash',      0.02),
('weeping_fen',     'herbalists_sash',      0.02),
('sunken_quarry',   'field_medics_belt',    0.018),
('drowned_chapel',  'field_medics_belt',    0.018),
('thornspire',      'bandolier',            0.016),
('heart_of_briars', 'bandolier',            0.016),
('ashen_steppe',    'wardens_girdle',       0.015),
('hollowcrown',     'wardens_girdle',       0.015),
('glasswater',      'alchemists_bandolier', 0.012),
('witherdeep',      'alchemists_bandolier', 0.012),
('gallows_peak',    'briarwoven_girdle',    0.01),
('briar_throne',    'briarwoven_girdle',    0.01),
('briar_throne',    'kings_baldric',        0.003);

-- ---------------------------------------------------------------------------
-- 2. What the worn belt gives
-- ---------------------------------------------------------------------------

create or replace function public.belt_stats(cid uuid, out uses int, out carry int)
language plpgsql stable security definer set search_path = public as $$
declare i public.inventory; t public.item_templates;
begin
  select inv.* into i from public.inventory inv join public.item_templates it on it.id = inv.item_id
   where inv.character_id = cid and inv.equipped and it.slot = 'belt' order by inv.id limit 1;
  if i.id is null then
    uses := 1; carry := 20;
    return;
  end if;
  select * into t from public.item_templates where id = i.item_id;
  uses := least(99, t.belt_uses + coalesce(i.upgrade, 0) / 2
                 + case when public.rarity_rank(coalesce(i.rarity, t.rarity)) >= public.rarity_rank('legendary') then 1 else 0 end)::int;
  carry := least(9999::numeric, round(t.belt_carry * least(i.quality_mult, 1000)) + 4 * coalesce(i.upgrade, 0))::int;
  uses := greatest(uses, 1);
  carry := greatest(carry, 1);
end $$;

-- Kept for old callers; the real limit is per hero now (belt_stats).
create or replace function public.belt_per_fight() returns int language sql immutable as $$ select 3 $$;
-- Absolute ceiling for one purchase / reward; the per-hero carry limit is enforced by a trigger.
create or replace function public.pouch_max() returns int language sql immutable as $$ select 9999 $$;

-- The pouch never grows past what the belt can carry (what you already have is kept).
create or replace function public.pouch_clamp() returns trigger
language plpgsql security definer set search_path = public as $$
declare cap int; was int;
begin
  was := case when tg_op = 'UPDATE' then old.qty else 0 end;
  if new.qty <= was then return new; end if;
  if exists (select 1 from public.characters ch join public.admins a on a.user_id = ch.user_id
              where ch.id = new.character_id) then
    return new;
  end if;
  select carry into cap from public.belt_stats(new.character_id);
  new.qty := least(new.qty, greatest(was, cap));
  return new;
end $$;
drop trigger if exists pouch_clamp on public.character_consumables;
create trigger pouch_clamp before insert or update of qty on public.character_consumables
  for each row execute function public.pouch_clamp();

-- ---------------------------------------------------------------------------
-- 3. Starter belt for every hero (new and existing)
-- ---------------------------------------------------------------------------

create or replace function public.starter_belt_item() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.inventory (character_id, item_id, equipped) values (new.id, 'worn_belt', true);
  return new;
end $$;
create trigger starter_belt_item after insert on public.characters
  for each row execute function public.starter_belt_item();

insert into public.inventory (character_id, item_id, equipped)
  select c.id, 'worn_belt', true from public.characters c
   where not exists (select 1 from public.inventory i join public.item_templates t on t.id = i.item_id
                      where i.character_id = c.id and t.slot = 'belt' and i.equipped);

-- ---------------------------------------------------------------------------
-- 4. Fights take the per-fight uses from the belt
-- ---------------------------------------------------------------------------

create or replace function public.battle_belt_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare k public.consumables; q int; u int;
begin
  select cs.* into k from public.character_belt b join public.consumables cs on cs.id = b.consumable_id
   where b.character_id = new.character_id;
  if k.id is null then
    new.bandages := 0;
    return new;
  end if;
  select uses into u from public.belt_stats(new.character_id);
  select coalesce(qty, 0) into q from public.character_consumables
   where character_id = new.character_id and consumable_id = k.id;
  new.bandages := least(u, coalesce(q, 0));
  new.hero := coalesce(new.hero, '{}'::jsonb) || jsonb_build_object(
    'belt_id', k.id, 'belt_name', k.name, 'belt_heal', k.heal_pct, 'belt_mana', k.mana_pct, 'belt_uses', u);
  return new;
end $$;

-- ---------------------------------------------------------------------------
-- 5. Apothecary: the limit is your belt's carry
-- ---------------------------------------------------------------------------

create or replace function public.buy_consumable(p_id text, p_qty int) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; k public.consumables; have int; cost bigint; cap int; adm boolean;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  select * into k from public.consumables where id = p_id;
  if k.id is null then raise exception 'Unknown item'; end if;
  if c.level < k.min_level then raise exception 'You need level % for that', k.min_level; end if;
  adm := exists (select 1 from public.admins a where a.user_id = c.user_id);
  select carry into cap from public.belt_stats(c.id);
  if adm then cap := public.pouch_max(); end if;
  if p_qty is null or p_qty < 1 or p_qty > public.pouch_max() then raise exception 'Pick an amount'; end if;
  select coalesce(qty, 0) into have from public.character_consumables where character_id = c.id and consumable_id = k.id;
  if coalesce(have, 0) + p_qty > cap then
    raise exception 'Your belt carries at most % of each (you have %). A better belt carries more', cap, coalesce(have, 0);
  end if;
  cost := k.price::bigint * p_qty;
  if c.gold < cost then raise exception 'That costs % gold', cost; end if;
  update public.characters set gold = gold - cost where id = c.id;
  insert into public.character_consumables (character_id, consumable_id, qty) values (c.id, k.id, p_qty)
    on conflict (character_id, consumable_id) do update set qty = character_consumables.qty + p_qty;
  insert into public.character_belt (character_id, consumable_id) values (c.id, k.id)
    on conflict (character_id) do update set consumable_id = coalesce(character_belt.consumable_id, excluded.consumable_id);
  perform public.write_log(c.id, 'info', format('Bought %s %s for %s gold.', p_qty, k.name, cost));
end $$;

-- ---------------------------------------------------------------------------
-- 6. City state: per-hero belt numbers (same as 0016 otherwise)
-- ---------------------------------------------------------------------------

create or replace function public.get_city_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; bs record;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into bs from public.belt_stats(c.id);
  return json_build_object(
    'belt', (select consumable_id from public.character_belt where character_id = c.id),
    'belt_per_fight', bs.uses,
    'pouch_max', case when exists (select 1 from public.admins a where a.user_id = c.user_id)
                      then public.pouch_max() else bs.carry end,
    'belt_item', (select public.inv_name(i, t) from public.inventory i join public.item_templates t on t.id = i.item_id
                   where i.character_id = c.id and i.equipped and t.slot = 'belt' order by i.id limit 1),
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

revoke execute on function public.pouch_clamp(), public.starter_belt_item(), public.belt_stats(uuid)
  from public, anon, authenticated;
