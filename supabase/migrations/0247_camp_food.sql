-- v0.33.9: food and camps, made clearer and a little deeper (Arsen, 2026-12-21: "Think about and improve the food and camp
-- mechanics; also, add an option to set up camp via the icon related to cooking. Right now, it's not at all clear where
-- or how to go about making upgrades to your camp").
-- The interface part (a Cooking & camp window with a Camp tab that shows every upgrade and where it comes from) is in
-- the client. On the server:
-- 1. Auto-eat (a switch, off by default): when a fight starts and no meal is working, the hero eats the strongest meal
--    in the Larder; when gathering starts and no drink is working, the strongest drink. Auto-Battle and its catch-up
--    eat too (one dish lasts its full time from the moment it is eaten).
-- 2. Any burning camp is a cooking fire: every pot cooked there (not Raw) gets camp_fire_q of a Kitchen's quality bonus
--    even without gear; the spit, cauldron and oven still raise their own methods to 55% .. 100%.
-- 3. camp_info(): everything the Camp tab needs in one call (camp, kit, gear here, ladder of each gear kind with the
--    next tier's recipe, the Toolmaker's price, firewood held).
-- Re-runnable.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('camp_fire_q', 0.25, 'any burning camp: this share of the Kitchen quality bonus for every cooked pot (not Raw)')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Auto-eat
-- ---------------------------------------------------------------------------------------------------------------
alter table public.characters add column if not exists food_auto boolean not null default false;

create or replace function public.food_set_auto(p_on boolean) returns boolean
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  update public.characters set food_auto = coalesce(p_on, false) where id = c.id;
  return coalesce(p_on, false);
end $$;

-- Eat the strongest dish of a slot ('meal' or 'drink') from the Larder when the switch is on and that slot is empty.
create or replace function public.food_auto_eat(cid uuid, p_slot text) returns void
language plpgsql security definer set search_path = public as $$
declare d public.dishes; mins int;
begin
  if not coalesce((select food_auto from public.characters where id = cid), false) then return; end if;
  if exists (select 1 from public.character_meals m where m.character_id = cid and m.slot = p_slot and m.until > now()) then return; end if;
  select x.* into d from public.character_dishes cd join public.dishes x on x.id = cd.dish_id
   where cd.character_id = cid and cd.qty > 0 and x.drink = (p_slot = 'drink')
   order by x.strength desc, x.id limit 1;
  if d.id is null then return; end if;
  update public.character_dishes set qty = qty - 1 where character_id = cid and dish_id = d.id and qty > 0;
  if not found then return; end if;
  perform public.food_fill(cid, (public.dish_portion(d)).nourish, (public.dish_portion(d)).hydrate);
  mins := round(d.minutes * (1 + public.charter_any(cid, 'food_time')))::int;
  insert into public.character_meals (character_id, slot, dish_id, until) values (cid, p_slot, d.id, now() + make_interval(mins => mins))
  on conflict (character_id, slot) do update set dish_id = excluded.dish_id, until = excluded.until;
  perform public.write_log(cid, 'info', format('You eat %s from your Larder (auto-eat). It lasts %s minutes.', d.name, mins));
end $$;

select pg_temp.patch('public.battle_new(uuid, text, text, timestamptz, boolean)'::regprocedure,
  $a$  select * into c from public.characters where id = cid;
  select * into m from public.monsters where id = mid;$a$,
  $b$  perform public.food_auto_eat(cid, 'meal');  /* v0339 auto-eat */
  select * into c from public.characters where id = cid;
  select * into m from public.monsters where id = mid;$b$);
select pg_temp.patch('public.gather(integer)'::regprocedure,
  $a$  if z.gather is null then raise exception 'There is nothing to gather here' using detail = public.err_ev('e_there_nothing_gather_here', '[]'::jsonb); end if;$a$,
  $b$  if z.gather is null then raise exception 'There is nothing to gather here' using detail = public.err_ev('e_there_nothing_gather_here', '[]'::jsonb); end if;
  perform public.food_auto_eat(c.id, 'drink');  /* v0339 auto-eat */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. A burning camp is a cooking fire
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.camp_station_q(cid uuid, p_method text, p_kitchen boolean) returns numeric
language sql stable security definer set search_path = public as $$
  select case when p_kitchen or p_method = 'raw' then 0 else coalesce((
    select public.ct('cook_kitchen_q') * case
             when public.hero_camp_gear(c) ? public.camp_station(p_method)
               then least(1, public.ct('camp_station_base') + public.ct('camp_station_tier') * (public.hero_camp_gear(c) ->> public.camp_station(p_method))::numeric)
             else public.ct('camp_fire_q') end
      from public.characters c
     where c.id = cid and public.hero_pitch(c) > now()), 0) end
$$;
-- The preview names the camp fire when no station helps.
select pg_temp.patch('public.cook_preview(jsonb, text)'::regprocedure,
  $a$'station', case when public.camp_station_q(c.id, d.method, kit) > 0 then public.camp_station(d.method) end,$a$,
  $b$'station', case when public.camp_station_q(c.id, d.method, kit) > 0
                     then case when public.hero_camp_gear(c) ? public.camp_station(d.method) then public.camp_station(d.method) else 'fire' end end,  /* v0339 */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 3. The Camp tab in one call
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.camp_info() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then return null; end if;
  return jsonb_build_object(
    'camp', public.camp_json(c.id),
    'wild', public.zone_wild(c.location) and coalesce(c.action, '') <> 'travel',
    'pitched', coalesce(public.hero_pitch(c) > now(), false),
    'gear_here', case when public.hero_pitch(c) is not null then public.hero_camp_gear(c) end,
    'kit', public.camp_kit_json(c.id),
    'logs', (select coalesce(sum(cr.qty), 0) from public.character_resources cr join public.resources x on x.id = cr.resource_id
              where cr.character_id = c.id and x.kind = 'wood'),
    'food_auto', c.food_auto,
    'in_city', exists (select 1 from public.zones z where z.id = c.location and z.city),
    -- what the next tier of each kind takes: the hero's best of that kind (packed or in the bag) + 1
    'ladder', (select jsonb_agg(jsonb_build_object('kind', k.kind, 'have', k.have, 'next', k.have + 1,
                 'shop', (select s.price from public.shop_stock s where s.npc = 'toolmaker' and s.item_id = 'camp_' || k.kind || '_1'),
                 'recipe', (select jsonb_build_object('id', r.id, 'name', r.name, 'prof', r.prof, 'prof_level', r.prof_level, 'gold', r.gold,
                                     'inputs', r.inputs, 'my_level', public.prof_level(c.id, r.prof),
                                     'held', (select coalesce(jsonb_object_agg(i.key, coalesce(cr.qty, 0)), '{}'::jsonb)
                                                from jsonb_each(r.inputs) i left join public.character_resources cr
                                                  on cr.character_id = c.id and cr.resource_id = i.key))
                              from public.recipes r where r.id = 'r_camp_' || k.kind || '_' || (k.have + 1)))
                 order by k.sort)
               from (select v.kind, v.sort, coalesce((select max(t.tool_tier) from public.inventory i join public.item_templates t on t.id = i.item_id
                                                       where i.character_id = c.id and t.camp_kind = v.kind), 0) have
                       from unnest(array['bedroll', 'tent', 'spit', 'cauldron', 'oven', 'wards']) with ordinality v(kind, sort)) k));
end $$;

revoke all on function public.food_auto_eat(uuid, text) from public, anon, authenticated;
revoke all on function public.food_set_auto(boolean), public.camp_info() from public, anon;
grant execute on function public.food_set_auto(boolean), public.camp_info() to authenticated;
insert into public.play_rules (fn, kind) values ('food_set_auto', 'act'), ('camp_info', 'read') on conflict (fn) do nothing;

-- ---- Ukrainian (written by scripts/l10n0247/gen.mjs) ----
-- Interface, patch notes and journal lines (52)
with t(k, uk, src) as (values
  ('Cooking & camp', 'Кухня й табір', 'Cooking & camp'),
  ('Firewood.', 'Дрова.', 'Firewood.'),
  ('{0} logs make a camp; each log burns {1} minutes. Any log will do: chop wood, or buy Birch Logs at any Grocer.', '{0} колод дають табір; кожна колода горить {1} хвилин. Згодиться будь-яка: нарубайте дров або купіть Березові колоди в будь-якого Бакалійника.', '{0} logs make a camp; each log burns {1} minutes. Any log will do: chop wood, or buy Birch Logs at any Grocer.'),
  ('in any wild place (not a city, village, hearth place or dungeon). While you stay and the fire burns, the night takes a quarter instead of half, you heal at 75% at least, the dark finds you three times less often, and every pot you cook there comes out a little better.', 'у будь-якому дикому місці (не в місті, селі, місці з вогнищем чи підземеллі). Поки ви тут і вогонь горить, ніч забирає чверть замість половини, ви лікуєтеся щонайменше на 75%, темрява знаходить вас утричі рідше, а кожен казан, зварений тут, виходить трохи кращим.', 'in any wild place (not a city, village, hearth place or dungeon). While you stay and the fire burns, the night takes a quarter instead of half, you heal at 75% at least, the dark finds you three times less often, and every pot you cook there comes out a little better.'),
  ('Upgrade it with camp gear', 'Покращуйте його табірним спорядженням', 'Upgrade it with camp gear'),
  ('(below): pack one piece of each kind into your Camp kit and it works at your camp for you and your guests.', '(нижче): покладіть по одній речі кожного виду у свій Табірний набір, і вона працюватиме у вашому таборі для вас і ваших гостей.', '(below): pack one piece of each kind into your Camp kit and it works at your camp for you and your guests.'),
  ('Make camp here with {0} logs ({1} hours of fire, up to {2} hours).', 'Стати тут табором за {0} колод ({1} год вогню, до {2} год).', 'Make camp here with {0} logs ({1} hours of fire, up to {2} hours).'),
  ('⛺ Make camp', '⛺ Стати табором', '⛺ Make camp'),
  ('You can make camp only in the wild. Leave the city or village and come back here.', 'Стати табором можна лише в дикому місці. Вийдіть із міста чи села й поверніться сюди.', 'You can make camp only in the wild. Leave the city or village and come back here.'),
  ('Camp upgrades', 'Покращення табору', 'Camp upgrades'),
  ('Each kind of gear has tiers 1 to 10. The Toolmaker in every city sells tier 1; the General Workshop makes every tier (one tier above your best). Pack the best one: it leaves your bag and works at your camp. Only the tier counts.', 'Кожен вид спорядження має рівні від 1 до 10. Інструментар у кожному місті продає 1-й рівень; Загальна майстерня робить будь-який (на рівень вищий за ваш найкращий). Спакуйте найкращий: він покидає торбу й працює у вашому таборі. Важить лише рівень.', 'Each kind of gear has tiers 1 to 10. The Toolmaker in every city sells tier 1; the General Workshop makes every tier (one tier above your best). Pack the best one: it leaves your bag and works at your camp. Only the tier counts.'),
  ('Not packed', 'Не спаковано', 'Not packed'),
  ('None yet', 'Поки немає', 'None yet'),
  ('Walk to the Toolmaker', 'Піти до Інструментаря', 'Walk to the Toolmaker'),
  ('Walk to the General Workshop', 'Піти до Загальної майстерні', 'Walk to the General Workshop'),
  ('Tier 10: the best there is.', 'Рівень 10: найкраще, що є.', 'Tier 10: the best there is.'),
  ('Packed', 'Спаковано', 'Packed'),
  ('Found only in the last chest of a dungeon (10%, the first time you reach the bottom), or bought from another player.', 'Трапляється лише в останній скрині підземелля (10%, коли ви вперше доходите до дна) або купується в іншого гравця.', 'Found only in the last chest of a dungeon (10%, the first time you reach the bottom), or bought from another player.'),
  ('Sitting at a burning camp gives you its night rules, its gear and its cooking fire while you stay in this place. Walking off gets you up.', 'Поки ви сидите біля палаючого табору в цьому місці, для вас діють його нічні правила, спорядження й вогонь для готування. Якщо підете, ви встанете.', 'Sitting at a burning camp gives you its night rules, its gear and its cooking fire while you stay in this place. Walking off gets you up.'),
  ('You carry {0}.', 'У вас із собою {0}.', 'You carry {0}.'),
  ('You need {0} more logs.', 'Потрібно ще {0} колод.', 'You need {0} more logs.'),
  ('Packed: tier {0}', 'Спаковано: рівень {0}', 'Packed: tier {0}'),
  ('Buy tier 1 from the Toolmaker for {0} gold.', 'Купити 1-й рівень в Інструментаря за {0} золота.', 'Buy tier 1 from the Toolmaker for {0} gold.'),
  ('Tier {0}: {1} at the General Workshop, {2} level {3} (yours: {4}), {5} gold.', 'Рівень {0}: {1} у Загальній майстерні, {2} рівня {3} (ваш: {4}), {5} золота.', 'Tier {0}: {1} at the General Workshop, {2} level {3} (yours: {4}), {5} gold.'),
  ('Cooking and camp', 'Кухня й табір', 'Cooking and camp'),
  ('🍲 Cooking & camp', '🍲 Кухня й табір', '🍲 Cooking & camp'),
  ('🍲 Cook & eat', '🍲 Готувати й їсти', '🍲 Cook & eat'),
  ('⛺ Camp', '⛺ Табір', '⛺ Camp'),
  ('Auto-eat', 'Автоїжа', 'Auto-eat'),
  ('When a fight starts with no meal working, eat the strongest meal in your Larder; when you start gathering with no drink working, the strongest drink. Auto-Battle eats too.', 'Коли бій починається без діючої страви, з''їсти найсильнішу страву з Комори; коли ви починаєте збирати без діючого напою, випити найсильніший напій. Автобій теж їсть.', 'When a fight starts with no meal working, eat the strongest meal in your Larder; when you start gathering with no drink working, the strongest drink. Auto-Battle eats too.'),
  ('Farm goods for the pot, by the sack: grain, vegetables, milk, eggs and cheese, up to tier {0} here (lands of level {1}). Well water costs nothing (you can also draw it at any city well from the Cooking & camp window, 🍲). Everything goes into your Resource Bag ({2} free). Cooks will turn these into meals; fish, meat, herbs and fruit come from fishing, hunting and gathering. Birch Logs are firewood for a camp in the wild.', 'Фермерські продукти для казана, мішками: зерно, овочі, молоко, яйця й сир, тут до рівня {0} (краї рівня {1}). Колодязна вода нічого не коштує (її також можна набрати з будь-якого міського колодязя у вікні «Кухня й табір», 🍲). Усе йде до вашої Торби ресурсів (вільно {2}). Кухарі перетворять це на страви; рибу, м’ясо, трави й плоди дають риболовля, полювання та збиральництво. Березові колоди — дрова для табору в дикому краї.', 'Farm goods for the pot, by the sack: grain, vegetables, milk, eggs and cheese, up to tier {0} here (lands of level {1}). Well water costs nothing (you can also draw it at any city well from the Cooking & camp window, 🍲). Everything goes into your Resource Bag ({2} free). Cooks will turn these into meals; fish, meat, herbs and fruit come from fishing, hunting and gathering. Birch Logs are firewood for a camp in the wild.'),
  ('<strong>Pitched camps.</strong> In any wild place (not a city, village, hearth place or dungeon) you can make camp from the <strong>Camp</strong> tab of the Cooking & camp window (🍲 in the top bar, or key K) with 10 logs of firewood. Any log will do, cheapest first; Grocers sell Birch Logs. A log burns 12 minutes, so 10 logs give 2 hours, and you can stack the fire up to 12 hours. While you stay in that place and the fire burns, the night takes a quarter instead of half, you heal at 75% of the usual speed at least (gathering and crafting too, and Auto-Battle rests by those numbers), and the dark finds you three times less often when you stand idle. You have one camp: making another elsewhere leaves the old one. A dead fire stays pitched until you strike it, and the region map marks it with ⛺.', '<strong>Табори.</strong> У будь-якому дикому місці (не в місті, селі, місці з вогнищем чи підземеллі) можна стати табором із вкладки <strong>Табір</strong> у вікні «Кухня й табір» (🍲 у верхній панелі або клавіша K), маючи 10 колод дров. Підійде будь-яка колода, спершу найдешевші; Бакалійники продають березові колоди. Колода горить 12 хвилин, тож 10 колод дають 2 години, а вогонь можна запасти до 12 годин. Поки ви в цьому місці й вогонь горить, ніч забирає чверть замість половини, ви гоїтеся щонайменше на 75% звичної швидкості (і під час збирання та ремесла, а Автобій відпочиває за цими числами), а темрява знаходить вас утричі рідше, коли ви стоїте без діла. Табір у вас один: новий деінде покидає старий. Згаслий вогонь лишається табором, доки ви його не згорнете, і мапа краю позначає його ⛺.', '<strong>Pitched camps.</strong> In any wild place (not a city, village, hearth place or dungeon) you can make camp from the <strong>Camp</strong> tab of the Cooking & camp window (🍲 in the top bar, or key K) with 10 logs of firewood. Any log will do, cheapest first; Grocers sell Birch Logs. A log burns 12 minutes, so 10 logs give 2 hours, and you can stack the fire up to 12 hours. While you stay in that place and the fire burns, the night takes a quarter instead of half, you heal at 75% of the usual speed at least (gathering and crafting too, and Auto-Battle rests by those numbers), and the dark finds you three times less often when you stand idle. You have one camp: making another elsewhere leaves the old one. A dead fire stays pitched until you strike it, and the region map marks it with ⛺.'),
  ('<strong>Sharing a fire.</strong> Other heroes in the same place see your burning camp in the Camp tab of their Cooking & camp window and can <strong>Sit at the fire</strong>: while they stay in that place they get the camp''s night rules too. You pick who may sit: everyone, your party, guild and friends (the default), or only you. Walking off or taking to the road gets a guest up. You learn a little Cooking for every hour a guest spends at your fire. At night the dark still comes for an idle hero at a camp, a third as often; anyone there can join that fight with Call for help.', '<strong>Спільний вогонь.</strong> Інші герої в тому самому місці бачать ваш палаючий табір на вкладці «Табір» у своєму вікні «Кухня й табір» й можуть <strong>Сісти біля вогню</strong>: поки вони в цьому місці, для них теж діють нічні правила табору. Ви вибираєте, хто може сідати: усі, ваш загін, гільдія й друзі (типово) або лише ви. Хто відходить чи вирушає в дорогу, той встає від вогню. За кожну годину гостя біля вашого вогню ви трохи вчитеся Кулінарії. Уночі темрява все одно приходить по героя, що стоїть без діла в таборі, утричі рідше; будь-хто поруч може долучитися до того бою через Поклик на допомогу.', '<strong>Sharing a fire.</strong> Other heroes in the same place see your burning camp in the Camp tab of their Cooking & camp window and can <strong>Sit at the fire</strong>: while they stay in that place they get the camp''s night rules too. You pick who may sit: everyone, your party, guild and friends (the default), or only you. Walking off or taking to the road gets a guest up. You learn a little Cooking for every hour a guest spends at your fire. At night the dark still comes for an idle hero at a camp, a third as often; anyone there can join that fight with Call for help.'),
  ('<strong>Camp gear.</strong> Pack one piece of each kind into your <strong>Camp kit</strong> (⛺ Pack in the bag, or the Camp tab of the Cooking & camp window, which also shows for each kind what you have, what the next tier does and where to get it): it leaves your bag and works at your own camp, for every guest at your fire too. Only the tier (1 to 10) counts. A <strong>Bedroll</strong> heals ×1.5 at your camp (×2 at tier 10); a <strong>Tent</strong> keeps the weather from adding gloom and takes 3% off the night per tier; a <strong>Roasting Spit</strong> (roast, fry), <strong>Camp Cauldron</strong> (boil, stew, brew) or <strong>Clay Oven</strong> (bake) makes those pots roll quality like in a Kitchen (55% of its bonus at tier 1, all of it at tier 10); <strong>Ward Stakes</strong> make the dark find you 7.5% less often per tier. The <strong>Hearth-Stone</strong> stops the gloom at your fire altogether. The Toolmaker sells tier 1 of each; the General Workshop makes tiers 1 to 10 (bedrolls by Tailoring, tents by Leatherworking, spits, cauldrons and ovens by Smithing, ward stakes by Woodworking). Hearth-Stones are found only in the last chest of a dungeon (10%, the first time you reach the bottom).', '<strong>Табірне спорядження.</strong> Покладіть по одній речі кожного виду у свій <strong>Табірний набір</strong> (⛺ Спакувати в торбі або на вкладці «Табір» у вікні «Кухня й табір», де для кожного виду видно, що у вас є, що дає наступний рівень і де його взяти): річ виходить із торби й працює у вашому власному таборі, і для кожного гостя біля вашого вогню теж. Важить лише рівень (від 1 до 10). <strong>Спальник</strong> лікує в таборі ×1,5 (×2 на рівні 10); <strong>Намет</strong> не дає погоді додавати морок і знімає 3% нічного мороку за рівень; <strong>Рожен</strong> (смажити на вогні, на пательні), <strong>Табірний казан</strong> (варити, тушкувати, заварювати) чи <strong>Глиняна піч</strong> (пекти) дають цим казанам якість, як на Кухні (55% її переваги на рівні 1, уся на рівні 10); <strong>Обережні кілки</strong> роблять так, що темрява знаходить вас на 7,5% рідше за рівень. <strong>Камінь вогнища</strong> зовсім зупиняє морок біля вашого вогню. Інструментар продає рівень 1 кожного виду; Загальна майстерня робить рівні від 1 до 10 (спальники — Кравецтво, намети — Шкірництво, рожни, казани й печі — Ковальство, обережні кілки — Деревообробка). Камені вогнища трапляються лише в останній скрині підземелля (10%, коли ви вперше дістаєтеся дна).', '<strong>Camp gear.</strong> Pack one piece of each kind into your <strong>Camp kit</strong> (⛺ Pack in the bag, or the Camp tab of the Cooking & camp window, which also shows for each kind what you have, what the next tier does and where to get it): it leaves your bag and works at your own camp, for every guest at your fire too. Only the tier (1 to 10) counts. A <strong>Bedroll</strong> heals ×1.5 at your camp (×2 at tier 10); a <strong>Tent</strong> keeps the weather from adding gloom and takes 3% off the night per tier; a <strong>Roasting Spit</strong> (roast, fry), <strong>Camp Cauldron</strong> (boil, stew, brew) or <strong>Clay Oven</strong> (bake) makes those pots roll quality like in a Kitchen (55% of its bonus at tier 1, all of it at tier 10); <strong>Ward Stakes</strong> make the dark find you 7.5% less often per tier. The <strong>Hearth-Stone</strong> stops the gloom at your fire altogether. The Toolmaker sells tier 1 of each; the General Workshop makes tiers 1 to 10 (bedrolls by Tailoring, tents by Leatherworking, spits, cauldrons and ovens by Smithing, ward stakes by Woodworking). Hearth-Stones are found only in the last chest of a dungeon (10%, the first time you reach the bottom).'),
  ('<strong>Cooking at camp.</strong> Every pot you cook at a burning camp (yours, or one you sit at) rolls quality a little better: a quarter of a Kitchen''s bonus, for every method but Raw. A spit, cauldron or clay oven in the kit raises its own methods to 55% at tier 1 and the full Kitchen bonus at tier 10.', '<strong>Готування в таборі.</strong> Кожен казан, зварений біля палаючого табору (свого або того, біля якого ви сидите), має трохи кращу якість: чверть переваги Кухні, для всіх способів, крім Сирого. Рожен, казан чи глиняна піч у наборі піднімають свої способи до 55% на 1-му рівні й до повної переваги Кухні на 10-му.', '<strong>Cooking at camp.</strong> Every pot you cook at a burning camp (yours, or one you sit at) rolls quality a little better: a quarter of a Kitchen''s bonus, for every method but Raw. A spit, cauldron or clay oven in the kit raises its own methods to 55% at tier 1 and the full Kitchen bonus at tier 10.'),
  ('<strong>Auto-eat.</strong> A switch on the Cook tab. With it on, when a fight starts and no meal is working you eat the strongest meal in your Larder, and when you start gathering with no drink working, the strongest drink. Auto-Battle eats too. It is off until you turn it on.', '<strong>Автоїжа.</strong> Перемикач на вкладці «Готувати». Коли він увімкнений і бій починається без діючої страви, ви з''їдаєте найсильнішу страву з Комори, а коли починаєте збирати без діючого напою, випиваєте найсильніший напій. Автобій теж їсть. Вимкнено, доки ви не ввімкнете.', '<strong>Auto-eat.</strong> A switch on the Cook tab. With it on, when a fight starts and no meal is working you eat the strongest meal in your Larder, and when you start gathering with no drink working, the strongest drink. Auto-Battle eats too. It is off until you turn it on.'),
  ('<strong>Where:</strong> anywhere. Open the Cooking & camp window (🍲 in the top bar, or key K) to cook over a <strong>campfire</strong> in the wild or a pot in any city street, or use the <strong>Kitchen</strong> in a city''s craft quarter. Every method and every tier works everywhere; only a fight or a journey stops you. A pot takes 6 seconds plus 2 per tier (a Chef''s pot''s Speed shortens it) and cooks while you do other things; the status line shows it, and Stop keeps the pots already done. The Master Cook teaches three lessons (learn faster, burn less, an extra portion now and then).', '<strong>Де:</strong> будь-де. Відкрийте вікно «Кухня й табір» (🍲 у верхній панелі або клавіша K), щоб готувати на <strong>багатті</strong> в диких краях чи в казані на будь-якій міській вулиці, або скористайтеся <strong>Кухнею</strong> в ремісничому кварталі міста. Кожен спосіб і кожен рівень працюють усюди; завадити може лише бій чи подорож. Казан готується 6 секунд плюс 2 за кожен рівень (Швидкість кухарського казана це скорочує) і вариться, поки ви робите інше; рядок стану показує його, а «Стоп» зберігає вже готові казани. Майстер-кухар навчає трьох уроків (швидше вчитися, рідше пригорає, часом зайва порція).', '<strong>Where:</strong> anywhere. Open the Cooking & camp window (🍲 in the top bar, or key K) to cook over a <strong>campfire</strong> in the wild or a pot in any city street, or use the <strong>Kitchen</strong> in a city''s craft quarter. Every method and every tier works everywhere; only a fight or a journey stops you. A pot takes 6 seconds plus 2 per tier (a Chef''s pot''s Speed shortens it) and cooks while you do other things; the status line shows it, and Stop keeps the pots already done. The Master Cook teaches three lessons (learn faster, burn less, an extra portion now and then).'),
  ('<strong>Eating:</strong> dishes go to your Larder (in the Kitchen and the Cooking & camp window, 🍲). One meal and one drink work at a time, for 30 to 90 minutes depending on strength: the meal in every fight, Auto-Battle too, the drink while you gather, craft, travel and camp. Eating another replaces the one in its slot.', '<strong>Їжа:</strong> страви йдуть до Комори страв (на Кухні та у вікні «Кухня й табір», 🍲). Водночас діють одна страва й один напій, від 30 до 90 хвилин залежно від сили: страва в кожному бою, також в Автобої, напій — коли ви збираєте, ремісничаєте, мандруєте й стоїте табором. Нова страва заміняє ту, що в її слоті.', '<strong>Eating:</strong> dishes go to your Larder (in the Kitchen and the Cooking & camp window, 🍲). One meal and one drink work at a time, for 30 to 90 minutes depending on strength: the meal in every fight, Auto-Battle too, the drink while you gather, craft, travel and camp. Eating another replaces the one in its slot.'),
  ('Cooking and camp: the pot, the Larder, your camp and its upgrades (key K)', 'Кухня й табір: казан, Комора, ваш табір і його покращення (клавіша K)', 'Cooking and camp: the pot, the Larder, your camp and its upgrades (key K)'),
  ('· camp fire bonus', '· перевага табірного вогню', '· camp fire bonus'),
  ('🍲 Cook and eat', '🍲 Готувати й їсти', '🍲 Cook and eat'),
  ('The pot, the Larder and your camp are in the Cooking & camp window (🍲 in the top bar, key K).', 'Казан, Комора й ваш табір тепер у вікні «Кухня й табір» (🍲 у верхній панелі, клавіша K).', 'The pot, the Larder and your camp are in the Cooking & camp window (🍲 in the top bar, key K).'),
  ('Make camp here with {0} logs of firewood.', 'Стати тут табором можна за {0} колод дров.', 'Make camp here with {0} logs of firewood.'),
  ('⛺ Open camp', '⛺ Відкрити табір', '⛺ Open camp'),
  ('Make camp, feed the fire, sit at others'' fires and upgrade your camp in the Cooking & camp window (🍲, key K).', 'Ставайте табором, підкладайте дрова, сідайте біля чужих вогнищ і покращуйте свій табір у вікні «Кухня й табір» (🍲, клавіша K).', 'Make camp, feed the fire, sit at others'' fires and upgrade your camp in the Cooking & camp window (🍲, key K).'),
  ('Gear: {0}', 'Спорядження: {0}', 'Gear: {0}'),
  ('{0} other fires burn here.', 'Тут горять інші вогнища: {0}.', '{0} other fires burn here.'),
  ('New 🍲 Cooking & camp window: a button in the top bar (or key K, or More on phones) opens it from anywhere. The Cook & eat tab holds the pot, the Larder, Hunger and Thirst. The Camp tab holds everything about your camp: making it, feeding the fire, who may sit at it, other fires in the place, and your camp upgrades. The Pouch and the sky window point there.', 'Нове вікно 🍲 «Кухня й табір»: кнопка у верхній панелі (або клавіша K, або «Більше» на телефоні) відкриває його будь-де. На вкладці «Готувати й їсти» казан, Комора, Голод і Спрага. На вкладці «Табір» усе про ваш табір: як стати табором, підкласти дров, хто може сідати біля вогню, інші вогнища в місці й покращення табору. Торбинка й вікно неба ведуть туди.', 'New 🍲 Cooking & camp window: a button in the top bar (or key K, or More on phones) opens it from anywhere. The Cook & eat tab holds the pot, the Larder, Hunger and Thirst. The Camp tab holds everything about your camp: making it, feeding the fire, who may sit at it, other fires in the place, and your camp upgrades. The Pouch and the sky window point there.'),
  ('Camp upgrades are easy to find now. For each kind of camp gear (bedroll, tent, spit, cauldron, clay oven, ward stakes, Hearth-Stone) the Camp tab shows what you have packed, what it does, what the next tier does and how to get it: the Toolmaker''s tier 1 with its price, and the General Workshop recipe for the next tier with your profession level and the materials you hold. In a city, buttons walk you to the Toolmaker or the workshop; standing there you can buy or craft right from the tab, and pack the result.', 'Покращення табору тепер легко знайти. Для кожного виду табірного спорядження (спальник, намет, рожен, казан, глиняна піч, обережні кілки, Камінь вогнища) вкладка «Табір» показує, що у вас спаковано, що воно дає, що дасть наступний рівень і як його здобути: 1-й рівень в Інструментаря з ціною та рецепт наступного рівня в Загальній майстерні з вашим рівнем професії й матеріалами, які у вас є. У місті кнопки ведуть до Інструментаря чи майстерні; стоячи там, можна купити чи виготовити просто з вкладки й спакувати результат.', 'Camp upgrades are easy to find now. For each kind of camp gear (bedroll, tent, spit, cauldron, clay oven, ward stakes, Hearth-Stone) the Camp tab shows what you have packed, what it does, what the next tier does and how to get it: the Toolmaker''s tier 1 with its price, and the General Workshop recipe for the next tier with your profession level and the materials you hold. In a city, buttons walk you to the Toolmaker or the workshop; standing there you can buy or craft right from the tab, and pack the result.'),
  ('Every burning camp is now a cooking fire: pots cooked there (yours, or one you sit at) roll quality a little better, a quarter of a Kitchen''s bonus for every method but Raw. A spit, cauldron or clay oven in the kit still raises its own methods up to the full Kitchen bonus.', 'Кожен палаючий табір тепер вогонь для готування: казани, зварені там (у вашому таборі чи біля якого ви сидите), мають трохи кращу якість, чверть переваги Кухні для всіх способів, крім Сирого. Рожен, казан чи глиняна піч у наборі, як і раніше, піднімають свої способи до повної переваги Кухні.', 'Every burning camp is now a cooking fire: pots cooked there (yours, or one you sit at) roll quality a little better, a quarter of a Kitchen''s bonus for every method but Raw. A spit, cauldron or clay oven in the kit still raises its own methods up to the full Kitchen bonus.'),
  ('Auto-eat (a switch on the Cook & eat tab, off until you turn it on): when a fight starts with no meal working, you eat the strongest meal in your Larder, and when you start gathering with no drink working, the strongest drink. Auto-Battle eats too.', 'Автоїжа (перемикач на вкладці «Готувати й їсти», вимкнена, доки ви її не ввімкнете): коли бій починається без діючої страви, ви з''їдаєте найсильнішу страву з Комори, а коли починаєте збирати без діючого напою, випиваєте найсильніший напій. Автобій теж їсть.', 'Auto-eat (a switch on the Cook & eat tab, off until you turn it on): when a fight starts with no meal working, you eat the strongest meal in your Larder, and when you start gathering with no drink working, the strongest drink. Auto-Battle eats too.'),
  ('You eat {0} from your Larder (auto-eat). It lasts {1} minutes.', 'Ви їсте {0} з Комори (автоїжа). Діє {1} хв.', 'You eat {0} from your Larder (auto-eat). It lasts {1} minutes.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.33.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
