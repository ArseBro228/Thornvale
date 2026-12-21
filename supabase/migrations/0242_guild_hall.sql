-- v0.33.4: Guild Hall upgrades, stage 6a of the war and diplomacy design (Arsen, 2026-12-21: "upgrades for stars in
-- Guild Halls at the Capitals of the Kingdoms"). Re-runnable.
--
-- * A guild's stars (from Glory) open upgrade tiers 1 to 5. Stars are never spent: each star opens one tier, and each
--   upgrade costs gold from the guild treasury plus materials (taken from the guild storehouse first, then from the
--   buyer's bag).
-- * Upgrades are bought by the guild leader at the Guild Hall of a kingdom capital (Skarnhold, Emberdeep, Lirethal,
--   Saltgrave, Aurelis, Crownwatch, or Ashcross). They are guild-wide.
-- * A guild that loses stars keeps what it bought, but upgrades above its star count switch off until it earns the
--   stars back. Nothing is refunded.
-- * Upgrades are about defence and logistics, never raw combat stats for heroes:
--     1 star : War banner (a banner over the guild's lands on the map, and on the ladder);
--              Quartermaster (hiring settlement garrison soldiers 10% cheaper)
--     2 stars: Mason's guild (repair strikes in a siege restore 25% more walls);
--              War chest (declaring war 10% cheaper)
--     3 stars: Fourth claim (a war may claim 4 lands); Outriders (heroes reach a land the guild besieges or defends
--              faster, as the charter's Muster Kits)
--     4 stars: Barracks (settlement garrisons hold 25% more soldiers); Drill yard (the guild's garrison soldiers get
--              +15% health in the battle for the land)
--     5 stars: Royal charter (the right to found a kingdom, stage 6b) and a gold-rimmed crest
-- * Upgrades feed public.guild_fx(guild, effect), the same channel the guild charters use, so existing hooks
--   (g_repair, g_muster, g_sold_hp) pick them up; new effects u_garrison_cost, u_war_cost, u_claims, u_soldiers_max,
--   u_banner, u_charter are hooked below.
-- Player RPCs: guild_hall_state(), guild_upgrade_buy(p_upgrade), guild_banners().
-- Helpers: guild_upgrade_on(guild, upgrade), war_claims_max(guild), guild_hall_here(character).

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

create table if not exists public.guild_upgrade_defs (
  id text primary key,
  tier int not null,
  name text not null,
  blurb text not null,
  effect text not null,
  val numeric not null,
  gold bigint not null,
  mats jsonb not null default '{}'::jsonb,
  sort int not null default 0
);
alter table public.guild_upgrade_defs enable row level security;
drop policy if exists guild_upgrade_defs_read on public.guild_upgrade_defs;
create policy guild_upgrade_defs_read on public.guild_upgrade_defs for select using (true);

-- Prices are first guesses: change them here or in the table, no patch needed.
insert into public.guild_upgrade_defs (id, tier, name, blurb, effect, val, gold, mats, sort) values
  ('banner', 1, 'War banner', 'Your banner flies over every land your guild holds, on the map and on the Guild ladder.',
   'u_banner', 1, 5000, '{"plank_2": 20}', 1),
  ('quartermaster', 1, 'Quartermaster', 'Hiring garrison soldiers for your settlements costs 10% less.',
   'u_garrison_cost', 0.10, 5000, '{"plank_2": 20}', 2),
  ('masons', 2, 'Mason''s guild', 'Repair strikes in a siege restore 25% more of the walls.',
   'g_repair', 0.25, 15000, '{"ingot_2": 40}', 3),
  ('war_chest', 2, 'War chest', 'Declaring war costs 10% less.',
   'u_war_cost', 0.10, 15000, '{"ingot_2": 40}', 4),
  ('fourth_claim', 3, 'Fourth claim', 'A war your guild declares may claim 4 lands instead of 3.',
   'u_claims', 1, 40000, '{"ingot_4": 60}', 5),
  ('outriders', 3, 'Outriders', 'Your heroes travel faster to a land your guild besieges or defends.',
   'g_muster', 0.15, 40000, '{"ingot_4": 60}', 6),
  ('barracks', 4, 'Barracks', 'Your settlements'' garrisons hold 25% more soldiers.',
   'u_soldiers_max', 0.25, 100000, '{"ingot_6": 40, "plank_6": 40}', 7),
  ('drill_yard', 4, 'Drill yard', 'Your garrison soldiers get +15% health in the battle for the land.',
   'g_sold_hp', 0.15, 100000, '{"ingot_6": 40, "plank_6": 40}', 8),
  ('royal_charter', 5, 'Royal charter', 'The right to found a kingdom of your own, and a gold-rimmed crest.',
   'u_charter', 1, 250000, '{"ingot_9": 60, "plank_10": 60}', 9)
on conflict (id) do nothing;

create table if not exists public.guild_upgrades (
  guild_id uuid not null references public.guilds(id) on delete cascade,
  upgrade text not null references public.guild_upgrade_defs(id),
  bought_at timestamptz not null default now(),
  bought_by uuid,
  primary key (guild_id, upgrade)
);
alter table public.guild_upgrades enable row level security;
drop policy if exists guild_upgrades_read on public.guild_upgrades;
create policy guild_upgrades_read on public.guild_upgrades for select using (true);

-- ---------------------------------------------------------------------------------------------------------------
-- Effects
-- ---------------------------------------------------------------------------------------------------------------
-- Charter nodes (stage 2 and below) plus Guild Hall upgrades the guild's stars keep switched on.
create or replace function public.guild_fx(p_guild uuid, eff text) returns numeric
language plpgsql stable security definer set search_path = public as $$
begin
  if p_guild is null then return 0; end if;
  return coalesce((select sum(mx) from (
    select max(n.per_rank * cn.rank) mx
      from public.guild_members gm
      join public.character_charter_nodes cn on cn.character_id = gm.character_id and cn.rank > 0
      join public.charter_nodes n on n.id = cn.node_id
     where gm.guild_id = p_guild and n.effect = eff and n.stage <= 2
     group by n.id) x), 0)
    + coalesce((select sum(d.val) from public.guild_upgrades u join public.guild_upgrade_defs d on d.id = u.upgrade
                 where u.guild_id = p_guild and d.effect = eff
                   and d.tier <= public.guild_stars((select glory from public.guilds where id = p_guild))), 0);   /* v0242 */
end $$;

-- Whether the guild owns this upgrade and its stars keep it on.
create or replace function public.guild_upgrade_on(p_guild uuid, p_upgrade text) returns boolean
language plpgsql stable security definer set search_path = public as $$
begin
  return exists (select 1 from public.guild_upgrades u join public.guild_upgrade_defs d on d.id = u.upgrade
                  where u.guild_id = p_guild and u.upgrade = p_upgrade
                    and d.tier <= public.guild_stars((select glory from public.guilds where id = p_guild)));
end $$;

-- Most lands one war of this guild may claim.
create or replace function public.war_claims_max(p_guild uuid) returns int
language plpgsql stable security definer set search_path = public as $$
begin
  return public.ct('war_max_claims')::int + floor(public.guild_fx(p_guild, 'u_claims'))::int;
end $$;

-- Quartermaster: hiring soldiers.
select pg_temp.patch('public.settlement_garrison(bigint,integer)'::regprocedure,
  $a$cost := extra::bigint * public.soldier_upkeep();$a$,
  $b$cost := ceil(extra::bigint * public.soldier_upkeep() * greatest(0, 1 - public.guild_fx(s.guild_id, 'u_garrison_cost')))::bigint;   /* v0242 Quartermaster */$b$);

-- Barracks: garrison size.
create or replace function public.settlement_soldiers_max(s public.settlements) returns int
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  return (select floor(q.v * (1 + public.guild_fx(s.guild_id, 'u_soldiers_max')))::int from (   /* v0242 Barracks */
select t.max_soldiers + floor(t.max_soldiers * 0.5 * (s.level - 1))::int + floor(public.stl_eff(s, t, 'soldiers'))::int
    from public.settlement_types t where t.id = s.type
  ) q(v) limit 1);
end $$;

-- War chest: the price of a war.
select pg_temp.patch('public.war_mult(public.guilds,public.guilds)'::regprocedure,
  $a$  sx numeric := 1; fx numeric := 1;$a$,
  $b$  sx numeric := 1; fx numeric := 1; cx numeric := 1;$b$);
select pg_temp.patch('public.war_mult(public.guilds,public.guilds)'::regprocedure,
  $a$  return jsonb_build_object('a_heroes', ah, 'd_heroes', dh, 'outnumber_x', ox, 'standing_x', sx, 'front_x', fx,
                            'mult', round(ox * sx * fx, 2));$a$,
  $b$  cx := greatest(0, 1 - public.guild_fx(g.id, 'u_war_cost'));   /* v0242 War chest */
  return jsonb_build_object('a_heroes', ah, 'd_heroes', dh, 'outnumber_x', ox, 'standing_x', sx, 'front_x', fx, 'chest_x', cx,
                            'mult', round(ox * sx * fx * cx, 2));$b$);

-- Fourth claim.
select pg_temp.patch('public.war_declare(uuid,text[],integer,boolean)'::regprocedure,
  $a$  if cl is null or cardinality(cl) < 1 or cardinality(cl) > public.ct('war_max_claims') then
    raise exception 'A war claims 1 to % of their lands', public.ct('war_max_claims')::int
      using detail = public.err_ev('e_war_claims', jsonb_build_array(public.ct('war_max_claims')::int));$a$,
  $b$  if cl is null or cardinality(cl) < 1 or cardinality(cl) > public.war_claims_max(g.id) then   /* v0242 Fourth claim */
    raise exception 'A war claims 1 to % of their lands', public.war_claims_max(g.id)
      using detail = public.err_ev('e_war_claims', jsonb_build_array(public.war_claims_max(g.id)));$b$);
select pg_temp.patch('public.war_state()'::regprocedure,
  $a$'max_claims', public.ct('war_max_claims')::int,$a$,
  $b$'max_claims', public.war_claims_max(gid),   /* v0242 */$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- The Guild Hall
-- ---------------------------------------------------------------------------------------------------------------
-- The capital Guild Hall the hero stands in, or null.
create or replace function public.guild_hall_here(c public.characters) returns text
language plpgsql stable security definer set search_path = public as $$
declare sp record;
begin
  select s.id, s.city into sp from public.city_spots s where s.id = c.city_spot and s.kind = 'guild' and s.city = c.location;
  if sp.id is null or c.action is not null then return null; end if;
  if not exists (select 1 from public.sides x where lower(replace(x.capital, ' ', '_')) = sp.city) then return null; end if;
  return (select name from public.zones where id = sp.city);
end $$;

create or replace function public.guild_hall_state() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; m public.guild_members; g public.guilds; st int;
begin
  c := public.my_character();
  if c.id is null then return null; end if;
  select * into m from public.guild_members where character_id = c.id;
  select * into g from public.guilds where id = m.guild_id;
  st := public.guild_stars(g.glory);
  return jsonb_build_object(
    'guild', g.id, 'rank', m.rank, 'stars', st, 'glory', round(coalesce(g.glory, 0), 1), 'treasury', g.treasury,
    'hall', public.guild_hall_here(c),
    'capitals', (select jsonb_agg(capital order by sort) from public.sides),
    'upgrades', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', d.id, 'tier', d.tier, 'name', d.name, 'blurb', d.blurb, 'gold', d.gold,
        'mats', (select coalesce(jsonb_agg(jsonb_build_object('id', k.key, 'name', r.name, 'qty', k.value::bigint,
                   'store', coalesce((select qty from public.guild_resources gr where gr.guild_id = g.id and gr.resource_id = k.key), 0),
                   'bag', coalesce((select qty from public.character_resources cr where cr.character_id = c.id and cr.resource_id = k.key), 0))
                   order by k.key), '[]'::jsonb)
                   from jsonb_each_text(d.mats) k left join public.resources r on r.id = k.key),
        'owned', u.guild_id is not null, 'bought_at', u.bought_at, 'on', u.guild_id is not null and d.tier <= st)
        order by d.tier, d.sort), '[]'::jsonb)
        from public.guild_upgrade_defs d left join public.guild_upgrades u on u.upgrade = d.id and u.guild_id = g.id));
end $$;

create or replace function public.guild_upgrade_buy(p_upgrade text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('leader'); c public.characters; g public.guilds; d public.guild_upgrade_defs;
  hall text; k record; have_s bigint; have_b bigint; take_s bigint; nm text;
begin
  c := public.my_character();
  hall := public.guild_hall_here(c);
  if hall is null then
    raise exception 'Upgrades are bought at the Guild Hall of a kingdom capital'
      using detail = public.err_ev('e_hall_capital', '[]'::jsonb);
  end if;
  select * into d from public.guild_upgrade_defs where id = p_upgrade;
  if d.id is null then raise exception 'No such upgrade' using detail = public.err_ev('e_upgrade_unknown', '[]'::jsonb); end if;
  select * into g from public.guilds where id = m.guild_id for update;
  if exists (select 1 from public.guild_upgrades where guild_id = g.id and upgrade = d.id) then
    raise exception 'Your guild already has the %', d.name using detail = public.err_ev('e_upgrade_owned', jsonb_build_array(d.name));
  end if;
  if public.guild_stars(g.glory) < d.tier then
    raise exception 'The % needs % stars', d.name, d.tier using detail = public.err_ev('e_upgrade_stars', jsonb_build_array(d.name, d.tier));
  end if;
  if g.treasury < d.gold then
    raise exception 'The % costs % gold from the guild treasury', d.name, d.gold
      using detail = public.err_ev('e_upgrade_gold', jsonb_build_array(d.name, d.gold));
  end if;
  -- Materials: the storehouse first, then the leader's bag.
  for k in select key, value::bigint as qty from jsonb_each_text(d.mats) loop
    select coalesce((select qty from public.guild_resources where guild_id = g.id and resource_id = k.key for update), 0) into have_s;
    select coalesce((select qty from public.character_resources where character_id = c.id and resource_id = k.key), 0) into have_b;
    if have_s + have_b < k.qty then
      select name into nm from public.resources where id = k.key;
      raise exception 'The % needs % %; the storehouse and your bag hold %', d.name, k.qty, coalesce(nm, k.key), have_s + have_b
        using detail = public.err_ev('e_upgrade_mats', jsonb_build_array(d.name, k.qty, coalesce(nm, k.key), have_s + have_b));
    end if;
  end loop;
  for k in select key, value::bigint as qty from jsonb_each_text(d.mats) loop
    select coalesce((select qty from public.guild_resources where guild_id = g.id and resource_id = k.key), 0) into have_s;
    take_s := least(have_s, k.qty);
    if take_s > 0 then
      update public.guild_resources set qty = qty - take_s where guild_id = g.id and resource_id = k.key;
    end if;
    if k.qty - take_s > 0 then perform public.res_take(c.id, k.key, (k.qty - take_s)::int); end if;
  end loop;
  update public.guilds set treasury = treasury - d.gold where id = g.id;
  insert into public.guild_upgrades (guild_id, upgrade, bought_by) values (g.id, d.id, c.id);
  perform public.guild_note(g.id, format('%s bought the %s at the Guild Hall of %s.', c.name, d.name, hall));
  perform public.write_log(c.id, 'info', format('Your guild now has the %s.', d.name));
  if d.id = 'royal_charter' then
    perform public.system_chat(format('%s [%s] has been granted a Royal charter. A new crown may rise.', g.name, g.tag));
  end if;
  return public.guild_hall_state();
end $$;

-- Guilds whose War banner is up, with their colours, for the map.
create or replace function public.guild_banners() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  return (select coalesce(jsonb_object_agg(g.id, jsonb_build_object('color', g.color, 'tag', g.tag,
                    'charter', public.guild_upgrade_on(g.id, 'royal_charter'))), '{}'::jsonb)
            from public.guilds g where public.guild_upgrade_on(g.id, 'banner'));
end $$;

-- The ladder shows banners and gold-rimmed crests.
select pg_temp.patch('public.guild_ladder()'::regprocedure,
  $a$'pacts_kept', x.pacts_kept, 'pacts_broken', x.pacts_broken,$a$,
  $b$'pacts_kept', x.pacts_kept, 'pacts_broken', x.pacts_broken,
               'banner', public.guild_upgrade_on(x.id, 'banner'), 'charter', public.guild_upgrade_on(x.id, 'royal_charter'),   /* v0242 */$b$);

-- War quote tells the sheet how many lands this guild may claim.
select pg_temp.patch('public.war_quote(uuid)'::regprocedure,
  $a$return jsonb_build_object('blocked', blocked, 'treasury', g.treasury, 'base', public.ct('war_base')::int,$a$,
  $b$return jsonb_build_object('blocked', blocked, 'treasury', g.treasury, 'base', public.ct('war_base')::int,
    'max_claims', public.war_claims_max(g.id),   /* v0242 */$b$);

-- The upgrades' names and blurbs are game content for the Localization tab.
select pg_temp.patch('public.tr_content_rows()'::regprocedure,
  $a$    union all select 'Announcements', body, 'System channel message'$a$,
  $b$    union all select 'Places', name, 'Guild Hall upgrade: ' || id from public.guild_upgrade_defs   /* v0242 */
    union all select 'Places', blurb, 'Guild Hall upgrade: ' || name from public.guild_upgrade_defs
    union all select 'Announcements', body, 'System channel message'$b$);

revoke all on function public.guild_upgrade_on(uuid, text), public.war_claims_max(uuid), public.guild_hall_here(public.characters)
  from public, anon, authenticated;
revoke all on function public.guild_hall_state(), public.guild_upgrade_buy(text), public.guild_banners() from public, anon;
grant execute on function public.guild_hall_state(), public.guild_upgrade_buy(text), public.guild_banners() to authenticated;

-- ---- Ukrainian (written by scripts/l10n0242/gen.mjs) ----
-- Interface, patch notes and journal lines (20)
with t(k, uk, src) as (values
  ('War banner', 'Бойовий стяг', 'War banner'),
  ('· ×{0} War chest', '· ×{0} військова скарбниця', '· ×{0} War chest'),
  ('<strong>Guild Hall upgrades:</strong> each guild star opens one tier of upgrades, bought by the leader at the Guild Hall of a kingdom capital with gold from the treasury and materials (from the storehouse first, then the leader''s bag). Stars are never spent. One star: War banner, Quartermaster (garrison soldiers 10% cheaper). Two: Mason''s guild (repairs 25% stronger), War chest (wars 10% cheaper). Three: Fourth claim, Outriders (faster to your battles). Four: Barracks (25% bigger garrisons), Drill yard (soldiers +15% health). Five: the Royal charter, the right to found a kingdom. If Glory fades and the guild loses stars, upgrades above its stars switch off until it earns them back.', '<strong>Покращення залу гільдії:</strong> кожна зірка гільдії відкриває один рівень покращень, які лідер купує в залі гільдії столиці королівства за золото зі скарбниці та матеріали (спершу зі сховища, потім із сумки лідера). Зірки ніколи не витрачаються. Одна зірка: бойовий стяг, інтендант (гарнізонні вояки на 10% дешевші). Дві: гільдія мулярів (ремонт на 25% сильніший), військова скарбниця (війни на 10% дешевші). Три: четверта вимога, роз’їзди (швидше до ваших битв). Чотири: казарми (гарнізони на 25% більші), муштровий плац (вояки +15% здоров’я). П’ять: королівська грамота, право заснувати королівство. Якщо слава згасає і гільдія втрачає зірки, покращення вище її зірок вимикаються, доки вона не здобуде їх знову.', '<strong>Guild Hall upgrades:</strong> each guild star opens one tier of upgrades, bought by the leader at the Guild Hall of a kingdom capital with gold from the treasury and materials (from the storehouse first, then the leader''s bag). Stars are never spent. One star: War banner, Quartermaster (garrison soldiers 10% cheaper). Two: Mason''s guild (repairs 25% stronger), War chest (wars 10% cheaper). Three: Fourth claim, Outriders (faster to your battles). Four: Barracks (25% bigger garrisons), Drill yard (soldiers +15% health). Five: the Royal charter, the right to found a kingdom. If Glory fades and the guild loses stars, upgrades above its stars switch off until it earns them back.'),
  ('Hide the Guild Hall upgrades', 'Сховати покращення залу гільдії', 'Hide the Guild Hall upgrades'),
  ('Guild Hall upgrades', 'Покращення залу гільдії', 'Guild Hall upgrades'),
  ('Each guild star opens one tier. Stars are never spent: an upgrade costs gold from the treasury and materials, taken from the guild storehouse first, then from your bag. If Glory fades and the guild loses stars, upgrades above its stars switch off until it earns them back.', 'Кожна зірка гільдії відкриває один рівень. Зірки ніколи не витрачаються: покращення коштує золота зі скарбниці та матеріалів, які беруться спершу зі сховища гільдії, потім із вашої сумки. Якщо слава згасає і гільдія втрачає зірки, покращення вище її зірок вимикаються, доки вона не здобуде їх знову.', 'Each guild star opens one tier. Stars are never spent: an upgrade costs gold from the treasury and materials, taken from the guild storehouse first, then from your bag. If Glory fades and the guild loses stars, upgrades above its stars switch off until it earns them back.'),
  ('You are at the Guild Hall of {0}.', 'Ви в залі гільдії міста {0}.', 'You are at the Guild Hall of {0}.'),
  ('Only the guild leader can buy upgrades.', 'Купувати покращення може лише лідер гільдії.', 'Only the guild leader can buy upgrades.'),
  ('Upgrades are bought by the leader at the Guild Hall of a capital: {0}.', 'Покращення купує лідер у залі гільдії столиці: {0}.', 'Upgrades are bought by the leader at the Guild Hall of a capital: {0}.'),
  ('star|stars', 'зірка|зірки|зірок|зірки', 'star|stars'),
  ('needs {0} {1}', 'потрібно {0} {1}', 'needs {0} {1}'),
  ('active', 'діє', 'active'),
  ('switched off (not enough stars)', 'вимкнено (замало зірок)', 'switched off (not enough stars)'),
  ('Buy the {0} for {1} gold from the treasury{2}?', 'Купити «{0}» за {1} золота зі скарбниці{2}?', 'Buy the {0} for {1} gold from the treasury{2}?'),
  ('Your guild now has the {0}.', 'Тепер ваша гільдія має «{0}».', 'Your guild now has the {0}.'),
  ('Guild Hall upgrades: every guild star opens one tier of upgrades, bought by the guild leader at the Guild Hall of a kingdom capital (Skarnhold, Emberdeep, Lirethal, Saltgrave, Aurelis, Crownwatch or Ashcross) with gold from the treasury and materials. Stars are never spent. Find them on the Guild tab, under Diplomacy.', 'Покращення залу гільдії: кожна зірка гільдії відкриває один рівень покращень, які лідер гільдії купує в залі гільдії столиці королівства (Скарнгольд, Емберділ, Ліретал, Солтгрейв, Ауреліс, Краунвотч або Ешкрос) за золото зі скарбниці та матеріали. Зірки ніколи не витрачаються. Шукайте їх на вкладці Гільдії, під Дипломатією.', 'Guild Hall upgrades: every guild star opens one tier of upgrades, bought by the guild leader at the Guild Hall of a kingdom capital (Skarnhold, Emberdeep, Lirethal, Saltgrave, Aurelis, Crownwatch or Ashcross) with gold from the treasury and materials. Stars are never spent. Find them on the Guild tab, under Diplomacy.'),
  ('Tier 1: War banner (your banner over your lands on the World map and on the Guild ladder) and Quartermaster (garrison soldiers 10% cheaper to hire). Tier 2: Mason''s guild (siege repairs 25% stronger) and War chest (declaring war 10% cheaper). Tier 3: Fourth claim (a war may claim 4 lands) and Outriders (faster to a land your guild besieges or defends). Tier 4: Barracks (garrisons hold 25% more soldiers) and Drill yard (garrison soldiers +15% health in the battle for the land). Tier 5: the Royal charter, the right to found a kingdom, with a gold-rimmed crest.', 'Рівень 1: бойовий стяг (ваш стяг над вашими землями на мапі світу та в рейтингу гільдій) та інтендант (наймати гарнізонних вояків на 10% дешевше). Рівень 2: гільдія мулярів (ремонт під час облоги на 25% сильніший) та військова скарбниця (оголошувати війну на 10% дешевше). Рівень 3: четверта вимога (війна може претендувати на 4 землі) та роз’їзди (швидше до землі, яку ваша гільдія облягає чи захищає). Рівень 4: казарми (гарнізони вміщують на 25% більше вояків) та муштровий плац (гарнізонні вояки +15% здоров’я в битві за землю). Рівень 5: королівська грамота, право заснувати королівство, із золотою облямівкою герба.', 'Tier 1: War banner (your banner over your lands on the World map and on the Guild ladder) and Quartermaster (garrison soldiers 10% cheaper to hire). Tier 2: Mason''s guild (siege repairs 25% stronger) and War chest (declaring war 10% cheaper). Tier 3: Fourth claim (a war may claim 4 lands) and Outriders (faster to a land your guild besieges or defends). Tier 4: Barracks (garrisons hold 25% more soldiers) and Drill yard (garrison soldiers +15% health in the battle for the land). Tier 5: the Royal charter, the right to found a kingdom, with a gold-rimmed crest.'),
  ('A guild that loses stars as Glory fades keeps what it bought, but upgrades above its stars switch off until it earns the stars back. Upgrades never raise heroes'' own combat stats.', 'Гільдія, що втрачає зірки, коли згасає слава, зберігає куплене, але покращення вище її зірок вимикаються, доки вона не здобуде зірки знову. Покращення ніколи не підвищують бойові показники самих героїв.', 'A guild that loses stars as Glory fades keeps what it bought, but upgrades above its stars switch off until it earns the stars back. Upgrades never raise heroes'' own combat stats.'),
  ('{0} [{1}] has been granted a Royal charter. A new crown may rise.', '{0} [{1}] отримує королівську грамоту. Може постати нова корона.', '{0} [{1}] has been granted a Royal charter. A new crown may rise.'),
  ('{0} bought the {1} at the Guild Hall of {2}.', '{0} купує «{1}» у залі гільдії міста {2}.', '{0} bought the {1} at the Guild Hall of {2}.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.33.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (6)
with t(k, uk, src) as (values
  ('e_hall_capital', 'Покращення купують у залі гільдії столиці королівства', 'Upgrades are bought at the Guild Hall of a kingdom capital'),
  ('e_upgrade_gold', '«{0}» коштує {1} золота зі скарбниці гільдії', 'The {0} costs {1} gold from the guild treasury'),
  ('e_upgrade_mats', 'Для «{0}» потрібно {1} × {2}; у сховищі та вашій сумці є {3}', 'The {0} needs {1} {2}; the storehouse and your bag hold {3}'),
  ('e_upgrade_owned', 'Ваша гільдія вже має «{0}»', 'Your guild already has the {0}'),
  ('e_upgrade_stars', 'Для «{0}» потрібно зірок: {1}', 'The {0} needs {1} stars'),
  ('e_upgrade_unknown', 'Такого покращення немає', 'No such upgrade')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.33.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (18)
with t(k, uk, src) as (values
  ('War banner', 'Бойовий стяг', 'War banner'),
  ('Your banner flies over every land your guild holds, on the map and on the Guild ladder.', 'Ваш стяг майорить над кожною землею вашої гільдії, на мапі та в рейтингу гільдій.', 'Your banner flies over every land your guild holds, on the map and on the Guild ladder.'),
  ('Quartermaster', 'Інтендант', 'Quartermaster'),
  ('Hiring garrison soldiers for your settlements costs 10% less.', 'Наймати гарнізонних вояків для ваших поселень на 10% дешевше.', 'Hiring garrison soldiers for your settlements costs 10% less.'),
  ('Mason''s guild', 'Гільдія мулярів', 'Mason''s guild'),
  ('Repair strikes in a siege restore 25% more of the walls.', 'Ремонтні удари під час облоги відновлюють на 25% більше мурів.', 'Repair strikes in a siege restore 25% more of the walls.'),
  ('War chest', 'Військова скарбниця', 'War chest'),
  ('Declaring war costs 10% less.', 'Оголошення війни коштує на 10% менше.', 'Declaring war costs 10% less.'),
  ('Fourth claim', 'Четверта вимога', 'Fourth claim'),
  ('A war your guild declares may claim 4 lands instead of 3.', 'Війна, яку оголошує ваша гільдія, може претендувати на 4 землі замість 3.', 'A war your guild declares may claim 4 lands instead of 3.'),
  ('Outriders', 'Роз’їзди', 'Outriders'),
  ('Your heroes travel faster to a land your guild besieges or defends.', 'Ваші герої швидше дістаються землі, яку ваша гільдія облягає чи захищає.', 'Your heroes travel faster to a land your guild besieges or defends.'),
  ('Barracks', 'Казарми', 'Barracks'),
  ('Your settlements'' garrisons hold 25% more soldiers.', 'Гарнізони ваших поселень вміщують на 25% більше вояків.', 'Your settlements'' garrisons hold 25% more soldiers.'),
  ('Drill yard', 'Муштровий плац', 'Drill yard'),
  ('Your garrison soldiers get +15% health in the battle for the land.', 'Ваші гарнізонні вояки отримують +15% здоров’я в битві за землю.', 'Your garrison soldiers get +15% health in the battle for the land.'),
  ('Royal charter', 'Королівська грамота', 'Royal charter'),
  ('The right to found a kingdom of your own, and a gold-rimmed crest.', 'Право заснувати власне королівство та герб із золотою облямівкою.', 'The right to found a kingdom of your own, and a gold-rimmed crest.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.33.4 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
