-- v0.13.4: strike the world boss (the Briar King) with active skills (Arsen, 2026-12-10).
-- Until now a strike was always a plain blow. Now every strike is either a plain blow or one of
-- the skills you have equipped. Numbers are guesses to tune. Safe to run again.
--
-- * A plain strike is unchanged: attack x 3 (x boss perks), critical hits as before.
-- * A skill strike uses the same base and the skill's own numbers, as in a normal fight:
--   each hit = base x the skill's multiplier x your skill or spell power; all its hits land in
--   the one strike; execute skills use their finisher multiplier when the king is low enough;
--   lingering damage (and summons) is dealt at once for all its turns.
-- * Skills that deal no damage (heals, shields, wards, stances) apply their effect and you still
--   make a plain strike in the same breath, with any attack or crit buff applied to it.
-- * Defensive effects work on the king's answer to that strike: a stun stops it, Defend-style
--   skills halve it, a weakening skill and ward lower it, a shield soaks it up. Heals and drains
--   heal you before the answer lands.
-- * Skills cost their mana (from your normal mana pool, which refills over time) and each has its
--   own recovery on the king: its cooldown x 30 s (the time between strikes), so a skill you
--   could use every 4th turn in a fight is ready for every 4th strike here.
-- * The 30 s wait between strikes is the same for plain and skill strikes.

alter table public.characters add column if not exists boss_cds jsonb not null default '{}'::jsonb;

drop function if exists public.attack_boss();

create or replace function public.attack_boss(p_skill text default null) returns json
language plpgsql security definer set search_path = public as $$
declare
  c public.characters; st record; pk record; b public.world_boss; my_hp int; gi jsonb;
  sk public.skills; ready timestamptz; v_mana int; v_max int;
  base numeric; pw numeric := 1; m numeric; hit numeric; total numeric := 0; critc numeric;
  dmg bigint; crit boolean := false; any_crit boolean := false; nhits int := 1;
  taken int := 0; raw_taken numeric; healed int := 0; shield numeric := 0; hpow numeric := 0;
  stunned boolean := false; killed boolean := false; cds jsonb;
  r record; share numeric; xp_r int; gold_r int; top uuid; drop_item text;
  cooldown constant interval := interval '30 seconds';
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.level < 3 then raise exception 'Reach level 3 before facing the Briar King'; end if;
  if c.last_boss_hit is not null and now() - c.last_boss_hit < cooldown then
    raise exception 'Catch your breath (% s)', ceil(extract(epoch from cooldown - (now() - c.last_boss_hit)));
  end if;
  my_hp := public.current_hp(c.id);
  if my_hp < 1 then raise exception 'You are too wounded. Rest a moment.'; end if;

  select * into b from public.world_boss where id = 1 for update;
  select * into st from public.char_stats(c.id);
  select * into pk from public.perk_set(c.id);
  base := st.atk::numeric * 3 * (1 + pk.boss_pct);
  critc := st.crit;

  if p_skill is not null then
    select s.* into sk from public.character_skills cs join public.skills s on s.id = cs.skill_id
     where cs.character_id = c.id and cs.skill_id = p_skill and cs.equipped
       and public.skill_open(c, s) and s.min_level <= c.level;
    if sk.id is null then raise exception 'Equip that skill first (Skills tab)'; end if;
    ready := (c.boss_cds ->> sk.id)::timestamptz;
    if ready is not null and ready > now() then
      raise exception '% is recovering (% s)', sk.name, ceil(extract(epoch from ready - now()));
    end if;
    v_mana := public.current_mana(c.id);
    v_max := public.max_mana(st.intellect, c.level, c.class);
    if v_mana < sk.mana then raise exception '% needs % mana (you have %)', sk.name, sk.mana, v_mana; end if;

    gi := public.gear_info(c.id);
    hpow := greatest(0, public.perk_bonus(c.id, 'heal_power'));
    -- Skill and spell power exactly as a normal fight works them out (battle_new + battle_amp_on_insert).
    if sk.kind = 'magic' then
      pw := public.magic_power(st.intellect) * (1 + coalesce((gi ->> 'spell_bonus')::numeric, 0))
            * (1 + least(5, greatest(-0.9, public.perk_bonus(c.id, 'skill_pct')))
                 + least(5, greatest(-0.9, public.perk_bonus(c.id, 'spell_pct'))));
    else
      pw := public.skill_power(st.intellect) * (1 + least(5, greatest(-0.9, public.perk_bonus(c.id, 'skill_pct'))));
    end if;
    if sk.buff_k = 'atk' then base := base * (1 + sk.buff_add); end if;
    if sk.buff_k = 'crit' then critc := least(1, critc + sk.buff_add); end if;

    m := sk.mult;
    if sk.exec_below > 0 and b.hp < b.max_hp * sk.exec_below then m := sk.exec_mult; end if;
    if m > 0 then
      nhits := greatest(1, sk.hits);
      for i in 1 .. nhits loop
        hit := base * m * pw * (0.85 + random() * 0.3);
        crit := sk.crit or random() < critc;
        if crit then hit := hit * (2 + pk.crit_dmg); any_crit := true; end if;
        total := total + hit;
      end loop;
    else
      -- A skill with no blow of its own: its effect, then a plain strike.
      hit := base * (0.85 + random() * 0.3);
      crit := random() < critc;
      if crit then hit := hit * (2 + pk.crit_dmg); any_crit := true; end if;
      total := hit;
    end if;
    if sk.dot_turns > 0 and sk.dot_pct > 0 then
      total := total + base * sk.dot_pct * pw * sk.dot_turns;
    end if;
  else
    total := base * (0.85 + random() * 0.3);
    crit := random() < critc;
    if crit then total := total * (2 + pk.crit_dmg); any_crit := true; end if;
  end if;

  dmg := greatest(1, least(round(least(total, 1e17)), b.hp))::bigint;

  -- Your healing lands before the king answers.
  if sk.id is not null then
    healed := least(st.max_hp - my_hp,
                    round(least(1e9, st.max_hp::numeric * sk.heal_pct * (1 + hpow) + dmg * sk.drain_pct)))::int;
    healed := greatest(0, healed);
    my_hp := my_hp + healed;
    shield := st.max_hp::numeric * sk.shield_pct * (1 + hpow);
    stunned := sk.stun;
  end if;

  if not stunned and random() >= st.dodge then
    raw_taken := b.level * 4 * (1 - pk.weaken) * (0.85 + random() * 0.3)
                 * (1 - least(0.75, greatest(-1, coalesce((st.res ->> 'physical')::numeric, 0))));
    if sk.id is not null then
      if sk.guard then raw_taken := raw_taken * 0.5; end if;
      if sk.weak_turns > 0 then raw_taken := raw_taken * (1 - least(0.9, greatest(0, sk.weak_pct))); end if;
      if sk.buff_k = 'ward' then raw_taken := raw_taken * (1 - least(0.75, greatest(0, sk.buff_add))); end if;
      raw_taken := greatest(0, raw_taken - shield);
    end if;
    taken := case when raw_taken <= 0 then 0 else greatest(1, round(raw_taken))::int end;
    taken := greatest(0, least(taken, my_hp - 1));
  end if;
  perform public.set_hp(c.id, my_hp - taken);

  -- Drop recoveries that have passed, add this skill's.
  cds := coalesce((select jsonb_object_agg(key, value) from jsonb_each_text(coalesce(c.boss_cds, '{}'::jsonb))
                    where value::timestamptz > now()), '{}'::jsonb);
  if sk.id is not null then
    cds := cds || jsonb_build_object(sk.id, now() + greatest(1, sk.cooldown) * cooldown);
    update public.characters
       set mana = greatest(0, least(v_max, v_mana - sk.mana + round(v_max * sk.mana_pct)::int)),
           mana_updated_at = now()
     where id = c.id;
  end if;
  update public.characters set last_boss_hit = now(), boss_cds = cds where id = c.id;

  insert into public.boss_damage (generation, character_id, name, damage, hits)
  values (b.generation, c.id, c.name, dmg, 1)
  on conflict (generation, character_id)
  do update set damage = boss_damage.damage + excluded.damage, hits = boss_damage.hits + 1;

  update public.world_boss w set hp = w.hp - dmg where w.id = 1;

  if b.hp - dmg <= 0 then
    killed := true;
    select character_id into top from public.boss_damage
     where generation = b.generation order by damage desc limit 1;
    for r in select * from public.boss_damage where generation = b.generation loop
      share := least(1, r.damage::numeric / b.max_hp);
      xp_r := 40 + round(share * 2000)::int;
      gold_r := 20 + round(share * 800)::int;
      update public.characters set gold = gold + gold_r where id = r.character_id;
      perform public.write_log(r.character_id, 'boss',
        format('The %s has fallen! Your share: %s XP, %s gold.', b.name, xp_r, gold_r));
      perform public.give_xp(r.character_id, xp_r);
      if r.character_id = top or random() < 0.25 then
        select id into drop_item from public.item_templates
         where id in ('briar_crown','kingsthorn_blade','heartwood_charm') order by random() limit 1;
        insert into public.inventory (character_id, item_id) values (r.character_id, drop_item);
        perform public.write_log(r.character_id, 'loot', 'Loot from the Briar King: '
          || (select name from public.item_templates where id = drop_item) || '!');
      end if;
    end loop;
    perform public.system_chat(format('%s landed the final blow on the %s! It will regrow stronger.', c.name, b.name));
    update public.world_boss w
       set generation = w.generation + 1,
           max_hp = round(w.max_hp * 1.15),
           hp = round(w.max_hp * 1.15),
           spawned_at = now()
     where w.id = 1;
  end if;

  return json_build_object('damage', dmg, 'crit', any_crit, 'taken', taken, 'killed', killed,
                           'skill', sk.name, 'hits', nhits, 'healed', healed, 'stunned', stunned,
                           'shielded', (shield > 0));
end $$;

revoke execute on function public.attack_boss(text) from public, anon;
grant execute on function public.attack_boss(text) to authenticated;
