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
  -- Test heroes never take a first from a player.
  if fresh and not exists (select 1 from public.combo_firsts where combo_id = p_combo)
     and not exists (select 1 from public.lab_bots where character_id = cid) then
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
