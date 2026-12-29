-- v0.43.6: crossbows shoot crafted bolts, three guns shoot crafted shot, and ammunition adds its damage.
--
-- * The quiver becomes the ammunition slot: arrows, bolts and shot (character_arrows as before; every kind of
--   ammunition is an item of the slot 'arrows' with an ammo_kind).
-- * A weapon type says what it shoots (weapon_types.ammo_kind): bow arrows, crossbow bolts, pistol, musket and
--   blunderbuss shot. With none of them such a weapon hits for 60%, as an empty bow always did.
-- * Since v0.9.8 the attack of an arrow cancelled out of the hero's attack (it stood in gear.raw_atk and not in the
--   sum of the worn pieces). It counts now, and bows and crossbows give up the attack of the plain ammunition of
--   their level: with that loaded they hit exactly as hard as before.
-- * Whoever owns a crossbow, and every Artificer, gets 5,000 bolts once. A new Artificer starts with 1,000.
--
-- It runs in one transaction and may be run again. The numbers are guesses to tune.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;
-- Several places of one function at once, where it is whole only with all of them.
drop function if exists pg_temp.patch_all(regprocedure, text[]);
create or replace function pg_temp.patch_all(fn regprocedure, pairs text[]) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); was text := src; i int;
begin
  for i in 1 .. array_length(pairs, 1) by 2 loop
    if position(pairs[i + 1] in src) > 0 then continue; end if;
    if position(pairs[i] in src) = 0 then raise exception 'patch: % does not contain %', fn, pairs[i]; end if;
    src := replace(src, pairs[i], pairs[i + 1]);
  end loop;
  if src <> was then execute src; end if;
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. What locks tables (first here, because everything below needs the new columns)
-- ------------------------------------------------------------------------------------------------
do $$
declare n int := 0;
begin
  loop
    begin
      lock table public.characters, public.item_templates, public.weapon_types in access exclusive mode nowait;
      exit;
    exception when lock_not_available then
      n := n + 1;
      if n > 300 then raise exception 'The game was busy all the time. Nothing was changed: try again in a quieter moment'; end if;
      perform pg_sleep(0.1);
    end;
  end loop;
end $$;
alter table public.item_templates add column if not exists ammo_kind text;
alter table public.weapon_types add column if not exists ammo_kind text;
alter table public.characters add column if not exists bolt_pick text references public.item_templates(id) on delete set null;
alter table public.characters add column if not exists shot_pick text references public.item_templates(id) on delete set null;
alter table public.item_templates drop constraint if exists item_templates_ammo_kind_check;
alter table public.item_templates add constraint item_templates_ammo_kind_check check (ammo_kind in ('arrow', 'bolt', 'shot'));
alter table public.weapon_types drop constraint if exists weapon_types_ammo_kind_check;
alter table public.weapon_types add constraint weapon_types_ammo_kind_check check (ammo_kind in ('arrow', 'bolt', 'shot'));

-- Has this database had the change of the old weapons already? (Asked before anything marks it.)
drop table if exists pg_temp.ranged_first;
create temp table ranged_first as select exists (select 1 from public.weapon_types where id = 'crossbow' and ammo_kind is null) as first;
update public.item_templates set ammo_kind = 'arrow' where slot = 'arrows' and ammo_kind is null;

-- The attack of the plain ammunition of a level: the best of the arrow ladder at or below it.
create or replace function public.plain_ammo_atk(p_level int) returns int language sql stable set search_path = public as $$
  select coalesce(max(t.atk), 0)::int from public.item_templates t where public.arrow_no(t.id) is not null and t.min_level <= p_level
$$;
revoke all on function public.plain_ammo_atk(int) from public, anon, authenticated;

-- ------------------------------------------------------------------------------------------------
-- 2. The weapons and the skill for guns
-- ------------------------------------------------------------------------------------------------
insert into public.proficiencies (id, name, kind, blurb, sort) values
('firearms', 'Firearms', 'weapon', 'Pistols, muskets and blunderbusses.', 39)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, blurb = excluded.blurb, sort = excluded.sort;

insert into public.weapon_types (id, name, family, hands, offensive, magic, crit, dbl, dodge, pierce, stun, speed_mult, reach, blurb, sort, scale, far, near, brace, opening, parting) values
('pistol', 'Pistol', 'firearm', 1, true, false, 0.05, 0, 0, 0, 0, 1, 3, 'One hand. Shoots from your ammunition slot with Dexterity from 3 steps. +5% crit, and falling back looses a parting shot at 50%. Goes with another pistol, a shield or a grimoire. Needs shot.', 29, 'dex', 0, 0, 0, 0, 0.5),
('musket', 'Musket', 'firearm', 2, true, false, 0, 0, 0, 0.3, 0, 0.8, 7, 'Two hands. A slow, heavy shot: reach 7, ignores 30% of physical resistance, 20% slower. You open every fight 2 steps further away. Long shot: +10% damage from 4 steps or more. Point blank: 15% less at 1 step or closer. Needs shot.', 30, 'dex', 0.10, 0.15, 0, 2, 0),
('blunderbuss', 'Blunderbuss', 'firearm', 2, true, false, 0, 0, 0, 0, 0.1, 0.85, 3, 'Two hands. Reach 3. Point blank: 25% more at 1 step or closer. 10% chance to stun, 15% slower, and falling back looses a parting shot at 50%. Needs shot.', 31, 'dex', 0, -0.25, 0, 0, 0.5)
on conflict (id) do update set name = excluded.name, family = excluded.family, hands = excluded.hands, offensive = excluded.offensive, magic = excluded.magic, crit = excluded.crit, dbl = excluded.dbl, dodge = excluded.dodge, pierce = excluded.pierce, stun = excluded.stun, speed_mult = excluded.speed_mult, reach = excluded.reach, blurb = excluded.blurb, sort = excluded.sort, scale = excluded.scale, far = excluded.far, near = excluded.near, brace = excluded.brace, opening = excluded.opening, parting = excluded.parting;

update public.weapon_types set ammo_kind = 'arrow', blurb = 'Held in both hands; your ammunition slot feeds it. +2% crit, reach 7, and you open every fight 2 steps further away. Long shot: +15% damage from 4 steps or more. Point blank: 10% less at 1 step or closer. Falling back looses a parting shot at 50%. Needs arrows.' where id = 'bow';
update public.weapon_types set ammo_kind = 'bolt', blurb = 'Two-handed. It hits with Dexterity from 4 steps and ignores 20% of physical resistance, 5% slower. You open every fight 1 step further away, and falling back looses a parting bolt at 50%. Needs bolts.' where id = 'crossbow';
update public.weapon_types set ammo_kind = 'shot' where id in ('pistol', 'musket', 'blunderbuss');

-- ------------------------------------------------------------------------------------------------
-- 3. Bolts and shot: nineteen of each, as strong as the arrows, made and never sold
-- ------------------------------------------------------------------------------------------------
drop table if exists pg_temp.new_ammo;
create temp table new_ammo (s text primary key, bolt text, shot text, flavor text);
insert into new_ammo values   -- flavor: the shot's own, or null where the arrow's words fit it too
  ('rough', 'Case of Rough Bolts', 'Pouch of Rough Shot', 'Scraps of lead, rolled round between two stones.'),
  ('broadhead', 'Case of Broadhead Bolts', 'Pouch of Wide Shot', 'Soft lead that spreads on the way in.'),
  ('fire', 'Case of Pitch Bolts', 'Pouch of Pitch Shot', 'Each ball is packed in pitch. Do not keep it near the stove.'),
  ('barbed', 'Case of Barbed Bolts', 'Pouch of Barbed Shot', 'Every ball has a nail wound round it.'),
  ('frost', 'Case of Rime Bolts', 'Pouch of Rime Shot', 'Balls of Rimefang ice in a bag that is always wet.'),
  ('bodkin', 'Case of Bodkin Bolts', 'Pouch of Piercing Shot', 'A steel core for narrow gaps in mail.'),
  ('storm', 'Case of Stormcrag Bolts', 'Pouch of Stormcrag Shot', 'The pouch hums before the storm does.'),
  ('thorn', 'Case of Thornheart Bolts', 'Pouch of Thornheart Shot', 'A briar seed in every ball. Some of them sprout.'),
  ('rime', 'Case of Rimesteel Bolts', 'Pouch of Rimesteel Shot', null),
  ('dusk', 'Case of Duskiron Bolts', 'Pouch of Duskiron Shot', 'Cast twice, so that it remembers its shape.'),
  ('moon', 'Case of Moonsteel Bolts', 'Pouch of Moonsteel Shot', null),
  ('sky', 'Case of Skyforge Bolts', 'Pouch of Skyforge Shot', 'Cast twice, so that it remembers its shape.'),
  ('sun', 'Case of Sunbrass Bolts', 'Pouch of Sunbrass Shot', null),
  ('heart', 'Case of Heartstone Bolts', 'Pouch of Heartstone Shot', 'Cast twice, so that it remembers its shape.'),
  ('king', 'Case of Kingsgold Bolts', 'Pouch of Kingsgold Shot', null),
  ('vael', 'Case of Vaelsteel Bolts', 'Pouch of Vaelsteel Shot', null),
  ('marrow', 'Case of Godmarrow Bolts', 'Pouch of Godmarrow Shot', null),
  ('gloom', 'Case of Gloomsilver Bolts', 'Pouch of Gloomsilver Shot', null),
  ('world', 'Case of Worldsteel Bolts', 'Pouch of Worldsteel Shot', null);

insert into public.item_templates
select n.* from new_ammo v join public.item_templates a on a.id = 'arrows_' || v.s
  cross join lateral jsonb_populate_record(a, jsonb_build_object('id', 'bolts_' || v.s, 'name', v.bolt, 'ammo_kind', 'bolt', 'made_value', 0)) n
on conflict (id) do nothing;
insert into public.item_templates
select n.* from new_ammo v join public.item_templates a on a.id = 'arrows_' || v.s
  cross join lateral jsonb_populate_record(a, jsonb_build_object('id', 'shot_' || v.s, 'name', v.shot, 'ammo_kind', 'shot', 'made_value', 0, 'flavor', coalesce(v.flavor, a.flavor))) n
on conflict (id) do nothing;

-- Bolts are woodwork like arrows; shot is smithing, with a herb for the powder. Nobody sells either, so they ask half the skill.
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station, pattern)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, r.inputs, r.gold, r.tier, r.sort + 200, 'woodworking', (r.prof_level + 1) / 2, 'ranged', r.pattern
  from new_ammo v join public.recipes r on r.out_id = 'arrows_' || v.s and r.kind = 'ammo' join public.item_templates t on t.id = 'bolts_' || v.s
on conflict (id) do nothing;
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station, pattern)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, x.i, r.gold, r.tier, r.sort + 400, 'smithing', (r.prof_level + 1) / 2, 'ranged', jsonb_build_object('in', x.i, 'gold', r.pattern -> 'gold')
  from new_ammo v join public.recipes r on r.out_id = 'arrows_' || v.s and r.kind = 'ammo' join public.item_templates t on t.id = 'shot_' || v.s
  cross join lateral (select jsonb_build_object(k, 2, replace(k, 'ingot_', 'herb_'), 1) i from jsonb_object_keys(r.pattern -> 'in') k where k like 'ingot\_%') x
on conflict (id) do nothing;

-- ------------------------------------------------------------------------------------------------
-- 4. The guns: eighteen of each, made at the Ranged Workshop and sold by the Fletcher like crossbows
-- ------------------------------------------------------------------------------------------------
-- Loaded, at its tier: a pistol does 75% of what a crossbow does, a musket 120%, a blunderbuss 105%. They go by the crossbows as they were.
drop table if exists pg_temp.new_guns;
create temp table new_guns (w text primary key, noun text, f numeric, ingots int, planks int, o int);
insert into new_guns values ('pistol', 'Pistol', 0.75, 2, 1, 1), ('musket', 'Musket', 1.2, 3, 2, 2), ('blunderbuss', 'Blunderbuss', 1.05, 3, 1, 3);

insert into public.item_templates
select n.* from new_guns g
  cross join public.item_templates c
  join public.recipes r on r.out_kind = 'item' and r.out_id = c.id
  join public.shape_words m on m.mat = 'metal' and m.tier = r.tier
  cross join lateral jsonb_populate_record(c, jsonb_build_object('id', replace(c.id, 'crossbow', g.w), 'name', m.word || ' ' || g.noun, 'wtype', g.w, 'prof', 'firearms', 'flavor', null, 'made_value', 0,
    'atk', greatest(1, round(g.f * c.atk - public.plain_ammo_atk(c.min_level)))::int)) n
 where c.id like 'shop\_crossbow\_%' and c.wtype = 'crossbow' and c.base_id is null and (select first from ranged_first)
on conflict (id) do nothing;

insert into public.shop_stock (npc, item_id, price, sort)
select s.npc, replace(s.item_id, 'crossbow', g.w), s.price, s.sort + 2 * g.o from public.shop_stock s cross join new_guns g
 where s.item_id like 'shop\_crossbow\_%' and exists (select 1 from public.item_templates t where t.id = replace(s.item_id, 'crossbow', g.w))
on conflict do nothing;

insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station, pattern)
select 'r_' || t.id, t.name, r.kind, r.out_kind, t.id, 1, x.i, r.gold, r.tier, r.sort + 100 * g.o, 'smithing', r.prof_level, 'ranged', jsonb_build_object('in', x.i, 'gold', r.pattern -> 'gold')
  from new_guns g
  join public.recipes r on r.out_kind = 'item' and r.out_id like 'shop\_crossbow\_%'
  join public.item_templates t on t.id = replace(r.out_id, 'crossbow', g.w)
  cross join lateral (select jsonb_build_object(k, g.ingots, replace(k, 'ingot_', 'plank_'), g.planks) i from jsonb_object_keys(r.pattern -> 'in') k where k like 'ingot\_%') x
on conflict (id) do nothing;

-- ------------------------------------------------------------------------------------------------
-- 5. Once: bows and crossbows give up what their ammunition now adds, and crossbow owners get bolts
-- ------------------------------------------------------------------------------------------------
update public.item_templates t set atk = greatest(1, t.atk - public.plain_ammo_atk(t.min_level))::int
 where t.slot = 'weapon' and t.wtype in ('bow', 'crossbow') and t.shape is null and (select first from ranged_first);

-- A crossbow may lie in a bag, the bank, a home, a letter, the auction or wait for room. The bolts are the best plain ones for the best crossbow (an Artificer: for the hero's level).
with held as (
  select i.character_id cid, i.item_id from public.inventory i
  union all select b.owner_id, b.item ->> 'item_id' from public.bank_items b
  union all select h.owner_id, hi.item ->> 'item_id' from public.home_items hi join public.homes h on h.id = hi.home_id
  union all select m.to_id, e ->> 'item_id' from public.mail m cross join lateral jsonb_array_elements(case when jsonb_typeof(m.items) = 'array' then m.items else '[]'::jsonb end) e where m.collected_at is null
  union all select a.seller_id, a.item_id from public.auction_listings a where a.status = 'active'
  union all select p.character_id, p.item ->> 'item_id' from public.pending_goods p
), best as (
  select c.id cid, c.level, case when c.class = 'artificer' then c.level else max(t.min_level) end lv
    from public.characters c
    left join held h on h.cid = c.id
    left join public.item_templates t on t.id = h.item_id and t.wtype = 'crossbow'
   group by c.id, c.level, c.class
  having c.class = 'artificer' or max(t.min_level) is not null
)
select public.arrows_add(b.cid, (select 'bolts_' || substr(a.id, 8) from public.item_templates a
         where public.arrow_no(a.id) is not null and a.atk_type is null and a.min_level <= greatest(1, b.lv) and public.wear_level(a.min_level) <= greatest(1, b.level)
         order by a.atk desc limit 1), 5000)
  from best b where (select first from ranged_first);

-- ------------------------------------------------------------------------------------------------
-- 6. The ammunition and the hands
-- ------------------------------------------------------------------------------------------------
-- The ammunition a hero shoots now, of the kind the weapon in hand takes (arrows without one): the pick if there is any left, else the strongest usable.
create or replace function public.arrow_current(cid uuid)
returns table (item_id text, atk numeric, atk_type text, qty integer)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
declare k text;
begin
  select w.ammo_kind into k from public.inventory i join public.item_templates t on t.id = i.item_id join public.weapon_types w on w.id = t.wtype
   where i.character_id = cid and i.equip_slot in ('hand1', 'hand2') and coalesce(i.durability, 1) > 0 and w.ammo_kind is not null
   order by i.equip_slot limit 1;
  k := coalesce(k, 'arrow');
  return query
  select a.item_id, t.atk::numeric, t.atk_type, a.qty
    from public.character_arrows a
    join public.item_templates t on t.id = a.item_id
    join public.characters c on c.id = a.character_id
   where a.character_id = cid and a.qty > 0 and public.wear_level(t.min_level) <= c.level and coalesce(t.ammo_kind, 'arrow') = k
   order by (a.item_id = case k when 'bolt' then c.bolt_pick when 'shot' then c.shot_pick else c.arrow_pick end) desc, t.atk desc, t.min_level desc
   limit 1;
end $$;

-- A pick belongs to the kind of what is picked; no item clears the pick of the kind named (arrows without one).
drop function if exists public.set_arrows(text);
create or replace function public.set_arrows(p_item text, p_kind text default null) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); t public.item_templates; k text := coalesce(p_kind, 'arrow');
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  if p_item is not null then
    select * into t from public.item_templates where id = p_item and slot = 'arrows';
    if t.id is null then raise exception 'Those are not arrows' using detail = public.err_ev('e_those_are_not_arrows', '[]'::jsonb); end if;
    if public.wear_level(t.min_level) > c.level then raise exception 'You need level % for %', public.wear_level(t.min_level), t.name using detail = public.err_ev('e_need_level_for', jsonb_build_array(public.wear_level(t.min_level), t.name)); end if;
    k := coalesce(t.ammo_kind, 'arrow');
  end if;
  update public.characters set arrow_pick = case when k = 'arrow' then p_item else arrow_pick end,
         bolt_pick = case when k = 'bolt' then p_item else bolt_pick end, shot_pick = case when k = 'shot' then p_item else shot_pick end where id = c.id;
end $$;
revoke all on function public.set_arrows(text, text) from public, anon;
grant execute on function public.set_arrows(text, text) to authenticated;

-- A pistol is a grip of its own: it goes with a pistol, a shield or a grimoire, with or without Titan's Grip.
create or replace function public.grip_of(t public.item_templates, titan boolean) returns text language sql immutable as $$
  select case when t.slot = 'arrows' then 'arrows' when t.wtype = 'bow' then 'bow' when t.wtype = 'pistol' then 'pistol'
              when (select w.hands from public.weapon_types w where w.id = t.wtype) = 2 and not titan then 'two'
              else 'one' end
$$;

-- May these two not be held together?
create or replace function public.hands_clash(a public.item_templates, b public.item_templates, titan boolean) returns boolean
language plpgsql stable set search_path = public as $$
declare ga text := public.grip_of(a, titan); gb text := public.grip_of(b, titan); ka text; kb text;
begin
  if ga = 'arrows' then return gb is distinct from 'bow'; end if;
  if gb = 'arrows' then return ga is distinct from 'bow'; end if;
  if ga in ('two', 'bow') or gb in ('two', 'bow') then return true; end if;
  if ga = 'pistol' and not (gb = 'pistol' or b.slot = 'shield' or coalesce(b.wtype, '') = 'grimoire') then return true; end if;
  if gb = 'pistol' and not (ga = 'pistol' or a.slot = 'shield' or coalesce(a.wtype, '') = 'grimoire') then return true; end if;
  select w.ammo_kind into ka from public.weapon_types w where w.id = a.wtype;
  select w.ammo_kind into kb from public.weapon_types w where w.id = b.wtype;
  return coalesce(ka <> kb, false);   -- two weapons that shoot take the same ammunition
end $$;
revoke all on function public.hands_clash(public.item_templates, public.item_templates, boolean) from public, anon, authenticated;

create or replace function public.hands_tidy(cid uuid, keep bigint default null) returns void
language plpgsql security definer set search_path = public as $$
declare titan boolean := public.has_titan_grip(cid); a bigint; b bigint; ta public.item_templates; tb public.item_templates; loser bigint;
begin
  for k in 1..2 loop
    select i.id into a from public.inventory i where i.character_id = cid and i.equip_slot = 'hand1';
    select i.id into b from public.inventory i where i.character_id = cid and i.equip_slot = 'hand2';
    select t.* into ta from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = a;
    select t.* into tb from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = b;
    loser := null;
    if a is not null and ta.slot = 'arrows' and coalesce(tb.wtype, '') <> 'bow' then loser := a;
    elsif b is not null and tb.slot = 'arrows' and coalesce(ta.wtype, '') <> 'bow' then loser := b;
    elsif a is not null and b is not null and public.hands_clash(ta, tb, titan) then
      loser := case when keep = a then b when keep = b then a else b end;
    end if;
    if loser is null then return; end if;
    update public.inventory set equip_slot = null where id = loser;
  end loop;
end $$;

-- What cannot go beside the piece in the other hand takes its place, not the free hand.
select pg_temp.patch('public.equip_item_v0110(bigint, text)', '    target := coalesce(target, places[1]);
  end if;', '    target := coalesce(target, places[1]);
    if target in (''hand1'', ''hand2'') and not exists (select 1 from public.inventory where character_id = c.id and equip_slot = target)   /* v0436 */
       and exists (select 1 from public.inventory i join public.item_templates o on o.id = i.item_id
                    where i.character_id = c.id and i.id <> p_inventory_id and i.equip_slot = case target when ''hand1'' then ''hand2'' else ''hand1'' end and public.hands_clash(t, o, titan)) then
      target := case target when ''hand1'' then ''hand2'' else ''hand1'' end;
    end if;
  end if;');

-- The sheet: a weapon that shoots counts with its ammunition, and at 60% with none.
select pg_temp.patch_all('public.gear_look(uuid)', array[
  'raw numeric; atk numeric := 0; smult numeric; spell numeric; arrows numeric;', 'raw numeric; atk numeric := 0; off numeric; smult numeric; spell numeric; arrows numeric;',
  'max(x.eff) filter (where x.how = 2 and x.wtype = ''bow'') bow,',
  'max(x.ammo) filter (where x.how = 2) ammo, coalesce(sum(x.qm) filter (where x.how = 2 and x.ammo is not null), 0) shot_mult, coalesce(sum(x.eff) filter (where x.how = 2 and x.ammo is not null), 0) shot_atk,',
  'wt.hands, wt.magic, wt.scale,', 'wt.hands, wt.magic, wt.scale, wt.ammo_kind ammo, i.quality_mult qm,',
  '  -- v0.9.8: arrows come from the quiver, not the other hand.
  if w.bow is not null then
    select * into q from public.arrow_current(cid);
    if q.item_id is not null then
      arrow_id := q.item_id; arrows := q.atk; arrow_type := q.atk_type; arrows_left := q.qty; raw := raw + q.atk;
    else
      arrows := null; arrows_left := 0;
    end if;
    if arrows is null then atk := round(w.bow * 0.6); grip := ''bow_empty'';
    else atk := w.bow + arrows; grip := ''bow''; atype := coalesce(arrow_type, ''physical''); end if;
  elsif w.offs = 2 then
    if w.two_n = 2 then atk := w.off_atk / 2 * 1.35; smult := smult * 0.9; grip := ''titan'';
    else atk := w.off_atk / 2 * 1.05; grip := ''dual''; end if;
    if w.magic_n = 2 then atype := ''arcane''; end if;
  elsif w.offs = 1 then
    atk := w.off_atk; grip := case when w.two_n = 1 then ''two'' else ''one'' end;
    if w.magic_n = 1 then atype := ''arcane''; end if;
  else
    grip := ''none'';
  end if;
', '  -- v0436: ammunition comes from its slot and adds to every weapon that shoots it (times that weapon''s quality, like its own attack).
  -- It is no part of raw_atk: the sheet takes that out again.
  off := w.off_atk;
  if w.ammo is not null then
    select * into q from public.arrow_current(cid);
    if q.item_id is not null then
      arrow_id := q.item_id; arrow_type := q.atk_type; arrows_left := q.qty; off := off + q.atk * w.shot_mult;
    else
      arrows_left := 0; off := off - w.shot_atk * 0.4;
    end if;
  end if;
  if w.offs = 2 then
    if w.two_n = 2 then atk := off / 2 * 1.35; smult := smult * 0.9; grip := ''titan'';
    else atk := off / 2 * 1.05; grip := ''dual''; end if;
    if w.magic_n = 2 then atype := ''arcane''; end if;
  elsif w.offs = 1 then
    atk := off; grip := case when w.two_n = 1 then ''two'' else ''one'' end;
    if w.magic_n = 1 then atype := ''arcane''; end if;
  else
    grip := ''none'';
  end if;
  if w.ammo is not null then
    grip := case when arrow_id is null then ''bow_empty'' else ''bow'' end;
    if arrow_id is not null then atype := coalesce(arrow_type, ''physical''); end if;
  end if;
',
  '''arrows'', arrows_left, ''arrow_id'', arrow_id,', '''arrows'', arrows_left, ''arrow_id'', arrow_id, ''ammo_kind'', w.ammo,']);

select pg_temp.patch_all('public.gear_info_v0110(uuid)', array[
  'sp numeric := 0; bow numeric; arrows numeric;', 'sp numeric := 0; ammo text; shot_mult numeric := 0; shot_atk numeric := 0; off numeric; arrows numeric;',
  'coalesce(w.reach, 1) as reach
      from public.inventory i', 'coalesce(w.reach, 1) as reach, w.ammo_kind, i.quality_mult
      from public.inventory i',
  'if r.wtype = ''bow'' then bow := r.eff; end if;', 'if r.ammo_kind is not null then ammo := r.ammo_kind; shot_mult := shot_mult + r.quality_mult; shot_atk := shot_atk + r.eff; end if;',
  '  -- v0.9.8: arrows come from the quiver, not the other hand.
  if bow is not null then
    select * into q from public.arrow_current(cid);
    if q.item_id is not null then
      arrow_id := q.item_id; arrows := q.atk; arrow_type := q.atk_type; arrows_left := q.qty; raw := raw + q.atk;
    else
      arrows := null; arrows_left := 0;
    end if;
    if arrows is null then atk := round(bow * 0.6); grip := ''bow_empty'';
    else atk := bow + arrows; grip := ''bow''; atype := coalesce(arrow_type, ''physical''); end if;
  elsif cardinality(offs) = 2 then
    if two_n = 2 then atk := (offs[1] + offs[2]) / 2 * 1.35; smult := smult * 0.9; grip := ''titan'';
    else atk := (offs[1] + offs[2]) / 2 * 1.05; grip := ''dual''; end if;
    if magic_n = 2 then atype := ''arcane''; end if;
  elsif cardinality(offs) = 1 then
    atk := offs[1]; grip := case when two_n = 1 then ''two'' else ''one'' end;
    if magic_n = 1 then atype := ''arcane''; end if;
  else
    grip := ''none'';
  end if;
', '  -- v0436: ammunition comes from its slot and adds to every weapon that shoots it. It is no part of raw_atk.
  off := coalesce((select sum(x) from unnest(offs) x), 0);
  if ammo is not null then
    select * into q from public.arrow_current(cid);
    if q.item_id is not null then
      arrow_id := q.item_id; arrow_type := q.atk_type; arrows_left := q.qty; off := off + q.atk * shot_mult;
    else
      arrows_left := 0; off := off - shot_atk * 0.4;
    end if;
  end if;
  if cardinality(offs) = 2 then
    if two_n = 2 then atk := off / 2 * 1.35; smult := smult * 0.9; grip := ''titan'';
    else atk := off / 2 * 1.05; grip := ''dual''; end if;
    if magic_n = 2 then atype := ''arcane''; end if;
  elsif cardinality(offs) = 1 then
    atk := off; grip := case when two_n = 1 then ''two'' else ''one'' end;
    if magic_n = 1 then atype := ''arcane''; end if;
  else
    grip := ''none'';
  end if;
  if ammo is not null then
    grip := case when arrow_id is null then ''bow_empty'' else ''bow'' end;
    if arrow_id is not null then atype := coalesce(arrow_type, ''physical''); end if;
  end if;
',
  '''arrows'', arrows_left, ''arrow_id'', arrow_id,', '''arrows'', arrows_left, ''arrow_id'', arrow_id, ''ammo_kind'', ammo,']);

-- ------------------------------------------------------------------------------------------------
-- 7. The fight's words, and the blunderbuss that likes it close
-- ------------------------------------------------------------------------------------------------
create or replace function public.attack_label(b public.battles) returns text language sql immutable as $$
  select case
    when coalesce((b.hero -> 'gear' ->> 'unarmed')::boolean, false) and coalesce((b.hero -> 'gear' ->> 'fist_weapons')::int, 0) = 2 then 'Both fists strike'
    when coalesce((b.hero -> 'gear' ->> 'unarmed')::boolean, false) and coalesce((b.hero -> 'gear' ->> 'fist_weapons')::int, 0) = 1 then 'Your armored fist strikes'
    when b.hero -> 'gear' ->> 'grip' = 'none' then 'You strike with your bare hands'
    else case b.hero -> 'gear' ->> 'grip'
    when 'dual' then case when b.hero -> 'gear' ->> 'atk_type' = 'arcane' then 'Both wands flare' else 'You strike with both weapons' end
    when 'titan' then 'You swing both great weapons'
    when 'bow' then case b.hero -> 'gear' ->> 'ammo_kind' when 'bolt' then 'You shoot a bolt' when 'shot' then 'You fire' else 'You loose an arrow' end
    when 'bow_empty' then case b.hero -> 'gear' ->> 'ammo_kind' when 'bolt' then 'Out of bolts, you swing your crossbow' when 'shot' then 'Out of shot, you swing your gun' else 'Out of arrows, you jab with your bow' end
    else case when b.hero -> 'gear' ->> 'atk_type' = 'arcane' then 'Your arcane bolt strikes' else 'You strike' end end end
$$;

select pg_temp.patch('public.battle_act_core_v0170(public.battles, text)', 'case when b.hero -> ''gear'' ->> ''grip'' = ''bow'' then ''A parting arrow strikes'' else ''A parting bolt strikes'' end,',
  'case coalesce(b.hero -> ''gear'' ->> ''ammo_kind'', case when b.hero -> ''gear'' ->> ''grip'' = ''bow'' then ''arrow'' end) when ''arrow'' then ''A parting arrow strikes'' when ''shot'' then ''A parting shot strikes'' else ''A parting bolt strikes'' end,');
select pg_temp.patch('public.battle_hit_v0170(public.battles, numeric, boolean, text, text)', 'if rmul > 1 then note := note || '' (long shot)'';',
  'if rmul > 1 then note := note || case when coalesce((b.hero -> ''gear'' ->> ''near'')::numeric, 0) < 0 then '' (point blank)'' else '' (long shot)'' end;');
select pg_temp.patch('public.pvp_hit_v0170(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)', 'elsif dist <= 1 and public.pvp_fn(a, ''near'') > 0 then', 'elsif dist <= 1 and public.pvp_fn(a, ''near'') <> 0 then');
select pg_temp.patch('public.pvp_fighter_live_v0170(uuid, text)', '''atype'', coalesce(gi ->> ''atk_type'', ''physical''), ''grip'', gi ->> ''grip'',', '''atype'', coalesce(gi ->> ''atk_type'', ''physical''), ''grip'', gi ->> ''grip'', ''ammo'', gi ->> ''ammo_kind'',');
select pg_temp.patch('public.pvp_do_v0170(public.pvp_fights, integer, text, integer)', 'label := format(case when a ->> ''grip'' = ''bow'' then ''%s looses an arrow at''',
  'label := format(case when a ->> ''grip'' = ''bow'' and a ->> ''ammo'' = ''bolt'' then ''%s shoots a bolt at''   /* v0436 */
                         when a ->> ''grip'' = ''bow'' and a ->> ''ammo'' = ''shot'' then ''%s fires at''
                         when a ->> ''grip'' = ''bow'' then ''%s looses an arrow at''');

-- ------------------------------------------------------------------------------------------------
-- 8. Workshops, the new Artificer, shapes
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.recipe_station(public.recipes)', 't.wtype in (''bow'', ''crossbow'') then ''ranged''', 't.wtype in (''bow'', ''crossbow'', ''pistol'', ''musket'', ''blunderbuss'') then ''ranged''');
-- A shape of a weapon that shoots takes its share of the loaded shot, as it did when the ammunition's part was in the weapon.
select pg_temp.patch('public.shape_numbers(public.item_templates, public.shapes)', '  n.atk := case when up then ceil(b.atk * s.k) else round(b.atk * s.k) end::int;',
  '  n.atk := case when up then ceil(b.atk * s.k) else round(b.atk * s.k) end::int;
  if b.slot = ''weapon'' and exists (select 1 from public.weapon_types w where w.id = b.wtype and w.ammo_kind is not null) then   /* v0436 */
    n.atk := greatest(1, case when up then ceil((b.atk + public.plain_ammo_atk(b.min_level)) * s.k) else round((b.atk + public.plain_ammo_atk(b.min_level)) * s.k) end - public.plain_ammo_atk(b.min_level))::int;
  end if;');
-- Only arrows come in shapes.
select pg_temp.patch('public.shape_family(public.item_templates)', 'when t.slot = ''arrows'' then ''arrows''', 'when t.slot = ''arrows'' then case when coalesce(t.ammo_kind, ''arrow'') = ''arrow'' then ''arrows'' end');
select pg_temp.patch('public.initiate_class(uuid, text)', '  update public.characters set hp = least(hp,', '  if cls = ''artificer'' then perform public.arrows_add(cid, ''bolts_rough'', 1000); end if;   /* v0436 */
  update public.characters set hp = least(hp,');

-- >>> shapes (written by scripts/shapes/gen.mjs)
insert into public.shape_words (mat, tier, word) values
  ('metal', 1, 'Copper'), ('metal', 2, 'Iron'), ('metal', 3, 'Silver'), ('metal', 4, 'Blackiron'), ('metal', 5, 'Starsilver'), ('metal', 6, 'Emberite'), ('metal', 7, 'Thornheart'), ('metal', 8, 'Rimesteel'), ('metal', 9, 'Duskiron'), ('metal', 10, 'Moonsteel'), ('metal', 11, 'Skyforged'), ('metal', 12, 'Sunbrass'), ('metal', 13, 'Heartstone'), ('metal', 14, 'Kingsgold'), ('metal', 15, 'Vaelsteel'), ('metal', 16, 'Godmarrow'), ('metal', 17, 'Gloomsilver'), ('metal', 18, 'Worldsteel'),
  ('wood', 1, 'Birch'), ('wood', 2, 'Oak'), ('wood', 3, 'Ash'), ('wood', 4, 'Yew'), ('wood', 5, 'Ironwood'), ('wood', 6, 'Emberpine'), ('wood', 7, 'Elderthorn'), ('wood', 8, 'Silverfir'), ('wood', 9, 'Ghostbark'), ('wood', 10, 'Moonwillow'), ('wood', 11, 'Skyroot'), ('wood', 12, 'Sunoak'), ('wood', 13, 'Heartwood'), ('wood', 14, 'Royal Cedar'), ('wood', 15, 'Worldthorn'), ('wood', 16, 'Bonewood'), ('wood', 17, 'Lanternwood'), ('wood', 18, 'Lastwood'),
  ('hide', 1, 'Scrap Leather'), ('hide', 2, 'Light Leather'), ('hide', 3, 'Tough Leather'), ('hide', 4, 'Heavy Leather'), ('hide', 5, 'Scaled Leather'), ('hide', 6, 'Drake'), ('hide', 7, 'Thornbeast'), ('hide', 8, 'Frostmane'), ('hide', 9, 'Wyrmleather'), ('hide', 10, 'Nightstalker'), ('hide', 11, 'Titanleather'), ('hide', 12, 'Griffin'), ('hide', 13, 'Heartbeast'), ('hide', 14, 'Mammoth'), ('hide', 15, 'Elder Dragon'), ('hide', 16, 'Leviathan'), ('hide', 17, 'Gloamwing'), ('hide', 18, 'Chainbeast'),
  ('plate', 1, 'Copper'), ('plate', 2, 'Iron'), ('plate', 3, 'Silver'), ('plate', 4, 'Blackiron'), ('plate', 5, 'Starsilver'), ('plate', 6, 'Emberite'), ('plate', 7, 'Thornheart'), ('plate', 8, 'Rimeplate'), ('plate', 9, 'Duskplate'), ('plate', 10, 'Moonplate'), ('plate', 11, 'Skyplate'), ('plate', 12, 'Sunplate'), ('plate', 13, 'Heartplate'), ('plate', 14, 'Kingsplate'), ('plate', 15, 'Vaelplate'), ('plate', 16, 'Marrowplate'), ('plate', 17, 'Gloomplate'), ('plate', 18, 'Worldplate'),
  ('cloth', 1, 'Homespun'), ('cloth', 2, 'Linen'), ('cloth', 3, 'Woolwoven'), ('cloth', 4, 'Silkthread'), ('cloth', 5, 'Moonweave'), ('cloth', 6, 'Starlit'), ('cloth', 7, 'Thronewoven'), ('cloth', 8, 'Rimewoven'), ('cloth', 9, 'Duskwoven'), ('cloth', 10, 'Nightwoven'), ('cloth', 11, 'Skywoven'), ('cloth', 12, 'Sunwoven'), ('cloth', 13, 'Heartwoven'), ('cloth', 14, 'Kingswoven'), ('cloth', 15, 'Vaelwoven'), ('cloth', 16, 'Tidewoven'), ('cloth', 17, 'Gloomwoven'), ('cloth', 18, 'Worldwoven'),
  ('gem', 1, 'Quartz'), ('gem', 2, 'Amber'), ('gem', 3, 'Jade'), ('gem', 4, 'Garnet'), ('gem', 5, 'Sapphire'), ('gem', 6, 'Moonstone'), ('gem', 7, 'Briar Diamond'), ('gem', 8, 'Ice Topaz'), ('gem', 9, 'Abyssal Opal'), ('gem', 10, 'Tanzanite'), ('gem', 11, 'Stormheart Ruby'), ('gem', 12, 'Sunstone'), ('gem', 13, 'Heartstone'), ('gem', 14, 'Royal Amethyst'), ('gem', 15, 'Black Diamond'), ('gem', 16, 'Leviathan Pearl'), ('gem', 17, 'Eclipse Stone'), ('gem', 18, 'Worldshard'),
  ('carved', 1, 'Birch'), ('carved', 2, 'Oak'), ('carved', 3, 'Ash'), ('carved', 4, 'Yew'), ('carved', 5, 'Ironwood'), ('carved', 6, 'Emberpine'), ('carved', 7, 'Elderthorn'), ('carved', 8, 'Silverfir'), ('carved', 9, 'Ghostbark'), ('carved', 10, 'Moonwillow'), ('carved', 11, 'Skyroot'), ('carved', 12, 'Sunoak'), ('carved', 13, 'Heartwood'), ('carved', 14, 'Royal Cedar'), ('carved', 15, 'Worldthorn'), ('carved', 16, 'Bonewood'), ('carved', 17, 'Lanternwood'), ('carved', 18, 'Lastwood'),
  ('tool', 1, 'Copper'), ('tool', 2, 'Iron'), ('tool', 3, 'Silver'), ('tool', 4, 'Blackiron'), ('tool', 5, 'Starsilver'), ('tool', 6, 'Emberite'), ('tool', 7, 'Thornheart'), ('tool', 8, 'Rimesteel'), ('tool', 9, 'Duskiron'), ('tool', 10, 'Moonsteel'), ('tool', 11, 'Skyforge'), ('tool', 12, 'Sunbrass'), ('tool', 13, 'Heartstone'), ('tool', 14, 'Kingsgold'), ('tool', 15, 'Vaelsteel'), ('tool', 16, 'Godmarrow'), ('tool', 17, 'Gloomsilver'), ('tool', 18, 'Worldsteel'),
  ('arrow', 1, 'Rough'), ('arrow', 2, 'Iron'), ('arrow', 3, 'Pitch'), ('arrow', 4, 'Blackiron'), ('arrow', 5, 'Rime'), ('arrow', 6, 'Starsilver'), ('arrow', 7, 'Stormcrag'), ('arrow', 8, 'Thornheart'), ('arrow', 9, 'Rimesteel'), ('arrow', 10, 'Duskiron'), ('arrow', 11, 'Moonsteel'), ('arrow', 12, 'Skyforge'), ('arrow', 13, 'Sunbrass'), ('arrow', 14, 'Heartstone'), ('arrow', 15, 'Kingsgold'), ('arrow', 16, 'Vaelsteel'), ('arrow', 17, 'Godmarrow'), ('arrow', 18, 'Gloomsilver'), ('arrow', 19, 'Worldsteel')
on conflict (mat, tier) do update set word = excluded.word where shape_words.word is distinct from excluded.word;
delete from public.shape_words where mat not in ('metal', 'wood', 'hide', 'plate', 'cloth', 'gem', 'carved', 'tool', 'arrow');
insert into public.shapes (id, family, no, name, mat, need, k, k2, speed, mods) values
  ('sabre', 'slash1', 1, 'Sabre', 'metal', 5, 0.85, null, 0.055, '{}'),
  ('axe', 'slash1', 2, 'Battle Axe', 'metal', 15, 0.93, null, 0, '{"lo:dmg":0.13}'),
  ('falchion', 'slash1', 3, 'Falchion', 'metal', 25, 0.93, null, 0, '{"crit_dmg":0.12}'),
  ('broadsword', 'slash1', 4, 'Broadsword', 'metal', 40, 1.17, null, -0.045, '{}'),
  ('cutlass', 'slash1', 5, 'Cutlass', 'metal', 55, 0.93, null, 0, '{"dodge":0.024}'),
  ('claymore', 'slash2', 1, 'Claymore', 'metal', 5, 1.17, null, -0.075, '{}'),
  ('greataxe', 'slash2', 2, 'Greataxe', 'metal', 15, 0.93, null, 0, '{"lo:dmg":0.208}'),
  ('flamberge', 'slash2', 3, 'Flamberge', 'metal', 25, 0.93, null, 0, '{"crit_dmg":0.192}'),
  ('zweihander', 'slash2', 4, 'Zweihander', 'metal', 40, 0.93, null, 0, '{"dodge":0.0384}'),
  ('warhammer', 'blunt1', 1, 'War Hammer', 'metal', 5, 1.17, null, -0.045, '{}'),
  ('morningstar', 'blunt1', 2, 'Morning Star', 'metal', 15, 0.93, null, 0, '{"pen":0.08}'),
  ('flail', 'blunt1', 3, 'Flail', 'metal', 25, 0.88, null, 0, '{"double":0.045}'),
  ('flanged', 'blunt1', 4, 'Flanged Mace', 'metal', 40, 0.93, null, 0, '{"broke:dmg":0.15}'),
  ('spikedclub', 'blunt2', 1, 'Spiked Club', 'metal', 5, 0.93, null, 0, '{"pen":0.128}'),
  ('greathammer', 'blunt2', 2, 'Great Hammer', 'metal', 15, 1.17, null, -0.075, '{}'),
  ('greatflail', 'blunt2', 3, 'Great Flail', 'metal', 25, 0.88, null, 0, '{"double":0.072}'),
  ('stonebreaker', 'blunt2', 4, 'Stonebreaker', 'metal', 40, 0.93, null, 0, '{"broke:dmg":0.24}'),
  ('stiletto', 'pierce1', 1, 'Stiletto', 'metal', 5, 0.93, null, 0, '{"pen":0.08}'),
  ('dirk', 'pierce1', 2, 'Dirk', 'metal', 15, 0.93, null, 0, '{"first_strike":0.16}'),
  ('rapier', 'pierce1', 3, 'Rapier', 'metal', 25, 0.93, null, 0, '{"crit":0.04}'),
  ('kris', 'pierce1', 4, 'Kris', 'metal', 40, 0.93, null, 0, '{"crit_dmg":0.12}'),
  ('parrying', 'pierce1', 5, 'Parrying Dagger', 'metal', 55, 0.93, null, 0, '{"dodge":0.024}'),
  ('estoc', 'pierce2', 1, 'Estoc', 'metal', 5, 0.93, null, 0, '{"crit":0.064}'),
  ('crowbeak', 'pierce2', 2, 'Crow''s Beak', 'metal', 15, 0.93, null, 0, '{"crit_dmg":0.192}'),
  ('spikehammer', 'pierce2', 3, 'Spike Hammer', 'metal', 25, 0.93, null, 0, '{"broke:dmg":0.24}'),
  ('javelin', 'pole1', 1, 'Javelin', 'metal', 5, 0.85, null, 0.055, '{}'),
  ('boarspear', 'pole1', 2, 'Boar Spear', 'metal', 15, 0.93, null, 0, '{"dodge":0.024}'),
  ('harpoon', 'pole1', 3, 'Harpoon', 'metal', 25, 0.93, null, 0, '{"pen":0.08}'),
  ('wingedspear', 'pole1', 4, 'Winged Spear', 'metal', 40, 0.93, null, 0, '{"crit":0.04}'),
  ('pike', 'pole2', 1, 'Pike', 'metal', 5, 0.93, null, 0, '{"first_strike":0.256}'),
  ('glaive', 'pole2', 2, 'Glaive', 'metal', 15, 0.93, null, 0, '{"crit":0.064}'),
  ('bardiche', 'pole2', 3, 'Bardiche', 'metal', 25, 1.17, null, -0.075, '{}'),
  ('partisan', 'pole2', 4, 'Partisan', 'metal', 40, 0.93, null, 0, '{"dodge":0.0384}'),
  ('claws', 'knuckles', 1, 'Claws', 'metal', 5, 0.93, null, 0, '{"crit":0.04}'),
  ('cestus', 'knuckles', 2, 'Cestus', 'metal', 15, 1.17, null, -0.045, '{}'),
  ('katar', 'knuckles', 3, 'Katars', 'metal', 25, 0.93, null, 0, '{"pen":0.08}'),
  ('hammerfists', 'gauntlet', 1, 'Hammer Fists', 'metal', 5, 1.17, null, -0.045, '{}'),
  ('bearpaws', 'gauntlet', 2, 'Bear Paws', 'metal', 15, 0.93, null, 0, '{"crit_dmg":0.12}'),
  ('shieldfists', 'gauntlet', 3, 'Shield Fists', 'metal', 25, 0.93, null, 0, '{"dodge":0.024}'),
  ('bladewhip', 'chain', 1, 'Blade Whip', 'metal', 5, 0.85, null, 0.09, '{}'),
  ('chainsickle', 'chain', 2, 'Chain Sickle', 'metal', 15, 0.93, null, 0, '{"crit":0.064}'),
  ('meteor', 'chain', 3, 'Meteor Hammer', 'metal', 25, 1.17, null, -0.075, '{}'),
  ('warscythe', 'scythe', 1, 'War Scythe', 'metal', 5, 1.17, null, -0.075, '{}'),
  ('moonscythe', 'scythe', 2, 'Moon Scythe', 'metal', 15, 0.93, null, 0, '{"spen":0.096}'),
  ('twinscythe', 'scythe', 3, 'Twin Scythe', 'metal', 25, 0.93, null, 0, '{"crit_dmg":0.192}'),
  ('secondhand', 'clockhand', 1, 'Second Hand', 'metal', 5, 0.85, null, 0.09, '{}'),
  ('pendulum', 'clockhand', 2, 'Pendulum', 'metal', 15, 1.17, null, -0.075, '{}'),
  ('sundial', 'clockhand', 3, 'Sundial Blade', 'metal', 25, 0.93, null, 0, '{"crit":0.064}'),
  ('gravepick', 'gravespade', 1, 'Grave Pick', 'metal', 5, 0.93, null, 0, '{"pen":0.128}'),
  ('tombmaul', 'gravespade', 2, 'Tomb Maul', 'metal', 15, 1.17, null, -0.075, '{}'),
  ('cryptkey', 'gravespade', 3, 'Crypt Key', 'metal', 25, 0.93, null, 0, '{"crit":0.064}'),
  ('fishspear', 'trident', 1, 'Fish Spear', 'metal', 5, 0.85, null, 0.09, '{}'),
  ('anchor', 'trident', 2, 'Anchor', 'metal', 15, 1.17, null, -0.075, '{}'),
  ('tidefork', 'trident', 3, 'Tide Fork', 'metal', 25, 0.93, null, 0, '{"crit":0.064}'),
  ('twinsabre', 'twinblade', 1, 'Twin Sabre', 'metal', 5, 0.85, null, 0.09, '{}'),
  ('twinaxe', 'twinblade', 2, 'Twin Axe', 'metal', 15, 1.17, null, -0.075, '{}'),
  ('twincrescent', 'twinblade', 3, 'Twin Crescent', 'metal', 25, 0.93, null, 0, '{"crit":0.064}'),
  ('oathhammer', 'vowblade', 1, 'Oath Hammer', 'metal', 5, 1.17, null, -0.075, '{}'),
  ('crossblade', 'vowblade', 2, 'Cross Blade', 'metal', 15, 0.95, null, 0, '{"tenacity":0.192}'),
  ('penitent', 'vowblade', 3, 'Penitent''s Blade', 'metal', 25, 0.93, null, 0, '{"hurt:dmg":0.192}'),
  ('pennonlance', 'bannerspear', 1, 'Pennon Lance', 'metal', 5, 0.93, null, 0, '{"first_strike":0.256}'),
  ('horsetail', 'bannerspear', 2, 'Horsetail Standard', 'metal', 15, 0.85, null, 0.09, '{}'),
  ('warstandard', 'bannerspear', 3, 'War Standard', 'metal', 25, 0.93, null, 0, '{"ally_dmg":0.16}'),
  ('stylus', 'quill', 1, 'Stylus', 'wood', 5, 0.93, null, 0, '{"pen":0.128}'),
  ('brush', 'quill', 2, 'Great Brush', 'wood', 15, 0.93, null, 0, '{"spen":0.096}'),
  ('sealstaff', 'quill', 3, 'Seal Staff', 'wood', 25, 1.17, null, -0.075, '{}'),
  ('longbow', 'bow', 1, 'Longbow', 'wood', 5, 1.17, null, -0.075, '{}'),
  ('recurve', 'bow', 2, 'Recurve Bow', 'wood', 15, 0.85, null, 0.09, '{}'),
  ('hornbow', 'bow', 3, 'Horn Bow', 'wood', 25, 0.93, null, 0, '{"crit":0.064}'),
  ('composite', 'bow', 4, 'Composite Bow', 'wood', 40, 0.93, null, 0, '{"pen":0.128}'),
  ('lightcrossbow', 'crossbow', 1, 'Light Crossbow', 'wood', 5, 0.85, null, 0.09, '{}'),
  ('arbalest', 'crossbow', 2, 'Arbalest', 'wood', 15, 1.17, null, -0.075, '{}'),
  ('repeater', 'crossbow', 3, 'Repeating Crossbow', 'wood', 25, 0.88, null, 0, '{"double":0.072}'),
  ('duelling', 'pistol', 1, 'Duelling Pistol', 'metal', 5, 0.95, null, 0, '{"acc":0.06}'),
  ('wheellock', 'pistol', 2, 'Wheellock', 'metal', 15, 0.93, null, 0, '{"crit":0.04}'),
  ('pepperbox', 'pistol', 3, 'Pepperbox', 'metal', 25, 0.88, null, 0, '{"double":0.045}'),
  ('carbine', 'musket', 1, 'Carbine', 'metal', 5, 0.85, null, 0.09, '{}'),
  ('longmusket', 'musket', 2, 'Long Musket', 'metal', 15, 0.93, null, 0, '{"pen":0.128}'),
  ('handcannon', 'musket', 3, 'Hand Cannon', 'metal', 25, 1.17, null, -0.075, '{}'),
  ('dragongun', 'blunderbuss', 1, 'Dragon', 'metal', 5, 0.93, null, 0, '{"crit_dmg":0.192}'),
  ('scattergun', 'blunderbuss', 2, 'Scattergun', 'metal', 15, 0.93, null, 0, '{"lo:dmg":0.208}'),
  ('boardinggun', 'blunderbuss', 3, 'Boarding Gun', 'metal', 25, 0.93, null, 0, '{"first_strike":0.256}'),
  ('longstaff', 'qstaff', 1, 'Long Staff', 'wood', 5, 0.93, null, 0, '{"dodge":0.0384}'),
  ('shodstaff', 'qstaff', 2, 'Iron-Shod Staff', 'wood', 15, 1.17, null, -0.075, '{}'),
  ('threestaff', 'qstaff', 3, 'Three-Part Staff', 'wood', 25, 0.88, null, 0, '{"double":0.072}'),
  ('crook', 'staff', 1, 'Shepherd''s Crook', 'wood', 5, 0.93, null, 0, '{"heal_pow":0.16}'),
  ('orbstaff', 'staff', 2, 'Orb Staff', 'wood', 15, 0.93, null, 0, '{"mana_pct":0.16}'),
  ('gnarled', 'staff', 3, 'Gnarled Staff', 'wood', 25, 0.95, null, 0, '{"mregen":0.0096}'),
  ('crescentstaff', 'staff', 4, 'Crescent Staff', 'wood', 40, 0.93, null, 0, '{"spen":0.096}'),
  ('forkedwand', 'wand', 1, 'Forked Wand', 'wood', 5, 0.93, null, 0, '{"crit":0.04}'),
  ('scepter', 'wand', 2, 'Scepter', 'wood', 15, 0.93, null, 0, '{"mana_pct":0.1}'),
  ('spiralwand', 'wand', 3, 'Spiral Wand', 'wood', 25, 0.93, null, 0, '{"spen":0.06}'),
  ('bellwand', 'wand', 4, 'Bell Wand', 'wood', 40, 0.93, null, 0, '{"heal_pow":0.1}'),
  ('wolftotem', 'totem', 1, 'Wolf Totem', 'wood', 5, 0.93, null, 0, '{"ally_dmg":0.1}'),
  ('beartotem', 'totem', 2, 'Bear Totem', 'wood', 15, 0.93, null, 0, '{"hp_pct":0.04}'),
  ('raventotem', 'totem', 3, 'Raven Totem', 'wood', 25, 0.93, null, 0, '{"crit":0.04}'),
  ('owltotem', 'totem', 4, 'Owl Totem', 'wood', 40, 0.93, null, 0, '{"spen":0.06}'),
  ('mandolin', 'lute', 1, 'Mandolin', 'wood', 5, 0.85, null, 0.09, '{}'),
  ('fiddle', 'lute', 2, 'Fiddle', 'wood', 15, 0.93, null, 0, '{"crit":0.064}'),
  ('harp', 'lute', 3, 'Harp', 'wood', 25, 0.93, null, 0, '{"heal_pow":0.16}'),
  ('bandura', 'lute', 4, 'Bandura', 'wood', 40, 0.93, null, 0, '{"ally_dmg":0.16}'),
  ('markeddeck', 'deck', 1, 'Marked Deck', 'wood', 5, 0.93, null, 0, '{"first_strike":0.256}'),
  ('bladefan', 'deck', 2, 'Fan of Blades', 'wood', 15, 0.88, null, 0, '{"double":0.072}'),
  ('tarot', 'deck', 3, 'Tarot Deck', 'wood', 25, 0.93, null, 0, '{"crit":0.064}'),
  ('psalter', 'grimoire', 1, 'Psalter', 'hide', 5, 0.93, null, 0, '{"heal_pow":0.1}'),
  ('herbal', 'grimoire', 2, 'Herbal', 'hide', 15, 0.95, null, 0, '{"mregen":0.006}'),
  ('blackbook', 'grimoire', 3, 'Black Book', 'hide', 25, 0.93, null, 0, '{"spen":0.06}'),
  ('buckler', 'shield', 1, 'Buckler', 'metal', 5, 0.82, null, 0, '{"dodge":0.026}'),
  ('roundshield', 'shield', 2, 'Round Shield', 'metal', 15, 0.9, null, 0, '{"first:taken":-0.08}'),
  ('kiteshield', 'shield', 3, 'Kite Shield', 'metal', 25, 0.9, null, 0, '{"block":0.04}'),
  ('towershield', 'shield', 4, 'Tower Shield', 'metal', 40, 1.16, null, -0.045, '{}'),
  ('hornedshield', 'spiked', 1, 'Horned Shield', 'metal', 5, 0.9, null, 0, '{"thorns":0.03}'),
  ('bladedshield', 'spiked', 2, 'Bladed Shield', 'metal', 15, 0.92, null, 0, '{"first_strike":0.1}'),
  ('lamellar', 'heavy_chest', 1, 'Lamellar', 'plate', 5, 0.8, null, 0, '{"first:taken":-0.06}'),
  ('fieldharness', 'heavy_chest', 2, 'Field Harness', 'plate', 15, 1.25, null, -0.02, '{}'),
  ('spikedcuirass', 'heavy_chest', 3, 'Spiked Cuirass', 'plate', 25, 0.8, null, 0, '{"thorns":0.02}'),
  ('wingedcuirass', 'heavy_chest', 4, 'Winged Cuirass', 'plate', 40, 0.8, null, 0, '{"first_strike":0.09}'),
  ('bascinet', 'heavy_head', 1, 'Bascinet', 'plate', 5, 0.75, null, 0, '{"tenacity":0.0325}'),
  ('greathelm', 'heavy_head', 2, 'Great Helm', 'plate', 15, 1.3, null, -0.01, '{}'),
  ('hornedhelm', 'heavy_head', 3, 'Horned Helm', 'plate', 25, 0.75, null, 0, '{"hurt:dmg":0.0325}'),
  ('wingedhelm', 'heavy_head', 4, 'Winged Helm', 'plate', 40, 0.75, null, 0.01, '{}'),
  ('cuisses', 'heavy_legs', 1, 'Cuisses', 'plate', 5, 0.75, null, 0, '{"tenacity":0.039}'),
  ('fauld', 'heavy_legs', 2, 'Fauld', 'plate', 15, 0.75, null, 0.01, '{}'),
  ('fullgreaves', 'heavy_legs', 3, 'Full Greaves', 'plate', 25, 1.3, null, -0.01, '{}'),
  ('mittens', 'heavy_hands', 1, 'Mitten Gauntlets', 'plate', 5, 1.4, null, -0.01, '{}'),
  ('vambraces', 'heavy_hands', 2, 'Vambraces', 'plate', 15, 0.7, null, 0, '{"block":0.015}'),
  ('clawgauntlets', 'heavy_hands', 3, 'Claw Gauntlets', 'plate', 25, 0.7, null, 0, '{"crit_dmg":0.0325}'),
  ('warboots', 'heavy_feet', 1, 'War Boots', 'plate', 5, 1.4, null, -0.01, '{}'),
  ('spurredboots', 'heavy_feet', 2, 'Spurred Boots', 'plate', 15, 0.7, null, 0.01, '{}'),
  ('spikedboots', 'heavy_feet', 3, 'Spiked Boots', 'plate', 25, 0.7, null, 0, '{"tenacity":0.0325}'),
  ('greatpauldrons', 'heavy_shoulders', 1, 'Great Pauldrons', 'plate', 5, 1.3, null, -0.01, '{}'),
  ('spikedpauldrons', 'heavy_shoulders', 2, 'Spiked Pauldrons', 'plate', 15, 0.75, null, 0, '{"thorns":0.01}'),
  ('lionpauldrons', 'heavy_shoulders', 3, 'Lion Pauldrons', 'plate', 25, 0.75, null, 0, '{"ally_dmg":0.0275}'),
  ('byrnie', 'medium_chest', 1, 'Byrnie', 'hide', 5, 0.78, null, 0.02, '{}'),
  ('brigandine', 'medium_chest', 2, 'Brigandine', 'hide', 15, 1.3, null, -0.02, '{}'),
  ('mirrorarmor', 'medium_chest', 3, 'Mirror Armor', 'hide', 25, 0.78, null, 0, '{"far:taken":-0.04}'),
  ('furcoat', 'medium_chest', 4, 'Fur-Lined Coat', 'hide', 40, 0.78, null, 0, '{"hp_pct":0.018}'),
  ('kettlehat', 'medium_head', 1, 'Kettle Hat', 'hide', 5, 0.7, null, 0, '{"far:taken":-0.02}'),
  ('shishak', 'medium_head', 2, 'Shishak', 'hide', 15, 0.7, null, 0, '{"tenacity":0.0325}'),
  ('wolfhead', 'medium_head', 3, 'Wolf Head', 'hide', 25, 0.7, null, 0, '{"lo:dmg":0.035}'),
  ('warskirt', 'medium_legs', 1, 'War Skirt', 'hide', 5, 0.7, null, 0.01, '{}'),
  ('splinted', 'medium_legs', 2, 'Splinted Chausses', 'hide', 15, 1.4, null, -0.01, '{}'),
  ('kneecops', 'medium_legs', 3, 'Kneecops', 'hide', 25, 0.7, null, 0, '{"tenacity":0.039}'),
  ('archerbracers', 'medium_hands', 1, 'Archer''s Bracers', 'hide', 5, 0.65, null, 0, '{"acc":0.0175}'),
  ('splintgloves', 'medium_hands', 2, 'Splinted Gloves', 'hide', 15, 1.45, null, -0.01, '{}'),
  ('wolfpaws', 'medium_hands', 3, 'Wolf Paws', 'hide', 25, 0.65, null, 0, '{"crit":0.011}'),
  ('ridingboots', 'medium_feet', 1, 'Riding Boots', 'hide', 5, 0.65, null, 0.01, '{}'),
  ('splintboots', 'medium_feet', 2, 'Splinted Boots', 'hide', 15, 1.45, null, -0.01, '{}'),
  ('furboots', 'medium_feet', 3, 'Fur Boots', 'hide', 25, 0.65, null, 0, '{"hp_pct":0.009}'),
  ('singlepauldron', 'medium_shoulders', 1, 'Single Pauldron', 'hide', 5, 0.7, null, 0, '{"crit":0.011}'),
  ('pelerine', 'medium_shoulders', 2, 'Pelerine', 'hide', 15, 0.7, null, 0, '{"far:taken":-0.02}'),
  ('furcollar', 'medium_shoulders', 3, 'Fur Collar', 'hide', 25, 0.7, null, 0, '{"hp_pct":0.009}'),
  ('vest', 'light_chest', 1, 'Vest', 'hide', 5, 0.75, null, 0.02, '{}'),
  ('gambeson', 'light_chest', 2, 'Gambeson', 'hide', 15, 1.3, null, -0.02, '{}'),
  ('longcoat', 'light_chest', 3, 'Longcoat', 'hide', 25, 0.75, null, 0, '{"dodge":0.013}'),
  ('knifeharness', 'light_chest', 4, 'Knife Harness', 'hide', 40, 0.75, null, 0, '{"double":0.025}'),
  ('bandana', 'light_head', 1, 'Bandana', 'hide', 5, 0.65, null, 0.01, '{}'),
  ('cowl', 'light_head', 2, 'Cowl', 'hide', 15, 0.65, null, 0, '{"first_strike":0.045}'),
  ('tricorn', 'light_head', 3, 'Tricorn', 'hide', 25, 0.65, null, 0, '{"gold_pct":0.04}'),
  ('furhat', 'light_head', 4, 'Fur Hat', 'hide', 40, 0.65, null, 0, '{"hp_pct":0.009}'),
  ('sharovary', 'light_legs', 1, 'Sharovary', 'hide', 5, 0.65, null, 0.01, '{}'),
  ('chaps', 'light_legs', 2, 'Chaps', 'hide', 15, 1.45, null, -0.01, '{}'),
  ('strapped', 'light_legs', 3, 'Strapped Trousers', 'hide', 25, 0.65, null, 0, '{"dodge":0.0078}'),
  ('fingerless', 'light_hands', 1, 'Fingerless Gloves', 'hide', 5, 0.6, null, 0.01, '{}'),
  ('longgloves', 'light_hands', 2, 'Long Gloves', 'hide', 15, 1.5, null, -0.01, '{}'),
  ('catclaws', 'light_hands', 3, 'Cat Claws', 'hide', 25, 0.6, null, 0, '{"crit":0.011}'),
  ('sandals', 'light_feet', 1, 'Sandals', 'hide', 5, 0.6, null, 0.01, '{}'),
  ('thighboots', 'light_feet', 2, 'Thigh Boots', 'hide', 15, 1.5, null, -0.01, '{}'),
  ('softshoes', 'light_feet', 3, 'Soft Shoes', 'hide', 25, 0.6, null, 0, '{"dodge":0.0065}'),
  ('cape', 'light_shoulders', 1, 'Cape', 'hide', 5, 0.65, null, 0, '{"dodge":0.0065}'),
  ('studdedspaulders', 'light_shoulders', 2, 'Studded Spaulders', 'hide', 15, 1.45, null, -0.01, '{}'),
  ('feathermantle', 'light_shoulders', 3, 'Feather Mantle', 'hide', 25, 0.65, null, 0, '{"crit":0.011}'),
  ('kaftan', 'robe_chest', 1, 'Kaftan', 'cloth', 5, 0.7, null, 0.02, '{}'),
  ('battlerobe', 'robe_chest', 2, 'Battle Robe', 'cloth', 15, 1.4, null, -0.02, '{}'),
  ('vestment', 'robe_chest', 3, 'Vestment', 'cloth', 25, 0.7, null, 0, '{"heal_pow":0.055}'),
  ('runerobe', 'robe_chest', 4, 'Rune Robe', 'cloth', 40, 0.7, null, 0, '{"mana_pct":0.06}'),
  ('starrobe', 'robe_chest', 5, 'Stargazer''s Robe', 'cloth', 55, 0.7, null, 0, '{"spen":0.035}'),
  ('wizardhat', 'robe_head', 1, 'Wizard Hat', 'cloth', 5, 0.6, null, 0, '{"spen":0.0175}'),
  ('turban', 'robe_head', 2, 'Turban', 'cloth', 15, 0.6, null, 0, '{"mregen":0.0018}'),
  ('mitre', 'robe_head', 3, 'Mitre', 'cloth', 25, 0.6, null, 0, '{"heal_pow":0.0275}'),
  ('hornedhood', 'robe_head', 4, 'Horned Hood', 'cloth', 40, 0.6, null, 0, '{"crit":0.011}'),
  ('longskirt', 'robe_legs', 1, 'Long Skirt', 'cloth', 5, 0.6, null, 0, '{"mregen":0.0021}'),
  ('widetrousers', 'robe_legs', 2, 'Wide Trousers', 'cloth', 15, 0.6, null, 0.01, '{}'),
  ('quilted', 'robe_legs', 3, 'Quilted Leggings', 'cloth', 25, 1.5, null, -0.01, '{}'),
  ('widesleeves', 'robe_hands', 1, 'Wide Sleeves', 'cloth', 5, 0.55, null, 0, '{"mana_pct":0.03}'),
  ('prayercords', 'robe_hands', 2, 'Prayer Cords', 'cloth', 15, 0.55, null, 0, '{"heal_pow":0.0275}'),
  ('runegloves', 'robe_hands', 3, 'Rune Gloves', 'cloth', 25, 0.55, null, 0, '{"spen":0.0175}'),
  ('footwraps', 'robe_feet', 1, 'Foot Wraps', 'cloth', 5, 0.55, null, 0.01, '{}'),
  ('feltboots', 'robe_feet', 2, 'Felt Boots', 'cloth', 15, 1.55, null, -0.01, '{}'),
  ('pointedshoes', 'robe_feet', 3, 'Pointed Shoes', 'cloth', 25, 0.55, null, 0, '{"mregen":0.0018}'),
  ('shawl', 'robe_shoulders', 1, 'Shawl', 'cloth', 5, 0.6, null, 0, '{"heal_pow":0.0275}'),
  ('highcollar', 'robe_shoulders', 2, 'High Collar', 'cloth', 15, 0.6, null, 0, '{"spen":0.0175}'),
  ('starcloak', 'robe_shoulders', 3, 'Star Cloak', 'cloth', 25, 0.6, null, 0, '{"mana_pct":0.03}'),
  ('signet', 'might', 1, 'Signet', 'gem', 5, 0.8, null, 0, '{"tenacity":0.04}'),
  ('bearring', 'might', 2, 'Bear Ring', 'gem', 15, 0.8, null, 0, '{"hp_pct":0.018}'),
  ('spikedring', 'might', 3, 'Spiked Ring', 'gem', 25, 0.8, null, 0, '{"crit_dmg":0.035}'),
  ('twistedring', 'might', 4, 'Twisted Ring', 'gem', 40, 0.8, null, 0, '{"broke:dmg":0.045}'),
  ('featherring', 'swift', 1, 'Feather Ring', 'gem', 5, 0.8, null, 0.03, '{}'),
  ('serpentring', 'swift', 2, 'Serpent Ring', 'gem', 15, 0.8, null, 0, '{"dodge":0.028}'),
  ('archerring', 'swift', 3, 'Archer''s Ring', 'gem', 25, 0.8, null, 0, '{"acc":0.035}'),
  ('catseye', 'swift', 4, 'Cat''s-Eye Ring', 'gem', 40, 0.8, null, 0, '{"crit":0.026}'),
  ('runering', 'sage', 1, 'Rune Ring', 'gem', 5, 0.8, null, 0, '{"mregen":0.003}'),
  ('starring', 'sage', 2, 'Star Ring', 'gem', 15, 0.8, null, 0, '{"mana_pct":0.05}'),
  ('eyering', 'sage', 3, 'All-Seeing Ring', 'gem', 25, 0.8, null, 0, '{"spen":0.03}'),
  ('haloring', 'sage', 4, 'Halo Ring', 'gem', 40, 0.8, null, 0, '{"heal_pow":0.04}'),
  ('clawnecklace', 'fang', 1, 'Claw Necklace', 'gem', 5, 0.8, null, 0, '{"crit":0.015}'),
  ('torc', 'fang', 2, 'War Torc', 'gem', 15, 0.8, null, 0, '{"first_strike":0.05}'),
  ('skullpendant', 'fang', 3, 'Skull Pendant', 'gem', 25, 0.8, null, 0, '{"lo:dmg":0.04}'),
  ('tuskcollar', 'fang', 4, 'Tusk Collar', 'gem', 40, 0.8, null, 0, '{"hurt:dmg":0.035}'),
  ('locket', 'ward', 1, 'Locket', 'gem', 5, 0.8, null, 0, '{"hp_pct":0.029}'),
  ('beadnecklace', 'ward', 2, 'Bead Necklace', 'gem', 15, 0.8, null, 0, '{"tenacity":0.065}'),
  ('gorget', 'ward', 3, 'Gorget', 'gem', 25, 0.8, null, 0, '{"first:taken":-0.055}'),
  ('shieldamulet', 'ward', 4, 'Shield Amulet', 'gem', 40, 0.8, null, 0, '{"block":0.024}'),
  ('moonpendant', 'focus', 1, 'Moon Pendant', 'gem', 5, 0.8, null, 0, '{"mana_pct":0.04}'),
  ('prayerbeads', 'focus', 2, 'Prayer Beads', 'gem', 15, 0.8, null, 0, '{"heal_pow":0.035}'),
  ('teardrop', 'focus', 3, 'Teardrop Pendant', 'gem', 25, 0.8, null, 0, '{"spen":0.025}'),
  ('keypendant', 'focus', 4, 'Key Pendant', 'gem', 40, 0.8, null, 0, '{"crit":0.017}'),
  ('motanka', 'idol', 1, 'Motanka Doll', 'carved', 5, 0.8, null, 0, '{"hp_pct":0.025}'),
  ('turtleidol', 'idol', 2, 'Turtle Idol', 'carved', 15, 0.8, null, 0, '{"first:taken":-0.05}'),
  ('warhorn', 'idol', 3, 'War Horn', 'carved', 25, 0.8, null, 0, '{"ally_dmg":0.04}'),
  ('hedgehog', 'idol', 4, 'Hedgehog Idol', 'carved', 40, 0.8, null, 0, '{"thorns":0.017}'),
  ('housespirit', 'idol', 5, 'Hearth Spirit', 'carved', 55, 0.8, null, 0, '{"gold_pct":0.07}'),
  ('compass', 'lens', 1, 'Compass', 'gem', 5, 0.8, null, 0, '{"acc":0.03}'),
  ('hourglass', 'lens', 2, 'Hourglass', 'gem', 15, 0.8, null, 0.025, '{}'),
  ('musicbox', 'lens', 3, 'Music Box', 'gem', 25, 0.8, null, 0, '{"heal_pow":0.045}'),
  ('crystalball', 'lens', 4, 'Crystal Ball', 'gem', 40, 0.8, null, 0, '{"spen":0.03}'),
  ('lantern', 'lens', 5, 'Lantern', 'gem', 55, 0.8, null, 0, '{"mregen":0.003}'),
  ('lightpick', 'tool_pick', 1, 'Light Pick', 'tool', 5, 1, null, 0, '{"w_speed":0.1,"w_yield":-0.06}'),
  ('mattock', 'tool_pick', 2, 'Mattock', 'tool', 15, 1, null, 0, '{"w_yield":0.09,"w_speed":-0.07}'),
  ('prospector', 'tool_pick', 3, 'Prospector''s Hammer', 'tool', 25, 1, null, 0, '{"w_finesse":0.06,"w_speed":-0.06}'),
  ('hatchet', 'tool_axe', 1, 'Hatchet', 'tool', 5, 1, null, 0, '{"w_speed":0.1,"w_yield":-0.06}'),
  ('splittingaxe', 'tool_axe', 2, 'Splitting Axe', 'tool', 15, 1, null, 0, '{"w_yield":0.09,"w_speed":-0.07}'),
  ('billhook', 'tool_axe', 3, 'Billhook', 'tool', 25, 1, null, 0, '{"w_steady":0.14,"w_speed":-0.04}'),
  ('grasshook', 'tool_sickle', 1, 'Grass Hook', 'tool', 5, 1, null, 0, '{"w_speed":0.1,"w_yield":-0.06}'),
  ('pruners', 'tool_sickle', 2, 'Pruning Shears', 'tool', 15, 1, null, 0, '{"w_steady":0.14,"w_speed":-0.04}'),
  ('herbknife', 'tool_sickle', 3, 'Herb Knife', 'tool', 25, 1, null, 0, '{"w_finesse":0.06,"w_speed":-0.06}'),
  ('guthook', 'tool_skinknife', 1, 'Gut Hook', 'tool', 5, 1, null, 0, '{"w_speed":0.1,"w_yield":-0.06}'),
  ('flenser', 'tool_skinknife', 2, 'Flensing Knife', 'tool', 15, 1, null, 0, '{"w_yield":0.09,"w_speed":-0.07}'),
  ('ulu', 'tool_skinknife', 3, 'Ulu', 'tool', 25, 1, null, 0, '{"w_finesse":0.06,"w_speed":-0.06}'),
  ('whiprod', 'tool_fishrod', 1, 'Whip Rod', 'carved', 5, 1, null, 0, '{"w_speed":0.1,"w_yield":-0.06}'),
  ('handnet', 'tool_fishrod', 2, 'Hand Net', 'carved', 15, 1, null, 0, '{"w_yield":0.09,"w_speed":-0.07}'),
  ('flyrod', 'tool_fishrod', 3, 'Fly Rod', 'carved', 25, 1, null, 0, '{"w_finesse":0.06,"w_speed":-0.06}'),
  ('handhammer', 'tool_hammer', 1, 'Hand Hammer', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('tongs', 'tool_hammer', 2, 'Smith''s Tongs', 'tool', 15, 1, null, 0, '{"w_steady":0.1,"w_speed":-0.06}'),
  ('planisher', 'tool_hammer', 3, 'Planishing Hammer', 'tool', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('twomansaw', 'tool_saw', 1, 'Two-Man Saw', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('handplane', 'tool_saw', 2, 'Hand Plane', 'tool', 15, 1, null, 0, '{"w_thrift":0.05,"w_speed":-0.08}'),
  ('fretsaw', 'tool_saw', 3, 'Fretsaw', 'tool', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('shears', 'tool_needle', 1, 'Tailor''s Shears', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('thimble', 'tool_needle', 2, 'Thimble', 'tool', 15, 1, null, 0, '{"w_steady":0.1,"w_speed":-0.06}'),
  ('spindle', 'tool_needle', 3, 'Spindle', 'tool', 25, 1, null, 0, '{"w_thrift":0.05,"w_speed":-0.08}'),
  ('hidescraper', 'tool_knife', 1, 'Hide Scraper', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('roundknife', 'tool_knife', 2, 'Round Knife', 'tool', 15, 1, null, 0, '{"w_thrift":0.05,"w_speed":-0.08}'),
  ('awl', 'tool_knife', 3, 'Awl', 'tool', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('grindwheel', 'tool_chisel', 1, 'Grinding Wheel', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('tweezers', 'tool_chisel', 2, 'Tweezers', 'tool', 15, 1, null, 0, '{"w_steady":0.1,"w_speed":-0.06}'),
  ('loupe', 'tool_chisel', 3, 'Loupe', 'tool', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('handmill', 'tool_mortar', 1, 'Hand Mill', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('scales', 'tool_mortar', 2, 'Scales', 'tool', 15, 1, null, 0, '{"w_thrift":0.05,"w_speed":-0.08}'),
  ('alembic', 'tool_mortar', 3, 'Alembic', 'tool', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('skillet', 'tool_cookpot', 1, 'Skillet', 'tool', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('chefknife', 'tool_cookpot', 2, 'Chef''s Knife', 'tool', 15, 1, null, 0, '{"w_thrift":0.05,"w_speed":-0.08}'),
  ('tastespoon', 'tool_cookpot', 3, 'Tasting Spoon', 'tool', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('runeburin', 'tool_rod', 1, 'Rune Burin', 'carved', 5, 1, null, 0, '{"w_speed":0.14,"w_finesse":-0.03}'),
  ('tuningfork', 'tool_rod', 2, 'Tuning Fork', 'carved', 15, 1, null, 0, '{"w_steady":0.1,"w_speed":-0.06}'),
  ('dowsing', 'tool_rod', 3, 'Dowsing Fork', 'carved', 25, 1, null, 0, '{"w_finesse":0.05,"w_speed":-0.08}'),
  ('flaskbelt', 'belt', 1, 'Flask Belt', 'hide', 5, 1.3, 0.65, 0, '{}'),
  ('sash', 'belt', 2, 'Sash', 'hide', 15, 0.8, 0.8, 0, '{"dodge":0.012}'),
  ('moneybelt', 'belt', 3, 'Money Belt', 'hide', 25, 0.8, 0.8, 0, '{"gold_pct":0.06}'),
  ('knifebelt', 'belt', 4, 'Knife Belt', 'hide', 40, 0.8, 0.8, 0, '{"first_strike":0.06}'),
  ('toolbelt', 'belt', 5, 'Tool Belt', 'hide', 55, 0.8, 0.8, 0, '{"wa_speed":0.06}'),
  ('doublebag', 'pack', 1, 'Double Bag', 'hide', 5, 1.2, 0.7, 0, '{}'),
  ('packbasket', 'pack', 2, 'Pack Basket', 'hide', 15, 0.7, 1.35, 0, '{}'),
  ('scoutpack', 'pack', 3, 'Scout''s Pack', 'hide', 25, 0.8, 0.8, 0, '{"dodge":0.012}'),
  ('healerbag', 'pack', 4, 'Healer''s Bag', 'hide', 40, 0.8, 0.8, 0, '{"heal_pow":0.03}'),
  ('peddlerbox', 'pack', 5, 'Peddler''s Box', 'hide', 55, 0.8, 0.8, 0, '{"gold_pct":0.06}'),
  ('hammock', 'camp_bedroll', 1, 'Hammock', 'hide', 5, 0.8, null, 0, '{"c_dark":0.12}'),
  ('sheepskins', 'camp_bedroll', 2, 'Sheepskins', 'hide', 15, 1.25, null, 0, '{"c_dark":-0.08}'),
  ('yurt', 'camp_tent', 1, 'Yurt', 'hide', 5, 0.8, null, 0, '{"c_rest":0.1}'),
  ('leanto', 'camp_tent', 2, 'Lean-To', 'hide', 15, 0.75, null, 0, '{"c_ward":0.3}'),
  ('grill', 'camp_spit', 1, 'Grill', 'tool', 5, 0.8, null, 0, '{"c_fire":0.15}'),
  ('smoker', 'camp_spit', 2, 'Smoker', 'tool', 15, 0.8, null, 0, '{"c_ward":0.2}'),
  ('samovar', 'camp_cauldron', 1, 'Samovar', 'tool', 5, 0.8, null, 0, '{"c_rest":0.08}'),
  ('tripod', 'camp_cauldron', 2, 'Tripod Kettle', 'tool', 15, 1.2, null, 0, '{"c_fire":-0.12}'),
  ('breadoven', 'camp_oven', 1, 'Bread Oven', 'tool', 5, 1.2, null, 0, '{"c_fire":-0.12}'),
  ('brazier', 'camp_oven', 2, 'Brazier', 'tool', 15, 0.8, null, 0, '{"c_dark":0.1}'),
  ('scarecrow', 'camp_wards', 1, 'Scarecrow', 'carved', 5, 1.2, null, 0, '{"c_rest":-0.06}'),
  ('bellline', 'camp_wards', 2, 'Bell Line', 'carved', 15, 0.8, null, 0, '{"c_rest":0.08}'),
  ('flightarrows', 'arrows', 1, 'Flight Arrows', 'arrow', 5, 0.85, null, 0, '{"far:dmg":0.04}'),
  ('whistlers', 'arrows', 2, 'Whistling Arrows', 'arrow', 15, 0.85, null, 0, '{"early:dmg":0.07}'),
  ('blunts', 'arrows', 3, 'Blunt Arrows', 'arrow', 25, 0.85, null, 0, '{"broke:dmg":0.08}'),
  ('forkheads', 'arrows', 4, 'Forked Arrows', 'arrow', 40, 0.85, null, 0, '{"lo:dmg":0.07}'),
  ('hookheads', 'arrows', 5, 'Hooked Arrows', 'arrow', 55, 0.85, null, 0, '{"dot:dmg":0.05}')
on conflict (id) do update set family = excluded.family, no = excluded.no, name = excluded.name, mat = excluded.mat, need = excluded.need, k = excluded.k, k2 = excluded.k2, speed = excluded.speed, mods = excluded.mods
  where (shapes.family, shapes.no, shapes.name, shapes.mat, shapes.need, shapes.k, shapes.k2, shapes.speed, shapes.mods) is distinct from (excluded.family, excluded.no, excluded.name, excluded.mat, excluded.need, excluded.k, excluded.k2, excluded.speed, excluded.mods);
-- <<< shapes

-- Prices, and the shaped pieces after their patterns (shapes_refresh() runs inside).
select public.recipes_price();

drop table if exists pg_temp.new_ammo, pg_temp.new_guns, pg_temp.ranged_first;
-- ---- Ukrainian (written by npm run l10n -- 0371) ----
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
-- Twenty texts and more by one hand within a second came with a file (Localization tab): they are corrected like those of a migration.
drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;

-- Interface, patch notes and journal lines (73)
with t(k, uk, src) as (values
  ('Arrows, bolts and shot have a slot of their own and take no bag space. Bows shoot arrows, crossbows shoot bolts, and pistols, muskets and blunderbusses shoot shot: one for each hit, used up when the fight ends. The Fletcher sells arrows; bolts and shot are made at the Ranged Workshop. With none left, the weapon hits for 60%.', 'Стріли, болти й кулі мають власну комірку й не займають місця в сумці. Луки стріляють стрілами, арбалети болтами, а пістолі, мушкети й мушкетони кулями: по одній штуці на влучання, витрачаються, коли бій закінчується. Стріли продає Стрілороб, а болти й кулі роблять у Стрілецькій майстерні. Коли запас скінчився, зброя б’є на 60%.', 'Arrows, bolts and shot have a slot of their own and take no bag space. Bows shoot arrows, crossbows shoot bolts, and pistols, muskets and blunderbusses shoot shot: one for each hit, used up when the fight ends. The Fletcher sells arrows; bolts and shot are made at the Ranged Workshop. With none left, the weapon hits for 60%.'),
  ('Empty. Bows shoot arrows, crossbows shoot bolts, and pistols, muskets and blunderbusses shoot shot.', 'Порожньо. Луки стріляють стрілами, арбалети болтами, а пістолі, мушкети й мушкетони кулями.', 'Empty. Bows shoot arrows, crossbows shoot bolts, and pistols, muskets and blunderbusses shoot shot.'),
  ('loaded', 'заряджено', 'loaded'),
  ('Equip a bow, a crossbow or a gun to shoot.', 'Візьми лук, арбалет чи вогнепальну зброю, щоб стріляти.', 'Equip a bow, a crossbow or a gun to shoot.'),
  ('Ammunition: {0}', 'Боєприпаси: {0}', 'Ammunition: {0}'),
  ('{0} bolts', '{0} болтів', '{0} bolts'),
  ('{0} shot', '{0} куль', '{0} shot'),
  ('{0} arrows to your ammunition slot', '{0} стріл у комірку боєприпасів', '{0} arrows to your ammunition slot'),
  ('{0} in your ammunition slot', '{0} у комірці боєприпасів', '{0} in your ammunition slot'),
  ('goes to your ammunition slot', 'піде в комірку боєприпасів', 'goes to your ammunition slot'),
  ('{0} They go to your ammunition slot, not your bag.', '{0} Вони йдуть у комірку боєприпасів, а не в сумку.', '{0} They go to your ammunition slot, not your bag.'),
  ('{0} in a bundle, {1}.', '{0} у пучку, {1}.', '{0} in a bundle, {1}.'),
  ('physical damage', 'фізична шкода', 'physical damage'),
  ('Goes to your ammunition slot (Hero tab), not your bag. A bow uses one arrow per hit; with no arrows it hits for 60%.', 'Іде в комірку боєприпасів (вкладка «Герой»), а не в сумку. Лук витрачає одну стрілу на влучання; без стріл б’є на 60%.', 'Goes to your ammunition slot (Hero tab), not your bag. A bow uses one arrow per hit; with no arrows it hits for 60%.'),
  ('Goes to your ammunition slot (Hero tab), not your bag. A crossbow uses one bolt per hit; with no bolts it hits for 60%.', 'Іде в комірку боєприпасів (вкладка «Герой»), а не в сумку. Арбалет витрачає один болт на влучання; без болтів б’є на 60%.', 'Goes to your ammunition slot (Hero tab), not your bag. A crossbow uses one bolt per hit; with no bolts it hits for 60%.'),
  ('Goes to your ammunition slot (Hero tab), not your bag. A pistol, a musket or a blunderbuss uses one shot per hit; with none it hits for 60%.', 'Іде в комірку боєприпасів (вкладка «Герой»), а не в сумку. Пістоль, мушкет чи мушкетон витрачає одну кулю на влучання; без куль б’є на 60%.', 'Goes to your ammunition slot (Hero tab), not your bag. A pistol, a musket or a blunderbuss uses one shot per hit; with none it hits for 60%.'),
  (' Either hand takes a one-handed weapon, a shield or a grimoire. A bow, a crossbow, a musket or a blunderbuss takes both hands; its ammunition sits in your ammunition slot.', ' У будь-яку руку можна взяти одноручну зброю, щит чи гримуар. Лук, арбалет, мушкет і мушкетон займають обидві руки; боєприпаси для них лежать у комірці боєприпасів.', ' Either hand takes a one-handed weapon, a shield or a grimoire. A bow, a crossbow, a musket or a blunderbuss takes both hands; its ammunition sits in your ammunition slot.'),
  ('Bolts', 'Болти', 'Bolts'),
  ('Shot', 'Кулі', 'Shot'),
  ('Crossbow and bolts', 'Арбалет і болти', 'Crossbow and bolts'),
  ('Crossbow without bolts: 60% damage', 'Арбалет без болтів: 60% шкоди', 'Crossbow without bolts: 60% damage'),
  ('No shop sells bolts: make them at the Ranged Workshop (Woodworking) or buy them from other players.', 'Болтів не продають у крамницях: зроби їх у Стрілецькій майстерні (Обробка деревини) або купи в інших гравців.', 'No shop sells bolts: make them at the Ranged Workshop (Woodworking) or buy them from other players.'),
  ('Gun and shot', 'Вогнепальна зброя й кулі', 'Gun and shot'),
  ('Gun without shot: 60% damage', 'Вогнепальна зброя без куль: 60% шкоди', 'Gun without shot: 60% damage'),
  ('No shop sells shot: make it at the Ranged Workshop (Smithing) or buy it from other players.', 'Куль не продають у крамницях: зроби їх у Стрілецькій майстерні (Ковальство) або купи в інших гравців.', 'No shop sells shot: make it at the Ranged Workshop (Smithing) or buy it from other players.'),
  ('The Fletcher of any city sells arrows by the quiver, and the Ranged Workshop makes them.', 'Стрілороб у будь-якому місті продає стріли сагайдаками, а Стрілецька майстерня їх виготовляє.', 'The Fletcher of any city sells arrows by the quiver, and the Ranged Workshop makes them.'),
  ('Your bolts add {0} attack', 'Твої болти дають ще {0} атаки', 'Your bolts add {0} attack'),
  ('Your shot adds {0} attack', 'Твої кулі дають ще {0} атаки', 'Your shot adds {0} attack'),
  ('Your shots hit harder at 1 step or closer', 'Твої постріли б’ють сильніше з 1 кроку чи ближче', 'Your shots hit harder at 1 step or closer'),
  ('A long weapon is clumsy with the monster on top of you. Fall back to open the distance.', 'Довга зброя незграбна, коли монстр упритул. Відступи, щоб збільшити відстань.', 'A long weapon is clumsy with the monster on top of you. Fall back to open the distance.'),
  ('Point blank +{0}%', 'Упритул +{0}%', 'Point blank +{0}%'),
  ('point blank +{0}', 'упритул +{0}', 'point blank +{0}'),
  ('Pistol', 'Пістоль', 'Pistol'),
  ('Musket', 'Мушкет', 'Musket'),
  ('Blunderbuss', 'Мушкетон', 'Blunderbuss'),
  ('Firearms', 'Вогнепальна зброя', 'Firearms'),
  ('firearms', 'вогнепальна зброя', 'firearms'),
  ('Attack with bows, crossbows, guns, daggers, fists, quarterstaves and lutes. Critical hit chance and accuracy.', 'Атака луками, арбалетами, вогнепальною зброєю, кинджалами, кулаками, бойовими палицями й лютнями. Шанс критичного удару та влучність.', 'Attack with bows, crossbows, guns, daggers, fists, quarterstaves and lutes. Critical hit chance and accuracy.'),
  ('Each point: +1.5 attack with bows, crossbows, guns, daggers, knuckles, lutes and quarterstaves (and a Monk''s bare fists), +0.25% critical chance and +0.1% accuracy.', 'Кожне очко: +1,5 атаки луками, арбалетами, вогнепальною зброєю, кинджалами, кастетами, лютнями й бойовими палицями (і голими кулаками Монаха), +0,25% шансу критичного удару та +0,1% влучності.', 'Each point: +1.5 attack with bows, crossbows, guns, daggers, knuckles, lutes and quarterstaves (and a Monk''s bare fists), +0.25% critical chance and +0.1% accuracy.'),
  ('Crossbows and guns; light armor, the goggles', 'Арбалети й вогнепальна зброя; легка броня, окуляри', 'Crossbows and guns; light armor, the goggles'),
  ('Builds things that hit for you. Dexterity, a crossbow or a gun; machines that grow part by part, or bottles of whatever was left over, and a boiler that is always one skill away from too much.', 'Будує речі, що б’ють замість тебе. Вправність, арбалет чи мушкет; машини, що ростуть деталь за деталлю, або склянки з усім, що лишилося, і котел, якому до «забагато» завжди бракує одного вміння.', 'Builds things that hit for you. Dexterity, a crossbow or a gun; machines that grow part by part, or bottles of whatever was left over, and a boiler that is always one skill away from too much.'),
  ('Bows, crossbows, guns and arrows by the quiver. Bolts and shot you make yourself. A bow without arrows is a stick with opinions.', 'Луки, арбалети, рушниці й стріли сагайдаками. Болти й кулі роби самостійно. Лук без стріл це палиця з власною думкою.', 'Bows, crossbows, guns and arrows by the quiver. Bolts and shot you make yourself. A bow without arrows is a stick with opinions.'),
  ('You shoot a bolt', 'Ти пускаєш болт', 'You shoot a bolt'),
  ('You fire', 'Ти стріляєш', 'You fire'),
  ('Out of bolts, you swing your crossbow', 'Болти скінчилися, ти б’єш арбалетом', 'Out of bolts, you swing your crossbow'),
  ('Out of shot, you swing your gun', 'Кулі скінчилися, ти б’єш прикладом', 'Out of shot, you swing your gun'),
  ('A parting shot strikes', 'Прощальний постріл влучає в', 'A parting shot strikes'),
  ('{0} shoots a bolt at', '{0} пускає болт і б’є', '{0} shoots a bolt at'),
  ('{0} fires at', '{0} стріляє й б’є', '{0} fires at'),
  ('Weapons, armor, ammunition', 'Зброя, броня, боєприпаси', 'Weapons, armor, ammunition'),
  ('My bow or gun hits for very little.', 'Мій лук чи рушниця б’є дуже слабко.', 'My bow or gun hits for very little.'),
  ('You have no ammunition for it (60% damage, reach 1), or the monster stands next to you (point blank: a bow loses 10%, a musket 15%). Arrows are sold at the Fletcher, bolts and shot are made at the Ranged Workshop; fall back (R) to open the distance.', 'Для неї немає боєприпасів (60% шкоди, досяжність 1) або монстр стоїть упритул (постріл упритул: лук втрачає 10%, мушкет 15%). Стріли продає Стрілороб, болти й кулі роблять у Стрілецькій майстерні; відступи (R), щоб збільшити відстань.', 'You have no ammunition for it (60% damage, reach 1), or the monster stands next to you (point blank: a bow loses 10%, a musket 15%). Arrows are sold at the Fletcher, bolts and shot are made at the Ranged Workshop; fall back (R) to open the distance.'),
  ('Pouch, belt, ammunition', 'Торба, пояс, боєприпаси', 'Pouch, belt, ammunition'),
  ('Consumables live in the pouch, arrows, bolts and shot in the ammunition slot; neither takes bag slots. The belt limits how many consumables you use per fight and carry.', 'Витратні речі лежать у торбі, стріли, болти й кулі в комірці боєприпасів; ні те, ні інше не займає місця в сумці. Пояс обмежує, скільки витратних речей ти застосовуєш за бій і носиш із собою.', 'Consumables live in the pouch, arrows, bolts and shot in the ammunition slot; neither takes bag slots. The belt limits how many consumables you use per fight and carry.'),
  ('<strong>Crossbow and goggles.</strong> The crossbow is the Artificer''s: two-handed, hits with Dexterity from 4 steps (so it stands in the back row of a party), ignores 20% of physical resistance, 5% slower than most. It shoots bolts, one per hit; without bolts it hits for 60% and reaches 1. You open a fight 1 step further away, and falling back looses a parting bolt at 50%. The Fletcher sells it, and it is crafted by Woodworking at the Ranged Workshop. The goggles are light headgear with Dexterity and Intellect, in all 18 tiers.', '<strong>Арбалет і окуляри.</strong> Арбалет належить Механікові: дворучний, б’є Вправністю з 4 кроків (тож у загоні стоїть у задньому ряду), ігнорує 20% фізичного опору, на 5% повільніший за більшість. Стріляє болтами, по одному на влучання; без болтів б’є на 60% і на 1 крок. Бій ти починаєш на крок далі, а відступаючи, пускаєш прощальний болт на 50%. Його продає Стрілороб, а виготовляють його Обробкою деревини у Стрілецькій майстерні. Окуляри це легкий головний убір із Вправністю та Інтелектом, у всіх 18 рангах.', '<strong>Crossbow and goggles.</strong> The crossbow is the Artificer''s: two-handed, hits with Dexterity from 4 steps (so it stands in the back row of a party), ignores 20% of physical resistance, 5% slower than most. It shoots bolts, one per hit; without bolts it hits for 60% and reaches 1. You open a fight 1 step further away, and falling back looses a parting bolt at 50%. The Fletcher sells it, and it is crafted by Woodworking at the Ranged Workshop. The goggles are light headgear with Dexterity and Intellect, in all 18 tiers.'),
  ('<strong>Guns.</strong> Three guns any hero may carry, all shooting shot with Dexterity and training the Firearms skill. The <strong>pistol</strong> is one-handed (reach 3, +5% crit, a parting shot when you fall back) and goes with another pistol, a shield or a grimoire. The <strong>musket</strong> is two-handed and slow (reach 7, ignores 30% of physical resistance, you open a fight 2 steps further away, +10% from 4 steps, −15% point blank). The <strong>blunderbuss</strong> is two-handed (reach 3, 25% more at 1 step or closer, 10% of its blows stun). The Fletcher sells them, and they are cast by Smithing at the Ranged Workshop.', '<strong>Вогнепальна зброя.</strong> Три види, які може носити будь-який герой; усі стріляють кулями, б’ють Вправністю й розвивають навичку «Вогнепальна зброя». <strong>Пістоль</strong> одноручний (досяжність 3, +5% криту, прощальний постріл, коли відступаєш) і носиться з іншим пістолем, щитом чи гримуаром. <strong>Мушкет</strong> дворучний і повільний (досяжність 7, ігнорує 30% фізичного опору, бій починаєш на 2 кроки далі, +10% з 4 кроків, −15% упритул). <strong>Мушкетон</strong> дворучний (досяжність 3, на 25% більше з 1 кроку чи ближче, 10% його ударів приголомшують). Їх продає Стрілороб, а відливають їх Ковальством у Стрілецькій майстерні.', '<strong>Guns.</strong> Three guns any hero may carry, all shooting shot with Dexterity and training the Firearms skill. The <strong>pistol</strong> is one-handed (reach 3, +5% crit, a parting shot when you fall back) and goes with another pistol, a shield or a grimoire. The <strong>musket</strong> is two-handed and slow (reach 7, ignores 30% of physical resistance, you open a fight 2 steps further away, +10% from 4 steps, −15% point blank). The <strong>blunderbuss</strong> is two-handed (reach 3, 25% more at 1 step or closer, 10% of its blows stun). The Fletcher sells them, and they are cast by Smithing at the Ranged Workshop.'),
  ('They are <strong>requirements</strong>: weapons, armor and tools of the Iron tier need 5, Silver 10, then 10 more for each tier up to 50 for Thornheart, 5 more for each up to 80 for Heartstone, and then 84, 88, 90, 95 and 100 for the last five. Workshop patterns need the same (materials a bit less). Accessories, shields and ammunition need none. Gear you wore when this came in set your starting proficiency.', 'Це <strong>вимоги</strong>: зброя, броня та інструменти рангу «Залізо» потребують 5, «Срібло» 10, далі ще по 10 за кожен ранг до 50 для рангу «Тернове серце», ще по 5 за кожен до 80 для рангу «Серцекамінь», а останні п’ять рангів 84, 88, 90, 95 і 100. Креслення Майстерні вимагають того самого (матеріали трохи менше). Аксесуари, щити й боєприпаси не вимагають нічого. Спорядження, вдягнене на тобі, коли це запровадили, визначило твою початкову навичку.', 'They are <strong>requirements</strong>: weapons, armor and tools of the Iron tier need 5, Silver 10, then 10 more for each tier up to 50 for Thornheart, 5 more for each up to 80 for Heartstone, and then 84, 88, 90, 95 and 100 for the last five. Workshop patterns need the same (materials a bit less). Accessories, shields and ammunition need none. Gear you wore when this came in set your starting proficiency.'),
  ('<strong>Long absences are worked out, not replayed.</strong> The game remembers your hero''s latest real fights against the monster (24 at most). When you come back far behind, it plays a few fights turn by turn and works the rest out in blocks: each missed fight goes like one of the remembered ones, picked at random, and loot, materials, food, essence, quest kills, proficiency, wear and used supplies are rolled with the same chances as in a played fight. A block ends at a level-up, at a defeat, or when bandages, potions or ammunition run low, and real fights take over. New gear, skills, a new style or a level start a fresh memory. The summary says how many fights were worked out.', '<strong>Довгу відсутність гра вираховує, а не розігрує заново.</strong> Гра пам’ятає останні справжні бої твого героя з цим монстром (щонайбільше 24). Коли ти повертаєшся з великим відставанням, вона розігрує кілька боїв хід за ходом, а решту вираховує блоками: кожен пропущений бій минає так, як один із запам’ятованих, обраний навмання, а здобич, матеріали, їжа, есенція, вбивства для завдань, досвід професій, знос і витрачені припаси розігруються з тими самими шансами, що й у зіграному бою. Блок закінчується на новому рівні, на поразці або коли бинти, зілля чи боєприпаси добігають кінця, і далі знову йдуть справжні бої. Нове спорядження, уміння, інший стиль або новий рівень починають пам’ять з нуля. У підсумку сказано, скільки боїв було вирахувано.', '<strong>Long absences are worked out, not replayed.</strong> The game remembers your hero''s latest real fights against the monster (24 at most). When you come back far behind, it plays a few fights turn by turn and works the rest out in blocks: each missed fight goes like one of the remembered ones, picked at random, and loot, materials, food, essence, quest kills, proficiency, wear and used supplies are rolled with the same chances as in a played fight. A block ends at a level-up, at a defeat, or when bandages, potions or ammunition run low, and real fights take over. New gear, skills, a new style or a level start a fresh memory. The summary says how many fights were worked out.'),
  ('<strong>Belt items are really used up</strong>, within your belt''s per-fight limits. Ammunition and gear durability are <strong>not</strong> used up.', '<strong>Речі з пояса справді витрачаються</strong>, у межах бойових лімітів твого пояса. Боєприпаси й міцність спорядження <strong>не</strong> витрачаються.', '<strong>Belt items are really used up</strong>, within your belt''s per-fight limits. Ammunition and gear durability are <strong>not</strong> used up.'),
  ('<strong>Ammunition</strong> has a slot of its own on the Hero tab, so it never takes bag space. Bows shoot <strong>arrows</strong>, crossbows <strong>bolts</strong>, pistols, muskets and blunderbusses <strong>shot</strong>. Arrows are sold at the Fletcher or made at the Ranged Workshop; bolts (Woodworking) and shot (Smithing) are only made there, and other players can sell them to you. Pick which to shoot, or let the game use your strongest. Each hit uses one; the fight screen shows how many are left. The attack of the ammunition adds to the weapon, and a better made weapon gets more out of it. With none left the weapon hits for 60%.', '<strong>Боєприпаси</strong> мають власну комірку на вкладці «Герой», тож ніколи не займають місця в сумці. Луки стріляють <strong>стрілами</strong>, арбалети <strong>болтами</strong>, пістолі, мушкети й мушкетони <strong>кулями</strong>. Стріли продає Стрілороб або їх роблять у Стрілецькій майстерні; болти (Обробка деревини) й кулі (Ковальство) роблять лише там, і їх можуть продати тобі інші гравці. Обери, чим стріляти, або хай гра бере найсильніші. Кожне влучання витрачає одну штуку; на екрані бою видно, скільки лишилося. Атака боєприпасів додається до зброї, і що краще зроблена зброя, то більше вона з них бере. Коли запас скінчився, зброя б’є на 60%.', '<strong>Ammunition</strong> has a slot of its own on the Hero tab, so it never takes bag space. Bows shoot <strong>arrows</strong>, crossbows <strong>bolts</strong>, pistols, muskets and blunderbusses <strong>shot</strong>. Arrows are sold at the Fletcher or made at the Ranged Workshop; bolts (Woodworking) and shot (Smithing) are only made there, and other players can sell them to you. Pick which to shoot, or let the game use your strongest. Each hit uses one; the fight screen shows how many are left. The attack of the ammunition adds to the weapon, and a better made weapon gets more out of it. With none left the weapon hits for 60%.'),
  ('<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows: one per hit; without arrows a bow hits for 60% and reaches 1), pistols, muskets and blunderbusses (need shot), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, need bolts), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2), banner spears (two-handed, Strength, reach 2), clock hands (two-handed, Intellect, reach 2), grave spades (two-handed, Vitality, reach 2), tridents (two-handed, Agility, reach 3), quills (two-handed, Intellect, reach 4) and decks of cards (two-handed, Spirit, reach 4). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.', '<strong>Види зброї</strong>: рубляча (більше критичних ударів), колюча (ігнорує частину фізичного опору), дробильна (може приголомшити, і монстр втратить наступну атаку), древкова (дальність, трохи ухилення і вільний удар по ворогові, що підходить), бойові палиці, луки (дальність 7, далекі постріли; потрібні стріли, одна на влучання; без стріл лук б’є на 60% і на 1 крок), пістолі, мушкети й мушкетони (потрібні кулі), жезли й посохи (таємні стріли та шкода закляттями), коси (дворучні, ріжуть силою заклять і посилюють призваних), тотеми (одноручні, сила заклять і шкода закляттями, друга рука вільна), лютні (дворучні, Вправність, дальність 4), ланцюгові леза (дворучні, Спритність, дальність 3), арбалети (дворучні, Вправність, дальність 4, потрібні болти), клинки клятви (дворучні, Рішучість, дальність 2), подвійні клинки (дворучні, Дух, дальність 2), списи зі стягом (дворучні, Сила, дальність 2), годинникові стрілки (дворучні, Інтелект, дальність 2), заступи (дворучні, Живучість, дальність 2), тризуби (дворучні, Спритність, дальність 3), пера (дворучні, Інтелект, дальність 4) і колоди карт (дворучні, Дух, дальність 4). Дворучна зброя б’є значно сильніше, але повільніше. Таблиця видів зброї в розділі «Таблиці й числа» показує кожен вид із числами.', '<strong>Weapon kinds</strong>: slashing (more crits), piercing (ignores part of physical resistance), blunt (can stun, so the monster loses its next attack), polearms (reach, a little dodge, and a free strike on a foe that steps in), quarterstaves, bows (reach 7, long shots; need arrows: one per hit; without arrows a bow hits for 60% and reaches 1), pistols, muskets and blunderbusses (need shot), wands and staves (arcane bolts plus spell damage), scythes (two-handed, cut with your spell attack and carry summon power), totems (one-handed, spell attack and spell damage, the other hand free), lutes (two-handed, Dexterity, reach 4), chain blades (two-handed, Agility, reach 3), crossbows (two-handed, Dexterity, reach 4, need bolts), vowblades (two-handed, Resolve, reach 2), twinblades (two-handed, Spirit, reach 2), banner spears (two-handed, Strength, reach 2), clock hands (two-handed, Intellect, reach 2), grave spades (two-handed, Vitality, reach 2), tridents (two-handed, Agility, reach 3), quills (two-handed, Intellect, reach 4) and decks of cards (two-handed, Spirit, reach 4). Two-handers hit much harder but swing slower. The Weapon kinds table under Tables & numbers lists every kind with its numbers.'),
  ('<strong>Crafting takes time</strong>: materials 4 + 2 seconds per tier, brews and ammunition 6 + 3 per tier, items 12 + 8 per tier, made 1% faster per profession level, never under 3 seconds a piece. One job takes as many pieces as you have materials for. Everything is checked when you start; materials are used and results rolled when the job ends, also while you are away. <em>Stop</em> makes the pieces already finished and costs nothing for the rest. You stay at the bench while you work.', '<strong>Ремесло потребує часу</strong>: матеріали 4 + 2 секунди за ранг, зілля та боєприпаси 6 + 3 за ранг, предмети 12 + 8 за ранг; кожен рівень професії пришвидшує роботу на 1%, але не менше ніж 3 секунди на штуку. Одна робота вміщує стільки штук, на скільки тобі вистачить матеріалів. Усе перевіряється на старті; матеріали витрачаються, а результати визначаються, коли робота завершується, зокрема й поки тебе немає. <em>Зупинити</em> видає вже готові штуки й нічого не коштує за решту. Поки працюєш, ти лишаєшся біля верстата.', '<strong>Crafting takes time</strong>: materials 4 + 2 seconds per tier, brews and ammunition 6 + 3 per tier, items 12 + 8 per tier, made 1% faster per profession level, never under 3 seconds a piece. One job takes as many pieces as you have materials for. Everything is checked when you start; materials are used and results rolled when the job ends, also while you are away. <em>Stop</em> makes the pieces already finished and costs nothing for the rest. You stay at the bench while you work.'),
  ('<strong>Exceptional work</strong>: at or above the asked level each piece has <strong>2% + 1% for every level above</strong> (at most 60%) to come out exceptional. Materials, brews and ammunition: double the amount. Items: at least Superior quality, and five tries at a rarity above the pattern''s own.', '<strong>Винятково вдала робота</strong>: на потрібному рівні й вище кожна штука має <strong>2% + 1% за кожен рівень понад</strong> (щонайбільше 60%) вийти винятковою. Матеріали, зілля й боєприпаси: подвійна кількість. Предмети: щонайменше якість «Добірна» і п’ять спроб на рідкісність, вищу за власну рідкісність креслення.', '<strong>Exceptional work</strong>: at or above the asked level each piece has <strong>2% + 1% for every level above</strong> (at most 60%) to come out exceptional. Materials, brews and ammunition: double the amount. Items: at least Superior quality, and five tries at a rarity above the pattern''s own.'),
  ('<strong>Aim for a rarity</strong>: every gear recipe (weapons, armor, shields, jewelry, backpacks, belts and tools; not ammunition, materials or brews) has a <strong>Rarity</strong> picker. Left at <em>As it comes</em>, crafting works as before. Pick a rarity above the pattern''s own and every piece that comes out is <strong>at least that rare</strong>, with the bonuses and the +10% stats per step that go with it, but fewer pieces come out: each step up multiplies the chance by <strong>45%</strong> (one step 45%, two 20%, three 9%, four 4%, five 2%), improved by 2% of itself for every profession level you are above the pattern, and never better than 85%. An aimed piece also <strong>costs more</strong>: the pattern''s materials and fee are multiplied by 1.5 for one step up and by another 0.5 for every further step (×2, ×2.5, ×3, ×3.5, ×4), each material rounded up; the recipe row shows the raised amounts as soon as you pick a rarity. This comes on top of the fail chance for working above your skill. A piece that does not come out is an ordinary failure: the materials are spent and half the time Junk is left. A piece that does come out still rolls the usual upward steps from the aimed rarity (5% a step, 1.5% into Epic and Legendary, 8% into Mythical), so it can be <strong>rarer than you aimed</strong>; exceptional work tries five times for that. The picker shows the chance for every rarity, and the result line counts the pieces that beat the aim. Open the recipe''s details (tap its name) and they follow the picker: the rarity tag, the base stats at that rarity, how many random bonuses it rolls, the comparison with what you wear and what the Junk Dealer would pay.', '<strong>Ціль на рідкісність</strong>: кожен рецепт спорядження (зброя, броня, щити, прикраси, наплічники, пояси та інструменти; не боєприпаси, не матеріали й не зілля) має перемикач <strong>Рідкісність</strong>. Якщо лишити <em>Як вийде</em>, ремесло працює, як раніше. Обери рідкісність, вищу за власну рідкісність креслення, і кожна вдала штука буде <strong>щонайменше такою рідкісною</strong>, з бонусами та +10% характеристик за кожен крок, але вдаватиметься менше штук: кожен крок вгору множить шанс на <strong>45%</strong> (один крок 45%, два 20%, три 9%, чотири 4%, п’ять 2%); шанс кращає на 2% від себе за кожен рівень професії понад креслення й ніколи не буває вищим за 85%. Штука з ціллю також <strong>коштує дорожче</strong>: матеріали й плата креслення множаться на 1,5 за один крок і ще на 0,5 за кожен наступний (×2, ×2,5, ×3, ×3,5, ×4), кожен матеріал округлюється вгору; рядок рецепта показує збільшені кількості, щойно ти обереш рідкісність. Це додається до шансу невдачі за роботу понад твою навичку. Штука, що не вдалася, це звичайна невдача: матеріали витрачені, а в половині випадків лишається мотлох. Вдала штука все одно кидає звичайні кроки вгору від обраної рідкісності (5% за крок, 1,5% в епічну й легендарну, 8% у міфічну), тож може вийти <strong>рідкіснішою, ніж ти цілився</strong>; винятково вдала робота пробує це п’ять разів. Перемикач показує шанс для кожної рідкісності, а рядок результату рахує штуки, що перевершили ціль. Відкрий подробиці рецепта (натисни назву), і вони підуть за перемикачем: позначка рідкісності, основні характеристики за цієї рідкісності, скільки випадкових бонусів випаде, порівняння з тим, що на тобі, і скільки заплатив би Скупник.', '<strong>Aim for a rarity</strong>: every gear recipe (weapons, armor, shields, jewelry, backpacks, belts and tools; not ammunition, materials or brews) has a <strong>Rarity</strong> picker. Left at <em>As it comes</em>, crafting works as before. Pick a rarity above the pattern''s own and every piece that comes out is <strong>at least that rare</strong>, with the bonuses and the +10% stats per step that go with it, but fewer pieces come out: each step up multiplies the chance by <strong>45%</strong> (one step 45%, two 20%, three 9%, four 4%, five 2%), improved by 2% of itself for every profession level you are above the pattern, and never better than 85%. An aimed piece also <strong>costs more</strong>: the pattern''s materials and fee are multiplied by 1.5 for one step up and by another 0.5 for every further step (×2, ×2.5, ×3, ×3.5, ×4), each material rounded up; the recipe row shows the raised amounts as soon as you pick a rarity. This comes on top of the fail chance for working above your skill. A piece that does not come out is an ordinary failure: the materials are spent and half the time Junk is left. A piece that does come out still rolls the usual upward steps from the aimed rarity (5% a step, 1.5% into Epic and Legendary, 8% into Mythical), so it can be <strong>rarer than you aimed</strong>; exceptional work tries five times for that. The picker shows the chance for every rarity, and the result line counts the pieces that beat the aim. Open the recipe''s details (tap its name) and they follow the picker: the rarity tag, the base stats at that rarity, how many random bonuses it rolls, the comparison with what you wear and what the Junk Dealer would pay.'),
  ('<strong>What takes what</strong>: metal weapons, shields and heavy armor are tempered with metal; bows, crossbows, staves, wands, totems, quarterstaves, lutes, quills and decks of cards with wood; light and medium armor and grimoires with leather; robes with cloth. A ring, a necklace or an artifact takes a <strong>second stone</strong>: a cut gem, which works just like a temper. A <strong>tool</strong> gets a <strong>handle</strong> of any wood, with work lines instead of fighting ones, a belt or a backpack a <strong>lining</strong> of leather. Camp gear and ammunition take none.', '<strong>Що чим гартують</strong>: металеву зброю, щити й важку броню металом; луки, арбалети, посохи, жезли, тотеми, бойові посохи, лютні, пера й колоди карт деревиною; легку й середню броню та гримуари шкірою; мантії тканиною. Каблучка, намисто чи артефакт приймає <strong>другий камінь</strong>: огранований самоцвіт, який діє так само, як гарт. <strong>Інструмент</strong> отримує <strong>руків’я</strong> з будь-якої деревини, з робочими рядками замість бойових, а пояс чи наплічник шкіряну <strong>підкладку</strong>. Табірне спорядження й боєприпаси нічого не приймають.', '<strong>What takes what</strong>: metal weapons, shields and heavy armor are tempered with metal; bows, crossbows, staves, wands, totems, quarterstaves, lutes, quills and decks of cards with wood; light and medium armor and grimoires with leather; robes with cloth. A ring, a necklace or an artifact takes a <strong>second stone</strong>: a cut gem, which works just like a temper. A <strong>tool</strong> gets a <strong>handle</strong> of any wood, with work lines instead of fighting ones, a belt or a backpack a <strong>lining</strong> of leather. Camp gear and ammunition take none.'),
  ('<strong>Ranged Workshop</strong> (Ysolde Quill): bows, crossbows, guns, lutes, arrows, bolts, shot and light armor (with the light headgear of the classes).', '<strong>Стрілецька майстерня</strong> (Ізольда Квілл): луки, арбалети, вогнепальна зброя, лютні, стріли, болти, кулі й легка броня (разом із легкими головними уборами класів).', '<strong>Ranged Workshop</strong> (Ysolde Quill): bows, crossbows, guns, lutes, arrows, bolts, shot and light armor (with the light headgear of the classes).'),
  ('Bolts and Shot', 'Болти й кулі', 'Bolts and Shot'),
  ('Crossbows now need bolts, one for each hit. No shop sells them: you make them at the Ranged Workshop with Woodworking, or buy them from other players.', 'Арбалетам тепер потрібні болти, по одному на влучання. Крамниці їх не продають: роби їх у Стрілецькій майстерні Обробкою деревини або купуй в інших гравців.', 'Crossbows now need bolts, one for each hit. No shop sells them: you make them at the Ranged Workshop with Woodworking, or buy them from other players.'),
  ('Everyone who owns a crossbow, and every Artificer, has been given 5,000 bolts, so no crossbow is left unable to shoot. A new Artificer starts with 1,000.', 'Кожен, хто має арбалет, і кожен Механік отримали 5000 болтів, тож жоден арбалет не лишився без змоги стріляти. Новий Механік починає з 1000.', 'Everyone who owns a crossbow, and every Artificer, has been given 5,000 bolts, so no crossbow is left unable to shoot. A new Artificer starts with 1,000.'),
  ('New ranged weapons in all 18 tiers: the one-handed pistol, the long musket and the blunderbuss, each with three shapes of its own. The Fletcher sells them, and you can cast them at the Ranged Workshop.', 'Нова далекобійна зброя у всіх 18 рангах: одноручний пістоль, довгий мушкет і мушкетон, кожна з трьома власними формами. Їх продає Стрілороб, а ще їх можна відлити в Стрілецькій майстерні.', 'New ranged weapons in all 18 tiers: the one-handed pistol, the long musket and the blunderbuss, each with three shapes of its own. The Fletcher sells them, and you can cast them at the Ranged Workshop.'),
  ('Guns shoot shot, made at the Ranged Workshop with Smithing, and train the new Firearms skill.', 'Вогнепальна зброя стріляє кулями, які роблять у Стрілецькій майстерні Ковальством, і розвиває нову навичку «Вогнепальна зброя».', 'Guns shoot shot, made at the Ranged Workshop with Smithing, and train the new Firearms skill.'),
  ('The quiver is now an ammunition slot beside your mount on the Hero screen. It holds arrows, bolts and shot, and you pick which of each to shoot.', 'Замість сагайдака тепер комірка боєприпасів біля твого коня на екрані героя. У ній лежать стріли, болти й кулі, і ти обираєш, якими з кожного виду стріляти.', 'The quiver is now an ammunition slot beside your mount on the Hero screen. It holds arrows, bolts and shot, and you pick which of each to shoot.'),
  ('Arrows add their attack again: since the quiver arrived they had added nothing. Bows and crossbows were lowered to match, so with plain ammunition of their level they hit exactly as hard as before. Better ammunition now hits harder, and cheaper ammunition softer.', 'Стріли знову додають свою атаку: відколи з’явився сагайдак, вони не давали нічого. Луки й арбалети відповідно послаблено, тож зі звичайними боєприпасами свого рівня вони б’ють так само сильно, як і раніше. Кращі боєприпаси тепер б’ють сильніше, а дешевші слабше.', 'Arrows add their attack again: since the quiver arrived they had added nothing. Bows and crossbows were lowered to match, so with plain ammunition of their level they hit exactly as hard as before. Better ammunition now hits harder, and cheaper ammunition softer.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0371 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (120)
with t(k, uk, src) as (values
  ('Copper Pistol', 'Пістоль з міді', 'Copper Pistol'),
  ('Iron Pistol', 'Пістоль із заліза', 'Iron Pistol'),
  ('Silver Pistol', 'Пістоль зі срібла', 'Silver Pistol'),
  ('Blackiron Pistol', 'Пістоль із чорнозаліза', 'Blackiron Pistol'),
  ('Starsilver Pistol', 'Пістоль із зоресрібла', 'Starsilver Pistol'),
  ('Emberite Pistol', 'Пістоль з жариту', 'Emberite Pistol'),
  ('Thornheart Pistol', 'Пістоль з терносерця', 'Thornheart Pistol'),
  ('Rimesteel Pistol', 'Пістоль з паморозевої сталі', 'Rimesteel Pistol'),
  ('Duskiron Pistol', 'Пістоль із сутінкового заліза', 'Duskiron Pistol'),
  ('Moonsteel Pistol', 'Пістоль з місячної сталі', 'Moonsteel Pistol'),
  ('Skyforged Pistol', 'Пістоль з небесної сталі', 'Skyforged Pistol'),
  ('Sunbrass Pistol', 'Пістоль із сонячної латуні', 'Sunbrass Pistol'),
  ('Heartstone Pistol', 'Пістоль із серцекаменю', 'Heartstone Pistol'),
  ('Kingsgold Pistol', 'Пістоль з королівського золота', 'Kingsgold Pistol'),
  ('Vaelsteel Pistol', 'Пістоль з ваельської сталі', 'Vaelsteel Pistol'),
  ('Godmarrow Pistol', 'Пістоль з божої кістки', 'Godmarrow Pistol'),
  ('Gloomsilver Pistol', 'Пістоль з морочного срібла', 'Gloomsilver Pistol'),
  ('Worldsteel Pistol', 'Пістоль зі світової сталі', 'Worldsteel Pistol'),
  ('Copper Musket', 'Мушкет з міді', 'Copper Musket'),
  ('Iron Musket', 'Мушкет із заліза', 'Iron Musket'),
  ('Silver Musket', 'Мушкет зі срібла', 'Silver Musket'),
  ('Blackiron Musket', 'Мушкет із чорнозаліза', 'Blackiron Musket'),
  ('Starsilver Musket', 'Мушкет із зоресрібла', 'Starsilver Musket'),
  ('Emberite Musket', 'Мушкет з жариту', 'Emberite Musket'),
  ('Thornheart Musket', 'Мушкет з терносерця', 'Thornheart Musket'),
  ('Rimesteel Musket', 'Мушкет з паморозевої сталі', 'Rimesteel Musket'),
  ('Duskiron Musket', 'Мушкет із сутінкового заліза', 'Duskiron Musket'),
  ('Moonsteel Musket', 'Мушкет з місячної сталі', 'Moonsteel Musket'),
  ('Skyforged Musket', 'Мушкет з небесної сталі', 'Skyforged Musket'),
  ('Sunbrass Musket', 'Мушкет із сонячної латуні', 'Sunbrass Musket'),
  ('Heartstone Musket', 'Мушкет із серцекаменю', 'Heartstone Musket'),
  ('Kingsgold Musket', 'Мушкет з королівського золота', 'Kingsgold Musket'),
  ('Vaelsteel Musket', 'Мушкет з ваельської сталі', 'Vaelsteel Musket'),
  ('Godmarrow Musket', 'Мушкет з божої кістки', 'Godmarrow Musket'),
  ('Gloomsilver Musket', 'Мушкет з морочного срібла', 'Gloomsilver Musket'),
  ('Worldsteel Musket', 'Мушкет зі світової сталі', 'Worldsteel Musket'),
  ('Copper Blunderbuss', 'Мушкетон з міді', 'Copper Blunderbuss'),
  ('Iron Blunderbuss', 'Мушкетон із заліза', 'Iron Blunderbuss'),
  ('Silver Blunderbuss', 'Мушкетон зі срібла', 'Silver Blunderbuss'),
  ('Blackiron Blunderbuss', 'Мушкетон із чорнозаліза', 'Blackiron Blunderbuss'),
  ('Starsilver Blunderbuss', 'Мушкетон із зоресрібла', 'Starsilver Blunderbuss'),
  ('Emberite Blunderbuss', 'Мушкетон з жариту', 'Emberite Blunderbuss'),
  ('Thornheart Blunderbuss', 'Мушкетон з терносерця', 'Thornheart Blunderbuss'),
  ('Rimesteel Blunderbuss', 'Мушкетон з паморозевої сталі', 'Rimesteel Blunderbuss'),
  ('Duskiron Blunderbuss', 'Мушкетон із сутінкового заліза', 'Duskiron Blunderbuss'),
  ('Moonsteel Blunderbuss', 'Мушкетон з місячної сталі', 'Moonsteel Blunderbuss'),
  ('Skyforged Blunderbuss', 'Мушкетон з небесної сталі', 'Skyforged Blunderbuss'),
  ('Sunbrass Blunderbuss', 'Мушкетон із сонячної латуні', 'Sunbrass Blunderbuss'),
  ('Heartstone Blunderbuss', 'Мушкетон із серцекаменю', 'Heartstone Blunderbuss'),
  ('Kingsgold Blunderbuss', 'Мушкетон з королівського золота', 'Kingsgold Blunderbuss'),
  ('Vaelsteel Blunderbuss', 'Мушкетон з ваельської сталі', 'Vaelsteel Blunderbuss'),
  ('Godmarrow Blunderbuss', 'Мушкетон з божої кістки', 'Godmarrow Blunderbuss'),
  ('Gloomsilver Blunderbuss', 'Мушкетон з морочного срібла', 'Gloomsilver Blunderbuss'),
  ('Worldsteel Blunderbuss', 'Мушкетон зі світової сталі', 'Worldsteel Blunderbuss'),
  ('Case of Rough Bolts', 'Скринька болтів грубої роботи', 'Case of Rough Bolts'),
  ('Pouch of Rough Shot', 'Торбинка куль грубої роботи', 'Pouch of Rough Shot'),
  ('Case of Broadhead Bolts', 'Скринька широколезих болтів', 'Case of Broadhead Bolts'),
  ('Pouch of Wide Shot', 'Торбинка великих куль', 'Pouch of Wide Shot'),
  ('Case of Pitch Bolts', 'Скринька болтів зі смолою', 'Case of Pitch Bolts'),
  ('Pouch of Pitch Shot', 'Торбинка куль зі смолою', 'Pouch of Pitch Shot'),
  ('Case of Barbed Bolts', 'Скринька зазублених болтів', 'Case of Barbed Bolts'),
  ('Pouch of Barbed Shot', 'Торбинка колючих куль', 'Pouch of Barbed Shot'),
  ('Case of Rime Bolts', 'Скринька болтів з інеєм', 'Case of Rime Bolts'),
  ('Pouch of Rime Shot', 'Торбинка куль з інеєм', 'Pouch of Rime Shot'),
  ('Case of Bodkin Bolts', 'Скринька бронебійних болтів', 'Case of Bodkin Bolts'),
  ('Pouch of Piercing Shot', 'Торбинка бронебійних куль', 'Pouch of Piercing Shot'),
  ('Case of Stormcrag Bolts', 'Скринька болтів з грозової скелі', 'Case of Stormcrag Bolts'),
  ('Pouch of Stormcrag Shot', 'Торбинка куль з грозової скелі', 'Pouch of Stormcrag Shot'),
  ('Case of Thornheart Bolts', 'Скринька болтів з терносерця', 'Case of Thornheart Bolts'),
  ('Pouch of Thornheart Shot', 'Торбинка куль з терносерця', 'Pouch of Thornheart Shot'),
  ('Case of Rimesteel Bolts', 'Скринька болтів з паморозевої сталі', 'Case of Rimesteel Bolts'),
  ('Pouch of Rimesteel Shot', 'Торбинка куль з паморозевої сталі', 'Pouch of Rimesteel Shot'),
  ('Case of Duskiron Bolts', 'Скринька болтів з сутінкового заліза', 'Case of Duskiron Bolts'),
  ('Pouch of Duskiron Shot', 'Торбинка куль з сутінкового заліза', 'Pouch of Duskiron Shot'),
  ('Case of Moonsteel Bolts', 'Скринька болтів з місячної сталі', 'Case of Moonsteel Bolts'),
  ('Pouch of Moonsteel Shot', 'Торбинка куль з місячної сталі', 'Pouch of Moonsteel Shot'),
  ('Case of Skyforge Bolts', 'Скринька болтів з небесної сталі', 'Case of Skyforge Bolts'),
  ('Pouch of Skyforge Shot', 'Торбинка куль з небесної сталі', 'Pouch of Skyforge Shot'),
  ('Case of Sunbrass Bolts', 'Скринька болтів із сонячної латуні', 'Case of Sunbrass Bolts'),
  ('Pouch of Sunbrass Shot', 'Торбинка куль із сонячної латуні', 'Pouch of Sunbrass Shot'),
  ('Case of Heartstone Bolts', 'Скринька болтів з серцекаменю', 'Case of Heartstone Bolts'),
  ('Pouch of Heartstone Shot', 'Торбинка куль з серцекаменю', 'Pouch of Heartstone Shot'),
  ('Case of Kingsgold Bolts', 'Скринька болтів з королівського золота', 'Case of Kingsgold Bolts'),
  ('Pouch of Kingsgold Shot', 'Торбинка куль з королівського золота', 'Pouch of Kingsgold Shot'),
  ('Case of Vaelsteel Bolts', 'Скринька болтів з ваельської сталі', 'Case of Vaelsteel Bolts'),
  ('Pouch of Vaelsteel Shot', 'Торбинка куль з ваельської сталі', 'Pouch of Vaelsteel Shot'),
  ('Case of Godmarrow Bolts', 'Скринька болтів з божої кістки', 'Case of Godmarrow Bolts'),
  ('Pouch of Godmarrow Shot', 'Торбинка куль з божої кістки', 'Pouch of Godmarrow Shot'),
  ('Case of Gloomsilver Bolts', 'Скринька болтів з морочного срібла', 'Case of Gloomsilver Bolts'),
  ('Pouch of Gloomsilver Shot', 'Торбинка куль з морочного срібла', 'Pouch of Gloomsilver Shot'),
  ('Case of Worldsteel Bolts', 'Скринька болтів зі світової сталі', 'Case of Worldsteel Bolts'),
  ('Pouch of Worldsteel Shot', 'Торбинка куль зі світової сталі', 'Pouch of Worldsteel Shot'),
  ('Duelling Pistol', 'Дуельний пістоль', 'Duelling Pistol'),
  ('Wheellock', 'Колісцевий пістоль', 'Wheellock'),
  ('Pepperbox', 'Багатоствольний пістоль', 'Pepperbox'),
  ('Carbine', 'Карабін', 'Carbine'),
  ('Long Musket', 'Довгий мушкет', 'Long Musket'),
  ('Hand Cannon', 'Ручна гармата', 'Hand Cannon'),
  ('Dragon', 'Дракон', 'Dragon'),
  ('Scattergun', 'Дробовик', 'Scattergun'),
  ('Boarding Gun', 'Абордажний мушкетон', 'Boarding Gun'),
  ('Pistol', 'Пістоль', 'Pistol'),
  ('Musket', 'Мушкет', 'Musket'),
  ('Blunderbuss', 'Мушкетон', 'Blunderbuss'),
  ('Firearms', 'Вогнепальна зброя', 'Firearms'),
  ('Pistols, muskets and blunderbusses.', 'Пістолі, мушкети й мушкетони.', 'Pistols, muskets and blunderbusses.'),
  ('Held in both hands; your ammunition slot feeds it. +2% crit, reach 7, and you open every fight 2 steps further away. Long shot: +15% damage from 4 steps or more. Point blank: 10% less at 1 step or closer. Falling back looses a parting shot at 50%. Needs arrows.', 'Тримають обома руками, стріли бере з комірки боєприпасів. +2% криту, досяжність 7, і кожен бій ти починаєш на 2 кроки далі. Далекий постріл: +15% шкоди з 4 кроків і далі. Упритул: на 10% менше за 1 крок чи ближче. Відступаючи, ти стріляєш на прощання на 50% сили. Потрібні стріли.', 'Held in both hands; your ammunition slot feeds it. +2% crit, reach 7, and you open every fight 2 steps further away. Long shot: +15% damage from 4 steps or more. Point blank: 10% less at 1 step or closer. Falling back looses a parting shot at 50%. Needs arrows.'),
  ('Two-handed. It hits with Dexterity from 4 steps and ignores 20% of physical resistance, 5% slower. You open every fight 1 step further away, and falling back looses a parting bolt at 50%. Needs bolts.', 'Дворучний. Б’є Вправністю з 4 кроків і ігнорує 20% фізичного опору, на 5% повільніший. Кожен бій ти починаєш на крок далі, а відступаючи, пускаєш прощальний болт на 50% сили. Потрібні болти.', 'Two-handed. It hits with Dexterity from 4 steps and ignores 20% of physical resistance, 5% slower. You open every fight 1 step further away, and falling back looses a parting bolt at 50%. Needs bolts.'),
  ('One hand. Shoots from your ammunition slot with Dexterity from 3 steps. +5% crit, and falling back looses a parting shot at 50%. Goes with another pistol, a shield or a grimoire. Needs shot.', 'Одна рука. Стріляє з комірки боєприпасів Вправністю з 3 кроків. +5% криту, а відступаючи, ти стріляєш на прощання на 50% сили. Носиться з іншим пістолем, щитом чи гримуаром. Потрібні кулі.', 'One hand. Shoots from your ammunition slot with Dexterity from 3 steps. +5% crit, and falling back looses a parting shot at 50%. Goes with another pistol, a shield or a grimoire. Needs shot.'),
  ('Two hands. A slow, heavy shot: reach 7, ignores 30% of physical resistance, 20% slower. You open every fight 2 steps further away. Long shot: +10% damage from 4 steps or more. Point blank: 15% less at 1 step or closer. Needs shot.', 'Дві руки. Повільний важкий постріл: досяжність 7, ігнорує 30% фізичного опору, на 20% повільніший. Кожен бій ти починаєш на 2 кроки далі. Далекий постріл: +10% шкоди з 4 кроків і далі. Упритул: на 15% менше за 1 крок чи ближче. Потрібні кулі.', 'Two hands. A slow, heavy shot: reach 7, ignores 30% of physical resistance, 20% slower. You open every fight 2 steps further away. Long shot: +10% damage from 4 steps or more. Point blank: 15% less at 1 step or closer. Needs shot.'),
  ('Two hands. Reach 3. Point blank: 25% more at 1 step or closer. 10% chance to stun, 15% slower, and falling back looses a parting shot at 50%. Needs shot.', 'Дві руки. Досяжність 3. Упритул: на 25% більше за 1 крок чи ближче. 10% шансу приголомшити, на 15% повільніший, а відступаючи, ти стріляєш на прощання на 50% сили. Потрібні кулі.', 'Two hands. Reach 3. Point blank: 25% more at 1 step or closer. 10% chance to stun, 15% slower, and falling back looses a parting shot at 50%. Needs shot.'),
  ('Scraps of lead, rolled round between two stones.', 'Обрізки свинцю, обкатані між двома каменями.', 'Scraps of lead, rolled round between two stones.'),
  ('Soft lead that spreads on the way in.', 'М’який свинець, що розпливається всередині рани.', 'Soft lead that spreads on the way in.'),
  ('Each ball is packed in pitch. Do not keep it near the stove.', 'Кожну кулю обліплено смолою. Біля печі не тримай.', 'Each ball is packed in pitch. Do not keep it near the stove.'),
  ('Every ball has a nail wound round it.', 'Кожну кулю обмотано цвяхом.', 'Every ball has a nail wound round it.'),
  ('Balls of Rimefang ice in a bag that is always wet.', 'Кулі з льоду Інеєвого Ікла в торбинці, що завжди мокра.', 'Balls of Rimefang ice in a bag that is always wet.'),
  ('A steel core for narrow gaps in mail.', 'Сталеве осердя для вузьких щілин у кольчузі.', 'A steel core for narrow gaps in mail.'),
  ('The pouch hums before the storm does.', 'Торбинка гуде ще до того, як загуде гроза.', 'The pouch hums before the storm does.'),
  ('A briar seed in every ball. Some of them sprout.', 'У кожній кулі насінина терну. Деякі проростають.', 'A briar seed in every ball. Some of them sprout.'),
  ('Cast twice, so that it remembers its shape.', 'Відлито двічі, щоб пам’ятало свою форму.', 'Cast twice, so that it remembers its shape.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, '0371 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

drop table if exists pg_temp.came_in_bulk;
notify pgrst, 'reload schema';
