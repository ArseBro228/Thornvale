-- v0.30.1: players' villages, watchtowers, castles and cities trade.
--
-- Arsen (Dec 19): "in the villages, trading posts, towers and cities must be available to trade".
-- Until now only the world's own villages and cities had a trade post; a guild's buildings had none.
--
-- * Every guild Village, Watchtower and Castle gets a trade post in its own place, with prices like any
--   other post (what the land makes is cheap, what it lacks is dear, kingdom prices, world events, stock).
--     Watchtower = a small post (hamlet: 8 goods), Village and Castle = a village post (14 goods),
--     from level 5 a market town (20 goods). Guesses.
-- * Every guild City gets a Market beside its gate from the day it is founded (free, nothing to build),
--   with a city post (30 goods, crafted goods too). Buying there pays the city's shop tax to its guild,
--   as at its other shops.
-- * Makes and needs follow the land's terrain, the same table the world's cities use.
-- * Camps, mines, farms, sawmills, gardens, orchards and fishing huts stay without a post.
-- * Anyone may trade there, whatever their guild. A post goes when its building goes.
--
-- Re-runnable.

-- What a land's terrain makes plenty of, and what it lacks (as in 0198 for the cities' markets).
create or replace function public.trade_terrain_makes(p_terrain text) returns text[] language sql immutable as $$
  select case p_terrain
      when 'meadow' then array['farm','drink'] when 'fen' then array['herbal','sea'] when 'highland' then array['beast','timber']
      when 'ash' then array['fuel','mine'] when 'wither' then array['herbal'] when 'mountain' then array['mine']
      when 'fog' then array['herbal','beast'] when 'fungal' then array['herbal','farm'] when 'coast' then array['sea']
      when 'volcano' then array['mine','fuel'] when 'desert' then array['luxury'] when 'ice' then array['beast','sea']
      when 'cavern' then array['mine'] when 'storm' then array['timber','beast'] else array['mine','luxury'] end
$$;
create or replace function public.trade_terrain_needs(p_terrain text) returns text[] language sql immutable as $$
  select case p_terrain
      when 'meadow' then array['mine','fuel'] when 'fen' then array['timber','luxury'] when 'highland' then array['luxury','drink']
      when 'ash' then array['drink','sea'] when 'wither' then array['luxury','timber'] when 'mountain' then array['timber','drink']
      when 'fog' then array['fuel','luxury'] when 'fungal' then array['timber','mine'] when 'coast' then array['timber','luxury']
      when 'volcano' then array['sea','drink'] when 'desert' then array['drink','timber'] when 'ice' then array['fuel','luxury']
      when 'cavern' then array['herbal','drink'] when 'storm' then array['luxury','drink'] else array['fuel','drink'] end
$$;

-- The size of a guild building's post, or null if that kind of building does not trade.
create or replace function public.settlement_trade_size(p_type text, p_level int) returns text language sql immutable as $$
  select case p_type
      when 'city' then 'city'
      when 'watchtower' then 'hamlet'
      when 'village' then case when coalesce(p_level, 1) >= 5 then 'town' else 'village' end
      when 'castle' then case when coalesce(p_level, 1) >= 5 then 'town' else 'village' end
    end
$$;

-- A guild city's Market, beside the gate. Its id never clashes with a building's ('c<id>_<facility>').
create or replace function public.settlement_market_spot(s public.settlements) returns void
language sql security definer set search_path = public as $$
  insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
  select 'c' || s.id || '_trade', s.zone, 'Market', 'market', 'market', 'market', 38, 64,
         'Carts, crates and a chalked board of prices. The market factor buys and sells goods by the load, at this town''s own prices.', 20
   where s.zone is not null and exists (select 1 from public.zones where id = s.zone)
  on conflict (id) do nothing
$$;

-- Give a guild building the trade post its kind and level call for (or take it away).
create or replace function public.settlement_trade_sync(s public.settlements) returns void
language plpgsql security definer set search_path = public as $$
declare sz text := public.settlement_trade_size(s.type, s.level); ter text;
begin
  if s.zone is null or not exists (select 1 from public.zones where id = s.zone) then return; end if;
  if sz is null then
    delete from public.trade_posts where zone = s.zone;
    update public.zones set trade = null where id = s.zone and trade is not null;
    delete from public.city_spots where id = 'c' || s.id || '_trade';
    return;
  end if;
  select terrain into ter from public.regions where id = s.region;
  insert into public.trade_posts (zone, size, makes, needs)
  values (s.zone, sz,
          public.trade_terrain_makes(ter) || case when sz = 'city' then array['craft'] else '{}'::text[] end,
          (select coalesce(array_agg(x), '{}') from unnest(public.trade_terrain_needs(ter)) x where sz <> 'city' or x <> 'farm'))
  on conflict (zone) do update set size = excluded.size, makes = excluded.makes, needs = excluded.needs
   where (trade_posts.size, trade_posts.makes, trade_posts.needs) is distinct from (excluded.size, excluded.makes, excluded.needs);
  if sz = 'city' then
    update public.zones set trade = null where id = s.zone and trade is not null;
    perform public.settlement_market_spot(s);
  else
    update public.zones set trade = sz where id = s.zone and trade is distinct from sz;
    delete from public.city_spots where id = 'c' || s.id || '_trade';
  end if;
end $$;

create or replace function public.settlement_trade_on_change() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.settlement_trade_sync(new);
  return null;
end $$;
-- Runs after settlement_place_on_insert has made the place (its update of `zone` fires this again).
drop trigger if exists settlement_trade_on_change on public.settlements;
create trigger settlement_trade_on_change after insert or update of zone, type, level, region on public.settlements
  for each row execute function public.settlement_trade_on_change();

-- A new guild city: the gate and the Market.
create or replace function public.city_make_town(s public.settlements) returns void
language plpgsql security definer set search_path = public as $$
declare z text := s.zone; p text := 'c' || s.id || '_';
begin
  if z is null then return; end if;
  update public.zones set city = true where id = z;
  insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort) values
    (p || 'gate', z, 'City gate', 'gate', null, 'town', 50, 92, 'Where the land''s roads meet the walls. Everything else here is built by its guild.', 1)
  on conflict (id) do nothing;
  perform public.settlement_market_spot(s);
end $$;

revoke all on function public.settlement_trade_size(text, int), public.settlement_market_spot(public.settlements),
  public.settlement_trade_sync(public.settlements), public.settlement_trade_on_change(),
  public.trade_terrain_makes(text), public.trade_terrain_needs(text) from public, anon, authenticated;

-- Every building that stands now.
select public.settlement_trade_sync(s) from public.settlements s;

insert into public.content_changes (name) values ('zones'), ('trade_posts'), ('city_spots');

-- Ukrainian
with t(k, uk, src) as (values
  ('Your guild''s villages, watchtowers, castles and cities now trade. Each Village, Watchtower and Castle has a trade post in its own place (a tower''s is small, a village or castle from level 5 is a market town), and every guild City has a Market beside its gate from the day it is founded. Prices follow the land: what it makes is cheap, what it lacks is dear. Anyone may trade there.',
   'Села, сторожові вежі, замки й міста гільдій тепер торгують. Кожне Село, Сторожова вежа та Замок має торговий пост у своєму місці (у вежі він невеликий, а село чи замок від 5 рівня стає торговим містечком), а кожне Місто гільдії від дня заснування має Ринок біля брами. Ціни залежать від краю: те, що він виробляє, дешеве, а те, чого бракує, дороге. Торгувати там може будь-хто.',
   'Your guild''s villages, watchtowers, castles and cities now trade. Each Village, Watchtower and Castle has a trade post in its own place (a tower''s is small, a village or castle from level 5 is a market town), and every guild City has a Market beside its gate from the day it is founded. Prices follow the land: what it makes is cheap, what it lacks is dear. Anyone may trade there.'),
  ('Buying at a guild City''s Market pays the city''s shop tax to its guild, as at its other shops.',
   'Купівля на Ринку міста гільдії сплачує її гільдії міський податок на крамниці, як і в інших крамницях міста.',
   'Buying at a guild City''s Market pays the city''s shop tax to its guild, as at its other shops.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.30.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
