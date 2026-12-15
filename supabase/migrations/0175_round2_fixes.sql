-- v0.22.23: fixes from the second test pass of December 15.
--
-- 1. A live duel opened with "Rival face Midwar." (wording meant for teams), and the line was never offered for
--    translation because the phrase scanner does not count "face {1}" as a sentence. It now reads
--    "The fight begins: Rival against Midwar." and has a Ukrainian template.
-- 2. Ukrainian for this patch's texts.
--
-- Needs 0174. Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The first line of a live duel
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.pvp_accept(bigint)'::regprocedure,
  $$format('%s face %s.%s', public.pvp_names(a), public.pvp_names(b),$$,
  $$format('The fight begins: %s against %s.%s', public.pvp_names(a), public.pvp_names(b),$$);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Ukrainian
-- ---------------------------------------------------------------------------------------------------------------
with t(k, uk, src) as (values
  ('The fight begins: {0} against {1}.{2}', 'Бій починається: {0} проти {1}.{2}', 'The fight begins: {0} against {1}.{2}'),
  ('Second test pass: phone fixes', 'Друга перевірка: виправлення для телефонів', 'Second test pass: phone fixes'),
  ('On phones, the line that says a monster is not a usual one (its size and rarity) folds to one line in a fight; tap it to read it all. "Turn 1 of 80" no longer breaks before the number.', 'На телефонах рядок про те, що монстр незвичайний (його розмір і рідкісність), у бою згортається в один рядок; торкнись, щоб прочитати повністю. «Хід 1 з 80» більше не переноситься перед числом.', 'On phones, the line that says a monster is not a usual one (its size and rarity) folds to one line in a fight; tap it to read it all. "Turn 1 of 80" no longer breaks before the number.'),
  ('On phones, a siege card on the map scrolls when it is taller than the space above the panel, so the Assault the walls button can always be reached.', 'На телефонах картка облоги на мапі прокручується, коли вона вища за місце над панеллю, тож до кнопки штурму завжди можна дістатися.', 'On phones, a siege card on the map scrolls when it is taller than the space above the panel, so the Assault the walls button can always be reached.'),
  ('The first line of a live duel now reads "The fight begins: A against B." instead of "A face B.", which sounded wrong for two single heroes.', 'Перший рядок живої дуелі тепер звучить «Бій починається: A проти B.» замість «A face B.», що звучало неправильно для двох окремих героїв.', 'The first line of a live duel now reads "The fight begins: A against B." instead of "A face B.", which sounded wrong for two single heroes.'),
  ('The new texts are in Ukrainian too.', 'Нові тексти теж є українською.', 'The new texts are in Ukrainian too.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.22.23 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
