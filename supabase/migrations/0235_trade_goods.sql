-- v0.32.7: the trade window takes materials and dishes too (Arsen, 2026-12-21: "Add the ability to trade items").
-- Until now a hand-to-hand trade carried bag items and gold only. Now each side can also put in stacks from the
-- Resource Bag (any material, by count) and from the Larder (dishes and drinks, by count), with the same keys as a
-- mail parcel: '<resource id>' or 'dish:<dish id>'. Up to 12 kinds per side.
-- * trade_set_goods(p_trade, p_goods): set my side's goods (any change clears both accepts, as with items).
-- * trade_accept: when both accept, every stack is checked again, the Resource Bags must hold what comes in, and
--   everything moves together with the items and gold.
-- * trade_json: my_goods / their_goods.
-- Re-runnable.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

alter table public.trades add column if not exists a_goods jsonb not null default '{}'::jsonb;
alter table public.trades add column if not exists b_goods jsonb not null default '{}'::jsonb;

-- Stacks this hero does not have (names), or null when all are there.
create or replace function public.trade_goods_missing(cid uuid, g jsonb) returns text
language sql stable security definer set search_path = public as $$
  select string_agg(coalesce(d.name, r.name, e.key), ', ' order by e.key)
    from jsonb_each_text(coalesce(g, '{}'::jsonb)) e
    left join public.dishes d on e.key like 'dish:%' and d.id = nullif(substr(e.key, 6), '')::bigint
    left join public.resources r on e.key not like 'dish:%' and r.id = e.key
   where case when e.key like 'dish:%'
              then coalesce((select cd.qty from public.character_dishes cd where cd.character_id = cid and cd.dish_id = d.id), 0) < e.value::int
              else r.id is null or coalesce((select cr.qty from public.character_resources cr where cr.character_id = cid and cr.resource_id = r.id), 0) < e.value::int end
$$;

-- Resource Bag units in a set of goods (dishes live in the Larder and take no room).
create or replace function public.trade_goods_units(g jsonb) returns int language sql immutable as $$
  select coalesce(sum(e.value::int), 0)::int from jsonb_each_text(coalesce(g, '{}'::jsonb)) e where e.key not like 'dish:%'
$$;

create or replace function public.trade_set_goods(p_trade bigint, p_goods jsonb) returns json
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); t public.trades; g jsonb; bad text;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into t from public.trades where id = p_trade and status = 'open' and (a = c.id or b = c.id) for update;
  if t.id is null then raise exception 'That trade is gone' using detail = public.err_ev('e_that_trade_gone', '[]'::jsonb); end if;
  if not t.b_joined then raise exception 'Wait for them to join the trade' using detail = public.err_ev('e_wait_for_them_join', '[]'::jsonb); end if;
  if jsonb_typeof(coalesce(p_goods, '{}'::jsonb)) <> 'object' then
    raise exception 'Unknown goods' using detail = public.err_ev('e_trade_goods_bad', '[]'::jsonb);
  end if;
  select coalesce(jsonb_object_agg(e.key, floor(e.value::numeric)::int), '{}'::jsonb) into g
    from jsonb_each_text(coalesce(p_goods, '{}'::jsonb)) e where e.value ~ '^\s*[0-9]+(\.[0-9]+)?\s*$' and floor(e.value::numeric) >= 1;
  if (select count(*) from jsonb_object_keys(g)) > 12 then
    raise exception 'At most 12 kinds of goods per side' using detail = public.err_ev('e_trade_goods_many', '[]'::jsonb);
  end if;
  bad := public.trade_goods_missing(c.id, g);
  if bad is not null then
    raise exception 'You don''t have that many: %', bad using detail = public.err_ev('e_trade_goods_short', jsonb_build_array(bad));
  end if;
  if t.a = c.id then
    update public.trades set a_goods = g, a_ok = false, b_ok = false, updated_at = now() where id = t.id returning * into t;
  else
    update public.trades set b_goods = g, a_ok = false, b_ok = false, updated_at = now() where id = t.id returning * into t;
  end if;
  return public.trade_json(t, c.id);
end $$;

-- Both accepted: check and move the goods (called inside trade_accept, before the items move).
create or replace function public.trade_goods_swap(t public.trades) returns void
language plpgsql security definer set search_path = public as $$
declare e record; na text; nb text;
begin
  if t.a_goods = '{}'::jsonb and t.b_goods = '{}'::jsonb then return; end if;
  if public.trade_goods_missing(t.a, t.a_goods) is not null or public.trade_goods_missing(t.b, t.b_goods) is not null then
    update public.trades set a_ok = false, b_ok = false where id = t.id;
    raise exception 'Some goods changed (used, sold or gone). Check the offer again.' using detail = public.err_ev('e_trade_goods_changed', '[]'::jsonb);
  end if;
  select name into na from public.characters where id = t.a;
  select name into nb from public.characters where id = t.b;
  if public.res_used(t.a) - public.trade_goods_units(t.a_goods) + public.trade_goods_units(t.b_goods) > public.res_cap(t.a) then
    raise exception '%''s Resource Bag is too full', na using detail = public.err_ev('e_trade_res_full', jsonb_build_array(na));
  end if;
  if public.res_used(t.b) - public.trade_goods_units(t.b_goods) + public.trade_goods_units(t.a_goods) > public.res_cap(t.b) then
    raise exception '%''s Resource Bag is too full', nb using detail = public.err_ev('e_trade_res_full', jsonb_build_array(nb));
  end if;
  -- take everything first, then give
  for e in select x.key, x.value::int q, t.a giver, t.b taker from jsonb_each_text(t.a_goods) x
           union all select x.key, x.value::int, t.b, t.a from jsonb_each_text(t.b_goods) x loop
    if e.key like 'dish:%' then perform public.dish_take(e.giver, substr(e.key, 6)::bigint, e.q);
    else perform public.res_take(e.giver, e.key, e.q); end if;
  end loop;
  for e in select x.key, x.value::int q, t.b taker from jsonb_each_text(t.a_goods) x
           union all select x.key, x.value::int, t.a from jsonb_each_text(t.b_goods) x loop
    if e.key like 'dish:%' then perform public.dish_give(e.taker, substr(e.key, 6)::bigint, e.q);
    else perform public.res_add(e.taker, e.key, e.q); end if;
  end loop;
end $$;

select pg_temp.patch('public.trade_accept(bigint)'::regprocedure,
  $a$  update public.inventory set character_id = t.b where id = any(t.a_items);$a$,
  $b$  perform public.trade_goods_swap(t);  /* v0327 goods */
  update public.inventory set character_id = t.b where id = any(t.a_items);$b$);
-- An offer of goods only (no items, no gold) is a real offer too.
select pg_temp.patch('public.trade_accept(bigint)'::regprocedure,
  $a$Trade with %s done: you gave %s item(s) and %s gold, got %s item(s) and %s gold.',
    cb.name, cardinality(t.a_items), t.a_gold, cardinality(t.b_items), t.b_gold));$a$,
  $b$Trade with %s done: you gave %s item(s), %s stack(s) of goods and %s gold, got %s item(s), %s stack(s) of goods and %s gold.',
    cb.name, cardinality(t.a_items), (select count(*) from jsonb_object_keys(t.a_goods)), t.a_gold,
    cardinality(t.b_items), (select count(*) from jsonb_object_keys(t.b_goods)), t.b_gold));  /* v0327 */$b$);
select pg_temp.patch('public.trade_accept(bigint)'::regprocedure,
  $a$Trade with %s done: you gave %s item(s) and %s gold, got %s item(s) and %s gold.',
    ca.name, cardinality(t.b_items), t.b_gold, cardinality(t.a_items), t.a_gold));$a$,
  $b$Trade with %s done: you gave %s item(s), %s stack(s) of goods and %s gold, got %s item(s), %s stack(s) of goods and %s gold.',
    ca.name, cardinality(t.b_items), (select count(*) from jsonb_object_keys(t.b_goods)), t.b_gold,
    cardinality(t.a_items), (select count(*) from jsonb_object_keys(t.a_goods)), t.a_gold));  /* v0327 */$b$);

-- The goods on each side, for the window.
create or replace function public.trade_goods_json(g jsonb) returns json
language sql stable security definer set search_path = public as $$
  select coalesce(json_agg(x.j order by x.kind, x.name), '[]'::json) from (
    select 0 kind, r.name, json_build_object('key', e.key, 'kind', 'res', 'id', r.id, 'name', r.name, 'tier', r.tier, 'rkind', r.kind,
                                             'qty', e.value::int, 'value', r.value) j
      from jsonb_each_text(coalesce(g, '{}'::jsonb)) e join public.resources r on r.id = e.key
    union all
    select 1, d.name, json_build_object('key', e.key, 'kind', 'dish', 'id', d.id, 'name', d.name, 'name_parts', d.name_parts,
                                        'tier', d.tier, 'drink', d.drink, 'quality', d.quality, 'qty', e.value::int)
      from jsonb_each_text(coalesce(g, '{}'::jsonb)) e join public.dishes d on e.key like 'dish:%' and d.id = substr(e.key, 6)::bigint
  ) x
$$;
select pg_temp.patch('public.trade_json(public.trades, uuid)'::regprocedure,
  $a$    'updated_at', t.updated_at, 'expires_at', t.updated_at + public.trade_ttl())$a$,
  $b$    'my_goods', public.trade_goods_json(case when t.a = me then t.a_goods else t.b_goods end),
    'their_goods', public.trade_goods_json(case when t.a = me then t.b_goods else t.a_goods end),  /* v0327 */
    'updated_at', t.updated_at, 'expires_at', t.updated_at + public.trade_ttl())$b$);

-- Trades never travel in a play batch (they are called directly, like trade_set).
delete from public.play_rules where fn = 'trade_set_goods';
revoke all on function public.trade_goods_missing(uuid, jsonb), public.trade_goods_swap(public.trades), public.trade_goods_json(jsonb)
  from public, anon, authenticated;
revoke all on function public.trade_set_goods(bigint, jsonb) from public, anon;
grant execute on function public.trade_set_goods(bigint, jsonb) to authenticated;

-- ---- Ukrainian (written by scripts/l10n0235/gen.mjs) ----
-- Interface, patch notes and journal lines (14)
with t(k, uk, src) as (values
  ('<strong>🤝 Trade</strong>: swap items, materials, dishes and gold with a hero standing in the same place. They get a request in the corner of the screen and press <strong>Open trade</strong>. Each side puts in up to 12 items from the bag (not worn or locked ones) and some gold, then presses <strong>Update offer</strong>. Under <strong>Materials and dishes</strong> each side can also put in up to 12 kinds of goods by count, from the Resource Bag and the Larder, and press <strong>Update goods</strong>. The other side sees your items with their requirements and can compare each with what they wear. When both press <strong>Accept</strong> on the same offer, the swap happens at once; any change clears both accepts, so nobody can be tricked by a last-second swap. Both of you must still be in the same place, have the gold and the goods, and have room in the bag and the Resource Bag (dishes go to the Larder and need no room). A trade with no changes for 15 minutes closes by itself, and <strong>Call it off</strong> closes it any time.', '<strong>🤝 Обмін</strong>: обмінюйтеся речами, матеріалами, стравами й золотом із героєм, що стоїть у тому самому місці. Він отримує запит у кутку екрана й натискає <strong>Відкрити обмін</strong>. Кожна сторона кладе до 12 речей із торби (не вдягнених і не замкнених) та трохи золота, а тоді натискає <strong>Оновити пропозицію</strong>. У розділі <strong>Матеріали й страви</strong> кожна сторона може також покласти до 12 видів товарів за кількістю з Торби ресурсів і Комори страв і натиснути <strong>Оновити товари</strong>. Інша сторона бачить ваші речі з їхніми вимогами й може порівняти кожну з тим, що носить. Коли обидва натискають <strong>Прийняти</strong> на ту саму пропозицію, обмін стається одразу; будь-яка зміна скасовує обидва прийняття, тож нікого не ошукають підміною в останню мить. Обидва мусите й далі бути в тому самому місці, мати золото й товари та місце в торбі й Торбі ресурсів (страви йдуть до Комори й місця не потребують). Обмін без змін 15 хвилин закривається сам, а <strong>Скасувати</strong> закриває його будь-коли.', '<strong>🤝 Trade</strong>: swap items, materials, dishes and gold with a hero standing in the same place. They get a request in the corner of the screen and press <strong>Open trade</strong>. Each side puts in up to 12 items from the bag (not worn or locked ones) and some gold, then presses <strong>Update offer</strong>. Under <strong>Materials and dishes</strong> each side can also put in up to 12 kinds of goods by count, from the Resource Bag and the Larder, and press <strong>Update goods</strong>. The other side sees your items with their requirements and can compare each with what they wear. When both press <strong>Accept</strong> on the same offer, the swap happens at once; any change clears both accepts, so nobody can be tricked by a last-second swap. Both of you must still be in the same place, have the gold and the goods, and have room in the bag and the Resource Bag (dishes go to the Larder and need no room). A trade with no changes for 15 minutes closes by itself, and <strong>Call it off</strong> closes it any time.'),
  ('Put in items, materials, dishes and gold, then press', 'Покладіть речі, матеріали, страви й золото, а тоді натисніть', 'Put in items, materials, dishes and gold, then press'),
  ('Materials and dishes ({0}/12 kinds)', 'Матеріали й страви ({0}/12 видів)', 'Materials and dishes ({0}/12 kinds)'),
  ('{0} · Larder', '{0} · Комора', '{0} · Larder'),
  ('Your Resource Bag and Larder are empty.', 'Ваша Торба ресурсів і Комора страв порожні.', 'Your Resource Bag and Larder are empty.'),
  ('Update goods', 'Оновити товари', 'Update goods'),
  (' · to your Larder', ' · до вашої Комори', ' · to your Larder'),
  ('You give: {0}.', 'Ви даєте: {0}.', 'You give: {0}.'),
  ('Your Resource Bag is too full for this trade.', 'Ваша Торба ресурсів надто повна для цього обміну.', 'Your Resource Bag is too full for this trade.'),
  ('You would get {0} units of materials but have room for {1}.', 'Ви отримали б {0} од. матеріалів, а місця маєте на {1}.', 'You would get {0} units of materials but have room for {1}.'),
  ('Trading goods', 'Обмін товарами', 'Trading goods'),
  ('The trade window takes materials and dishes too. Under Materials and dishes, put in up to 12 kinds of goods by count from your Resource Bag (ore, logs, herbs, ingots, ingredients and every other material) and your Larder (cooked dishes and drinks), then press Update goods. They change hands with the items and gold when you both accept.', 'Вікно обміну тепер приймає й матеріали та страви. У розділі «Матеріали й страви» покладіть до 12 видів товарів за кількістю з Торби ресурсів (руда, колоди, трави, злитки, складники й усі інші матеріали) і з Комори страв (зварені страви й напої), а тоді натисніть «Оновити товари». Вони переходять із рук у руки разом із речами й золотом, коли ви обидва приймаєте обмін.', 'The trade window takes materials and dishes too. Under Materials and dishes, put in up to 12 kinds of goods by count from your Resource Bag (ore, logs, herbs, ingots, ingredients and every other material) and your Larder (cooked dishes and drinks), then press Update goods. They change hands with the items and gold when you both accept.'),
  ('As with items, any change clears both accepts. The swap checks again that each side still has the goods, and that each Resource Bag has room for what comes in. Dishes go straight to the Larder and need no room.', 'Як і з речами, будь-яка зміна скасовує обидва прийняття. Під час обміну ще раз перевіряється, що кожна сторона досі має товари і що в кожній Торбі ресурсів є місце для отриманого. Страви йдуть просто до Комори й місця не потребують.', 'As with items, any change clears both accepts. The swap checks again that each side still has the goods, and that each Resource Bag has room for what comes in. Dishes go straight to the Larder and need no room.'),
  ('Trade with {0} done: you gave {1} item(s), {2} stack(s) of goods and {3} gold, got {4} item(s), {5} stack(s) of goods and {6} gold.', 'Обмін із {0} завершено: ви віддали речей: {1}, стосів товарів: {2} і золота: {3}; отримали речей: {4}, стосів товарів: {5} і золота: {6}.', 'Trade with {0} done: you gave {1} item(s), {2} stack(s) of goods and {3} gold, got {4} item(s), {5} stack(s) of goods and {6} gold.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.32.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (5)
with t(k, uk, src) as (values
  ('e_trade_goods_bad', 'Невідомі товари', 'Unknown goods'),
  ('e_trade_goods_changed', 'Частина товарів змінилася (використано, продано чи зникло). Перевірте пропозицію ще раз.', 'Some goods changed (used, sold or gone). Check the offer again.'),
  ('e_trade_goods_many', 'Щонайбільше 12 видів товарів з кожного боку', 'At most 12 kinds of goods per side'),
  ('e_trade_goods_short', 'У вас немає стільки: {0}', 'You don''t have that many: {0}'),
  ('e_trade_res_full', 'Торба ресурсів героя {0} надто повна', '{0}''s Resource Bag is too full')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.32.7 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
