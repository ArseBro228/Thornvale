-- v0.30.5: Royal Reputation beside gold, buy as much as you can afford, cooking anywhere, and water from many sources.
-- 1. get_my_state() carries 'reps' (Royal Reputation per kingdom) so the top bar can show it next to gold.
-- 2. trade_buy_max(res): buys as many as your gold, your Resource Bag and the post allow (prices climb as you buy).
-- 3. cook() works anywhere: every method and tier, in a city or in the wild. Only a fight or a journey stops you.
-- 4. Six new waters (River, Sea, Marsh, Glacier Melt, Rainwater, Snowmelt) besides Well Water, all free:
--    water_here() lists what you can draw where you stand, draw_water(res, qty) fills your Resource Bag.
--    City wells: Well Water in every city. Fishing spots: their own water. Rain or storm: Rainwater. Snow: Snowmelt.
-- Re-runnable.

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Royal Reputation in the hero's state
-- ---------------------------------------------------------------------------------------------------------------
do $$
begin
  if to_regprocedure('public.get_my_state_v0305()') is null then
    alter function public.get_my_state() rename to get_my_state_v0305;
  end if;
end $$;
create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare r json; cid uuid;
begin
  r := public.get_my_state_v0305();
  if r is null then return r; end if;
  cid := (public.my_character()).id;
  if cid is null then return r; end if;
  return (r::jsonb || jsonb_build_object('reps',
    coalesce((select jsonb_object_agg(side, rep) from public.character_reputation where character_id = cid), '{}'::jsonb)))::json;
end $$;
revoke all on function public.get_my_state_v0305() from public, anon, authenticated;
grant execute on function public.get_my_state() to anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Buy as many as you can afford at a trade post
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.trade_buy_max(p_res text) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; zid text; lo int := 0; hi int; mid int; q record; sp numeric;
begin
  zid := public.trade_here(true);
  select * into c from public.characters where id = (public.my_character()).id;
  if not exists (select 1 from public.trade_goods(zid) x where x.res = p_res) then
    raise exception 'This post does not deal in that' using detail = public.err_ev('e_trade_not_here', '[]'::jsonb);
  end if;
  hi := least(1000, greatest(0, public.res_cap(c.id) - public.res_used(c.id)));
  if hi <= 0 then raise exception 'Your Resource Bag is full' using detail = public.err_ev('e_resource_bag_full', '[]'::jsonb); end if;
  sp := public.trade_my_spread(c.id);
  -- the most you can pay for: the ask climbs with the amount, so search for it
  while lo < hi loop
    mid := (lo + hi + 1) / 2;
    select * into q from public.trade_quote(zid, p_res, mid, sp);
    if q.ask::bigint * mid <= c.gold then lo := mid; else hi := mid - 1; end if;
  end loop;
  if lo <= 0 then
    select * into q from public.trade_quote(zid, p_res, 1, sp);
    raise exception 'It costs % gold', q.ask using detail = public.err_ev('e_costs_gold', jsonb_build_array(q.ask));
  end if;
  return public.trade_buy(p_res, lo);
end $$;
revoke all on function public.trade_buy_max(text) from public, anon;
grant execute on function public.trade_buy_max(text) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Water
-- ---------------------------------------------------------------------------------------------------------------
do $$
declare cn text;
begin
  select conname into cn from pg_constraint where conrelid = 'public.ingredients'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%source%';
  if cn is not null then execute format('alter table public.ingredients drop constraint %I', cn); end if;
end $$;
alter table public.ingredients add constraint ingredients_source_check
  check (source in ('fishing', 'monster', 'herbs', 'forest', 'mine', 'farm', 'water'));

drop table if exists tv_water;
create temp table tv_water (id text, name text, tier int, family text, waters text[], virtues jsonb, tastes jsonb, hydrate int);
insert into tv_water values
  ('ing_river_water',   'River Water',   1, 'water', '{river,lake}', '{"vigor": 3, "swift": 1}',  '{}',                30),
  ('ing_sea_water',     'Sea Water',     1, 'water', '{sea}',        '{"stony": 3}',              '{"salty": 2}',      10),
  ('ing_marsh_water',   'Marsh Water',   1, 'water', '{marsh}',      '{"hearty": 3}',             '{"bitter": 2}',     20),
  ('ing_glacier_melt',  'Glacier Melt',  2, 'water', '{ice}',        '{"keen": 3, "vigor": 1.5}', '{}',                35),
  ('ing_rainwater',     'Rainwater',     2, 'water', '{rain,storm}', '{"bright": 3, "vigor": 1}', '{}',                35),
  ('ing_snowmelt',      'Snowmelt',      2, 'water', '{snow,blizzard}', '{"swift": 3, "keen": 1}', '{"sweet": 1}',     30);
insert into public.resources (id, name, kind, tier, value, sort)
select id, name, 'food', tier, 0, 290 + row_number() over (order by tier, id) from tv_water
on conflict (id) do update set name = excluded.name, tier = excluded.tier;
insert into public.ingredients (id, family, source, waters, virtues, tastes, nourish, hydrate, toxicity, spoil_hours)
select id, family, 'water', waters, virtues, tastes, 0, hydrate, 0, 999 from tv_water
on conflict (id) do update set family = excluded.family, source = excluded.source, waters = excluded.waters,
  virtues = excluded.virtues, tastes = excluded.tastes, hydrate = excluded.hydrate;
comment on column public.ingredients.waters is 'fishing: sea, fresh, marsh, ice. v0.30.5 water (source water): the spot water (river, lake, sea, marsh, ice) or weather (rain, storm, snow, blizzard) it is drawn from';

-- What you can draw where you stand: [{id, name, from}] with from = 'well' | 'spot' | 'weather'.
create or replace function public.water_here(cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare z public.zones; w text; out jsonb := '[]'::jsonb;
begin
  select z2.* into z from public.zones z2 join public.characters c on c.location = z2.id where c.id = cid;
  if z.id is null then return out; end if;
  if z.city then
    out := out || jsonb_build_array(jsonb_build_object('id', 'ing_well_water', 'from', 'well'));
  end if;
  if z.water is not null then
    out := out || coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'from', 'spot', 'water', z.water))
                              from public.ingredients g where g.source = 'water' and z.water = any (g.waters)), '[]'::jsonb);
  end if;
  w := public.weather_at(z.region, now());
  out := out || coalesce((select jsonb_agg(jsonb_build_object('id', g.id, 'from', 'weather', 'weather', w))
                            from public.ingredients g where g.source = 'water' and w = any (g.waters)), '[]'::jsonb);
  return (select coalesce(jsonb_agg(x || jsonb_build_object('name', r.name, 'tier', r.tier)), '[]'::jsonb)
            from jsonb_array_elements(out) x join public.resources r on r.id = x ->> 'id');
end $$;
revoke all on function public.water_here(uuid) from public, anon, authenticated;

create or replace function public.water_sources() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then return '[]'::jsonb; end if;
  return public.water_here(c.id);
end $$;
revoke all on function public.water_sources() from public, anon;
grant execute on function public.water_sources() to authenticated;

-- Draw water: free, up to 500 a time, as much as your Resource Bag holds.
create or replace function public.draw_water(p_res text, p_qty int) returns int
language plpgsql volatile security definer set search_path = public as $$
declare c public.characters; n int := least(greatest(coalesce(p_qty, 0), 0), 500);
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  if exists (select 1 from public.battles b where b.character_id = c.id and b.status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  if not exists (select 1 from jsonb_array_elements(public.water_here(c.id)) x where x ->> 'id' = p_res) then
    raise exception 'There is no such water here' using detail = public.err_ev('e_water_not_here', '[]'::jsonb);
  end if;
  if n <= 0 then return 0; end if;
  n := least(n, greatest(0, public.res_cap(c.id) - public.res_used(c.id)));
  if n <= 0 then raise exception 'Your Resource Bag is full' using detail = public.err_ev('e_resource_bag_full', '[]'::jsonb); end if;
  return public.res_add(c.id, p_res, n);
end $$;
revoke all on function public.draw_water(text, int) from public, anon;
grant execute on function public.draw_water(text, int) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Cooking anywhere
-- ---------------------------------------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.cook_v0215(p_items jsonb, p_method text, p_times integer DEFAULT 1)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.characters; d public.dishes; did bigint; k text; q int; n int; i int; units int; v_made int := 0; v_burnt int := 0;
  portions int; xp int := 0; times int := greatest(1, least(coalesce(p_times, 1), 50)); fresh boolean := false;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  d := public.pot_dish(p_items, p_method);
  -- v0.30.5: cook anywhere, every method and tier; only a fight or a journey stops you.
  if c.action is not null then raise exception '%', public.busy_why(c); end if;
  if exists (select 1 from public.battles b where b.character_id = c.id and b.status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  select sum(least(5, greatest(0, value::int))) into units from jsonb_each_text(p_items);
  -- enough of everything for every pot
  for k, q in select key, least(5, greatest(0, value::int)) from jsonb_each_text(p_items) loop
    if coalesce((select qty from public.character_resources where character_id = c.id and resource_id = k), 0) < q * times then
      raise exception 'You do not have enough %', (select name from public.resources where id = k)
        using detail = public.err_ev('e_cook_not_enough', jsonb_build_array((select name from public.resources where id = k)));
    end if;
  end loop;
  for k, q in select key, least(5, greatest(0, value::int)) from jsonb_each_text(p_items) loop
    perform public.res_take(c.id, k, q * times);
  end loop;
  -- the dish, discovered by the first cook of this pot
  select id into did from public.dishes where sig = d.sig;
  if did is null then
    d.discovered_by := c.id; d.discovered_name := c.name; d.discovered_at := now();
    insert into public.dishes (sig, name, name_parts, method, drink, tier, strength, main, side, harmony, minutes, ingredients,
                               nourish, hydrate, toxicity, spoil_hours, discovered_by, discovered_name, discovered_at)
    values (d.sig, d.name, d.name_parts, d.method, d.drink, d.tier, d.strength, d.main, d.side, d.harmony, d.minutes, d.ingredients,
            d.nourish, d.hydrate, d.toxicity, d.spoil_hours, d.discovered_by, d.discovered_name, d.discovered_at)
    on conflict (sig) do nothing returning id into did;
    if did is null then select id into did from public.dishes where sig = d.sig; else fresh := true; end if;
  end if;
  for i in 1 .. times loop
    if random() < public.cook_burn(c.id, d.tier) then
      v_burnt := v_burnt + 1;
    else
      portions := greatest(1, units / 2) + (random() < public.train_bonus(c.id, 'craft_exc', 'cooking'))::int;
      v_made := v_made + portions;
    end if;
    xp := xp + greatest(1, round(3 * d.tier * units / 4.0)::int);
  end loop;
  insert into public.character_dishes (character_id, dish_id, qty, made) values (c.id, did, v_made, v_made)
  on conflict (character_id, dish_id) do update set qty = character_dishes.qty + v_made, made = character_dishes.made + v_made;
  perform public.prof_gain(c.id, 'cooking', xp);
  perform public.quest_do(c.id, 'craft');
  if v_made > 0 then
    perform public.write_log(c.id, 'loot', format('You cook %s × %s.', v_made, d.name));
  end if;
  if v_burnt > 0 then
    perform public.write_log(c.id, 'info', format('%s of your pots burnt.', v_burnt));
  end if;
  return json_build_object('dish_id', did, 'name', d.name, 'made', v_made, 'burnt', v_burnt, 'new', fresh);
end $function$;
-- ---- Ukrainian (written by scripts/l10n0218/gen.mjs) ----
-- Interface, patch notes and journal lines (42)
with t(k, uk, src) as (values
  ('Farm goods for the pot, by the sack: grain, vegetables, milk, eggs and cheese, up to tier {0} here (lands of level {1}). Well water costs nothing (you can also draw it at any city well from the Consumables window). Everything goes into your Resource Bag ({2} free). Cooks will turn these into meals; fish, meat, herbs and fruit come from fishing, hunting and gathering.', 'Фермерські продукти для казана, мішками: зерно, овочі, молоко, яйця й сир, тут до рівня {0} (краї рівня {1}). Колодязна вода нічого не коштує (її також можна набрати з будь-якого міського колодязя у вікні витратних речей). Усе йде до вашої Торби ресурсів (вільно {2}). Кухарі перетворять це на страви; рибу, м''ясо, трави й плоди дають риболовля, полювання та збиральництво.', 'Farm goods for the pot, by the sack: grain, vegetables, milk, eggs and cheese, up to tier {0} here (lands of level {1}). Well water costs nothing (you can also draw it at any city well from the Consumables window). Everything goes into your Resource Bag ({2} free). Cooks will turn these into meals; fish, meat, herbs and fruit come from fishing, hunting and gathering.'),
  ('As many as your gold and Resource Bag allow', 'Стільки, скільки дозволяють ваше золото й Торба ресурсів', 'As many as your gold and Resource Bag allow'),
  ('Buy max ({0})', 'Купити максимум ({0})', 'Buy max ({0})'),
  ('Fill bag ({0})', 'Наповнити торбу ({0})', 'Fill bag ({0})'),
  ('<strong>Royal Reputation</strong> is the game''s second currency, after gold. It is kept per side: you earn it with the side you serve. Your own kingdom''s Royal Reputation shows next to your gold at the top of the screen (👑); hover or tap it to see what you hold with other kingdoms. It opens the profession <strong>Specialist Charters</strong>, together with gold.', '<strong>Королівська репутація</strong> — друга валюта гри після золота. Вона ведеться окремо для кожної сторони: ви заробляєте її в тієї сторони, якій служите. Королівська репутація вашого королівства показана поруч із золотом угорі екрана (👑); наведіть на неї чи торкніться, щоб побачити, скільки її у вас в інших королівствах. Разом із золотом вона відкриває <strong>Грамоти фахівця</strong> професій.', '<strong>Royal Reputation</strong> is the game''s second currency, after gold. It is kept per side: you earn it with the side you serve. Your own kingdom''s Royal Reputation shows next to your gold at the top of the screen (👑); hover or tap it to see what you hold with other kingdoms. It opens the profession <strong>Specialist Charters</strong>, together with gold.'),
  ('<strong>How many</strong>: type any amount in the box beside a good (or tap 1, 10 or 100), then Buy or Sell. <strong>Buy max</strong> buys as many as your gold and your Resource Bag allow, counting the price that climbs as you buy; <strong>Sell all</strong> sells every one you carry. The Grocer has the same box and a <strong>Buy max</strong> button, and the Junk Dealer lets you pick any amount of each material or all of it.', '<strong>Скільки</strong>: введіть будь-яку кількість у поле біля товару (або торкніться 1, 10 чи 100), тоді «Купити» чи «Продати». <strong>Купити максимум</strong> купує стільки, скільки дозволяють ваше золото й Торба ресурсів, з урахуванням ціни, що зростає під час купівлі; <strong>Продати все</strong> продає все, що ви несете. У Бакалійника є таке саме поле й кнопка <strong>Купити максимум</strong>, а Лахмітник дає вибрати будь-яку кількість кожного матеріалу або весь.', '<strong>How many</strong>: type any amount in the box beside a good (or tap 1, 10 or 100), then Buy or Sell. <strong>Buy max</strong> buys as many as your gold and your Resource Bag allow, counting the price that climbs as you buy; <strong>Sell all</strong> sells every one you carry. The Grocer has the same box and a <strong>Buy max</strong> button, and the Junk Dealer lets you pick any amount of each material or all of it.'),
  ('<strong>Where:</strong> anywhere. Open the Consumables window (🧪, key P) to cook over a <strong>campfire</strong> in the wild or a pot in any city street, or use the <strong>Kitchen</strong> in a city''s craft quarter. Every method and every tier works everywhere; only a fight or a journey stops you. The Master Cook teaches three lessons (learn faster, burn less, an extra portion now and then).', '<strong>Де:</strong> будь-де. Відкрийте вікно витратних речей (🧪, клавіша P), щоб готувати на <strong>багатті</strong> в диких краях чи в казані на будь-якій міській вулиці, або скористайтеся <strong>Кухнею</strong> в ремісничому кварталі міста. Кожен спосіб і кожен рівень працюють усюди; завадити може лише бій чи подорож. Майстер-кухар навчає трьох уроків (швидше вчитися, рідше пригорає, часом зайва порція).', '<strong>Where:</strong> anywhere. Open the Consumables window (🧪, key P) to cook over a <strong>campfire</strong> in the wild or a pot in any city street, or use the <strong>Kitchen</strong> in a city''s craft quarter. Every method and every tier works everywhere; only a fight or a journey stops you. The Master Cook teaches three lessons (learn faster, burn less, an extra portion now and then).'),
  ('<strong>Methods need things:</strong> boiling and stewing need water or milk (see Water below), baking needs grain, a brew needs water, milk, sap or honey and makes a drink.', '<strong>Способам потрібні складники:</strong> для варіння й тушкування потрібна вода чи молоко (див. «Вода» нижче), для випікання — зерно, для напою — вода, молоко, сік дерев чи мед, і з нього виходить питво.', '<strong>Methods need things:</strong> boiling and stewing need water or milk (see Water below), baking needs grain, a brew needs water, milk, sap or honey and makes a drink.'),
  ('Water', 'Вода', 'Water'),
  ('is free and comes from many places. The cooking window shows', 'безкоштовна й буває в багатьох місцях. Вікно готування показує', 'is free and comes from many places. The cooking window shows'),
  ('💧 Water here', '💧 Вода тут', '💧 Water here'),
  ('with what you can draw where you stand and a Draw button:', 'з тим, що можна набрати там, де ви стоїте, і кнопкою «Набрати»:', 'with what you can draw where you stand and a Draw button:'),
  ('<strong>Well Water</strong> (tier 1, Vigor): any city''s well, or the Grocer.', '<strong>Колодязна вода</strong> (рівень 1, Бадьорість): колодязь будь-якого міста або Бакалійник.', '<strong>Well Water</strong> (tier 1, Vigor): any city''s well, or the Grocer.'),
  ('<strong>River Water</strong> (tier 1, Vigor and Swift): a fishing spot on a river or lake.', '<strong>Річкова вода</strong> (рівень 1, Бадьорість і Спритність): місце риболовлі на річці чи озері.', '<strong>River Water</strong> (tier 1, Vigor and Swift): a fishing spot on a river or lake.'),
  ('<strong>Sea Water</strong> (tier 1, Stony, salty): a fishing spot on the sea or coast.', '<strong>Морська вода</strong> (рівень 1, Кам’яність, солона): місце риболовлі на морі чи узбережжі.', '<strong>Sea Water</strong> (tier 1, Stony, salty): a fishing spot on the sea or coast.'),
  ('<strong>Marsh Water</strong> (tier 1, Hearty, bitter): a fishing spot in a marsh.', '<strong>Болотна вода</strong> (рівень 1, Ситність, гірка): місце риболовлі на болоті.', '<strong>Marsh Water</strong> (tier 1, Hearty, bitter): a fishing spot in a marsh.'),
  ('<strong>Glacier Melt</strong> (tier 2, Keen): a fishing spot on ice.', '<strong>Льодовикова талиця</strong> (рівень 2, Гострота): місце риболовлі на льоду.', '<strong>Glacier Melt</strong> (tier 2, Keen): a fishing spot on ice.'),
  ('<strong>Rainwater</strong> (tier 2, Bright): anywhere while it rains or storms (the sky button at the top shows the weather).', '<strong>Дощова вода</strong> (рівень 2, Ясність): будь-де, поки йде дощ чи буря (кнопка неба вгорі показує погоду).', '<strong>Rainwater</strong> (tier 2, Bright): anywhere while it rains or storms (the sky button at the top shows the weather).'),
  ('<strong>Snowmelt</strong> (tier 2, Swift, a little sweet): anywhere while it snows or a blizzard blows.', '<strong>Талий сніг</strong> (рівень 2, Спритність, трохи солодкий): будь-де, поки падає сніг чи мете хуртовина.', '<strong>Snowmelt</strong> (tier 2, Swift, a little sweet): anywhere while it snows or a blizzard blows.'),
  ('Each water counts as water for boiling, stewing and brewing, and its virtue and taste go into the dish like any ingredient. Draw up to 500 a time, as much as your Resource Bag holds.', 'Кожна вода годиться як вода для варіння, тушкування й напоїв, а її властивість і смак ідуть у страву, як у будь-якого складника. Набирайте до 500 за раз, скільки вміщує Торба ресурсів.', 'Each water counts as water for boiling, stewing and brewing, and its virtue and taste go into the dish like any ingredient. Draw up to 500 a time, as much as your Resource Bag holds.'),
  ('Royal Reputation with {0}: {1}', 'Королівська репутація в {0}: {1}', 'Royal Reputation with {0}: {1}'),
  ('Royal Reputation: earned at the Royal Court in a kingdom capital', 'Королівська репутація: її заробляють при Королівському дворі в столиці королівства', 'Royal Reputation: earned at the Royal Court in a kingdom capital'),
  ('reputation', 'репутації', 'reputation'),
  ('A campfire cooks anything a Kitchen does, wherever you are.', 'Багаття готує все те саме, що й Кухня, де б ви не були.', 'A campfire cooks anything a Kitchen does, wherever you are.'),
  ('Put 2 to 6 different ingredients in the pot (up to 5 of each), pick a method, and see what it makes before you cook. There is no recipe list: the same pot always gives the same dish, and the first cook of a pot discovers it. Cooking {0}.', 'Покладіть у казан від 2 до 6 різних складників (до 5 кожного), виберіть спосіб і подивіться, що вийде, ще до готування. Списку рецептів немає: той самий казан завжди дає ту саму страву, а хто першим її зварить, той її і відкриває. Кулінарія {0}.', 'Put 2 to 6 different ingredients in the pot (up to 5 of each), pick a method, and see what it makes before you cook. There is no recipe list: the same pot always gives the same dish, and the first cook of a pot discovers it. Cooking {0}.'),
  ('· tier {0} · {1} · free{2}', '· рівень {0} · {1} · безкоштовно{2}', '· tier {0} · {1} · free{2}'),
  ('Draw', 'Набрати', 'Draw'),
  ('No water to draw here. Water comes from city wells (Well Water), fishing spots (river, lake, sea, marsh or glacier water), rain and storms (Rainwater) and snow (Snowmelt). The Guide (Gathering and crafting) lists every source.', 'Тут немає води, яку можна набрати. Вода буває в міських колодязях (колодязна), на місцях риболовлі (річкова, озерна, морська, болотна чи льодовикова), під дощем і бурею (дощова) та під снігом (талий сніг). Довідник (Збирання й ремесло) перелічує всі джерела.', 'No water to draw here. Water comes from city wells (Well Water), fishing spots (river, lake, sea, marsh or glacier water), rain and storms (Rainwater) and snow (Snowmelt). The Guide (Gathering and crafting) lists every source.'),
  ('from the city well', 'з міського колодязя', 'from the city well'),
  ('from the water here', 'з води тут', 'from the water here'),
  ('falling from the sky', 'падає з неба', 'falling from the sky'),
  ('You draw {0} × {1}.', 'Ви набираєте {0} × {1}.', 'You draw {0} × {1}.'),
  ('Buy as many as your gold and Resource Bag allow', 'Купити стільки, скільки дозволяють ваше золото й Торба ресурсів', 'Buy as many as your gold and Resource Bag allow'),
  ('Buy max', 'Купити максимум', 'Buy max'),
  ('Sell every one you carry', 'Продати все, що ви несете', 'Sell every one you carry'),
  ('Sell all', 'Продати все', 'Sell all'),
  ('Water, Buy max and cooking anywhere', 'Вода, «Купити максимум» і готування будь-де', 'Water, Buy max and cooking anywhere'),
  ('Royal Reputation, the second currency, now sits next to your gold at the top of the screen (👑). It shows what you hold with your own kingdom; hover or tap it to see the rest.', 'Королівська репутація, друга валюта, тепер стоїть поруч із вашим золотом угорі екрана (👑). Вона показує, скільки її у вас у власному королівстві; наведіть чи торкніться, щоб побачити решту.', 'Royal Reputation, the second currency, now sits next to your gold at the top of the screen (👑). It shows what you hold with your own kingdom; hover or tap it to see the rest.'),
  ('Trade posts and Markets: type any amount to buy or sell (or tap 1, 10 or 100). Buy max buys as many as your gold and Resource Bag allow, even as the price climbs; Sell all sells every one you carry. The Grocer has the same box and a Buy max button.', 'Торгові пункти й Ринки: введіть будь-яку кількість, щоб купити чи продати (або торкніться 1, 10 чи 100). «Купити максимум» купує стільки, скільки дозволяють золото й Торба ресурсів, навіть коли ціна росте; «Продати все» продає все, що ви несете. У Бакалійника таке саме поле й кнопка «Купити максимум».', 'Trade posts and Markets: type any amount to buy or sell (or tap 1, 10 or 100). Buy max buys as many as your gold and Resource Bag allow, even as the price climbs; Sell all sells every one you carry. The Grocer has the same box and a Buy max button.'),
  ('Cook anywhere: the campfire in the Consumables window (🧪) now cooks every method and every tier, in the wild or in any city street, like a Kitchen. Only a fight or a journey stops you.', 'Готуйте будь-де: багаття у вікні витратних речей (🧪) тепер готує кожним способом і кожного рівня, у диких краях чи на будь-якій міській вулиці, як Кухня. Завадити може лише бій чи подорож.', 'Cook anywhere: the campfire in the Consumables window (🧪) now cooks every method and every tier, in the wild or in any city street, like a Kitchen. Only a fight or a journey stops you.'),
  ('Water from many places, all free: Well Water at any city well, River, Sea and Marsh Water and Glacier Melt at fishing spots, Rainwater while it rains and Snowmelt while it snows. The cooking window shows 💧 Water here with a Draw button, and each water brings its own virtue and taste to the pot.', 'Вода з багатьох місць, уся безкоштовна: колодязна в будь-якому міському колодязі, річкова, морська, болотна й льодовикова талиця на місцях риболовлі, дощова під час дощу й талий сніг під час снігу. Вікно готування показує «💧 Вода тут» із кнопкою «Набрати», і кожна вода додає в казан свою властивість і смак.', 'Water from many places, all free: Well Water at any city well, River, Sea and Marsh Water and Glacier Melt at fishing spots, Rainwater while it rains and Snowmelt while it snows. The cooking window shows 💧 Water here with a Draw button, and each water brings its own virtue and taste to the pot.'),
  ('The Guide explains all of it: Royal Reputation, amounts and Buy max at trade posts, where to cook and every source of water.', 'Довідник пояснює все це: Королівську репутацію, кількість і «Купити максимум» у торгових пунктах, де готувати й кожне джерело води.', 'The Guide explains all of it: Royal Reputation, amounts and Buy max at trade posts, where to cook and every source of water.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.30.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (1)
with t(k, uk, src) as (values
  ('e_water_not_here', 'Тут немає такої води', 'There is no such water here')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.30.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (6)
with t(k, uk, src) as (values
  ('River Water', 'Річкова вода', 'River Water'),
  ('Sea Water', 'Морська вода', 'Sea Water'),
  ('Marsh Water', 'Болотна вода', 'Marsh Water'),
  ('Glacier Melt', 'Льодовикова талиця', 'Glacier Melt'),
  ('Rainwater', 'Дощова вода', 'Rainwater'),
  ('Snowmelt', 'Талий сніг', 'Snowmelt')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.30.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
