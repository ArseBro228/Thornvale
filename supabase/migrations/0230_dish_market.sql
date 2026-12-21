-- v0.32.1: Cooking, step 3 of the cooking and camps plan: dishes on the auction house.
-- A dish (any quality) can be put up like a material: a stack, a price for one, buyers take any part of it. The
-- listing lives in resource_listings with dish_id instead of resource_id, so fees, cuts, scopes (guild, kingdom,
-- everyone), the city tax and the material tab of the auction house all work as they do for materials.
-- Bought dishes go to the Larder, which has no size limit. Dishes can also go in the mail (p_res key 'dish:<id>').
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

alter table public.resource_listings alter column resource_id drop not null;
alter table public.resource_listings add column if not exists dish_id bigint references public.dishes (id) on delete cascade;
alter table public.resource_listings drop constraint if exists resource_listings_one_good;
alter table public.resource_listings add constraint resource_listings_one_good check ((resource_id is null) <> (dish_id is null));
create index if not exists resource_listings_dish on public.resource_listings (dish_id) where dish_id is not null;

-- Larder in and out.
create or replace function public.dish_give(cid uuid, p_dish bigint, n int) returns int
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(n, 0) <= 0 then return 0; end if;
  insert into public.character_dishes (character_id, dish_id, qty) values (cid, p_dish, n)
  on conflict (character_id, dish_id) do update set qty = character_dishes.qty + excluded.qty;
  return n;
end $$;
create or replace function public.dish_take(cid uuid, p_dish bigint, n int) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.character_dishes set qty = qty - n where character_id = cid and dish_id = p_dish and qty >= n;
  if not found then raise exception 'You do not have that many' using detail = public.err_ev('e_dish_not_enough', '[]'::jsonb); end if;
end $$;

-- What the auction shows for a listing.
create or replace function public.resource_listing_json(l public.resource_listings, cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r public.resources; d public.dishes; o jsonb;
begin
  o := jsonb_build_object(
    'id', l.id, 'resource_id', l.resource_id,
    'qty', l.qty, 'qty_start', l.qty_start, 'unit_price', l.unit_price, 'earned', case when l.seller_id = cid then l.earned else 0 end,
    'seller', l.seller_name, 'mine', l.seller_id = cid, 'status', l.status,
    'created_at', l.created_at, 'expires_at', l.expires_at, 'closed_at', l.closed_at,
    'expired', l.status = 'open' and l.expires_at <= now(), 'scope', l.scope);
  if l.dish_id is not null then
    select * into d from public.dishes where id = l.dish_id;
    return o || jsonb_build_object('dish_id', d.id, 'name', d.name, 'name_parts', d.name_parts, 'kind', 'dish',
      'tier', greatest(1, round(d.tier))::int, 'value', 0, 'quality', d.quality, 'drink', d.drink, 'minutes', d.minutes,
      'bonus', public.dish_bonus(d), 'discovered_name', d.discovered_name);
  end if;
  select * into r from public.resources where id = l.resource_id;
  return o || jsonb_build_object('name', r.name, 'kind', r.kind, 'tier', r.tier, 'value', r.value);
end $$;

create or replace function public.auction_browse_resources(p_search text default null, p_kind text default null, p_tier integer default null,
  p_sort text default 'cheap', p_page integer default 0) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  return coalesce((select jsonb_agg(public.resource_listing_json(x.rec, c.id) order by x.rn) from (
    select l as rec, row_number() over (order by
        case when p_sort = 'dear' then l.unit_price end desc,
        case when p_sort = 'new' then l.id end desc,
        case when p_sort = 'tier' then coalesce(r.tier, round(d.tier)) end desc,
        case when p_sort = 'amount' then l.qty end desc,
        l.unit_price asc, coalesce(r.sort, 0) asc, l.id asc) rn
      from public.resource_listings l
      left join public.resources r on r.id = l.resource_id
      left join public.dishes d on d.id = l.dish_id
     where l.status = 'open' and l.expires_at > now() and l.qty > 0
       and (l.seller_id = c.id or public.auction_can_see(c.id, l.scope, l.scope_ref))  /* v0202 scopes */
       and (p_kind is null or p_kind = '' or (p_kind = 'dish' and l.dish_id is not null) or r.kind = p_kind)
       and (p_tier is null or p_tier = 0 or coalesce(r.tier, greatest(1, round(d.tier))) = p_tier)
       and (p_search is null or p_search = '' or coalesce(r.name, d.name) ilike '%' || replace(replace(p_search, '%', ''), '_', '') || '%')
     order by rn
     offset greatest(0, coalesce(p_page, 0)) * 30 limit 30) x), '[]'::jsonb);
end $$;

-- Putting a dish up.
create or replace function public.auction_list_dish(p_dish bigint, p_qty integer, p_unit_price integer, p_scope text default 'global') returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters; d public.dishes; n int := coalesce(p_qty, 0); total bigint; fee int; lid bigint;
  sc text := coalesce(nullif(p_scope, ''), 'global'); ref text;
begin
  c := public.city_require('auction');
  if c.level < public.auction_level() then raise exception 'The auction house opens to you at level %', public.auction_level() using detail = public.err_ev('e_auction_house_opens_at', jsonb_build_array(public.auction_level())); end if;
  select * into d from public.dishes where id = p_dish;
  if d.id is null then raise exception 'You have none of that' using detail = public.err_ev('e_cook_none', '[]'::jsonb); end if;
  if n < 1 then raise exception 'List at least 1' using detail = public.err_ev('e_list_at_least_1', '[]'::jsonb); end if;
  if p_unit_price is null or p_unit_price < 1 or p_unit_price > 10000000 then
    raise exception 'Set a price from 1 to 10,000,000 gold each' using detail = public.err_ev('e_set_price_from_1_2', '[]'::jsonb);
  end if;
  total := p_unit_price::bigint * n;
  if total > 2000000000 then raise exception 'That stack would cost more than 2,000,000,000 gold. List fewer, or ask less' using detail = public.err_ev('e_that_stack_would_cost', '[]'::jsonb); end if;
  if (select count(*) from public.resource_listings where seller_id = c.id and status = 'open') >= public.auction_max_material_listings() then
    raise exception 'You can have at most % material listings up (collect expired ones too)', public.auction_max_material_listings() using detail = public.err_ev('e_can_have_at_most_2', jsonb_build_array(public.auction_max_material_listings()));
  end if;
  ref := public.auction_scope_ref(c.id, sc);
  fee := public.side_auction_fee(c.id, total::int);
  if c.gold < fee then raise exception 'The listing fee is % gold', fee using detail = public.err_ev('e_listing_fee_gold', jsonb_build_array(fee)); end if;
  perform public.dish_take(c.id, d.id, n);
  update public.characters set gold = gold - fee where id = c.id;
  insert into public.resource_listings (seller_id, seller_name, resource_id, dish_id, qty, qty_start, unit_price, expires_at)
  values (c.id, c.name, null, d.id, n, n, p_unit_price, now() + public.auction_duration())
  returning id into lid;
  perform public.auction_scope_settle(c.id, least(2000000000, total)::int, sc);
  update public.resource_listings set scope = sc, scope_ref = ref where id = lid;
  perform public.write_log(c.id, 'info', format('You put %s × %s up for auction at %s gold each (fee %s).', n, d.name, p_unit_price, fee));
  perform public.quest_do(c.id, 'auction');
  return lid;
end $$;

-- Buying and taking back: dishes go to and from the Larder.
select pg_temp.patch('public.auction_buy_resource_untaxed(bigint,integer)'::regprocedure,
  $a$  select * into r from public.resources where id = l.resource_id;$a$,
  $b$  select * into r from public.resources where id = l.resource_id;
  if l.dish_id is not null then r.name := (select name from public.dishes where id = l.dish_id); end if;  /* v0321 dishes */$b$);
select pg_temp.patch('public.auction_buy_resource_untaxed(bigint,integer)'::regprocedure,
  $a$  room := public.res_cap(c.id) - public.res_used(c.id);$a$,
  $b$  room := case when l.dish_id is not null then n else public.res_cap(c.id) - public.res_used(c.id) end;  /* v0321 */$b$);
select pg_temp.patch('public.auction_buy_resource_untaxed(bigint,integer)'::regprocedure,
  $a$  got := public.res_add(c.id, l.resource_id, n);$a$,
  $b$  got := case when l.dish_id is not null then public.dish_give(c.id, l.dish_id, n) else public.res_add(c.id, l.resource_id, n) end;  /* v0321 */$b$);
select pg_temp.patch('public.auction_cancel_resource(bigint)'::regprocedure,
  $a$  room := public.res_cap(c.id) - public.res_used(c.id);$a$,
  $b$  room := case when l.dish_id is not null then l.qty else public.res_cap(c.id) - public.res_used(c.id) end;  /* v0321 */$b$);
select pg_temp.patch('public.auction_cancel_resource(bigint)'::regprocedure,
  $a$  got := public.res_add(c.id, l.resource_id, l.qty);$a$,
  $b$  got := case when l.dish_id is not null then public.dish_give(c.id, l.dish_id, l.qty) else public.res_add(c.id, l.resource_id, l.qty) end;  /* v0321 */$b$);

revoke all on function public.dish_give(uuid, bigint, int), public.dish_take(uuid, bigint, int) from public, anon, authenticated;
revoke all on function public.auction_list_dish(bigint, integer, integer, text) from public, anon;
grant execute on function public.auction_list_dish(bigint, integer, integer, text) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- Dishes in the mail: a parcel's res may hold 'dish:<id>': n.
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.mail_send_v0206(text,text,text,text,bigint[],jsonb,integer)'::regprocedure,
  $a$    if not exists (select 1 from public.resources where id = k) then
      raise exception 'Unknown material' using detail = public.err_ev('e_unknown_material', '[]'::jsonb);
    end if;
    perform public.res_take(c.id, k, q);$a$,
  $b$    if k like 'dish:%' then  /* v0321 dishes */
      perform public.dish_take(c.id, substr(k, 6)::bigint, q);
      continue;
    end if;
    if not exists (select 1 from public.resources where id = k) then
      raise exception 'Unknown material' using detail = public.err_ev('e_unknown_material', '[]'::jsonb);
    end if;
    perform public.res_take(c.id, k, q);$b$);
select pg_temp.patch('public.mail_collect(bigint)'::regprocedure,
  $a$  need := coalesce((select sum((value #>> '{}')::int) from jsonb_each(m.res)), 0);$a$,
  $b$  need := coalesce((select sum((value #>> '{}')::int) from jsonb_each(m.res) where key not like 'dish:%'), 0);  /* v0321 */$b$);
select pg_temp.patch('public.mail_collect(bigint)'::regprocedure,
  $a$    perform public.res_add(c.id, k, q);$a$,
  $b$    if k like 'dish:%' then perform public.dish_give(c.id, substr(k, 6)::bigint, q); continue; end if;  /* v0321 */
    perform public.res_add(c.id, k, q);$b$);
select pg_temp.patch('public.mail_json(mail,uuid)'::regprocedure,
  $a$    'res', coalesce((select json_agg(json_build_object('id', r.id, 'name', r.name, 'tier', r.tier, 'qty', (m.res ->> r.id)::int) order by r.sort, r.name)
                       from public.resources r where m.res ? r.id), '[]'::json),$a$,
  $b$    'res', coalesce((select json_agg(json_build_object('id', x.id, 'name', x.name, 'tier', x.tier, 'qty', x.qty, 'quality', x.quality,
                                         'name_parts', x.name_parts) order by x.s, x.name)
                       from (select r.id, r.name, r.tier, (m.res ->> r.id)::int qty, r.sort s, null::smallint quality, null::jsonb name_parts
                               from public.resources r where m.res ? r.id
                             union all
                             select 'dish:' || d.id, d.name, greatest(1, round(d.tier))::int, (m.res ->> ('dish:' || d.id))::int, 99999, d.quality, d.name_parts
                               from public.dishes d where m.res ? ('dish:' || d.id)) x), '[]'::json),  /* v0321 dishes */$b$);
-- ---- Ukrainian (written by scripts/l10n0230/gen.mjs) ----
-- Interface, patch notes and journal lines (13)
with t(k, uk, src) as (values
  ('<strong>Selling food:</strong> dishes and drinks from your Larder can be sold on the auction house''s Materials side (with their quality), and sent by mail in a parcel. Bought or received dishes go to your Larder.', '<strong>Продаж їжі:</strong> страви й напої з Комори страв можна продавати в аукціонному домі, на боці Матеріали (разом з їхньою якістю), і надсилати поштою в посилці. Куплені чи отримані страви йдуть до Комори страв.', '<strong>Selling food:</strong> dishes and drinks from your Larder can be sold on the auction house''s Materials side (with their quality), and sent by mail in a parcel. Bought or received dishes go to your Larder.'),
  ('From your Larder', 'З Комори страв', 'From your Larder'),
  ('· {0} min', '· {0} хв', '· {0} min'),
  ('Dishes and drinks', 'Страви й напої', 'Dishes and drinks'),
  ('Prices are for one unit, and you can buy any part of a stack. Your Resource Bag has room for {0} more. Dishes and drinks go to your Larder.', 'Ціни вказано за одиницю, і можна купити будь-яку частину стосу. У сумці ресурсів є місце ще для {0}. Страви й напої йдуть до Комори страв.', 'Prices are for one unit, and you can buy any part of a stack. Your Resource Bag has room for {0} more. Dishes and drinks go to your Larder.'),
  ('· whole stack {0}g', '· увесь стос {0} зол.', '· whole stack {0}g'),
  ('Pick a material from your Resource Bag or a dish from your Larder, then say how many and the price for one. Buyers can take any part of the stack. The fee (2% of the whole stack, at least 1g; half for your guild only, one and a half times for everyone) is kept even if nothing sells; each sale pays you the price minus a 5% cut. You can have {0} material listings up, apart from your item listings.', 'Виберіть матеріал із сумки ресурсів або страву з Комори страв, тоді вкажіть кількість і ціну за одиницю. Покупці можуть узяти будь-яку частину стосу. Збір (2% від усього стосу, щонайменше 1 зол.; половина — лише для вашої гільдії, у півтора раза більше — для всіх) не повертається, навіть якщо нічого не продасться; кожен продаж приносить вам ціну мінус 5% комісії. Можна мати {0} лотів матеріалів, окремо від лотів предметів.', 'Pick a material from your Resource Bag or a dish from your Larder, then say how many and the price for one. Buyers can take any part of the stack. The fee (2% of the whole stack, at least 1g; half for your guild only, one and a half times for everyone) is kept even if nothing sells; each sale pays you the price minus a 5% cut. You can have {0} material listings up, apart from your item listings.'),
  ('The rest is back in your Larder', 'Решта повернулася до Комори страв', 'The rest is back in your Larder'),
  ('Bought. It is in your Larder.', 'Куплено. Це у вашій Коморі страв.', 'Bought. It is in your Larder.'),
  ('Back in your Larder.', 'Знову в Коморі страв.', 'Back in your Larder.'),
  ('Food on the market', 'Їжа на ринку', 'Food on the market'),
  ('Cooking, part 3: food for sale. Dishes and drinks from your Larder can now be sold on the auction house, on the Materials side: pick one under From your Larder, say how many and the price for one. Buyers see its quality, what it does and how long it lasts, and pick Dishes and drinks in the kind filter to see only food. What you buy goes to your Larder.', 'Кулінарія, частина 3: їжа на продаж. Страви й напої з Комори страв тепер можна продавати в аукціонному домі, на боці Матеріали: виберіть їх у розділі «З Комори страв», вкажіть кількість і ціну за одиницю. Покупці бачать якість, дію й тривалість, а фільтр «Страви й напої» показує лише їжу. Куплене йде до вашої Комори страв.', 'Cooking, part 3: food for sale. Dishes and drinks from your Larder can now be sold on the auction house, on the Materials side: pick one under From your Larder, say how many and the price for one. Buyers see its quality, what it does and how long it lasts, and pick Dishes and drinks in the kind filter to see only food. What you buy goes to your Larder.'),
  ('Dishes and drinks also travel by mail: add them to a parcel from your Larder, and the receiver collects them into theirs.', 'Страви й напої також ходять поштою: додайте їх до посилки зі своєї Комори страв, і отримувач забере їх до своєї.', 'Dishes and drinks also travel by mail: add them to a parcel from your Larder, and the receiver collects them into theirs.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.32.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (1)
with t(k, uk, src) as (values
  ('e_dish_not_enough', 'У вас немає стільки', 'You do not have that many')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.32.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
