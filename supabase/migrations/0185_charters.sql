-- v0.25.3 "Specialist Charters" (stage 2 of Arsen's profession specialist design of 2026-12-15).
-- Re-runnable. Needs 0184 (the Royal Court, Royal Reputation and the charter relics).
--
-- * Every gathering and crafting profession (13: Smithing, Woodworking, Leatherworking, Tailoring, Alchemy,
--   Gemcutting, Enchanting, Cooking, Mining, Woodcutting, Herbalism, Skinning, Fishing) gets a Specialist Charter:
--   a tree of 12 perks in three branches (Mastery, Guild service, Workshop) and two capstones, of which you hold one.
-- * A charter is unlocked at the Royal Court of your side: profession level 50, 200,000 gold for the first charter and
--   400,000 more for each further one (200k, 600k, 1M, 1.4M...), 1,500 Royal Reputation per charter you would then
--   hold (1,500, 3,000...), and the Master's Trial: gear crafters hand in one exceptional (superior or better) piece of
--   tier 7+ of their profession that they made themselves, the others bring tier 7+ materials of their profession.
-- * Perks have 10 ranks and are raised at that profession's Master. Rank r needs profession level 45 + 5r, gold
--   (1,000 at rank 1 up to about 52,000 at rank 10), charter relics (Guild Cipher for ranks 1-3, Master's Seal 4-7,
--   Founders' Codex 8-10) and 5r materials of the profession of tier 6 to 10. Each perk needs the one before it in
--   its branch at rank 1 or more.
-- * Capstone: profession level 80, 150,000 gold, 1,000 Royal Reputation, 3 Founders' Codex; swapping to the other
--   capstone later costs 50,000 gold at the Master.
-- * This patch gives the Mastery and Workshop branches and the craft capstones their effects. The Guild service branch
--   and the guild capstones are shown but arrive with the guild update (stage 3).
-- * Crafted pieces now carry the maker's name (inventory.maker_id / maker).
--
-- Effects ride on train_bonus(), which already feeds the Profession Masters' lessons into crafting and gathering,
-- so every place that reads a lesson also reads the charter. All numbers are first guesses to tune.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Charters and their perks (content)
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.charters (
  prof     text primary key references public.proficiencies(id) on delete cascade,
  title    text not null,                 -- the specialist you become
  kind     text not null check (kind in ('craft', 'gather')),
  mat_kind text not null,                 -- resources.kind used for ranks (and the Trial of non-gear professions)
  trial    text not null check (trial in ('item', 'mat')),
  trial_n  int  not null default 1,
  sort     int  not null default 0
);
alter table public.charters enable row level security;
drop policy if exists charters_read on public.charters;
create policy charters_read on public.charters for select using (true);
grant select on public.charters to anon, authenticated;

insert into public.charters (prof, title, kind, mat_kind, trial, trial_n, sort) values
  ('smithing',       'Siege Armourer',      'craft',  'ingot',   'item', 1,    1),
  ('woodworking',    'Siege Engineer',      'craft',  'plank',   'item', 1,    2),
  ('leatherworking', 'Outrider',            'craft',  'leather', 'item', 1,    3),
  ('tailoring',      'Banner-maker',        'craft',  'herb',    'item', 1,    4),
  ('alchemy',        'Siege Alchemist',     'craft',  'herb',    'mat',  300,  5),
  ('gemcutting',     'Ward-cutter',         'craft',  'cutgem',  'item', 1,    6),
  ('enchanting',     'Rune-warden',         'craft',  'essence', 'item', 1,    7),
  ('cooking',        'Quartermaster',       'craft',  'food',    'mat',  200,  8),
  ('mining',         'Sapper',              'gather', 'ore',     'mat',  500, 10),
  ('woodcutting',    'Master Builder',      'gather', 'wood',    'mat',  500, 11),
  ('herbalism',      'Field Medic',         'gather', 'herb',    'mat',  500, 12),
  ('skinning',       'Trapper',             'gather', 'hide',    'mat',  500, 13),
  ('fishing',        'Harbour Provisioner', 'gather', 'food',    'mat',  200, 14)
on conflict (prof) do update set title = excluded.title, kind = excluded.kind, mat_kind = excluded.mat_kind,
  trial = excluded.trial, trial_n = excluded.trial_n, sort = excluded.sort;

create table if not exists public.charter_nodes (
  id       text primary key,                -- <prof>_<m|g|w|k><slot>
  prof     text not null references public.charters(prof) on delete cascade,
  branch   text not null check (branch in ('mastery', 'guild', 'workshop', 'capstone')),
  slot     int  not null,
  name     text not null,
  blurb    text not null,
  effect   text,                            -- the train_bonus effect it adds to; null = not in force yet
  per_rank numeric not null default 0,
  max_rank int  not null default 10,
  stage    int  not null default 2,         -- 3 = arrives with the guild update
  sort     int  not null default 0
);
create index if not exists charter_nodes_prof on public.charter_nodes (prof);
alter table public.charter_nodes enable row level security;
drop policy if exists charter_nodes_read on public.charter_nodes;
create policy charter_nodes_read on public.charter_nodes for select using (true);
grant select on public.charter_nodes to anon, authenticated;

-- Mastery, Workshop and craft capstone shared by kind of profession...
insert into public.charter_nodes (id, prof, branch, slot, name, blurb, effect, per_rank, max_rank, stage, sort)
select ch.prof || '_' || case t.branch when 'capstone' then 'k' else left(t.branch, 1) end || t.slot, ch.prof, t.branch, t.slot, t.name, t.blurb, t.effect, t.per_rank, t.max_rank, t.stage,
       case t.branch when 'mastery' then 0 when 'guild' then 10 when 'workshop' then 20 else 30 end + t.slot
  from public.charters ch
  join (values
    ('craft', 'mastery', 0, 'Steady Hands', 'Each rank: 2% less chance to fail a craft.', 'craft_safe', 0.02, 10, 2),
    ('craft', 'mastery', 1, 'Masterwork', 'Each rank: +1.5% chance of an exceptional result.', 'craft_exc', 0.015, 10, 2),
    ('craft', 'mastery', 2, 'True Finish', 'Each rank: +3% quality on gear you make, on top of tools and lessons.', 'craft_quality', 0.03, 10, 2),
    ('craft', 'mastery', 3, 'Thrift', 'Each rank: +3% chance to keep the materials of a craft.', 'craft_save', 0.03, 10, 2),
    ('craft', 'workshop', 0, 'Maker''s Mark', 'Your gear carries your name. Each rank: +2% chance of one more bonus property on gear you make.', 'craft_mark', 0.02, 10, 2),
    ('craft', 'workshop', 1, 'Work Orders', 'Guild members order pieces from you at the Guild Hall. Each rank: +4% profession XP on orders.', null, 0.04, 10, 3),
    ('craft', 'workshop', 2, 'Apprentices', 'Each rank: everyone in your guild learns this profession 2% faster (the best teacher in the guild counts).', 'apprentice', 0.02, 10, 2),
    ('craft', 'workshop', 3, 'Fair Prices', 'Each rank: the workshop''s gold fee and the extra cost of aimed crafts are 3% lower.', 'craft_fee', 0.03, 10, 2),
    ('craft', 'capstone', 0, 'Grandmaster', 'Exceptional gear has a 25% chance to rise one more rarity, and once a day one aimed craft has no extra cost.', 'grandmaster', 1, 1, 2),
    ('gather', 'mastery', 0, 'Rich Seams', 'Each rank: +4% chance of one more unit on each haul.', 'gather_extra', 0.04, 10, 2),
    ('gather', 'mastery', 1, 'Keen Eye', 'Each rank: +1% chance on each haul of one unit from the next tier up.', 'gather_rare', 0.01, 10, 2),
    ('gather', 'mastery', 2, 'Quick Work', 'Each rank: gathering takes about 3% less time.', 'gather_speed', 0.03, 10, 2),
    ('gather', 'mastery', 3, 'Wary', 'Each rank: 6% fewer ambushes while you gather at wild sites.', 'gather_ambush', 0.06, 10, 2),
    ('gather', 'workshop', 0, 'Supply Contracts', 'Guild members order materials from you at the Guild Hall. Each rank: +4% profession XP on contracts.', null, 0.04, 10, 3),
    ('gather', 'workshop', 1, 'Apprentices', 'Each rank: everyone in your guild learns this profession 2% faster (the best teacher in the guild counts).', 'apprentice', 0.02, 10, 2),
    ('gather', 'workshop', 2, 'Haggler', 'Each rank: 5% lower auction listing fee on this profession''s materials.', 'res_haggle', 0.05, 10, 2),
    ('gather', 'workshop', 3, 'Pack Mule', 'Each rank: +150 Resource Bag capacity.', 'res_slots', 150, 10, 2),
    ('gather', 'capstone', 0, 'Motherlode', 'Each haul has a 2% chance to be a jackpot worth five.', 'gather_lode', 0.02, 1, 2)
  ) t(kind, branch, slot, name, blurb, effect, per_rank, max_rank, stage) on t.kind = ch.kind
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank,
  max_rank = excluded.max_rank, stage = excluded.stage, sort = excluded.sort, branch = excluded.branch, slot = excluded.slot;

-- ...with professions whose work differs (no gear, no haul timer) getting perks that fit them...
insert into public.charter_nodes (id, prof, branch, slot, name, blurb, effect, per_rank, max_rank, stage, sort)
select v.prof || '_' || case v.branch when 'capstone' then 'k' else left(v.branch, 1) end || v.slot, v.prof, v.branch, v.slot, v.name, v.blurb, v.effect, v.per_rank, v.max_rank, 2,
       case v.branch when 'mastery' then 0 when 'guild' then 10 when 'workshop' then 20 else 30 end + v.slot
  from (values
    ('alchemy', 'mastery', 2, 'Quick Study', 'Each rank: +5% Alchemy XP.', 'prof_xp', 0.05, 10),
    ('alchemy', 'workshop', 0, 'Bulk Brewing', 'Each rank: +1% chance that a brew comes out twice.', 'craft_exc', 0.01, 10),
    ('alchemy', 'capstone', 0, 'Grand Alchemist', '+10% chance that a brew comes out twice.', 'craft_exc', 0.10, 1),
    ('cooking', 'mastery', 0, 'Steady Hands', 'Each rank: 2% less chance to burn a dish.', 'craft_safe', 0.02, 10),
    ('cooking', 'mastery', 1, 'Generous Ladle', 'Each rank: +1.5% chance of an extra portion.', 'craft_exc', 0.015, 10),
    ('cooking', 'mastery', 2, 'Seasoned Cook', 'Each rank: +5% Cooking XP.', 'prof_xp', 0.05, 10),
    ('cooking', 'mastery', 3, 'Big Pot', 'Each rank: +1.5% chance of an extra portion.', 'craft_exc', 0.015, 10),
    ('cooking', 'workshop', 0, 'House Recipes', 'Each rank: 2% less chance to burn a dish.', 'craft_safe', 0.02, 10),
    ('cooking', 'workshop', 3, 'Kitchen Lore', 'Each rank: +3% Cooking XP.', 'prof_xp', 0.03, 10),
    ('cooking', 'capstone', 0, 'Grand Chef', '+10% chance of an extra portion.', 'craft_exc', 0.10, 1),
    ('fishing', 'mastery', 0, 'Rich Waters', 'Each rank: +4% chance of one more fish on each catch.', 'gather_extra', 0.04, 10),
    ('fishing', 'mastery', 1, 'Patient Angler', 'Each rank: +5% Fishing XP.', 'prof_xp', 0.05, 10),
    ('fishing', 'capstone', 0, 'Master Angler', '+25% chance of one more fish on each catch.', 'gather_extra', 0.25, 1),
    ('skinning', 'mastery', 0, 'Clean Cuts', 'Each rank: +4% chance of one more hide.', 'gather_extra', 0.04, 10),
    ('skinning', 'mastery', 1, 'Practised Hand', 'Each rank: +5% Skinning XP.', 'prof_xp', 0.05, 10),
    ('skinning', 'mastery', 2, 'Second Hide', 'Each rank: +2% chance of one more hide.', 'gather_extra', 0.02, 10),
    ('skinning', 'mastery', 3, 'Tanner''s Eye', 'Each rank: +3% Skinning XP.', 'prof_xp', 0.03, 10),
    ('skinning', 'capstone', 0, 'Master Skinner', '+25% chance of one more hide.', 'gather_extra', 0.25, 1)
  ) v(prof, branch, slot, name, blurb, effect, per_rank, max_rank)
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, effect = excluded.effect, per_rank = excluded.per_rank,
  max_rank = excluded.max_rank, stage = excluded.stage, sort = excluded.sort;

-- ...and each profession's own Guild service branch and guild capstone (in force with the guild update).
insert into public.charter_nodes (id, prof, branch, slot, name, blurb, effect, per_rank, max_rank, stage, sort)
select v.prof || case when v.slot = 9 then '_k1' else '_g' || v.slot end, v.prof, case when v.slot = 9 then 'capstone' else 'guild' end,
       case when v.slot = 9 then 1 else v.slot end, v.name, v.blurb, null, 0, case when v.slot = 9 then 1 else 10 end, 3,
       case when v.slot = 9 then 31 else 10 + v.slot end
  from (values
    ('smithing', 0, 'Wall Mender', 'Each rank: your repair strikes in a siege restore 8% more garrison.'),
    ('smithing', 1, 'Garrison Arms', 'Each rank: soldiers of your guild''s settlements in your land hit 3% harder.'),
    ('smithing', 2, 'Gatehouse Smith', 'Each rank: guild city and settlement projects need 4% less metal.'),
    ('smithing', 3, 'Field Forge', 'Each rank: heroes on your side in a land battle get +2% armor.'),
    ('smithing', 9, 'Breaker of Gates', 'Your assault strikes deal double garrison damage and ignore a fortress''s wall bonus.'),
    ('woodworking', 0, 'Battering Ram', 'Craft rams. An assault with a ram deals a big hit to the garrison; +6% per rank.'),
    ('woodworking', 1, 'Ballista', 'Craft ballistae that fire each round of a land battle; +6% damage per rank.'),
    ('woodworking', 2, 'Engine Crews', 'Each engine you bring joins the land battle as a company; +5% company HP per rank.'),
    ('woodworking', 3, 'Quick Assembly', 'Each rank: engines take 6% less time and wood to build.'),
    ('woodworking', 9, 'Trebuchet', 'Craft trebuchets that strike the garrison from the next land over, once per siege window.'),
    ('mining', 0, 'Undermine', 'Once per siege, weaken the defenders'' walls: 3% less garrison toughness per rank.'),
    ('mining', 1, 'Countermine', 'Each rank: when you defend, enemy undermining is 8% weaker.'),
    ('mining', 2, 'Deep Shafts', 'Each rank: guild mines on resource sites yield 4% more.'),
    ('mining', 3, 'Ore Tithe', 'Each rank: guild city projects need 4% less ore and stone.'),
    ('mining', 9, 'Collapse', 'Once per siege, your undermine also strikes 10% of the garrison''s HP at once.'),
    ('woodcutting', 0, 'Swift Raising', 'Each rank: guild city projects you work on finish 4% faster.'),
    ('woodcutting', 1, 'Palisades', 'Each rank: guild settlements in your land get +3% garrison HP.'),
    ('woodcutting', 2, 'Sawmill Foreman', 'Each rank: guild sawmills yield 4% more.'),
    ('woodcutting', 3, 'Scaffolds', 'Your guild city can run one more project at once at ranks 5 and 10.'),
    ('woodcutting', 9, 'Raised Overnight', 'Once a day, finish a guild city project at once when a quarter or less of its time is left.'),
    ('leatherworking', 0, 'Muster Kits', 'Each rank: guild members riding to a besieged land travel 3% faster.'),
    ('leatherworking', 1, 'Light Harness', 'Each rank: heroes on your side in a land battle get +2% dodge.'),
    ('leatherworking', 2, 'Field Packs', 'Each rank: belt items heal guild allies 2% more in a land battle.'),
    ('leatherworking', 3, 'Scouts', 'Each rank: your side sees the enemy muster earlier and gets 10 s more to muster.'),
    ('leatherworking', 9, 'Outriders', 'Your guild''s away heroes in a land battle fight with their full skill list and +15% HP.'),
    ('tailoring', 0, 'War Banner', 'Each rank: your side''s companies in a land battle hit 3% harder.'),
    ('tailoring', 1, 'Standard Bearer', 'Each rank: heroes on your side get +2% max HP.'),
    ('tailoring', 2, 'Guild Colours', 'Each rank: your guild''s settlement soldiers hit 2% harder.'),
    ('tailoring', 3, 'Tents and Bedrolls', 'Each rank: heroes on your side recover 3% more mana between rounds.'),
    ('tailoring', 9, 'Rally', 'Once per land battle, raise your side''s broken companies back with 30% of their men.'),
    ('alchemy', 0, 'Fire Pots', 'Craft fire pots. An assault with one burns the garrison for 5% more per rank.'),
    ('alchemy', 1, 'Field Tonics', 'Each land battle round, heal the weakest ally for 2% of max HP per rank.'),
    ('alchemy', 2, 'Smoke Screens', 'Each rank: enemy companies in a land battle hit 2% less often.'),
    ('alchemy', 3, 'Potent Brews', 'Each rank: potions you craft are 3% stronger.'),
    ('alchemy', 9, 'Wildfire', 'Fire-pot assaults ignore the wall bonus and halve the defenders'' repairs for one minute.'),
    ('herbalism', 0, 'Battlefield Herbs', 'Each rank: heroes on your side regain 1% HP each land battle round.'),
    ('herbalism', 1, 'Second Wind', 'Each rank: 3% chance that a fallen ally gets up with 20% HP.'),
    ('herbalism', 2, 'Garden Steward', 'Each rank: guild herb gardens yield 4% more.'),
    ('herbalism', 3, 'Antidotes', 'Each rank: allies shrug off poison and bleeding 3% more.'),
    ('herbalism', 9, 'Lifeline', 'Once per land battle, every fallen hero on your side gets up with 25% HP.'),
    ('gemcutting', 0, 'Ward Stones', 'Each rank: guild settlements get +3% garrison HP.'),
    ('gemcutting', 1, 'Prism Lenses', 'Each rank: engines and ranged heroes on your side hit 3% more often.'),
    ('gemcutting', 2, 'Focusing Gems', 'Each rank: casters on your side deal 2% more spell damage in a land battle.'),
    ('gemcutting', 3, 'Gem Tithe', 'Each rank: guild mines give 3% more gems.'),
    ('gemcutting', 9, 'Bastion Crystal', 'Once per siege, the defending garrison cannot drop below 10% for two minutes.'),
    ('enchanting', 0, 'Wall Runes', 'Each rank: your guild''s garrisons take 3% less damage.'),
    ('enchanting', 1, 'Unbinding', 'Each rank: enemy wards and banners are 4% weaker.'),
    ('enchanting', 2, 'Rune of Haste', 'Each rank: guild heroes strike and repair 3 s sooner in a siege window.'),
    ('enchanting', 3, 'Bound Essence', 'Each rank: your enchantments succeed 3% more often.'),
    ('enchanting', 9, 'Rune of Thorns', 'Attackers striking your guild''s garrison take back 5% of the damage they deal.'),
    ('cooking', 0, 'Siege Rations', 'Each rank: guild members in a besieged land get +2% HP.'),
    ('cooking', 1, 'Garrison Kitchens', 'Each rank: guild settlement soldiers get +2% HP.'),
    ('cooking', 2, 'Hearty Fare', 'Each rank: food you cook lasts 5% longer.'),
    ('cooking', 3, 'Camp Cook', 'Each rank: heroes on your side regain 1% mana each land battle round.'),
    ('cooking', 9, 'Victory Feast', 'After your side wins a siege or land battle, everyone on it gets +10% XP and gold for an hour.'),
    ('fishing', 0, 'Fishing Fleet', 'Each rank: guild fishing huts yield 4% more.'),
    ('fishing', 1, 'Salted Stores', 'Each rank: guild settlement soldiers get +1% HP.'),
    ('fishing', 2, 'Sea Lanes', 'Each rank: guild members'' sea crossings are 3% shorter.'),
    ('fishing', 3, 'Net Haul', 'Each rank: guild members fishing in your lands catch 3% more.'),
    ('fishing', 9, 'Landing Party', 'Guild heroes standing in any harbour may join a land battle in a coastal land.'),
    ('skinning', 0, 'Snare Lines', 'Each rank: enemy companies in a land battle lose 2% of their men in the first round.'),
    ('skinning', 1, 'Lair Hunter', 'Each rank: the lair guard your guild must beat to found an enterprise has 3% less HP.'),
    ('skinning', 2, 'Tanner''s Trade', 'Each rank: beasts your guild hunts leave 4% more hides.'),
    ('skinning', 3, 'Hunter''s Cover', 'Each rank: you dodge 3% more in a land battle.'),
    ('skinning', 9, 'Beast Pit', 'Once per siege, release a caught beast into the land battle as a company.')
  ) v(prof, slot, name, blurb)
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, sort = excluded.sort;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What heroes hold
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.character_charters (
  character_id uuid not null references public.characters(id) on delete cascade,
  prof         text not null references public.charters(prof) on delete cascade,
  unlocked_at  timestamptz not null default now(),
  capstone     text references public.charter_nodes(id),
  free_aim_on  date,                       -- Grandmaster: day the free aimed craft was used (Kyiv)
  primary key (character_id, prof)
);
alter table public.character_charters enable row level security;

create table if not exists public.character_charter_nodes (
  character_id uuid not null references public.characters(id) on delete cascade,
  node_id      text not null references public.charter_nodes(id) on delete cascade,
  rank         int  not null default 0,
  primary key (character_id, node_id)
);
alter table public.character_charter_nodes enable row level security;

-- Crafted pieces carry their maker.
alter table public.inventory add column if not exists maker_id uuid;
alter table public.inventory add column if not exists maker text;

create or replace function public.inventory_maker() returns trigger
language plpgsql as $$
declare m text := nullif(current_setting('tv.maker', true), '');
begin
  if m is not null and new.maker_id is null then
    new.maker_id := m::uuid;
    new.maker := (select name from public.characters where id = new.maker_id);
  end if;
  return new;
end $$;
drop trigger if exists inventory_maker on public.inventory;
create trigger inventory_maker before insert on public.inventory for each row execute function public.inventory_maker();

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Bonuses
-- ---------------------------------------------------------------------------------------------------------------
-- Sum of a hero's charter perks for one effect in one profession. 'prof_xp' also gets the best Apprentices perk of
-- the hero's guild (or the hero's own, without a guild).
create or replace function public.charter_bonus(cid uuid, eff text, p_prof text) returns numeric
language plpgsql stable security definer set search_path = public as $$
declare v numeric;
begin
  if p_prof is null or cid is null then return 0; end if;
  select coalesce(sum(n.per_rank * cn.rank), 0) into v
    from public.character_charter_nodes cn join public.charter_nodes n on n.id = cn.node_id
   where cn.character_id = cid and n.prof = p_prof and n.effect = eff and n.stage <= 2 and cn.rank > 0;
  if eff = 'prof_xp' then
    v := v + coalesce((
      select max(n.per_rank * cn.rank)
        from public.character_charter_nodes cn join public.charter_nodes n on n.id = cn.node_id
       where n.prof = p_prof and n.effect = 'apprentice' and cn.rank > 0
         and (cn.character_id = cid
              or cn.character_id in (select gm.character_id from public.guild_members gm
                                      where gm.guild_id = (select me.guild_id from public.guild_members me where me.character_id = cid limit 1)))), 0);
  end if;
  return v;
end $$;
revoke execute on function public.charter_bonus(uuid, text, text) from public, anon, authenticated;

-- Sum over all professions (Pack Mule).
create or replace function public.charter_any(cid uuid, eff text) returns numeric
language plpgsql stable security definer set search_path = public as $$
begin
  return coalesce((select sum(n.per_rank * cn.rank)
                     from public.character_charter_nodes cn join public.charter_nodes n on n.id = cn.node_id
                    where cn.character_id = cid and n.effect = eff and n.stage <= 2 and cn.rank > 0), 0);
end $$;
revoke execute on function public.charter_any(uuid, text) from public, anon, authenticated;

-- Which gathering profession a material belongs to (Haggler).
create or replace function public.charter_res_prof(p_kind text) returns text
language sql immutable as $$
  select case p_kind when 'ore' then 'mining' when 'gem' then 'mining' when 'wood' then 'woodcutting'
                     when 'herb' then 'herbalism' when 'hide' then 'skinning' when 'food' then 'fishing' end
$$;

-- Every lesson-reading place also reads the charter.
select pg_temp.patch('public.train_bonus(uuid,text,text)',
  $a$  return (select q.v from ($a$,
  $b$  return public.charter_bonus(cid, eff, p_prof) + (select q.v from ($b$);

-- Grandmaster: one aimed craft a day without the extra cost (marks the day when it is used).
create or replace function public.charter_free_aim(cid uuid, p_prof text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if p_prof is null or public.charter_bonus(cid, 'grandmaster', p_prof) <= 0 then return false; end if;
  update public.character_charters set free_aim_on = public.court_day()
   where character_id = cid and prof = p_prof and (free_aim_on is null or free_aim_on < public.court_day());
  return found;
end $$;
revoke execute on function public.charter_free_aim(uuid, text) from public, anon, authenticated;

-- Crafting: Fair Prices, Grandmaster, Maker's Mark and the maker's name.
select pg_temp.patch('public.craft_untaxed(text,integer)',
  $a$cm numeric := 1; gold1 bigint;$a$,
  $b$cm numeric := 1; gold1 bigint; gm boolean := false; fee numeric := 0;  /* v0253 charters */$b$);
select pg_temp.patch('public.craft_untaxed(text,integer)',
  $a$ps := public.soft_up(public.train_bonus(c.id, 'craft_save', r.prof), 0.5);$a$,
  $b$ps := public.soft_up(public.train_bonus(c.id, 'craft_save', r.prof), 0.5);
    gm := public.charter_bonus(c.id, 'grandmaster', r.prof) > 0; fee := public.soft_up(public.charter_bonus(c.id, 'craft_fee', r.prof), 0.6);  /* v0253 */$b$);
select pg_temp.patch('public.craft_untaxed(text,integer)',
  $a$cm := public.craft_aim_cost(public.rarity_rank(aim) - public.rarity_rank(base));$a$,
  $b$cm := 1 + (public.craft_aim_cost(public.rarity_rank(aim) - public.rarity_rank(base)) - 1) * (1 - fee);  /* v0253 Fair Prices */
    if gm and n = 1 and public.charter_free_aim(c.id, r.prof) then cm := 1; end if;  /* v0253 Grandmaster */$b$);
select pg_temp.patch('public.craft_untaxed(text,integer)',
  $a$gold1 := ceil(r.gold * cm)::bigint;$a$,
  $b$gold1 := ceil(r.gold * cm * (1 - fee))::bigint;  /* v0253 Fair Prices */$b$);
select pg_temp.patch('public.craft_untaxed(text,integer)',
  $a$perform set_config('tv.rarity_floor', coalesce(aim, ''), true);$a$,
  $b$perform set_config('tv.rarity_floor', coalesce(aim, ''), true);
  perform set_config('tv.maker', c.id::text, true);  /* v0253 */
  perform set_config('tv.mark', public.charter_bonus(c.id, 'craft_mark', r.prof)::text, true);$b$);
select pg_temp.patch('public.craft_untaxed(text,integer)',
  $a$perform set_config('tv.rarity_floor', '', true);$a$,
  $b$perform set_config('tv.rarity_floor', '', true);
  perform set_config('tv.maker', '', true); perform set_config('tv.mark', '', true);  /* v0253 */$b$);
select pg_temp.patch('public.craft_untaxed(text,integer)',
  $a$        if aim is not null and public.rarity_rank(inv.rarity) > public.rarity_rank(aim) then up := up + 1; end if;$a$,
  $b$        if gm and inv.rarity <> 'mythical' and random() < 0.25 then  /* v0253 Grandmaster */
          update public.inventory
             set rarity = public.rarity_next(inv.rarity),
                 quality_mult = round(quality_mult / public.rarity_stat_mult(inv.rarity, base)
                                      * public.rarity_stat_mult(public.rarity_next(inv.rarity), base), 3)
           where id = inv_id returning * into inv;
        end if;
        if aim is not null and public.rarity_rank(inv.rarity) > public.rarity_rank(aim) then up := up + 1; end if;$b$);

-- Maker's Mark: one more bonus property.
select pg_temp.patch('public.roll_item(uuid,text)',
  $a$if ench then n := n + 1; end if;$a$,
  $b$if ench then n := n + 1; end if;
  if coalesce(nullif(current_setting('tv.mark', true), '')::numeric, 0) > 0 and rar <> 'trash' then  /* v0253 */
    if random() < current_setting('tv.mark', true)::numeric then n := n + 1; end if;
  end if;$b$);

-- Gathering: Keen Eye, Wary, Motherlode.
select pg_temp.patch('public.gather_finish_v0206(uuid)',
  $a$pl0 int; x_extra numeric; x_side numeric;$a$,
  $b$pl0 int; x_extra numeric; x_side numeric; x_rare numeric; x_wary numeric; x_lode numeric; rare int := 0;  /* v0253 */$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)',
  $a$x_extra := public.train_bonus(cid, 'gather_extra', pr);$a$,
  $b$x_extra := public.train_bonus(cid, 'gather_extra', pr);
  x_rare := public.charter_bonus(cid, 'gather_rare', pr); x_lode := public.charter_bonus(cid, 'gather_lode', pr);  /* v0253 */
  x_wary := public.soft_up(public.charter_bonus(cid, 'gather_ambush', pr), 0.6);$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)',
  $a$random() < least(0.5, secs / public.site_ambush_secs())$a$,
  $b$random() < least(0.5, secs / public.site_ambush_secs()) * (1 - x_wary)$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)',
  $a$      n := least(n + floor(n * x_side + random())::int, free);$a$,
  $b$      if x_lode > 0 then if random() < x_lode then n := n * 5; end if; end if;  /* v0253 Motherlode */
      n := least(n + floor(n * x_side + random())::int, free);$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)',
  $a$      main := main + n; free := free - n; hits := hits + 1;$a$,
  $b$      main := main + n; free := free - n; hits := hits + 1;
      if x_rare > 0 and z.gather <> 'water' and free > 0 then  /* v0253 */
        if random() < x_rare then rare := rare + 1; free := free - 1; end if;
      end if;$b$);
select pg_temp.patch('public.gather_finish_v0206(uuid)',
  $a$  res := public.gather_food(cid, z, main, hits, res);$a$,
  $b$  if rare > 0 then  /* v0253 Keen Eye: the next tier up */
    got := public.res_add(cid, rk || '_' || least(10, tier + 1), rare);
    if got > 0 then res := jsonb_set(res, array[rk || '_' || least(10, tier + 1)], to_jsonb(coalesce((res ->> (rk || '_' || least(10, tier + 1)))::int, 0) + got)); end if;
  end if;
  res := public.gather_food(cid, z, main, hits, res);$b$);

-- Pack Mule.
select pg_temp.patch('public.res_cap_parts(uuid)',
  $a$total := least(1000000000, 3000 + s_str + s_vit + pack + mount);$a$,
  $b$total := least(1000000000, 3000 + s_str + s_vit + pack + mount + public.charter_any(cid, 'res_slots'));  /* v0253 */$b$);
select pg_temp.patch('public.res_cap_parts(uuid)',
  $a$'mount', least(1000000000, mount),$a$,
  $b$'mount', least(1000000000, mount), 'charter', public.charter_any(cid, 'res_slots'),$b$);

-- Haggler.
select pg_temp.patch('public.auction_list_resource_core(text,integer,integer)',
  $a$fee := public.side_auction_fee(c.id, total::int);$a$,
  $b$fee := public.side_auction_fee(c.id, total::int);
  fee := greatest(1, ceil(fee * (1 - public.soft_up(public.charter_bonus(c.id, 'res_haggle', public.charter_res_prof(r.kind)), 0.6))))::int;  /* v0253 */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Costs
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.charter_unlock_gold(p_owned int) returns bigint
language sql immutable as $$ select 200000::bigint + 400000::bigint * greatest(0, p_owned) $$;
create or replace function public.charter_unlock_rep(p_owned int) returns int
language sql immutable as $$ select 1500 * (greatest(0, p_owned) + 1) $$;

-- What rank r of a perk asks for.
create or replace function public.charter_rank_cost(p_rank int) returns jsonb
language sql immutable as $$
  select jsonb_build_object(
    'level', 45 + 5 * p_rank,
    'gold', (round(1000 * power(1.55, p_rank - 1) / 50) * 50)::bigint,
    'relic', case when p_rank <= 3 then 'charter_1' when p_rank <= 7 then 'charter_2' else 'charter_3' end,
    'relic_n', case when p_rank <= 3 then p_rank when p_rank <= 7 then p_rank - 3 else p_rank - 7 end,
    'tier', least(10, 5 + ceil(p_rank / 2.0)::int),
    'n', 5 * p_rank)
$$;

create or replace function public.charter_mats_have(cid uuid, p_kind text, p_tier int) returns int
language sql stable security definer set search_path = public as $$
  select coalesce(sum(cr.qty), 0)::int from public.character_resources cr join public.resources r on r.id = cr.resource_id
   where cr.character_id = cid and r.kind = p_kind and r.tier >= p_tier
$$;
revoke execute on function public.charter_mats_have(uuid, text, int) from public, anon, authenticated;

-- Takes n materials of a kind at a tier or higher, lowest tiers first.
create or replace function public.charter_take_mats(cid uuid, p_kind text, p_tier int, p_n int) returns void
language plpgsql security definer set search_path = public as $$
declare left_n int := p_n; x record; t int;
begin
  if public.charter_mats_have(cid, p_kind, p_tier) < p_n then
    raise exception 'You need % × % (you have %)', p_n, public.charter_mats_label(p_kind, p_tier), public.charter_mats_have(cid, p_kind, p_tier)
      using detail = public.err_ev('e_need_have', jsonb_build_array(p_n, public.charter_mats_label(p_kind, p_tier), public.charter_mats_have(cid, p_kind, p_tier)));
  end if;
  for x in select cr.resource_id, cr.qty from public.character_resources cr join public.resources r on r.id = cr.resource_id
            where cr.character_id = cid and r.kind = p_kind and r.tier >= p_tier and cr.qty > 0 order by r.tier, r.id loop
    exit when left_n <= 0;
    t := least(left_n, x.qty);
    perform public.res_take(cid, x.resource_id, t);
    left_n := left_n - t;
  end loop;
end $$;
revoke execute on function public.charter_take_mats(uuid, text, int, int) from public, anon, authenticated;

create or replace function public.charter_mats_label(p_kind text, p_tier int) returns text
language sql immutable as $$
  select format('%s of tier %s+', case p_kind when 'ingot' then 'ingots' when 'plank' then 'planks' when 'leather' then 'leather'
    when 'herb' then 'herbs' when 'cutgem' then 'cut gems' when 'essence' then 'essence' when 'food' then 'fish and ingredients'
    when 'ore' then 'ore' when 'wood' then 'logs' when 'hide' then 'hides' else p_kind end, p_tier)
$$;

-- A piece the hero could hand in for the Master's Trial (the most modest one first).
create or replace function public.charter_trial_item(cid uuid, p_prof text) returns bigint
language sql stable security definer set search_path = public as $$
  select i.id from public.inventory i
   where i.character_id = cid and i.maker_id = cid and not i.equipped and not coalesce(i.locked, false)
     and i.quality not in ('crude', 'normal', 'fine')
     and exists (select 1 from public.recipes rc where rc.out_id = i.item_id and rc.prof = p_prof and rc.tier >= 7)
   order by public.rarity_rank(i.rarity), i.upgrade, i.id limit 1
$$;
revoke execute on function public.charter_trial_item(uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Player RPCs
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.charter_state() returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; owned int; spot public.city_spots; list json;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select count(*) into owned from public.character_charters where character_id = c.id;
  select * into spot from public.city_spots where id = c.city_spot and city = c.location;
  select coalesce(json_agg(x order by x.sort), '[]') into list from (
    select ch.prof, p.name, ch.title, ch.kind, ch.mat_kind, ch.trial, ch.trial_n, ch.sort,
           public.prof_level(c.id, ch.prof) as level,
           cc.prof is not null as unlocked, cc.capstone,
           case when ch.trial = 'item' then (select json_build_object('id', i.id, 'name', t.name, 'rarity', i.rarity, 'quality', i.quality)
                                               from public.inventory i join public.item_templates t on t.id = i.item_id
                                              where i.id = public.charter_trial_item(c.id, ch.prof))
                else null end as trial_item,
           case when ch.trial = 'mat' then public.charter_mats_have(c.id, ch.mat_kind, 7) else null end as trial_have,
           (select coalesce(json_agg(json_build_object(
                     'id', n.id, 'branch', n.branch, 'slot', n.slot, 'name', n.name, 'blurb', n.blurb,
                     'per_rank', n.per_rank, 'max_rank', n.max_rank, 'stage', n.stage,
                     'rank', coalesce(cn.rank, 0),
                     'cost', case when n.branch <> 'capstone' and coalesce(cn.rank, 0) < n.max_rank
                                  then public.charter_rank_cost(coalesce(cn.rank, 0) + 1)
                                       || jsonb_build_object('have', public.charter_mats_have(c.id, ch.mat_kind,
                                            (public.charter_rank_cost(coalesce(cn.rank, 0) + 1) ->> 'tier')::int)) end)
                     order by n.sort), '[]')
              from public.charter_nodes n
              left join public.character_charter_nodes cn on cn.character_id = c.id and cn.node_id = n.id
             where n.prof = ch.prof) as nodes
      from public.charters ch
      join public.proficiencies p on p.id = ch.prof
      left join public.character_charters cc on cc.character_id = c.id and cc.prof = ch.prof
  ) x;
  return json_build_object(
    'gold', c.gold, 'side', c.side, 'rep', public.court_rep(c.id, c.side),
    'owned', owned, 'next_gold', public.charter_unlock_gold(owned), 'next_rep', public.charter_unlock_rep(owned),
    'unlock_level', 50, 'cap_level', 80, 'cap_gold', 150000, 'cap_rep', 1000, 'cap_codex', 3, 'swap_gold', 50000,
    'at_court', spot.kind = 'court' and spot.npc = c.side,
    'at_master', case when spot.kind = 'master' then spot.npc end,
    'relics', coalesce((select json_object_agg(resource_id, qty) from public.character_resources
                         where character_id = c.id and resource_id like 'charter\_%' and qty > 0), '{}'),
    'charters', list);
end $$;
revoke execute on function public.charter_state() from public, anon;
grant execute on function public.charter_state() to authenticated;

create or replace function public.charter_unlock(p_prof text) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; ch public.charters; owned int; g bigint; need_rep int; item bigint; pname text;
begin
  c := public.court_require();
  select * into ch from public.charters where prof = p_prof;
  if ch.prof is null then raise exception 'There is no such charter' using detail = public.err_ev('e_charter_unknown', '[]'::jsonb); end if;
  select name into pname from public.proficiencies where id = ch.prof;
  if exists (select 1 from public.character_charters where character_id = c.id and prof = ch.prof) then
    raise exception 'You already hold that charter' using detail = public.err_ev('e_charter_have', '[]'::jsonb);
  end if;
  if public.prof_level(c.id, ch.prof) < 50 then
    raise exception 'The charter needs % level %', pname, 50 using detail = public.err_ev('e_charter_level', jsonb_build_array(pname, 50));
  end if;
  select count(*) into owned from public.character_charters where character_id = c.id;
  g := public.charter_unlock_gold(owned); need_rep := public.charter_unlock_rep(owned);
  if c.gold < g then
    raise exception '% costs % gold. You have %', 'The charter', g, c.gold using detail = public.err_ev('e_costs_gold_have', jsonb_build_array('The charter', g, c.gold));
  end if;
  if public.court_rep(c.id, c.side) < need_rep then
    raise exception 'The charter needs % Royal Reputation (you have %)', need_rep, public.court_rep(c.id, c.side)
      using detail = public.err_ev('e_charter_rep', jsonb_build_array(need_rep, public.court_rep(c.id, c.side)));
  end if;
  -- The Master's Trial.
  if ch.trial = 'item' then
    item := public.charter_trial_item(c.id, ch.prof);
    if item is null then
      raise exception 'For the Master''s Trial, hand in one exceptional piece of tier 7 or higher that you made yourself'
        using detail = public.err_ev('e_charter_trial_item', '[]'::jsonb);
    end if;
    delete from public.inventory where id = item;
  else
    perform public.charter_take_mats(c.id, ch.mat_kind, 7, ch.trial_n);
  end if;
  update public.characters set gold = gold - g where id = c.id;
  update public.character_reputation cr set rep = cr.rep - need_rep where cr.character_id = c.id and cr.side = c.side;
  insert into public.character_charters (character_id, prof) values (c.id, ch.prof);
  perform public.write_log(c.id, 'level', format('The Crown seals your %s charter. You are now a %s.', pname, ch.title));
  return public.charter_state();
end $$;
revoke execute on function public.charter_unlock(text) from public, anon;
grant execute on function public.charter_unlock(text) to authenticated;

create or replace function public.charter_rank_up(p_node text) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; n public.charter_nodes; ch public.charters; r int; cost jsonb; prev int; pname text;
begin
  select * into n from public.charter_nodes where id = p_node;
  if n.id is null then raise exception 'There is no such charter' using detail = public.err_ev('e_charter_unknown', '[]'::jsonb); end if;
  select * into ch from public.charters where prof = n.prof;
  select name into pname from public.proficiencies where id = n.prof;
  c := public.city_require('master', n.prof);
  if not exists (select 1 from public.character_charters where character_id = c.id and prof = n.prof) then
    raise exception 'Unlock the % charter at the Royal Court first', pname using detail = public.err_ev('e_charter_locked', jsonb_build_array(pname));
  end if;
  if n.stage > 2 then
    raise exception 'That perk arrives with the guild update' using detail = public.err_ev('e_charter_later', '[]'::jsonb);
  end if;
  if n.branch = 'capstone' then return public.charter_capstone(p_node); end if;
  r := coalesce((select rank from public.character_charter_nodes where character_id = c.id and node_id = n.id), 0);
  if r >= n.max_rank then
    raise exception 'That perk is at its top rank' using detail = public.err_ev('e_charter_max', '[]'::jsonb);
  end if;
  if n.slot > 0 then
    select coalesce(max(cn.rank), 0) into prev from public.character_charter_nodes cn join public.charter_nodes x on x.id = cn.node_id
     where cn.character_id = c.id and x.prof = n.prof and x.branch = n.branch and x.slot = n.slot - 1;
    if prev < 1 then
      raise exception 'Learn the perk before it in this branch first' using detail = public.err_ev('e_charter_prev', '[]'::jsonb);
    end if;
  end if;
  cost := public.charter_rank_cost(r + 1);
  if public.prof_level(c.id, n.prof) < (cost ->> 'level')::int then
    raise exception 'The charter needs % level %', pname, (cost ->> 'level')::int
      using detail = public.err_ev('e_charter_level', jsonb_build_array(pname, (cost ->> 'level')::int));
  end if;
  if c.gold < (cost ->> 'gold')::bigint then
    raise exception '% costs % gold. You have %', n.name, (cost ->> 'gold')::bigint, c.gold
      using detail = public.err_ev('e_costs_gold_have', jsonb_build_array(n.name, (cost ->> 'gold')::bigint, c.gold));
  end if;
  if coalesce((select sum(qty) from public.character_resources where character_id = c.id and resource_id = cost ->> 'relic'), 0) < (cost ->> 'relic_n')::int then
    raise exception 'You need % × % (you have %)', (cost ->> 'relic_n')::int, (select name from public.resources where id = cost ->> 'relic'),
      coalesce((select sum(qty) from public.character_resources where character_id = c.id and resource_id = cost ->> 'relic'), 0)
      using detail = public.err_ev('e_need_have', jsonb_build_array((cost ->> 'relic_n')::int, (select name from public.resources where id = cost ->> 'relic'),
        coalesce((select sum(qty) from public.character_resources where character_id = c.id and resource_id = cost ->> 'relic'), 0)));
  end if;
  perform public.charter_take_mats(c.id, ch.mat_kind, (cost ->> 'tier')::int, (cost ->> 'n')::int);
  perform public.res_take(c.id, cost ->> 'relic', (cost ->> 'relic_n')::int);
  update public.characters set gold = gold - (cost ->> 'gold')::bigint where id = c.id;
  insert into public.character_charter_nodes (character_id, node_id, rank) values (c.id, n.id, 1)
  on conflict (character_id, node_id) do update set rank = character_charter_nodes.rank + 1;
  perform public.write_log(c.id, 'level', format('%s rises to rank %s.', n.name, r + 1));
  return public.charter_state();
end $$;
revoke execute on function public.charter_rank_up(text) from public, anon;
grant execute on function public.charter_rank_up(text) to authenticated;

create or replace function public.charter_capstone(p_node text) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters; n public.charter_nodes; cc public.character_charters; pname text; prev int;
begin
  select * into n from public.charter_nodes where id = p_node and branch = 'capstone';
  if n.id is null then raise exception 'There is no such charter' using detail = public.err_ev('e_charter_unknown', '[]'::jsonb); end if;
  select name into pname from public.proficiencies where id = n.prof;
  c := public.city_require('master', n.prof);
  select * into cc from public.character_charters where character_id = c.id and prof = n.prof;
  if cc.prof is null then
    raise exception 'Unlock the % charter at the Royal Court first', pname using detail = public.err_ev('e_charter_locked', jsonb_build_array(pname));
  end if;
  if n.stage > 2 then
    raise exception 'That perk arrives with the guild update' using detail = public.err_ev('e_charter_later', '[]'::jsonb);
  end if;
  if cc.capstone = n.id then
    raise exception 'That capstone is already yours' using detail = public.err_ev('e_charter_cap_have', '[]'::jsonb);
  end if;
  if cc.capstone is null then
    select coalesce(max(cn.rank), 0) into prev from public.character_charter_nodes cn join public.charter_nodes x on x.id = cn.node_id
     where cn.character_id = c.id and x.prof = n.prof and x.branch = case when n.slot = 0 then 'mastery' else 'guild' end and x.slot = 3;
    if prev < 1 then
      raise exception 'Learn the perk before it in this branch first' using detail = public.err_ev('e_charter_prev', '[]'::jsonb);
    end if;
    if public.prof_level(c.id, n.prof) < 80 then
      raise exception 'The charter needs % level %', pname, 80 using detail = public.err_ev('e_charter_level', jsonb_build_array(pname, 80));
    end if;
    if c.gold < 150000 then
      raise exception '% costs % gold. You have %', n.name, 150000, c.gold using detail = public.err_ev('e_costs_gold_have', jsonb_build_array(n.name, 150000, c.gold));
    end if;
    if public.court_rep(c.id, c.side) < 1000 then
      raise exception 'The charter needs % Royal Reputation (you have %)', 1000, public.court_rep(c.id, c.side)
        using detail = public.err_ev('e_charter_rep', jsonb_build_array(1000, public.court_rep(c.id, c.side)));
    end if;
    perform public.res_take(c.id, 'charter_3', 3);
    update public.characters set gold = gold - 150000 where id = c.id;
    update public.character_reputation cr set rep = cr.rep - 1000 where cr.character_id = c.id and cr.side = c.side;
  else
    if c.gold < 50000 then
      raise exception '% costs % gold. You have %', n.name, 50000, c.gold using detail = public.err_ev('e_costs_gold_have', jsonb_build_array(n.name, 50000, c.gold));
    end if;
    update public.characters set gold = gold - 50000 where id = c.id;
    delete from public.character_charter_nodes where character_id = c.id and node_id = cc.capstone;
  end if;
  update public.character_charters set capstone = n.id where character_id = c.id and prof = n.prof;
  insert into public.character_charter_nodes (character_id, node_id, rank) values (c.id, n.id, 1)
  on conflict (character_id, node_id) do update set rank = 1;
  perform public.write_log(c.id, 'level', format('You take the capstone %s.', n.name));
  return public.charter_state();
end $$;
revoke execute on function public.charter_capstone(text) from public, anon;
grant execute on function public.charter_capstone(text) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 6. Localization: charters are content.
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.tr_content_rows()',
  $a$    union all select 'NPCs & quests', intro, 'Royal Court task: ' || title from public.court_tasks$a$,
  $b$    union all select 'NPCs & quests', intro, 'Royal Court task: ' || title from public.court_tasks
    union all select 'Professions', title, 'Specialist charter: ' || prof from public.charters
    union all select 'Professions', name, 'Charter perk: ' || id from public.charter_nodes
    union all select 'Professions', blurb, 'Charter perk: ' || name from public.charter_nodes$b$);

-- The maker's name travels with the bag.
select pg_temp.patch('public.get_my_state_core()',
  $a$'value', public.inv_value(i, t), 'repair_cost', public.repair_cost(i, t))$a$,
  $b$'value', public.inv_value(i, t), 'repair_cost', public.repair_cost(i, t), 'maker', i.maker)$b$);
-- ---- Ukrainian (written by scripts/l10n0185/gen.mjs) ----
-- Interface, patch notes and journal lines (56)
with t(k, uk, src) as (values
  ('📜 Specialist Charters', '📜 Хартії фахівця', '📜 Specialist Charters'),
  ('A charter makes you a specialist of one profession: a top craftsman, or the engineer, medic or builder a guild needs in a siege. Unlock it here with the Crown''s seal, then raise its perks one rank at a time at that profession''s Master.', 'Хартія робить тебе фахівцем однієї професії: першокласним ремісником або інженером, медиком чи будівничим, без якого гільдії не обійтися в облозі. Відкрий її тут під печаткою Корони, а потім підвищуй її вміння ранг за рангом у Майстра цієї професії.', 'A charter makes you a specialist of one profession: a top craftsman, or the engineer, medic or builder a guild needs in a siege. Unlock it here with the Crown''s seal, then raise its perks one rank at a time at that profession''s Master.'),
  ('Only heroes sworn to a side can earn the Crown''s seal.', 'Печатку Корони можуть здобути лише герої, що присягнули стороні.', 'Only heroes sworn to a side can earn the Crown''s seal.'),
  ('Raise its perks at the {0} Master in any city.', 'Підвищуй її вміння в Майстра професії «{0}» у будь-якому місті.', 'Raise its perks at the {0} Master in any city.'),
  ('{0} level {1} (you: {2})', '{0}: рівень {1} (у тебе: {2})', '{0} level {1} (you: {2})'),
  ('Master''s Trial: {0}', 'Іспит майстра: {0}', 'Master''s Trial: {0}'),
  ('Unlock the {0} charter', 'Відкрити хартію: {0}', 'Unlock the {0} charter'),
  ('Unlock it at your side''s Royal Court.', 'Відкрий її при Королівському дворі своєї сторони.', 'Unlock it at your side''s Royal Court.'),
  ('📜 {0} charter', '📜 Хартія: {0}', '📜 {0} charter'),
  ('The {0} charter is unlocked at your side''s Royal Court (level {1}, {2} gold, {3} Royal Reputation and the Master''s Trial). Here you can see what it holds.', 'Хартію «{0}» відкривають при Королівському дворі твоєї сторони (рівень {1}, {2} золота, {3} Королівської репутації та Іспит майстра). Тут видно, що вона дає.', 'The {0} charter is unlocked at your side''s Royal Court (level {1}, {2} gold, {3} Royal Reputation and the Master''s Trial). Here you can see what it holds.'),
  ('Arrives with the guild update: sieges, land battles and city building.', 'З’явиться з оновленням гільдій: облоги, битви за землю й будівництво міст.', 'Arrives with the guild update: sieges, land battles and city building.'),
  ('· hold one of the two', '· можна мати одну з двох', '· hold one of the two'),
  ('Arrives with the guild update.', 'З’явиться з оновленням гільдій.', 'Arrives with the guild update.'),
  ('{0} × {1} of tier {2}+', '{0} × {1} рівня {2}+', '{0} × {1} of tier {2}+'),
  ('Hand in one exceptional (superior or better) piece of tier 7 or higher that you made yourself.', 'Здай одну виняткову (добротну чи кращу) річ 7-го рівня або вище, зроблену власноруч.', 'Hand in one exceptional (superior or better) piece of tier 7 or higher that you made yourself.'),
  ('Bring {0}.', 'Принеси {0}.', 'Bring {0}.'),
  ('Next charter: {0} gold (you have {1})', 'Наступна хартія: {0} золота (у тебе {1})', 'Next charter: {0} gold (you have {1})'),
  ('{0} Royal Reputation (you have {1})', '{0} Королівської репутації (у тебе {1})', '{0} Royal Reputation (you have {1})'),
  ('Profession level {0} and the Master''s Trial', 'Рівень професії {0} та Іспит майстра', 'Profession level {0} and the Master''s Trial'),
  ('Held · {0} ranks', 'Є · рангів: {0}', 'Held · {0} ranks'),
  ('You would hand in: {0}.', 'Ти здаси: {0}.', 'You would hand in: {0}.'),
  ('Rank {0}', 'Ранг {0}', 'Rank {0}'),
  ('Needs the perk above', 'Спершу вміння вище', 'Needs the perk above'),
  ('Raise to rank {0}', 'Підвищити до рангу {0}', 'Raise to rank {0}'),
  ('The first costs level {0}, {1} gold, {2} Royal Reputation and {3} × {4}, and needs the last perk of its branch. Swapping later costs {5} gold.', 'Перша вимагає рівня {0}, {1} золота, {2} Королівської репутації та {3} × {4}, а також останнього вміння своєї гілки. Змінити її пізніше коштує {5} золота.', 'The first costs level {0}, {1} gold, {2} Royal Reputation and {3} × {4}, and needs the last perk of its branch. Swapping later costs {5} gold.'),
  ('Swap to this ({0} gold)', 'Змінити на цю ({0} золота)', 'Swap to this ({0} gold)'),
  ('Needs the last perk of its branch', 'Потрібне останнє вміння гілки', 'Needs the last perk of its branch'),
  ('Take this capstone', 'Взяти цю вершину', 'Take this capstone'),
  ('<strong>Royal Reputation</strong> is a currency kept per side: you earn it with the side you serve. It opens the profession <strong>Specialist Charters</strong>, together with gold.', '<strong>Королівська репутація</strong> — валюта окремо для кожної сторони: ти заробляєш її в тієї сторони, якій служиш. Разом із золотом вона відкриває <strong>Хартії фахівця</strong> професій.', '<strong>Royal Reputation</strong> is a currency kept per side: you earn it with the side you serve. It opens the profession <strong>Specialist Charters</strong>, together with gold.'),
  ('Every gathering and crafting profession has a <strong>Specialist Charter</strong>: three branches of 4 perks (<strong>Mastery</strong> for your own work, <strong>Guild service</strong> for sieges and cities, <strong>Workshop</strong> for helping your guild) and two <strong>capstones</strong>, of which you hold one. You may hold any number of charters.', 'Кожна збиральна й ремісницька професія має <strong>Хартію фахівця</strong>: три гілки по 4 вміння (<strong>Майстерність</strong> — для власної роботи, <strong>Служба гільдії</strong> — для облог і міст, <strong>Майстерня</strong> — щоб допомагати своїй гільдії) і дві <strong>вершини</strong>, з яких можна мати одну. Хартій можна мати скільки завгодно.', 'Every gathering and crafting profession has a <strong>Specialist Charter</strong>: three branches of 4 perks (<strong>Mastery</strong> for your own work, <strong>Guild service</strong> for sieges and cities, <strong>Workshop</strong> for helping your guild) and two <strong>capstones</strong>, of which you hold one. You may hold any number of charters.'),
  ('<strong>Unlock</strong> a charter at your side''s <strong>Royal Court</strong>: profession level 50, 200,000 gold for the first charter and 400,000 more for each further one, 1,500 Royal Reputation for each charter you would then hold (1,500 for the first, 3,000 for the second...), and the <strong>Master''s Trial</strong>: Smithing, Woodworking, Leatherworking, Tailoring, Gemcutting and Enchanting ask one exceptional (superior or better) piece of tier 7 or higher that you made yourself; the others ask 200 to 500 of their materials of tier 7 or higher.', '<strong>Відкривають</strong> хартію при <strong>Королівському дворі</strong> своєї сторони: рівень професії 50, 200 000 золота за першу хартію й на 400 000 більше за кожну наступну, 1 500 Королівської репутації за кожну хартію, яку ти тоді матимеш (1 500 за першу, 3 000 за другу...), та <strong>Іспит майстра</strong>: Ковальство, Деревообробка, Шкіряна справа, Кравецтво, Огранювання й Зачарування просять одну виняткову (добротну чи кращу) річ 7-го рівня або вище, зроблену власноруч; решта — від 200 до 500 своїх матеріалів 7-го рівня або вище.', '<strong>Unlock</strong> a charter at your side''s <strong>Royal Court</strong>: profession level 50, 200,000 gold for the first charter and 400,000 more for each further one, 1,500 Royal Reputation for each charter you would then hold (1,500 for the first, 3,000 for the second...), and the <strong>Master''s Trial</strong>: Smithing, Woodworking, Leatherworking, Tailoring, Gemcutting and Enchanting ask one exceptional (superior or better) piece of tier 7 or higher that you made yourself; the others ask 200 to 500 of their materials of tier 7 or higher.'),
  ('<strong>Raise perks</strong> at that profession''s Master in any city, one rank at a time up to 10. Rank <em>r</em> needs profession level 45 + 5<em>r</em>, gold (1,000 for rank 1, about 1.55 times more each rank), charter relics (ranks 1-3 Guild Ciphers, 4-7 Master''s Seals, 8-10 Founders'' Codex) and 5<em>r</em> of the profession''s materials of tier 6 to 10. Each perk needs the one before it in its branch at rank 1 or more.', '<strong>Підвищують вміння</strong> в Майстра цієї професії в будь-якому місті, по одному рангу аж до 10. Ранг <em>r</em> вимагає рівня професії 45 + 5<em>r</em>, золота (1 000 за 1-й ранг і приблизно в 1,55 раза більше за кожен наступний), реліквій хартій (ранги 1–3 — Цехові шифри, 4–7 — Печатки майстра, 8–10 — Кодекси засновників) і 5<em>r</em> матеріалів професії рівнів від 6 до 10. Кожне вміння вимагає попереднього вміння своєї гілки щонайменше 1-го рангу.', '<strong>Raise perks</strong> at that profession''s Master in any city, one rank at a time up to 10. Rank <em>r</em> needs profession level 45 + 5<em>r</em>, gold (1,000 for rank 1, about 1.55 times more each rank), charter relics (ranks 1-3 Guild Ciphers, 4-7 Master''s Seals, 8-10 Founders'' Codex) and 5<em>r</em> of the profession''s materials of tier 6 to 10. Each perk needs the one before it in its branch at rank 1 or more.'),
  ('<strong>Capstones</strong> need the last perk of their branch, profession level 80, 150,000 gold, 1,000 Royal Reputation and 3 Founders'' Codex. Swapping to the other later costs 50,000 gold.', '<strong>Вершини</strong> вимагають останнього вміння своєї гілки, рівня професії 80, 150 000 золота, 1 000 Королівської репутації та 3 Кодексів засновників. Змінити на іншу пізніше коштує 50 000 золота.', '<strong>Capstones</strong> need the last perk of their branch, profession level 80, 150,000 gold, 1,000 Royal Reputation and 3 Founders'' Codex. Swapping to the other later costs 50,000 gold.'),
  ('Charter perks add to the same bonuses as the Masters'' lessons, so the Masters'' and workshops'' windows show them in their numbers. Gear you craft now carries your name.', 'Вміння хартій додаються до тих самих бонусів, що й уроки Майстрів, тож вікна Майстрів і майстерень показують їх у своїх числах. Спорядження, яке ти виготовляєш, тепер має твоє ім’я.', 'Charter perks add to the same bonuses as the Masters'' lessons, so the Masters'' and workshops'' windows show them in their numbers. Gear you craft now carries your name.'),
  ('The <strong>Guild service</strong> branch and the guild capstones can be seen already; they come into force with the guild update (sieges, land battles and city building).', 'Гілку <strong>Служба гільдії</strong> й гільдійні вершини вже видно; вони почнуть діяти з оновленням гільдій (облоги, битви за землю й будівництво міст).', 'The <strong>Guild service</strong> branch and the guild capstones can be seen already; they come into force with the guild update (sieges, land battles and city building).'),
  ('made by {0}', 'виготовив(-ла) {0}', 'made by {0}'),
  ('Charters add {0}.', 'Хартії додають {0}.', 'Charters add {0}.'),
  ('Mastery', 'Майстерність', 'Mastery'),
  ('Guild service', 'Служба гільдії', 'Guild service'),
  ('Workshop', 'Майстерня', 'Workshop'),
  ('Capstones', 'Вершини', 'Capstones'),
  ('fish and ingredients', 'риби й інгредієнтів', 'fish and ingredients'),
  ('The Crown seals your charter.', 'Корона скріплює твою хартію печаткою.', 'The Crown seals your charter.'),
  ('Specialist Charters: every gathering and crafting profession (13 of them) now has a charter that makes you its specialist: a top craftsman, or the Siege Engineer, Field Medic or Master Builder a guild needs. Each charter has three branches of 4 perks (Mastery, Guild service, Workshop) and two capstones, of which you hold one.', 'Хартії фахівця: кожна збиральна й ремісницька професія (їх 13) тепер має хартію, яка робить тебе її фахівцем: першокласним ремісником або Облоговим інженером, Польовим медиком чи Майстром-будівничим, якого потребує гільдія. Кожна хартія має три гілки по 4 вміння (Майстерність, Служба гільдії, Майстерня) і дві вершини, з яких можна мати одну.', 'Specialist Charters: every gathering and crafting profession (13 of them) now has a charter that makes you its specialist: a top craftsman, or the Siege Engineer, Field Medic or Master Builder a guild needs. Each charter has three branches of 4 perks (Mastery, Guild service, Workshop) and two capstones, of which you hold one.'),
  ('Unlock a charter at your side''s Royal Court: profession level 50, 200,000 gold for your first charter and 400,000 more for each further one (200k, 600k, 1M...), 1,500 Royal Reputation for each charter you would then hold, and the Master''s Trial: gear crafters hand in one exceptional piece of tier 7 or higher that they made themselves, the others bring 200 to 500 materials of tier 7 or higher.', 'Хартію відкривають при Королівському дворі своєї сторони: рівень професії 50, 200 000 золота за першу хартію й на 400 000 більше за кожну наступну (200 тис., 600 тис., 1 млн...), 1 500 Королівської репутації за кожну хартію, яку ти тоді матимеш, та Іспит майстра: майстри спорядження здають одну виняткову річ 7-го рівня або вище, зроблену власноруч, решта приносять від 200 до 500 матеріалів 7-го рівня або вище.', 'Unlock a charter at your side''s Royal Court: profession level 50, 200,000 gold for your first charter and 400,000 more for each further one (200k, 600k, 1M...), 1,500 Royal Reputation for each charter you would then hold, and the Master''s Trial: gear crafters hand in one exceptional piece of tier 7 or higher that they made themselves, the others bring 200 to 500 materials of tier 7 or higher.'),
  ('Perks have 10 ranks and are raised at the profession''s Master in any city. A rank needs profession level 50 to 95, gold (1,000 for rank 1 up to about 52,000 for rank 10), charter relics (Guild Ciphers, then Master''s Seals, then Founders'' Codex) and the profession''s materials of tier 6 to 10. Each perk needs the one before it in its branch.', 'Вміння мають 10 рангів, їх підвищують у Майстра професії в будь-якому місті. Ранг вимагає рівня професії від 50 до 95, золота (від 1 000 за 1-й ранг до приблизно 52 000 за 10-й), реліквій хартій (спершу Цехові шифри, далі Печатки майстра, потім Кодекси засновників) і матеріалів професії рівнів від 6 до 10. Кожне вміння вимагає попереднього вміння своєї гілки.', 'Perks have 10 ranks and are raised at the profession''s Master in any city. A rank needs profession level 50 to 95, gold (1,000 for rank 1 up to about 52,000 for rank 10), charter relics (Guild Ciphers, then Master''s Seals, then Founders'' Codex) and the profession''s materials of tier 6 to 10. Each perk needs the one before it in its branch.'),
  ('Mastery perks for crafters: fewer failed crafts, more exceptional results, better quality, materials kept. For gatherers: more units per haul, finds from the next tier up, faster work and fewer ambushes at wild sites. Cooking, Alchemy, Fishing and Skinning have perks that fit their work.', 'Вміння майстерності для ремісників: менше невдалих виробів, більше виняткових, вища якість, збережені матеріали. Для збирачів: більше одиниць за здобич, знахідки рівнем вище, швидша робота й менше засідок у диких угіддях. Кулінарія, Алхімія, Рибальство й Свіжування мають вміння під свою роботу.', 'Mastery perks for crafters: fewer failed crafts, more exceptional results, better quality, materials kept. For gatherers: more units per haul, finds from the next tier up, faster work and fewer ambushes at wild sites. Cooking, Alchemy, Fishing and Skinning have perks that fit their work.'),
  ('Workshop perks: Maker''s Mark (one more bonus property on gear you make), Apprentices (your whole guild learns the profession faster), Fair Prices (lower workshop fees and aimed-craft costs), Haggler (lower auction fees on your materials) and Pack Mule (a bigger Resource Bag).', 'Вміння майстерні: Клеймо майстра (ще одна бонусна властивість на спорядженні твоєї роботи), Учні (уся твоя гільдія вчиться професії швидше), Чесні ціни (нижча плата майстерні й ціна прицільного виготовлення), Торгаш (нижчі збори аукціону за твої матеріали) і В’ючний мул (більша Сумка ресурсів).', 'Workshop perks: Maker''s Mark (one more bonus property on gear you make), Apprentices (your whole guild learns the profession faster), Fair Prices (lower workshop fees and aimed-craft costs), Haggler (lower auction fees on your materials) and Pack Mule (a bigger Resource Bag).'),
  ('Capstones: Grandmaster (exceptional gear may rise one more rarity, and one aimed craft a day has no extra cost) or Motherlode (a 2% chance that a haul is worth five) for level 80, 150,000 gold, 1,000 Royal Reputation and 3 Founders'' Codex. The Guild service branch and the guild capstones are shown already and come into force with the guild update.', 'Вершини: Великий майстер (виняткове спорядження може піднятися ще на одну рідкість, а одне прицільне виготовлення на день — без додаткової ціни) або Золота жила (2% шансу, що здобич варта п’ятьох) за рівень 80, 150 000 золота, 1 000 Королівської репутації та 3 Кодекси засновників. Гілку Служба гільдії й гільдійні вершини вже видно, а діяти вони почнуть з оновленням гільдій.', 'Capstones: Grandmaster (exceptional gear may rise one more rarity, and one aimed craft a day has no extra cost) or Motherlode (a 2% chance that a haul is worth five) for level 80, 150,000 gold, 1,000 Royal Reputation and 3 Founders'' Codex. The Guild service branch and the guild capstones are shown already and come into force with the guild update.'),
  ('Crafted gear now carries the name of the hero who made it.', 'Виготовлене спорядження тепер має ім’я героя, який його зробив.', 'Crafted gear now carries the name of the hero who made it.'),
  ('The guide has a new section on charters (Gathering & crafting tab).', 'У довіднику новий розділ про хартії (вкладка «Збирання й ремесло»).', 'The guide has a new section on charters (Gathering & crafting tab).'),
  ('{0} of tier {1}+', '{0} рівня {1}+', '{0} of tier {1}+'),
  ('{0} rises to rank {1}.', '{0} зростає до рангу {1}.', '{0} rises to rank {1}.'),
  ('The charter', 'Хартія', 'The charter'),
  ('The Crown seals your {0} charter. You are now a {1}.', 'Корона скріплює печаткою твою хартію «{0}». Тепер ти — {1}.', 'The Crown seals your {0} charter. You are now a {1}.'),
  ('You take the capstone {0}.', 'Ти береш вершину «{0}».', 'You take the capstone {0}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.25.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (10)
with t(k, uk, src) as (values
  ('e_charter_cap_have', 'Ця вершина вже твоя', 'That capstone is already yours'),
  ('e_charter_have', 'Ця хартія вже твоя', 'You already hold that charter'),
  ('e_charter_later', 'Це вміння з’явиться з оновленням гільдій', 'That perk arrives with the guild update'),
  ('e_charter_level', 'Хартія вимагає: {0}, рівень {1}', 'The charter needs {0} level {1}'),
  ('e_charter_locked', 'Спершу відкрий хартію «{0}» при Королівському дворі', 'Unlock the {0} charter at the Royal Court first'),
  ('e_charter_max', 'Це вміння вже на найвищому ранзі', 'That perk is at its top rank'),
  ('e_charter_prev', 'Спершу вивчи попереднє вміння цієї гілки', 'Learn the perk before it in this branch first'),
  ('e_charter_rep', 'Хартія вимагає {0} Королівської репутації (у тебе {1})', 'The charter needs {0} Royal Reputation (you have {1})'),
  ('e_charter_trial_item', 'Для Іспиту майстра здай одну виняткову річ 7-го рівня або вище, зроблену власноруч', 'For the Master''s Trial, hand in one exceptional piece of tier 7 or higher that you made yourself'),
  ('e_charter_unknown', 'Такої хартії немає', 'There is no such charter')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.25.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (210)
with t(k, uk, src) as (values
  ('Banner-maker', 'Прапорник', 'Banner-maker'),
  ('Field Medic', 'Польовий медик', 'Field Medic'),
  ('Harbour Provisioner', 'Портовий постачальник', 'Harbour Provisioner'),
  ('Master Builder', 'Майстер-будівничий', 'Master Builder'),
  ('Outrider', 'Розвідник-вершник', 'Outrider'),
  ('Quartermaster', 'Інтендант', 'Quartermaster'),
  ('Rune-warden', 'Охоронець рун', 'Rune-warden'),
  ('Sapper', 'Сапер', 'Sapper'),
  ('Siege Alchemist', 'Облоговий алхімік', 'Siege Alchemist'),
  ('Siege Armourer', 'Облоговий зброяр', 'Siege Armourer'),
  ('Siege Engineer', 'Облоговий інженер', 'Siege Engineer'),
  ('Trapper', 'Ловець', 'Trapper'),
  ('Ward-cutter', 'Різьбяр оберегів', 'Ward-cutter'),
  ('Clean Cuts', 'Чисті надрізи', 'Clean Cuts'),
  ('Each rank: 2% less chance to burn a dish.', 'Кожен ранг: на 2% менше шансу пригорілої страви.', 'Each rank: 2% less chance to burn a dish.'),
  ('Each rank: 2% less chance to fail a craft.', 'Кожен ранг: на 2% менше шансу зіпсувати виріб.', 'Each rank: 2% less chance to fail a craft.'),
  ('Each rank: +4% chance of one more fish on each catch.', 'Кожен ранг: +4% шансу на ще одну рибу з кожного улову.', 'Each rank: +4% chance of one more fish on each catch.'),
  ('Each rank: +4% chance of one more hide.', 'Кожен ранг: +4% шансу на ще одну шкуру.', 'Each rank: +4% chance of one more hide.'),
  ('Each rank: +4% chance of one more unit on each haul.', 'Кожен ранг: +4% шансу на ще одну одиницю з кожної здобичі.', 'Each rank: +4% chance of one more unit on each haul.'),
  ('Rich Seams', 'Багаті пласти', 'Rich Seams'),
  ('Rich Waters', 'Рибні води', 'Rich Waters'),
  ('Steady Hands', 'Тверда рука', 'Steady Hands'),
  ('Each rank: +1.5% chance of an exceptional result.', 'Кожен ранг: +1,5% шансу на винятковий результат.', 'Each rank: +1.5% chance of an exceptional result.'),
  ('Each rank: +1.5% chance of an extra portion.', 'Кожен ранг: +1,5% шансу на додаткову порцію.', 'Each rank: +1.5% chance of an extra portion.'),
  ('Each rank: +1% chance on each haul of one unit from the next tier up.', 'Кожен ранг: +1% шансу з кожної здобичі на одиницю рівнем вище.', 'Each rank: +1% chance on each haul of one unit from the next tier up.'),
  ('Each rank: +5% Fishing XP.', 'Кожен ранг: +5% досвіду Рибальства.', 'Each rank: +5% Fishing XP.'),
  ('Each rank: +5% Skinning XP.', 'Кожен ранг: +5% досвіду Свіжування.', 'Each rank: +5% Skinning XP.'),
  ('Generous Ladle', 'Щедрий ополоник', 'Generous Ladle'),
  ('Keen Eye', 'Пильне око', 'Keen Eye'),
  ('Masterwork', 'Шедевр', 'Masterwork'),
  ('Patient Angler', 'Терплячий рибалка', 'Patient Angler'),
  ('Practised Hand', 'Набита рука', 'Practised Hand'),
  ('Each rank: +2% chance of one more hide.', 'Кожен ранг: +2% шансу на ще одну шкуру.', 'Each rank: +2% chance of one more hide.'),
  ('Each rank: +3% quality on gear you make, on top of tools and lessons.', 'Кожен ранг: +3% якості спорядження твоєї роботи, понад інструменти й уроки.', 'Each rank: +3% quality on gear you make, on top of tools and lessons.'),
  ('Each rank: +5% Alchemy XP.', 'Кожен ранг: +5% досвіду Алхімії.', 'Each rank: +5% Alchemy XP.'),
  ('Each rank: +5% Cooking XP.', 'Кожен ранг: +5% досвіду Кулінарії.', 'Each rank: +5% Cooking XP.'),
  ('Each rank: gathering takes about 3% less time.', 'Кожен ранг: збирання триває приблизно на 3% менше часу.', 'Each rank: gathering takes about 3% less time.'),
  ('Quick Study', 'Швидке навчання', 'Quick Study'),
  ('Quick Work', 'Швидка робота', 'Quick Work'),
  ('Seasoned Cook', 'Досвідчений кухар', 'Seasoned Cook'),
  ('Second Hide', 'Друга шкура', 'Second Hide'),
  ('True Finish', 'Бездоганне оздоблення', 'True Finish'),
  ('Big Pot', 'Великий казан', 'Big Pot'),
  ('Each rank: +3% chance to keep the materials of a craft.', 'Кожен ранг: +3% шансу зберегти матеріали виробу.', 'Each rank: +3% chance to keep the materials of a craft.'),
  ('Each rank: +3% Skinning XP.', 'Кожен ранг: +3% досвіду Свіжування.', 'Each rank: +3% Skinning XP.'),
  ('Each rank: 6% fewer ambushes while you gather at wild sites.', 'Кожен ранг: на 6% менше засідок, поки збираєш у диких угіддях.', 'Each rank: 6% fewer ambushes while you gather at wild sites.'),
  ('Tanner''s Eye', 'Око чинбаря', 'Tanner''s Eye'),
  ('Thrift', 'Ощадливість', 'Thrift'),
  ('Wary', 'Обачність', 'Wary'),
  ('Battering Ram', 'Таран', 'Battering Ram'),
  ('Battlefield Herbs', 'Трави поля бою', 'Battlefield Herbs'),
  ('Craft fire pots. An assault with one burns the garrison for 5% more per rank.', 'Виготовляй вогняні горщики. Штурм із ним палить гарнізон на 5% сильніше за ранг.', 'Craft fire pots. An assault with one burns the garrison for 5% more per rank.'),
  ('Craft rams. An assault with a ram deals a big hit to the garrison; +6% per rank.', 'Виготовляй тарани. Штурм із тараном завдає гарнізону великого удару; +6% за ранг.', 'Craft rams. An assault with a ram deals a big hit to the garrison; +6% per rank.'),
  ('Each rank: enemy companies in a land battle lose 2% of their men in the first round.', 'Кожен ранг: ворожі роти в битві за землю втрачають 2% людей у першому раунді.', 'Each rank: enemy companies in a land battle lose 2% of their men in the first round.'),
  ('Each rank: guild city projects you work on finish 4% faster.', 'Кожен ранг: будови міста гільдії, над якими ти працюєш, завершуються на 4% швидше.', 'Each rank: guild city projects you work on finish 4% faster.'),
  ('Each rank: guild fishing huts yield 4% more.', 'Кожен ранг: рибальські хатини гільдії дають на 4% більше.', 'Each rank: guild fishing huts yield 4% more.'),
  ('Each rank: guild members in a besieged land get +2% HP.', 'Кожен ранг: члени гільдії в обложеній землі отримують +2% здоров’я.', 'Each rank: guild members in a besieged land get +2% HP.'),
  ('Each rank: guild members riding to a besieged land travel 3% faster.', 'Кожен ранг: члени гільдії, що їдуть до обложеної землі, мандрують на 3% швидше.', 'Each rank: guild members riding to a besieged land travel 3% faster.'),
  ('Each rank: guild settlements get +3% garrison HP.', 'Кожен ранг: поселення гільдії отримують +3% здоров’я гарнізону.', 'Each rank: guild settlements get +3% garrison HP.'),
  ('Each rank: heroes on your side regain 1% HP each land battle round.', 'Кожен ранг: герої твого боку відновлюють 1% здоров’я кожен раунд битви за землю.', 'Each rank: heroes on your side regain 1% HP each land battle round.'),
  ('Each rank: your guild''s garrisons take 3% less damage.', 'Кожен ранг: гарнізони твоєї гільдії отримують на 3% менше шкоди.', 'Each rank: your guild''s garrisons take 3% less damage.'),
  ('Each rank: your repair strikes in a siege restore 8% more garrison.', 'Кожен ранг: твої ремонти в облозі відновлюють на 8% більше гарнізону.', 'Each rank: your repair strikes in a siege restore 8% more garrison.'),
  ('Each rank: your side''s companies in a land battle hit 3% harder.', 'Кожен ранг: роти твого боку в битві за землю б’ють на 3% сильніше.', 'Each rank: your side''s companies in a land battle hit 3% harder.'),
  ('Fire Pots', 'Вогняні горщики', 'Fire Pots'),
  ('Fishing Fleet', 'Рибальська флотилія', 'Fishing Fleet'),
  ('Muster Kits', 'Похідні набори', 'Muster Kits'),
  ('Once per siege, weaken the defenders'' walls: 3% less garrison toughness per rank.', 'Раз за облогу послаб мури оборонців: на 3% менша стійкість гарнізону за ранг.', 'Once per siege, weaken the defenders'' walls: 3% less garrison toughness per rank.'),
  ('Siege Rations', 'Облогові пайки', 'Siege Rations'),
  ('Snare Lines', 'Ряди сильців', 'Snare Lines'),
  ('Swift Raising', 'Швидке зведення', 'Swift Raising'),
  ('Undermine', 'Підкоп', 'Undermine'),
  ('Wall Mender', 'Лагодій мурів', 'Wall Mender'),
  ('Wall Runes', 'Руни мурів', 'Wall Runes'),
  ('War Banner', 'Бойовий стяг', 'War Banner'),
  ('Ward Stones', 'Камені-обереги', 'Ward Stones'),
  ('Ballista', 'Баліста', 'Ballista'),
  ('Countermine', 'Контрпідкоп', 'Countermine'),
  ('Craft ballistae that fire each round of a land battle; +6% damage per rank.', 'Виготовляй балісти, що стріляють кожен раунд битви за землю; +6% шкоди за ранг.', 'Craft ballistae that fire each round of a land battle; +6% damage per rank.'),
  ('Each land battle round, heal the weakest ally for 2% of max HP per rank.', 'Кожен раунд битви за землю зцілюй найслабшого союзника на 2% макс. здоров’я за ранг.', 'Each land battle round, heal the weakest ally for 2% of max HP per rank.'),
  ('Each rank: 3% chance that a fallen ally gets up with 20% HP.', 'Кожен ранг: 3% шансу, що полеглий союзник підведеться з 20% здоров’я.', 'Each rank: 3% chance that a fallen ally gets up with 20% HP.'),
  ('Each rank: enemy wards and banners are 4% weaker.', 'Кожен ранг: ворожі обереги й стяги на 4% слабші.', 'Each rank: enemy wards and banners are 4% weaker.'),
  ('Each rank: engines and ranged heroes on your side hit 3% more often.', 'Кожен ранг: машини й стрільці твого боку влучають на 3% частіше.', 'Each rank: engines and ranged heroes on your side hit 3% more often.'),
  ('Each rank: guild settlements in your land get +3% garrison HP.', 'Кожен ранг: поселення гільдії у твоїй землі отримують +3% здоров’я гарнізону.', 'Each rank: guild settlements in your land get +3% garrison HP.'),
  ('Each rank: guild settlement soldiers get +1% HP.', 'Кожен ранг: вояки поселень гільдії отримують +1% здоров’я.', 'Each rank: guild settlement soldiers get +1% HP.'),
  ('Each rank: guild settlement soldiers get +2% HP.', 'Кожен ранг: вояки поселень гільдії отримують +2% здоров’я.', 'Each rank: guild settlement soldiers get +2% HP.'),
  ('Each rank: heroes on your side get +2% max HP.', 'Кожен ранг: герої твого боку отримують +2% макс. здоров’я.', 'Each rank: heroes on your side get +2% max HP.'),
  ('Each rank: heroes on your side in a land battle get +2% dodge.', 'Кожен ранг: герої твого боку в битві за землю отримують +2% ухилення.', 'Each rank: heroes on your side in a land battle get +2% dodge.'),
  ('Each rank: soldiers of your guild''s settlements in your land hit 3% harder.', 'Кожен ранг: вояки поселень твоєї гільдії у твоїй землі б’ють на 3% сильніше.', 'Each rank: soldiers of your guild''s settlements in your land hit 3% harder.'),
  ('Each rank: the lair guard your guild must beat to found an enterprise has 3% less HP.', 'Кожен ранг: вартовий лігва, якого гільдія має здолати, щоб заснувати промисел, має на 3% менше здоров’я.', 'Each rank: the lair guard your guild must beat to found an enterprise has 3% less HP.'),
  ('Each rank: when you defend, enemy undermining is 8% weaker.', 'Кожен ранг: коли ти обороняєшся, ворожий підкоп на 8% слабший.', 'Each rank: when you defend, enemy undermining is 8% weaker.'),
  ('Field Tonics', 'Польові тоніки', 'Field Tonics'),
  ('Garrison Arms', 'Зброя гарнізону', 'Garrison Arms'),
  ('Garrison Kitchens', 'Кухні гарнізону', 'Garrison Kitchens'),
  ('Lair Hunter', 'Мисливець на лігва', 'Lair Hunter'),
  ('Light Harness', 'Легка збруя', 'Light Harness'),
  ('Palisades', 'Частоколи', 'Palisades'),
  ('Prism Lenses', 'Призматичні лінзи', 'Prism Lenses'),
  ('Salted Stores', 'Солоні запаси', 'Salted Stores'),
  ('Second Wind', 'Друге дихання', 'Second Wind'),
  ('Standard Bearer', 'Знаменосець', 'Standard Bearer'),
  ('Unbinding', 'Розв’язання', 'Unbinding'),
  ('Deep Shafts', 'Глибокі шахти', 'Deep Shafts'),
  ('Each engine you bring joins the land battle as a company; +5% company HP per rank.', 'Кожна машина, яку ти приводиш, стає ротою в битві за землю; +5% здоров’я роти за ранг.', 'Each engine you bring joins the land battle as a company; +5% company HP per rank.'),
  ('Each rank: beasts your guild hunts leave 4% more hides.', 'Кожен ранг: звірі, на яких полює твоя гільдія, лишають на 4% більше шкур.', 'Each rank: beasts your guild hunts leave 4% more hides.'),
  ('Each rank: belt items heal guild allies 2% more in a land battle.', 'Кожен ранг: засоби з пояса зцілюють союзників із гільдії на 2% більше в битві за землю.', 'Each rank: belt items heal guild allies 2% more in a land battle.'),
  ('Each rank: casters on your side deal 2% more spell damage in a land battle.', 'Кожен ранг: заклиначі твого боку завдають на 2% більше шкоди чарами в битві за землю.', 'Each rank: casters on your side deal 2% more spell damage in a land battle.'),
  ('Each rank: enemy companies in a land battle hit 2% less often.', 'Кожен ранг: ворожі роти в битві за землю влучають на 2% рідше.', 'Each rank: enemy companies in a land battle hit 2% less often.'),
  ('Each rank: food you cook lasts 5% longer.', 'Кожен ранг: їжа твого приготування діє на 5% довше.', 'Each rank: food you cook lasts 5% longer.'),
  ('Each rank: guild city and settlement projects need 4% less metal.', 'Кожен ранг: будови міста й поселень гільдії потребують на 4% менше металу.', 'Each rank: guild city and settlement projects need 4% less metal.'),
  ('Each rank: guild herb gardens yield 4% more.', 'Кожен ранг: трав’яні сади гільдії дають на 4% більше.', 'Each rank: guild herb gardens yield 4% more.'),
  ('Each rank: guild heroes strike and repair 3 s sooner in a siege window.', 'Кожен ранг: герої гільдії б’ють і лагодять на 3 с раніше у вікні облоги.', 'Each rank: guild heroes strike and repair 3 s sooner in a siege window.'),
  ('Each rank: guild members'' sea crossings are 3% shorter.', 'Кожен ранг: морські переправи членів гільдії на 3% коротші.', 'Each rank: guild members'' sea crossings are 3% shorter.'),
  ('Each rank: guild mines on resource sites yield 4% more.', 'Кожен ранг: копальні гільдії в угіддях дають на 4% більше.', 'Each rank: guild mines on resource sites yield 4% more.'),
  ('Each rank: guild sawmills yield 4% more.', 'Кожен ранг: лісопилки гільдії дають на 4% більше.', 'Each rank: guild sawmills yield 4% more.'),
  ('Each rank: your guild''s settlement soldiers hit 2% harder.', 'Кожен ранг: вояки поселень твоєї гільдії б’ють на 2% сильніше.', 'Each rank: your guild''s settlement soldiers hit 2% harder.'),
  ('Engine Crews', 'Обслуга машин', 'Engine Crews'),
  ('Field Packs', 'Польові торби', 'Field Packs'),
  ('Focusing Gems', 'Фокусувальні самоцвіти', 'Focusing Gems'),
  ('Garden Steward', 'Доглядач саду', 'Garden Steward'),
  ('Gatehouse Smith', 'Коваль брами', 'Gatehouse Smith'),
  ('Guild Colours', 'Барви гільдії', 'Guild Colours'),
  ('Hearty Fare', 'Ситна їжа', 'Hearty Fare'),
  ('Rune of Haste', 'Руна поспіху', 'Rune of Haste'),
  ('Sawmill Foreman', 'Десятник лісопилки', 'Sawmill Foreman'),
  ('Sea Lanes', 'Морські шляхи', 'Sea Lanes'),
  ('Smoke Screens', 'Димові завіси', 'Smoke Screens'),
  ('Tanner''s Trade', 'Чинбарське ремесло', 'Tanner''s Trade'),
  ('Antidotes', 'Протиотрути', 'Antidotes'),
  ('Bound Essence', 'Зв’язана есенція', 'Bound Essence'),
  ('Camp Cook', 'Табірний кухар', 'Camp Cook'),
  ('Each rank: allies shrug off poison and bleeding 3% more.', 'Кожен ранг: союзники на 3% частіше скидають отруту й кровотечу.', 'Each rank: allies shrug off poison and bleeding 3% more.'),
  ('Each rank: engines take 6% less time and wood to build.', 'Кожен ранг: машини будуються на 6% швидше й з меншою кількістю деревини.', 'Each rank: engines take 6% less time and wood to build.'),
  ('Each rank: guild city projects need 4% less ore and stone.', 'Кожен ранг: будови міста гільдії потребують на 4% менше руди й каменю.', 'Each rank: guild city projects need 4% less ore and stone.'),
  ('Each rank: guild members fishing in your lands catch 3% more.', 'Кожен ранг: члени гільдії, що рибалять у твоїх землях, ловлять на 3% більше.', 'Each rank: guild members fishing in your lands catch 3% more.'),
  ('Each rank: guild mines give 3% more gems.', 'Кожен ранг: копальні гільдії дають на 3% більше самоцвітів.', 'Each rank: guild mines give 3% more gems.'),
  ('Each rank: heroes on your side in a land battle get +2% armor.', 'Кожен ранг: герої твого боку в битві за землю отримують +2% броні.', 'Each rank: heroes on your side in a land battle get +2% armor.'),
  ('Each rank: heroes on your side recover 3% more mana between rounds.', 'Кожен ранг: герої твого боку відновлюють на 3% більше мани між раундами.', 'Each rank: heroes on your side recover 3% more mana between rounds.'),
  ('Each rank: heroes on your side regain 1% mana each land battle round.', 'Кожен ранг: герої твого боку відновлюють 1% мани кожен раунд битви за землю.', 'Each rank: heroes on your side regain 1% mana each land battle round.'),
  ('Each rank: potions you craft are 3% stronger.', 'Кожен ранг: зілля твого виготовлення на 3% сильніші.', 'Each rank: potions you craft are 3% stronger.'),
  ('Each rank: you dodge 3% more in a land battle.', 'Кожен ранг: ти ухиляєшся на 3% більше в битві за землю.', 'Each rank: you dodge 3% more in a land battle.'),
  ('Each rank: your enchantments succeed 3% more often.', 'Кожен ранг: твої зачарування вдаються на 3% частіше.', 'Each rank: your enchantments succeed 3% more often.'),
  ('Each rank: your side sees the enemy muster earlier and gets 10 s more to muster.', 'Кожен ранг: твій бік раніше бачить збір ворога й має на 10 с більше на збір.', 'Each rank: your side sees the enemy muster earlier and gets 10 s more to muster.'),
  ('Field Forge', 'Польова кузня', 'Field Forge'),
  ('Gem Tithe', 'Десятина самоцвітів', 'Gem Tithe'),
  ('Hunter''s Cover', 'Мисливська схованка', 'Hunter''s Cover'),
  ('Net Haul', 'Улов неводом', 'Net Haul'),
  ('Ore Tithe', 'Рудна десятина', 'Ore Tithe'),
  ('Potent Brews', 'Міцні настої', 'Potent Brews'),
  ('Quick Assembly', 'Швидке складання', 'Quick Assembly'),
  ('Scaffolds', 'Риштування', 'Scaffolds'),
  ('Scouts', 'Розвідники', 'Scouts'),
  ('Tents and Bedrolls', 'Намети й підстилки', 'Tents and Bedrolls'),
  ('Your guild city can run one more project at once at ranks 5 and 10.', 'На 5-му й 10-му рангах місто твоєї гільдії може вести ще одну будову одночасно.', 'Your guild city can run one more project at once at ranks 5 and 10.'),
  ('Bulk Brewing', 'Варіння гуртом', 'Bulk Brewing'),
  ('Each rank: +1% chance that a brew comes out twice.', 'Кожен ранг: +1% шансу, що настій вийде вдвічі.', 'Each rank: +1% chance that a brew comes out twice.'),
  ('Guild members order materials from you at the Guild Hall. Each rank: +4% profession XP on contracts.', 'Члени гільдії замовляють у тебе матеріали в залі гільдії. Кожен ранг: +4% досвіду професії за контракти.', 'Guild members order materials from you at the Guild Hall. Each rank: +4% profession XP on contracts.'),
  ('House Recipes', 'Домашні рецепти', 'House Recipes'),
  ('Maker''s Mark', 'Клеймо майстра', 'Maker''s Mark'),
  ('Supply Contracts', 'Контракти на постачання', 'Supply Contracts'),
  ('Your gear carries your name. Each rank: +2% chance of one more bonus property on gear you make.', 'Твоє спорядження має твоє ім’я. Кожен ранг: +2% шансу на ще одну бонусну властивість на спорядженні твоєї роботи.', 'Your gear carries your name. Each rank: +2% chance of one more bonus property on gear you make.'),
  ('Apprentices', 'Учні', 'Apprentices'),
  ('Each rank: everyone in your guild learns this profession 2% faster (the best teacher in the guild counts).', 'Кожен ранг: усі у твоїй гільдії вчаться цієї професії на 2% швидше (рахується найкращий учитель гільдії).', 'Each rank: everyone in your guild learns this profession 2% faster (the best teacher in the guild counts).'),
  ('Guild members order pieces from you at the Guild Hall. Each rank: +4% profession XP on orders.', 'Члени гільдії замовляють у тебе речі в залі гільдії. Кожен ранг: +4% досвіду професії за замовлення.', 'Guild members order pieces from you at the Guild Hall. Each rank: +4% profession XP on orders.'),
  ('Work Orders', 'Замовлення', 'Work Orders'),
  ('Each rank: 5% lower auction listing fee on this profession''s materials.', 'Кожен ранг: на 5% нижчий збір за виставлення на аукціон матеріалів цієї професії.', 'Each rank: 5% lower auction listing fee on this profession''s materials.'),
  ('Haggler', 'Торгаш', 'Haggler'),
  ('Each rank: +150 Resource Bag capacity.', 'Кожен ранг: +150 місткості Сумки ресурсів.', 'Each rank: +150 Resource Bag capacity.'),
  ('Each rank: +3% Cooking XP.', 'Кожен ранг: +3% досвіду Кулінарії.', 'Each rank: +3% Cooking XP.'),
  ('Each rank: the workshop''s gold fee and the extra cost of aimed crafts are 3% lower.', 'Кожен ранг: плата майстерні золотом і додаткова ціна прицільних виробів на 3% нижчі.', 'Each rank: the workshop''s gold fee and the extra cost of aimed crafts are 3% lower.'),
  ('Fair Prices', 'Чесні ціни', 'Fair Prices'),
  ('Kitchen Lore', 'Кухонна мудрість', 'Kitchen Lore'),
  ('Pack Mule', 'В’ючний мул', 'Pack Mule'),
  ('+10% chance of an extra portion.', '+10% шансу на додаткову порцію.', '+10% chance of an extra portion.'),
  ('+10% chance that a brew comes out twice.', '+10% шансу, що настій вийде вдвічі.', '+10% chance that a brew comes out twice.'),
  ('+25% chance of one more fish on each catch.', '+25% шансу на ще одну рибу з кожного улову.', '+25% chance of one more fish on each catch.'),
  ('+25% chance of one more hide.', '+25% шансу на ще одну шкуру.', '+25% chance of one more hide.'),
  ('Each haul has a 2% chance to be a jackpot worth five.', 'Кожна здобич має 2% шансу стати скарбом, вартим п’ятьох.', 'Each haul has a 2% chance to be a jackpot worth five.'),
  ('Exceptional gear has a 25% chance to rise one more rarity, and once a day one aimed craft has no extra cost.', 'Виняткове спорядження має 25% шансу піднятися ще на одну рідкість, а раз на день одне прицільне виготовлення — без додаткової ціни.', 'Exceptional gear has a 25% chance to rise one more rarity, and once a day one aimed craft has no extra cost.'),
  ('Grand Alchemist', 'Великий алхімік', 'Grand Alchemist'),
  ('Grand Chef', 'Великий кухар', 'Grand Chef'),
  ('Grandmaster', 'Великий майстер', 'Grandmaster'),
  ('Master Angler', 'Майстер-рибалка', 'Master Angler'),
  ('Master Skinner', 'Майстер-свіжувальник', 'Master Skinner'),
  ('Motherlode', 'Золота жила', 'Motherlode'),
  ('After your side wins a siege or land battle, everyone on it gets +10% XP and gold for an hour.', 'Коли твій бік виграє облогу чи битву за землю, усі на ньому отримують +10% досвіду й золота на годину.', 'After your side wins a siege or land battle, everyone on it gets +10% XP and gold for an hour.'),
  ('Attackers striking your guild''s garrison take back 5% of the damage they deal.', 'Нападники, що б’ють гарнізон твоєї гільдії, отримують назад 5% завданої шкоди.', 'Attackers striking your guild''s garrison take back 5% of the damage they deal.'),
  ('Bastion Crystal', 'Кристал бастіону', 'Bastion Crystal'),
  ('Beast Pit', 'Звірина яма', 'Beast Pit'),
  ('Breaker of Gates', 'Трощитель брам', 'Breaker of Gates'),
  ('Collapse', 'Обвал', 'Collapse'),
  ('Craft trebuchets that strike the garrison from the next land over, once per siege window.', 'Виготовляй требушети, що б’ють гарнізон із сусідньої землі раз за вікно облоги.', 'Craft trebuchets that strike the garrison from the next land over, once per siege window.'),
  ('Fire-pot assaults ignore the wall bonus and halve the defenders'' repairs for one minute.', 'Штурми з вогняними горщиками нехтують бонусом мурів і вдвічі зменшують ремонти оборонців на хвилину.', 'Fire-pot assaults ignore the wall bonus and halve the defenders'' repairs for one minute.'),
  ('Guild heroes standing in any harbour may join a land battle in a coastal land.', 'Герої гільдії в будь-якій гавані можуть приєднатися до битви за прибережну землю.', 'Guild heroes standing in any harbour may join a land battle in a coastal land.'),
  ('Landing Party', 'Десант', 'Landing Party'),
  ('Lifeline', 'Рятівна нитка', 'Lifeline'),
  ('Once a day, finish a guild city project at once when a quarter or less of its time is left.', 'Раз на день миттю заверши будову міста гільдії, коли до кінця лишилася чверть часу чи менше.', 'Once a day, finish a guild city project at once when a quarter or less of its time is left.'),
  ('Once per land battle, every fallen hero on your side gets up with 25% HP.', 'Раз за битву за землю кожен полеглий герой твого боку підводиться з 25% здоров’я.', 'Once per land battle, every fallen hero on your side gets up with 25% HP.'),
  ('Once per land battle, raise your side''s broken companies back with 30% of their men.', 'Раз за битву за землю підніми розбиті роти свого боку з 30% людей.', 'Once per land battle, raise your side''s broken companies back with 30% of their men.'),
  ('Once per siege, release a caught beast into the land battle as a company.', 'Раз за облогу випусти спійманого звіра в битву за землю як роту.', 'Once per siege, release a caught beast into the land battle as a company.'),
  ('Once per siege, the defending garrison cannot drop below 10% for two minutes.', 'Раз за облогу гарнізон оборонців не може впасти нижче 10% протягом двох хвилин.', 'Once per siege, the defending garrison cannot drop below 10% for two minutes.'),
  ('Once per siege, your undermine also strikes 10% of the garrison''s HP at once.', 'Раз за облогу твій підкоп ще й одразу знімає 10% здоров’я гарнізону.', 'Once per siege, your undermine also strikes 10% of the garrison''s HP at once.'),
  ('Outriders', 'Роз’їзди', 'Outriders'),
  ('Raised Overnight', 'Зведено за ніч', 'Raised Overnight'),
  ('Rally', 'Згуртування', 'Rally'),
  ('Rune of Thorns', 'Руна терну', 'Rune of Thorns'),
  ('Trebuchet', 'Требушет', 'Trebuchet'),
  ('Victory Feast', 'Бенкет перемоги', 'Victory Feast'),
  ('Wildfire', 'Дикий вогонь', 'Wildfire'),
  ('Your assault strikes deal double garrison damage and ignore a fortress''s wall bonus.', 'Твої штурмові удари завдають гарнізону подвійної шкоди й нехтують бонусом мурів фортеці.', 'Your assault strikes deal double garrison damage and ignore a fortress''s wall bonus.'),
  ('Your guild''s away heroes in a land battle fight with their full skill list and +15% HP.', 'Відсутні герої твоєї гільдії в битві за землю б’ються з усіма своїми вміннями й +15% здоров’я.', 'Your guild''s away heroes in a land battle fight with their full skill list and +15% HP.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.25.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
