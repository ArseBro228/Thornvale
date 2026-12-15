-- v0.22.27: fourth test pass.
--
-- 1. Gold can no longer go below zero. Every purchase checks the hero's gold and then subtracts the price, but two
--    requests at the same moment (a double tap, two open tabs) both passed the check and both paid, which left the
--    hero in debt (reproduced with two tavern rerolls: 750 gold became -750). A guard on the characters table now
--    refuses any change that takes gold below zero, so the second request fails as a whole and nothing is paid
--    or given for it. Gold that rises, or stays where it was, is never refused.
-- 2. Ukrainian for the new error and this patch's notes.
--
-- Re-runnable. Needs 0178.

create or replace function public.characters_gold_guard() returns trigger
language plpgsql as $$
begin
  if new.gold < 0 and new.gold < old.gold then
    raise exception 'Not enough gold' using detail = public.err_ev('e_not_enough_gold', '[]'::jsonb);
  end if;
  return new;
end $$;
drop trigger if exists characters_gold_guard on public.characters;
create trigger characters_gold_guard before update of gold on public.characters
  for each row execute function public.characters_gold_guard();

-- Ukrainian.
with t(sec, k, uk, src) as (
  select 'ui', * from (values
  ('Joins {0} below you, so at {1}% strength{2}.', 'Приєднається на {0} нижче за тебе, тож битиметься на {1}% сили{2}.', 'Joins {0} below you, so at {1}% strength{2}.'),
  (' until it ascends past level {0}', ' — доки не піднесеться вище {0} рівня', ' until it ascends past level {0}'),
  ('Fourth test pass: safer gold, honest recruits', 'Четверта перевірка: надійніше золото, чесні новобранці', 'Fourth test pass: safer gold, honest recruits'),
  ('Gold can no longer drop below zero. Two purchases sent at the same moment (a double tap, or two open tabs) could both go through and leave a hero in debt; now the second one is refused with "Not enough gold" and nothing is paid or given for it.', 'Золото більше не може піти в мінус. Дві покупки, надіслані одночасно (подвійний дотик або дві відкриті вкладки), могли обидві пройти й залишити героя в боргу; тепер другу відхилено з «Бракує золота», і за неї нічого не платиться й не видається.', 'Gold can no longer drop below zero. Two purchases sent at the same moment (a double tap, or two open tabs) could both go through and leave a hero in debt; now the second one is refused with "Not enough gold" and nothing is paid or given for it.'),
  ('Recruits on the tavern board now show their real strength. One whose rarity keeps it below your level says how far below and at what strength it would fight, instead of showing full numbers that dropped once hired.', 'Новобранці на дошці таверни тепер показують справжню силу. Той, кого рідкісність тримає нижче твого рівня, пише, на скільки нижче й з якою силою битиметься, а не показує повні числа, що падали після найму.', 'Recruits on the tavern board now show their real strength. One whose rarity keeps it below your level says how far below and at what strength it would fight, instead of showing full numbers that dropped once hired.'),
  ('Companion cards keep "Lv 20/20" on one line on phones.', 'На телефонах картки супутників тримають «Рів. 20/20» в одному рядку.', 'Companion cards keep "Lv 20/20" on one line on phones.'),
  ('The new texts are in Ukrainian too.', 'Нові тексти теж є українською.', 'The new texts are in Ukrainian too.')
  ) v(k, uk, src)
  union all
  select 'code', * from (values
  ('e_not_enough_gold', 'Бракує золота', 'Not enough gold')
  ) v(k, uk, src)
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, t.sec, t.k, t.uk, t.src, 'v0.22.27 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
