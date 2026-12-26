-- v0.41.5: the small server keeps some memory free.
--
-- The database of the free plan has about 400 MB of memory, and more than half of it is its own cache. Every connection that
-- plays keeps 25 to 45 MB of prepared work. When more of them were open than fit, the server moved memory to the disk and
-- back, and everybody waited, with only two players online. Here:
--   1. The test heroes that live on the server take their turns every third minute (a round is a new connection of 46 MB each
--      time), step aside for a minute in which players have just opened many connections, and rest after a slow round.
--   2. The health block of the admin panel no longer opens every table and index of the game to find the five biggest.
-- The other half is a setting of the Data API ("Pool size": 4, docs/RELEASES.md "Memory") and the client, which now asks for
-- at most four things at once (src/lib/net.ts).
--
-- It runs in one transaction and may be run again.

-- ------------------------------------------------------------------------------------------------
-- 1. Test heroes
-- ------------------------------------------------------------------------------------------------

alter table public.lab_switch add column if not exists live_began_at timestamptz;   -- the last round that began
alter table public.lab_switch add column if not exists live_ms int;                 -- and how long it took; null = it never came to its end

-- Why the test heroes should not take their turns now: 'slow' = the last round took over ten seconds or never ended, so the
-- server is out of breath and they rest for ten minutes; 'busy' = the Data API has opened three or more connections within
-- the last minute (somebody opens the game or the admin panel). Null = nothing against it.
create or replace function public.lab_live_wait() returns text language sql volatile set search_path = public as $$
  select case
    when s.live_began_at > now() - interval '10 minutes' and coalesce(s.live_ms, 1000000) > 10000 then 'slow'
    when (select count(*) from pg_stat_activity a where a.usename = 'authenticator' and a.backend_start > now() - interval '1 minute') >= 3 then 'busy'
  end from public.lab_switch s
$$;
revoke all on function public.lab_live_wait() from public, anon, authenticated;

create or replace procedure public.lab_live_run() language plpgsql as $$
declare n int; total int := 0; cap int; t0 timestamptz := clock_timestamp(); why text;
begin
  select s.live_batch into cap from public.lab_switch s where s.enabled;
  if cap is null then return; end if;
  if not exists (select 1 from public.lab_bots b where b.live is not null) then return; end if;
  why := public.lab_live_wait();
  if why = 'slow' then return; end if;
  -- they stay "here" for the heroes around them between their turns
  update public.characters c set seen_at = now()
   where c.id in (select b.character_id from public.lab_bots b where b.live is not null)
     and (c.seen_at is null or c.seen_at < now() - interval '2 minutes');
  commit;
  if why is not null then return; end if;
  update public.lab_switch set live_began_at = clock_timestamp(), live_ms = null;
  commit;
  loop
    n := public.lab_live_tick(5);
    total := total + n;
    commit;
    exit when n = 0 or total >= cap or clock_timestamp() - t0 > interval '25 seconds';
  end loop;
  update public.lab_switch set live_ran_at = now(), live_ms = round(extract(epoch from clock_timestamp() - t0) * 1000),
         live_note = format('%s turns in %s ms', total, round(extract(epoch from clock_timestamp() - t0) * 1000));
end $$;
revoke all on procedure public.lab_live_run() from public, anon, authenticated;

-- The job also comes back if it was switched off by hand.
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'tv-lab-life';
    perform cron.schedule('tv-lab-life', '*/3 * * * *', 'call public.lab_live_run()');
  end if;
exception when others then
  raise notice 'pg_cron not usable (%); test heroes will not live on the server here', sqlerrm;
end $$;

-- ------------------------------------------------------------------------------------------------
-- 2. The health block of the admin panel
-- ------------------------------------------------------------------------------------------------

-- As in 0305, but the real size is asked only of the ten tables that are the biggest by the notes of the last clean-up.
create or replace function public.admin_health() returns jsonb
 language plpgsql stable security definer set search_path to 'public' as $f$
begin
  perform public.admin_check();
  return jsonb_build_object(
    'now', now(),
    'size', pg_database_size(current_database()),
    'size_warn', 350 * 1024 * 1024::bigint,
    'parts', coalesce((select jsonb_agg(jsonb_build_object('part', l.part, 'ran_at', l.ran_at, 'ms', l.ms, 'ok_at', l.ok_at, 'fails', l.fails,
        'error', case when l.fails > 0 then l.last_error end, 'failed_at', l.failed_at,
        'late', l.ran_at < now() - case l.part when 'fronts' then interval '7 hours' when 'trade' then interval '130 minutes'
                                               when 'retention' then interval '130 minutes' else interval '5 minutes' end) order by l.part)
      from public.tick_log l), '[]'::jsonb),
    'big', (select jsonb_agg(jsonb_build_object('table', t.relname, 'bytes', t.bytes) order by t.bytes desc)
              from (select s.relname, pg_total_relation_size(s.oid) bytes
                      from (select c.oid, c.relname from pg_class c
                              left join pg_class toast on toast.oid = c.reltoastrelid
                              left join (select x.indrelid, sum(i.relpages) pages from pg_index x join pg_class i on i.oid = x.indexrelid group by 1) ix on ix.indrelid = c.oid
                             where c.relkind = 'r' and c.relnamespace in (select n.oid from pg_namespace n where n.nspname in ('public', 'auth', 'cron'))
                             order by c.relpages + coalesce(toast.relpages, 0) + coalesce(ix.pages, 0) desc, c.oid limit 10) s
                     order by 2 desc limit 5) t));
end $f$;
revoke all on function public.admin_health() from public, anon;
grant execute on function public.admin_health() to authenticated;
-- ---- Ukrainian (written by scripts/l10n0320/gen.mjs) ----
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

-- Interface, patch notes and journal lines (6)
with t(k, uk, src) as (values
  ('Room to Breathe', 'Вільніше дихати', 'Room to Breathe'),
  ('The game asks the server for a few things at a time instead of thirty at once. Somebody opening the game or the admin panel leaves more room for everybody else.', 'Гра просить у сервера по кілька речей за раз, а не тридцять одразу. Коли хтось відкриває гру чи панель адміністратора, для решти лишається більше місця.', 'The game asks the server for a few things at a time instead of thirty at once. Somebody opening the game or the admin panel leaves more room for everybody else.'),
  ('Long Ears', 'Довгі вуха', 'Long Ears'),
  ('The Thorn Rabbit is a rabbit now. It had borrowed the picture of the plant monsters, a big beast of briar; now it has long ears, a short tail and a tangle of thorns on its back, in the fight and in the lists.', '«{{Thorn Rabbit}}» тепер справді кролик. Раніше він позичав малюнок у рослинних чудовиськ, великого звіра з терну; тепер у нього довгі вуха, короткий хвіст і плетиво колючок на спині, і в бою, і в списках.', 'The Thorn Rabbit is a rabbit now. It had borrowed the picture of the plant monsters, a big beast of briar; now it has long ears, a short tail and a tangle of thorns on its back, in the fight and in the lists.'),
  ('Asked Once', 'Спитано один раз', 'Asked Once'),
  ('Admins: opening a hero in the admin panel works again. It asked the server the same question about a thousand times in a row, lost the connection and closed the list.', 'Адміністраторам: герой у панелі адміністратора знову відкривається. Панель ставила серверу те саме запитання близько тисячі разів поспіль, втрачала зв''язок і закривала список.', 'Admins: opening a hero in the admin panel works again. It asked the server the same question about a thousand times in a row, lost the connection and closed the list.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, 'v0.41.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
