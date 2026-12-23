-- Fixes from the full trial of everything since v0.36.0 with the heroes of the old game (v0.38.9). Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. A long gathering session is worked out over several requests. The night watch looked at the hero
--    in between, saw no health left "now", and carried the hero to the hearth before the rest of the
--    night was worked out: no word about what was gathered, and it cost gold although the player was away.
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.night_watch(uuid)',
$a$or public.hp_at(cid, now()) > 0 then return; end if;
    end if;$a$,
$b$or public.hp_at(cid, now()) > 0 then return; end if;
      if c.action = 'gather' and c.action_ends_at <= now() then return; end if;  /* v0389: the rest of the night comes with the next request */
      perform public.gather_stop_for(cid);  /* v0389: what was gathered is told */
    end if;$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. Founding a settlement where no land is (open water, a dungeon) says so instead of failing.
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.settlement_build(text, text, numeric, numeric)'::regprocedure,
$a$if r.owner_kind <> 'guild' or r.owner_ref <> g.id::text then$a$,
$b$if r.id is null or r.owner_kind is distinct from 'guild' or r.owner_ref is distinct from g.id::text then  /* v0389 */$b$);

-- ------------------------------------------------------------------------------------------------
-- 3. A report about a message in a channel that does not exist, and an empty message, get the usual answer.
-- ------------------------------------------------------------------------------------------------
select pg_temp.patch('public.report_chat(text, bigint, text)'::regprocedure,
$a$if p_channel = 'global' then
    select m.character_id$a$,
$b$if coalesce(p_channel, '') not in ('global', 'guild', 'party', 'place', 'book') then  /* v0389 */
    raise exception 'That message is gone' using detail = public.err_ev('e_report_message_gone', '[]'::jsonb);
  end if;
  if p_channel = 'global' then
    select m.character_id$b$);
select pg_temp.patch('public.send_chat(text)'::regprocedure, $a$b text := btrim(p_body);$a$, $b$b text := btrim(coalesce(p_body, ''));  /* v0389 */$b$);

-- ---- Ukrainian (written by scripts/l10n0297/gen.mjs) ----
-- Interface, patch notes and journal lines (7)
with t(k, uk, src) as (values
  ('🔨 Dismantles into {0}{1}', '🔨 Розбирається на {0}{1}', '🔨 Dismantles into {0}{1}'),
  ('🔨 Dismantles into {0}{1}.', '🔨 Розбирається на {0}{1}.', '🔨 Dismantles into {0}{1}.'),
  (', and {0} one time in two', ', а в половині випадків зберігає серце «{0}»', ', and {0} one time in two'),
  ('The Whole Night''s Work', 'Робота на всю ніч', 'The Whole Night''s Work'),
  ('Fixed: a long night of gathering in a dark land is worked out to the end. Until today a hero whose player was away was carried to the hearth after the second ambush, paid gold for it, and nobody said what had been gathered. Now you get the finds of the whole night. If the dark does take your strength, the journal first tells you what you gathered, and it costs nothing while you are away.', 'Виправлено: довга ніч збиральництва в темному краї тепер відпрацьовується до кінця. Досі героя, чий гравець був не в грі, після другої засідки відносили до вогнища, він платив за це золото, і ніхто не казав, що зібрано. Тепер ви отримуєте знахідки за всю ніч. Якщо морок таки забере сили героя, журнал спершу розповість, що зібрано, а поки вас немає в грі, це нічого не коштує.', 'Fixed: a long night of gathering in a dark land is worked out to the end. Until today a hero whose player was away was carried to the hearth after the second ambush, paid gold for it, and nobody said what had been gathered. Now you get the finds of the whole night. If the dark does take your strength, the journal first tells you what you gathered, and it costs nothing while you are away.'),
  ('Fixed: founding a settlement where there is no land, on open water or in a dungeon, tells you why it cannot be done.', 'Виправлено: якщо заснувати поселення там, де немає землі, на відкритій воді чи в підземеллі, гра скаже, чому це неможливо.', 'Fixed: founding a settlement where there is no land, on open water or in a dungeon, tells you why it cannot be done.'),
  ('Fixed: the line that says what a piece with a heart comes apart into is translated.', 'Виправлено: рядок про те, на що розбирається річ із серцем, тепер перекладено.', 'Fixed: the line that says what a piece with a heart comes apart into is translated.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.38.9 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
