-- v0.27.0: Farming weak monsters pays far less. Re-runnable. Needs 0201.
--
-- Arsen (2026-12-16): a level 20 hero with about x15 reward bonuses made 205,238 XP and 322,165 gold in 2 h 11 min of
-- Auto-Battle against a level 10 Cave Troll. That much should take a level 50 monster and 3 to 4 hours.
--
-- * Level gap, now for XP AND gold: a monster up to 2 levels below you pays in full; each level further below
--   pays 25% less than the one before (x0.75 per level: 3 below 75%, 5 below 42%, 8 below 18%, 10 below 10%,
--   15 below 2.4%). No floor any more (it was 10% for XP and gold had no gap at all). A monster above you still
--   pays 8% more per level, up to +40%, now for gold too.
-- * Gear drops from monsters below you: the chance falls with the square root of that (10 below: 32%).
--   Materials, quests and kill counts are untouched.
-- * XP and gold bonuses have a knee (no cap): up to +50% they count in full; past it they keep growing, more
--   slowly (soft_log): +100% counts as +85%, +300% as +140%, +1400% as +217%. Ashcross's neutral-land bonus
--   is added before the knee.
-- * Offline fast-forward uses the same rules: gold is rerolled from the sample with the new factor, XP comes from
--   the sampled fights, and every open Auto-Battle sample is cleared so old pay is not carried over.
-- All numbers are guesses to tune (combat_tune reward_knee, reward_gap_step).

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;       -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Dials and curves
-- ---------------------------------------------------------------------------------------------------------------
-- Dials in combat_tune, so they can be tuned without a migration (the client mirrors them in src/lib/types.ts).
insert into public.combat_tune (key, val, note) values
  ('reward_knee', 0.5, 'XP and gold bonuses count in full up to this, then grow like soft_log'),
  ('reward_gap_step', 0.75, 'XP and gold x this per level a monster is below the hero, past the first 2 levels')
on conflict (key) do nothing;
create or replace function public.reward_knee() returns numeric language sql stable as $$ select public.ct('reward_knee') $$;
create or replace function public.reward_gap_step() returns numeric language sql stable as $$ select public.ct('reward_gap_step') $$;

-- XP/gold bonus after the knee (input and output are fractions: 1.0 = +100%).
create or replace function public.reward_bonus(x numeric) returns numeric language sql stable as $$
  select public.soft_log(coalesce(x, 0), public.reward_knee())
$$;

-- Level gap for XP and gold (same name as before so every caller keeps working).
create or replace function public.xp_gap(hero_lvl integer, mon_lvl integer) returns numeric language sql stable as $$
  select case when hero_lvl - mon_lvl > 2 then power(public.reward_gap_step(), hero_lvl - mon_lvl - 2)::numeric
              when mon_lvl > hero_lvl then least(1.4, 1 + 0.08 * (mon_lvl - hero_lvl))
              else 1 end
$$;

-- Gear drop chance from monsters below you: only the falloff part, softened.
create or replace function public.drop_gap(hero_lvl integer, mon_lvl integer) returns numeric language sql stable as $$
  select least(1, sqrt(public.xp_gap(hero_lvl, mon_lvl)))
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- Fights (battle_conclude): XP bonus knee, gold bonus knee + gap, drop chance gap
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.battle_conclude(battles)'::regprocedure,
  $a$* (1 + public.hn(b, 'xp_pct') + coalesce(public.neutral_bonus(c.id, 'neutral_xp_pct'), 0))$a$,
  $b$* (1 + public.reward_bonus(public.hn(b, 'xp_pct') + coalesce(public.neutral_bonus(c.id, 'neutral_xp_pct'), 0)))  /* v0270 */$b$);

select pg_temp.patch('public.battle_conclude(battles)'::regprocedure,
  $a$* (1 + public.hn(b, 'gold_pct') + coalesce(public.neutral_bonus(c.id, 'neutral_gold_pct'), 0)) * coalesce(b.gold_share, 1));$a$,
  $b$* (1 + public.reward_bonus(public.hn(b, 'gold_pct') + coalesce(public.neutral_bonus(c.id, 'neutral_gold_pct'), 0)))
                    * public.xp_gap(c.level, b.monster_level) * coalesce(b.gold_share, 1));  /* v0270 gold gap */$b$);

select pg_temp.patch('public.battle_conclude(battles)'::regprocedure,
  $a$* coalesce(nullif(current_setting('tv.farm_eff', true), '')::numeric, 1))$a$,
  $b$* coalesce(nullif(current_setting('tv.farm_eff', true), '')::numeric, 1) * public.drop_gap(c.level, b.monster_level))  /* v0270 */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Offline fast-forward: the gold factor in the sample carries the knee and the gap; drops get the gap
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.auto_sample_add(uuid,battles,timestamp with time zone,timestamp with time zone,jsonb)'::regprocedure,
  $a$1 + public.hn(b, 'gold_pct') + coalesce(public.neutral_bonus(cid, 'neutral_gold_pct'), 0)) end,$a$,
  $b$(1 + public.reward_bonus(public.hn(b, 'gold_pct') + coalesce(public.neutral_bonus(cid, 'neutral_gold_pct'), 0)))
             * public.xp_gap(coalesce((b.hero ->> 'level')::int, (select ch.level from public.characters ch where ch.id = cid)), b.monster_level)) end,  /* v0270 */$b$);

select pg_temp.patch('public.auto_ff_wins(uuid,bigint,text,integer,numeric)'::regprocedure,
  $a$* (1 + coalesce(loot_pct, 0)) * public.dungeon_mult(mid);$a$,
  $b$* (1 + coalesce(loot_pct, 0)) * public.dungeon_mult(mid) * public.drop_gap(c.level, m.level);  /* v0270 */$b$);

-- Samples taken under the old pay would keep paying it: start every open Auto-Battle sample afresh.
update public.auto_sessions set sample = '[]'::jsonb, sample_sig = null
 where ended_at is null and sample <> '[]'::jsonb;

-- ---------------------------------------------------------------------------------------------------------------
-- Ukrainian texts (21)
-- ---------------------------------------------------------------------------------------------------------------
with t(k, uk, src) as (values
  (' · only {0}% XP and gold', ' · лише {0}% досвіду й золота', ' · only {0}% XP and gold'),
  (' · +{0}% XP and gold', ' · +{0}% досвіду й золота', ' · +{0}% XP and gold'),
  ('Monsters far below your level give much less XP and gold (10 levels below: a tenth, and less the further you go). Monsters above your level give up to 40% more. The Adventure tab shows it next to each monster.', 'Монстри набагато нижчого за вас рівня дають значно менше досвіду й золота (на 10 рівнів нижче — десяту частину, і що далі, то менше). Монстри вищого рівня дають до 40% більше. Вкладка «Пригоди» показує це біля кожного монстра.', 'Monsters far below your level give much less XP and gold (10 levels below: a tenth, and less the further you go). Monsters above your level give up to 40% more. The Adventure tab shows it next to each monster.'),
  ('<strong>XP for a win</strong> = (12 × the monster''s level + 6) × its kind × the level gap. Kind: ordinary monster ×1, ambusher ×2.5, boss ×6, and ×1.5 more when you beat a boss''s second health bar. XP bonuses from the skill tree and gear multiply it again: in full up to +50%, then more slowly (+100% counts as +85%, +300% as +140%, +1,400% as +217%).', '<strong>Досвід за перемогу</strong> = (12 × рівень монстра + 6) × його вид × різниця рівнів. Вид: звичайний монстр ×1, засідник ×2,5, бос ×6 і ще ×1,5, коли ви здолали другу смугу здоров''я боса. Бонуси до досвіду з дерева вмінь і спорядження множать його ще раз: повністю до +50%, далі повільніше (+100% діє як +85%, +300% — як +140%, +1 400% — як +217%).', '<strong>XP for a win</strong> = (12 × the monster''s level + 6) × its kind × the level gap. Kind: ordinary monster ×1, ambusher ×2.5, boss ×6, and ×1.5 more when you beat a boss''s second health bar. XP bonuses from the skill tree and gear multiply it again: in full up to +50%, then more slowly (+100% counts as +85%, +300% as +140%, +1,400% as +217%).'),
  ('<strong>Level gap</strong> (XP and gold alike): a monster up to 2 levels below you pays in full. Each level further below pays a quarter less than the one before: 3 levels below 75%, 5 below 42%, 8 below 18%, 10 below 10%, 15 below 2.4%. Gear drops from such monsters fall more gently (10 levels below: 32% of the usual chance). Each level above you adds 8%, up to +40%. Farming monsters far below you is not worth it: hunt near your own level.', '<strong>Різниця рівнів</strong> (і для досвіду, і для золота): монстр до 2 рівнів нижче за вас платить повністю. Кожен наступний рівень нижче платить на чверть менше за попередній: на 3 рівні нижче — 75%, на 5 — 42%, на 8 — 18%, на 10 — 10%, на 15 — 2,4%. Спорядження з таких монстрів випадає рідше, але не так різко (на 10 рівнів нижче — 32% звичайного шансу). Кожен рівень вище за вас додає 8%, до +40%. Фармити монстрів набагато нижчого рівня не варто: полюйте біля свого рівня.', '<strong>Level gap</strong> (XP and gold alike): a monster up to 2 levels below you pays in full. Each level further below pays a quarter less than the one before: 3 levels below 75%, 5 below 42%, 8 below 18%, 10 below 10%, 15 below 2.4%. Gear drops from such monsters fall more gently (10 levels below: 32% of the usual chance). Each level above you adds 8%, up to +40%. Farming monsters far below you is not worth it: hunt near your own level.'),
  ('<strong>Gold for a win</strong> is between 3 and 6 gold per monster level (3 × level, plus a random 0 to 3 × level + 3), times the same kind multiplier, times the level gap, times gold bonuses (with the same knee at +50% as XP bonuses). In a party every winner gets full XP and 75% of the gold.', '<strong>Золото за перемогу</strong> — від 3 до 6 золота за рівень монстра (3 × рівень плюс випадкові 0–(3 × рівень + 3)), помножене на той самий множник виду, на різницю рівнів і на бонуси до золота (з тим самим порогом +50%, що й бонуси до досвіду). У загоні кожен переможець отримує повний досвід і 75% золота.', '<strong>Gold for a win</strong> is between 3 and 6 gold per monster level (3 × level, plus a random 0 to 3 × level + 3), times the same kind multiplier, times the level gap, times gold bonuses (with the same knee at +50% as XP bonuses). In a party every winner gets full XP and 75% of the gold.'),
  ('<strong>Amounts with no ceiling</strong> (lifesteal from 15%, thorns from 30%, boss damage from +60%, tree skill and spell bonus from +100%, attack speed from 2.5, accuracy and penetration from 30%, HP regeneration from 3% a turn, XP and gold bonuses from +50%): they keep growing forever, slower and slower. Lifesteal 50% before the curve gives 33%, 100% gives 43%, 200% gives 54%.', '<strong>Величини без стелі</strong> (вампіризм від 15%, шипи від 30%, шкода по босах від +60%, бонус дерева до вмінь і заклять від +100%, швидкість атаки від 2,5, влучність і пробиття від 30%, відновлення здоров''я від 3% за хід, бонуси до досвіду й золота від +50%): вони ростуть без кінця, дедалі повільніше. Вампіризм 50% до кривої дає 33%, 100% — 43%, 200% — 54%.', '<strong>Amounts with no ceiling</strong> (lifesteal from 15%, thorns from 30%, boss damage from +60%, tree skill and spell bonus from +100%, attack speed from 2.5, accuracy and penetration from 30%, HP regeneration from 3% a turn, XP and gold bonuses from +50%): they keep growing forever, slower and slower. Lifesteal 50% before the curve gives 33%, 100% gives 43%, 200% gives 54%.'),
  ('<strong>Win</strong>: XP = (monster level x 12 + 6) x the monster''s own multiplier x your XP bonuses x the level gap rule. Gold = monster level x 3, plus a random 0 to (level x 3 + 4), x your gold bonuses x the level gap rule. XP and gold bonuses count in full up to +50%, then more slowly. Bosses with two bars pay 50% more of both. Then loot is rolled: the place''s items and the monster''s own piece together, at most one item (see Gear, Where gear drops).', '<strong>Перемога</strong>: досвід = (рівень монстра x 12 + 6) x власний множник монстра x ваші бонуси до досвіду x правило різниці рівнів. Золото = рівень монстра x 3 плюс випадкові 0–(рівень x 3 + 4), x ваші бонуси до золота x правило різниці рівнів. Бонуси до досвіду й золота діють повністю до +50%, далі повільніше. Боси з двома смугами платять на 50% більше і того, й іншого. Потім кидається здобич: речі місця й власна річ монстра разом, не більше одного предмета (див. «Спорядження», «Де випадає спорядження»).', '<strong>Win</strong>: XP = (monster level x 12 + 6) x the monster''s own multiplier x your XP bonuses x the level gap rule. Gold = monster level x 3, plus a random 0 to (level x 3 + 4), x your gold bonuses x the level gap rule. XP and gold bonuses count in full up to +50%, then more slowly. Bosses with two bars pay 50% more of both. Then loot is rolled: the place''s items and the monster''s own piece together, at most one item (see Gear, Where gear drops).'),
  ('<strong>Level gap</strong>: a monster more than 2 levels below you pays a quarter less XP and gold for each further level (x0.75 a level, so 10 levels below pays 10%), and its gear drops come at the square root of that. A monster above your level gives 8% more per level, up to +40%.', '<strong>Різниця рівнів</strong>: монстр більш ніж на 2 рівні нижче за вас платить на чверть менше досвіду й золота за кожен наступний рівень (x0,75 за рівень, тож на 10 рівнів нижче — 10%), а спорядження з нього випадає з шансом, помноженим на квадратний корінь із цього. Монстр вищого рівня дає на 8% більше за кожен рівень, до +40%.', '<strong>Level gap</strong>: a monster more than 2 levels below you pays a quarter less XP and gold for each further level (x0.75 a level, so 10 levels below pays 10%), and its gear drops come at the square root of that. A monster above your level gives 8% more per level, up to +40%.'),
  (' (+{0}% past the +50% knee)', ' (+{0}% понад поріг +50%)', ' (+{0}% past the +50% knee)'),
  ('{0} base{1}{2}{3}', '{0} базово{1}{2}{3}', '{0} base{1}{2}{3}'),
  ('{0}{1}% level gap · ', '{0}{1}% за різницю рівнів · ', '{0}{1}% level gap · '),
  (', and only {0}% of it because it is far below your level', ', і лише {0}% від нього, бо монстр набагато нижчого рівня', ', and only {0}% of it because it is far below your level'),
  ('is common gear found in many places. Tap an item to see everything about it. Each item has its own chance{0}{1}{2}; at most one item drops per win. Rarity and stats are rolled when it drops.', '— звичайне спорядження, що трапляється в багатьох місцях. Торкніться предмета, щоб побачити все про нього. Кожен предмет має власний шанс{0}{1}{2}; за перемогу випадає не більше одного предмета. Рідкість і характеристики визначаються, коли він випадає.', 'is common gear found in many places. Tap an item to see everything about it. Each item has its own chance{0}{1}{2}; at most one item drops per win. Rarity and stats are rolled when it drops.'),
  ('Hunt your own size', 'Полюйте на рівних', 'Hunt your own size'),
  ('Monsters far below your level now pay much less. Up to 2 levels below you still pay in full; each level further down pays a quarter less than the one before: 5 levels below 42%, 10 below 10%, 15 below 2.4%. This now counts for gold too, not only XP.', 'Монстри набагато нижчого за вас рівня тепер платять значно менше. До 2 рівнів нижче — як і раніше, повністю; кожен наступний рівень нижче платить на чверть менше за попередній: на 5 рівнів нижче — 42%, на 10 — 10%, на 15 — 2,4%. Тепер це стосується й золота, а не лише досвіду.', 'Monsters far below your level now pay much less. Up to 2 levels below you still pay in full; each level further down pays a quarter less than the one before: 5 levels below 42%, 10 below 10%, 15 below 2.4%. This now counts for gold too, not only XP.'),
  ('Gear drops from monsters far below you fall too, more gently: 10 levels below, an item drops at about a third of the usual chance. Materials and quest kills are unchanged.', 'Спорядження з монстрів набагато нижчого рівня теж випадає рідше, але не так різко: на 10 рівнів нижче — приблизно з третиною звичайного шансу. Матеріали й убивства для завдань не змінилися.', 'Gear drops from monsters far below you fall too, more gently: 10 levels below, an item drops at about a third of the usual chance. Materials and quest kills are unchanged.'),
  ('XP and gold bonuses have a knee, not a cap: they count in full up to +50% and keep growing more slowly past it (+100% counts as +85%, +300% as +140%, +1,400% as +217%).', 'Бонуси до досвіду й золота мають поріг, а не стелю: до +50% вони діють повністю, а далі ростуть повільніше (+100% діє як +85%, +300% — як +140%, +1 400% — як +217%).', 'XP and gold bonuses have a knee, not a cap: they count in full up to +50% and keep growing more slowly past it (+100% counts as +85%, +300% as +140%, +1,400% as +217%).'),
  ('Auto-Battle and the time-away fast-forward use the same rules. The monster card shows what a win pays you now, with your level gap and bonuses.', 'Автобій і прискорений підрахунок часу відсутності діють за тими самими правилами. Картка монстра показує, скільки вам тепер дає перемога, з урахуванням різниці рівнів і бонусів.', 'Auto-Battle and the time-away fast-forward use the same rules. The monster card shows what a win pays you now, with your level gap and bonuses.'),
  ('Fixed the v0.26.7 note: there are 46 kinds of world events, not 45.', 'Виправлено нотатку v0.26.7: видів світових подій 46, а не 45.', 'Fixed the v0.26.7 note: there are 46 kinds of world events, not 45.'),
  ('Prices now move. Droughts, floods, plague, mine collapses, wolves at the farms, storms at sea, festivals, noble weddings, bandits on the roads, royal taxes and more: 46 kinds of world events strike one trade post, a whole land or a whole kingdom for some hours to a few days, and make some goods dearer or cheaper there.', 'Ціни тепер рухаються. Посухи, повені, мор, обвали шахт, вовки на фермах, шторми на морі, свята, шляхетні весілля, розбійники на дорогах, королівські податки та інше: 46 видів світових подій вражають один торговий пост, цілу землю або ціле королівство на кілька годин чи днів і роблять певні товари там дорожчими або дешевшими.', 'Prices now move. Droughts, floods, plague, mine collapses, wolves at the farms, storms at sea, festivals, noble weddings, bandits on the roads, royal taxes and more: 46 kinds of world events strike one trade post, a whole land or a whole kingdom for some hours to a few days, and make some goods dearer or cheaper there.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.27.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
