-- v0.15.1: polish found by playing through the game and by reading what players ran into.
--
-- * Gear can be changed while you travel, walk, gather or hunt on Auto-Battle. Only a fight
--   (or the ring) holds your gear in place. The old refusal said "Finish your hunt first"
--   whatever you were doing; it was the most common error players hit.
-- * "You are busy" now says what you are busy with and how to get free.
-- * Battle text: "Your blow stuns The Thornrat." -> "... stuns the Thornrat."
-- Re-runnable.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- What keeps a hero from starting something else, in words.
create or replace function public.busy_why(c public.characters) returns text
language sql stable security definer set search_path = public as $$
  select case c.action
    when 'fight' then 'You are in a fight. Finish it first'
    when 'pvp' then 'You are in the ring. Finish the fight first'
    when 'travel' then 'You are on the road. You can do that when you arrive'
    when 'walk' then 'You are walking across town. You can do that in a moment'
    when 'gather' then 'You are gathering. Stop gathering first'
    when 'hunt' then 'You are on Auto-Battle. Stop it first'
    else 'You are busy' end
$$;
revoke all on function public.busy_why(public.characters) from public, anon, authenticated;

do $$
declare f text;
begin
  foreach f in array array['public.city_require(text, text)', 'public.continue_route()', 'public.gather(int)', 'public.journey(text)',
                           'public.join_fight(bigint)', 'public.party_start_fight(text)', 'public.plan_route(text[])',
                           'public.settlement_collect(bigint)', 'public.start_auto(text)', 'public.start_fight(text)', 'public.travel(text)'] loop
    if to_regprocedure(f) is null then raise notice 'busy text: % not found, skipped', f; continue; end if;
    if position('''You are busy''' in pg_get_functiondef(to_regprocedure(f))) = 0 then continue; end if;
    perform pg_temp.patch(to_regprocedure(f), 'raise exception ''You are busy''', 'raise exception ''%'', public.busy_why(c)');
  end loop;
end $$;

-- Gear: only a fight holds it in place.
select pg_temp.patch('public.equip_item_v0110(bigint, text)'::regprocedure,
  'if c.action is not null then raise exception ''Finish your hunt first''; end if;',
  'if c.action in (''fight'', ''pvp'') or exists (select 1 from public.battles bb where bb.character_id = c.id and bb.status = ''active'') then
    raise exception ''You cannot change gear in the middle of a fight'';
  end if;');
select pg_temp.patch('public.unequip_item(bigint)'::regprocedure,
  'if c.action is not null then raise exception ''Finish your hunt first''; end if;',
  'if c.action in (''fight'', ''pvp'') or exists (select 1 from public.battles bb where bb.character_id = c.id and bb.status = ''active'') then
    raise exception ''You cannot change gear in the middle of a fight'';
  end if;');

-- The monster's name inside a sentence.
create or replace function public.mthe_in(b public.battles) returns text language sql immutable as $$
  select case when public.mthe(b) like 'The %' and b.monster_name not like 'The %' then 'the ' || substr(public.mthe(b), 5) else public.mthe(b) end
$$;
revoke all on function public.mthe_in(public.battles) from public, anon, authenticated;
select pg_temp.patch('public.battle_act_core(public.battles, text)'::regprocedure,
  'format(''Your blow stuns %s.'', public.mthe(b))', 'format(''Your blow stuns %s.'', public.mthe_in(b))');
select pg_temp.patch('public.battle_act_core(public.battles, text)'::regprocedure,
  'then ''You close in on %s.'' else ''You charge in on %s.'' end, public.mthe(b))',
  'then ''You close in on %s.'' else ''You charge in on %s.'' end, public.mthe_in(b))');
