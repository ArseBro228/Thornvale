-- v0.34.6: answers. From level 12 a hero readies one answer, and it fires by itself on the enemy's turn when the right
-- thing happens: a dangerous move comes, a blow wounds you, you slip a blow, a foe steps up to you, your health runs
-- low, or a blow would kill. Three per class (levels 12, 18 and 24); some of them also help a party member.
--
-- battles.h_state.an / the ring's f.an = {id, r: first turn it is ready again}. A hero who never chose uses the first
-- answer of the class. Answers leave combo states (0255), so an answer on the enemy's turn sets up your own turn.
-- Hooks: battle_monster_strike, battle_pack_strike, battle_monster_advance, battle_hurt (a killing blow), pvp_hit.
-- Re-runnable.

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Data
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.answers (
  id text primary key, class text not null, sort int not null, name text not null,
  when_text text not null,   -- when it fires, for the card
  what text not null,        -- what it does, for the card
  line text not null,        -- the fight log
  trig text[] not null, ally boolean not null default false, min_level int not null, cd int not null,
  dtype text not null default 'physical', fx jsonb not null default '{}');
alter table public.answers enable row level security;
drop policy if exists "answers are public" on public.answers;
create policy "answers are public" on public.answers for select using (true);
grant select on public.answers to anon, authenticated;

-- trig: heavy (an announced blow), hit (a blow wounded you), dodge, near (it steps within its reach), low (below 35%
-- health), death (a blow would kill). ally: also for a party member (low and death).
-- fx: brace (the blow is halved and leaves no daze or seal), hit (share of your attack), back (steps), heal, shield, mana
-- (shares of the bar), weak [share, turns], opens (a combo state), cds (turns off cooldowns), crack (Poise, before the
-- blow), save (share of health you are left with).
insert into public.answers (id, class, sort, name, when_text, what, line, trig, ally, min_level, cd, dtype, fx) values
  ('shield_catch', 'warden', 1, 'Shield Catch', 'an announced blow comes',
   'The blow is halved, you hit back for 80% of your attack and the foe is left Off balance.', 'The blow rings on the shield and goes back where it came from.',
   '{heavy}', false, 12, 6, 'physical', '{"brace": true, "hit": 0.8, "opens": "offbalance"}'),
  ('blood_debt', 'warden', 2, 'Blood Debt', 'a blow wounds you',
   'You strike back for 70% of your attack and leave the foe Bleeding.', 'Nobody draws blood for free.',
   '{hit}', false, 18, 4, 'physical', '{"hit": 0.7, "opens": "bleeding"}'),
  ('last_wall', 'warden', 3, 'Last Wall', 'you or a party member falls below 35% health',
   'A shield worth 25% of health goes up.', 'A wall of iron goes up.',
   '{low}', true, 24, 10, 'physical', '{"shield": 0.25}'),

  ('unravel', 'arcanist', 1, 'Unravel', 'an announced blow comes',
   'The blow is halved, you recover 15% of your mana and the foe is left Marked.', 'One thread is pulled, and the blow comes apart.',
   '{heavy}', false, 12, 6, 'arcane', '{"brace": true, "mana": 0.15, "opens": "marked"}'),
  ('ice_skin', 'arcanist', 2, 'Ice Skin', 'a blow wounds you',
   'The foe hits 25% weaker for 2 turns and is left Chilled.', 'Frost runs up the weapon that struck.',
   '{hit}', false, 18, 4, 'frost', '{"weak": [0.25, 2], "opens": "chilled"}'),
  ('blink', 'arcanist', 3, 'Blink', 'a foe steps up to you or wounds you',
   'You appear 3 steps away. The fire you leave behind hits for 50% of your attack and leaves the foe Burning.', 'Nobody stands there any more. Only the fire.',
   '{near,hit}', false, 24, 5, 'fire', '{"back": 3, "hit": 0.5, "opens": "burning"}'),

  ('parting_gift', 'ranger', 1, 'Parting Gift', 'a foe steps up to you or wounds you',
   'You shoot it for 80% of your attack and jump 2 steps back.', 'One arrow, two steps, and the distance is back.',
   '{near,hit}', false, 12, 5, 'physical', '{"hit": 0.8, "back": 2}'),
  ('duck_and_draw', 'ranger', 2, 'Duck and Draw', 'you dodge a blow',
   'You shoot for 100% of your attack and leave the foe Marked.', 'It strikes the air, and the arrow is already gone.',
   '{dodge}', false, 18, 3, 'physical', '{"hit": 1.0, "opens": "marked"}'),
  ('tanglefoot', 'ranger', 3, 'Tanglefoot', 'an announced blow comes',
   'The blow is halved. The foe hits 25% weaker for 2 turns and is left Off balance.', 'It never saw the wire.',
   '{heavy}', false, 24, 6, 'physical', '{"brace": true, "weak": [0.25, 2], "opens": "offbalance"}'),

  ('not_yet', 'priest', 1, 'Not Yet', 'a blow would kill you or a party member',
   'The hero stays on their feet with 5% health and a shield worth 20%. Once a fight.', 'Not yet, says the light.',
   '{death}', true, 12, 999, 'arcane', '{"save": 0.05, "shield": 0.2}'),
  ('one_word', 'priest', 2, 'One Word', 'an announced blow comes',
   'The blow is halved. Light hits the foe for 80% of your attack and leaves it Marked.', 'One word is said, and the light repeats it.',
   '{heavy}', false, 18, 6, 'arcane', '{"brace": true, "hit": 0.8, "opens": "marked"}'),
  ('mercy', 'priest', 3, 'Mercy', 'you or a party member falls below 35% health',
   'They recover 20% health.', 'A warm hand closes the wound.',
   '{low}', true, 24, 8, 'arcane', '{"heal": 0.2}'),

  ('turn_the_river', 'monk', 1, 'Turn the River', 'an announced blow comes',
   'The blow is halved and cracks two points of the foe''s Poise. If that breaks it, the blow never lands.', 'A river is not stopped. It is turned.',
   '{heavy}', false, 12, 6, 'physical', '{"brace": true, "crack": 2}'),
  ('open_palm', 'monk', 2, 'Open Palm', 'you dodge a blow',
   'You strike for 90% of your attack and leave the foe Off balance.', 'It misses. The palm does not.',
   '{dodge}', false, 18, 3, 'physical', '{"hit": 0.9, "opens": "offbalance"}'),
  ('iron_breath', 'monk', 3, 'Iron Breath', 'a blow wounds you',
   'A shield worth 12% of your health goes up and you recover 10% of your mana.', 'One long breath out, and the next blow will hurt less.',
   '{hit}', false, 24, 4, 'physical', '{"shield": 0.12, "mana": 0.1}'),

  ('grave_grasp', 'necromancer', 1, 'Grave Grasp', 'a foe steps up to you or wounds you',
   'Dead hands hold it: it hits 30% weaker for 2 turns and is left Cursed.', 'Hands come out of the ground and hold on.',
   '{near,hit}', false, 12, 4, 'shadow', '{"weak": [0.3, 2], "opens": "cursed"}'),
  ('bone_shrapnel', 'necromancer', 2, 'Bone Shrapnel', 'an announced blow comes',
   'The blow is halved. Bone splinters hit for 70% of your attack and leave the foe Poisoned.', 'The blow meets a wall of bone, and the wall bursts.',
   '{heavy}', false, 18, 6, 'poison', '{"brace": true, "hit": 0.7, "opens": "poisoned"}'),
  ('borrowed_breath', 'necromancer', 3, 'Borrowed Breath', 'a blow would kill you',
   'You stay on your feet with 15% health and tear 80% of your attack out of the foe. Once a fight.', 'One more breath, and it was somebody else''s.',
   '{death}', false, 24, 999, 'shadow', '{"save": 0.15, "hit": 0.8}'),

  ('bramble_skin', 'druid', 1, 'Bramble Skin', 'a blow wounds you',
   'Thorns hit back for 50% of your attack and leave the foe Poisoned.', 'It pulls its hand back full of thorns.',
   '{hit}', false, 12, 3, 'poison', '{"hit": 0.5, "opens": "poisoned"}'),
  ('bark_up', 'druid', 2, 'Bark Up', 'an announced blow comes',
   'The blow is halved and a shield worth 15% of your health grows.', 'Bark grows over the skin before the blow lands.',
   '{heavy}', false, 18, 6, 'physical', '{"brace": true, "shield": 0.15}'),
  ('second_spring', 'druid', 3, 'Second Spring', 'you or a party member falls below 35% health',
   'They recover 25% health.', 'Something green starts over.',
   '{low}', true, 24, 10, 'physical', '{"heal": 0.25}'),

  ('off_beat', 'bard', 1, 'Off Beat', 'you dodge a blow',
   'The foe is left Off balance and your skills are ready one turn sooner.', 'It comes in on the wrong beat.',
   '{dodge}', false, 12, 3, 'physical', '{"opens": "offbalance", "cds": 1}'),
  ('sour_note', 'bard', 2, 'Sour Note', 'an announced blow comes',
   'The blow is halved. The foe hits 35% weaker for 2 turns and is left Cursed.', 'One note rings out, the one it cannot stand.',
   '{heavy}', false, 18, 6, 'arcane', '{"brace": true, "weak": [0.35, 2], "opens": "cursed"}'),
  ('one_more_song', 'bard', 3, 'One More Song', 'you or a party member falls below 35% health',
   'A shield worth 15% of health goes up and 15% mana comes back.', 'The crowd is not done yet.',
   '{low}', true, 24, 8, 'arcane', '{"shield": 0.15, "mana": 0.15}')
on conflict (id) do update set class = excluded.class, sort = excluded.sort, name = excluded.name, when_text = excluded.when_text, what = excluded.what,
  line = excluded.line, trig = excluded.trig, ally = excluded.ally, min_level = excluded.min_level, cd = excluded.cd, dtype = excluded.dtype, fx = excluded.fx;

alter table public.characters add column if not exists answer text references public.answers (id) on delete set null;

-- The client keeps the table on the device and asks again only when it changed (0159).
do $$ begin
  drop trigger if exists content_note_ins on public.answers;
  drop trigger if exists content_note_upd on public.answers;
  drop trigger if exists content_note_del on public.answers;
  drop trigger if exists content_note_trunc on public.answers;
  create trigger content_note_ins after insert on public.answers referencing new table as n for each statement execute function public.content_note_ins();
  create trigger content_note_upd after update on public.answers referencing old table as o new table as n for each statement execute function public.content_note_upd();
  create trigger content_note_del after delete on public.answers referencing old table as o for each statement execute function public.content_note_del();
  create trigger content_note_trunc after truncate on public.answers for each statement execute function public.content_note_trunc();
  insert into public.content_changes (name) values ('answers');
end $$;

-- The Localization tab lists the new texts.
do $$ declare src text := pg_get_functiondef('public.tr_content_rows()'::regprocedure); begin
  if position('public.answers' in src) = 0 then
    execute replace(src, 'union all select ''Skills'', name, ''Sigil: '' || id from public.sigils',
      'union all select ''Skills'', name, ''Answer: '' || id from public.answers
    union all select ''Skills'', when_text, ''Answer, when: '' || name from public.answers
    union all select ''Skills'', what, ''Answer: '' || name from public.answers
    union all select ''Skills'', line, ''Answer, fight log: '' || name from public.answers
    union all select ''Skills'', name, ''Sigil: '' || id from public.sigils');
  end if;
  if position('public.answers' in pg_get_functiondef('public.tr_content_rows()'::regprocedure)) = 0 then
    raise exception 'tr_content_rows was not patched';
  end if;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Choosing one
-- ---------------------------------------------------------------------------------------------------------------
/* The answer a hero has readied: the chosen one, or the first of the class. */
create or replace function public.answer_of(cid uuid) returns text
language plpgsql stable security definer set search_path = public as $$
declare r text;
begin
  select a.id into r from public.characters c join public.answers a on a.class = c.class and a.min_level <= c.level
   where c.id = cid order by (a.id = c.answer) desc nulls last, a.sort limit 1;
  return r;
end $$;

create or replace function public.set_answer(p_answer text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); a public.answers;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if exists (select 1 from public.battles where character_id = c.id and status = 'active') then
    raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb);
  end if;
  select * into a from public.answers where id = p_answer;
  if a.id is null or a.class is distinct from c.class then
    raise exception 'Your class does not know that answer' using detail = public.err_ev('e_answer_not_yours', '[]'::jsonb);
  end if;
  if a.min_level > c.level then
    raise exception 'You need level % for %', a.min_level, a.name using detail = public.err_ev('e_need_level_for', jsonb_build_array(a.min_level, a.name));
  end if;
  update public.characters set answer = a.id where id = c.id;
end $$;

create or replace function public.battle_answer_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare a text := public.answer_of(new.character_id);
begin
  if a is not null then new.h_state := coalesce(new.h_state, '{}'::jsonb) || jsonb_build_object('an', jsonb_build_object('id', a, 'r', 0)); end if;
  return new;
end $$;
drop trigger if exists battle_zzzz_answer_on_insert on public.battles;
create trigger battle_zzzz_answer_on_insert before insert on public.battles for each row execute function public.battle_answer_on_insert();

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Fights with monsters, alone and in a party
-- ---------------------------------------------------------------------------------------------------------------
/* The hero's answer, when it is ready and one of its triggers is asked for. */
create or replace function public.answer_ready(b public.battles, p_trig text[]) returns public.answers
language plpgsql stable security definer set search_path = public as $$
declare a public.answers; an jsonb := b.h_state -> 'an';
begin
  if an is null or b.status <> 'active' or coalesce((an ->> 'r')::int, 0) > b.turn then return null; end if;
  select * into a from public.answers x where x.id = an ->> 'id' and x.trig && p_trig;
  return a;
end $$;

/* Plays an answer. part 0 = all of it; 1 = what comes before the blow (brace, crack); 2 = everything else, after a braced
   blow; 3 = only what keeps a dying hero up; 4 = what 3 left for later.
   who = the party member who answers for this hero (null: the hero does). */
create or replace function public.answer_play(b public.battles, a public.answers, part int, who text default null) returns public.battles
language plpgsql security definer set search_path = public as $$
declare fx jsonb := a.fx; v numeric; n int; st text; pk int := public.m_pack_left(b.m_state);
begin
  if part in (0, 1, 3) then
    if who is null then
      b.h_state := b.h_state || jsonb_build_object('an', jsonb_build_object('id', a.id, 'r', b.turn + a.cd));
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_answer', jsonb_build_array(a.name, a.line), format('You answer: %s! %s', a.name, a.line));
    else
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_answer_ally', jsonb_build_array(who, a.name, a.line), format('%s answers for you: %s! %s', who, a.name, a.line));
    end if;
  end if;
  if part = 1 then
    b.guarding := true;
    if fx ? 'crack' then b := public.battle_crack(b, (fx ->> 'crack')::int); end if;
    return b;
  end if;
  if part < 4 then
    if fx ? 'save' then b.hero_hp := greatest(1, round(b.hero_max_hp * (fx ->> 'save')::numeric))::int; end if;
    if fx ? 'heal' and b.hero_hp < b.hero_max_hp then
      n := least(b.hero_max_hp - b.hero_hp, greatest(1, round(b.hero_max_hp * (fx ->> 'heal')::numeric)))::int;
      b.hero_hp := b.hero_hp + n;
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_answer_heal', jsonb_build_array(n), format('You recover %s HP.', n));
    end if;
    if fx ? 'shield' then
      n := greatest(1, round(b.hero_max_hp * (fx ->> 'shield')::numeric))::int;
      b.shield := coalesce(b.shield, 0) + n;
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_answer_shield', jsonb_build_array(n), format('A shield of %s stands around you.', n));
    end if;
    if fx ? 'mana' and b.mana < b.max_mana then
      n := least(b.max_mana - b.mana, greatest(1, round(b.max_mana * (fx ->> 'mana')::numeric)))::int;
      b.mana := b.mana + n;
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_answer_mana', jsonb_build_array(n), format('You recover %s mana.', n));
    end if;
    if fx ? 'cds' then
      b.skill_cds := coalesce((select jsonb_object_agg(key, greatest(0, value::int - (fx ->> 'cds')::int)) from jsonb_each_text(b.skill_cds)), '{}'::jsonb);
    end if;
  end if;
  if part = 3 then return b; end if;
  if fx ? 'hit' then b := public.battle_hit(b, (fx ->> 'hit')::numeric, false, format('%s hits', a.name), a.dtype); end if;
  if b.status <> 'active' then return b; end if;
  if fx ? 'back' and b.group_id is null and b.distance < 8 then
    b.distance := least(8, b.distance + (fx ->> 'back')::int);
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_answer_back', jsonb_build_array(b.distance), format('You land out of the way. Steps between you: %s.', b.distance));
  end if;
  -- It fell to the answer and another one (or its second strength) stands there now: that one starts clean.
  if coalesce((b.m_state ->> 'rising')::boolean, false) or public.m_pack_left(b.m_state) <> pk then return b; end if;
  if fx ? 'weak' then
    v := (fx -> 'weak' ->> 0)::numeric;
    b.m_weak_pct := case when b.m_weak_turns > 0 then greatest(b.m_weak_pct, v) else v end;
    b.m_weak_turns := greatest(b.m_weak_turns, (fx -> 'weak' ->> 1)::int);
    b.h_state := jsonb_set(b.h_state, '{an,w}', to_jsonb(b.turn));   -- a party's foe keeps it (party_monster_turn)
  end if;
  st := fx ->> 'opens';
  if st is not null then
    b.m_state := coalesce(b.m_state, '{}'::jsonb) || jsonb_build_object('cs', coalesce(b.m_state -> 'cs', '{}'::jsonb)
      || jsonb_build_object(st, jsonb_build_object('t', b.turn + public.ct('combo_turns')::int, 'by', b.character_id)));
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_answer_opens', jsonb_build_array(public.mthe(b), (select name from public.combo_states where id = st)),
      format('%s is left %s: cash it in.', public.mthe(b), (select name from public.combo_states where id = st)));
  end if;
  return b;
end $$;

/* A party member whose answer helps others, for a hero who is low or about to fall. */
create or replace function public.answer_from_party(b public.battles, p_trig text) returns public.battles
language plpgsql security definer set search_path = public as $$
declare x record; a public.answers;
begin
  if b.group_id is null or b.status <> 'active' then return b; end if;
  select o.id, o.hero ->> 'name' as name, o.h_state -> 'an' ->> 'id' as an into x
    from public.battles o join public.answers y on y.id = o.h_state -> 'an' ->> 'id'
   where o.group_id = b.group_id and o.id <> b.id and o.status = 'active' and y.ally and p_trig = any (y.trig)
     and coalesce((o.h_state -> 'an' ->> 'r')::int, 0) <= b.turn
   order by o.id limit 1 for update of o;
  if x.id is null then return b; end if;
  select * into a from public.answers where id = x.an;
  update public.battles set h_state = h_state || jsonb_build_object('an', jsonb_build_object('id', a.id, 'r', b.turn + a.cd)) where id = x.id;
  return public.answer_play(b, a, case when p_trig = 'death' then 3 else 0 end, coalesce(x.name, 'A friend'));
end $$;

/* After the foe has struck: a slipped blow, a wound, or little health left. */
create or replace function public.answer_after(b public.battles, hp0 int, n0 int) returns public.battles
language plpgsql security definer set search_path = public as $$
declare a public.answers; tr text[] := '{}'; low boolean;
begin
  if b.status <> 'active' or b.hero_hp <= 0 then return b; end if;
  if b.h_state -> 'an' ? 'q' then   -- a death answer that still has to strike
    b.h_state := b.h_state #- '{an,q}';
    select * into a from public.answers where id = b.h_state -> 'an' ->> 'id';
    return public.answer_play(b, a, 4);
  end if;
  low := b.hero_hp < hp0 and b.hero_hp < b.hero_max_hp * 0.35;
  if b.hero_hp < hp0 then tr := tr || 'hit'::text; end if;
  if low then tr := tr || 'low'::text; end if;
  if exists (select 1 from jsonb_array_elements(b.log) with ordinality e(x, i) where e.i > n0 and e.x ->> 'k' in ('l_attacks_dodge', 'l_lunges_from_flank_dodge')) then
    tr := tr || 'dodge'::text;
  end if;
  if cardinality(tr) = 0 then return b; end if;
  a := public.answer_ready(b, tr);
  if a.id is not null then return public.answer_play(b, a, 0); end if;
  if low then return public.answer_from_party(b, 'low'); end if;
  return b;
end $$;

-- The hooks. The strike of 0255 keeps its name with a version, and so do the others.
do $$ begin
  if to_regprocedure('public.battle_monster_strike_v0345(public.battles)') is null then
    alter function public.battle_monster_strike(public.battles) rename to battle_monster_strike_v0345;
  end if;
  if to_regprocedure('public.battle_pack_strike_v0345(public.battles, int)') is null then
    alter function public.battle_pack_strike(public.battles, int) rename to battle_pack_strike_v0345;
  end if;
  if to_regprocedure('public.battle_monster_advance_v0345(public.battles)') is null then
    alter function public.battle_monster_advance(public.battles) rename to battle_monster_advance_v0345;
  end if;
  if to_regprocedure('public.battle_hurt_v0345(public.battles, numeric, text, boolean)') is null then
    alter function public.battle_hurt(public.battles, numeric, text, boolean) rename to battle_hurt_v0345;
  end if;
end $$;

create or replace function public.battle_monster_strike(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare a public.answers; hp0 int; n0 int; braced boolean := false; mv text := b.m_state ->> 'next';
begin
  if b.h_state -> 'an' is not null and b.status = 'active' and not b.guarding and not b.stunned
     and not coalesce((b.m_state ->> 'rising')::boolean, false) and coalesce((b.m_state -> 'po' ->> 'k')::int, -1) <> b.turn
     and not (coalesce(b.m_state, '{}'::jsonb) ? 'hold')   -- it is going for a pet that holds it
     and (mv in ('heavy', 'pierce', 'unleash', 'daze', 'silence', 'mana_burn')
          or (mv is null and b.monster_heavy is not null and b.turn % b.monster_heavy = 0)) then
    a := public.answer_ready(b, '{heavy}');
    if a.id is not null then b := public.answer_play(b, a, 1); braced := true; end if;
  end if;
  hp0 := b.hero_hp; n0 := jsonb_array_length(b.log);
  b := public.battle_monster_strike_v0345(b);
  if braced then
    if b.status = 'active' and b.hero_hp > 0 then b := public.answer_play(b, a, 2); end if;
    return b;
  end if;
  return public.answer_after(b, hp0, n0);
end $$;

create or replace function public.battle_pack_strike(b public.battles, p_idx integer default null) returns public.battles
language plpgsql security definer set search_path = public as $$
declare hp0 int := b.hero_hp; n0 int := jsonb_array_length(b.log); st0 text := b.status;
begin
  b := public.battle_pack_strike_v0345(b, p_idx);
  if st0 <> 'active' or jsonb_array_length(b.log) = n0 then return b; end if;
  return public.answer_after(b, hp0, n0);
end $$;

create or replace function public.battle_monster_advance(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare a public.answers; d0 int := b.distance;
begin
  b := public.battle_monster_advance_v0345(b);
  if b.status = 'active' and b.distance < d0 and b.distance <= b.m_reach then
    a := public.answer_ready(b, '{near}');
    if a.id is not null then return public.answer_play(b, a, 0); end if;
  end if;
  return b;
end $$;

create or replace function public.battle_hurt(b public.battles, raw numeric, dt text, p_kill boolean default true) returns public.battles
language plpgsql security definer set search_path = public as $$
declare a public.answers;
begin
  b := public.battle_hurt_v0345(b, raw, dt, p_kill);
  if b.hero_hp > 0 or b.status <> 'active' then return b; end if;
  a := public.answer_ready(b, '{death}');
  if a.id is null then return public.answer_from_party(b, 'death'); end if;
  -- The blow is still being worked out and the foe's state is in its hands: the answer's own strike waits (answer_after).
  b := public.answer_play(b, a, 3);
  if a.fx ? 'hit' then b.h_state := jsonb_set(b.h_state, '{an,q}', 'true'); end if;
  return b;
end $$;

-- The party's log names the hero who answered.
do $$ declare src text := pg_get_functiondef('public.party_text(text, text)'::regprocedure); s2 text; begin
  if position('You answer' in src) = 0 then
    s2 := replace(src, E'begin\n', E'begin\n  txt := replace(txt, ''You answer'', n || '' answers'');\n  txt := replace(txt, '' answers for you:'', '' answers for '' || n || '':'');\n');
    if s2 = src then raise exception 'party_text was not patched'; end if;
    execute s2;
  end if;
end $$;

-- In a party the foe is shared: a weakening that an answer left on it stays, and an answer to a blow from the flank
-- counts against the one in front.
do $$ declare src text := pg_get_functiondef('public.party_monster_turn(public.party_fights)'::regprocedure); s2 text; begin
  if position('v0346' in src) = 0 then
    s2 := replace(src, E'    g.stunned := b.stunned;\n', E'    if (b.h_state -> ''an'' ->> ''w'')::int = g.turn then weak := greatest(weak, b.m_weak_turns + 1); end if;   /* v0346 */\n    if b.monster_name is distinct from g.monster_name then weak := 0; end if;\n    g := public.party_push(g, b);\n');
    if s2 = src then raise exception 'party_monster_turn was not patched (strike)'; end if;
    src := s2;
    s2 := replace(src, E'    b := public.battle_pack_strike(b, i);\n    g := public.party_copy_log(g, b, n0);\n    g.m_state := coalesce(b.m_state, ''{}''::jsonb);\n',
      E'    b.m_weak_turns := greatest(0, weak - 1);\n    b := public.battle_pack_strike(b, i);\n    g := public.party_copy_log(g, b, n0);\n    g := public.party_push(g, b);\n    weak := b.m_weak_turns + 1;\n'
      '    if b.status = ''won'' then b.status := ''active''; perform public.battle_save(b); return public.party_finish(g, ''won''); end if;   /* v0346 */\n');
    if s2 = src then raise exception 'party_monster_turn was not patched (flank)'; end if;
    execute s2;
  end if;
end $$;

-- Auto-Battle's sample of fights starts over when the hero readies another answer.
do $$ declare src text := pg_get_functiondef('public.auto_sample_add(uuid, public.battles, timestamptz, timestamptz, jsonb)'::regprocedure); s2 text; begin
  if position('v0346' in src) = 0 then
    s2 := replace(src, 'b.hero -> ''web'' ->> ''rules'',', 'b.hero -> ''web'' ->> ''rules'', b.h_state -> ''an'' ->> ''id'' /* v0346 */,');
    if s2 = src then raise exception 'auto_sample_add was not patched'; end if;
    execute s2;
  end if;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. The ring and the battle for a land
-- ---------------------------------------------------------------------------------------------------------------
do $$ begin
  if to_regprocedure('public.pvp_hit_v0345(public.pvp_fights, int, int, numeric, boolean, text, text, boolean)') is null then
    alter function public.pvp_hit(public.pvp_fights, int, int, numeric, boolean, text, text, boolean) rename to pvp_hit_v0345;
  end if;
  if to_regprocedure('public.pvp_fighter_live_v0345(uuid, text)') is null then
    alter function public.pvp_fighter_live(uuid, text) rename to pvp_fighter_live_v0345;
  end if;
end $$;

create or replace function public.pvp_fighter_live(cid uuid, p_side text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare f jsonb := public.pvp_fighter_live_v0345(cid, p_side); a text := public.answer_of(cid);
begin
  if a is not null then f := f || jsonb_build_object('an', jsonb_build_object('id', a, 'r', 0)); end if;
  return f;
end $$;

/* ti answers the blow of ai. h = who gets the help (ti, or an ally of theirs). Everything is weaker here than against
   monsters: hits at half, health and shields at the ring's healing scale. */
create or replace function public.pvp_answer(p public.pvp_fights, ti int, ai int, h int, a public.answers, part int) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare t jsonb := p.state -> 'f' -> ti; x jsonb; fx jsonb := a.fx; rd int := (p.state ->> 'round')::int; o jsonb := '{}'; nm text; hs numeric := public.pvp_heal_scale();
begin
  nm := t ->> 'name';
  if part in (0, 1) then
    p := public.pvp_put(p, ti, jsonb_build_object('an', jsonb_build_object('id', a.id, 'r', rd + a.cd)));
    if h = ti then p := public.pvp_say(p, t ->> 'side', format('%s answers: %s! %s', nm, a.name, a.line));
    else p := public.pvp_say(p, t ->> 'side', format('%s answers for %s: %s! %s', nm, p.state -> 'f' -> h ->> 'name', a.name, a.line)); end if;
  end if;
  if part = 1 then
    if fx ? 'crack' then p := public.pvp_crack(p, ai, (fx ->> 'crack')::int); end if;
    return p;
  end if;
  x := p.state -> 'f' -> h;
  if fx ? 'save' then o := o || jsonb_build_object('out', null, 'hp', greatest(1, round(public.pvp_fn(x, 'max') * (fx ->> 'save')::numeric))); end if;
  if fx ? 'heal' then o := o || jsonb_build_object('hp', least(public.pvp_fn(x, 'max'), public.pvp_fn(x, 'hp') + round(public.pvp_fn(x, 'max') * (fx ->> 'heal')::numeric * hs))); end if;
  if fx ? 'shield' then o := o || jsonb_build_object('shield', public.pvp_fn(x, 'shield') + round(public.pvp_fn(x, 'max') * (fx ->> 'shield')::numeric * hs)); end if;
  if fx ? 'mana' then o := o || jsonb_build_object('mana', least(public.pvp_fn(x, 'mmax'), public.pvp_fn(x, 'mana') + round(public.pvp_fn(x, 'mmax') * (fx ->> 'mana')::numeric))); end if;
  if fx ? 'cds' then
    o := o || jsonb_build_object('cds', coalesce((select jsonb_object_agg(key, greatest(0, value::int - (fx ->> 'cds')::int)) from jsonb_each_text(coalesce(x -> 'cds', '{}'::jsonb))), '{}'::jsonb));
  end if;
  if o <> '{}'::jsonb then p := public.pvp_put(p, h, o); end if;
  if fx ? 'hit' and p.status = 'active' then
    p := public.pvp_hit_v0345(p, ti, ai, (fx ->> 'hit')::numeric * 0.5, false, format('%s''s %s hits', nm, a.name), a.dtype, true);
  end if;
  x := p.state -> 'f' -> ai;
  if x ->> 'out' is not null or p.status <> 'active' then return p; end if;
  if fx ? 'back' and public.pvp_is_duel(p) then
    p.state := jsonb_set(p.state, '{dist}', to_jsonb(least(8, coalesce((p.state ->> 'dist')::int, 1) + (fx ->> 'back')::int)));
  end if;
  o := '{}';
  if fx ? 'weak' then o := o || jsonb_build_object('weak', jsonb_build_object('p', (fx -> 'weak' ->> 0)::numeric, 't', (fx -> 'weak' ->> 1)::int)); end if;
  if fx ? 'opens' then
    o := o || jsonb_build_object('cs', coalesce(x -> 'cs', '{}'::jsonb)
      || jsonb_build_object(fx ->> 'opens', jsonb_build_object('t', rd + public.ct('combo_turns')::int - 1, 'by', t ->> 'id')));
  end if;
  if o <> '{}'::jsonb then p := public.pvp_put(p, ai, o); end if;
  return p;
end $$;

create or replace function public.pvp_hit(p public.pvp_fights, ai integer, ti integer, mult numeric, force_crit boolean, label text,
  dtype text default 'physical', p_pet boolean default false) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare t jsonb := p.state -> 'f' -> ti; rd int := coalesce((p.state ->> 'round')::int, 0); a public.answers; tr text[] := '{}'; t1 jsonb; h0 numeric; j int; braced boolean := false; ready boolean;
begin
  -- Only the blows of the hero whose turn it is are answered: no answer to an answer, a riposte or a pet.
  ready := not p_pet and p.status = 'active' and t ->> 'out' is null and coalesce((p.state ->> 'actor')::int, -1) = ai;
  if ready and t -> 'an' is not null and coalesce((t -> 'an' ->> 'r')::int, 0) <= rd and public.pvp_fn(t, 'stun') <= 0 then
    select * into a from public.answers where id = t -> 'an' ->> 'id';
  end if;
  if a.id is not null and 'heavy' = any (a.trig) and mult >= 1.8 and not coalesce((t ->> 'guard')::boolean, false) then
    p := public.pvp_answer(p, ti, ai, ti, a, 1);
    mult := mult * 0.5; braced := true;
  end if;
  h0 := public.pvp_fn(p.state -> 'f' -> ai, 'hits');
  p := public.pvp_hit_v0345(p, ai, ti, mult, force_crit, label, dtype, p_pet);
  if not ready or p.status <> 'active' then return p; end if;
  t1 := p.state -> 'f' -> ti;
  if braced then
    if t1 ->> 'out' is null then p := public.pvp_answer(p, ti, ai, ti, a, 2); end if;
    return p;
  end if;
  if t1 ->> 'out' = 'ko' then tr := '{death}';
  elsif t1 ->> 'out' is null then
    if public.pvp_fn(p.state -> 'f' -> ai, 'hits') = h0 then tr := '{dodge}'; end if;
    if public.pvp_fn(t1, 'hp') < public.pvp_fn(t, 'hp') then
      tr := tr || 'hit'::text;
      if public.pvp_fn(t1, 'hp') < public.pvp_fn(t1, 'max') * 0.35 then tr := tr || 'low'::text; end if;
    end if;
  end if;
  if cardinality(tr) = 0 then return p; end if;
  if a.id is not null and a.trig && tr then return public.pvp_answer(p, ti, ai, ti, a, 0); end if;
  -- An ally on the same side with an answer that helps others.
  if not (tr && '{low,death}'::text[]) then return p; end if;
  for j in 0 .. jsonb_array_length(p.state -> 'f') - 1 loop
    t := p.state -> 'f' -> j;
    continue when j = ti or t -> 'an' is null or t ->> 'side' is distinct from t1 ->> 'side' or t ->> 'out' is not null
      or coalesce((t -> 'an' ->> 'r')::int, 0) > rd or public.pvp_fn(t, 'stun') > 0;
    select * into a from public.answers where id = t -> 'an' ->> 'id' and ally and trig && tr;
    if a.id is not null then return public.pvp_answer(p, j, ai, ti, a, 0); end if;
  end loop;
  return p;
end $$;

-- You see your own answer in the ring; what a rival has ready stays a secret until it fires.
do $$ declare src text := pg_get_functiondef('public.pvp_live_json(public.pvp_fights, uuid)'::regprocedure); s2 text; begin
  if position('v0346' in src) = 0 then
    s2 := replace(src, '''afk'', f -> ''afk'')', '''afk'', f -> ''afk'', ''an'', f -> ''an'' /* v0346 */)');
    if s2 = src then raise exception 'pvp_live_json was not patched'; end if;
    execute s2;
  end if;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. What the client reads
-- ---------------------------------------------------------------------------------------------------------------
do $$ declare src text := pg_get_functiondef('public.get_my_state_v02218()'::regprocedure); s2 text; begin
  if position('v0346' in src) = 0 then
    s2 := replace(src, '''branch_total'', public.branch_points_total(c.level),', '''branch_total'', public.branch_points_total(c.level),
    ''answer'', public.answer_of(c.id),   /* v0346 */');
    if s2 = src then raise exception 'get_my_state_v02218 was not patched'; end if;
    execute s2;
  end if;
end $$;

do $$ declare f text; begin
  foreach f in array array[
    'answer_of(uuid)', 'battle_answer_on_insert()', 'answer_ready(public.battles,text[])', 'answer_play(public.battles,public.answers,int,text)',
    'answer_from_party(public.battles,text)', 'answer_after(public.battles,int,int)', 'battle_monster_strike(public.battles)', 'battle_monster_strike_v0345(public.battles)',
    'battle_pack_strike(public.battles,int)', 'battle_pack_strike_v0345(public.battles,int)', 'battle_monster_advance(public.battles)',
    'battle_monster_advance_v0345(public.battles)', 'battle_hurt(public.battles,numeric,text,boolean)', 'battle_hurt_v0345(public.battles,numeric,text,boolean)',
    'pvp_fighter_live(uuid,text)', 'pvp_fighter_live_v0345(uuid,text)', 'pvp_answer(public.pvp_fights,int,int,int,public.answers,int)',
    'pvp_hit(public.pvp_fights,int,int,numeric,boolean,text,text,boolean)', 'pvp_hit_v0345(public.pvp_fights,int,int,numeric,boolean,text,text,boolean)'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;
revoke execute on function public.set_answer(text) from public, anon;
grant execute on function public.set_answer(text) to authenticated;

-- ---- Ukrainian (written by scripts/l10n0256/gen.mjs) ----
-- Interface, patch notes and journal lines (33)
with t(k, uk, src) as (values
  ('Answer', 'Відповідь', 'Answer'),
  ('How answers work', 'Як працюють відповіді', 'How answers work'),
  ('An answer fires', 'Відповідь спрацьовує', 'An answer fires'),
  ('by itself on the enemy''s turn', 'сама, у хід ворога,', 'by itself on the enemy''s turn'),
  ('when its moment comes, then rests for a few turns. It costs no mana and no turn. You keep one ready, and the first is yours from level 12. Many leave a state on the foe, so your next skill can cash it in as a combo. If you Defend by hand against an announced blow, the answer is saved for later. Some answers also help a party member. Changing it is free outside a fight. In the ring answers are weaker, and nobody sees which one you have ready.', 'коли настає її мить, а потім відпочиває кілька ходів. Вона не коштує ні мани, ні ходу. Напоготові ви тримаєте одну, перша стає вашою з 12 рівня. Багато відповідей лишають на ворогові стан, тож наступне вміння може розрядити його в комбо. Якщо проти оголошеного удару ви самі оберете Захист, відповідь збережеться на потім. Деякі відповіді допомагають і товаришам по загону. Змінювати її можна безкоштовно поза боєм. На арені відповіді слабші, і ніхто не бачить, яку саме ви тримаєте напоготові.', 'when its moment comes, then rests for a few turns. It costs no mana and no turn. You keep one ready, and the first is yours from level 12. Many leave a state on the foe, so your next skill can cash it in as a combo. If you Defend by hand against an announced blow, the answer is saved for later. Some answers also help a party member. Changing it is free outside a fight. In the ring answers are weaker, and nobody sees which one you have ready.'),
  ('Your answer', 'Ваша відповідь', 'Your answer'),
  ('🔒 level {0}', '🔒 рівень {0}', '🔒 level {0}'),
  ('ready', 'напоготові', 'ready'),
  ('tap to ready', 'торкніться, щоб обрати', 'tap to ready'),
  (' · 👥 also for your party', ' · 👥 також для загону', ' · 👥 also for your party'),
  ('Your answer, on the enemy''s turn. {0}: {1}', 'Ваша відповідь, у хід ворога. {0}: {1}', 'Your answer, on the enemy''s turn. {0}: {1}'),
  ('🛡 Answers', '🛡 Відповіді', '🛡 Answers'),
  ('An answer is a skill for the <strong>enemy''s turn</strong>. You ready one on the Skills page, and it fires by itself when its moment comes. It costs no mana and none of your turns, then it rests. Every class has three: at levels 12, 18 and 24.', 'Відповідь — це вміння для <strong>ходу ворога</strong>. Ви обираєте одну на сторінці «Уміння», і вона спрацьовує сама, коли настає її мить. Вона не коштує ні мани, ні ваших ходів, а потім відпочиває. Кожен клас має три: на рівнях 12, 18 і 24.', 'An answer is a skill for the <strong>enemy''s turn</strong>. You ready one on the Skills page, and it fires by itself when its moment comes. It costs no mana and none of your turns, then it rests. Every class has three: at levels 12, 18 and 24.'),
  ('<strong>An announced blow.</strong> A crushing, piercing or unleashed blow, a daze, a seal or a mana burn. The answer halves it and shakes off what it would leave behind. If you press <strong>Defend</strong> yourself, the answer is saved for later.', '<strong>Оголошений удар.</strong> Нищівний чи пробивний удар, удар після замаху, оглушення, печать на вміння або спалення мани. Відповідь зменшує його вдвічі й скидає те, що він лишив би по собі. Якщо ви самі натиснете <strong>Захист</strong>, відповідь збережеться на потім.', '<strong>An announced blow.</strong> A crushing, piercing or unleashed blow, a daze, a seal or a mana burn. The answer halves it and shakes off what it would leave behind. If you press <strong>Defend</strong> yourself, the answer is saved for later.'),
  ('<strong>Answers and combos.</strong> Many answers leave a state on the foe. It stays open for your own next turns, so your next skill can cash it in.', '<strong>Відповіді й комбо.</strong> Багато відповідей лишають на ворогові стан. Він відкритий і у ваші наступні ходи, тож наступне вміння може його розрядити.', '<strong>Answers and combos.</strong> Many answers leave a state on the foe. It stays open for your own next turns, so your next skill can cash it in.'),
  ('<strong>For others.</strong> Answers marked 👥 also fire for a member of your party who runs low or is about to fall.', '<strong>Для інших.</strong> Відповіді з позначкою 👥 спрацьовують і для товариша по загону, у якого мало здоров''я або який ось-ось упаде.', '<strong>For others.</strong> Answers marked 👥 also fire for a member of your party who runs low or is about to fall.'),
  ('<strong>The ring.</strong> Answers work there and in the battle for a land. Their blows hit half as hard and their heals and shields follow the ring''s healing. A blow of 180% or more counts as an announced one. Nobody sees which answer you have ready, and an answer never calls another answer.', '<strong>Арена.</strong> Відповіді працюють там і в битві за землю. Їхні удари вдвічі слабші, а лікування й щити підлягають правилам лікування арени. Удар на 180% і більше вважається оголошеним. Ніхто не бачить, яку відповідь ви тримаєте напоготові, і відповідь ніколи не викликає іншої відповіді.', '<strong>The ring.</strong> Answers work there and in the battle for a land. Their blows hit half as hard and their heals and shields follow the ring''s healing. A blow of 180% or more counts as an announced one. Nobody sees which answer you have ready, and an answer never calls another answer.'),
  ('<strong>Auto-Battle</strong> uses your answer too.', '<strong>Автобій</strong> теж користується вашою відповіддю.', '<strong>Auto-Battle</strong> uses your answer too.'),
  ('When {0}', 'Коли {0}', 'When {0}'),
  ('once a fight', 'раз за бій', 'once a fight'),
  ('rests {0} turns', 'відпочинок, ходів: {0}', 'rests {0} turns'),
  ('{0} ready', '{0}: напоготові', '{0} ready'),
  ('{0} used', '{0}: використано', '{0} used'),
  ('Answers', 'Відповіді', 'Answers'),
  ('Every class has answers now: skills that fire by themselves on the enemy''s turn. A Warden catches a crushing blow on the shield and throws it back, an Arcanist blinks away and leaves a fire behind, a Priest does not let a friend fall.', 'Тепер кожен клас має відповіді: вміння, що спрацьовують самі у хід ворога. Вартовий ловить нищівний удар на щит і повертає його, Арканіст зникає й лишає по собі вогонь, Жрець не дає другові впасти.', 'Every class has answers now: skills that fire by themselves on the enemy''s turn. A Warden catches a crushing blow on the shield and throws it back, an Arcanist blinks away and leaves a fire behind, a Priest does not let a friend fall.'),
  ('There are 24, three for each class, at levels 12, 18 and 24. You keep one ready on the Skills page and change it for free outside a fight. An answer costs no mana and no turn, and rests for a few turns after it fires.', 'Їх 24, по три на кожен клас, на рівнях 12, 18 і 24. Одну ви тримаєте напоготові на сторінці «Уміння» й безкоштовно змінюєте поза боєм. Відповідь не коштує ні мани, ні ходу, а після спрацювання відпочиває кілька ходів.', 'There are 24, three for each class, at levels 12, 18 and 24. You keep one ready on the Skills page and change it for free outside a fight. An answer costs no mana and no turn, and rests for a few turns after it fires.'),
  ('Each waits for its own moment: an announced blow, a wound, a dodge, a foe that steps up to you, little health left, or a blow that would kill.', 'Кожна чекає на свою мить: оголошений удар, рана, ухиляння, ворог, що підходить упритул, мало здоров''я або удар, який убив би.', 'Each waits for its own moment: an announced blow, a wound, a dodge, a foe that steps up to you, little health left, or a blow that would kill.'),
  ('Answers feed your combos. Many leave a foe Burning, Chilled, Cursed or Off balance, so your next skill can cash that in.', 'Відповіді живлять ваші комбо. Багато з них лишають ворогові Горіння, Обмороження, Прокляття чи Втрату рівноваги, тож наступне вміння може це розрядити.', 'Answers feed your combos. Many leave a foe Burning, Chilled, Cursed or Off balance, so your next skill can cash that in.'),
  ('Some answers also protect the members of your party: Last Wall, Not Yet, Mercy, Second Spring and One More Song.', 'Деякі відповіді захищають і товаришів по загону: «Остання стіна», «Ще не час», «Милосердя», «Друга весна» та «Ще одна пісня».', 'Some answers also protect the members of your party: Last Wall, Not Yet, Mercy, Second Spring and One More Song.'),
  ('Answers work in the ring and in the battle for a land, with smaller numbers. Your rival sees which one you had ready only when it fires. Auto-Battle uses them too.', 'Відповіді працюють на арені й у битві за землю, з меншими числами. Суперник дізнається, яку ви тримали напоготові, лише коли вона спрацює. Автобій теж ними користується.', 'Answers work in the ring and in the battle for a land, with smaller numbers. Your rival sees which one you had ready only when it fires. Auto-Battle uses them too.'),
  ('In a fight a small chip shows whether your answer is ready. The guide has a chapter about answers under Combat.', 'У бою невелика позначка показує, чи готова ваша відповідь. У посібнику є розділ про відповіді у вкладці «Бій».', 'In a fight a small chip shows whether your answer is ready. The guide has a chapter about answers under Combat.'),
  ('{0} answers for {1}: {2}! {3}', '{0} відповідає за героя {1}: {2}! {3}', '{0} answers for {1}: {2}! {3}'),
  ('{0} answers: {1}! {2}', '{0} відповідає: {1}! {2}', '{0} answers: {1}! {2}')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.34.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (8)
with t(k, uk, src) as (values
  ('l_answer', 'Ви відповідаєте: {0}! {1}', 'You answer: {0}! {1}'),
  ('l_answer_ally', '{0} відповідає за вас: {1}! {2}', '{0} answers for you: {1}! {2}'),
  ('l_answer_back', 'Ви опиняєтеся осторонь. Кроків між вами: {0}.', 'You land out of the way. Steps between you: {0}.'),
  ('l_answer_heal', 'Ви відновлюєте {0} HP.', 'You recover {0} HP.'),
  ('l_answer_mana', 'Ви відновлюєте {0} мани.', 'You recover {0} mana.'),
  ('l_answer_opens', '{0}: стан «{1}». Розрядіть його.', '{0} is left {1}: cash it in.'),
  ('l_answer_shield', 'Навколо вас стоїть щит на {0}.', 'A shield of {0} stands around you.'),
  ('e_answer_not_yours', 'Ваш клас не знає цієї відповіді', 'Your class does not know that answer')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.34.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (79)
with t(k, uk, src) as (values
  ('an announced blow comes', 'надходить оголошений удар', 'an announced blow comes'),
  ('a blow wounds you', 'удар ранить вас', 'a blow wounds you'),
  ('you or a party member falls below 35% health', 'у вас або товариша по загону лишається менш ніж 35% здоров''я', 'you or a party member falls below 35% health'),
  ('a foe steps up to you or wounds you', 'ворог підходить до вас або ранить вас', 'a foe steps up to you or wounds you'),
  ('you dodge a blow', 'ви ухиляєтеся від удару', 'you dodge a blow'),
  ('a blow would kill you or a party member', 'удар убив би вас або товариша по загону', 'a blow would kill you or a party member'),
  ('a blow would kill you', 'удар убив би вас', 'a blow would kill you'),
  ('Shield Catch', 'Удар на щит', 'Shield Catch'),
  ('The blow is halved, you hit back for 80% of your attack and the foe is left Off balance.', 'Удар удвічі слабший, ви б''єте у відповідь на 80% вашої атаки, а ворог отримує стан «Втрата рівноваги».', 'The blow is halved, you hit back for 80% of your attack and the foe is left Off balance.'),
  ('The blow rings on the shield and goes back where it came from.', 'Удар дзвенить об щит і летить туди, звідки прийшов.', 'The blow rings on the shield and goes back where it came from.'),
  ('Blood Debt', 'Кривавий борг', 'Blood Debt'),
  ('You strike back for 70% of your attack and leave the foe Bleeding.', 'Ви б''єте у відповідь на 70% вашої атаки й лишаєте ворогові Кровотечу.', 'You strike back for 70% of your attack and leave the foe Bleeding.'),
  ('Nobody draws blood for free.', 'Ніхто не проливає кров задарма.', 'Nobody draws blood for free.'),
  ('Last Wall', 'Остання стіна', 'Last Wall'),
  ('A shield worth 25% of health goes up.', 'Здіймається щит на 25% здоров''я.', 'A shield worth 25% of health goes up.'),
  ('A wall of iron goes up.', 'Здіймається залізна стіна.', 'A wall of iron goes up.'),
  ('Unravel', 'Розплести', 'Unravel'),
  ('The blow is halved, you recover 15% of your mana and the foe is left Marked.', 'Удар удвічі слабший, ви відновлюєте 15% мани, а ворог отримує Мітку.', 'The blow is halved, you recover 15% of your mana and the foe is left Marked.'),
  ('One thread is pulled, and the blow comes apart.', 'Одну нитку висмикнуто, і удар розпадається.', 'One thread is pulled, and the blow comes apart.'),
  ('Ice Skin', 'Крижана шкіра', 'Ice Skin'),
  ('The foe hits 25% weaker for 2 turns and is left Chilled.', 'Ворог б''є на 25% слабше 2 ходи й отримує Обмороження.', 'The foe hits 25% weaker for 2 turns and is left Chilled.'),
  ('Frost runs up the weapon that struck.', 'Паморозь біжить угору по зброї, що вдарила.', 'Frost runs up the weapon that struck.'),
  ('Blink', 'Мить', 'Blink'),
  ('You appear 3 steps away. The fire you leave behind hits for 50% of your attack and leaves the foe Burning.', 'Ви з''являєтеся за 3 кроки. Вогонь, який ви лишили, б''є на 50% вашої атаки й лишає ворогові Горіння.', 'You appear 3 steps away. The fire you leave behind hits for 50% of your attack and leaves the foe Burning.'),
  ('Nobody stands there any more. Only the fire.', 'Там уже нікого немає. Лише вогонь.', 'Nobody stands there any more. Only the fire.'),
  ('Parting Gift', 'Прощальний дарунок', 'Parting Gift'),
  ('You shoot it for 80% of your attack and jump 2 steps back.', 'Ви стріляєте в нього на 80% вашої атаки й відскакуєте на 2 кроки.', 'You shoot it for 80% of your attack and jump 2 steps back.'),
  ('One arrow, two steps, and the distance is back.', 'Одна стріла, два кроки, і відстань знову є.', 'One arrow, two steps, and the distance is back.'),
  ('Duck and Draw', 'Пригнутись і вистрілити', 'Duck and Draw'),
  ('You shoot for 100% of your attack and leave the foe Marked.', 'Ви стріляєте на 100% вашої атаки й лишаєте на ворогові Мітку.', 'You shoot for 100% of your attack and leave the foe Marked.'),
  ('It strikes the air, and the arrow is already gone.', 'Удар розтинає повітря, а стріла вже летить.', 'It strikes the air, and the arrow is already gone.'),
  ('Tanglefoot', 'Пута під ногами', 'Tanglefoot'),
  ('The blow is halved. The foe hits 25% weaker for 2 turns and is left Off balance.', 'Удар удвічі слабший. Ворог б''є на 25% слабше 2 ходи й отримує стан «Втрата рівноваги».', 'The blow is halved. The foe hits 25% weaker for 2 turns and is left Off balance.'),
  ('It never saw the wire.', 'Дроту він так і не помітив.', 'It never saw the wire.'),
  ('Not Yet', 'Ще не час', 'Not Yet'),
  ('The hero stays on their feet with 5% health and a shield worth 20%. Once a fight.', 'Герой лишається на ногах із 5% здоров''я та щитом на 20%. Раз за бій.', 'The hero stays on their feet with 5% health and a shield worth 20%. Once a fight.'),
  ('Not yet, says the light.', 'Ще не час, каже світло.', 'Not yet, says the light.'),
  ('One Word', 'Одне слово', 'One Word'),
  ('The blow is halved. Light hits the foe for 80% of your attack and leaves it Marked.', 'Удар удвічі слабший. Світло б''є ворога на 80% вашої атаки й лишає на ньому Мітку.', 'The blow is halved. Light hits the foe for 80% of your attack and leaves it Marked.'),
  ('One word is said, and the light repeats it.', 'Мовлено одне слово, і світло його повторює.', 'One word is said, and the light repeats it.'),
  ('Mercy', 'Милосердя', 'Mercy'),
  ('They recover 20% health.', 'Герой відновлює 20% здоров''я.', 'They recover 20% health.'),
  ('A warm hand closes the wound.', 'Тепла долоня закриває рану.', 'A warm hand closes the wound.'),
  ('Turn the River', 'Повернути ріку', 'Turn the River'),
  ('The blow is halved and cracks two points of the foe''s Poise. If that breaks it, the blow never lands.', 'Удар удвічі слабший і ламає дві поділки стійки ворога. Якщо стійку зламано, удару не буде зовсім.', 'The blow is halved and cracks two points of the foe''s Poise. If that breaks it, the blow never lands.'),
  ('A river is not stopped. It is turned.', 'Ріку не спиняють. Її повертають.', 'A river is not stopped. It is turned.'),
  ('Open Palm', 'Відкрита долоня', 'Open Palm'),
  ('You strike for 90% of your attack and leave the foe Off balance.', 'Ви б''єте на 90% вашої атаки й лишаєте ворогові стан «Втрата рівноваги».', 'You strike for 90% of your attack and leave the foe Off balance.'),
  ('It misses. The palm does not.', 'Він промахується. Долоня ні.', 'It misses. The palm does not.'),
  ('Iron Breath', 'Залізний подих', 'Iron Breath'),
  ('A shield worth 12% of your health goes up and you recover 10% of your mana.', 'Здіймається щит на 12% вашого здоров''я, і ви відновлюєте 10% мани.', 'A shield worth 12% of your health goes up and you recover 10% of your mana.'),
  ('One long breath out, and the next blow will hurt less.', 'Один довгий видих, і наступний удар болітиме менше.', 'One long breath out, and the next blow will hurt less.'),
  ('Grave Grasp', 'Могильна хватка', 'Grave Grasp'),
  ('Dead hands hold it: it hits 30% weaker for 2 turns and is left Cursed.', 'Мертві руки тримають його: він б''є на 30% слабше 2 ходи й отримує Прокляття.', 'Dead hands hold it: it hits 30% weaker for 2 turns and is left Cursed.'),
  ('Hands come out of the ground and hold on.', 'З-під землі вилазять руки й не відпускають.', 'Hands come out of the ground and hold on.'),
  ('Bone Shrapnel', 'Кістяні уламки', 'Bone Shrapnel'),
  ('The blow is halved. Bone splinters hit for 70% of your attack and leave the foe Poisoned.', 'Удар удвічі слабший. Кістяні скалки б''ють на 70% вашої атаки й лишають ворогові Отруєння.', 'The blow is halved. Bone splinters hit for 70% of your attack and leave the foe Poisoned.'),
  ('The blow meets a wall of bone, and the wall bursts.', 'Удар натрапляє на стіну з кісток, і стіна вибухає.', 'The blow meets a wall of bone, and the wall bursts.'),
  ('Borrowed Breath', 'Позичений подих', 'Borrowed Breath'),
  ('You stay on your feet with 15% health and tear 80% of your attack out of the foe. Once a fight.', 'Ви лишаєтеся на ногах із 15% здоров''я й вириваєте з ворога 80% вашої атаки. Раз за бій.', 'You stay on your feet with 15% health and tear 80% of your attack out of the foe. Once a fight.'),
  ('One more breath, and it was somebody else''s.', 'Ще один подих, і він був чужий.', 'One more breath, and it was somebody else''s.'),
  ('Bramble Skin', 'Тернова шкіра', 'Bramble Skin'),
  ('Thorns hit back for 50% of your attack and leave the foe Poisoned.', 'Шипи б''ють у відповідь на 50% вашої атаки й лишають ворогові Отруєння.', 'Thorns hit back for 50% of your attack and leave the foe Poisoned.'),
  ('It pulls its hand back full of thorns.', 'Він відсмикує лапу, повну колючок.', 'It pulls its hand back full of thorns.'),
  ('Bark Up', 'Вкритися корою', 'Bark Up'),
  ('The blow is halved and a shield worth 15% of your health grows.', 'Удар удвічі слабший, і виростає щит на 15% вашого здоров''я.', 'The blow is halved and a shield worth 15% of your health grows.'),
  ('Bark grows over the skin before the blow lands.', 'Кора вкриває шкіру раніше, ніж надходить удар.', 'Bark grows over the skin before the blow lands.'),
  ('Second Spring', 'Друга весна', 'Second Spring'),
  ('They recover 25% health.', 'Герой відновлює 25% здоров''я.', 'They recover 25% health.'),
  ('Something green starts over.', 'Щось зелене починається знову.', 'Something green starts over.'),
  ('Off Beat', 'Не в такт', 'Off Beat'),
  ('The foe is left Off balance and your skills are ready one turn sooner.', 'Ворог отримує стан «Втрата рівноваги», а ваші вміння готові на хід раніше.', 'The foe is left Off balance and your skills are ready one turn sooner.'),
  ('It comes in on the wrong beat.', 'Він вступає не в такт.', 'It comes in on the wrong beat.'),
  ('Sour Note', 'Фальшива нота', 'Sour Note'),
  ('The blow is halved. The foe hits 35% weaker for 2 turns and is left Cursed.', 'Удар удвічі слабший. Ворог б''є на 35% слабше 2 ходи й отримує Прокляття.', 'The blow is halved. The foe hits 35% weaker for 2 turns and is left Cursed.'),
  ('One note rings out, the one it cannot stand.', 'Лунає одна нота, саме та, якої він не терпить.', 'One note rings out, the one it cannot stand.'),
  ('One More Song', 'Ще одна пісня', 'One More Song'),
  ('A shield worth 15% of health goes up and 15% mana comes back.', 'Здіймається щит на 15% здоров''я, і повертається 15% мани.', 'A shield worth 15% of health goes up and 15% mana comes back.'),
  ('The crowd is not done yet.', 'Публіка ще не награлася.', 'The crowd is not done yet.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.34.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
