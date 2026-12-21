-- v0.32.3: Shared fires, step 6 of the cooking and camps plan (step 5, camp gear, waits for the tool update).
-- * Other heroes in the same place can sit at a burning camp (camp_sit) and get the camp's night rules while they
--   stay there. The owner picks who may sit (camp_open): everyone, party + guild + friends (the default), or only
--   the owner. Leaving the place, or taking to the road, gets up from the fire.
-- * The owner learns camp_guest_xp Cooking XP for every guest hour at a burning fire.
-- * cook_feast(): at a burning camp or in a city Kitchen, a pot of feast_times x the ingredients is served at once
--   to everyone at the fire (or the cook's party in the Kitchen). Each diner gets the dish's bonus and fills their
--   Hunger and Thirst without using their own Larder; the cook keeps the portions. Needs at least one other diner.
-- * Night raids are the night attack on an idle hero (a third as often at a camp); guests can join that fight with
--   Call for help as before.
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('camp_guest_xp', 20, 'Cooking XP the owner of a camp learns for every guest hour at a burning fire'),
  ('feast_times',   3,  'a feast is a pot of this many times the ingredients')
on conflict (key) do nothing;

alter table public.characters add column if not exists camp_sit bigint references public.camps (id) on delete set null;
alter table public.characters add column if not exists camp_sit_at timestamptz;

-- The fire of the camp this hero sits at: their own, or the one they joined.
create or replace function public.hero_pitch(c public.characters) returns timestamptz
language sql stable security definer set search_path = public as $$
  select max(k.lit_until) from public.camps k
   where (k.owner_id = c.id or k.id = c.camp_sit) and k.zone_id = c.location
     and coalesce(c.action, '') <> 'travel' and c.group_auto is null
$$;

create or replace function public.camp_may_sit(k public.camps, cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select k.owner_id = cid or k.open_to = 'all'
      or (k.open_to = 'friends' and (
            exists (select 1 from public.friends f where f.owner = k.owner_id and f.friend = cid)
         or coalesce(public.party_of(cid) = public.party_of(k.owner_id), false)
         or coalesce(public.guild_of(cid) = public.guild_of(k.owner_id), false)))
$$;

-- HP of the owner and every guest written down before the fire changes.
create or replace function public.camp_stamp_all(kid bigint) returns void
language sql security definer set search_path = public as $$
  update public.characters ch set hp = public.hp_at(ch.id, now()), hp_updated_at = now()
   where (ch.id = (select owner_id from public.camps where id = kid) or ch.camp_sit = kid) and ch.hp_updated_at < now();
$$;

-- The owner's Cooking XP for a guest's time at the fire.
create or replace function public.camp_guest_pay(kid bigint, cid uuid, since timestamptz) returns void
language plpgsql security definer set search_path = public as $$
declare k public.camps; h numeric;
begin
  select * into k from public.camps where id = kid;
  if k.id is null or k.owner_id = cid or since is null then return; end if;
  h := extract(epoch from least(now(), k.lit_until) - greatest(since, k.made_at)) / 3600;
  if h > 0 and floor(h * public.ct('camp_guest_xp')) >= 1 then
    perform public.prof_gain(k.owner_id, 'cooking', floor(h * public.ct('camp_guest_xp'))::int);
  end if;
end $$;

-- Leaving the place or taking to the road gets a guest up from the fire.
create or replace function public.characters_camp_leave() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.camp_sit is not null and new.camp_sit is not distinct from old.camp_sit
     and (new.location is distinct from old.location or coalesce(new.action, '') = 'travel' or new.group_auto is not null) then
    perform public.camp_guest_pay(old.camp_sit, old.id, old.camp_sit_at);
    new.camp_sit := null; new.camp_sit_at := null;
  end if;
  return new;
end $$;
drop trigger if exists characters_camp_leave on public.characters;
create trigger characters_camp_leave before update of location, action, group_auto on public.characters
  for each row execute function public.characters_camp_leave();

-- The owner's fire changes for the guests too.
select pg_temp.patch('public.camp_feed(integer)'::regprocedure,
  $a$  perform public.camp_stamp(c.id);$a$,
  $b$  perform public.camp_stamp_all(k.id);  /* v0323 guests */$b$);
select pg_temp.patch('public.camp_strike()'::regprocedure,
  $a$  perform public.camp_stamp(c.id);$a$,
  $b$  perform public.camp_stamp_all(k.id);  /* v0323 guests */
  perform public.camp_guest_pay(k.id, g.id, g.camp_sit_at) from public.characters g where g.camp_sit = k.id;$b$);
select pg_temp.patch('public.camp_make()'::regprocedure,
  $a$  if old.id is not null then
    delete from public.camps where id = old.id;$a$,
  $b$  if old.id is not null then
    perform public.camp_stamp_all(old.id);  /* v0323 guests */
    perform public.camp_guest_pay(old.id, g.id, g.camp_sit_at) from public.characters g where g.camp_sit = old.id;
    delete from public.camps where id = old.id;$b$);

-- Sitting down and getting up.
create or replace function public.camp_sit(p_camp bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); k public.camps;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into k from public.camps where id = p_camp;
  if k.id is null or k.zone_id <> c.location or c.action = 'travel' then
    raise exception 'There is no such camp here' using detail = public.err_ev('e_camp_not_here', '[]'::jsonb);
  end if;
  if c.action = 'fight' then raise exception 'Finish your fight first' using detail = public.err_ev('e_finish_fight_first', '[]'::jsonb); end if;
  if k.owner_id = c.id then return public.camp_json(c.id); end if;
  if k.lit_until <= now() then raise exception 'That fire is out' using detail = public.err_ev('e_camp_out', '[]'::jsonb); end if;
  if not public.camp_may_sit(k, c.id) then
    raise exception 'The owner keeps this fire to themselves' using detail = public.err_ev('e_camp_closed', '[]'::jsonb);
  end if;
  if c.camp_sit is not distinct from k.id then return public.camp_here(c.id); end if;
  perform public.camp_stamp(c.id);
  if c.camp_sit is not null then perform public.camp_guest_pay(c.camp_sit, c.id, c.camp_sit_at); end if;
  update public.characters set camp_sit = k.id, camp_sit_at = now() where id = c.id;
  perform public.write_log(c.id, 'info', format('You sit down at %s''s fire.', (select name from public.characters where id = k.owner_id)));
  return public.camp_here(c.id);
end $$;

create or replace function public.camp_leave() returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null or c.camp_sit is null then return; end if;
  perform public.camp_stamp(c.id);
  perform public.camp_guest_pay(c.camp_sit, c.id, c.camp_sit_at);
  update public.characters set camp_sit = null, camp_sit_at = null where id = c.id;
end $$;

-- Who may sit at my fire.
create or replace function public.camp_open(p_open text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); k public.camps;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if p_open not in ('all', 'friends', 'me') then raise exception 'Unknown choice' using detail = public.err_ev('e_camp_open', '[]'::jsonb); end if;
  select * into k from public.camps where owner_id = c.id for update;
  if k.id is null then raise exception 'You have no camp' using detail = public.err_ev('e_camp_none', '[]'::jsonb); end if;
  update public.camps set open_to = p_open where id = k.id returning * into k;
  -- guests who may no longer sit get up
  perform public.camp_stamp(g.id), public.camp_guest_pay(k.id, g.id, g.camp_sit_at)
     from public.characters g where g.camp_sit = k.id and not public.camp_may_sit(k, g.id);
  update public.characters g set camp_sit = null, camp_sit_at = null where g.camp_sit = k.id and not public.camp_may_sit(k, g.id);
  return public.camp_json(c.id);
end $$;

-- The camps in the hero's place, for the sky window.
create or replace function public.camp_here(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', k.id, 'owner', o.name, 'mine', k.owner_id = cid,
           'lit_until', k.lit_until, 'lit', k.lit_until > now(), 'open_to', k.open_to,
           'may_sit', public.camp_may_sit(k, cid), 'sitting', k.id = ch.camp_sit,
           'guests', (select count(*) from public.characters g where g.camp_sit = k.id and g.location = k.zone_id))
         order by k.owner_id = cid desc, k.lit_until desc), '[]'::jsonb)
    from public.camps k join public.characters o on o.id = k.owner_id join public.characters ch on ch.id = cid
   where k.zone_id = ch.location and coalesce(ch.action, '') <> 'travel'
     and (k.owner_id = cid or k.lit_until > now())
$$;
create or replace function public.camps_here() returns jsonb
language sql stable security definer set search_path = public as $$
  select public.camp_here((public.my_character()).id)
$$;

select pg_temp.patch('public.camp_json(uuid)'::regprocedure,
  $a$'open_to', k.open_to, 'gear', k.gear)$a$,
  $b$'open_to', k.open_to, 'gear', k.gear,
           'guests', (select count(*) from public.characters g where g.camp_sit = k.id and g.location = k.zone_id))$b$);
select pg_temp.patch('public.clime_state(uuid)'::regprocedure,
  $a$    'my_camp', public.camp_json(c.id),  /* v0322 camps */$a$,
  $b$    'my_camp', public.camp_json(c.id),  /* v0322 camps */
    'sit_camp', (select jsonb_build_object('id', k.id, 'owner', o.name, 'lit_until', k.lit_until, 'lit', k.lit_until > now())
                   from public.camps k join public.characters o on o.id = k.owner_id
                  where k.id = c.camp_sit and k.zone_id = c.location),  /* v0323 guests */$b$);

-- A feast.
create or replace function public.cook_feast(p_items jsonb, p_method text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); kid bigint; kitchen boolean; diners uuid[]; res json; d public.dishes;
  s text; mins int; did uuid; n int := 0; pr record;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.action is not null and c.action <> 'gather' then raise exception 'You are busy' using detail = public.err_ev('e_are_busy', '[]'::jsonb); end if;
  kitchen := public.cook_kitchen(c);
  select k.id into kid from public.camps k
   where (k.owner_id = c.id or k.id = c.camp_sit) and k.zone_id = c.location and k.lit_until > now()
   order by k.owner_id = c.id desc limit 1;
  if kid is null and not kitchen then
    raise exception 'A feast needs a burning camp or a Kitchen' using detail = public.err_ev('e_feast_where', '[]'::jsonb);
  end if;
  select array_agg(g.id) into diners from public.characters g
   where g.id <> c.id and g.location = c.location and coalesce(g.action, '') not in ('travel', 'fight') and g.group_auto is null
     and ((kid is not null and (g.camp_sit = kid or g.id = (select owner_id from public.camps where id = kid)))
          or (public.party_of(c.id) is not null and public.party_of(g.id) = public.party_of(c.id)));
  if coalesce(array_length(diners, 1), 0) = 0 then
    raise exception 'A feast needs someone to share it with' using detail = public.err_ev('e_feast_alone', '[]'::jsonb);
  end if;
  res := public.cook_core(c.id, p_items, p_method, public.ct('feast_times')::int, kitchen);
  if coalesce((res ->> 'made')::int, 0) <= 0 then
    perform public.write_log(c.id, 'info', 'The feast burns. Nobody eats tonight.');
    return jsonb_build_object('served', 0, 'cook', res);
  end if;
  select * into d from public.dishes where id = public.dish_at((res ->> 'dish_id')::bigint, greatest(0, (res ->> 'best')::int));
  s := case when d.drink then 'drink' else 'meal' end;
  pr := public.dish_portion(d);
  foreach did in array diners || c.id loop
    perform public.food_fill(did, pr.nourish, pr.hydrate);
    mins := round(d.minutes * (1 + public.charter_any(did, 'food_time')))::int;
    insert into public.character_meals (character_id, slot, dish_id, until) values (did, s, d.id, now() + make_interval(mins => mins))
    on conflict (character_id, slot) do update set dish_id = excluded.dish_id, until = excluded.until;
    perform public.write_log(did, 'info', format('%s serves a feast: %s. It lasts %s minutes.', c.name, d.name, mins));
    n := n + 1;
  end loop;
  return jsonb_build_object('served', n, 'dish', d.name, 'name_parts', d.name_parts, 'quality', d.quality, 'minutes', d.minutes, 'cook', res);
end $$;

insert into public.play_rules (fn, kind) values ('camp_sit', 'act'), ('camp_leave', 'act'), ('camp_open', 'act'), ('cook_feast', 'act'), ('camps_here', 'read')
on conflict (fn) do nothing;

revoke all on function public.camp_may_sit(public.camps, uuid), public.camp_stamp_all(bigint), public.camp_guest_pay(bigint, uuid, timestamptz),
  public.camp_here(uuid), public.characters_camp_leave() from public, anon, authenticated;
revoke all on function public.camp_sit(bigint), public.camp_leave(), public.camp_open(text), public.camps_here(), public.cook_feast(jsonb, text) from public, anon;
grant execute on function public.camp_sit(bigint), public.camp_leave(), public.camp_open(text), public.camps_here(), public.cook_feast(jsonb, text) to authenticated;

-- ---- Ukrainian (written by scripts/l10n0232/gen.mjs) ----
-- Interface, patch notes and journal lines (31)
with t(k, uk, src) as (values
  ('<strong>Sharing a fire.</strong> Other heroes in the same place see your burning camp in their sky window and can <strong>Sit at the fire</strong>: while they stay in that place they get the camp''s night rules too. You pick who may sit: everyone, your party, guild and friends (the default), or only you. Walking off or taking to the road gets a guest up. You learn a little Cooking for every hour a guest spends at your fire. At night the dark still comes for an idle hero at a camp, a third as often; anyone there can join that fight with Call for help.', '<strong>Спільний вогонь.</strong> Інші герої в тому самому місці бачать ваш палаючий табір у своєму вікні неба й можуть <strong>Сісти біля вогню</strong>: поки вони в цьому місці, для них теж діють нічні правила табору. Ви вибираєте, хто може сідати: усі, ваш загін, гільдія й друзі (типово) або лише ви. Хто відходить чи вирушає в дорогу, той встає від вогню. За кожну годину гостя біля вашого вогню ви трохи вчитеся Кулінарії. Уночі темрява все одно приходить по героя, що стоїть без діла в таборі, утричі рідше; будь-хто поруч може долучитися до того бою через Поклик на допомогу.', '<strong>Sharing a fire.</strong> Other heroes in the same place see your burning camp in their sky window and can <strong>Sit at the fire</strong>: while they stay in that place they get the camp''s night rules too. You pick who may sit: everyone, your party, guild and friends (the default), or only you. Walking off or taking to the road gets a guest up. You learn a little Cooking for every hour a guest spends at your fire. At night the dark still comes for an idle hero at a camp, a third as often; anyone there can join that fight with Call for help.'),
  ('<strong>Feasts.</strong> At a burning camp (yours or one you sit at), or in a city Kitchen, <strong>Serve a feast</strong> cooks the pot with three times the ingredients and serves it at once to everyone at the fire (in a Kitchen, to your party there). Each diner gets the dish''s bonus and fills Hunger and Thirst without using their own Larder; you keep the portions. A feast needs at least one other diner.', '<strong>Бенкети.</strong> У палаючому таборі (вашому чи тому, біля якого ви сидите) або на міській Кухні <strong>Влаштувати бенкет</strong> варить казан із утричі більшою кількістю складників і одразу частує всіх біля вогню (на Кухні — ваш загін там). Кожен отримує бонус страви й наповнює Голод і Спрагу, не витрачаючи власної Комори страв; порції лишаються вам. Для бенкету потрібен хоча б ще один їдець.', '<strong>Feasts.</strong> At a burning camp (yours or one you sit at), or in a city Kitchen, <strong>Serve a feast</strong> cooks the pot with three times the ingredients and serves it at once to everyone at the fire (in a Kitchen, to your party there). Each diner gets the dish''s bonus and fills Hunger and Thirst without using their own Larder; you keep the portions. A feast needs at least one other diner.'),
  ('Three times the ingredients, served at once to everyone at your fire, or to your party in a Kitchen', 'Утричі більше складників, одразу для всіх біля вашого вогню або для вашого загону на Кухні', 'Three times the ingredients, served at once to everyone at your fire, or to your party in a Kitchen'),
  ('Serve a feast', 'Влаштувати бенкет', 'Serve a feast'),
  ('The feast is served to {0}.', 'Бенкет подано, їдців: {0}.', 'The feast is served to {0}.'),
  ('1 guest sits at your fire.', 'Біля вашого вогню сидить 1 гість.', '1 guest sits at your fire.'),
  ('{0} guests sit at your fire.', 'Гостей біля вашого вогню: {0}.', '{0} guests sit at your fire.'),
  ('You learn a little Cooking for every hour they spend there.', 'За кожну їхню годину тут ви трохи вчитеся Кулінарії.', 'You learn a little Cooking for every hour they spend there.'),
  ('Who may sit at your fire', 'Хто може сідати біля вашого вогню', 'Who may sit at your fire'),
  ('Other fires here', 'Інші вогнища тут', 'Other fires here'),
  (' · {0} sitting', ' · сидять: {0}', ' · {0} sitting'),
  ('{0}''s camp · {1} of fire{2}', 'Табір {0} · вогню на {1}{2}', '{0}''s camp · {1} of fire{2}'),
  ('You sit here', 'Ви сидите тут', 'You sit here'),
  ('Get up', 'Встати', 'Get up'),
  ('Sit at the fire', 'Сісти біля вогню', 'Sit at the fire'),
  ('kept to the owner', 'лише для власника', 'kept to the owner'),
  ('for their party, guild and friends', 'для їхнього загону, гільдії й друзів', 'for their party, guild and friends'),
  ('Sitting at a burning camp gives you its night rules while you stay in this place. Walking off gets you up.', 'Біля палаючого табору для вас діють його нічні правила, поки ви в цьому місці. Якщо відійдете — встанете від вогню.', 'Sitting at a burning camp gives you its night rules while you stay in this place. Walking off gets you up.'),
  ('Party, guild and friends', 'Загін, гільдія й друзі', 'Party, guild and friends'),
  ('Only me', 'Лише я', 'Only me'),
  ('Around the fire', 'Біля вогню', 'Around the fire'),
  ('Cooking and camps, part 6: shared fires. Heroes in the same place can sit at your burning camp from the sky window and get its night rules while they stay. Pick who may sit: everyone, your party, guild and friends (the default), or only you. You learn a little Cooking for every hour a guest spends at your fire.', 'Кулінарія й табори, частина 6: спільний вогонь. Герої в тому самому місці можуть сісти біля вашого палаючого табору з вікна неба й отримати його нічні правила, поки вони тут. Виберіть, хто може сідати: усі, ваш загін, гільдія й друзі (типово) або лише ви. За кожну годину гостя біля вашого вогню ви трохи вчитеся Кулінарії.', 'Cooking and camps, part 6: shared fires. Heroes in the same place can sit at your burning camp from the sky window and get its night rules while they stay. Pick who may sit: everyone, your party, guild and friends (the default), or only you. You learn a little Cooking for every hour a guest spends at your fire.'),
  ('Feasts: at a burning camp or in a city Kitchen, Serve a feast cooks a pot with three times the ingredients and serves it at once to everyone at the fire (your party, in a Kitchen). Each diner gets the bonus and fills Hunger and Thirst without using their Larder, and the cook keeps the portions.', 'Бенкети: у палаючому таборі або на міській Кухні «Влаштувати бенкет» варить казан з утричі більшою кількістю складників і одразу частує всіх біля вогню (ваш загін — на Кухні). Кожен отримує бонус і наповнює Голод і Спрагу, не витрачаючи своєї Комори, а порції лишаються кухареві.', 'Feasts: at a burning camp or in a city Kitchen, Serve a feast cooks a pot with three times the ingredients and serves it at once to everyone at the fire (your party, in a Kitchen). Each diner gets the bonus and fills Hunger and Thirst without using their Larder, and the cook keeps the portions.'),
  ('Camp gear (bedroll, tent, cooking stations, ward stakes, hearth-stone) comes after the tool update.', 'Табірне спорядження (спальник, намет, кухонні місця, обережні кілки, камінь-вогнище) з’явиться після оновлення інструментів.', 'Camp gear (bedroll, tent, cooking stations, ward stakes, hearth-stone) comes after the tool update.'),
  ('{0} serves a feast: {1}. It lasts {2} minutes.', '{0} влаштовує бенкет: {1}. Діє {2} хв.', '{0} serves a feast: {1}. It lasts {2} minutes.'),
  ('The feast burns. Nobody eats tonight.', 'Бенкет згорів. Сьогодні ніхто не їсть.', 'The feast burns. Nobody eats tonight.'),
  ('You sit down at {0}''s fire.', 'Ви сідаєте біля вогню: {0}.', 'You sit down at {0}''s fire.'),
  ('Everyone', 'Усі', 'Everyone'),
  ('the camp fire holds it back', 'вогонь табору стримує його', 'the camp fire holds it back'),
  ('{0}''s camp fire holds the dark to a quarter and keeps you healing.', 'Вогонь табору {0} стримує темряву до чверті й не дає ранам стояти.', '{0}''s camp fire holds the dark to a quarter and keeps you healing.'),
  ('Ore, wood, herbs, hides, gems, ingots, planks, leather and essence from the Resource Bag, and dishes and drinks from the Larder.', 'Руда, деревина, трави, шкури, самоцвіти, злитки, дошки, шкіра й есенції з Торби ресурсів, а також страви й напої з Комори страв.', 'Ore, wood, herbs, hides, gems, ingots, planks, leather and essence from the Resource Bag, and dishes and drinks from the Larder.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.32.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (6)
with t(k, uk, src) as (values
  ('e_camp_not_here', 'Тут немає такого табору', 'There is no such camp here'),
  ('e_camp_out', 'Той вогонь згас', 'That fire is out'),
  ('e_camp_closed', 'Власник тримає цей вогонь для себе', 'The owner keeps this fire to themselves'),
  ('e_camp_open', 'Невідомий вибір', 'Unknown choice'),
  ('e_feast_where', 'Для бенкету потрібен палаючий табір або Кухня', 'A feast needs a burning camp or a Kitchen'),
  ('e_feast_alone', 'Для бенкету потрібен хтось, з ким поділитися', 'A feast needs someone to share it with')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.32.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
