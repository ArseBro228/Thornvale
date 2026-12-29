-- v0.42.8: the page of the settlements is worked out faster and says less about other guilds' buildings.
-- The answers are the same: only the way to them is shorter. It may be run again.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- What a building gives: its improvements are gone over once, not once for every effect (LOAD-05).
create or replace function public.stl_numbers(s public.settlements) returns jsonb
 language plpgsql stable security definer set search_path to 'public' as $function$
begin
  return (select jsonb_build_object(
    'housing', floor(t.housing * public.settlement_mult(s.level) * (1 + f.housing)),
    'workers', t.workers * s.level,
    'food', round(t.food_hour * public.settlement_mult(s.level) * (1 + f.out), 1),
    'res', round(t.res_hour * public.settlement_mult(s.level) * (1 + f.out), 1),
    'res_cap', floor(t.res_hour * 24 * public.settlement_mult(s.level) * (1 + f.store)),
    'granary', t.food_hour * 24 * public.settlement_mult(s.level) * f.granary,
    'stability', t.stability + f.stab,
    'tax', f.tax,
    'castle', case when t.garrison_pct > 0 then t.garrison_pct * (1 + 0.25 * (s.level - 1)) + f.castle else 0 end,
    'tower', case when t.tower_dmg > 0 then t.tower_dmg * (1 + 0.25 * (s.level - 1)) + f.tower else 0 end)
    from public.settlement_types t cross join lateral (
      select coalesce(sum(x.a) filter (where x.e = 'housing'), 0) housing, coalesce(sum(x.a) filter (where x.e = 'out'), 0) out,
             coalesce(sum(x.a) filter (where x.e = 'store'), 0) store, coalesce(sum(x.a) filter (where x.e = 'granary'), 0) granary,
             coalesce(sum(x.a) filter (where x.e = 'stab'), 0) stab, coalesce(sum(x.a) filter (where x.e = 'tax'), 0) tax,
             coalesce(sum(x.a) filter (where x.e = 'castle'), 0) castle, coalesce(sum(x.a) filter (where x.e = 'tower'), 0) tower
        from (select j.v ->> 'eff' e, (j.v ->> 'per')::numeric * public.stl_track(s, j.k) a from jsonb_each(t.tracks) as j(k, v)) x
    ) f where t.id = s.type);
end $function$;

-- One effect of the improvements (the same sum; in plpgsql the query is planned once, not at every call).
create or replace function public.stl_eff(s public.settlements, t public.settlement_types, e text) returns numeric
 language plpgsql immutable as $function$
begin
  return (select coalesce(sum((v ->> 'per')::numeric * public.stl_track(s, k)), 0) from jsonb_each(t.tracks) as x(k, v) where v ->> 'eff' = e);
end $function$;

-- A land's step works out each building once. Its people are shared out from the housing added up at the start: before, every
-- payment of taxes added up all buildings of the land again, several times, so the step grew with the square of the buildings.
select pg_temp.patch('public.economy_tick(text)', 'picks text[]; rest jsonb := ''{}''::jsonb; rate numeric; raw numeric;  /* v0406 */',
  'picks text[]; rest jsonb := ''{}''::jsonb; rate numeric; raw numeric;  /* v0406 */
  nums jsonb := ''{}''::jsonb; pop_before numeric; pm numeric;  /* v0428 */');
select pg_temp.patch('public.economy_tick(text)', '    n := public.stl_numbers(s);
    housing := housing', '    n := public.stl_numbers(s);
    nums := nums || jsonb_build_object(s.id::text, n);  /* v0428 */
    housing := housing');
select pg_temp.patch('public.economy_tick(text)', 'granary := 500 + food_make * 24 + granary;',
  'granary := 500 + food_make * 24 + granary;
  pop_before := e.population;  /* v0428: the people as the table has them until this step is written */');
select pg_temp.patch('public.economy_tick(text)', '      n := public.stl_numbers(s);
      amt :=', '      n := coalesce(nums -> s.id::text, public.stl_numbers(s));  /* v0428 */
      amt :=');
select pg_temp.patch('public.economy_tick(text)', 'per_house := taxes * (public.stl_numbers(s) ->> ''housing'')::numeric / housing',
  'n := coalesce(nums -> s.id::text, public.stl_numbers(s));  /* v0428 */
      per_house := taxes * (n ->> ''housing'')::numeric / housing');
select pg_temp.patch('public.economy_tick(text)', 'rate := public.settlement_gold_hour(s);',
  'pm := public.settlement_pop_x(least(coalesce(pop_before, 0), housing) * (n ->> ''housing'')::numeric / housing);  /* v0428 */
        rate := public.settlement_gold_hour(s, pm);');
select pg_temp.patch('public.economy_tick(text)', 'set stash = public.settlement_stash(s) + per_house,',
  'set stash = public.settlement_stash(s, pm) + per_house,');
select pg_temp.patch('public.economy_tick(text)', 's.stash + raw < public.settlement_stash_cap(s)',
  's.stash + raw < public.settlement_stash_cap(s, pm)');

-- NXT-06: what only the own guild's screen uses goes to the own guild only, and what no screen reads is not sent.
select pg_temp.patch('public.settlement_state()',
  '''built_at'', (q.s).built_at,',
  '/* v0428 a */');
select pg_temp.patch('public.settlement_state()',
  '''upkeep_at'', (q.s).upkeep_at,',
  '/* v0428 b */');
select pg_temp.patch('public.settlement_state()',
  '''base_gold_hour'', floor(t.gold_hour * public.settlement_mult((q.s).level) * (1 + public.stl_eff(q.s, t, ''gold''))),',
  '/* v0428 c */');
select pg_temp.patch('public.settlement_state()',
  '''garrison_pct'', (q.n ->> ''castle'')::numeric, ''upgrade_cost'', public.settlement_upgrade_cost(q.s),',
  '/* v0428 d */');
select pg_temp.patch('public.settlement_state()',
  '''improve_costs'', (select coalesce(jsonb_object_agg(k, public.settlement_improve_cost(q.s, k)), ''{}''::jsonb) from jsonb_object_keys(t.tracks) k),',
  '/* v0428 e */');
select pg_temp.patch('public.settlement_state()',
  '''governor'', (q.s).governor, ''governor_name'', (select name from public.characters where id = (q.s).governor)
      )',
  '''governor_name'', (select name from public.characters where id = (q.s).governor)
      ) || case when (q.s).guild_id = m.guild_id then jsonb_build_object(  /* v0428: for the guild that owns it */
        ''governor'', (q.s).governor, ''upgrade_cost'', public.settlement_upgrade_cost(q.s),
        ''improve_costs'', (select coalesce(jsonb_object_agg(k, public.settlement_improve_cost(q.s, k)), ''{}''::jsonb) from jsonb_object_keys(t.tracks) k)
      ) else ''{}''::jsonb end');
