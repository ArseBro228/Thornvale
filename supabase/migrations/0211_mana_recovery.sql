-- v0.28.8: slower mana recovery in fights. Re-runnable. Needs 0186.
--
-- Arsen (2026-12-18): "Balance the Spirit stat or adjust the base mana regeneration value, as mana regeneration
-- is currently far too high."
--
-- Why it was too high: Spirit counted twice. Each point gave +4 max mana AND +0.05% recovery a turn, and the
-- recovery is a share of max mana, so a caster's mana per turn grew with Spirit squared. The same went for the
-- +4% of the bar that a blow landing on you gives. Simulator, before (npm run sim, mana per turn without blows):
--   level 70 Priest 1372 mana, 17.4% a turn = 239 mana a turn; skills cost 44 on average, 100 at most.
--   level 70 Arcanist 1277 mana, 14.3% = 182 a turn. Level 70 Warden 182 mana, 5.2% = 9 a turn.
--   Arcanists, Priests and Bards ended every fight with 85-98% of their mana.
-- Only lowering the numbers (4% base, 0.01% per Spirit) still left them at 94-98%: the bar itself is the problem.
--
-- Now:
-- * Recovery is counted on your mana bar only up to 100 + 5 per level (150 at level 10, 250 at 30, 450 at 70):
--   mana_ref(). Mana above that is a reserve to spend, not a faster spring. Fighters (bars of 60-230) are under it.
-- * The share is 4% + 0.02% per Spirit (was 5% + 0.05%), bending past 12% (was 15%). Gear, tree and masteries
--   add to it as before.
-- * A blow that lands on you gives 4% of the same counted bar (was 4% of the whole bar).
-- char_stats().mregen is the share of the whole bar you get back each turn (as before), so every fight type
-- (solo, party, ring, battle for the land) reads the new value without changes.
-- After: level 70 Priest about 45 a turn, Arcanist about 40, Bard about 27, Warden about 7.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('mana_ref_base', 100, 'mana recovery and mana from blows count your mana bar only up to this + mana_ref_lvl per level'),
  ('mana_ref_lvl',  5,   'per level, see mana_ref_base'),
  ('mregen_base',   0.04,   'share of the counted mana bar recovered each turn of a fight'),
  ('mregen_spirit', 0.0002, 'extra share of the counted mana bar recovered each turn, per point of Spirit'),
  ('mregen_knee',   0.12,   'mana recovery share bends (soft_log) past this')
on conflict (key) do nothing;

-- The part of a mana bar that recovery counts.
create or replace function public.mana_ref(p_max int, p_level int) returns numeric language sql stable as $$
  select greatest(1, least(coalesce(p_max, 0), public.ct('mana_ref_base') + public.ct('mana_ref_lvl') * greatest(1, coalesce(p_level, 1))))::numeric
$$;

select pg_temp.patch('public.char_stats_calc(uuid)'::regprocedure,
  $a$  mregen   := round(public.soft_log(0.05 + e_spi * 0.0005 + g.mregen + greatest(0, public.perk_bonus(cid, 'mregen')) + coalesce((fx ->> 'mregen')::numeric, 0), 0.15), 4);$a$,
  $b$  mregen   := round(public.soft_log(public.ct('mregen_base') + e_spi * public.ct('mregen_spirit') + g.mregen + greatest(0, public.perk_bonus(cid, 'mregen')) + coalesce((fx ->> 'mregen')::numeric, 0), public.ct('mregen_knee'))
                   * public.mana_ref(max_mana, c.level) / greatest(1, max_mana), 4);   /* v0288 counted bar */$b$);

-- Mana from a blow that lands on you: 4% of the counted bar. The hero's level is kept on the battle row's hero.
create or replace function public.battle_mref_on_insert() returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.hero := coalesce(new.hero, '{}'::jsonb) || jsonb_build_object('mref',
    public.mana_ref(new.max_mana, (select c.level from public.characters c where c.id = new.character_id)));
  return new;
end $$;
drop trigger if exists battle_zz_mref_on_insert on public.battles;
create trigger battle_zz_mref_on_insert before insert on public.battles
  for each row execute function public.battle_mref_on_insert();

select pg_temp.patch('public.battle_hurt_v0170(battles,numeric,text,boolean)'::regprocedure,
  $a$round(b.max_mana * public.ct('mana_on_hurt'))$a$,
  $b$round(coalesce((b.hero ->> 'mref')::numeric, b.max_mana) * public.ct('mana_on_hurt'))$b$);

-- ---- Ukrainian (written by scripts/l10n0211/gen.mjs) ----
-- Interface, patch notes and journal lines (7)
with t(k, uk, src) as (values
  ('Slower mana springs', 'Повільніші джерела мани', 'Slower mana springs'),
  ('Mana comes back much more slowly in fights. Spirit counted twice before: it made your mana bar bigger and also raised the share of that bar you got back each turn, so a level 70 Priest regained about 240 mana a turn and a level 70 Arcanist about 180, more than any skill costs.', 'У бою мана відновлюється значно повільніше. Раніше Дух рахувався двічі: він збільшував смугу мани й водночас частку цієї смуги, що поверталася щоходу, тож Жрець 70 рівня відновлював близько 240 мани за хід, а Арканіст 70 рівня — близько 180, більше, ніж коштує будь-яке вміння.', 'Mana comes back much more slowly in fights. Spirit counted twice before: it made your mana bar bigger and also raised the share of that bar you got back each turn, so a level 70 Priest regained about 240 mana a turn and a level 70 Arcanist about 180, more than any skill costs.'),
  ('Mana recovery is now 4% a turn plus 0.02% per Spirit (was 5% plus 0.05%), bending past 12% (was 15%), and it counts your mana bar only up to 100 + 5 per level (150 at level 10, 450 at level 70). A bigger bar is a reserve to spend, not a faster spring. A level 70 Priest now regains about 43 mana a turn, an Arcanist about 41.', 'Відновлення мани тепер 4% за хід плюс 0,02% за кожне очко Духу (було 5% плюс 0,05%), зі згином після 12% (було 15%), і воно рахує смугу мани лише до 100 + 5 за рівень (150 на 10 рівні, 450 на 70 рівні). Більша смуга — це запас, який можна витратити, а не швидше джерело. Жрець 70 рівня тепер відновлює близько 43 мани за хід, Арканіст — близько 41.', 'Mana recovery is now 4% a turn plus 0.02% per Spirit (was 5% plus 0.05%), bending past 12% (was 15%), and it counts your mana bar only up to 100 + 5 per level (150 at level 10, 450 at level 70). A bigger bar is a reserve to spend, not a faster spring. A level 70 Priest now regains about 43 mana a turn, an Arcanist about 41.'),
  ('A blow that lands on you gives 4% of the same counted bar (was 4% of the whole bar).', 'Удар, що влучає у вас, дає 4% тієї самої врахованої смуги (було 4% усієї смуги).', 'A blow that lands on you gives 4% of the same counted bar (was 4% of the whole bar).'),
  ('Warriors with small mana bars lose little: a Warden or Ranger gets back about 4% a turn (was about 5%).', 'Воїни з малою смугою мани втрачають небагато: Страж чи Слідопит відновлює близько 4% за хід (було близько 5%).', 'Warriors with small mana bars lose little: a Warden or Ranger gets back about 4% a turn (was about 5%).'),
  ('+4 max mana per point, faster mana recovery in a fight (4% a turn plus 0.02% per point, bending past 12%) and healing power: your own healing and shield skills are 0.4% stronger per point (up to double).', '+4 до максимуму мани за очко, швидше відновлення мани в бою (4% за хід плюс 0,02% за очко, зі згином після 12%) і сила зцілення: ваші власні вміння лікування й щитів сильніші на 0,4% за очко (максимум удвічі).', '+4 max mana per point, faster mana recovery in a fight (4% a turn plus 0.02% per point, bending past 12%) and healing power: your own healing and shield skills are 0.4% stronger per point (up to double).'),
  ('<strong>Mana</strong> (the right half of your bar) pays for skills. Max mana is 30, plus 2 per level, plus 4 per Spirit, plus a class bonus: 25 for Priests, 20 for Arcanists and Necromancers, 15 for Druids and Bards, 10 for Monks. Mana is <strong>not</strong> refilled when a fight ends: you start the next fight with what you had left. In a fight it recovers 4% each turn (more with Spirit and gear), counted on your bar only up to 100 + 5 per level (150 at level 10, 450 at 70): a bigger bar is a reserve to spend, not a faster spring. A blow that lands on you gives 4% of the same. Between fights it refills slowly, from empty to full in 5 minutes (HP takes 2). Mana potions, Focus, Meditation and belt tonics restore mana, and leveling up refills it.', '<strong>Мана</strong> (права половина вашої смуги) оплачує вміння. Максимум мани — 30, плюс 2 за рівень, плюс 4 за кожне очко Духу, плюс класовий бонус: 25 для Жерців, 20 для Арканістів і Некромантів, 15 для Друїдів і Бардів, 10 для Ченців. Мана <strong>не</strong> поповнюється після бою: наступний бій ви починаєте з тим, що лишилося. У бою вона відновлюється на 4% щоходу (більше з Духом і спорядженням), рахуючи смугу лише до 100 + 5 за рівень (150 на 10 рівні, 450 на 70): більша смуга — це запас, який можна витратити, а не швидше джерело. Удар, що влучає у вас, дає 4% тієї самої смуги. Між боями мана повільно відновлюється, від нуля до повної за 5 хвилин (здоровʼя — за 2). Зілля мани, Зосередження, Медитація й тоніки з пояса відновлюють ману, а новий рівень заповнює її.', '<strong>Mana</strong> (the right half of your bar) pays for skills. Max mana is 30, plus 2 per level, plus 4 per Spirit, plus a class bonus: 25 for Priests, 20 for Arcanists and Necromancers, 15 for Druids and Bards, 10 for Monks. Mana is <strong>not</strong> refilled when a fight ends: you start the next fight with what you had left. In a fight it recovers 4% each turn (more with Spirit and gear), counted on your bar only up to 100 + 5 per level (150 at level 10, 450 at 70): a bigger bar is a reserve to spend, not a faster spring. A blow that lands on you gives 4% of the same. Between fights it refills slowly, from empty to full in 5 minutes (HP takes 2). Mana potions, Focus, Meditation and belt tonics restore mana, and leveling up refills it.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.28.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
