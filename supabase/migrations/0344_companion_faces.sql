-- 0344: a companion hired in a tavern says who it is, so that it stands in a fight and in a duel with its painted face and not with a sign.
--   hired_pets(): `merc` = the id in public.mercenaries. pvp_live_json(): the same for everybody in the ring.
-- A fight that has begun keeps its companions as they were: they have their sign until it ends.
-- One transaction, may be run again, no row of a player is touched.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.hired_pets(uuid, jsonb)', $a$'kind', 'companion', 'hired', true,$a$, $b$'kind', 'companion', 'hired', true, 'merc', r.id,$b$);
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)', $a$'part', x -> 'part' /* v0351 */$a$, $b$'part', x -> 'part' /* v0351 */, 'merc', x -> 'merc'$b$);
