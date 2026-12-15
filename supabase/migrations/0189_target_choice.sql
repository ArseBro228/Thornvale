-- v0.25.7 "Pick your target" (Arsen, 2026-12-15): in every fight, every fighter chooses whom to strike and whom to
-- help. Re-runnable. Needs 0188.
--
-- * Support skills for one (a heal, shield, mana or blessing that is not a party skill and deals no damage) can be
--   aimed at an ally:
--     - the ring and the battle for the land: the target index may be one of your own side (pvp_do, tv.ally);
--     - party fights: 'skill:<id>@a:<hero id>'; solo and party fights: 'skill:<id>@p:<n>' heals companion or summon
--       number n (healing only) (battle_act, tv.ally_pve).
-- * Party fights: every hero picks their own foe ('target:N', free, as in solo fights). The party's front turns to
--   it while that hero acts and back to each hero's own pick when they act (party_face_mine).
-- * Group Auto-Battle healers use heals for one on the most wounded ally; heroes on instinct in the battle for the
--   land heal a wounded ally.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- A skill that only helps one: no damage, not for the whole party, and it heals, shields, restores mana or blesses.
create or replace function public.skill_for_one(sk public.skills) returns boolean
language sql immutable as $$
  select coalesce(sk.mult, 0) = 0 and not coalesce(sk.party, false)
     and (coalesce(sk.heal_pct, 0) > 0 or coalesce(sk.shield_pct, 0) > 0 or sk.buff_k is not null or coalesce(sk.mana_pct, 0) > 0)
$$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The ring and the battle for the land
-- ---------------------------------------------------------------------------------------------------------------
do $$ begin
  if to_regprocedure('public.pvp_do_v0188(public.pvp_fights,int,text,int)') is null then
    alter function public.pvp_do(public.pvp_fights, int, text, int) rename to pvp_do_v0188;
  end if;
end $$;

create or replace function public.pvp_do(p public.pvp_fights, ai int, act text, p_target int) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare t jsonb; r public.pvp_fights;
begin
  if act like 'skill:%' and p_target is not null and p_target <> ai then
    t := p.state -> 'f' -> p_target;
    if t is not null and t ->> 'side' = p.state -> 'f' -> ai ->> 'side' then
      -- Aimed at someone of your own side: a support skill for one lands on them.
      if t ->> 'out' is not null then
        raise exception 'That ally is not standing in this fight' using detail = public.err_ev('e_ally_not_here', '[]'::jsonb);
      end if;
      perform set_config('tv.ally', p_target::text, true);
      begin
        r := public.pvp_do_v0188(p, ai, act, null);
      exception when others then
        perform set_config('tv.ally', '', true);
        raise;
      end;
      perform set_config('tv.ally', '', true);
      return r;
    end if;
  end if;
  return public.pvp_do_v0188(p, ai, act, p_target);
end $$;
revoke execute on function public.pvp_do(public.pvp_fights, int, text, int) from public, anon, authenticated;
revoke execute on function public.pvp_do_v0188(public.pvp_fights, int, text, int) from public, anon, authenticated;

-- Who a skill's healing, shield, mana and blessing go to: the ally it was aimed at, or yourself.
create or replace function public.pvp_aid_to(ai int, sk public.skills) returns int
language sql stable as $$
  select case when public.skill_for_one(sk) then coalesce(nullif(current_setting('tv.ally', true), '')::int, ai) else ai end
$$;

select pg_temp.patch('public.pvp_use_skill_v0170(public.pvp_fights,int,int,public.skills)',
  'and (e.ord - 1 = ai or sk.party)', 'and (e.ord - 1 = public.pvp_aid_to(ai, sk) or sk.party)');
select pg_temp.patch('public.pvp_use_skill_v0170(public.pvp_fights,int,int,public.skills)',
  'elsif h > 0 then bits := bits || format(''%s recovers %s HP'', al ->> ''name'', h); end if;',
  'elsif h > 0 then bits := bits || case when sk.party then format(''%s recovers %s HP'', al ->> ''name'', h) else format(''heals %s for %s HP'', al ->> ''name'', h) end; end if;');
select pg_temp.patch('public.pvp_use_skill_v0170(public.pvp_fights,int,int,public.skills)',
  'if j = ai then bits := bits || format(''recovers %s mana'', got); end if;',
  'if j = ai then bits := bits || format(''recovers %s mana'', got);
        elsif not sk.party then bits := bits || format(''restores %s mana to %s'', got, al ->> ''name''); end if;');
select pg_temp.patch('public.pvp_use_skill_v0170(public.pvp_fights,int,int,public.skills)',
  'case when sk.party and not public.pvp_is_duel(p) then '' (the whole side)'' else '''' end); end if;',
  'case when sk.party and not public.pvp_is_duel(p) then '' (the whole side)'' else '''' end);
      elsif not sk.party then bits := bits || format(''grants %s %s for %s turns'', al ->> ''name'', public.pvp_buff_text(sk.buff_k, sk.buff_add), sk.buff_turns); end if;');

-- Heroes on instinct in the battle for the land also heal a wounded ally.
create or replace function public.siege_ai_turn(p public.pvp_fights, i int) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; side text := f ->> 'side'; alive int; foes int; comps int; men int;
  ti int; sid text; sk record; who int;
begin
  if coalesce((f ->> 'company')::bigint, 0) > 0 then
    -- As many soldiers strike as can reach: frontage per standing foe, shared by the companies.
    alive := ceil(public.pvp_fn(f, 'hp') / greatest(1, public.pvp_fn(f, 'shp')))::int;
    select count(*) filter (where x ->> 'side' <> side), count(*) filter (where x ->> 'side' = side and (x ->> 'company') is not null)
      into foes, comps
      from jsonb_array_elements(p.state -> 'f') x where x ->> 'out' is null;
    men := greatest(1, least(alive, ceil(public.siege_frontage() * foes::numeric / greatest(1, comps))::int));
    p := public.pvp_put(p, i, jsonb_build_object('atk', round(public.pvp_fn(f, 'sa') * men, 2)));
  end if;
  for n in 1 .. 4 loop
    f := p.state -> 'f' -> i;
    exit when p.status <> 'active' or public.pvp_fn(f, 'swings') <= 0 or f ->> 'out' is not null;
    ti := public.siege_ai_pick(p, i);   /* v0256: spread out, stick to a foe */
    exit when ti is null;
    p := public.pvp_put(p, i, jsonb_build_object('tg', ti));
    sid := null; who := null;
    if (f ->> 'company') is null then
      -- v0257: an ally hero below 40% gets a heal for one, if one is ready.
      select (e.ord - 1)::int into who from jsonb_array_elements(p.state -> 'f') with ordinality e(x, ord)
       where e.x ->> 'side' = side and e.x ->> 'out' is null and e.ord - 1 <> i and (e.x ->> 'company') is null
         and public.pvp_fn(e.x, 'hp') < public.pvp_fn(e.x, 'max') * 0.4
       order by public.pvp_fn(e.x, 'hp') / greatest(1, public.pvp_fn(e.x, 'max')) limit 1;
      if who is not null then
        select s.id into sid from public.pvp_skills((f ->> 'id')::uuid) s
         where s.heal_pct > 0 and public.skill_for_one(s::public.skills)
           and coalesce((f -> 'cds' ->> s.id)::int, 0) = 0 and s.mana <= public.pvp_fn(f, 'mana')
         order by s.heal_pct desc limit 1;
        if sid is null then who := null; end if;
      end if;
      if sid is null then
        -- A hero on instinct: heals when low, otherwise the hardest-hitting skill that is ready.
        select s.id, s.mult into sk from public.pvp_skills((f ->> 'id')::uuid) s
         where coalesce((f -> 'cds' ->> s.id)::int, 0) = 0 and s.mana <= public.pvp_fn(f, 'mana')
           and public.cm_refuse(f -> 'cm', s, (p.state ->> 'round')::int, public.pvp_fn(f, 'hp'), public.pvp_fn(f, 'max')) is null /* v0171 */
           and ((s.heal_pct > 0 and public.pvp_fn(f, 'hp') < public.pvp_fn(f, 'max') * 0.4) or s.mult > 0 or public.cm_ai_pri(f, s) > 0)
         order by (s.heal_pct > 0 and public.pvp_fn(f, 'hp') < public.pvp_fn(f, 'max') * 0.4) desc, public.cm_ai_pri(f, s) desc, s.mult * s.hits desc limit 1; /* v0172 */
        sid := sk.id;
      end if;
    end if;
    begin
      p := public.pvp_do(p, i, case when sid is not null then 'skill:' || sid else 'attack' end, coalesce(who, ti));
    exception when others then
      p := public.pvp_do(p, i, 'attack', ti);
    end;
    if sid is not null then
      p := public.pvp_put(p, i, jsonb_build_object('swings', 0));
    end if;
  end loop;
  return p;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Party fights: everyone picks their own foe
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.battle_target(public.battles,int)',
  '  if b.group_id is not null then
    raise exception ''In a party fight everyone faces the same foe'' using detail = public.err_ev(''e_target_in_party'', ''[]''::jsonb);
  end if;',
  '  /* v0257: party heroes pick their own foe too (party_face_mine) */');
select pg_temp.patch('public.battle_target(public.battles,int)',
  '  b := public.battle_take_front(b);',
  '  b := public.battle_take_front(b);
  if b.group_id is not null then b.h_state := coalesce(b.h_state, ''{}''::jsonb) || jsonb_build_object(''tg'', e ->> ''id''); end if;  /* v0257 */');

-- Before a party hero acts, the party's front turns to the foe that hero picked (if it still stands).
create or replace function public.party_face_mine(b public.battles, act text) returns public.battles
language plpgsql security definer set search_path = public as $$
declare tg text := b.h_state ->> 'tg'; idx int; n int;
begin
  if tg is null or act like 'target:%' or b.status <> 'active' then return b; end if;
  if public.m_cur_id(b.m_state, b.monster_id) = tg then return b; end if;
  select (e.ord - 1)::int into idx from jsonb_array_elements(coalesce(b.m_state -> 'pack', '[]'::jsonb)) with ordinality e(x, ord)
   where e.x ->> 'id' = tg and coalesce((e.x ->> 'in')::boolean, false) order by e.ord limit 1;
  if idx is null then
    b.h_state := b.h_state - 'tg';   -- it fell or left: back to the party's foe
    return b;
  end if;
  n := jsonb_array_length(b.log);
  b := public.battle_target(b, idx);
  b.log := coalesce((select jsonb_agg(x order by o) from jsonb_array_elements(b.log) with ordinality l(x, o) where o <= n), '[]'::jsonb);
  return b;
end $$;
revoke execute on function public.party_face_mine(public.battles, text) from public, anon, authenticated;

select pg_temp.patch('public.party_hero_act(public.party_fights,public.battles,text)',
  '  b := public.party_pull(b, g);
  n0 := jsonb_array_length(b.log);',
  '  b := public.party_pull(b, g);
  b := public.party_face_mine(b, act);  /* v0257 */
  n0 := jsonb_array_length(b.log);');

-- ---------------------------------------------------------------------------------------------------------------
-- 3. Solo and party fights: support skills aimed at an ally
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.battle_act(public.battles,text)',
  'begin
  if act like ''target:%'' then',
  'begin
  if act ~ ''^skill:[a-z0-9_]+@[ap]:[0-9a-f-]{1,36}$'' then   /* v0257: a support skill aimed at an ally */
    perform set_config(''tv.ally_pve'', split_part(act, ''@'', 2), true);
    begin
      b := public.battle_act(b, split_part(act, ''@'', 1));
    exception when others then
      perform set_config(''tv.ally_pve'', '''', true);
      raise;
    end;
    perform set_config(''tv.ally_pve'', '''', true);
    return b;
  end if;
  if act like ''target:%'' then');

do $$ begin
  if to_regprocedure('public.battle_use_skill_v0188(public.battles,public.skills)') is null then
    alter function public.battle_use_skill(public.battles, public.skills) rename to battle_use_skill_v0188;
  end if;
end $$;

create or replace function public.battle_use_skill(b public.battles, sk public.skills) returns public.battles
language plpgsql security definer set search_path = public as $$
declare tgt text := nullif(current_setting('tv.ally_pve', true), ''); a public.battles; pi int; pet jsonb;
  hp0 int; s0 int; m0 int; n int; nb int; hpw numeric; h int; sh int; got int; nm text;
begin
  if tgt is null or not public.skill_for_one(sk) then return public.battle_use_skill_v0188(b, sk); end if;
  if split_part(tgt, ':', 1) = 'a' then
    if b.group_id is null then
      raise exception 'That ally is not standing in this fight' using detail = public.err_ev('e_ally_not_here', '[]'::jsonb);
    end if;
    select * into a from public.battles x
     where x.group_id = b.group_id and x.character_id::text = split_part(tgt, ':', 2) and x.status = 'active' and x.id <> b.id
     for update;
    if a.id is null then
      -- Aimed at yourself (or someone who is gone): the skill works as always.
      if split_part(tgt, ':', 2) = b.character_id::text then return public.battle_use_skill_v0188(b, sk); end if;
      raise exception 'That ally is not standing in this fight' using detail = public.err_ev('e_ally_not_here', '[]'::jsonb);
    end if;
    nm := coalesce(a.hero ->> 'name', '?');
  else
    pi := split_part(tgt, ':', 2)::int;
    pet := b.pets -> pi;
    if pet is null or (pet ->> 'hp') is null or (pet ->> 'hp')::numeric <= 0 then
      raise exception 'That ally is not standing in this fight' using detail = public.err_ev('e_ally_not_here', '[]'::jsonb);
    end if;
    if coalesce(sk.heal_pct, 0) <= 0 then
      raise exception 'Only healing reaches companions and summons' using detail = public.err_ev('e_pet_heal_only', '[]'::jsonb);
    end if;
    nm := coalesce(pet ->> 'name', '?');
  end if;

  hpw := 1 + public.hn(b, 'heal_pow') + public.perk_bonus(b.character_id, 'heal_power');
  -- Cast it as always, with nothing for you to gain: full health, the shield and blessing taken back after.
  hp0 := b.hero_hp; s0 := b.shield; m0 := b.mana; n := jsonb_array_length(b.log);
  b.hero_hp := b.hero_max_hp;
  b := public.battle_use_skill_v0188(b, sk);
  b.hero_hp := greatest(least(hp0, 1), hp0 - greatest(0, b.hero_max_hp - b.hero_hp));   -- a blood price stays paid
  b.shield := s0;
  if coalesce(sk.mana_pct, 0) > 0 then b.mana := least(b.mana, greatest(0, m0 - sk.mana)); end if;
  if sk.buff_k is not null and sk.buff_turns > 0 then
    b.hero := jsonb_set(b.hero, '{buffs}', coalesce((select jsonb_agg(case when x ->> 'name' = sk.name and x ->> 'k' = sk.buff_k
                                                                            then x || jsonb_build_object('until', -1) else x end)
                                                       from jsonb_array_elements(b.hero -> 'buffs') x), '[]'::jsonb));
    nb := jsonb_array_length(b.log);
    b := public.battle_expire_buffs(b);
    b.log := coalesce((select jsonb_agg(x order by o) from jsonb_array_elements(b.log) with ordinality l(x, o) where o <= nb), '[]'::jsonb);
  end if;
  -- The caster's own "you recover / a shield rises / blessing" lines would be wrong now.
  b.log := coalesce((select jsonb_agg(x order by o) from jsonb_array_elements(b.log) with ordinality l(x, o)
                      where o <= n or not (coalesce(x ->> 'x', '') ~ '^(You recover|A shield of)'
                                           or coalesce(x ->> 'k', '') = 'l_grace_healing_did_not'
                                           or (sk.buff_k is not null and coalesce(x ->> 'x', '') like sk.name || ': %'))), '[]'::jsonb);

  if a.id is not null then
    if coalesce(sk.heal_pct, 0) > 0 then
      h := greatest(0, least(a.hero_max_hp - a.hero_hp, round(a.hero_max_hp * sk.heal_pct * hpw)))::int;
      a.hero_hp := a.hero_hp + h;
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_ally_heal', jsonb_build_array(sk.name, nm, h), format('%s heals %s for %s HP.', sk.name, nm, h));
    end if;
    if coalesce(sk.shield_pct, 0) > 0 then
      sh := greatest(0, round(a.hero_max_hp::numeric * sk.shield_pct * hpw))::int;
      a.shield := least(1000000000, a.shield::bigint + sh)::int;
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_ally_shield', jsonb_build_array(sk.name, nm, sh), format('%s shields %s for %s.', sk.name, nm, sh));
    end if;
    if coalesce(sk.mana_pct, 0) > 0 and a.max_mana > 0 then
      got := greatest(0, least(a.max_mana - a.mana, round(a.max_mana * sk.mana_pct)))::int;
      a.mana := a.mana + got;
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_ally_mana', jsonb_build_array(sk.name, nm, got), format('%s gives %s %s mana.', sk.name, nm, got));
    end if;
    if sk.buff_k is not null and sk.buff_turns > 0 then
      a := public.battle_add_buff(a, sk.buff_k, sk.buff_add, sk.buff_turns, sk.name);
      b.log := b.log || public.log_ev(b.turn, 'hero', 'l_ally_bless', jsonb_build_array(sk.name, nm, sk.buff_turns), format('%s blesses %s for %s turns.', sk.name, nm, sk.buff_turns));
    end if;
    update public.battles set hero_hp = a.hero_hp, shield = a.shield, mana = a.mana, hero = a.hero where id = a.id;
  else
    h := greatest(0, least((pet ->> 'max_hp')::numeric - (pet ->> 'hp')::numeric,
                           round(coalesce((pet ->> 'max_hp')::numeric, (pet ->> 'hp')::numeric) * sk.heal_pct * hpw)))::int;
    b.pets := jsonb_set(b.pets, array[pi::text, 'hp'], to_jsonb((pet ->> 'hp')::numeric + h));
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_ally_heal', jsonb_build_array(sk.name, nm, h), format('%s heals %s for %s HP.', sk.name, nm, h));
  end if;
  return b;
end $$;
revoke execute on function public.battle_use_skill(public.battles, public.skills) from public, anon, authenticated;
revoke execute on function public.battle_use_skill_v0188(public.battles, public.skills) from public, anon, authenticated;
revoke execute on function public.skill_for_one(public.skills) from public, anon, authenticated;
revoke execute on function public.pvp_aid_to(int, public.skills) from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Group Auto-Battle healers heal the one who needs it
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.party_auto_pick(public.battles,public.party_fights,jsonb)',
  'ally numeric; low numeric;', 'ally numeric; low numeric; who text;');
select pg_temp.patch('public.party_auto_pick(public.battles,public.party_fights,jsonb)',
  '      if sid is not null then return ''skill:'' || sid; end if;
      -- 2. no heal ready',
  '      if sid is not null then return ''skill:'' || sid; end if;
      -- 1b. v0257: a heal for one, on whoever is hurt most (you, or an ally)
      select k.id into sid from public.battle_skills(b) k
       where k.heal_pct > 0 and public.skill_for_one(k::public.skills) and coalesce((b.skill_cds ->> k.id)::int, 0) = 0 and k.mana <= b.mana
       order by k.heal_pct desc limit 1;
      if sid is not null then
        if coalesce(ally, 100) < me then
          select a.character_id::text into who from public.battles a where a.group_id = g.id and a.status = ''active'' and a.id <> b.id
           order by a.hero_hp::numeric / greatest(1, a.hero_max_hp), a.id limit 1;
          if who is not null then return ''skill:'' || sid || ''@a:'' || who; end if;
        end if;
        return ''skill:'' || sid;
      end if;
      -- 2. no heal ready');

-- ---- Ukrainian (written by scripts/l10n0189/gen.mjs) ----
-- Interface, patch notes and journal lines (19)
with t(k, uk, src) as (values
  ('Pick your target', 'Обирай ціль', 'Pick your target'),
  ('Pick your target, everywhere: in every kind of fight you choose whom you strike and whom you help. This is now a rule of combat in solo fights, party fights, duels, the battle for the land and Group Auto-Battle.', 'Обирай ціль усюди: у будь-якому бою ти сам вирішуєш, кого бити і кому допомагати. Тепер це правило бою в одиночних боях, боях загону, дуелях, битві за землю та груповому автобою.', 'Pick your target, everywhere: in every kind of fight you choose whom you strike and whom you help. This is now a rule of combat in solo fights, party fights, duels, the battle for the land and Group Auto-Battle.'),
  ('Help an ally: a heal, shield, mana or blessing for one (not a party skill) can go to someone else. In solo and party fights, pick them under 💚 Help above your skills (companions and summons take healing). In the ring and the battle for the land, tap the ally''s card. The skill then does nothing for you.', 'Допомога союзнику: лікування, щит, ману чи благословення для одного (не вміння загону) можна віддати іншому. В одиночних боях і боях загону обери його в рядку 💚 Допомога над уміннями (супутники й прикликані істоти приймають лише лікування). На арені та в битві за землю торкнися картки союзника. Тоді вміння нічого не дає тобі самому.', 'Help an ally: a heal, shield, mana or blessing for one (not a party skill) can go to someone else. In solo and party fights, pick them under 💚 Help above your skills (companions and summons take healing). In the ring and the battle for the land, tap the ally''s card. The skill then does nothing for you.'),
  ('Party fights: every hero now picks their own foe with 🎯 Target, as in solo fights. Your blows and skills go to the one you picked, whatever the others chose.', 'Бої загону: кожен герой тепер сам обирає собі ворога кнопкою 🎯 Ціль, як в одиночних боях. Твої удари й уміння йдуть у того, кого обрав ти, хоч би кого обрали інші.', 'Party fights: every hero now picks their own foe with 🎯 Target, as in solo fights. Your blows and skills go to the one you picked, whatever the others chose.'),
  ('Group Auto-Battle healers use their heals for one on whoever is hurt most, and heroes fighting on instinct in the battle for the land heal a wounded ally.', 'Цілителі в груповому автобою лікують уміннями для одного того, кому найгірше, а герої на інстинкті в битві за землю лікують пораненого союзника.', 'Group Auto-Battle healers use their heals for one on whoever is hurt most, and heroes fighting on instinct in the battle for the land heal a wounded ally.'),
  ('Turn on it: your blows and skills go to it, while the rest of your party keeps its own pick. Free: it does not use your turn.', 'Повернутися до нього: твої удари й уміння йдуть у нього, а решта загону б’є кого обрала. Безкоштовно: хід не витрачається.', 'Turn on it: your blows and skills go to it, while the rest of your party keeps its own pick. Free: it does not use your turn.'),
  ('Whom your support skills help', 'Кому допомагають твої вміння підтримки', 'Whom your support skills help'),
  ('Heals, shields, mana and blessings for one go to whoever you pick here. Companions and summons only take healing. Party skills always reach everyone.', 'Лікування, щити, мана й благословення для одного йдуть тому, кого ти обереш тут. Супутники й прикликані істоти приймають лише лікування. Вміння загону завжди досягають усіх.', 'Heals, shields, mana and blessings for one go to whoever you pick here. Companions and summons only take healing. Party skills always reach everyone.'),
  ('💚 Help:', '💚 Допомога:', '💚 Help:'),
  ('You', 'Ти', 'You'),
  ('💚 your heals and shields go here', '💚 твої лікування й щити йдуть сюди', '💚 your heals and shields go here'),
  ('tap to help with heals and shields', 'торкнись, щоб допомагати лікуванням і щитами', 'tap to help with heals and shields'),
  ('restores {0} mana to {1}', 'відновлює {0} мани для {1}', 'restores {0} mana to {1}'),
  ('That ally is not standing in this fight', 'Цей союзник не стоїть у цьому бою', 'That ally is not standing in this fight'),
  ('<strong>Help an ally</strong>: a heal, shield, mana or blessing for one (not a party skill, no damage) can go to someone else. In a solo or party fight, pick them under <strong>💚 Help</strong> above your skills before you cast; companions and summons can be picked too, but only for healing. Your skill then does nothing for you. In the ring and the battle for the land, tap the ally''s card.', '<strong>Допомога союзнику</strong>: лікування, щит, ману чи благословення для одного (не вміння загону й без шкоди) можна віддати іншому. В одиночному бою чи бою загону обери його в рядку <strong>💚 Допомога</strong> над уміннями, перш ніж застосувати; супутників і прикликаних істот теж можна обрати, але лише для лікування. Тоді вміння нічого не дає тобі самому. На арені та в битві за землю торкнися картки союзника.', '<strong>Help an ally</strong>: a heal, shield, mana or blessing for one (not a party skill, no damage) can go to someone else. In a solo or party fight, pick them under <strong>💚 Help</strong> above your skills before you cast; companions and summons can be picked too, but only for healing. Your skill then does nothing for you. In the ring and the battle for the land, tap the ally''s card.'),
  ('<strong>Choose your target</strong>: every enemy at your flank has a card with its health and a <strong>🎯 Target</strong> button. Turning on it is free and does not use your turn: it comes in front of you and strikes in full, and the one you leave keeps its wounds, stuns and burns and strikes from the flank. The monster you attacked is marked ★; the fight is won when all of them fall. In a party fight every hero has the button too and picks their own foe: your blows and skills go to the one you picked, whatever the others chose.', '<strong>Обирай ціль</strong>: кожен ворог на твоєму фланзі має картку зі здоров’ям і кнопку <strong>🎯 Ціль</strong>. Повернутися до нього безкоштовно, хід не витрачається: він стає перед тобою й б’є на повну, а той, кого ти лишив, зберігає рани, оглушення й опіки та б’є з флангу. Монстр, на якого ти напав, позначений ★; бій виграно, коли впадуть усі. У бою загону кнопку має кожен герой і сам обирає собі ворога: твої удари й уміння йдуть у того, кого обрав ти, хоч би кого обрали інші.', '<strong>Choose your target</strong>: every enemy at your flank has a card with its health and a <strong>🎯 Target</strong> button. Turning on it is free and does not use your turn: it comes in front of you and strikes in full, and the one you leave keeps its wounds, stuns and burns and strikes from the flank. The monster you attacked is marked ★; the fight is won when all of them fall. In a party fight every hero has the button too and picks their own foe: your blows and skills go to the one you picked, whatever the others chose.'),
  ('<strong>Auto-Battle and party fights</strong> use the same rules. In a party each arrived helper picks one hero a turn, and each hero picks their own target. Auto-Battle fights the pack to the end, so check your flee and heal settings before you leave a hero among wolves. Cowards and hoarders do not run from a party.', '<strong>Автобій і бої загону</strong> йдуть за тими самими правилами. У загоні кожен помічник, що прибув, щоходу обирає одного героя, а кожен герой сам обирає свою ціль. Автобій б’ється зі зграєю до кінця, тож перевір налаштування втечі й лікування, перш ніж лишати героя серед вовків. Боягузи й скнари від загону не тікають.', '<strong>Auto-Battle and party fights</strong> use the same rules. In a party each arrived helper picks one hero a turn, and each hero picks their own target. Auto-Battle fights the pack to the end, so check your flee and heal settings before you leave a hero among wolves. Cowards and hoarders do not run from a party.'),
  ('<strong>✚ Support</strong>: when anyone in the group is under your "heal and shield below" level, casts the strongest party heal that is ready, else its strongest heal for one on whoever is hurt most, then a party shield. Shields the party before a heavy strike, keeps party blessings up, and fights the rest of the time. It needs skills that reach the party (Priest''s Mend, for example).', '<strong>✚ Підтримка</strong>: коли хтось у групі нижче твого порогу «лікувати й ставити щит нижче», застосовує найсильніше готове лікування загону, інакше найсильніше лікування для одного на того, кому найгірше, а тоді щит загону. Ставить щит загону перед важким ударом, підтримує благословення загону, а решту часу б’ється. Потрібні вміння, що досягають загону (наприклад, Зцілення Жерця).', '<strong>✚ Support</strong>: when anyone in the group is under your "heal and shield below" level, casts the strongest party heal that is ready, else its strongest heal for one on whoever is hurt most, then a party shield. Shields the party before a heavy strike, keeps party blessings up, and fights the rest of the time. It needs skills that reach the party (Priest''s Mend, for example).'),
  ('With more than one enemy, tap an enemy''s card to choose your <strong>target</strong>. Tap a card on your own side to choose whom you <strong>help</strong>: heals, shields, mana and blessings for one go to that ally (to yourself if you pick no one), and party skills reach your whole side. This works the same in the battle for the land.', 'Коли ворогів більше одного, торкнися картки ворога, щоб обрати <strong>ціль</strong>. Торкнися картки на своєму боці, щоб обрати, кому <strong>допомагати</strong>: лікування, щити, мана й благословення для одного йдуть цьому союзнику (тобі самому, якщо нікого не обрано), а вміння загону досягають усього твого боку. У битві за землю це працює так само.', 'With more than one enemy, tap an enemy''s card to choose your <strong>target</strong>. Tap a card on your own side to choose whom you <strong>help</strong>: heals, shields, mana and blessings for one go to that ally (to yourself if you pick no one), and party skills reach your whole side. This works the same in the battle for the land.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.25.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (6)
with t(k, uk, src) as (values
  ('l_ally_heal', '{0} лікує {1} на {2} здоров’я.', '{0} heals {1} for {2} HP.'),
  ('l_ally_shield', '{0} ставить щит на {1}: {2}.', '{0} shields {1} for {2}.'),
  ('l_ally_mana', '{0} дає {1} {2} мани.', '{0} gives {1} {2} mana.'),
  ('l_ally_bless', '{0} благословляє {1} на {2} ходів.', '{0} blesses {1} for {2} turns.'),
  ('e_ally_not_here', 'Цей союзник не стоїть у цьому бою', 'That ally is not standing in this fight'),
  ('e_pet_heal_only', 'Супутників і прикликаних істот можна лише лікувати', 'Only healing reaches companions and summons')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.25.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
