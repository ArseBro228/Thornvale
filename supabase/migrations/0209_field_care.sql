-- v0.27.7: tending yourself outside a fight, and the dark at the gathering sites. Re-runnable. Needs 0204.
--
-- Arsen (2026-12-16): "Add the ability to use skills and consumables outside of combat, so players have ways to
-- survive during nighttime even when they are outside a city. Currently, nighttime darkness does not affect
-- players at all during resource gathering in auto-farm mode. Fix this as well, but make sure that darkness still
-- does not damage players when gathering resources in protected territories."
--
-- * field_use(consumable): medicine, healing potions and mana potions work outside a fight (one every
--   field_item_cd seconds). field_cast(skill): an equipped support skill that heals, restores mana or raises a
--   shield works outside a fight too, for its mana, with a cooldown of field_turn_secs per turn of its cooldown.
--   A shield becomes a ward: for shield x field_ward_secs seconds the gloom takes nothing.
-- * Gathering and crafting in the wild: the fire still halves what the dark takes, but no longer heals at night
--   (it out-healed the dark, so the night did nothing). Auto-Battle and travel are unchanged.
-- * Protected works are hearth places: a town's own works (zones.site = 'safe') and a guild's works on a site.
--   No gloom and no night ambushes there.
-- * A hero felled while gathering keeps what was gathered up to then.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('field_item_cd',   20,  'seconds between two consumables used outside a fight'),
  ('field_turn_secs', 15,  'outside a fight one turn of a skill cooldown lasts this many seconds'),
  ('field_ward_secs', 300, 'a shield skill used outside a fight wards off the gloom for shield share x this many seconds')
on conflict (key) do nothing;

alter table public.characters add column if not exists ward_until timestamptz;            -- the gloom takes nothing until then
alter table public.characters add column if not exists field_cd jsonb not null default '{}'::jsonb;  -- {skill id | 'item': ready at}

-- HP is written down first: the rules below change how it is worked out.
update public.characters set hp = public.hp_at(id, now()), hp_updated_at = now() where hp_updated_at < now();

-- A hearth place: a city, a village with its hearth-stone, a guild settlement, a town's works, a guild's works.
create or replace function public.zone_safe(z public.zones) returns boolean language sql stable as $$
  select coalesce(z.city, false) or z.trade is not null or z.settlement is not null or coalesce(z.site = 'safe', false)
         or exists (select 1 from public.settlements s where s.site = z.id)
$$;

-- The fire heals on Auto-Battle and on the road; at a gathering site or a bench it only holds the dark back.
create or replace function public.hero_fire_heals(c public.characters) returns boolean language sql immutable as $$
  select public.hero_camp(c)
         and (c.auto_monster is not null or c.group_auto is not null or coalesce(c.action not in ('gather', 'craft'), false))
$$;

create or replace function public.gloom_hp(c public.characters, m integer, g integer, t timestamptz) returns integer
language plpgsql stable as $$
declare a timestamptz := c.hp_updated_at; hp numeric := least(m, c.hp); tend timestamptz; se timestamptz;
  zid text := case when c.action = 'travel' and c.action_zone is not null then c.action_zone else c.location end;
  z public.zones; ph record; camp boolean := public.hero_camp(c); heals boolean := public.hero_fire_heals(c);
  night boolean; w numeric; regen numeric; tick numeric;
begin
  if t <= a then return hp::int; end if;
  -- the dark bites every 5 seconds
  tend := a + make_interval(secs => floor(extract(epoch from t - a) / 5) * 5);
  if tend <= a then return hp::int; end if;
  if tend - a > interval '2 days' then a := tend - interval '2 days'; end if;
  select * into z from public.zones where id = zid;
  for i in 1 .. 90 loop
    if z.dungeon is not null then
      -- underground there is no day and no weather
      night := false; w := 1; se := tend;
    else
      ph := public.clime_phase(a);
      night := ph.night; w := public.clime_fx(z.region, 'gloom', a);
      se := least(tend, ph.until, public.weather_until(z.region, a));
    end if;
    select p.regen, p.tick into regen, tick from public.gloom_parts(g, night, camp, w) p;
    if camp and not heals then regen := (public.gloom_parts(g, night, false, w)).regen; end if;
    -- a ward (a shield skill used outside a fight) keeps the dark off
    if c.ward_until is not null and a < c.ward_until then
      se := least(se, c.ward_until); tick := 0;
    end if;
    hp := greatest(0, least(m, hp + (regen / 120 - tick / 5) * m * extract(epoch from se - a)));
    a := se;
    exit when a >= tend;
  end loop;
  return floor(hp)::int;
end $$;

-- HP is written down when the fire changes kind too (Auto-Battle to gathering and back).
select pg_temp.patch('public.characters_gloom_stamp()'::regprocedure,
  $a$  if g0 = g1 and public.hero_camp(old) = public.hero_camp(new)
$a$,
  $b$  if g0 = g1 and public.hero_camp(old) = public.hero_camp(new) and public.hero_fire_heals(old) = public.hero_fire_heals(new)  /* v0277 */
$b$);

-- What the client shows.
select pg_temp.patch('public.clime_state(uuid)'::regprocedure,
  $a$  fx := '{}'::jsonb;$a$,
  $b$  if public.hero_camp(c) and not public.hero_fire_heals(c) then  /* v0277 */
    p.regen := (public.gloom_parts(g, ph.night and z.dungeon is null, false, 1)).regen;
  end if;
  fx := '{}'::jsonb;$b$);
select pg_temp.patch('public.clime_state(uuid)'::regprocedure,
  $a$    'camp', public.hero_camp(c),$a$,
  $b$    'camp', public.hero_camp(c),
    'fire_heals', public.hero_fire_heals(c),
    'ward_until', case when c.ward_until > now() then c.ward_until end,$b$);

-- Felled while gathering: what was gathered up to now is kept.
select pg_temp.patch('public.night_watch(uuid)'::regprocedure,
  $a$    perform public.gloom_fall(cid, away);
    return;$a$,
  $b$    if c.action = 'gather' then  /* v0277 */
      perform public.gather_finish(cid);
      select * into c from public.characters where id = cid;
      if coalesce(c.action, '') not in ('', 'hunt', 'gather') or public.hp_at(cid, now()) > 0 then return; end if;
    end if;
    perform public.gloom_fall(cid, away);
    return;$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Tending yourself outside a fight
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.field_ready(c public.characters, k text) returns timestamptz language sql stable as $$
  select nullif(c.field_cd ->> k, '')::timestamptz
$$;

create or replace function public.field_guard(c public.characters) returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.action in ('fight', 'pvp')
     or exists (select 1 from public.battles b where b.character_id = c.id and b.status = 'active') then
    raise exception 'You are in a fight: use the fight''s own buttons'
      using detail = public.err_ev('e_field_in_fight', '[]'::jsonb);
  end if;
end $$;

-- Medicine, a healing potion or a mana potion from the pouch.
create or replace function public.field_use(p_id text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters; k public.consumables; st record; m int; mm int; v_hp int; v_mana int; gain int := 0; mg int := 0;
  ready timestamptz; left_s int;
begin
  c := public.my_character();
  perform public.field_guard(c);
  select * into c from public.characters where id = c.id for update;
  select * into k from public.consumables where id = p_id;
  if k.id is null or k.category not in ('medical', 'potion', 'mana') then
    raise exception 'Only medicine and potions work outside a fight'
      using detail = public.err_ev('e_field_only_medicine', '[]'::jsonb);
  end if;
  ready := public.field_ready(c, 'item');
  if ready > now() then
    left_s := ceil(extract(epoch from ready - now()))::int;
    raise exception 'You need a moment before the next one (% s)', left_s
      using detail = public.err_ev('e_field_item_wait', jsonb_build_array(left_s));
  end if;
  select * into st from public.char_stats(c.id);
  m := st.max_hp; mm := st.max_mana;
  v_hp := public.hp_at(c.id, now()); v_mana := public.mana_at(c.id, now());
  if k.heal_pct > 0 then gain := greatest(0, least(m - v_hp, round(m * k.heal_pct * public.brew_mult(c.id, false))::int)); end if;
  if k.mana_pct > 0 and mm > 0 then mg := greatest(0, least(mm - v_mana, round(mm * k.mana_pct)::int)); end if;
  if gain <= 0 and mg <= 0 then
    raise exception '% would do nothing now', k.name using detail = public.err_ev('e_field_no_need', jsonb_build_array(k.name));
  end if;
  update public.character_consumables set qty = qty - 1 where character_id = c.id and consumable_id = k.id and qty > 0;
  if not found then
    raise exception 'You have no % left', k.name using detail = public.err_ev('e_field_none_left', jsonb_build_array(k.name));
  end if;
  update public.characters
     set hp = v_hp + gain, hp_updated_at = now(),
         mana = case when mg > 0 then v_mana + mg else characters.mana end,
         mana_updated_at = case when mg > 0 then now() else mana_updated_at end,
         field_cd = field_cd || jsonb_build_object('item', now() + make_interval(secs => public.ct('field_item_cd')))
   where id = c.id;
  return jsonb_build_object('hp', v_hp + gain, 'healed', gain, 'mana', v_mana + mg, 'mana_gain', mg, 'name', k.name);
end $$;

-- An equipped support skill that heals, restores mana or raises a shield.
create or replace function public.field_cast(p_skill text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters; sk public.skills; cs public.character_skills; st record; m int; mm int; v_hp int; v_mana int;
  gain int := 0; mg int := 0; ward_s int := 0; ready timestamptz; left_s int; cd int;
begin
  c := public.my_character();
  perform public.field_guard(c);
  select * into c from public.characters where id = c.id for update;
  select * into cs from public.character_skills where character_id = c.id and skill_id = p_skill and equipped;
  select * into sk from public.skills where id = p_skill;
  if cs.skill_id is null or sk.id is null then
    raise exception 'Equip the skill first' using detail = public.err_ev('e_field_equip_first', '[]'::jsonb);
  end if;
  sk := public.skill_sigiled(sk, cs.sigils, public.sigils_owned(c.id), c.level);
  if sk.mult > 0 or (sk.heal_pct <= 0 and sk.mana_pct <= 0 and sk.shield_pct <= 0) or sk.summon is not null then
    raise exception '% only works in a fight', sk.name using detail = public.err_ev('e_field_fight_only', jsonb_build_array(sk.name));
  end if;
  ready := public.field_ready(c, sk.id);
  if ready > now() then
    left_s := ceil(extract(epoch from ready - now()))::int;
    raise exception '% is not ready yet (% s)', sk.name, left_s
      using detail = public.err_ev('e_field_skill_wait', jsonb_build_array(sk.name, left_s));
  end if;
  select * into st from public.char_stats(c.id);
  m := st.max_hp; mm := st.max_mana;
  v_hp := public.hp_at(c.id, now()); v_mana := public.mana_at(c.id, now());
  if v_mana < sk.mana then
    raise exception '% needs % mana (you have %)', sk.name, sk.mana, v_mana
      using detail = public.err_ev('e_needs_mana_have', jsonb_build_array(sk.name, sk.mana, v_mana));
  end if;
  v_mana := v_mana - sk.mana;
  if sk.heal_pct > 0 then gain := greatest(0, least(m - v_hp, round(m * sk.heal_pct)::int)); end if;
  if sk.mana_pct > 0 then mg := greatest(0, least(mm - v_mana, round(mm * sk.mana_pct)::int)); end if;
  if sk.shield_pct > 0 then ward_s := round(sk.shield_pct * public.ct('field_ward_secs'))::int; end if;
  if gain <= 0 and mg <= 0 and (ward_s <= 0 or public.hero_gloom(c) <= 0) then
    raise exception '% would do nothing now', sk.name using detail = public.err_ev('e_field_no_need', jsonb_build_array(sk.name));
  end if;
  cd := greatest(1, sk.cooldown) * public.ct('field_turn_secs');
  update public.characters
     set hp = v_hp + gain, hp_updated_at = now(),
         mana = v_mana + mg, mana_updated_at = now(),
         ward_until = case when ward_s > 0 then now() + make_interval(secs => ward_s) else ward_until end,
         field_cd = field_cd || jsonb_build_object(sk.id, now() + make_interval(secs => cd))
   where id = c.id;
  return jsonb_build_object('hp', v_hp + gain, 'healed', gain, 'mana', v_mana + mg, 'mana_gain', mg, 'ward_secs', ward_s,
                            'cooldown', cd, 'name', sk.name);
end $$;

revoke all on function public.field_guard(public.characters) from public, anon, authenticated;
revoke all on function public.field_use(text) from public, anon;
revoke all on function public.field_cast(text) from public, anon;
grant execute on function public.field_use(text) to authenticated;
grant execute on function public.field_cast(text) to authenticated;

-- ---- Ukrainian (written by scripts/l10n0209/gen.mjs) ----
-- Interface, patch notes and journal lines (27)
with t(k, uk, src) as (values
  ('<strong>Camp fire and torch.</strong> On Auto-Battle and on the road between places the dark takes half as much and you heal at 35% of the usual speed at least, so they keep going through the night, slower. If even that cannot keep up (deep in the wild, in a blizzard), Auto-Battle stops with a note in the journal. While gathering or crafting in the wild (v0.27.7) the fire halves the damage but does not heal, so the night wears you down: watch your HP or gather by day. A town''s own works and a guild''s works on a site are hearth places, safe at any hour.', '<strong>Табірне вогнище і смолоскип.</strong> В Автобої та в дорозі між місцями темрява забирає вдвічі менше, а ви гоїтеся щонайменше на 35% звичної швидкості, тож вони тривають і вночі, лише повільніше. Якщо й цього не досить (у глибокій глушині, в хуртовину), Автобій зупиняється із записом у журналі. Під час збирання чи ремесла в дикій місцевості (v0.27.7) вогонь удвічі зменшує шкоду, але не гоїть, тож ніч вас виснажує: стежте за HP або збирайте вдень. Власні промисли міста й промисли гільдії на ділянці — це місця з вогнищем, безпечні о будь-якій годині.', '<strong>Camp fire and torch.</strong> On Auto-Battle and on the road between places the dark takes half as much and you heal at 35% of the usual speed at least, so they keep going through the night, slower. If even that cannot keep up (deep in the wild, in a blizzard), Auto-Battle stops with a note in the journal. While gathering or crafting in the wild (v0.27.7) the fire halves the damage but does not heal, so the night wears you down: watch your HP or gather by day. A town''s own works and a guild''s works on a site are hearth places, safe at any hour.'),
  ('<strong>Tending yourself</strong> (v0.27.7). Outside a fight the Pouch (key P, or Tend beside the gloom warning) has a Use button on medicine, healing potions and mana potions, one every 20 seconds, with no limit from the belt. Equipped support skills that heal, restore mana or raise a shield can be used there too, for their mana; each turn of cooldown lasts 15 seconds. A shield becomes a ward: the gloom takes nothing for 5 minutes per 100% of shield (a 30% shield wards for 1m 30s).', '<strong>Догляд за собою</strong> (v0.27.7). Поза боєм у Торбинці (клавіша P або кнопка «Підлікуватись» біля попередження про морок) на ліках, зіллях зцілення та зіллях мани є кнопка «Використати»: одне кожні 20 секунд, без обмеження від пояса. Споряджені вміння підтримки, які зцілюють, відновлюють ману чи ставлять щит, теж можна використати там за їхню ману; кожен хід перезарядки триває 15 секунд. Щит стає оберегом: морок не забирає нічого 5 хвилин на кожні 100% щита (щит 30% оберігає 1 хв 30 с).', '<strong>Tending yourself</strong> (v0.27.7). Outside a fight the Pouch (key P, or Tend beside the gloom warning) has a Use button on medicine, healing potions and mana potions, one every 20 seconds, with no limit from the belt. Equipped support skills that heal, restore mana or raise a shield can be used there too, for their mana; each turn of cooldown lasts 15 seconds. A shield becomes a ward: the gloom takes nothing for 5 minutes per 100% of shield (a 30% shield wards for 1m 30s).'),
  ('Use medicine, potions and healing skills outside a fight', 'Використати ліки, зілля та цілющі вміння поза боєм', 'Use medicine, potions and healing skills outside a fight'),
  ('🩹 Tend', '🩹 Підлікуватись', '🩹 Tend'),
  ('Warded: the gloom takes nothing', 'Оберіг: морок не забирає нічого', 'Warded: the gloom takes nothing'),
  ('❤ {0} / {1} HP', '❤ {0} / {1} HP', '❤ {0} / {1} HP'),
  ('💧 {0} / {1} mana', '💧 {0} / {1} мани', '💧 {0} / {1} mana'),
  ('🛡 warded for {0}', '🛡 оберіг ще {0}', '🛡 warded for {0}'),
  ('Skills outside a fight', 'Вміння поза боєм', 'Skills outside a fight'),
  ('Equipped support skills that heal, restore mana or raise a shield. Outside a fight a shield becomes a ward against the gloom, and each turn of cooldown lasts 15 seconds.', 'Споряджені вміння підтримки, які зцілюють, відновлюють ману чи ставлять щит. Поза боєм щит стає оберегом від мороку, а кожен хід перезарядки триває 15 секунд.', 'Equipped support skills that heal, restore mana or raise a shield. Outside a fight a shield becomes a ward against the gloom, and each turn of cooldown lasts 15 seconds.'),
  ('Outside a fight, Use takes medicine, healing potions and mana potions straight from here, one every 20 seconds. In a fight, the Items panel (key I) uses anything here; B and M use the belt''s two quick slots, and auto-combat uses them too. Red counts are over what your belt carries: you keep them, but can''t get more of that kind until you are under.', 'Поза боєм кнопка «Використати» бере ліки, зілля зцілення та зілля мани просто звідси, одне кожні 20 секунд. У бою панель Предметів (клавіша I) використовує будь-що звідси; B і M використовують два швидкі гнізда пояса, і автобій теж ними користується. Червоні числа — понад те, що вміщує ваш пояс: вони лишаються у вас, але більше такого не взяти, доки не стане менше.', 'Outside a fight, Use takes medicine, healing potions and mana potions straight from here, one every 20 seconds. In a fight, the Items panel (key I) uses anything here; B and M use the belt''s two quick slots, and auto-combat uses them too. Red counts are over what your belt carries: you keep them, but can''t get more of that kind until you are under.'),
  ('restores {0}% mana', 'відновлює {0}% мани', 'restores {0}% mana'),
  ('wards off the gloom for {0}', 'оберігає від мороку {0}', 'wards off the gloom for {0}'),
  ('+{0} HP', '+{0} HP', '+{0} HP'),
  ('+{0} mana', '+{0} мани', '+{0} mana'),
  ('warded for {0}', 'оберіг на {0}', 'warded for {0}'),
  ('Use ({0} s)', 'Використати ({0} с)', 'Use ({0} s)'),
  ('Your fire halves the damage while you gather, but it does not heal. Open the Pouch to use medicine or a healing skill.', 'Ваш вогонь удвічі зменшує шкоду, поки ви збираєте, але не гоїть. Відкрийте Торбинку, щоб використати ліки чи цілюще вміння.', 'Your fire halves the damage while you gather, but it does not heal. Open the Pouch to use medicine or a healing skill.'),
  ('Your fire (a camp fire on Auto-Battle, a torch on the road) halves the damage and keeps some healing going.', 'Ваш вогонь (табірне вогнище в Автобої, смолоскип у дорозі) вдвічі зменшує шкоду і підтримує трохи загоєння.', 'Your fire (a camp fire on Auto-Battle, a torch on the road) halves the damage and keeps some healing going.'),
  ('Open the Pouch to use medicine, potions or a healing or shield skill outside a fight.', 'Відкрийте Торбинку, щоб використати ліки, зілля або цілюще чи щитове вміння поза боєм.', 'Open the Pouch to use medicine, potions or a healing or shield skill outside a fight.'),
  ('On Auto-Battle and on the road you keep a fire at night: the dark takes half as much, and you heal at {0}% of the usual speed. If even that cannot keep up, Auto-Battle stops. While gathering in the wild the fire halves the damage but does not heal. A town''s own works and a guild''s works are hearth places. From the Pouch you can use medicine, potions and healing or shield skills outside a fight; a shield wards off the gloom for a while.', 'В Автобої та в дорозі ви вночі тримаєте вогонь: темрява забирає вдвічі менше, а ви гоїтеся на {0}% звичної швидкості. Якщо й цього не досить, Автобій зупиняється. Під час збирання в дикій місцевості вогонь удвічі зменшує шкоду, але не гоїть. Власні промисли міста й промисли гільдії — це місця з вогнищем. З Торбинки можна використати ліки, зілля та цілющі чи щитові вміння поза боєм; щит на якийсь час оберігає від мороку.', 'On Auto-Battle and on the road you keep a fire at night: the dark takes half as much, and you heal at {0}% of the usual speed. If even that cannot keep up, Auto-Battle stops. While gathering in the wild the fire halves the damage but does not heal. A town''s own works and a guild''s works are hearth places. From the Pouch you can use medicine, potions and healing or shield skills outside a fight; a shield wards off the gloom for a while.'),
  ('A light of your own', 'Власне світло', 'A light of your own'),
  ('You can tend yourself outside a fight. The Pouch (key P, or the new Tend button beside the gloom warning) has a Use button on medicine, healing potions and mana potions: one every 20 seconds, with no per-fight limit.', 'Тепер можна підлікуватися поза боєм. У Торбинці (клавіша P або нова кнопка «Підлікуватись» біля попередження про морок) на ліках, зіллях зцілення та зіллях мани є кнопка «Використати»: одне кожні 20 секунд, без обмеження на бій.', 'You can tend yourself outside a fight. The Pouch (key P, or the new Tend button beside the gloom warning) has a Use button on medicine, healing potions and mana potions: one every 20 seconds, with no per-fight limit.'),
  ('Skills outside a fight. Equipped support skills that heal, restore mana or raise a shield can be used from the Pouch for their mana. Each turn of cooldown lasts 15 seconds. A shield becomes a ward against the gloom: a 30% shield keeps the dark off for a minute and a half.', 'Вміння поза боєм. Споряджені вміння підтримки, які зцілюють, відновлюють ману чи ставлять щит, можна використати з Торбинки за їхню ману. Кожен хід перезарядки триває 15 секунд. Щит стає оберегом від мороку: щит 30% тримає темряву осторонь півтори хвилини.', 'Skills outside a fight. Equipped support skills that heal, restore mana or raise a shield can be used from the Pouch for their mana. Each turn of cooldown lasts 15 seconds. A shield becomes a ward against the gloom: a 30% shield keeps the dark off for a minute and a half.'),
  ('The dark now reaches gathering sites. While you gather in the wild at night (by hand or on Auto-Gathering) your fire still halves what the gloom takes, but it no longer heals you, so your HP goes down. Before, the fire out-healed the dark and the night did nothing.', 'Темрява тепер дістає і до місць збирання. Поки ви вночі збираєте в дикій місцевості (вручну чи в Автозборі), ваш вогонь і далі вдвічі зменшує те, що забирає морок, але більше не гоїть, тож HP спадає. Раніше вогонь гоїв швидше, ніж забирала темрява, і ніч нічого не робила.', 'The dark now reaches gathering sites. While you gather in the wild at night (by hand or on Auto-Gathering) your fire still halves what the gloom takes, but it no longer heals you, so your HP goes down. Before, the fire out-healed the dark and the night did nothing.'),
  ('Protected works are safe at any hour: a town''s own mine, timber yard, garden and fishing place, and a guild''s works founded on a site. No gloom and no night ambushes there.', 'Захищені промисли безпечні о будь-якій годині: власна копальня, лісосклад, сад і рибне місце міста та промисли гільдії, засновані на ділянці. Там немає ні мороку, ні нічних засідок.', 'Protected works are safe at any hour: a town''s own mine, timber yard, garden and fishing place, and a guild''s works founded on a site. No gloom and no night ambushes there.'),
  ('A hero felled by the dark while gathering keeps everything gathered up to then.', 'Герой, якого темрява здолала під час збирання, зберігає все, що встиг зібрати.', 'A hero felled by the dark while gathering keeps everything gathered up to then.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.27.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (8)
with t(k, uk, src) as (values
  ('e_field_equip_first', 'Спершу спорядіть це вміння', 'Equip the skill first'),
  ('e_field_fight_only', '{0} діє лише в бою', '{0} only works in a fight'),
  ('e_field_in_fight', 'Ви в бою: користуйтеся кнопками бою', 'You are in a fight: use the fight''s own buttons'),
  ('e_field_item_wait', 'Зачекайте хвильку перед наступним ({0} с)', 'You need a moment before the next one ({0} s)'),
  ('e_field_no_need', '{0} зараз нічого не дасть', '{0} would do nothing now'),
  ('e_field_none_left', 'У вас не лишилося: {0}', 'You have no {0} left'),
  ('e_field_only_medicine', 'Поза боєм діють лише ліки та зілля', 'Only medicine and potions work outside a fight'),
  ('e_field_skill_wait', '{0} ще не готове ({1} с)', '{0} is not ready yet ({1} s)')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.27.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
