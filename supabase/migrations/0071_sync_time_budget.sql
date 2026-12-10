-- v0.11.0: heroes with a long night of auto-combat could not log in.
--
-- sync() replays every auto fight that finished while the hero was away (up to
-- 12 hours, at most 300 fights per call) inside the login request. After update 6
-- each replayed fight does more work (curses, arrows, spikes), so 300 fights took
-- 10-12 s, past the 8 s statement timeout of the API role. The timeout rolled the
-- whole catch-up back, so the next login hit the same wall again: the hero was
-- locked out for good (Asmodey, BUBLBAZAVR, 2026-12-10).
--
-- Fix: sync_core stops replaying after ~3 s of work and keeps what it did. sync()
-- then says "catching_up": true and the client simply calls it again until the
-- hero is up to date. Progress is saved after every call, so no backlog can ever
-- grow too big to load again. Re-runnable.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.sync_core()'::regprocedure,
  $a$  for i in 1 .. 300 loop
$a$,
  $b$  for i in 1 .. 300 loop
    -- v0.11.0: time budget, so a long backlog is replayed over several calls
    -- instead of hitting the statement timeout and rolling everything back.
    if i > 1 and clock_timestamp() - statement_timestamp() > interval '3 seconds' then
      perform set_config('tv.sync_behind', '1', true);
      exit;
    end if;
$b$);

select pg_temp.patch('public.sync()'::regprocedure,
  $a$  return public.sync_core();$a$,
  $b$  perform set_config('tv.sync_behind', '0', true);
  return (select case when current_setting('tv.sync_behind', true) = '1' and r is not null
                      then (r::jsonb || '{"catching_up": true}'::jsonb)::json else r end
            from (select public.sync_core() as r offset 0) x);$b$);
