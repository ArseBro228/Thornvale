-- Plain words: texts in other languages, and nothing else. No function and no rule of the game changes.
--
--   1. Some texts got a shorter key: a space at the edge of a sentence is no longer a part of it (scripts/i18n-preprocess.js), so "{0}at {1}" is
--      now "at {0}". Their translations come along, in every language and also where an admin wrote them. The old rows stay for pages that are still open.
--   2. New and corrected Ukrainian texts (scripts/l10n0328/gen.mjs). What an admin wrote stays as it is.
--
-- It runs in one transaction and may be run again.

-- ------------------------------------------------------------------------------------------------
-- 1. Shorter keys
-- ------------------------------------------------------------------------------------------------

/* The text without the slot {gone}; the slots behind it move down by one. */
drop function if exists pg_temp.without(text, int);
create function pg_temp.without(t text, gone int) returns text language plpgsql as $$
begin
  t := replace(t, '{' || gone || '}', '');
  for i in gone + 1 .. 9 loop t := replace(t, '{' || i || '}', '{' || (i - 1) || '}'); end loop;
  return btrim(t);
end $$;

with moved(old, new, gone) as (values
  ('At level 10 you choose a path: {0}.{1}', 'At level 10 you choose a path: {0}.', 1),
  ('Days of upkeep in the treasury: {0}.{1}', 'Days of upkeep in the treasury: {0}.', 1),
  ('{0}in {1}{2}', 'in {0}{1}', 0),
  ('⚖ Declare independence{0}', '⚖ Declare independence', 0),
  ('Level {0}{1}', 'Level {0}', 1),
  ('{0}(25% stronger than usual)', '(25% stronger than usual)', 0),
  ('{0}(50% stronger than usual)', '(50% stronger than usual)', 0),
  ('{0}It can still come out rarer.', 'It can still come out rarer.', 0),
  ('The Junk Dealer pays {0} gold.{1}', 'The Junk Dealer pays {0} gold.', 1),
  ('The Junk Dealer pays about {0} gold for one that a hero made, and {1} for one from a shop or a monster.{2}', 'The Junk Dealer pays about {0} gold for one that a hero made, and {1} for one from a shop or a monster.', 2),
  ('The Junk Dealer pays {0} gold for a plain one.{1}', 'The Junk Dealer pays {0} gold for a plain one.', 1),
  ('{0}for {1} more, then goes back to {2}', 'for {0} more, then goes back to {1}', 0),
  ('{0}+ {1} gold inside', '+ {0} gold inside', 0),
  ('{0}at {1}', 'at {0}', 0),
  ('{0}· you are here', '· you are here', 0),
  ('{0}{1} did not fit and went back to the sea.', '{0} did not fit and went back to the sea.', 0),
  ('{0} will not come back.{1}', '{0} will not come back.', 1),
  ('{0}Your guns:', 'Your guns:', 0),
  ('{0}Nobody over there is awake.', 'Nobody over there is awake.', 0),
  ('{0}They have given their orders and wait for you.', 'They have given their orders and wait for you.', 0),
  ('{0}({1} rations)', '({0} rations)', 0),
  ('· full{0}', '· full', 0),
  ('{0}Tonight: dusk {1}, dawn {2}.', 'Tonight: dusk {0}, dawn {1}.', 0),
  ('{0}· may turn in {1}', '· may turn in {0}', 0),
  ('{0}· to your Larder', '· to your Larder', 0)
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select t.lang, 'ui', m.new, pg_temp.without(t.text, m.gone), m.new, t.updated_by
    from moved m join public.translations t on t.section = 'ui' and t.key = m.old
   where t.text <> ''
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
