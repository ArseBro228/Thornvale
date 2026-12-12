-- v0.17.9: lighter Auto-Battle catch-up.
--
-- On 2026-12-12 13:04-13:13 UTC the live database stalled: the free-tier server (about 1 GB of
-- memory, already partly swapped to disk) ran short of memory while phones replayed offline
-- Auto-Battle fights. Each sync() call replays fights for up to 3 seconds; under memory pressure a
-- batch ran past the 8-second limit, was cancelled (its fights thrown away) and asked for again.
--
-- Batches now stop after 1.5 seconds, so a call keeps a wide margin under the limit even when the
-- server is slow, and its fights are saved. The client also pauses between batches (v0.17.9).

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $p$
declare def text := pg_get_functiondef(fn);
begin
  if position(a in def) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(def, a, b);
end $p$;

select pg_temp.patch('public.sync_core_v0166()'::regprocedure,
  $$clock_timestamp() - statement_timestamp() > interval '3 seconds'$$,
  $$clock_timestamp() - statement_timestamp() > interval '1500 milliseconds'$$);
