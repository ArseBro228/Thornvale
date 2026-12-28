-- v0.42.6: fair scales. What gold is paid for, and what a hunt brings.
--
--   1. A trade post counts piece by piece: one deal over many pieces costs and brings what the same pieces would one after the other,
--      down to a bottom that never lies above the value of the good. Buying and selling in one place always loses.
--      A delivery contract pays by the price of the day.
--   2. The Junk Dealer pays for the piece itself. Runes, enchantments, tempers and hearts add nothing to his price.
--   3. The lots of his cart are priced in hours of fights by their rarity, so that a hero of their level can afford them.
--   4. Every land from level 6 on drops armour of all four kinds: 90 new pieces share the places of the 30 medium ones.
--      The number of drops stays the same, and whatever a hero owns stays as it is.
--   5. A Siegewright's machines hit two and a half times as hard as those of other Artificers.
--   6. The two hosted databases get the text of the repository for one function of the fight, where theirs was older.
--
-- It runs in one transaction and may be run again.

-- ------------------------------------------------------------------------------------------------
-- 1. Trade posts: piece by piece
-- ------------------------------------------------------------------------------------------------

-- The average price of p_n pieces that change hands one after the other, as a share of the usual price. Before the first of them p_from pieces
-- lie on the shelf above the usual (below it: a minus). The price halves for every p_app pieces, between p_low and twice the usual.
create or replace function public.trade_run(p_from numeric, p_n numeric, p_app numeric, p_low numeric) returns numeric
language plpgsql immutable set search_path = 'public' as $$
declare a float8 := p_app; x float8 := p_from; n float8 := p_n; lo float8 := p_low; dear float8; way float8;
begin
  if lo >= 2 then return p_low; end if;
  dear := least(n, greatest(0, floor(-a - x) + 1));                               -- at twice the usual price
  way := least(n - dear, greatest(0, ceil(-a * ln(lo) / ln(2::float8) - x) - dear));   -- on the way down
  return (2 * dear + (n - dear - way) * lo
    + case when way > 0 then power(2::float8, -(x + dear) / a) * (1 - power(2::float8, -way / a)) / (1 - power(2::float8, -1 / a)) else 0 end) / n;
end $$;
revoke all on function public.trade_run(numeric, numeric, numeric, numeric) from public, anon, authenticated;

-- How many pieces halve or double a price: 20 in a hamlet, 40 in a village, 75 in a town, 120 in a city (twice as many of what is made there, half
-- as many again of what is wanted, fewer the higher the land). In return a post is itself again in half the time: the push fades by half every 3 hours.
-- So trade pays like other work of the same level, and pays all day.
create or replace function public.trade_appetite(p_size text, p_rel text, p_tier integer) returns numeric
language sql immutable as $$
  select (case p_size when 'hamlet' then 20 when 'village' then 40 when 'town' then 75 else 120 end
          * case p_rel when 'makes' then 2 when 'needs' then 1.5 else 1 end
          / (1 + 0.1 * greatest(0, public.tier_pow(p_tier) - 1)))::numeric
$$;
create or replace function public.trade_fade_hours() returns numeric language sql immutable as $$ select 3::numeric $$;

create or replace function public.trade_quote(p_zone text, p_res text, p_qty integer default 1, p_spread numeric default null, out ask integer, out bid integer)
language plpgsql stable security definer set search_path = 'public' as $$
declare r public.resources; tp public.trade_posts; n numeric := greatest(1, coalesce(p_qty, 1)); sp numeric := coalesce(p_spread, public.trade_spread());
  a numeric; shelf numeric; dear numeric; cheap numeric;
begin
  select * into r from public.resources where id = p_res;
  select * into tp from public.trade_posts where zone = p_zone;
  if r.id is null or tp.zone is null then return; end if;
  a := public.trade_appetite(tp.size, case when r.trade_grp = any (tp.makes) then 'makes' when r.trade_grp = any (tp.needs) then 'needs' end,
                             (select public.level_tier(z.min_level) from public.zones z where z.id = p_zone));
  shelf := public.trade_pressure(p_zone, p_res);
  dear := greatest(0.01, public.trade_mid(p_zone, p_res, -shelf));      -- the price of the day, as if nobody had dealt here lately
  cheap := dear * (1 - sp); dear := dear * (1 + sp);
  -- Every piece costs at least 1.1 x its value and, once the post has had enough, brings at most 1 x its value: no load of any size
  -- can be bought and sold again for more. (The sliver is for the last digit of a fraction.)
  ask := ceil(dear * public.trade_run(shelf - n + 1, n, a, greatest(0.5, r.value * 1.1 / dear)) - 0.0001)::int;
  bid := greatest(1, floor(cheap * public.trade_run(shelf, n, a, greatest(0.0001, least(0.5, r.value / cheap))) + 0.0001))::int;
  -- In a city the Grocer sells farm food at 2x its value: the market never pays near that.
  if tp.size = 'city' and exists (select 1 from public.ingredients g where g.id = p_res and g.source = 'farm') then
    bid := least(bid, floor(r.value * 1.8)::int);
  end if;
  bid := least(bid, ask - 1);
end $$;

-- A delivery contract of the Embassy pays by the price of the day, whatever changed hands at its post lately.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;
select pg_temp.patch('public.contract_offers(uuid)', 'public.trade_mid(d.zone, g.res, 0)', 'public.trade_mid(d.zone, g.res, -public.trade_pressure(d.zone, g.res))');

-- No rank of merchant brings the spread under 4%: what a piece costs at a post stays above what it brings there.
select pg_temp.patch('public.trade_my_spread(uuid)', 'greatest(0.02,', 'greatest(0.04,');

-- ------------------------------------------------------------------------------------------------
-- 2. The Junk Dealer pays for the piece itself
-- ------------------------------------------------------------------------------------------------

-- A quarter more for every line the piece was found or made with. What runes, enchantments (grand ones too), a temper or a heart lend it is not a line of its own;
-- what they add to one of its own lines changes nothing either.
create or replace function public.junk_pay_plain(i public.inventory, t public.item_templates) returns integer
language plpgsql immutable as $$
declare n int := 0;
begin
  if i.ench <> '{}'::jsonb or i.rune_bonus <> '{}'::jsonb or i.temper_bonus is not null or i.heart_bonus is not null or i.bonus::text like '%"grand:%' then
    select coalesce(jsonb_object_agg(b.key, b.value), '{}'::jsonb) into i.bonus from jsonb_each_text(i.bonus) b
     where b.key not like 'grand:%' and abs(b.value::numeric - coalesce((i.ench ->> b.key)::numeric, 0) - coalesce((i.rune_bonus ->> b.key)::numeric, 0)
                                - coalesce((i.temper_bonus ->> b.key)::numeric, 0) - coalesce((i.heart_bonus ->> b.key)::numeric, 0)) > 0.0005;
    i.temper_bonus := null; i.heart_bonus := null;
  end if;
  if i.maker is not null and t.made_value > 0 then
    if i.bonus <> '{}'::jsonb then select count(*) into n from jsonb_object_keys(i.bonus); end if;
    return greatest(1, round(t.made_value * i.quality_mult * (1 + 0.25 * n)
        * case when i.rarity = 'trash' and t.rarity <> 'trash' then 0.5
               else power(1.5, greatest(0, public.rarity_rank(coalesce(i.rarity, t.rarity)) - public.rarity_rank(t.rarity))) end
        * case when i.enchanted then 3 else 1 end))::int;
  end if;
  if t.slot in ('mount', 'tome', 'arrows') then return public.inv_value(i, t); end if;
  return greatest(1, round(public.inv_value(i, t) * 0.5))::int;
end $$;

-- ------------------------------------------------------------------------------------------------
-- 3. The cart: prices in hours of fights
-- ------------------------------------------------------------------------------------------------

-- A lot costs at most so many hours of fights of its level: trash 0.15, common 0.3, uncommon 0.7, rare 1.5, epic 4, legendary 10,
-- mythical 25, an oddity half as much again. Never less than 3.4 x its value, which is more than it brings anywhere else, and never more than it did.
create or replace function public.junk_item_price(p_kind text, t public.item_templates) returns integer
language sql immutable as $$
  select round(least(2000000000, greatest(10, least(
      t.value * case when p_kind = 'oddity' then 3 * (1 + t.min_level / 10.0) else 4 * (1 + t.min_level / 20.0) end
        * public.rarity_price_mult(t.rarity) * public.price_scale(t.min_level),
      greatest(t.value * 3.4,
        public.fight_income(t.min_level) * 60 * case when p_kind = 'oddity' then 1.5 else 1 end
          * case t.rarity when 'trash' then 0.15 when 'uncommon' then 0.7 when 'rare' then 1.5 when 'epic' then 4
                          when 'legendary' then 10 when 'mythical' then 25 else 0.3 end)))))::int
$$;

-- The bargains of the low levels stay (0.6 x at level 1); from level 19 on a lot starts at its price. Materials and brews of the cart too.
create or replace function public.junk_start_bid(p_price numeric, p_level integer) returns integer
language plpgsql immutable set search_path = 'public' as $$
begin
  return least(2000000000, greatest(5, round(p_price * least(1, 0.6 + power(greatest(1, p_level) / 30.0, 2)))))::int;
end $$;

-- ------------------------------------------------------------------------------------------------
-- 4. Armour of every kind lies in every land
-- ------------------------------------------------------------------------------------------------

do $$
declare ids text[]; x text;
begin
  with sets(t, heavy, light, robe) as (values
    (2, 'Townguard', 'Forester''s', 'Herbalist''s'),
    (3, 'Borderguard', 'Wayfarer''s', 'Pilgrim''s'),
    (4, 'Fenguard', 'Otterskin', 'Fen Seer''s'),
    (5, 'Ashguard', 'Smoked Hide', 'Ashspun'),
    (6, 'Stormguard', 'Stormchaser''s', 'Stormreader''s'),
    (7, 'Throneguard', 'Royal Huntsman''s', 'Court Mage''s')
  ), nouns(slot, heavy, light, robe) as (values
    ('head', 'Helm', 'Cap', 'Hood'), ('shoulders', 'Pauldrons', 'Spaulders', 'Mantle'), ('hands', 'Gauntlets', 'Gloves', 'Wraps'),
    ('legs', 'Greaves', 'Breeches', 'Leggings'), ('feet', 'Sabatons', 'Boots', 'Slippers')
  ), kinds(kind, prof, seed) as (values
    ('heavy', 'heavy_armor', '{"str":3,"vit":2}'::jsonb), ('light', 'light_armor', '{"dex":3,"agi":2}'::jsonb), ('robe', 'robes', '{"intellect":3,"spirit":2}'::jsonb)
  ), ins as (
    insert into public.item_templates
    select (jsonb_populate_record(m, jsonb_build_object('id', m.id || '_' || k.kind, 'name', (to_jsonb(s) ->> k.kind) || ' ' || (to_jsonb(n) ->> k.kind),
              'armor_type', k.kind, 'prof', k.prof, 'str', 0, 'dex', 0, 'agi', 0, 'intellect', 0, 'spirit', 0, 'vit', 0, 'resolve', 0) || k.seed)).*
      from sets s cross join nouns n cross join kinds k join public.item_templates m on m.id = n.slot || '_t' || s.t
    on conflict (id) do nothing
    returning id
  ) select array_agg(id order by id) into ids from ins;
  -- armour, points, needs and value as every found piece of its kind and level has them
  foreach x in array coalesce(ids, '{}') loop perform public.named_item_fit(x); end loop;
end $$;
-- the five pieces of a set ask the same of their wearer, as those of the medium sets do
update public.item_templates h set req_str = g.req_str, req_dex = g.req_dex, req_agi = g.req_agi, req_int = g.req_int
  from public.item_templates g
 where h.id ~ '^head_t[2-7]_(heavy|light|robe)$' and g.id = replace(h.id, 'head_', 'hands_')
   and (h.req_str, h.req_dex, h.req_agi, h.req_int) is distinct from (g.req_str, g.req_dex, g.req_agi, g.req_int);

-- Of the five pieces a place drops, one or two are of each kind. Which ones follows from the name of the place, so it never changes.
update public.zone_loot l set item_id = l.item_id || k.kind
  from (select z.zone_id, z.item_id, (array['', '_heavy', '_light', '_robe'])[1 + (abs(hashtext(z.zone_id)::bigint) + right(z.item_id, 1)::int
                 + array_position(array['feet', 'hands', 'head', 'legs', 'shoulders'], split_part(z.item_id, '_', 1))) % 4] kind
          from public.zone_loot z where z.item_id ~ '^(head|feet|hands|legs|shoulders)_t[2-7]$') k
 where k.zone_id = l.zone_id and k.item_id = l.item_id and k.kind <> '';

-- ------------------------------------------------------------------------------------------------
-- 5. The machines of a Siegewright
-- ------------------------------------------------------------------------------------------------
update public.combat_tune set val = 1.5 where key = 'mach_siege' and val < 1.5;      -- SIEGE_MACHINES in src/lib/skillfacts.ts says the same

-- ------------------------------------------------------------------------------------------------
-- 6. A blow on the hosted databases
-- ------------------------------------------------------------------------------------------------

-- Theirs carry a line of 0016 to this day: to see whether a fight belongs to a party it turns the whole fight into JSON, twice for every blow. In the repository
-- it reads the column. With this step scripts/fingerprint.sql gives the same everywhere.
do $$
declare s text := pg_get_functiondef('public.battle_act_core_v0170(public.battles, text)'::regprocedure);
begin
  if position('to_jsonb(b) ->> ''group_id''' in s) > 0 then execute replace(s, 'to_jsonb(b) ->> ''group_id''', 'b.group_id'); end if;
end $$;

-- ---- Ukrainian (written by npm run l10n -- 0351) ----
drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\{\{([^}]+)\}\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;
-- Twenty texts and more by one hand within a second came with a file (Localization tab): they are corrected like those of a migration.
drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;

-- Interface, patch notes and journal lines (6)
with t(k, uk, src) as (values
  ('Your machines hit two and a half times as hard as those of other Artificers and never run down: they stand until the foe breaks them. Use the skill of a machine again and it gets another part (up to 3): 50% stronger, 15% tougher, and repaired. Two machines stand at once. Every point of Pressure makes all of them 8% stronger.', 'Твої машини б’ють у два з половиною рази сильніше за машини інших Механіків і ніколи не зупиняються: вони стоять, доки ворог їх не зламає. Застосуй уміння машини ще раз, і вона отримає ще одну деталь (до 3): стане на 50% сильнішою, на 15% міцнішою і знову цілою. Водночас стоять дві машини. Кожна одиниця Тиску робить усі на 8% сильнішими.', 'Your machines hit two and a half times as hard as those of other Artificers and never run down: they stand until the foe breaks them. Use the skill of a machine again and it gets another part (up to 3): 50% stronger, 15% tougher, and repaired. Two machines stand at once. Every point of Pressure makes all of them 8% stronger.'),
  ('<strong>Machines</strong> are creatures you build with skills: they have health of their own, foes strike at them, and they strike after you. Use the same skill again and the machine gets another <strong>part</strong>, up to 3: 50% more damage and 15% more health for each, and it is repaired. Two machines stand at once; a third takes the place of the oldest. They run down after 6 turns, except those of a <strong>Siegewright</strong>: those stay until they are broken, and hit two and a half times as hard.', '<strong>Машини</strong> це істоти, яких ти будуєш уміннями: вони мають власне здоров’я, вороги б’ють по них, а вони б’ють після тебе. Застосуй те саме вміння ще раз, і машина отримає ще одну <strong>деталь</strong>, до 3: кожна дає на 50% більше шкоди й на 15% більше здоров’я, а машина знову ціла. Водночас стоять дві машини; третя стає на місце найстарішої. За 6 ходів вони зупиняються, крім машин <strong>Облогового майстра</strong>: ті стоять, доки їх не зламають, і б’ють у два з половиною рази сильніше.', '<strong>Machines</strong> are creatures you build with skills: they have health of their own, foes strike at them, and they strike after you. Use the same skill again and the machine gets another <strong>part</strong>, up to 3: 50% more damage and 15% more health for each, and it is repaired. Two machines stand at once; a third takes the place of the oldest. They run down after 6 turns, except those of a <strong>Siegewright</strong>: those stay until they are broken, and hit two and a half times as hard.'),
  ('On top of that come the place''s older drops, including plain set pieces that many places share, and a boss always drops one item from its own list. From level 6 to 40 the plain pieces of a place are of all four kinds: heavy, medium and light armor and robes, so there is something for every class.', 'На додачу є давніша здобич місця, зокрема звичайні речі з комплектів, спільні для багатьох місць, а з боса завжди випадає один предмет із його власного списку. Від 6 до 40 рівня серед звичайних речей кожного місця є всі чотири види: важка, середня й легка броня та мантії, тож щось знайдеться для кожного класу.', 'On top of that come the place''s older drops, including plain set pieces that many places share, and a boss always drops one item from its own list. From level 6 to 40 the plain pieces of a place are of all four kinds: heavy, medium and light armor and robes, so there is something for every class.'),
  ('<strong>Glut and scarcity</strong>: selling many of one good to one post lowers its price there, and buying many raises it (the board says <em>glutted</em> or <em>scarce</em>). The effect fades by half every 3 hours. Every deal is counted <strong>piece by piece</strong>, so one big load costs and brings what the same pieces would one at a time. A post that has had enough of a good goes on buying it, but for no more than the Junk Dealer pays: big loads sell best spread over several towns.', '<strong>Надлишок і дефіцит</strong>: якщо продати одному посту багато одного товару, його ціна там падає, а якщо багато купити, зростає (на дошці написано <em>перенасичено</em> або <em>дефіцит</em>). Ефект слабне вдвічі кожні 3 години. Кожну угоду рахують <strong>штука за штукою</strong>, тож один великий вантаж коштує і приносить стільки ж, скільки ті самі речі поодинці. Коли посту вже досить якогось товару, він купує його й далі, але не дорожче за Лахмітника: великі вантажі найкраще розпродувати в кількох містах.', '<strong>Glut and scarcity</strong>: selling many of one good to one post lowers its price there, and buying many raises it (the board says <em>glutted</em> or <em>scarce</em>). The effect fades by half every 3 hours. Every deal is counted <strong>piece by piece</strong>, so one big load costs and brings what the same pieces would one at a time. A post that has had enough of a good goes on buying it, but for no more than the Junk Dealer pays: big loads sell best spread over several towns.'),
  ('<strong>What he pays</strong>: the full price for gear that a hero made, half of its value for gear that was found or bought, and his list price for materials. Quality, rarity and every bonus line the piece was found or made with raise the price. Runes, enchantments, tempers and hearts do not: they are for whoever wears the piece. Runes in it go back to your pouch when you sell it.', '<strong>Скільки він платить</strong>: повну ціну за спорядження, яке зробив герой, половину вартості за знайдене чи куплене, і свою звичну ціну за матеріали. Якість, рідкісність і кожен бонусний рядок, з яким річ знайшли чи зробили, підіймають ціну. Руни, чари, гарт і серце її не підіймають: вони для того, хто річ носить. Коли продаєш річ, руни з неї повертаються до твоєї торбинки.', '<strong>What he pays</strong>: the full price for gear that a hero made, half of its value for gear that was found or bought, and his list price for materials. Quality, rarity and every bonus line the piece was found or made with raise the price. Runes, enchantments, tempers and hearts do not: they are for whoever wears the piece. Runes in it go back to your pouch when you sell it.'),
  ('<strong>Prices on his cart</strong>: the starting price follows rarity and is measured in fights of the piece''s level: about 20 minutes of them for a common piece, three quarters of an hour for an uncommon one, an hour and a half for a rare one, four hours for an epic and ten for a legendary. Odd curios cost half as much again, and pieces of the first levels are cheaper.', '<strong>Ціни на його візку</strong>: початкова ціна залежить від рідкісності й міряється боями рівня самої речі: десь 20 хвилин боїв за звичайну річ, три чверті години за незвичайну, півтори години за рідкісну, чотири години за епічну й десять за легендарну. Дивовижі коштують у півтора раза дорожче, а речі найперших рівнів дешевші.', '<strong>Prices on his cart</strong>: the starting price follows rarity and is measured in fights of the piece''s level: about 20 minutes of them for a common piece, three quarters of an hour for an uncommon one, an hour and a half for a rare one, four hours for an epic and ten for a legendary. Odd curios cost half as much again, and pieces of the first levels are cheaper.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0351 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (90)
with t(k, uk, src) as (values
  ('Townguard Helm', 'Шолом міської варти', 'Townguard Helm'),
  ('Townguard Pauldrons', 'Латні наплічники міської варти', 'Townguard Pauldrons'),
  ('Townguard Gauntlets', 'Латні рукавиці міської варти', 'Townguard Gauntlets'),
  ('Townguard Greaves', 'Латні поножі міської варти', 'Townguard Greaves'),
  ('Townguard Sabatons', 'Латні чоботи міської варти', 'Townguard Sabatons'),
  ('Borderguard Helm', 'Шолом порубіжної варти', 'Borderguard Helm'),
  ('Borderguard Pauldrons', 'Латні наплічники порубіжної варти', 'Borderguard Pauldrons'),
  ('Borderguard Gauntlets', 'Латні рукавиці порубіжної варти', 'Borderguard Gauntlets'),
  ('Borderguard Greaves', 'Латні поножі порубіжної варти', 'Borderguard Greaves'),
  ('Borderguard Sabatons', 'Латні чоботи порубіжної варти', 'Borderguard Sabatons'),
  ('Fenguard Helm', 'Шолом болотної варти', 'Fenguard Helm'),
  ('Fenguard Pauldrons', 'Латні наплічники болотної варти', 'Fenguard Pauldrons'),
  ('Fenguard Gauntlets', 'Латні рукавиці болотної варти', 'Fenguard Gauntlets'),
  ('Fenguard Greaves', 'Латні поножі болотної варти', 'Fenguard Greaves'),
  ('Fenguard Sabatons', 'Латні чоботи болотної варти', 'Fenguard Sabatons'),
  ('Ashguard Helm', 'Шолом попеляної варти', 'Ashguard Helm'),
  ('Ashguard Pauldrons', 'Латні наплічники попеляної варти', 'Ashguard Pauldrons'),
  ('Ashguard Gauntlets', 'Латні рукавиці попеляної варти', 'Ashguard Gauntlets'),
  ('Ashguard Greaves', 'Латні поножі попеляної варти', 'Ashguard Greaves'),
  ('Ashguard Sabatons', 'Латні чоботи попеляної варти', 'Ashguard Sabatons'),
  ('Stormguard Helm', 'Шолом грозової варти', 'Stormguard Helm'),
  ('Stormguard Pauldrons', 'Латні наплічники грозової варти', 'Stormguard Pauldrons'),
  ('Stormguard Gauntlets', 'Латні рукавиці грозової варти', 'Stormguard Gauntlets'),
  ('Stormguard Greaves', 'Латні поножі грозової варти', 'Stormguard Greaves'),
  ('Stormguard Sabatons', 'Латні чоботи грозової варти', 'Stormguard Sabatons'),
  ('Throneguard Helm', 'Шолом тронної варти', 'Throneguard Helm'),
  ('Throneguard Pauldrons', 'Латні наплічники тронної варти', 'Throneguard Pauldrons'),
  ('Throneguard Gauntlets', 'Латні рукавиці тронної варти', 'Throneguard Gauntlets'),
  ('Throneguard Greaves', 'Латні поножі тронної варти', 'Throneguard Greaves'),
  ('Throneguard Sabatons', 'Латні чоботи тронної варти', 'Throneguard Sabatons'),
  ('Forester''s Cap', 'Шапка лісника', 'Forester''s Cap'),
  ('Forester''s Spaulders', 'Наплічники лісника', 'Forester''s Spaulders'),
  ('Forester''s Gloves', 'Рукавиці лісника', 'Forester''s Gloves'),
  ('Forester''s Breeches', 'Бриджі лісника', 'Forester''s Breeches'),
  ('Forester''s Boots', 'Чоботи лісника', 'Forester''s Boots'),
  ('Wayfarer''s Cap', 'Шапка подорожнього', 'Wayfarer''s Cap'),
  ('Wayfarer''s Spaulders', 'Наплічники подорожнього', 'Wayfarer''s Spaulders'),
  ('Wayfarer''s Gloves', 'Рукавиці подорожнього', 'Wayfarer''s Gloves'),
  ('Wayfarer''s Breeches', 'Бриджі подорожнього', 'Wayfarer''s Breeches'),
  ('Wayfarer''s Boots', 'Чоботи подорожнього', 'Wayfarer''s Boots'),
  ('Otterskin Cap', 'Шапка зі шкіри видри', 'Otterskin Cap'),
  ('Otterskin Spaulders', 'Наплічники зі шкіри видри', 'Otterskin Spaulders'),
  ('Otterskin Gloves', 'Рукавиці зі шкіри видри', 'Otterskin Gloves'),
  ('Otterskin Breeches', 'Бриджі зі шкіри видри', 'Otterskin Breeches'),
  ('Otterskin Boots', 'Чоботи зі шкіри видри', 'Otterskin Boots'),
  ('Smoked Hide Cap', 'Шапка з димленої шкіри', 'Smoked Hide Cap'),
  ('Smoked Hide Spaulders', 'Наплічники з димленої шкіри', 'Smoked Hide Spaulders'),
  ('Smoked Hide Gloves', 'Рукавиці з димленої шкіри', 'Smoked Hide Gloves'),
  ('Smoked Hide Breeches', 'Бриджі з димленої шкіри', 'Smoked Hide Breeches'),
  ('Smoked Hide Boots', 'Чоботи з димленої шкіри', 'Smoked Hide Boots'),
  ('Stormchaser''s Cap', 'Шапка ловця бур', 'Stormchaser''s Cap'),
  ('Stormchaser''s Spaulders', 'Наплічники ловця бур', 'Stormchaser''s Spaulders'),
  ('Stormchaser''s Gloves', 'Рукавиці ловця бур', 'Stormchaser''s Gloves'),
  ('Stormchaser''s Breeches', 'Бриджі ловця бур', 'Stormchaser''s Breeches'),
  ('Stormchaser''s Boots', 'Чоботи ловця бур', 'Stormchaser''s Boots'),
  ('Royal Huntsman''s Cap', 'Шапка королівського ловчого', 'Royal Huntsman''s Cap'),
  ('Royal Huntsman''s Spaulders', 'Наплічники королівського ловчого', 'Royal Huntsman''s Spaulders'),
  ('Royal Huntsman''s Gloves', 'Рукавиці королівського ловчого', 'Royal Huntsman''s Gloves'),
  ('Royal Huntsman''s Breeches', 'Бриджі королівського ловчого', 'Royal Huntsman''s Breeches'),
  ('Royal Huntsman''s Boots', 'Чоботи королівського ловчого', 'Royal Huntsman''s Boots'),
  ('Herbalist''s Hood', 'Каптур травника', 'Herbalist''s Hood'),
  ('Herbalist''s Mantle', 'Накидка травника', 'Herbalist''s Mantle'),
  ('Herbalist''s Wraps', 'Обмотки травника', 'Herbalist''s Wraps'),
  ('Herbalist''s Leggings', 'Штани травника', 'Herbalist''s Leggings'),
  ('Herbalist''s Slippers', 'Черевички травника', 'Herbalist''s Slippers'),
  ('Pilgrim''s Hood', 'Каптур прочанина', 'Pilgrim''s Hood'),
  ('Pilgrim''s Mantle', 'Накидка прочанина', 'Pilgrim''s Mantle'),
  ('Pilgrim''s Wraps', 'Обмотки прочанина', 'Pilgrim''s Wraps'),
  ('Pilgrim''s Leggings', 'Штани прочанина', 'Pilgrim''s Leggings'),
  ('Pilgrim''s Slippers', 'Черевички прочанина', 'Pilgrim''s Slippers'),
  ('Fen Seer''s Hood', 'Каптур болотного провидця', 'Fen Seer''s Hood'),
  ('Fen Seer''s Mantle', 'Накидка болотного провидця', 'Fen Seer''s Mantle'),
  ('Fen Seer''s Wraps', 'Обмотки болотного провидця', 'Fen Seer''s Wraps'),
  ('Fen Seer''s Leggings', 'Штани болотного провидця', 'Fen Seer''s Leggings'),
  ('Fen Seer''s Slippers', 'Черевички болотного провидця', 'Fen Seer''s Slippers'),
  ('Ashspun Hood', 'Каптур з попелястої пряжі', 'Ashspun Hood'),
  ('Ashspun Mantle', 'Накидка з попелястої пряжі', 'Ashspun Mantle'),
  ('Ashspun Wraps', 'Обмотки з попелястої пряжі', 'Ashspun Wraps'),
  ('Ashspun Leggings', 'Штани з попелястої пряжі', 'Ashspun Leggings'),
  ('Ashspun Slippers', 'Черевички з попелястої пряжі', 'Ashspun Slippers'),
  ('Stormreader''s Hood', 'Каптур читця бур', 'Stormreader''s Hood'),
  ('Stormreader''s Mantle', 'Накидка читця бур', 'Stormreader''s Mantle'),
  ('Stormreader''s Wraps', 'Обмотки читця бур', 'Stormreader''s Wraps'),
  ('Stormreader''s Leggings', 'Штани читця бур', 'Stormreader''s Leggings'),
  ('Stormreader''s Slippers', 'Черевички читця бур', 'Stormreader''s Slippers'),
  ('Court Mage''s Hood', 'Каптур придворного мага', 'Court Mage''s Hood'),
  ('Court Mage''s Mantle', 'Накидка придворного мага', 'Court Mage''s Mantle'),
  ('Court Mage''s Wraps', 'Обмотки придворного мага', 'Court Mage''s Wraps'),
  ('Court Mage''s Leggings', 'Штани придворного мага', 'Court Mage''s Leggings'),
  ('Court Mage''s Slippers', 'Черевички придворного мага', 'Court Mage''s Slippers')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, '0351 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

drop table if exists pg_temp.came_in_bulk;
notify pgrst, 'reload schema';
