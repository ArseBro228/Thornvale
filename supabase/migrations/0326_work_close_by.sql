-- Work close to where the hero is.
--
--   1. The Royal Court counts the monster a hero fights: by hand, in a party, on Auto-Battle and in the fights worked out while the
--      hero was away. A heap of gear taken apart in one press counts every piece.
--   2. The Court offers only what can be done at the hero's level, and the envoys of all crowns keep a hall in the cities that have an
--      embassy and no Court.
--   3. The board of bounties hangs in every village too.
--   4. The crown's post: until level 15 a sworn hero without a horse travels the long roads at a horse's pace.
--   5. Iron, oak and bloodmoss two minutes from every capital, and the places of the higher tiers that were missing.
--   6. Who waits by the road looks at the hero's level.
--
-- It runs in one transaction and may be run again.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. What the Court counts
-- ------------------------------------------------------------------------------------------------

-- kill_credit() gets what fell beside the monster that was fought (packmates, helpers); the monster itself is told to the Court here.
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
$a$  perform public.kill_credit(c.id, kq, b.monster_id);$a$,
$b$  perform public.kill_credit(c.id, kq, b.monster_id);
  if b.status = 'won' then perform public.court_kills(c.id, jsonb_build_object(b.monster_id, 1)); end if;   /* v0326 */$b$);
select pg_temp.patch('public.auto_ff(uuid, timestamptz)'::regprocedure,
$a$      perform public.oath_drop_many(cid, r.m, r.won);   /* v02226 */$a$,
$b$      perform public.oath_drop_many(cid, r.m, r.won);   /* v02226 */
      if r.won > 0 then perform public.court_kills(cid, jsonb_build_object(r.m, r.won)); end if;   /* v0326 */$b$);

-- Every piece of a heap counts, and a single piece once.
select pg_temp.patch('public.dismantle_items(bigint[])'::regprocedure,
$a$perform public.quest_do(cid, 'dismantle');$a$,
$b$perform public.quest_do(cid, 'dismantle', (res ->> 'items')::int);   /* v0326 */$b$);
select pg_temp.patch('public.dismantle_item(bigint)'::regprocedure,
$a$perform public.quest_do(cid, 'dismantle');$a$,
$b$/* v0326: dismantle_items() has counted the piece */$b$);
