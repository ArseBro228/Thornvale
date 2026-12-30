-- v0.45.3: the journal says when a thing happened (Arsen, 2026-12-30, about "While you were away": three and a half hours of work, and every
-- line "42 seconds ago").
--
-- What happens while the player is away is worked out when they come back, and every line got the time of that moment. The replay has a clock
-- of its own already (play_at, play_now); now the lines go by it too.
--
-- * write_log() stamps a line with tv.log_at if somebody set it, else with play_now(). Outside a replay both are now().
-- * log_at(t) says when the next lines happened. In a stretch that is worked out in one go (an hour of gathering, a block of Auto-Battle)
--   play_now() is its beginning and tv.log_at its end. play_at() starts a new stretch and forgets it.
-- * prof_gain() puts a new level of a skill in between, by how much of the experience it took.
-- * Set for: gathering and its night, a fall in the dark, Auto-Battle alone and in a group, the road, the workbench, ships.
-- * while_away() sorts by time: what was sold at noon stands between what was gathered before and after.
--
-- Lines that are written already keep their times. It may be run again.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. The clock of the journal
-- ------------------------------------------------------------------------------------------------

create or replace function public.log_at(t timestamptz) returns void
 language plpgsql
 set search_path to 'public'
as $f$
begin
  perform set_config('tv.log_at', coalesce(t::text, ''), true);
end $f$;
revoke all on function public.log_at(timestamptz) from public, anon, authenticated;

select pg_temp.patch('public.write_log(uuid, text, text)',
  $a$insert into public.adventure_log (character_id, kind, body) values (cid, k, b) returning id into n;$a$,
  $b$insert into public.adventure_log (character_id, kind, body, created_at)
    values (cid, k, b, least(now(), coalesce(nullif(current_setting('tv.log_at', true), '')::timestamptz, public.play_now()))) returning id into n;   /* v0453 */$b$);
select pg_temp.patch('public.play_at(uuid[], timestamptz)', $a$  perform public.hero_day_start(i, t) from unnest(ids) i;$a$,
  $b$  perform public.log_at(null);   /* v0453 */
  perform public.hero_day_start(i, t) from unnest(ids) i;$b$);

select pg_temp.patch('public.prof_gain(uuid, text, integer)', 'declare before int; after int;', 'declare before int; after int; a timestamptz; z timestamptz;  /* v0453 */');
select pg_temp.patch('public.prof_gain(uuid, text, integer)', $a$    perform public.write_log(cid, 'info', format('%s rises to %s.'$a$,
  $b$    a := public.play_now(); z := nullif(current_setting('tv.log_at', true), '')::timestamptz;   /* v0453: somewhere in the stretch */
    if z > a then
      perform public.log_at(a + (z - a) * greatest(0, least(1, (public.prof_xp_for(public.prof_level_of(after)) - coalesce(before, 0))::float8 / (after - coalesce(before, 0)))));
    end if;
    perform public.write_log(cid, 'info', format('%s rises to %s.'$b$);
select pg_temp.patch('public.prof_gain(uuid, text, integer)', $a$public.prof_level_of(after)));
  end if;$a$, $b$public.prof_level_of(after)));
    if z > a then perform public.log_at(z); end if;
  end if;$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. Work, and the dark
-- ------------------------------------------------------------------------------------------------

select pg_temp.patch('public.gather_finish_v0206(uuid)', $a$  run := coalesce(c.gather_run, jsonb_build_object('zone', z.id,$a$,
  $b$  perform public.log_at(at);   /* v0453: what this stretch brought */
  run := coalesce(c.gather_run, jsonb_build_object('zone', z.id,$b$);
select pg_temp.patch('public.gather_finish(uuid)', 'amb text; t timestamptz; b public.battles;', 'amb text; t timestamptz; fin timestamptz; /* v0453 */ b public.battles;');
select pg_temp.patch('public.gather_finish(uuid)', $a$  perform public.play_at(null, null);   /* v0361 */$a$,
  $b$  fin := public.play_now();   -- v0453: when the work ended, if it did
  perform public.play_at(null, null);   /* v0361 */$b$);
select pg_temp.patch('public.gather_finish(uuid)', $a$    if public.gloom_fall(cid, t < now() - interval '5 minutes') then$a$,
  $b$    perform public.log_at(t);   /* v0453 */
    if public.gloom_fall(cid, t < now() - interval '5 minutes') then$b$);
select pg_temp.patch('public.gather_finish(uuid)', $a$  perform public.gather_fights_note(cid);$a$,
  $b$  perform public.log_at(fin);   /* v0453 */
  perform public.gather_fights_note(cid);
  perform public.log_at(null);$b$);

select pg_temp.patch('public.night_watch(uuid, boolean)', $a$    perform public.gloom_fall(cid, away);$a$,
  $b$    if away then perform public.log_at(public.dark_fall_at(cid, c.hp_updated_at, now())); end if;   /* v0453 */
    perform public.gloom_fall(cid, away);
    perform public.log_at(null);$b$);
select pg_temp.patch('public.night_watch(uuid, boolean)', $a$  perform public.write_log(cid, 'info', 'Eyes open in the dark around you. Something has found you.');$a$,
  $b$  perform public.log_at(at);   /* v0453 */
  perform public.write_log(cid, 'info', 'Eyes open in the dark around you. Something has found you.');
  perform public.log_at(null);$b$);

-- ------------------------------------------------------------------------------------------------
-- 3. Auto-Battle: a block worked out from the sample ends with its last fight
-- ------------------------------------------------------------------------------------------------

select pg_temp.patch('public.auto_ff(uuid, timestamptz)', $a$    select * into r from public.auto_ff_book($a$,
  $b$    perform public.log_at(t + make_interval(secs => last_off));   /* v0453 */
    select * into r from public.auto_ff_book($b$);
select pg_temp.patch('public.auto_ff(uuid, timestamptz)', $a$    tl := t + make_interval(secs => ofs);$a$,
  $b$    tl := t + make_interval(secs => ofs); perform public.log_at(tl);   /* v0453 */$b$);
select pg_temp.patch('public.party_auto_ff(public.party_autos, timestamptz, timestamptz, boolean)', $a$  if cardinality(fell) > 0 then perform public.play_at(hs, ts); end if;$a$,
  $b$  if cardinality(fell) > 0 then perform public.play_at(hs, ts); end if;
  perform public.log_at(ts);   /* v0453 */$b$);

-- ------------------------------------------------------------------------------------------------
-- 4. The road, the workbench, ships
-- ------------------------------------------------------------------------------------------------

select pg_temp.patch('public.sync_core_v0166()', $a$    select * into c from public.characters where id = c.id;
    if i = 1 and c.action in$a$, $b$    select * into c from public.characters where id = c.id;
    perform public.log_at(null);   /* v0453 */
    if i = 1 and c.action in$b$);
select pg_temp.patch('public.sync_core_v0166()', $a$      t := c.road_ambush_at;$a$, $b$      t := c.road_ambush_at; perform public.log_at(t);   /* v0453 */$b$);
select pg_temp.patch('public.sync_core_v0166()', $a$      t := c.action_ends_at;$a$, $b$      t := c.action_ends_at; perform public.log_at(t);   /* v0453 */$b$);
select pg_temp.patch('public.sync_core_v0166()', $a$      perform public.craft_finish(c.id);$a$, $b$      perform public.log_at(c.action_ends_at);   /* v0453 */
      perform public.craft_finish(c.id);$b$);

select pg_temp.patch('public.ship_settle(bigint)', $a$    perform public.write_log(s.owner_id, 'info', case when s.state = 'building'$a$,
  $b$    perform public.log_at(s.ready_at);   /* v0453 */
    perform public.write_log(s.owner_id, 'info', case when s.state = 'building'$b$);
select pg_temp.patch('public.ship_settle(bigint)', $a$  if s.state = 'battle' then$a$, $b$  perform public.log_at(null);   /* v0453 */
  if s.state = 'battle' then$b$);
select pg_temp.patch('public.ship_settle(bigint)', $a$      perform public.ship_arrive(sid);$a$,
  $b$      perform public.log_at((select x.arrives_at from public.ships x where x.id = sid));   /* v0453 */
      perform public.ship_arrive(sid);$b$);
select pg_temp.patch('public.ship_settle(bigint)', $a$  if exists (select 1 from public.leviathan_ships x where x.ship_id = sid and not x.paid) then$a$,
  $b$  perform public.log_at(null);
  if exists (select 1 from public.leviathan_ships x where x.ship_id = sid and not x.paid) then$b$);

-- ------------------------------------------------------------------------------------------------
-- 5. While you were away: by time
-- ------------------------------------------------------------------------------------------------

select pg_temp.patch('public.while_away()', $a$'news', coalesce((select jsonb_agg(to_jsonb(x) order by x.id desc)$a$,
  $b$'news', coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc, x.id desc)$b$);
select pg_temp.patch('public.while_away()', $a$/* v0409 */) order by l.id desc limit 20)$a$, $b$/* v0409 */) order by l.created_at desc, l.id desc limit 20)$b$);

-- ---- Ukrainian (written by npm run l10n -- 0389) ----
drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\{\{([^}]+)\}\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;
-- Twenty texts and more by one hand within a second came with a file (Localization tab): they are corrected like those of a migration.
drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;

-- Interface, patch notes and journal lines (4)
with t(k, uk, src) as (values
  ('The Hour It Happened', 'Коли це було', 'The Hour It Happened'),
  ('“While you were away” and the News of the journal now say when a thing really happened. After hours of gathering every line used to say it was a few seconds ago. It counts for gathering and what the dark does to you there, Auto-Battle, journeys, crafting and ships.', '«Поки тебе не було» і «Новини» в журналі тепер показують, коли що сталося насправді. Раніше після кількох годин збирання кожен рядок казав, що це було кілька секунд тому. Це стосується збирання й того, що там робить із тобою темрява, автобою, подорожей, ремесла й кораблів.', '“While you were away” and the News of the journal now say when a thing really happened. After hours of gathering every line used to say it was a few seconds ago. It counts for gathering and what the dark does to you there, Auto-Battle, journeys, crafting and ships.'),
  ('The news of your time away stands in the order it happened, the newest first. Lines from before this update keep the times they had.', 'Новини за час твоєї відсутності стоять у тому порядку, в якому все сталося, найсвіжіші зверху. Рядки, записані до цього оновлення, зберігають свій старий час.', 'The news of your time away stands in the order it happened, the newest first. Lines from before this update keep the times they had.'),
  ('The line about the end of your gathering is translated as a whole again. Some of its endings came out half in English.', 'Рядок про кінець збирання знову перекладено повністю. Деякі його варіанти були наполовину англійською.', 'The line about the end of your gathering is translated as a whole again. Some of its endings came out half in English.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0389 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

drop table if exists pg_temp.came_in_bulk;
notify pgrst, 'reload schema';
