-- v0.2.1 fix: skills that stun or defend (Shield Bash, Bastion, ...) failed with
-- "malformed array literal" because a bare string was appended to a text array.

create or replace function public.battle_use_skill(b public.battles, sk public.skills) returns public.battles
language plpgsql security definer set search_path = public as $$
declare pw numeric; m numeric; before int; heal int; got int; bits text[] := '{}';
begin
  if b.mana < sk.mana then raise exception '% needs % mana (you have %)', sk.name, sk.mana, b.mana; end if;
  b.mana := b.mana - sk.mana;
  pw := case when sk.kind = 'magic' then coalesce((b.hero ->> 'magic')::numeric, 1) else 1 end;
  m := sk.mult;
  if sk.exec_below > 0 and b.monster_hp < b.monster_max_hp * sk.exec_below then m := sk.exec_mult; end if;
  before := b.dmg_dealt;
  if m > 0 then
    for i in 1 .. greatest(1, sk.hits) loop
      exit when b.status <> 'active';
      b := public.battle_hit(b, m * pw, sk.crit, case when i = 1 then sk.name || ' hits' else sk.name || ' hits again' end);
    end loop;
  else
    b.log := b.log || public.log_entry(b.turn, 'hero', sk.name || '!');
  end if;
  if sk.drain_pct > 0 then
    heal := least(b.hero_max_hp - b.hero_hp, round((b.dmg_dealt - before) * sk.drain_pct)::int);
    if heal > 0 then b.hero_hp := b.hero_hp + heal; bits := bits || format('you drain %s HP', heal); end if;
  end if;
  if sk.heal_pct > 0 then
    heal := least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * sk.heal_pct)::int);
    b.hero_hp := b.hero_hp + heal;
    bits := bits || format('you recover %s HP', heal);
  end if;
  if sk.mana_pct > 0 then
    got := least(b.max_mana - b.mana, round(b.max_mana * sk.mana_pct)::int);
    b.mana := b.mana + got;
    bits := bits || format('you recover %s mana', got);
  end if;
  if sk.shield_pct > 0 then
    b.shield := b.shield + round(b.hero_max_hp * sk.shield_pct)::int;
    bits := bits || format('a shield of %s rises around you', b.shield);
  end if;
  if b.status = 'active' then
    if sk.stun then b.stunned := true; bits := bits || 'it will miss its next attack'::text; end if;
    if sk.weak_turns > 0 then
      b.m_weak_turns := greatest(b.m_weak_turns, sk.weak_turns);
      b.m_weak_pct := greatest(case when b.m_weak_turns > 0 then b.m_weak_pct else 0 end, sk.weak_pct);
      bits := bits || format('it is %s%% weaker for %s turns', round(sk.weak_pct * 100), sk.weak_turns);
    end if;
    if sk.dot_turns > 0 then
      b.dot_dmg := greatest(1, round(public.hn(b, 'atk') * sk.dot_pct * pw))::int;
      b.dot_turns := sk.dot_turns;
      bits := bits || format('it takes %s every turn for %s turns', b.dot_dmg, sk.dot_turns);
    end if;
  end if;
  if sk.guard then
    b.guarding := true;
    b.swings_left := 0;
    bits := bits || 'you defend'::text;
  end if;
  if array_length(bits, 1) > 0 then
    b.log := b.log || public.log_entry(b.turn, 'hero', initcap(left(array_to_string(bits, ', '), 1))
                                       || substr(array_to_string(bits, ', '), 2) || '.');
  end if;
  b.skill_cds := b.skill_cds || jsonb_build_object(sk.id, sk.cooldown);
  b.swings_left := b.swings_left - 1;
  return b;
end $$;

revoke execute on function public.battle_use_skill(public.battles, public.skills) from public, anon, authenticated;
