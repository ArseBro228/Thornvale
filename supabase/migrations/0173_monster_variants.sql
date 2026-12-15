-- v0.22.20: monsters come in sizes and rarities.
--
-- Until now every Thorn Rat was the same Thorn Rat: the same health and the same blow in every fight.
-- From this patch each ordinary monster you meet is rolled when the fight starts:
--   * its health and its damage vary a little either way (combat_tune: var_hp_spread, var_dmg_spread);
--   * it has a size (small, normal, large, huge) and a rarity (common, uncommon, rare, epic, legendary).
--     Bigger and rarer ones have more health and hit harder, and pay more XP and gold; rarer ones also
--     drop gear more often. Sizes and rarities, their chances and their numbers are rows of the new
--     table monster_variants, so they can be tuned without a patch.
-- Bosses, guards, two-bar monsters and party fights are not rolled. The roll is kept on the fight
-- (battles.variant), which is what the client shows and what the reward is worked out from.
--
-- Auto-Battle's worked-out fights (0172) roll a fresh size and rarity for the pay of every win, so a
-- lucky legendary in the sample of real fights does not pay out again and again.
--
-- Also: Ukrainian for the interface texts of this patch. Needs 0172. Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The table of sizes and rarities
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.monster_variants (
  id        text primary key,
  axis      text not null check (axis in ('size', 'rarity')),
  sort      integer not null,
  weight    numeric not null check (weight >= 0),   -- chance = weight / sum of the weights allowed at the monster's level
  min_level integer not null default 1,             -- monsters below this level are never rolled this way
  hp        numeric not null default 1 check (hp > 0),
  dmg       numeric not null default 1 check (dmg > 0),
  pay       numeric not null default 1 check (pay >= 0),   -- XP and gold
  loot      numeric not null default 1 check (loot >= 0)   -- gear drop chance
);
alter table public.monster_variants enable row level security;
drop policy if exists monster_variants_read on public.monster_variants;
create policy monster_variants_read on public.monster_variants for select using (true);
grant select on public.monster_variants to anon, authenticated;

-- Kept on a re-run, so numbers tuned by hand are not overwritten.
insert into public.monster_variants (id, axis, sort, weight, min_level, hp, dmg, pay, loot) values
  ('small',     'size',   1, 20,   1, 0.80, 0.90, 0.90, 1),
  ('normal',    'size',   2, 55,   1, 1,    1,    1,    1),
  ('large',     'size',   3, 18,   1, 1.25, 1.10, 1.15, 1),
  ('huge',      'size',   4,  7,   4, 1.60, 1.20, 1.35, 1),
  ('common',    'rarity', 1, 78,   1, 1,    1,    1,    1),
  ('uncommon',  'rarity', 2, 15,   1, 1.25, 1.08, 1.40, 1.25),
  ('rare',      'rarity', 3, 5.5,  4, 1.60, 1.15, 2.00, 1.75),
  ('epic',      'rarity', 4, 1.3,  8, 2.20, 1.25, 3.50, 2.50),
  ('legendary', 'rarity', 5, 0.2, 12, 3.00, 1.35, 6.00, 4.00)
on conflict (id) do nothing;

insert into public.combat_tune (key, val, note) values
  ('var_hp_spread',  0.10, 'An ordinary monster''s health varies this much either way from fight to fight'),
  ('var_dmg_spread', 0.08, 'An ordinary monster''s damage varies this much either way from fight to fight')
on conflict (key) do nothing;

alter table public.battles add column if not exists variant jsonb;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. The roll
-- ---------------------------------------------------------------------------------------------------------------
-- {size, rar, hp, dmg, pay, loot}: one size and one rarity among those allowed at the monster's level,
-- with the small spread of health and damage worked into hp and dmg.
-- tv.mvar_force = 'size/rarity' fixes the result with no spread and no random numbers used (tests).
create or replace function public.mvar_roll(p_level integer) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  f text := nullif(current_setting('tv.mvar_force', true), '');
  sz public.monster_variants; rr public.monster_variants; x numeric; hs numeric; ds numeric;
begin
  if f is not null then
    select * into sz from public.monster_variants where axis = 'size' and id = split_part(f, '/', 1);
    select * into rr from public.monster_variants where axis = 'rarity' and id = split_part(f, '/', 2);
    return jsonb_build_object('size', coalesce(sz.id, 'normal'), 'rar', coalesce(rr.id, 'common'),
      'hp', round(coalesce(sz.hp, 1) * coalesce(rr.hp, 1), 3), 'dmg', round(coalesce(sz.dmg, 1) * coalesce(rr.dmg, 1), 3),
      'pay', round(coalesce(sz.pay, 1) * coalesce(rr.pay, 1), 3), 'loot', round(coalesce(sz.loot, 1) * coalesce(rr.loot, 1), 3));
  end if;
  x := random();
  select v.* into sz from (
    select mv.*, sum(mv.weight) over (order by mv.sort) as upto, sum(mv.weight) over () as total
      from public.monster_variants mv where mv.axis = 'size' and mv.min_level <= coalesce(p_level, 1)) v
   where x * v.total < v.upto order by v.sort limit 1;
  x := random();
  select v.* into rr from (
    select mv.*, sum(mv.weight) over (order by mv.sort) as upto, sum(mv.weight) over () as total
      from public.monster_variants mv where mv.axis = 'rarity' and mv.min_level <= coalesce(p_level, 1)) v
   where x * v.total < v.upto order by v.sort limit 1;
  hs := least(0.9, greatest(0, (select val from public.combat_tune where key = 'var_hp_spread')));
  ds := least(0.9, greatest(0, (select val from public.combat_tune where key = 'var_dmg_spread')));
  return jsonb_build_object('size', coalesce(sz.id, 'normal'), 'rar', coalesce(rr.id, 'common'),
    'hp', round(coalesce(sz.hp, 1) * coalesce(rr.hp, 1) * (1 + (random() * 2 - 1)::numeric * coalesce(hs, 0)), 3),
    'dmg', round(coalesce(sz.dmg, 1) * coalesce(rr.dmg, 1) * (1 + (random() * 2 - 1)::numeric * coalesce(ds, 0)), 3),
    'pay', round(coalesce(sz.pay, 1) * coalesce(rr.pay, 1), 3), 'loot', round(coalesce(sz.loot, 1) * coalesce(rr.loot, 1), 3));
end $$;

-- What the client shows on a monster's card: every size and rarity with its chance, and the spreads.
create or replace function public.monster_variants_info() returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'hp_spread', coalesce((select val from public.combat_tune where key = 'var_hp_spread'), 0),
    'dmg_spread', coalesce((select val from public.combat_tune where key = 'var_dmg_spread'), 0),
    'rows', (select coalesce(json_agg(json_build_object('id', v.id, 'axis', v.axis, 'weight', v.weight, 'min_level', v.min_level,
                                                        'hp', v.hp, 'dmg', v.dmg, 'pay', v.pay, 'loot', v.loot)
                                      order by v.axis desc, v.sort), '[]'::json)
               from public.monster_variants v where v.weight > 0));
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Every solo fight with an ordinary monster is rolled when it starts
-- ---------------------------------------------------------------------------------------------------------------
-- Runs after battle_mkit_on_insert (which sets up the monster's kit and pack) and before the triggers that
-- set the hero up. The pack's helpers keep their usual numbers: the roll is for the monster you attacked.
create or replace function public.battle_mvar_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  if new.variant is not null or new.character_id is null or new.kind not in ('normal', 'aggressive')
     or new.group_id is not null or new.settlement_id is not null
     or exists (select 1 from public.monsters m where m.id = new.monster_id and m.phase2 is not null) then
    return new;
  end if;
  v := public.mvar_roll(new.monster_level);
  new.variant := v;
  new.monster_hp := least(2000000000, greatest(1, round(new.monster_hp * (v ->> 'hp')::numeric)))::int;
  new.monster_max_hp := least(2000000000, greatest(1, round(new.monster_max_hp * (v ->> 'hp')::numeric)))::int;
  new.monster_atk := round(new.monster_atk * (v ->> 'dmg')::numeric, 2);
  if v ->> 'size' = 'small' then
    new.log := coalesce(new.log, '[]'::jsonb) || public.log_ev(1, 'monster', 'l_var_small', '[]'::jsonb,
      'This one is small: less health and a lighter blow than most of its kind.');
  elsif v ->> 'size' = 'large' then
    new.log := coalesce(new.log, '[]'::jsonb) || public.log_ev(1, 'monster', 'l_var_large', '[]'::jsonb,
      'This one is large: more health and a heavier blow than most of its kind.');
  elsif v ->> 'size' = 'huge' then
    new.log := coalesce(new.log, '[]'::jsonb) || public.log_ev(1, 'monster', 'l_var_huge', '[]'::jsonb,
      'This one is huge: far more health and a much heavier blow than most of its kind.');
  end if;
  if v ->> 'rar' = 'uncommon' then
    new.log := coalesce(new.log, '[]'::jsonb) || public.log_ev(1, 'monster', 'l_var_uncommon', '[]'::jsonb,
      'It is an uncommon one: tougher than usual, and worth more.');
  elsif v ->> 'rar' = 'rare' then
    new.log := coalesce(new.log, '[]'::jsonb) || public.log_ev(1, 'monster', 'l_var_rare', '[]'::jsonb,
      'It is a rare one: much tougher than usual, and worth twice as much.');
  elsif v ->> 'rar' = 'epic' then
    new.log := coalesce(new.log, '[]'::jsonb) || public.log_ev(1, 'monster', 'l_var_epic', '[]'::jsonb,
      'It is an epic one, and few have seen its like: far tougher than usual, and it pays several times over.');
  elsif v ->> 'rar' = 'legendary' then
    new.log := coalesce(new.log, '[]'::jsonb) || public.log_ev(1, 'monster', 'l_var_legendary', '[]'::jsonb,
      'It is a legendary one! Many times tougher than usual, and so is the reward.');
  end if;
  return new;
end $$;

drop trigger if exists battle_mvar_on_insert on public.battles;
create trigger battle_mvar_on_insert before insert on public.battles
  for each row execute function public.battle_mvar_on_insert();

-- ---------------------------------------------------------------------------------------------------------------
-- 4. What a win pays
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $$>= 2 then 1.5 else 1 end; inv_id bigint;$$,
  $$>= 2 then 1.5 else 1 end * coalesce((b.variant ->> 'pay')::numeric, 1) /* v02220 sizes and rarities */; inv_id bigint;$$);
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $$* (1 + public.hn(b, 'loot_pct')) * public.dungeon_mult(b.monster_id))$$,
  $$* (1 + public.hn(b, 'loot_pct')) * public.dungeon_mult(b.monster_id) * coalesce((b.variant ->> 'loot')::numeric, 1))$$);

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Auto-Battle's worked-out fights
-- ---------------------------------------------------------------------------------------------------------------
-- A sampled fight remembers what its own size and rarity paid ('vp'), so its XP can be brought back to a
-- plain monster's; every worked-out win then rolls a size and rarity of its own for XP, gold and gear.
select pg_temp.patch('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)'::regprocedure,
  $$'m', b.monster_id, 'st', b.status,$$,
  $$'m', b.monster_id, 'st', b.status, 'vp', nullif(coalesce((b.variant ->> 'pay')::numeric, 1), 1),$$);

select pg_temp.patch('public.auto_ff(uuid, timestamptz)'::regprocedure,
  $$uh int := 0; um int := 0; ar int := 0; lost jsonb; tl timestamptz;$$,
  $$uh int := 0; um int := 0; ar int := 0; lost jsonb; tl timestamptz;
  pays numeric[] := '{}'; loots numeric[] := '{}'; vr jsonb; vpay numeric;   /* v02220 sizes and rarities */$$);
select pg_temp.patch('public.auto_ff(uuid, timestamptz)'::regprocedure,
  $$    idx := idx || k; n := n + 1;$$,
  $$    idx := idx || k; n := n + 1;
    vr := case when f ->> 'st' = 'won' and exists (select 1 from public.monsters vm where vm.id = f ->> 'm' and vm.kind in ('normal', 'aggressive') and vm.phase2 is null)
               then public.mvar_roll((f -> 'g' ->> 0)::int) end;
    vpay := coalesce((vr ->> 'pay')::numeric, 1);
    pays := pays || vpay; loots := loots || coalesce((vr ->> 'loot')::numeric, 1);$$);
select pg_temp.patch('public.auto_ff(uuid, timestamptz)'::regprocedure,
  $$      xp_sum := xp_sum + (f ->> 'xp')::int;$$,
  $$      xp_sum := xp_sum + greatest(1, round((f ->> 'xp')::int * vpay / coalesce((f ->> 'vp')::numeric, 1)))::int;$$);
select pg_temp.patch('public.auto_ff(uuid, timestamptz)'::regprocedure,
  $$* (x.f -> 'g' ->> 1)::numeric + (x.f -> 'g' ->> 2)::numeric)$$,
  $$* (x.f -> 'g' ->> 1)::numeric * u.pay + (x.f -> 'g' ->> 2)::numeric)$$);
select pg_temp.patch('public.auto_ff(uuid, timestamptz)'::regprocedure,
  $$coalesce(max((x.f ->> 'bh')::int), 0) as bh
        from unnest(idx) u(i) cross join lateral (select s.sample -> u.i as f) x$$,
  $$coalesce(max((x.f ->> 'bh')::int), 0) as bh,
             coalesce(avg(u.loot) filter (where x.f ->> 'st' = 'won'), 1) as loot
        from unnest(idx, pays, loots) u(i, pay, loot) cross join lateral (select s.sample -> u.i as f) x$$);
select pg_temp.patch('public.auto_ff(uuid, timestamptz)'::regprocedure,
  $$perform public.auto_ff_wins(cid, s.id, r.m, r.won, (s.sample_ctx ->> 'loot_pct')::numeric);$$,
  $$perform public.auto_ff_wins(cid, s.id, r.m, r.won, (1 + coalesce((s.sample_ctx ->> 'loot_pct')::numeric, 0)) * r.loot - 1);$$);

-- ---------------------------------------------------------------------------------------------------------------
-- 6. Grants
-- ---------------------------------------------------------------------------------------------------------------
revoke all on function public.mvar_roll(integer), public.battle_mvar_on_insert() from public, anon, authenticated;
revoke all on function public.monster_variants_info() from public;
grant execute on function public.monster_variants_info() to anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 7. Ukrainian for the new texts of v0.22.20 (interface, guide, patch notes, fight log lines).
--    Only fills what is missing: a text already translated by hand stays as it is.
-- ---------------------------------------------------------------------------------------------------------------
with t(k, uk, src) as (values
  ('(+N bonus)', '(бонус +N)', '(+N bonus)'),
  ('(20 + 4 per level) a point counts half for everything but health, mana and bag slots, so spreading points pays.', '(20 + 4 за рівень) очко дає половину для всього, крім здоров''я, мани й місць у сумці, тож розподіляти очки між характеристиками вигідно.', '(20 + 4 per level) a point counts half for everything but health, mana and bag slots, so spreading points pays.'),
  (', gear drops {0}', ', шанс спорядження {0}', ', gear drops {0}'),
  (', ★ your class''s usual main attribute', ', ★ позначає звичну головну характеристику твого класу', ', ★ your class''s usual main attribute'),
  ('<strong>Auto-Battle</strong> meets them too, also in the time worked out while you were away. A strong one can beat a hero that only just wins its usual fights, which stops Auto-Battle: keep some margin, or set it to flee at low health.', '<strong>Автобій</strong> теж їх зустрічає, і в тому часі, що вираховується, поки тебе немає. Сильний монстр може здолати героя, який ледве виграє звичайні бої, і це зупиняє Автобій: май запас міцності або налаштуй втечу за низького здоров''я.', '<strong>Auto-Battle</strong> meets them too, also in the time worked out while you were away. A strong one can beat a hero that only just wins its usual fights, which stops Auto-Battle: keep some margin, or set it to flee at low health.'),
  ('<strong>Professions</strong> view: <em>Auto-Gathering efficiency</em> (units an hour for mining, woodcutting and herbalism at the best tier your skill opens, with time per attempt, find chance, haul and XP, and where the speed comes from), your Resource Bag, hide chance, every crafting level and the Master perks you hold.', 'Розділ <strong>Професії</strong>: <em>ефективність Автозбирання</em> (одиниць за годину для гірництва, лісорубства й травництва на найвищому ранзі, який відкриває твоя навичка, з часом на спробу, шансом знахідки, здобутком і досвідом, а також із поясненням, звідки береться швидкість), твоя Сумка ресурсів, шанс шкури, рівень кожного ремесла та переваги Майстрів, які ти маєш.', '<strong>Professions</strong> view: <em>Auto-Gathering efficiency</em> (units an hour for mining, woodcutting and herbalism at the best tier your skill opens, with time per attempt, find chance, haul and XP, and where the speed comes from), your Resource Bag, hide chance, every crafting level and the Master perks you hold.'),
  ('<strong>Rarity</strong>: Uncommon, Rare, Epic and Legendary monsters are tougher, hit harder, pay much more XP and gold and drop gear more often. About one in seven is Uncommon, one in twenty Rare, one in eighty Epic and one in five hundred Legendary.', '<strong>Рідкість</strong>: Незвичайні, Рідкісні, Епічні й Легендарні монстри міцніші, б''ють сильніше, дають значно більше досвіду й золота, і з них частіше випадає спорядження. Приблизно кожен сьомий Незвичайний, кожен двадцятий Рідкісний, кожен вісімдесятий Епічний і кожен п''ятисотий Легендарний.', '<strong>Rarity</strong>: Uncommon, Rare, Epic and Legendary monsters are tougher, hit harder, pay much more XP and gold and drop gear more often. About one in seven is Uncommon, one in twenty Rare, one in eighty Epic and one in five hundred Legendary.'),
  ('<strong>Size</strong>: Small (less health and damage, a little less reward), Large and Huge (more of all three). About one monster in five is small, one in five large and one in fifteen huge.', '<strong>Розмір</strong>: Малий (менше здоров''я й шкоди, трохи менша нагорода), Великий і Величезний (більше і того, і того, і того). Приблизно кожен п''ятий монстр малий, кожен п''ятий великий і кожен п''ятнадцятий величезний.', '<strong>Size</strong>: Small (less health and damage, a little less reward), Large and Huge (more of all three). About one monster in five is small, one in five large and one in fifteen huge.'),
  ('<strong>Stats</strong> view: the sheet also shows <em>Crit damage</em> (×2.00 before bonuses), <em>Spell damage</em> and <em>Skill damage</em> (added to magic abilities and to physical skills), <em>Magic</em>, <em>Skill</em> and <em>Global cooldowns</em>, and <em>Auto-Battle speed</em> (at most 40%).', 'Розділ <strong>Характеристики</strong>: зведення також показує <em>Критичну шкоду</em> (×2,00 до бонусів), <em>Шкоду заклять</em> і <em>Шкоду вмінь</em> (додаються до магічних здібностей і до фізичних умінь), <em>Магічне</em>, <em>Умінь</em> та <em>Загальне скорочення відновлення</em>, а також <em>Швидкість Автобою</em> (щонайбільше 40%).', '<strong>Stats</strong> view: the sheet also shows <em>Crit damage</em> (×2.00 before bonuses), <em>Spell damage</em> and <em>Skill damage</em> (added to magic abilities and to physical skills), <em>Magic</em>, <em>Skill</em> and <em>Global cooldowns</em>, and <em>Auto-Battle speed</em> (at most 40%).'),
  ('Attribute points to spend', 'Невитрачені очки характеристик', 'Attribute points to spend'),
  ('Badges beside a monster''s name in a fight show what you met, with its numbers under the health bar. The monster''s ⓘ card lists every size and rarity with its chance ("No two are alike"), and the guide has a new section in Combat.', 'Позначки біля імені монстра в бою показують, кого ти зустрів, а під смугою здоров''я видно його числа. Картка ⓘ монстра перелічує всі розміри й рідкості з їхніми шансами («Немає двох однакових»), а в посібнику, у розділі «Бій», з''явилася нова частина.', 'Badges beside a monster''s name in a fight show what you met, with its numbers under the health bar. The monster''s ⓘ card lists every size and rarity with its chance ("No two are alike"), and the guide has a new section in Combat.'),
  ('Bosses, monsters with two health bars, land and settlement guards and party fights are never rolled, and pack helpers keep their usual numbers.', 'Боси, монстри з двома смугами здоров''я, варта земель і поселень та бої загоном ніколи не змінюються, а помічники зі зграї мають свої звичайні числа.', 'Bosses, monsters with two health bars, land and settlement guards and party fights are never rolled, and pack helpers keep their usual numbers.'),
  ('Each one you meet has a little more or less', 'Кожен, кого ти зустрінеш, має трохи більше або менше', 'Each one you meet has a little more or less'),
  ('Each one you meet hits a little harder or softer', 'Кожен, кого ти зустрінеш, б''є трохи сильніше або слабше', 'Each one you meet hits a little harder or softer'),
  ('Each point: +0.3% dodge, +0.6% attack speed and +0.25% chance to strike twice. It adds no damage of its own.', 'Кожне очко: +0,3% ухилення, +0,6% швидкості атаки та +0,25% шансу вдарити двічі. Власної шкоди не додає.', 'Each point: +0.3% dodge, +0.6% attack speed and +0.25% chance to strike twice. It adds no damage of its own.'),
  ('Each point: +1.5 attack with bows, daggers, knuckles, lutes and quarterstaves (and a Monk''s bare fists), +0.25% critical chance and +0.1% accuracy.', 'Кожне очко: +1,5 атаки луками, кинджалами, кастетами, лютнями й бойовими палицями (і голими кулаками Монаха), +0,25% шансу критичного удару та +0,1% влучності.', 'Each point: +1.5 attack with bows, daggers, knuckles, lutes and quarterstaves (and a Monk''s bare fists), +0.25% critical chance and +0.1% accuracy.'),
  ('Each point: +1.5 attack with swords, axes, maces, hammers and polearms, +0.1% armor penetration, and +0.1% block with a shield in hand. Every 4 points: +1 armor. Every 5 points: +1 bag slot.', 'Кожне очко: +1,5 атаки мечами, сокирами, булавами, молотами й древковою зброєю, +0,1% пробиття броні та +0,1% блоку зі щитом у руці. Кожні 4 очки: +1 броні. Кожні 5 очок: +1 місце в сумці.', 'Each point: +1.5 attack with swords, axes, maces, hammers and polearms, +0.1% armor penetration, and +0.1% block with a shield in hand. Every 4 points: +1 armor. Every 5 points: +1 bag slot.'),
  ('Each point: +1.5 spell attack. Magic skills strike with it, and so do staves, wands, grimoires, scythes and totems. It gives nothing else.', 'Кожне очко: +1,5 магічної атаки. Нею б''ють магічні вміння, а також посохи, жезли, гримуари, коси й тотеми. Більше нічого не дає.', 'Each point: +1.5 spell attack. Magic skills strike with it, and so do staves, wands, grimoires, scythes and totems. It gives nothing else.'),
  ('Each point: +10 health and a little more health back each turn of a fight. Every 2 points: +1 armor. It also raises poison resistance.', 'Кожне очко: +10 здоров''я й трохи більше відновлення здоров''я щоходу в бою. Кожні 2 очки: +1 броні. Також підвищує опір отруті.', 'Each point: +10 health and a little more health back each turn of a fight. Every 2 points: +1 armor. It also raises poison resistance.'),
  ('Each point: +4 mana, +0.05% of your mana back each turn of a fight, and healing and shields of your own that are 0.4% stronger.', 'Кожне очко: +4 мани, +0,05% твоєї мани назад щоходу в бою, а твої власні лікування й щити сильніші на 0,4%.', 'Each point: +4 mana, +0.05% of your mana back each turn of a fight, and healing and shields of your own that are 0.4% stronger.'),
  ('Gear you cannot wear yet has a <strong>lock</strong> on its picture and a red tag with what it asks for (a level, or attribute points), in the bag, at shops and at the auction.', 'Спорядження, яке ти ще не можеш вдягнути, має <strong>замок</strong> на зображенні й червону позначку з тим, чого воно вимагає (рівень або очки характеристик): у сумці, в крамницях і на аукціоні.', 'Gear you cannot wear yet has a <strong>lock</strong> on its picture and a red tag with what it asks for (a level, or attribute points), in the bag, at shops and at the auction.'),
  ('Gear you cannot wear yet has a lock on its picture and a red tag that says what it asks for (a level or attribute points), in the bag, at shops and at the auction, instead of a small line of text.', 'Спорядження, яке ти ще не можеш вдягнути, має замок на зображенні й червону позначку з тим, чого воно вимагає (рівень або очки характеристик): у сумці, в крамницях і на аукціоні. Раніше про це казав лише дрібний рядок тексту.', 'Gear you cannot wear yet has a lock on its picture and a red tag that says what it asks for (a level or attribute points), in the bag, at shops and at the auction, instead of a small line of text.'),
  ('Hide the details', 'Сховати подробиці', 'Hide the details'),
  ('Huge', 'Величезний', 'Huge'),
  ('Huge and Rare monsters appear from level 4, Epic from level 8 and Legendary from level 12, so the first lands stay gentle.', 'Величезні й Рідкісні монстри трапляються з 4 рівня, Епічні з 8, а Легендарні з 12, тож перші землі лишаються лагідними.', 'Huge and Rare monsters appear from level 4, Epic from level 8 and Legendary from level 12, so the first lands stay gentle.'),
  ('Huge and Rare monsters appear from level 4, Epic from level 8 and Legendary from level 12. Bosses, monsters with two health bars, guards and party fights stay as they were. Auto-Battle meets the new monsters too, also in the time worked out while you were away, so a hero that only just wins its usual fights can now lose to a strong one.', 'Величезні й Рідкісні монстри трапляються з 4 рівня, Епічні з 8, а Легендарні з 12. Боси, монстри з двома смугами здоров''я, варта й бої загоном лишилися такими, як були. Автобій теж зустрічає нових монстрів, і в тому часі, що вираховується, поки тебе немає, тож герой, який ледве виграє звичайні бої, тепер може програти сильному монстрові.', 'Huge and Rare monsters appear from level 4, Epic from level 8 and Legendary from level 12. Bosses, monsters with two health bars, guards and party fights stay as they were. Auto-Battle meets the new monsters too, also in the time worked out while you were away, so a hero that only just wins its usual fights can now lose to a strong one.'),
  ('Large', 'Великий', 'Large'),
  ('Monsters of every size, and a tidier Hero screen', 'Монстри всіх розмірів і охайніший екран героя', 'Monsters of every size, and a tidier Hero screen'),
  ('No two are alike.', 'Немає двох однакових.', 'No two are alike.'),
  ('No two monsters are alike any more. Each ordinary monster and ambusher has a little more or less health (up to 10%) and hits a little harder or softer (up to 8%). Some are Small, Large or Huge, and some are of a rarer kind: Uncommon, Rare, Epic or Legendary. Bigger and rarer ones are tougher and hit harder, and they pay more XP and gold; rarer ones also drop gear more often.', 'Відтепер немає двох однакових монстрів. Кожен звичайний монстр і кожен засідник має трохи більше або менше здоров''я (до 10%) і б''є трохи сильніше або слабше (до 8%). Дехто буває Малим, Великим або Величезним, а дехто рідкіснішим: Незвичайним, Рідкісним, Епічним або Легендарним. Більші й рідкісніші монстри міцніші та б''ють сильніше, зате дають більше досвіду й золота; з рідкісніших ще й частіше випадає спорядження.', 'No two monsters are alike any more. Each ordinary monster and ambusher has a little more or less health (up to 10%) and hits a little harder or softer (up to 8%). Some are Small, Large or Huge, and some are of a rarer kind: Uncommon, Rare, Epic or Legendary. Bigger and rarer ones are tougher and hit harder, and they pay more XP and gold; rarer ones also drop gear more often.'),
  ('No two monsters are quite alike. Each ordinary monster and ambusher you meet has a little more or less health (up to 10%) and hits a little harder or softer (up to 8%) than its ⓘ card says. Some also come in another <strong>size</strong> or of a rarer <strong>kind</strong>, shown as badges beside its name in the fight.', 'Немає двох однакових монстрів. Кожен звичайний монстр і кожен засідник, якого ти зустрічаєш, має трохи більше або менше здоров''я (до 10%) і б''є трохи сильніше або слабше (до 8%), ніж сказано в його картці ⓘ. Дехто ще й буває іншого <strong>розміру</strong> або рідкіснішого <strong>різновиду</strong>: це видно з позначок біля імені в бою.', 'No two monsters are quite alike. Each ordinary monster and ambusher you meet has a little more or less health (up to 10%) and hits a little harder or softer (up to 8%) than its ⓘ card says. Some also come in another <strong>size</strong> or of a rarer <strong>kind</strong>, shown as badges beside its name in the fight.'),
  ('Not a usual one: health {0}, damage {1}, XP and gold {2}{3}.', 'Не такий, як усі: здоров''я {0}, шкода {1}, досвід і золото {2}{3}.', 'Not a usual one: health {0}, damage {1}, XP and gold {2}{3}.'),
  ('Passive points to spend', 'Невитрачені пасивні очки', 'Passive points to spend'),
  ('Points waiting to be spent are hard to miss. While you have attribute points, a big counter stays at the top of the Stats view and a green number sits on its button. The skill tree shows the points left on each of its tabs and in a green label beside them.', 'Невитрачені очки тепер важко не помітити. Поки ти маєш очки характеристик, вгорі розділу «Характеристики» тримається великий лічильник, а на його кнопці світиться зелене число. Дерево вмінь показує залишок очок на кожній своїй вкладці та в зеленій позначці поруч.', 'Points waiting to be spent are hard to miss. While you have attribute points, a big counter stays at the top of the Stats view and a green number sits on its button. The skill tree shows the points left on each of its tabs and in a green label beside them.'),
  ('Press + on an attribute. Spent points stay: only your class trainer in a city can reset them.', 'Натисни + біля характеристики. Витрачені очки лишаються: скинути їх може лише наставник твого класу в місті.', 'Press + on an attribute. Spent points stay: only your class trainer in a city can reset them.'),
  ('Professions', 'Професії', 'Professions'),
  ('Raises your resistance to fire, frost, lightning, shadow and arcane damage, and your tenacity: bleeding, burning, poison and roars on you are weaker, and you shake off seals and dazes more often.', 'Підвищує твій опір шкоді від вогню, морозу, блискавки, тіні й чарів, а також стійкість: кровотечі, опіки, отрута й реви діють на тебе слабше, а печаті й запаморочення ти скидаєш частіше.', 'Raises your resistance to fire, frost, lightning, shadow and arcane damage, and your tenacity: bleeding, burning, poison and roars on you are weaker, and you shake off seals and dazes more often.'),
  ('Show tags and exact numbers', 'Показати мітки й точні числа', 'Show tags and exact numbers'),
  ('Show what is to the left', 'Показати те, що ліворуч', 'Show what is to the left'),
  ('Show what is to the right', 'Показати те, що праворуч', 'Show what is to the right'),
  ('Size and rarity are rolled apart and multiply, so a Huge Rare one has both. Gear is the chance of an item drop. Weak monsters have fewer kinds. Auto-Battle meets them too.', 'Розмір і рідкість визначаються окремо й перемножуються, тож Величезний Рідкісний монстр має і те, і те. «Спорядження» означає шанс, що випаде предмет. Слабкі монстри мають менше різновидів. Автобій теж їх зустрічає.', 'Size and rarity are rolled apart and multiply, so a Huge Rare one has both. Gear is the chance of an item drop. Weak monsters have fewer kinds. Auto-Battle meets them too.'),
  ('Size and rarity are rolled apart and multiply: a Huge Rare boar has about two and a half times the health of a plain one and pays almost three times as much.', 'Розмір і рідкість визначаються окремо й перемножуються: Величезний Рідкісний кабан має приблизно у два з половиною рази більше здоров''я, ніж звичайний, і дає майже втричі більше.', 'Size and rarity are rolled apart and multiply: a Huge Rare boar has about two and a half times the health of a plain one and pays almost three times as much.'),
  ('Skill cards on the Skills tab are shorter: name, cost and what the skill does. Tap a card for its full numbers, tags and place in the tree.', 'Картки вмінь на вкладці «Уміння» стали коротшими: назва, ціна й те, що робить уміння. Торкнися картки, щоб побачити точні числа, мітки й місце в дереві.', 'Skill cards on the Skills tab are shorter: name, cost and what the skill does. Tap a card for its full numbers, tags and place in the tree.'),
  ('Skill tree filters are brighter: a chosen filter is filled with its colour, the nodes it matches glow and the rest fade further.', 'Фільтри дерева вмінь стали яскравішими: обраний фільтр залито його кольором, відповідні вузли світяться, а решта тьмяніє сильніше.', 'Skill tree filters are brighter: a chosen filter is filled with its colour, the nodes it matches glow and the rest fade further.'),
  ('Small', 'Малий', 'Small'),
  ('Subclass points to spend', 'Невитрачені очки підкласу', 'Subclass points to spend'),
  ('The Hero tab has five views in one row of buttons: <strong>Gear & bag</strong> (mannequin and bag), <strong>Stats</strong> (attributes, combat sheet, resistances, record), <strong>Professions</strong> (gathering and crafting), <strong>Materials</strong> (the Resource Bag) and <strong>Companions</strong>. On a phone the row shows icons, with the name on the open one; arrows at its edges mean it slides.', 'Вкладка «Герой» має п''ять розділів в одному ряду кнопок: <strong>Спорядження й сумка</strong> (манекен і сумка), <strong>Характеристики</strong> (характеристики, бойове зведення, опори, статистика), <strong>Професії</strong> (збирання й ремесла), <strong>Матеріали</strong> (Сумка ресурсів) і <strong>Супутники</strong>. На телефоні в ряду видно значки, а назву має лише відкритий розділ; стрілки по краях означають, що ряд гортається.', 'The Hero tab has five views in one row of buttons: <strong>Gear & bag</strong> (mannequin and bag), <strong>Stats</strong> (attributes, combat sheet, resistances, record), <strong>Professions</strong> (gathering and crafting), <strong>Materials</strong> (the Resource Bag) and <strong>Companions</strong>. On a phone the row shows icons, with the name on the open one; arrows at its edges mean it slides.'),
  ('The attribute descriptions are rewritten with what a point gives today, and the notes around them are shorter and correct.', 'Описи характеристик переписано: вони показують, що дає очко сьогодні, а пояснення поруч стали коротшими й правильними.', 'The attribute descriptions are rewritten with what a point gives today, and the notes around them are shorter and correct.'),
  ('The buttons at the top of the Hero screen are one compact row: Gear & bag, Stats, Professions, Materials and Companions. The second row (Combat and Professions) is gone: Professions is a view of its own. On phones the row shows icons with the name on the open one, arrows at the edges show that it slides, and nothing hides under it any more.', 'Кнопки вгорі екрана героя тепер стоять в одному компактному ряду: Спорядження й сумка, Характеристики, Професії, Матеріали й Супутники. Другого ряду (Бій і Професії) більше немає: Професії стали окремим розділом. На телефонах у ряду видно значки, назву має лише відкритий розділ, стрілки по краях показують, що ряд гортається, і під ним більше нічого не ховається.', 'The buttons at the top of the Hero screen are one compact row: Gear & bag, Stats, Professions, Materials and Companions. The second row (Combat and Professions) is gone: Professions is a view of its own. On phones the row shows icons with the name on the open one, arrows at the edges show that it slides, and nothing hides under it any more.'),
  ('The exact numbers and chances for a monster are on its ⓘ card under <strong>No two are alike</strong>.', 'Точні числа й шанси для монстра є в його картці ⓘ, у частині <strong>Немає двох однакових</strong>.', 'The exact numbers and chances for a monster are on its ⓘ card under <strong>No two are alike</strong>.'),
  ('The numbers above are the usual ones. Some come smaller, larger or of a rarer kind.', 'Числа вище показують звичайного монстра. Дехто буває меншим, більшим або рідкіснішим.', 'The numbers above are the usual ones. Some come smaller, larger or of a rarer kind.'),
  ('Ukrainian: counted words (1 очко, 3 очки, 7 очок) and dates now take the right form on devices whose own language is not Ukrainian.', 'Українська: слова після чисел (1 очко, 3 очки, 7 очок) і дати тепер мають правильну форму й на пристроях, де мова системи не українська.', 'Ukrainian: counted words (1 очко, 3 очки, 7 очок) and dates now take the right form on devices whose own language is not Ukrainian.'),
  ('Usual size', 'Звичайний розмір', 'Usual size'),
  ('XP, gold', 'Досвід, золото', 'XP, gold'),
  ('You can wear this from level {0}', 'Це можна вдягнути з {0} рівня', 'You can wear this from level {0}'),
  ('You cannot wear this yet', 'Ти ще не можеш це вдягнути', 'You cannot wear this yet'),
  ('You gain 5 points a level and spend them on the Hero tab''s Stats view with the + buttons. While points wait, a green number sits on the Stats tab and a counter stays at the top of the view. The Skills tab''s tree shows its own points the same way. Each attribute is shown as your own points plus what your gear adds, for example "Strength 20 (+5 from equipment) = 25". The ⚔ mark shows which attribute your weapon in hand strikes with.', 'Ти отримуєш 5 очок за рівень і витрачаєш їх кнопками + на вкладці «Герой», у розділі «Характеристики». Поки є невитрачені очки, на кнопці «Характеристики» світиться зелене число, а вгорі розділу тримається лічильник. Дерево на вкладці «Уміння» показує свої очки так само. Кожну характеристику показано як твої власні очки плюс те, що додає спорядження, наприклад «Сила 20 (+5 від спорядження) = 25». Позначка ⚔ показує, якою характеристикою б''є зброя в твоїй руці.', 'You gain 5 points a level and spend them on the Hero tab''s Stats view with the + buttons. While points wait, a green number sits on the Stats tab and a counter stays at the top of the view. The Skills tab''s tree shows its own points the same way. Each attribute is shown as your own points plus what your gear adds, for example "Strength 20 (+5 from equipment) = 25". The ⚔ mark shows which attribute your weapon in hand strikes with.'),
  ('You get 5 more with every level.', 'З кожним рівнем ти отримуєш ще 5.', 'You get 5 more with every level.'),
  ('You need {0} to wear this', 'Щоб це вдягнути, потрібно: {0}', 'You need {0} to wear this'),
  ('attribute point to spend|attribute points to spend', 'вільне очко характеристик|вільні очки характеристик|вільних очок характеристик|вільного очка характеристик', 'attribute point to spend|attribute points to spend'),
  ('comes from your armor (gear armor, 1 per 2 Vitality, 1 per 4 Strength, armor nodes of the skill tree): armor ÷ (armor + 40 + 8 × level), slower past 60%. Resolve raises fire, frost, lightning, shadow and arcane; Vitality raises poison. Gear and your race can add more; past 75% a resistance rises slowly and never reaches 100%.', 'залежить від твоєї броні (броня спорядження, 1 за кожні 2 Витривалості, 1 за кожні 4 Сили, вузли броні в дереві вмінь): броня ÷ (броня + 40 + 8 × рівень), понад 60% росте повільніше. Рішучість підвищує опір вогню, морозу, блискавці, тіні й чарам; Витривалість підвищує опір отруті. Спорядження й раса можуть додати ще; понад 75% опір росте повільно й ніколи не сягає 100%.', 'comes from your armor (gear armor, 1 per 2 Vitality, 1 per 4 Strength, armor nodes of the skill tree): armor ÷ (armor + 40 + 8 × level), slower past 60%. Resolve raises fire, frost, lightning, shadow and arcane; Vitality raises poison. Gear and your race can add more; past 75% a resistance rises slowly and never reaches 100%.'),
  ('gear drops {0}', 'шанс спорядження {0}', 'gear drops {0}'),
  ('health {0} · damage {1} · XP and gold {2}', 'здоров''я {0} · шкода {1} · досвід і золото {2}', 'health {0} · damage {1} · XP and gold {2}'),
  ('is what worn gear, the skill tree, your race and your side add (broken gear adds nothing). Past', 'показує те, що додають вдягнене спорядження, дерево вмінь, твоя раса й твоя сторона (зламане спорядження не додає нічого). Понад', 'is what worn gear, the skill tree, your race and your side add (broken gear adds nothing). Past'),
  ('of fights', 'боїв', 'of fights'),
  ('point to spend|points to spend', 'вільне очко|вільні очки|вільних очок|вільного очка', 'point to spend|points to spend'),
  ('{0} on', 'увімкнено: {0}', '{0} on'),
  ('⚔ marks the attribute your weapon in hand strikes with{0}. The big number is your own points;', '⚔ позначає характеристику, якою б''є зброя в твоїй руці{0}. Велике число показує твої власні очки;', '⚔ marks the attribute your weapon in hand strikes with{0}. The big number is your own points;'),
  ('🎲 Sizes and rarities', '🎲 Розміри й рідкість', '🎲 Sizes and rarities'),
  ('🔒 Equip', '🔒 Вдягнути', '🔒 Equip')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.22.20 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

with t(k, uk, src) as (values
  ('l_var_epic', 'Це епічний монстр, яких мало хто бачив: набагато міцніший за звичайного, і платить у кілька разів більше.', 'It is an epic one, and few have seen its like: far tougher than usual, and it pays several times over.'),
  ('l_var_huge', 'Цей величезний: набагато більше здоров''я й значно важчий удар, ніж у більшості таких.', 'This one is huge: far more health and a much heavier blow than most of its kind.'),
  ('l_var_large', 'Цей великий: більше здоров''я й важчий удар, ніж у більшості таких.', 'This one is large: more health and a heavier blow than most of its kind.'),
  ('l_var_legendary', 'Це легендарний монстр! У багато разів міцніший за звичайного, і нагорода йому під стать.', 'It is a legendary one! Many times tougher than usual, and so is the reward.'),
  ('l_var_rare', 'Це рідкісний монстр: значно міцніший за звичайного й вартий удвічі більше.', 'It is a rare one: much tougher than usual, and worth twice as much.'),
  ('l_var_small', 'Цей малий: менше здоров''я й легший удар, ніж у більшості таких.', 'This one is small: less health and a lighter blow than most of its kind.'),
  ('l_var_uncommon', 'Це незвичайний монстр: міцніший за звичайного й вартий більше.', 'It is an uncommon one: tougher than usual, and worth more.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.22.20 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
