-- "Cloth and Bone": what a monster leaves depends on what it is, no longer on the damage it deals.
-- Beasts leave hides, people rags, the dead, spirits and horrors essence, golems and elementals ore and gems, plants herbs and wood.
-- Rags are woven into cloth, a new material of all 18 tiers: robes, backpacks and tents are made of it, and robes take a temper from it.
-- Re-runnable. How it works: docs/DEVELOPMENT.md, "What monsters leave".
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Rags and cloth
-- ---------------------------------------------------------------------------------------------------------------
do $$ begin
  if not exists (select 1 from pg_constraint where conrelid = 'public.resources'::regclass and conname = 'resources_kind_check' and pg_get_constraintdef(oid) ~ '''cloth''') then
    alter table public.resources drop constraint resources_kind_check;
    alter table public.resources add constraint resources_kind_check
      check (kind in ('ore', 'gem', 'wood', 'herb', 'hide', 'rag', 'ingot', 'cutgem', 'plank', 'leather', 'cloth', 'essence', 'food', 'oath', 'charter', 'cargo'));
  end if;
  if not exists (select 1 from pg_constraint where conrelid = 'public.tempers'::regclass and conname = 'tempers_family_check' and pg_get_constraintdef(oid) ~ '''cloth''') then
    alter table public.tempers drop constraint tempers_family_check;
    alter table public.tempers add constraint tempers_family_check check (family in ('ingot', 'plank', 'leather', 'cloth'));
  end if;
end $$;

select pg_temp.patch('public.material_worth(text, integer)', $a$('ore', 'wood', 'herb', 'hide', 'catch')$a$, $b$('ore', 'wood', 'herb', 'hide', 'rag', 'catch')$b$);
select pg_temp.patch('public.material_worth(text, integer)', $a$('ingot', 'plank', 'leather')$a$, $b$('ingot', 'plank', 'leather', 'cloth')$b$);

-- The cloth of a tier carries the name of its robes. no = the number at the end of the id (mat_no()), not the tier.
insert into public.resources (id, name, kind, tier, value, sort, trade_grp)
select k.kind || '_' || w.no, w.weave || k.word, k.kind, public.no_tier(w.no), public.material_worth(k.kind, public.no_tier(w.no)), 0, 'craft'
  from (values (1, 'Homespun'), (2, 'Linen'), (3, 'Woolen'), (4, 'Silk'), (5, 'Moonweave'), (6, 'Starlit'), (7, 'Thronewoven'), (11, 'Rimewoven'), (8, 'Duskwoven'), (12, 'Nightwoven'),
               (9, 'Skywoven'), (13, 'Sunwoven'), (10, 'Heartwoven'), (14, 'Kingswoven'), (15, 'Vaelwoven'), (16, 'Tidewoven'), (17, 'Gloomwoven'), (18, 'Worldwoven')) w(no, weave)
 cross join (values ('rag', ' Rags'), ('cloth', ' Cloth')) k(kind, word)
on conflict (id) do nothing;
-- In every list a kind stands together and climbs by tier: first what is found, then what is made of it.
update public.resources r set sort = s.sort
  from (select id, 11 + 18 * (array_position(array['ore', 'gem', 'wood', 'herb', 'hide', 'rag', 'ingot', 'cutgem', 'plank', 'leather', 'cloth', 'essence'], kind) - 1) + tier - 1 sort
          from public.resources where kind in ('ore', 'gem', 'wood', 'herb', 'hide', 'rag', 'ingot', 'cutgem', 'plank', 'leather', 'cloth', 'essence')) s
 where s.id = r.id and r.sort is distinct from s.sort;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What a monster leaves
-- ---------------------------------------------------------------------------------------------------------------
/** What each kind of monster leaves (monsters.kin). base: how often; prof: the skill that raises it, together with its tool; mult: how much, against the usual amount.
    'magic' stands for every monster that strikes with an element or with magic and is of a kind that leaves no essence by itself. The client reads this table too. */
create table if not exists public.kin_spoils (
  kin text not null, ord int not null, res_kind text not null, base numeric not null check (base > 0 and base <= 1), prof text, mult numeric not null default 1,
  primary key (kin, ord)
);
alter table public.kin_spoils enable row level security;
drop policy if exists "content is public" on public.kin_spoils;
create policy "content is public" on public.kin_spoils for select using (true);
insert into public.kin_spoils (kin, ord, res_kind, base, prof, mult) values
  ('beast', 1, 'hide', 0.35, 'skinning', 1),
  ('folk', 1, 'rag', 0.35, 'tailoring', 1), ('folk', 2, 'gem', 0.08, null, 1),
  ('undead', 1, 'essence', 1, null, 1), ('undead', 2, 'rag', 0.15, null, 1),
  ('spirit', 1, 'essence', 1, null, 1.25),
  ('horror', 1, 'essence', 1, null, 1), ('horror', 2, 'gem', 0.15, null, 1),
  ('stone', 1, 'ore', 0.25, 'mining', 1), ('stone', 2, 'gem', 0.2, null, 1),
  ('plant', 1, 'herb', 0.25, 'herbalism', 1), ('plant', 2, 'wood', 0.15, null, 1),
  ('magic', 1, 'essence', 0.25, null, 1)
on conflict (kin, ord) do nothing;
-- Players keep a copy of the table on their device (content_revs, mig 0159): note every change.
do $$ begin
  if exists (select 1 from pg_trigger where tgrelid = 'public.kin_spoils'::regclass and tgname = 'content_note_ins') then return; end if;
  create trigger content_note_ins after insert on public.kin_spoils referencing new table as n for each statement execute function public.content_note_ins();
  create trigger content_note_upd after update on public.kin_spoils referencing old table as o new table as n for each statement execute function public.content_note_upd();
  create trigger content_note_del after delete on public.kin_spoils referencing old table as o for each statement execute function public.content_note_del();
  create trigger content_note_trunc after truncate on public.kin_spoils for each statement execute function public.content_note_trunc();
  insert into public.content_changes (name) values ('kin_spoils');
end $$;

/** How often this hero gets it: the skill gives 0.3% a level, its tool 2% a tier, and the Master Skinner teaches a cleaner cut. */
create or replace function public.spoil_chance(cid uuid, p_base numeric, p_prof text) returns numeric language sql stable security definer set search_path to 'public' as $$
  select least(1, p_base + case when p_prof is null then 0 else
    0.003 * public.prof_level(cid, p_prof) + 0.02 * public.tier_pow(public.tool_tier(cid, public.prof_tool(p_prof)))
    + case when p_prof = 'skinning' then public.train_bonus(cid, 'gather_extra', 'skinning') else 0 end end)
$$;

/** How much of it one monster leaves on average. */
create or replace function public.spoil_amount(p_res_kind text, p_tier integer, p_kind text) returns numeric language sql immutable set search_path to 'public' as $$
  select case p_res_kind
    when 'essence' then case p_kind when 'boss' then 5 when 'aggressive' then 2 else 1 end * case when p_tier >= 6 then 2 else 1 end
    when 'gem' then public.spoil_gems(p_kind)
    else public.spoil_units(p_tier, p_kind) end
$$;

/** The hero takes what n beaten monsters of one kind leave, and learns from it. Returns what fit into the Resource Bag: [{"id": "hide_3", "n": 4}]. */
create or replace function public.spoils_take(cid uuid, p_monster text, p_dmg text, p_tier integer, p_kind text, n integer) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare k text; r record; hits int; got int; rid text; pr text; res jsonb := '[]'::jsonb;
begin
  if coalesce(n, 0) <= 0 then return res; end if;
  select coalesce(kin, 'folk') into k from public.monsters where id = p_monster;
  for r in select s.* from public.kin_spoils s
            where s.kin = k or (s.kin = 'magic' and public.monster_is_magical(p_dmg) and not exists (select 1 from public.kin_spoils e where e.kin = k and e.res_kind = 'essence'))
            order by (s.kin = 'magic'), s.ord loop
    hits := public.binom(n, public.spoil_chance(cid, r.base, r.prof));
    continue when hits = 0;
    rid := r.res_kind || '_' || public.mat_no(p_tier);
    got := public.res_add(cid, rid, floor(hits * r.mult * public.spoil_amount(r.res_kind, p_tier, p_kind) + public.rnd())::int);
    continue when coalesce(got, 0) <= 0;
    pr := case when r.res_kind = 'essence' then 'enchanting' else r.prof end;
    if pr is not null then perform public.prof_gain(cid, pr, case when pr = 'skinning' then 2 else 1 end * public.tier_xp(p_tier) * hits); end if;
    res := res || jsonb_build_array(jsonb_build_object('id', rid, 'n', got));
  end loop;
  return res;
end $$;
revoke all on function public.spoil_chance(uuid, numeric, text), public.spoil_amount(text, integer, text), public.spoils_take(uuid, text, text, integer, text, integer) from public, anon, authenticated;

-- A won fight. One trigger for all of it: battle_essence_drop is gone.
drop trigger if exists battle_essence_drop on public.battles;
drop function if exists public.battle_essence_drop();
create or replace function public.battle_material_drop() returns trigger language plpgsql security definer set search_path to 'public' as $$
declare tier int; pr text; x jsonb;
begin
  if old.status <> 'active' or new.status <> 'won' then return new; end if;
  tier := public.level_tier(coalesce(new.monster_level, 1));
  -- practice with what you hold and wear
  for pr in select distinct t.prof from public.inventory i join public.item_templates t on t.id = i.item_id
             where i.character_id = new.character_id and i.equipped and t.slot = 'weapon' and t.prof is not null loop
    perform public.prof_gain(new.character_id, pr, 2 * public.tier_xp(tier));
  end loop;
  for pr in select distinct t.prof from public.inventory i join public.item_templates t on t.id = i.item_id
             where i.character_id = new.character_id and i.equipped and t.armor_type is not null and t.prof is not null loop
    perform public.prof_gain(new.character_id, pr, public.tier_xp(tier));
  end loop;
  if new.settlement_id is not null then return new; end if;
  perform public.monster_food(new);  /* v0217 food */
  for x in select value from jsonb_array_elements(public.spoils_take(new.character_id, new.monster_id, new.m_dmg_type, tier, new.kind, 1)) loop   /* cloth: by what it is */
    if new.mode <> 'auto' then
      perform public.write_log(new.character_id, 'loot', format('You gather %s %s from the %s.', x ->> 'n', (select name from public.resources where id = x ->> 'id'), new.monster_name));
    end if;
  end loop;
  return new;
end $$;
revoke all on function public.battle_material_drop() from public, anon, authenticated;

-- Fights won while the hero was away follow the same table.
do $$
declare fn regprocedure := 'public.auto_ff_wins(uuid, bigint, text, integer, numeric)'; src text := pg_get_functiondef(fn); a int; b int;
begin
  if src ~ 'spoils_take' then return; end if;
  a := position('  -- Hides from beasts, gems from the rest (battle_material_drop).' in src);
  b := position('  -- v0361: auto_ff counts the deeds' in src);
  if a = 0 or b <= a then raise exception 'auto_ff_wins does not look as expected'; end if;
  execute left(src, a - 1) || $n$  -- What it leaves, by what it is (battle_material_drop).
  perform public.spoils_take(cid, mid, m.dmg_type, mt, m.kind, n);

$n$ || substr(src, b);
end $$;

-- The Professions window: how often each trade takes something from a kill.
select pg_temp.patch('public.profession_sheet()', $a$    'quality', (select$a$, $b$    'spoils', (select jsonb_object_agg(s.prof, public.spoil_chance(c.id, s.base, s.prof)) from public.kin_spoils s where s.prof is not null),
    'quality', (select$b$);
-- The hoard under the deepest dungeons may be rags too.
select pg_temp.patch('public.deep_hoard(uuid, integer, integer)', $a$(array['ore', 'wood', 'hide', 'herb', 'gem'])[1 + floor(public.rnd() * 5)::int]$a$, $b$(array['ore', 'wood', 'hide', 'herb', 'gem', 'rag'])[1 + floor(public.rnd() * 6)::int]$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Weaving, and what is made of cloth
-- ---------------------------------------------------------------------------------------------------------------
insert into public.recipes (id, name, kind, out_kind, out_id, out_qty, inputs, gold, tier, sort, prof, prof_level, station, pattern)
select 'r_cloth_' || public.mat_no(l.tier), c.name, 'material', 'resource', c.id, 1, x.inp, l.gold, l.tier, 13200 + l.tier, 'tailoring', l.prof_level, 'arcane', jsonb_build_object('in', x.inp, 'gold', l.pattern -> 'gold')
  from public.recipes l join public.resources c on c.kind = 'cloth' and c.tier = l.tier
 cross join lateral (select jsonb_build_object('rag_' || public.mat_no(l.tier), 3) inp) x
 where l.id like 'r\_leather\_%'
on conflict (id) do nothing;

-- New patterns. The amounts come from recipes_price(), which keeps the whole cost near what it was.
update public.recipes x set pattern = jsonb_set(x.pattern, '{in}', q.shape)
  from (select r.id, case
          when r.id like 'r\_shop\_paperhat\_%' then jsonb_build_object('rag_' || n.no, 8, 'herb_' || n.no, 3)                      -- paper is made of rags
          when r.id like 'r\_camp\_bedroll\_%' then jsonb_build_object('rag_' || n.no, 4, 'leather_' || n.no, 1)
          when r.id like 'r\_camp\_tent\_%' then jsonb_build_object('plank_' || n.no, 2, 'leather_' || n.no, 2, 'cloth_' || n.no, 2)
          when r.id like 'r\_craft\_pack\_%' then (r.pattern -> 'in') || jsonb_build_object('leather_' || n.no, l.n - floor(0.4 * l.n)::int, 'cloth_' || n.no, floor(0.4 * l.n)::int)
          else jsonb_build_object('cloth_' || n.no, 3, 'herb_' || n.no, 1) end shape                                               -- robes: the herbs are the dye
          from public.recipes r join public.item_templates t on r.out_kind = 'item' and t.id = r.out_id
         cross join lateral (select public.mat_no(r.tier) no) n
         cross join lateral (select coalesce((r.pattern -> 'in' ->> ('leather_' || n.no))::int, 0) n) l
         where r.pattern is not null and (r.id like 'r\_camp\_bedroll\_%' or r.id like 'r\_camp\_tent\_%' or (r.id like 'r\_craft\_pack\_%' and not (r.pattern -> 'in') ? ('cloth_' || n.no))
            or (t.armor_type = 'robe' and r.prof = 'tailoring' and r.id not like 'r\_shop\_bonecirclet\_%'))
        union all select 'r_thornmend_wrap', jsonb_build_object('herb_4', 3, 'rag_4', 1)) q
 where x.id = q.id and x.pattern -> 'in' is distinct from q.shape;
do $$ begin perform public.recipes_price(); end $$;

-- Taken apart, a robe gives cloth again, a backpack cloth and leather.
select pg_temp.patch('public.dismantle_yield(inventory, item_templates)', $a$elsif t.slot in ('belt', 'backpack') then mat := 'leather';$a$, $b$elsif t.slot = 'backpack' then mat := 'cloth'; mat2 := 'leather'; elsif t.slot = 'belt' then mat := 'leather';$b$);
select pg_temp.patch('public.dismantle_yield(inventory, item_templates)', $a$mat := 'herb'; mat2 := 'leather';
  else mat$a$, $b$mat := 'cloth';
  else mat$b$);
select pg_temp.patch('public.dismantle_yield(inventory, item_templates)', $a$mat in ('ingot', 'plank', 'leather') then mat := case mat when 'ingot' then 'ore' when 'plank' then 'wood' else 'hide' end$a$, $b$mat in ('ingot', 'plank', 'leather', 'cloth') then mat := case mat when 'ingot' then 'ore' when 'plank' then 'wood' when 'cloth' then 'rag' else 'hide' end$b$);
-- The Arcane Workshop may order cloth.
select pg_temp.patch('public.town_order_goods(text, boolean)', $a$('ingot', 'plank', 'leather', 'cutgem')$a$, $b$('ingot', 'plank', 'leather', 'cloth', 'cutgem')$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Tempers for robes
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.temper_family(item_templates)', $a$when t.armor_type in ('light', 'medium') then 'leather' end$a$, $b$when t.armor_type in ('light', 'medium') then 'leather' when t.armor_type = 'robe' then 'cloth' end$b$);
select pg_temp.patch('public.temper_trade(text)', $a$when 'leather' then 'leatherworking'$a$, $b$when 'leather' then 'leatherworking' when 'cloth' then 'tailoring'$b$);
-- A robe is never a weapon or a shield, so cloth has one line. The numbers run from a piece of the first tier to one of the last, as for the others (src/lib/temper.ts).
insert into public.tempers (id, family, tier, word, a_key, a_lo, a_hi)
select 'cloth_' || v.no, 'cloth', public.no_tier(v.no), v.word, v.k, v.lo, v.hi
  from (values
    (1, 'Homely', 'mregen', 0.0024, 0.006), (2, 'Airy', 'speed', 0.012, 0.03), (3, 'Snug', 'hp_pct', 0.016, 0.04), (4, 'Smooth', 'dodge', 0.009, 0.022), (5, 'Restful', 'mana_pct', 0.02, 0.048),
    (6, 'Starry', 'night:dmg', 0.024, 0.06), (7, 'Stately', 'start:shield', 0.012, 0.03), (11, 'Chilly', 'state:dmg', 0.02, 0.05), (8, 'Dusky', 'spen', 0.012, 0.03), (12, 'Silent', 'first_strike', 0.03, 0.075),
    (9, 'Lofty', 'far:taken', -0.02, -0.05), (13, 'Sunny', 'hi:dmg', 0.02, 0.05), (10, 'Devoted', 'heal_pow', 0.016, 0.045), (14, 'Kingly', 'ally_dmg', 0.018, 0.045), (15, 'Ancient', 'combo:dmg', 0.015, 0.035),
    (16, 'Flowing', 'ramp:dmg', 0.003, 0.0075), (17, 'Shaded', 'lo:taken', -0.03, -0.075), (18, 'Endless', 'late:dmg', 0.024, 0.06)) v(no, word, k, lo, hi)
on conflict (id) do nothing;
select pg_temp.patch('public.temper_word(text)', $a$where p_temper like 'leather\_%'$a$, $b$where p_temper like 'leather\_%'
  union all select (array['Homely', 'Airy', 'Snug', 'Smooth', 'Restful', 'Starry', 'Stately', 'Dusky', 'Lofty', 'Devoted', 'Chilly', 'Silent', 'Sunny', 'Kingly', 'Ancient', 'Flowing', 'Shaded', 'Endless'])[substr(p_temper, 7)::int] where p_temper like 'cloth\_%'$b$);
-- ---- Ukrainian (written by scripts/l10n0282/gen.mjs) ----
-- Interface, patch notes and journal lines (110)
with t(k, uk, src) as (values
  ('<strong>Make things.</strong> The workshops and the Herb Garden turn ore, logs, herbs, hides and rags into ingots, planks, cloth, brews, weapons and armor. The benches ask only a small fee, and what you make sells for more than it cost.', '<strong>Робіть речі.</strong> Майстерні й Трав''яний сад перетворюють руду, колоди, трави, шкури та ганчір''я на зливки, дошки, тканину, зілля, зброю й броню. Верстати беруть лише невелику плату, а зроблене продається дорожче, ніж коштувало.', '<strong>Make things.</strong> The workshops and the Herb Garden turn ore, logs, herbs, hides and rags into ingots, planks, cloth, brews, weapons and armor. The benches ask only a small fee, and what you make sells for more than it cost.'),
  ('Magical material left by the undead, spirits and horrors, used for enchanting, runes, arcane gear and some brews.', 'Магічний матеріал, який лишають мерці, духи й жахіття. Потрібен для зачарування, рун, чародійського спорядження та деяких зіль.', 'Magical material left by the undead, spirits and horrors, used for enchanting, runes, arcane gear and some brews.'),
  ('Gathering proficiency adds 0.4% to the chance of every try and 2% gathering speed per level, and 25 levels above a tier''s need adds one more to each haul (see Gathering & crafting, Gathering). Skinning makes beasts leave hides more often (+0.3% per level); Tailoring, Mining and Herbalism do the same for rags, ore and herbs from monsters.', 'Кожен рівень навички збирання додає 0.4% до шансу кожної спроби та 2% до швидкості збирання, а 25 рівнів понад потрібне для рангу дають ще одну одиницю до кожної знахідки (див. «Збиральництво й ремесла», «Збирання»). Свіжування допомагає частіше отримувати шкури зі звірів (+0.3% за рівень); Кравецтво, Гірництво й Травництво так само діють на ганчір''я, руду й трави з монстрів.', 'Gathering proficiency adds 0.4% to the chance of every try and 2% gathering speed per level, and 25 levels above a tier''s need adds one more to each haul (see Gathering & crafting, Gathering). Skinning makes beasts leave hides more often (+0.3% per level); Tailoring, Mining and Herbalism do the same for rags, ore and herbs from monsters.'),
  ('Materials never go in your item bag. Ore, logs, herbs, hides, rags, gems, ingots, planks, leather, cloth, cut gems and essence are kept in the <strong>Resource Bag</strong> (Hero tab, Materials), counted in units: 50 Copper Ore take 50 units.', 'Матеріали ніколи не займають місця в сумці для речей. Руда, колоди, трави, шкури, ганчір''я, самоцвіти, зливки, дошки, вироблена шкіра, тканина, ограновані самоцвіти та есенція лежать у <strong>Сумці ресурсів</strong> (вкладка «Герой», «Матеріали») і рахуються в одиницях: 50 мідної руди займають 50 одиниць.', 'Materials never go in your item bag. Ore, logs, herbs, hides, rags, gems, ingots, planks, leather, cloth, cut gems and essence are kept in the <strong>Resource Bag</strong> (Hero tab, Materials), counted in units: 50 Copper Ore take 50 units.'),
  ('<strong>What fills it:</strong> gathering, what monsters leave (hides, rags, essence, ore, gems, herbs), dismantled gear, materials you craft, goods a guild officer hands you, and half the goods of a building you raid.', '<strong>Що її наповнює:</strong> збирання, те, що лишають монстри (шкури, ганчір''я, есенція, руда, самоцвіти, трави), розібране спорядження, виготовлені матеріали, товари, які видає офіцер гільдії, та половина товарів будівлі, яку ви грабуєте.', '<strong>What fills it:</strong> gathering, what monsters leave (hides, rags, essence, ore, gems, herbs), dismantled gear, materials you craft, goods a guild officer hands you, and half the goods of a building you raid.'),
  ('<strong>Crafting tools</strong>: skinning knife (hides drop more often from beasts), smithing hammer, carpenter''s saw, tanner''s knife, tailor''s needle (folk leave rags more often), mortar and pestle, gem chisel and enchanter''s rod. Worn in their own slots, each makes its trade''s crafting fee cheaper (4% per tier) and sometimes (3% per tier) gives one extra resource or brew. Plain ones are sold at the <strong>Toolmaker</strong> (Pell Cooper, Shops district); better ones are made at the General Workshop.', '<strong>Ремісничі інструменти</strong>: ніж для свіжування (звірі частіше лишають шкури), ковальський молот, теслярська пилка, ніж шкіряника, кравецька голка (люд частіше лишає ганчір''я), ступка з товкачем, різець для самоцвітів і жезл зачаровувача. Кожен носять у власному слоті: він здешевлює роботу свого ремесла (на 4% за ранг) та інколи (3% за ранг) дає ще один ресурс чи зілля. Прості продає <strong>Інструментальник</strong> (Пелл Купер, квартал крамниць), кращі роблять у Загальній майстерні.', '<strong>Crafting tools</strong>: skinning knife (hides drop more often from beasts), smithing hammer, carpenter''s saw, tanner''s knife, tailor''s needle (folk leave rags more often), mortar and pestle, gem chisel and enchanter''s rod. Worn in their own slots, each makes its trade''s crafting fee cheaper (4% per tier) and sometimes (3% per tier) gives one extra resource or brew. Plain ones are sold at the <strong>Toolmaker</strong> (Pell Cooper, Shops district); better ones are made at the General Workshop.'),
  ('<strong>What takes what</strong>: metal weapons, shields and heavy armor are tempered with metal; bows, crossbows, staves, wands, totems, quarterstaves, lutes, quills and decks of cards with wood; light and medium armor and grimoires with leather; robes with cloth. Jewelry and tools take no temper.', '<strong>Що чим гартують</strong>: металеву зброю, щити й важку броню — металом; луки, арбалети, посохи, палички, тотеми, бойові жердини, лютні, пера й колоди карт — деревиною; легку й середню броню та гримуари — шкірою; мантії — тканиною. Прикраси та інструменти не гартуються.', '<strong>What takes what</strong>: metal weapons, shields and heavy armor are tempered with metal; bows, crossbows, staves, wands, totems, quarterstaves, lutes, quills and decks of cards with wood; light and medium armor and grimoires with leather; robes with cloth. Jewelry and tools take no temper.'),
  ('<strong>Arcane Workshop</strong> (Orrin Vael): staves, wands, grimoires, scythes, totems, quills, decks of cards, robes (bone circlets too), cloth from rags, and fusing or splitting essence. Antler crowns are medium armor, made at the Melee Workshop.', '<strong>Чародійська майстерня</strong> (Оррін Ваел): посохи, жезли, гримуари, коси, тотеми, пера, колоди карт, мантії (також кістяні обручі), тканина з ганчір''я, а ще злиття й розділення есенції. Рогаті корони належать до середньої броні, їх роблять у Майстерні ближнього бою.', '<strong>Arcane Workshop</strong> (Orrin Vael): staves, wands, grimoires, scythes, totems, quills, decks of cards, robes (bone circlets too), cloth from rags, and fusing or splitting essence. Antler crowns are medium armor, made at the Melee Workshop.'),
  ('<strong>How much comes out</strong> grows with the tier: about a third of what it takes to make the piece. The smallest pieces of the low tiers give two raw units (ore, logs, hides or rags) instead of an ingot, a plank, leather or cloth.', '<strong>Скільки виходить</strong>, залежить від рангу: близько третини того, що йде на виготовлення речі. Найменші речі низьких рангів дають дві одиниці сировини (руди, колод, шкур чи ганчір''я) замість зливка, дошки, виробленої шкіри чи тканини.', '<strong>How much comes out</strong> grows with the tier: about a third of what it takes to make the piece. The smallest pieces of the low tiers give two raw units (ore, logs, hides or rags) instead of an ingot, a plank, leather or cloth.'),
  ('🐺 What monsters leave', '🐺 Що лишають монстри', '🐺 What monsters leave'),
  ('A monster leaves materials of its level''s tier, and <strong>what</strong> depends on what it is, not on how it strikes. Its window, and the list of a place, show it before you fight.', 'Монстр лишає матеріали рангу свого рівня, а <strong>які саме</strong>, залежить від того, хто він, а не від того, чим б''є. Це видно ще до бою: у вікні монстра та в списку місцевості.', 'A monster leaves materials of its level''s tier, and <strong>what</strong> depends on what it is, not on how it strikes. Its window, and the list of a place, show it before you fight.'),
  ('<strong>How much:</strong> hides, rags, ore, herbs and logs come two at a time at Copper and four at a time from Emberite on; essence one at a time, and two from Emberite on; gems one. An ambusher leaves twice as much, a boss four or five times.', '<strong>Скільки:</strong> шкур, ганчір''я, руди, трав і колод за раз по дві одиниці на ранзі «Мідь» і по чотири від рангу «Жарит»; есенції одна, а від рангу «Жарит» дві; самоцвіт один. Монстр із засідки лишає вдвічі більше, бос — учетверо або вп''ятеро.', '<strong>How much:</strong> hides, rags, ore, herbs and logs come two at a time at Copper and four at a time from Emberite on; essence one at a time, and two from Emberite on; gems one. An ambusher leaves twice as much, a boss four or five times.'),
  ('<strong>Skill:</strong> every level of the trade adds 0.3% to the chance and every tier of its tool (skinning knife, needle, pickaxe, sickle) 2%. Each time you take something, the trade learns: Skinning most, and essence teaches Enchanting.', '<strong>Навичка:</strong> кожен рівень ремесла додає до шансу 0.3%, а кожен ранг його інструмента (ніж для свіжування, голка, кайло, серп) — 2%. Щоразу, коли ви щось берете, ремесло росте: найбільше Свіжування, а есенція вчить Зачарування.', '<strong>Skill:</strong> every level of the trade adds 0.3% to the chance and every tier of its tool (skinning knife, needle, pickaxe, sickle) 2%. Each time you take something, the trade learns: Skinning most, and essence teaches Enchanting.'),
  ('<strong>Rags</strong> are woven into <strong>cloth</strong> at the Arcane Workshop, three into one, by Tailoring. Robes, backpacks and tents are made of cloth, bedrolls and paper hats of rags, and a robe takes its temper from cloth.', '<strong>Ганчір''я</strong> в Чародійській майстерні тчуть на <strong>тканину</strong>, з трьох одну, навичкою Кравецтва. З тканини роблять мантії, рюкзаки й намети, з ганчір''я — спальники та паперові капелюхи, а мантії тканиною ще й гартують.', '<strong>Rags</strong> are woven into <strong>cloth</strong> at the Arcane Workshop, three into one, by Tailoring. Robes, backpacks and tents are made of cloth, bedrolls and paper hats of rags, and a robe takes its temper from cloth.'),
  ('Fights won while you are away count the same way.', 'Бої, виграні за вашої відсутності, рахуються так само.', 'Fights won while you are away count the same way.'),
  ('<strong>Magical Essence</strong> (18 tiers, from Faint Mote to Endless Essence): the undead, spirits and horrors always leave essence of their tier: 1 from a normal one, 2 from an ambusher, 5 from a boss, and twice that from Emberite on. Anything else that strikes with ✦ arcane, 🔥 fire, ❄ frost, ⚡ lightning or ☾ shadow damage leaves some one time in four. Essence goes into your Resource Bag and raises <strong>Enchanting</strong>.', '<strong>Магічна есенція</strong> (18 рангів, від Тьмяної порошинки до Нескінченної есенції): мерці, духи й жахіття завжди лишають есенцію свого рангу: 1 — звичайні, 2 — із засідки, 5 — бос, а від рангу «Жарит» удвічі більше. Решта тих, хто завдає шкоди ✦ таємною магією, 🔥 вогнем, ❄ холодом, ⚡ блискавкою чи ☾ темрявою, лишає її один раз із чотирьох. Есенція йде в Сумку ресурсів і підвищує <strong>Зачарування</strong>.', '<strong>Magical Essence</strong> (18 tiers, from Faint Mote to Endless Essence): the undead, spirits and horrors always leave essence of their tier: 1 from a normal one, 2 from an ambusher, 5 from a boss, and twice that from Emberite on. Anything else that strikes with ✦ arcane, 🔥 fire, ❄ frost, ⚡ lightning or ☾ shadow damage leaves some one time in four. Essence goes into your Resource Bag and raises <strong>Enchanting</strong>.'),
  ('Ore and ingots carry the name of the metal. Planks, leather, cloth and cut gems carry the name of the log, the hide, the rags or the gem they are made of.', 'Руда й зливки мають назву металу. Дошки, шкіра, тканина та ограновані самоцвіти мають назву колоди, шкури, ганчір''я чи самоцвіту, з яких зроблені.', 'Ore and ingots carry the name of the metal. Planks, leather, cloth and cut gems carry the name of the log, the hide, the rags or the gem they are made of.'),
  ('Ore, logs and herbs are gathered, gems come from mines, and monsters leave all of these and hides, rags and essence too: see What monsters leave under Gathering & crafting.', 'Руду, колоди й трави збирають, самоцвіти дають шахти, а монстри лишають усе це, а ще шкури, ганчір''я та есенцію: див. «Що лишають монстри» в розділі «Збиральництво й ремесла».', 'Ore, logs and herbs are gathered, gems come from mines, and monsters leave all of these and hides, rags and essence too: see What monsters leave under Gathering & crafting.'),
  ('Ingots, planks, leather and cut gems are made at the General Workshop from ore, logs, hides and gems of the same tier. Rags are woven into cloth and essence is fused up a tier (3 into 1) or split down (1 into 2) at the Arcane Workshop, and 3 herbs can be turned into 1 of the next tier at the Herb Garden.', 'Зливки, дошки, вироблену шкіру та ограновані самоцвіти роблять у Загальній майстерні з руди, колод, шкур і самоцвітів того самого рангу. У Чародійській майстерні тчуть тканину з ганчір''я, а есенцію зливають на ранг вище (3 в 1) чи розділяють на ранг нижче (1 на 2). У Трав''яному саду 3 трави можна перетворити на 1 наступного рангу.', 'Ingots, planks, leather and cut gems are made at the General Workshop from ore, logs, hides and gems of the same tier. Rags are woven into cloth and essence is fused up a tier (3 into 1) or split down (1 into 2) at the Arcane Workshop, and 3 herbs can be turned into 1 of the next tier at the Herb Garden.'),
  ('What it is', 'Хто це', 'What it is'),
  ('What it leaves, and the skill that helps', 'Що лишає і яка навичка допомагає', 'What it leaves, and the skill that helps'),
  ('wolves, boars, spiders, dragons', 'вовки, вепри, павуки, дракони', 'wolves, boars, spiders, dragons'),
  ('bandits, soldiers, witches, giants', 'розбійники, солдати, відьми, велетні', 'bandits, soldiers, witches, giants'),
  ('skeletons, zombies, wights', 'скелети, зомбі, умертвія', 'skeletons, zombies, wights'),
  ('ghosts, wisps, imps', 'привиди, блукаючі вогники, біси', 'ghosts, wisps, imps'),
  ('what lives in the deep', 'ті, хто живе в глибинах', 'what lives in the deep'),
  ('golems, living flame, ice and storm', 'големи, живий вогонь, крига й буря', 'golems, living flame, ice and storm'),
  ('treants, fungi, slimes', 'енти, гриби, слизні', 'treants, fungi, slimes'),
  ('What it is says what it leaves behind', 'Від того, хто це, залежить, що після нього лишиться', 'What it is says what it leaves behind'),
  ('Skinning level, your skinning knife and the Master Skinner raise it.', 'Збільшують рівень Свіжування, ваш ніж для свіжування та Майстер-свіжувальник.', 'Skinning level, your skinning knife and the Master Skinner raise it.'),
  ('Hide from a beast (Skinning {0})', 'Шкура зі звіра (Свіжування {0})', 'Hide from a beast (Skinning {0})'),
  ('Tailoring level and your needle raise it.', 'Збільшують рівень Кравецтва та ваша голка.', 'Tailoring level and your needle raise it.'),
  ('Rags from folk (Tailoring {0})', 'Ганчір''я з люду (Кравецтво {0})', 'Rags from folk (Tailoring {0})'),
  ('Mining level and your pickaxe raise it.', 'Збільшують рівень Гірництва та ваше кайло.', 'Mining level and your pickaxe raise it.'),
  ('Ore from a golem or elemental (Mining {0})', 'Руда з голема чи елементаля (Гірництво {0})', 'Ore from a golem or elemental (Mining {0})'),
  ('Herbalism level and your sickle raise it.', 'Збільшують рівень Травництва та ваш серп.', 'Herbalism level and your sickle raise it.'),
  ('Herbs from a plant (Herbalism {0})', 'Трави з рослини (Травництво {0})', 'Herbs from a plant (Herbalism {0})'),
  ('Empty. Gather at mines, timberwoods and herb glades (marked on the World map), take hides, rags and essence from monsters, or dismantle gear from your bag (🔨).', 'Порожньо. Збирайте в шахтах, лісах і на трав''яних галявинах (позначені на карті світу), беріть шкури, ганчір''я та есенцію з монстрів або розбирайте спорядження із сумки (🔨).', 'Empty. Gather at mines, timberwoods and herb glades (marked on the World map), take hides, rags and essence from monsters, or dismantle gear from your bag (🔨).'),
  ('You have nothing that takes a temper. Weapons, shields and armor do; jewelry and tools do not.', 'У вас немає нічого, що можна загартувати. Зброя, щити й броня гартуються, а прикраси та інструменти ні.', 'You have nothing that takes a temper. Weapons, shields and armor do; jewelry and tools do not.'),
  ('Cloths', 'Тканини', 'Cloths'),
  ('The pieces must be made by hand, by you or by another player. Only your own work teaches you the craft. Worn, locked, upgraded, enchanted, socketed and spoiled pieces are never taken, and the plainest one goes first.', 'Речі мають бути зроблені вручну вами або іншим гравцем. Ремесла навчає лише власна робота. Вдягнені, замкнені, покращені, зачаровані, зіпсовані речі й речі з рунами ніколи не беруть, а першою йде найпростіша.', 'The pieces must be made by hand, by you or by another player. Only your own work teaches you the craft. Worn, locked, upgraded, enchanted, socketed and spoiled pieces are never taken, and the plainest one goes first.'),
  ('Weave rags into cloth. Fuse three essences into one of the next tier, or split one into two of the tier below.', 'Тчіть тканину з ганчір''я. Зливайте три есенції в одну наступного рангу або розділяйте одну на дві нижчого.', 'Weave rags into cloth. Fuse three essences into one of the next tier, or split one into two of the tier below.'),
  ('Cloth', 'Тканина', 'Cloth'),
  ('Worn in its tool slot: Tailoring costs 4% less gold per tier, with a 3% chance per tier of one extra cloth. +2% chance per tier that folk leave rags.', 'У своєму слоті інструмента: Кравецтво коштує на 4% менше золота за ранг, а шанс отримати ще одну тканину становить 3% за ранг. +2% за ранг до шансу, що люд лишить ганчір''я.', 'Worn in its tool slot: Tailoring costs 4% less gold per tier, with a 3% chance per tier of one extra cloth. +2% chance per tier that folk leave rags.'),
  ('light and medium armor, belts, backpacks and grimoires', 'легку й середню броню, пояси, рюкзаки та гримуари', 'light and medium armor, belts, backpacks and grimoires'),
  ('robes and backpacks', 'мантії та рюкзаки', 'robes and backpacks'),
  ('Every one of them leaves some', 'Лишає кожен із них', 'Every one of them leaves some'),
  ('One in {0} leaves some ({1}%)', 'Лишає приблизно один із {0} ({1}%)', 'One in {0} leaves some ({1}%)'),
  ('{0}, +0.3% per {1} level and +2% per tier of the tool. More from an ambusher, most from a boss.', '{0}, +0.3% за рівень навички «{1}» і +2% за ранг інструмента. Із засідки більше, з боса найбільше.', '{0}, +0.3% per {1} level and +2% per tier of the tool. More from an ambusher, most from a boss.'),
  ('{0}. More from an ambusher, most from a boss.', '{0}. Із засідки більше, з боса найбільше.', '{0}. More from an ambusher, most from a boss.'),
  ('Cloth and Bone', 'Тканина й кістка', 'Cloth and Bone'),
  ('What a monster leaves depends on what it is now. Beasts leave hides, people leave rags and sometimes a gem, the dead and the spirits leave essence, golems and elementals ore and gems, plants herbs and wood. Before, only the damage a monster dealt decided it.', 'Тепер те, що лишає монстр, залежить від того, хто він. Звірі лишають шкури, люди — ганчір''я й інколи самоцвіт, мерці та духи — есенцію, големи й елементалі — руду та самоцвіти, рослини — трави й деревину. Раніше це визначав лише вид шкоди, якої завдавав монстр.', 'What a monster leaves depends on what it is now. Beasts leave hides, people leave rags and sometimes a gem, the dead and the spirits leave essence, golems and elementals ore and gems, plants herbs and wood. Before, only the damage a monster dealt decided it.'),
  ('The list of monsters of a place shows small marks for what each of them leaves, and a monster''s window tells you how often and how much. So you can choose your hunt by what you need.', 'У списку монстрів місцевості є маленькі позначки того, що лишає кожен із них, а вікно монстра каже, як часто й скільки. Тож полювання можна обирати за тим, що вам потрібно.', 'The list of monsters of a place shows small marks for what each of them leaves, and a monster''s window tells you how often and how much. So you can choose your hunt by what you need.'),
  ('New material: cloth. Weave three rags into one cloth at the Arcane Workshop. There are 18 kinds, from Homespun to Worldwoven, and Tailoring makes them.', 'Новий матеріал: тканина. У Чародійській майстерні з трьох одиниць ганчір''я тчуть одну тканину. Її 18 видів, від домотканої до світової, і роблять їх навичкою Кравецтва.', 'New material: cloth. Weave three rags into one cloth at the Arcane Workshop. There are 18 kinds, from Homespun to Worldwoven, and Tailoring makes them.'),
  ('Robes are made of cloth now, with a few herbs for the dye. Before, each of them took cut gems. Backpacks and tents need some cloth too, and paper hats are made of rags.', 'Мантії тепер шиють із тканини, а трохи трав іде на барвник. Раніше на кожну йшли ограновані самоцвіти. Трохи тканини потрібно й для рюкзаків та наметів, а паперові капелюхи роблять із ганчір''я.', 'Robes are made of cloth now, with a few herbs for the dye. Before, each of them took cut gems. Backpacks and tents need some cloth too, and paper hats are made of rags.'),
  ('Robes can be tempered, like all other armor. The 18 cloths give 18 new tempers made for casters: more health or mana, a shield at the start of a fight, stronger spells, better healing, and more.', 'Мантії можна гартувати, як і всю іншу броню. 18 тканин дають 18 нових гартів для чародіїв: більше здоров''я чи мани, щит на початку бою, сильніші заклинання, краще лікування та інше.', 'Robes can be tempered, like all other armor. The 18 cloths give 18 new tempers made for casters: more health or mana, a shield at the start of a fight, stronger spells, better healing, and more.'),
  ('The trade that works with a material helps you find it: the better your Tailoring and your needle, the more often people leave rags. The same goes for Mining and Herbalism with golems and plants, and for Skinning with beasts, as before.', 'Ремесло, яке працює з матеріалом, допомагає його здобувати: що кращі ваше Кравецтво й голка, то частіше люди лишають ганчір''я. Так само Гірництво допомагає з големами, Травництво з рослинами, а Свіжування, як і раніше, зі звірами.', 'The trade that works with a material helps you find it: the better your Tailoring and your needle, the more often people leave rags. The same goes for Mining and Herbalism with golems and plants, and for Skinning with beasts, as before.'),
  ('Taking a robe apart gives cloth or rags, and the towns order cloth as well.', 'Розібрана мантія дає тканину або ганчір''я, а міста замовляють і тканину.', 'Taking a robe apart gives cloth or rags, and the towns order cloth as well.'),
  ('The guide has a new page under Gathering & crafting: What monsters leave.', 'У довіднику з''явилася нова сторінка в розділі «Збиральництво й ремесла»: «Що лишають монстри».', 'The guide has a new page under Gathering & crafting: What monsters leave.'),
  ('Beast', 'Звір', 'Beast'),
  ('Beasts', 'Звірі', 'Beasts'),
  ('Living plant', 'Жива рослина', 'Living plant'),
  ('Folk', 'Люд', 'Folk'),
  ('Undead', 'Мрець', 'Undead'),
  ('Horror', 'Жахіття', 'Horror'),
  ('Golem or elemental', 'Голем чи елементаль', 'Golem or elemental'),
  ('The undead', 'Мерці', 'The undead'),
  ('Spirits', 'Духи', 'Spirits'),
  ('Horrors', 'Жахіття', 'Horrors'),
  ('Golems and elementals', 'Големи й елементалі', 'Golems and elementals'),
  ('Plants', 'Рослини', 'Plants'),
  ('Others that strike with an element or with magic', 'Інші, хто б''є стихією чи магією', 'Others that strike with an element or with magic'),
  ('Homely temper', 'Затишний гарт', 'Homely temper'),
  ('Airy temper', 'Повітряний гарт', 'Airy temper'),
  ('Snug temper', 'Щільний гарт', 'Snug temper'),
  ('Smooth temper', 'Гладкий гарт', 'Smooth temper'),
  ('Restful temper', 'Спокійний гарт', 'Restful temper'),
  ('Starry temper', 'Зоряний гарт', 'Starry temper'),
  ('Stately temper', 'Поважний гарт', 'Stately temper'),
  ('Chilly temper', 'Прохолодний гарт', 'Chilly temper'),
  ('Dusky temper', 'Сутінковий гарт', 'Dusky temper'),
  ('Silent temper', 'Безмовний гарт', 'Silent temper'),
  ('Lofty temper', 'Піднесений гарт', 'Lofty temper'),
  ('Sunny temper', 'Сонячний гарт', 'Sunny temper'),
  ('Devoted temper', 'Відданий гарт', 'Devoted temper'),
  ('Kingly temper', 'Королівський гарт', 'Kingly temper'),
  ('Ancient temper', 'Давній гарт', 'Ancient temper'),
  ('Flowing temper', 'Плинний гарт', 'Flowing temper'),
  ('Shaded temper', 'Затінений гарт', 'Shaded temper'),
  ('Endless temper', 'Нескінченний гарт', 'Endless temper'),
  ('cloth', 'тканина', 'cloth'),
  ('Rags', 'Ганчір''я', 'Rags'),
  ('Homespun Cloth', 'Домоткана тканина', 'Homespun Cloth'),
  ('Linen Cloth', 'Лляна тканина', 'Linen Cloth'),
  ('Woolen Cloth', 'Вовняна тканина', 'Woolen Cloth'),
  ('Silk Cloth', 'Шовкова тканина', 'Silk Cloth'),
  ('Moonweave Cloth', 'Місячна тканина', 'Moonweave Cloth'),
  ('Starlit Cloth', 'Зоряна тканина', 'Starlit Cloth'),
  ('Thronewoven Cloth', 'Тронна тканина', 'Thronewoven Cloth'),
  ('Rimewoven Cloth', 'Паморозева тканина', 'Rimewoven Cloth'),
  ('Duskwoven Cloth', 'Сутінкова тканина', 'Duskwoven Cloth'),
  ('Nightwoven Cloth', 'Нічна тканина', 'Nightwoven Cloth'),
  ('Skywoven Cloth', 'Небесна тканина', 'Skywoven Cloth'),
  ('Sunwoven Cloth', 'Сонячна тканина', 'Sunwoven Cloth'),
  ('Heartwoven Cloth', 'Серцева тканина', 'Heartwoven Cloth'),
  ('Kingswoven Cloth', 'Королівська тканина', 'Kingswoven Cloth'),
  ('Vaelwoven Cloth', 'Ваельська тканина', 'Vaelwoven Cloth'),
  ('Tidewoven Cloth', 'Припливна тканина', 'Tidewoven Cloth'),
  ('Gloomwoven Cloth', 'Морочна тканина', 'Gloomwoven Cloth'),
  ('Worldwoven Cloth', 'Світова тканина', 'Worldwoven Cloth')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.37.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (36)
with t(k, uk, src) as (values
  ('Homespun Rags', 'Домоткане ганчір''я', 'Homespun Rags'),
  ('Linen Rags', 'Лляне ганчір''я', 'Linen Rags'),
  ('Woolen Rags', 'Вовняне ганчір''я', 'Woolen Rags'),
  ('Silk Rags', 'Шовкове ганчір''я', 'Silk Rags'),
  ('Moonweave Rags', 'Місячне ганчір''я', 'Moonweave Rags'),
  ('Starlit Rags', 'Зоряне ганчір''я', 'Starlit Rags'),
  ('Thronewoven Rags', 'Тронне ганчір''я', 'Thronewoven Rags'),
  ('Rimewoven Rags', 'Паморозеве ганчір''я', 'Rimewoven Rags'),
  ('Duskwoven Rags', 'Сутінкове ганчір''я', 'Duskwoven Rags'),
  ('Nightwoven Rags', 'Нічне ганчір''я', 'Nightwoven Rags'),
  ('Skywoven Rags', 'Небесне ганчір''я', 'Skywoven Rags'),
  ('Sunwoven Rags', 'Сонячне ганчір''я', 'Sunwoven Rags'),
  ('Heartwoven Rags', 'Серцеве ганчір''я', 'Heartwoven Rags'),
  ('Kingswoven Rags', 'Королівське ганчір''я', 'Kingswoven Rags'),
  ('Vaelwoven Rags', 'Ваельське ганчір''я', 'Vaelwoven Rags'),
  ('Tidewoven Rags', 'Припливне ганчір''я', 'Tidewoven Rags'),
  ('Gloomwoven Rags', 'Морочне ганчір''я', 'Gloomwoven Rags'),
  ('Worldwoven Rags', 'Світове ганчір''я', 'Worldwoven Rags'),
  ('Homespun Cloth', 'Домоткана тканина', 'Homespun Cloth'),
  ('Linen Cloth', 'Лляна тканина', 'Linen Cloth'),
  ('Woolen Cloth', 'Вовняна тканина', 'Woolen Cloth'),
  ('Silk Cloth', 'Шовкова тканина', 'Silk Cloth'),
  ('Moonweave Cloth', 'Місячна тканина', 'Moonweave Cloth'),
  ('Starlit Cloth', 'Зоряна тканина', 'Starlit Cloth'),
  ('Thronewoven Cloth', 'Тронна тканина', 'Thronewoven Cloth'),
  ('Rimewoven Cloth', 'Паморозева тканина', 'Rimewoven Cloth'),
  ('Duskwoven Cloth', 'Сутінкова тканина', 'Duskwoven Cloth'),
  ('Nightwoven Cloth', 'Нічна тканина', 'Nightwoven Cloth'),
  ('Skywoven Cloth', 'Небесна тканина', 'Skywoven Cloth'),
  ('Sunwoven Cloth', 'Сонячна тканина', 'Sunwoven Cloth'),
  ('Heartwoven Cloth', 'Серцева тканина', 'Heartwoven Cloth'),
  ('Kingswoven Cloth', 'Королівська тканина', 'Kingswoven Cloth'),
  ('Vaelwoven Cloth', 'Ваельська тканина', 'Vaelwoven Cloth'),
  ('Tidewoven Cloth', 'Припливна тканина', 'Tidewoven Cloth'),
  ('Gloomwoven Cloth', 'Морочна тканина', 'Gloomwoven Cloth'),
  ('Worldwoven Cloth', 'Світова тканина', 'Worldwoven Cloth')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.37.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
