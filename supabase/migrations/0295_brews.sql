-- "Brews": the last things of the workshops, remedies and food, get patterns and natures too (Arsen, 2026-12-23: "come up with a system like this for everything"). A Healing Draught can be
-- made as a Healing Dram, Cordial, Bitters or Decoction, and one extra herb can go into any brew and into any pot. Re-runnable. How it works: docs/DEVELOPMENT.md, "Brews and extra herbs".
--
-- A made-up brew is a row of its own in consumables, written the first time somebody makes it: id '<brew>~<form>~<herb>', base_id = the brew. All it does stands in the columns fights, duels,
-- parties and the pouch read anyway. Whoever picks brews by a rule must say "base_id is null". Forms, herbs and stems are written by scripts/brews/gen.mjs.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Forms and herbs
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.brew_forms (
  id text primary key, family text not null, no int not null, name text not null, need int not null default 0, k numeric not null default 1,
  heal numeric not null default 0, mana numeric not null default 0, atk numeric not null default 0, ward numeric not null default 0, crit numeric not null default 0,
  turns int not null default 0, out int not null default 1, cost numeric not null default 1, blurb text);
comment on table public.brew_forms is 'k: what is left of the brew''s own numbers; heal to crit: added to it; turns: how much longer its boosts last; out: times as many bottles; cost: times the materials; need: Alchemy';
create table if not exists public.herbs (
  id text primary key references public.resources (id), tier int not null, heal numeric not null default 0, mana numeric not null default 0, atk numeric not null default 0,
  ward numeric not null default 0, crit numeric not null default 0, turns int not null default 0, blast text, virtue text not null);
comment on table public.herbs is 'What one extra herb adds to a brew; blast: the damage a thrown flask does with it; virtue: what it adds to a dish';
alter table public.brew_forms enable row level security;
alter table public.herbs enable row level security;
drop policy if exists "brew forms for all" on public.brew_forms;
create policy "brew forms for all" on public.brew_forms for select to anon, authenticated using (true);
drop policy if exists "herbs for all" on public.herbs;
create policy "herbs for all" on public.herbs for select to anon, authenticated using (true);
grant select on public.brew_forms, public.herbs to anon, authenticated;

alter table public.consumables add column if not exists stem text, add column if not exists base_id text references public.consumables (id), add column if not exists form text references public.brew_forms (id),
  add column if not exists herb text references public.herbs (id);
create index if not exists consumables_base_id on public.consumables (base_id);
-- >>> brews (written by scripts/brews/gen.mjs)
insert into public.brew_forms (id, family, no, name, need, k, heal, mana, atk, ward, crit, turns, out, cost, blurb) values
  ('gauze', 'salve', 1, 'Gauze', 5, 0.6, 0, 0, 0, 0, 0, 0, 2, 1, 'Thin strips, soaked and dried. There is always one more.'),
  ('compress', 'salve', 2, 'Compress', 15, 0.85, 0, 0, 0, 0.1, 0, 0, 1, 1, 'Cold, wet and bound tight. What comes next hurts less.'),
  ('liniment', 'salve', 3, 'Liniment', 25, 0.85, 0, 0, 0.1, 0, 0, 0, 1, 1, 'It burns, and then the arm is ten years younger.'),
  ('plaster', 'salve', 4, 'Plaster', 40, 1.2, 0, 0, 0, 0, 0, 0, 1, 1.5, 'Laid on thick, by somebody who does not count pennies.'),
  ('dram', 'draught', 1, 'Dram', 5, 0.6, 0, 0, 0, 0, 0, 0, 2, 1, 'One swallow. Then there is another.'),
  ('cordial', 'draught', 2, 'Cordial', 15, 0.85, 0, 0.2, 0, 0, 0, 0, 1, 1, 'Sweet enough to wake the head as well.'),
  ('bitters', 'draught', 3, 'Bitters', 25, 0.85, 0, 0, 0, 0, 0.08, 0, 1, 1, 'You make a face, and then you see everything very clearly.'),
  ('decoction', 'draught', 4, 'Decoction', 40, 1.2, 0, 0, 0, 0, 0, 0, 1, 1.5, 'Boiled down until the spoon stands in it.'),
  ('drops', 'vial', 1, 'Drops', 5, 0.6, 0, 0, 0, 0, 0, 0, 2, 1, 'Counted out on the tongue, never on the hand.'),
  ('infusion', 'vial', 2, 'Infusion', 15, 0.85, 0, 0, 0, 0.1, 0, 0, 1, 1, 'Warm, and it stays warm under the skin.'),
  ('philter', 'vial', 3, 'Philter', 25, 0.85, 0.15, 0, 0, 0, 0, 0, 1, 1, 'Made for the head, but the body drinks too.'),
  ('extract', 'vial', 4, 'Extract', 40, 1.15, 0, 0, 0.08, 0, 0, 0, 1, 1.5, 'A whole meadow in a bottle as small as a thumb.'),
  ('powder', 'oil', 1, 'Powder', 5, 0.6, 0, 0, 0, 0, 0, 0, 2, 1, 'A pinch will do. Keep it dry.'),
  ('resin', 'oil', 2, 'Resin', 15, 0.75, 0, 0, 0, 0, 0, 2, 1, 1, 'Slow to start and slow to leave.'),
  ('spark', 'oil', 3, 'Spark', 25, 1.3, 0, 0, 0, 0, 0, -1, 1, 1, 'Everything at once, and then it is over.'),
  ('balsam', 'oil', 4, 'Balsam', 40, 0.85, 0.15, 0, 0, 0, 0, 0, 1, 1, 'It closes the cuts you have, and sees about the next ones.'),
  ('squib', 'flask', 1, 'Squib', 5, 0.6, 0, 0, 0, 0, 0, 0, 2, 1, 'Small, loud and never alone.'),
  ('censer', 'flask', 2, 'Censer', 15, 0.75, 0, 0, 0, 0.15, 0, 0, 1, 1, 'It smokes long after it has burst. Stand in the smoke.'),
  ('flare', 'flask', 3, 'Flare', 25, 0.85, 0, 0, 0, 0, 0.1, 0, 1, 1, 'For a moment there are no shadows to hide in.'),
  ('cask', 'flask', 4, 'Cask', 40, 1.2, 0, 0, 0, 0, 0, 0, 1, 1.5, 'Roll it, do not throw it. Then run.')
on conflict (id) do update set family = excluded.family, no = excluded.no, name = excluded.name, need = excluded.need, k = excluded.k, heal = excluded.heal, mana = excluded.mana, atk = excluded.atk,
  ward = excluded.ward, crit = excluded.crit, turns = excluded.turns, out = excluded.out, cost = excluded.cost, blurb = excluded.blurb;
insert into public.herbs (id, tier, heal, mana, atk, ward, crit, turns, blast, virtue) values
  ('herb_1', 1, 0.04, 0, 0, 0, 0, 0, null, 'vigor'),
  ('herb_2', 2, 0.03, 0, 0.04, 0, 0, 0, null, 'hearty'),
  ('herb_3', 3, 0, 0.06, 0, 0, 0, 0, 'poison', 'bright'),
  ('herb_4', 4, 0, 0, 0.08, 0, 0, 0, 'fire', 'fiery'),
  ('herb_5', 5, 0, 0, 0, 0.08, 0, 0, 'frost', 'stony'),
  ('herb_6', 6, 0, 0, 0, 0, 0.05, 0, 'lightning', 'swift'),
  ('herb_7', 7, 0, 0, 0.06, 0.05, 0, 0, 'physical', 'hearty'),
  ('herb_11', 8, 0, 0.05, 0, 0.08, 0, 0, 'frost', 'stony'),
  ('herb_8', 9, 0, 0, 0, 0, 0.07, 0, 'shadow', 'keen'),
  ('herb_12', 10, 0, 0.12, 0, 0, 0, 0, 'arcane', 'bright'),
  ('herb_9', 11, 0, 0, 0, 0, 0.05, 1, 'lightning', 'swift'),
  ('herb_13', 12, 0.05, 0, 0.1, 0, 0, 0, 'fire', 'fiery'),
  ('herb_10', 13, 0.11, 0, 0, 0, 0, 0, null, 'vigor'),
  ('herb_14', 14, 0, 0, 0.08, 0.08, 0, 0, null, 'lucky'),
  ('herb_15', 15, 0.07, 0.09, 0, 0, 0, 0, 'arcane', 'bright'),
  ('herb_16', 16, 0, 0, 0, 0.15, 0, 0, 'poison', 'stony'),
  ('herb_17', 17, 0, 0, 0, 0, 0.08, 1, 'shadow', 'keen'),
  ('herb_18', 18, 0.05, 0.05, 0.07, 0.07, 0, 0, null, 'lucky')
on conflict (id) do update set tier = excluded.tier, heal = excluded.heal, mana = excluded.mana, atk = excluded.atk, ward = excluded.ward, crit = excluded.crit, turns = excluded.turns, blast = excluded.blast,
  virtue = excluded.virtue;
update public.consumables c set stem = x.stem from (values
  ('bandage', 'Meadow'),
  ('herbal_poultice', 'Herbal'),
  ('thornmend_wrap', 'Thornmend'),
  ('elder_salve', 'Elder'),
  ('duskbloom_salve', 'Duskbloom'),
  ('healing_draught', 'Healing'),
  ('briarblood_tonic', 'Briarblood'),
  ('greater_draught', 'Greater Healing'),
  ('kings_elixir', 'King''s'),
  ('phoenix_draught', 'Phoenix'),
  ('heartvine_draught', 'Heartvine'),
  ('dewdrop_vial', 'Dewdrop'),
  ('moonwort_tincture', 'Moonwort'),
  ('blue_thistle', 'Blue Thistle'),
  ('starwater_flask', 'Starwater'),
  ('ember_of_lore', 'Lore'),
  ('wellspring_essence', 'Wellspring'),
  ('primal_draught', 'Primal'),
  ('skyreed_tonic', 'Skyreed'),
  ('whetstone_oil', 'Whetstone'),
  ('warding_charm', 'Warding'),
  ('hawkeye_drops', 'Hawkeye'),
  ('ironbark_tonic', 'Ironbark'),
  ('berserker_brew', 'Berserker'),
  ('elixir_of_might', 'Might'),
  ('titan_brew', 'Titan'),
  ('heartstone_ward', 'Heartstone'),
  ('firepot', 'Fire'),
  ('frost_flask', 'Frost'),
  ('venom_phial', 'Venom'),
  ('stormglass', 'Storm'),
  ('shadowflask', 'Shadow'),
  ('void_bomb', 'Void')
) x(id, stem) where c.id = x.id and c.stem is distinct from x.stem;
-- <<< brews

/** Which forms a brew has. Mirrored in lib/brews.ts. */
create or replace function public.brew_family(c public.consumables) returns text language sql immutable set search_path = '' as $$
  select case when c.bomb_mult > 0 then 'flask' else case c.category when 'medical' then 'salve' when 'potion' then 'draught' when 'mana' then 'vial' when 'other' then 'oil' end end
$$;
revoke all on function public.brew_family(public.consumables) from public, anon, authenticated;

/** The numbers and the name of a brew in this form with this herb. Mirrored in lib/brews.ts, tests/db/brews.test.mjs compares them. */
create or replace function public.brew_numbers(b public.consumables, f public.brew_forms, h public.herbs) returns public.consumables language plpgsql stable set search_path = '' as $$
declare n public.consumables := b; k numeric := coalesce(f.k, 1); own boolean := b.atk_pct > 0 or b.ward_pct > 0 or b.crit_pct > 0; hn text; per numeric;
begin
  if f.id is null and h.id is null then return b; end if;
  n.id := b.id || coalesce('~' || f.id, '') || coalesce('~' || h.id, '');
  n.base_id := b.id; n.form := f.id; n.herb := h.id; n.stem := null; n.brewed_only := true;
  n.name := case when f.id is null then b.name else b.stem || ' ' || f.name end;
  if h.id is not null then select x.name into hn from public.resources x where x.id = h.id; n.name := n.name || ' with ' || hn; end if;
  n.flavor := coalesce(f.blurb, b.flavor);
  n.heal_pct := least(1, round(b.heal_pct * k + coalesce(f.heal, 0) + coalesce(h.heal, 0), 2));
  n.mana_pct := least(1, round(b.mana_pct * k + coalesce(f.mana, 0) + coalesce(h.mana, 0), 2));
  n.atk_pct := round(b.atk_pct * k + coalesce(f.atk, 0) + coalesce(h.atk, 0), 2);
  n.ward_pct := round(b.ward_pct * k + coalesce(f.ward, 0) + coalesce(h.ward, 0), 2);
  n.crit_pct := round(b.crit_pct * k + coalesce(f.crit, 0) + coalesce(h.crit, 0), 2);
  n.bomb_mult := round(b.bomb_mult * k, 2);
  if b.bomb_mult > 0 then n.bomb_type := coalesce(h.blast, b.bomb_type); end if;
  -- a brew without boosts of its own gets three turns for the ones it is given
  n.buff_turns := case when n.atk_pct > 0 or n.ward_pct > 0 or n.crit_pct > 0 then greatest(1, (case when own then b.buff_turns else 3 end) + coalesce(f.turns, 0) + coalesce(h.turns, 0)) else 0 end;
  -- the price: more materials for one lot, or more bottles from it, and the herb
  per := coalesce((select r.out_qty from public.recipes r where r.out_kind = 'consumable' and r.out_id = b.id order by r.id limit 1), 1) * coalesce(f.out, 1);
  n.price := greatest(1, round(b.price * coalesce(f.cost, 1) / coalesce(f.out, 1) + coalesce((select x.value from public.resources x where x.id = h.id), 0) / per))::int;
  return n;
end $$;
revoke all on function public.brew_numbers(public.consumables, public.brew_forms, public.herbs) from public, anon, authenticated;

/** The id of a brew in this form with this herb; its row is written if nobody has made it yet. */
create or replace function public.brew_template(p_brew text, p_form text, p_herb text) returns text language plpgsql security definer set search_path = '' as $$
declare b public.consumables; f public.brew_forms; h public.herbs; n public.consumables;
begin
  select * into b from public.consumables where id = p_brew and base_id is null;
  if nullif(p_form, '') is not null then
    select * into f from public.brew_forms where id = p_form;
    if b.id is null or f.id is null or b.stem is null or f.family is distinct from public.brew_family(b) then
      raise exception 'There is no such shape for %', coalesce(b.name, p_brew) using detail = public.err_ev('e_shape_none', jsonb_build_array(coalesce(b.name, p_brew)));
    end if;
  end if;
  if nullif(p_herb, '') is not null then
    select * into h from public.herbs where id = p_herb;
    if h.id is null then raise exception 'Only a herb can go into a brew' using detail = public.err_ev('e_brew_herb', '[]'::jsonb); end if;
  end if;
  n := public.brew_numbers(b, f, h);
  if n.id <> b.id then insert into public.consumables select n.* on conflict (id) do nothing; end if;
  return n.id;
end $$;
revoke all on function public.brew_template(text, text, text) from public, anon, authenticated;

/** Writes the numbers of all made-up brews again (after a change of forms, herbs or the brews themselves). */
create or replace function public.brews_refresh() returns void language plpgsql security definer set search_path = '' as $$
declare r record; n public.consumables;
begin
  for r in select x.id, b, f, h from public.consumables x join public.consumables b on b.id = x.base_id left join public.brew_forms f on f.id = x.form left join public.herbs h on h.id = x.herb loop
    n := public.brew_numbers(r.b, r.f, r.h);
    update public.consumables y set name = n.name, flavor = n.flavor, heal_pct = n.heal_pct, mana_pct = n.mana_pct, atk_pct = n.atk_pct, ward_pct = n.ward_pct, crit_pct = n.crit_pct, buff_turns = n.buff_turns,
      bomb_mult = n.bomb_mult, bomb_type = n.bomb_type, price = n.price, min_level = n.min_level, sort = n.sort, slot = n.slot, category = n.category where y.id = r.id;
  end loop;
end $$;
revoke all on function public.brews_refresh() from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. The bench: the form comes in tv.shape and the herb in tv.temper, like the shape and temper of gear
-- ---------------------------------------------------------------------------------------------------------------
/** The recipe as it is brewed now: another bottle, more or fewer of them, other materials. p_check: also asks for the skill. */
create or replace function public.brew_recipe(cid uuid, r public.recipes, p_check boolean default false) returns public.recipes language plpgsql security definer set search_path = '' as $$
declare fid text := nullif(current_setting('tv.shape', true), ''); hid text := nullif(current_setting('tv.temper', true), ''); f public.brew_forms; h public.herbs; lv int; pn text; need int;
begin
  if r.out_kind is distinct from 'consumable' or (fid is null and hid is null) then return r; end if;
  r.out_id := public.brew_template(r.out_id, fid, hid);
  if p_check then lv := public.prof_level(cid, r.prof); select name into pn from public.proficiencies where id = r.prof; end if;
  if fid is not null then
    select * into f from public.brew_forms where id = fid;
    if p_check and lv < f.need then
      raise exception 'To make a % you need % % (you have %)', f.name, pn, f.need, lv using detail = public.err_ev('e_shape_skill', jsonb_build_array(f.name, pn, f.need, lv));
    end if;
    r.out_qty := r.out_qty * f.out;
    r.inputs := (select jsonb_object_agg(key, ceil(value::int * f.cost)::int) from jsonb_each_text(r.inputs));
  end if;
  if hid is not null then
    select * into h from public.herbs where id = hid; need := public.prof_need(h.tier);
    if p_check and lv < need then
      raise exception 'To brew with % you need % % (you have %)', (select name from public.resources where id = hid), pn, need, lv
        using detail = public.err_ev('e_brew_herb_skill', jsonb_build_array((select name from public.resources where id = hid), pn, need, lv));
    end if;
    r.inputs := r.inputs || jsonb_build_object(hid, coalesce((r.inputs ->> hid)::int, 0) + 1);
  end if;
  select c.name into r.name from public.consumables c where c.id = r.out_id;
  return r;
end $$;
revoke all on function public.brew_recipe(uuid, public.recipes, boolean) from public, anon, authenticated;

select pg_temp.patch('public.craft_untaxed(text, integer)',
$a$  if nullif(current_setting('tv.shape', true), '') is not null then   /* v0380 shapes */$a$,
$b$  if r.out_kind = 'consumable' then   /* brews */
    r := public.brew_recipe(c.id, r, true); tmp := null;
  elsif nullif(current_setting('tv.shape', true), '') is not null then   /* v0380 shapes */$b$);
select pg_temp.patch('public.craft_now(text, integer)',
$a$  tier := case when r.id is null then 0$a$,
$b$  if r.id is not null then r := public.brew_recipe(c.id, r); end if;   /* brews */
  tier := case when r.id is null then 0$b$);
select pg_temp.patch('public.alchemy_bonus(uuid, text, integer)',
$a$  ch := public.alchemy_extra_chance(cid);$a$,
$b$  r := public.brew_recipe(cid, r);   /* brews */
  ch := public.alchemy_extra_chance(cid);$b$);
-- the dry run inside undoes what it made, so the row of a new brew is written here
select pg_temp.patch('public.craft_start(text, integer, text, text, text, text)',
$a$  if shp is not null then perform public.shape_template($a$,
$b$  if exists (select 1 from public.recipes where id = p_recipe and out_kind = 'consumable') then perform public.brew_template((select out_id from public.recipes where id = p_recipe), shp, tmp);   /* brews */
  elsif shp is not null then perform public.shape_template($b$);
select pg_temp.patch('public.craft(text, integer)',
$a$'name', coalesce((select t.name$a$,
$b$'name', coalesce(case when r.out_kind = 'consumable' then (public.brew_recipe(c.id, r)).name end /* brews */, (select t.name$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. In a fight a weak boost no longer ends a strong one of the same kind: a Compress would put out a Heartstone Ward
-- ---------------------------------------------------------------------------------------------------------------
/** Whether a boost is at least as strong as the one of its kind that is running. h: the hero of a fight or of a duel (atk and buffs). */
create or replace function public.brew_beats(h jsonb, k text, add numeric) returns boolean language sql immutable set search_path = '' as $$
  select coalesce((select case when k = 'atk' then add * ((h ->> 'atk')::numeric - (x ->> 'add')::numeric) else add end >= (x ->> 'add')::numeric - 0.011
                     from jsonb_array_elements(case when jsonb_typeof(h -> 'buffs') = 'array' then h -> 'buffs' else '[]'::jsonb end) x where x ->> 'k' = k limit 1), true)
$$;
revoke all on function public.brew_beats(jsonb, text, numeric) from public, anon, authenticated;
/** Whether using this would be a waste: it does nothing but boost, and something stronger of every kind of it is running. */
create or replace function public.brew_idle(h jsonb, k public.consumables) returns boolean language sql immutable set search_path = '' as $$
  select k.heal_pct <= 0 and k.mana_pct <= 0 and k.bomb_mult <= 0 and k.atk_pct + k.ward_pct + k.crit_pct > 0
     and not (k.atk_pct > 0 and public.brew_beats(h, 'atk', k.atk_pct)) and not (k.ward_pct > 0 and public.brew_beats(h, 'ward', k.ward_pct)) and not (k.crit_pct > 0 and public.brew_beats(h, 'crit', k.crit_pct))
$$;
revoke all on function public.brew_idle(jsonb, public.consumables) from public, anon, authenticated;
select pg_temp.patch('public.battle_use(public.battles, text)', $a$  update public.character_consumables set qty = qty - 1 where character_id = b.character_id and consumable_id = k.id;$a$,
$b$  if public.brew_idle(b.hero, k) then raise exception 'A stronger boost of this kind is still working' using detail = public.err_ev('e_brew_weaker', '[]'::jsonb); end if;
  update public.character_consumables set qty = qty - 1 where character_id = b.character_id and consumable_id = k.id;$b$);
select pg_temp.patch('public.pvp_use_item(public.pvp_fights, integer, integer, text)', $a$  update public.character_consumables set qty = qty - 1 where character_id = (a ->> 'id')::uuid and consumable_id = k.id;$a$,
$b$  if public.brew_idle(a, k) then raise exception 'A stronger boost of this kind is still working' using detail = public.err_ev('e_brew_weaker', '[]'::jsonb); end if;
  update public.character_consumables set qty = qty - 1 where character_id = (a ->> 'id')::uuid and consumable_id = k.id;$b$);
select pg_temp.patch('public.battle_use(public.battles, text)', $a$  if k.atk_pct > 0 then$a$, $b$  if k.atk_pct > 0 and public.brew_beats(b.hero, 'atk', k.atk_pct) then$b$);
select pg_temp.patch('public.battle_use(public.battles, text)', $a$  if k.ward_pct > 0 then$a$, $b$  if k.ward_pct > 0 and public.brew_beats(b.hero, 'ward', k.ward_pct) then$b$);
select pg_temp.patch('public.battle_use(public.battles, text)', $a$  if k.crit_pct > 0 then$a$, $b$  if k.crit_pct > 0 and public.brew_beats(b.hero, 'crit', k.crit_pct) then$b$);
select pg_temp.patch('public.pvp_use_item(public.pvp_fights, integer, integer, text)', $a$  if k.atk_pct > 0 then$a$, $b$  if k.atk_pct > 0 and public.brew_beats(p.state -> 'f' -> ai, 'atk', k.atk_pct) then$b$);
select pg_temp.patch('public.pvp_use_item(public.pvp_fights, integer, integer, text)', $a$  if k.ward_pct > 0 then$a$, $b$  if k.ward_pct > 0 and public.brew_beats(p.state -> 'f' -> ai, 'ward', k.ward_pct) then$b$);
select pg_temp.patch('public.pvp_use_item(public.pvp_fights, integer, integer, text)', $a$  if k.crit_pct > 0 then$a$, $b$  if k.crit_pct > 0 and public.brew_beats(p.state -> 'f' -> ai, 'crit', k.crit_pct) then$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Lists of brews: the plain ones, and those a hero carries
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.get_city_state_core()',
$a$(select json_agg(k order by k.sort) from public.consumables k)$a$,
$b$(select json_agg(k order by k.sort, k.id) from public.consumables k where k.base_id is null or exists (select 1 from public.character_consumables x where x.character_id = c.id and x.consumable_id = k.id and x.qty > 0)
      or exists (select 1 from public.character_belt x where x.character_id = c.id and k.id in (x.consumable_id, x.mana_id)))$b$);
select pg_temp.patch('public.battle_kit(uuid)', $a$order by k.sort)$a$, $b$order by k.sort, k.id)$b$);
select pg_temp.patch('public.junk_refresh(text)', $a$from public.consumables order by$a$, $b$from public.consumables where base_id is null order by$b$);
select pg_temp.patch('public.recipes_price()', $a$  perform public.shapes_refresh();$a$, $b$  perform public.brews_refresh(); perform public.shapes_refresh();$b$);
select pg_temp.patch('public.tr_content_rows()',
$a$    union all select 'Items', name, 'Consumable: ' || id from public.consumables
    union all select 'Items', flavor, 'Consumable flavor: ' || name from public.consumables
$a$,
$b$    union all select 'Items', name, 'Consumable: ' || id from public.consumables where base_id is null
    union all select 'Items', flavor, 'Consumable flavor: ' || name from public.consumables where base_id is null
    union all select 'Items', stem || ' {0}', 'The name of a brew: {0} is Cordial, Drops, Resin...' from public.consumables where stem is not null
    union all select 'Items', name, 'Form of a brew: ' || id from public.brew_forms
    union all select 'Items', blurb, 'Form of a brew: ' || name from public.brew_forms
$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 5. One herb in a pot of food. It stands among the ingredients (one unit) and gives its virtue on top: it changes neither the taste nor the strength of the dish, and makes no more of it.
-- ---------------------------------------------------------------------------------------------------------------
alter table public.dishes add column if not exists herb text references public.herbs (id), add column if not exists herb_v text, add column if not exists herb_x numeric;
comment on column public.dishes.herb is 'The extra herb: herb_v its virtue, herb_x how strong it is. Such a dish is a copy of the plain one (base_id), like the better qualities.';

select pg_temp.patch('public.pot_dish(jsonb, text)',
$a$  nour int := 0; hyd int := 0; tox int := 0; spoil int := 999;
begin
$a$,
$b$  nour int := 0; hyd int := 0; tox int := 0; spoil int := 999; hrb public.herbs; hqty int;   /* herbs */
begin
  if exists (select 1 from jsonb_object_keys(coalesce(p_items, '{}'::jsonb)) e(k) where e.k like 'herb\_%') then
    select count(*), sum(greatest(0, value::numeric)) into kinds, hqty from jsonb_each_text(p_items) where key like 'herb\_%';
    select x.* into hrb from public.herbs x where p_items ? x.id limit 1;
    if kinds <> 1 or hqty <> 1 or hrb.id is null then raise exception 'One herb goes into a pot' using detail = public.err_ev('e_cook_herb', '[]'::jsonb); end if;
    d := public.pot_dish(p_items - hrb.id, p_method);
    d.herb := hrb.id; d.herb_v := hrb.virtue; d.herb_x := round(0.3 * least(public.tier_pow(hrb.tier), d.tier + 2), 2);
    d.ingredients := p_items; d.sig := d.sig || '|' || hrb.id;
    select name into best from public.resources where id = hrb.id;
    d.name := d.name || ' with ' || best; d.name_parts := d.name_parts || jsonb_build_object('herb', best);
    return d;
  end if;
$b$);

create or replace function public.dish_bonus(d public.dishes) returns jsonb language sql immutable set search_path = '' as $$
  select case when d.herb_v is null then z.b else z.b || jsonb_build_object(z.k, round(coalesce((z.b ->> z.k)::numeric, 0) + public.food_coef(d.herb_v, d.drink) * d.herb_x, 4)) end
    from (select jsonb_strip_nulls(jsonb_build_object(public.food_effect(d.main, d.drink), round(public.food_coef(d.main, d.drink) * d.strength, 4))
         || case when d.side is not null and d.side <> d.main
                 then jsonb_build_object(public.food_effect(d.side, d.drink), round(public.food_coef(d.side, d.drink) * d.strength * 0.5, 4)) else '{}'::jsonb end) b,
                 public.food_effect(coalesce(d.herb_v, d.main), d.drink) k) z
$$;

-- cook_core: the plain dish first (that is what is discovered), then its copy with the herb
select pg_temp.patch('public.cook_core(uuid, jsonb, text, integer, boolean)', $a$best int := -1; kept int := 0; kk int;$a$, $b$best int := -1; kept int := 0; kk int; hd public.dishes; bid bigint;$b$);
select pg_temp.patch('public.cook_core(uuid, jsonb, text, integer, boolean)',
$a$  select sum(least(5, greatest(0, value::int))) into units from jsonb_each_text(p_items);$a$,
$b$  hd := d; if d.herb is not null then d := public.pot_dish(p_items - d.herb, p_method); end if;   /* herbs */
  select sum(least(5, greatest(0, value::int))) into units from jsonb_each_text(p_items) where key not like 'herb\_%';$b$);
select pg_temp.patch('public.cook_core(uuid, jsonb, text, integer, boolean)',
$a$  burn := public.cook_burn_at(c.id, d.tier, p_kitchen);$a$,
$b$  if hd.herb is not null then   /* herbs */
    bid := did; did := null; d := hd;
    select id into did from public.dishes where sig = d.sig;
    if did is null then
      insert into public.dishes (sig, name, name_parts, method, drink, tier, strength, main, side, harmony, minutes, ingredients, nourish, hydrate, toxicity, spoil_hours, discovered_by, discovered_name, discovered_at, base_id, herb, herb_v, herb_x)
      select d.sig, d.name, d.name_parts, d.method, d.drink, d.tier, d.strength, d.main, d.side, d.harmony, d.minutes, d.ingredients, d.nourish, d.hydrate, d.toxicity, d.spoil_hours, x.discovered_by, x.discovered_name, x.discovered_at, x.id, d.herb, d.herb_v, d.herb_x
        from public.dishes x where x.id = bid
      on conflict (sig) do nothing returning id into did;
      if did is null then select id into did from public.dishes where sig = d.sig; end if;
    end if;
  end if;
  burn := public.cook_burn_at(c.id, d.tier, p_kitchen);$b$);
select pg_temp.patch('public.dish_at(bigint, integer)',
$a$discovered_by, discovered_name, discovered_at, quality, base_id)$a$, $b$discovered_by, discovered_name, discovered_at, quality, base_id, herb, herb_v, herb_x)$b$);
select pg_temp.patch('public.dish_at(bigint, integer)', $a$b.discovered_at, q, b.id)$a$, $b$b.discovered_at, q, coalesce(b.base_id, b.id), b.herb, b.herb_v, b.herb_x)$b$);

-- the preview: a pot is known when its plain dish is
select pg_temp.patch('public.cook_preview(jsonb, text)',
$a$  select * into known from public.dishes where sig = d.sig;
  select sum(least(5, greatest(0, value::int))) into units from jsonb_each_text(p_items);$a$,
$b$  select * into known from public.dishes where sig = regexp_replace(d.sig, '\|herb_\d+$', '');   /* herbs */
  select sum(least(5, greatest(0, value::int))) into units from jsonb_each_text(p_items) where key not like 'herb\_%';$b$);
select pg_temp.patch('public.cook_preview(jsonb, text)', $a$'burn', round($a$, $b$'herb', public.herb_dish(d) /* herbs */, 'burn', round($b$);
/** What the extra herb alone gives a dish. */
create or replace function public.herb_dish(d public.dishes) returns jsonb language sql immutable set search_path = '' as $$
  select case when d.herb_v is not null then jsonb_build_object(public.food_effect(d.herb_v, d.drink), round(public.food_coef(d.herb_v, d.drink) * d.herb_x, 4)) end
$$;
revoke all on function public.herb_dish(public.dishes) from public, anon, authenticated;

-- lists of dishes: a copy with a herb is not another discovery
select pg_temp.patch('public.larder()', $a$'quality', d.quality, 'base_id', coalesce(d.base_id, d.id))$a$, $b$'quality', d.quality, 'base_id', coalesce(d.base_id, d.id), 'herb', d.herb)$b$);
select pg_temp.patch('public.larder()', $a$from public.dishes d where d.quality = 0 order by$a$, $b$from public.dishes d where d.base_id is null order by$b$);
select pg_temp.patch('public.larder()', $a$from public.dishes where quality = 0)$a$, $b$from public.dishes where base_id is null)$b$);
select pg_temp.patch('public.order_catalog(text)', $a$     where p_prof = 'cooking'$a$, $b$     where p_prof = 'cooking' and d.herb is null$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 6. The made-up brews that are there already get today's numbers (a re-run)
-- ---------------------------------------------------------------------------------------------------------------
select public.brews_refresh();
-- ---- Ukrainian (written by scripts/l10n0295/gen.mjs) ----
-- Interface, patch notes and journal lines (56)
with t(k, uk, src) as (values
  ('What do you brew?', 'Що варитимете?', 'What do you brew?'),
  ('Form', 'Форма', 'Form'),
  ('One recipe, several forms. Each has a name and a look of its own, gives something and takes something: none is simply better than another. More Alchemy opens more of them.', 'Один рецепт, кілька форм. Кожна має власну назву й вигляд, щось дає і щось забирає: жодна не краща за іншу в усьому. Що вища Алхімія, то більше форм відкрито.', 'One recipe, several forms. Each has a name and a look of its own, gives something and takes something: none is simply better than another. More Alchemy opens more of them.'),
  ('Each form is a stack of its own in your pouch, so a belt that carries 30 of each carries 30 of every form. A town order takes only the plain brew.', 'Кожна форма лежить у торбинці окремим стосом, тож пояс, що вміщує по 30 кожних ліків, вміщує по 30 кожної форми. Замовлення міста приймає лише звичайне вариво.', 'Each form is a stack of its own in your pouch, so a belt that carries 30 of each carries 30 of every form. A town order takes only the plain brew.'),
  ('The plain brew: nothing more, nothing less.', 'Звичайне вариво: ні більше, ні менше.', 'The plain brew: nothing more, nothing less.'),
  ('Extra herb', 'Додаткова трава', 'Extra herb'),
  ('what it brings along', 'що вона приносить із собою', 'what it brings along'),
  ('One more herb can go into every lot, whatever the brew is made of. It adds its own nature: a little health or mana, attack, resistances or crit. In a thrown flask most herbs also decide the kind of damage.', 'До кожної партії можна додати ще одну траву, хоч би з чого було вариво. Вона додає власну вдачу: трохи здоров''я чи мани, атаку, опори або шанс критичного удару. У флязі, яку кидають, більшість трав визначає ще й вид шкоди.', 'One more herb can go into every lot, whatever the brew is made of. It adds its own nature: a little health or mana, attack, resistances or crit. In a thrown flask most herbs also decide the kind of damage.'),
  ('A brew without boosts of its own keeps the ones from a herb for 3 turns. In a fight the stronger of two boosts of the same kind stays: a weak one never replaces it.', 'Якщо вариво не має власних підсилень, підсилення від трави тримаються 3 ходи. У бою з двох однакових підсилень лишається сильніше: слабке ніколи його не замінить.', 'A brew without boosts of its own keeps the ones from a herb for 3 turns. In a fight the stronger of two boosts of the same kind stays: a weak one never replaces it.'),
  ('One herb is enough for a whole lot. To brew with a herb you need the Alchemy its tier asks for. The same herbs go into food, one for each pot.', 'Однієї трави вистачає на всю партію. Щоб варити з травою, треба Алхімія того рівня, якого вимагає її ранг. Ті самі трави йдуть і в їжу, по одній на казан.', 'One herb is enough for a whole lot. To brew with a herb you need the Alchemy its tier asks for. The same herbs go into food, one for each pot.'),
  ('To brew with {0} you need {1} {2} (you have {3})', 'Для варива з травою «{0}» треба {1} {2} (у вас {3})', 'To brew with {0} you need {1} {2} (you have {3})'),
  ('No extra herb', 'Без додаткової трави', 'No extra herb'),
  ('Only what the brew takes.', 'Лише те, що входить до рецепта.', 'Only what the brew takes.'),
  ('In your pouch: {0} of {1}', 'У торбинці: {0} із {1}', 'In your pouch: {0} of {1}'),
  ('Salves and bandages', 'Мазі й пов''язки', 'Salves and bandages'),
  ('Healing draughts', 'Цілющі настої', 'Healing draughts'),
  ('Mana potions', 'Зілля мани', 'Mana potions'),
  ('Oils and charms', 'Олії та обереги', 'Oils and charms'),
  ('Things to throw', 'Те, що кидають', 'Things to throw'),
  ('boosts last a turn longer', 'підсилення тримаються на хід довше', 'boosts last a turn longer'),
  ('boosts last {0} turns longer', 'підсилення тримаються довше, ходів: +{0}', 'boosts last {0} turns longer'),
  ('its boosts end a turn sooner', 'підсилення минають на хід раніше', 'its boosts end a turn sooner'),
  ('{0} times as many from one lot', 'з однієї партії виходить у {0} рази більше', '{0} times as many from one lot'),
  ('+{0}% strength', '+{0}% сили', '+{0}% strength'),
  ('−{0}% strength', '−{0}% сили', '−{0}% strength'),
  ('+{0}% materials', '+{0}% матеріалів', '+{0}% materials'),
  ('The plain brew', 'Звичайне вариво', 'The plain brew'),
  ('nothing more, nothing less', 'ні більше, ні менше', 'nothing more, nothing less'),
  ('In a brew', 'У вариві', 'In a brew'),
  ('In a flask', 'У флязі', 'In a flask'),
  ('In a meal', 'У страві', 'In a meal'),
  ('In a drink', 'У напої', 'In a drink'),
  ('Alchemy {0}', 'Алхімія {0}', 'Alchemy {0}'),
  ('{0} damage', 'шкода: {0}', '{0} damage'),
  ('🧪 Forms of brews and extra herbs', '🧪 Форми варива й додаткові трави', '🧪 Forms of brews and extra herbs'),
  ('Every brew of the alchemy bench can be made in five ways, and one more herb can go into it. A Healing Draught can be a Healing Dram, a Healing Cordial or a Healing Decoction, and a Healing Cordial with Frostleaf also protects you.', 'Усе, що варять на столі алхіміка, можна зробити п''ятьма способами й додати ще одну траву. Замість цілющого настою можна зварити чарку, наливку чи відвар зцілення, а наливка з морозолистом ще й захистить вас.', 'Every brew of the alchemy bench can be made in five ways, and one more herb can go into it. A Healing Draught can be a Healing Dram, a Healing Cordial or a Healing Decoction, and a Healing Cordial with Frostleaf also protects you.'),
  ('<strong>Each form gives something and takes something.</strong> Gauze, drams, drops, powder and squibs come out twice as many, but each is weaker. A Plaster or a Decoction is stronger and takes half as many materials again. The others give up a little for a second effect.', '<strong>Кожна форма щось дає і щось забирає.</strong> Марлі, чарок, крапель, порошку й петард виходить удвічі більше, але кожна річ слабша. Пластир чи відвар сильніший і потребує в півтора раза більше матеріалів. Решта віддає трохи сили за другу дію.', '<strong>Each form gives something and takes something.</strong> Gauze, drams, drops, powder and squibs come out twice as many, but each is weaker. A Plaster or a Decoction is stronger and takes half as many materials again. The others give up a little for a second effect.'),
  ('<strong>Skill opens them:</strong> the plain brew is always there, the others open at Alchemy 5, 15, 25 and 40.', '<strong>Їх відкриває навичка:</strong> звичайне вариво доступне завжди, решта відкривається на 5, 15, 25 і 40 рівні Алхімії.', '<strong>Skill opens them:</strong> the plain brew is always there, the others open at Alchemy 5, 15, 25 and 40.'),
  ('<strong>The extra herb:</strong> one herb for a whole lot, whatever the brew is made of. It adds a little health or mana, attack, resistances or crit. In a flask you throw, most herbs also change the kind of damage. To brew with a herb you need the Alchemy its tier asks for.', '<strong>Додаткова трава:</strong> одна трава на всю партію, хоч би з чого було вариво. Вона додає трохи здоров''я чи мани, атаку, опори або шанс критичного удару. У флязі, яку кидають, більшість трав змінює ще й вид шкоди. Щоб варити з травою, треба Алхімія того рівня, якого вимагає її ранг.', '<strong>The extra herb:</strong> one herb for a whole lot, whatever the brew is made of. It adds a little health or mana, attack, resistances or crit. In a flask you throw, most herbs also change the kind of damage. To brew with a herb you need the Alchemy its tier asks for.'),
  ('<strong>In a fight</strong> two boosts of the same kind do not add up: the stronger one stays. A boost from a form or a herb lasts 3 turns, or as long as the brew''s own.', '<strong>У бою</strong> два однакові підсилення не додаються: лишається сильніше. Підсилення від форми чи трави тримається 3 ходи або стільки, скільки власні підсилення варива.', '<strong>In a fight</strong> two boosts of the same kind do not add up: the stronger one stays. A boost from a form or a herb lasts 3 turns, or as long as the brew''s own.'),
  ('<strong>In the pouch</strong> every form with every herb is a stack of its own. Forms are never sold in shops, and a town order takes only the plain brew.', '<strong>У торбинці</strong> кожна форма з кожною травою лежить окремим стосом. Крамниці форм не продають, а замовлення міста приймає лише звичайне вариво.', '<strong>In the pouch</strong> every form with every herb is a stack of its own. Forms are never sold in shops, and a town order takes only the plain brew.'),
  ('<strong>In food:</strong> one herb can go into a pot too, on top of its ingredients. It adds a bonus of its own virtue and changes nothing else: the dish is the same, and the discovery too.', '<strong>У їжі:</strong> у казан теж можна додати одну траву, понад складники. Вона дає перевагу своєї властивості й більше нічого не змінює: страва та сама, і відкриття те саме.', '<strong>In food:</strong> one herb can go into a pot too, on top of its ingredients. It adds a bonus of its own virtue and changes nothing else: the dish is the same, and the discovery too.'),
  ('Every brew can be made in five <strong>forms</strong> and with one <strong>extra herb</strong>: see "Forms of brews and extra herbs" on this page.', 'Кожне вариво має п''ять <strong>форм</strong> і приймає одну <strong>додаткову траву</strong>: див. «Форми варива й додаткові трави» на цій сторінці.', 'Every brew can be made in five <strong>forms</strong> and with one <strong>extra herb</strong>: see "Forms of brews and extra herbs" on this page.'),
  ('<strong>Other consumables</strong> from the Apothecary: Whetstone Oil (+20% attack for 3 turns), Warding Charm (+15% to all resistances), Hawkeye Drops (+12% crit), Berserker Brew (+40% attack, +5% crit), and flasks you throw for elemental damage (Firepot, Frost Flask, Stormglass). Of two boosts of the same kind the stronger one stays.', '<strong>Інші витратні речі</strong> з Аптеки: Олія для точила (+20% атаки на 3 ходи), Захисний оберіг (+15% до всіх опорів), Краплі «Яструбине око» (+12% шансу критичного удару), Берсерків напій (+40% атаки, +5% шансу критичного удару) і фляги, які кидають заради шкоди стихією (Вогняний горщик, Морозна фляга, Грозове скло). З двох однакових підсилень лишається сильніше.', '<strong>Other consumables</strong> from the Apothecary: Whetstone Oil (+20% attack for 3 turns), Warding Charm (+15% to all resistances), Hawkeye Drops (+12% crit), Berserker Brew (+40% attack, +5% crit), and flasks you throw for elemental damage (Firepot, Frost Flask, Stormglass). Of two boosts of the same kind the stronger one stays.'),
  ('<strong>One extra herb</strong> can go into a pot on top of its ingredients: Frostleaf makes any meal a little stouter, Stormroot a little nimbler. How much it gives grows with the herb''s tier, up to two steps above the dish. It counts as no ingredient and one is enough for the whole pot (a feast takes three).', '<strong>Одну додаткову траву</strong> можна покласти в казан понад складники: з морозолистом будь-яка страва трохи зміцнює, з грозокоренем додає спритності. Що вона дає, зростає з рангом трави, щонайбільше на два ранги вище за страву. Складником вона не вважається, і однієї досить на весь казан (на бенкет ідуть три).', '<strong>One extra herb</strong> can go into a pot on top of its ingredients: Frostleaf makes any meal a little stouter, Stormroot a little nimbler. How much it gives grows with the herb''s tier, up to two steps above the dish. It counts as no ingredient and one is enough for the whole pot (a feast takes three).'),
  ('One herb can go into a pot, on top of its ingredients. It adds a little of its own nature: what it gives stands in the preview. It counts as no ingredient, changes neither the taste nor the discovery, and one is enough for the whole pot.', 'У казан можна додати одну траву понад складники. Вона приносить трохи власної вдачі: що саме, видно в попередньому перегляді. Складником вона не вважається, не змінює ні смаку, ні відкриття, і однієї досить на весь казан.', 'One herb can go into a pot, on top of its ingredients. It adds a little of its own nature: what it gives stands in the preview. It counts as no ingredient, changes neither the taste nor the discovery, and one is enough for the whole pot.'),
  ('Cordials, Squibs and a Pinch of Frostleaf', 'Наливки, петарди й дрібка морозолисту', 'Cordials, Squibs and a Pinch of Frostleaf'),
  ('Everything of the alchemy bench can be made in five forms now. A Healing Draught can be a Healing Dram, a Healing Cordial, Healing Bitters or a Healing Decoction, a Firepot a Fire Squib or a Fire Cask. That makes 132 new brews, and each of the 20 new forms has its own drawing.', 'Усе, що варять на столі алхіміка, тепер має п''ять форм. Замість цілющого настою можна зварити чарку, наливку, гірку настоянку чи відвар зцілення, замість вогняного горщика зробити петарду або барильце вогню. Це 132 нові варива, і кожна з 20 нових форм має власний малюнок.', 'Everything of the alchemy bench can be made in five forms now. A Healing Draught can be a Healing Dram, a Healing Cordial, Healing Bitters or a Healing Decoction, a Firepot a Fire Squib or a Fire Cask. That makes 132 new brews, and each of the 20 new forms has its own drawing.'),
  ('Each form gives something and takes something. Gauze, drams, drops, powder and squibs come out twice as many, but weaker. A Plaster or a Decoction is stronger and takes half as many materials again. A Cordial heals a little less and wakes your mana too, a Censer burns and then protects you with its smoke.', 'Кожна форма щось дає і щось забирає. Марлі, чарок, крапель, порошку й петард виходить удвічі більше, але вони слабші. Пластир чи відвар сильніший і потребує в півтора раза більше матеріалів. Наливка лікує трохи менше, зате повертає і ману, а кадильниця палить і потім захищає вас своїм димом.', 'Each form gives something and takes something. Gauze, drams, drops, powder and squibs come out twice as many, but weaker. A Plaster or a Decoction is stronger and takes half as many materials again. A Cordial heals a little less and wakes your mana too, a Censer burns and then protects you with its smoke.'),
  ('One extra herb can go into every brew, and each of the 18 herbs brings something else: Frostleaf resistances, Stormroot critical hits, Sunspear health and attack. In a flask you throw, most herbs also change the kind of damage. So old herbs stay useful.', 'До кожного варива можна додати одну траву, і кожна з 18 приносить щось своє: морозолист опори, грозокорінь критичні удари, сонячний спис здоров''я й атаку. У флязі, яку кидають, більшість трав змінює ще й вид шкоди. Тож старі трави лишаються корисними.', 'One extra herb can go into every brew, and each of the 18 herbs brings something else: Frostleaf resistances, Stormroot critical hits, Sunspear health and attack. In a flask you throw, most herbs also change the kind of damage. So old herbs stay useful.'),
  ('The same herbs go into food. One herb in a pot adds a bonus of its own on top of the dish. The dish stays the same, and so does its discovery.', 'Ті самі трави йдуть і в їжу. Одна трава в казані дає власну перевагу понад те, що дає страва. Сама страва не змінюється, і її відкриття теж.', 'The same herbs go into food. One herb in a pot adds a bonus of its own on top of the dish. The dish stays the same, and so does its discovery.'),
  ('The Herb Garden has the same window as the workshops: pick the brew, its form and its herb, and see the bottle and its numbers before you make it.', 'Трав''яний сад має таке саме вікно, як майстерні: оберіть вариво, його форму й траву та побачте пляшку і її числа ще до того, як варити.', 'The Herb Garden has the same window as the workshops: pick the brew, its form and its herb, and see the bottle and its numbers before you make it.'),
  ('Bandages, potions, oils and flasks have pictures of their own everywhere: in the pouch, in a fight, at the Apothecary, at the Junk Dealer''s and in the item database.', 'Бинти, зілля, олії та фляги всюди мають власні малюнки: у торбинці, у бою, в Аптеці, у Лахмітника й у базі предметів.', 'Bandages, potions, oils and flasks have pictures of their own everywhere: in the pouch, in a fight, at the Apothecary, at the Junk Dealer''s and in the item database.'),
  ('In a fight a weak boost no longer ends a strong one of the same kind: the stronger one stays. If something could only do less than what is already working, the game tells you and you keep it.', 'У бою слабке підсилення більше не перериває сильного такого самого: лишається сильніше. Якщо річ дала б менше, ніж уже діє, гра скаже про це, і річ лишиться у вас.', 'In a fight a weak boost no longer ends a strong one of the same kind: the stronger one stays. If something could only do less than what is already working, the game tells you and you keep it.'),
  ('The guide shows all forms and herbs under Gathering & crafting.', 'Посібник показує всі форми й трави в розділі «Збиральництво й ремесла».', 'The guide shows all forms and herbs under Gathering & crafting.'),
  ('Fixed: in the Kitchen you can see again which way of cooking is chosen.', 'Виправлено: на Кухні знову видно, який спосіб приготування обрано.', 'Fixed: in the Kitchen you can see again which way of cooking is chosen.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.38.7 migration'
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
  ('e_brew_herb', 'До варива можна додати лише траву', 'Only a herb can go into a brew'),
  ('e_brew_herb_skill', 'Для варива з травою «{0}» треба {1} {2} (у вас {3})', 'To brew with {0} you need {1} {2} (you have {3})'),
  ('e_brew_weaker', 'Ще діє сильніше підсилення цього виду', 'A stronger boost of this kind is still working'),
  ('e_cook_herb', 'У казан можна додати одну траву', 'One herb goes into a pot')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.38.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (73)
with t(k, uk, src) as (values
  ('Gauze', 'Марля', 'Gauze'),
  ('Thin strips, soaked and dried. There is always one more.', 'Тонкі смужки, просочені й висушені. Завжди знайдеться ще одна.', 'Thin strips, soaked and dried. There is always one more.'),
  ('Compress', 'Компрес', 'Compress'),
  ('Cold, wet and bound tight. What comes next hurts less.', 'Холодний, мокрий і туго затягнутий. Те, що буде далі, болить менше.', 'Cold, wet and bound tight. What comes next hurts less.'),
  ('Liniment', 'Розтирка', 'Liniment'),
  ('It burns, and then the arm is ten years younger.', 'Пече, а потім рука молодша на десять років.', 'It burns, and then the arm is ten years younger.'),
  ('Plaster', 'Пластир', 'Plaster'),
  ('Laid on thick, by somebody who does not count pennies.', 'Накладено товсто, рукою, що не лічить мідяків.', 'Laid on thick, by somebody who does not count pennies.'),
  ('Dram', 'Чарка', 'Dram'),
  ('One swallow. Then there is another.', 'Один ковток. А потім ще один.', 'One swallow. Then there is another.'),
  ('Cordial', 'Наливка', 'Cordial'),
  ('Sweet enough to wake the head as well.', 'Достатньо солодка, щоб розбудити й голову.', 'Sweet enough to wake the head as well.'),
  ('Bitters', 'Гірка настоянка', 'Bitters'),
  ('You make a face, and then you see everything very clearly.', 'Спершу кривитеся, а потім бачите все дуже чітко.', 'You make a face, and then you see everything very clearly.'),
  ('Decoction', 'Відвар', 'Decoction'),
  ('Boiled down until the spoon stands in it.', 'Уварений доти, доки в ньому не стоятиме ложка.', 'Boiled down until the spoon stands in it.'),
  ('Drops', 'Краплі', 'Drops'),
  ('Counted out on the tongue, never on the hand.', 'Відлічують на язик і ніколи на долоню.', 'Counted out on the tongue, never on the hand.'),
  ('Infusion', 'Узвар', 'Infusion'),
  ('Warm, and it stays warm under the skin.', 'Теплий, і під шкірою теж лишається теплим.', 'Warm, and it stays warm under the skin.'),
  ('Philter', 'Трунок', 'Philter'),
  ('Made for the head, but the body drinks too.', 'Зварений для голови, але тіло п''є теж.', 'Made for the head, but the body drinks too.'),
  ('Extract', 'Екстракт', 'Extract'),
  ('A whole meadow in a bottle as small as a thumb.', 'Ціла лука в пляшечці завбільшки з великий палець.', 'A whole meadow in a bottle as small as a thumb.'),
  ('Powder', 'Порошок', 'Powder'),
  ('A pinch will do. Keep it dry.', 'Вистачить дрібки. Тримайте сухим.', 'A pinch will do. Keep it dry.'),
  ('Resin', 'Живиця', 'Resin'),
  ('Slow to start and slow to leave.', 'Поволі починає і поволі минає.', 'Slow to start and slow to leave.'),
  ('Spark', 'Іскра', 'Spark'),
  ('Everything at once, and then it is over.', 'Усе відразу, і на цьому кінець.', 'Everything at once, and then it is over.'),
  ('Balsam', 'Бальзам', 'Balsam'),
  ('It closes the cuts you have, and sees about the next ones.', 'Затягує наявні порізи й дбає про наступні.', 'It closes the cuts you have, and sees about the next ones.'),
  ('Squib', 'Петарда', 'Squib'),
  ('Small, loud and never alone.', 'Маленька, гучна й ніколи не сама.', 'Small, loud and never alone.'),
  ('Censer', 'Кадильниця', 'Censer'),
  ('It smokes long after it has burst. Stand in the smoke.', 'Димить ще довго після вибуху. Стійте в диму.', 'It smokes long after it has burst. Stand in the smoke.'),
  ('Flare', 'Спалах', 'Flare'),
  ('For a moment there are no shadows to hide in.', 'На мить не лишається тіней, щоб сховатися.', 'For a moment there are no shadows to hide in.'),
  ('Cask', 'Барильце', 'Cask'),
  ('Roll it, do not throw it. Then run.', 'Котіть, не кидайте. А тоді тікайте.', 'Roll it, do not throw it. Then run.'),
  ('Meadow {0}', '{0} з таволги', 'Meadow {0}'),
  ('Herbal {0}', '{0} з трав', 'Herbal {0}'),
  ('Thornmend {0}', '{0} «Терноціл»', 'Thornmend {0}'),
  ('Elder {0}', '{0} з бузини', 'Elder {0}'),
  ('Duskbloom {0}', '{0} сутінкового цвіту', 'Duskbloom {0}'),
  ('Healing {0}', '{0} зцілення', 'Healing {0}'),
  ('Briarblood {0}', '{0} тернової крові', 'Briarblood {0}'),
  ('Greater Healing {0}', '{0} великого зцілення', 'Greater Healing {0}'),
  ('King''s {0}', '{0} короля', 'King''s {0}'),
  ('Phoenix {0}', '{0} фенікса', 'Phoenix {0}'),
  ('Heartvine {0}', '{0} серцевої лози', 'Heartvine {0}'),
  ('Dewdrop {0}', '{0} роси', 'Dewdrop {0}'),
  ('Moonwort {0}', '{0} гронянки', 'Moonwort {0}'),
  ('Blue Thistle {0}', '{0} синього будяка', 'Blue Thistle {0}'),
  ('Starwater {0}', '{0} зоряної води', 'Starwater {0}'),
  ('Lore {0}', '{0} знання', 'Lore {0}'),
  ('Wellspring {0}', '{0} джерела', 'Wellspring {0}'),
  ('Primal {0}', '{0} первісних сил', 'Primal {0}'),
  ('Skyreed {0}', '{0} небесної очеретини', 'Skyreed {0}'),
  ('Whetstone {0}', '{0} для точила', 'Whetstone {0}'),
  ('Warding {0}', '{0} захисту', 'Warding {0}'),
  ('Hawkeye {0}', '{0} «Яструбине око»', 'Hawkeye {0}'),
  ('Ironbark {0}', '{0} залізної кори', 'Ironbark {0}'),
  ('Berserker {0}', '{0} берсерка', 'Berserker {0}'),
  ('Might {0}', '{0} сили', 'Might {0}'),
  ('Titan {0}', '{0} титана', 'Titan {0}'),
  ('Heartstone {0}', '{0} серцекаменю', 'Heartstone {0}'),
  ('Fire {0}', '{0} вогню', 'Fire {0}'),
  ('Frost {0}', '{0} морозу', 'Frost {0}'),
  ('Venom {0}', '{0} отрути', 'Venom {0}'),
  ('Storm {0}', '{0} грози', 'Storm {0}'),
  ('Shadow {0}', '{0} тіні', 'Shadow {0}'),
  ('Void {0}', '{0} порожнечі', 'Void {0}')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.38.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
