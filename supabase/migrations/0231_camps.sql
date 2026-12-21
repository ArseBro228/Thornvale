-- v0.32.2: Camps, step 4 of the cooking and camps plan: a hero pitches a camp in the wild and feeds it firewood.
-- The free fire (Auto-Battle, gathering, crafting, the road) stays as it was. A burning camp is the upgrade for
-- whoever owns it while they stay in that place: the night gloom takes a quarter instead of half, healing runs at
-- 75% at least (gathering and crafting too), and the dark finds an idle hero three times less often.
-- * camp_make(): any wild place (not a city, village, hearth place or dungeon), not on the road or in a fight.
--   Burns camp_wood logs (any log; the cheapest go first). One camp per hero: a new one replaces the old.
-- * camp_feed(n): more logs, camp_wood_secs each, up to camp_max_hours of fire.
-- * camp_strike(): take the camp down. A dead fire stays pitched until struck, and can be fed again.
-- * Grocers sell Birch Logs as firewood.
-- The camp's fire end is a break point in the HP reckoning, and HP is written down before any camp change.
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('camp_wood',       10,   'logs it takes to make camp'),
  ('camp_wood_secs',  720,  'seconds of fire from one log'),
  ('camp_max_hours',  12,   'a camp fire can be stacked for this many hours at most'),
  ('camp_drain',      0.25, 'a burning camp: the night gloom takes this share'),
  ('camp_regen',      0.75, 'a burning camp: natural healing at this share at least'),
  ('camp_prowl_mult', 3,    'a burning camp: the dark finds an idle hero this many times less often')
on conflict (key) do nothing;

create table if not exists public.camps (
  id bigserial primary key,
  owner_id uuid not null unique references public.characters (id) on delete cascade,
  zone_id text not null references public.zones (id) on delete cascade,
  made_at timestamptz not null default now(),
  lit_until timestamptz not null,
  -- step 6 (shared fires): who may sit at it
  open_to text not null default 'friends' check (open_to in ('all', 'friends', 'me')),
  -- step 5 (camp gear)
  gear jsonb not null default '{}'::jsonb
);
create index if not exists camps_zone on public.camps (zone_id);
alter table public.camps enable row level security;

-- When the fire of the camp this hero sits at goes out (null: no camp here). It may be in the past.
create or replace function public.hero_pitch(c public.characters) returns timestamptz
language sql stable security definer set search_path = public as $$
  select k.lit_until from public.camps k
   where k.owner_id = c.id and k.zone_id = c.location and coalesce(c.action, '') <> 'travel' and c.group_auto is null
$$;

-- The gloom at a burning camp.
create or replace function public.camp_parts(g integer, night boolean, wmult numeric, out regen numeric, out tick numeric)
language plpgsql stable as $$
declare p record;
begin
  p := public.gloom_parts(g, night, false, wmult);
  regen := p.regen; tick := p.tick;
  if g <= 0 then return; end if;
  tick := tick * public.ct('camp_drain');
  regen := greatest(regen, public.ct('camp_regen'));
end $$;

-- HP is reckoned with the camp; its fire's end is a break point.
select pg_temp.patch('public.gloom_hp(public.characters, integer, integer, timestamptz)'::regprocedure,
  $a$shelter numeric := public.siege_shelter(c);$a$,
  $b$shelter numeric := public.siege_shelter(c); pit timestamptz := public.hero_pitch(c);  /* v0322 camps */$b$);
select pg_temp.patch('public.gloom_hp(public.characters, integer, integer, timestamptz)'::regprocedure,
  $a$    tick := tick * shelter;$a$,
  $b$    if pit is not null and a < pit then  /* v0322 camps */
      se := least(se, pit);
      select cp.regen, cp.tick into regen, tick from public.camp_parts(g, night, w) cp;
    end if;
    tick := tick * shelter;$b$);

-- Auto-Battle rests by the camp's numbers.
select pg_temp.patch('public.rest_secs(public.characters, integer, integer, integer, timestamptz)'::regprocedure,
  $a$  rate := p.regen / 120 - p.tick / 5;$a$,
  $b$  if public.hero_pitch(c) > t then  /* v0322 camps */
    p := public.camp_parts(g, z.dungeon is null and public.world_night(t), case when z.dungeon is null then public.clime_fx(z.region, 'gloom', t) else 1 end);
  end if;
  rate := p.regen / 120 - p.tick / 5;$b$);

-- An idle hero at a burning camp is found less often.
select pg_temp.patch('public.night_watch(uuid)'::regprocedure,
  $a$      update public.characters set prowl_at = now() + make_interval(secs => secs) where id = cid;$a$,
  $b$      if public.hero_pitch(c) > now() then secs := secs * public.ct('camp_prowl_mult'); end if;  /* v0322 camps */
      update public.characters set prowl_at = now() + make_interval(secs => secs) where id = cid;$b$);

-- What the client shows.
create or replace function public.camp_json(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', k.id, 'zone', k.zone_id, 'zone_name', z.name, 'region', z.region,
           'lit_until', k.lit_until, 'lit', k.lit_until > now(), 'made_at', k.made_at,
           'here', k.zone_id = ch.location and coalesce(ch.action, '') <> 'travel', 'open_to', k.open_to, 'gear', k.gear)
    from public.camps k join public.zones z on z.id = k.zone_id join public.characters ch on ch.id = k.owner_id
   where k.owner_id = cid
$$;
select pg_temp.patch('public.clime_state(uuid)'::regprocedure,
  $a$  fx := '{}'::jsonb;
  foreach k$a$,
  $b$  if public.hero_pitch(c) > now() then  /* v0322 camps */
    p := public.camp_parts(g, ph.night and z.dungeon is null, case when z.dungeon is null then public.clime_fx(r.id, 'gloom', now()) else 1 end);
  end if;
  fx := '{}'::jsonb;
  foreach k$b$);
select pg_temp.patch('public.clime_state(uuid)'::regprocedure,
  $a$    'fire_heals', public.hero_fire_heals(c),$a$,
  $b$    'fire_heals', public.hero_fire_heals(c) or coalesce(public.hero_pitch(c) > now(), false),
    'pitched', coalesce(public.hero_pitch(c) > now(), false),
    'my_camp', public.camp_json(c.id),  /* v0322 camps */$b$);

-- Logs in the Resource Bag, cheapest first.
create or replace function public.camp_burn(cid uuid, n int) returns int
language plpgsql security definer set search_path = public as $$
declare left_ int := n; r record; take int;
begin
  if (select coalesce(sum(cr.qty), 0) from public.character_resources cr join public.resources x on x.id = cr.resource_id
       where cr.character_id = cid and x.kind = 'wood' and cr.qty > 0) < n then
    raise exception 'You need % logs of firewood', n using detail = public.err_ev('e_camp_wood', jsonb_build_array(n));
  end if;
  for r in select cr.resource_id, cr.qty from public.character_resources cr join public.resources x on x.id = cr.resource_id
            where cr.character_id = cid and x.kind = 'wood' and cr.qty > 0 order by x.value, x.tier, x.id loop
    take := least(left_, r.qty);
    perform public.res_take(cid, r.resource_id, take);
    left_ := left_ - take;
    exit when left_ <= 0;
  end loop;
  return n;
end $$;

-- HP written down before the camp changes, so the old rules count up to now.
create or replace function public.camp_stamp(cid uuid) returns void
language sql security definer set search_path = public as $$
  update public.characters set hp = public.hp_at(cid, now()), hp_updated_at = now() where id = cid and hp_updated_at < now();
$$;

create or replace function public.camp_make() returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); old public.camps; n int := public.ct('camp_wood')::int; z public.zones;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into c from public.characters where id = c.id for update;
  if c.action = 'fight' then raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb); end if;
  if c.action = 'travel' or c.group_auto is not null then raise exception 'You are busy' using detail = public.err_ev('e_are_busy', '[]'::jsonb); end if;
  if not public.zone_wild(c.location) then
    raise exception 'You can make camp only in the wild' using detail = public.err_ev('e_camp_wild', '[]'::jsonb);
  end if;
  select * into z from public.zones where id = c.location;
  select * into old from public.camps where owner_id = c.id;
  if old.id is not null and old.zone_id = c.location then
    raise exception 'Your camp is already here' using detail = public.err_ev('e_camp_here', '[]'::jsonb);
  end if;
  perform public.camp_burn(c.id, n);
  perform public.camp_stamp(c.id);
  if old.id is not null then
    delete from public.camps where id = old.id;
    perform public.write_log(c.id, 'info', format('You leave your old camp at %s to the wind.', (select name from public.zones where id = old.zone_id)));
  end if;
  insert into public.camps (owner_id, zone_id, lit_until) values (c.id, c.location, now() + make_interval(secs => n * public.ct('camp_wood_secs')));
  perform public.write_log(c.id, 'info', format('You make camp at %s and light the fire.', z.name));
  return public.camp_json(c.id);
end $$;

create or replace function public.camp_feed(p_logs integer) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); k public.camps; n int; room numeric; per numeric := public.ct('camp_wood_secs');
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into k from public.camps where owner_id = c.id for update;
  if k.id is null then raise exception 'You have no camp' using detail = public.err_ev('e_camp_none', '[]'::jsonb); end if;
  if k.zone_id <> c.location or c.action = 'travel' then
    raise exception 'Go back to your camp first' using detail = public.err_ev('e_camp_away', '[]'::jsonb);
  end if;
  room := public.ct('camp_max_hours') * 3600 - greatest(0, extract(epoch from k.lit_until - now()));
  n := least(greatest(coalesce(p_logs, 0), 0), floor(room / per)::int);
  if n <= 0 then
    raise exception 'The fire is stacked for % hours already', public.ct('camp_max_hours')::int
      using detail = public.err_ev('e_camp_full', jsonb_build_array(public.ct('camp_max_hours')::int));
  end if;
  perform public.camp_burn(c.id, n);
  perform public.camp_stamp(c.id);
  update public.camps set lit_until = greatest(lit_until, now()) + make_interval(secs => n * per) where id = k.id;
  return public.camp_json(c.id);
end $$;

create or replace function public.camp_strike() returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); k public.camps;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into k from public.camps where owner_id = c.id for update;
  if k.id is null then raise exception 'You have no camp' using detail = public.err_ev('e_camp_none', '[]'::jsonb); end if;
  perform public.camp_stamp(c.id);
  delete from public.camps where id = k.id;
  perform public.write_log(c.id, 'info', format('You strike camp at %s.', (select name from public.zones where id = k.zone_id)));
end $$;

-- Firewood at the Grocer: Birch Logs.
create or replace function public.grocer_goods() returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character(); t int; mult numeric;
begin
  if c.id is null then return null; end if;
  t := public.grocer_tier(c.location);
  mult := public.land_food_price((select z.region from public.zones z where z.id = c.location));
  return json_build_object('tier', t, 'free', greatest(0, public.res_cap(c.id) - public.res_used(c.id)),
    'goods', coalesce((select json_agg(json_build_object('id', x.id, 'name', x.name, 'tier', x.tier, 'family', x.family, 'price', ceil(x.value * 2 * mult)::int,
                                                         'have', coalesce((select cr.qty from public.character_resources cr where cr.character_id = c.id and cr.resource_id = x.id), 0))
                                       order by x.fw, x.tier, x.sort)
                         from (select r.id, r.name, r.tier, r.value, r.sort, g.family, 0 fw
                                 from public.ingredients g join public.resources r on r.id = g.id
                                where g.source = 'farm' and r.tier <= t
                               union all
                               select r.id, r.name, r.tier, r.value, r.sort, 'firewood', 1  /* v0322 camps */
                                 from public.resources r where r.id = 'wood_1') x), '[]'::json));
end $$;
select pg_temp.patch('public.buy_food(text, integer)'::regprocedure,
  $a$  if r.id is null or g.source is distinct from 'farm' or r.tier > public.grocer_tier(c.location) then$a$,
  $b$  if r.id is null or (r.id <> 'wood_1' and (g.source is distinct from 'farm' or r.tier > public.grocer_tier(c.location))) then  /* v0322 firewood */$b$);

insert into public.play_rules (fn, kind) values ('camp_make', 'act'), ('camp_feed', 'act'), ('camp_strike', 'act') on conflict (fn) do nothing;

-- hero_pitch and camp_parts are read inside the HP reckoning, which some callers run as the player: left open.
revoke all on function public.camp_json(uuid), public.camp_burn(uuid, integer), public.camp_stamp(uuid) from public, anon, authenticated;
revoke all on function public.camp_make(), public.camp_feed(integer), public.camp_strike() from public, anon;
grant execute on function public.camp_make(), public.camp_feed(integer), public.camp_strike() to authenticated;

-- ---- Ukrainian (written by scripts/l10n0231/gen.mjs) ----
-- Interface, patch notes and journal lines (25)
with t(k, uk, src) as (values
  ('Farm goods for the pot, by the sack: grain, vegetables, milk, eggs and cheese, up to tier {0} here (lands of level {1}). Well water costs nothing (you can also draw it at any city well from the Consumables window). Everything goes into your Resource Bag ({2} free). Cooks will turn these into meals; fish, meat, herbs and fruit come from fishing, hunting and gathering. Birch Logs are firewood for a camp in the wild.', 'Фермерські продукти для казана, мішками: зерно, овочі, молоко, яйця й сир, тут до рівня {0} (краї рівня {1}). Колодязна вода нічого не коштує (її також можна набрати з будь-якого міського колодязя у вікні витратних речей). Усе йде до вашої Торби ресурсів (вільно {2}). Кухарі перетворять це на страви; рибу, м’ясо, трави й плоди дають риболовля, полювання та збиральництво. Березові колоди — дрова для табору в дикому краї.', 'Farm goods for the pot, by the sack: grain, vegetables, milk, eggs and cheese, up to tier {0} here (lands of level {1}). Well water costs nothing (you can also draw it at any city well from the Consumables window). Everything goes into your Resource Bag ({2} free). Cooks will turn these into meals; fish, meat, herbs and fruit come from fishing, hunting and gathering. Birch Logs are firewood for a camp in the wild.'),
  ('firewood for a camp', 'дрова для табору', 'firewood for a camp'),
  ('<strong>Pitched camps.</strong> In any wild place (not a city, village, hearth place or dungeon) you can make camp from the sky window (the sky chip in the top bar) with 10 logs of firewood. Any log will do, cheapest first; Grocers sell Birch Logs. A log burns 12 minutes, so 10 logs give 2 hours, and you can stack the fire up to 12 hours. While you stay in that place and the fire burns, the night takes a quarter instead of half, you heal at 75% of the usual speed at least (gathering and crafting too, and Auto-Battle rests by those numbers), and the dark finds you three times less often when you stand idle. You have one camp: making another elsewhere leaves the old one. A dead fire stays pitched until you strike it, and the region map marks it with ⛺.', '<strong>Табори.</strong> У будь-якому дикому місці (не в місті, селі, місці з вогнищем чи підземеллі) можна стати табором із вікна неба (значок неба у верхній панелі), маючи 10 колод дров. Підійде будь-яка колода, спершу найдешевші; Бакалійники продають березові колоди. Колода горить 12 хвилин, тож 10 колод дають 2 години, а вогонь можна запасти до 12 годин. Поки ви в цьому місці й вогонь горить, ніч забирає чверть замість половини, ви гоїтеся щонайменше на 75% звичної швидкості (і під час збирання та ремесла, а Автобій відпочиває за цими числами), а темрява знаходить вас утричі рідше, коли ви стоїте без діла. Табір у вас один: новий деінде покидає старий. Згаслий вогонь лишається табором, доки ви його не згорнете, і мапа краю позначає його ⛺.', '<strong>Pitched camps.</strong> In any wild place (not a city, village, hearth place or dungeon) you can make camp from the sky window (the sky chip in the top bar) with 10 logs of firewood. Any log will do, cheapest first; Grocers sell Birch Logs. A log burns 12 minutes, so 10 logs give 2 hours, and you can stack the fire up to 12 hours. While you stay in that place and the fire burns, the night takes a quarter instead of half, you heal at 75% of the usual speed at least (gathering and crafting too, and Auto-Battle rests by those numbers), and the dark finds you three times less often when you stand idle. You have one camp: making another elsewhere leaves the old one. A dead fire stays pitched until you strike it, and the region map marks it with ⛺.'),
  ('your camp holds it back', 'ваш табір стримує його', 'your camp holds it back'),
  ('Your camp''s fire holds the dark to a quarter and keeps you healing.', 'Вогонь вашого табору стримує темряву до чверті й не дає ранам стояти.', 'Your camp''s fire holds the dark to a quarter and keeps you healing.'),
  ('Your camp', 'Ваш табір', 'Your camp'),
  ('Your camp at {0}', 'Ваш табір: {0}', 'Your camp at {0}'),
  ('The fire burns for {0} more.', 'Вогонь горітиме ще {0}.', 'The fire burns for {0} more.'),
  ('The fire is out. Feed it to light it again.', 'Вогонь згас. Підкиньте дров, щоб розпалити знову.', 'The fire is out. Feed it to light it again.'),
  ('While you stay here the night takes a quarter instead of half, you heal at 75% of the usual speed at least (gathering and crafting too), and the dark finds you three times less often.', 'Поки ви тут, ніч забирає чверть замість половини, ви гоїтеся щонайменше на 75% звичної швидкості (і під час збирання та ремесла), а темрява знаходить вас утричі рідше.', 'While you stay here the night takes a quarter instead of half, you heal at 75% of the usual speed at least (gathering and crafting too), and the dark finds you three times less often.'),
  ('A camp only helps while you are there.', 'Табір допомагає, лише поки ви в ньому.', 'A camp only helps while you are there.'),
  ('Add 5 logs (+1 h)', 'Підкинути 5 колод (+1 год)', 'Add 5 logs (+1 h)'),
  ('Stack to {0} h', 'Запасти до {0} год', 'Stack to {0} h'),
  ('Make camp here instead', 'Стати табором тут', 'Make camp here instead'),
  ('Strike camp', 'Згорнути табір', 'Strike camp'),
  ('{0} logs in your bag', 'Колод у торбі: {0}', '{0} logs in your bag'),
  ('No camp', 'Табору немає', 'No camp'),
  ('Make camp here with {0} logs of firewood ({1} hours of fire, {2} minutes a log, up to {3} hours). While you stay by it, the night takes a quarter instead of half and you heal at 75% of the usual speed at least. Any log will do; Grocers sell Birch Logs.', 'Станьте тут табором, маючи {0} колод дров ({1} год вогню, {2} хв на колоду, до {3} год). Поки ви біля нього, ніч забирає чверть замість половини, а ви гоїтеся щонайменше на 75% звичної швидкості. Підійде будь-яка колода; Бакалійники продають березові колоди.', 'Make camp here with {0} logs of firewood ({1} hours of fire, {2} minutes a log, up to {3} hours). While you stay by it, the night takes a quarter instead of half and you heal at 75% of the usual speed at least. Any log will do; Grocers sell Birch Logs.'),
  ('Make camp', 'Стати табором', 'Make camp'),
  ('Your camp (the fire is out)', 'Ваш табір (вогонь згас)', 'Your camp (the fire is out)'),
  ('Cooking and camps, part 4: pitched camps. In the wild, make camp with 10 logs of firewood from the sky window (tap the sky chip in the top bar). A log burns 12 minutes and you can stack up to 12 hours. While you stay by your burning camp the night gloom takes a quarter instead of half, you heal at 75% of the usual speed at least, also while gathering and crafting, Auto-Battle rests by those numbers, and the dark finds you three times less often when you stand idle.', 'Кулінарія й табори, частина 4: табори. У дикому краї станьте табором із 10 колодами дров у вікні неба (торкніться значка неба у верхній панелі). Колода горить 12 хвилин, а запасти можна до 12 годин. Поки ви біля свого вогню, нічний морок забирає чверть замість половини, ви гоїтеся щонайменше на 75% звичної швидкості, також під час збирання й ремесла, Автобій відпочиває за цими числами, а темрява знаходить вас утричі рідше, коли ви стоїте без діла.', 'Cooking and camps, part 4: pitched camps. In the wild, make camp with 10 logs of firewood from the sky window (tap the sky chip in the top bar). A log burns 12 minutes and you can stack up to 12 hours. While you stay by your burning camp the night gloom takes a quarter instead of half, you heal at 75% of the usual speed at least, also while gathering and crafting, Auto-Battle rests by those numbers, and the dark finds you three times less often when you stand idle.'),
  ('One camp per hero, marked ⛺ on the region map. Any log burns, cheapest first, and every Grocer now sells Birch Logs as firewood. The free fire on Auto-Battle, gathering and the road works as before.', 'Один табір на героя, позначений ⛺ на мапі краю. Горить будь-яка колода, спершу найдешевші, а кожен Бакалійник тепер продає березові колоди як дрова. Безплатний вогонь в Автобої, під час збирання та в дорозі працює, як і раніше.', 'One camp per hero, marked ⛺ on the region map. Any log burns, cheapest first, and every Grocer now sells Birch Logs as firewood. The free fire on Auto-Battle, gathering and the road works as before.'),
  ('You leave your old camp at {0} to the wind.', 'Ви лишаєте свій старий табір ({0}) на вітер.', 'You leave your old camp at {0} to the wind.'),
  ('You make camp at {0} and light the fire.', 'Ви стаєте табором ({0}) і розпалюєте вогонь.', 'You make camp at {0} and light the fire.'),
  ('You strike camp at {0}.', 'Ви згортаєте табір ({0}).', 'You strike camp at {0}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.32.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (6)
with t(k, uk, src) as (values
  ('e_camp_away', 'Спершу поверніться до свого табору', 'Go back to your camp first'),
  ('e_camp_full', 'Вогонь уже запасено на {0} год', 'The fire is stacked for {0} hours already'),
  ('e_camp_here', 'Ваш табір уже тут', 'Your camp is already here'),
  ('e_camp_none', 'У вас немає табору', 'You have no camp'),
  ('e_camp_wild', 'Стати табором можна лише в дикому краї', 'You can make camp only in the wild'),
  ('e_camp_wood', 'Потрібно {0} колод дров', 'You need {0} logs of firewood')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.32.2 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
