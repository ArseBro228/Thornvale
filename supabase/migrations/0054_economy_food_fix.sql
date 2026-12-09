-- v0.7.7: farms feed a land at full rate whatever its stability (stage 11 fix).
-- Before, food was multiplied by the stability factor too, so a land that once went hungry (stability ~20) could stay
-- hungry for ever even with enough farms: a death spiral. Gold, goods and taxes still follow stability.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;
select pg_temp.patch('public.economy_tick(text)'::regprocedure, 'food_make * eff * sf', 'food_make * eff');
-- With an empty granary, people only move in while the farms can feed them (no more boom and bust each hour).
select pg_temp.patch('public.economy_tick(text)'::regprocedure,
  'e.population := least(housing, e.population + greatest(1, housing * 0.05) * dt);',
  'e.population := least(housing, case when e.food > 0 then housing else greatest(e.population, food_make * eff * 2) end,
                             e.population + greatest(1, housing * 0.05) * dt);');
