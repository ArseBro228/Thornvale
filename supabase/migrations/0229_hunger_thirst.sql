-- v0.32.0: Cooking, step 2 of the cooking and camps plan: Hunger and Thirst, and discoveries worth something.
-- 1. Two meters, 0-100: Hunger (fed) and Thirst (quenched). Eating a dish fills both by its nourishment and water per
--    portion; a sip of water from the Resource Bag fills Thirst. Each drains 10 an hour. At 50 or more a full stomach
--    heals 25% faster outside fights, and a full flask takes 10% off the night gloom and adds 5% gathering yield.
--    An empty meter costs nothing (Arsen picked the bonus-only option, 2026-12-21).
-- 2. A pot nobody has cooked yet shows only its main virtue and a strength range until someone cooks it; the first cook
--    of a dish gets 5x Cooking XP for one pot; the Master Cook (any city) gives one tasting tip every 20 hours.
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('hunger_drain',  10,   'v0.32.0: Hunger points lost an hour'),
  ('thirst_drain',  10,   'v0.32.0: Thirst points lost an hour'),
  ('fed_line',      50,   'v0.32.0: a meter at or above this gives its bonus'),
  ('fed_regen',     0.25, 'v0.32.0: healing outside fights x(1 + this) while fed'),
  ('quench_gloom',  0.10, 'v0.32.0: gloom damage x(1 - this) while quenched'),
  ('quench_gather', 0.05, 'v0.32.0: gathering yield + this while quenched'),
  ('cook_hint_hours', 20, 'v0.32.0: hours between the Master Cook''s tips'),
  ('cook_first_xp', 4,    'v0.32.0: extra pots of Cooking XP for the first cook of a dish')
on conflict (key) do nothing;

alter table public.characters add column if not exists hunger numeric not null default 0;
alter table public.characters add column if not exists thirst numeric not null default 0;
alter table public.characters add column if not exists food_at timestamptz;
alter table public.characters add column if not exists cook_hint_at timestamptz;
alter table public.characters add column if not exists cook_hints jsonb not null default '[]'::jsonb;
comment on column public.characters.hunger is 'v0.32.0: Hunger meter at food_at (drains hunger_drain an hour)';
comment on column public.characters.thirst is 'v0.32.0: Thirst meter at food_at (drains thirst_drain an hour)';

-- ---------------------------------------------------------------------------------------------------------------
-- 1. The meters
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.meter_at(v numeric, at timestamptz, drain numeric, t timestamptz) returns numeric
language sql immutable as $$
  select case when at is null then 0 else greatest(0, coalesce(v, 0) - drain * greatest(0, extract(epoch from t - at)) / 3600) end
$$;
create or replace function public.hero_hunger(c public.characters, t timestamptz default now()) returns numeric language sql stable as $$
  select round(public.meter_at(c.hunger, c.food_at, public.ct('hunger_drain'), t), 1)
$$;
create or replace function public.hero_thirst(c public.characters, t timestamptz default now()) returns numeric language sql stable as $$
  select round(public.meter_at(c.thirst, c.food_at, public.ct('thirst_drain'), t), 1)
$$;
-- Until when a meter stays at or above the line (null when it is below now).
create or replace function public.meter_until(v numeric, at timestamptz, drain numeric) returns timestamptz language sql stable as $$
  select case when at is null or coalesce(v, 0) < public.ct('fed_line') then null
              else at + make_interval(secs => (v - public.ct('fed_line')) / greatest(drain, 0.0001) * 3600) end
$$;

-- Fills the meters (HP so far is settled first, since a full stomach heals faster from now on).
create or replace function public.food_fill(cid uuid, p_hunger numeric, p_thirst numeric) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  select * into c from public.characters where id = cid;
  update public.characters
     set hp = public.hp_at(cid, now()), hp_updated_at = now(),
         hunger = least(100, public.hero_hunger(c) + greatest(0, coalesce(p_hunger, 0))),
         thirst = least(100, public.hero_thirst(c) + greatest(0, coalesce(p_thirst, 0))),
         food_at = now()
   where id = cid;
end $$;

-- A portion's share of the pot.
create or replace function public.dish_portion(d public.dishes, out nourish numeric, out hydrate numeric) language sql immutable as $$
  select d.nourish / p, d.hydrate / p
    from (select greatest(1, coalesce((select sum(least(5, greatest(0, value::int))) from jsonb_each_text(d.ingredients)), 2) / 2)::numeric p) x
$$;

select pg_temp.patch('public.eat_dish(bigint)'::regprocedure,
  $a$  update public.characters set hp = public.hp_at(c.id, now()), hp_updated_at = now() where id = c.id;  /* v0319 */$a$,
  $b$  perform public.food_fill(c.id, (public.dish_portion(d)).nourish, (public.dish_portion(d)).hydrate);  /* v0320 hunger, thirst */$b$);

-- A sip of water from the Resource Bag.
create or replace function public.drink_water(p_res text) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); g public.ingredients;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into g from public.ingredients where id = p_res and family = 'water';
  if g.id is null then raise exception 'That is not water' using detail = public.err_ev('e_not_water', '[]'::jsonb); end if;
  if coalesce((select qty from public.character_resources where character_id = c.id and resource_id = p_res), 0) < 1 then
    raise exception 'You have none of that' using detail = public.err_ev('e_cook_none', '[]'::jsonb);
  end if;
  perform public.res_take(c.id, p_res, 1);
  perform public.food_fill(c.id, 0, greatest(10, g.hydrate));
  select * into c from public.characters where id = c.id;
  return json_build_object('hunger', public.hero_hunger(c), 'thirst', public.hero_thirst(c));
end $$;

-- Quenched: a little more gathering yield (through side_fx like the drinks).
create or replace function public.quench_gather(cid uuid) returns numeric language sql stable security definer set search_path = public as $$
  select case when public.hero_thirst(c) >= public.ct('fed_line') then public.ct('quench_gather') else 0 end
    from public.characters c where c.id = cid
$$;
select pg_temp.patch('public.side_fx(uuid,text)'::regprocedure,
  $a$           when k = 'gather_pct' then public.food_fx(cid, k)$a$,
  $b$           when k = 'gather_pct' then public.food_fx(cid, k) + coalesce(public.quench_gather(cid), 0)  /* v0320 */$b$);

-- Fed: faster healing; quenched: less gloom. Each holds until its meter drops below the line.
select pg_temp.patch('public.gloom_hp(characters,integer,integer,timestamp with time zone)'::regprocedure,
  $a$dr_until timestamptz; dr_gres numeric := 0; dr_reg numeric := 0;  /* v0319 */$a$,
  $b$dr_until timestamptz; dr_gres numeric := 0; dr_reg numeric := 0;  /* v0319 */
  fed_until timestamptz := public.meter_until(c.hunger, c.food_at, public.ct('hunger_drain'));
  wet_until timestamptz := public.meter_until(c.thirst, c.food_at, public.ct('thirst_drain'));  /* v0320 */$b$);
select pg_temp.patch('public.gloom_hp(characters,integer,integer,timestamp with time zone)'::regprocedure,
  $a$      se := least(se, dr_until); tick := tick * (1 - dr_gres); regen := regen * (1 + dr_reg);
    end if;$a$,
  $b$      se := least(se, dr_until); tick := tick * (1 - dr_gres); regen := regen * (1 + dr_reg);
    end if;
    if fed_until is not null and a < fed_until then se := least(se, fed_until); regen := regen * (1 + public.ct('fed_regen')); end if;  /* v0320 */
    if wet_until is not null and a < wet_until then se := least(se, wet_until); tick := tick * (1 - public.ct('quench_gloom')); end if;$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Discoveries
-- ---------------------------------------------------------------------------------------------------------------
-- The first cook of a dish learns more from it.
select pg_temp.patch('public.cook_core(uuid,jsonb,text,integer,boolean)'::regprocedure,
  $a$  perform public.prof_gain(c.id, 'cooking', round(xp *$a$,
  $b$  if fresh then xp := xp + public.ct('cook_first_xp') * greatest(1, round(3 * d.tier * units / 4.0)::int); end if;  /* v0320 */
  perform public.prof_gain(c.id, 'cooking', round(xp *$b$);

-- The preview of an undiscovered pot shows only its main virtue and a strength range.
create or replace function public.cook_preview(p_items jsonb, p_method text) returns json
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character(); d public.dishes; known public.dishes; units int; kit boolean; o jsonb;
begin
  if c.id is null then return null; end if;
  d := public.pot_dish(p_items, p_method);
  select * into known from public.dishes where sig = d.sig;
  select sum(least(5, greatest(0, value::int))) into units from jsonb_each_text(p_items);
  kit := public.cook_kitchen(c);
  o := jsonb_build_object('method', d.method, 'drink', d.drink, 'tier', d.tier, 'main', d.main,
    'burn', round(public.cook_burn_at(c.id, d.tier, kit), 3), 'portions', greatest(1, units / 2),
    'quality', public.cook_q_odds(public.cook_q_base(c.id, d.tier, kit)), 'kitchen', kit, 'secs', public.cook_secs(c.id, d.tier),
    'known', known.id is not null, 'discovered_name', known.discovered_name,
    'mine', exists (select 1 from public.character_dishes cd join public.dishes x on x.id = cd.dish_id
                     where cd.character_id = c.id and coalesce(x.base_id, x.id) = known.id));
  if known.id is null then
    return (o || jsonb_build_object('hidden', true, 'strength_lo', floor(d.strength * 0.75), 'strength_hi', ceil(d.strength * 1.25)))::json;
  end if;
  return (o || jsonb_build_object('name', d.name, 'name_parts', d.name_parts, 'strength', d.strength, 'side', d.side,
    'harmony', d.harmony, 'minutes', d.minutes, 'bonus', public.dish_bonus(d)))::json;
end $$;

-- The way to cook that favours a virtue.
create or replace function public.virtue_method(v text) returns text language sql immutable as $$
  select case v when 'hearty' then 'stew' when 'vigor' then 'boil' when 'fiery' then 'roast' when 'swift' then 'fry'
    when 'stony' then 'bake' when 'keen' then 'raw' else 'brew' end
$$;

-- The Master Cook's tip: two ingredients of your skill's tiers that make a strong pot of one virtue and taste well
-- together, and the way to cook them. Once every cook_hint_hours, in any city.
create or replace function public.cook_hint() returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); v text; mt int; a record; b record; h jsonb;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if not public.cook_kitchen(c) then
    raise exception 'The Master Cook is in the cities' using detail = public.err_ev('e_cook_hint_city', '[]'::jsonb);
  end if;
  if c.cook_hint_at is not null and c.cook_hint_at > now() - make_interval(hours => public.ct('cook_hint_hours')::int) then
    raise exception 'The Master Cook has told you enough for today' using detail = public.err_ev('e_cook_hint_wait', '[]'::jsonb);
  end if;
  select coalesce(max(t), 1) into mt from generate_series(1, 10) t
   where public.prof_need(t) <= public.prof_level(c.id, 'cooking') + 10;
  v := (array['hearty', 'vigor', 'bright', 'fiery', 'stony', 'keen', 'swift', 'lucky'])[1 + floor(public.rnd() * 8)::int];
  select g.id, g.tastes, (g.virtues ->> v)::numeric w into a
    from public.ingredients g join public.resources r on r.id = g.id
   where r.tier <= mt and coalesce((g.virtues ->> v)::numeric, 0) > 0 and g.family not in ('water', 'salt', 'spice')
   order by (g.virtues ->> v)::numeric * (0.5 + public.rnd()) desc limit 1;
  if a.id is null then
    select g.id, g.tastes, 0::numeric w into a from public.ingredients g join public.resources r on r.id = g.id
     where r.tier <= mt order by public.rnd() limit 1;
  end if;
  -- a partner whose taste goes with it: salty with savory, sour with sweet, spice with savory or sweet
  select g.id into b
    from public.ingredients g join public.resources r on r.id = g.id
   where r.tier <= mt and g.id <> a.id
   order by (case when a.tastes ? 'savory' and (g.tastes ? 'salty' or g.tastes ? 'spicy') then 2
                  when a.tastes ? 'sweet' and (g.tastes ? 'sour' or g.tastes ? 'spicy') then 2
                  when a.tastes ? 'salty' and g.tastes ? 'savory' then 2
                  when a.tastes ? 'sour' and g.tastes ? 'sweet' then 2 else 0 end)
            + coalesce((g.virtues ->> v)::numeric, 0) / 3 + public.rnd() desc
   limit 1;
  h := jsonb_build_object('virtue', v, 'method', public.virtue_method(v), 'a', a.id, 'b', b.id, 'at', now());
  update public.characters set cook_hint_at = now(), cook_hints = (h || coalesce((select jsonb_agg(x) from (
      select x from jsonb_array_elements(cook_hints) x limit 9) q), '[]'::jsonb)) where id = c.id;
  return h::json;
end $$;

-- The Larder also tells the meters and the tips.
select pg_temp.patch('public.larder()'::regprocedure,
  $a$    'burn_base', round(public.cook_burn(c.id, 1), 3), 'skill', public.prof_level(c.id, 'cooking'));$a$,
  $b$    'burn_base', round(public.cook_burn(c.id, 1), 3), 'skill', public.prof_level(c.id, 'cooking'),
    'hunger', public.hero_hunger(c), 'thirst', public.hero_thirst(c), 'hints', c.cook_hints,
    'hint_at', case when c.cook_hint_at is null then null else c.cook_hint_at + make_interval(hours => public.ct('cook_hint_hours')::int) end);  /* v0320 */$b$);

insert into public.play_rules (fn, kind) values ('drink_water', 'act'), ('cook_hint', 'act') on conflict (fn) do nothing;

revoke all on function public.meter_at(numeric, timestamptz, numeric, timestamptz), public.meter_until(numeric, timestamptz, numeric),
  public.food_fill(uuid, numeric, numeric), public.quench_gather(uuid) from public, anon, authenticated;
revoke all on function public.drink_water(text), public.cook_hint(), public.cook_preview(jsonb, text) from public, anon;
grant execute on function public.drink_water(text), public.cook_hint(), public.cook_preview(jsonb, text) to authenticated;
-- ---- Ukrainian (written by scripts/l10n0229/gen.mjs) ----
-- Interface, patch notes and journal lines (23)
with t(k, uk, src) as (values
  ('<strong>No recipes:</strong> put 2 to 6 different ingredients in the pot (up to 5 of each) and pick a method: boil, stew, roast, fry, bake, raw or brew. The window shows a known dish before you cook; a pot nobody has cooked yet shows only its main virtue and a strength range. The same pot and method always make the same dish, so good pots can be shared; the first hero to cook a pot discovers it (and learns five times as much Cooking from that first pot), and the Kitchen lists the latest discoveries. The Master Cook gives one tasting tip a day in any city''s Kitchen: two ingredients of your tiers that suit a virtue, and the way to cook them.', '<strong>Без рецептів:</strong> покладіть у казан від 2 до 6 різних складників (до 5 кожного) й виберіть спосіб: варити, тушкувати, смажити на вогні, смажити на пательні, пекти, подати сирим або зробити напій. Відому страву вікно показує ще до готування; казан, який ще ніхто не варив, показує лише головну властивість і приблизну силу. Той самий казан і спосіб завжди дають ту саму страву, тож вдалими казанами можна ділитися; перший герой, що зварить казан, відкриває страву (і з цього першого казана вчиться Кулінарії вп’ятеро більше), а Кухня показує останні відкриття. Майстер-кухар дає одну пораду на день на Кухні будь-якого міста: два складники ваших рівнів, що пасують до властивості, і спосіб їх приготувати.', '<strong>No recipes:</strong> put 2 to 6 different ingredients in the pot (up to 5 of each) and pick a method: boil, stew, roast, fry, bake, raw or brew. The window shows a known dish before you cook; a pot nobody has cooked yet shows only its main virtue and a strength range. The same pot and method always make the same dish, so good pots can be shared; the first hero to cook a pot discovers it (and learns five times as much Cooking from that first pot), and the Kitchen lists the latest discoveries. The Master Cook gives one tasting tip a day in any city''s Kitchen: two ingredients of your tiers that suit a virtue, and the way to cook them.'),
  ('<strong>Hunger and Thirst</strong> are two meters from 0 to 100 (in the Larder). Eating a dish fills both by the nourishment and water of its portion (stews, broths and brews carry the most water); a sip of water from the Resource Bag fills Thirst. Each drops 10 an hour. At 50 or more, a full stomach heals you 25% faster outside fights, and a full flask takes 10% off the night gloom and adds 5% to what you gather. An empty stomach or flask costs nothing.', '<strong>Голод і Спрага</strong> — дві шкали від 0 до 100 (у Коморі страв). Страва наповнює обидві поживністю й водою своєї порції (найбільше води в рагу, юшках і напоях); ковток води з Торби ресурсів наповнює Спрагу. Кожна спадає на 10 за годину. Від 50 і більше ситий шлунок гоїть вас на 25% швидше поза боєм, а повна фляга знімає 10% нічного мороку й додає 5% до зібраного. Порожній шлунок чи фляга нічим не шкодять.', '<strong>Hunger and Thirst</strong> are two meters from 0 to 100 (in the Larder). Eating a dish fills both by the nourishment and water of its portion (stews, broths and brews carry the most water); a sip of water from the Resource Bag fills Thirst. Each drops 10 an hour. At 50 or more, a full stomach heals you 25% faster outside fights, and a full flask takes 10% off the night gloom and adds 5% to what you gather. An empty stomach or flask costs nothing.'),
  ('<strong>Tastes that go together:</strong> salty with savory, sweet with sour, spicy with savory, spicy with sweet. Too much bitter spoils a pot, fish does not like sweet, and a pot of one taste only is dull. More different tastes help a little.', '<strong>Смаки, що пасують:</strong> солоне з пікантним, солодке з кислим, гостре з пікантним, гостре з солодким. Забагато гіркого псує казан, риба не любить солодкого, а казан з одним смаком — нудний. Більше різних смаків трохи допомагає.', '<strong>Tastes that go together:</strong> salty with savory, sweet with sour, spicy with savory, spicy with sweet. Too much bitter spoils a pot, fish does not like sweet, and a pot of one taste only is dull. More different tastes help a little.'),
  ('An undiscovered drink', 'Невідкритий напій', 'An undiscovered drink'),
  ('An undiscovered dish', 'Невідкрита страва', 'An undiscovered dish'),
  ('Mostly {0} ({1}) · strength about {2}–{3}', 'Здебільшого {0} ({1}) · сила приблизно {2}–{3}', 'Mostly {0} ({1}) · strength about {2}–{3}'),
  ('Nobody has cooked this pot yet. Cook it to learn the rest, name it after yourself and learn five times as much from the first pot.', 'Цей казан ще ніхто не варив. Зваріть його, щоб дізнатися решту, назвати страву своїм іменем і навчитися з першого казана вп’ятеро більше.', 'Nobody has cooked this pot yet. Cook it to learn the rest, name it after yourself and learn five times as much from the first pot.'),
  ('🍖 Hunger', '🍖 Голод', '🍖 Hunger'),
  ('💧 Thirst', '💧 Спрага', '💧 Thirst'),
  ('Eating fills both by what is in the dish; a sip of water fills Thirst. Each drops 10 an hour. At {0} or more:', 'Їжа наповнює обидва залежно від того, що в страві; ковток води наповнює Спрагу. Кожен спадає на 10 за годину. Від {0} і більше:', 'Eating fills both by what is in the dish; a sip of water fills Thirst. Each drops 10 an hour. At {0} or more:'),
  ('a full stomach heals you 25% faster outside fights', 'ситий шлунок гоїть вас на 25% швидше поза боєм', 'a full stomach heals you 25% faster outside fights'),
  ('a full flask takes 10% off the night gloom and adds 5% to gathering', 'повна фляга знімає 10% нічного мороку й додає 5% до збирання', 'a full flask takes 10% off the night gloom and adds 5% to gathering'),
  ('. Going empty costs nothing.', '. Порожні шкали нічим не шкодять.', '. Going empty costs nothing.'),
  ('💧 Drink {0}', '💧 Випити: {0}', '💧 Drink {0}'),
  ('🧑‍🍳 The Master Cook''s tips', '🧑‍🍳 Поради Майстра-кухаря', '🧑‍🍳 The Master Cook''s tips'),
  ('Ask for a tip', 'Попросити пораду', 'Ask for a tip'),
  ('One tip a day, in any city.', 'Одна порада на день, у будь-якому місті.', 'One tip a day, in any city.'),
  ('Next tip {0}.', 'Наступна порада о {0}.', 'Next tip {0}.'),
  ('For a {0} pot: {1} with {2}, {3}.', 'Для казана на {0}: {1} з {2}, спосіб — {3}.', 'For a {0} pot: {1} with {2}, {3}.'),
  ('Hunger and thirst', 'Голод і спрага', 'Hunger and thirst'),
  ('Cooking, part 2: Hunger and Thirst. Two new meters in the Larder, 0 to 100. Eating a dish fills both by what is in it (stews, broths and brews carry the most water), and a sip of water from your Resource Bag fills Thirst. Each drops 10 an hour. At 50 or more a full stomach heals you 25% faster outside fights, and a full flask takes 10% off the night gloom and adds 5% to what you gather. Going empty costs nothing.', 'Кулінарія, частина 2: Голод і Спрага. Дві нові шкали в Коморі страв, від 0 до 100. Страва наповнює обидві тим, що в ній є (найбільше води в рагу, юшках і напоях), а ковток води з Торби ресурсів наповнює Спрагу. Кожна спадає на 10 за годину. Від 50 і більше ситий шлунок гоїть вас на 25% швидше поза боєм, а повна фляга знімає 10% нічного мороку й додає 5% до зібраного. Порожні шкали нічим не шкодять.', 'Cooking, part 2: Hunger and Thirst. Two new meters in the Larder, 0 to 100. Eating a dish fills both by what is in it (stews, broths and brews carry the most water), and a sip of water from your Resource Bag fills Thirst. Each drops 10 an hour. At 50 or more a full stomach heals you 25% faster outside fights, and a full flask takes 10% off the night gloom and adds 5% to what you gather. Going empty costs nothing.'),
  ('Discoveries matter more. A pot nobody has cooked yet now shows only its main virtue and a strength range, so the first cook really finds it out, and learns five times as much Cooking from that first pot.', 'Відкриття важать більше. Казан, який ще ніхто не варив, тепер показує лише головну властивість і приблизну силу, тож перший кухар справді його відкриває — і з першого казана вчиться Кулінарії вп’ятеро більше.', 'Discoveries matter more. A pot nobody has cooked yet now shows only its main virtue and a strength range, so the first cook really finds it out, and learns five times as much Cooking from that first pot.'),
  ('The Master Cook gives a tasting tip once a day in any city''s Kitchen: two ingredients of your tiers that suit a virtue, and the way to cook them, with a button that fills the pot. The Guide lists which tastes go together.', 'Майстер-кухар раз на день дає пораду на Кухні будь-якого міста: два складники ваших рівнів, що пасують до властивості, і спосіб їх приготувати, з кнопкою, що наповнює казан. Довідник показує, які смаки пасують один до одного.', 'The Master Cook gives a tasting tip once a day in any city''s Kitchen: two ingredients of your tiers that suit a virtue, and the way to cook them, with a button that fills the pot. The Guide lists which tastes go together.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.32.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (3)
with t(k, uk, src) as (values
  ('e_cook_hint_city', 'Майстер-кухар буває в містах', 'The Master Cook is in the cities'),
  ('e_cook_hint_wait', 'Майстер-кухар на сьогодні вже досить вам розповів', 'The Master Cook has told you enough for today'),
  ('e_not_water', 'Це не вода', 'That is not water')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.32.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
