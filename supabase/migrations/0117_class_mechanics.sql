-- v0.17.1: a signature mechanic for every subclass.
--
-- Each subclass now plays differently in a fight, not only on the stat sheet:
--   Guardian  Grit       blows you take (and Defend) harden you: 3% less damage per stack (max 5).
--                        At 3+ Grit a damaging skill spends it all: +12% damage and a 3% shield per stack.
--   Warlord   Momentum   every action that lands a hit: +4% damage per stack (max 5). Executions and big
--                        finishers spend it (+15% each on top). One blow over 12% of your max HP breaks it.
--   Elementalist Reaction  a damage spell of a different element than your last one sets off a reaction:
--                        +30% damage and fire burns, frost chills (foe 15% weaker), lightning may stun,
--                        anything else gives back half the mana. The same element twice: nothing.
--   Occultist Hex        every spell, curse, weakening or summon lays a Hex on the foe (max 5): your hits
--                        land 4% harder per Hex. Executions spend them: +25% each.
--   Marksman  Aim        each turn you end 3+ steps away (always in a party) adds Aim (max 3). Your next
--                        damaging skill spends it: +20% damage and +8% critical chance per Aim. Every blow
--                        that lands on you costs one Aim.
--   Stalker   Opening    every attack you dodge or block gives an Opening (max 2). Your next hit spends
--                        one: a critical hit, 15% harder.
--   Shepherd  Grace      healing beyond full health turns into a shield (60% of the excess, up to 30% of
--                        max HP), for you and for every ally your prayers reach.
--   Purifier  Zeal       every damaging skill adds Zeal; at 4 it bursts into a free Purge (an arcane strike
--                        at 1.2x spell power that heals you 8%).
--   Striker   Chi        every basic hit and every dodge adds Chi (max 5). A damaging skill spends it all:
--                        +10% damage per Chi, and at 5 Chi its first hit is a critical hit.
--   Sage      Harmony    alternate: a damaging action right after a support skill hits 25% harder; a
--                        support skill right after a damaging action heals and shields 25% more and gives
--                        back 5% mana.
-- The engine (cm_* functions, state in battles.h_state -> 'cm' and in each PvP fighter's 'cm') also
-- carries the hooks the next update's classes use: forms, songs, souls, blight, healing over time, summons.
-- Works in solo fights, party fights, Group Auto-Battle and the PvP ring. Every number is a first guess.
-- Re-runnable.

alter table public.skills add column if not exists fx jsonb not null default '{}'::jsonb;

-- Subclass packages, retuned with the mechanics (simulator, level 30): tanks and healers kept far too
-- little damage to clear monsters on their own.
update public.class_roles set effects = effects || '{"dmg_pct": 0.10}' where id = 'guardian';
update public.class_roles set effects = effects || '{"dmg_pct": -0.05}' where id = 'shepherd';
update public.class_roles set effects = effects || '{"dmg_pct": 0.0}' where id = 'sage';
update public.class_roles set effects = effects || '{"def_pct": 0.0}' where id = 'warlord';
update public.class_roles set effects = effects || '{"hp_pct": 0.0}' where id = 'stalker';

-- ---------------------------------------------------------------------------
-- Which mechanic a hero has
-- ---------------------------------------------------------------------------
create or replace function public.cm_kind(cls text, p_role text) returns text
language sql immutable as $$
  select case p_role
    when 'guardian' then 'grit' when 'warlord' then 'momentum'
    when 'elementalist' then 'attune' when 'occultist' then 'hex'
    when 'marksman' then 'aim' when 'stalker' then 'opening'
    when 'shepherd' then 'grace' when 'purifier' then 'zeal'
    when 'striker' then 'chi' when 'sage' then 'harmony'
    when 'bonelord' then 'bone' when 'plaguebringer' then 'plague'
    when 'wildshaper' then 'wild' when 'grovewarden' then 'grove'
    when 'skald' then 'skald' when 'trickster' then 'trick'
    else null end
$$;

create or replace function public.cm_new(cls text, p_role text) returns jsonb
language sql immutable as $$
  select jsonb_strip_nulls(jsonb_build_object('k', public.cm_kind(cls, p_role), 'c', cls, 'n', 0))
$$;

create or replace function public.cm_i(cm jsonb, k text) returns int
language sql immutable as $$ select coalesce((cm ->> k)::numeric, 0)::int $$;

-- The form a skill puts a druid in (forms come with the Druid; harmless for everyone else).
create or replace function public.cm_form_for(cm jsonb, sk public.skills) returns text
language sql immutable as $$
  select case when cm ->> 'c' is distinct from 'druid' then coalesce(cm ->> 'form', 'human')
              when sk.fx ? 'form' then sk.fx ->> 'form'
              when sk.kind in ('magic', 'support') and coalesce(cm ->> 'form', 'human') in ('bear', 'wolf') then 'human'
              else coalesce(cm ->> 'form', 'human') end
$$;

-- Can the skill be used right now? Null = yes, else the reason.
create or replace function public.cm_refuse(cm jsonb, sk public.skills, turn int, hp numeric, maxhp numeric) returns text
language plpgsql immutable as $$
declare tf text;
begin
  if cm is null or jsonb_typeof(cm) <> 'object' then return null; end if;
  tf := public.cm_form_for(cm, sk);
  if tf <> coalesce(cm ->> 'form', 'human') and turn < public.cm_i(cm, 'lock') then
    return format('You changed form a moment ago: you can shift again in %s turn%s', public.cm_i(cm, 'lock') - turn,
                  case when public.cm_i(cm, 'lock') - turn = 1 then '' else 's' end);
  end if;
  if sk.fx ? 'finale' and (cm -> 'song') is null then return format('%s ends a song, and no song is playing', sk.name); end if;
  if coalesce((sk.fx ->> 'hp_cost')::numeric, 0) > 0 and hp <= maxhp * (sk.fx ->> 'hp_cost')::numeric then
    return format('%s costs %s%% of your life, and you do not have it to give', sk.name, round((sk.fx ->> 'hp_cost')::numeric * 100));
  end if;
  return null;
end $$;

-- How much harder the auto-pilot wants a skill right now (added to its order).
create or replace function public.cm_priority(cm jsonb, sk public.skills) returns numeric
language sql immutable as $$
  select case when cm is null then 0
    when sk.fx ? 'song' and (cm -> 'song') is null then 85
    when sk.fx ? 'finale' and public.cm_i(cm -> 'song', 'cres') >= 4 then 88
    when cm ->> 'k' = 'grit' and sk.mult > 0 and public.cm_i(cm, 'n') >= 5 then 70
    when cm ->> 'k' in ('chi', 'aim') and sk.mult > 0 and public.cm_i(cm, 'n') >= (case cm ->> 'k' when 'chi' then 5 else 3 end) then 70
    when cm ->> 'k' = 'momentum' and (sk.exec_below > 0 or sk.mult * sk.hits >= 2.5) and public.cm_i(cm, 'n') >= 4 then 60
    when cm ->> 'k' = 'attune' and sk.kind = 'magic' and sk.mult > 0 and cm ? 'el' and cm ->> 'el' <> sk.dmg_type then 50
    when cm ->> 'k' = 'harmony' and cm ->> 'h' = 'atk' and sk.mult = 0 then 40
    when cm ->> 'k' = 'grace' and sk.mult = 0 and (sk.heal_pct > 0 or sk.shield_pct > 0) then 30
    else 0 end
$$;

-- ---------------------------------------------------------------------------
-- Before a skill: refuse, shift form, and work out what the skill gains.
-- ctx: turn, hp, max, summons (how many of your summons stand)
-- Returns {cm, err?, log[]} with cm.cur = {m, cp, crit1, skill:true, riders[]}
-- ---------------------------------------------------------------------------
create or replace function public.cm_pre_skill(cm jsonb, sk public.skills, ctx jsonb) returns jsonb
language plpgsql immutable as $$
declare k text := cm ->> 'k'; n int := public.cm_i(cm, 'n'); m numeric := 1; cp numeric := 0; c1 boolean := false;
        rid jsonb := '[]'::jsonb; rnow jsonb := '[]'::jsonb; lg jsonb := '[]'::jsonb; dmg boolean := sk.mult > 0; err text; tf text; f0 text;
        turn int := coalesce((ctx ->> 'turn')::int, 0); song jsonb := cm -> 'song'; cres int;
begin
  err := public.cm_refuse(cm, sk, turn, coalesce((ctx ->> 'hp')::numeric, 1), coalesce((ctx ->> 'max')::numeric, 1));
  if err is not null then return jsonb_build_object('err', err, 'cm', cm); end if;

  -- Druid forms: the skill's form comes first, so the skill already fights in it.
  if cm ->> 'c' = 'druid' then
    f0 := coalesce(cm ->> 'form', 'human'); tf := public.cm_form_for(cm, sk);
    if tf <> f0 then
      cm := cm || jsonb_build_object('form', tf, 'lock', turn + 2);
      rnow := rnow || jsonb_build_array(jsonb_build_object('t', 'cleanse'));
      lg := lg || to_jsonb(case tf when 'bear' then 'You shift into a great bear.' when 'wolf' then 'You shift into a wolf.'
                                  when 'tree' then 'You root yourself and bark closes over your skin.' else 'You return to your own shape.' end
                           || ' Shifting sheds your bleeding, burning and poison.');
      if k = 'wild' and tf = 'bear' then rnow := rnow || jsonb_build_array(jsonb_build_object('t', 'shield', 'p', 0.15)); end if;
      if k = 'wild' and tf = 'wolf' then cm := cm || jsonb_build_object('cn', true); end if;
    end if;
  end if;

  -- Blood magic: the price is paid before the spell.
  if coalesce((sk.fx ->> 'hp_cost')::numeric, 0) > 0 then
    rnow := rnow || jsonb_build_array(jsonb_build_object('t', 'hp_cost', 'p', (sk.fx ->> 'hp_cost')::numeric));
  end if;
  -- Detonate: the oldest of your summons goes up with the spell.
  if sk.fx ? 'detonate' and coalesce((ctx ->> 'summons')::int, 0) > 0 then
    m := m * (1 + coalesce((sk.fx ->> 'detonate')::numeric, 0.6));
    rnow := rnow || jsonb_build_array(jsonb_build_object('t', 'unsummon'));
  end if;
  -- A Finale draws on the song it ends.
  if sk.fx ? 'finale' and song is not null then
    cres := public.cm_i(song, 'cres');
    m := m * (1 + 0.3 * cres);
    lg := lg || to_jsonb(format('The %s ends in a finale (crescendo %s: +%s%%).', song ->> 'name', cres, 30 * cres));
  end if;

  case k
    when 'grit' then
      if dmg and n >= 3 then
        m := m * (1 + 0.12 * n);
        rid := rid || jsonb_build_array(jsonb_build_object('t', 'shield', 'p', 0.03 * n));
        lg := lg || to_jsonb(format('You unleash %s Grit (+%s%% damage).', n, 12 * n));
        cm := cm || jsonb_build_object('n', 0);
      end if;
    when 'momentum' then
      if dmg and n > 0 and (sk.exec_below > 0 or sk.mult * greatest(1, sk.hits) >= 2.5) then
        m := m * (1 + 0.15 * n);
        lg := lg || to_jsonb(format('A finisher: your Momentum (%s) is spent (+%s%%).', n, 15 * n));
        cm := cm || jsonb_build_object('spend', true);
      end if;
    when 'attune' then
      if dmg and sk.kind = 'magic' then
        if cm ? 'el' and cm ->> 'el' <> sk.dmg_type then
          m := m * 1.3;
          rid := rid || jsonb_build_array(jsonb_build_object('t', 'react', 'from', cm ->> 'el', 'to', sk.dmg_type, 'mana', round(sk.mana * 0.5)));
        end if;
        cm := cm || jsonb_build_object('el', sk.dmg_type);
      end if;
    when 'hex' then
      if dmg and sk.exec_below > 0 and n > 0 then
        m := m * (1 + 0.25 * n);
        lg := lg || to_jsonb(format('You burn %s Hex into the blow (+%s%%).', n, 25 * n));
        cm := cm || jsonb_build_object('n', 0);
      end if;
    when 'aim' then
      if dmg and n > 0 then
        m := m * (1 + 0.2 * n); cp := 0.08 * n;
        lg := lg || to_jsonb(format('You take your time: %s Aim (+%s%% damage).', n, 20 * n));
        cm := cm || jsonb_build_object('n', 0);
      end if;
    when 'chi' then
      if dmg and n > 0 then
        m := m * (1 + 0.1 * n); c1 := n >= 5;
        lg := lg || to_jsonb(format('You pour %s Chi into it (+%s%%%s).', n, 10 * n, case when n >= 5 then ', a perfect strike' else '' end));
        cm := cm || jsonb_build_object('n', 0);
      end if;
    when 'harmony' then
      if dmg and cm ->> 'h' = 'sup' then m := m * 1.4; lg := lg || to_jsonb('In harmony: +40%.'::text); end if;
    else null;
  end case;
  return jsonb_build_object('cm', cm || jsonb_build_object('cur', jsonb_build_object('m', round(m, 4), 'cp', cp, 'c1', c1, 'sk', true,
                                                                                       'riders', rid)), 'now', rnow, 'log', lg);
end $$;

-- ---------------------------------------------------------------------------
-- One outgoing hit. ctx: basic (bool), dtype, magic (spell power ratio)
-- Returns {cm, m, crit}
-- ---------------------------------------------------------------------------
create or replace function public.cm_hit(cm jsonb, ctx jsonb) returns jsonb
language plpgsql volatile as $$
declare k text := cm ->> 'k'; n int := public.cm_i(cm, 'n'); m numeric := 1; crit boolean := false; cur jsonb := cm -> 'cur';
        form text := coalesce(cm ->> 'form', 'human'); dt text := coalesce(ctx ->> 'dtype', 'physical');
begin
  if cur is not null then
    m := m * coalesce((cur ->> 'm')::numeric, 1);
    if coalesce((cur ->> 'c1')::boolean, false) then crit := true; cm := jsonb_set(cm, '{cur,c1}', 'false'); end if;
    if random() < coalesce((cur ->> 'cp')::numeric, 0) then crit := true; end if;
  end if;
  if k = 'momentum' then m := m * (1 + 0.04 * n); end if;
  if k = 'hex' then m := m * (1 + 0.04 * n); end if;
  if k = 'opening' and n > 0 then
    crit := true; m := m * 1.15; cm := cm || jsonb_build_object('n', n - 1, 'used', public.cm_i(cm, 'used') + 1);
  end if;
  if coalesce((cm ->> 'cn')::boolean, false) then crit := true; cm := cm - 'cn'; end if;
  if form in ('bear', 'wolf') and dt = 'physical' then m := m * greatest(1, coalesce((ctx ->> 'magic')::numeric, 1)); end if;
  if form = 'bear' then m := m * 0.9;
  elsif form = 'wolf' then m := m * 1.2; if random() < 0.1 then crit := true; end if;
  elsif form = 'tree' and dt = 'physical' then m := m * 0.7;
  end if;
  return jsonb_build_object('cm', cm, 'm', round(m, 4), 'crit', crit);
end $$;

-- After an action. kind: 'basic' | 'skill' | 'guard'. landed = hits that landed. Returns {cm, riders[], log[]}
create or replace function public.cm_after(cm jsonb, kind text, sk public.skills, landed int) returns jsonb
language plpgsql immutable as $$
declare k text := cm ->> 'k'; n int := public.cm_i(cm, 'n'); rid jsonb := coalesce(cm -> 'cur' -> 'riders', '[]'::jsonb);
        lg jsonb := '[]'::jsonb; dmg boolean := kind = 'basic' or (kind = 'skill' and sk.mult > 0);
        sup boolean := kind = 'skill' and sk.mult = 0 and (sk.heal_pct > 0 or sk.shield_pct > 0 or sk.buff_k is not null or sk.mana_pct > 0);
        song jsonb; z int;
begin
  cm := cm - 'cur';
  case k
    when 'grit' then
      if kind = 'guard' or (kind = 'skill' and sk.guard) then cm := cm || jsonb_build_object('n', least(5, n + 2)); end if;
    when 'momentum' then
      if coalesce((cm ->> 'spend')::boolean, false) then cm := (cm - 'spend') || jsonb_build_object('n', 0);
      elsif dmg and landed > 0 then cm := cm || jsonb_build_object('n', least(5, n + 1)); end if;
    when 'hex' then
      if kind = 'skill' and (sk.kind = 'magic' or sk.weak_turns > 0 or sk.dot_turns > 0 or sk.summon is not null or sk.stun) and public.cm_i(cm, 'n') = n then
        cm := cm || jsonb_build_object('n', least(5, n + 1));
      end if;
    when 'chi' then
      if kind = 'basic' and landed > 0 then cm := cm || jsonb_build_object('n', least(5, n + landed)); end if;
    when 'zeal' then
      if kind = 'skill' and sk.mult > 0 and landed > 0 then
        z := n + 1;
        if z >= 4 then
          rid := rid || jsonb_build_array(jsonb_build_object('t', 'hit', 'm', 1.2, 'magic', true, 'dt', 'arcane', 'label', 'Your Zeal bursts: Purge hits'),
                                          jsonb_build_object('t', 'heal', 'p', 0.08));
          z := 0;
        end if;
        cm := cm || jsonb_build_object('n', z);
      end if;
    when 'harmony' then
      if sup and cm ->> 'h' = 'atk' then
        rid := rid || jsonb_build_array(jsonb_build_object('t', 'mana', 'p', 0.05));
        lg := lg || to_jsonb('In harmony: your support lands 40% stronger and you recover 5% mana.'::text);
      end if;
      if sup then cm := cm || jsonb_build_object('h', 'sup'); elsif dmg or kind = 'guard' then cm := cm || jsonb_build_object('h', 'atk'); end if;
    when 'skald' then
      if kind = 'basic' and landed > 0 and cm -> 'song' is not null then
        cm := jsonb_set(cm, '{song,cres}', to_jsonb(least(5, public.cm_i(cm -> 'song', 'cres') + 1)));
      end if;
    else null;
  end case;

  -- Skills that leave something behind (songs, blight, healing over time, raised dead).
  if kind = 'skill' then
    if sk.fx ? 'finale' then
      if sk.fx -> 'finale' <> 'true'::jsonb and jsonb_typeof(sk.fx -> 'finale') = 'object' then
        rid := rid || public.cm_song_riders(sk.fx -> 'finale', 1 + 0.3 * public.cm_i(cm -> 'song', 'cres'), sk.name, k);
      end if;
      cm := cm - 'song';
    end if;
    if sk.fx ? 'song' then
      song := cm -> 'song';
      if song is null or song ->> 'id' <> sk.id then
        cm := cm || jsonb_build_object('song', jsonb_build_object('id', sk.id, 'name', sk.name, 'p', sk.fx -> 'song', 'cres', 0));
        lg := lg || to_jsonb(format('You strike up %s.', sk.name));
      end if;
    end if;
    if sk.fx ? 'blight' then
      cm := cm || jsonb_build_object('bl', jsonb_build_object('n', least(6, public.cm_i(cm -> 'bl', 'n') + 1),
                                                           'p', greatest(coalesce((cm -> 'bl' ->> 'p')::numeric, 0), (sk.fx ->> 'blight')::numeric),
                                                           't', 4));
      lg := lg || to_jsonb(format('Blight takes hold (%s stack%s).', public.cm_i(cm -> 'bl', 'n'), case when public.cm_i(cm -> 'bl', 'n') = 1 then '' else 's' end));
    end if;
    if sk.fx ? 'hot' then
      rid := rid || jsonb_build_array(jsonb_build_object('t', 'hot', 'p', (sk.fx -> 'hot' ->> 0)::numeric, 'turns', (sk.fx -> 'hot' ->> 1)::int, 'party', sk.party));
    end if;
    if sk.summon is not null and cm ->> 'c' = 'necromancer' then
      rid := rid || jsonb_build_array(jsonb_build_object('t', 'raise', 'id', 'summon_' || sk.id, 'souls', public.cm_i(cm, 'so'),
                                                         'cap', case when k = 'bone' then 3 else 2 end, 'spend', k = 'bone'));
      if k = 'bone' then cm := cm || jsonb_build_object('so', 0); end if;
    end if;
  end if;
  return jsonb_build_object('cm', cm, 'riders', rid, 'log', lg);
end $$;

-- What a song (or a finale) does, scaled. Pulse keys: atk, crit, ward (party buffs), heal, mana, shield (party),
-- dmg + dt (to the foe), weak, charm (chance to make it miss).
create or replace function public.cm_song_riders(p jsonb, sc numeric, nm text, k text) returns jsonb
language plpgsql immutable as $$
declare r jsonb := '[]'::jsonb;
begin
  if p ? 'atk' then r := r || jsonb_build_array(jsonb_build_object('t', 'buff', 'k', 'atk', 'add', round((p ->> 'atk')::numeric * sc, 3), 'turns', 2, 'party', true, 'name', nm)); end if;
  if p ? 'crit' then r := r || jsonb_build_array(jsonb_build_object('t', 'buff', 'k', 'crit', 'add', round((p ->> 'crit')::numeric * sc, 3), 'turns', 2, 'party', true, 'name', nm)); end if;
  if p ? 'ward' then r := r || jsonb_build_array(jsonb_build_object('t', 'buff', 'k', 'ward', 'add', round((p ->> 'ward')::numeric * sc, 3), 'turns', 2, 'party', true, 'name', nm)); end if;
  if p ? 'heal' then r := r || jsonb_build_array(jsonb_build_object('t', 'heal', 'p', round((p ->> 'heal')::numeric * sc, 4), 'party', true)); end if;
  if p ? 'mana' then r := r || jsonb_build_array(jsonb_build_object('t', 'mana', 'p', round((p ->> 'mana')::numeric * sc, 4), 'party', true)); end if;
  if p ? 'shield' then r := r || jsonb_build_array(jsonb_build_object('t', 'shield', 'p', round((p ->> 'shield')::numeric * sc, 4), 'party', true)); end if;
  if p ? 'dmg' then r := r || jsonb_build_array(jsonb_build_object('t', 'dmg', 'm', round((p ->> 'dmg')::numeric * sc, 4), 'dt', coalesce(p ->> 'dt', 'arcane'),
                                                                     'label', nm)); end if;
  if p ? 'weak' then r := r || jsonb_build_array(jsonb_build_object('t', 'weak', 'p', least(0.6, round((p ->> 'weak')::numeric * sc, 3)), 'turns', 2)); end if;
  if p ? 'charm' or k = 'trick' then
    r := r || jsonb_build_array(jsonb_build_object('t', 'stun', 'p', least(0.5, round((coalesce((p ->> 'charm')::numeric, 0) + case when k = 'trick' then 0.1 else 0 end) * sc, 3)),
                                                   'why', 'charmed'));
  end if;
  return r;
end $$;

-- A blow landed on you (taken after armor; blk = blocked). Returns {cm, log[]}
create or replace function public.cm_hurt(cm jsonb, taken numeric, maxhp numeric, blk boolean) returns jsonb
language plpgsql immutable as $$
declare k text := cm ->> 'k'; n int := public.cm_i(cm, 'n'); lg jsonb := '[]'::jsonb;
begin
  if k = 'grit' and (taken > 0 or blk) then
    -- Riposte: every blow you take while you have Grit is answered (25% of your attack per Grit).
    if n > 0 then cm := cm || jsonb_build_object('rip', round(coalesce((cm ->> 'rip')::numeric, 0) + 0.25 * n, 2)); end if;
    cm := cm || jsonb_build_object('n', least(5, n + 1));
  end if;
  if k = 'momentum' and n > 0 and taken > maxhp * 0.12 then
    cm := cm || jsonb_build_object('n', 0); lg := lg || to_jsonb('The blow staggers you: your Momentum is lost.'::text);
  end if;
  if k = 'aim' and n > 0 and taken > 0 then cm := cm || jsonb_build_object('n', n - 1); end if;
  if k = 'opening' and blk then cm := cm || jsonb_build_object('n', least(2, n + 1)); end if;
  return jsonb_build_object('cm', cm, 'log', lg);
end $$;

-- What you take, as a multiplier (Grit, forms).
create or replace function public.cm_taken(cm jsonb) returns numeric
language sql immutable as $$
  select (case when cm ->> 'k' = 'grit' then 1 - 0.03 * public.cm_i(cm, 'n') else 1 end)
       * (case coalesce(cm ->> 'form', 'human') when 'bear' then 0.75 when 'wolf' then 1.1 when 'tree' then 0.85 else 1 end)
$$;

create or replace function public.cm_dodged(cm jsonb) returns jsonb
language sql immutable as $$
  select case cm ->> 'k' when 'opening' then cm || jsonb_build_object('n', least(2, public.cm_i(cm, 'n') + 1))
                         when 'chi' then cm || jsonb_build_object('n', least(5, public.cm_i(cm, 'n') + 1))
                         else cm end
$$;

-- The end of your own turn. ctx: turn, far (3+ steps away, or in a group), summons, silenced.
-- Returns {cm, riders[], log[]}
create or replace function public.cm_tick(cm jsonb, ctx jsonb) returns jsonb
language plpgsql immutable as $$
declare k text := cm ->> 'k'; n int := public.cm_i(cm, 'n'); rid jsonb := '[]'::jsonb; lg jsonb := '[]'::jsonb;
        song jsonb := cm -> 'song'; bl jsonb := cm -> 'bl'; hot jsonb := cm -> 'hot'; sc numeric; turn int := coalesce((ctx ->> 'turn')::int, 0);
begin
  if public.cm_i(cm, 'tt') >= turn then return jsonb_build_object('cm', cm, 'riders', rid, 'log', lg); end if;
  cm := cm || jsonb_build_object('tt', turn);
  if k = 'aim' and coalesce((ctx ->> 'far')::boolean, false) and n < 3 then cm := cm || jsonb_build_object('n', n + 1); end if;
  if cm ->> 'c' = 'necromancer' and (coalesce((ctx ->> 'summons')::int, 0) > 0 or bl is not null) and public.cm_i(cm, 'so') < 6 then
    cm := cm || jsonb_build_object('so', public.cm_i(cm, 'so') + 1);
  end if;
  if bl is not null then
    rid := rid || jsonb_build_array(jsonb_build_object('t', 'dmg', 'm', round(public.cm_i(bl, 'n') * (bl ->> 'p')::numeric, 4), 'dt', 'poison',
                                                       'magic', true, 'label', format('Blight (%s)', public.cm_i(bl, 'n'))));
    if public.cm_i(bl, 't') <= 1 then cm := cm - 'bl'; lg := lg || to_jsonb('Your blight burns out.'::text);
    else cm := jsonb_set(cm, '{bl,t}', to_jsonb(public.cm_i(bl, 't') - 1)); end if;
  end if;
  if hot is not null then
    rid := rid || jsonb_build_array(jsonb_build_object('t', 'heal', 'p', (hot ->> 'p')::numeric, 'why', 'regrowth'));
    if public.cm_i(hot, 't') <= 1 then cm := cm - 'hot'; else cm := jsonb_set(cm, '{hot,t}', to_jsonb(public.cm_i(hot, 't') - 1)); end if;
  end if;
  if cm ->> 'form' = 'tree' then rid := rid || jsonb_build_array(jsonb_build_object('t', 'heal', 'p', 0.03, 'why', 'roots')); end if;
  if song is not null then
    if coalesce((ctx ->> 'silenced')::boolean, false) then
      cm := cm - 'song'; lg := lg || to_jsonb(format('Your %s breaks off.', song ->> 'name'));
    else
      sc := 1 + 0.2 * public.cm_i(song, 'cres');
      rid := rid || public.cm_song_riders(song -> 'p', sc, song ->> 'name', k);
      cm := jsonb_set(cm, '{song,cres}', to_jsonb(least(5, public.cm_i(song, 'cres') + 1)));
    end if;
  end if;
  return jsonb_build_object('cm', cm, 'riders', rid, 'log', lg);
end $$;

-- A foe fell (pack member, split, or the last one). Souls for a necromancer.
create or replace function public.cm_kill(cm jsonb) returns jsonb
language sql immutable as $$
  select case when cm ->> 'c' = 'necromancer' then cm || jsonb_build_object('so', least(6, public.cm_i(cm, 'so') + 1)) else cm end
$$;

-- What the client shows: name, stacks, cap, and a short line.
create or replace function public.cm_label(cm jsonb) returns jsonb
language sql immutable as $$
  select case cm ->> 'k'
    when 'grit' then jsonb_build_object('name', 'Grit', 'n', public.cm_i(cm, 'n'), 'max', 5)
    when 'momentum' then jsonb_build_object('name', 'Momentum', 'n', public.cm_i(cm, 'n'), 'max', 5)
    when 'hex' then jsonb_build_object('name', 'Hex', 'n', public.cm_i(cm, 'n'), 'max', 5)
    when 'aim' then jsonb_build_object('name', 'Aim', 'n', public.cm_i(cm, 'n'), 'max', 3)
    when 'opening' then jsonb_build_object('name', 'Opening', 'n', public.cm_i(cm, 'n'), 'max', 2)
    when 'zeal' then jsonb_build_object('name', 'Zeal', 'n', public.cm_i(cm, 'n'), 'max', 4)
    when 'chi' then jsonb_build_object('name', 'Chi', 'n', public.cm_i(cm, 'n'), 'max', 5)
    else null end
$$;

-- ===========================================================================
-- Solo and party fights (battles)
-- ===========================================================================
create or replace function public.b_cm(b public.battles) returns jsonb
language sql immutable as $$ select case when jsonb_typeof(b.h_state -> 'cm') = 'object' then b.h_state -> 'cm' end $$;

create or replace function public.b_cm_set(b public.battles, cm jsonb) returns public.battles
language plpgsql immutable as $$
begin
  b.h_state := coalesce(b.h_state, '{}'::jsonb) || jsonb_build_object('cm', cm);
  return b;
end $$;

create or replace function public.b_summons(b public.battles) returns int
language sql immutable as $$
  select count(*)::int from jsonb_array_elements(coalesce(b.pets, '[]'::jsonb)) p where p ->> 'kind' = 'summon'
$$;

-- Damage straight to the foe (songs, blight): resistances count, no critical hits.
create or replace function public.cm_m_dmg(b public.battles, amt numeric, dt text, label text) returns public.battles
language plpgsql security definer set search_path = public as $$
declare r numeric := public.m_res(b, dt); dmg int;
begin
  if b.status <> 'active' or b.monster_hp <= 0 then return b; end if;
  dmg := least(b.monster_hp, greatest(1, round(least(1e9, amt * (1 - r))))::int);
  if public.ms_has(b.m_state, 'unbreakable') then dmg := least(dmg, greatest(1, ceil(b.monster_max_hp * 0.12))::int); end if;
  b.dmg_dealt := least(2000000000, b.dmg_dealt::bigint + dmg)::int;
  b.monster_hp := b.monster_hp - dmg;
  b.log := b.log || public.log_entry(b.turn, 'pet', format('%s: %s%s%s.', label, dmg, public.dmg_word(dt), public.res_note(r)));
  if b.monster_hp <= 0 then b := public.battle_m_down(b); end if;
  return b;
end $$;

-- Carry out riders on a solo/party battle.
create or replace function public.cm_apply(b public.battles, rid jsonb) returns public.battles
language plpgsql security definer set search_path = public as $$
declare x jsonb; a public.battles; h int; got int; t text; hp numeric := 1 + public.hn(b, 'heal_pow'); pw numeric;
        oldest int; p jsonb; nm text;
begin
  for x in select * from jsonb_array_elements(coalesce(rid, '[]'::jsonb)) loop
    t := x ->> 't';
    if t = 'heal' then
      h := least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * (x ->> 'p')::numeric * hp))::int;
      if h > 0 and b.hero_hp > 0 then
        b.hero_hp := b.hero_hp + h;
        b.log := b.log || public.log_entry(b.turn, 'hero', format(case x ->> 'why' when 'regrowth' then 'Regrowth mends you (+%s HP).'
                                                                       when 'roots' then 'Your roots drink deep (+%s HP).' else 'You recover %s HP.' end, h));
      end if;
    elsif t = 'hp_cost' then
      h := least(b.hero_hp - 1, round(b.hero_max_hp * (x ->> 'p')::numeric))::int;
      if h > 0 then
        b.hero_hp := b.hero_hp - h;
        b.log := b.log || public.log_entry(b.turn, 'hero', format('You pay %s HP in blood.', h));
      end if;
    elsif t = 'shield' then
      b.shield := least(1000000000, b.shield::bigint + round(b.hero_max_hp * (x ->> 'p')::numeric * hp))::int;
    elsif t = 'mana' then
      got := least(b.max_mana - b.mana, round(b.max_mana * (x ->> 'p')::numeric))::int;
      if got > 0 then b.mana := b.mana + got; end if;
    elsif t = 'buff' then
      b := public.battle_add_buff(b, x ->> 'k', (x ->> 'add')::numeric, (x ->> 'turns')::int, x ->> 'name');
    elsif t = 'hit' then
      if b.status = 'active' then
        pw := case when coalesce((x ->> 'magic')::boolean, false) then coalesce((b.hero ->> 'magic')::numeric, 1) else 1 end;
        b := public.battle_hit(b, (x ->> 'm')::numeric * pw, false, x ->> 'label', x ->> 'dt');
      end if;
    elsif t = 'dmg' then
      pw := case when coalesce((x ->> 'magic')::boolean, false) then coalesce((b.hero ->> 'magic')::numeric, 1) else 1 end;
      b := public.cm_m_dmg(b, public.hn(b, 'atk') * (x ->> 'm')::numeric * pw, x ->> 'dt', x ->> 'label');
    elsif t = 'weak' then
      if b.status = 'active' then
        b.m_weak_turns := greatest(b.m_weak_turns, (x ->> 'turns')::int);
        b.m_weak_pct := greatest(b.m_weak_pct, (x ->> 'p')::numeric);
      end if;
    elsif t = 'stun' then
      if b.status = 'active' and not b.stunned and random() < (x ->> 'p')::numeric then
        b.stunned := true;
        b.log := b.log || public.log_entry(b.turn, 'hero', format('%s is %s: it will miss its next attack.', public.mthe(b), coalesce(x ->> 'why', 'stunned')));
      end if;
    elsif t = 'cleanse' then
      b.h_state := coalesce(b.h_state, '{}'::jsonb) - 'bleed' - 'burn' - 'poison';
    elsif t = 'react' then
      if b.status = 'active' then
        if x ->> 'to' = 'fire' then
          if b.dot_turns <= 0 then
            b.dot_dmg := greatest(1, round(least(1e9, public.hn(b, 'atk') * 0.3 * coalesce((b.hero ->> 'magic')::numeric, 1))))::int;
            b.dot_turns := 2; b.dot_type := 'fire';
          end if;
          nm := 'it catches fire';
        elsif x ->> 'to' = 'frost' then
          b.m_weak_turns := greatest(b.m_weak_turns, 2); b.m_weak_pct := greatest(b.m_weak_pct, 0.15);
          nm := 'it is chilled (15% weaker for 2 turns)';
        elsif x ->> 'to' = 'lightning' then
          if random() < 0.35 and not b.stunned then b.stunned := true; nm := 'it is stunned'; else nm := 'sparks fly'; end if;
        else
          got := least(b.max_mana - b.mana, coalesce((x ->> 'mana')::int, 0));
          b.mana := b.mana + greatest(0, got);
          nm := format('you recover %s mana', greatest(0, got));
        end if;
        b.log := b.log || public.log_entry(b.turn, 'hero', format('Reaction (%s into %s): +30%%, %s.', x ->> 'from', x ->> 'to', nm));
      end if;
    elsif t = 'hot' then
      b := public.b_cm_set(b, coalesce(public.b_cm(b), '{}'::jsonb) || jsonb_build_object('hot', jsonb_build_object('p', x -> 'p', 't', x -> 'turns')));
      if coalesce((x ->> 'party')::boolean, false) and b.group_id is not null then
        for a in select * from public.battles where group_id = b.group_id and id <> b.id and status = 'active' for update loop
          a.h_state := coalesce(a.h_state, '{}'::jsonb) || jsonb_build_object('cm', coalesce(public.b_cm(a), '{}'::jsonb)
                       || jsonb_build_object('hot', jsonb_build_object('p', x -> 'p', 't', x -> 'turns')));
          update public.battles set h_state = a.h_state where id = a.id;
        end loop;
      end if;
    elsif t = 'unsummon' then
      select (e.i - 1)::int, e.p into oldest, p from jsonb_array_elements(coalesce(b.pets, '[]'::jsonb)) with ordinality e(p, i)
       where e.p ->> 'kind' = 'summon' order by e.i limit 1;
      if oldest is not null then
        b.pets := b.pets - oldest;
        b.log := b.log || public.log_entry(b.turn, 'pet', format('Your %s bursts apart in a spray of bone.', p ->> 'name'));
      end if;
    elsif t = 'raise' then
      -- Too many raised dead: the oldest crumble.
      while public.b_summons(b) > (x ->> 'cap')::int loop
        select (e.i - 1)::int into oldest from jsonb_array_elements(b.pets) with ordinality e(p, i) where e.p ->> 'kind' = 'summon' order by e.i limit 1;
        b.pets := b.pets - oldest;
      end loop;
      if coalesce((x ->> 'spend')::boolean, false) and (x ->> 'souls')::int > 0 then
        select (e.i - 1)::int into oldest from jsonb_array_elements(b.pets) with ordinality e(p, i) where e.p ->> 'id' = x ->> 'id' limit 1;
        if oldest is not null then
          b.pets := jsonb_set(b.pets, array[oldest::text], (b.pets -> oldest)
                    || jsonb_build_object('power', round((b.pets -> oldest ->> 'power')::numeric * (1 + 0.15 * (x ->> 'souls')::int), 4),
                                          'turns', (b.pets -> oldest ->> 'turns')::int + (x ->> 'souls')::int,
                                          'max_turns', (b.pets -> oldest ->> 'turns')::int + (x ->> 'souls')::int));
          b.log := b.log || public.log_entry(b.turn, 'pet', format('You feed it %s soul%s: +%s%% power, +%s turn%s.', x ->> 'souls',
            case when (x ->> 'souls')::int = 1 then '' else 's' end, 15 * (x ->> 'souls')::int, x ->> 'souls', case when (x ->> 'souls')::int = 1 then '' else 's' end));
        end if;
      end if;
    end if;
    -- Party reach for heals, shields, mana and buffs.
    if t in ('heal', 'shield', 'mana', 'buff') and coalesce((x ->> 'party')::boolean, false) and b.group_id is not null then
      for a in select * from public.battles where group_id = b.group_id and id <> b.id and status = 'active' for update loop
        if t = 'heal' then
          h := least(a.hero_max_hp - a.hero_hp, round(a.hero_max_hp * (x ->> 'p')::numeric * hp))::int;
          a.hero_hp := a.hero_hp + greatest(0, h);
        elsif t = 'shield' then
          a.shield := least(1000000000, a.shield::bigint + round(a.hero_max_hp * (x ->> 'p')::numeric * hp))::int;
        elsif t = 'mana' then
          a.mana := a.mana + greatest(0, least(a.max_mana - a.mana, round(a.max_mana * (x ->> 'p')::numeric))::int);
        else
          a := public.battle_add_buff(a, x ->> 'k', (x ->> 'add')::numeric, (x ->> 'turns')::int, x ->> 'name');
        end if;
        update public.battles set hero_hp = a.hero_hp, shield = a.shield, mana = a.mana, hero = a.hero where id = a.id;
      end loop;
    end if;
  end loop;
  return b;
end $$;

create or replace function public.cm_log(b public.battles, lg jsonb) returns public.battles
language plpgsql immutable as $$
declare x text;
begin
  for x in select jsonb_array_elements_text(coalesce(lg, '[]'::jsonb)) loop
    b.log := b.log || public.log_entry(b.turn, 'hero', x);
  end loop;
  return b;
end $$;

-- Every new fight starts with the hero's mechanic.
create or replace function public.battle_cm_on_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare c record;
begin
  if new.character_id is null or new.hero is null or jsonb_typeof(new.hero) <> 'object' then return new; end if;
  select class, role into c from public.characters where id = new.character_id;
  new.hero := new.hero || jsonb_build_object('role', c.role);
  if c.class is not null and (public.cm_kind(c.class, c.role) is not null or c.class in ('necromancer', 'druid', 'bard')) then
    new.h_state := coalesce(new.h_state, '{}'::jsonb) || jsonb_build_object('cm', public.cm_new(c.class, c.role));
  end if;
  return new;
end $$;
-- Named to run after battle_range_init, which starts h_state afresh.
drop trigger if exists battle_cm_on_insert on public.battles;
drop trigger if exists battle_zz_cm_on_insert on public.battles;
create trigger battle_zz_cm_on_insert before insert on public.battles for each row execute function public.battle_cm_on_insert();

-- ---------------------------------------------------------------------------
-- Wrappers. The old bodies keep working under a _v0170 name.
-- ---------------------------------------------------------------------------
do $$
begin
  if to_regprocedure('public.battle_hit_v0170(public.battles, numeric, boolean, text, text)') is null then
    alter function public.battle_hit(public.battles, numeric, boolean, text, text) rename to battle_hit_v0170;
  end if;
  if to_regprocedure('public.battle_hurt_v0170(public.battles, numeric, text, boolean)') is null then
    alter function public.battle_hurt(public.battles, numeric, text, boolean) rename to battle_hurt_v0170;
  end if;
  if to_regprocedure('public.battle_act_core_v0170(public.battles, text)') is null then
    alter function public.battle_act_core(public.battles, text) rename to battle_act_core_v0170;
  end if;
  if to_regprocedure('public.battle_monster_turn_v0170(public.battles)') is null then
    alter function public.battle_monster_turn(public.battles) rename to battle_monster_turn_v0170;
  end if;
  if to_regprocedure('public.battle_monster_strike_v0170(public.battles)') is null then
    alter function public.battle_monster_strike(public.battles) rename to battle_monster_strike_v0170;
  end if;
  if to_regprocedure('public.battle_m_down_v0170(public.battles)') is null then
    alter function public.battle_m_down(public.battles) rename to battle_m_down_v0170;
  end if;
  if to_regprocedure('public.pvp_hit_v0170(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)') is null then
    alter function public.pvp_hit(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean) rename to pvp_hit_v0170;
  end if;
  if to_regprocedure('public.pvp_use_skill_v0170(public.pvp_fights, integer, integer, public.skills)') is null then
    alter function public.pvp_use_skill(public.pvp_fights, integer, integer, public.skills) rename to pvp_use_skill_v0170;
  end if;
  if to_regprocedure('public.pvp_do_v0170(public.pvp_fights, integer, text, integer)') is null then
    alter function public.pvp_do(public.pvp_fights, integer, text, integer) rename to pvp_do_v0170;
  end if;
  if to_regprocedure('public.pvp_turn_over_v0170(public.pvp_fights, integer)') is null then
    alter function public.pvp_turn_over(public.pvp_fights, integer) rename to pvp_turn_over_v0170;
  end if;
  if to_regprocedure('public.pvp_fighter_live_v0170(uuid, text)') is null then
    alter function public.pvp_fighter_live(uuid, text) rename to pvp_fighter_live_v0170;
  end if;
end $$;

create or replace function public.battle_hit(b public.battles, mult numeric, force_crit boolean, label text, dtype text default 'physical')
returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); r jsonb;
begin
  if cm is null then return public.battle_hit_v0170(b, mult, force_crit, label, dtype); end if;
  r := public.cm_hit(cm, jsonb_build_object('dtype', coalesce(dtype, 'physical'), 'magic', coalesce((b.hero ->> 'magic')::numeric, 1)));
  b := public.b_cm_set(b, r -> 'cm');
  return public.battle_hit_v0170(b, mult * (r ->> 'm')::numeric, force_crit or (r ->> 'crit')::boolean, label, dtype);
end $$;

create or replace function public.battle_hurt(b public.battles, raw numeric, dt text, p_kill boolean default true)
returns public.battles language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); r jsonb; so int; h int;
begin
  if cm is null then return public.battle_hurt_v0170(b, raw, dt, p_kill); end if;
  b := public.battle_hurt_v0170(b, raw * public.cm_taken(cm), dt, p_kill);
  r := public.cm_hurt(public.b_cm(b), coalesce((b.h_state ->> 'last')::numeric, 0) + coalesce((b.h_state ->> 'soak')::numeric, 0), b.hero_max_hp,
                      coalesce((b.h_state ->> 'blk')::boolean, false));
  b := public.b_cm_set(b, r -> 'cm');
  b := public.cm_log(b, r -> 'log');
  -- Undying (Necromancer): a killing blow, 3+ souls, once a fight.
  cm := public.b_cm(b);
  if b.hero_hp <= 0 and cm ->> 'c' = 'necromancer' and public.cm_i(cm, 'so') >= 3 and not coalesce((cm ->> 'und')::boolean, false) then
    so := public.cm_i(cm, 'so');
    h := greatest(1, round(b.hero_max_hp * 0.06 * so))::int;
    b.hero_hp := h;
    b := public.b_cm_set(b, cm || jsonb_build_object('so', 0, 'und', true));
    b.log := b.log || public.log_entry(b.turn, 'hero', format('Undying: you refuse to fall. %s souls burn to hold you here (+%s HP).', so, h));
  end if;
  return b;
end $$;

create or replace function public.battle_m_down(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b);
begin
  if cm is not null and cm ->> 'c' = 'necromancer' then b := public.b_cm_set(b, public.cm_kill(cm)); end if;
  return public.battle_m_down_v0170(b);
end $$;

-- The monster's strike: a dodge feeds Openings and Chi.
create or replace function public.battle_monster_strike(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare n0 int := jsonb_array_length(b.log); d int; cm jsonb;
begin
  b := public.battle_monster_strike_v0170(b);
  cm := public.b_cm(b);
  -- Grit: the blows you took are answered now, from within reach.
  if cm is not null and coalesce((cm ->> 'rip')::numeric, 0) > 0 then
    b := public.b_cm_set(b, cm - 'rip');
    if b.status = 'active' and (b.group_id is not null or public.in_melee(b)) then
      b := public.battle_hit_v0170(b, least(2.5, (cm ->> 'rip')::numeric), false, 'Riposte: you answer the blow and hit', 'physical');
    end if;
    cm := public.b_cm(b);
  end if;
  if cm is not null and cm ->> 'k' in ('opening', 'chi') then
    select count(*) into d from jsonb_array_elements(b.log) with ordinality e(x, i)
     where e.i > n0 and e.x ->> 'x' like '%You dodge.';
    for i in 1 .. coalesce(d, 0) loop cm := public.cm_dodged(cm); end loop;
    b := public.b_cm_set(b, cm);
  end if;
  return b;
end $$;

-- The end of the hero's turn: songs, blight, Aim, regrowth.
create or replace function public.cm_turn_end(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); r jsonb;
begin
  if cm is null or b.status <> 'active' then return b; end if;
  r := public.cm_tick(cm, jsonb_build_object('turn', b.turn, 'far', b.group_id is not null or b.distance >= 3, 'summons', public.b_summons(b),
                                              'silenced', public.hs_n(b, 'silence') > 0 or public.hs_n(b, 'daze') > 0));
  b := public.b_cm_set(b, r -> 'cm');
  b := public.cm_log(b, r -> 'log');
  return public.cm_apply(b, r -> 'riders');
end $$;

create or replace function public.battle_monster_turn(b public.battles) returns public.battles
language plpgsql security definer set search_path = public as $$
begin
  b := public.cm_turn_end(b);
  return public.battle_monster_turn_v0170(b);
end $$;

-- Basic attacks and Defend feed the mechanic; skills go through battle_use_skill.
create or replace function public.battle_act_core(b public.battles, act text) returns public.battles
language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.b_cm(b); h0 int; r jsonb; basic boolean;
begin
  if cm is null or not (act in ('attack', 'guard', 'defend')) then return public.battle_act_core_v0170(b, act); end if;
  if act <> 'attack' then
    -- Defend hardens you before the monster answers.
    r := public.cm_after(cm, 'guard', null, 0);
    b := public.b_cm_set(b, r -> 'cm');
    return public.battle_act_core_v0170(b, act);
  end if;
  basic := not coalesce((b.hero -> 'gear' ->> 'no_attack')::boolean, false)
           and (b.group_id is not null or b.distance <= public.hero_reach(b));
  if not basic then return public.battle_act_core_v0170(b, act); end if;
  if cm ->> 'k' = 'harmony' and cm ->> 'h' = 'sup' then
    b := public.b_cm_set(b, cm || jsonb_build_object('cur', jsonb_build_object('m', 1.4)));
    b.log := b.log || public.log_entry(b.turn, 'hero', 'In harmony: +40%.');
  end if;
  h0 := b.hits;
  b := public.battle_act_core_v0170(b, act);
  if public.b_cm(b) is not null then
    r := public.cm_after(public.b_cm(b), 'basic', null, greatest(0, b.hits - h0));
    b := public.b_cm_set(b, r -> 'cm');
    b := public.cm_log(b, r -> 'log');
    b := public.cm_apply(b, r -> 'riders');
  end if;
  return b;
end $$;

-- Skills: the mechanic before (refuse, shift, spend) and after (build, songs, blight, summons, Grace).
create or replace function public.battle_use_skill(b public.battles, sk public.skills)
returns public.battles language plpgsql security definer set search_path = public as $$
declare hp numeric; extra int; a public.battles; n int := 0; h int; got int; cm jsonb := public.b_cm(b); pre jsonb; post jsonb;
        hits0 int := b.hits; hp0 int; raw numeric; over numeric; gr int; k text := cm ->> 'k'; hm numeric := 1; sup boolean;
begin
  if cm is not null then
    pre := public.cm_pre_skill(cm, sk, jsonb_build_object('turn', b.turn, 'hp', b.hero_hp, 'max', b.hero_max_hp, 'summons', public.b_summons(b)));
    if pre ? 'err' then raise exception '%', pre ->> 'err'; end if;
    b := public.b_cm_set(b, pre -> 'cm');
    b := public.cm_log(b, pre -> 'log');
    -- Blood is paid and forms shift before the skill lands.
    b := public.cm_apply(b, pre -> 'now');
    sup := sk.mult = 0 and (sk.heal_pct > 0 or sk.shield_pct > 0 or sk.buff_k is not null or sk.mana_pct > 0);
    if k = 'harmony' and sup and cm ->> 'h' = 'atk' then hm := 1.4; end if;
    if coalesce(cm ->> 'form', 'human') = 'tree' or coalesce(pre -> 'cm' ->> 'form', '') = 'tree' then hm := hm * 1.3; end if;
  end if;
  hp0 := b.hero_hp;
  b := public.battle_use_skill_core(b, sk);
  hp := public.perk_bonus(b.character_id, 'heal_power') + (hm - 1);
  -- Healing power tops up what the skill already healed and shielded.
  if hp > 0 and sk.heal_pct > 0 then
    extra := least(b.hero_max_hp - b.hero_hp, round(b.hero_max_hp * sk.heal_pct * hp)::int);
    if extra > 0 then b.hero_hp := b.hero_hp + extra; end if;
  end if;
  if hp > 0 and sk.shield_pct > 0 then
    b.shield := least(1000000000, b.shield::bigint + round(b.hero_max_hp::numeric * sk.shield_pct * hp))::int;
  end if;
  -- Grace (Shepherd): healing past full becomes a shield.
  if k = 'grace' and sk.heal_pct > 0 then
    raw := b.hero_max_hp * sk.heal_pct * (1 + public.hn(b, 'heal_pow') + greatest(0, hp));
    over := raw - (b.hero_hp - hp0);
    gr := greatest(0, least(round(over * 0.6), round(b.hero_max_hp * 0.3) - b.shield))::int;
    if gr > 0 then
      b.shield := b.shield + gr;
      b.log := b.log || public.log_entry(b.turn, 'hero', format('Grace: the healing you did not need becomes a shield of %s.', gr));
    end if;
  end if;
  -- Atonement (Shepherd): every prayer that heals or shields also strikes the foe.
  if k = 'grace' and sk.mult = 0 and (sk.heal_pct > 0 or sk.shield_pct > 0) and b.status = 'active' then
    b := public.cm_m_dmg(b, public.hn(b, 'atk') * coalesce((b.hero ->> 'magic')::numeric, 1) * 1.5, 'arcane', 'Atonement: the light strikes it');
  end if;
  if sk.buff_k is not null and sk.buff_turns > 0 then
    b := public.battle_add_buff(b, sk.buff_k, sk.buff_add, sk.buff_turns, sk.name);
    b.log := b.log || public.log_entry(b.turn, 'hero', format('%s: %s for %s turns.', sk.name,
      case sk.buff_k when 'atk' then format('+%s%% attack', round(sk.buff_add * 100))
                     when 'crit' then format('+%s%% critical hit chance', round(sk.buff_add * 100))
                     else format('+%s%% to every resistance', round(sk.buff_add * 100)) end, sk.buff_turns));
  end if;
  if sk.party and b.group_id is not null then
    for a in select * from public.battles where group_id = b.group_id and id <> b.id and status = 'active' for update loop
      if sk.heal_pct > 0 then
        raw := a.hero_max_hp * sk.heal_pct * (1 + hp);
        h := least(a.hero_max_hp - a.hero_hp, round(raw)::int);
        a.hero_hp := a.hero_hp + greatest(0, h);
        if k = 'grace' then
          a.shield := a.shield + greatest(0, least(round((raw - greatest(0, h)) * 0.6), round(a.hero_max_hp * 0.3) - a.shield))::int;
        end if;
      end if;
      if sk.shield_pct > 0 then
        a.shield := least(1000000000, a.shield::bigint + round(a.hero_max_hp::numeric * sk.shield_pct * (1 + hp)))::int;
      end if;
      if sk.mana_pct > 0 then
        got := least(a.max_mana - a.mana, round(a.max_mana * sk.mana_pct)::int);
        a.mana := a.mana + greatest(0, got);
      end if;
      if sk.buff_k is not null and sk.buff_turns > 0 then
        a := public.battle_add_buff(a, sk.buff_k, sk.buff_add, sk.buff_turns, sk.name);
      end if;
      update public.battles set hero_hp = a.hero_hp, shield = a.shield, mana = a.mana, hero = a.hero where id = a.id;
      n := n + 1;
    end loop;
    if n > 0 then
      b.log := b.log || public.log_entry(b.turn, 'hero', format('%s reaches %s %s of your party.', sk.name, n,
                                                               case when n = 1 then 'other member' else 'other members' end));
    end if;
  end if;
  if public.b_cm(b) is not null then
    post := public.cm_after(public.b_cm(b), 'skill', sk, greatest(0, b.hits - hits0));
    b := public.b_cm_set(b, post -> 'cm');
    b := public.cm_log(b, post -> 'log');
    b := public.cm_apply(b, post -> 'riders');
  end if;
  return b;
end $$;
revoke execute on function public.battle_use_skill(public.battles, public.skills) from public, anon, authenticated;

-- The auto-pilot: skips skills the mechanic refuses, and knows when a mechanic wants a skill.
create or replace function public.pick_skill(b public.battles) returns text
language sql stable security definer set search_path = public as $$
  select s.id from public.battle_skills(b) s
   where coalesce((b.skill_cds ->> s.id)::int, 0) = 0
     and (b.group_id is not null or public.skill_in_reach(b, s.kind))
     and s.mana <= b.mana
     and public.cm_refuse(public.b_cm(b), s, b.turn, b.hero_hp, b.hero_max_hp) is null
     and (coalesce((s.fx ->> 'hp_cost')::numeric, 0) = 0 or b.hero_hp > b.hero_max_hp * 0.45)
     and (not s.fx ? 'song' or public.b_cm(b) -> 'song' is null or public.b_cm(b) -> 'song' ->> 'id' <> s.id)
     and (not s.fx ? 'finale' or public.cm_i(public.b_cm(b) -> 'song', 'cres') >= 3 or b.monster_hp < b.monster_max_hp * 0.2)
     and (s.heal_pct = 0 or s.mult > 0 or b.hero_hp < b.hero_max_hp * 0.5 or public.b_cm(b) ->> 'k' = 'grace')
     and (s.mana_pct = 0 or b.mana < b.max_mana * 0.4)
     and (s.weak_turns = 0 or s.mult > 0 or b.m_weak_turns = 0)
     and (s.shield_pct = 0 or s.mult > 0 or (b.shield = 0 and b.hero_hp < b.hero_max_hp * 0.8) or public.b_cm(b) ->> 'k' = 'grace')
     and (s.dot_turns = 0 or s.mult > 0 or b.dot_turns = 0 or s.summon is not null)
     and (s.summon is null or not exists (select 1 from jsonb_array_elements(b.pets) p where p ->> 'id' = 'summon_' || s.id))
     and (not s.fx ? 'hot' or public.b_cm(b) -> 'hot' is null)
     and (not s.guard or public.m_heavy_now(b)
                       or b.hero_hp < b.hero_max_hp * 0.35)
   order by
     case when s.heal_pct > 0 and b.hero_hp < b.hero_max_hp * 0.5 then 100
          when s.guard and public.m_heavy_now(b) then 95
          when s.exec_below > 0 and b.monster_hp < b.monster_max_hp * s.exec_below then 90
          when s.mana_pct > 0 then 80
          else public.cm_priority(public.b_cm(b), s) end desc,
     (s.mult * s.hits * case when s.kind = 'magic' then coalesce((b.hero ->> 'magic')::numeric, 1)
                             else coalesce((b.hero ->> 'skill_power')::numeric, 1) end
       * case when s.crit then 2 else 1 end
       + case when s.stun then 0.4 else 0 end + s.weak_pct + s.dot_pct * s.dot_turns * 0.5
       + case when s.summon is not null then s.dot_pct * s.dot_turns * 0.5 else 0 end
       + coalesce((s.fx ->> 'blight')::numeric, 0) * 6)
       * (1 - public.m_res(b, s.dmg_type)) desc
   limit 1
$$;

-- Party fights: the hero's turn ends when the swings run out (songs, blight, Aim tick then).
create or replace function public.party_hero_act(g public.party_fights, b public.battles, act text)
returns public.party_fights language plpgsql security definer set search_path = public as $$
declare n0 int;
begin
  b := public.party_pull(b, g);
  n0 := jsonb_array_length(b.log);
  b := public.battle_act(b, act);
  if b.status = 'active' and b.swings_left <= 0 then b := public.cm_turn_end(b); end if;
  g := public.party_copy_log(g, b, n0);
  g := public.party_push(g, b);
  if b.status = 'won' then   /* v0167: the win is written by party_finish, with its rewards */
    b.status := 'active'; perform public.battle_save(b);
    return public.party_finish(g, 'won');
  end if;
  perform public.battle_save(b);
  if b.status = 'fled' then
    perform public.battle_conclude(b);
    g.log := g.log || jsonb_build_object('t', g.turn, 'w', 'info', 'n', b.character_id,
                                         'x', format('%s leaves the fight.', b.hero ->> 'name'));
  end if;
  return g;
end $$;

-- ===========================================================================
-- The PvP ring (and land battles, which use the same engine)
-- ===========================================================================
-- Ring toughness per subclass (simulator-tuned, level 30 duels): the ring has no monsters to hold, so a
-- tank's whole package would make it unbeatable there, and glass cannons would never live to act.
create or replace function public.pvp_role_hp(p_role text) returns numeric
language sql immutable as $$
  select case p_role when 'guardian' then 0.6 when 'stalker' then 1.5 when 'shepherd' then 1.3 when 'sage' then 1.3
                     when 'purifier' then 1.3 else 1 end
$$;

create or replace function public.pvp_fighter_live(cid uuid, p_side text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare f jsonb := public.pvp_fighter_live_v0170(cid, p_side); c record; hm numeric;
begin
  select class, role into c from public.characters where id = cid;
  hm := public.pvp_role_hp(c.role);
  if hm <> 1 then
    f := f || jsonb_build_object('hp', greatest(1, round(public.pvp_fn(f, 'max') * hm)), 'max', greatest(1, round(public.pvp_fn(f, 'max') * hm)));
  end if;
  f := f || jsonb_build_object('role', c.role);
  if c.class is not null and (public.cm_kind(c.class, c.role) is not null or c.class in ('necromancer', 'druid', 'bard')) then
    f := f || jsonb_build_object('cm', public.cm_new(c.class, c.role));
  end if;
  return f;
end $$;

create or replace function public.p_cm(p public.pvp_fights, i int) returns jsonb
language sql immutable as $$
  select case when i is not null and jsonb_typeof(p.state -> 'f' -> i -> 'cm') = 'object' then p.state -> 'f' -> i -> 'cm' end
$$;

create or replace function public.p_summons(f jsonb) returns int
language sql immutable as $$
  select count(*)::int from jsonb_array_elements(coalesce(f -> 'pets', '[]'::jsonb)) x where x ->> 'id' like 'summon\_%'
$$;

create or replace function public.p_log(p public.pvp_fights, i int, lg jsonb) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare x text; nm text := p.state -> 'f' -> i ->> 'name';
begin
  for x in select jsonb_array_elements_text(coalesce(lg, '[]'::jsonb)) loop
    p := public.pvp_say(p, p.state -> 'f' -> i ->> 'side',
           nm || ': ' || replace(replace(replace(replace(x, 'You ', 'they '), 'you ', 'they '), 'your ', 'their '), 'Your ', 'their '));
  end loop;
  return p;
end $$;

create or replace function public.cm_apply_p(p public.pvp_fights, ai int, ti int, rid jsonb) returns public.pvp_fights
language plpgsql security definer set search_path = public as $$
declare x jsonb; a jsonb; t jsonb; tx text; j int; hpm numeric; d int; r numeric; pets jsonb; k int; nm text; side text;
begin
  for x in select * from jsonb_array_elements(coalesce(rid, '[]'::jsonb)) loop
    exit when p.status <> 'active';
    a := p.state -> 'f' -> ai; side := a ->> 'side'; nm := a ->> 'name';
    t := case when ti is not null then p.state -> 'f' -> ti end;
    tx := x ->> 't';
    hpm := 1 + public.pvp_fn(a, 'healpow');
    if tx in ('heal', 'shield', 'mana', 'buff') then
      for j in select (e.ord - 1)::int from jsonb_array_elements(p.state -> 'f') with ordinality e(f, ord)
                where e.f ->> 'out' is null and e.f ->> 'side' = side
                  and (e.ord - 1 = ai or coalesce((x ->> 'party')::boolean, false)) loop
        if tx = 'heal' then
          p := public.pvp_heal(p, j, (x ->> 'p')::numeric * hpm);
        elsif tx = 'shield' then
          p := public.pvp_put(p, j, jsonb_build_object('shield', least(1000000000, public.pvp_fn(p.state -> 'f' -> j, 'shield')
                 + round(public.pvp_fn(p.state -> 'f' -> j, 'max') * (x ->> 'p')::numeric * hpm * public.pvp_heal_scale()))));
        elsif tx = 'mana' then
          p := public.pvp_put(p, j, jsonb_build_object('mana', least(public.pvp_fn(p.state -> 'f' -> j, 'mmax'),
                 public.pvp_fn(p.state -> 'f' -> j, 'mana') + round(public.pvp_fn(p.state -> 'f' -> j, 'mmax') * (x ->> 'p')::numeric))));
        else
          p := public.pvp_buff(p, j, x ->> 'k', (x ->> 'add')::numeric, (x ->> 'turns')::int, x ->> 'name');
        end if;
      end loop;
    elsif tx = 'hp_cost' then
      d := least(public.pvp_fn(a, 'hp') - 1, round(public.pvp_fn(a, 'max') * (x ->> 'p')::numeric))::int;
      if d > 0 then p := public.pvp_put(p, ai, jsonb_build_object('hp', public.pvp_fn(a, 'hp') - d)); end if;
    elsif tx = 'cleanse' then
      p := public.pvp_put(p, ai, jsonb_build_object('dots', '[]'::jsonb));
    elsif tx in ('hit', 'dmg') and t is not null and t ->> 'out' is null then
      p := public.pvp_hit(p, ai, ti, (x ->> 'm')::numeric * case when coalesce((x ->> 'magic')::boolean, false) then coalesce(nullif(public.pvp_fn(a, 'magic'), 0), 1) else 1 end,
             false, format('%s''s %s', nm, coalesce(x ->> 'label', 'strike')), x ->> 'dt', tx = 'dmg');
    elsif tx = 'weak' and t is not null and t ->> 'out' is null then
      if coalesce((t -> 'weak' ->> 'p')::numeric, 0) <= (x ->> 'p')::numeric then
        p := public.pvp_put(p, ti, jsonb_build_object('weak', jsonb_build_object('p', (x ->> 'p')::numeric, 't', (x ->> 'turns')::int)));
      end if;
    elsif tx = 'stun' and t is not null and t ->> 'out' is null then
      if public.pvp_fn(t, 'stun') = 0 and public.pvp_fn(t, 'steady') = 0 and random() < (x ->> 'p')::numeric * (1 - public.pvp_fn(t, 'tenacity')) then
        p := public.pvp_put(p, ti, jsonb_build_object('stun', 1));
        p := public.pvp_say(p, side, format('%s is %s and will lose a turn.', t ->> 'name', coalesce(x ->> 'why', 'stunned')));
      end if;
    elsif tx = 'react' and t is not null and t ->> 'out' is null then
      if x ->> 'to' = 'fire' then
        r := least(0.75, greatest(-1, coalesce((t -> 'res' ->> 'fire')::numeric, 0)));
        d := greatest(1, round(public.pvp_fn(a, 'atk') * 0.3 * coalesce(nullif(public.pvp_fn(a, 'magic'), 0), 1) * public.pvp_dmg_scale(public.pvp_fn(a, 'level')) * (1 - r)))::int;
        p := public.pvp_put(p, ti, jsonb_build_object('dots', coalesce((select jsonb_agg(z) from jsonb_array_elements(t -> 'dots') z where z ->> 'id' <> 'react'), '[]'::jsonb)
               || jsonb_build_array(jsonb_build_object('id', 'react', 'name', 'Reaction fire', 'd', d, 't', 2, 'ty', 'fire', 'side', side))));
      elsif x ->> 'to' = 'frost' then
        if coalesce((t -> 'weak' ->> 'p')::numeric, 0) <= 0.15 then
          p := public.pvp_put(p, ti, jsonb_build_object('weak', jsonb_build_object('p', 0.15, 't', 2)));
        end if;
      elsif x ->> 'to' = 'lightning' then
        if public.pvp_fn(t, 'stun') = 0 and public.pvp_fn(t, 'steady') = 0 and random() < 0.35 * (1 - public.pvp_fn(t, 'tenacity')) then
          p := public.pvp_put(p, ti, jsonb_build_object('stun', 1));
        end if;
      else
        p := public.pvp_put(p, ai, jsonb_build_object('mana', least(public.pvp_fn(a, 'mmax'), public.pvp_fn(a, 'mana') + coalesce((x ->> 'mana')::numeric, 0))));
      end if;
      p := public.pvp_say(p, side, format('%s sets off a reaction (%s into %s).', nm, x ->> 'from', x ->> 'to'));
    elsif tx = 'hot' then
      for j in select (e.ord - 1)::int from jsonb_array_elements(p.state -> 'f') with ordinality e(f, ord)
                where e.f ->> 'out' is null and e.f ->> 'side' = side and (e.ord - 1 = ai or coalesce((x ->> 'party')::boolean, false)) loop
        p := public.pvp_put(p, j, jsonb_build_object('cm', coalesce(public.p_cm(p, j), '{}'::jsonb)
               || jsonb_build_object('hot', jsonb_build_object('p', x -> 'p', 't', x -> 'turns'))));
      end loop;
    elsif tx in ('unsummon', 'raise') then
      pets := coalesce(a -> 'pets', '[]'::jsonb);
      if tx = 'unsummon' then
        select (e.i - 1)::int into k from jsonb_array_elements(pets) with ordinality e(x, i) where e.x ->> 'id' like 'summon\_%' order by e.i limit 1;
        if k is not null then pets := pets - k; end if;
      else
        while (select count(*) from jsonb_array_elements(pets) z where z ->> 'id' like 'summon\_%') > (x ->> 'cap')::int loop
          select (e.i - 1)::int into k from jsonb_array_elements(pets) with ordinality e(x, i) where e.x ->> 'id' like 'summon\_%' order by e.i limit 1;
          pets := pets - k;
        end loop;
        if coalesce((x ->> 'spend')::boolean, false) and (x ->> 'souls')::int > 0 then
          select (e.i - 1)::int into k from jsonb_array_elements(pets) with ordinality e(x, i) where e.x ->> 'id' = x ->> 'id' limit 1;
          if k is not null then
            pets := jsonb_set(pets, array[k::text], (pets -> k) || jsonb_build_object(
                      'power', round((pets -> k ->> 'power')::numeric * (1 + 0.15 * (x ->> 'souls')::int), 4),
                      'turns', (pets -> k ->> 'turns')::int + (x ->> 'souls')::int));
          end if;
        end if;
      end if;
      p := public.pvp_put(p, ai, jsonb_build_object('pets', pets));
    end if;
  end loop;
  return p;
end $$;

create or replace function public.pvp_hit(p public.pvp_fights, ai integer, ti integer, mult numeric, force_crit boolean, label text,
                                          dtype text default 'physical', p_pet boolean default false)
returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare acm jsonb := public.p_cm(p, ai); tcm jsonb := public.p_cm(p, ti); r jsonb; a0 jsonb := p.state -> 'f' -> ai; t0 jsonb := p.state -> 'f' -> ti;
        t1 jsonb; a1 jsonb; so int; h int;
begin
  if (acm is null or p_pet) and tcm is null then return public.pvp_hit_v0170(p, ai, ti, mult, force_crit, label, dtype, p_pet); end if;
  if a0 ->> 'out' is not null or t0 ->> 'out' is not null or p.status <> 'active' then return p; end if;
  if acm is not null and not p_pet then
    r := public.cm_hit(acm, jsonb_build_object('dtype', coalesce(dtype, 'physical'), 'magic', coalesce(nullif(public.pvp_fn(a0, 'magic'), 0), 1)));
    p := public.pvp_put(p, ai, jsonb_build_object('cm', r -> 'cm'));
    mult := mult * (r ->> 'm')::numeric; force_crit := force_crit or (r ->> 'crit')::boolean;
  end if;
  if tcm is not null then mult := mult * public.cm_taken(tcm); end if;
  p := public.pvp_hit_v0170(p, ai, ti, mult, force_crit, label, dtype, p_pet);
  if tcm is null then return p; end if;
  a1 := p.state -> 'f' -> ai; t1 := p.state -> 'f' -> ti;
  if not p_pet and public.pvp_fn(a1, 'hits') = public.pvp_fn(a0, 'hits') then
    p := public.pvp_put(p, ti, jsonb_build_object('cm', public.cm_dodged(tcm)));
  else
    r := public.cm_hurt(tcm, greatest(0, public.pvp_fn(t0, 'hp') - public.pvp_fn(t1, 'hp')), public.pvp_fn(t1, 'max'), false);
    p := public.pvp_put(p, ti, jsonb_build_object('cm', (r -> 'cm') - 'rip'));
    p := public.p_log(p, ti, r -> 'log');
    if not p_pet and coalesce((r -> 'cm' ->> 'rip')::numeric, 0) > 0 and p.status = 'active' and t1 ->> 'out' is null
       and (not public.pvp_is_duel(p) or coalesce((p.state ->> 'dist')::int, 0) <= greatest(1, public.pvp_fn(t1, 'reach'))) then
      -- In the ring a riposte lands at 40% (a Guardian already outlasts everyone there).
      p := public.pvp_hit(p, ti, ai, least(1.0, 0.4 * (r -> 'cm' ->> 'rip')::numeric), false, format('%s''s riposte hits', t1 ->> 'name'), 'physical', true);
    end if;
  end if;
  -- Undying (Necromancer).
  t1 := p.state -> 'f' -> ti; tcm := public.p_cm(p, ti);
  if t1 ->> 'out' = 'ko' and tcm ->> 'c' = 'necromancer' and public.cm_i(tcm, 'so') >= 3 and not coalesce((tcm ->> 'und')::boolean, false) then
    so := public.cm_i(tcm, 'so');
    h := greatest(1, round(public.pvp_fn(t1, 'max') * 0.06 * so * public.pvp_heal_scale()))::int;
    p := public.pvp_put(p, ti, jsonb_build_object('out', null, 'hp', h, 'cm', tcm || jsonb_build_object('so', 0, 'und', true)));
    p := public.pvp_say(p, t1 ->> 'side', format('%s refuses to fall: %s souls burn to hold them here (+%s HP).', t1 ->> 'name', so, h));
  end if;
  return p;
end $$;

create or replace function public.pvp_use_skill(p public.pvp_fights, ai integer, ti integer, sk public.skills)
returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.p_cm(p, ai); a jsonb := p.state -> 'f' -> ai; pre jsonb; post jsonb; h0 numeric; raw numeric; gr int;
begin
  if cm is null then return public.pvp_use_skill_v0170(p, ai, ti, sk); end if;
  pre := public.cm_pre_skill(cm, sk, jsonb_build_object('turn', (p.state ->> 'round')::int, 'hp', public.pvp_fn(a, 'hp'), 'max', public.pvp_fn(a, 'max'),
                                                         'summons', public.p_summons(a)));
  if pre ? 'err' then raise exception '%', pre ->> 'err'; end if;
  p := public.pvp_put(p, ai, jsonb_build_object('cm', pre -> 'cm'));
  p := public.p_log(p, ai, pre -> 'log');
  p := public.cm_apply_p(p, ai, ti, pre -> 'now');
  h0 := public.pvp_fn(p.state -> 'f' -> ai, 'hits');
  p := public.pvp_use_skill_v0170(p, ai, ti, sk);
  a := p.state -> 'f' -> ai;
  if cm ->> 'k' = 'grace' and sk.heal_pct > 0 then
    raw := public.pvp_fn(a, 'max') * sk.heal_pct * (1 + public.pvp_fn(a, 'healpow')) * public.pvp_heal_scale();
    gr := greatest(0, least(round((raw - public.pvp_fn(a, 'last_heal')) * 0.6), round(public.pvp_fn(a, 'max') * 0.3) - public.pvp_fn(a, 'shield')))::int;
    if gr > 0 then
      p := public.pvp_put(p, ai, jsonb_build_object('shield', public.pvp_fn(a, 'shield') + gr));
      p := public.pvp_say(p, a ->> 'side', format('%s: Grace turns the spare healing into a shield of %s.', a ->> 'name', gr));
    end if;
  end if;
  if cm ->> 'k' = 'grace' and sk.mult = 0 and (sk.heal_pct > 0 or sk.shield_pct > 0) and p.status = 'active' and ti is not null then
    p := public.pvp_hit(p, ai, ti, 1.5 * coalesce(nullif(public.pvp_fn(a, 'magic'), 0), 1), false, format('%s''s Atonement', a ->> 'name'), 'arcane', true);
  end if;
  if p.status = 'active' and public.p_cm(p, ai) is not null then
    post := public.cm_after(public.p_cm(p, ai), 'skill', sk, greatest(0, public.pvp_fn(p.state -> 'f' -> ai, 'hits') - h0)::int);
    p := public.pvp_put(p, ai, jsonb_build_object('cm', post -> 'cm'));
    p := public.p_log(p, ai, post -> 'log');
    p := public.cm_apply_p(p, ai, ti, post -> 'riders');
  end if;
  return p;
end $$;

create or replace function public.pvp_do(p public.pvp_fights, ai integer, act text, p_target integer)
returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.p_cm(p, ai); h0 numeric; r jsonb; ti int;
begin
  if cm is null or act not in ('attack', 'guard', 'defend') then return public.pvp_do_v0170(p, ai, act, p_target); end if;
  if act <> 'attack' then
    p := public.pvp_put(p, ai, jsonb_build_object('cm', (public.cm_after(cm, 'guard', null, 0)) -> 'cm'));
    return public.pvp_do_v0170(p, ai, act, p_target);
  end if;
  if cm ->> 'k' = 'harmony' and cm ->> 'h' = 'sup' then
    p := public.pvp_put(p, ai, jsonb_build_object('cm', cm || jsonb_build_object('cur', jsonb_build_object('m', 1.4))));
  end if;
  h0 := public.pvp_fn(p.state -> 'f' -> ai, 'hits');
  p := public.pvp_do_v0170(p, ai, act, p_target);
  if p.status = 'active' and public.p_cm(p, ai) is not null then
    r := public.cm_after(public.p_cm(p, ai), 'basic', null, greatest(0, public.pvp_fn(p.state -> 'f' -> ai, 'hits') - h0)::int);
    p := public.pvp_put(p, ai, jsonb_build_object('cm', r -> 'cm'));
    ti := public.pvp_target(p, ai, coalesce(p_target, -1));
    p := public.cm_apply_p(p, ai, ti, r -> 'riders');
  end if;
  return p;
end $$;

create or replace function public.pvp_turn_over(p public.pvp_fights, i integer)
returns public.pvp_fights language plpgsql security definer set search_path = public as $$
declare cm jsonb := public.p_cm(p, i); f jsonb := p.state -> 'f' -> i; r jsonb;
begin
  if cm is not null and f ->> 'out' is null and p.status = 'active' then
    r := public.cm_tick(cm, jsonb_build_object('turn', (p.state ->> 'round')::int,
           'far', not public.pvp_is_duel(p) or coalesce((p.state ->> 'dist')::int, 0) >= 3,
           'summons', public.p_summons(f), 'silenced', public.pvp_fn(f, 'steady') >= 2));
    p := public.pvp_put(p, i, jsonb_build_object('cm', r -> 'cm'));
    p := public.p_log(p, i, r -> 'log');
    p := public.cm_apply_p(p, i, public.pvp_target(p, i, -1), r -> 'riders');
    p := public.pvp_check_end(p);
  end if;
  return public.pvp_turn_over_v0170(p, i);
end $$;

-- Instinct play (land battles, missed turns) skips skills the mechanic refuses.
create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); n int;
begin
  if position(b in src) > 0 then return; end if;          -- already patched
  n := (length(src) - length(replace(src, a, ''))) / length(a);
  if n <> 1 then raise exception 'patch: % contains the anchor % times: %', fn, n, a; end if;
  execute replace(src, a, b);
end $$;
select pg_temp.patch('public.siege_ai_turn(public.pvp_fights, integer)'::regprocedure,
  'where coalesce((f -> ''cds'' ->> s.id)::int, 0) = 0 and s.mana <= public.pvp_fn(f, ''mana'')',
  'where coalesce((f -> ''cds'' ->> s.id)::int, 0) = 0 and s.mana <= public.pvp_fn(f, ''mana'')
         and public.cm_refuse(f -> ''cm'', s, (p.state ->> ''round'')::int, public.pvp_fn(f, ''hp''), public.pvp_fn(f, ''max'')) is null /* v0171 */');

-- Internal pieces are not for players to call.
do $$
declare f text;
begin
  foreach f in array array[
    'cm_m_dmg(public.battles, numeric, text, text)', 'cm_apply(public.battles, jsonb)', 'cm_turn_end(public.battles)',
    'battle_hit_v0170(public.battles, numeric, boolean, text, text)', 'battle_hit(public.battles, numeric, boolean, text, text)',
    'battle_hurt_v0170(public.battles, numeric, text, boolean)', 'battle_hurt(public.battles, numeric, text, boolean)',
    'battle_act_core_v0170(public.battles, text)', 'battle_act_core(public.battles, text)',
    'battle_monster_turn_v0170(public.battles)', 'battle_monster_turn(public.battles)',
    'battle_monster_strike_v0170(public.battles)', 'battle_monster_strike(public.battles)',
    'battle_m_down_v0170(public.battles)', 'battle_m_down(public.battles)',
    'party_hero_act(public.party_fights, public.battles, text)', 'pick_skill(public.battles)',
    'pvp_fighter_live_v0170(uuid, text)', 'pvp_fighter_live(uuid, text)', 'p_log(public.pvp_fights, integer, jsonb)',
    'cm_apply_p(public.pvp_fights, integer, integer, jsonb)',
    'pvp_hit_v0170(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)',
    'pvp_hit(public.pvp_fights, integer, integer, numeric, boolean, text, text, boolean)',
    'pvp_use_skill_v0170(public.pvp_fights, integer, integer, public.skills)', 'pvp_use_skill(public.pvp_fights, integer, integer, public.skills)',
    'pvp_do_v0170(public.pvp_fights, integer, text, integer)', 'pvp_do(public.pvp_fights, integer, text, integer)',
    'pvp_turn_over_v0170(public.pvp_fights, integer)', 'pvp_turn_over(public.pvp_fights, integer)',
    'battle_cm_on_insert()'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;

-- Auto-Battle defends against a blow the monster announces (a crushing blow, a mana burn...) when it has
-- no guard skill ready and is not already safe behind a shield.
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
    elsif (s ->> 'skill')::boolean and b.potions > 0 and b.max_mana > 0
          and b.mana * 100.0 / b.max_mana < 30 then act := 'potion';
    elsif public.m_heavy_now(b) and b.swings_left = b.swings_total and not b.guarding and b.shield < b.hero_max_hp * 0.25
          and (sid is null or not exists (select 1 from public.skills k where k.id = sid and k.guard)) then act := 'guard';   -- v0171
    elsif sid is not null then act := 'skill:' || sid;
    else act := 'attack';
    end if;
    b := public.battle_act(b, act);
  end loop;
  return b;
end $$;
revoke execute on function public.battle_autoplay(public.battles, jsonb) from public, anon, authenticated;

-- The ring shows each fighter's mechanic.
select pg_temp.patch('public.pvp_live_json(public.pvp_fights, uuid)'::regprocedure,
  '''icon'', e.f -> ''icon'', ''men'', e.f -> ''men'', ''shp'', e.f -> ''shp'')',
  '''icon'', e.f -> ''icon'', ''men'', e.f -> ''men'', ''shp'', e.f -> ''shp'', ''cm'', e.f -> ''cm'', ''role'', e.f -> ''role'')');
