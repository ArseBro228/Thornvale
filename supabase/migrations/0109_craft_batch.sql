-- 0109 (v0.16.1): bigger crafting jobs for the Workshop's "Craft" (any quantity) and "Craft maximum".
-- Re-runnable. One job could hold at most 20 pieces; now it holds up to craft_batch_max() = 500.
-- Nothing else changes: everything is still checked when the job starts, the time is per piece, and
-- stopping early makes the pieces already finished. The number is a first guess.

create or replace function public.craft_batch_max() returns integer
language sql immutable as $$ select 500 $$;
grant execute on function public.craft_batch_max() to authenticated;

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); n int;
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  n := (length(src) - length(replace(src, a, ''))) / length(a);
  if n <> 1 then raise exception 'patch: % contains the anchor % times: %', fn, n, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.craft(text, integer)'::regprocedure,
  'least(20, coalesce(p_times, 1))', 'least(public.craft_batch_max(), coalesce(p_times, 1))');
select pg_temp.patch('public.craft_untaxed(text, integer)'::regprocedure,
  'least(20, coalesce(p_times, 1))', 'least(public.craft_batch_max(), coalesce(p_times, 1))');

-- The tool refund and extra-yield roll counted at most 20 pieces too.
select pg_temp.patch('public.craft_now(text, integer)'::regprocedure,
  'least(20, coalesce(p_times, 1))', 'least(public.craft_batch_max(), coalesce(p_times, 1))');

select 'patch' as patch;
