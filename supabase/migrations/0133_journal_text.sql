-- v0.19.5: journal lines (adventure_log) are whole sentences (Arsen, 2026-12-13: "Also in journal").
--
-- Many journal lines were glued from English pieces: format('%s defeated %s%s ...', 'You' / 'Your party',
-- 'a ' / '', ...), plural endings ('item%s' + 's'), optional tails (' and equipped it'). A translator only
-- sees the template, so the pieces stayed English in every other language. Each such line is now one of a
-- few complete templates with only names and numbers as values. The English text players see is the same
-- (or better: loot shows "Junk"/"Common" like the rest of the game instead of the id 'trash').
-- Longer lines with optional parts (crafting, gathering) became separate short sentences, which the
-- client translates one by one. Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------- fights
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
$a$format('%s defeated %s%s (lv %s) in %s turns. +%s XP, +%s gold.',
        case when b.group_id is not null then 'Your party' else 'You' end,
        case when b.kind = 'boss' or b.monster_name like 'The %' then '' else 'a ' end,
        b.monster_name, b.monster_level, b.turn, b.xp, b.gold)$a$,
$b$case when b.group_id is not null then
          case when b.kind = 'boss' or b.monster_name like 'The %'
               then format('Your party defeated %s (lv %s) in %s turns. +%s XP, +%s gold.', b.monster_name, b.monster_level, b.turn, b.xp, b.gold)
               else format('Your party defeated a %s (lv %s) in %s turns. +%s XP, +%s gold.', b.monster_name, b.monster_level, b.turn, b.xp, b.gold) end
        else
          case when b.kind = 'boss' or b.monster_name like 'The %'
               then format('You defeated %s (lv %s) in %s turns. +%s XP, +%s gold.', b.monster_name, b.monster_level, b.turn, b.xp, b.gold)
               else format('You defeated a %s (lv %s) in %s turns. +%s XP, +%s gold.', b.monster_name, b.monster_level, b.turn, b.xp, b.gold) end
        end$b$);

select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
$a$format('Loot: %s (%s%s).', public.inv_name(inv, loot),
        coalesce(inv.rarity, loot.rarity),
        case when jsonb_typeof(inv.bonus) = 'object' and inv.bonus <> '{}'::jsonb
             then format(', %s bonus', (select count(*) from jsonb_object_keys(inv.bonus))) else '' end)$a$,
$b$case when jsonb_typeof(inv.bonus) = 'object' and inv.bonus <> '{}'::jsonb
        then format('Loot: %s (%s, bonuses: %s).', public.inv_name(inv, loot), public.rarity_label(coalesce(inv.rarity, loot.rarity)),
                    (select count(*) from jsonb_object_keys(inv.bonus)))
        else format('Loot: %s (%s).', public.inv_name(inv, loot), public.rarity_label(coalesce(inv.rarity, loot.rarity))) end$b$);

-- ---------------------------------------------------------------- offline Auto-Battle summary
select pg_temp.patch('public.sync_core_v0166()'::regprocedure,
$a$format('Auto-combat: %s %s, %s won%s. +%s XP, +%s gold.',
      fights, case when fights = 1 then 'fight' else 'fights' end, wins,
      case when ambushes > 0 then format(', %s ambush%s', ambushes, case when ambushes = 1 then '' else 'es' end) else '' end,
      xp, gold)$a$,
$b$case when ambushes > 0
           then format('Auto-combat: fights %s, won %s, ambushes %s. +%s XP, +%s gold.', fights, wins, ambushes, xp, gold)
           else format('Auto-combat: fights %s, won %s. +%s XP, +%s gold.', fights, wins, xp, gold) end$b$);

select pg_temp.patch('public.party_auto_release(uuid,bigint,text)'::regprocedure,
$a$format('Group Auto-Battle is over (%s): %s %s, %s won. +%s XP, +%s gold for you.',
        case why when 'defeat' then 'the group was beaten' when 'stopped' then 'stopped by the leader'
                 when 'left' then 'you left' when 'alone' then 'too few members left'
                 when 'offline' then 'nobody came back for too long' else why end,
        a.fights, case when a.fights = 1 then 'fight' else 'fights' end, a.won, a.xp, a.gold)$a$,
$b$case why
        when 'defeat' then format('Group Auto-Battle is over: the group was beaten. Fights %s, won %s. +%s XP, +%s gold for you.', a.fights, a.won, a.xp, a.gold)
        when 'stopped' then format('Group Auto-Battle is over: stopped by the leader. Fights %s, won %s. +%s XP, +%s gold for you.', a.fights, a.won, a.xp, a.gold)
        when 'left' then format('Group Auto-Battle is over: you left. Fights %s, won %s. +%s XP, +%s gold for you.', a.fights, a.won, a.xp, a.gold)
        when 'alone' then format('Group Auto-Battle is over: too few members left. Fights %s, won %s. +%s XP, +%s gold for you.', a.fights, a.won, a.xp, a.gold)
        when 'offline' then format('Group Auto-Battle is over: nobody came back for too long. Fights %s, won %s. +%s XP, +%s gold for you.', a.fights, a.won, a.xp, a.gold)
        else format('Group Auto-Battle is over. Fights %s, won %s. +%s XP, +%s gold for you.', a.fights, a.won, a.xp, a.gold) end$b$);

select pg_temp.patch('public.party_auto_start(text,jsonb)'::regprocedure,
$a$format('%s starts Group Auto-Battle against %s. You fight as %s.', c.name, m.name,
        case public.group_style(mid) ->> 'role' when 'support' then 'support' when 'tank' then 'defender' else 'damage dealer' end)$a$,
$b$case public.group_style(mid) ->> 'role'
          when 'support' then format('%s starts Group Auto-Battle against %s. You fight as support.', c.name, m.name)
          when 'tank' then format('%s starts Group Auto-Battle against %s. You fight as defender.', c.name, m.name)
          else format('%s starts Group Auto-Battle against %s. You fight as damage dealer.', c.name, m.name) end$b$);

-- ---------------------------------------------------------------- selling, buying, dismantling
select pg_temp.patch('public.sell_items(bigint[])'::regprocedure,
$a$format('Sold %s item%s to the Junk Dealer for %s gold.', n, case when n = 1 then '' else 's' end, g)$a$,
$b$format('Sold to the Junk Dealer for %s gold (items: %s).', g, n)$b$);

select pg_temp.patch('public.junk_sell_bulk(bigint[],jsonb,jsonb)'::regprocedure,
$a$case when n_i > 0 then format('%s item%s', n_i, case when n_i = 1 then '' else 's' end) end,
      case when n_r > 0 then format('%s material%s', n_r, case when n_r = 1 then '' else 's' end) end,
      case when n_c > 0 then format('%s consumable%s', n_c, case when n_c = 1 then '' else 's' end) end]$a$,
$b$case when n_i > 0 then format('items: %s', n_i) end,
      case when n_r > 0 then format('materials: %s', n_r) end,
      case when n_c > 0 then format('consumables: %s', n_c) end]$b$);

select pg_temp.patch('public.dismantle_items(bigint[])'::regprocedure,
$a$format('You take %s item%s apart: %s.', n, case when n = 1 then '' else 's' end, public.res_text(total))$a$,
$b$format('You take items apart (%s): %s.', n, public.res_text(total))$b$);

select pg_temp.patch('public.buy_item_untaxed(text,integer)'::regprocedure,
$a$format('You bought %s%s for %s gold.',
    case when n > 1 then n || ' x ' else '' end, t.name, total)$a$,
$b$case when n > 1 then format('You bought %s × %s for %s gold.', n, t.name, total)
         else format('You bought %s for %s gold.', t.name, total) end$b$);

select pg_temp.patch('public.admin_give_item(uuid,text,integer,boolean,text,text,boolean,jsonb)'::regprocedure,
$a$format('The keepers of Thornvale gave you %s%s.',
                                                case when p_count > 1 then p_count || ' x ' else '' end,
                                                case when p_random then t.name else first_name end)$a$,
$b$case when p_count > 1
                                                then format('The keepers of Thornvale gave you %s × %s.', p_count, case when p_random then t.name else first_name end)
                                                else format('The keepers of Thornvale gave you %s.', case when p_random then t.name else first_name end) end$b$);

-- ---------------------------------------------------------------- skills, classes, perks
select pg_temp.patch('public.learn_skill(text)'::regprocedure,
$a$format('You learned %s%s.', s.name,
    case when used < public.skill_slots(c.level) then ' and equipped it' else '. Equip it on the Skills tab' end)$a$,
$b$case when used < public.skill_slots(c.level) then format('You learned %s and equipped it.', s.name)
         else format('You learned %s. Equip it on the Skills tab.', s.name) end$b$);

select pg_temp.patch('public.initiate_class(uuid,text)'::regprocedure,
$a$format(
    'You are now %s. Your stats are set to the %s base and %s stat point%s are yours to spend again. Your skill tree is empty and ready.',
    public.class_a(cls), public.class_name(cls), refund, case when refund = 1 then '' else 's' end)$a$,
$b$format(
    'You are now %s. Your stats are set to the %s base, and your stat points are yours to spend again (%s). Your skill tree is empty and ready.',
    public.class_a(cls), public.class_name(cls), refund)$b$);

select pg_temp.patch('public.refund_perk(text)'::regprocedure,
$a$format('You gave back %s%s.', p.name, case when cost > 0 then format(' (%s gold)', cost) else '' end)$a$,
$b$case when cost > 0 then format('You gave back %s (%s gold).', p.name, cost) else format('You gave back %s.', p.name) end$b$);

-- ---------------------------------------------------------------- crafting
select pg_temp.patch('public.craft_now(text,integer)'::regprocedure,
$a$back, case when extra > 0 then format(' and made %s extra', extra) else '' end));$a$,
$b$back) || case when extra > 0 then format(' It made %s extra.', extra) else '' end);$b$);
select pg_temp.patch('public.craft_now(text,integer)'::regprocedure,
$a$format('Your %s saved you %s gold%s.',$a$,
$b$format('Your %s saved you %s gold.',$b$);

select pg_temp.patch('public.craft_untaxed(text,integer)'::regprocedure,
$a$format('%s%s: %s of %s came out%s%s%s%s.', r.name, case when aim is not null then format(' (aiming for %s)', public.rarity_label(aim)) else '' end, ok, n,
      case when exc > 0 then format(', %s exceptional', exc) else '' end,
      case when failed > 0 then format(', %s failed', failed) else '' end,
      case when junk > 0 then format(' (%s left as junk)', junk) else '' end,
      case when saved > 0 then format(', materials kept for %s', saved) else '' end)$a$,
$b$format('%s: %s of %s came out.', r.name, ok, n)
      || case when aim is not null then format(' Aimed for %s.', public.rarity_label(aim)) else '' end
      || case when exc > 0 then format(' Exceptional: %s.', exc) else '' end
      || case when failed > 0 then format(' Failed: %s.', failed) else '' end
      || case when junk > 0 then format(' Left as junk: %s.', junk) else '' end
      || case when saved > 0 then format(' Materials kept: %s.', saved) else '' end$b$);

-- ---------------------------------------------------------------- gathering
create or replace function public.gather_summary(run jsonb, p_why text)
 returns text
 language plpgsql
 stable
 set search_path to 'public'
as $function$
declare haul text; tries int := coalesce((run ->> 'tries')::int, 0); hits int := coalesce((run ->> 'hits')::int, 0);
begin
  select string_agg(format('%s × %s', e.value, r.name), ', ' order by r.sort) into haul
    from jsonb_each_text(coalesce(run -> 'res', '{}'::jsonb)) e join public.resources r on r.id = e.key;
  return case p_why when 'full' then 'Your Resource Bag is full. You stop gathering. ' when 'stop' then 'You stop gathering. ' else '' end
      || case when haul is null then format('You come away empty-handed. Attempts: %s.', tries)
              else format('You gathered %s. Attempts: %s, with a find: %s.', haul, tries, hits) end;
end $function$;

-- ---------------------------------------------------------------- travel, hiring, building, raids, PvP, mounts
select pg_temp.patch('public.journey_leg_untolled(uuid,text,timestamp with time zone)'::regprocedure,
$a$format('You %s for %s.', case when ms = 0 then 'set out' else 'ride out' end, r.name)$a$,
$b$case when ms = 0 then format('You set out for %s.', r.name) else format('You ride out for %s.', r.name) end$b$);

select pg_temp.patch('public.tavern_hire(text)'::regprocedure,
$a$format('You hired %s the %s for %s gold.%s', nm, m.name, cost,
    case when act then ' They will fight at your side.' else ' They wait at the tavern until you call them.' end)$a$,
$b$case when act then format('You hired %s the %s for %s gold. They will fight at your side.', nm, m.name, cost)
         else format('You hired %s the %s for %s gold. They wait at the tavern until you call them.', nm, m.name, cost) end$b$);

select pg_temp.patch('public.city_build_give(bigint,text,text,bigint,text)'::regprocedure,
$a$format('You bring %s %s for the %s in %s%s.', n, nm, f.name, s.name,
    case when p_from = 'store' then ' (from the guild)' else '' end)$a$,
$b$case when p_from = 'store' then format('You bring %s × %s for the %s in %s (from the guild).', n, nm, f.name, s.name)
         else format('You bring %s × %s for the %s in %s.', n, nm, f.name, s.name) end$b$);

select pg_temp.patch('public.battle_raid_result()'::regprocedure,
$a$format('You plundered %s and carried off %s gold%s.', s.name, amt,
        case when got > 0 then format(' and %s goods', got) else '' end)$a$,
$b$case when got > 0 then format('You plundered %s and carried off %s gold and %s goods.', s.name, amt, got)
             else format('You plundered %s and carried off %s gold.', s.name, amt) end$b$);

select pg_temp.patch('public.pvp_challenge(uuid,integer)'::regprocedure,
$a$format('%s challenges %s to a fight%s! Answer under "Heroes here" within 3 minutes.',
    public.pvp_names(a), case when cardinality(b) > 1 then 'your party' else 'you' end,
    case when st > 0 then format(' for %s gold each', st) else '' end)$a$,
$b$case when cardinality(b) > 1 then
      case when st > 0 then format('%s challenges your party to a fight for %s gold each! Answer under "Heroes here" within 3 minutes.', public.pvp_names(a), st)
           else format('%s challenges your party to a fight! Answer under "Heroes here" within 3 minutes.', public.pvp_names(a)) end
    else
      case when st > 0 then format('%s challenges you to a fight for %s gold each! Answer under "Heroes here" within 3 minutes.', public.pvp_names(a), st)
           else format('%s challenges you to a fight! Answer under "Heroes here" within 3 minutes.', public.pvp_names(a)) end
    end$b$);

select pg_temp.patch('public.train_mount(text)'::regprocedure,
$a$format('Hobb trains your %s: %s %s for %s gold.', t.name,
    case p_track when 'gait' then 'gait' when 'bags' then 'saddlebags' else 'barding' end, lvl + 1, cost)$a$,
$b$case p_track
      when 'gait' then format('Hobb trains your %s: gait %s for %s gold.', t.name, lvl + 1, cost)
      when 'bags' then format('Hobb trains your %s: saddlebags %s for %s gold.', t.name, lvl + 1, cost)
      else format('Hobb trains your %s: barding %s for %s gold.', t.name, lvl + 1, cost) end$b$);

-- ---------------------------------------------------------------- translations
-- Ukrainian and Russian for every text added in v0.19.4 and v0.19.5 (generated by scripts/tr-0133.mjs).
-- Rows an admin already wrote are kept. Ukrainian goes to whichever language is Ukrainian (made in the
-- Localization tab, so its code may differ); nothing is created if there is none.
with t(en, uk, ru) as (values
  (' (dismantled)', ' (розібрано)', ' (разобрано)'),
  ('rule|rules', 'правило|правила|правил|правила', 'правило|правила|правил|правила'),
  ('Simple mode replaces your {0} {1} with one rarity level. Your protections stay. Go on?', 'Простий режим замінить ваші {0} {1} одним рівнем рідкісності. Захист лишиться. Продовжити?', 'Простой режим заменит ваши {0} {1} одним уровнем редкости. Защита останется. Продолжить?'),
  ('item|items', 'предмет|предмети|предметів|предмета', 'предмет|предмета|предметов|предмета'),
  ('Dismantle these {0} {1} from your bag now, into {2}? This can''t be undone.', 'Розібрати ці {0} {1} із сумки зараз на {2}? Це не можна скасувати.', 'Разобрать эти {0} {1} из сумки сейчас на {2}? Это нельзя отменить.'),
  ('Your bag was full, so {0} {1} that no rule dismantles stayed on the ground.', 'Сумка була повна, тож {0} {1}, яких не розбирає жодне правило, лишилися на землі.', 'Сумка была полна, поэтому {0} {1}, которые не разбирает ни одно правило, остались на земле.'),
  (' or ', ' або ', ' или '),
  ('Back to the {0} base. {1} spent {2} come back to spend on the Hero tab.', 'Назад до бази {0}. Витрачені {1} {2} повертаються, їх можна знову розподілити на вкладці «Герой».', 'Назад к базе {0}. Потраченные {1} {2} возвращаются, их можно снова распределить на вкладке «Герой».'),
  ('All {0} passive {1} back, and you can pick a new specialization.', 'Усі {0} пасивні {1} повертаються, і можна обрати нову спеціалізацію.', 'Все {0} пассивные {1} возвращаются, и можно выбрать новую специализацию.'),
  ('use|uses', 'використання|використання|використань|використання', 'использование|использования|использований|использования'),
  ('{0} per fight from each slot, carries', '{0} за бій з кожного слота, вміщує', '{0} за бой из каждого слота, вмещает'),
  ('level|levels', 'рівень|рівні|рівнів|рівня', 'уровень|уровня|уровней|уровня'),
  ('Behind you by {0} {1}: at {2}% strength.', 'Відстає від вас на {0} {1}: сила {2}%.', 'Отстаёт от вас на {0} {1}: сила {2}%.'),
  (', {0} armor', ', броня {0}', ', броня {0}'),
  ('line|lines', 'рядок|рядки|рядків|рядка', 'строка|строки|строк|строки'),
  (': {0} {1} per enchant, rolls +{2}%.', ': {0} {1} за зачарування, кидки +{2}%.', ': {0} {1} за зачарование, броски +{2}%.'),
  ('stat|stats', 'характеристика|характеристики|характеристик|характеристики', 'характеристика|характеристики|характеристик|характеристики'),
  ('{0} random {1}, each rolled 50-100% of its best.', '{0} випадкові {1}, кожна 50–100% від найкращого значення.', '{0} случайные {1}, каждая 50–100% от лучшего значения.'),
  ('Pick up to {0} {1}; each rolls 75-100% of its best (shown).', 'Оберіть до {0} {1}; кожна випадає на 75–100% від найкращого (показано).', 'Выберите до {0} {1}; каждая выпадает на 75–100% от лучшего (показано).'),
  ('turn|turns', 'хід|ходи|ходів|ходу', 'ход|хода|ходов|хода'),
  ('{0} is losing interest: it slinks away in {1} more {2}, and you get nothing.', '{0} втрачає інтерес: ще {1} {2}, і воно втече, а ви нічого не отримаєте.', '{0} теряет интерес: ещё {1} {2}, и оно сбежит, а вы ничего не получите.'),
  ('special attack in {0} {1}', 'особлива атака через {0} {1}', 'особая атака через {0} {1}'),
  ('Your hands are full', 'Руки зайняті', 'Руки заняты'),
  (' Your first advance of a fight is a charge: one extra step.', ' Перший наступ у бою — це ривок: на крок більше.', ' Первое сближение в бою — рывок: на шаг больше.'),
  (' and loose a parting shot at {0}%', ' і робить прощальний постріл на {0}%', ' и делает прощальный выстрел на {0}%'),
  ('ignores {0} of physical resistance', 'ігнорує {0} фізичного опору', 'игнорирует {0} физического сопротивления'),
  ('brace strike {0}', 'удар з упору {0}', 'удар с упора {0}'),
  ('opens {0} {1} further', 'відкривається на {0} {1} далі', 'открывается на {0} {1} дальше'),
  ('parting shot {0}', 'прощальний постріл {0}', 'прощальный выстрел {0}'),
  ('spell damage', 'шкода закляттями', 'урон заклинаниями'),
  ('no basic attack', 'без звичайної атаки', 'без обычной атаки'),
  ('+{0}% armor', '+{0}% броні', '+{0}% брони'),
  ('Dismantle {0} {1} into {2}?', 'Розібрати {0} {1} на {2}?', 'Разобрать {0} {1} на {2}?'),
  ('Sell {0} {1} for {2} gold?', 'Продати {0} {1} за {2} золота?', 'Продать {0} {1} за {2} золота?'),
  ('bonus|bonuses', 'бонус|бонуси|бонусів|бонуса', 'бонус|бонуса|бонусов|бонуса'),
  ('done', 'готово', 'готово'),
  ('material|materials', 'матеріал|матеріали|матеріалів|матеріалу', 'материал|материала|материалов|материала'),
  ('consumable|consumables', 'витратний предмет|витратні предмети|витратних предметів|витратного предмета', 'расходник|расходника|расходников|расходника'),
  ('failures −{0}', 'невдачі −{0}', 'неудачи −{0}'),
  ('exceptional +{0}', 'виняткові +{0}', 'исключительные +{0}'),
  ('materials kept {0}', 'збережено матеріалів {0}', 'сохранено материалов {0}'),
  ('speed +{0}', 'швидкість +{0}', 'скорость +{0}'),
  ('{0} {1} apart · your reach {2}, theirs {3}. {4}', 'відстань {0} {1} · ваша досяжність {2}, їхня {3}. {4}', 'расстояние {0} {1} · ваша досягаемость {2}, их {3}. {4}'),
  ('Ready in {0} {1}', 'Готово через {0} {1}', 'Готово через {0} {1}'),
  ('{0} (defenders)', '{0} (захисники)', '{0} (защитники)'),
  ('Has just shaken off a stun and cannot be stunned for {0} more {1}', 'Щойно отямилося від оглушення, і ще {0} {1} його не можна оглушити', 'Только что оправилось от оглушения, и ещё {0} {1} его нельзя оглушить'),
  ('arrow|arrows', 'стріла|стріли|стріл|стріли', 'стрела|стрелы|стрел|стрелы'),
  ('{0} would go by this rule', '{0} піде за цим правилом', '{0} уйдёт по этому правилу'),
  ('Hire {0} {1} for {2}? {3} gold now, then {4} gold a day from the treasury for the whole garrison.', 'Найняти {0} {1} для {2}? {3} золота зараз, далі {4} золота на день зі скарбниці за весь гарнізон.', 'Нанять {0} {1} для {2}? {3} золота сейчас, затем {4} золота в день из казны за весь гарнизон.'),
  ('pt|pts', 'оч.|оч.|оч.|оч.', 'оч.|оч.|оч.|оч.'),
  ('node|nodes', 'вузол|вузли|вузлів|вузла', 'узел|узла|узлов|узла'),
  ('passive point|passive points', 'пасивне очко|пасивні очки|пасивних очок|пасивного очка', 'пассивное очко|пассивных очка|пассивных очков|пассивного очка'),
  ('subclass point|subclass points', 'очко підкласу|очки підкласу|очок підкласу|очка підкласу', 'очко подкласса|очка подкласса|очков подкласса|очка подкласса'),
  ('{0} skill {1}', '{0} {1} вмінь', '{0} {1} умений'),
  ('Tome|Tomes', 'Фоліант|Фоліанти|Фоліантів|Фоліанта', 'Фолиант|Фолианта|Фолиантов|Фолианта'),
  ('You have {0} Ancient {1}.', 'У вас {0} Стародавній {1}.', 'У вас {0} Древний {1}.'),
  (' · {0} skill {1}', ' · {0} {1} вмінь', ' · {0} {1} умений'),
  ('{0} (level {1})', '{0} (рівень {1})', '{0} (уровень {1})'),
  ('thing|things', 'річ|речі|речей|речі', 'вещь|вещи|вещей|вещи'),
  ('{0} new {1} to ask', 'нових питань: {0} ({1})', 'новых вопросов: {0} ({1})'),
  ('Below the level the pattern asks for: 25% + 7% for every missing level, at most 95%. ', 'Нижче рівня, якого вимагає креслення: 25% + 7% за кожен рівень, якого бракує, щонайбільше 95%. ', 'Ниже уровня, который требует чертёж: 25% + 7% за каждый недостающий уровень, не больше 95%. '),
  ('Aiming for {0}: each step above the pattern''s rarity multiplies the chance to come out by 45% (a little better for every level you are above the pattern). ', 'Ціль — {0}: кожен щабель понад рідкісність креслення множить шанс на успіх на 45% (трохи краще за кожен ваш рівень понад креслення). ', 'Цель — {0}: каждая ступень выше редкости чертежа умножает шанс на успех на 45% (чуть лучше за каждый ваш уровень выше чертежа). '),
  ('piece', 'штука', 'штука'),
  ('pieces', 'штук', 'штук'),
  ('{0} {1} (tier {2})', '{0} {1} (ступінь {2})', '{0} {1} (ступень {2})'),
  ('city', 'місто', 'город'),
  ('boss|bosses', 'бос|боси|босів|боса', 'босс|босса|боссов|босса'),
  ('monster|monsters', 'чудовисько|чудовиська|чудовиськ|чудовиська', 'чудовище|чудовища|чудовищ|чудовища'),
  ('{0} more bag {1} would be dismantled', 'Ще {0} {1} із сумки буде розібрано', 'Ещё {0} {1} из сумки будет разобрано'),
  (', plain', ', простий', ', простой'),
  (', {0}+ lv below', ', на {0}+ рів. нижче', ', на {0}+ ур. ниже'),
  (' · shift in {0}', ' · зміна через {0}', ' · смена через {0}'),
  ('Sold {0} {1} for {2} gold.', 'Продано {0} {1} за {2} золота.', 'Продано {0} {1} за {2} золота.'),
  ('Dismantled {0} {1}: {2}.', 'Розібрано {0} {1}: {2}.', 'Разобрано {0} {1}: {2}.'),
  ('{0}, lv {1}+: {2} a win{3}', '{0}, рів. {1}+: {2} за перемогу{3}', '{0}, ур. {1}+: {2} за победу{3}'),
  ('{0}: {1}, {2} gold{3}', '{0}: {1}, {2} золота{3}', '{0}: {1}, {2} золота{3}'),
  ('{0} (no category)', '{0} (без категорії)', '{0} (без категории)'),
  ('Even more of the game translated', 'Ще більше гри перекладено', 'Ещё больше игры переведено'),
  ('More of the game follows your language: counts now use each language''s own plural forms ("5 turns", "7 monsters", arrows, steps, points), and many remaining English bits are translatable: skill facts on the Skills list, land labels on the map, gathering tiers and tools, requirement lists ("and"), skill damage lines and about 80 more.', 'Ще більше гри говорить вашою мовою: числа тепер мають власні форми множини кожної мови («5 ходів», «7 чудовиськ», стріли, кроки, очки), і багато англійських залишків тепер можна перекласти: властивості вмінь у списку вмінь, підписи земель на мапі, ступені та знаряддя збирання, списки вимог («і»), рядки шкоди вмінь і ще близько 80.', 'Ещё больше игры говорит на вашем языке: числа теперь в собственных формах множественного числа каждого языка («5 ходов», «7 чудовищ», стрелы, шаги, очки), и многие английские остатки теперь можно перевести: свойства умений в списке умений, подписи земель на карте, ступени и инструменты сбора, списки требований («и»), строки урона умений и ещё около 80.'),
  ('{0} enchantment {1} per item', '{0} {1} зачарування на предмет', '{0} {1} зачарования на предмет'),
  ('with at most {0} bonus {1}', 'щонайбільше {0} бонусних {1}', 'не больше {0} бонусных {1}'),
  ('{0} hits × {1} of attack, {2}{3}', '{0} удари × {1} атаки, {2}{3}', '{0} удара × {1} атаки, {2}{3}'),
  ('{0} of attack, {1}{2}', '{0} атаки, {1}{2}', '{0} атаки, {1}{2}'),
  (' (≈ {0} a turn)', ' (≈ {0} за хід)', ' (≈ {0} за ход)'),
  ('{0} {1} before it is ready again', 'ще {0} {1} до готовності', 'ещё {0} {1} до готовности'),
  ('skill damage +{0}', 'шкода вмінь +{0}', 'урон умений +{0}'),
  ('armor +{0}', 'броня +{0}', 'броня +{0}'),
  ('+{0} chance of a hide', '+{0} до шансу на шкуру', '+{0} к шансу на шкуру'),
  ('{0} chance of +1 unit per find', '{0} шанс на +1 одиницю за знахідку', '{0} шанс на +1 единицу за находку'),
  ('item quality +{0}', 'якість предметів +{0}', 'качество предметов +{0}'),
  ('+{0} {1} damage', '+{0} шкоди: {1}', '+{0} урона: {1}'),
  ('pickaxe', 'кайло', 'кирка'),
  ('woodaxe', 'сокира', 'топор'),
  ('logs', 'колоди', 'брёвна'),
  ('sickle', 'серп', 'серп'),
  ('herbs', 'трави', 'травы'),
  ('crit chance', 'шанс критичного удару', 'шанс крита'),
  ('{0} challenges you to a fight for {1} gold each! Answer under "Heroes here" within 3 minutes.', '{0} викликає вас на бій зі ставкою {1} золота з кожного! Відповідайте в розділі «Герої поруч» протягом 3 хвилин.', '{0} вызывает вас на бой со ставкой {1} золота с каждого! Ответьте в разделе «Герои рядом» в течение 3 минут.'),
  ('{0} challenges you to a fight! Answer under "Heroes here" within 3 minutes.', '{0} викликає вас на бій! Відповідайте в розділі «Герої поруч» протягом 3 хвилин.', '{0} вызывает вас на бой! Ответьте в разделе «Герои рядом» в течение 3 минут.'),
  ('{0} challenges your party to a fight for {1} gold each! Answer under "Heroes here" within 3 minutes.', '{0} викликає ваш загін на бій зі ставкою {1} золота з кожного! Відповідайте в розділі «Герої поруч» протягом 3 хвилин.', '{0} вызывает ваш отряд на бой со ставкой {1} золота с каждого! Ответьте в разделе «Герои рядом» в течение 3 минут.'),
  ('{0} challenges your party to a fight! Answer under "Heroes here" within 3 minutes.', '{0} викликає ваш загін на бій! Відповідайте в розділі «Герої поруч» протягом 3 хвилин.', '{0} вызывает ваш отряд на бой! Ответьте в разделе «Герои рядом» в течение 3 минут.'),
  ('{0} starts Group Auto-Battle against {1}. You fight as damage dealer.', '{0} починає груповий автобій проти: {1}. Ваша роль — завдавати шкоди.', '{0} начинает групповой автобой против: {1}. Ваша роль — наносить урон.'),
  ('{0} starts Group Auto-Battle against {1}. You fight as defender.', '{0} починає груповий автобій проти: {1}. Ваша роль — захисник.', '{0} начинает групповой автобой против: {1}. Ваша роль — защитник.'),
  ('{0} starts Group Auto-Battle against {1}. You fight as support.', '{0} починає груповий автобій проти: {1}. Ваша роль — підтримка.', '{0} начинает групповой автобой против: {1}. Ваша роль — поддержка.'),
  ('{0}: {1} of {2} came out.', '{0}: вдалося {1} з {2}.', '{0}: получилось {1} из {2}.'),
  ('Aimed for {0}.', 'Ціль: {0}.', 'Цель: {0}.'),
  ('Auto-combat: fights {0}, won {1}, ambushes {2}. +{3} XP, +{4} gold.', 'Автобій: боїв {0}, перемог {1}, засідок {2}. +{3} досвіду, +{4} золота.', 'Автобой: боёв {0}, побед {1}, засад {2}. +{3} опыта, +{4} золота.'),
  ('Auto-combat: fights {0}, won {1}. +{2} XP, +{3} gold.', 'Автобій: боїв {0}, перемог {1}. +{2} досвіду, +{3} золота.', 'Автобой: боёв {0}, побед {1}. +{2} опыта, +{3} золота.'),
  ('consumables: {0}', 'витратних предметів: {0}', 'расходников: {0}'),
  ('Exceptional: {0}.', 'Виняткових: {0}.', 'Исключительных: {0}.'),
  ('Failed: {0}.', 'Невдач: {0}.', 'Неудач: {0}.'),
  ('Group Auto-Battle is over: nobody came back for too long. Fights {0}, won {1}. +{2} XP, +{3} gold for you.', 'Груповий автобій завершено: надто довго ніхто не повертався. Боїв {0}, перемог {1}. Вам +{2} досвіду, +{3} золота.', 'Групповой автобой окончен: слишком долго никто не возвращался. Боёв {0}, побед {1}. Вам +{2} опыта, +{3} золота.'),
  ('Group Auto-Battle is over: stopped by the leader. Fights {0}, won {1}. +{2} XP, +{3} gold for you.', 'Груповий автобій завершено: ватажок зупинив його. Боїв {0}, перемог {1}. Вам +{2} досвіду, +{3} золота.', 'Групповой автобой окончен: его остановил лидер. Боёв {0}, побед {1}. Вам +{2} опыта, +{3} золота.'),
  ('Group Auto-Battle is over: the group was beaten. Fights {0}, won {1}. +{2} XP, +{3} gold for you.', 'Груповий автобій завершено: загін переможено. Боїв {0}, перемог {1}. Вам +{2} досвіду, +{3} золота.', 'Групповой автобой окончен: отряд побеждён. Боёв {0}, побед {1}. Вам +{2} опыта, +{3} золота.'),
  ('Group Auto-Battle is over: too few members left. Fights {0}, won {1}. +{2} XP, +{3} gold for you.', 'Груповий автобій завершено: лишилося замало учасників. Боїв {0}, перемог {1}. Вам +{2} досвіду, +{3} золота.', 'Групповой автобой окончен: осталось слишком мало участников. Боёв {0}, побед {1}. Вам +{2} опыта, +{3} золота.'),
  ('Group Auto-Battle is over: you left. Fights {0}, won {1}. +{2} XP, +{3} gold for you.', 'Груповий автобій завершено: ви вийшли. Боїв {0}, перемог {1}. Вам +{2} досвіду, +{3} золота.', 'Групповой автобой окончен: вы вышли. Боёв {0}, побед {1}. Вам +{2} опыта, +{3} золота.'),
  ('Group Auto-Battle is over. Fights {0}, won {1}. +{2} XP, +{3} gold for you.', 'Груповий автобій завершено. Боїв {0}, перемог {1}. Вам +{2} досвіду, +{3} золота.', 'Групповой автобой окончен. Боёв {0}, побед {1}. Вам +{2} опыта, +{3} золота.'),
  ('Hobb trains your {0}: barding {1} for {2} gold.', 'Гобб тренує вашого коня ({0}): обладунок {1} за {2} золота.', 'Хобб тренирует вашего коня ({0}): доспех {1} за {2} золота.'),
  ('Hobb trains your {0}: gait {1} for {2} gold.', 'Гобб тренує вашого коня ({0}): хода {1} за {2} золота.', 'Хобб тренирует вашего коня ({0}): ход {1} за {2} золота.'),
  ('Hobb trains your {0}: saddlebags {1} for {2} gold.', 'Гобб тренує вашого коня ({0}): сідельні сумки {1} за {2} золота.', 'Хобб тренирует вашего коня ({0}): седельные сумки {1} за {2} золота.'),
  ('It made {0} extra.', 'Зроблено ще {0} понад план.', 'Сделано ещё {0} сверх плана.'),
  ('items: {0}', 'предметів: {0}', 'предметов: {0}'),
  ('Left as junk: {0}.', 'Вийшло мотлохом: {0}.', 'Вышло хламом: {0}.'),
  ('Loot: {0} ({1}, bonuses: {2}).', 'Здобич: {0} ({1}, бонусів: {2}).', 'Добыча: {0} ({1}, бонусов: {2}).'),
  ('Loot: {0} ({1}).', 'Здобич: {0} ({1}).', 'Добыча: {0} ({1}).'),
  ('Materials kept: {0}.', 'Матеріали збережено: {0}.', 'Материалы сохранены: {0}.'),
  ('materials: {0}', 'матеріалів: {0}', 'материалов: {0}'),
  ('Sold to the Junk Dealer for {0} gold (items: {1}).', 'Продано Лахмітникові за {0} золота (предметів: {1}).', 'Продано Старьёвщику за {0} золота (предметов: {1}).'),
  ('The keepers of Thornvale gave you {0} × {1}.', 'Хранителі Торнвейлу дали вам {0} × {1}.', 'Хранители Торнвейла дали вам {0} × {1}.'),
  ('The keepers of Thornvale gave you {0}.', 'Хранителі Торнвейлу дали вам {0}.', 'Хранители Торнвейла дали вам {0}.'),
  ('You are now {0}. Your stats are set to the {1} base, and your stat points are yours to spend again ({2}). Your skill tree is empty and ready.', 'Тепер ви — {0}. Характеристики скинуто до бази класу {1}, а очки характеристик можна розподілити знову ({2}). Дерево вмінь порожнє й готове.', 'Теперь вы — {0}. Характеристики сброшены к базе класса {1}, а очки характеристик можно распределить снова ({2}). Древо умений пустое и готово.'),
  ('You bought {0} × {1} for {2} gold.', 'Ви купили {0} × {1} за {2} золота.', 'Вы купили {0} × {1} за {2} золота.'),
  ('You bought {0} for {1} gold.', 'Ви купили {0} за {1} золота.', 'Вы купили {0} за {1} золота.'),
  ('You bring {0} × {1} for the {2} in {3} (from the guild).', 'Ви приносите {0} × {1} для будови «{2}» у {3} (з гільдії).', 'Вы приносите {0} × {1} для постройки «{2}» в {3} (из гильдии).'),
  ('You bring {0} × {1} for the {2} in {3}.', 'Ви приносите {0} × {1} для будови «{2}» у {3}.', 'Вы приносите {0} × {1} для постройки «{2}» в {3}.'),
  ('You come away empty-handed. Attempts: {0}.', 'Ви йдете з порожніми руками. Спроб: {0}.', 'Вы уходите с пустыми руками. Попыток: {0}.'),
  ('You defeated {0} (lv {1}) in {2} turns. +{3} XP, +{4} gold.', 'Ви перемогли: {0} (рів. {1}), ходів: {2}. +{3} досвіду, +{4} золота.', 'Вы победили: {0} (ур. {1}), ходов: {2}. +{3} опыта, +{4} золота.'),
  ('You defeated a {0} (lv {1}) in {2} turns. +{3} XP, +{4} gold.', 'Ви перемогли: {0} (рів. {1}), ходів: {2}. +{3} досвіду, +{4} золота.', 'Вы победили: {0} (ур. {1}), ходов: {2}. +{3} опыта, +{4} золота.'),
  ('You gathered {0}. Attempts: {1}, with a find: {2}.', 'Ви зібрали {0}. Спроб: {1}, вдалих: {2}.', 'Вы собрали {0}. Попыток: {1}, удачных: {2}.'),
  ('You gave back {0} ({1} gold).', 'Ви повернули {0} ({1} золота).', 'Вы вернули {0} ({1} золота).'),
  ('You gave back {0}.', 'Ви повернули {0}.', 'Вы вернули {0}.'),
  ('You hired {0} the {1} for {2} gold. They wait at the tavern until you call them.', 'Ви найняли: {0}, {1}, за {2} золота. Чекатиме в таверні, доки ви не покличете.', 'Вы наняли: {0}, {1}, за {2} золота. Будет ждать в таверне, пока вы не позовёте.'),
  ('You hired {0} the {1} for {2} gold. They will fight at your side.', 'Ви найняли: {0}, {1}, за {2} золота. Битиметься пліч-о-пліч із вами.', 'Вы наняли: {0}, {1}, за {2} золота. Будет сражаться бок о бок с вами.'),
  ('You learned {0} and equipped it.', 'Ви вивчили «{0}» і взяли його в набір.', 'Вы изучили «{0}» и взяли его в набор.'),
  ('You learned {0}. Equip it on the Skills tab.', 'Ви вивчили «{0}». Додайте його в набір на вкладці «Вміння».', 'Вы изучили «{0}». Добавьте его в набор на вкладке «Умения».'),
  ('You plundered {0} and carried off {1} gold and {2} goods.', 'Ви пограбували {0} і винесли {1} золота та {2} товарів.', 'Вы разграбили {0} и унесли {1} золота и {2} товаров.'),
  ('You plundered {0} and carried off {1} gold.', 'Ви пограбували {0} і винесли {1} золота.', 'Вы разграбили {0} и унесли {1} золота.'),
  ('You ride out for {0}.', 'Ви вирушаєте верхи до: {0}.', 'Вы отправляетесь верхом в: {0}.'),
  ('You set out for {0}.', 'Ви вирушаєте до: {0}.', 'Вы отправляетесь в: {0}.'),
  ('You take items apart ({0}): {1}.', 'Ви розбираєте предмети ({0}): {1}.', 'Вы разбираете предметы ({0}): {1}.'),
  ('Your {0} saved you {1} gold.', 'Ваш інструмент ({0}) заощадив вам {1} золота.', 'Ваш инструмент ({0}) сэкономил вам {1} золота.'),
  ('Your party defeated {0} (lv {1}) in {2} turns. +{3} XP, +{4} gold.', 'Ваш загін переміг: {0} (рів. {1}), ходів: {2}. +{3} досвіду, +{4} золота.', 'Ваш отряд победил: {0} (ур. {1}), ходов: {2}. +{3} опыта, +{4} золота.'),
  ('Your party defeated a {0} (lv {1}) in {2} turns. +{3} XP, +{4} gold.', 'Ваш загін переміг: {0} (рів. {1}), ходів: {2}. +{3} досвіду, +{4} золота.', 'Ваш отряд победил: {0} (ур. {1}), ходов: {2}. +{3} опыта, +{4} золота.'),
  ('Journal in your language', 'Журнал вашою мовою', 'Журнал на вашем языке'),
  ('The Journal now speaks your language: wins, loot, Auto-Battle summaries, crafting, gathering, buying and selling, hiring, travel and challenges are written as whole sentences that can be translated, instead of English pieces glued together. Loot also shows its rarity the way the rest of the game does (Junk, Common...).', 'Журнал тепер говорить вашою мовою: перемоги, здобич, підсумки автобою, ремесло, збирання, купівля й продаж, наймання, подорожі та виклики записано цілими реченнями, які можна перекласти, а не склеєно з англійських шматків. Здобич також показує рідкісність так само, як решта гри (мотлох, звичайне...).', 'Журнал теперь говорит на вашем языке: победы, добыча, итоги автобоя, ремесло, сбор, покупка и продажа, наём, путешествия и вызовы записаны целыми предложениями, которые можно перевести, а не склеены из английских кусков. Добыча также показывает редкость так же, как остальная игра (хлам, обычное...).'),
  ('Ukrainian and Russian now have every text added in the last two updates, including the skill facts (cooldown, damage, damage over time) and the map''s monster counts.', 'Українська й російська тепер мають усі тексти, додані в двох останніх оновленнях, зокрема властивості вмінь (перезарядка, шкода, поступова дія) і кількість чудовиськ на мапі.', 'Украинский и русский теперь содержат все тексты, добавленные в двух последних обновлениях, включая свойства умений (перезарядка, урон, урон со временем) и число чудовищ на карте.')
), langs(code, col) as (
  select code, 'uk' from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
  union select code, 'ru' from public.languages where code = 'ru'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.en, case l.col when 'uk' then t.uk else t.ru end, t.en, 'v0.19.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
