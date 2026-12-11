-- v0.15.0: live PvP. A challenge that is accepted no longer resolves in an instant: the fight is
-- played turn by turn, in real time, by the heroes themselves.
--
-- * pvp_fights gains status 'active' and the live state (fighters, distance, turn order, timer).
-- * Fighters are symmetric snapshots of char_stats / perk_set / gear_info, like battles.hero.
-- * Everyone enters at full health and mana, and leaves with what they had before: a duel costs
--   nothing but pride, the stake, and the belt items you chose to use.
-- * A turn lasts pvp_turn_secs(). A hero who lets it run out fights on instinct (basic attacks);
--   the third missed turn in a row is a forfeit. Timeouts are settled by whoever looks at the
--   fight next, by every sync, and by pg_cron where it is available.
-- * 1v1 fights have a duel rating (Elo, K 32, damped against the same opponent).
-- Re-runnable.

alter table public.pvp_fights add column if not exists live boolean not null default false;
alter table public.pvp_fights add column if not exists state jsonb;
alter table public.pvp_fights add column if not exists turn_ends_at timestamptz;
alter table public.pvp_fights add column if not exists started_at timestamptz;
alter table public.pvp_fights add column if not exists seq int not null default 0;
alter table public.pvp_fights drop constraint if exists pvp_fights_status_check;
alter table public.pvp_fights add constraint pvp_fights_status_check
  check (status in ('pending', 'active', 'done', 'declined', 'cancelled', 'expired'));
create index if not exists pvp_fights_active on public.pvp_fights (status) where status = 'active';

alter table public.characters add column if not exists pvp_rating int not null default 1000;
-- A hero in the ring is busy with 'pvp'.
alter table public.characters drop constraint if exists characters_action_check;
alter table public.characters add constraint characters_action_check
  check (action = any (array['hunt', 'fight', 'travel', 'walk', 'gather', 'pvp']));

-- Dials. All numbers are starting values.
create or replace function public.pvp_turn_secs() returns int language sql immutable as $$ select 30 $$;
create or replace function public.pvp_live_rounds() returns int language sql immutable as $$ select 30 $$;
-- Heroes hit much harder than they can take (monsters carry ten turns of health): scale blows down.
-- Young heroes have thin blades and thick skin for their level, so the scale eases in until level 7.
create or replace function public.pvp_dmg_scale(p_level numeric default 40) returns numeric language sql immutable as $$
  select greatest(0.45, 1 - 0.1 * (coalesce(p_level, 40) - 1))
$$;
create or replace function public.pvp_heal_scale() returns numeric language sql immutable as $$ select 0.5 $$;

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------
create or replace function public.pvp_fn(f jsonb, k text) returns numeric language sql immutable as $$
  select coalesce((f ->> k)::numeric, 0)
$$;

create or replace function public.pvp_put(p public.pvp_fights, i int, kv jsonb) returns public.pvp_fights
language plpgsql immutable as $$
begin
  p.state := jsonb_set(p.state, array['f', i::text], (p.state -> 'f' -> i) || kv);
  return p;
end $$;

create or replace function public.pvp_say(p public.pvp_fights, s text, x text) returns public.pvp_fights
language plpgsql immutable as $$
begin
  p.log := p.log || jsonb_build_array(jsonb_build_object('r', coalesce((p.state ->> 'round')::int, 0), 's', s, 'x', x));
  return p;
end $$;

-- A living fighter of the other side: the wanted one if it stands, else the first that does.
create or replace function public.pvp_target(p public.pvp_fights, ai int, want int) returns int
language sql immutable as $$
  select (e.ord - 1)::int from jsonb_array_elements(p.state -> 'f') with ordinality e(f, ord)
   where e.f ->> 'side' <> p.state -> 'f' -> ai ->> 'side' and e.f ->> 'out' is null
   order by (e.ord - 1 = want) desc, e.ord limit 1
$$;

create or replace function public.pvp_is_duel(p public.pvp_fights) returns boolean language sql immutable as $$
  select jsonb_array_length(p.state -> 'f') = 2
$$;

-- ---------------------------------------------------------------------------
-- The fighter: one hero as the ring sees them.
-- ---------------------------------------------------------------------------
create or replace function public.pvp_fighter_live(cid uuid, p_side text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters; st record; pk record; gi jsonb; w record; snap jsonb; heavy int; mv int; bu record;
begin
  select * into c from public.characters where id = cid;
  select * into st from public.char_stats(cid);
  select * into pk from public.perk_set(cid);
  gi := public.gear_info(cid);
  select * into bu from public.belt_stats(cid);
  select coalesce(max(wt.far), 0) far, coalesce(max(wt.near), 0) near, coalesce(max(wt.parting), 0) parting
    into w
    from public.inventory i join public.item_templates t on t.id = i.item_id join public.weapon_types wt on wt.id = t.wtype
   where i.character_id = cid and i.equip_slot in ('hand1', 'hand2') and coalesce(i.durability, 1) > 0 and wt.offensive;
  if gi ->> 'grip' = 'bow_empty' then w.far := 0; w.near := 0; w.parting := 0; end if;
  heavy := coalesce((gi -> 'armor' ->> 'heavy')::int, 0);
  mv := greatest(1, 1 + (st.agi >= 40)::int + (st.agi >= 120)::int - (heavy >= 4)::int);
  snap := to_jsonb(st) || to_jsonb(pk) || jsonb_build_object('class', c.class, 'subclass', c.subclass, 'level', c.level);
  return jsonb_build_object(
    'id', cid, 'name', c.name, 'side', p_side, 'class', c.class, 'level', c.level,
    'hp', st.max_hp, 'max', st.max_hp, 'mana', st.max_mana, 'mmax', st.max_mana, 'shield', 0,
    'atk', st.atk, 'def', st.def,
    'magic', round(st.matk::numeric / greatest(1, st.atk) * (1 + coalesce((gi ->> 'spell_bonus')::numeric, 0)), 3),
    'crit', least(0.75, st.crit), 'critd', pk.crit_dmg, 'dodge', least(0.5, st.dodge), 'block', least(0.6, st.block),
    'speed', least(4, greatest(0.5, st.speed)), 'dbl', least(0.5, st.double),
    'steal', least(0.15, pk.lifesteal + st.gear_lifesteal), 'first', pk.first_strike,
    'thorns', least(0.30, pk.thorns), 'crown', public.has_crown_of_thorns(cid), 'weaken', least(0.30, pk.weaken),
    'res', st.res, 'acc', st.acc, 'pen', st.pen, 'spen', st.spen, 'pierce', coalesce((gi ->> 'pierce')::numeric, 0),
    'tenacity', least(0.6, st.tenacity), 'regen', least(0.05, st.regen), 'mregen', st.mregen,
    'healpow', st.heal_pow + public.perk_bonus(cid, 'heal_power'))
    || jsonb_build_object(
    'reach', case when gi ->> 'grip' = 'bow_empty' then 1 else greatest(1, coalesce((gi ->> 'reach')::int, 1)) end,
    'atype', coalesce(gi ->> 'atk_type', 'physical'), 'grip', gi ->> 'grip',
    'unarmed', coalesce((gi ->> 'unarmed')::boolean, false),
    'noatk', coalesce((gi ->> 'no_attack')::boolean, false), 'stunc', coalesce((gi ->> 'stun')::numeric, 0),
    'far', w.far, 'near', w.near, 'parting', w.parting, 'move', mv,
    'uses', coalesce(bu.uses, 1), 'used', '{}'::jsonb,
    'meter', 0, 'swings', 0, 'guard', false, 'stun', 0, 'steady', 0, 'weak', null, 'dots', '[]'::jsonb,
    'buffs', '[]'::jsonb, 'cds', '{}'::jsonb, 'fb', 0, 'charged', false, 'hits', 0, 'afk', 0, 'out', null,
    'dealt', 0, 'taken', 0, 'pets', public.hero_pets(snap));
end $$;

-- ---------------------------------------------------------------------------
-- One blow. `mult` is times the attacker's attack; a pet passes its own share.
-- ---------------------------------------------------------------------------
create or replace function public.pvp_hit(p public.pvp_fights, ai int, ti int, mult numeric, force_crit boolean,
                                          label text, dtype text default 'physical', p_pet boolean default false)
returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare a jsonb := p.state -> 'f' -> ai; t jsonb := p.state -> 'f' -> ti;
  duel boolean := public.pvp_is_duel(p); dist int := coalesce((p.state ->> 'dist')::int, 0);
  r numeric; raw numeric; dmg int; crit boolean := false; blk boolean := false; soak int := 0; heal int; back int;
  rmul numeric := 1; note text := ''; melee boolean;
begin
  if a ->> 'out' is not null or t ->> 'out' is not null or p.status <> 'active' then return p; end if;
  dtype := coalesce(dtype, 'physical');
  if not force_crit and random() < least(0.5, greatest(0, public.pvp_fn(t, 'dodge') - public.pvp_fn(a, 'acc'))) then
    return public.pvp_say(p, a ->> 'side', format('%s, but %s dodges.', label, t ->> 'name'));
  end if;
  r := least(0.75, greatest(-1, coalesce((t -> 'res' ->> dtype)::numeric, 0)));
  if r > 0 then
    r := r * (1 - least(0.9, case when dtype = 'physical' then public.pvp_fn(a, 'pierce') + public.pvp_fn(a, 'pen')
                                  else public.pvp_fn(a, 'spen') end));
  end if;
  if duel and not p_pet then
    if dist >= 4 and public.pvp_fn(a, 'far') > 0 then rmul := 1 + public.pvp_fn(a, 'far'); note := ' (long shot)';
    elsif dist <= 1 and public.pvp_fn(a, 'near') > 0 then rmul := 1 - public.pvp_fn(a, 'near'); note := ' (point blank)'; end if;
  end if;
  raw := public.pvp_fn(a, 'atk') * mult * rmul * (0.85 + random() * 0.3)
         * (1 - least(0.9, coalesce((a -> 'weak' ->> 'p')::numeric, 0))) * (1 - public.pvp_fn(t, 'weaken'));
  if not p_pet and public.pvp_fn(a, 'hits') = 0 and public.pvp_fn(a, 'first') > 0 then
    raw := raw * (1 + public.pvp_fn(a, 'first'));
  end if;
  if not p_pet then
    crit := force_crit or random() < public.pvp_fn(a, 'crit');
    if crit then raw := raw * (2 + public.pvp_fn(a, 'critd')); end if;
  end if;
  raw := least(1e9, raw * public.pvp_dmg_scale(public.pvp_fn(a, 'level')));
  if dtype = 'physical' then
    dmg := greatest(1, round(raw * (1 - r)))::int;
    if public.pvp_fn(t, 'block') > 0 and random() < public.pvp_fn(t, 'block') then
      dmg := greatest(1, round(dmg * 0.5))::int; blk := true;
    end if;
  else
    dmg := greatest(1, round(raw * (1 - r) - public.pvp_fn(t, 'def') / 4.0 * public.pvp_dmg_scale(public.pvp_fn(a, 'level'))))::int;
  end if;
  if coalesce((t ->> 'guard')::boolean, false) then dmg := greatest(1, round(dmg * 0.5))::int; end if;
  if public.pvp_fn(t, 'shield') > 0 then
    soak := least(public.pvp_fn(t, 'shield'), dmg)::int;
    dmg := dmg - soak;
  end if;
  dmg := least(dmg, public.pvp_fn(t, 'hp')::int);
  p := public.pvp_put(p, ti, jsonb_build_object('hp', public.pvp_fn(t, 'hp') - dmg, 'shield', public.pvp_fn(t, 'shield') - soak,
                                               'taken', public.pvp_fn(t, 'taken') + dmg));
  p := public.pvp_put(p, ai, jsonb_build_object('dealt', public.pvp_fn(a, 'dealt') + dmg,
                                               'hits', public.pvp_fn(a, 'hits') + case when p_pet then 0 else 1 end,
                                               'last', dmg));
  note := note || case when crit then ' (critical!)' else '' end
          || case when blk then ' (blocked: half)' else '' end
          || case when coalesce((t ->> 'guard')::boolean, false) then ' (defended: half)' else '' end
          || case when soak > 0 then format(' (shield soaks %s)', soak) else '' end
          || public.res_note(r);
  if dmg = 0 and soak > 0 then
    p := public.pvp_say(p, a ->> 'side', format('%s %s, but the shield soaks all %s.', label, t ->> 'name', soak));
  else
    p := public.pvp_say(p, a ->> 'side', format('%s %s for %s%s%s.', label, t ->> 'name', dmg, public.dmg_word(dtype), note));
  end if;
  -- Lifesteal (never for pets).
  if not p_pet and dmg > 0 and public.pvp_fn(a, 'steal') > 0 then
    heal := least(public.pvp_fn(a, 'max') - public.pvp_fn(a, 'hp'),
                  floor(dmg * public.pvp_fn(a, 'steal')))::int;
    if heal > 0 then
      p := public.pvp_put(p, ai, jsonb_build_object('hp', public.pvp_fn(a, 'hp') + heal));
      p := public.pvp_say(p, a ->> 'side', format('%s drains %s HP.', a ->> 'name', heal));
    end if;
  end if;
  t := p.state -> 'f' -> ti;
  if public.pvp_fn(t, 'hp') <= 0 then
    p := public.pvp_put(p, ti, jsonb_build_object('out', 'ko', 'hp', 0));
    p := public.pvp_say(p, 'info', format('%s falls.', t ->> 'name'));
    return p;
  end if;
  -- Thorns: a physical blow from within arm's reach is answered. Never the killing blow.
  melee := case when duel then dist <= 1 else true end;
  if not p_pet and dtype = 'physical' and melee and public.pvp_fn(t, 'thorns') > 0 and dmg + soak > 0 then
    a := p.state -> 'f' -> ai;
    back := round(case when coalesce((t ->> 'crown')::boolean, false) then raw else dmg + soak end * public.pvp_fn(t, 'thorns')
                  * (1 - least(0.75, greatest(0, coalesce((a -> 'res' ->> 'physical')::numeric, 0)))))::int;
    back := greatest(0, least(back, public.pvp_fn(a, 'hp')::int - 1));
    if back > 0 then
      p := public.pvp_put(p, ai, jsonb_build_object('hp', public.pvp_fn(a, 'hp') - back, 'taken', public.pvp_fn(a, 'taken') + back));
      p := public.pvp_say(p, t ->> 'side', format('%s''s thorns tear %s for %s.', t ->> 'name', a ->> 'name', back));
    end if;
  end if;
  return p;
end $$;

-- Heal a fighter by a share of their max health. Returns the new row; the amount is in f.last_heal.
create or replace function public.pvp_heal(p public.pvp_fights, i int, pct numeric) returns public.pvp_fights
language plpgsql immutable as $$
declare f jsonb := p.state -> 'f' -> i; h int;
begin
  h := greatest(0, least(public.pvp_fn(f, 'max') - public.pvp_fn(f, 'hp'),
                         round(public.pvp_fn(f, 'max') * pct * public.pvp_heal_scale())))::int;
  return public.pvp_put(p, i, jsonb_build_object('hp', public.pvp_fn(f, 'hp') + h, 'last_heal', h));
end $$;

-- Buffs change the stat itself and remember what to take back, like in monster fights.
create or replace function public.pvp_buff(p public.pvp_fights, i int, k text, add numeric, turns int, nm text, p_remove boolean default false)
returns public.pvp_fights
language plpgsql immutable as $$
declare f jsonb := p.state -> 'f' -> i; old jsonb; t text; res jsonb; sgn numeric := 1;
begin
  if not p_remove then
    select x into old from jsonb_array_elements(f -> 'buffs') x where x ->> 'k' = k limit 1;
    if old is not null then
      p := public.pvp_buff(p, i, k, (old ->> 'add')::numeric, 0, old ->> 'name', true);
      f := p.state -> 'f' -> i;
    end if;
    if k = 'atk' then add := round(public.pvp_fn(f, 'atk') * add, 2); end if;
  else
    sgn := -1;
  end if;
  if k = 'atk' then
    f := f || jsonb_build_object('atk', public.pvp_fn(f, 'atk') + sgn * add);
  elsif k = 'crit' then
    f := f || jsonb_build_object('crit', public.pvp_fn(f, 'crit') + sgn * add);
  elsif k = 'ward' then
    res := f -> 'res';
    for t in select jsonb_object_keys(res) loop
      res := res || jsonb_build_object(t, coalesce((res ->> t)::numeric, 0) + sgn * add);
    end loop;
    f := f || jsonb_build_object('res', res);
  end if;
  if p_remove then
    f := f || jsonb_build_object('buffs', coalesce((select jsonb_agg(x) from jsonb_array_elements(f -> 'buffs') x where x ->> 'k' <> k), '[]'::jsonb));
  else
    f := f || jsonb_build_object('buffs', (f -> 'buffs') || jsonb_build_object('k', k, 'add', add, 't', turns, 'name', nm));
  end if;
  p.state := jsonb_set(p.state, array['f', i::text], f);
  return p;
end $$;

create or replace function public.pvp_buff_text(k text, add numeric) returns text language sql immutable as $$
  select case k when 'atk' then format('+%s%% attack', round(add * 100))
                when 'crit' then format('+%s%% critical hit chance', round(add * 100))
                else format('+%s%% to every resistance', round(add * 100)) end
$$;

-- ---------------------------------------------------------------------------
-- Who is still standing; ending the fight.
-- ---------------------------------------------------------------------------
create or replace function public.pvp_standing(p public.pvp_fights, p_side text) returns int language sql immutable as $$
  select count(*)::int from jsonb_array_elements(p.state -> 'f') f where f ->> 'side' = p_side and f ->> 'out' is null
$$;

create or replace function public.pvp_finish(p public.pvp_fights, win text) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare a uuid[] := p.side_a; b uuid[] := p.side_b; winners uuid[]; losers uuid[]; pot bigint; share bigint;
  ra int; rb int; ea numeric; d int; n int; ids uuid[];
begin
  ids := a || b;
  p.status := 'done'; p.winner := win; p.ended_at := now(); p.turn_ends_at := null;
  p.rounds := least(coalesce((p.state ->> 'round')::int, 1), public.pvp_live_rounds());
  pot := p.stake::bigint * cardinality(ids);
  if win = 'draw' then
    if p.stake > 0 then update public.characters set gold = gold + p.stake where id = any(ids); end if;
    p := public.pvp_say(p, 'info', 'Neither side yields. A draw.');
  else
    winners := case win when 'a' then a else b end;
    losers := case win when 'a' then b else a end;
    update public.characters set pvp_wins = pvp_wins + 1 where id = any(winners);
    update public.characters set pvp_losses = pvp_losses + 1 where id = any(losers);
    if pot > 0 then
      share := pot / cardinality(winners);
      update public.characters set gold = least(2000000000, gold::bigint + share)::int where id = any(winners);
    end if;
    p := public.pvp_say(p, 'info', format('%s win%s!%s', public.pvp_names(winners),
      case when cardinality(winners) = 1 then 's' else '' end,
      case when pot > 0 then format(' The pot of %s gold is theirs.', pot) else '' end));
  end if;
  -- Duel rating: 1v1 only. Fighting the same hero again and again moves it less and less.
  if cardinality(a) = 1 and cardinality(b) = 1 then
    select pvp_rating into ra from public.characters where id = a[1];
    select pvp_rating into rb from public.characters where id = b[1];
    select count(*) into n from public.pvp_fights o
     where o.live and o.status = 'done' and o.id <> p.id and o.ended_at > now() - interval '24 hours'
       and cardinality(o.side_a) = 1 and cardinality(o.side_b) = 1
       and ((o.side_a[1] = a[1] and o.side_b[1] = b[1]) or (o.side_a[1] = b[1] and o.side_b[1] = a[1]));
    ea := 1 / (1 + power(10, (rb - ra) / 400.0));
    d := round(32 * (case win when 'a' then 1 when 'b' then 0 else 0.5 end - ea) / (1 + n))::int;
    update public.characters set pvp_rating = greatest(0, pvp_rating + d) where id = a[1];
    update public.characters set pvp_rating = greatest(0, pvp_rating - d) where id = b[1];
    p.state := p.state || jsonb_build_object('rating', jsonb_build_object('a', d, 'b', -d, 'a_now', greatest(0, ra + d), 'b_now', greatest(0, rb - d)));
    if d <> 0 then
      p := public.pvp_say(p, 'info', format('Duel rating: %s %s%s (%s), %s %s%s (%s).',
        public.pvp_names(a), case when d >= 0 then '+' else '' end, d, greatest(0, ra + d),
        public.pvp_names(b), case when -d >= 0 then '+' else '' end, -d, greatest(0, rb - d)));
    end if;
  end if;
  p.result := (select jsonb_agg(jsonb_build_object('name', f ->> 'name', 'side', f ->> 'side', 'hp', f -> 'hp', 'max', f -> 'max',
                                                   'dealt', f -> 'dealt', 'out', f -> 'out'))
                 from jsonb_array_elements(p.state -> 'f') f);
  update public.characters set action = null, action_zone = null, action_ends_at = null
   where id = any(ids) and action = 'pvp';
  insert into public.adventure_log (character_id, kind, body)
    select u, 'info', format('PvP: %s vs %s. %s', public.pvp_names(a), public.pvp_names(b),
      case when win = 'draw' then 'A draw.'
           when (win = 'a' and u = any(a)) or (win = 'b' and u = any(b)) then 'You won!' else 'You lost.' end)
      from unnest(ids) u;
  if win <> 'draw' and (p.kind <> '1v1' or p.stake >= 1000) then
    perform public.system_chat(format('%s defeated %s in a fight%s.',
      public.pvp_names(case win when 'b' then b else a end), public.pvp_names(case win when 'b' then a else b end),
      case when p.stake > 0 then format(' for %s gold', pot) else '' end));
  end if;
  return p;
end $$;

-- Ends the fight if one side has nobody standing. Returns the row (status tells).
create or replace function public.pvp_check_end(p public.pvp_fights) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare na int; nb int;
begin
  if p.status <> 'active' then return p; end if;
  na := public.pvp_standing(p, 'a'); nb := public.pvp_standing(p, 'b');
  if na > 0 and nb > 0 then return p; end if;
  return public.pvp_finish(p, case when na = 0 and nb = 0 then 'draw' when nb = 0 then 'a' else 'b' end);
end $$;

-- Time is up: the side with the larger share of its health left wins.
create or replace function public.pvp_time_up(p public.pvp_fights) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare sa numeric; sb numeric;
begin
  select coalesce(avg(public.pvp_fn(f, 'hp') / greatest(1, public.pvp_fn(f, 'max'))) filter (where f ->> 'side' = 'a'), 0),
         coalesce(avg(public.pvp_fn(f, 'hp') / greatest(1, public.pvp_fn(f, 'max'))) filter (where f ->> 'side' = 'b'), 0)
    into sa, sb from jsonb_array_elements(p.state -> 'f') f;
  p := public.pvp_say(p, 'info', format('The sand has run out after %s rounds. The side in better shape takes it.', public.pvp_live_rounds()));
  return public.pvp_finish(p, case when sa > sb + 0.001 then 'a' when sb > sa + 0.001 then 'b' else 'draw' end);
end $$;

-- ---------------------------------------------------------------------------
-- Turn flow
-- ---------------------------------------------------------------------------
-- Opens the turn of the fighter at state.pos (skipping the fallen and the stunned).
create or replace function public.pvp_begin(p public.pvp_fights, p_at timestamptz) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare i int; f jsonb; n int := jsonb_array_length(p.state -> 'order'); pos int; rnd int; x jsonb; keep jsonb; d int; g int;
  sw int; cds jsonb;
begin
  for guard_i in 1 .. 4 * n + 4 loop
    exit when p.status <> 'active';
    pos := (p.state ->> 'pos')::int; rnd := (p.state ->> 'round')::int;
    if pos >= n then
      pos := 0; rnd := rnd + 1;
      if rnd > public.pvp_live_rounds() then return public.pvp_time_up(p); end if;
      p.state := p.state || jsonb_build_object('pos', 0, 'round', rnd);
    end if;
    i := (p.state -> 'order' ->> pos)::int;
    f := p.state -> 'f' -> i;
    if f ->> 'out' is not null then
      p.state := p.state || jsonb_build_object('pos', pos + 1);
      continue;
    end if;
    -- Your guard lasts until your next turn begins.
    cds := coalesce((select jsonb_object_agg(key, greatest(0, value::int - 1)) from jsonb_each_text(f -> 'cds')), '{}'::jsonb);
    p := public.pvp_put(p, i, jsonb_build_object('guard', false, 'cds', cds));
    -- Buffs count down in your own turns.
    for x in select * from jsonb_array_elements(f -> 'buffs') loop
      if (x ->> 't')::int <= 0 then
        p := public.pvp_buff(p, i, x ->> 'k', (x ->> 'add')::numeric, 0, x ->> 'name', true);
        p := public.pvp_say(p, 'info', format('%s''s %s wears off.', f ->> 'name', x ->> 'name'));
      end if;
    end loop;
    f := p.state -> 'f' -> i;
    p := public.pvp_put(p, i, jsonb_build_object('buffs', coalesce((select jsonb_agg(b || jsonb_build_object('t', (b ->> 't')::int - 1))
                                                                     from jsonb_array_elements(f -> 'buffs') b), '[]'::jsonb)));
    -- Mana and health trickle back from the second round on.
    if rnd > 1 then
      g := greatest(1, round(public.pvp_fn(f, 'mmax') * coalesce(nullif(public.pvp_fn(f, 'mregen'), 0), 0.05)))::int;
      p := public.pvp_put(p, i, jsonb_build_object('mana', least(public.pvp_fn(f, 'mmax'), public.pvp_fn(f, 'mana') + g)));
      if public.pvp_fn(f, 'regen') > 0 and public.pvp_fn(f, 'hp') < public.pvp_fn(f, 'max') then
        p := public.pvp_put(p, i, jsonb_build_object('hp', least(public.pvp_fn(f, 'max'),
               public.pvp_fn(f, 'hp') + greatest(1, round(public.pvp_fn(f, 'max') * public.pvp_fn(f, 'regen') * public.pvp_heal_scale())))));
      end if;
    end if;
    -- Afflictions bite.
    f := p.state -> 'f' -> i;
    keep := '[]'::jsonb;
    for x in select * from jsonb_array_elements(f -> 'dots') loop
      exit when public.pvp_fn(p.state -> 'f' -> i, 'hp') <= 0;
      d := least((x ->> 'd')::int, public.pvp_fn(p.state -> 'f' -> i, 'hp')::int);
      p := public.pvp_put(p, i, jsonb_build_object('hp', public.pvp_fn(p.state -> 'f' -> i, 'hp') - d,
                                                  'taken', public.pvp_fn(p.state -> 'f' -> i, 'taken') + d));
      p := public.pvp_say(p, x ->> 'side', format('%s takes %s%s from %s.', f ->> 'name', d, public.dmg_word(x ->> 'ty'), x ->> 'name'));
      if (x ->> 't')::int > 1 then keep := keep || jsonb_build_array(x || jsonb_build_object('t', (x ->> 't')::int - 1)); end if;
    end loop;
    p := public.pvp_put(p, i, jsonb_build_object('dots', keep));
    if public.pvp_fn(p.state -> 'f' -> i, 'hp') <= 0 then
      p := public.pvp_put(p, i, jsonb_build_object('out', 'ko', 'hp', 0));
      p := public.pvp_say(p, 'info', format('%s falls.', f ->> 'name'));
      p := public.pvp_check_end(p);
      if p.status = 'active' then p.state := p.state || jsonb_build_object('pos', pos + 1); end if;
      continue;
    end if;
    f := p.state -> 'f' -> i;
    if public.pvp_fn(f, 'stun') > 0 then
      p := public.pvp_put(p, i, jsonb_build_object('stun', 0, 'steady', 2));
      p := public.pvp_say(p, 'info', format('%s is stunned and loses the turn.', f ->> 'name'));
      p := public.pvp_turn_over(p, i);
      p.state := p.state || jsonb_build_object('pos', pos + 1);
      continue;
    end if;
    sw := least(4, greatest(1, floor(public.pvp_fn(f, 'meter') + public.pvp_fn(f, 'speed'))::int));
    p := public.pvp_put(p, i, jsonb_build_object('swings', sw, 'swings_total', sw,
           'meter', greatest(0, public.pvp_fn(f, 'meter') + public.pvp_fn(f, 'speed') - sw)));
    p.state := p.state || jsonb_build_object('actor', i);
    p.turn_ends_at := greatest(p_at, now() - interval '1 hour') + make_interval(secs => public.pvp_turn_secs());
    return p;
  end loop;
  return p;
end $$;

-- What happens as a fighter's turn closes: companions strike, weakness and steadiness count down.
create or replace function public.pvp_turn_over(p public.pvp_fights, i int) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare f jsonb := p.state -> 'f' -> i; x jsonb; kept jsonb := '[]'::jsonb; ti int; w jsonb;
begin
  if f ->> 'out' is null and public.pvp_fn(f, 'stun') = 0 then
    for x in select * from jsonb_array_elements(f -> 'pets') loop
      if p.status = 'active' and coalesce((x ->> 'power')::numeric, 0) > 0 then
        ti := public.pvp_target(p, i, -1);
        if ti is not null then
          p := public.pvp_hit(p, i, ti, (x ->> 'power')::numeric, false,
                 format('%s''s %s %s', f ->> 'name', x ->> 'name', coalesce(x ->> 'verb', 'strikes')),
                 coalesce(x ->> 'dtype', 'physical'), true);
          p := public.pvp_check_end(p);
        end if;
      end if;
      if x ? 'turns' then
        x := x || jsonb_build_object('turns', (x ->> 'turns')::int - 1);
        if (x ->> 'turns')::int <= 0 then
          if p.status = 'active' then p := public.pvp_say(p, 'info', format('%s''s %s fade away.', f ->> 'name', x ->> 'name')); end if;
          continue;
        end if;
      end if;
      kept := kept || jsonb_build_array(x);
    end loop;
    p := public.pvp_put(p, i, jsonb_build_object('pets', kept));
  end if;
  f := p.state -> 'f' -> i;
  w := f -> 'weak';
  if jsonb_typeof(w) = 'object' then
    if (w ->> 't')::int <= 1 then
      p := public.pvp_put(p, i, jsonb_build_object('weak', null));
      if f ->> 'out' is null and p.status = 'active' then p := public.pvp_say(p, 'info', format('%s''s strength returns.', f ->> 'name')); end if;
    else
      p := public.pvp_put(p, i, jsonb_build_object('weak', w || jsonb_build_object('t', (w ->> 't')::int - 1)));
    end if;
  end if;
  if public.pvp_fn(f, 'steady') > 0 and public.pvp_fn(f, 'stun') = 0 then
    p := public.pvp_put(p, i, jsonb_build_object('steady', public.pvp_fn(f, 'steady') - 1));
  end if;
  return public.pvp_put(p, i, jsonb_build_object('swings', 0));
end $$;

-- Closes the actor's turn and opens the next one.
create or replace function public.pvp_pass(p public.pvp_fights, p_at timestamptz) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare i int := (p.state ->> 'actor')::int;
begin
  if p.status <> 'active' then return p; end if;
  p := public.pvp_turn_over(p, i);
  p := public.pvp_check_end(p);
  if p.status <> 'active' then return p; end if;
  p.state := p.state || jsonb_build_object('pos', (p.state ->> 'pos')::int + 1);
  return public.pvp_begin(p, p_at);
end $$;

-- ---------------------------------------------------------------------------
-- Skills and belt items
-- ---------------------------------------------------------------------------
create or replace function public.pvp_skills(cid uuid) returns setof public.skills
language sql stable security definer set search_path = public as $$
  select s.* from public.character_skills cs
    join public.skills s on s.id = cs.skill_id
    join public.characters c on c.id = cs.character_id
   where cs.character_id = cid and cs.equipped and public.skill_open(c, s) and s.min_level <= c.level
   order by s.scope = 'universal', s.min_level, s.sort
$$;

create or replace function public.pvp_skill_reach(p public.pvp_fights, f jsonb, p_kind text) returns boolean
language sql immutable as $$
  select case when not public.pvp_is_duel(p) or p_kind = 'support' then true
              when p_kind = 'magic' then (p.state ->> 'dist')::int <= 6
              else (p.state ->> 'dist')::int <= public.pvp_fn(f, 'reach') end
$$;

create or replace function public.pvp_use_skill(p public.pvp_fights, ai int, ti int, sk public.skills) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare a jsonb := p.state -> 'f' -> ai; t jsonb; pw numeric; m numeric; dt text := coalesce(sk.dmg_type, 'physical');
  before numeric; bits text[] := '{}'; tb text[] := '{}'; h int; got int; sh int; j int; al jsonb; d int; r numeric; pet jsonb; side text := a ->> 'side';
  hp_mult numeric := 1 + public.pvp_fn(a, 'healpow');
begin
  if public.pvp_fn(a, 'mana') < sk.mana then
    raise exception '% needs % mana (you have %)', sk.name, sk.mana, public.pvp_fn(a, 'mana')::int;
  end if;
  p := public.pvp_put(p, ai, jsonb_build_object('mana', public.pvp_fn(a, 'mana') - sk.mana,
                                               'cds', (a -> 'cds') || jsonb_build_object(sk.id, sk.cooldown),
                                               'swings', public.pvp_fn(a, 'swings') - 1));
  pw := case when sk.kind = 'magic' then coalesce(nullif(public.pvp_fn(a, 'magic'), 0), 1) else 1 end;
  m := sk.mult;
  t := p.state -> 'f' -> ti;
  if sk.exec_below > 0 and ti is not null and public.pvp_fn(t, 'hp') < public.pvp_fn(t, 'max') * sk.exec_below then m := sk.exec_mult; end if;
  before := public.pvp_fn(a, 'dealt');
  if m > 0 and ti is not null then
    for n in 1 .. greatest(1, sk.hits) loop
      exit when p.status <> 'active' or p.state -> 'f' -> ti ->> 'out' is not null;
      p := public.pvp_hit(p, ai, ti, m * pw, sk.crit,
             format('%s''s %s%s hits', a ->> 'name', sk.name, case when n = 1 then '' else format(' (%s)', n) end), dt);
    end loop;
  else
    p := public.pvp_say(p, side, format('%s uses %s.', a ->> 'name', sk.name));
  end if;
  a := p.state -> 'f' -> ai;
  if sk.drain_pct > 0 then
    h := least(public.pvp_fn(a, 'max') - public.pvp_fn(a, 'hp'), round((public.pvp_fn(a, 'dealt') - before) * sk.drain_pct))::int;
    if h > 0 then
      p := public.pvp_put(p, ai, jsonb_build_object('hp', public.pvp_fn(a, 'hp') + h));
      bits := bits || format('drains %s HP', h);
    end if;
  end if;
  -- Healing, shields, mana and buffs: yourself, and your whole side for party skills.
  for j in select (e.ord - 1)::int from jsonb_array_elements(p.state -> 'f') with ordinality e(f, ord)
            where e.f ->> 'out' is null and e.f ->> 'side' = side and (e.ord - 1 = ai or sk.party)
            order by (e.ord - 1 = ai) desc loop
    al := p.state -> 'f' -> j;
    if sk.heal_pct > 0 then
      p := public.pvp_heal(p, j, sk.heal_pct * hp_mult);
      h := public.pvp_fn(p.state -> 'f' -> j, 'last_heal')::int;
      if j = ai then bits := bits || format('recovers %s HP', h);
      elsif h > 0 then bits := bits || format('%s recovers %s HP', al ->> 'name', h); end if;
    end if;
    if sk.shield_pct > 0 then
      sh := round(public.pvp_fn(al, 'max') * sk.shield_pct * hp_mult * public.pvp_heal_scale())::int;
      p := public.pvp_put(p, j, jsonb_build_object('shield', least(1000000000, public.pvp_fn(p.state -> 'f' -> j, 'shield') + sh)));
      bits := bits || case when j = ai then format('raises a shield of %s', sh) else format('shields %s for %s', al ->> 'name', sh) end;
    end if;
    if sk.mana_pct > 0 then
      got := least(public.pvp_fn(al, 'mmax') - public.pvp_fn(p.state -> 'f' -> j, 'mana'), round(public.pvp_fn(al, 'mmax') * sk.mana_pct))::int;
      if got > 0 then
        p := public.pvp_put(p, j, jsonb_build_object('mana', public.pvp_fn(p.state -> 'f' -> j, 'mana') + got));
        if j = ai then bits := bits || format('recovers %s mana', got); end if;
      end if;
    end if;
    if sk.buff_k is not null and sk.buff_turns > 0 then
      p := public.pvp_buff(p, j, sk.buff_k, sk.buff_add, sk.buff_turns, sk.name);
      if j = ai then bits := bits || format('gains %s for %s turns%s', public.pvp_buff_text(sk.buff_k, sk.buff_add), sk.buff_turns,
                                            case when sk.party and not public.pvp_is_duel(p) then ' (the whole side)' else '' end); end if;
    end if;
  end loop;
  -- What it does to the target, if the target still stands.
  t := p.state -> 'f' -> ti;
  if p.status = 'active' and ti is not null and t ->> 'out' is null then
    if sk.stun then
      if public.pvp_fn(t, 'steady') > 0 then
        tb := tb || format('%s has just shaken off a stun and cannot be stunned yet', t ->> 'name');
      elsif random() < public.pvp_fn(t, 'tenacity') then
        tb := tb || format('%s grits through the stun (tenacity)', t ->> 'name');
      else
        p := public.pvp_put(p, ti, jsonb_build_object('stun', 1));
        tb := tb || format('%s is stunned and will lose a turn', t ->> 'name');
      end if;
    end if;
    if sk.weak_turns > 0 then
      if coalesce((t -> 'weak' ->> 'p')::numeric, 0) <= sk.weak_pct then
        p := public.pvp_put(p, ti, jsonb_build_object('weak', jsonb_build_object('p', sk.weak_pct, 't', sk.weak_turns)));
      end if;
      tb := tb || format('%s hits %s%% weaker for %s turns', t ->> 'name', round(sk.weak_pct * 100), sk.weak_turns);
    end if;
    if sk.dot_turns > 0 and sk.summon is not null then
      pet := jsonb_build_object('id', 'summon_' || sk.id, 'name', sk.summon,
               'verb', case when sk.summon = 'Thorny Vines' then 'lash' else 'strikes' end,
               'power', round(sk.dot_pct * pw, 4), 'dtype', dt, 'turns', sk.dot_turns);
      a := p.state -> 'f' -> ai;
      p := public.pvp_put(p, ai, jsonb_build_object('pets',
             coalesce((select jsonb_agg(x) from jsonb_array_elements(a -> 'pets') x where x ->> 'id' <> 'summon_' || sk.id), '[]'::jsonb)
             || jsonb_build_array(pet)));
      tb := tb || format('%s rise to fight for %s for %s turns', sk.summon, a ->> 'name', sk.dot_turns);
    elsif sk.dot_turns > 0 then
      r := least(0.75, greatest(-1, coalesce((t -> 'res' ->> dt)::numeric, 0)));
      d := greatest(1, round(least(1e9, public.pvp_fn(a, 'atk') * sk.dot_pct * pw * public.pvp_dmg_scale(public.pvp_fn(a, 'level')) * (1 - r))))::int;
      p := public.pvp_put(p, ti, jsonb_build_object('dots',
             coalesce((select jsonb_agg(x) from jsonb_array_elements(t -> 'dots') x where x ->> 'id' <> sk.id), '[]'::jsonb)
             || jsonb_build_array(jsonb_build_object('id', sk.id, 'name', sk.name, 'd', d, 't', sk.dot_turns, 'ty', dt, 'side', side))));
      tb := tb || format('%s takes %s%s every turn for %s turns', t ->> 'name', d, public.dmg_word(dt), sk.dot_turns);
    end if;
  end if;
  if sk.guard then
    p := public.pvp_put(p, ai, jsonb_build_object('guard', true, 'swings', 0));
    bits := bits || 'defends'::text;
  end if;
  if array_length(bits, 1) > 0 then
    p := public.pvp_say(p, side, format('%s %s.', a ->> 'name', array_to_string(bits, ', ')));
  end if;
  if array_length(tb, 1) > 0 then
    p := public.pvp_say(p, side, initcap(left(array_to_string(tb, '. '), 1)) || substr(array_to_string(tb, '. '), 2) || '.');
  end if;
  return p;
end $$;

create or replace function public.pvp_use_item(p public.pvp_fights, ai int, ti int, p_id text) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare a jsonb := p.state -> 'f' -> ai; k public.consumables; q int; pool text; used int; parts text[] := '{}'; g int;
begin
  select * into k from public.consumables where id = p_id;
  if k.id is null then raise exception 'You have nothing like that'; end if;
  select qty into q from public.character_consumables where character_id = (a ->> 'id')::uuid and consumable_id = k.id for update;
  if coalesce(q, 0) < 1 then raise exception 'You have no % left', k.name; end if;
  pool := public.consumable_pool(k.category);
  used := coalesce((a -> 'used' ->> pool)::int, 0);
  if used >= public.pvp_fn(a, 'uses') then
    raise exception 'Your belt allows % % item% per fight, and you have used them', public.pvp_fn(a, 'uses')::int,
      case pool when 'heal' then 'healing' when 'mana' then 'mana' else 'other' end, case when public.pvp_fn(a, 'uses') = 1 then '' else 's' end;
  end if;
  update public.character_consumables set qty = qty - 1 where character_id = (a ->> 'id')::uuid and consumable_id = k.id;
  p := public.pvp_put(p, ai, jsonb_build_object('used', (a -> 'used') || jsonb_build_object(pool, used + 1), 'swings', 0));
  if k.heal_pct > 0 then
    p := public.pvp_heal(p, ai, k.heal_pct);
    parts := parts || format('+%s HP', public.pvp_fn(p.state -> 'f' -> ai, 'last_heal')::int);
  end if;
  if k.mana_pct > 0 and public.pvp_fn(a, 'mmax') > 0 then
    g := greatest(0, least(public.pvp_fn(a, 'mmax') - public.pvp_fn(a, 'mana'), round(public.pvp_fn(a, 'mmax') * k.mana_pct)))::int;
    p := public.pvp_put(p, ai, jsonb_build_object('mana', public.pvp_fn(a, 'mana') + g));
    parts := parts || format('+%s mana', g);
  end if;
  if k.atk_pct > 0 then
    p := public.pvp_buff(p, ai, 'atk', k.atk_pct, k.buff_turns, k.name);
    parts := parts || format('%s for %s turns', public.pvp_buff_text('atk', k.atk_pct), k.buff_turns);
  end if;
  if k.ward_pct > 0 then
    p := public.pvp_buff(p, ai, 'ward', k.ward_pct, k.buff_turns, k.name);
    parts := parts || format('%s for %s turns', public.pvp_buff_text('ward', k.ward_pct), k.buff_turns);
  end if;
  if k.crit_pct > 0 then
    p := public.pvp_buff(p, ai, 'crit', k.crit_pct, k.buff_turns, k.name);
    parts := parts || format('%s for %s turns', public.pvp_buff_text('crit', k.crit_pct), k.buff_turns);
  end if;
  p := public.pvp_say(p, a ->> 'side', format('%s %s a %s%s.', a ->> 'name',
         case when k.bomb_mult > 0 then 'throws' when k.category = 'medical' then 'uses' when k.category = 'other' then 'uses' else 'drinks' end,
         k.name, case when array_length(parts, 1) > 0 then ' (' || array_to_string(parts, ', ') || ')' else '' end));
  if k.bomb_mult > 0 and ti is not null then
    p := public.pvp_hit(p, ai, ti, k.bomb_mult, false, format('%s''s %s bursts on', a ->> 'name', k.name), coalesce(k.bomb_type, 'fire'));
  end if;
  return p;
end $$;

-- ---------------------------------------------------------------------------
-- One action of the fighter whose turn it is. Does not pass the turn by itself.
-- ---------------------------------------------------------------------------
create or replace function public.pvp_do(p public.pvp_fights, ai int, act text, p_target int) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare a jsonb := p.state -> 'f' -> ai; duel boolean := public.pvp_is_duel(p); dist int := coalesce((p.state ->> 'dist')::int, 0);
  ti int := public.pvp_target(p, ai, coalesce(p_target, -1)); sk public.skills; rnd int := (p.state ->> 'round')::int;
  nd int; g int; label text; side text := a ->> 'side'; nm text := a ->> 'name';
begin
  if act = 'defend' then act := 'guard'; end if;
  if act = 'attack' and duel and dist > public.pvp_fn(a, 'reach') then act := 'advance'; end if;

  if act = 'attack' and coalesce((a ->> 'noatk')::boolean, false) then
    g := least(public.pvp_fn(a, 'mmax') - public.pvp_fn(a, 'mana'), greatest(1, round(public.pvp_fn(a, 'mmax') * 0.12)))::int;
    p := public.pvp_put(p, ai, jsonb_build_object('mana', public.pvp_fn(a, 'mana') + greatest(0, g), 'swings', 0));
    p := public.pvp_say(p, side, format('%s gathers power (+%s mana).', nm, greatest(0, g)));
  elsif act = 'attack' then
    if ti is null then raise exception 'Nobody to strike'; end if;
    label := format(case when a ->> 'grip' = 'bow' then '%s looses an arrow at'
                         when a ->> 'atype' = 'arcane' then '%s''s arcane bolt strikes'
                         when coalesce((a ->> 'unarmed')::boolean, false) then '%s''s fists strike'
                         else '%s strikes' end, nm);
    p := public.pvp_hit(p, ai, ti, 1, false, label, a ->> 'atype');
    if p.state -> 'f' -> ti ->> 'out' is null and public.pvp_fn(p.state -> 'f' -> ti, 'stun') = 0
       and public.pvp_fn(p.state -> 'f' -> ti, 'steady') = 0
       and random() < public.pvp_fn(a, 'stunc') * (1 - public.pvp_fn(p.state -> 'f' -> ti, 'tenacity')) then
      p := public.pvp_put(p, ti, jsonb_build_object('stun', 1));
      p := public.pvp_say(p, side, format('The blow stuns %s: a turn lost.', p.state -> 'f' -> ti ->> 'name'));
    end if;
    if p.state -> 'f' -> ti ->> 'out' is null and random() < public.pvp_fn(a, 'dbl') then
      p := public.pvp_hit(p, ai, ti, 1, false, format('Double strike! %s hits', nm), a ->> 'atype');
    end if;
    p := public.pvp_put(p, ai, jsonb_build_object('swings', public.pvp_fn(p.state -> 'f' -> ai, 'swings') - 1));
  elsif act = 'advance' then
    if not duel then raise exception 'In a group fight everyone is already in reach'; end if;
    if dist <= 1 then raise exception 'You cannot get any closer'; end if;
    nd := greatest(1, dist - public.pvp_fn(a, 'move')::int - case when coalesce((a ->> 'charged')::boolean, false) then 0 else 1 end);
    p.state := p.state || jsonb_build_object('dist', nd);
    p := public.pvp_put(p, ai, jsonb_build_object('charged', true, 'swings', 0));
    p := public.pvp_say(p, side, format('%s %s (%s %s apart).', nm,
           case when coalesce((a ->> 'charged')::boolean, false) then 'closes in' else 'charges' end, nd, case when nd = 1 then 'step' else 'steps' end));
  elsif act = 'retreat' then
    if not duel then raise exception 'In a group fight the lines hold'; end if;
    if dist >= 8 then raise exception 'You cannot fall back any further'; end if;
    if rnd < public.pvp_fn(a, 'fb') then
      raise exception 'You gave ground a moment ago. You can fall back again in % round%', (public.pvp_fn(a, 'fb') - rnd)::int,
        case when public.pvp_fn(a, 'fb') - rnd = 1 then '' else 's' end;
    end if;
    nd := least(8, dist + public.pvp_fn(a, 'move')::int);
    p.state := p.state || jsonb_build_object('dist', nd);
    p := public.pvp_put(p, ai, jsonb_build_object('fb', rnd + 4, 'swings', 0));
    p := public.pvp_say(p, side, format('%s falls back (%s steps apart).', nm, nd));
    if public.pvp_fn(a, 'parting') > 0 and not coalesce((a ->> 'noatk')::boolean, false) and nd <= public.pvp_fn(a, 'reach') and ti is not null then
      p := public.pvp_hit(p, ai, ti, public.pvp_fn(a, 'parting'), false, format('%s''s parting shot strikes', nm), a ->> 'atype');
    end if;
  elsif act = 'guard' then
    p := public.pvp_put(p, ai, jsonb_build_object('guard', true, 'swings', 0));
    p := public.pvp_say(p, side, format('%s defends.', nm));
  elsif act = 'skip' then
    p := public.pvp_put(p, ai, jsonb_build_object('swings', 0));
    p := public.pvp_say(p, side, format('%s waits.', nm));
  elsif act like 'skill:%' then
    select * into sk from public.pvp_skills((a ->> 'id')::uuid) s where s.id = substr(act, 7);
    if sk.id is null then raise exception 'That skill is not equipped'; end if;
    if coalesce((a -> 'cds' ->> sk.id)::int, 0) > 0 then raise exception '% is ready in % turns', sk.name, (a -> 'cds' ->> sk.id)::int; end if;
    if not public.pvp_skill_reach(p, a, sk.kind) then raise exception '% is out of reach. Advance first', sk.name; end if;
    p := public.pvp_use_skill(p, ai, ti, sk);
  elsif act like 'use:%' then
    p := public.pvp_use_item(p, ai, ti, substr(act, 5));
  elsif act = 'yield' then
    p := public.pvp_put(p, ai, jsonb_build_object('out', 'yield', 'swings', 0));
    p := public.pvp_say(p, 'info', format('%s yields.', nm));
  else
    raise exception 'Unknown action';
  end if;
  return public.pvp_check_end(p);
end $$;

-- A missed turn: the hero fights on instinct. The third in a row is a forfeit.
create or replace function public.pvp_timeout(p public.pvp_fights) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare i int := (p.state ->> 'actor')::int; f jsonb := p.state -> 'f' -> i; at0 timestamptz := p.turn_ends_at; afk int;
begin
  afk := public.pvp_fn(f, 'afk')::int + 1;
  p := public.pvp_put(p, i, jsonb_build_object('afk', afk));
  if afk >= 3 then
    p := public.pvp_say(p, 'info', format('%s has not answered for three turns.', f ->> 'name'));
    p := public.pvp_do(p, i, 'yield', null);
  else
    p := public.pvp_say(p, 'info', format('%s hesitates too long and fights on instinct.', f ->> 'name'));
    for n in 1 .. 4 loop
      exit when p.status <> 'active' or public.pvp_fn(p.state -> 'f' -> i, 'swings') <= 0 or p.state -> 'f' -> i ->> 'out' is not null;
      p := public.pvp_do(p, i, 'attack', null);
    end loop;
  end if;
  if p.status = 'active' then p := public.pvp_pass(p, at0); end if;
  return p;
end $$;

create or replace function public.pvp_save(p public.pvp_fights) returns void
language sql security definer set search_path = public as $$
  update public.pvp_fights set status = p.status, winner = p.winner, rounds = p.rounds, state = p.state, result = p.result,
         log = case when jsonb_array_length(p.log) > 400 then (select jsonb_agg(e order by o) from jsonb_array_elements(p.log) with ordinality x(e, o) where o > jsonb_array_length(p.log) - 400) else p.log end,
         turn_ends_at = p.turn_ends_at, ended_at = p.ended_at, seq = seq + 1
   where id = p.id
$$;

-- Settles every turn that has run out. Locks the row.
create or replace function public.pvp_settle(p_id bigint) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare p public.pvp_fights; changed boolean := false;
begin
  select * into p from public.pvp_fights where id = p_id for update;
  if p.id is null or not p.live then return p; end if;
  for n in 1 .. 200 loop
    exit when p.status <> 'active' or p.turn_ends_at is null or p.turn_ends_at > now();
    p := public.pvp_timeout(p);
    changed := true;
  end loop;
  if changed then perform public.pvp_save(p); end if;
  return p;
end $$;

create or replace function public.pvp_settle_all() returns void
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  for r in select id from public.pvp_fights where status = 'active' and live and turn_ends_at <= now() loop
    perform public.pvp_settle(r.id);
  end loop;
  -- A hero marked as fighting with no fight left (should not happen): set free.
  update public.characters c set action = null, action_zone = null
   where c.action = 'pvp' and not exists (select 1 from public.pvp_fights p where p.status = 'active' and c.id = any(p.side_a || p.side_b));
end $$;

-- ---------------------------------------------------------------------------
-- What a hero (or a bystander) sees of a live fight.
-- ---------------------------------------------------------------------------
create or replace function public.pvp_live_json(p public.pvp_fights, cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me int; mine jsonb; f jsonb; sk jsonb := '[]'::jsonb; kit jsonb := '[]'::jsonb; n int := jsonb_array_length(p.log);
begin
  select (e.ord - 1)::int into me from jsonb_array_elements(p.state -> 'f') with ordinality e(f, ord) where e.f ->> 'id' = cid::text;
  if me is not null then
    f := p.state -> 'f' -> me;
    if p.status = 'active' then
      select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'cd', coalesce((f -> 'cds' ->> s.id)::int, 0),
               'reach', public.pvp_skill_reach(p, f, s.kind), 'mana_ok', public.pvp_fn(f, 'mana') >= s.mana)), '[]'::jsonb)
        into sk from public.pvp_skills(cid) s;
      select coalesce(jsonb_agg(x || jsonb_build_object('pool', public.consumable_pool(x ->> 'category'),
               'left', greatest(0, public.pvp_fn(f, 'uses') - coalesce((f -> 'used' ->> public.consumable_pool(x ->> 'category'))::int, 0)))), '[]'::jsonb)
        into kit from jsonb_array_elements(public.battle_kit(cid)) x;
    end if;
    mine := jsonb_build_object('i', me, 'skills', sk, 'kit', kit, 'fb', public.pvp_fn(f, 'fb'),
                               'move', public.pvp_fn(f, 'move'), 'noatk', f -> 'noatk', 'afk', f -> 'afk');
  end if;
  return jsonb_build_object('id', p.id, 'live', true, 'status', p.status, 'kind', p.kind, 'stake', p.stake, 'winner', p.winner,
    'round', (p.state ->> 'round')::int, 'max_rounds', public.pvp_live_rounds(), 'duel', public.pvp_is_duel(p),
    'dist', (p.state ->> 'dist')::int, 'actor', (p.state ->> 'actor')::int, 'turn_ends_at', p.turn_ends_at,
    'turn_secs', public.pvp_turn_secs(), 'heal_scale', public.pvp_heal_scale(), 'now', now(), 'seq', p.seq, 'rating', p.state -> 'rating',
    'side_a', public.pvp_names(p.side_a), 'side_b', public.pvp_names(p.side_b),
    'fighters', (select jsonb_agg(jsonb_build_object('i', e.ord - 1, 'id', e.f -> 'id', 'name', e.f -> 'name', 'side', e.f -> 'side', 'class', e.f -> 'class',
        'level', e.f -> 'level', 'hp', e.f -> 'hp', 'max', e.f -> 'max', 'mana', e.f -> 'mana', 'mmax', e.f -> 'mmax',
        'shield', e.f -> 'shield', 'guard', e.f -> 'guard', 'stun', e.f -> 'stun', 'steady', e.f -> 'steady', 'weak', e.f -> 'weak',
        'dots', (select coalesce(jsonb_agg(jsonb_build_object('name', d -> 'name', 'd', d -> 'd', 't', d -> 't')), '[]'::jsonb) from jsonb_array_elements(e.f -> 'dots') d),
        'buffs', (select coalesce(jsonb_agg(jsonb_build_object('k', b -> 'k', 'name', b -> 'name', 't', b -> 't')), '[]'::jsonb) from jsonb_array_elements(e.f -> 'buffs') b),
        'pets', (select coalesce(jsonb_agg(jsonb_build_object('name', x -> 'name', 'turns', x -> 'turns')), '[]'::jsonb) from jsonb_array_elements(e.f -> 'pets') x where coalesce((x ->> 'power')::numeric, 0) > 0),
        'out', e.f -> 'out', 'swings', e.f -> 'swings', 'swings_total', e.f -> 'swings_total', 'reach', e.f -> 'reach',
        'dealt', e.f -> 'dealt', 'grip', e.f -> 'grip') order by e.ord)
      from jsonb_array_elements(p.state -> 'f') with ordinality e(f, ord)),
    'me', mine,
    'log', case when n > 120 then (select jsonb_agg(e order by o) from jsonb_array_elements(p.log) with ordinality x(e, o) where o > n - 120) else p.log end,
    'log_from', greatest(0, n - 120));
end $$;

-- The fight I am in (or, with an id, one I was in or can watch from where I stand).
create or replace function public.pvp_state(p_id bigint default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); p public.pvp_fights; fid bigint := p_id;
begin
  if c.id is null then return null; end if;
  if fid is null then
    select id into fid from public.pvp_fights where status = 'active' and live and c.id = any(side_a || side_b) order by id desc limit 1;
    if fid is null then return null; end if;
  end if;
  select * into p from public.pvp_fights where id = fid;
  if p.id is null or not p.live then return null; end if;
  if not (c.id = any(p.side_a || p.side_b)) and p.location is distinct from c.location then
    raise exception 'You can only watch fights where you stand';
  end if;
  if p.status = 'active' and p.turn_ends_at <= now() then p := public.pvp_settle(p.id); end if;
  return public.pvp_live_json(p, c.id);
end $$;

-- My move.
create or replace function public.pvp_act(p_id bigint, p_action text, p_target int default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); p public.pvp_fights; i int;
begin
  if c.id is null then raise exception 'No hero'; end if;
  p := public.pvp_settle(p_id);
  if p.id is null or not p.live or not (c.id = any(p.side_a || p.side_b)) then raise exception 'You are not in that fight'; end if;
  if p.status <> 'active' then return public.pvp_live_json(p, c.id); end if;
  select (e.ord - 1)::int into i from jsonb_array_elements(p.state -> 'f') with ordinality e(f, ord) where e.f ->> 'id' = c.id::text;
  if p.state -> 'f' -> i ->> 'out' is not null then raise exception 'You are out of this fight'; end if;
  if p_action = 'yield' and (p.state ->> 'actor')::int <> i then
    -- You may give up at any moment, not only on your turn.
    p := public.pvp_put(p, i, jsonb_build_object('out', 'yield', 'swings', 0));
    p := public.pvp_say(p, 'info', format('%s yields.', c.name));
    p := public.pvp_check_end(p);
    perform public.pvp_save(p);
    return public.pvp_live_json(p, c.id);
  end if;
  if (p.state ->> 'actor')::int <> i then raise exception 'It is not your turn'; end if;
  p := public.pvp_put(p, i, jsonb_build_object('afk', 0));
  p := public.pvp_do(p, i, p_action, p_target);
  if p.status = 'active' and (public.pvp_fn(p.state -> 'f' -> i, 'swings') <= 0 or p.state -> 'f' -> i ->> 'out' is not null) then
    p := public.pvp_pass(p, now());
  end if;
  perform public.pvp_save(p);
  return public.pvp_live_json(p, c.id);
end $$;

-- ---------------------------------------------------------------------------
-- Accepting a challenge now opens the live fight.
-- ---------------------------------------------------------------------------
create or replace function public.pvp_accept(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); p public.pvp_fights; a uuid[]; b uuid[]; f jsonb := '[]'::jsonb; u uuid;
  ord jsonb; duel boolean; d int := 0;
begin
  select * into p from public.pvp_fights where id = p_id for update;
  if p.id is null or p.target <> c.id then raise exception 'That challenge is not for you'; end if;
  if p.status <> 'pending' then raise exception 'That challenge is over'; end if;
  if p.created_at <= now() - public.pvp_ttl() then
    update public.pvp_fights set status = 'expired' where id = p.id;
    raise exception 'That challenge has expired';
  end if;
  -- Sides are taken again now: whoever of each party is still here and free fights.
  a := (select array_agg(x2 order by x2 = p.challenger desc) from unnest(p.side_a) x2 join public.characters o on o.id = x2
         where o.location = p.location and o.action is null);
  b := public.pvp_side(c.id);
  if a is null or not (p.challenger = any(a)) then
    update public.pvp_fights set status = 'cancelled', ended_at = now() where id = p.id;
    raise exception 'The challenger is no longer here';
  end if;
  if b is null or not (c.id = any(b)) then raise exception 'Finish what you are doing first'; end if;
  if exists (select 1 from public.characters where (id = any(a) or id = any(b)) and auto_monster is not null) then
    raise exception 'Someone in the fight is on Auto-Battle';
  end if;
  if p.stake > 0 and exists (select 1 from public.characters where (id = any(a) or id = any(b)) and gold < p.stake) then
    raise exception 'Someone in the fight no longer has % gold for the stake', p.stake;
  end if;
  if p.stake > 0 then
    update public.characters set gold = gold - p.stake where id = any(a) or id = any(b);
  end if;
  foreach u in array a loop f := f || jsonb_build_array(public.pvp_fighter_live(u, 'a')); end loop;
  foreach u in array b loop f := f || jsonb_build_array(public.pvp_fighter_live(u, 'b')); end loop;
  duel := jsonb_array_length(f) = 2;
  -- The quicker hero moves first, every round.
  select jsonb_agg(e.ord - 1 order by public.pvp_fn(e.f, 'speed') desc, random()) into ord
    from jsonb_array_elements(f) with ordinality e(f, ord);
  if duel then d := 3; end if;
  update public.characters set action = 'pvp', action_zone = p.location, action_ends_at = null, action_started_at = now()
   where id = any(a) or id = any(b);
  -- Old challenges of anyone in this fight are void.
  update public.pvp_fights set status = 'cancelled', ended_at = now()
   where status = 'pending' and id <> p.id and (challenger = any(a || b) or target = any(a || b));
  p.side_a := a; p.side_b := b; p.kind := public.pvp_kind(a, b);
  p.live := true; p.status := 'active'; p.started_at := now(); p.log := '[]'::jsonb;
  p.state := jsonb_build_object('f', f, 'order', ord, 'pos', 0, 'round', 1, 'dist', d, 'actor', null);
  p := public.pvp_say(p, 'info', format('%s face %s.%s', public.pvp_names(a), public.pvp_names(b),
         case when p.stake > 0 then format(' %s gold each is on the line.', p.stake) else '' end));
  p := public.pvp_say(p, 'info', format('%s is quicker and moves first.', f -> (ord ->> 0)::int ->> 'name'));
  p := public.pvp_begin(p, now());
  update public.pvp_fights set side_a = p.side_a, side_b = p.side_b, kind = p.kind, live = true, started_at = p.started_at where id = p.id;
  perform public.pvp_save(p);
  perform public.write_log(u2, 'info', format('The fight begins: %s vs %s.', public.pvp_names(a), public.pvp_names(b)))
     from unnest(a || b) u2;
  return public.pvp_live_json(p, c.id);
end $$;

-- pvp_json: mark live fights so the client knows what kind of log it holds.
create or replace function public.pvp_json(p public.pvp_fights) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', p.id, 'kind', p.kind, 'stake', p.stake, 'status', p.status, 'winner', p.winner,
    'rounds', p.rounds, 'created_at', p.created_at, 'ended_at', p.ended_at, 'live', p.live,
    'challenger', (select name from public.characters where id = p.challenger),
    'target', (select name from public.characters where id = p.target),
    'side_a', public.pvp_names(p.side_a), 'side_b', public.pvp_names(p.side_b),
    'log', case when p.live then '[]'::jsonb else p.log end, 'result', p.result,
    'expires_at', p.created_at + public.pvp_ttl())
$$;

-- Fights going on where I stand (to watch), and my own.
create or replace function public.pvp_here(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'side_a', public.pvp_names(p.side_a), 'side_b', public.pvp_names(p.side_b),
           'round', (p.state ->> 'round')::int, 'stake', p.stake, 'mine', cid = any(p.side_a || p.side_b)) order by p.id desc), '[]'::jsonb)
    from public.pvp_fights p, public.characters c
   where c.id = cid and p.status = 'active' and p.live and (p.location = c.location or cid = any(p.side_a || p.side_b))
$$;

do $$ begin
  if to_regproc('public.nearby_v0149') is null then
    alter function public.nearby() rename to nearby_v0149;
  end if;
end $$;
create or replace function public.nearby() returns jsonb
language plpgsql security definer set search_path = public as $$
declare r jsonb; cid uuid;
begin
  r := public.nearby_v0149();
  if r is null then return r; end if;
  cid := (select id from public.my_character());
  return r || jsonb_build_object('live', public.pvp_here(cid),
    'rating', (select pvp_rating from public.characters where id = cid));
end $$;

-- A light poll for the whole client: am I in a fight, and who is challenging me?
create or replace function public.pvp_poll() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'fight', (select id from public.pvp_fights where status = 'active' and live and c.id = any(side_a || side_b) order by id desc limit 1),
    'challenges', public.pvp_pending_json(c.id))
    from public.my_character() c where c.id is not null
$$;

-- The duel ladder: the best twenty who have fought at least one live duel.
create or replace function public.pvp_ladder() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'top', coalesce((select jsonb_agg(to_jsonb(t) order by t.rating desc, t.wins desc) from (
        select c.name, c.level, c.class, c.pvp_rating rating, c.pvp_wins wins, c.pvp_losses losses
          from public.characters c
         where exists (select 1 from public.pvp_fights p where p.live and p.status = 'done' and p.kind = '1v1' and c.id = any(p.side_a || p.side_b))
         order by c.pvp_rating desc, c.pvp_wins desc limit 20) t), '[]'::jsonb),
    'me', (select jsonb_build_object('rating', c.pvp_rating, 'wins', c.pvp_wins, 'losses', c.pvp_losses) from public.my_character() c))
$$;

-- State: the live fight I am in, so the client opens the ring after a reload.
do $$ begin
  if to_regproc('public.get_my_state_v0149') is null then
    alter function public.get_my_state() rename to get_my_state_v0149;
  end if;
end $$;
create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare s jsonb; cid uuid;
begin
  s := public.get_my_state_v0149()::jsonb;
  if s is null then return null; end if;
  cid := (s -> 'character' ->> 'id')::uuid;
  return (s || jsonb_build_object('pvp_id',
    (select id from public.pvp_fights where status = 'active' and live and cid = any(side_a || side_b) order by id desc limit 1),
    'pvp_rating', (select pvp_rating from public.characters where id = cid)))::json;
end $$;

-- Every sync settles the turns that ran out in my fight.
do $$ begin
  if to_regproc('public.sync_v0149') is null then
    alter function public.sync() rename to sync_v0149;
  end if;
end $$;
do $$
declare ret text := (select pg_get_function_result('public.sync_v0149()'::regprocedure));
begin
  execute format($f$
    create or replace function public.sync() returns %s
    language plpgsql security definer set search_path = public as $b$
    declare cid uuid := (select id from public.my_character()); fid bigint;
    begin
      if cid is not null then
        for fid in select id from public.pvp_fights where status = 'active' and live and cid = any(side_a || side_b) and turn_ends_at <= now() loop
          perform public.pvp_settle(fid);
        end loop;
        update public.characters c set action = null, action_zone = null
         where c.id = cid and c.action = 'pvp'
           and not exists (select 1 from public.pvp_fights p where p.status = 'active' and cid = any(p.side_a || p.side_b));
      end if;
      return public.sync_v0149();
    end $b$
  $f$, ret);
end $$;

-- pg_cron, where there is one, settles abandoned fights every minute.
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    if exists (select 1 from cron.job where jobname = 'tv-pvp-settle') then
      perform cron.unschedule('tv-pvp-settle');
    end if;
    perform cron.schedule('tv-pvp-settle', '* * * * *', 'select public.pvp_settle_all()');
  end if;
exception when others then
  raise notice 'pg_cron not usable (%); live fights settle on sync only', sqlerrm;
end $$;

-- Grants: only the entry points are callable.
revoke all on function
  public.pvp_fn(jsonb, text), public.pvp_put(public.pvp_fights, int, jsonb), public.pvp_say(public.pvp_fights, text, text),
  public.pvp_target(public.pvp_fights, int, int), public.pvp_is_duel(public.pvp_fights), public.pvp_fighter_live(uuid, text),
  public.pvp_hit(public.pvp_fights, int, int, numeric, boolean, text, text, boolean), public.pvp_heal(public.pvp_fights, int, numeric),
  public.pvp_buff(public.pvp_fights, int, text, numeric, int, text, boolean), public.pvp_standing(public.pvp_fights, text),
  public.pvp_finish(public.pvp_fights, text), public.pvp_check_end(public.pvp_fights), public.pvp_time_up(public.pvp_fights),
  public.pvp_begin(public.pvp_fights, timestamptz), public.pvp_turn_over(public.pvp_fights, int), public.pvp_pass(public.pvp_fights, timestamptz),
  public.pvp_skills(uuid), public.pvp_skill_reach(public.pvp_fights, jsonb, text), public.pvp_use_skill(public.pvp_fights, int, int, public.skills),
  public.pvp_use_item(public.pvp_fights, int, int, text), public.pvp_do(public.pvp_fights, int, text, int), public.pvp_timeout(public.pvp_fights),
  public.pvp_save(public.pvp_fights), public.pvp_settle(bigint), public.pvp_settle_all(), public.pvp_live_json(public.pvp_fights, uuid),
  public.pvp_here(uuid), public.nearby_v0149(), public.get_my_state_v0149(), public.sync_v0149()
  from public, anon, authenticated;
grant execute on function public.pvp_state(bigint), public.pvp_act(bigint, text, int), public.pvp_accept(bigint),
  public.pvp_ladder(), public.pvp_poll(), public.nearby() to authenticated;
grant execute on function public.get_my_state(), public.sync() to anon, authenticated;

select public.system_chat('Fights between heroes are now fought live, turn by turn. Challenge someone under "Here now" to try the new ring.')
 where not exists (select 1 from public.pvp_fights where live);
