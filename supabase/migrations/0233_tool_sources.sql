-- v0.32.5: where better tools come from (Arsen picked "crafting boost + tool drops", 2026-12-21).
-- Until now a tool only got work lines at Uncommon or better, crafted tools came out Uncommon ~5% of the
-- time and Rare ~0.25%, and tools never dropped anywhere.
--   1. Crafting: every crafted tool gets extra chances to come out a rarity higher. The first step is
--      12% + 1% per profession level above the recipe (at most 45%); each next step is 75% as likely.
--   2. Gathering: each successful gather has a small chance (0.2%, more with Finesse) to turn up a
--      forgotten tool of the place's tier, of any profession, at least Uncommon.
--   3. Dungeons: a guardian's chest holds a tool 30% of the time, at least Uncommon, better on deeper floors.
-- Camp gear (slot 'camp', cooking thread) is never touched: only slot 'tool'.
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('tool_up_base',     0.12,  'v0.32.5: chance a crafted tool comes out one rarity higher'),
  ('tool_up_per_lvl',  0.01,  'v0.32.5: + this per profession level above the recipe'),
  ('tool_up_cap',      0.45,  'v0.32.5: most the first step can be'),
  ('tool_up_decay',    0.75,  'v0.32.5: each further step is this times as likely'),
  ('tool_find_gather', 0.002, 'v0.32.5: chance per successful gather to find a tool'),
  ('tool_find_fin',    0.02,  'v0.32.5: + Finesse x this per gather'),
  ('tool_find_chest',  0.30,  'v0.32.5: chance a dungeon guardian''s chest also holds a tool')
on conflict (key) do nothing;

-- A tool's rarity changes: its work lines are rolled again for the new rarity.
create or replace function public.tool_set_rarity(p_inv bigint, p_rarity text) returns void
language plpgsql security definer set search_path = public as $$
declare t public.item_templates;
begin
  select tt.* into t from public.inventory i join public.item_templates tt on tt.id = i.item_id where i.id = p_inv;
  if t.id is null or t.slot <> 'tool' then return; end if;
  update public.inventory set rarity = p_rarity,
         bonus = (select coalesce(jsonb_object_agg(k, round(public.work_roll(k, t.tool_tier) * public.work_line_mult(p_rarity), 3)), '{}'::jsonb)
                    from (select k from unnest(public.work_pool(t.tool_kind)) k order by public.rnd() limit public.work_lines(p_rarity)) s)
   where id = p_inv;
end $$;

-- Extra chances to come out a rarity higher. p_above: profession levels above the recipe (or a bonus for finds).
create or replace function public.tool_rarity_bump(p_inv bigint, p_above int) returns text
language plpgsql security definer set search_path = public as $$
declare r text; r0 text; p numeric; s text;
begin
  select i.rarity, tt.slot into r, s from public.inventory i join public.item_templates tt on tt.id = i.item_id where i.id = p_inv;
  if r is null or s <> 'tool' then return r; end if;
  r0 := r;
  p := least(public.ct('tool_up_cap'), public.ct('tool_up_base') + public.ct('tool_up_per_lvl') * greatest(0, coalesce(p_above, 0)));
  while r <> 'mythical' and public.rnd() < p loop
    r := public.rarity_next(r);
    p := p * public.ct('tool_up_decay');
  end loop;
  if r <> r0 then perform public.tool_set_rarity(p_inv, r); end if;
  return r;
end $$;

-- A found tool: any profession, of this tier, at least Uncommon, then the usual extra chances.
create or replace function public.tool_find(cid uuid, p_tier int, p_above int) returns bigint
language plpgsql security definer set search_path = public as $$
declare item text; inv_id bigint; r text;
begin
  select id into item from public.item_templates
   where slot = 'tool' and tool_tier = least(10, greatest(1, coalesce(p_tier, 1))) order by public.rnd() limit 1;
  if item is null then return null; end if;
  inv_id := public.roll_item(cid, item);
  select rarity into r from public.inventory where id = inv_id;
  if public.rarity_rank(coalesce(r, 'trash')) < public.rarity_rank('uncommon') then perform public.tool_set_rarity(inv_id, 'uncommon'); end if;
  perform public.tool_rarity_bump(inv_id, p_above);
  return inv_id;
end $$;

revoke all on function public.tool_set_rarity(bigint, text) from public, anon, authenticated;
revoke all on function public.tool_rarity_bump(bigint, int) from public, anon, authenticated;
revoke all on function public.tool_find(uuid, int, int) from public, anon, authenticated;

-- 1. Crafting
select pg_temp.patch('public.craft_untaxed(text, integer)'::regprocedure,
  $a$inv_id := public.roll_item(c.id, r.out_id);$a$,
  $b$inv_id := public.roll_item(c.id, r.out_id); if r.kind = 'tool' then perform public.tool_rarity_bump(inv_id, pl - coalesce(r.prof_level, 0)); end if;  /* v0325 */$b$);

-- 2. Gathering
create or replace function public.tool_find_gather(cid uuid, p_tier int, p_hits int, p_fin numeric) returns void
language plpgsql security definer set search_path = public as $$
declare inv_id bigint; inv public.inventory; t public.item_templates;
begin
  if coalesce(p_hits, 0) <= 0 or public.bag_used(cid) >= public.bag_capacity(cid) then return; end if;
  if public.rnd() >= p_hits * (public.ct('tool_find_gather') + public.ct('tool_find_fin') * greatest(0, coalesce(p_fin, 0))) then return; end if;
  inv_id := public.tool_find(cid, p_tier, 10);
  if inv_id is null then return; end if;
  select * into inv from public.inventory where id = inv_id;
  select * into t from public.item_templates where id = inv.item_id;
  perform public.write_log(cid, 'loot', format('Half buried where you worked, you find a forgotten tool: %s.', public.inv_name(inv, t)));
end $$;
revoke all on function public.tool_find_gather(uuid, int, int, numeric) from public, anon, authenticated;

select pg_temp.patch('public.gather_finish_v0206(uuid)'::regprocedure,
  $a$  res := public.gather_food(cid, z, main, hits, res);$a$,
  $b$  res := public.gather_food(cid, z, main, hits, res);
  perform public.tool_find_gather(cid, tier, hits, x_fin);  /* v0325 */$b$);

-- 3. Dungeon chests
create or replace function public.tool_find_chest(cid uuid, p_level int, p_floor int) returns void
language plpgsql security definer set search_path = public as $$
declare inv_id bigint; inv public.inventory; t public.item_templates;
begin
  if public.bag_used(cid) >= public.bag_capacity(cid) or public.rnd() >= public.ct('tool_find_chest') then return; end if;
  inv_id := public.tool_find(cid, public.level_tier(p_level), 15 + 5 * greatest(0, coalesce(p_floor, 0)));
  if inv_id is null then return; end if;
  select * into inv from public.inventory where id = inv_id;
  select * into t from public.item_templates where id = inv.item_id;
  perform public.write_log(cid, 'loot', format('Under the gold in the chest lies a well-kept tool: %s.', public.inv_name(inv, t)));
end $$;
revoke all on function public.tool_find_chest(uuid, int, int) from public, anon, authenticated;

select pg_temp.patch('public.dungeon_floor_cleared(uuid, text)'::regprocedure,
  $a$  if z.floor >= d.floors then
    if inv.id is not null then$a$,
  $b$  perform public.tool_find_chest(cid, m.level, z.floor);  /* v0325 */
  if z.floor >= d.floors then
    if inv.id is not null then$b$);
-- ---- Ukrainian (written by scripts/l10n0233/gen.mjs) ----
-- Interface, patch notes and journal lines (11)
with t(k, uk, src) as (values
  ('<strong>Where better tools come from:</strong> every tool a smith or carpenter makes has extra chances to come out a rarity higher (12%, plus 1% for each profession level above the recipe, up to 45%; each further step is a bit less likely). Gatherers now and then find a forgotten tool, at least Uncommon, and a dungeon guardian''s chest often holds one, better on deeper floors. Found tools can be of any profession: sell the ones you don''t need at the auction house.', '<strong>Звідки беруться кращі інструменти:</strong> кожен інструмент, який виготовляє коваль чи тесля, має додаткові шанси вийти на рідкісність вищим (12%, плюс 1% за кожен рівень професії понад рецепт, до 45%; кожен наступний крок трохи менш імовірний). Збирачі часом знаходять забутий інструмент, щонайменше Незвичайний, а скриня вартового підземелля часто містить такий, кращий на глибших поверхах. Знайдені інструменти можуть бути будь-якої професії: непотрібні продайте на аукціоні.', '<strong>Where better tools come from:</strong> every tool a smith or carpenter makes has extra chances to come out a rarity higher (12%, plus 1% for each profession level above the recipe, up to 45%; each further step is a bit less likely). Gatherers now and then find a forgotten tool, at least Uncommon, and a dungeon guardian''s chest often holds one, better on deeper floors. Found tools can be of any profession: sell the ones you don''t need at the auction house.'),
  ('Power multiplies what the tool''s tier gives: quality and Smith upgrades raise it. Rarity adds the work lines below.', 'Сила множить те, що дає ранг інструмента: її підвищують якість і покращення в Коваля. Рідкісність додає робочі рядки нижче.', 'Power multiplies what the tool''s tier gives: quality and Smith upgrades raise it. Rarity adds the work lines below.'),
  ('Tool power', 'Сила інструмента', 'Tool power'),
  (', +{0} upgrades +{1}%', ', +{0} покращень +{1}%', ', +{0} upgrades +{1}%'),
  ('Where tools come from', 'Звідки беруться інструменти', 'Where tools come from'),
  ('Better tools are easier to get. Every tool a smith or carpenter makes has extra chances to come out a rarity higher: 12%, plus 1% for each profession level above the recipe, up to 45%, and each further step is a bit less likely. A skilled smith now makes Rare and Epic tools now and then.', 'Кращі інструменти тепер легше здобути. Кожен інструмент, який виготовляє коваль чи тесля, має додаткові шанси вийти на рідкісність вищим: 12%, плюс 1% за кожен рівень професії понад рецепт, до 45%, і кожен наступний крок трохи менш імовірний. Вправний коваль тепер часом робить Рідкісні та Епічні інструменти.', 'Better tools are easier to get. Every tool a smith or carpenter makes has extra chances to come out a rarity higher: 12%, plus 1% for each profession level above the recipe, up to 45%, and each further step is a bit less likely. A skilled smith now makes Rare and Epic tools now and then.'),
  ('Gatherers now and then find a forgotten tool where they work, at least Uncommon, of any profession.', 'Збирачі часом знаходять забутий інструмент там, де працюють, щонайменше Незвичайний, будь-якої професії.', 'Gatherers now and then find a forgotten tool where they work, at least Uncommon, of any profession.'),
  ('A dungeon guardian''s chest holds a tool 30% of the time, at least Uncommon and better on deeper floors.', 'Скриня вартового підземелля у 30% випадків містить інструмент, щонайменше Незвичайний і кращий на глибших поверхах.', 'A dungeon guardian''s chest holds a tool 30% of the time, at least Uncommon and better on deeper floors.'),
  ('Bag and tool slot details show a tool''s power (quality and Smith upgrades).', 'Опис у сумці та в комірках інструментів показує силу інструмента (якість і покращення в Коваля).', 'Bag and tool slot details show a tool''s power (quality and Smith upgrades).'),
  ('Half buried where you worked, you find a forgotten tool: {0}.', 'Напівзакопаний там, де ви працювали, ви знаходите забутий інструмент: {0}.', 'Half buried where you worked, you find a forgotten tool: {0}.'),
  ('Under the gold in the chest lies a well-kept tool: {0}.', 'Під золотом у скрині лежить добре збережений інструмент: {0}.', 'Under the gold in the chest lies a well-kept tool: {0}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.32.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
