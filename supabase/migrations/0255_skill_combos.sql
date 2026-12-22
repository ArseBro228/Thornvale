-- v0.34.5 "Skill combos" (Arsen, 2026-12-22: "make an A variant, and try to create something more interesting").
-- Re-runnable. Needs 0254.
--
-- * Skills that leave something behind OPEN a state on the foe (Burning, Chilled, Bleeding, Poisoned, Cursed,
--   Off balance, Marked) for 3 turns. Skills that only hit CASH IT IN: the state decides what you win, the damage type
--   of the closing skill adds its own twist. 7 states x 7 damage types = 49 named combos. A damaging opener used on a
--   foe that already has its state cashes it in too.
-- * Duets: cashing in a state that another hero opened hits harder and gives both of them mana.
-- * Chains: combos within 4 turns of each other grow stronger.
-- * Poise: every combo cracks the foe's Poise. At zero it breaks: it drops its move, loses its strike and takes more
--   damage until the end of your next turn.
-- * Grand combos: 12 secret sequences of states. Nobody is told the recipe; the Combo book only holds a riddle.
-- * The Combo book: every combo a hero lands for the first time is written down, with the first hero in Thornvale to
--   land it. Each page makes the hero's combos a little stronger.
-- Everything works in solo, party and Auto-Battle fights, in the ring and in the battle for the land.
--
-- What a skill opens or cashes in is read from the skill as it is in the fight (after Sigils and tree rules), so a
-- Sigil that changes its damage type changes its combos too. src/lib/combos.ts mirrors combo_opens() / combo_plan().

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Numbers, names, the book
-- ---------------------------------------------------------------------------------------------------------------
insert into public.combat_tune (key, val) values
  ('combo_x', 1),          -- all combo bonuses times this
  ('combo_turns', 3),      -- how long a state stays open
  ('combo_chain', 4),      -- turns between two combos of one chain
  ('poise_normal', 3), ('poise_guard', 4), ('poise_boss', 5), ('poise_ring', 4),
  ('broken_x', 1.3), ('broken_ring_x', 1.2),
  ('combo_ring_x', 0.6)    -- combo bonuses against other heroes
on conflict (key) do nothing;

create table if not exists public.combo_states (id text primary key, sort int not null, name text not null);
create table if not exists public.combos (
  id text primary key, state text not null references public.combo_states (id), by_type text not null, name text not null,
  unique (state, by_type));
create table if not exists public.grand_combos (
  id text primary key, sort int not null, name text not null, riddle text not null, blurb text not null,
  recipe text[] not null, dtype text not null, m numeric not null, fx jsonb not null default '{}');
create table if not exists public.hero_combos (
  character_id uuid not null references public.characters (id) on delete cascade, combo_id text not null,
  at timestamptz not null default now(), primary key (character_id, combo_id));
create table if not exists public.combo_firsts (
  combo_id text primary key, character_id uuid references public.characters (id) on delete set null, name text not null,
  at timestamptz not null default now());
do $$ declare t text; begin
  foreach t in array array['combo_states', 'combos', 'grand_combos', 'hero_combos', 'combo_firsts'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);   -- recipes are secrets
  end loop;
end $$;

insert into public.combo_states (id, sort, name) values
  ('burning', 1, 'Burning'), ('chilled', 2, 'Chilled'), ('bleeding', 3, 'Bleeding'), ('poisoned', 4, 'Poisoned'),
  ('cursed', 5, 'Cursed'), ('offbalance', 6, 'Off balance'), ('marked', 7, 'Marked')
on conflict (id) do update set sort = excluded.sort, name = excluded.name;

insert into public.combos (id, state, by_type, name)
select v.s || '_' || v.d, v.s, v.d, v.n from (values
  ('burning', 'physical', 'Forge Blow'), ('burning', 'fire', 'Wildfire'), ('burning', 'frost', 'Steamburst'),
  ('burning', 'lightning', 'Firestorm'), ('burning', 'poison', 'Toxic Blaze'), ('burning', 'shadow', 'Black Flame'),
  ('burning', 'arcane', 'Phoenix Light'),
  ('chilled', 'physical', 'Icebreaker'), ('chilled', 'fire', 'Meltdown'), ('chilled', 'frost', 'Heart of Winter'),
  ('chilled', 'lightning', 'White Storm'), ('chilled', 'poison', 'Winterbane'), ('chilled', 'shadow', 'Black Ice'),
  ('chilled', 'arcane', 'Frozen Prism'),
  ('bleeding', 'physical', 'Open Wound'), ('bleeding', 'fire', 'Cauterize'), ('bleeding', 'frost', 'Red Frost'),
  ('bleeding', 'lightning', 'Blood Spark'), ('bleeding', 'poison', 'Festering Cut'), ('bleeding', 'shadow', 'Crimson Tide'),
  ('bleeding', 'arcane', 'Crimson Rite'),
  ('poisoned', 'physical', 'Burst Blister'), ('poisoned', 'fire', 'Swamp Gas'), ('poisoned', 'frost', 'Crystal Venom'),
  ('poisoned', 'lightning', 'Acid Rain'), ('poisoned', 'poison', 'Overdose'), ('poisoned', 'shadow', 'Rotting Shade'),
  ('poisoned', 'arcane', 'Bitter Cure'),
  ('cursed', 'physical', 'Doomstroke'), ('cursed', 'fire', 'Hellfire'), ('cursed', 'frost', 'Tomb Frost'),
  ('cursed', 'lightning', 'Ill Omen'), ('cursed', 'poison', 'Witch''s Brew'), ('cursed', 'shadow', 'Nightfall'),
  ('cursed', 'arcane', 'Exorcism'),
  ('offbalance', 'physical', 'Topple'), ('offbalance', 'fire', 'Blast Back'), ('offbalance', 'frost', 'Thin Ice'),
  ('offbalance', 'lightning', 'Skyfall'), ('offbalance', 'poison', 'Snakebite'), ('offbalance', 'shadow', 'The Long Fall'),
  ('offbalance', 'arcane', 'Force Wave'),
  ('marked', 'physical', 'Bullseye'), ('marked', 'fire', 'Beacon'), ('marked', 'frost', 'Frozen Star'),
  ('marked', 'lightning', 'Lightning Rod'), ('marked', 'poison', 'Tainted Sign'), ('marked', 'shadow', 'Blind Star'),
  ('marked', 'arcane', 'Revelation')) v(s, d, n)
on conflict (id) do update set name = excluded.name;

-- recipe = the states in the order they are cashed in. fx: heal / shield / mana (share of the bar, for the whole
-- party), weak [share, turns], cds (turns off every cooldown), swings (extra attacks), crack (Poise), splash (share of
-- the blow that every other foe takes).
insert into public.grand_combos (id, sort, name, riddle, blurb, recipe, dtype, m, fx) values
  ('winters_grave', 1, 'Winter''s Grave', 'First the cold, then the stumble. The cold comes back for whoever is still on the ground.',
   'Every winter at once closes over it.', '{chilled,offbalance,chilled}', 'frost', 2.6, '{"weak": [0.35, 3]}'),
  ('the_long_burn', 2, 'The Long Burn', 'A fire that has been through the ice is not afraid of anything. Light it, freeze it, light it again.',
   'The flame comes back twice as tall.', '{burning,chilled,burning}', 'fire', 3.0, '{"splash": 0.5}'),
  ('black_sun', 3, 'Black Sun', 'Two suns rose over the drowned city. Between them somebody spoke a curse.',
   'A second sun goes up, and gives no light at all.', '{burning,cursed,burning}', 'shadow', 2.4, '{"heal": 0.20}'),
  ('grave_bell', 4, 'Grave Bell', 'The bell tolls once for the curse, once for the cup, and once more for the curse.',
   'A bell rings under the earth, and it answers.', '{cursed,poisoned,cursed}', 'shadow', 3.0, '{"weak": [0.25, 3]}'),
  ('plague_wind', 5, 'Plague Wind', 'Poison the well, trip the messenger, poison the well again.',
   'A green wind goes through all of them.', '{poisoned,offbalance,poisoned}', 'poison', 2.2, '{"splash": 0.8, "weak": [0.20, 3]}'),
  ('the_red_feast', 6, 'The Red Feast', 'The wolf bites, the deer stumbles, the wolf eats.',
   'You drink until your own wounds close.', '{bleeding,offbalance,bleeding}', 'physical', 2.2, '{"heal": 0.25}'),
  ('mountainfall', 7, 'Mountainfall', 'Push a mountain three times and it only laughs. The old monks counted to four.',
   'It has nowhere left to stand.', '{offbalance,offbalance,offbalance,offbalance}', 'physical', 2.4, '{"crack": 9}'),
  ('day_of_judgment', 8, 'Day of Judgment', 'The sinner burns, the light finds the sinner, the sinner burns.',
   'The verdict is read aloud, and it is short.', '{burning,marked,burning}', 'arcane', 2.4, '{"shield": 0.20}'),
  ('curtain_of_stars', 9, 'Curtain of Stars', 'Name a star, trip over your own feet, name the star again. The audience will weep.',
   'The whole sky takes a bow.', '{marked,offbalance,marked}', 'arcane', 2.0, '{"mana": 0.25, "cds": 2}'),
  ('the_wild_hunt', 10, 'The Wild Hunt', 'Blood on the snow. The horn names the prey. The prey loses its footing.',
   'Hooves and thunder go over it.', '{bleeding,marked,offbalance}', 'lightning', 2.4, '{"swings": 2}'),
  ('the_pale_rider', 11, 'The Pale Rider', 'The rider brings sickness first, then dread. Winter only comes to clean up.',
   'Something on a pale horse rides through it and does not look back.', '{poisoned,cursed,chilled}', 'shadow', 3.4, '{}'),
  ('the_unmaking', 12, 'The Unmaking', 'No one hero has ever done this. Fire, ice, venom, a curse, and at the very last a light to see what is left.',
   'For a moment there is nothing there, and then there really is nothing there.', '{burning,chilled,poisoned,cursed,marked}', 'arcane', 7.0,
   '{"heal": 0.30, "mana": 0.30, "shield": 0.20, "crack": 9, "splash": 1}')
on conflict (id) do update set sort = excluded.sort, name = excluded.name, riddle = excluded.riddle, blurb = excluded.blurb,
  recipe = excluded.recipe, dtype = excluded.dtype, m = excluded.m, fx = excluded.fx;

-- The Localization tab lists the new names.
do $$ declare src text := pg_get_functiondef('public.tr_content_rows()'::regprocedure); begin
  if position('public.combos' in src) = 0 then
    execute replace(src, 'union all select ''Skills'', name, ''Sigil: '' || id from public.sigils',
      'union all select ''Skills'', name, ''Combo: '' || id from public.combos
    union all select ''Skills'', name, ''Combo state: '' || id from public.combo_states
    union all select ''Skills'', name, ''Grand combo: '' || id from public.grand_combos
    union all select ''Skills'', riddle, ''Grand combo riddle: '' || name from public.grand_combos
    union all select ''Skills'', blurb, ''Grand combo: '' || name from public.grand_combos
    union all select ''Skills'', name, ''Sigil: '' || id from public.sigils');
  end if;
  if position('public.combos' in pg_get_functiondef('public.tr_content_rows()'::regprocedure)) = 0 then
    raise exception 'tr_content_rows was not patched';
  end if;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. The rules, shared by every engine
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.combo_state_of(dt text) returns text language sql immutable as $$
  select case coalesce(dt, 'physical') when 'fire' then 'burning' when 'frost' then 'chilled' when 'poison' then 'poisoned'
    when 'shadow' then 'cursed' when 'arcane' then 'marked' when 'lightning' then 'offbalance' else 'bleeding' end
$$;

-- The state a skill opens: a stun knocks off balance, lingering damage and weakening leave the state of their type.
-- fx.opens on a skill overrules it ('' = opens nothing).
create or replace function public.combo_opens(sk public.skills) returns text language plpgsql immutable as $$
begin
  if sk.fx ? 'opens' then return nullif(sk.fx ->> 'opens', ''); end if;
  if sk.stun then return 'offbalance'; end if;
  if sk.fx ? 'blight' then return 'poisoned'; end if;
  if sk.dot_turns > 0 and sk.summon is null then return public.combo_state_of(sk.dmg_type); end if;
  if sk.weak_turns > 0 then
    return case when coalesce(sk.dmg_type, 'physical') = 'physical' then 'offbalance' else public.combo_state_of(sk.dmg_type) end;
  end if;
  return null;
end $$;

-- The open state this skill would cash in now, or null. cs = {state: {t: last turn it is open, by: hero}}.
create or replace function public.combo_closes(cs jsonb, sk public.skills, p_turn int) returns text language plpgsql immutable as $$
declare op text;
begin
  if cs is null or cs = '{}'::jsonb or coalesce(sk.mult, 0) <= 0 then return null; end if;
  op := public.combo_opens(sk);
  if op is not null then return case when coalesce((cs -> op ->> 't')::int, -1) >= p_turn then op end; end if;
  return (select e.key from jsonb_each(cs) e where (e.value ->> 't')::int >= p_turn order by (e.value ->> 't')::int, e.key limit 1);
end $$;

-- What cashing in state st with a dt skill does.
--   b = extra damage share, pen = ignores resistance, splash = share of the blow every other foe takes, surge = the
--   lingering poison strikes at once, heal / mana = share of your bar, cds = turns off your other cooldowns,
--   crack = Poise, weak = [share, turns], swings = extra attacks, seep = [share of attack, turns] of poison,
--   leave = a state it opens again.
create or replace function public.combo_plan(st text, dt text, hpf numeric, alone boolean, venom boolean, chain int, duet boolean, mastery numeric)
returns jsonb language plpgsql stable set search_path = public as $$
declare b numeric; o jsonb := '{"crack": 1}'; heal numeric := 0;
begin
  case st
    when 'burning' then b := case when alone then 0.45 else 0.25 end; if not alone then o := o || '{"splash": 0.4}'; end if;
    when 'chilled' then b := 0.50;
    when 'bleeding' then b := 0.25; heal := 0.08;
    when 'poisoned' then b := case when venom then 0.15 else 0.40 end; if venom then o := o || '{"surge": true}'; end if;
    when 'cursed' then b := 0.20 + 0.60 * (1 - greatest(0, least(1, hpf)));
    when 'offbalance' then b := 0.20; o := o || '{"pen": true}';
    else b := 0.25; o := o || '{"cds": 1}';
  end case;
  case coalesce(dt, 'physical')
    when 'fire' then if st <> 'burning' then o := o || '{"leave": "burning"}'; end if;
    when 'frost' then o := o || '{"weak": [0.2, 2]}';
    when 'lightning' then o := o || '{"swings": 1}';
    when 'poison' then o := o || '{"seep": [0.25, 3]}';
    when 'shadow' then heal := heal + 0.05;
    when 'arcane' then o := o || '{"mana": 0.08}';
    else o := o || '{"crack": 2}';
  end case;
  if duet then o := o || jsonb_build_object('crack', (o ->> 'crack')::int + 1); end if;
  if heal > 0 then o := o || jsonb_build_object('heal', heal); end if;
  b := (b * (1 + public.soft_log(0.10 * greatest(0, chain - 1), 0.3)) * case when duet then 1.3 else 1 end + coalesce(mastery, 0)) * public.ct('combo_x');
  return o || jsonb_build_object('b', round(b, 3));
end $$;

-- The chain and the last states cashed in, after one more: {n: length, t: turn, h: [states]}.
create or replace function public.combo_chain(ch jsonb, st text, p_turn int) returns jsonb language plpgsql stable set search_path = public as $$
declare h jsonb;
begin
  if ch is null or coalesce((ch ->> 't')::int, -99) + public.ct('combo_chain')::int < p_turn then
    return jsonb_build_object('n', 1, 't', p_turn, 'h', jsonb_build_array(st));
  end if;
  h := coalesce(ch -> 'h', '[]'::jsonb) || to_jsonb(st);
  if jsonb_array_length(h) > 6 then h := h - 0; end if;
  return jsonb_build_object('n', coalesce((ch ->> 'n')::int, 0) + 1, 't', p_turn, 'h', h);
end $$;

-- The grand combo whose recipe the last states spell, the longest first.
create or replace function public.combo_grand(h jsonb) returns public.grand_combos language plpgsql stable security definer set search_path = public as $$
declare g public.grand_combos; a text[] := array(select jsonb_array_elements_text(coalesce(h, '[]'::jsonb)));
begin
  select x.* into g from public.grand_combos x
   where cardinality(a) >= cardinality(x.recipe) and a[cardinality(a) - cardinality(x.recipe) + 1 : cardinality(a)] = x.recipe
   order by cardinality(x.recipe) desc limit 1;
  return g;
end $$;

-- Pages in the book: +0.5% combo damage for each combo, +2% for each grand combo.
create or replace function public.combo_mastery(cid uuid) returns numeric language plpgsql stable security definer set search_path = public as $$
begin
  return coalesce((select sum(case when g.id is null then 0.005 else 0.02 end)
                     from public.hero_combos h left join public.grand_combos g on g.id = h.combo_id where h.character_id = cid), 0);
end $$;

-- Writes a combo into the heroes' books. {new: first time for cid, found: pages, first: nobody in Thornvale did it before}.
create or replace function public.combo_note(cid uuid, p_combo text, p_partner uuid, p_name text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare fresh boolean := false; first boolean := false; n int; g public.grand_combos;
begin
  if cid is null or p_combo is null then return '{}'::jsonb; end if;
  if p_partner is not null and p_partner <> cid
     and not exists (select 1 from public.hero_combos where character_id = p_partner and combo_id = p_combo)
     and exists (select 1 from public.characters where id = p_partner) then
    insert into public.hero_combos (character_id, combo_id) values (p_partner, p_combo) on conflict do nothing;
  end if;
  if exists (select 1 from public.hero_combos where character_id = cid and combo_id = p_combo) then return '{}'::jsonb; end if;
  insert into public.hero_combos (character_id, combo_id) values (cid, p_combo) on conflict do nothing;
  get diagnostics n = row_count;
  fresh := n > 0;
  -- Test heroes never take a first from a player. One hero claims a combo at a time and nobody waits for it: a long
  -- Auto-Battle catch-up holds its rows until it ends, and two of them would block each other.
  if fresh and not exists (select 1 from public.combo_firsts where combo_id = p_combo)
     and not exists (select 1 from public.lab_bots where character_id = cid)
     and pg_try_advisory_xact_lock(hashtext('combo_firsts'), hashtext(p_combo)) then
    insert into public.combo_firsts (combo_id, character_id, name) values (p_combo, cid, coalesce(p_name, '?')) on conflict do nothing;
    get diagnostics n = row_count;
    first := n > 0;
    if first then
      select * into g from public.grand_combos where id = p_combo;
      if g.id is not null then
        perform public.system_chat(format('%s is the first hero of Thornvale to land the grand combo %s!', p_name, g.name));
      end if;
    end if;
  end if;
  select count(*) into n from public.hero_combos where character_id = cid;
  return jsonb_build_object('new', fresh, 'found', n, 'first', first);
end $$;

-- How much an Auto-Battle or instinct hero values this skill now: more damage when it cashes a state in, and a nudge
-- to open one when none is open.
create or replace function public.combo_gain(cs jsonb, sk public.skills, p_turn int, hpf numeric) returns numeric language plpgsql immutable as $$
declare cl text := public.combo_closes(cs, sk, p_turn);
begin
  if cl is null then return 1; end if;
  return 1 + case cl when 'chilled' then 0.5 when 'cursed' then 0.2 + 0.6 * (1 - greatest(0, least(1, hpf))) when 'burning' then 0.45
                     when 'poisoned' then 0.45 when 'offbalance' then 0.35 else 0.3 end;
end $$;
create or replace function public.combo_pri(cs jsonb, sk public.skills, p_turn int) returns numeric language plpgsql immutable as $$
begin
  if public.combo_closes(cs, sk, p_turn) is not null then return 62; end if;
  if sk.mult > 0 and public.combo_opens(sk) is not null
     and not exists (select 1 from jsonb_each(coalesce(cs, '{}'::jsonb)) e where (e.value ->> 't')::int >= p_turn) then return 20; end if;
  return 0;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Fights with monsters: solo, party, Auto-Battle
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.poise_max(b public.battles) returns int language plpgsql stable security definer set search_path = public as $$
begin
  return public.ct(case coalesce(b.m_state -> 'cur' ->> 'kind', b.kind) when 'boss' then 'poise_boss' when 'guard' then 'poise_guard' else 'poise_normal' end)::int
         + case when b.group_id is null then 0
                else greatest(0, (select count(*)::int from public.battles x where x.group_id = b.group_id and x.status = 'active') - 1) end;
end $$;

create or replace function public.poise_broken(ms jsonb, p_turn int) returns boolean language sql immutable as $$
  select coalesce((ms -> 'po' ->> 'b')::int, -1) >= p_turn
$$;

-- Which foe stands in front: a blow that fells it must not mark the one that steps up.
create or replace function public.battle_front_sig(b public.battles) returns text language sql immutable as $$
  select concat_ws('|', b.m_state -> 'cur' ->> 'id', b.monster_name, jsonb_array_length(coalesce(b.m_state -> 'pack', '[]'::jsonb)),
                   coalesce(b.m_state ->> 'phase', '1'))
$$;

create or replace function public.battle_crack(b public.battles, n int) returns public.battles
language plpgsql security definer set search_path = public as $$
declare po jsonb := coalesce(b.m_state -> 'po', '{}'::jsonb); mx int; lf int;
begin
  if b.status <> 'active' or public.poise_broken(b.m_state, b.turn) then return b; end if;
  mx := coalesce((po ->> 'm')::int, public.poise_max(b));
  lf := coalesce((po ->> 'n')::int, mx) - n;
  if lf > 0 then
    b.m_state := b.m_state || jsonb_build_object('po', jsonb_build_object('m', mx, 'n', lf));
    return b;
  end if;
  -- It breaks: no strike and no planned move this turn, more damage until the end of the hero's next turn, and it
  -- will be one harder to break again.
  b.m_state := (b.m_state - array['next', 'counter', 'unleash', 'barrier', 'rally_hp'])
               || jsonb_build_object('po', jsonb_build_object('m', mx + 1, 'n', mx + 1, 'k', b.turn, 'b', b.turn + 1));
  b.log := b.log || public.log_ev(b.turn, 'hero', 'l_poise_break', jsonb_build_array(public.mthe(b), round((public.ct('broken_x') - 1) * 100)),
    format('%s breaks! It drops its next move, cannot strike this turn and takes %s%% more damage until the end of the next turn.', public.mthe(b), round((public.ct('broken_x') - 1) * 100)));
  return b;
end $$;

-- Every other foe within reach takes amt (never the last blow) and, if st is given, that state.
create or replace function public.battle_splash(b public.battles, amt numeric, dt text, st jsonb) returns public.battles
language plpgsql security definer set search_path = public as $$
declare pk jsonb := coalesce(b.m_state -> 'pack', '[]'::jsonb); e jsonb; i int; d int; tot int := 0; k int := 0; r numeric; ms jsonb;
begin
  for i in 0 .. jsonb_array_length(pk) - 1 loop
    e := pk -> i;
    continue when not coalesce((e ->> 'in')::boolean, false) or coalesce((e ->> 'hp')::int, 0) <= 1;
    r := least(0.9, greatest(-1, coalesce((e -> 'res' ->> dt)::numeric, 0)));
    d := least((e ->> 'hp')::int - 1, greatest(1, round(least(1e9, amt * (1 - r)))::int));
    e := e || jsonb_build_object('hp', (e ->> 'hp')::int - d, 'mx', coalesce((e ->> 'mx')::int, (e ->> 'hp')::int));
    if st is not null then
      ms := coalesce(e -> 'st' -> 'ms', '{}'::jsonb);
      e := e || jsonb_build_object('st', coalesce(e -> 'st', '{}'::jsonb) || jsonb_build_object('ms', ms || jsonb_build_object('cs', coalesce(ms -> 'cs', '{}'::jsonb) || st)));
    end if;
    pk := jsonb_set(pk, array[i::text], e);
    tot := tot + d; k := k + 1;
  end loop;
  if k > 0 then
    b.m_state := b.m_state || jsonb_build_object('pack', pk);
    b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + tot)::int;
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_combo_splash', jsonb_build_array(tot, public.dmg_word(dt)),
      format('It leaps to the others: %s%s damage in all.', tot, public.dmg_word(dt)));
  end if;
  return b;
end $$;

do $$ begin
  if to_regprocedure('public.battle_use_skill_v0344(public.battles,public.skills)') is null then
    alter function public.battle_use_skill(public.battles, public.skills) rename to battle_use_skill_v0344;
  end if;
  if to_regprocedure('public.battle_monster_strike_v0344(public.battles)') is null then
    alter function public.battle_monster_strike(public.battles) rename to battle_monster_strike_v0344;
  end if;
  if to_regprocedure('public.pvp_use_skill_v0344(public.pvp_fights,int,int,public.skills)') is null then
    alter function public.pvp_use_skill(public.pvp_fights, int, int, public.skills) rename to pvp_use_skill_v0344;
  end if;
end $$;

create or replace function public.battle_use_skill(b public.battles, sk public.skills) returns public.battles
language plpgsql security definer set search_path = public as $$
declare op text; cl text; opener text; duet boolean := false; pal text; ch jsonb; pl jsonb; cid text; cname text; dt text := coalesce(sk.dmg_type, 'physical');
        sig text; hits0 int := b.hits; dmg0 int := b.dmg_dealt; pen0 jsonb; blow int; rid jsonb; note jsonb; g public.grand_combos;
        pw numeric; venom boolean; same boolean; st jsonb; x jsonb; amt numeric; me text := b.character_id::text; tn int := b.turn;
begin
  if b.status <> 'active' then return public.battle_use_skill_v0344(b, sk); end if;
  op := public.combo_opens(sk);
  cl := public.combo_closes(b.m_state -> 'cs', sk, tn);
  if op is null and cl is null then return public.battle_use_skill_v0344(b, sk); end if;
  sig := public.battle_front_sig(b);

  if cl is not null then
    opener := b.m_state -> 'cs' -> cl ->> 'by';
    if opener is not null and opener <> me and b.group_id is not null then
      select x2.hero ->> 'name' into pal from public.battles x2 where x2.group_id = b.group_id and x2.character_id::text = opener;
      duet := pal is not null;
    end if;
    select c.id, c.name into cid, cname from public.combos c where c.state = cl and c.by_type = dt;
    ch := public.combo_chain(b.m_state -> 'ch', cl, tn);
    venom := b.dot_turns > 0 and b.dot_dmg > 0 and b.dot_type = 'poison';
    pl := public.combo_plan(cl, dt, b.monster_hp::numeric / greatest(1, b.monster_max_hp),
            not exists (select 1 from jsonb_array_elements(coalesce(b.m_state -> 'pack', '[]'::jsonb)) e where coalesce((e ->> 'in')::boolean, false)),
            venom, (ch ->> 'n')::int, duet, public.combo_mastery(b.character_id));
    b.m_state := b.m_state || jsonb_build_object('cs', (b.m_state -> 'cs') - cl, 'ch', ch);
    sk.mult := round(sk.mult * (1 + (pl ->> 'b')::numeric), 4);
    sk.exec_mult := round(sk.exec_mult * (1 + (pl ->> 'b')::numeric), 4);
    b.log := b.log || public.log_ev(tn, 'hero', 'l_combo', jsonb_build_array(cname, sk.name, (select s.name from public.combo_states s where s.id = cl), round((pl ->> 'b')::numeric * 100)),
      format('Combo: %s! %s cashes in %s for +%s%% damage.', cname, sk.name, (select s.name from public.combo_states s where s.id = cl), round((pl ->> 'b')::numeric * 100)));
    if duet then
      b.log := b.log || public.log_ev(tn, 'hero', 'l_combo_duet', jsonb_build_array(pal), format('A duet with %s: it lands harder, and mana comes back to both of you.', pal));
    end if;
    if (ch ->> 'n')::int > 1 then
      b.log := b.log || public.log_ev(tn, 'hero', 'l_combo_chain', jsonb_build_array((ch ->> 'n')::int), format('Chain of %s combos: each one hits harder than the last.', (ch ->> 'n')::int));
    end if;
    if pl ? 'pen' then
      pen0 := jsonb_build_object('pen', b.hero -> 'pen', 'spen', b.hero -> 'spen');
      b.hero := b.hero || '{"pen": 99, "spen": 99}';
    end if;
  end if;

  b := public.battle_use_skill_v0344(b, sk);
  same := b.status = 'active' and public.battle_front_sig(b) = sig;

  if cl is not null then
    if pen0 is not null then b.hero := b.hero || pen0; end if;
    blow := greatest(0, b.dmg_dealt - dmg0);
    pw := case when sk.kind = 'magic' then coalesce((b.hero ->> 'magic')::numeric, 1) else coalesce((b.hero ->> 'skill_power')::numeric, 1) end;
    rid := '[]'::jsonb;
    if pl ? 'heal' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'heal', 'p', pl -> 'heal')); end if;
    if pl ? 'mana' or duet then
      rid := rid || jsonb_build_array(jsonb_build_object('t', 'mana', 'p', coalesce((pl ->> 'mana')::numeric, 0) + case when duet then 0.05 else 0 end));
    end if;
    if same and pl ? 'weak' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'weak', 'p', pl -> 'weak' -> 0, 'turns', pl -> 'weak' -> 1)); end if;
    b := public.cm_apply(b, rid);
    if duet then
      update public.battles o set mana = least(o.max_mana, o.mana + round(o.max_mana * 0.05)::int)
       where o.group_id = b.group_id and o.character_id::text = opener and o.status = 'active' and o.id <> b.id;
    end if;
    if pl ? 'cds' then
      b.skill_cds := coalesce((select jsonb_object_agg(key, case when key = sk.id then value::int else greatest(0, value::int - (pl ->> 'cds')::int) end)
                                 from jsonb_each_text(b.skill_cds)), '{}'::jsonb);
    end if;
    if pl ? 'swings' and b.status = 'active' and not b.guarding then
      b.swings_left := b.swings_left + (pl ->> 'swings')::int; b.swings_total := b.swings_total + (pl ->> 'swings')::int;
      b.log := b.log || public.log_ev(tn, 'hero', 'l_combo_swing', '[]'::jsonb, 'The jolt carries you on: one more attack this turn.');
    end if;
    if same and pl ? 'splash' and blow > 0 then
      b := public.battle_splash(b, blow * (pl ->> 'splash')::numeric, dt, jsonb_build_object('burning', jsonb_build_object('t', tn + public.ct('combo_turns')::int, 'by', me)));
    end if;
    if same and pl ? 'surge' and b.dot_turns > 0 and b.dot_type = 'poison' then
      amt := b.dot_dmg::numeric * b.dot_turns; b.dot_turns := 0; b.dot_dmg := 0;
      b := public.cm_m_dmg(b, amt, 'poison', 'All the poison in it strikes at once');
      same := b.status = 'active' and public.battle_front_sig(b) = sig;
    end if;
    if same and pl ? 'seep' and b.dot_turns <= 0 then
      b.dot_dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * (pl -> 'seep' ->> 0)::numeric * pw)))::int;
      b.dot_turns := (pl -> 'seep' ->> 1)::int; b.dot_type := 'poison';
    end if;
    if same and pl ? 'leave' then
      b.m_state := b.m_state || jsonb_build_object('cs', coalesce(b.m_state -> 'cs', '{}'::jsonb)
                   || jsonb_build_object(pl ->> 'leave', jsonb_build_object('t', tn + public.ct('combo_turns')::int, 'by', me)));
    end if;
    if same then b := public.battle_crack(b, (pl ->> 'crack')::int); end if;

    -- A grand combo: the last states spell one of the secret recipes.
    g := public.combo_grand(ch -> 'h');
    if g.id is not null then
      b.m_state := b.m_state || jsonb_build_object('ch', (b.m_state -> 'ch') || '{"h": []}');
      b.log := b.log || public.log_ev(tn, 'hero', 'l_combo_grand', jsonb_build_array(g.name, g.blurb), format('GRAND COMBO: %s! %s', g.name, g.blurb));
      dmg0 := b.dmg_dealt;
      if b.status = 'active' then b := public.cm_m_dmg(b, public.hn(b, 'atk') * g.m * pw * public.ct('combo_x'), g.dtype, g.name); end if;
      blow := greatest(0, b.dmg_dealt - dmg0);
      same := b.status = 'active' and public.battle_front_sig(b) = sig;
      rid := '[]'::jsonb;
      if g.fx ? 'heal' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'heal', 'p', g.fx -> 'heal', 'party', true)); end if;
      if g.fx ? 'shield' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'shield', 'p', g.fx -> 'shield', 'party', true)); end if;
      if g.fx ? 'mana' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'mana', 'p', g.fx -> 'mana', 'party', true)); end if;
      if same and g.fx ? 'weak' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'weak', 'p', g.fx -> 'weak' -> 0, 'turns', g.fx -> 'weak' -> 1)); end if;
      b := public.cm_apply(b, rid);
      if g.fx ? 'splash' and b.status = 'active' and blow > 0 then b := public.battle_splash(b, blow * (g.fx ->> 'splash')::numeric, g.dtype, null); end if;
      if g.fx ? 'cds' then
        b.skill_cds := coalesce((select jsonb_object_agg(key, greatest(0, value::int - (g.fx ->> 'cds')::int)) from jsonb_each_text(b.skill_cds)), '{}'::jsonb);
      end if;
      if g.fx ? 'swings' and b.status = 'active' and not b.guarding then
        b.swings_left := b.swings_left + (g.fx ->> 'swings')::int; b.swings_total := b.swings_total + (g.fx ->> 'swings')::int;
      end if;
      if same and g.fx ? 'crack' then b := public.battle_crack(b, (g.fx ->> 'crack')::int); end if;
    end if;

    -- The book.
    foreach x in array array_remove(array[jsonb_build_array(cid, cname), case when g.id is not null then jsonb_build_array(g.id, g.name) end], null) loop
      note := public.combo_note(b.character_id, x ->> 0, case when duet then opener::uuid end, b.hero ->> 'name');
      if coalesce((note ->> 'new')::boolean, false) then
        b.log := b.log || public.log_ev(tn, 'info', 'l_combo_new', jsonb_build_array(x ->> 1, (note ->> 'found')::int), format('A new page in your Combo book: %s (%s found).', x ->> 1, note ->> 'found'));
      end if;
      if coalesce((note ->> 'first')::boolean, false) then
        b.log := b.log || public.log_ev(tn, 'info', 'l_combo_first', jsonb_build_array(x ->> 1), format('Nobody in Thornvale has landed %s before you. Your name goes into the book.', x ->> 1));
      end if;
    end loop;
  elsif same and op is not null and (b.hits > hits0 or coalesce(sk.mult, 0) = 0) then
    st := jsonb_build_object(op, jsonb_build_object('t', tn + public.ct('combo_turns')::int, 'by', me));
    b.m_state := coalesce(b.m_state, '{}'::jsonb) || jsonb_build_object('cs', coalesce(b.m_state -> 'cs', '{}'::jsonb) || st);
  end if;
  return b;
end $$;

-- A Broken foe does not strike on the turn it breaks (and does not walk either).
create or replace function public.battle_monster_strike(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
begin
  if b.status = 'active' and coalesce((b.m_state -> 'po' ->> 'k')::int, -1) = b.turn and not coalesce((b.m_state ->> 'rising')::boolean, false) then
    if not coalesce((b.m_state -> 'po' ->> 's')::boolean, false) then
      b.log := b.log || public.log_ev(b.turn, 'monster', 'l_poise_reels', jsonb_build_array(public.mthe(b)), format('%s reels, broken, and cannot strike.', public.mthe(b)));
      b.m_state := jsonb_set(b.m_state, '{po,s}', 'true');
    end if;
    b.stunned := false;
    if b.m_weak_turns > 0 then b.m_weak_turns := b.m_weak_turns - 1; end if;
    b.m_state := b.m_state - 'next' - 'counter' - 'hold';
    return b;
  end if;
  return public.battle_monster_strike_v0344(b);
end $$;
select pg_temp.patch('public.battle_monster_turn_v0170(public.battles)',
  'elsif b.group_id is null and b.distance > b.m_reach and not (coalesce(b.m_state, ''{}''::jsonb) ? ''hold'') then',
  'elsif b.group_id is null and b.distance > b.m_reach and not (coalesce(b.m_state, ''{}''::jsonb) ? ''hold'')
        and coalesce((b.m_state -> ''po'' ->> ''k'')::int, -1) <> b.turn /* v0345 broken */ then');

select pg_temp.patch('public.battle_hit(public.battles,numeric,boolean,text,text)',
  'return public.battle_hit_v0185(b, mult * ', 'return public.battle_hit_v0185(b, case when public.poise_broken(b.m_state, b.turn) then public.ct(''broken_x'') else 1 end /* v0345 */ * mult * ');

-- States and Poise belong to one foe: they go with it to the back of the pack and do not pass to the next.
select pg_temp.patch('public.m_pack_next(jsonb,text,integer)', '''p2'', ''p2_turn'', ''text''])', '''p2'', ''p2_turn'', ''text'', ''cs'', ''po'' /* v0345 */])');
select pg_temp.patch('public.m_phase2(jsonb,integer)', '(ms - ''p2'' - ''adapt''', '(ms - ''cs'' - ''po'' /* v0345 */ - ''p2'' - ''adapt''');
select pg_temp.patch('public.battle_target(public.battles,integer)', 'where key in (''adapt'', ', 'where key in (''cs'', ''po'', ''adapt'', ');
select pg_temp.patch('public.battle_target(public.battles,integer)', '(ms - array[''adapt'', ', '(ms - array[''cs'', ''po'', ''adapt'', ');

-- Auto-Battle: cash in what is open, open something when nothing is.
select pg_temp.patch('public.pick_skill(public.battles)', 'else public.cm_priority(public.b_cm(b), s) end desc,',
  'else greatest(public.cm_priority(public.b_cm(b), s), public.combo_pri(b.m_state -> ''cs'', s, b.turn)) /* v0345 */ end desc,');
select pg_temp.patch('public.pick_skill(public.battles)', '* (1 - public.m_res(b, s.dmg_type)) desc',
  '* (1 - public.m_res(b, s.dmg_type)) * public.combo_gain(b.m_state -> ''cs'', s, b.turn, b.monster_hp::numeric / greatest(1, b.monster_max_hp)) /* v0345 */ desc');

-- ---------------------------------------------------------------------------------------------------------------
-- 4. The ring and the battle for the land
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.pvp_crack(p public.pvp_fights, ti int, n int) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare t jsonb := p.state -> 'f' -> ti; po jsonb := coalesce(t -> 'po', '{}'::jsonb); mx int; lf int; rnd int := (p.state ->> 'round')::int;
begin
  if p.status <> 'active' or t ->> 'out' is not null or coalesce((po ->> 'b')::int, -1) >= rnd then return p; end if;
  mx := coalesce((po ->> 'm')::int, public.ct('poise_ring')::int);
  lf := coalesce((po ->> 'n')::int, mx) - n;
  if lf > 0 then return public.pvp_put(p, ti, jsonb_build_object('po', jsonb_build_object('m', mx, 'n', lf))); end if;
  -- Another hero never loses a turn to this: the guard drops and every blow bites deeper for a while.
  p := public.pvp_put(p, ti, jsonb_build_object('guard', false, 'po', jsonb_build_object('m', mx + 1, 'n', mx + 1, 'b', rnd + 1)));
  return public.pvp_say(p, 'info', format('%s''s Poise breaks: the guard drops, and they take %s%% more damage until the end of the next round.', t ->> 'name', round((public.ct('broken_ring_x') - 1) * 100)));
end $$;

create or replace function public.pvp_use_skill(p public.pvp_fights, ai int, ti int, sk public.skills) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare op text; cl text; opener text; pj int; duet boolean := false; ch jsonb; pl jsonb; cid text; cname text; sname text; dt text := coalesce(sk.dmg_type, 'physical');
        a jsonb := p.state -> 'f' -> ai; t jsonb; rnd int := (p.state ->> 'round')::int; side text := p.state -> 'f' -> ai ->> 'side'; nm text := p.state -> 'f' -> ai ->> 'name';
        rx numeric := public.ct('combo_ring_x'); hits0 numeric; deal0 numeric; pen0 jsonb; rid jsonb; note jsonb; g public.grand_combos; venom int := 0; blow numeric;
        x jsonb; j int; k int; pw numeric; me text := p.state -> 'f' -> ai ->> 'id'; hero boolean;
begin
  t := case when ti is not null then p.state -> 'f' -> ti end;
  if p.status <> 'active' or t is null or t ->> 'side' = side then return public.pvp_use_skill_v0344(p, ai, ti, sk); end if;
  op := public.combo_opens(sk);
  cl := public.combo_closes(t -> 'cs', sk, rnd);
  if op is null and cl is null then return public.pvp_use_skill_v0344(p, ai, ti, sk); end if;
  hits0 := public.pvp_fn(a, 'hits'); deal0 := public.pvp_fn(a, 'dealt');
  hero := me ~ '^[0-9a-f-]{36}$' and coalesce(a ->> 'company', '') = '';

  if cl is not null then
    opener := t -> 'cs' -> cl ->> 'by';
    if opener is not null and opener <> coalesce(me, '') then
      select (e.ord - 1)::int into pj from jsonb_array_elements(p.state -> 'f') with ordinality e(f, ord) where e.f ->> 'id' = opener and e.f ->> 'side' = side limit 1;
      duet := pj is not null;
    end if;
    select c.id, c.name into cid, cname from public.combos c where c.state = cl and c.by_type = dt;
    select s.name into sname from public.combo_states s where s.id = cl;
    ch := public.combo_chain(a -> 'ch', cl, rnd);
    select coalesce(sum((z ->> 'd')::numeric * (z ->> 't')::int), 0)::int into venom from jsonb_array_elements(coalesce(t -> 'dots', '[]'::jsonb)) z where z ->> 'ty' = 'poison';
    pl := public.combo_plan(cl, dt, public.pvp_fn(t, 'hp') / greatest(1, public.pvp_fn(t, 'max')), public.pvp_is_duel(p), venom > 0, (ch ->> 'n')::int, duet,
                            case when hero then public.combo_mastery(me::uuid) end);
    p := public.pvp_put(p, ti, jsonb_build_object('cs', (t -> 'cs') - cl));
    p := public.pvp_put(p, ai, jsonb_build_object('ch', ch));
    sk.mult := round(sk.mult * (1 + rx * (pl ->> 'b')::numeric), 4);
    sk.exec_mult := round(sk.exec_mult * (1 + rx * (pl ->> 'b')::numeric), 4);
    p := public.pvp_say(p, side, format('Combo: %s! %s cashes in %s%s for +%s%% damage.', cname, nm, sname,
           case when duet then format(' in a duet with %s', p.state -> 'f' -> pj ->> 'name') else '' end, round(rx * (pl ->> 'b')::numeric * 100)));
    if pl ? 'pen' then
      -- Between heroes half of the resistance is passed by, not all of it.
      pen0 := jsonb_build_object('pen', a -> 'pen', 'spen', a -> 'spen');
      p := public.pvp_put(p, ai, jsonb_build_object('pen', public.pvp_fn(a, 'pen') + 0.5, 'spen', public.pvp_fn(a, 'spen') + 0.5));
    end if;
  end if;

  p := public.pvp_use_skill_v0344(p, ai, ti, sk);
  a := p.state -> 'f' -> ai; t := p.state -> 'f' -> ti;

  if cl is not null then
    if pen0 is not null then p := public.pvp_put(p, ai, pen0); end if;
    blow := greatest(0, public.pvp_fn(a, 'dealt') - deal0);
    rid := '[]'::jsonb;
    if pl ? 'heal' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'heal', 'p', pl -> 'heal')); end if;
    if pl ? 'mana' or duet then rid := rid || jsonb_build_array(jsonb_build_object('t', 'mana', 'p', coalesce((pl ->> 'mana')::numeric, 0) + case when duet then 0.05 else 0 end)); end if;
    if pl ? 'weak' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'weak', 'p', pl -> 'weak' -> 0, 'turns', pl -> 'weak' -> 1)); end if;
    p := public.cm_apply_p(p, ai, ti, rid);
    if duet then
      a := p.state -> 'f' -> pj;
      p := public.pvp_put(p, pj, jsonb_build_object('mana', least(public.pvp_fn(a, 'mmax'), public.pvp_fn(a, 'mana') + round(public.pvp_fn(a, 'mmax') * 0.05))));
    end if;
    if pl ? 'cds' then
      a := p.state -> 'f' -> ai;
      p := public.pvp_put(p, ai, jsonb_build_object('cds', coalesce((select jsonb_object_agg(key, case when key = sk.id then value::int else greatest(0, value::int - (pl ->> 'cds')::int) end)
                                                                       from jsonb_each_text(a -> 'cds')), '{}'::jsonb)));
    end if;
    if pl ? 'swings' and p.status = 'active' and not coalesce((p.state -> 'f' -> ai ->> 'guard')::boolean, false) then
      a := p.state -> 'f' -> ai;
      p := public.pvp_put(p, ai, jsonb_build_object('swings', public.pvp_fn(a, 'swings') + 1, 'swings_total', public.pvp_fn(a, 'swings_total') + 1));
    end if;
    if pl ? 'splash' and blow > 0 and p.status = 'active' then
      k := 0;
      for j in select (e.ord - 1)::int from jsonb_array_elements(p.state -> 'f') with ordinality e(f, ord)
                where e.f ->> 'out' is null and e.f ->> 'side' <> side and e.ord - 1 <> ti order by e.ord limit 5 loop
        a := p.state -> 'f' -> j;
        p := public.pvp_put(p, j, jsonb_build_object('hp', greatest(1, public.pvp_fn(a, 'hp') - round(blow * (pl ->> 'splash')::numeric * 0.5)),
               'taken', public.pvp_fn(a, 'taken') + greatest(0, least(public.pvp_fn(a, 'hp') - 1, round(blow * (pl ->> 'splash')::numeric * 0.5)))));
        k := k + 1;
      end loop;
      if k > 0 then p := public.pvp_say(p, side, format('The fire leaps to %s more for %s each.', k, round(blow * (pl ->> 'splash')::numeric * 0.5))); end if;
    end if;
    t := p.state -> 'f' -> ti;
    if p.status = 'active' and t ->> 'out' is null then
      if pl ? 'surge' and venom > 0 then
        k := least(venom, public.pvp_fn(t, 'hp') - 1)::int;   -- never the last blow
        p := public.pvp_put(p, ti, jsonb_build_object('hp', public.pvp_fn(t, 'hp') - k, 'taken', public.pvp_fn(t, 'taken') + k,
               'dots', coalesce((select jsonb_agg(z) from jsonb_array_elements(t -> 'dots') z where z ->> 'ty' is distinct from 'poison'), '[]'::jsonb)));
        if k > 0 then p := public.pvp_say(p, side, format('All the poison in %s strikes at once for %s.', t ->> 'name', k)); end if;
      end if;
      if pl ? 'leave' then
        t := p.state -> 'f' -> ti;
        p := public.pvp_put(p, ti, jsonb_build_object('cs', coalesce(t -> 'cs', '{}'::jsonb) || jsonb_build_object(pl ->> 'leave', jsonb_build_object('t', rnd + public.ct('combo_turns')::int, 'by', me))));
      end if;
      p := public.pvp_crack(p, ti, (pl ->> 'crack')::int);
    end if;
    g := public.combo_grand(ch -> 'h');
    if g.id is not null then
      a := p.state -> 'f' -> ai;
      p := public.pvp_put(p, ai, jsonb_build_object('ch', (a -> 'ch') || '{"h": []}'));
      p := public.pvp_say(p, side, format('GRAND COMBO: %s lands %s! %s', nm, g.name, g.blurb));
      if p.status = 'active' and p.state -> 'f' -> ti ->> 'out' is null then
        pw := case when sk.kind = 'magic' then coalesce(nullif(public.pvp_fn(a, 'magic'), 0), 1) else 1 end;
        p := public.pvp_hit(p, ai, ti, g.m * pw * rx, false, format('%s strikes', g.name), g.dtype, true);
      end if;
      rid := '[]'::jsonb;
      if g.fx ? 'heal' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'heal', 'p', g.fx -> 'heal', 'party', true)); end if;
      if g.fx ? 'shield' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'shield', 'p', g.fx -> 'shield', 'party', true)); end if;
      if g.fx ? 'mana' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'mana', 'p', g.fx -> 'mana', 'party', true)); end if;
      if g.fx ? 'weak' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'weak', 'p', g.fx -> 'weak' -> 0, 'turns', g.fx -> 'weak' -> 1)); end if;
      p := public.cm_apply_p(p, ai, ti, rid);
      if g.fx ? 'crack' then p := public.pvp_crack(p, ti, (g.fx ->> 'crack')::int); end if;
    end if;
    if hero then
      foreach x in array array_remove(array[jsonb_build_array(cid, cname), case when g.id is not null then jsonb_build_array(g.id, g.name) end], null) loop
        note := public.combo_note(me::uuid, x ->> 0, case when duet and opener ~ '^[0-9a-f-]{36}$' then opener::uuid end, nm);
        if coalesce((note ->> 'new')::boolean, false) then
          p := public.pvp_say(p, 'info', format('A new page in %s''s Combo book: %s.', nm, x ->> 1));
        end if;
      end loop;
    end if;
  elsif p.status = 'active' and op is not null and t ->> 'out' is null and (public.pvp_fn(a, 'hits') > hits0 or coalesce(sk.mult, 0) = 0) then
    p := public.pvp_put(p, ti, jsonb_build_object('cs', coalesce(t -> 'cs', '{}'::jsonb)
           || jsonb_build_object(op, jsonb_build_object('t', rnd + public.ct('combo_turns')::int, 'by', me))));
  end if;
  return p;
end $$;

select pg_temp.patch('public.pvp_hit(public.pvp_fights,integer,integer,numeric,boolean,text,text,boolean)',
  '  return public.pvp_hit_v0185(p, ai, ti, mult, force_crit, label, dtype, p_pet);',
  '  if coalesce((p.state -> ''f'' -> ti -> ''po'' ->> ''b'')::int, -1) >= (p.state ->> ''round'')::int then mult := mult * public.ct(''broken_ring_x''); end if;   /* v0345 */
  return public.pvp_hit_v0185(p, ai, ti, mult, force_crit, label, dtype, p_pet);');
select pg_temp.patch('public.pvp_live_json(public.pvp_fights,uuid)', '''cm'', e.f -> ''cm'', ''role'', e.f -> ''role'')',
  '''cm'', e.f -> ''cm'', ''role'', e.f -> ''role'', ''cs'', e.f -> ''cs'', ''po'', e.f -> ''po'' /* v0345 */)');
select pg_temp.patch('public.siege_ai_turn(public.pvp_fights,integer)', 's.mult * s.hits desc limit 1; /* v0172 */',
  's.mult * s.hits * public.combo_gain(p.state -> ''f'' -> ti -> ''cs'', s, (p.state ->> ''round'')::int, 1) /* v0345 */ desc limit 1; /* v0172 */');

-- ---------------------------------------------------------------------------------------------------------------
-- 5. The Combo book
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.combo_book() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then return null; end if;
  return jsonb_build_object(
    -- Only what this hero has landed. The rest of the page stays blank.
    'combos', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'state', x.state, 'by', x.by_type, 'name', x.name, 'at', h.at, 'first', f.name) order by h.at)
                          from public.hero_combos h join public.combos x on x.id = h.combo_id left join public.combo_firsts f on f.combo_id = x.id
                         where h.character_id = c.id), '[]'::jsonb),
    'total', (select count(*) from public.combos),
    'grand', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('n', g.sort, 'riddle', g.riddle, 'first', f.name, 'first_at', f.at,
                       'steps', cardinality(g.recipe),
                       'id', case when h.character_id is not null then g.id end, 'name', case when h.character_id is not null then g.name end,
                       'blurb', case when h.character_id is not null then g.blurb end, 'recipe', case when h.character_id is not null then to_jsonb(g.recipe) end,
                       'dtype', case when h.character_id is not null then g.dtype end, 'm', case when h.character_id is not null then g.m end,
                       'fx', case when h.character_id is not null then g.fx end)) order by g.sort)
                from public.grand_combos g left join public.hero_combos h on h.combo_id = g.id and h.character_id = c.id
                left join public.combo_firsts f on f.combo_id = g.id),
    'mastery', public.combo_mastery(c.id));
end $$;

do $$ declare f text; begin
  foreach f in array array[
    'combo_state_of(text)', 'combo_opens(public.skills)', 'combo_closes(jsonb,public.skills,int)', 'combo_plan(text,text,numeric,boolean,boolean,int,boolean,numeric)',
    'combo_chain(jsonb,text,int)', 'combo_grand(jsonb)', 'combo_mastery(uuid)', 'combo_note(uuid,text,uuid,text)', 'combo_gain(jsonb,public.skills,int,numeric)',
    'combo_pri(jsonb,public.skills,int)', 'poise_max(public.battles)', 'poise_broken(jsonb,int)', 'battle_front_sig(public.battles)', 'battle_crack(public.battles,int)',
    'battle_splash(public.battles,numeric,text,jsonb)', 'battle_use_skill(public.battles,public.skills)', 'battle_use_skill_v0344(public.battles,public.skills)',
    'battle_monster_strike(public.battles)', 'battle_monster_strike_v0344(public.battles)', 'pvp_crack(public.pvp_fights,int,int)',
    'pvp_use_skill(public.pvp_fights,int,int,public.skills)', 'pvp_use_skill_v0344(public.pvp_fights,int,int,public.skills)'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;
revoke execute on function public.combo_book() from public, anon;
grant execute on function public.combo_book() to authenticated;
-- ---- Ukrainian (written by scripts/l10n0255/gen.mjs) ----
-- Interface, patch notes and journal lines (114)
with t(k, uk, src) as (values
  ('Combo book', 'Книга комбо', 'Combo book'),
  ('How combos work', 'Як працюють комбо', 'How combos work'),
  ('A skill that leaves something behind (a stun, a wound, a fire, a curse...) opens a state on the foe for 3 turns. A skill that only hits cashes it in. The state decides what you win, and the damage type of the second skill adds its own twist: seven states and seven damage types make 49 combos.', 'Уміння, яке щось лишає по собі (приголомшення, рану, вогонь, прокляття...), відкриває на ворогові стан на 3 ходи. Уміння, яке лише б''є, цей стан розряджає. Від стану залежить, що ви виграєте, а тип шкоди другого вміння додає щось своє: сім станів і сім типів шкоди дають 49 комбо.', 'A skill that leaves something behind (a stun, a wound, a fire, a curse...) opens a state on the foe for 3 turns. A skill that only hits cashes it in. The state decides what you win, and the damage type of the second skill adds its own twist: seven states and seven damage types make 49 combos.'),
  ('A page is written the first time you land a combo. Every page makes all your combos 0.5% stronger, a grand combo 2%. In a party you can cash in what a friend has opened. That is a duet: it hits harder, gives mana to both of you, and both of you get the page.', 'Сторінка з''являється, коли ви вперше проводите комбо. Кожна сторінка робить усі ваші комбо на 0,5% сильнішими, велике комбо — на 2%. У загоні можна розрядити стан, який відкрив друг. Це дует: він б''є сильніше, повертає ману вам обом, і сторінку отримуєте ви обоє.', 'A page is written the first time you land a combo. Every page makes all your combos 0.5% stronger, a grand combo 2%. In a party you can cash in what a friend has opened. That is a duet: it hits harder, gives mana to both of you, and both of you get the page.'),
  ('Combos found', 'Знайдено комбо', 'Combos found'),
  ('{0} of {1} grand combos found · all your combos are {2}% stronger', 'Знайдено великих комбо: {0} з {1} · усі ваші комбо сильніші на {2}%', '{0} of {1} grand combos found · all your combos are {2}% stronger'),
  ('Opened by: {0}.', 'Відкриває: {0}.', 'Opened by: {0}.'),
  ('(not when it is Burning you cash in)', '(крім випадку, коли ви розряджаєте саме Горіння)', '(not when it is Burning you cash in)'),
  ('First landed by {0}.', 'Уперше це комбо провів герой {0}.', 'First landed by {0}.'),
  ('Land it once to learn its name.', 'Проведіть його раз, щоб дізнатися назву.', 'Land it once to learn its name.'),
  ('Grand combos', 'Великі комбо', 'Grand combos'),
  ('What is a grand combo?', 'Що таке велике комбо?', 'What is a grand combo?'),
  ('Cash in the right states in the right order, each within 4 turns of the last, and something much bigger happens. Nobody will tell you the order: the book only has an old riddle for each. A whole party can work on one together, and the first hero of Thornvale to land one is named here forever.', 'Розрядіть потрібні стани в потрібному порядку, кожен не пізніше ніж за 4 ходи після попереднього, і станеться щось значно більше. Порядку вам ніхто не скаже: у книзі є лише стара загадка для кожного. Над одним комбо може працювати цілий загін, а ім''я першого героя Торнвейлу, який його проведе, лишиться тут назавжди.', 'Cash in the right states in the right order, each within 4 turns of the last, and something much bigger happens. Nobody will tell you the order: the book only has an old riddle for each. A whole party can work on one together, and the first hero of Thornvale to land one is named here forever.'),
  ('The order', 'Порядок', 'The order'),
  ('{0} states in a row', 'Станів поспіль: {0}', '{0} states in a row'),
  ('Nobody has landed it yet', 'Його ще ніхто не провів', 'Nobody has landed it yet'),
  ('{0}% of your attack as {1} damage', '{0}% вашої атаки, тип шкоди: {1}', '{0}% of your attack as {1} damage'),
  ('{0}% of it hits every other foe', '{0}% цієї шкоди отримує кожен інший ворог', '{0}% of it hits every other foe'),
  ('your side recovers {0}% health', 'ваш бік відновлює {0}% здоров''я', 'your side recovers {0}% health'),
  ('a shield worth {0}% of your health for your side', 'щит на {0}% здоров''я для вашого боку', 'a shield worth {0}% of your health for your side'),
  ('your side recovers {0}% mana', 'ваш бік відновлює {0}% мани', 'your side recovers {0}% mana'),
  ('the foe hits {0}% weaker for {1} turns', 'ворог б''є на {0}% слабше, ходів: {1}', 'the foe hits {0}% weaker for {1} turns'),
  ('every skill is ready {0} turns sooner', 'усі вміння готові раніше, ходів: {0}', 'every skill is ready {0} turns sooner'),
  ('{0} more attacks this turn', 'додаткових атак цього ходу: {0}', '{0} more attacks this turn'),
  ('its Poise breaks', 'його стійка ламається', 'its Poise breaks'),
  ('Grand combo {0}', 'Велике комбо {0}', 'Grand combo {0}'),
  ('Leaves the foe {0} for 3 turns: a skill that only hits can cash that in.', 'Відкриває на ворогові стан «{0}» на 3 ходи: його може розрядити вміння, яке лише б''є.', 'Leaves the foe {0} for 3 turns: a skill that only hits can cash that in.'),
  ('opens {0} {1}', 'відкриває {0} {1}', 'opens {0} {1}'),
  ('Cashes in whatever state is open on the foe.', 'Розряджає стан, відкритий на ворогові.', 'Cashes in whatever state is open on the foe.'),
  ('🔗 cashes in', '🔗 розряджає', '🔗 cashes in'),
  ('Its Poise is broken: it takes 30% more damage until the end of this turn.', 'Його стійку зламано: до кінця цього ходу він отримує на 30% більше шкоди.', 'Its Poise is broken: it takes 30% more damage until the end of this turn.'),
  ('Every combo cracks its Poise. When it breaks, the foe drops its next move, cannot strike that turn and takes 30% more damage until the end of your next turn.', 'Кожне комбо надколює його стійку. Коли вона ламається, ворог кидає свій наступний прийом, не може вдарити цього ходу й отримує на 30% більше шкоди до кінця вашого наступного ходу.', 'Every combo cracks its Poise. When it breaks, the foe drops its next move, cannot strike that turn and takes 30% more damage until the end of your next turn.'),
  ('💥 Broken: +30% damage', '💥 Стійку зламано: +30% шкоди', '💥 Broken: +30% damage'),
  ('Poise', 'Стійка', 'Poise'),
  ('Combos within 4 turns of each other: each one hits harder than the last.', 'Комбо з проміжком до 4 ходів: кожне б''є сильніше за попереднє.', 'Combos within 4 turns of each other: each one hits harder than the last.'),
  ('Chain ×{0}', 'Ланцюг ×{0}', 'Chain ×{0}'),
  ('lingering {0}/turn · {1}', 'тривала шкода {0} за хід · {1}', 'lingering {0}/turn · {1}'),
  ('· a duet with {0}', '· дует із героєм {0}', '· a duet with {0}'),
  ('The skills you fight with, the Skill tree, and the Combo book.', 'Уміння, якими ви б''єтеся, дерево навичок і Книга комбо.', 'The skills you fight with, the Skill tree, and the Combo book.'),
  ('🔗 Skill combos', '🔗 Комбо вмінь', '🔗 Skill combos'),
  ('Many skills leave something behind on a foe. That <strong>opens</strong> a state on it for <strong>3 turns</strong>. The next skill that only hits <strong>cashes the state in</strong> and wins something extra. Every skill says which of the two it does, on the Skills page and in the fight.', 'Багато вмінь щось лишають на ворогові. Це <strong>відкриває</strong> на ньому стан на <strong>3 ходи</strong>. Наступне вміння, яке лише б''є, <strong>розряджає цей стан</strong> і дає щось додаткове. На кожному вмінні написано, що саме воно робить: і на сторінці вмінь, і в бою.', 'Many skills leave something behind on a foe. That <strong>opens</strong> a state on it for <strong>3 turns</strong>. The next skill that only hits <strong>cashes the state in</strong> and wins something extra. Every skill says which of the two it does, on the Skills page and in the fight.'),
  ('The seven states', 'Сім станів', 'The seven states'),
  ('State', 'Стан', 'State'),
  ('What opens it', 'Що його відкриває', 'What opens it'),
  ('What you win', 'Що ви виграєте', 'What you win'),
  ('The twist of the second skill', 'Що додає друге вміння', 'The twist of the second skill'),
  ('<strong>Which state goes first?</strong> The one that runs out first. A skill that opens a state and also hits cashes in only its own state, when that one is already open. A plain Attack never uses a state up.', '<strong>Який стан розряджається першим?</strong> Той, що скінчиться раніше. Уміння, яке і відкриває стан, і б''є, розряджає лише свій власний стан, якщо він уже відкритий. Звичайна атака станів не витрачає.', '<strong>Which state goes first?</strong> The one that runs out first. A skill that opens a state and also hits cashes in only its own state, when that one is already open. A plain Attack never uses a state up.'),
  ('<strong>Chains.</strong> Combos within 4 turns of each other make a chain: each link adds 10% to what a combo wins, a little less after the third.', '<strong>Ланцюги.</strong> Комбо з проміжком до 4 ходів складаються в ланцюг: кожна ланка додає 10% до виграшу комбо, після третьої трохи менше.', '<strong>Chains.</strong> Combos within 4 turns of each other make a chain: each link adds 10% to what a combo wins, a little less after the third.'),
  ('<strong>Duets.</strong> In a party or a battle for a land, cash in what another hero opened: the combo wins 30% more, cracks one more point of Poise, and both of you recover 5% of your mana.', '<strong>Дуети.</strong> У загоні чи в битві за землю розрядіть стан, який відкрив інший герой: комбо дає на 30% більше, знімає ще одну поділку стійки, і ви обоє відновлюєте 5% мани.', '<strong>Duets.</strong> In a party or a battle for a land, cash in what another hero opened: the combo wins 30% more, cracks one more point of Poise, and both of you recover 5% of your mana.'),
  ('<strong>Poise.</strong> The small diamonds under a foe''s health bar. Every combo cracks one, physical ones two. Ordinary monsters have 3, guards 4 and bosses 5, plus one for each extra hero in a party. At zero the foe is <strong>Broken</strong>: it drops the move it was about to make, does not strike that turn and takes <strong>30% more damage</strong> until the end of your next turn. After that its Poise is back, one point higher. Save a combo for a wound-up blow.', '<strong>Стійка.</strong> Маленькі ромби під смугою здоров''я ворога. Кожне комбо надколює один, фізичне — два. У звичайних монстрів їх 3, у вартових 4, у босів 5, і ще по одному за кожного додаткового героя в загоні. На нулі <strong>стійку зламано</strong>: ворог кидає прийом, який готував, не б''є цього ходу й отримує <strong>на 30% більше шкоди</strong> до кінця вашого наступного ходу. Потім стійка повертається, на одну поділку більша. Прибережіть комбо для підготовленого удару.', '<strong>Poise.</strong> The small diamonds under a foe''s health bar. Every combo cracks one, physical ones two. Ordinary monsters have 3, guards 4 and bosses 5, plus one for each extra hero in a party. At zero the foe is <strong>Broken</strong>: it drops the move it was about to make, does not strike that turn and takes <strong>30% more damage</strong> until the end of your next turn. After that its Poise is back, one point higher. Save a combo for a wound-up blow.'),
  ('<strong>Grand combos.</strong> Twelve secret orders of three to five states. Each step must follow within 4 turns of the last. The Combo book holds a riddle for each one; the first hero of Thornvale to land one is announced to everybody and named in every book.', '<strong>Великі комбо.</strong> Дванадцять таємних послідовностей із трьох-п''яти станів. Кожен крок має йти не пізніше ніж за 4 ходи після попереднього. У Книзі комбо є загадка для кожного; про першого героя Торнвейлу, який проведе велике комбо, оголошують усім, і його ім''я стоїть у кожній книзі.', '<strong>Grand combos.</strong> Twelve secret orders of three to five states. Each step must follow within 4 turns of the last. The Combo book holds a riddle for each one; the first hero of Thornvale to land one is announced to everybody and named in every book.'),
  ('<strong>The Combo book</strong> (Skills, Combo book) keeps every combo you have landed. A page makes all your combos 0.5% stronger, a grand combo 2%.', '<strong>Книга комбо</strong> (Уміння, Книга комбо) зберігає кожне проведене комбо. Сторінка робить усі ваші комбо на 0,5% сильнішими, велике комбо — на 2%.', '<strong>The Combo book</strong> (Skills, Combo book) keeps every combo you have landed. A page makes all your combos 0.5% stronger, a grand combo 2%.'),
  ('<strong>Packs.</strong> States belong to the foe they were opened on. Turn to another one and they stay with the first, ticking down.', '<strong>Зграї.</strong> Стани належать тому ворогові, на якому їх відкрито. Якщо ви повернетеся до іншого, вони лишаться на першому і спливатимуть далі.', '<strong>Packs.</strong> States belong to the foe they were opened on. Turn to another one and they stay with the first, ticking down.'),
  ('<strong>The ring.</strong> Heroes can be Burning or Off balance too. There a combo wins 60% of the usual bonus, everyone has 4 points of Poise, and a Broken hero loses their guard and takes 20% more damage, but never loses a turn.', '<strong>Арена.</strong> Герої теж можуть горіти чи втрачати рівновагу. Там комбо дає 60% звичайної надбавки, у кожного 4 поділки стійки, а герой зі зламаною стійкою втрачає захист і отримує на 20% більше шкоди, але ходу не втрачає ніколи.', '<strong>The ring.</strong> Heroes can be Burning or Off balance too. There a combo wins 60% of the usual bonus, everyone has 4 points of Poise, and a Broken hero loses their guard and takes 20% more damage, but never loses a turn.'),
  ('<strong>Auto-Battle</strong> uses combos on its own: it opens a state with a skill that hits and cashes it in with the next one. It does not go looking for grand combos.', '<strong>Автобій</strong> користується комбо сам: відкриває стан умінням, яке ще й б''є, і розряджає його наступним. Великих комбо він не шукає.', '<strong>Auto-Battle</strong> uses combos on its own: it opens a state with a skill that hits and cashes it in with the next one. It does not go looking for grand combos.'),
  ('How a fight works: skill combos, reach and distance, damage types, monster traits and packs, bosses, companions and Auto-Battle.', 'Як проходить бій: комбо вмінь, досяжність і відстань, типи шкоди, риси монстрів і зграї, боси, супутники й Автобій.', 'How a fight works: skill combos, reach and distance, damage types, monster traits and packs, bosses, companions and Auto-Battle.'),
  ('💥 broken', '💥 стійку зламано', '💥 broken'),
  ('Poise broken: takes 20% more damage until the end of the round', 'Стійку зламано: отримує на 20% більше шкоди до кінця раунду', 'Poise broken: takes 20% more damage until the end of the round'),
  ('◆ Poise {0}/{1}', '◆ Стійка {0}/{1}', '◆ Poise {0}/{1}'),
  ('Every combo cracks it. At zero the hero is Broken', 'Кожне комбо її надколює. На нулі стійку героя зламано', 'Every combo cracks it. At zero the hero is Broken'),
  ('Fire that lingers or weakens', 'вогонь, що палає далі або послаблює', 'Fire that lingers or weakens'),
  ('+45% damage. When other foes stand near: +25%, and the fire leaps to each of them for 40% of the blow and leaves them Burning too.', '+45% шкоди. Якщо поруч є інші вороги: +25%, і вогонь перекидається на кожного з них із силою 40% удару, лишаючи горіти і їх.', '+45% damage. When other foes stand near: +25%, and the fire leaps to each of them for 40% of the blow and leaves them Burning too.'),
  ('Chilled', 'Обмороження', 'Chilled'),
  ('Frost that slows and weakens', 'мороз, що сковує і послаблює', 'Frost that slows and weakens'),
  ('+50% damage.', '+50% шкоди.', '+50% damage.'),
  ('Wounds that keep bleeding', 'рани, що кровоточать далі', 'Wounds that keep bleeding'),
  ('+25% damage, and you recover 8% of your health.', '+25% шкоди, і ви відновлюєте 8% здоров''я.', '+25% damage, and you recover 8% of your health.'),
  ('Poisoned', 'Отруєння', 'Poisoned'),
  ('Poison and blight', 'отрута й гниль', 'Poison and blight'),
  ('+15% damage, and all the poison left in the foe strikes at once. With no poison left to strike: +40% damage.', '+15% шкоди, і вся отрута, що лишилася у ворогові, б''є одразу. Якщо отрути не лишилося: +40% шкоди.', '+15% damage, and all the poison left in the foe strikes at once. With no poison left to strike: +40% damage.'),
  ('Cursed', 'Прокляття', 'Cursed'),
  ('Shadow that lingers or weakens', 'тінь, що не відпускає або послаблює', 'Shadow that lingers or weakens'),
  ('+20% damage, growing to +80% as the foe comes close to death.', '+20% шкоди, і до +80%, що ближче ворог до смерті.', '+20% damage, growing to +80% as the foe comes close to death.'),
  ('Off balance', 'Втрата рівноваги', 'Off balance'),
  ('Stuns, lightning and crippling blows', 'приголомшення, блискавка й удари, що калічать', 'Stuns, lightning and crippling blows'),
  ('+20% damage, and the blow goes through armor and resistances.', '+20% шкоди, і удар проходить крізь броню та опори.', '+20% damage, and the blow goes through armor and resistances.'),
  ('Marked', 'Мітка', 'Marked'),
  ('Arcane light and song that lingers or weakens', 'чарівне світло й пісня, що не стихають або послаблюють', 'Arcane light and song that lingers or weakens'),
  ('+25% damage, and your other skills are ready one turn sooner.', '+25% шкоди, і решта ваших умінь готова на хід раніше.', '+25% damage, and your other skills are ready one turn sooner.'),
  ('cracks two points of Poise instead of one', 'надколює дві поділки стійки замість однієї', 'cracks two points of Poise instead of one'),
  ('leaves the foe Burning, open for the next combo', 'лишає ворога горіти: стан для наступного комбо', 'leaves the foe Burning, open for the next combo'),
  ('the foe hits 20% weaker for 2 turns', 'ворог б''є на 20% слабше 2 ходи', 'the foe hits 20% weaker for 2 turns'),
  ('you get one more attack this turn', 'ви отримуєте ще одну атаку цього ходу', 'you get one more attack this turn'),
  ('poison seeps in for 3 turns', 'отрута просочується ще 3 ходи', 'poison seeps in for 3 turns'),
  ('you recover 5% of your health', 'ви відновлюєте 5% здоров''я', 'you recover 5% of your health'),
  ('you recover 8% of your mana', 'ви відновлюєте 8% мани', 'you recover 8% of your mana'),
  ('+{0}% damage', '+{0}% шкоди', '+{0}% damage'),
  ('ignores armor', 'крізь броню', 'ignores armor'),
  ('leaps to the others', 'перекидається на інших', 'leaps to the others'),
  ('all the poison strikes', 'б''є вся отрута', 'all the poison strikes'),
  ('+{0}% health', '+{0}% здоров''я', '+{0}% health'),
  ('skills ready sooner', 'вміння готові раніше', 'skills ready sooner'),
  ('one more attack', 'ще одна атака', 'one more attack'),
  ('it hits {0}% weaker', 'ворог б''є на {0}% слабше', 'it hits {0}% weaker'),
  ('leaves poison', 'лишає отруту', 'leaves poison'),
  ('leaves it Burning', 'лишає Горіння', 'leaves it Burning'),
  ('Skill combos', 'Комбо вмінь', 'Skill combos'),
  ('Skills work together now. A skill that leaves something behind (a stun, a wound, fire, frost, poison, a curse or a mark) opens a state on the foe for 3 turns, and the next skill that only hits cashes it in: bigger hits, healing, poison that strikes all at once, fire that leaps to the whole pack. Seven states and seven damage types make 49 combos, and no two are the same.', 'Відтепер уміння працюють разом. Уміння, яке щось лишає по собі (приголомшення, рану, вогонь, мороз, отруту, прокляття чи мітку), відкриває на ворогові стан на 3 ходи, а наступне вміння, яке лише б''є, його розряджає: сильніші удари, лікування, отрута, що б''є одразу вся, вогонь, що перекидається на цілу зграю. Сім станів і сім типів шкоди дають 49 комбо, і двох однакових немає.', 'Skills work together now. A skill that leaves something behind (a stun, a wound, fire, frost, poison, a curse or a mark) opens a state on the foe for 3 turns, and the next skill that only hits cashes it in: bigger hits, healing, poison that strikes all at once, fire that leaps to the whole pack. Seven states and seven damage types make 49 combos, and no two are the same.'),
  ('Every skill says what it opens or that it cashes in. In a fight the open states stand under the foe''s health bar with the turns left, and a skill that would land a combo now lights up and says what it wins.', 'На кожному вмінні написано, який стан воно відкриває або що воно розряджає. У бою відкриті стани видно під смугою здоров''я ворога разом із ходами, що лишилися, а вміння, яке зараз проведе комбо, світиться й каже, що воно дасть.', 'Every skill says what it opens or that it cashes in. In a fight the open states stand under the foe''s health bar with the turns left, and a skill that would land a combo now lights up and says what it wins.'),
  ('Poise: every combo cracks a foe''s Poise. When it breaks, the foe drops the move it was about to make, cannot strike that turn and takes 30% more damage until the end of your next turn. A combo at the right moment stops a wound-up blow.', 'Стійка: кожне комбо надколює стійку ворога. Коли вона ламається, ворог кидає прийом, який готував, не може вдарити цього ходу й отримує на 30% більше шкоди до кінця вашого наступного ходу. Вчасне комбо зупиняє підготовлений удар.', 'Poise: every combo cracks a foe''s Poise. When it breaks, the foe drops the move it was about to make, cannot strike that turn and takes 30% more damage until the end of your next turn. A combo at the right moment stops a wound-up blow.'),
  ('Duets: in a party you can cash in what a friend has opened. It hits harder, cracks more Poise and gives mana to both of you. Combos close together make a chain, and each link is stronger than the last.', 'Дуети: у загоні можна розрядити стан, який відкрив друг. Такий удар сильніший, більше надколює стійку й повертає ману вам обом. Комбо одне за одним складаються в ланцюг, і кожна ланка сильніша за попередню.', 'Duets: in a party you can cash in what a friend has opened. It hits harder, cracks more Poise and gives mana to both of you. Combos close together make a chain, and each link is stronger than the last.'),
  ('The Combo book, a new page under Skills. It writes down every combo you land, and every page makes all your combos a little stronger.', 'Книга комбо, нова сторінка в розділі «Уміння». Вона записує кожне проведене комбо, і кожна сторінка робить усі ваші комбо трохи сильнішими.', 'The Combo book, a new page under Skills. It writes down every combo you land, and every page makes all your combos a little stronger.'),
  ('Twelve secret grand combos. The book has only an old riddle for each. The first hero of Thornvale to land one is announced to everybody and stays in the book of every player.', 'Дванадцять таємних великих комбо. У книзі для кожного є лише стара загадка. Про першого героя Торнвейлу, який проведе таке комбо, оголосять усім, і його ім''я лишиться в книзі кожного гравця.', 'Twelve secret grand combos. The book has only an old riddle for each. The first hero of Thornvale to land one is announced to everybody and stays in the book of every player.'),
  ('Combos work in the ring and in the battle for a land too, with smaller numbers. Auto-Battle uses them on its own.', 'Комбо працюють і на арені, і в битві за землю, з меншими числами. Автобій користується ними сам.', 'Combos work in the ring and in the battle for a land too, with smaller numbers. Auto-Battle uses them on its own.'),
  ('The guide has a chapter about combos under Combat.', 'У довіднику є розділ про комбо, вкладка «Бій».', 'The guide has a chapter about combos under Combat.'),
  ('{0} is the first hero of Thornvale to land the grand combo {1}!', '{0}: перший герой Торнвейлу, який провів велике комбо «{1}»!', '{0} is the first hero of Thornvale to land the grand combo {1}!'),
  ('{0}''s Poise breaks: the guard drops, and they take {1}% more damage until the end of the next round.', 'Стійку героя {0} зламано: захист спадає, і до кінця наступного раунду він отримує на {1}% більше шкоди.', '{0}''s Poise breaks: the guard drops, and they take {1}% more damage until the end of the next round.'),
  ('A new page in {0}''s Combo book: {1}.', 'Нова сторінка в Книзі комбо героя {0}: {1}.', 'A new page in {0}''s Combo book: {1}.'),
  ('All the poison in {0} strikes at once for {1}.', 'Уся отрута в герої {0} б''є одразу: {1}.', 'All the poison in {0} strikes at once for {1}.'),
  ('All the poison in it strikes at once', 'Уся отрута в ньому б''є одразу', 'All the poison in it strikes at once'),
  ('Combo: {0}! {1} cashes in {2}{3} for +{4}% damage.', 'Комбо: {0}! {1} розряджає стан «{2}»{3}: +{4}% шкоди.', 'Combo: {0}! {1} cashes in {2}{3} for +{4}% damage.'),
  ('GRAND COMBO: {0} lands {1}! {2}', 'ВЕЛИКЕ КОМБО: {0} проводить «{1}»! {2}', 'GRAND COMBO: {0} lands {1}! {2}'),
  ('in a duet with {0}', 'у дуеті з героєм {0}', 'in a duet with {0}'),
  ('The fire leaps to {0} more for {1} each.', 'Вогонь перекидається ще на {0}, по {1} кожному.', 'The fire leaps to {0} more for {1} each.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.34.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (10)
with t(k, uk, src) as (values
  ('l_combo', 'Комбо: {0}! {1} розряджає стан «{2}»: +{3}% шкоди.', 'Combo: {0}! {1} cashes in {2} for +{3}% damage.'),
  ('l_combo_chain', 'Ланцюг комбо: {0}. Кожне б''є сильніше за попереднє.', 'Chain of {0} combos: each one hits harder than the last.'),
  ('l_combo_duet', 'Дует із героєм {0}: удар сильніший, і мана повертається вам обом.', 'A duet with {0}: it lands harder, and mana comes back to both of you.'),
  ('l_combo_first', 'До вас ніхто в Торнвейлі не проводив комбо «{0}». Ваше ім''я вписано в книгу.', 'Nobody in Thornvale has landed {0} before you. Your name goes into the book.'),
  ('l_combo_grand', 'ВЕЛИКЕ КОМБО: {0}! {1}', 'GRAND COMBO: {0}! {1}'),
  ('l_combo_new', 'Нова сторінка у вашій Книзі комбо: {0} (знайдено: {1}).', 'A new page in your Combo book: {0} ({1} found).'),
  ('l_combo_splash', 'Перекидається на інших: разом {0}{1} шкоди.', 'It leaps to the others: {0}{1} damage in all.'),
  ('l_combo_swing', 'Розряд несе вас далі: ще одна атака цього ходу.', 'The jolt carries you on: one more attack this turn.'),
  ('l_poise_break', '{0}: стійку зламано! Наступний прийом зірвано, удару цього ходу не буде, а шкоди на {1}% більше до кінця наступного ходу.', '{0} breaks! It drops its next move, cannot strike this turn and takes {1}% more damage until the end of the next turn.'),
  ('l_poise_reels', '{0} хитається зі зламаною стійкою й не може вдарити.', '{0} reels, broken, and cannot strike.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.34.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (92)
with t(k, uk, src) as (values
  ('Burning', 'Горіння', 'Burning'),
  ('Chilled', 'Обмороження', 'Chilled'),
  ('Bleeding', 'Кровотеча', 'Bleeding'),
  ('Poisoned', 'Отруєння', 'Poisoned'),
  ('Cursed', 'Прокляття', 'Cursed'),
  ('Off balance', 'Втрата рівноваги', 'Off balance'),
  ('Marked', 'Мітка', 'Marked'),
  ('Forge Blow', 'Удар кузні', 'Forge Blow'),
  ('Wildfire', 'Лісова пожежа', 'Wildfire'),
  ('Steamburst', 'Вибух пари', 'Steamburst'),
  ('Firestorm', 'Вогняна буря', 'Firestorm'),
  ('Toxic Blaze', 'Отруйне полум''я', 'Toxic Blaze'),
  ('Black Flame', 'Чорне полум''я', 'Black Flame'),
  ('Phoenix Light', 'Світло фенікса', 'Phoenix Light'),
  ('Icebreaker', 'Криголам', 'Icebreaker'),
  ('Meltdown', 'Велика відлига', 'Meltdown'),
  ('Heart of Winter', 'Серце зими', 'Heart of Winter'),
  ('White Storm', 'Біла буря', 'White Storm'),
  ('Winterbane', 'Зимова згуба', 'Winterbane'),
  ('Black Ice', 'Чорний лід', 'Black Ice'),
  ('Frozen Prism', 'Крижана призма', 'Frozen Prism'),
  ('Open Wound', 'Відкрита рана', 'Open Wound'),
  ('Cauterize', 'Припікання', 'Cauterize'),
  ('Red Frost', 'Червоний іній', 'Red Frost'),
  ('Blood Spark', 'Кривава іскра', 'Blood Spark'),
  ('Festering Cut', 'Гнійний поріз', 'Festering Cut'),
  ('Crimson Tide', 'Багряний приплив', 'Crimson Tide'),
  ('Crimson Rite', 'Багряний обряд', 'Crimson Rite'),
  ('Burst Blister', 'Луснутий пухир', 'Burst Blister'),
  ('Swamp Gas', 'Болотяний газ', 'Swamp Gas'),
  ('Crystal Venom', 'Кристалічна отрута', 'Crystal Venom'),
  ('Acid Rain', 'Кислотний дощ', 'Acid Rain'),
  ('Overdose', 'Завелика доза', 'Overdose'),
  ('Rotting Shade', 'Тлінна тінь', 'Rotting Shade'),
  ('Bitter Cure', 'Гіркі ліки', 'Bitter Cure'),
  ('Doomstroke', 'Удар приреченості', 'Doomstroke'),
  ('Hellfire', 'Пекельний вогонь', 'Hellfire'),
  ('Tomb Frost', 'Холод гробниці', 'Tomb Frost'),
  ('Ill Omen', 'Лиха прикмета', 'Ill Omen'),
  ('Witch''s Brew', 'Відьомське вариво', 'Witch''s Brew'),
  ('Nightfall', 'Ніч спадає', 'Nightfall'),
  ('Exorcism', 'Екзорцизм', 'Exorcism'),
  ('Topple', 'Повалення', 'Topple'),
  ('Blast Back', 'Вибухова хвиля', 'Blast Back'),
  ('Thin Ice', 'Тонкий лід', 'Thin Ice'),
  ('Skyfall', 'Небо падає', 'Skyfall'),
  ('Snakebite', 'Укус змії', 'Snakebite'),
  ('The Long Fall', 'Довге падіння', 'The Long Fall'),
  ('Force Wave', 'Хвиля сили', 'Force Wave'),
  ('Bullseye', 'У яблучко', 'Bullseye'),
  ('Beacon', 'Маяк', 'Beacon'),
  ('Frozen Star', 'Замерзла зоря', 'Frozen Star'),
  ('Lightning Rod', 'Громовідвід', 'Lightning Rod'),
  ('Tainted Sign', 'Зіпсований знак', 'Tainted Sign'),
  ('Blind Star', 'Сліпа зоря', 'Blind Star'),
  ('Revelation', 'Одкровення', 'Revelation'),
  ('Winter''s Grave', 'Могила зими', 'Winter''s Grave'),
  ('The Long Burn', 'Довге горіння', 'The Long Burn'),
  ('Black Sun', 'Чорне сонце', 'Black Sun'),
  ('Grave Bell', 'Могильний дзвін', 'Grave Bell'),
  ('Plague Wind', 'Чумний вітер', 'Plague Wind'),
  ('The Red Feast', 'Червоний бенкет', 'The Red Feast'),
  ('Mountainfall', 'Падіння гори', 'Mountainfall'),
  ('Day of Judgment', 'Судний день', 'Day of Judgment'),
  ('Curtain of Stars', 'Завіса із зір', 'Curtain of Stars'),
  ('The Wild Hunt', 'Дике полювання', 'The Wild Hunt'),
  ('The Pale Rider', 'Блідий вершник', 'The Pale Rider'),
  ('The Unmaking', 'Розтворення', 'The Unmaking'),
  ('First the cold, then the stumble. The cold comes back for whoever is still on the ground.', 'Спершу холод, потім падіння. Холод повертається по того, хто досі на землі.', 'First the cold, then the stumble. The cold comes back for whoever is still on the ground.'),
  ('A fire that has been through the ice is not afraid of anything. Light it, freeze it, light it again.', 'Вогонь, що пройшов крізь кригу, нічого не боїться. Запали його, заморозь і запали знову.', 'A fire that has been through the ice is not afraid of anything. Light it, freeze it, light it again.'),
  ('Two suns rose over the drowned city. Between them somebody spoke a curse.', 'Два сонця зійшли над затопленим містом. Поміж ними хтось промовив прокляття.', 'Two suns rose over the drowned city. Between them somebody spoke a curse.'),
  ('The bell tolls once for the curse, once for the cup, and once more for the curse.', 'Дзвін б''є раз за прокляття, раз за келих отрути і ще раз за прокляття.', 'The bell tolls once for the curse, once for the cup, and once more for the curse.'),
  ('Poison the well, trip the messenger, poison the well again.', 'Отруй криницю, постав гінцеві підніжку, отруй криницю знову.', 'Poison the well, trip the messenger, poison the well again.'),
  ('The wolf bites, the deer stumbles, the wolf eats.', 'Вовк кусає, олень спотикається, вовк їсть.', 'The wolf bites, the deer stumbles, the wolf eats.'),
  ('Push a mountain three times and it only laughs. The old monks counted to four.', 'Штовхни гору тричі, і вона лише засміється. Старі ченці рахували до чотирьох.', 'Push a mountain three times and it only laughs. The old monks counted to four.'),
  ('The sinner burns, the light finds the sinner, the sinner burns.', 'Грішник горить, світло знаходить грішника, грішник горить.', 'The sinner burns, the light finds the sinner, the sinner burns.'),
  ('Name a star, trip over your own feet, name the star again. The audience will weep.', 'Назви зорю, спіткнися на рівному, назви зорю знову. Глядачі плакатимуть.', 'Name a star, trip over your own feet, name the star again. The audience will weep.'),
  ('Blood on the snow. The horn names the prey. The prey loses its footing.', 'Кров на снігу. Ріг називає здобич. Здобич втрачає опору.', 'Blood on the snow. The horn names the prey. The prey loses its footing.'),
  ('The rider brings sickness first, then dread. Winter only comes to clean up.', 'Вершник приносить спершу хворобу, потім жах. Зима приходить лише прибрати.', 'The rider brings sickness first, then dread. Winter only comes to clean up.'),
  ('No one hero has ever done this. Fire, ice, venom, a curse, and at the very last a light to see what is left.', 'Жоден герой ніколи не зробив цього сам. Вогонь, лід, отрута, прокляття і наостанок світло, щоб побачити, що лишилося.', 'No one hero has ever done this. Fire, ice, venom, a curse, and at the very last a light to see what is left.'),
  ('Every winter at once closes over it.', 'Усі зими одразу змикаються над ним.', 'Every winter at once closes over it.'),
  ('The flame comes back twice as tall.', 'Полум''я повертається вдвічі вищим.', 'The flame comes back twice as tall.'),
  ('A second sun goes up, and gives no light at all.', 'Сходить друге сонце й не дає ані краплі світла.', 'A second sun goes up, and gives no light at all.'),
  ('A bell rings under the earth, and it answers.', 'Під землею б''є дзвін, і ворог йому відповідає.', 'A bell rings under the earth, and it answers.'),
  ('A green wind goes through all of them.', 'Зелений вітер проходить крізь усіх.', 'A green wind goes through all of them.'),
  ('It has nowhere left to stand.', 'Йому більше ніде стояти.', 'It has nowhere left to stand.'),
  ('You drink until your own wounds close.', 'Ви п''єте, доки не затягнуться власні рани.', 'You drink until your own wounds close.'),
  ('The verdict is read aloud, and it is short.', 'Вирок читають уголос, і він короткий.', 'The verdict is read aloud, and it is short.'),
  ('The whole sky takes a bow.', 'Усе небо вклоняється.', 'The whole sky takes a bow.'),
  ('Hooves and thunder go over it.', 'По ньому проносяться копита й грім.', 'Hooves and thunder go over it.'),
  ('Something on a pale horse rides through it and does not look back.', 'Щось на блідому коні проїжджає крізь нього й не озирається.', 'Something on a pale horse rides through it and does not look back.'),
  ('For a moment there is nothing there, and then there really is nothing there.', 'На мить там нічого немає, а потім там справді нічого немає.', 'For a moment there is nothing there, and then there really is nothing there.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.34.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
