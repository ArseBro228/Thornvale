-- v0.1.5: tougher monsters, skill lists, double strikes, thorns before armor,
-- (Thornguard), and random rolls on every dropped item (quality, bonus attributes,
-- durability, rarity, and very rare enchantments).

-- ---------------------------------------------------------------------------
-- Monsters: much tougher (same-level fights now take ~4-6 turns and cost
-- ~25-45% HP instead of 2 turns and ~5%). Low levels get the biggest boost.
-- Bosses get a milder boost; they were already x4 HP.
-- Rewards go up by half to match the longer fights.
-- ---------------------------------------------------------------------------

update public.monsters set
  hp  = round(hp  * case when kind = 'boss' then 1.6 else 2.6 - 0.05 * level end),
  atk = round(atk * case when kind = 'boss' then 1.3 else 1.7 - 0.02 * level end);

-- ---------------------------------------------------------------------------
-- Skills
-- ---------------------------------------------------------------------------

create table public.skills (
  id          text primary key,
  class       text not null check (class in ('warden','arcanist','ranger')),
  name        text not null,
  description text not null,
  min_level   int  not null,
  cooldown    int  not null,
  sort        int  not null
);
alter table public.skills enable row level security;
create policy "content is public" on public.skills for select using (true);
grant select on public.skills to anon, authenticated;

insert into public.skills (id, class, name, description, min_level, cooldown, sort) values
('bash',      'warden',   'Shield Bash',    'Hit for 120% damage and stun: the monster skips its next attack.', 1, 4, 1),
('rally',     'warden',   'Rallying Cry',   'Heal 25% of your max HP.', 5, 5, 2),
('execute',   'warden',   'Execute',        'Hit for 150% damage, or 300% if the monster is below 30% HP.', 10, 6, 3),
('firebolt',  'arcanist', 'Firebolt',       'Hit for 200% damage.', 1, 4, 1),
('frostward', 'arcanist', 'Frost Ward',     'The monster deals 50% less damage for 2 turns.', 5, 6, 2),
('barrage',   'arcanist', 'Arcane Barrage', 'Three bolts of 80% damage each.', 10, 6, 3),
('aimed',     'ranger',   'Aimed Shot',     'A guaranteed critical hit.', 1, 4, 1),
('cripple',   'ranger',   'Crippling Shot', 'Hit for 100% damage; the monster deals 30% less damage for 3 turns.', 5, 5, 2),
('volley',    'ranger',   'Rain of Arrows', 'Four arrows of 55% damage each. Each can crit.', 10, 6, 3);

alter table public.battles
  add column skill_cds    jsonb not null default '{}',
  add column m_weak_turns int not null default 0,
  add column m_weak_pct   numeric not null default 0;

-- ---------------------------------------------------------------------------
-- Item instances: every drop is rolled
-- ---------------------------------------------------------------------------

alter table public.inventory
  add column quality        text not null default 'normal'
    check (quality in ('crude','normal','fine','superior','masterwork')),
  add column quality_mult   numeric not null default 1,
  add column rarity         text check (rarity in ('common','uncommon','rare','epic')),
  add column bonus          jsonb not null default '{}',
  add column durability     int,
  add column max_durability int,
  add column enchanted      boolean not null default false;

-- Weapons and armor wear out; trinkets do not.
create or replace function public.inventory_defaults() returns trigger
language plpgsql as $$
begin
  if new.max_durability is null and
     (select slot from public.item_templates where id = new.item_id) in ('weapon','armor') then
    new.max_durability := 60;
    new.durability := coalesce(new.durability, 60);
  end if;
  return new;
end $$;
create trigger inventory_defaults before insert on public.inventory
  for each row execute function public.inventory_defaults();

update public.inventory i set durability = 60, max_durability = 60
  from public.item_templates t
 where t.id = i.item_id and t.slot in ('weapon','armor');

-- What an item instance sells for.
create or replace function public.inv_value(i public.inventory, t public.item_templates) returns int
language sql immutable as $$
  select greatest(1, round(t.value * i.quality_mult
           * (1 + 0.25 * (select count(*) from jsonb_object_keys(i.bonus)))
           * case when i.rarity is not null and i.rarity <> t.rarity then 1.5 else 1 end
           * case when i.enchanted then 3 else 1 end))::int
$$;

-- Creates a rolled copy of an item for a hero and returns its inventory id.
--   Quality: crude 15% (x0.85), normal 50%, fine 25% (x1.1), superior 9% (x1.2), masterwork 1% (x1.3)
--   Rarity: 6% chance to come out one tier higher than usual.
--   Bonus attributes: common 30% chance of 1, uncommon 1, rare 1-2, epic 2.
--   Durability (weapons/armor): 40-80, scaled by quality.
--   Enchanted ("Thornblessed"): 0.2%. At least superior, one extra bonus at double strength.
create or replace function public.roll_item(cid uuid, p_item text) returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare
  t public.item_templates; r numeric; q text; qm numeric; rar text; n int; ench boolean;
  b jsonb := '{}'; k text; lvl int; pool text[]; v numeric; dur int; id_ bigint; c public.characters;
begin
  select * into t from public.item_templates where id = p_item;
  lvl := greatest(1, t.min_level);
  r := random();
  q := case when r < 0.15 then 'crude' when r < 0.65 then 'normal' when r < 0.90 then 'fine'
            when r < 0.99 then 'superior' else 'masterwork' end;
  ench := random() < 0.002;
  if ench and q in ('crude','normal','fine') then q := 'superior'; end if;
  qm := case q when 'crude' then 0.85 when 'normal' then 1 when 'fine' then 1.1 when 'superior' then 1.2 else 1.3 end;
  rar := t.rarity;
  if random() < 0.06 then
    rar := case t.rarity when 'common' then 'uncommon' when 'uncommon' then 'rare' else 'epic' end;
  end if;
  n := case rar when 'common' then (random() < 0.3)::int when 'uncommon' then 1
                when 'rare' then 1 + (random() < 0.5)::int else 2 end;
  if ench then n := n + 1; end if;

  pool := array['str','agi','intellect','vit','hp_pct','crit','dodge','speed','double','lifesteal']
          || case t.slot when 'weapon' then array['atk','atk'] when 'armor' then array['def','def'] else '{}'::text[] end;
  for i in 1 .. n loop
    k := pool[1 + floor(random() * array_length(pool, 1))::int];
    continue when b ? k;
    v := case k
      when 'atk' then 1 + floor(random() * (1 + lvl / 3.0))
      when 'def' then 1 + floor(random() * (1 + lvl / 3.0))
      when 'hp_pct' then round((0.02 + random() * 0.03)::numeric, 3)
      when 'crit' then round((0.01 + random() * 0.02)::numeric, 3)
      when 'dodge' then round((0.01 + random() * 0.01)::numeric, 3)
      when 'speed' then round((0.05 + random() * 0.05)::numeric, 2)
      when 'double' then round((0.01 + random() * 0.03)::numeric, 3)
      when 'lifesteal' then round((0.01 + random() * 0.02)::numeric, 3)
      else 1 + floor(random() * (1 + lvl / 4.0)) end;
    if ench and i = n then v := v * 2; end if;
    b := b || jsonb_build_object(k, v);
  end loop;

  if t.slot in ('weapon','armor') then
    dur := round((40 + random() * 40) * case q when 'crude' then 0.7 when 'normal' then 1 when 'fine' then 1.1
                                               when 'superior' then 1.2 else 1.3 end);
  end if;
  insert into public.inventory (character_id, item_id, quality, quality_mult, rarity, bonus, durability,
                                max_durability, enchanted)
  values (cid, t.id, q, qm, rar, b, dur, dur, ench)
  returning id into id_;
  if ench then
    select * into c from public.characters where id = cid;
    perform public.system_chat(format('%s found a Thornblessed %s! The thorns themselves bless it.', c.name, t.name));
  end if;
  return id_;
end $$;

-- Display name of an item instance.
create or replace function public.inv_name(i public.inventory, t public.item_templates) returns text
language sql immutable as $$
  select concat_ws(' ', case when i.enchanted then 'Thornblessed' end,
                   case when i.quality <> 'normal' then initcap(i.quality) end, t.name)
$$;

-- ---------------------------------------------------------------------------
-- Stats: rolled gear, double strike chance
-- ---------------------------------------------------------------------------

drop function public.char_stats(uuid);
create function public.char_stats(cid uuid)
returns table (str int, agi int, intellect int, vit int, atk int, def int,
               max_hp int, crit numeric, dodge numeric, speed numeric, double numeric,
               gear_lifesteal numeric)
language plpgsql stable security definer set search_path = public as $$
declare
  c public.characters;
  g record;
  primary_stat int;
begin
  select * into c from public.characters where id = cid;
  -- Broken gear (durability 0) gives nothing.
  select coalesce(sum(round(t.atk * i.quality_mult) + coalesce((i.bonus->>'atk')::int, 0)), 0) atk,
         coalesce(sum(round(t.def * i.quality_mult) + coalesce((i.bonus->>'def')::int, 0)), 0) def,
         coalesce(sum(round(t.str * i.quality_mult) + coalesce((i.bonus->>'str')::int, 0)), 0) str,
         coalesce(sum(round(t.agi * i.quality_mult) + coalesce((i.bonus->>'agi')::int, 0)), 0) agi,
         coalesce(sum(round(t.intellect * i.quality_mult) + coalesce((i.bonus->>'intellect')::int, 0)), 0) intellect,
         coalesce(sum(round(t.vit * i.quality_mult) + coalesce((i.bonus->>'vit')::int, 0)), 0) vit,
         coalesce(sum(t.speed + coalesce((i.bonus->>'speed')::numeric, 0)), 0) speed,
         coalesce(sum(coalesce((i.bonus->>'hp_pct')::numeric, 0)), 0) hp_pct,
         coalesce(sum(coalesce((i.bonus->>'crit')::numeric, 0)), 0) crit,
         coalesce(sum(coalesce((i.bonus->>'dodge')::numeric, 0)), 0) dodge,
         coalesce(sum(coalesce((i.bonus->>'double')::numeric, 0)), 0) dbl,
         coalesce(sum(coalesce((i.bonus->>'lifesteal')::numeric, 0)), 0) lifesteal
    into g
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = cid and i.equipped and coalesce(i.durability, 1) > 0;

  str := c.str + g.str; agi := c.agi + g.agi;
  intellect := c.intellect + g.intellect; vit := c.vit + g.vit;
  primary_stat := case c.class when 'warden' then str when 'arcanist' then intellect else agi end;

  atk := g.atk + primary_stat * 2 + c.level
         + case c.class when 'arcanist' then (intellect * 0.4)::int else 0 end;
  def := g.def + vit / 2 + case c.class when 'warden' then str / 3 else 0 end;
  max_hp := 40 + vit * 8 + c.level * 5 + case c.class when 'warden' then 20 else 0 end;
  crit := 0.03 + agi * 0.005 + case c.class when 'ranger' then 0.05 else 0 end + g.crit;
  dodge := agi * 0.003 + g.dodge;

  atk    := round(atk    * (1 + public.perk_bonus(cid, 'atk_pct')));
  def    := round(def    * (1 + public.perk_bonus(cid, 'def_pct')));
  max_hp := round(max_hp * (1 + public.perk_bonus(cid, 'hp_pct') + g.hp_pct));
  crit   := least(0.50, crit  + public.perk_bonus(cid, 'crit'));
  dodge  := least(0.35, dodge + public.perk_bonus(cid, 'dodge'));
  speed  := least(3.0, round(1 + agi * 0.02 + g.speed
                       + least(0.50, public.perk_bonus(cid, 'double_strike')), 2));
  -- Chance that a basic attack lands twice: 2% + 0.25% per Agility + gear, max 35%.
  double := least(0.35, round(0.02 + agi * 0.0025 + g.dbl, 4));
  gear_lifesteal := g.lifesteal;
  return next;
end $$;

-- ---------------------------------------------------------------------------
-- Combat engine
-- ---------------------------------------------------------------------------

create or replace function public.battle_save(b public.battles) returns void
language sql security definer set search_path = public as $$
  update public.battles set
    status = b.status, turn = b.turn, hero_hp = b.hero_hp, monster_hp = b.monster_hp,
    swings_left = b.swings_left, swings_total = b.swings_total, speed_meter = b.speed_meter,
    skill_cd = b.skill_cd, skill_cds = b.skill_cds, bandages = b.bandages, guarding = b.guarding,
    stunned = b.stunned, m_weak_turns = b.m_weak_turns, m_weak_pct = b.m_weak_pct,
    log = b.log, hits = b.hits, crits = b.crits, dmg_dealt = b.dmg_dealt, dmg_taken = b.dmg_taken,
    best_hit = b.best_hit, xp = b.xp, gold = b.gold, loot_item = b.loot_item, ended_at = b.ended_at
  where id = b.id
$$;

create or replace function public.battle_begin_turn(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
begin
  b.turn := b.turn + 1;
  if b.turn > 40 then
    b.status := 'fled';
    b.log := b.log || public.log_entry(b.turn, 'info', format('%s loses interest and slinks away.', public.mthe(b)));
    return b;
  end if;
  b.guarding := false;
  b.skill_cd := greatest(0, b.skill_cd - 1);
  b.skill_cds := coalesce((select jsonb_object_agg(key, greatest(0, value::int - 1))
                             from jsonb_each_text(b.skill_cds)), '{}'::jsonb);
  b.speed_meter := b.speed_meter + public.hn(b, 'speed');
  b.swings_left := greatest(1, floor(b.speed_meter)::int);
  b.speed_meter := greatest(0, b.speed_meter - b.swings_left);
  b.swings_total := b.swings_left;
  if b.monster_heavy is not null and b.turn % b.monster_heavy = 0 then
    b.log := b.log || public.log_entry(b.turn, 'monster',
      format('%s gathers itself for a crushing blow. Defend!', public.mthe(b)));
  end if;
  return b;
end $$;

-- The monster's attack. For Thornguards, thorns reflect a share of the blow
-- BEFORE armor (and Defend) reduce it; anyone else reflects what got through.
create or replace function public.battle_monster_strike(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare raw numeric; taken int; refl int; heavy boolean;
begin
  heavy := b.monster_heavy is not null and b.turn > 0 and b.turn % b.monster_heavy = 0;
  if b.stunned then
    b.stunned := false;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s is stunned and cannot strike.', public.mthe(b)));
  elsif random() < public.hn(b, 'dodge') then
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s attacks. You dodge.', public.mthe(b)));
  else
    raw := b.monster_atk * (0.85 + random() * 0.3) * case when heavy then 2 else 1 end;
    if b.m_weak_turns > 0 then raw := raw * (1 - b.m_weak_pct); end if;
    taken := greatest(1, round(raw - public.hn(b, 'def') / 2.0))::int;
    if b.guarding then taken := greatest(1, round(taken * 0.5))::int; end if;
    b.hero_hp := greatest(0, b.hero_hp - taken);
    b.dmg_taken := b.dmg_taken + taken;
    b.log := b.log || public.log_entry(b.turn, 'monster', format('%s %s you for %s%s.',
      public.mthe(b), case when heavy then 'crushes' else 'hits' end, taken,
      case when b.guarding then ' (defended, half)' else '' end));
    if b.hero_hp <= 0 then
      b.status := 'lost';
      b.log := b.log || public.log_entry(b.turn, 'info', 'You fall.');
      return b;
    end if;
    refl := round(case when b.hero ->> 'subclass' = 'thornguard' then raw else taken end
                   * public.hn(b, 'thorns'))::int;
    if refl > 0 then
      b.dmg_dealt := b.dmg_dealt + least(refl, b.monster_hp);
      b.monster_hp := greatest(0, b.monster_hp - refl);
      b.log := b.log || public.log_entry(b.turn, 'pet', format('Your thorns tear it for %s.', refl));
      if b.monster_hp <= 0 then
        b.status := 'won';
        b.log := b.log || public.log_entry(b.turn, 'info', format('%s falls.', public.mthe(b)));
      end if;
    end if;
  end if;
  if b.m_weak_turns > 0 then b.m_weak_turns := b.m_weak_turns - 1; end if;
  return b;
end $$;

-- Skills the hero in this battle knows (by class and level at the start of the fight).
create or replace function public.battle_skills(b public.battles) returns setof public.skills
language sql stable security definer set search_path = public as $$
  select * from public.skills
   where class = b.hero ->> 'class' and min_level <= coalesce((b.hero ->> 'level')::int, 1)
   order by sort
$$;

-- Best ready skill for auto-combat (or for the plain "skill" action).
create or replace function public.pick_skill(b public.battles) returns text
language sql stable security definer set search_path = public as $$
  select s.id from public.battle_skills(b) s
   where coalesce((b.skill_cds ->> s.id)::int, 0) = 0
     and (s.id <> 'rally' or b.hero_hp < b.hero_max_hp * 0.5)
     and (s.id not in ('frostward','cripple') or b.m_weak_turns = 0)
   order by case s.id when 'execute' then case when b.monster_hp < b.monster_max_hp * 0.3 then 0 else 5 end
                      when 'rally' then 1 else 6 - s.sort end
   limit 1
$$;

create or replace function public.battle_act(b public.battles, act text) returns public.battles
language plpgsql security definer set search_path = public as $$
declare heal int; chance numeric; sk public.skills; sid text;
begin
  if b.status <> 'active' then raise exception 'This fight is over'; end if;
  if act = 'defend' then act := 'guard'; end if;
  if act = 'skill' then
    sid := public.pick_skill(b);
    if sid is null then raise exception 'No skill is ready'; end if;
    act := 'skill:' || sid;
  end if;

  if act = 'attack' then
    b := public.battle_hit(b, 1, false, 'You strike');
    if b.status = 'active' and random() < public.hn(b, 'double') then
      b := public.battle_hit(b, 1, false, 'Double strike! You hit again');
    end if;
    b.swings_left := b.swings_left - 1;

  elsif act like 'skill:%' then
    sid := substr(act, 7);
    select * into sk from public.battle_skills(b) s where s.id = sid;
    if sk.id is null then raise exception 'You do not know that skill yet'; end if;
    if coalesce((b.skill_cds ->> sid)::int, 0) > 0 then
      raise exception '% is ready in % turns', sk.name, (b.skill_cds ->> sid)::int;
    end if;
    case sid
      when 'bash' then
        b := public.battle_hit(b, 1.2, false, 'Shield Bash hits');
        if b.status = 'active' then b.stunned := true; end if;
      when 'rally' then
        heal := least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * 0.25)::int);
        b.hero_hp := b.hero_hp + heal;
        b.log := b.log || public.log_entry(b.turn, 'hero', format('Rallying Cry! You recover %s HP.', heal));
      when 'execute' then
        b := public.battle_hit(b, case when b.monster_hp < b.monster_max_hp * 0.3 then 3.0 else 1.5 end, false, 'Execute hits');
      when 'firebolt' then
        b := public.battle_hit(b, 2.0, false, 'Firebolt burns');
      when 'frostward' then
        b.m_weak_turns := 2; b.m_weak_pct := 0.5;
        b.log := b.log || public.log_entry(b.turn, 'hero', 'Frost Ward! Its next blows are weakened by half.');
      when 'barrage' then
        for i in 1 .. 3 loop
          exit when b.status <> 'active';
          b := public.battle_hit(b, 0.8, false, 'An arcane bolt hits');
        end loop;
      when 'aimed' then
        b := public.battle_hit(b, 1.0, true, 'Aimed Shot hits');
      when 'cripple' then
        b := public.battle_hit(b, 1.0, false, 'Crippling Shot hits');
        if b.status = 'active' then
          b.m_weak_turns := 3; b.m_weak_pct := 0.3;
          b.log := b.log || public.log_entry(b.turn, 'hero', 'It is crippled: 30% weaker for 3 turns.');
        end if;
      when 'volley' then
        for i in 1 .. 4 loop
          exit when b.status <> 'active';
          b := public.battle_hit(b, 0.55, false, 'An arrow hits');
        end loop;
      else
        raise exception 'Unknown skill';
    end case;
    b.skill_cds := b.skill_cds || jsonb_build_object(sid, sk.cooldown);
    b.swings_left := b.swings_left - 1;

  elsif act = 'guard' then
    b.guarding := true;
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', 'You defend.');
  elsif act = 'skip' then
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', 'You wait.');
  elsif act = 'bandage' then
    if b.bandages < 1 then raise exception 'No bandages left'; end if;
    heal := least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * 0.3)::int);
    b.hero_hp := b.hero_hp + heal;
    b.bandages := b.bandages - 1;
    b.swings_left := 0;
    b.log := b.log || public.log_entry(b.turn, 'hero', format('You bind your wounds (+%s HP).', heal));
  elsif act = 'flee' then
    chance := least(0.9, 0.5 + public.hn(b, 'dodge'));
    b.swings_left := 0;
    if random() < chance then
      b.status := 'fled';
      b.log := b.log || public.log_entry(b.turn, 'hero', 'You slip away into the thorns.');
    else
      b.log := b.log || public.log_entry(b.turn, 'hero', 'You try to run, but it cuts you off.');
    end if;
  else
    raise exception 'Unknown action';
  end if;

  if b.status = 'active' and b.swings_left <= 0 then
    b := public.battle_monster_turn(b);
  end if;
  return b;
end $$;

create or replace function public.battle_autoplay(b public.battles, s jsonb) returns public.battles
language plpgsql security definer set search_path = public as $$
declare pct numeric; act text; steps int := 0; sid text;
begin
  while b.status = 'active' and steps < 300 loop
    steps := steps + 1;
    pct := b.hero_hp * 100.0 / b.hero_max_hp;
    sid := case when (s ->> 'skill')::boolean then public.pick_skill(b) end;
    if (s ->> 'flee_below')::int > 0 and pct < (s ->> 'flee_below')::int then act := 'flee';
    elsif (s ->> 'heal_below')::int > 0 and pct < (s ->> 'heal_below')::int and b.bandages > 0 then act := 'bandage';
    elsif sid is not null then act := 'skill:' || sid;
    else act := 'attack';
    end if;
    b := public.battle_act(b, act);
  end loop;
  return b;
end $$;

drop function public.battle_new(uuid, text, text, timestamptz, boolean);
create function public.battle_new(cid uuid, mid text, p_mode text, p_at timestamptz default now(),
                                  p_ambush boolean default false) returns public.battles
language plpgsql security definer set search_path = public as $$
declare c public.characters; m public.monsters; st record; pk record; snap jsonb; b public.battles;
begin
  select * into c from public.characters where id = cid;
  select * into m from public.monsters where id = mid;
  select * into st from public.char_stats(cid);
  select * into pk from public.perk_set(cid);
  snap := to_jsonb(st) || to_jsonb(pk)
          || jsonb_build_object('class', c.class, 'level', c.level, 'subclass', c.subclass,
                                'lifesteal', least(0.40, pk.lifesteal + st.gear_lifesteal));
  insert into public.battles (character_id, monster_id, monster_name, monster_level, monster_atk, mode, kind,
                              ambush, monster_heavy, hero_hp, hero_max_hp, monster_hp, monster_max_hp, hero, log,
                              started_at)
  values (cid, m.id, m.name, m.level, round(m.atk * (1 - pk.weaken), 2), p_mode, m.kind,
          p_ambush, m.heavy_every, public.hp_at(cid, p_at), st.max_hp, m.hp, m.hp, snap,
          jsonb_build_array(public.log_entry(case when p_ambush then 0 else 1 end, 'info',
            case when p_ambush then format('Ambush! %s%s (lv %s) leaps at you.',
                                           case when m.name like 'The %' then '' else 'A ' end, m.name, m.level)
                 when m.kind = 'boss' then format('%s (lv %s) rises before you.', m.name, m.level)
                 else format('%s%s (lv %s) blocks your path.',
                             case when m.name like 'The %' then '' else 'A ' end, m.name, m.level) end)),
          p_at)
  returning * into b;
  if p_ambush then
    b := public.battle_monster_strike(b);
  end if;
  if b.status = 'active' then
    b := public.battle_begin_turn(b);
  end if;
  perform public.battle_save(b);
  if b.status <> 'active' then
    b := public.battle_conclude(b);
  end if;
  return b;
end $$;

-- Rewards (x1.5 vs v0.1.4), rolled loot, gear wear, records.
create or replace function public.battle_conclude(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare
  c public.characters; z public.zones; loot public.item_templates; levels int; rec public.monster_records;
  mult numeric := public.reward_mult(b.kind); inv_id bigint; inv public.inventory; w record;
begin
  if b.ended_at is not null then return b; end if;
  select * into c from public.characters where id = b.character_id;
  select z2.* into z from public.zones z2 join public.monsters m on m.zone_id = z2.id where m.id = b.monster_id;
  b.ended_at := now();
  update public.characters set action = null, action_zone = null, action_ends_at = null, action_started_at = null
   where id = c.id;

  if b.status = 'won' then
    b.xp := round((b.monster_level * 12 + 6) * mult * (1 + public.hn(b, 'xp_pct')));
    b.gold := round((b.monster_level * 3 + floor(random() * (b.monster_level * 3 + 4))) * mult
                    * (1 + public.hn(b, 'gold_pct')));
    perform public.set_hp(c.id, b.hero_hp);
    update public.characters set gold = gold + b.gold, kills = kills + 1 where id = c.id;
    if b.mode = 'manual' then
      perform public.write_log(c.id, 'win', format('You defeated %s%s (lv %s) in %s turns. +%s XP, +%s gold.',
        case when b.kind = 'boss' or b.monster_name like 'The %' then '' else 'a ' end,
        b.monster_name, b.monster_level, b.turn, b.xp, b.gold));
    end if;
    if b.kind = 'boss' then
      select t.* into loot from public.monster_loot ml join public.item_templates t on t.id = ml.item_id
       where ml.monster_id = b.monster_id order by random() limit 1;
    else
      select t.* into loot from public.zone_loot zl join public.item_templates t on t.id = zl.item_id
       where zl.zone_id = z.id
         and random() < least(0.9, zl.chance * (case when b.kind = 'aggressive' then 3 else 1 end)
                                   * (1 + public.hn(b, 'loot_pct')))
       order by random() limit 1;
    end if;
    if loot.id is not null then
      b.loot_item := loot.id;
      inv_id := public.roll_item(c.id, loot.id);
      select * into inv from public.inventory where id = inv_id;
      perform public.write_log(c.id, 'loot', format('Loot: %s (%s%s).', public.inv_name(inv, loot),
        coalesce(inv.rarity, loot.rarity),
        case when jsonb_typeof(inv.bonus) = 'object' and inv.bonus <> '{}'::jsonb
             then format(', %s bonus', (select count(*) from jsonb_object_keys(inv.bonus))) else '' end));
      if coalesce(inv.rarity, loot.rarity) in ('rare','epic') and not inv.enchanted then
        perform public.system_chat(format('%s found %s (%s) in %s!', c.name, public.inv_name(inv, loot),
          coalesce(inv.rarity, loot.rarity), z.name));
      end if;
    end if;
    if b.kind = 'boss' then
      perform public.system_chat(format('%s defeated %s in %s!', c.name, b.monster_name, z.name));
    end if;
    levels := public.give_xp(c.id, b.xp);
    if levels > 0 and (c.level + levels) / 5 > c.level / 5 then
      perform public.system_chat(format('%s reached level %s!', c.name, (c.level + levels) / 5 * 5));
    end if;
  elsif b.status = 'lost' then
    b.gold := -(c.gold / 10);
    update public.characters set gold = gold + b.gold where id = c.id;
    perform public.set_hp(c.id, 0);
    perform public.write_log(c.id, 'loss', format('%s (lv %s) beat you. You crawl back to safety and drop %s gold.',
      public.mthe(b), b.monster_level, -b.gold));
  else
    perform public.set_hp(c.id, b.hero_hp);
    if b.mode = 'manual' then
      perform public.write_log(c.id, 'info', format('You and %s part ways.',
        case when b.kind = 'boss' or b.monster_name like 'The %' then b.monster_name else 'the ' || b.monster_name end));
    end if;
  end if;

  -- Wear: each equipped weapon and armor has a 10% chance to lose 1 durability per fight.
  for w in
    update public.inventory i set durability = durability - 1
      from public.item_templates t
     where t.id = i.item_id and i.character_id = c.id and i.equipped and i.durability > 0 and random() < 0.10
    returning i.durability, t.name
  loop
    if w.durability = 0 then
      perform public.write_log(c.id, 'loss', format('Your %s broke! It gives nothing until you repair it (Hero tab).', w.name));
    end if;
  end loop;

  insert into public.monster_records as r (character_id, monster_id, fights, kills, deaths, fled,
                                           dmg_dealt, dmg_taken, crits, best_hit, last_win_at)
  values (c.id, b.monster_id, 1, (b.status = 'won')::int, (b.status = 'lost')::int, (b.status = 'fled')::int,
          b.dmg_dealt, b.dmg_taken, b.crits, b.best_hit, case when b.status = 'won' then now() end)
  on conflict (character_id, monster_id) do update set
    fights = r.fights + 1, kills = r.kills + excluded.kills, deaths = r.deaths + excluded.deaths,
    fled = r.fled + excluded.fled, dmg_dealt = r.dmg_dealt + excluded.dmg_dealt,
    dmg_taken = r.dmg_taken + excluded.dmg_taken, crits = r.crits + excluded.crits,
    best_hit = greatest(r.best_hit, excluded.best_hit),
    last_win_at = coalesce(excluded.last_win_at, r.last_win_at)
  returning * into rec;
  if b.status = 'won' and b.kind = 'normal' and rec.kills = public.auto_unlock_kills() then
    perform public.write_log(c.id, 'level', format('Auto-combat unlocked against the %s.', b.monster_name));
  end if;

  perform public.battle_save(b);
  delete from public.battles where character_id = c.id and status <> 'active' and id not in
    (select id from public.battles where character_id = c.id order by id desc limit 30);
  return b;
end $$;

-- ---------------------------------------------------------------------------
-- Player actions: selling and repairing rolled items
-- ---------------------------------------------------------------------------

create or replace function public.sell_item(p_inventory_id bigint)
returns int language plpgsql security definer set search_path = public as $$
declare c public.characters; t public.item_templates; i public.inventory; v int;
begin
  c := public.my_character();
  select * into i from public.inventory where id = p_inventory_id and character_id = c.id and not equipped;
  if i.id is null then raise exception 'Item not found (unequip it first)'; end if;
  select * into t from public.item_templates where id = i.item_id;
  v := public.inv_value(i, t);
  delete from public.inventory where id = p_inventory_id;
  update public.characters set gold = gold + v where id = c.id;
  perform public.write_log(c.id, 'info', format('Sold %s for %s gold.', public.inv_name(i, t), v));
  return v;
end $$;

-- Repair cost: 40% of the item's value for a full repair, in proportion to the damage.
create or replace function public.repair_cost(i public.inventory, t public.item_templates) returns int
language sql immutable as $$
  select case when i.max_durability is null or i.durability >= i.max_durability then 0
              else greatest(1, ceil(public.inv_value(i, t) * 0.4
                                    * (i.max_durability - i.durability)::numeric / i.max_durability))::int end
$$;

create or replace function public.repair_items(p_inventory_id bigint default null)
returns int language plpgsql security definer set search_path = public as $$
declare c public.characters; cost int;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero'; end if;
  if c.action in ('fight') then raise exception 'Finish your fight first'; end if;
  select coalesce(sum(public.repair_cost(i, t)), 0) into cost
    from public.inventory i join public.item_templates t on t.id = i.item_id
   where i.character_id = c.id and (p_inventory_id is null or i.id = p_inventory_id);
  if cost = 0 then raise exception 'Nothing to repair'; end if;
  if c.gold < cost then raise exception 'Repairing costs % gold', cost; end if;
  perform public.set_hp(c.id, public.current_hp(c.id));
  update public.inventory set durability = max_durability
   where character_id = c.id and (p_inventory_id is null or id = p_inventory_id) and max_durability is not null;
  update public.characters set gold = gold - cost where id = c.id;
  perform public.write_log(c.id, 'info', format('Repaired for %s gold.', cost));
  return cost;
end $$;

create or replace function public.get_my_state() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; st record;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into st from public.char_stats(c.id);
  return json_build_object(
    'character', row_to_json(c),
    'stats', row_to_json(st),
    'perk_effects', (select row_to_json(p) from public.perk_set(c.id) p),
    'hp', public.current_hp(c.id),
    'xp_to_next', public.xp_to_next(c.level),
    'perk_points', public.perk_points_total(c.level)
                   - coalesce((select sum(rank) from public.character_perks where character_id = c.id), 0),
    'perks', coalesce((select json_object_agg(perk_id, rank) from public.character_perks
                        where character_id = c.id), '{}'::json),
    'battle', (select row_to_json(b) from public.battles b where b.character_id = c.id and b.status = 'active'),
    'records', coalesce((select json_object_agg(r.monster_id, json_build_object(
        'fights', r.fights, 'kills', r.kills, 'deaths', r.deaths, 'fled', r.fled,
        'dmg_dealt', r.dmg_dealt, 'dmg_taken', r.dmg_taken, 'crits', r.crits, 'best_hit', r.best_hit,
        'last_win_at', r.last_win_at,
        'auto_style', public.default_auto_style() || coalesce(r.auto_style, '{}'::jsonb)))
      from public.monster_records r where r.character_id = c.id), '{}'::json),
    'server_time', now(),
    'inventory', coalesce((select json_agg(json_build_object(
        'id', i.id, 'equipped', i.equipped, 'item', row_to_json(t),
        'name', public.inv_name(i, t), 'quality', i.quality, 'quality_mult', i.quality_mult,
        'rarity', coalesce(i.rarity, t.rarity), 'bonus', i.bonus, 'durability', i.durability,
        'max_durability', i.max_durability, 'enchanted', i.enchanted,
        'value', public.inv_value(i, t), 'repair_cost', public.repair_cost(i, t))
        order by i.equipped desc, t.slot, i.id)
      from public.inventory i join public.item_templates t on t.id = i.item_id
      where i.character_id = c.id), '[]'::json),
    'log', coalesce((select json_agg(l order by l.id desc) from
      (select id, kind, body, created_at from public.adventure_log
        where character_id = c.id order by id desc limit 30) l), '[]'::json)
  );
end $$;

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

revoke execute on function public.inventory_defaults(), public.inv_value(public.inventory, public.item_templates),
  public.roll_item(uuid, text), public.inv_name(public.inventory, public.item_templates), public.char_stats(uuid),
  public.battle_save(public.battles), public.battle_begin_turn(public.battles),
  public.battle_monster_strike(public.battles), public.battle_skills(public.battles), public.pick_skill(public.battles),
  public.battle_act(public.battles, text), public.battle_autoplay(public.battles, jsonb),
  public.battle_new(uuid, text, text, timestamptz, boolean), public.battle_conclude(public.battles),
  public.repair_cost(public.inventory, public.item_templates)
  from public, anon, authenticated;
revoke execute on function public.sell_item(bigint), public.repair_items(bigint), public.get_my_state()
  from public, anon;
grant execute on function public.sell_item(bigint), public.repair_items(bigint), public.get_my_state()
  to authenticated;
