-- v0.36.4 "Honest pay" (Arsen, 2026-12-23: "it's become practically impossible to make any profit", "fightings must not give a much money but just farming on that, it may be a good
-- farm by quests and for farm the materials to sell or craftings").
-- Gathering pays like fighting, refining and crafting earn more than they cost, monsters leave materials instead of coins, quests pay the gold. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. What a material is worth
-- ---------------------------------------------------------------------------------------------------------------
-- 0272 set an hour of gathering at 60% of an hour of fights, and below level 15 a smith lost money on every ingot, as before. Now, sold to the Junk Dealer:
--   raw      an hour of wood, herbs or fish is about 85% of an hour of fights, an hour of mining with its gems about 115%
--   gem      three times its ore (it comes with about one find in five), a cut gem 7.5 times (two gems and the work)
--   refined  3.9 times raw: three raw and the fee cost 3.25, so refining always pays a fifth on top
--   essence  1.2 times raw
-- Farm goods, cargo, charter relics, Oath materials, the golden fish and free water keep their price.
create or replace function public.material_worth(p_kind text, p_tier integer) returns integer language sql immutable set search_path to 'public' as $$
  select case
    when p_kind in ('ore', 'wood', 'herb', 'hide', 'catch') then r
    when p_kind = 'gem' then 3 * r
    when p_kind = 'cutgem' then round(7.5 * r)::int
    when p_kind in ('ingot', 'plank', 'leather') then round(3.9 * r)::int
    when p_kind = 'essence' then round(1.2 * r)::int
    when p_kind = 'food' then (array[1, 3, 5, 7, 8, 9, 10, 11, 13, 14])[t] end
  from (select t, (array[4, 13, 22, 27, 30, 32, 34, 39, 44, 49])[t] r from (select least(10, greatest(1, coalesce(p_tier, 1))) t) x) q
$$;
revoke all on function public.material_worth(text, integer) from public, anon, authenticated;

update public.resources r set value = w.v
  from (select x.id, public.material_worth(case when g.source = 'fishing' then 'catch' else x.kind end, x.tier) v
          from public.resources x left join public.ingredients g on g.id = x.id
         where x.kind in ('ore', 'wood', 'herb', 'hide', 'gem', 'ingot', 'plank', 'leather', 'cutgem', 'essence')
            or (x.kind = 'food' and g.id is not null and x.value > 0)) w
 where w.id = r.id and r.value is distinct from w.v;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. The workshop: a piece costs materials, not gold
-- ---------------------------------------------------------------------------------------------------------------
-- A Starsilver sword took four bars and planks at every tier and 1,688 gold; a Heartstone one the same four and 13,328. The fee is now a tenth of the materials, and it is the
-- materials that grow with the tier.
alter table public.recipes add column if not exists pattern jsonb;            -- what the pattern asked for before: {in, gold}. recipes_price() works from it.
alter table public.item_templates add column if not exists made_value integer not null default 0;   -- what the Junk Dealer pays for a usual piece a hero made
update public.recipes set pattern = jsonb_build_object('in', inputs, 'gold', gold) where pattern is null;

/** How many bars, planks or hides a sword of the tier takes. */
create or replace function public.tier_bulk(p_tier integer) returns integer language sql immutable as $$
  select (array[2, 3, 3, 3, 4, 5, 6, 8, 10, 13])[least(10, greatest(1, coalesce(p_tier, 1)))]
$$;

create or replace function public.recipes_price() returns void language plpgsql set search_path to 'public' as $$
declare r record; shape jsonb; inp jsonb; bar int; base numeric; want numeric; m numeric; fee int; big boolean; q numeric;
begin
  for r in
    select x.id, x.kind, x.out_kind, x.out_id, x.out_qty, x.tier, x.pattern, t.slot, t.value,
           (select min(s.price) from public.shop_stock s where s.item_id = x.out_id) shop, c.price
      from public.recipes x
      left join public.item_templates t on t.id = x.out_id and x.out_kind = 'item'
      left join public.consumables c on c.id = x.out_id and x.out_kind = 'consumable'
  loop
    shape := r.pattern -> 'in'; bar := public.material_worth('plank', r.tier);
    if r.kind = 'medicine' then   -- a cut gem or a sheet of leather is far too dear for a bottle
      shape := (select jsonb_object_agg(replace(replace(k, 'cutgem_', 'gem_'), 'leather_', 'hide_'), v::int) from jsonb_each_text(shape) e(k, v));
    end if;
    base := (select sum(y.value * e.v::int) from jsonb_each_text(shape) e(k, v) join public.resources y on y.id = e.k);
    want := base;
    if r.kind in ('weapon', 'armor', 'tool') then
      -- Heavier patterns take more, but not twice as much for the same slot.
      big := r.kind <> 'armor' or r.slot in ('chest', 'shield');
      want := greatest(bar, bar * public.tier_bulk(r.tier) * case when big then 1 else 0.45 end * power(base / (4.0 * bar), 0.6));
    elsif r.kind = 'ammo' then
      want := 0.55 * coalesce(r.shop, r.value * 3);
      if want < 2 * bar then   -- a bundle too cheap for bars and planks is made of ore and logs
        shape := (select jsonb_object_agg(replace(replace(k, 'ingot_', 'ore_'), 'plank_', 'wood_'), v::int) from jsonb_each_text(shape) e(k, v));
        base := (select sum(y.value * e.v::int) from jsonb_each_text(shape) e(k, v) join public.resources y on y.id = e.k);
      end if;
    elsif r.kind = 'medicine' then
      want := least(base, 0.6 * r.price * r.out_qty);
    end if;
    inp := (select jsonb_object_agg(k, greatest(1, round(v::int * want / base))::int) from jsonb_each_text(shape) e(k, v));
    m := (select sum(y.value * e.v::int) from jsonb_each_text(inp) e(k, v) join public.resources y on y.id = e.k);
    fee := ceil(0.1 * m);
    if r.kind = 'material' then
      fee := greatest(1, floor(0.25 * public.material_worth('ore', r.tier)));
      if r.id like 'r\_essence\_down\_%' then   -- one into two of the tier below: the fee keeps that from being a gold mine
        q := (select value from public.resources where id = r.out_id) * r.out_qty;
        fee := greatest(1, ceil(1.05 * q - m));
      end if;
    elsif r.kind = 'medicine' then
      fee := greatest(ceil(0.1 * m), least((r.pattern ->> 'gold')::numeric, floor(0.7 * r.price * r.out_qty - m)));
    end if;
    update public.recipes x set inputs = inp, gold = fee where x.id = r.id and (x.inputs is distinct from inp or x.gold is distinct from fee);
    if r.out_kind = 'item' and r.kind <> 'ammo' then
      update public.item_templates t set made_value = round(m / 0.78)::int where t.id = r.out_id and t.made_value is distinct from round(m / 0.78)::int;
    end if;
  end loop;
end $$;
revoke all on function public.recipes_price() from public, anon, authenticated;
select public.recipes_price();

-- What the Junk Dealer pays: the full price for a piece a hero made, half for one that was found or bought. Repairs, upgrades and shop prices do not follow it.
create or replace function public.junk_pay(i public.inventory, t public.item_templates) returns integer language sql immutable as $$
  select greatest(1, round(case
    when i.maker is not null and t.made_value > 0 then
      t.made_value * i.quality_mult
        * (1 + 0.25 * (select count(*) from jsonb_object_keys(i.bonus) k where i.temper_bonus is null or i.temper_bonus -> k is distinct from i.bonus -> k))
        * case when i.rarity = 'trash' and t.rarity <> 'trash' then 0.5
               else power(1.5, greatest(0, public.rarity_rank(coalesce(i.rarity, t.rarity)) - public.rarity_rank(t.rarity))) end
        * case when i.enchanted then 3 else 1 end
    when t.slot in ('mount', 'tome', 'arrows') then public.inv_value(i, t)
    else public.inv_value(i, t) * 0.5 end))::int
$$;
revoke all on function public.junk_pay(public.inventory, public.item_templates) from public, anon, authenticated;
select pg_temp.patch('public.sell_item_v0206(bigint)', 'public.inv_value(i, t)', 'public.junk_pay(i, t)');
select pg_temp.patch('public.sell_items_v0206(bigint[])', 'public.inv_value(i, t)', 'public.junk_pay(i, t)');
select pg_temp.patch('public.junk_sell_bulk_v0206(bigint[],jsonb,jsonb)', 'public.inv_value(i, t)', 'public.junk_pay(i, t)');
select pg_temp.patch(p.oid::regprocedure, '''value'', public.inv_value(i, t)', '''value'', public.junk_pay(i, t)')
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('auction_entry', 'trade_item_json', 'admin_hero', 'get_my_state_core');

-- What a piece comes apart into grows with what it takes to make one: about a third to a half of it, so making and dismantling is never free practice. A piece too small for a whole bar
-- gives two raw units.
select pg_temp.patch('public.dismantle_yield(public.inventory,public.item_templates)', 'n int; mat text;', 'n int; x numeric; mat text;');
select pg_temp.patch('public.dismantle_yield(public.inventory,public.item_templates)',
  E'  if t.slot = ''weapon'' then\n    if t.wtype in (''bow''',
  E'  x := (n - big::int * 0.5) * case when t.slot in (''belt'', ''backpack'', ''ring'', ''necklace'', ''artifact'') then least(5, public.tier_bulk(tier)) else public.tier_bulk(tier) end / 3.0\n       * case when t.slot = ''legs'' then 0.33 when t.slot in (''head'', ''shoulders'', ''hands'', ''feet'') then 0.45 else 1 end;   /* v0364 */\n  n := greatest(1, round(x));\n  if t.slot = ''weapon'' then\n    if t.wtype in (''bow''');
select pg_temp.patch('public.dismantle_yield(public.inventory,public.item_templates)', E'  if mat2 is not null then',
  E'  if x < 0.75 and mat in (''ingot'', ''plank'', ''leather'') then mat := case mat when ''ingot'' then ''ore'' when ''plank'' then ''wood'' else ''hide'' end; n := 2; mat2 := null; end if;   /* v0364 */\n  if mat2 is not null and n > 1 then');

-- The cheapest shop pieces must still cost more than the materials they come apart into.
update public.shop_stock s set price = w.p
  from (select st.npc, st.item_id, ceil(1.2 * sum(res.value * q.value::int))::int p
          from public.shop_stock st join public.item_templates t on t.id = st.item_id
          cross join lateral jsonb_each_text(public.dismantle_yield(null::public.inventory, t)) q
          join public.resources res on res.id = q.key
         group by st.npc, st.item_id) w
 where w.npc = s.npc and w.item_id = s.item_id and s.price < w.p;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Monsters: few coins, more materials
-- ---------------------------------------------------------------------------------------------------------------
/** The coins of one ordinary monster (it was three times the level and as much again by luck). */
create or replace function public.kill_coins(p_level integer) returns numeric language sql volatile as $$
  select p_level + 1 + floor(public.rnd() * (p_level + 3))
$$;
/** How many hides one skinned beast gives. */
create or replace function public.spoil_units(p_tier integer, p_kind text) returns numeric language sql immutable as $$
  select least(4, 1.6 + 0.4 * p_tier) * case p_kind when 'boss' then 5 when 'aggressive' then 2 else 1 end
$$;
revoke all on function public.kill_coins(integer) from public, anon, authenticated;
/** How many gems an elemental monster leaves, when it leaves one. */
create or replace function public.spoil_gems(p_kind text) returns integer language sql immutable as $$
  select case p_kind when 'boss' then 4 when 'aggressive' then 2 else 1 end
$$;
revoke all on function public.spoil_units(integer, text) from public, anon, authenticated;
revoke all on function public.spoil_gems(text) from public, anon, authenticated;

select pg_temp.patch('public.battle_conclude(public.battles)',
  '(b.monster_level * 3 + floor(public.rnd() * (b.monster_level * 3 + 4)))', 'public.kill_coins(b.monster_level) /* v0364 */');
select pg_temp.patch(p.oid::regprocedure,
  '((x.f -> ''g'' ->> 0)::int * 3 + floor(public.rnd() * ((x.f -> ''g'' ->> 0)::int * 3 + 4)))', 'public.kill_coins((x.f -> ''g'' ->> 0)::int) /* v0364 */')
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'auto_ff';
select pg_temp.patch('public.m_member_pay(integer,text,numeric)', '(p_level * 4.5 + 2)', '(p_level * 1.5 + 2)');

-- Hides and gems: as often as before, but two to four hides from a beast, and more from ambushers and bosses. Essence of the higher tiers: two from a magical monster.
select pg_temp.patch('public.battle_material_drop()', 'declare rid text; tier int; sk int; pr text;', 'declare rid text; tier int; sk int; pr text; got int := 0;');
select pg_temp.patch('public.battle_material_drop()',
  'if rid is not null and public.res_add(new.character_id, rid, 1) > 0 then',
  E'if rid is not null then   /* v0364 */\n    got := public.res_add(new.character_id, rid, case when rid like ''hide_%'' then floor(public.spoil_units(tier, new.kind) + public.rnd())::int else public.spoil_gems(new.kind) end);\n  end if;\n  if got > 0 then');
select pg_temp.patch('public.battle_material_drop()', 'format(''You take %s from the %s.'', (select name', 'format(''You gather %s %s from the %s.'', got, (select name');
select pg_temp.patch('public.battle_essence_drop()', 'when ''aggressive'' then 2 else 1 end;', 'when ''aggressive'' then 2 else 1 end * case when tier >= 6 then 2 else 1 end;   /* v0364 */');
select pg_temp.patch('public.auto_ff_wins(uuid,bigint,text,integer,numeric)',
  E'got := public.res_add(cid, ''hide_'' || mt, n1);\n      if got > 0 then perform public.prof_gain(cid, ''skinning'', 2 * mt * got); end if;',
  E'got := public.res_add(cid, ''hide_'' || mt, floor(n1 * public.spoil_units(mt, m.kind) + public.rnd())::int);   /* v0364 */\n      if got > 0 then perform public.prof_gain(cid, ''skinning'', 2 * mt * n1); end if;');
select pg_temp.patch('public.auto_ff_wins(uuid,bigint,text,integer,numeric)',
  'res_add(cid, ''gem_'' || mt, n1)', 'res_add(cid, ''gem_'' || mt, n1 * public.spoil_gems(m.kind))');
select pg_temp.patch('public.auto_ff_wins(uuid,bigint,text,integer,numeric)',
  'when ''aggressive'' then 2 else 1 end;', 'when ''aggressive'' then 2 else 1 end * case when mt >= 6 then 2 else 1 end;   /* v0364 */');

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Quests: this is where the gold is
-- ---------------------------------------------------------------------------------------------------------------
-- Every quest, bounty and task of the Court pays two thirds more.
create or replace function public.quest_gold(p_kind text, p_need integer, p_level integer, p_boss boolean) returns integer language sql immutable as $$
  select greatest(5, round(case when p_boss then public.fight_income(p_level) * 25 else p_need * public.fight_income(p_level) end))::int
$$;
do $$
begin
  if exists (select 1 from public.combat_tune where key = 'quest_pay') then return; end if;
  insert into public.combat_tune (key, val, note) values ('quest_pay', 1.6667, 'v0364: the gold of every quest was raised by this once');
  update public.quests set reward_gold = round(reward_gold * 5 / 3.0) where reward_gold > 0;
end $$;
select pg_temp.patch('public.court_reward(public.court_tasks,integer)', 'round(public.fight_income(p_level) * t.weight)', 'round(public.fight_income(p_level) * t.weight * 5 / 3)');

-- ---- Ukrainian (written by scripts/l10n0273/gen.mjs) ----
-- Interface, patch notes and journal lines (165)
with t(k, uk, src) as (values
  ('piece|pieces', 'штука|штуки|штук', 'piece|pieces'),
  ('Materials at the Junk Dealer''s prices, with the fee: {0} gold. He pays about {1} for a usual one, and more when it comes out better or rarer. Other heroes may pay more at the auction house.{2}', 'Матеріали за цінами Лахмітника разом із платою: {0} золота. За звичайну річ він дає близько {1}, а за кращу чи рідкіснішу більше. Інші герої на аукціоні можуть заплатити ще краще.{2}', 'Materials at the Junk Dealer''s prices, with the fee: {0} gold. He pays about {1} for a usual one, and more when it comes out better or rarer. Other heroes may pay more at the auction house.{2}'),
  (' He pays nothing extra for a temper.', ' За гарт він не доплачує.', ' He pays nothing extra for a temper.'),
  ('worth {0}, sells for', 'вартує {0}, продається за', 'worth {0}, sells for'),
  ('Without a temper: as plain as a piece from a shop.', 'Без гарту: проста річ, як із крамниці.', 'Without a temper: as plain as a piece from a shop.'),
  ('What do you make?', 'Що робитимете?', 'What do you make?'),
  ('Close ▴', 'Закрити ▴', 'Close ▴'),
  ('Something else ▾', 'Щось інше ▾', 'Something else ▾'),
  ('Pattern', 'Креслення', 'Pattern'),
  ('how strong it is: the tier', 'наскільки міцна річ: ранг', 'how strong it is: the tier'),
  ('Temper', 'Гарт', 'Temper'),
  ('what it is like', 'яка вона на вдачу', 'what it is like'),
  ('Every {0} has a nature of its own, and any tier works with any body: old materials stay useful. What it gives grows with the tier of the piece.', 'Кожен матеріал ({0}) має власну вдачу, і будь-який ранг пасує до будь-якої основи: старі матеріали лишаються корисними. Що дає гарт, зростає з рангом речі.', 'Every {0} has a nature of its own, and any tier works with any body: old materials stay useful. What it gives grows with the tier of the piece.'),
  ('A big piece (weapon, shield, chest, legs) takes 2 units for every tier of its body, a small one takes 1. Only pieces that come out use the temper. To work a material you need the skill its tier asks for.', 'Велика річ (зброя, щит, нагрудник, поножі) бере 2 одиниці за кожен ранг основи, мала — 1. Гарт витрачають лише речі, що вдалися. Щоб працювати з матеріалом, треба мати навичку, якої вимагає його ранг.', 'A big piece (weapon, shield, chest, legs) takes 2 units for every tier of its body, a small one takes 1. Only pieces that come out use the temper. To work a material you need the skill its tier asks for.'),
  ('A finished piece can get a temper later, or another one: open "Temper" above.', 'Готовій речі можна дати гарт і пізніше або замінити його: відкрийте «Гарт» угорі.', 'A finished piece can get a temper later, or another one: open "Temper" above.'),
  ('Robes take no temper yet.', 'Мантії поки не гартуються.', 'Robes take no temper yet.'),
  ('It takes', 'Потрібно', 'It takes'),
  ('To temper with {0} you need {1} {2} (you have {3})', 'Щоб загартувати річ матеріалом «{0}», треба {1} {2} (у вас {3})', 'To temper with {0} you need {1} {2} (you have {3})'),
  ('enough for {0}', 'вистачить на {0}', 'enough for {0}'),
  ('{0} {1} for a sure hand, you have {2}. Below it most pieces fail.', '{0} {1} для певної руки, у вас {2}. Нижче більшість речей не вдається.', '{0} {1} for a sure hand, you have {2}. Below it most pieces fail.'),
  ('No temper', 'Без гарту', 'No temper'),
  ('A plain piece. It can be tempered later.', 'Проста річ. Загартувати можна й пізніше.', 'A plain piece. It can be tempered later.'),
  ('<strong>Make things.</strong> The workshops and the Herb Garden turn ore, logs, herbs and hides into ingots, planks, brews, weapons and armor. The benches ask only a small fee, and what you make sells for more than it cost.', '<strong>Робіть речі.</strong> Майстерні й Травник перетворюють руду, колоди, трави та шкури на зливки, дошки, зілля, зброю й броню. Верстати беруть лише невелику плату, а зроблене продається дорожче, ніж коштувало.', '<strong>Make things.</strong> The workshops and the Herb Garden turn ore, logs, herbs and hides into ingots, planks, brews, weapons and armor. The benches ask only a small fee, and what you make sells for more than it cost.'),
  ('<strong>Gold for a win</strong> is a handful of coins, between 1 and 2 gold per monster level (level + 1, plus a random 0 to level + 2), times the same kind multiplier, times the level gap, times gold bonuses. In a party every winner gets full XP and 75% of the gold. What a monster is really worth is what it leaves: hides, gems, essence and gear. Tap its name to see all of it.', '<strong>Золото за перемогу</strong> — це жменя монет, 1–2 золота за рівень монстра (рівень + 1 плюс випадкові 0–(рівень + 2)), помножена на той самий множник виду, на різницю рівнів і на бонуси до золота. У загоні кожен переможець отримує повний досвід і 75% золота. Справжня ціна монстра в тому, що він лишає: шкури, самоцвіти, есенція та спорядження. Торкніться його назви, щоб побачити все.', '<strong>Gold for a win</strong> is a handful of coins, between 1 and 2 gold per monster level (level + 1, plus a random 0 to level + 2), times the same kind multiplier, times the level gap, times gold bonuses. In a party every winner gets full XP and 75% of the gold. What a monster is really worth is what it leaves: hides, gems, essence and gear. Tap its name to see all of it.'),
  ('Quests and bounties pay the most. After them come gathering, refining and crafting to sell, at the Junk Dealer or at the auction house. Fights bring XP and materials, but few coins. There are also trade posts, the Briar King and a guild''s lands.', 'Найбільше платять завдання й нагороди за голови. Далі йдуть збиральництво, обробка й ремесло на продаж, Лахмітнику чи на аукціоні. Бої дають досвід і матеріали, але мало монет. Є ще торгові пости, Терновий король і землі гільдії.', 'Quests and bounties pay the most. After them come gathering, refining and crafting to sell, at the Junk Dealer or at the auction house. Fights bring XP and materials, but few coins. There are also trade posts, the Briar King and a guild''s lands.'),
  ('<strong>Win</strong>: XP = (monster level x 12 + 6) x the monster''s own multiplier x your XP bonuses x the level gap rule. Gold = monster level + 1, plus a random 0 to (level + 2), x the monster''s own multiplier x your gold bonuses x the level gap rule. Bosses with two bars pay 50% more of both. Then loot is rolled: the place''s items and the monster''s own piece together, at most one item (see Gear, Where gear drops).', '<strong>Перемога</strong>: досвід = (рівень монстра x 12 + 6) x власний множник монстра x ваші бонуси до досвіду x правило різниці рівнів. Золото = рівень монстра + 1 плюс випадкові 0–(рівень + 2), x власний множник монстра x ваші бонуси до золота x правило різниці рівнів. Боси з двома смугами платять на 50% більше і того, й іншого. Потім кидається здобич: речі місця й власна річ монстра разом, не більше одного предмета (див. «Спорядження», «Де випадає спорядження»).', '<strong>Win</strong>: XP = (monster level x 12 + 6) x the monster''s own multiplier x your XP bonuses x the level gap rule. Gold = monster level + 1, plus a random 0 to (level + 2), x the monster''s own multiplier x your gold bonuses x the level gap rule. Bosses with two bars pay 50% more of both. Then loot is rolled: the place''s items and the monster''s own piece together, at most one item (see Gear, Where gear drops).'),
  ('<strong>Gathering</strong> follows the same measure. An hour of it at places of your level, sold to the Junk Dealer, brings about as much as an hour of fights (a mine a little more, because of its gems). Raw materials sell for 4 gold (Copper) to 49 (Heartstone).', '<strong>Збиральництво</strong> йде за тією самою міркою. Година роботи в місцях вашого рівня, якщо продати зібране Лахмітнику, приносить приблизно стільки ж, скільки година боїв (шахта трохи більше, бо в ній є самоцвіти). Сировина коштує від 4 золота (Мідь) до 49 (Серцекамінь).', '<strong>Gathering</strong> follows the same measure. An hour of it at places of your level, sold to the Junk Dealer, brings about as much as an hour of fights (a mine a little more, because of its gems). Raw materials sell for 4 gold (Copper) to 49 (Heartstone).'),
  ('<strong>Refining</strong> always pays: an ingot, a plank or a sheet of leather sells for a fifth more than its three raw units and the fee.', '<strong>Обробка</strong> вигідна завжди: зливок, дошка чи вироблена шкіра продається на п’яту частину дорожче, ніж три одиниці сировини разом із платою.', '<strong>Refining</strong> always pays: an ingot, a plank or a sheet of leather sells for a fifth more than its three raw units and the fee.'),
  ('<strong>Crafting</strong> pays most. The bench asks a tenth of what the materials are worth, and the Junk Dealer pays the <strong>full price</strong> for a piece a hero made: about 15% more than it cost for a usual one, and about 30% more on average, because some come out finer or rarer. Under every recipe you see what it costs and what it sells for (🪙). Other heroes, trade posts and the auction house often pay better still.', '<strong>Ремесло</strong> платить найкраще. Верстат бере десяту частину вартості матеріалів, а Лахмітник дає <strong>повну ціну</strong> за річ, яку зробив герой: приблизно на 15% більше, ніж коштувала звичайна, і в середньому на 30% більше, бо деякі виходять кращими чи рідкіснішими. Під кожним рецептом видно, скільки він коштує і за скільки продається (🪙). Інші герої, торгові пости й аукціон часто платять ще краще.', '<strong>Crafting</strong> pays most. The bench asks a tenth of what the materials are worth, and the Junk Dealer pays the <strong>full price</strong> for a piece a hero made: about 15% more than it cost for a usual one, and about 30% more on average, because some come out finer or rarer. Under every recipe you see what it costs and what it sells for (🪙). Other heroes, trade posts and the auction house often pay better still.'),
  ('<strong>Better metal, more metal:</strong> a heavy chest plate takes 2 ingots of Copper, 5 of Starsilver and 15 of Heartstone.', '<strong>Кращий метал, більше металу:</strong> важкий нагрудник бере 2 зливки рангу «Мідь», 5 рангу «Зоресрібло» і 15 рангу «Серцекамінь».', '<strong>Better metal, more metal:</strong> a heavy chest plate takes 2 ingots of Copper, 5 of Starsilver and 15 of Heartstone.'),
  ('<strong>Quests</strong> are where the gold is: the reward for a bounty is worth about as much as all the fights it asks for.', '<strong>Завдання</strong> — ось де золото: нагорода з дошки варта приблизно стільки ж, скільки всі бої, яких вона вимагає.', '<strong>Quests</strong> are where the gold is: the reward for a bounty is worth about as much as all the fights it asks for.'),
  ('◆ Temper: what a piece is like', '◆ Гарт: яка річ на вдачу', '◆ Temper: what a piece is like'),
  ('<strong>Two materials</strong>: the <strong>body</strong> of a piece says how strong it is, that is its tier. Its <strong>temper</strong> says what it is like: a second material with a nature of its own. Any tier works with any body, so Copper and Silver stay useful at level 60.', '<strong>Два матеріали</strong>: <strong>основа</strong> речі каже, наскільки вона міцна, тобто який у неї ранг. <strong>Гарт</strong> каже, яка вона на вдачу: це другий матеріал із власним характером. Будь-який ранг пасує до будь-якої основи, тож Мідь і Срібло корисні й на рівні 60.', '<strong>Two materials</strong>: the <strong>body</strong> of a piece says how strong it is, that is its tier. Its <strong>temper</strong> says what it is like: a second material with a nature of its own. Any tier works with any body, so Copper and Silver stay useful at level 60.'),
  ('<strong>What takes what</strong>: metal weapons, shields and heavy armor are tempered with metal; bows, crossbows, staves, wands, totems, quarterstaves, lutes, quills and decks of cards with wood; light and medium armor and grimoires with leather. Robes, jewelry and tools take no temper yet.', '<strong>Що чим гартують</strong>: металеву зброю, щити й важку броню — металом; луки, арбалети, посохи, палички, тотеми, бойові жердини, лютні, пера й колоди карт — деревиною; легку й середню броню та гримуари — шкірою. Мантії, прикраси та інструменти поки не гартуються.', '<strong>What takes what</strong>: metal weapons, shields and heavy armor are tempered with metal; bows, crossbows, staves, wands, totems, quarterstaves, lutes, quills and decks of cards with wood; light and medium armor and grimoires with leather. Robes, jewelry and tools take no temper yet.'),
  ('<strong>When</strong>: while the piece is made, in the forge window, or later in the <strong>Temper</strong> tab of the Melee, Ranged and Arcane Workshop. A piece from a shop or from a monster can be tempered too, and every one of the three benches takes every piece.', '<strong>Коли</strong>: поки річ робиться, у вікні кузні, або пізніше на вкладці <strong>«Гарт»</strong> у майстернях зброї ближнього бою, дальнього бою й чародійства. Гартувати можна й річ із крамниці чи з монстра, і кожен із трьох верстатів бере будь-яку річ.', '<strong>When</strong>: while the piece is made, in the forge window, or later in the <strong>Temper</strong> tab of the Melee, Ranged and Arcane Workshop. A piece from a shop or from a monster can be tempered too, and every one of the three benches takes every piece.'),
  ('<strong>Price</strong>: 2 units of the material for every tier of the piece for a weapon, a shield, chest or legs, 1 unit for the smaller pieces. While you craft it costs no extra gold and only pieces that come out use it. A finished piece also costs a fee: a tenth of what an equal amount of its own tier''s metal is worth.', '<strong>Ціна</strong>: 2 одиниці матеріалу за кожен ранг речі для зброї, щита, нагрудника чи поножів, 1 одиниця для менших речей. Під час виготовлення золота понад плату не треба, і матеріал витрачають лише речі, що вдалися. Гарт готової речі має ще й плату: десяту частину вартості такої самої кількості металу її рангу.', '<strong>Price</strong>: 2 units of the material for every tier of the piece for a weapon, a shield, chest or legs, 1 unit for the smaller pieces. While you craft it costs no extra gold and only pieces that come out use it. A finished piece also costs a fee: a tenth of what an equal amount of its own tier''s metal is worth.'),
  ('<strong>Skill</strong>: Smithing for metal, Woodworking for wood, Leatherworking for leather, at the level the material''s own tier asks for: 0, 5, 10, 20, 30, 40, 50, 60, 70, 80. It teaches a little of that trade.', '<strong>Навичка</strong>: Ковальство для металу, Деревообробка для деревини, Шкірництво для шкіри, того рівня, якого вимагає ранг самого матеріалу: 0, 5, 10, 20, 30, 40, 50, 60, 70, 80. Гартування трохи вчить цього ремесла.', '<strong>Skill</strong>: Smithing for metal, Woodworking for wood, Leatherworking for leather, at the level the material''s own tier asks for: 0, 5, 10, 20, 30, 40, 50, 60, 70, 80. It teaches a little of that trade.'),
  ('What a temper gives <strong>grows with the tier of the piece</strong>, not with its own. One-handed weapons get 60% of what two-handed ones do, small pieces of armor half of what chest and legs do.', 'Те, що дає гарт, <strong>зростає з рангом речі</strong>, а не з його власним. Одноручна зброя отримує 60% від дворучної, малі частини броні — половину від нагрудника й поножів.', 'What a temper gives <strong>grows with the tier of the piece</strong>, not with its own. One-handed weapons get 60% of what two-handed ones do, small pieces of armor half of what chest and legs do.'),
  ('A piece has one temper. A new one takes the place of the old. Dismantling gives half of the temper''s material back, and auto-dismantle never touches a tempered piece.', 'Річ має один гарт. Новий заступає старий. Розбирання повертає половину матеріалу гарту, а авторозбирання ніколи не чіпає загартованих речей.', 'A piece has one temper. A new one takes the place of the old. Dismantling gives half of the temper''s material back, and auto-dismantle never touches a tempered piece.'),
  ('Weapons and armor are made in the', 'Зброю й броню роблять у', 'Weapons and armor are made in the'),
  ('forge window', 'вікні кузні', 'forge window'),
  (': pick the piece, its body (the tier) and its temper, and see it before you make it. Everything else stands in a list with a Type and Tier filter.', ': оберіть річ, її основу (ранг) і гарт, і побачите її ще до роботи. Усе інше стоїть у списку з фільтрами за типом і рангом.', ': pick the piece, its body (the tier) and its temper, and see it before you make it. Everything else stands in a list with a Type and Tier filter.'),
  ('<strong>How much comes out</strong> grows with the tier: about a third of what it takes to make the piece. The smallest pieces of the low tiers give two raw units (ore, logs or hides) instead of an ingot, a plank or leather.', '<strong>Скільки виходить</strong>, залежить від рангу: близько третини того, що йде на виготовлення речі. Найменші речі низьких рангів дають дві одиниці сировини (руди, колод чи шкур) замість зливка, дошки чи виробленої шкіри.', '<strong>How much comes out</strong> grows with the tier: about a third of what it takes to make the piece. The smallest pieces of the low tiers give two raw units (ore, logs or hides) instead of an ingot, a plank or leather.'),
  ('<strong>Monsters</strong> leave materials too, of their level''s tier: beasts and brutes (physical, poison) hides, elemental and magic ones gems and essence. The higher the tier, the more hides at once: two at Copper, four from Emberite on; twice as many from an ambusher and five times from a boss.', '<strong>Монстри</strong> теж лишають матеріали рангу свого рівня: звірі й здоровила (фізична шкода, отрута) — шкури, стихійні й магічні — самоцвіти та есенцію. Що вищий ранг, то більше шкур за раз: дві на ранзі «Мідь», чотири від рангу «Жарит»; удвічі більше з монстра із засідки й уп’ятеро більше з боса.', '<strong>Monsters</strong> leave materials too, of their level''s tier: beasts and brutes (physical, poison) hides, elemental and magic ones gems and essence. The higher the tier, the more hides at once: two at Copper, four from Emberite on; twice as many from an ambusher and five times from a boss.'),
  ('<strong>Magical Essence</strong> (ten tiers, from Faint Mote to Heartstone Essence): every magical creature, one that deals ✦ arcane, 🔥 fire, ❄ frost, ⚡ lightning or ☾ shadow damage, always leaves essence of its tier: 1 from a normal one, 2 from an aggressive one, 5 from a boss, and twice that from Emberite on. Other creatures leave 1 now and then. Essence goes into your Resource Bag and raises <strong>Enchanting</strong>.', '<strong>Магічна есенція</strong> (десять рангів, від Тьмяної порошинки до Есенції серцекаменю): кожна магічна істота, тобто та, що завдає шкоди ✦ таємною магією, 🔥 вогнем, ❄ холодом, ⚡ блискавкою чи ☾ темрявою, завжди лишає есенцію свого рангу: 1 — звичайна, 2 — агресивна, 5 — бос, а від рангу «Жарит» удвічі більше. Інші істоти зрідка лишають 1. Есенція йде в Сумку ресурсів і підвищує <strong>Зачарування</strong>.', '<strong>Magical Essence</strong> (ten tiers, from Faint Mote to Heartstone Essence): every magical creature, one that deals ✦ arcane, 🔥 fire, ❄ frost, ⚡ lightning or ☾ shadow damage, always leaves essence of its tier: 1 from a normal one, 2 from an aggressive one, 5 from a boss, and twice that from Emberite on. Other creatures leave 1 now and then. Essence goes into your Resource Bag and raises <strong>Enchanting</strong>.'),
  ('<strong>What he pays</strong>: the full price for gear that a hero made, half of its value for gear that was found or bought, and his list price for materials.', '<strong>Скільки він платить</strong>: повну ціну за спорядження, яке зробив герой, половину вартості за знайдене чи куплене, і свою звичну ціну за матеріали.', '<strong>What he pays</strong>: the full price for gear that a hero made, half of its value for gear that was found or bought, and his list price for materials.'),
  ('Ore, logs and herbs are gathered. Hides come from monsters that deal physical or poison damage (35%, more with Skinning; two to four at once). Gems come from mines and from monsters that deal elemental or magical damage (25%; two from an ambusher, four from a boss). Essence comes from magical monsters (always, two from Emberite on) and now and then from the rest (15%).', 'Руду, колоди й трави збирають. Шкури лишають монстри, що завдають фізичної шкоди чи шкоди отрутою (35%, більше зі Зняттям шкур; від двох до чотирьох за раз). Самоцвіти дають шахти й монстри зі стихійною чи магічною шкодою (25%; два з монстра із засідки, чотири з боса). Есенцію лишають магічні монстри (завжди, дві від рангу «Жарит») та зрідка решта (15%).', 'Ore, logs and herbs are gathered. Hides come from monsters that deal physical or poison damage (35%, more with Skinning; two to four at once). Gems come from mines and from monsters that deal elemental or magical damage (25%; two from an ambusher, four from a boss). Essence comes from magical monsters (always, two from Emberite on) and now and then from the rest (15%).'),
  ('The Junk Dealer pays about {0}{1} gold for a {2} one of normal make (a usual one: {3}). The make (crude to masterwork) still moves the numbers by −15% to +30%.', 'Лахмітник дає близько {0}{1} золота за річ рідкісності «{2}» звичайної роботи (за звичну: {3}). Робота (від грубої до майстерної) ще змінює числа від −15% до +30%.', 'The Junk Dealer pays about {0}{1} gold for a {2} one of normal make (a usual one: {3}). The make (crude to masterwork) still moves the numbers by −15% to +30%.'),
  ('The Junk Dealer pays {0} gold.{1}', 'Лахмітник дає {0} золота.{1}', 'The Junk Dealer pays {0} gold.{1}'),
  ('The Junk Dealer pays about {0} gold for one that a hero made, and {1} for one from a shop or a monster.{2}', 'Лахмітник дає близько {0} золота за річ, яку зробив герой, і {1} за річ із крамниці чи з монстра.{2}', 'The Junk Dealer pays about {0} gold for one that a hero made, and {1} for one from a shop or a monster.{2}'),
  ('The Junk Dealer pays {0} gold for a plain one.{1}', 'Лахмітник дає {0} золота за просту.{1}', 'The Junk Dealer pays {0} gold for a plain one.{1}'),
  ('material', 'матеріал', 'material'),
  ('You have nothing that takes a temper. Weapons, shields and armor do; robes, jewelry and tools do not.', 'У вас немає нічого, що можна загартувати. Зброя, щити й броня гартуються, а мантії, прикраси та інструменти ні.', 'You have nothing that takes a temper. Weapons, shields and armor do; robes, jewelry and tools do not.'),
  ('Worn ({0})', 'Вдягнене ({0})', 'Worn ({0})'),
  ('In the bag ({0})', 'У сумці ({0})', 'In the bag ({0})'),
  ('no temper', 'без гарту', 'no temper'),
  ('Temper it with {0}', 'Чим гартувати: {0}', 'Temper it with {0}'),
  ('{0} units of the material you pick', 'Одиниць обраного матеріалу: {0}', '{0} units of the material you pick'),
  ('{0} {1} (you: {2})', '{0} {1} (у вас: {2})', '{0} {1} (you: {2})'),
  ('The old temper goes; its material does not come back.', 'Старий гарт зникне, і його матеріал не повернеться.', 'The old temper goes; its material does not come back.'),
  ('its temper now', 'її гарт зараз', 'its temper now'),
  ('{0}: {1}.', '{0}: {1}.', '{0}: {1}.'),
  ('Give it the {0}', 'Дати речі: {0}', 'Give it the {0}'),
  ('Pick a temper', 'Оберіть гарт', 'Pick a temper'),
  ('What a two-handed weapon, a chest or a shield of the last tier gets. A Copper piece gets about 40% of it.', 'Стільки отримує дворучна зброя, нагрудник чи щит останнього рангу. Мідна річ отримує близько 40% від цього.', 'What a two-handed weapon, a chest or a shield of the last tier gets. A Copper piece gets about 40% of it.'),
  ('Nature', 'Вдача', 'Nature'),
  ('on a shield:', 'на щиті:', 'on a shield:'),
  ('Metals', 'Метали', 'Metals'),
  ('Armor and shield', 'Броня і щит', 'Armor and shield'),
  ('Woods', 'Деревина', 'Woods'),
  ('Leathers', 'Шкіри', 'Leathers'),
  ('The Junk Dealer pays about {0} gold for one that a hero made, and {1} for one from a shop or a monster. Rarity and quality change it. Or list it at the auction house.', 'Лахмітник дає близько {0} золота за річ, яку зробив герой, і {1} за річ із крамниці чи з монстра. Рідкісність і якість змінюють ціну. Або виставте її на аукціон.', 'The Junk Dealer pays about {0} gold for one that a hero made, and {1} for one from a shop or a monster. Rarity and quality change it. Or list it at the auction house.'),
  ('The Junk Dealer pays about {0} gold for a plain one (rarity and quality change it). Or list it at the auction house.', 'Лахмітник дає близько {0} золота за просту річ (рідкісність і якість змінюють ціну). Або виставте її на аукціон.', 'The Junk Dealer pays about {0} gold for a plain one (rarity and quality change it). Or list it at the auction house.'),
  ('Temper and Honest Pay', 'Гарт і чесна плата', 'Temper and Honest Pay'),
  ('Work pays. An ingot, a plank, a sheet of leather or a cut gem sells for a fifth more than its raw materials and the fee, and a weapon, a piece of armor or a ring that you made sells for about 30% more than it cost. Before, most of them were made at a loss.', 'Робота окупається. Зливок, дошка, вироблена шкіра чи огранений самоцвіт продається на п’яту частину дорожче, ніж сировина разом із платою, а зроблена вами зброя, броня чи перстень — приблизно на 30% дорожче, ніж коштували. Раніше більшість із них робили собі на збиток.', 'Work pays. An ingot, a plank, a sheet of leather or a cut gem sells for a fifth more than its raw materials and the fee, and a weapon, a piece of armor or a ring that you made sells for about 30% more than it cost. Before, most of them were made at a loss.'),
  ('The workshops ask a tenth of what the materials are worth instead of up to 13,328 gold. In return the better metals take more of themselves: a heavy chest plate is 2 ingots of Copper, 5 of Starsilver and 15 of Heartstone.', 'Майстерні беруть десяту частину вартості матеріалів замість сум аж до 13 328 золота. Натомість кращих металів іде більше: важкий нагрудник — це 2 зливки рангу «Мідь», 5 рангу «Зоресрібло» і 15 рангу «Серцекамінь».', 'The workshops ask a tenth of what the materials are worth instead of up to 13,328 gold. In return the better metals take more of themselves: a heavy chest plate is 2 ingots of Copper, 5 of Starsilver and 15 of Heartstone.'),
  ('Raw materials sell for more: 4 gold for Copper, 30 for Starsilver, 49 for Heartstone. An hour of gathering now brings about as much as an hour of fights.', 'Сировина продається дорожче: 4 золота за Мідь, 30 за Зоресрібло, 49 за Серцекамінь. Година збирання тепер приносить приблизно стільки ж, скільки година боїв.', 'Raw materials sell for more: 4 gold for Copper, 30 for Starsilver, 49 for Heartstone. An hour of gathering now brings about as much as an hour of fights.'),
  ('Under every recipe you see what it costs and what it sells for.', 'Під кожним рецептом видно, скільки він коштує і за скільки продається.', 'Under every recipe you see what it costs and what it sells for.'),
  ('Monsters carry a third of the coins they did (half at level 1). They leave two to four hides at once instead of one, twice as many when they ambush you and five times as many when they are a boss. Magical ones leave two essences from Emberite on. A monster''s window now lists its materials.', 'Монстри носять утричі менше монет, ніж раніше (на рівні 1 — удвічі). Натомість вони лишають від двох до чотирьох шкур за раз замість однієї, удвічі більше, якщо напали із засідки, і вп’ятеро більше, якщо це бос. Магічні від рангу «Жарит» лишають дві есенції. Вікно монстра тепер показує його матеріали.', 'Monsters carry a third of the coins they did (half at level 1). They leave two to four hides at once instead of one, twice as many when they ambush you and five times as many when they are a boss. Magical ones leave two essences from Emberite on. A monster''s window now lists its materials.'),
  ('Every quest, every bounty and every task of the Royal Court pays two thirds more gold. That is the best way to earn it now.', 'Кожне завдання, кожна нагорода з дошки й кожне доручення Королівського двору платить на дві третини більше золота. Тепер це найкращий спосіб його заробити.', 'Every quest, every bounty and every task of the Royal Court pays two thirds more gold. That is the best way to earn it now.'),
  ('The Junk Dealer pays the full price for gear that a hero made, and half for gear that was found or bought.', 'Лахмітник дає повну ціну за спорядження, яке зробив герой, і половину за знайдене чи куплене.', 'The Junk Dealer pays the full price for gear that a hero made, and half for gear that was found or bought.'),
  ('Gear of the higher tiers comes apart into more material, about a third of what it takes to make. The smallest pieces of the low tiers give raw materials instead of a whole ingot.', 'Спорядження вищих рангів розбирається на більшу кількість матеріалу, близько третини того, що йде на його виготовлення. Найменші речі низьких рангів дають сировину замість цілого зливка.', 'Gear of the higher tiers comes apart into more material, about a third of what it takes to make. The smallest pieces of the low tiers give raw materials instead of a whole ingot.'),
  ('Weapons, shields, heavy, medium and light armor can now have a temper: a second material that says what the piece is like. The body still says how strong it is.', 'Зброя, щити, важка, середня й легка броня тепер можуть мати гарт: другий матеріал, який каже, яка річ на вдачу. Основа, як і раніше, каже, наскільки вона міцна.', 'Weapons, shields, heavy, medium and light armor can now have a temper: a second material that says what the piece is like. The body still says how strong it is.'),
  ('Thirty natures, one for every metal, wood and leather. Copper is lively and strikes faster, Silver is pure and burns undead and spirits, Blackiron is heavy and cracks Poise, Starsilver finds the weak spot, Thornheart bites back, Heartstone grows with you.', 'Тридцять характерів, по одному на кожен метал, деревину й шкіру. Мідь жвава і б’є швидше, Срібло чисте і палить нежить та духів, Чорнозалізо важке і ламає стійку, Зоресрібло знаходить слабке місце, Тернове серце коле у відповідь, Серцекамінь росте разом із вами.', 'Thirty natures, one for every metal, wood and leather. Copper is lively and strikes faster, Silver is pure and burns undead and spirits, Blackiron is heavy and cracks Poise, Starsilver finds the weak spot, Thornheart bites back, Heartstone grows with you.'),
  ('Any tier works with any body, so old materials stay useful for good. What a temper gives grows with the tier of the piece.', 'Будь-який ранг пасує до будь-якої основи, тож старі матеріали лишаються корисними назавжди. Те, що дає гарт, зростає з рангом речі.', 'Any tier works with any body, so old materials stay useful for good. What a temper gives grows with the tier of the piece.'),
  ('A new window for making weapons and armor: pick the piece, the body and the temper, and see it on the anvil in its two colors before you make it. All 28 kinds of weapons and every piece of armor have a drawing.', 'Нове вікно для виготовлення зброї та броні: оберіть річ, основу й гарт і побачите її на ковадлі у двох її кольорах ще до роботи. Усі 28 видів зброї й кожна частина броні мають малюнок.', 'A new window for making weapons and armor: pick the piece, the body and the temper, and see it on the anvil in its two colors before you make it. All 28 kinds of weapons and every piece of armor have a drawing.'),
  ('The new Temper tab at the Melee, Ranged and Arcane Workshop tempers gear you already have, also from shops and monsters. A piece has one temper, and a new one takes the place of the old.', 'Нова вкладка «Гарт» у майстернях зброї ближнього бою, дальнього бою й чародійства гартує спорядження, яке у вас уже є, також із крамниць і з монстрів. Річ має один гарт, і новий заступає старий.', 'The new Temper tab at the Melee, Ranged and Arcane Workshop tempers gear you already have, also from shops and monsters. A piece has one temper, and a new one takes the place of the old.'),
  ('Item cards, the auction house and trades show the temper on a line of its own, and the name of a tempered piece says it: a Pure Iron Sword.', 'Картки предметів, аукціон і обмін показують гарт окремим рядком, і назва загартованої речі теж про нього каже.', 'Item cards, the auction house and trades show the temper on a line of its own, and the name of a tempered piece says it: a Pure Iron Sword.'),
  ('Auto-dismantle never touches a tempered piece. Taking one apart by hand gives half of the temper''s material back.', 'Авторозбирання ніколи не чіпає загартованих речей. Якщо розібрати таку вручну, повернеться половина матеріалу гарту.', 'Auto-dismantle never touches a tempered piece. Taking one apart by hand gives half of the temper''s material back.'),
  ('Robes take no temper yet. They wait for cloth.', 'Мантії поки не гартуються. Вони чекають на тканину.', 'Robes take no temper yet. They wait for cloth.'),
  ('The guide has a page about it, with all thirty natures.', 'У довіднику є сторінка про гарт з усіма тридцятьма характерами.', 'The guide has a page about it, with all thirty natures.'),
  ('Lively temper', 'Жвавий гарт', 'Lively temper'),
  ('Honest temper', 'Чесний гарт', 'Honest temper'),
  ('Pure temper', 'Чистий гарт', 'Pure temper'),
  ('Heavy temper', 'Важкий гарт', 'Heavy temper'),
  ('True temper', 'Точний гарт', 'True temper'),
  ('Angry temper', 'Гнівний гарт', 'Angry temper'),
  ('Barbed temper', 'Колючий гарт', 'Barbed temper'),
  ('Hungry temper', 'Голодний гарт', 'Hungry temper'),
  ('Swift temper', 'Стрімкий гарт', 'Swift temper'),
  ('Living temper', 'Живий гарт', 'Living temper'),
  ('Light temper', 'Легкий гарт', 'Light temper'),
  ('Stout temper', 'Дужий гарт', 'Stout temper'),
  ('Springy temper', 'Пружний гарт', 'Springy temper'),
  ('Patient temper', 'Терплячий гарт', 'Patient temper'),
  ('Stubborn temper', 'Упертий гарт', 'Stubborn temper'),
  ('Warm temper', 'Теплий гарт', 'Warm temper'),
  ('Wild temper', 'Дикий гарт', 'Wild temper'),
  ('Pale temper', 'Блідий гарт', 'Pale temper'),
  ('Deep temper', 'Глибокий гарт', 'Deep temper'),
  ('Kind temper', 'Добрий гарт', 'Kind temper'),
  ('Patched temper', 'Латаний гарт', 'Patched temper'),
  ('Nimble temper', 'Спритний гарт', 'Nimble temper'),
  ('Weathered temper', 'Бувалий гарт', 'Weathered temper'),
  ('Padded temper', 'М’який гарт', 'Padded temper'),
  ('Scaly temper', 'Лускатий гарт', 'Scaly temper'),
  ('Hot temper', 'Гарячий гарт', 'Hot temper'),
  ('Bristly temper', 'Щетинистий гарт', 'Bristly temper'),
  ('Sated temper', 'Ситий гарт', 'Sated temper'),
  ('Towering temper', 'Величний гарт', 'Towering temper'),
  ('Faithful temper', 'Вірний гарт', 'Faithful temper'),
  ('Birch', 'Береза', 'Birch'),
  ('Oak', 'Дуб', 'Oak'),
  ('Ash', 'Ясен', 'Ash'),
  ('Yew', 'Тис', 'Yew'),
  ('Ironwood', 'Залізне дерево', 'Ironwood'),
  ('Emberpine', 'Жарососна', 'Emberpine'),
  ('Elderthorn', 'Старотерн', 'Elderthorn'),
  ('Ghostbark', 'Примарна кора', 'Ghostbark'),
  ('Skyroot', 'Небесний корінь', 'Skyroot'),
  ('Heartwood', 'Серцевина', 'Heartwood'),
  ('Scrap Leather', 'Обрізки шкіри', 'Scrap Leather'),
  ('Light Leather', 'Легка шкіра', 'Light Leather'),
  ('Tough Leather', 'Цупка шкіра', 'Tough Leather'),
  ('Heavy Leather', 'Важка шкіра', 'Heavy Leather'),
  ('Scaled Leather', 'Луската шкіра', 'Scaled Leather'),
  ('Drake Leather', 'Шкіра дрейка', 'Drake Leather'),
  ('Thornbeast Leather', 'Шкіра тернозвіра', 'Thornbeast Leather'),
  ('Wyrm Leather', 'Шкіра змія', 'Wyrm Leather'),
  ('Titan Leather', 'Шкіра титана', 'Titan Leather'),
  ('Heartbeast Leather', 'Шкіра звіра-серця', 'Heartbeast Leather'),
  ('Attack that grows', 'Атака, що росте', 'Attack that grows'),
  ('+{0} attack for every ten levels you have', '+{0} до атаки за кожні десять ваших рівнів', '+{0} attack for every ten levels you have'),
  ('Armor (share)', 'Броня (частка)', 'Armor (share)'),
  ('Max mana (share)', 'Макс. мана (частка)', 'Max mana (share)'),
  ('Damage to undead', 'Шкода нежиті', 'Damage to undead'),
  ('Damage when hurt', 'Шкода, коли вас поранено', 'Damage when hurt'),
  ('Damage of the first blow', 'Шкода першого удару', 'Damage of the first blow'),
  ('Poise cracked by combos', 'Стійка, яку знімають комбо', 'Poise cracked by combos'),
  ('Physical res', 'Фіз. опір', 'Physical res'),
  ('+{0} physical resistance', '+{0} до фізичного опору', '+{0} physical resistance'),
  ('to undead and spirits', 'нежиті й духам', 'to undead and spirits'),
  ('every combo has a {0} chance to take 1 more Poise', 'кожне комбо має шанс {0} зняти ще 1 стійки', 'every combo has a {0} chance to take 1 more Poise'),
  ('Temper: {0}.', 'Гарт: {0}.', 'Temper: {0}.'),
  ('You temper {0} with {1}: {2}.', 'Ви гартуєте {0} матеріалом «{1}»: {2}.', 'You temper {0} with {1}: {2}.'),
  ('metal', 'метал', 'metal'),
  ('wood', 'дерево', 'wood'),
  ('leather', 'шкіра', 'leather'),
  ('Room to Breathe', 'Є де розвернутися', 'Room to Breathe'),
  ('The shared skill tree is drawn much wider. Circles and perks stand well apart, and the perks are as big as before. Only the drawing changed: the same perks, the same roads, the same costs, and every point you spent is where it was.', 'Спільне дерево навичок намальоване значно ширше. Кола й вузли стоять просторо, а самі вузли такі ж великі, як були. Змінився лише малюнок: ті самі вузли, ті самі шляхи, та сама ціна, і кожне витрачене очко на своєму місці.', 'The shared skill tree is drawn much wider. Circles and perks stand well apart, and the perks are as big as before. Only the drawing changed: the same perks, the same roads, the same costs, and every point you spent is where it was.'),
  ('Every name in the shared tree now looks for a free place beside its perk, so names no longer lie on top of each other.', 'Кожна назва у спільному дереві тепер шукає вільне місце біля свого вузла, тож назви більше не лежать одна на одній.', 'Every name in the shared tree now looks for a free place beside its perk, so names no longer lie on top of each other.'),
  ('From further away the perks are drawn a little larger. "Whole tree" leaves out the land you cannot see yet, so the rest is bigger.', 'Здалеку вузли намальовані трохи більшими. «Усе дерево» не показує земель, яких ви ще не бачите, тож решта більша.', 'From further away the perks are drawn a little larger. "Whole tree" leaves out the land you cannot see yet, so the rest is bigger.'),
  ('The four perks of the Wanderer''s Path stand a little further round the middle, where nothing covers them.', 'Чотири вузли Шляху Мандрівника трохи пересунулися навколо середини, туди, де їх ніщо не закриває.', 'The four perks of the Wanderer''s Path stand a little further round the middle, where nothing covers them.'),
  ('The tree of your subclass keeps its trunk and leaves when you look at the shared tree and come back. Until today only the perks came back.', 'Дерево вашого підкласу зберігає стовбур і листя, коли ви зазирнули до спільного дерева й повернулися. Досі поверталися лише вузли.', 'The tree of your subclass keeps its trunk and leaves when you look at the shared tree and come back. Until today only the perks came back.'),
  ('In other languages than English: after an update the game starts with the new words and keeps them on your device. Until today the Ukrainian words had grown too big to be saved, so new names stayed English.', 'Для інших мов, крім англійської: після оновлення гра починається з новими словами й зберігає їх на вашому пристрої. Досі українських слів було забагато, щоб їх зберегти, тож нові назви лишалися англійськими.', 'In other languages than English: after an update the game starts with the new words and keeps them on your device. Until today the Ukrainian words had grown too big to be saved, so new names stayed English.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.36.4 migration'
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
  ('e_temper_none', '{0}: гартувати не можна', '{0} takes no temper'),
  ('e_temper_other', '{0}: матеріалом «{1}» не гартується', '{0} cannot be tempered with {1}'),
  ('e_temper_same', '{0}: такий гарт уже є', '{0} has that temper already'),
  ('e_temper_skill', 'Щоб загартувати річ матеріалом «{0}», треба {1} {2} (у вас {3})', 'To temper with {0} you need {1} {2} (you have {3})')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.36.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
