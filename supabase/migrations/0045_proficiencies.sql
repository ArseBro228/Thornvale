-- v0.6.3: proficiencies (Arsen's ask, stage 9 of the big overhaul). All numbers are guesses to tune.
--
-- * 22 passive proficiencies, levels 0-100, that grow with use:
--   gathering (mining, woodcutting, herbalism, skinning), crafting (smithing, woodworking, leatherworking,
--   tailoring, alchemy, gemcutting), weapons (blades, blunt, polearms, bows, quarterstaves, magic staves,
--   wands, grimoires) and armor (robes, light, medium, heavy). Accessories, shields and arrows need none.
-- * XP: 5 x level^2 to reach a level. Gathering +1 a try, +4 x tier on success. Skinning +2 x tier per
--   hide a monster leaves. Crafting +3 x tier per piece (materials +1 x tier). A won fight gives the
--   weapons you hold +2 x the monster's tier, and each armor type you wear +1 x tier.
-- * Requirements by tier (1-7): weapons, armor and tools need 0/5/10/20/30/40/50 in their proficiency;
--   Workshop patterns too (materials 0/3/6/12/18/24/30). Freedom stays: any place may still be
--   gathered with any tool you can hold, or none.
-- * Bonuses: gathering +0.4% chance per level and +1 to the haul from 25 levels above the tier's need;
--   skinning +0.3% hide chance per level.
-- * Existing heroes start with the proficiency each piece they wear needs, so nobody is stripped.

create table public.proficiencies (
  id    text primary key,
  name  text not null,
  kind  text not null check (kind in ('gathering', 'crafting', 'weapon', 'armor')),
  blurb text not null,
  sort  int  not null
);
insert into public.proficiencies (id, name, kind, blurb, sort) values
  ('mining', 'Mining', 'gathering', 'Ore and gems from the mines. Needed for better pickaxes.', 1),
  ('woodcutting', 'Woodcutting', 'gathering', 'Logs from the timberwoods. Needed for better woodaxes.', 2),
  ('herbalism', 'Herbalism', 'gathering', 'Herbs from the glades. Needed for better sickles.', 3),
  ('skinning', 'Skinning', 'gathering', 'More hides from the beasts you kill.', 4),
  ('smithing', 'Smithing', 'crafting', 'Ingots, metal weapons, shields, heavy armor and tools.', 10),
  ('woodworking', 'Woodworking', 'crafting', 'Planks, bows, staves, wands, quarterstaves and arrows.', 11),
  ('leatherworking', 'Leatherworking', 'crafting', 'Leather, light and medium armor.', 12),
  ('tailoring', 'Tailoring', 'crafting', 'Robes and grimoires.', 13),
  ('alchemy', 'Alchemy', 'crafting', 'Bandages, draughts and mana potions.', 14),
  ('gemcutting', 'Gemcutting', 'crafting', 'Cut gems for magic gear.', 15),
  ('blades', 'Blades', 'weapon', 'Swords, greatswords, daggers and warpicks.', 20),
  ('blunt', 'Blunt weapons', 'weapon', 'Maces and mauls.', 21),
  ('polearms', 'Polearms', 'weapon', 'Spears and halberds.', 22),
  ('bows', 'Bows', 'weapon', 'Every kind of bow.', 23),
  ('quarterstaves', 'Quarterstaves', 'weapon', 'Plain fighting staves.', 24),
  ('magic_staves', 'Magic staves', 'weapon', 'Staves that channel spells.', 25),
  ('wands', 'Wands', 'weapon', 'Wands and their arcane bolts.', 26),
  ('grimoires', 'Grimoires', 'weapon', 'Spellbooks held in the hand.', 27),
  ('robes', 'Robes', 'armor', 'Cloth for casters.', 30),
  ('light_armor', 'Light armor', 'armor', 'Leathers that let you move.', 31),
  ('medium_armor', 'Medium armor', 'armor', 'Mail and studded leather.', 32),
  ('heavy_armor', 'Heavy armor', 'armor', 'Plate. Slow, and very hard to cut through.', 33);

create table public.character_proficiencies (
  character_id uuid not null references public.characters(id) on delete cascade,
  prof_id      text not null references public.proficiencies(id),
  xp           int  not null default 0 check (xp >= 0),
  primary key (character_id, prof_id)
);
alter table public.proficiencies enable row level security;
alter table public.character_proficiencies enable row level security;
create policy "content is public" on public.proficiencies for select using (true);
create policy "own proficiencies" on public.character_proficiencies for select to authenticated
  using (character_id in (select id from public.characters where user_id = auth.uid()));
grant select on public.proficiencies to anon, authenticated;
grant select on public.character_proficiencies to authenticated;

create or replace function public.prof_xp_for(p_level int) returns int language sql immutable as $$ select 5 * p_level * p_level $$;
create or replace function public.prof_level_of(p_xp int) returns int language sql immutable as $$
  select least(100, floor(sqrt(greatest(p_xp, 0) / 5.0))::int)
$$;
create or replace function public.prof_level(cid uuid, p_prof text) returns int
language sql stable security definer set search_path = public as $$
  select case when p_prof is null then 100
              else coalesce((select public.prof_level_of(xp) from public.character_proficiencies where character_id = cid and prof_id = p_prof), 0) end
$$;
create or replace function public.prof_need(p_tier int) returns int language sql immutable as $$
  select (array[0, 5, 10, 20, 30, 40, 50])[least(7, greatest(1, p_tier))]
$$;
create or replace function public.prof_gain(cid uuid, p_prof text, p_xp int) returns void
language plpgsql security definer set search_path = public as $$
declare before int; after int;
begin
  if p_prof is null or p_xp <= 0 then return; end if;
  select xp into before from public.character_proficiencies where character_id = cid and prof_id = p_prof;
  insert into public.character_proficiencies (character_id, prof_id, xp) values (cid, p_prof, least(p_xp, public.prof_xp_for(100)))
  on conflict (character_id, prof_id) do update set xp = least(public.prof_xp_for(100), character_proficiencies.xp + p_xp)
  returning xp into after;
  if public.prof_level_of(after) > public.prof_level_of(coalesce(before, 0)) then
    perform public.write_log(cid, 'info', format('%s rises to %s.', (select name from public.proficiencies where id = p_prof), public.prof_level_of(after)));
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- What needs which proficiency
-- ---------------------------------------------------------------------------

alter table public.item_templates add column prof text references public.proficiencies(id);
alter table public.item_templates add column prof_level int not null default 0;

update public.item_templates t set prof = case
    when t.wtype in ('slash1','slash2','pierce1','pierce2') then 'blades'
    when t.wtype in ('blunt1','blunt2') then 'blunt'
    when t.wtype in ('pole1','pole2') then 'polearms'
    when t.wtype = 'bow' then 'bows'
    when t.wtype = 'qstaff' then 'quarterstaves'
    when t.wtype = 'staff' then 'magic_staves'
    when t.wtype = 'wand' then 'wands'
    when t.wtype = 'grimoire' then 'grimoires'
    when t.armor_type = 'robe' then 'robes'
    when t.armor_type = 'light' then 'light_armor'
    when t.armor_type = 'medium' then 'medium_armor'
    when t.armor_type = 'heavy' then 'heavy_armor'
    when t.tool_kind = 'pick' then 'mining'
    when t.tool_kind = 'axe' then 'woodcutting'
    when t.tool_kind = 'sickle' then 'herbalism' end;
update public.item_templates set prof_level = case when slot = 'tool' then public.prof_need(tool_tier) else public.prof_need(public.level_tier(min_level)) end
 where prof is not null;

alter table public.recipes add column prof text references public.proficiencies(id);
alter table public.recipes add column prof_level int not null default 0;
update public.recipes r set prof = case
    when r.kind = 'material' then case split_part(r.out_id, '_', 1) when 'ingot' then 'smithing' when 'plank' then 'woodworking'
                                        when 'leather' then 'leatherworking' else 'gemcutting' end
    when r.kind = 'tool' then 'smithing'
    when r.kind = 'medicine' then 'alchemy'
    when r.kind = 'ammo' then 'woodworking'
    else (select case
            when t.slot = 'shield' or t.armor_type = 'heavy' or t.wtype in ('slash1','slash2','pierce1','pierce2','blunt1','blunt2','pole1','pole2') then 'smithing'
            when t.wtype in ('qstaff','bow','staff','wand') then 'woodworking'
            when t.wtype = 'grimoire' or t.armor_type = 'robe' then 'tailoring'
            else 'leatherworking' end
          from public.item_templates t where t.id = r.out_id) end;
update public.recipes set prof_level = case when kind = 'material' then (array[0, 3, 6, 12, 18, 24, 30])[tier] else public.prof_need(tier) end;

-- Nobody loses what they wear: existing heroes get the proficiency their worn gear needs.
insert into public.character_proficiencies (character_id, prof_id, xp)
select i.character_id, t.prof, max(public.prof_xp_for(t.prof_level))
  from public.inventory i join public.item_templates t on t.id = i.item_id
 where i.equipped and t.prof is not null and t.prof_level > 0
 group by 1, 2
on conflict (character_id, prof_id) do update set xp = greatest(character_proficiencies.xp, excluded.xp);

-- ---------------------------------------------------------------------------
-- Equipping
-- ---------------------------------------------------------------------------

create or replace function public.gear_req_error(cid uuid, t public.item_templates) returns text
language plpgsql stable security definer set search_path = public as $$
declare s record; miss text[] := '{}';
begin
  select * into s from public.char_stats(cid);
  if t.req_str > s.str then miss := miss || format('%s Strength', t.req_str); end if;
  if t.req_agi > s.agi then miss := miss || format('%s Agility', t.req_agi); end if;
  if t.req_int > s.intellect then miss := miss || format('%s Intellect', t.req_int); end if;
  if t.prof is not null and public.prof_level(cid, t.prof) < t.prof_level then
    miss := miss || format('%s %s', (select name from public.proficiencies where id = t.prof), t.prof_level);
  end if;
  if cardinality(miss) = 0 then return null; end if;
  return format('You need %s for the %s', array_to_string(miss, ' and '), t.name);
end $$;

-- ---------------------------------------------------------------------------
-- Gathering
-- ---------------------------------------------------------------------------

create or replace function public.gather_prof(p_gather text) returns text language sql immutable as $$
  select case p_gather when 'mine' then 'mining' when 'forest' then 'woodcutting' else 'herbalism' end
$$;

-- Only tools you can handle (Strength/Agility and proficiency) are taken.
create or replace function public.gather_tool(cid uuid, p_kind text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((
    select jsonb_build_object('name', t.name, 'tier', case when t.tool_kind = p_kind then t.tool_tier else t.tool_tier - 2 end,
                              'right', t.tool_kind = p_kind)
      from public.inventory i join public.item_templates t on t.id = i.item_id
      cross join lateral public.char_stats(cid) cs
     where i.character_id = cid and t.slot = 'tool'
       and cs.str >= t.req_str and cs.agi >= t.req_agi
       and public.prof_level(cid, t.prof) >= t.prof_level
     order by case when t.tool_kind = p_kind then t.tool_tier else t.tool_tier - 2 end desc
     limit 1), jsonb_build_object('name', 'your bare hands', 'tier', 0, 'right', false))
$$;

create or replace function public.gather_odds(cid uuid, p_gather text, p_tier int) returns numeric
language sql stable security definer set search_path = public as $$
  select least(0.97, public.gather_chance((public.gather_tool(cid, public.gather_kind_tool(p_gather)) ->> 'tier')::int, p_tier)
                     + 0.004 * public.prof_level(cid, public.gather_prof(p_gather)))
$$;

create or replace function public.gather_finish(cid uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare c public.characters; z public.zones; tool jsonb; tt int; p numeric; n int; got int; gem int := 0; rk text; at timestamptz;
  pr text; pl int;
begin
  select * into c from public.characters where id = cid;
  select * into z from public.zones where id = c.action_zone;
  at := c.action_ends_at;
  update public.characters set action = null, action_zone = null, action_started_at = null, action_ends_at = null where id = cid;
  if z.gather is null then return false; end if;
  tool := public.gather_tool(cid, public.gather_kind_tool(z.gather));
  tt := (tool ->> 'tier')::int;
  pr := public.gather_prof(z.gather);
  pl := public.prof_level(cid, pr);
  p := public.gather_odds(cid, z.gather, z.gather_tier);
  rk := case z.gather when 'mine' then 'ore' when 'forest' then 'wood' else 'herb' end;
  if random() < p then
    n := 1 + floor(random() * (1 + greatest(0, tt - z.gather_tier)))::int + (pl >= public.prof_need(z.gather_tier) + 25)::int;
    got := public.res_add(cid, rk || '_' || z.gather_tier, n);
    if z.gather = 'mine' and random() < 0.15 then gem := public.res_add(cid, 'gem_' || z.gather_tier, 1); end if;
    perform public.prof_gain(cid, pr, 4 * z.gather_tier);
    if c.gather_left is null or c.gather_left = 0 then
      perform public.write_log(cid, 'loot', format('You gather %s × %s%s with %s.', got,
        (select name from public.resources where id = rk || '_' || z.gather_tier),
        case when gem > 0 then format(' and a %s', (select name from public.resources where id = 'gem_' || z.gather_tier)) else '' end,
        tool ->> 'name'));
    end if;
  else
    perform public.prof_gain(cid, pr, 1);
    if c.gather_left is null or c.gather_left = 0 then
      perform public.write_log(cid, 'info', format('You come away empty-handed (%s%% chance with %s).', round(p * 100), tool ->> 'name'));
    end if;
  end if;
  if coalesce(c.gather_left, 0) > 0 and public.res_used(cid) < public.res_cap() then
    update public.characters set gather_left = gather_left - 1 where id = cid;
    perform public.gather_begin(cid, at);
    return true;
  end if;
  update public.characters set gather_left = null where id = cid;
  return false;
end $$;

-- ---------------------------------------------------------------------------
-- Fights: weapon and armor practice, skinning
-- ---------------------------------------------------------------------------

create or replace function public.battle_material_drop() returns trigger
language plpgsql security definer set search_path = public as $$
declare rid text; tier int; sk int; pr text;
begin
  if old.status <> 'active' or new.status <> 'won' then return new; end if;
  tier := public.level_tier(coalesce(new.monster_level, 1));
  -- practice with what you hold and wear
  for pr in select distinct t.prof from public.inventory i join public.item_templates t on t.id = i.item_id
             where i.character_id = new.character_id and i.equipped and t.slot = 'weapon' and t.prof is not null loop
    perform public.prof_gain(new.character_id, pr, 2 * tier);
  end loop;
  for pr in select distinct t.prof from public.inventory i join public.item_templates t on t.id = i.item_id
             where i.character_id = new.character_id and i.equipped and t.armor_type is not null and t.prof is not null loop
    perform public.prof_gain(new.character_id, pr, tier);
  end loop;
  if new.settlement_id is not null then return new; end if;
  if coalesce(new.m_dmg_type, 'physical') in ('physical', 'poison') then
    sk := public.prof_level(new.character_id, 'skinning');
    if random() < 0.35 + 0.003 * sk then rid := 'hide_' || tier; end if;
  elsif random() < 0.25 then
    rid := 'gem_' || tier;
  end if;
  if rid is not null and public.res_add(new.character_id, rid, 1) > 0 then
    if rid like 'hide_%' then perform public.prof_gain(new.character_id, 'skinning', 2 * tier); end if;
    if new.mode <> 'auto' then
      perform public.write_log(new.character_id, 'loot', format('You take %s from the %s.', (select name from public.resources where id = rid), new.monster_name));
    end if;
  end if;
  return new;
end $$;

-- ---------------------------------------------------------------------------
-- Crafting
-- ---------------------------------------------------------------------------

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $p$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $p$;

select pg_temp.patch('public.craft(text,integer)'::regprocedure,
  $a$  if r.id is null then raise exception 'Tilda has no pattern for that'; end if;$a$,
  $b$  if r.id is null then raise exception 'Tilda has no pattern for that'; end if;
  if r.prof is not null and public.prof_level(c.id, r.prof) < r.prof_level then
    raise exception 'You need % % to make that (you have %)', (select name from public.proficiencies where id = r.prof), r.prof_level,
      public.prof_level(c.id, r.prof);
  end if;$b$);
select pg_temp.patch('public.craft(text,integer)'::regprocedure,
  $a$  perform public.write_log(c.id, 'loot', format('You make %s%s at the Workshop.',$a$,
  $b$  perform public.prof_gain(c.id, r.prof, case when r.kind = 'material' then r.tier else 3 * r.tier end * n);
  perform public.write_log(c.id, 'loot', format('You make %s%s at the Workshop.',$b$);

-- State: proficiencies, and gathering odds with them.
select pg_temp.patch('public.get_my_state()'::regprocedure,
  $a$'chance', public.gather_chance((public.gather_tool(c.id, public.gather_kind_tool(z.gather)) ->> 'tier')::int, z.gather_tier))$a$,
  $b$'chance', public.gather_odds(c.id, z.gather, z.gather_tier))$b$);
select pg_temp.patch('public.get_my_state()'::regprocedure,
  $a$                                         'res_cap', public.res_cap(),$a$,
  $b$                                         'res_cap', public.res_cap(),
                                         'profs', (select coalesce(jsonb_object_agg(prof_id, xp), '{}'::jsonb)
                                                     from public.character_proficiencies where character_id = c.id),$b$);

revoke execute on function public.prof_level(uuid, text), public.prof_gain(uuid, text, int), public.gather_odds(uuid, text, int)
  from public, anon, authenticated;

select public.system_chat('Proficiencies: 22 skills that grow as you gather, craft, fight and wear armor. Better weapons, armor, tools and Workshop patterns now need them.');
