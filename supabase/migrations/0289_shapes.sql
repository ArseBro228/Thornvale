-- "Shapes": a weapon or shield is made after a pattern (its tier) in one of several shapes: an Iron Sword, an Iron Sabre, an Iron Falchion. Each shape has a name, a look, a plus and
-- a minus (Arsen, 2026-12-23: "create a few base templates, for instance, for swords, with different names and other such variations"). Re-runnable.
--
-- A shape becomes a template of its own the first time somebody makes it: id '<pattern>~<shape>', base_id = the pattern, like reforged pieces. So its name and numbers are
-- right everywhere without another word about it. Shapes and words are written by scripts/shapes/gen.mjs. How it works: docs/DEVELOPMENT.md, "Shapes".

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The shapes
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.shapes (
  id text primary key, family text not null, no int not null, name text not null, mat text not null, need int not null default 0,
  k numeric not null default 1, speed numeric not null default 0, mods jsonb not null default '{}'::jsonb);
comment on table public.shapes is 'k: what is left of attack, spell power and armor of the pattern; speed and mods: added to it; need: skill it asks for; mat: which words its name begins with (shape_words)';
create table if not exists public.shape_words (mat text not null, tier int not null, word text not null, primary key (mat, tier));
alter table public.shapes enable row level security;
alter table public.shape_words enable row level security;
drop policy if exists "shapes for all" on public.shapes;
create policy "shapes for all" on public.shapes for select to anon, authenticated using (true);
drop policy if exists "shape words for all" on public.shape_words;
create policy "shape words for all" on public.shape_words for select to anon, authenticated using (true);
grant select on public.shapes, public.shape_words to anon, authenticated;
alter table public.item_templates add column if not exists shape text;

-- >>> shapes (written by scripts/shapes/gen.mjs)
insert into public.shape_words (mat, tier, word) values
  ('metal', 1, 'Bronze'), ('metal', 2, 'Iron'), ('metal', 3, 'Steel'), ('metal', 4, 'Fenforged'), ('metal', 5, 'Ashsteel'), ('metal', 6, 'Stormsteel'), ('metal', 7, 'Thornsteel'), ('metal', 8, 'Rimesteel'), ('metal', 9, 'Duskiron'), ('metal', 10, 'Moonsteel'), ('metal', 11, 'Skyforged'), ('metal', 12, 'Sunbrass'), ('metal', 13, 'Heartstone'), ('metal', 14, 'Kingsgold'), ('metal', 15, 'Vaelsteel'), ('metal', 16, 'Godmarrow'), ('metal', 17, 'Gloomsilver'), ('metal', 18, 'Worldsteel'),
  ('wood', 1, 'Willow'), ('wood', 2, 'Yew'), ('wood', 3, 'Ironwood'), ('wood', 4, 'Bogoak'), ('wood', 5, 'Emberwood'), ('wood', 6, 'Stormwood'), ('wood', 7, 'Thornwood'), ('wood', 8, 'Silverfir'), ('wood', 9, 'Ghostbark'), ('wood', 10, 'Moonwillow'), ('wood', 11, 'Skyroot'), ('wood', 12, 'Sunoak'), ('wood', 13, 'Heartwood'), ('wood', 14, 'Royal Cedar'), ('wood', 15, 'Worldthorn'), ('wood', 16, 'Bonewood'), ('wood', 17, 'Lanternwood'), ('wood', 18, 'Lastwood'),
  ('hide', 1, 'Rawhide'), ('hide', 2, 'Tanned'), ('hide', 3, 'Ranger''s'), ('hide', 4, 'Fenskin'), ('hide', 5, 'Shadowhide'), ('hide', 6, 'Stormleather'), ('hide', 7, 'Thornleather'), ('hide', 8, 'Frostmane'), ('hide', 9, 'Wyrmleather'), ('hide', 10, 'Nightstalker'), ('hide', 11, 'Titanleather'), ('hide', 12, 'Griffin'), ('hide', 13, 'Heartleather'), ('hide', 14, 'Mammoth'), ('hide', 15, 'Elder Dragon'), ('hide', 16, 'Leviathan'), ('hide', 17, 'Gloamwing'), ('hide', 18, 'Chainbeast')
on conflict (mat, tier) do update set word = excluded.word;
insert into public.shapes (id, family, no, name, mat, need, k, speed, mods) values
  ('sabre', 'slash1', 1, 'Sabre', 'metal', 5, 0.85, 0.055, '{}'),
  ('axe', 'slash1', 2, 'Battle Axe', 'metal', 15, 0.93, 0, '{"lo:dmg":0.13}'),
  ('falchion', 'slash1', 3, 'Falchion', 'metal', 25, 0.93, 0, '{"crit_dmg":0.12}'),
  ('broadsword', 'slash1', 4, 'Broadsword', 'metal', 40, 1.17, -0.045, '{}'),
  ('cutlass', 'slash1', 5, 'Cutlass', 'metal', 55, 0.93, 0, '{"dodge":0.024}'),
  ('claymore', 'slash2', 1, 'Claymore', 'metal', 5, 1.17, -0.075, '{}'),
  ('greataxe', 'slash2', 2, 'Greataxe', 'metal', 15, 0.93, 0, '{"lo:dmg":0.208}'),
  ('flamberge', 'slash2', 3, 'Flamberge', 'metal', 25, 0.93, 0, '{"crit_dmg":0.192}'),
  ('zweihander', 'slash2', 4, 'Zweihander', 'metal', 40, 0.93, 0, '{"dodge":0.0384}'),
  ('warhammer', 'blunt1', 1, 'War Hammer', 'metal', 5, 1.17, -0.045, '{}'),
  ('morningstar', 'blunt1', 2, 'Morning Star', 'metal', 15, 0.93, 0, '{"pen":0.08}'),
  ('flail', 'blunt1', 3, 'Flail', 'metal', 25, 0.88, 0, '{"double":0.045}'),
  ('flanged', 'blunt1', 4, 'Flanged Mace', 'metal', 40, 0.93, 0, '{"broke:dmg":0.15}'),
  ('spikedclub', 'blunt2', 1, 'Spiked Club', 'metal', 5, 0.93, 0, '{"pen":0.128}'),
  ('greathammer', 'blunt2', 2, 'Great Hammer', 'metal', 15, 1.17, -0.075, '{}'),
  ('greatflail', 'blunt2', 3, 'Great Flail', 'metal', 25, 0.88, 0, '{"double":0.072}'),
  ('stonebreaker', 'blunt2', 4, 'Stonebreaker', 'metal', 40, 0.93, 0, '{"broke:dmg":0.24}'),
  ('stiletto', 'pierce1', 1, 'Stiletto', 'metal', 5, 0.93, 0, '{"pen":0.08}'),
  ('dirk', 'pierce1', 2, 'Dirk', 'metal', 15, 0.93, 0, '{"first_strike":0.16}'),
  ('rapier', 'pierce1', 3, 'Rapier', 'metal', 25, 0.93, 0, '{"crit":0.04}'),
  ('kris', 'pierce1', 4, 'Kris', 'metal', 40, 0.93, 0, '{"crit_dmg":0.12}'),
  ('parrying', 'pierce1', 5, 'Parrying Dagger', 'metal', 55, 0.93, 0, '{"dodge":0.024}'),
  ('estoc', 'pierce2', 1, 'Estoc', 'metal', 5, 0.93, 0, '{"crit":0.064}'),
  ('crowbeak', 'pierce2', 2, 'Crow''s Beak', 'metal', 15, 0.93, 0, '{"crit_dmg":0.192}'),
  ('spikehammer', 'pierce2', 3, 'Spike Hammer', 'metal', 25, 0.93, 0, '{"broke:dmg":0.24}'),
  ('javelin', 'pole1', 1, 'Javelin', 'metal', 5, 0.85, 0.055, '{}'),
  ('boarspear', 'pole1', 2, 'Boar Spear', 'metal', 15, 0.93, 0, '{"dodge":0.024}'),
  ('harpoon', 'pole1', 3, 'Harpoon', 'metal', 25, 0.93, 0, '{"pen":0.08}'),
  ('wingedspear', 'pole1', 4, 'Winged Spear', 'metal', 40, 0.93, 0, '{"crit":0.04}'),
  ('pike', 'pole2', 1, 'Pike', 'metal', 5, 0.93, 0, '{"first_strike":0.256}'),
  ('glaive', 'pole2', 2, 'Glaive', 'metal', 15, 0.93, 0, '{"crit":0.064}'),
  ('bardiche', 'pole2', 3, 'Bardiche', 'metal', 25, 1.17, -0.075, '{}'),
  ('partisan', 'pole2', 4, 'Partisan', 'metal', 40, 0.93, 0, '{"dodge":0.0384}'),
  ('claws', 'knuckles', 1, 'Claws', 'metal', 5, 0.93, 0, '{"crit":0.04}'),
  ('cestus', 'knuckles', 2, 'Cestus', 'metal', 15, 1.17, -0.045, '{}'),
  ('katar', 'knuckles', 3, 'Katars', 'metal', 25, 0.93, 0, '{"pen":0.08}'),
  ('hammerfists', 'gauntlet', 1, 'Hammer Fists', 'metal', 5, 1.17, -0.045, '{}'),
  ('bearpaws', 'gauntlet', 2, 'Bear Paws', 'metal', 15, 0.93, 0, '{"crit_dmg":0.12}'),
  ('shieldfists', 'gauntlet', 3, 'Shield Fists', 'metal', 25, 0.93, 0, '{"dodge":0.024}'),
  ('bladewhip', 'chain', 1, 'Blade Whip', 'metal', 5, 0.85, 0.09, '{}'),
  ('chainsickle', 'chain', 2, 'Chain Sickle', 'metal', 15, 0.93, 0, '{"crit":0.064}'),
  ('meteor', 'chain', 3, 'Meteor Hammer', 'metal', 25, 1.17, -0.075, '{}'),
  ('warscythe', 'scythe', 1, 'War Scythe', 'metal', 5, 1.17, -0.075, '{}'),
  ('moonscythe', 'scythe', 2, 'Moon Scythe', 'metal', 15, 0.93, 0, '{"spen":0.096}'),
  ('twinscythe', 'scythe', 3, 'Twin Scythe', 'metal', 25, 0.93, 0, '{"crit_dmg":0.192}'),
  ('secondhand', 'clockhand', 1, 'Second Hand', 'metal', 5, 0.85, 0.09, '{}'),
  ('pendulum', 'clockhand', 2, 'Pendulum', 'metal', 15, 1.17, -0.075, '{}'),
  ('sundial', 'clockhand', 3, 'Sundial Blade', 'metal', 25, 0.93, 0, '{"crit":0.064}'),
  ('gravepick', 'gravespade', 1, 'Grave Pick', 'metal', 5, 0.93, 0, '{"pen":0.128}'),
  ('tombmaul', 'gravespade', 2, 'Tomb Maul', 'metal', 15, 1.17, -0.075, '{}'),
  ('cryptkey', 'gravespade', 3, 'Crypt Key', 'metal', 25, 0.93, 0, '{"crit":0.064}'),
  ('fishspear', 'trident', 1, 'Fish Spear', 'metal', 5, 0.85, 0.09, '{}'),
  ('anchor', 'trident', 2, 'Anchor', 'metal', 15, 1.17, -0.075, '{}'),
  ('tidefork', 'trident', 3, 'Tide Fork', 'metal', 25, 0.93, 0, '{"crit":0.064}'),
  ('twinsabre', 'twinblade', 1, 'Twin Sabre', 'metal', 5, 0.85, 0.09, '{}'),
  ('twinaxe', 'twinblade', 2, 'Twin Axe', 'metal', 15, 1.17, -0.075, '{}'),
  ('twincrescent', 'twinblade', 3, 'Twin Crescent', 'metal', 25, 0.93, 0, '{"crit":0.064}'),
  ('oathhammer', 'vowblade', 1, 'Oath Hammer', 'metal', 5, 1.17, -0.075, '{}'),
  ('crossblade', 'vowblade', 2, 'Cross Blade', 'metal', 15, 0.95, 0, '{"tenacity":0.192}'),
  ('penitent', 'vowblade', 3, 'Penitent''s Blade', 'metal', 25, 0.93, 0, '{"hurt:dmg":0.192}'),
  ('pennonlance', 'bannerspear', 1, 'Pennon Lance', 'metal', 5, 0.93, 0, '{"first_strike":0.256}'),
  ('horsetail', 'bannerspear', 2, 'Horsetail Standard', 'metal', 15, 0.85, 0.09, '{}'),
  ('warstandard', 'bannerspear', 3, 'War Standard', 'metal', 25, 0.93, 0, '{"ally_dmg":0.16}'),
  ('stylus', 'quill', 1, 'Stylus', 'metal', 5, 0.93, 0, '{"pen":0.128}'),
  ('brush', 'quill', 2, 'Great Brush', 'metal', 15, 0.93, 0, '{"spen":0.096}'),
  ('sealstaff', 'quill', 3, 'Seal Staff', 'metal', 25, 1.17, -0.075, '{}'),
  ('longbow', 'bow', 1, 'Longbow', 'wood', 5, 1.17, -0.075, '{}'),
  ('recurve', 'bow', 2, 'Recurve Bow', 'wood', 15, 0.85, 0.09, '{}'),
  ('hornbow', 'bow', 3, 'Horn Bow', 'wood', 25, 0.93, 0, '{"crit":0.064}'),
  ('composite', 'bow', 4, 'Composite Bow', 'wood', 40, 0.93, 0, '{"pen":0.128}'),
  ('lightcrossbow', 'crossbow', 1, 'Light Crossbow', 'wood', 5, 0.85, 0.09, '{}'),
  ('arbalest', 'crossbow', 2, 'Arbalest', 'wood', 15, 1.17, -0.075, '{}'),
  ('repeater', 'crossbow', 3, 'Repeating Crossbow', 'wood', 25, 0.88, 0, '{"double":0.072}'),
  ('longstaff', 'qstaff', 1, 'Long Staff', 'wood', 5, 0.93, 0, '{"dodge":0.0384}'),
  ('shodstaff', 'qstaff', 2, 'Iron-Shod Staff', 'wood', 15, 1.17, -0.075, '{}'),
  ('threestaff', 'qstaff', 3, 'Three-Part Staff', 'wood', 25, 0.88, 0, '{"double":0.072}'),
  ('crook', 'staff', 1, 'Shepherd''s Crook', 'wood', 5, 0.93, 0, '{"heal_pow":0.16}'),
  ('orbstaff', 'staff', 2, 'Orb Staff', 'wood', 15, 0.93, 0, '{"mana_pct":0.16}'),
  ('gnarled', 'staff', 3, 'Gnarled Staff', 'wood', 25, 0.95, 0, '{"mregen":0.0096}'),
  ('crescentstaff', 'staff', 4, 'Crescent Staff', 'wood', 40, 0.93, 0, '{"spen":0.096}'),
  ('forkedwand', 'wand', 1, 'Forked Wand', 'wood', 5, 0.93, 0, '{"crit":0.04}'),
  ('scepter', 'wand', 2, 'Scepter', 'wood', 15, 0.93, 0, '{"mana_pct":0.1}'),
  ('spiralwand', 'wand', 3, 'Spiral Wand', 'wood', 25, 0.93, 0, '{"spen":0.06}'),
  ('bellwand', 'wand', 4, 'Bell Wand', 'wood', 40, 0.93, 0, '{"heal_pow":0.1}'),
  ('wolftotem', 'totem', 1, 'Wolf Totem', 'wood', 5, 0.93, 0, '{"ally_dmg":0.1}'),
  ('beartotem', 'totem', 2, 'Bear Totem', 'wood', 15, 0.93, 0, '{"hp_pct":0.04}'),
  ('raventotem', 'totem', 3, 'Raven Totem', 'wood', 25, 0.93, 0, '{"crit":0.04}'),
  ('owltotem', 'totem', 4, 'Owl Totem', 'wood', 40, 0.93, 0, '{"spen":0.06}'),
  ('mandolin', 'lute', 1, 'Mandolin', 'wood', 5, 0.85, 0.09, '{}'),
  ('fiddle', 'lute', 2, 'Fiddle', 'wood', 15, 0.93, 0, '{"crit":0.064}'),
  ('harp', 'lute', 3, 'Harp', 'wood', 25, 0.93, 0, '{"heal_pow":0.16}'),
  ('bandura', 'lute', 4, 'Bandura', 'wood', 40, 0.93, 0, '{"ally_dmg":0.16}'),
  ('markeddeck', 'deck', 1, 'Marked Deck', 'wood', 5, 0.93, 0, '{"first_strike":0.256}'),
  ('bladefan', 'deck', 2, 'Fan of Blades', 'wood', 15, 0.88, 0, '{"double":0.072}'),
  ('tarot', 'deck', 3, 'Tarot Deck', 'wood', 25, 0.93, 0, '{"crit":0.064}'),
  ('psalter', 'grimoire', 1, 'Psalter', 'hide', 5, 0.93, 0, '{"heal_pow":0.1}'),
  ('herbal', 'grimoire', 2, 'Herbal', 'hide', 15, 0.95, 0, '{"mregen":0.006}'),
  ('blackbook', 'grimoire', 3, 'Black Book', 'hide', 25, 0.93, 0, '{"spen":0.06}'),
  ('buckler', 'shield', 1, 'Buckler', 'metal', 5, 0.82, 0, '{"dodge":0.026}'),
  ('roundshield', 'shield', 2, 'Round Shield', 'metal', 15, 0.9, 0, '{"first:taken":-0.08}'),
  ('kiteshield', 'shield', 3, 'Kite Shield', 'metal', 25, 0.9, 0, '{"block":0.04}'),
  ('towershield', 'shield', 4, 'Tower Shield', 'metal', 40, 1.16, -0.045, '{}'),
  ('hornedshield', 'spiked', 1, 'Horned Shield', 'metal', 5, 0.9, 0, '{"thorns":0.03}'),
  ('bladedshield', 'spiked', 2, 'Bladed Shield', 'metal', 15, 0.92, 0, '{"first_strike":0.1}')
on conflict (id) do update set family = excluded.family, no = excluded.no, name = excluded.name, mat = excluded.mat, need = excluded.need, k = excluded.k, speed = excluded.speed, mods = excluded.mods;
-- <<< shapes

/** Which shapes a piece can have: the family of its pattern. Null: it comes in one shape only. */
create or replace function public.shape_family(t public.item_templates) returns text language sql immutable set search_path to 'public' as $$
  select case when t.slot = 'weapon' then t.wtype when t.slot = 'shield' then case when t.spikes > 0 then 'spiked' else 'shield' end end
$$;
revoke all on function public.shape_family(public.item_templates) from public, anon, authenticated;

/** The numbers and the name a pattern has in this shape. */
create or replace function public.shape_numbers(b public.item_templates, s public.shapes) returns public.item_templates language plpgsql stable security definer set search_path to 'public' as $$
declare n public.item_templates; m jsonb := coalesce(b.mods, '{}'::jsonb); e record;
  up constant boolean := s.k > 1;   -- small numbers of the first tiers are rounded for the hero, never against
begin
  for e in select key, value::numeric v from jsonb_each_text(s.mods) loop m := m || jsonb_build_object(e.key, round(coalesce((m ->> e.key)::numeric, 0) + e.v, 4)); end loop;
  n := jsonb_populate_record(b, jsonb_build_object('id', b.id || '~' || s.id, 'base_id', b.id, 'shape', s.id, 'flavor', null, 'mods', m, 'speed', coalesce(b.speed, 0) + s.speed,
    'name', (select w.word from public.shape_words w where w.mat = s.mat and w.tier = public.level_tier(greatest(1, b.min_level))) || ' ' || s.name));
  n.atk := case when up then ceil(b.atk * s.k) else round(b.atk * s.k) end::int;
  n.def := case when up then ceil(b.def * s.k) else round(b.def * s.k) end::int;
  n.spell_power := round(b.spell_power * s.k, 3);
  return n;
end $$;
revoke all on function public.shape_numbers(public.item_templates, public.shapes) from public, anon, authenticated;

/** The template of a pattern in this shape, made the first time somebody asks. Without a shape it is the pattern itself. */
create or replace function public.shape_template(p_item text, p_shape text) returns text language plpgsql security definer set search_path to 'public' as $$
declare b public.item_templates; s public.shapes; n public.item_templates;
begin
  select * into b from public.item_templates where id = p_item;
  if b.shape is not null then select * into b from public.item_templates where id = b.base_id; end if;
  if nullif(p_shape, '') is null then return b.id; end if;
  select * into s from public.shapes where id = p_shape;
  if b.id is null or s.id is null or s.family is distinct from public.shape_family(b) or not exists (select 1 from public.recipes r where r.out_kind = 'item' and r.out_id = b.id) then
    raise exception 'There is no such shape for %', coalesce(b.name, p_item) using detail = public.err_ev('e_shape_none', jsonb_build_array(coalesce(b.name, p_item)));
  end if;
  if not exists (select 1 from public.item_templates where id = b.id || '~' || s.id) then
    n := public.shape_numbers(b, s);
    insert into public.item_templates select n.* on conflict (id) do nothing;
  end if;
  return b.id || '~' || s.id;
end $$;
revoke all on function public.shape_template(text, text) from public, anon, authenticated;

/** After a change of the patterns or of the shapes: the pieces that exist follow. recipes_price() calls it. */
create or replace function public.shapes_refresh() returns void language plpgsql security definer set search_path to 'public' as $$
declare r record; n public.item_templates;
begin
  for r in select b, s, x.id from public.item_templates x join public.item_templates b on b.id = x.base_id join public.shapes s on s.id = x.shape loop
    n := public.shape_numbers(r.b, r.s);
    update public.item_templates y set name = n.name, atk = n.atk, def = n.def, spell_power = n.spell_power, speed = n.speed, mods = n.mods, value = n.value, made_value = n.made_value, min_level = n.min_level,
      rarity = n.rarity, str = n.str, dex = n.dex, agi = n.agi, intellect = n.intellect, spirit = n.spirit, vit = n.vit, resolve = n.resolve, spikes = n.spikes,
      req_str = n.req_str, req_agi = n.req_agi, req_int = n.req_int, req_dex = n.req_dex where y.id = r.id;
  end loop;
end $$;
revoke all on function public.shapes_refresh() from public, anon, authenticated;
select public.shapes_refresh();
do $$ declare src text := pg_get_functiondef('public.recipes_price()'::regprocedure); begin
  if position('shapes_refresh' in src) = 0 then
    execute regexp_replace(src, '\nend(;?\s*)(\$function\$)\s*$', E'\n  perform public.shapes_refresh();   -- v0.38.0\nend\\1\\2');
  end if;
  if position('shapes_refresh' in pg_get_functiondef('public.recipes_price()'::regprocedure)) = 0 then raise exception 'recipes_price() does not refresh the shapes'; end if;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What the lines of a shape do
-- ---------------------------------------------------------------------------------------------------------------
-- gear_fx() has always counted the lines of a template. The stat sheet reads these from what was rolled on the piece only: now from its template too.
select pg_temp.patch('public.char_stats_calc(uuid)', format($a$coalesce(sum(coalesce((i.bonus->>'%s')::numeric, 0)), 0)$a$, k),
  format($b$coalesce(sum(coalesce((i.bonus->>'%s')::numeric, 0) + coalesce((tp.mods->>'%s')::numeric * i.quality_mult, 0)), 0)$b$, k, k))
  from unnest(array['hp_pct', 'crit', 'dodge', 'double', 'acc', 'pen', 'spen', 'block', 'tenacity', 'regen', 'mregen', 'heal_pow']) k;

-- Lines with a condition ("lo:dmg", "first:taken") were read from what was rolled on the piece only as well.
select pg_temp.patch('public.when_map(uuid)', $a$e.key not like 'word:%' /* v0348 */) x$a$, $b$e.key not like 'word:%' /* v0348 */
      union all
      select e.key, (e.value #>> '{}')::numeric * i.quality_mult from public.inventory i join public.item_templates t on t.id = i.item_id cross join lateral jsonb_each(t.mods) e
       where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0 and t.shape is not null and position(':' in e.key) > 0 /* v0380 */) x$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Making one
-- ---------------------------------------------------------------------------------------------------------------
/** Checks the shape of a job at the workshop and gives its template. */
create or replace function public.shape_for(cid uuid, r public.recipes, p_shape text) returns text language plpgsql security definer set search_path to 'public' as $$
declare s public.shapes; res text;
begin
  if r.out_kind <> 'item' then raise exception 'There is no such shape for %', r.name using detail = public.err_ev('e_shape_none', jsonb_build_array(r.name)); end if;
  res := public.shape_template(r.out_id, p_shape);
  select * into s from public.shapes where id = p_shape;
  if public.prof_level(cid, r.prof) < s.need then
    raise exception 'To make a % you need % % (you have %)', s.name, (select name from public.proficiencies where id = r.prof), s.need, public.prof_level(cid, r.prof)
      using detail = public.err_ev('e_shape_skill', jsonb_build_array(s.name, (select name from public.proficiencies where id = r.prof), s.need, public.prof_level(cid, r.prof)));
  end if;
  return res;
end $$;
revoke all on function public.shape_for(uuid, public.recipes, text) from public, anon, authenticated;

select pg_temp.patch('public.craft_untaxed(text, integer)', $a$  if r.out_kind = 'item' then select rarity into base from public.item_templates where id = r.out_id; end if;$a$,
  $b$  if nullif(current_setting('tv.shape', true), '') is not null then   /* v0380 shapes */
    r.out_id := public.shape_for(c.id, r, current_setting('tv.shape', true)); r.name := (select name from public.item_templates where id = r.out_id);
  end if;
  if r.out_kind = 'item' then select rarity into base from public.item_templates where id = r.out_id; end if;$b$);
select pg_temp.patch('public.craft(text, integer)', $a$'recipe', r.id, 'name', r.name, 'n', n,$a$,
  $b$'recipe', r.id, 'name', coalesce((select t.name from public.item_templates t where t.id = r.out_id || '~' || nullif(current_setting('tv.shape', true), '')), r.name) /* v0380 */, 'n', n,$b$);
select pg_temp.patch('public.craft_finish(uuid, boolean)', $a$      perform set_config('tv.heart', coalesce(j ->> 'heart', ''), true);   -- hearts$a$,
  $b$      perform set_config('tv.heart', coalesce(j ->> 'heart', ''), true);   -- hearts
      perform set_config('tv.shape', coalesce(j ->> 'shape', ''), true);   -- v0380$b$);
select pg_temp.patch('public.craft_finish(uuid, boolean)', $a$perform set_config('tv.heart', '', true);
$a$, $b$perform set_config('tv.heart', '', true); perform set_config('tv.shape', '', true);
$b$);
drop function if exists public.craft_start(text, integer, text, text, text);
create or replace function public.craft_start(p_recipe text, p_times integer default 1, p_aim text default null, p_temper text default null, p_heart text default null, p_shape text default null) returns integer
 language plpgsql security definer set search_path to 'public' as $$
declare cid uuid := (select id from public.my_character()); res integer; tmp text := nullif(p_temper, ''); hrt text := nullif(p_heart, ''); shp text := nullif(p_shape, '');
begin
  perform set_config('tv.temper', coalesce(tmp, ''), true); perform set_config('tv.heart', coalesce(hrt, ''), true);
  -- the dry run inside undoes what it made, so the template of a new shape is made here
  if shp is not null then perform public.shape_template((select out_id from public.recipes where id = p_recipe and out_kind = 'item'), shp); end if;
  perform set_config('tv.shape', coalesce(shp, ''), true);
  res := public.craft_start_v0206(p_recipe, p_times, p_aim);
  perform set_config('tv.temper', '', true); perform set_config('tv.heart', '', true); perform set_config('tv.shape', '', true);
  if tmp is not null or hrt is not null or shp is not null then
    update public.characters set craft_job = craft_job || jsonb_strip_nulls(jsonb_build_object('temper', tmp, 'heart', hrt, 'shape', shp)) where id = cid and action = 'craft';
  end if;
  -- v0342: craft_finish counts the work, when it is done
  perform public.quest_state_check(cid);
  return res;
end $$;
revoke all on function public.craft_start(text, integer, text, text, text, text) from public, anon;
grant execute on function public.craft_start(text, integer, text, text, text, text) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. The rest of the world
-- ---------------------------------------------------------------------------------------------------------------
-- Reforging keeps the shape: an Iron Sabre becomes a Steel Sabre.
select pg_temp.patch('public.reforge_recipe(public.item_templates)', $a$x.out_id = t.id and x.kind$a$, $b$x.out_id = case when t.shape is null then t.id else t.base_id end /* v0380 */ and x.kind$b$);
select pg_temp.patch('public.reforge_recipe(public.item_templates)', $a$regexp_replace(t.id, '_\d+$'$a$, $b$regexp_replace(o.out_id, '_\d+$'$b$);
select pg_temp.patch('public.reforge_plan(uuid, bigint, boolean)', $a$q.out_id = t.id and q.kind in ('weapon', 'armor', 'jewelry')) then r.out_id$a$,
  $b$q.out_id = case when t.shape is null then t.id else t.base_id end /* v0380 */ and q.kind in ('weapon', 'armor', 'jewelry')) then public.shape_template(r.out_id, t.shape)$b$);
-- A town that asks for an Iron Sword takes an Iron Sabre as well.
select pg_temp.patch('public.town_order_pick(public.town_orders)', 'and i.item_id = o.what and', 'and case when t.shape is null then i.item_id else t.base_id end /* v0380 */ = o.what and');
-- Names of the shapes, for the translators: "Bronze {0}" and "Sabre" make "Bronze Sabre" (lib/i18n puts them together).
select pg_temp.patch('public.tr_content_rows()', $a$    union all select 'Items', name, 'Recipe' from public.recipes$a$,
  $b$    union all select 'Items', name, 'Recipe' from public.recipes
    union all select 'Items', name, 'Shape: ' || id from public.shapes
    union all select 'Items', word || ' {0}', 'The name of a shape: {0} is Sabre, Bow, Shield...' from public.shape_words$b$);
-- ---- Ukrainian (written by scripts/l10n0289/gen.mjs) ----
-- Interface, patch notes and journal lines (61)
with t(k, uk, src) as (values
  ('Shape', 'Форма', 'Shape'),
  ('its look, a plus and a minus', 'вигляд, плюс і мінус', 'its look, a plus and a minus'),
  ('One pattern, several shapes. Each has a name and a look of its own, gives something and takes something: none is simply better than another.', 'Одне креслення, кілька форм. Кожна має власну назву й вигляд, щось дає і щось забирає: жодна не є просто кращою за іншу.', 'One pattern, several shapes. Each has a name and a look of its own, gives something and takes something: none is simply better than another.'),
  ('All shapes take the same materials and need the same strength to be used. More skill opens more of them.', 'На всі форми йдуть однакові матеріали, і для них потрібна однакова сила. Що вища навичка, то більше форм відкрито.', 'All shapes take the same materials and need the same strength to be used. More skill opens more of them.'),
  ('Reforging keeps the shape, and a town order takes the piece in any shape.', 'Перекування зберігає форму, а замовлення міста приймає річ у будь-якій формі.', 'Reforging keeps the shape, and a town order takes the piece in any shape.'),
  ('To make a {0} you need {1} {2} (you have {3})', 'Щоб зробити «{0}», треба {1} {2} (у вас {3})', 'To make a {0} you need {1} {2} (you have {3})'),
  ('The plain shape: nothing more, nothing less.', 'Звичайна форма: ні більше, ні менше.', 'The plain shape: nothing more, nothing less.'),
  ('The plain shape', 'Звичайна форма', 'The plain shape'),
  ('opens at {0} {1}', 'відкриється: {0} {1}', 'opens at {0} {1}'),
  ('skill {0}', 'навичка {0}', 'skill {0}'),
  ('{0}% more attack', 'на {0}% більше атаки', '{0}% more attack'),
  ('{0}% less attack', 'на {0}% менше атаки', '{0}% less attack'),
  ('{0}% more attack and spell power', 'на {0}% більше атаки й сили чар', '{0}% more attack and spell power'),
  ('{0}% less attack and spell power', 'на {0}% менше атаки й сили чар', '{0}% less attack and spell power'),
  ('{0}% more spell power', 'на {0}% більше сили чар', '{0}% more spell power'),
  ('{0}% less spell power', 'на {0}% менше сили чар', '{0}% less spell power'),
  ('{0}% more armor', 'на {0}% більше броні', '{0}% more armor'),
  ('{0}% less armor', 'на {0}% менше броні', '{0}% less armor'),
  ('Sword', 'Меч', 'Sword'),
  ('Greatsword', 'Дворучний меч', 'Greatsword'),
  ('Mace', 'Булава', 'Mace'),
  ('Maul', 'Кувалда', 'Maul'),
  ('Dagger', 'Кинджал', 'Dagger'),
  ('Warpick', 'Клевець', 'Warpick'),
  ('Spear', 'Спис', 'Spear'),
  ('Halberd', 'Алебарда', 'Halberd'),
  ('Knuckles', 'Кастети', 'Knuckles'),
  ('Spiked Gauntlets', 'Шипасті рукавиці', 'Spiked Gauntlets'),
  ('Chain Blade', 'Ланцюгове лезо', 'Chain Blade'),
  ('Scythe', 'Коса', 'Scythe'),
  ('Clock Hand', 'Годинникова стрілка', 'Clock Hand'),
  ('Grave Spade', 'Заступ', 'Grave Spade'),
  ('Trident', 'Тризуб', 'Trident'),
  ('Twinblade', 'Двоклинок', 'Twinblade'),
  ('Vowblade', 'Меч клятви', 'Vowblade'),
  ('Banner Spear', 'Спис зі стягом', 'Banner Spear'),
  ('Quill', 'Перо', 'Quill'),
  ('Bow', 'Лук', 'Bow'),
  ('Crossbow', 'Арбалет', 'Crossbow'),
  ('Quarterstaff', 'Бойова жердина', 'Quarterstaff'),
  ('Staff', 'Посох', 'Staff'),
  ('Wand', 'Жезл', 'Wand'),
  ('Totem', 'Тотем', 'Totem'),
  ('Lute', 'Лютня', 'Lute'),
  ('Deck of Cards', 'Колода карт', 'Deck of Cards'),
  ('Codex', 'Кодекс', 'Codex'),
  ('Spiked Shield', 'Щит із шипами', 'Spiked Shield'),
  ('⚔ Shapes: one pattern, many weapons', '⚔ Форми: одне креслення, багато зброї', '⚔ Shapes: one pattern, many weapons'),
  ('Every weapon and shield of the workshops can be made in <strong>several shapes</strong>. A Steel Sword can be a Steel Sabre, a Steel Falchion or a Steel Broadsword. You pick the shape in the forge window, right under the kind of piece you make.', 'Кожну зброю й кожен щит у майстернях можна зробити в <strong>кількох формах</strong>. Замість сталевого меча може вийти шабля, фальшіон або палаш зі сталі. Форму обирають у вікні кузні, одразу під тим, що саме ви робите.', 'Every weapon and shield of the workshops can be made in <strong>several shapes</strong>. A Steel Sword can be a Steel Sabre, a Steel Falchion or a Steel Broadsword. You pick the shape in the forge window, right under the kind of piece you make.'),
  ('<strong>Each shape gives something and takes something.</strong> A sabre is quick but hits less hard, a broadsword the other way round. No shape is simply the best one: take the one that fits your hero.', '<strong>Кожна форма щось дає і щось забирає.</strong> Шабля швидка, але б''є слабше, палаш навпаки. Найкращої форми немає: беріть ту, що пасує вашому герою.', '<strong>Each shape gives something and takes something.</strong> A sabre is quick but hits less hard, a broadsword the other way round. No shape is simply the best one: take the one that fits your hero.'),
  ('<strong>What stays the same:</strong> the materials, the fee, the level, the attributes you need, the skills of that weapon and what the Junk Dealer pays.', '<strong>Що лишається однаковим:</strong> матеріали, плата, рівень, потрібні характеристики, уміння цієї зброї і те, скільки платить Лахмітник.', '<strong>What stays the same:</strong> the materials, the fee, the level, the attributes you need, the skills of that weapon and what the Junk Dealer pays.'),
  ('<strong>Skill opens them:</strong> the plain shape is always there, the next ones open at 5, 15, 25, 40 and 55 in the trade. The skill counts, not the tier: a master can make a Bronze Cutlass.', '<strong>Форми відкриває навичка:</strong> звичайна доступна завжди, наступні відкриваються на 5, 15, 25, 40 і 55 рівні ремесла. Рахується навичка, а не ранг: майстер може зробити й абордажну шаблю з бронзи.', '<strong>Skill opens them:</strong> the plain shape is always there, the next ones open at 5, 15, 25, 40 and 55 in the trade. The skill counts, not the tier: a master can make a Bronze Cutlass.'),
  ('<strong>The plus grows with quality:</strong> a Masterwork falchion wounds deeper with critical hits than a crude one. Only attack speed is the same for all. A temper, a heart, enchantments and runes work on every shape.', '<strong>Плюс росте з якістю:</strong> критичні удари фальшіона найвищої якості болючіші, ніж грубого. Лише швидкість атаки в усіх однакова. Гарт, серце, чари й руни діють на кожній формі.', '<strong>The plus grows with quality:</strong> a Masterwork falchion wounds deeper with critical hits than a crude one. Only attack speed is the same for all. A temper, a heart, enchantments and runes work on every shape.'),
  ('<strong>Later:</strong> reforging keeps the shape, so an Iron Sabre becomes the sabre of the next tier. A town order for a sword takes a sabre too. The shape of a finished piece cannot be changed.', '<strong>Згодом:</strong> перекування зберігає форму, тож шабля із заліза стає шаблею наступного рангу. Замовлення міста на меч приймає і шаблю. Форму готової речі змінити не можна.', '<strong>Later:</strong> reforging keeps the shape, so an Iron Sabre becomes the sabre of the next tier. A town order for a sword takes a sabre too. The shape of a finished piece cannot be changed.'),
  ('Sabres, Flails and Harps', 'Шаблі, кистені й арфи', 'Sabres, Flails and Harps'),
  ('One pattern, many weapons: everything the workshops make as a weapon or a shield now comes in several shapes. A sword can be a sabre, a battle axe, a falchion, a broadsword or a cutlass. There are 104 new shapes, each with its own name and its own drawing.', 'Одне креслення, багато зброї: уся зброя і всі щити з майстерень тепер мають кілька форм. Замість меча можна зробити шаблю, бойову сокиру, фальшіон, палаш чи абордажну шаблю. Нових форм 104, і в кожної своя назва та свій малюнок.', 'One pattern, many weapons: everything the workshops make as a weapon or a shield now comes in several shapes. A sword can be a sabre, a battle axe, a falchion, a broadsword or a cutlass. There are 104 new shapes, each with its own name and its own drawing.'),
  ('Every shape gives something and takes something. A sabre is quicker but hits less hard, a flail strikes twice more often, a buckler helps you dodge but has less armor. None is simply the best one.', 'Кожна форма щось дає і щось забирає. Шабля швидша, але б''є слабше, кистень частіше б''є двічі, баклер допомагає ухилятися, але має менше броні. Найкращої серед них немає.', 'Every shape gives something and takes something. A sabre is quicker but hits less hard, a flail strikes twice more often, a buckler helps you dodge but has less armor. None is simply the best one.'),
  ('You pick the shape in the forge window, right under the kind of piece you make. The materials, the fee, the level and the attributes you need stay the same.', 'Форму обирають у вікні кузні, одразу під тим, що саме ви робите. Матеріали, плата, рівень і потрібні характеристики лишаються ті самі.', 'You pick the shape in the forge window, right under the kind of piece you make. The materials, the fee, the level and the attributes you need stay the same.'),
  ('The plain shape is always open. The others open with your skill in the trade: at 5, 15, 25, 40 and 55.', 'Звичайна форма відкрита завжди. Решту відкриває навичка в ремеслі: на 5, 15, 25, 40 і 55 рівні.', 'The plain shape is always open. The others open with your skill in the trade: at 5, 15, 25, 40 and 55.'),
  ('A temper, a heart, enchantments and runes work on every shape. Reforging keeps the shape, and a town order takes the piece in any shape.', 'Гарт, серце, чари й руни діють на кожній формі. Перекування зберігає форму, а замовлення міста приймає річ у будь-якій формі.', 'A temper, a heart, enchantments and runes work on every shape. Reforging keeps the shape, and a town order takes the piece in any shape.'),
  ('New in the guide, under Gathering & crafting: Shapes, with a picture of every one.', 'Нове в посібнику, у розділі «Збиральництво й ремесла»: форми, з малюнком кожної.', 'New in the guide, under Gathering & crafting: Shapes, with a picture of every one.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.38.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (2)
with t(k, uk, src) as (values
  ('e_shape_none', 'Для «{0}» такої форми немає', 'There is no such shape for {0}'),
  ('e_shape_skill', 'Щоб зробити «{0}», треба {1} {2} (у вас {3})', 'To make a {0} you need {1} {2} (you have {3})')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.38.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (158)
with t(k, uk, src) as (values
  ('Sabre', 'Шабля', 'Sabre'),
  ('Battle Axe', 'Бойова сокира', 'Battle Axe'),
  ('Falchion', 'Фальшіон', 'Falchion'),
  ('Broadsword', 'Палаш', 'Broadsword'),
  ('Cutlass', 'Абордажна шабля', 'Cutlass'),
  ('Claymore', 'Клеймор', 'Claymore'),
  ('Greataxe', 'Велика сокира', 'Greataxe'),
  ('Flamberge', 'Фламберг', 'Flamberge'),
  ('Zweihander', 'Цвайгендер', 'Zweihander'),
  ('War Hammer', 'Бойовий молот', 'War Hammer'),
  ('Morning Star', 'Моргенштерн', 'Morning Star'),
  ('Flail', 'Кистень', 'Flail'),
  ('Flanged Mace', 'Пернач', 'Flanged Mace'),
  ('Spiked Club', 'Шипаста довбня', 'Spiked Club'),
  ('Great Hammer', 'Великий молот', 'Great Hammer'),
  ('Great Flail', 'Бойовий ціп', 'Great Flail'),
  ('Stonebreaker', 'Каменелом', 'Stonebreaker'),
  ('Stiletto', 'Стилет', 'Stiletto'),
  ('Dirk', 'Дирк', 'Dirk'),
  ('Rapier', 'Рапіра', 'Rapier'),
  ('Kris', 'Крис', 'Kris'),
  ('Parrying Dagger', 'Дага', 'Parrying Dagger'),
  ('Estoc', 'Есток', 'Estoc'),
  ('Crow''s Beak', 'Воронячий дзьоб', 'Crow''s Beak'),
  ('Spike Hammer', 'Чекан', 'Spike Hammer'),
  ('Javelin', 'Сулиця', 'Javelin'),
  ('Boar Spear', 'Рогатина', 'Boar Spear'),
  ('Harpoon', 'Гарпун', 'Harpoon'),
  ('Winged Spear', 'Крилатий спис', 'Winged Spear'),
  ('Pike', 'Піка', 'Pike'),
  ('Glaive', 'Глефа', 'Glaive'),
  ('Bardiche', 'Бердиш', 'Bardiche'),
  ('Partisan', 'Протазан', 'Partisan'),
  ('Claws', 'Пазурі', 'Claws'),
  ('Cestus', 'Цести', 'Cestus'),
  ('Katars', 'Катари', 'Katars'),
  ('Hammer Fists', 'Кулаки-молоти', 'Hammer Fists'),
  ('Bear Paws', 'Ведмежі лапи', 'Bear Paws'),
  ('Shield Fists', 'Рукавиці-щитки', 'Shield Fists'),
  ('Blade Whip', 'Клинковий батіг', 'Blade Whip'),
  ('Chain Sickle', 'Серп на ланцюгу', 'Chain Sickle'),
  ('Meteor Hammer', 'Молот-метеор', 'Meteor Hammer'),
  ('War Scythe', 'Бойова коса', 'War Scythe'),
  ('Moon Scythe', 'Місячна коса', 'Moon Scythe'),
  ('Twin Scythe', 'Подвійна коса', 'Twin Scythe'),
  ('Second Hand', 'Секундна стрілка', 'Second Hand'),
  ('Pendulum', 'Маятник', 'Pendulum'),
  ('Sundial Blade', 'Лезо сонячного годинника', 'Sundial Blade'),
  ('Grave Pick', 'Гробарська кирка', 'Grave Pick'),
  ('Tomb Maul', 'Могильний молот', 'Tomb Maul'),
  ('Crypt Key', 'Ключ від склепу', 'Crypt Key'),
  ('Fish Spear', 'Остень', 'Fish Spear'),
  ('Anchor', 'Якір', 'Anchor'),
  ('Tide Fork', 'Хвильові вила', 'Tide Fork'),
  ('Twin Sabre', 'Подвійна шабля', 'Twin Sabre'),
  ('Twin Axe', 'Подвійна сокира', 'Twin Axe'),
  ('Twin Crescent', 'Подвійний півмісяць', 'Twin Crescent'),
  ('Oath Hammer', 'Молот клятви', 'Oath Hammer'),
  ('Cross Blade', 'Хрестовий меч', 'Cross Blade'),
  ('Penitent''s Blade', 'Меч каяття', 'Penitent''s Blade'),
  ('Pennon Lance', 'Спис із прапорцем', 'Pennon Lance'),
  ('Horsetail Standard', 'Бунчук', 'Horsetail Standard'),
  ('War Standard', 'Бойовий штандарт', 'War Standard'),
  ('Stylus', 'Стилос', 'Stylus'),
  ('Great Brush', 'Великий пензель', 'Great Brush'),
  ('Seal Staff', 'Жезл-печатка', 'Seal Staff'),
  ('Longbow', 'Довгий лук', 'Longbow'),
  ('Recurve Bow', 'Вигнутий лук', 'Recurve Bow'),
  ('Horn Bow', 'Роговий лук', 'Horn Bow'),
  ('Composite Bow', 'Складений лук', 'Composite Bow'),
  ('Light Crossbow', 'Легкий арбалет', 'Light Crossbow'),
  ('Arbalest', 'Важкий арбалет', 'Arbalest'),
  ('Repeating Crossbow', 'Багатозарядний арбалет', 'Repeating Crossbow'),
  ('Long Staff', 'Довга жердина', 'Long Staff'),
  ('Iron-Shod Staff', 'Окута жердина', 'Iron-Shod Staff'),
  ('Three-Part Staff', 'Триланковий ціп', 'Three-Part Staff'),
  ('Shepherd''s Crook', 'Пастуша ґирлиґа', 'Shepherd''s Crook'),
  ('Orb Staff', 'Посох із кулею', 'Orb Staff'),
  ('Gnarled Staff', 'Сукуватий посох', 'Gnarled Staff'),
  ('Crescent Staff', 'Посох-півмісяць', 'Crescent Staff'),
  ('Forked Wand', 'Роздвоєний жезл', 'Forked Wand'),
  ('Scepter', 'Скіпетр', 'Scepter'),
  ('Spiral Wand', 'Витий жезл', 'Spiral Wand'),
  ('Bell Wand', 'Жезл із дзвоником', 'Bell Wand'),
  ('Wolf Totem', 'Тотем вовка', 'Wolf Totem'),
  ('Bear Totem', 'Тотем ведмедя', 'Bear Totem'),
  ('Raven Totem', 'Тотем крука', 'Raven Totem'),
  ('Owl Totem', 'Тотем сови', 'Owl Totem'),
  ('Mandolin', 'Мандоліна', 'Mandolin'),
  ('Fiddle', 'Скрипка', 'Fiddle'),
  ('Harp', 'Арфа', 'Harp'),
  ('Bandura', 'Бандура', 'Bandura'),
  ('Marked Deck', 'Мічена колода', 'Marked Deck'),
  ('Fan of Blades', 'Віяло з лез', 'Fan of Blades'),
  ('Tarot Deck', 'Колода таро', 'Tarot Deck'),
  ('Psalter', 'Псалтир', 'Psalter'),
  ('Herbal', 'Травник', 'Herbal'),
  ('Black Book', 'Чорна книга', 'Black Book'),
  ('Buckler', 'Баклер', 'Buckler'),
  ('Round Shield', 'Круглий щит', 'Round Shield'),
  ('Kite Shield', 'Каплеподібний щит', 'Kite Shield'),
  ('Tower Shield', 'Баштовий щит', 'Tower Shield'),
  ('Horned Shield', 'Рогатий щит', 'Horned Shield'),
  ('Bladed Shield', 'Щит із лезами', 'Bladed Shield'),
  ('Bronze {0}', '{0} з бронзи', 'Bronze {0}'),
  ('Iron {0}', '{0} із заліза', 'Iron {0}'),
  ('Steel {0}', '{0} зі сталі', 'Steel {0}'),
  ('Fenforged {0}', '{0} з болотного заліза', 'Fenforged {0}'),
  ('Ashsteel {0}', '{0} з попелястої сталі', 'Ashsteel {0}'),
  ('Stormsteel {0}', '{0} із грозової сталі', 'Stormsteel {0}'),
  ('Thornsteel {0}', '{0} з тернової сталі', 'Thornsteel {0}'),
  ('Rimesteel {0}', '{0} з паморозевої сталі', 'Rimesteel {0}'),
  ('Duskiron {0}', '{0} із сутінкового заліза', 'Duskiron {0}'),
  ('Moonsteel {0}', '{0} з місячної сталі', 'Moonsteel {0}'),
  ('Skyforged {0}', '{0} з небесної сталі', 'Skyforged {0}'),
  ('Sunbrass {0}', '{0} із сонячної латуні', 'Sunbrass {0}'),
  ('Heartstone {0}', '{0} із серцекаменю', 'Heartstone {0}'),
  ('Kingsgold {0}', '{0} з королівського золота', 'Kingsgold {0}'),
  ('Vaelsteel {0}', '{0} з ваельської сталі', 'Vaelsteel {0}'),
  ('Godmarrow {0}', '{0} з божої кістки', 'Godmarrow {0}'),
  ('Gloomsilver {0}', '{0} з морочного срібла', 'Gloomsilver {0}'),
  ('Worldsteel {0}', '{0} зі світової сталі', 'Worldsteel {0}'),
  ('Willow {0}', '{0} з верби', 'Willow {0}'),
  ('Yew {0}', '{0} з тиса', 'Yew {0}'),
  ('Ironwood {0}', '{0} із залізного дерева', 'Ironwood {0}'),
  ('Bogoak {0}', '{0} з мореного дуба', 'Bogoak {0}'),
  ('Emberwood {0}', '{0} із жародерева', 'Emberwood {0}'),
  ('Stormwood {0}', '{0} із грозового дерева', 'Stormwood {0}'),
  ('Thornwood {0}', '{0} з тернового дерева', 'Thornwood {0}'),
  ('Silverfir {0}', '{0} зі срібної ялиці', 'Silverfir {0}'),
  ('Ghostbark {0}', '{0} з примарної кори', 'Ghostbark {0}'),
  ('Moonwillow {0}', '{0} з місячної верби', 'Moonwillow {0}'),
  ('Skyroot {0}', '{0} з небесного кореня', 'Skyroot {0}'),
  ('Sunoak {0}', '{0} із сонячного дуба', 'Sunoak {0}'),
  ('Heartwood {0}', '{0} із серцевини', 'Heartwood {0}'),
  ('Royal Cedar {0}', '{0} з королівського кедра', 'Royal Cedar {0}'),
  ('Worldthorn {0}', '{0} зі світового терену', 'Worldthorn {0}'),
  ('Bonewood {0}', '{0} з костодерева', 'Bonewood {0}'),
  ('Lanternwood {0}', '{0} з ліхтарного дерева', 'Lanternwood {0}'),
  ('Lastwood {0}', '{0} з останнього дерева', 'Lastwood {0}'),
  ('Rawhide {0}', '{0} із сириці', 'Rawhide {0}'),
  ('Tanned {0}', '{0} з дубленої шкіри', 'Tanned {0}'),
  ('Ranger''s {0}', '{0} слідопита', 'Ranger''s {0}'),
  ('Fenskin {0}', '{0} з болотяної шкіри', 'Fenskin {0}'),
  ('Shadowhide {0}', '{0} з тіньової шкіри', 'Shadowhide {0}'),
  ('Stormleather {0}', '{0} із грозової шкіри', 'Stormleather {0}'),
  ('Thornleather {0}', '{0} з тернової шкіри', 'Thornleather {0}'),
  ('Frostmane {0}', '{0} зі шкіри морозогрива', 'Frostmane {0}'),
  ('Wyrmleather {0}', '{0} зі шкіри змія', 'Wyrmleather {0}'),
  ('Nightstalker {0}', '{0} зі шкіри нічника', 'Nightstalker {0}'),
  ('Titanleather {0}', '{0} зі шкіри титана', 'Titanleather {0}'),
  ('Griffin {0}', '{0} зі шкіри грифона', 'Griffin {0}'),
  ('Heartleather {0}', '{0} зі шкіри звіра-серця', 'Heartleather {0}'),
  ('Mammoth {0}', '{0} зі шкіри мамута', 'Mammoth {0}'),
  ('Elder Dragon {0}', '{0} зі шкіри стародавнього дракона', 'Elder Dragon {0}'),
  ('Leviathan {0}', '{0} зі шкіри левіафана', 'Leviathan {0}'),
  ('Gloamwing {0}', '{0} зі шкіри морококрила', 'Gloamwing {0}'),
  ('Chainbeast {0}', '{0} зі шкіри ланцюгозвіра', 'Chainbeast {0}')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.38.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
