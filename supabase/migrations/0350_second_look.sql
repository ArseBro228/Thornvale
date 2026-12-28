-- 0350: a second look. Seven fresh readers went through v0.42.1 to v0.42.5 before they went out; what did not fit together yet is put right here.
--   Part 1. A hero's own data; the surveyor's story under another banner; the ladder of the week; two quests of the isle.
--   Part 2. Orders and parcels whose place goes away; the city tax of an order; quartermasters; the post; saved sets; feats; the auction's search.
--   Part 3. A Group Auto-Battle that goes on without its leader; blessings that strike; companies of a siege.
-- One transaction, may be run again. Nothing that a hero has is taken away.
drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ================================================================================================
-- Part 1
-- ================================================================================================

-- ---- "Download my data" --------------------------------------------------------------------------
-- The file did not come for a hero who stands on a ladder or has built a settlement: those two tables have a column x, and the
-- alias x meant the column. Now the alias has a name that no table uses, and the file comes whatever the hero has a row in.
select pg_temp.patch('public.export_my_data()', $a$from (select to_jsonb(x) r from public.%I x where x.%I = $1) q'$a$, $b$from (select to_jsonb(row_) r from public.%I row_ where row_.%I = $1) q'$b$);

-- ---- The surveyor's story under another banner ---------------------------------------------------
-- A kingdom of players has no quests of the surveyor by its own name (first_<side>_16 to _30). So a hero who had some could not swear to
-- one, and whoever was crowned was offered no more of them. Now they follow the hero whatever way the banner changes: a choice, an admin,
-- a crowning, a vassal's oath, the fall of a kingdom. What is done stays done, and there is one row for every part of the story.
-- In a kingdom of players they keep the names they have; under the next banner that has its own they take those.
create or replace function public.story_follow() returns trigger language plpgsql security definer set search_path to 'public' as $$
declare hers constant text := '^first_[a-z]+_(1[6-9]|2[0-9]|30)$'; name_ text := 'first_' || new.side || '_';
begin
  if not exists (select 1 from public.quests where id = name_ || '16') then return null; end if;
  -- What is under way at home (no. 16 to 19 lie in other lands for another side) begins again. The rest goes on.
  update public.character_quests set progress = 0
   where character_id = new.id and status = 'active' and quest_id ~ '^first_[a-z]+_1[6-9]$' and quest_id not like name_ || '%';
  -- Two rows of the same part become one: a finished one stays, then the one that is further on.
  delete from public.character_quests l using public.character_quests w
   where l.character_id = new.id and w.character_id = new.id and l.quest_id ~ hers and w.quest_id ~ hers and split_part(l.quest_id, '_', 3) = split_part(w.quest_id, '_', 3)
     and (l.times_done, l.status = 'ready', l.progress, l.quest_id) < (w.times_done, w.status = 'ready', w.progress, w.quest_id);
  update public.character_quests set quest_id = name_ || split_part(quest_id, '_', 3)
   where character_id = new.id and quest_id ~ hers and quest_id not like name_ || '%';
  return null;
end $$;
drop trigger if exists story_follow on public.characters;
create trigger story_follow after update of side on public.characters for each row when (old.side is distinct from new.side) execute function public.story_follow();
-- side_set() did this for a choice and for an admin. The trigger does it for every way, so those lines go.
create or replace function public.side_set(c characters, p_side text) returns void language plpgsql security definer set search_path to 'public' as $$
declare s public.sides; m public.guild_members;
begin
  select * into s from public.sides where id = p_side;
  update public.characters set side = s.id, side_since = now() where id = c.id;
  -- A guild that has no side yet takes its leader's side.
  select gm.* into m from public.guild_members gm where gm.character_id = c.id;
  if m.character_id is not null and m.rank = 'leader' then
    update public.guilds set side = s.id, independent = independent or s.kind = 'neutral'
     where id = m.guild_id and side is null;
  end if;
end $$;

-- By whose name a hero has the surveyor's quests: their own side's. In a kingdom of players it is the side whose names they carry already;
-- somebody who has not begun gets those of Ashcross, because its lands ask nobody for a border writ.
create or replace function public.story_side(p_hero uuid, p_side text) returns text language plpgsql stable security definer set search_path to 'public' as $$
begin
  if p_side is null or exists (select 1 from public.quests where id = 'first_' || p_side || '_16') then return p_side; end if;
  return coalesce((select split_part(quest_id, '_', 2) from public.character_quests where character_id = p_hero and quest_id ~ '^first_[a-z]+_(1[6-9]|2[0-9]|30)$'
                    order by split_part(quest_id, '_', 3) desc limit 1), 'ashcross');
end $$;
select pg_temp.patch('public.accept_quest_core(text)',
$a$q.id not like 'first\_' || coalesce(c.side, '-') || '\_%' then   /* v0208 first days */$a$,
$b$split_part(q.id, '_', 2) is distinct from (case when q.npc = 'surveyor' then public.story_side(c.id, c.side) else c.side end) then   /* v0208 first days, v0350 */$b$);
select pg_temp.patch('public.get_city_state_core()', $a$mine text[];   /* v0420 */$a$, $b$mine text[];   /* v0420 */ tale text; fifteen boolean;   /* v0350 */$b$);
select pg_temp.patch('public.get_city_state_core()', $a$x.status in ('active', 'ready'));
$a$, $b$x.status in ('active', 'ready'));
  tale := public.story_side(c.id, c.side);   -- v0350: by whose name the surveyor's quests come, and whether a steward's fifteen are done
  fifteen := exists (select 1 from public.character_quests x where x.character_id = c.id and x.times_done > 0 and x.quest_id like 'first\_%\_15');
$b$);
select pg_temp.patch('public.get_city_state_core()', $a$q.id like 'first\_' || coalesce(c.side, '-') || '\_%')$a$,
$b$split_part(q.id, '_', 2) = case when q.npc = 'surveyor' then tale else c.side end)$b$);

-- Whoever changed sides between the steward's last quest and the surveyor's first had to do fifteen quests of the new steward before her.
-- Her first one follows the fifteenth of any steward.
select pg_temp.patch('public.accept_quest_core(text)', $a$where character_id = c.id and quest_id = q.requires and times_done > 0) then$a$,
$b$where character_id = c.id and times_done > 0 and (quest_id = q.requires or q.npc = 'surveyor' and q.requires like '%\_15' and quest_id like 'first\_%\_15' /* v0350 */)) then$b$);
select pg_temp.patch('public.get_city_state_core()', $a$and (q.requires is null or exists (select 1 from public.character_quests p$a$,
$b$and (q.requires is null or fifteen and q.npc = 'surveyor' and q.requires like '%\_15' /* v0350 */ or exists (select 1 from public.character_quests p$b$);

-- ---- The ladder of the week and the hours a hero was away ----------------------------------------
-- What was won before Monday belongs to the week before, what was won since counts, also when all of it is worked out on Monday.
-- So the first visit of a day only opens the line of that day. Level and experience go into it before the first fight of this week is
-- worked out, or when nothing is left to catch up.
create or replace function public.ladder_week_at() returns timestamptz language plpgsql stable set search_path to 'public' as $$
begin
  return public.ladder_week()::timestamp at time zone 'utc';
end $$;
create or replace function public.hero_day_start(p_hero uuid, p_at timestamptz default now()) returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if p_at is null or p_at < public.ladder_week_at() then return; end if;
  update public.hero_days d set level = c.level, xp = c.xp + c.xp_over from public.characters c
   where c.id = p_hero and d.character_id = p_hero and d.day = (select max(x.day) from public.hero_days x where x.character_id = p_hero) and d.day >= public.ladder_week() and d.xp is null;
end $$;
select pg_temp.patch('public.hero_visit(uuid)', $a$c.level, c.xp + c.xp_over from public.characters c$a$, $b$c.level, null /* v0350: hero_day_start() */ from public.characters c$b$);
-- play_at() says at what time the next fights of these heroes take place, alone and in a group.
select pg_temp.patch('public.play_at(uuid[],timestamptz)', $a$begin
  if t is null or t >= now() then$a$, $b$begin
  perform public.hero_day_start(i, t) from unnest(ids) i;   /* v0350 */
  if t is null or t >= now() then$b$);
-- A block of fights ends where the week does, alone and in a group.
select pg_temp.patch('public.auto_ff(uuid,timestamptz)', $a$public.meal_edge(cid, t)) - t);$a$,
$b$public.meal_edge(cid, t), case when t < public.ladder_week_at() then public.ladder_week_at() end /* v0350 */) - t);$b$);
select pg_temp.patch('public.party_auto_ff(party_autos,timestamptz,timestamptz,boolean)', $a$from unnest(hs) x(id)));$a$,
$b$from unnest(hs) x(id)), case when t < public.ladder_week_at() then public.ladder_week_at() end /* v0350 */);$b$);
select pg_temp.patch('public.sync_core()', $a$  r := public.sync_core_v0166();
$a$, $b$  r := public.sync_core_v0166();
  if coalesce(current_setting('tv.sync_behind', true), '') <> '1'   /* v0350: nothing is left to catch up, not in the group either */
     and not exists (select 1 from public.party_autos a where a.id = c.group_auto and a.status = 'active' and public.party_auto_behind(a)) then perform public.hero_day_start(c.id); end if;
$b$);

-- ---- The three first of last week ----------------------------------------------------------------
-- A banned hero stood among them, and when one of the three was gone the next one got their medal.
-- Now a banned one is left out, and every line says which place it is.
select pg_temp.patch('public.ladder(text)', $a$'v', f.wins) order by f.place), '[]') from public.ladder_firsts f join public.characters x on x.id = f.character_id where f.week = l.week - 7)$a$,
$b$'v', f.wins, 'place', f.place) order by f.place), '[]') from public.ladder_firsts f join public.characters x on x.id = f.character_id
        where f.week = l.week - 7 and (x.banned_until is null or x.banned_until <= now()) /* v0350 */)$b$);

-- ---- From Ashcross to Varrow Landing -------------------------------------------------------------
-- No. 19 told a hero of Ashcross that the fare lies under the lamp, but no ship goes there from Ashcross. The words say where one does,
-- and that a border writ is needed on the way. The pay of the quest is enough for both at every level.
update public.quests set intro = replace(intro, 'The fare to Varrow Landing lies under the lamp: she will be there before you.',
  'Varrow Landing comes next. No ship goes there from Ashcross, only from the capitals of the six kingdoms: the money for a border writ and for the ship lies under the lamp. She will be there before you.')
 where id = 'first_ashcross_19';

-- ---- Two quests of the isle that ask to spend a point --------------------------------------------
-- Whoever had spent all their points before they took "Old bones, young legs" (attributes) or "Learn a form" (the skill tree) had to wait for the
-- next level with it. What is spent already counts, as a class, a side or a role that is chosen already does. The last line helps those who wait now.
select pg_temp.patch('public.quest_state_check(uuid)', $a$or (q.target = 'spec' and c.subclass is not null) /* v0344 */);$a$,
$b$or (q.target = 'spec' and c.subclass is not null) /* v0344 */
          or (q.target = 'stats' and c.str + c.agi + c.intellect + c.vit + c.dex + c.spirit + c.resolve > (select sum(b) from unnest(public.class_base(c.class)) b)) /* v0350 */
          or (q.target = 'perk' and exists (select 1 from public.character_perks p where p.character_id = cid)));$b$);
select public.quest_state_check(h) from (select distinct character_id h from public.character_quests where quest_id in ('story_points', 'story_skill') and status = 'active' order by 1) w;

-- ================================================================================================
-- Part 2
-- ================================================================================================

-- ---- Orders and parcels when their place goes away -----------------------------------------------
-- When the city of a guild went away, an order whose goods had not begun to come stayed behind with it, and nobody could collect what was
-- sold into it later. Now everything that waits for that place or is on its way there moves to the nearest city, orders like parcels.
create or replace function public.settlement_post_on_delete() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  perform public.mail_post_gone(old.zone, old.name, public.mail_post_near(old.region));
  return old;
end $$;

-- No ship goes back to Hearthmoor Isle, but orders and parcels of a hero who sailed stayed there. Now they come along to the capital: open orders,
-- parcels for the hero (waiting or on their way), and what may still come back of the ones the hero sent from there.
select pg_temp.patch('public.choose_side(text)', $a$  perform public.city_settle(c.id);
$a$, $b$  perform 1 from public.want_orders where buyer_id = c.id and status = 'open' order by id for update;   /* v0350: orders before heroes */
  perform public.city_settle(c.id);
$b$);
select pg_temp.patch('public.choose_side(text)', $a$      from public.zones z where z.id = public.side_capital_zone(s.id) and characters.id = c.id;
$a$, $b$      from public.zones z where z.id = public.side_capital_zone(s.id) and characters.id = c.id;
    update public.want_orders set city = public.side_capital_zone(s.id) where buyer_id = c.id and status = 'open' and city = 'hearthmoor';   /* v0350 */
    update public.mail set post = public.side_capital_zone(s.id) where to_id = c.id and post = 'hearthmoor' and collected_at is null;
    update public.mail set from_post = public.side_capital_zone(s.id) where from_id = c.id and from_post = 'hearthmoor' and collected_at is null;
$b$);

-- ---- The city tax of an order --------------------------------------------------------------------
-- The city took its tax for the whole order when it was posted, also for goods that never came. Now the tax lies with the order like the gold: with every
-- sale the guild of the city gets the part of those goods, and what is left when the order ends goes back to the buyer. All parts together are the whole tax.
alter table public.want_orders add column if not exists tax bigint not null default 0;        -- the city tax for all of it, as it was when the order was posted
alter table public.want_orders add column if not exists tax_left bigint not null default 0;   -- what of it still lies with the order, in `kept`
alter table public.want_orders drop constraint if exists want_orders_kept;
alter table public.want_orders add constraint want_orders_kept check (tax_left >= 0 and tax_left <= tax and tax_left <= kept and
  case when crown is not null or status = 'cancelled' then kept = 0
       when status = 'open' then kept = (qty - filled)::bigint * unit_price + tax_left
       when status = 'done' then kept = tax_left
       else kept = 0 or kept = (qty - filled)::bigint * unit_price + tax_left end);

-- What part of a price a city takes from this hero: nothing where no guild owns it, and nothing from the members of that guild.
create or replace function public.city_rate(s public.settlements, cid uuid, p_kind text) returns numeric language plpgsql stable security definer set search_path to 'public' as $$
begin
  if s.id is null or exists (select 1 from public.guild_members where character_id = cid and guild_id = s.guild_id) then return 0; end if;
  return coalesce((public.city_policy(s) ->> p_kind)::numeric, 0);
end $$;
select pg_temp.patch('public.city_tax(uuid,bigint,text)', $a$  if exists (select 1 from public.guild_members where character_id = cid and guild_id = s.guild_id) then return 0; end if;
  rate := coalesce((public.city_policy(s) ->> p_kind)::numeric, 0);
$a$, $b$  rate := public.city_rate(s, cid, p_kind);   /* v0350 */
$b$);

create or replace function public.want_post(p_res text, p_qty integer, p_price integer, p_scope text default 'global'::text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare c public.characters; r public.resources; sc text := coalesce(nullif(p_scope, ''), 'global'); ref text; total bigint; fee int; rate numeric; tax bigint;
  days int := public.ct('want_days')::int; o public.want_orders;
begin
  c := public.city_require('auction');
  if c.level < public.auction_level() then
    raise exception 'The auction house opens to you at level %', public.auction_level() using detail = public.err_ev('e_auction_house_opens_at', jsonb_build_array(public.auction_level()));
  end if;
  perform public.city_gate_check(c.id);
  select * into r from public.resources where id = p_res;
  if r.id is null then raise exception 'Unknown material' using detail = public.err_ev('e_unknown_material', '[]'::jsonb); end if;
  if coalesce(p_qty, 0) not between 1 and 999 then
    raise exception 'Ask for 1 to % pieces', 999 using detail = public.err_ev('e_want_qty', jsonb_build_array(999));
  end if;
  if p_price > 10000000 then raise exception 'Offer 10,000,000 gold for one at most' using detail = public.err_ev('e_want_dear', '[]'::jsonb); end if;
  if p_price is null or p_price < greatest(1, r.value) then
    raise exception 'Offer at least % gold for one, as the Junk Dealer does', greatest(1, r.value) using detail = public.err_ev('e_want_price', jsonb_build_array(greatest(1, r.value)));
  end if;
  total := p_price::bigint * p_qty;
  if total > 2000000000 then raise exception 'An order can be worth 2,000,000,000 gold at most. Ask for fewer' using detail = public.err_ev('e_want_total', '[]'::jsonb); end if;
  if (select count(*) from public.want_orders where buyer_id = c.id and (status = 'open' or kept > 0)) >= public.ct('want_max')::int then
    raise exception 'You can have % orders at a time', public.ct('want_max')::int using detail = public.err_ev('e_want_max', jsonb_build_array(public.ct('want_max')::int));
  end if;
  ref := public.auction_scope_ref(c.id, sc);
  fee := public.side_auction_fee(c.id, total::int);
  if c.gold < total + fee then
    raise exception 'That takes % gold: % for the goods and a fee of %', total + fee, total, fee using detail = public.err_ev('e_want_gold', jsonb_build_array(total + fee, total, fee));
  end if;
  rate := public.city_rate(public.city_here(c.id), c.id, 'auction_tax');
  tax := ceil((total + fee) * rate)::bigint;
  if c.gold < total + fee + tax then
    raise exception 'You also owe % gold in city tax (% %%)', tax, round(rate * 100, 1) using detail = public.err_ev('e_also_owe_gold_in', jsonb_build_array(tax, round(rate * 100, 1)));
  end if;
  update public.characters set gold = gold - (total + fee + tax)::int where id = c.id;
  insert into public.want_orders (buyer_id, buyer_name, resource_id, qty, unit_price, kept, tax, tax_left, city, scope, scope_ref, expires_at)
  values (c.id, c.name, r.id, p_qty, p_price, total + tax, tax, tax, c.location, sc, ref, now() + make_interval(days => days)) returning * into o;
  perform public.write_log(c.id, 'trade', case when tax > 0
    then format('You ask for %s × %s at %s gold each. Set aside: %s gold, %s of it for the city tax (fee %s).', p_qty, r.name, p_price, total + tax, tax, fee)
    else format('You ask for %s × %s at %s gold each. Set aside: %s gold (fee %s).', p_qty, r.name, p_price, total, fee) end);
  perform public.ember_do(c.id, 'auction');
  return public.want_json(o, c.id) || jsonb_build_object('fee', fee);
end $$;

-- `kept` is all the gold of the buyer that lies with the order; `tax` says how much of it is for the city.
select pg_temp.patch('public.want_json(want_orders,uuid)', $a$'kept', case when o.buyer_id = cid then o.kept else 0 end,
$a$, $b$'kept', case when o.buyer_id = cid then o.kept else 0 end, 'tax', case when o.buyer_id = cid then o.tax_left else 0 end,   /* v0350 */
$b$);

select pg_temp.patch('public.want_sell(bigint,integer)', $a$secs int; pid bigint;
$a$, $b$secs int; pid bigint; part bigint := 0;
$b$);
select pg_temp.patch('public.want_sell(bigint,integer)', $a$  select * into o from public.want_orders where id = p_order for update;      -- the order first, then both heroes
$a$, $b$  perform 1 from public.settlements where zone = (select w.city from public.want_orders w where w.id = p_order and w.tax_left > 0) for key share;   /* v0350: the city that gets a tax stays until the sale is through */
  select * into o from public.want_orders where id = p_order for update;      -- the order first, then both heroes
$b$);
select pg_temp.patch('public.want_sell(bigint,integer)', $a$  update public.want_orders set filled = filled + n, kept = case when crown is null then kept - cost else 0 end, parcel = pid,
$a$, $b$  -- v0350: the city tax of these goods goes to the guild of the city. Where nobody takes it from this buyer (any more), it stays with the order.
  if o.tax_left > 0 then
    part := o.tax * (o.filled + n) / o.qty - o.tax * o.filled / o.qty;
    update public.settlements s set stash = s.stash + part where s.zone = o.city and s.type = 'city' and public.city_rate(s, o.buyer_id, 'auction_tax') > 0;
    if not found then part := 0; end if;
  end if;
  update public.want_orders set filled = filled + n, kept = case when crown is null then kept - cost - part else 0 end, tax_left = tax_left - part, parcel = pid,
$b$);
select pg_temp.patch('public.want_sell(bigint,integer)', $a$ are on their way to %s.', n, o.qty, r.name, (select name from public.zones where id = o.city)));
$a$, $b$ are on their way to %s.', n, o.qty, r.name, (select name from public.zones where id = o.city)));
      if o.kept > 0 and public.want_close(o.id, 'done') then   /* v0350 */
        perform public.write_log(o.buyer_id, 'trade', format('The city took less tax than you set aside for your order: %s gold is back in your purse.', o.kept));
      end if;
$b$);
-- Whoever takes the last gold out of an order that is filled does not call it off.
select pg_temp.patch('public.want_close(bigint,text)', $a$set status = p_status, kept = case when fits then 0 else kept end, closed_at$a$,
$b$set status = case when o.status = 'done' then 'done' else p_status end, kept = case when fits then 0 else kept end, tax_left = case when fits then 0 else tax_left end /* v0350 */, closed_at$b$);

-- ---- The job of the minute and the quartermasters ------------------------------------------------
-- When orders ran out, the job waited for a buyer who was busy, and all the other buyers of that minute waited with it. Now it takes the orders
-- of those who are free, and the others in the next minute.
create or replace function public.want_tick() returns void language plpgsql security definer set search_path to 'public' as $$
declare ids bigint[]; i bigint;
begin
  select array_agg(x.id) into ids from (select o.id from public.want_orders o where o.status = 'open' and o.expires_at <= now() order by o.id limit 200 for update skip locked) x;
  if ids is not null then
    with free as materialized (
      select c.id from public.characters c where c.id in (select o.buyer_id from public.want_orders o where o.id = any(ids)) order by c.id for no key update skip locked
    )
    select array_agg(o.id order by o.id) into ids from public.want_orders o where o.id = any(ids) and (o.buyer_id is null or o.buyer_id in (select f.id from free f));
    foreach i in array coalesce(ids, '{}') loop perform public.want_close(i, 'expired'); end loop;
  end if;
  if public.ct('want_crown_n') > 0 and not exists (select 1 from public.want_orders o where o.crown is not null and o.expires_at > now()) then
    perform public.want_crown_day();
  end if;
end $$;

-- A quartermaster paid 1.6 times what the Junk Dealer does also for what a trade post sells for less. Now he pays no more than the cheapest trade
-- post asks for the same amount at that moment, so it is worth gathering, and not worth carrying from one counter to the next.
-- What he asks for is chosen as before: what was offered least at the auction house in the last seven days, another thing in every kingdom.
create or replace function public.want_crown_day() returns integer language plpgsql security definer set search_path to 'public' as $$
declare d date := public.court_day(); till timestamptz := ((public.court_day() + 1)::timestamp at time zone public.clime_tz()); many int := least(999, public.ct('want_crown_qty'))::int; made int;
begin
  with offered as (
    select l.resource_id, sum(l.qty_start) n from public.resource_listings l where l.resource_id is not null and l.created_at > now() - interval '7 days' group by l.resource_id
  ), wares as materialized (
    select r.id, r.value, (r.tier - 1) / 5 band from public.resources r where r.kind in ('ore', 'wood', 'herb', 'hide', 'rag') and r.tier <= 15
  ), shops as materialized (
    select g.res, min((public.trade_quote(p.zone, g.res, many)).ask) ask from public.trade_posts p cross join lateral public.trade_goods(p.zone) g join wares w on w.id = g.res group by g.res
  ), raw as materialized (
    select w.id, w.band, coalesce(f.n, 0) n, greatest(1, least(floor(w.value * public.ct('want_crown_pay')), s.ask))::int pay
      from wares w left join offered f on f.resource_id = w.id left join shops s on s.res = w.id
  ), capitals as (
    select s.id side, z.id city, z.name from public.sides s join public.zones z on z.id = public.side_capital_zone(s.id)
     where not exists (select 1 from public.want_orders o where o.crown = s.id and o.expires_at > now())
  ), picked as (
    select c.*, w.id, w.pay, w.band, row_number() over (partition by c.side, w.band order by w.n, md5(c.side || d || w.id)) rn from capitals c cross join raw w
  )
  insert into public.want_orders (buyer_name, crown, resource_id, qty, unit_price, kept, city, scope, scope_ref, expires_at)
  select p.name, p.side, p.id, many, p.pay, 0, p.city, 'kingdom', p.side, till
    from picked p where p.rn = 1 and p.band < public.ct('want_crown_n') order by p.side, p.band;
  get diagnostics made = row_count;
  return made;
end $$;

-- ---- The post ------------------------------------------------------------------------------------
-- The inbox shows a hundred. Old parcels that were collected long ago stood among them, and one that still waited could be missing.
-- Now what can be collected comes into the hundred first.
select pg_temp.patch('public.mail_state()', $a$order by arrives_at desc limit 100) m)$a$, $b$order by (collected_at is null and post is not null) desc, arrives_at desc limit 100) m)$b$);

-- ---- Saved sets ----------------------------------------------------------------------------------
-- Putting on a set whose weapon was gone could leave the hero with a shield and no weapon. Now both hands stay as they were then.
create or replace function public.gear_armed(cid uuid) returns boolean language plpgsql stable security definer set search_path to 'public' as $$
begin
  return exists (select 1 from public.inventory i join public.item_templates t on t.id = i.item_id join public.weapon_types w on w.id = t.wtype
                  where i.character_id = cid and i.equip_slot in ('hand1', 'hand2') and w.offensive);
end $$;
select pg_temp.patch('public.gearset_wear(integer)', $a$hands boolean; was jsonb;
$a$, $b$hands boolean; was jsonb; armed boolean := public.gear_armed(c.id);
$b$);
select pg_temp.patch('public.gearset_wear(integer)', $a$  -- No room for what comes off: all of it is taken back.
$a$, $b$  -- v0350: a weapon of the set is missing and the last one had to make room: both hands are as they were.
  if armed and not hands and not public.gear_armed(c.id) then
    update public.inventory set equip_slot = null where character_id = c.id and equip_slot in ('hand1', 'hand2');
    update public.inventory i set equip_slot = e.key from jsonb_each(was -> 'gear') e
     where e.key in ('hand1', 'hand2') and i.id = (e.value ->> 'id')::bigint and i.character_id = c.id;
  end if;

  -- No room for what comes off: all of it is taken back.
$b$);
-- A piece in the hero's own lot at the auction house is still theirs, and the answer says where it is.
select pg_temp.patch('public.gearset_wear(integer)', $a$ where h.id = r.id and o.owner_id = c.id) then 'home'
$a$, $b$ where h.id = r.id and o.owner_id = c.id) then 'home'
      when exists (select 1 from public.auction_listings l where l.seller_id = c.id and l.status = 'open' and (l.item ->> 'id')::bigint = r.id) then 'auction'   /* v0350 */
$b$);

-- ---- Feats ---------------------------------------------------------------------------------------
-- "Different dishes cooked" counted a dish once for every quality it came out in. Now a dish counts once.
select pg_temp.patch('public.deed_counts(uuid)', $a$('dishes', (select count(*) from public.character_dishes x where x.character_id = cid and x.made > 0)),$a$,
$b$('dishes', (select count(distinct coalesce(d.base_id, d.id)) from public.character_dishes x join public.dishes d on d.id = x.dish_id where x.character_id = cid and x.made > 0)),   /* v0350 */$b$);
-- The walls of a home hold 3, 6 and 12 trophies, as its room grows. The steps of that feat are the same now: before, the last one took three homes.
update public.deed_defs set steps = '{3,6,12}' where id = 'trophies' and steps <> '{3,6,12}';

-- ---- Looking something up at the auction house ---------------------------------------------------
-- A page far beyond the last one is empty, and a search takes 400 names (every material there is fits in).
create or replace function public.name_marks(p_search text) returns text[] language sql immutable set search_path to 'public' as $$
  select array_agg('%' || x || '%') from (select trim(n) x from unnest(string_to_array(translate(left(p_search, 8000), '%_\\', ''), '|')) n where trim(n) <> '' limit 400) q
$$;
select pg_temp.patch('public.want_list(text,text,integer,text,integer,text)', $a$offset greatest(0, coalesce(p_page, 0)) * 30$a$, $b$offset greatest(0, coalesce(p_page, 0))::bigint * 30$b$);
select pg_temp.patch('public.auction_browse_resources(text,text,integer,text,integer)', $a$offset greatest(0, coalesce(p_page, 0)) * 30$a$, $b$offset greatest(0, coalesce(p_page, 0))::bigint * 30$b$);
select pg_temp.patch('public.auction_browse(text,text,text,integer,jsonb)', $a$offset greatest(0, p_page) * 30$a$, $b$offset greatest(0, coalesce(p_page, 0))::bigint * 30$b$);
-- Gear was found by its English name only. The page says now which language the player reads (`lang` among the filters), and a piece is found by the name
-- it has there too. The names are looked up here: hundreds of pieces fit one word, too many to send along as for materials.
select pg_temp.patch('public.auction_browse(text,text,text,integer,jsonb)', $a$rs text[];
$a$, $b$rs text[]; q text[] := (public.name_marks(p_search))[1:5];
$b$);
select pg_temp.patch('public.auction_browse(text,text,text,integer,jsonb)', $a$(p_search is null or p_search = '' or l.name ilike '%' || replace(replace(p_search, '%', ''), '_', '') || '%')$a$,
$b$(q is null or l.name ilike any (q)   /* v0350 */
            or (select tr.text from public.translations tr where tr.lang = f ->> 'lang' and tr.section = 'content' and tr.key = t.name) ilike any (q))$b$);

-- ---- Two numbers the pages ask for ---------------------------------------------------------------
-- settlement_state(): what the first day of one new soldier costs this guild (Quartermaster), as settlement_garrison() counts it.
select pg_temp.patch('public.settlement_state()', $a$'upkeep', public.soldier_upkeep(), 'soldier_power'$a$, $b$'upkeep', public.soldier_upkeep(),
    'hire', public.soldier_upkeep() * greatest(0, 1 - public.guild_fx(m.guild_id, 'u_garrison_cost')),   /* v0350 */
    'soldier_power'$b$);
-- auction_my_resources(): by kind of material, the part of the listing fee the hero's charters save (Haggler), as auction_list_resource_core() counts it.
select pg_temp.patch('public.auction_my_resources()', $a$'max', public.auction_max_material_listings(),
    'wants'$a$, $b$'max', public.auction_max_material_listings(),
    'haggle', (select coalesce(jsonb_object_agg(k.kind, h.v), '{}'::jsonb) from (select distinct kind from public.resources) k
      cross join lateral (select public.soft_up(public.charter_bonus(c.id, 'res_haggle', public.charter_res_prof(k.kind)), 0.6) v) h where h.v > 0),   /* v0350 */
    'wants'$b$);

-- ---- Spell power and quality ---------------------------------------------------------------------
-- A hero has the spell power of a piece times its quality, but the list of a piece's lines had it without. "Better than what I wear" of the
-- dismantle rules measures now by what the hero really gets.
select pg_temp.patch('public.item_lines(inventory,item_templates)', $a$('spell_power', t.spell_power), ('spikes', t.spikes * q)$a$, $b$('spell_power', t.spell_power * q), ('spikes', t.spikes * q)$b$);

-- ================================================================================================
-- Part 3
-- ================================================================================================

-- ---- A Group Auto-Battle whose leader goes for good ----------------------------------------------
-- A run belongs to its leader. When his account was deleted while hours of the group were still open, the run went with him, and the others stood in a run
-- that was no longer there. Now it is handed on: to somebody who has not asked to go himself, else to the last who asked. The one who has left Thornvale
-- counts up to that moment, the others get everything up to it, and from then on it is their run: each of them can leave, the new leader can stop it for all.
create or replace function public.party_auto_hand_on(p_hero uuid) returns void
 language plpgsql security definer set search_path to 'public' as $$
declare r public.party_autos; heir uuid;
begin
  for r in select * from public.party_autos where leader_id = p_hero and status = 'active' order by id for update loop
    select c.id into heir from public.characters c left join public.party_members m on m.character_id = c.id and m.party_id = r.party_id
     where c.group_auto = r.id and c.id <> p_hero
     order by (select max(x.o) from jsonb_array_elements(r.asks) with ordinality x(e, o) where x.e ->> 'who' = c.id::text) desc nulls first,
              coalesce(c.banned_until > now(), false), m.joined_at, c.id limit 1;
    if heir is not null then update public.party_autos set leader_id = heir where id = r.id; end if;
  end loop;
end $$;

-- How many a run counts: the heroes in it, and those who have left Thornvale while hours with them are still open.
create or replace function public.party_auto_heads(rid bigint) returns integer
 language plpgsql stable security definer set search_path to 'public' as $$
begin
  return (select count(*) from public.characters where group_auto = rid)
       + (select count(*) from public.party_autos r cross join lateral jsonb_array_elements(r.asks) x(e)
           where r.id = rid and not exists (select 1 from public.characters c where c.id = (x.e ->> 'who')::uuid));
end $$;
select pg_temp.patch('public.party_auto_parted(bigint, uuid)', 'if (select count(*) from public.characters where group_auto = rid) < 2 then', 'if public.party_auto_heads(rid) < 2 then');
select pg_temp.patch('public.party_auto_run(bigint, boolean, boolean)', 'if (select count(*) from public.characters where group_auto = rid) < 2 then', 'if public.party_auto_heads(rid) < 2 then');
-- The last one of a group gets the open hours from what is known. He is not sent into a fight that was meant for two.
select pg_temp.patch('public.party_auto_run(bigint, boolean, boolean)',
  $a$    exit when big or (i > 1 and not p_wait and clock_timestamp() - t0 > make_interval(secs => most));
$a$, $b$    exit when big or (i > 1 and not p_wait and clock_timestamp() - t0 > make_interval(secs => most));
    if cardinality(ids) < 2 then perform public.party_auto_end(rid, 'alone'); exit; end if;
$b$);
select pg_temp.patch('public.party_auto_ff(public.party_autos, timestamptz, timestamptz, boolean)', 'if win < 2 * mean then return null; end if;', 'if win < 2 * mean and nh > 1 then return null; end if;');

-- Whoever asks to go is at the game at that moment. It counts as a visit for the others, also when he is gone right after it.
create or replace function public.party_auto_seen(r public.party_autos) returns timestamp with time zone
 language plpgsql stable security definer set search_path to 'public' as $$
begin
  return greatest(coalesce((select max(c.seen_at) from public.characters c where c.group_auto = r.id
                               and not exists (select 1 from public.lab_bots b where b.character_id = c.id and b.live is not null)), r.started_at),
                  (select max((x ->> 'at')::timestamptz) from jsonb_array_elements(r.asks) x));
end $$;

-- Every way out leads through it. Whoever deletes his account:
select pg_temp.patch('public.hero_leaves(uuid)',
  $a$  perform 1 from public.parties where id = pid for update;
$a$, $b$  perform 1 from public.parties where id = pid for update;
  perform public.party_auto_hand_on(p_hero);   -- before the hero is locked: party, run, heroes
$b$);
-- whoever is called to a siege, while the others go on:
select pg_temp.patch('public.party_auto_release(uuid, bigint, text)',
  $a$  if not found then return; end if;
$a$, $b$  if not found then return; end if;
  perform public.party_auto_hand_on(cid);
$b$);
-- and a hero who is taken out by any other hand (an administrator, a test hero).
create or replace function public.party_auto_on_death() returns trigger
 language plpgsql security definer set search_path to 'public' as $$
begin
  perform public.party_auto_hand_on(old.id);
  update public.party_autos set look_at = null, asks = asks || jsonb_build_array(jsonb_build_object('who', old.id, 'at', now()))
   where id = old.group_auto and status = 'active' and not exists (select 1 from jsonb_array_elements(asks) x where x ->> 'who' = old.id::text);
  return old;
end $$;
create or replace trigger party_auto_on_death before delete on public.characters for each row execute function public.party_auto_on_death();
-- A run that is over remembers nobody who asked to go: a hero who has left Thornvale is named nowhere.
select pg_temp.patch('public.party_auto_end(bigint, text)', 'end_reason = why
   where', 'end_reason = why, asks = ''[]''
   where');
-- Whoever stands in a run that is no longer there is free again.
do $$ begin
  perform public.party_auto_release(c.id, c.group_auto, 'stopped') from public.characters c
    where c.group_auto is not null and not exists (select 1 from public.party_autos r where r.id = c.group_auto and r.status = 'active');
end $$;

-- A hero who has left the party while hours were open is still in the run until they are in the books. His page shows it to him, with the button to leave.
select pg_temp.patch('public.party_state(bigint, integer, text)', 'apid := coalesce(pid, (select r.party_id', 'apid := coalesce((select r.party_id from public.party_autos r where r.id = c.group_auto), pid, (select r.party_id');
select pg_temp.patch('public.party_auto_state()', 'pid := coalesce(public.party_of(c.id),', 'pid := coalesce((select r.party_id from public.party_autos r where r.id = c.group_auto), public.party_of(c.id),');
revoke all on function public.party_auto_hand_on(uuid), public.party_auto_heads(bigint), public.party_auto_on_death() from public, anon, authenticated;

-- ---- Blessings that strike ------------------------------------------------------------------------
-- A blessing of attack or critical hits struck from any distance. It strikes what the weapon of its hero reaches; from further away it only blesses.
-- (In a group's fight and in a siege nobody stands far away.) What hangs on the blow stays away with it: what a Sigil or a passive adds to it, a stun, a burn.
create or replace function public.skill_no_blow(s public.skills) returns public.skills
 language plpgsql stable security definer set search_path to 'public' as $$
begin
  s.mult := 0; s.exec_below := 0; s.exec_mult := 0; s.drain_pct := 0; s.stun := false; s.fx := s.fx - 'opens';
  if s.summon is null then s.dot_pct := 0; s.dot_turns := 0; end if;
  -- Two of them weaken the foe by themselves; that is heard from everywhere.
  if not exists (select 1 from public.skills k where k.id = s.id and k.weak_turns > 0) then s.weak_pct := 0; s.weak_turns := 0; end if;
  return s;
end $$;
revoke all on function public.skill_no_blow(public.skills) from public, anon, authenticated;
select pg_temp.patch('public.battle_use_skill(public.battles, public.skills)',
  $a$begin
  if sk.fx ? 'flag'$a$, $b$begin
  if sk.kind = 'support' and sk.mult > 0 and b.group_id is null and not public.skill_in_reach(b, 'physical') then sk := public.skill_no_blow(sk); end if;
  if sk.fx ? 'flag'$b$);
select pg_temp.patch('public.pvp_use_skill(public.pvp_fights, integer, integer, public.skills)',
  $a$begin
  if sk.fx ? 'flag'$a$, $b$begin
  if sk.kind = 'support' and sk.mult > 0 and not public.pvp_skill_reach(p, p.state -> 'f' -> ai, 'physical') then sk := public.skill_no_blow(sk); end if;
  if sk.fx ? 'flag'$b$);

-- Against a king a blessing raises the hero's own strike, as it did before it struck by itself.
select pg_temp.patch('public.attack_boss(text)', $a$    if m > 0 then
      nhits := greatest(1, sk.hits);$a$, $b$    if m > 0 and sk.kind <> 'support' then
      nhits := greatest(1, sk.hits);$b$);

-- Ten of them give mana, too, and can be cast outside a fight again. There is nobody to strike there.
select pg_temp.patch('public.field_cast(text)', 'if sk.mult > 0 or (sk.heal_pct <= 0', 'if (sk.mult > 0 and sk.kind <> ''support'') or (sk.heal_pct <= 0');

-- For whoever watches a hero (a rival Mimic, a Tactician's own plan) a blessing is still a blessing: a rally, not a blow, and a step of the plan that shields.
create or replace function public.skill_move(s public.skills) returns text
 language plpgsql immutable set search_path to 'public' as $$
declare blow boolean := s.mult > 0 and s.kind <> 'support';
begin
  return coalesce(s.fx ->> 'echo', case
    when s.guard then 'guard' when s.stun then 'daze' when s.drain_pct > 0 then 'drain'
    when s.dot_turns > 0 and s.summon is null then case s.dmg_type when 'fire' then 'burn' when 'poison' then 'poison' else 'bleed' end
    when s.exec_below > 0 then 'heavy' when s.weak_turns > 0 then 'enfeeble' when blow and s.hits > 1 then 'flurry'
    when blow and s.mult >= 2.2 then 'heavy' when blow then 'pierce'
    when s.heal_pct > 0 then 'mend' when s.shield_pct > 0 then 'barrier' when s.buff_k is not null then 'rally' when s.mana_pct > 0 then 'mana_burn' end);
end $$;
select pg_temp.patch('public.plan_judge(jsonb, text, public.skills, integer)', $a$(l = 's' and sk.mult > 0)$a$, $b$(l = 's' and sk.mult > 0 and sk.kind <> 'support')$b$);
select pg_temp.patch('public.pvp_use_skill_v0350(public.pvp_fights, integer, integer, public.skills)', $a$'a', case when sk.mult > 0 and not borrowed$a$, $b$'a', case when sk.mult > 0 and sk.kind <> 'support' and not borrowed$b$);

-- The other places that ask whether a skill is a blow of its own. The Sage's harmony counts a blessing for its shield as for its mana:
select pg_temp.patch('public.battle_use_skill_v0188(public.battles, public.skills)', 'sup := sk.mult = 0 and (', 'sup := (sk.mult = 0 or sk.kind = ''support'') and (');
-- the Shepherd's Atonement counts it when an oath gives it a shield:
select pg_temp.patch('public.battle_use_skill_v0188(public.battles, public.skills)', $a$k = 'grace' and sk.mult = 0 and ($a$, $b$k = 'grace' and (sk.mult = 0 or sk.kind = 'support') and ($b$);
select pg_temp.patch('public.pvp_use_skill_v0344(public.pvp_fights, integer, integer, public.skills)', $a$cm ->> 'k' = 'grace' and sk.mult = 0 and ($a$, $b$cm ->> 'k' = 'grace' and (sk.mult = 0 or sk.kind = 'support') and ($b$);
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', $a$cm ->> 'k' = 'grace' and sk.mult = 0 and ($a$, $b$cm ->> 'k' = 'grace' and (sk.mult = 0 or sk.kind = 'support') and ($b$);
-- the tide adds nothing to its strike, so it does not count on it either:
select pg_temp.patch('public.tide_gain(jsonb, public.skills)', 'or sk.mult <= 0 then return 1; end if;', 'or sk.mult <= 0 or sk.kind = ''support'' then return 1; end if;');
-- and on Auto-Battle a blessing is given while the foe defends, bottles are filled when they are empty, Certainty is gathered with it while there is little,
-- and what waits for a blow (a row of cards, the Echo's Hunger, a perfect copy) waits for a real one. After a lost toss the Fatebinder takes a blessing again.
select pg_temp.patch('public.battle_auto_pick(public.battles, jsonb)', 'bool_or(x.mult > 0 and x.dot_turns = 0', 'bool_or(x.mult > 0 and x.kind <> ''support'' and x.dot_turns = 0');
select pg_temp.patch('public.mach_wise(public.battles, public.skills)', $a$s.fx ? 'brew' and s.mult = 0 then$a$, $b$s.fx ? 'brew' and (s.mult = 0 or s.kind = 'support') then$b$);
select pg_temp.patch('public.omen_instinct(public.battles, text)', $a$(public.b_cm(b) -> 'hd')) and x.mult = 0 and x.mana$a$, $b$(public.b_cm(b) -> 'hd')) and (x.mult = 0 or x.kind = 'support') and x.mana$b$);
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', $a$length(cm ->> 'rw') = 2 and sk.mult > 0 and public.row_pay$a$, $b$length(cm ->> 'rw') = 2 and sk.mult > 0 and sk.kind <> 'support' and public.row_pay$b$);   -- in two lines: three alike, three different
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', $a$sk.fx ? 'sure' and sk.mult = 0 and$a$, $b$sk.fx ? 'sure' and (sk.mult = 0 or sk.kind = 'support') and$b$);
select pg_temp.patch('public.cm_priority(jsonb, public.skills)', $a$sk.fx ? 'echo' and sk.mult > 0 and$a$, $b$sk.fx ? 'echo' and sk.mult > 0 and sk.kind <> 'support' and$b$);   -- in two lines: Likeness, Hunger
select pg_temp.patch('public.cm_ai_pri(jsonb, public.skills)', $a$then -500 when s.mult = 0 then 0 else$a$, $b$then -500 when s.mult = 0 or s.kind = 'support' then 0 else$b$);

-- ---- Companies of a siege -------------------------------------------------------------------------
-- Three effects of a class reckoned with the scale of a duel against a company as well: the hand that is turned back, wet gunpowder, the fire of a reaction.
-- They take the scale of their target now, like every other blow.
select pg_temp.patch('public.hour_back_p(public.pvp_fights, integer, integer, integer)', $a$public.pvp_dmg_scale(public.pvp_fn(f, 'level'))$a$, $b$public.pvp_scale_vs(f, case when ti is not null then p.state -> 'f' -> ti end)$b$);
select pg_temp.patch('public.beach_take_p(public.pvp_fights, integer, integer, text)', $a$public.pvp_dmg_scale(public.pvp_fn(f, 'level'))$a$, $b$public.pvp_scale_vs(f, t)$b$);
select pg_temp.patch('public.cm_apply_p(public.pvp_fights, integer, integer, jsonb)', $a$public.pvp_dmg_scale(public.pvp_fn(a, 'level'))$a$, $b$public.pvp_scale_vs(a, t)$b$);

analyze public.ladder_places;
-- ---- Ukrainian (written by npm run l10n -- 0350) ----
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

-- Interface, patch notes and journal lines (290)
with t(k, uk, src) as (values
  ('Gathering at {0}', 'Збір: {0}', 'Gathering at {0}'),
  ('Auto-gathering at {0}', 'Автозбір: {0}', 'Auto-gathering at {0}'),
  ('{0}: ready', '{0}: напоготові', '{0}: ready'),
  ('{0}: used', '{0}: використано', '{0}: used'),
  ('Only the last 12 hours of your time away count.', 'Зараховуються лише останні 12 годин твоєї відсутності.', 'Only the last 12 hours of your time away count.'),
  ('Auto-dismantled {0} ({1}): {2}.', 'Автоматично розібрано: {0} ({1}). Здобуто: {2}.', 'Auto-dismantled {0} ({1}): {2}.'),
  ('other member|other members', 'іншого учасника|інших учасників|інших учасників|іншого учасника', 'other member|other members'),
  (' {0}', ' ({0})', ' {0}'),
  ('You use {0}.', 'Ти застосовуєш: {0}.', 'You use {0}.'),
  ('You were gone for {0}.', 'Тебе не було {0}.', 'You were gone for {0}.'),
  ('it is {0}% weaker for {1} turns', 'воно слабшає на {0}%, ходів: {1}', 'it is {0}% weaker for {1} turns'),
  ('You let the steam out: {0} Pressure in one blow.', 'Ти випускаєш пару: {0} Тиску одним ударом.', 'You let the steam out: {0} Pressure in one blow.'),
  ('You covered yourself.', 'Це був захист.', 'You covered yourself.'),
  ('You did the same thing twice.', 'Двічі те саме.', 'You did the same thing twice.'),
  ('You fell back.', 'Це був відступ.', 'You fell back.'),
  ('You have lost too much blood.', 'Втрачено забагато крові.', 'You have lost too much blood.'),
  ('You healed.', 'Це було зцілення.', 'You healed.'),
  ('You raised a shield.', 'Піднято щит.', 'You raised a shield.'),
  ('You reached for your belt.', 'Рука потяглася до пояса.', 'You reached for your belt.'),
  ('You waited.', 'Хід минув у чеканні.', 'You waited.'),
  ('You defeated {0} (lv {1}) in {2} turns. +{3} XP, +{4} gold.', 'Перемога: {0} (рів. {1}), ходів: {2}. +{3} досвіду, +{4} золота.', 'You defeated {0} (lv {1}) in {2} turns. +{3} XP, +{4} gold.'),
  ('You defeated a {0} (lv {1}) in {2} turns. +{3} XP, +{4} gold.', 'Перемога: {0} (рів. {1}), ходів: {2}. +{3} досвіду, +{4} золота.', 'You defeated a {0} (lv {1}) in {2} turns. +{3} XP, +{4} gold.'),
  ('Your party defeated {0} (lv {1}) in {2} turns. +{3} XP, +{4} gold.', 'Перемога твого загону: {0} (рів. {1}), ходів: {2}. +{3} досвіду, +{4} золота.', 'Your party defeated {0} (lv {1}) in {2} turns. +{3} XP, +{4} gold.'),
  ('Your party defeated a {0} (lv {1}) in {2} turns. +{3} XP, +{4} gold.', 'Перемога твого загону: {0} (рів. {1}), ходів: {2}. +{3} досвіду, +{4} золота.', 'Your party defeated a {0} (lv {1}) in {2} turns. +{3} XP, +{4} gold.'),
  ('You gather {0} {1} from {2}.', 'Ти збираєш {0} {1}: {2}.', 'You gather {0} {1} from {2}.'),
  ('Your arcane bolt strikes', 'Твій таємний заряд б''є', 'Your arcane bolt strikes'),
  ('Your oath goes with the blow: {0} Weight.', 'Твоя клятва летить разом з ударом: {0} Ваги.', 'Your oath goes with the blow: {0} Weight.'),
  ('Your soldiers run past you and hit', 'Твої солдати пробігають повз тебе і б''ють', 'Your soldiers run past you and hit'),
  ('Your Zeal bursts: Purge hits', 'Твій Запал вибухає: Очищення б''є', 'Your Zeal bursts: Purge hits'),
  ('You charge with the banner and hit', 'Ти йдеш в атаку зі стягом і б''єш', 'You charge with the banner and hit'),
  ('You pay it back and hit', 'Ти відплачуєш і б''єш', 'You pay it back and hit'),
  ('You tear yourself loose', 'Ти вириваєшся з тіла', 'You tear yourself loose'),
  ('You answer', 'Ти відповідаєш', 'You answer'),
  ('You drink a', 'Ти випиваєш', 'You drink a'),
  ('answers for you:', 'відповідає за тебе:', 'answers for you:'),
  ('Riposte: you answer the blow and hit', 'Рипост: ти відповідаєш на удар і б''єш', 'Riposte: you answer the blow and hit'),
  ('The blow staggers you, but you keep your feet: Momentum {0}.', 'Удар хитає тебе, але ти стоїш на ногах: Розгін {0}.', 'The blow staggers you, but you keep your feet: Momentum {0}.'),
  ('One of your candles goes out, and its light goes into the blow.', 'Одна з твоїх свічок гасне, і її світло йде в удар.', 'One of your candles goes out, and its light goes into the blow.'),
  ('A drop was enough: your vials stay full.', 'Вистачило краплі: твої склянки лишаються повними.', 'A drop was enough: your vials stay full.'),
  ('There is not enough left in your vials for {0}', 'У твоїх склянках замало, щоб зробити: {0}', 'There is not enough left in your vials for {0}'),
  ('A new hide for your collection: {0}.', 'Нова шкура до твоєї колекції: {0}.', 'A new hide for your collection: {0}.'),
  ('A new page in your recipe book: {0}.', 'Нова сторінка у твоїй книзі рецептів: {0}.', 'A new page in your recipe book: {0}.'),
  ('New in your Echo book: {0}. Wear it on the Skills page.', 'Нове у твоїй Книзі відлунь: {0}. Одягни його на сторінці «Уміння».', 'New in your Echo book: {0}. Wear it on the Skills page.'),
  ('New in your Echo book: {0}. You wear it already.', 'Нове у твоїй Книзі відлунь: {0}. Воно вже на тобі.', 'New in your Echo book: {0}. You wear it already.'),
  ('Something in your {0} offers you a deal: {1}. {2} Keep it on, or lift it at the Smith.', 'Щось у предметі «{0}» пропонує тобі угоду: «{1}». {2} Носи далі або зніми її в Центрі посилення.', 'Something in your {0} offers you a deal: {1}. {2} Keep it on, or lift it at the Smith.'),
  ('You and {0} part ways.', 'Ваші з {0} дороги розходяться.', 'You and {0} part ways.'),
  ('{0} rise to fight for {1} for {2} turns', 'На боці {1} тепер {0}, ходів: {2}', '{0} rise to fight for {1} for {2} turns'),
  ('{0} challenges you to a fight for {1} gold each! Answer under "Heroes here" within 3 minutes.', '{0} викликає тебе на бій зі ставкою {1} золота з кожного! Відповідай у розділі «Герої поруч» протягом 3 хвилин.', '{0} challenges you to a fight for {1} gold each! Answer under "Heroes here" within 3 minutes.'),
  ('{0} challenges you to a fight! {1} and you stake {2} gold each, the others fight for honour. Answer under "Heroes here" within 3 minutes.', '{0} викликає тебе на бій! {1} і ти ставите по {2} золота, решта б’ється заради честі. Відповідай у розділі «Герої поруч» протягом 3 хвилин.', '{0} challenges you to a fight! {1} and you stake {2} gold each, the others fight for honour. Answer under "Heroes here" within 3 minutes.'),
  ('{0} challenges you to a fight! Answer under "Heroes here" within 3 minutes.', '{0} викликає тебе на бій! Відповідай у розділі «Герої поруч» протягом 3 хвилин.', '{0} challenges you to a fight! Answer under "Heroes here" within 3 minutes.'),
  ('{0} challenges your party to a fight! {1} and you stake {2} gold each, the others fight for honour. Answer under "Heroes here" within 3 minutes.', '{0} викликає твій загін на бій! {1} і ти ставите по {2} золота, решта б’ється заради честі. Відповідай у розділі «Герої поруч» протягом 3 хвилин.', '{0} challenges your party to a fight! {1} and you stake {2} gold each, the others fight for honour. Answer under "Heroes here" within 3 minutes.'),
  ('{0} challenges your party to a fight! Answer under "Heroes here" within 3 minutes.', '{0} викликає твій загін на бій! Відповідай у розділі «Герої поруч» протягом 3 хвилин.', '{0} challenges your party to a fight! Answer under "Heroes here" within 3 minutes.'),
  ('{0} falls on your caravan to rob it!', '{0} нападає на твій караван, щоб пограбувати!', '{0} falls on your caravan to rob it!'),
  ('{0} gets away from you.', 'Від тебе тікає {0}.', '{0} gets away from you.'),
  ('{0} is beaten ({1} turns). {2} pieces of her cargo are in your hold now.', '{0} переможено (ходів: {1}). У твоєму трюмі тепер ще {2} од. його вантажу.', '{0} is beaten ({1} turns). {2} pieces of her cargo are in your hold now.'),
  ('{0} is far below you. There is nothing to win here, and a bounty of {1} gold is on your head.', '{0} набагато нижче за тебе рівнем. Здобичі тут немає, а за твою голову призначено винагороду {1} золота.', '{0} is far below you. There is nothing to win here, and a bounty of {1} gold is on your head.'),
  ('Robbers! {0}, the ship of {1}, comes straight at {2} at {3}.', 'Розбійники! {0}, корабель капітана {1}, пливе просто на тебе. Твій корабель: {2}, місце: {3}.', 'Robbers! {0}, the ship of {1}, comes straight at {2} at {3}.'),
  ('Robbery in home waters is a crime: you are Wanted, a bounty of {0} gold is on your head, and no city will let you in.', 'Розбій у домашніх водах злочин: тебе розшукують, за твою голову призначено винагороду {0} золота, і жодне місто тебе не впустить.', 'Robbery in home waters is a crime: you are Wanted, a bounty of {0} gold is on your head, and no city will let you in.'),
  ('The bounty of {0} gold on {1} is yours.', 'Винагорода {0} золота за голову героя {1} твоя.', 'The bounty of {0} gold on {1} is yours.'),
  ('You fall on {0}''s caravan.', 'Ти нападаєш на караван {0}.', 'You fall on {0}''s caravan.'),
  ('You fall on {0}''s caravan. Robbery in the kingdom lands is a crime: you are Wanted, a bounty of {1} gold is on your head, and no city will let you in.', 'Ти нападаєш на караван {0}. Розбій у землях королівств злочин: тебе розшукують, за твою голову призначено винагороду {1} золота, і жодне місто тебе не впустить.', 'You fall on {0}''s caravan. Robbery in the kingdom lands is a crime: you are Wanted, a bounty of {1} gold is on your head, and no city will let you in.'),
  ('You get away from {0}.', 'Ти втікаєш, противник: {0}.', 'You get away from {0}.'),
  ('You parted ways with {0}.', 'Ваші дороги розходяться: {0}.', 'You parted ways with {0}.'),
  ('You plundered {0} and carried off {1} gold and {2} goods.', 'Здобич з місця {0}: {1} золота та {2} товарів.', 'You plundered {0} and carried off {1} gold and {2} goods.'),
  ('You plundered {0} and carried off {1} gold.', 'Здобич з місця {0}: {1} золота.', 'You plundered {0} and carried off {1} gold.'),
  ('{0} deals {1}', '{0} шкода: {1}', '{0} deals {1}'),
  ('You left the group', 'Вихід із групи', 'You left the group'),
  ('While you were away', 'Поки тебе не було', 'While you were away'),
  ('Your loan is overdue: you owe {0} gold.', 'Твою позику прострочено, борг: {0} золота.', 'Your loan is overdue: you owe {0} gold.'),
  ('Your guild attacks {0}: {1}', 'Твоя гільдія нападає, земля «{0}»: {1}', 'Your guild attacks {0}: {1}'),
  ('Your guild''s land {0} will be attacked: {1}', 'На землю твоєї гільдії «{0}» нападуть: {1}', 'Your guild''s land {0} will be attacked: {1}'),
  ('Your guild', 'Твоя гільдія', 'Your guild'),
  ('Every turn adds 1 Pressure, and so does every skill. Each point makes your machines 8% stronger and your mixtures 5%.', 'Кожен хід додає 1 Тиску, і кожне вміння теж. Кожна одиниця робить твої машини на 8% сильнішими, а суміші на 5%.', 'Every turn adds 1 Pressure, and so does every skill. Each point makes your machines 8% stronger and your mixtures 5%.'),
  ('When it reaches the top, the boiler bursts at the start of your turn: a hard blow to the foe, 18% of your own max HP, and dents in every machine. Defending lets 2 out. The valve lets out everything in one blow.', 'Коли стрілка доходить до краю, котел вибухає на початку твого ходу: важкий удар по ворогові, 18% твоїх макс. ОЗ і вм''ятини в кожній машині. Захист випускає 2. Клапан випускає все одним ударом.', 'When it reaches the top, the boiler bursts at the start of your turn: a hard blow to the foe, 18% of your own max HP, and dents in every machine. Defending lets 2 out. The valve lets out everything in one blow.'),
  ('Your reagents', 'Твої реагенти', 'Your reagents'),
  ('Tap two reagents, or the same one twice.', 'Торкнися двох реагентів або одного двічі.', 'Tap two reagents, or the same one twice.'),
  ('Recipes you know', 'Відомі тобі рецепти', 'Recipes you know'),
  ('It bursts when your next turn begins. Let the steam out, or defend.', 'Він вибухне, щойно почнеться твій наступний хід. Випусти пару або захищайся.', 'It bursts when your next turn begins. Let the steam out, or defend.'),
  ('Never mixed before', 'Такої суміші ще не було', 'Never mixed before'),
  ('Nobody has spoken in this place lately. Only heroes who stand here hear what you say.', 'Останнім часом тут ніхто нічого не казав. Тебе чують лише герої, які стоять у цьому місці.', 'Nobody has spoken in this place lately. Only heroes who stand here hear what you say.'),
  ('Say to those in this place…', 'Скажи тим, хто в цьому місці…', 'Say to those in this place…'),
  ('You gain 1 Command every turn, 5 at most, and start a fight with 2. An order costs Command and no turn, and you can give one order a turn.', 'Щоходу ти отримуєш 1 Авторитету, щонайбільше 5, а бій починаєш з 2. Наказ коштує Авторитету, але не забирає ходу. За хід можна віддати один наказ.', 'You gain 1 Command every turn, 5 at most, and start a fight with 2. An order costs Command and no turn, and you can give one order a turn.'),
  ('somebody acts once more: you for 3, your companion or a hero of your party for 2. By your own banner everybody hears it, for 4.', 'хтось діє ще раз: ти за 3, твій супутник або герой твого загону за 2. Біля твого стяга наказ чують усі, за 4.', 'somebody acts once more: you for 3, your companion or a hero of your party for 2. By your own banner everybody hears it, for 4.'),
  ('(level 4) guards you this turn and gives a shield.', '(рівень 4) захищає тебе цього ходу й дає щит.', '(level 4) guards you this turn and gives a shield.'),
  ('(level 8) turns every hand to one foe, for this turn and the next two: each new hand that strikes it, yours, a companion''s or a friend''s, makes all blows on it stronger, 5 hands at most.', '(рівень 8) спрямовує всі руки на одного ворога, на цей хід і два наступні: кожна нова рука, що по ньому влучає, твоя, супутника чи друга, робить усі удари по ньому сильнішими, щонайбільше 5 рук.', '(level 8) turns every hand to one foe, for this turn and the next two: each new hand that strikes it, yours, a companion''s or a friend''s, makes all blows on it stronger, 5 hands at most.'),
  ('Your side fights better by it, and better with every turn it stands: +4% damage and −3% damage taken for each, 5 turns at most.', 'Біля нього твої б''ються краще, і то що довше він стоїть: +4% шкоди й −3% отриманої шкоди за кожен хід, щонайбільше за 5.', 'Your side fights better by it, and better with every turn it stands: +4% damage and −3% damage taken for each, 5 turns at most.'),
  ('It stands where you stand. It falls when you fall back, and when an announced blow wounds you and you have not guarded. It does not fall when a foe of a pack dies.', 'Він стоїть там, де стоїш ти. Падає, коли ти відступаєш і коли оголошений удар ранить тебе без захисту. Коли гине один із зграї, стяг лишається.', 'It stands where you stand. It falls when you fall back, and when an announced blow wounds you and you have not guarded. It does not fall when a foe of a pack dies.'),
  ('pulls it out and runs with it: the longer it stood, the harder the blow. You can plant another 3 turns later.', 'ти висмикуєш стяг і біжиш з ним: що довше він простояв, то сильніший удар. Новий можна поставити за 3 ходи.', 'pulls it out and runs with it: the longer it stood, the harder the blow. You can plant another 3 turns later.'),
  ('Three steps, one for each turn: Attack, a skill, or Defend. The first thing you do in a turn is the step. Items, Skip and Fall back do not count, and the plan waits.', 'Три кроки, по одному на хід: атака, вміння або захист. Крок: це перше, що ти робиш за хід. Предмети, пропуск і відступ не рахуються, план чекає.', 'Three steps, one for each turn: Attack, a skill, or Defend. The first thing you do in a turn is the step. Items, Skip and Fall back do not count, and the plan waits.'),
  ('A step that comes true hits 20% harder, or gives a shield of 6% of your max HP. When all three have come true, the last one decides how it ends: a blow, mana and quicker skills, or a wall. Two or three different steps are worth far more than the same one three times.', 'Крок, що справдився, б''є на 20% дужче або дає щит у 6% твоїх макс. ОЗ. Коли справдилися всі три, останній вирішує, чим усе скінчиться: ударом, маною та швидшими вміннями чи стіною. Два або три різні кроки варті значно більше, ніж той самий тричі.', 'A step that comes true hits 20% harder, or gives a shield of 6% of your max HP. When all three have come true, the last one decides how it ends: a blow, mana and quicker skills, or a wall. Two or three different steps are worth far more than the same one three times.'),
  ('Do something else, and the plan is torn up. It costs nothing but the plan. A Defend that was planned for the turn of an announced blow is the best step there is: the blow is weaker still, the foe loses its footing, and you gain 2 Command.', 'Зробиш щось інше, і план порвано. Це коштує лише самого плану. Найкращий крок: захист, запланований на хід оголошеного удару. Удар ще слабший, ворог отримує стан «Втрата рівноваги», а ти 2 Авторитету.', 'Do something else, and the plan is torn up. It costs nothing but the plan. A Defend that was planned for the turn of an announced blow is the best step there is: the blow is weaker still, the foe loses its footing, and you gain 2 Command.'),
  ('you act once more', 'ти дієш ще раз', 'you act once more'),
  ('no banner of yours', 'твого стяга немає', 'no banner of yours'),
  ('Now Defend. You saw it coming: {0}% of the blow is gone, and you gain 2 Command.', 'Зараз захист. Удар передбачено: він слабший на {0}%, і ти отримаєш 2 Авторитету.', 'Now Defend. You saw it coming: {0}% of the blow is gone, and you gain 2 Command.'),
  ('Plant one, and stay where you are.', 'Постав його й тримайся місця.', 'Plant one, and stay where you are.'),
  ('Guard yourself: the blow that is coming would take it down.', 'Захистися: удар, що насувається, звалить стяг.', 'Guard yourself: the blow that is coming would take it down.'),
  ('Your plan', 'Твій план', 'Your plan'),
  ('Write a plan', 'Напиши план', 'Write a plan'),
  ('Tap a step to change it.', 'Натисни на крок, щоб змінити його.', 'Tap a step to change it.'),
  ('Nobody you know of does this.', 'Ніхто з відомих тобі так не робить.', 'Nobody you know of does this.'),
  ('Live through a', 'Переживи', 'Live through a'),
  ('of a foe, win the fight, and the move is yours. Echoes have', 'ворога, виграй бій, і прийом твій. Відлуння мають', 'of a foe, win the fight, and the move is yours. Echoes have'),
  ('the fight screen shows what the foe is about to do. Use the Echo of that same move in that turn: it hits 50% harder, the foe loses its move and its strike, and its Poise cracks twice.', 'екран бою показує, що ворог збирається зробити. Скористайся Відлунням того самого прийому в той самий хід: воно б''є на 50% сильніше, ворог втрачає і прийом, і удар, а його стійка тріскає двічі.', 'the fight screen shows what the foe is about to do. Use the Echo of that same move in that turn: it hits 50% harder, the foe loses its move and its strike, and its Poise cracks twice.'),
  ('Only a Ravener wears hides. Yours are kept: every hide you win stays in the book, whatever path you take.', 'Шкури носить лише Пожирач. Твої нікуди не зникнуть: кожна здобута шкура лишається в книзі, хоч би який шлях ти обереш.', 'Only a Ravener wears hides. Yours are kept: every hide you win stays in the book, whatever path you take.'),
  ('Every dungeon has one. Beat its last guardian, and its move is yours.', 'У кожному підземеллі є одне. Здолай його останнього вартового, і прийом твій.', 'Every dungeon has one. Beat its last guardian, and its move is yours.'),
  ('empty: pick a move below', 'порожньо: обери прийом нижче', 'empty: pick a move below'),
  ('⇄ you change places after it', '⇄ після цього ти міняєшся місцями', '⇄ you change places after it'),
  ('it takes both of you', 'потрібні обидві душі', 'it takes both of you'),
  ('tap: help yourself again', 'торкнися: знову допомагати собі', 'tap: help yourself again'),
  ('tap: your heals and shields go here', 'торкнися: твоє лікування і щити підуть сюди', 'tap: your heals and shields go here'),
  ('Tap a hero: your heals and shields go there.', 'Торкнися героя: твоє лікування і щити підуть йому.', 'Tap a hero: your heals and shields go there.'),
  ('Once a turn, for no turn, you step out of your body or back into it. Outside you hit harder and blows go right through you (in the ring half of a blow still finds you). You have no hands there: no Defend and no belt. Skills that heal you reach your body.', 'Раз на хід, не витрачаючи ходу, ти виходиш із тіла або повертаєшся в нього. Ззовні ти б''єш сильніше, а удари проходять крізь тебе (на арені половина удару все ж дістає). Рук у тебе там немає: ні захисту, ні пояса. Вміння, що лікують, дістають до твого тіла.', 'Once a turn, for no turn, you step out of your body or back into it. Outside you hit harder and blows go right through you (in the ring half of a blow still finds you). You have no hands there: no Defend and no belt. Skills that heal you reach your body.'),
  ('Every turn that you end outside costs a candle. When the last one goes out, you are back in your body. In your body a candle lights again every few turns, but not in the ring.', 'Кожен хід, який ти завершуєш поза тілом, коштує свічки. Коли гасне остання, ти знову в тілі. У тілі свічка загоряється знову раз на кілька ходів, але не на арені.', 'Every turn that you end outside costs a candle. When the last one goes out, you are back in your body. In your body a candle lights again every few turns, but not in the ring.'),
  ('A blow that would kill you only fells your body while a candle burns. You fight on as long as the candles last, and a kill gets your body up again.', 'Удар, що мав би тебе вбити, валить лише твоє тіло, поки горить хоч одна свічка. Ти б''єшся далі, доки вистачить свічок, а вбитий ворог підводить твоє тіло.', 'A blow that would kill you only fells your body while a candle burns. You fight on as long as the candles last, and a kill gets your body up again.'),
  ('you have been through that door this turn', 'цього ходу ці двері вже відчинялися', 'you have been through that door this turn'),
  ('you can be hit and healed again', 'тебе знову можна вдарити й вилікувати', 'you can be hit and healed again'),
  ('Nobody can hurt you now. When the last candle goes out, you fall.', 'Тепер тебе ніхто не зачепить. Коли згасне остання свічка, ти впадеш.', 'Nobody can hurt you now. When the last candle goes out, you fall.'),
  ('Nobody can hurt you now. A kill gets your body up with {0}% HP. When the last candle goes out, you fall.', 'Тепер тебе ніхто не зачепить. Убитий ворог підведе твоє тіло з {0}% ОЗ. Коли згасне остання свічка, ти впадеш.', 'Nobody can hurt you now. A kill gets your body up with {0}% HP. When the last candle goes out, you fall.'),
  ('+{0}% damage, and blows go right through you. No Defend, no belt.', '+{0}% шкоди, а удари проходять крізь тебе. Ні захисту, ні пояса.', '+{0}% damage, and blows go right through you. No Defend, no belt.'),
  ('If you fall while a candle burns, only your body falls.', 'Якщо ти впадеш, поки горить свічка, впаде лише тіло.', 'If you fall while a candle burns, only your body falls.'),
  ('No candle burns. If you fall now, you fall.', 'Жодна свічка не горить. Якщо впадеш зараз, то впадеш.', 'No candle burns. If you fall now, you fall.'),
  ('Your body is down', 'Твоє тіло лежить', 'Your body is down'),
  ('it will not lift your body again in this fight', 'у цьому бою він більше не підніме твоє тіло', 'it will not lift your body again in this fight'),
  ('You start a fight with 1 Sand and gain 1 every turn, 6 at most.', 'Ти починаєш бій з 1 Піску й щоходу отримуєш ще 1, щонайбільше 6.', 'You start a fight with 1 Sand and gain 1 every turn, 6 at most.'),
  (': 1 turn for 2 Sand, from level 4 two turns for 3, from level 8 three turns for 4. It takes no turn. 60% of the health you have lost since the start of that turn comes back, bleeding, burning and poison are gone, a shield the foe has put up since then is gone, and a blow of yours that missed lands after all.', ': 1 хід за 2 Піску, з 4 рівня два ходи за 3, з 8 рівня три ходи за 4. Ходу це не забирає. Повертається 60% здоров''я, втраченого від початку того ходу, зникають кровотеча, горіння й отрута, зникає щит, який ворог поставив відтоді, а твій удар, що схибив, таки влучає.', ': 1 turn for 2 Sand, from level 4 two turns for 3, from level 8 three turns for 4. It takes no turn. 60% of the health you have lost since the start of that turn comes back, bleeding, burning and poison are gone, a shield the foe has put up since then is gone, and a blow of yours that missed lands after all.'),
  ('You owe nobody anything.', 'Боргів у тебе немає.', 'You owe nobody anything.'),
  ('The foe comes for the first one in {0}, and sooner if you fall under half of your health.', 'Ворог прийде по перший за {0}, або раніше, якщо в тебе лишиться менш ніж половина здоров''я.', 'The foe comes for the first one in {0}, and sooner if you fall under half of your health.'),
  ('What you hold adds {0}% damage.', 'Твій запас додає {0}% шкоди.', 'What you hold adds {0}% damage.'),
  ('Pick a turn to take back. It takes no turn.', 'Вибери хід, який відмотати. Це не забирає ходу.', 'Pick a turn to take back. It takes no turn.'),
  ('A blow of yours lands', 'Влучає твій удар', 'A blow of yours lands'),
  ('While you owe: +{0}% damage.', 'Поки за тобою борг: +{0}% шкоди.', 'While you owe: +{0}% damage.'),
  ('you owe {0} already', 'за тобою вже борг: {0}', 'you owe {0} already'),
  ('Every turn you keep your oath adds 1 Weight. Each Weight means more damage, and more with every seal: 3% with one seal, 6% with four. As long as you keep it, a Weight also takes 1% off the blows against you (not for a Forsworn).', 'Кожен хід, коли клятви дотримано, додає 1 Ваги. Кожна одиниця збільшує шкоду, і що більше печаток, то дужче: 3% з однією, 6% з чотирма. Доки ти тримаєш клятву, одиниця Ваги ще й на 1% послаблює удари по тобі (але не для Зреченого).', 'Every turn you keep your oath adds 1 Weight. Each Weight means more damage, and more with every seal: 3% with one seal, 6% with four. As long as you keep it, a Weight also takes 1% off the blows against you (not for a Forsworn).'),
  ('Break it by accident and all the Weight falls on you: 2.5% of your max HP for each, and 3 turns of Shame. A Forsworn gets half of that, gives half the blow to the foe and is ashamed for 1 turn.', 'Порушиш її ненароком, і вся Вага впаде на тебе: 2,5% твого макс. здоров''я за кожну одиницю та 3 ходи Ганьби. Зреченому дістається половина, ще половину удару отримує ворог, а Ганьба триває 1 хід.', 'Break it by accident and all the Weight falls on you: 2.5% of your max HP for each, and 3 turns of Shame. A Forsworn gets half of that, gives half the blow to the foe and is ashamed for 1 turn.'),
  ('nobody believes you yet', 'тобі ще не вірять', 'nobody believes you yet'),
  ('Nobody believes you yet.', 'Тобі ще ніхто не вірить.', 'Nobody believes you yet.'),
  ('Swear an oath: it takes no turn.', 'Склади клятву: хід на це не йде.', 'Swear an oath: it takes no turn.'),
  ('{0}% less taken', 'на {0}% слабші удари по тобі', '{0}% less taken'),
  ('What it costs you if it breaks by accident', 'Скільки тобі коштуватиме ненавмисне порушення', 'What it costs you if it breaks by accident'),
  ('−{0}% HP if it breaks', '−{0}% ОЗ, якщо її порушити', '−{0}% HP if it breaks'),
  ('Your oaths', 'Твої клятви', 'Your oaths'),
  ('Your equipped skills are a deck. You hold three of them, and at the start of every turn your hand is full again. A card you play stays away for 2 turns at least.', 'Твої споряджені вміння це колода. Ти тримаєш три з них, і на початку кожного ходу рука знову повна. Зіграна карта відсутня щонайменше 2 ходи.', 'Your equipped skills are a deck. You hold three of them, and at the start of every turn your hand is full again. A card you play stays away for 2 turns at least.'),
  (' and you lose 1 Certainty', ' і ти втрачаєш 1 Певності', ' and you lose 1 Certainty'),
  (': lay a card face down and say what the foe is going to do, and when. It costs the mana of the card and no turn. If you are right, the card strikes by itself, just before the foe does, and you gain 1 Certainty. If you are wrong, nothing happens{0}.', ': поклади карту сорочкою догори й скажи, що зробить ворог і коли. Це коштує мани карти, але не ходу. Якщо вгадаєш, карта б''є сама, якраз перед ворогом, і ти отримуєш 1 Певності. Якщо не вгадаєш, нічого не стається{0}.', ': lay a card face down and say what the foe is going to do, and when. It costs the mana of the card and no turn. If you are right, the card strikes by itself, just before the foe does, and you gain 1 Certainty. If you are wrong, nothing happens{0}.'),
  ('The further ahead and the bolder the guess, the harder it strikes. If you stun the foe after you have said that it will do nothing, that counts too.', 'Що далі й зухваліше припущення, то сильніший удар. Якщо припустити, що ворог не зробить нічого, а потім його оглушити, це теж рахується.', 'The further ahead and the bolder the guess, the harder it strikes. If you stun the foe after you have said that it will do nothing, that counts too.'),
  ('Your next blow: +{0}%.', 'Твій наступний удар: +{0}%.', 'Your next blow: +{0}%.'),
  ('Your hand', 'Твоя рука', 'Your hand'),
  ('You and {0} stake', 'Ти і {0} ставите по', 'You and {0} stake'),
  ('You fought for honour: your own gold was not at stake.', 'Це був бій заради честі: твого золота у ставці не було.', 'You fought for honour: your own gold was not at stake.'),
  ('They have borrowed a turn, and it is yours to take: you act once more this turn. Every round you wait makes that turn 12% stronger. After 3 rounds it comes to you by itself.', 'Суперник позичив хід, і ти можеш його забрати: цього ходу дієш ще раз. Кожен раунд очікування робить цей хід на 12% сильнішим. За 3 раунди він дістанеться тобі сам.', 'They have borrowed a turn, and it is yours to take: you act once more this turn. Every round you wait makes that turn 12% stronger. After 3 rounds it comes to you by itself.'),
  ('The kind of move their last skill was. Your Echo of the same move clashes with it: 35% stronger, their skill rests 2 turns longer and their Poise cracks.', 'Яким прийомом було останнє вміння суперника. Твоє Відлуння того самого прийому стикається з ним: на 35% сильніше, вміння суперника відпочиває на 2 ходи довше, а його стійка тріскає.', 'The kind of move their last skill was. Your Echo of the same move clashes with it: 35% stronger, their skill rests 2 turns longer and their Poise cracks.'),
  ('out of your reach', 'тобі не дістати', 'out of your reach'),
  ('{0} has foretold what you do first in this turn: an attack, a skill or neither. Only {0} knows which.', '{0} має прикмету про те, що ти зробиш першим цього ходу: атака, вміння або ні те, ні інше. Що саме, знає лише {0}.', '{0} has foretold what you do first in this turn: an attack, a skill or neither. Only {0} knows which.'),
  ('The Day and the Night share your body. Each has a health bar of its own, and you only fall when both have fallen. Once a turn they can change places, and it takes no turn. Whoever is inside heals, and its bleeding, burning and poison wait with it.', 'День і Ніч ділять твоє тіло. У кожної душі своя смуга здоров''я, і ти падаєш лише тоді, коли впали обидві. Раз на хід вони можуть помінятися місцями, і хід на це не йде. Душа всередині лікується, а її кровотеча, горіння й отрута чекають разом з нею.', 'The Day and the Night share your body. Each has a health bar of its own, and you only fall when both have fallen. Once a turn they can change places, and it takes no turn. Whoever is inside heals, and its bleeding, burning and poison wait with it.'),
  ('A skill with a sun belongs to the Day, one with a moon to the Night. Press a skill of the one inside and they change places for it.', 'Уміння із сонцем належить Дню, з місяцем Ночі. Натисни вміння душі, яка всередині, і вони поміняються місцями заради нього.', 'A skill with a sun belongs to the Day, one with a moon to the Night. Press a skill of the one inside and they change places for it.'),
  ('The one inside gathers Rest, and its first blow is 10% stronger for each. Inside a Riven it gathers Grudge instead, one more for every turn in which you are hit, and strikes with all of it when it comes out. At 6 it breaks out by itself, half again as hard, and the one it pushes in loses 5% of its health.', 'Душа всередині збирає Спочинок, і її перший удар на 10% сильніший за кожну одиницю. У Розбрату вона збирає натомість Образу, на одну більше за кожен хід, коли по тобі влучили, і б''є всією Образою, щойно вийде. На 6 вона виривається сама, в півтора раза дужче, а заштовхнута душа втрачає 5% здоров''я.', 'The one inside gathers Rest, and its first blow is 10% stronger for each. Inside a Riven it gathers Grudge instead, one more for every turn in which you are hit, and strikes with all of it when it comes out. At 6 it breaks out by itself, half again as hard, and the one it pushes in loses 5% of its health.'),
  ('you have changed places this turn', 'цього ходу душі вже мінялися', 'you have changed places this turn'),
  ('The tide turns by itself, and you can call it (key C) for no turn. At low tide your attacks and physical skills hit harder. At high tide your spells hit harder, healing and shields are stronger, and foes hit you softer.', 'Вода повертає сама, а ще її можна покликати (клавіша C), не витрачаючи ходу. У відплив твої атаки та фізичні вміння б''ють сильніше. У приплив сильніше б''ють твої чари, лікування та щити більші, а вороги б''ють тебе слабше.', 'The tide turns by itself, and you can call it (key C) for no turn. At low tide your attacks and physical skills hit harder. At high tide your spells hit harder, healing and shields are stronger, and foes hit you softer.'),
  ('Everything you do that fits the tide gathers Swell. When the water comes in, the Swell breaks over the foe. When it goes out, it heals you and washes off bleeding, burning and poison. Then you gather it anew.', 'Усе, що пасує до води, збирає Хвилю. Коли вода приходить, Хвиля падає на ворога. Коли йде, вона лікує тебе і змиває кровотечу, горіння й отруту. Потім ти збираєш її знову.', 'Everything you do that fits the tide gathers Swell. When the water comes in, the Swell breaks over the foe. When it goes out, it heals you and washes off bleeding, burning and poison. Then you gather it anew.'),
  ('Everything you do fits the tide, and every turn a wave breaks over the foe.', 'Усе, що ти робиш, пасує до води, і щоходу на ворога падає вал.', 'Everything you do fits the tide, and every turn a wave breaks over the foe.'),
  ('Spells hit {0}% harder, healing and shields are {1}% stronger, and foes hit you {2}% softer.', 'Чари б''ють на {0}% сильніше, лікування та щити на {1}% більші, а вороги б''ють тебе на {2}% слабше.', 'Spells hit {0}% harder, healing and shields are {1}% stronger, and foes hit you {2}% softer.'),
  ('three things lie there, take two', 'там лежать три речі, візьми дві', 'three things lie there, take two'),
  ('Your sentence', 'Твоє речення', 'Your sentence'),
  ('Every few turns you can Rewrite (key C): the state on the foe becomes one that you can read. It takes no turn.', 'Кожні кілька ходів ти можеш переписувати (клавіша C): стан на ворогові стає таким, який тобі під силу прочитати. Ходу це не забирає.', 'Every few turns you can Rewrite (key C): the state on the foe becomes one that you can read. It takes no turn.'),
  ('none of your skills reads it', 'жодне твоє вміння цього не читає', 'none of your skills reads it'),
  ('Power', 'Сила', 'Power'),
  ('Your arrows add {0} attack', 'Твої стріли дають ще {0} атаки', 'Your arrows add {0} attack'),
  ('It takes both hands: instead of {0} and {1}.', 'Займає обидві руки: замість «{0}» і «{1}».', 'It takes both hands: instead of {0} and {1}.'),
  ('Nothing in your bag fits here.{0} The shops of every city sell plain gear.', 'У сумці немає нічого для цього слота.{0} Просте спорядження продають у крамницях кожного міста.', 'Nothing in your bag fits here.{0} The shops of every city sell plain gear.'),
  ('Saved set: {0}', 'Збережений набір: {0}', 'Saved set: {0}'),
  ('From your saved sets: {0}.', 'Зі збережених наборів: {0}.', 'From your saved sets: {0}.'),
  ('Worth the most: {0}.', 'Найцінніше: {0}.', 'Worth the most: {0}.'),
  ('{0} ({1} gold)', '{0} ({1} золота)', '{0} ({1} gold)'),
  ('Locked 🔒 items are never sold or dismantled. These picks leave out your saved sets.', 'Заблоковані 🔒 предмети ніколи не продаються й не розбираються. Цей вибір оминає твої збережені набори.', 'Locked 🔒 items are never sold or dismantled. These picks leave out your saved sets.'),
  ('The buttons that tick many things at once take only what the list shows, and leave out your saved sets.', 'Кнопки, що позначають багато речей одразу, беруть лише те, що показує список, і оминають твої збережені набори.', 'The buttons that tick many things at once take only what the list shows, and leave out your saved sets.'),
  ('({0} not in the list now)', '(зараз не в списку: {0})', '({0} not in the list now)'),
  ('Your pouch holds {0} of those (you have {1})', 'Твоя торбинка вміщує {0} таких (у тебе {1})', 'Your pouch holds {0} of those (you have {1})'),
  ('Change from {0} to {1}?', 'Змінити сторону: {0} → {1}?', 'Change from {0} to {1}?'),
  ('You also leave your guild {0}.', 'Доведеться вийти й зі своєї гільдії «{0}».', 'You also leave your guild {0}.'),
  ('★ {0} exceptional', '★ виняткових: {0}', '★ {0} exceptional'),
  ('{0} failed', 'невдалих: {0}', '{0} failed'),
  ('◆ {0} rarer than the aim', '◆ рідкісніших за ціль: {0}', '◆ {0} rarer than the aim'),
  ('Send away', 'Відпустити', 'Send away'),
  ('Send {0} {1} of {2} away? The gold paid for them does not come back. Left in the garrison: {3}.', 'Відпустити солдатів: {0} ({2})? Заплачене за них золото не повернеться. У гарнізоні залишиться: {3}.', 'Send {0} {1} of {2} away? The gold paid for them does not come back. Left in the garrison: {3}.'),
  ('Hire {0} {1} for {2}? {3} gold now, then {4} gold a day from the treasury for the whole garrison.', 'Найняти солдатів: {0} ({2})? Зараз {3} золота, далі {4} золота на день зі скарбниці за весь гарнізон.', 'Hire {0} {1} for {2}? {3} gold now, then {4} gold a day from the treasury for the whole garrison.'),
  ('Raid {0}? You fight {1} (×{2} the land''s guards). Win and you carry off half its stash.', 'Набіг: {0}? Проти тебе {1} (сила ×{2} від охорони землі). Переможеш, і половина запасу твоя.', 'Raid {0}? You fight {1} (×{2} the land''s guards). Win and you carry off half its stash.'),
  ('its garrison of {0}', 'гарнізон, солдатів: {0}', 'its garrison of {0}'),
  ('Its lands are lost too ({0}), and with them {1}.', 'Її землі теж буде втрачено ({0}), а з ними {1}.', 'Its lands are lost too ({0}), and with them {1}.'),
  ('Its lands are lost too ({0}).', 'Її землі теж буде втрачено ({0}).', 'Its lands are lost too ({0}).'),
  ('You are the last member. Leaving disbands {0}: its treasury and everything in the storehouse are gone.', 'Крім тебе, у гільдії нікого немає. Якщо вийдеш, {0} буде розпущено: скарбниця й усе на складі пропадуть.', 'You are the last member. Leaving disbands {0}: its treasury and everything in the storehouse are gone.'),
  ('As much as is missing and at hand', 'Скільки бракує і скільки є', 'As much as is missing and at hand'),
  ('fee', 'внесок', 'fee'),
  ('List for {0} gold', 'Виставити за {0} золота', 'List for {0} gold'),
  ('List {0} for {1} gold each', 'Виставити {0} по {1} золота за штуку', 'List {0} for {1} gold each'),
  ('Cheapest on the board now: {0} gold each ({1} from {2}).', 'Найдешевше зараз: {0} золота за штуку ({1}, продавець: {2}).', 'Cheapest on the board now: {0} gold each ({1} from {2}).'),
  ('Pick an item from your bag.', 'Вибери предмет із сумки.', 'Pick an item from your bag.'),
  ('Pick what to sell.', 'Вибери, що продати.', 'Pick what to sell.'),
  ('The fee ({0}%, at least 1 gold; half for your guild only, one and a half times for everyone) is kept even if it doesn''t sell; a sale pays you the price minus a 5% cut. Locked and worn items can''t be listed.', 'Внесок ({0}%, щонайменше 1 золото; половина, якщо лише для твоєї гільдії, у півтора раза більше, якщо для всіх) не повертається, навіть якщо предмет не продасться. Після продажу ти отримаєш ціну мінус 5% комісії. Заблоковані та вдягнені предмети виставити не можна.', 'The fee ({0}%, at least 1 gold; half for your guild only, one and a half times for everyone) is kept even if it doesn''t sell; a sale pays you the price minus a 5% cut. Locked and worn items can''t be listed.'),
  ('Pick a material from your Resource Bag or a dish from your Larder, then say how many and the price for one. Buyers can take any part of the stack. The fee ({0}% of the whole stack, at least 1 gold; half for your guild only, one and a half times for everyone) is kept even if nothing sells; each sale pays you the price minus a 5% cut. You can have {1} material listings up, apart from your item listings.', 'Вибери матеріал із Сумки ресурсів або страву з Комори страв, тоді вкажи кількість і ціну за одиницю. Покупці можуть узяти будь-яку частину стосу. Внесок ({0}% від усього стосу, щонайменше 1 золото; половина, якщо лише для твоєї гільдії, у півтора раза більше, якщо для всіх) не повертається, навіть якщо нічого не продасться. Кожен продаж приносить тобі ціну мінус 5% комісії. Стосів матеріалів можна виставити водночас: {1}, окремо від предметів.', 'Pick a material from your Resource Bag or a dish from your Larder, then say how many and the price for one. Buyers can take any part of the stack. The fee ({0}% of the whole stack, at least 1 gold; half for your guild only, one and a half times for everyone) is kept even if nothing sells; each sale pays you the price minus a 5% cut. You can have {1} material listings up, apart from your item listings.'),
  ('Take back your order for {0} × {1}? The {2} gold set aside comes back to you, the fee of {3} gold does not.', 'Забрати назад замовлення: {0} × {1}? Відкладене золото ({2}) повернеться до тебе, а плата ({3}) ні.', 'Take back your order for {0} × {1}? The {2} gold set aside comes back to you, the fee of {3} gold does not.'),
  ('Fee ({0}%), kept in any case', 'Плата ({0}%), не повертається', 'Fee ({0}%), kept in any case'),
  ('City tax ({0}%), given back for what does not come', 'Міський податок ({0}%), за те, що не прийде, повернеться', 'City tax ({0}%), given back for what does not come'),
  ('The gold is set aside at once, with a fee of {0}%. An order stands for {1} days, and you can have {2} at a time. Heroes sell into it at any auction house or village board, also in part, and the goods come to this city as a parcel. What nobody brings comes back to you as gold.', 'Золото відкладається одразу, разом із платою {0}%. Замовлення діє стільки днів: {1}. Одночасно їх можна мати: {2}. Герої продають тобі на будь-якому аукціоні чи біля сільської дошки, можна й частинами, а товар приходить посилкою до цього міста. За те, чого ніхто не приніс, золото повернеться до тебе.', 'The gold is set aside at once, with a fee of {0}%. An order stands for {1} days, and you can have {2} at a time. Heroes sell into it at any auction house or village board, also in part, and the goods come to this city as a parcel. What nobody brings comes back to you as gold.'),
  ('Offer at most {0} gold for one.', 'Пропонуй щонайбільше {0} золота за одиницю.', 'Offer at most {0} gold for one.'),
  ('Seals wait for:', 'Чекають нові ступені:', 'Seals wait for:'),
  ('Seals taken for:', 'Нові ступені взято:', 'Seals taken for:'),
  ('class: {0}', 'клас: {0}', 'class: {0}'),
  ('Take the contract', 'Узяти контракт', 'Take the contract'),
  ('Something you no longer need: your old weapon, for example.', 'Щось, що тобі вже не потрібне: наприклад, стара зброя.', 'Something you no longer need: your old weapon, for example.'),
  ('Tick it in the list below, then press Sell.', 'Познач це в списку нижче й натисни «Продати».', 'Tick it in the list below, then press Sell.'),
  ('Bandages heal you in a fight, so they are a good first buy. Any other shop counts too.', 'Бинти лікують у бою, тож це добра перша покупка. Годиться й будь-яка інша крамниця.', 'Bandages heal you in a fight, so they are a good first buy. Any other shop counts too.'),
  ('Press Buy in the list below.', 'Натисни «Купити» в списку нижче.', 'Press Buy in the list below.'),
  ('Every win there counts. A fair fight for you: {0}, level {1}. Place: {2}.', 'Рахується кожна перемога там. Рівний бій для тебе: {0}, рівень {1}. Місце: {2}.', 'Every win there counts. A fair fight for you: {0}, level {1}. Place: {2}.'),
  ('👥 Fight together: {0}', '👥 Бій загоном: {0}', '👥 Fight together: {0}'),
  ('👥⟳ Group Auto', '👥⟳ Авто загоном', '👥⟳ Group Auto'),
  ('First finish the story of your side: the Steward has the next part.', 'Спершу закінчи історію своєї сторони: продовження чекає в Управителя.', 'First finish the story of your side: the Steward has the next part.'),
  ('The connection broke. Look whether it went through before you try again.', 'Зв’язок обірвався. Глянь, чи вийшло, перш ніж пробувати знову.', 'The connection broke. Look whether it went through before you try again.'),
  ('You are now {0}. The weapon of the class is in your hand, and its first skill is ready.', 'Тепер твій клас: {0}. Зброя класу вже в руці, а його перше вміння готове.', 'You are now {0}. The weapon of the class is in your hand, and its first skill is ready.'),
  ('{0} closes {1}', '«{0}» наблизить на {1}', '{0} closes {1}'),
  ('Sell {0} at the auction?', 'Продати на аукціоні: {0}?', 'Sell {0} at the auction?'),
  ('{0} walk', '{0} пішки', '{0} walk'),
  ('{0} ride', '{0} верхи', '{0} ride'),
  ('Speed: base {0}, {1} +{2}, tool{3} +{4}{5}. Never faster than {6}.', 'Швидкість: основа {0}, {1} +{2}, інструмент{3} +{4}{5}. Не швидше ніж {6}.', 'Speed: base {0}, {1} +{2}, tool{3} +{4}{5}. Never faster than {6}.'),
  ('⬆ Attribute points: {0}', '⬆ Очки атрибутів: {0}', '⬆ Attribute points: {0}'),
  ('Nobody has fought a live duel yet. Be the first: challenge a hero under “Here now”.', 'Ще ніхто не провів живої дуелі. Будь першим: виклич героя на вкладці «Зараз тут».', 'Nobody has fought a live duel yet. Be the first: challenge a hero under “Here now”.'),
  ('Every place has a People tab next to Here now, Ground and Journal. It lists everyone who stands there, marks who has work for you and who has something new to say, and Talk walks you over to them in town.', 'Кожне місце має вкладку «Люди» поруч із «Зараз тут», «Земля» і «Журнал». Вона показує всіх, хто там стоїть, позначає, хто має для тебе роботу і хто може розповісти щось нове, а «Поговорити» в місті веде тебе до них.', 'Every place has a People tab next to Here now, Ground and Journal. It lists everyone who stands there, marks who has work for you and who has something new to say, and Talk walks you over to them in town.'),
  ('Every story page you have heard: the wreck of the Gull, the history of Vael, the Hearth Moot and your first days under a banner.', 'Усі сторінки історії, що вже прозвучали: кораблетроща «Чайки», історія Ваелю, Вогнищеве Віче й твої перші дні під стягом.', 'Every story page you have heard: the wreck of the Gull, the history of Vael, the Hearth Moot and your first days under a banner.'),
  ('⛵ The envoy ships are waiting. Choose your banner, and you sail at once to its capital.', '⛵ Кораблі посланців чекають. Обери стяг, і одразу попливеш до його столиці.', '⛵ The envoy ships are waiting. Choose your banner, and you sail at once to its capital.'),
  ('Your email', 'Твоя пошта', 'Your email'),
  ('Your account and data', 'Твій обліковий запис і дані', 'Your account and data'),
  ('Now set your password:', 'Тепер задай пароль:', 'Now set your password:'),
  ('Next you choose a password.', 'Далі обереш пароль.', 'Next you choose a password.'),
  ('without it you cannot log in on another device.', 'без нього ти не зможеш увійти з іншого пристрою.', 'without it you cannot log in on another device.'),
  ('A file with everything the game keeps about you.', 'Файл з усім, що гра про тебе зберігає.', 'A file with everything the game keeps about you.'),
  ('Open Thornvale from its new icon and log in there.', 'Відкрий Thornvale через нову іконку й увійди там.', 'Open Thornvale from its new icon and log in there.'),
  ('If you think this is a mistake, write to the administration here or on', 'Якщо вважаєш це помилкою, напиши адміністрації тут або в', 'If you think this is a mistake, write to the administration here or on'),
  ('. Open the link in each one you get. Until then your old address holds.', '. Відкрий посилання в кожному, який отримаєш. Доти діє стара адреса.', '. Open the link in each one you get. Until then your old address holds.'),
  ('The server is busy and could not load your hero. Your progress is safe.', 'Сервер зайнятий і не зміг завантажити твого героя. Твій поступ у безпеці.', 'The server is busy and could not load your hero. Your progress is safe.'),
  ('Wins count from the moment you accept, in manual and auto fights alike.', 'Перемоги рахуються від миті, коли береш завдання, однаково в ручних боях і в автобої.', 'Wins count from the moment you accept, in manual and auto fights alike.'),
  ('Cooking and camp: the pot, the Larder, your camp and its upgrades (key K)', 'Кухня й табір: казан, Комора, твій табір і його покращення (клавіша K)', 'Cooking and camp: the pot, the Larder, your camp and its upgrades (key K)'),
  ('. Open the link in it, then set your password here. Look in the spam folder too.', '. Відкрий посилання в ньому, а тоді задай тут пароль. Зазирни і в папку зі спамом.', '. Open the link in it, then set your password here. Look in the spam folder too.'),
  ('Gifts from the story. They stay with you: they cannot be traded, sold, mailed or dropped. Each can be used once, for good.', 'Дарунки історії. Вони лишаються з тобою: їх не можна передати, продати, надіслати поштою чи викинути. Кожен можна використати один раз, назавжди.', 'Gifts from the story. They stay with you: they cannot be traded, sold, mailed or dropped. Each can be used once, for good.'),
  ('On iPhone and iPad the icon on the home screen starts without the hero you play here. Save your hero first, then add the icon and log in from it.', 'На iPhone та iPad іконка на початковому екрані відкривається без героя, яким ти граєш тут. Спершу збережи героя, а тоді додай іконку й увійди через неї.', 'On iPhone and iPad the icon on the home screen starts without the hero you play here. Save your hero first, then add the icon and log in from it.'),
  ('There is no connection to the server, so your hero could not be loaded. Your progress is safe. The game goes on by itself when the connection is back.', 'Немає з''єднання із сервером, тож твого героя не вдалося завантажити. Твій поступ у безпеці. Гра продовжиться сама, щойно з''єднання повернеться.', 'There is no connection to the server, so your hero could not be loaded. Your progress is safe. The game goes on by itself when the connection is back.'),
  ('catch your breath', 'переведи подих', 'catch your breath'),
  ('The story start: new heroes wash ashore on Hearthmoor Isle after the wreck of the Gull. Twelve story quests from Captain Brannoc, Old Mag and Sister Wren teach one thing at a time (fighting, gear, shops, hunting a land, gathering, crafting, a class) and tell the history of Vael, the Thornfall and the Sundering, up to the Hearth Moot and the truce that dies before it is signed.', 'Сюжетний початок: нових героїв викидає на берег острова Гартмур після трощі «Чайки». Дванадцять сюжетних завдань від Капітана Браннока, Старої Маг і Сестри Рен навчають чогось одного за раз (бій, спорядження, крамниці, полювання в землі, збирання, ремесло, клас) і розповідають історію Ваелю, Тернопаду й Розколу, аж до Вогнищевого Віча та перемир''я, що вмирає ще до підписання.', 'The story start: new heroes wash ashore on Hearthmoor Isle after the wreck of the Gull. Twelve story quests from Captain Brannoc, Old Mag and Sister Wren teach one thing at a time (fighting, gear, shops, hunting a land, gathering, crafting, a class) and tell the history of Vael, the Thornfall and the Sundering, up to the Hearth Moot and the truce that dies before it is signed.'),
  ('New to Thornvale? Where everything is, your first hour, levels and rewards, and the words the game uses.', 'Уперше в Торнвейлі? Де що лежить, твоя перша година, рівні й нагороди та слова, якими говорить гра.', 'New to Thornvale? Where everything is, your first hour, levels and rewards, and the words the game uses.'),
  ('Your hero and bag, weapons and hands, belts and consumables, rarity, quality, wear and upgrades.', 'Твій герой і сумка, зброя й руки, пояси й припаси, рідкість, якість, знос і покращення.', 'Your hero and bag, weapons and hands, belts and consumables, rarity, quality, wear and upgrades.'),
  ('This guide is a full reference: every rule is written down with its numbers. <strong>Search</strong> looks through every category at once. Tap a heading to open or close it. In a hurry? Read <em>Where everything is</em> and <em>Your first hour</em> and come back when a question comes up.', 'Цей посібник повний: кожне правило записане в ньому зі своїми числами. <strong>Пошук</strong> переглядає всі категорії одразу. Торкнися заголовка, щоб відкрити його або закрити. Поспішаєш? Прочитай <em>Де що лежить</em> і <em>Твоя перша година</em>, а сюди повертайся, коли виникне запитання.', 'This guide is a full reference: every rule is written down with its numbers. <strong>Search</strong> looks through every category at once. Tap a heading to open or close it. In a hurry? Read <em>Where everything is</em> and <em>Your first hour</em> and come back when a question comes up.'),
  ('The map and the place you stand in: monsters, buildings, people, other heroes. Every journey starts here.', 'Мапа й місце, де ти стоїш: монстри, будівлі, люди, інші герої. Кожна подорож починається тут.', 'The map and the place you stand in: monsters, buildings, people, other heroes. Every journey starts here.'),
  ('What you carry, how far you are and who to hand it in to.', 'Які завдання ти береш, скільки вже зроблено й кому їх здати.', 'What you carry, how far you are and who to hand it in to.'),
  ('The skills you fight with, the Skill tree, and the Combo book.', 'Уміння, якими ти б''єшся, дерево умінь і Книга комбо.', 'The skills you fight with, the Skill tree, and the Combo book.'),
  ('Medicine, potions and what is on your belt.', 'Ліки, зілля й те, що у тебе на поясі.', 'Medicine, potions and what is on your belt.'),
  ('The pot, your meals and drinks, and your camp.', 'Казан, твої страви й напої та твій табір.', 'The pot, your meals and drinks, and your camp.'),
  ('Your private line to the administration: questions, trouble, a complaint. Only you and the administration can read it.', 'Твоя приватна розмова з адміністрацією: запитання, проблеми, скарги. Прочитати її можете лише ти та адміністрація.', 'Your private line to the administration: questions, trouble, a complaint. Only you and the administration can read it.'),
  ('This guide; the language, text size, your account and the app.', 'Цей посібник; мова, розмір тексту, твій обліковий запис і застосунок.', 'This guide; the language, text size, your account and the app.'),
  ('<strong>Signs that are the same everywhere:</strong> ⓘ beside a heading explains it. A line with ▸ opens the rest. A coloured dot or number on a tab means something waits for you there.', '<strong>Знаки, однакові всюди:</strong> ⓘ біля заголовка пояснює його. Рядок із ▸ відкриває решту. Кольорова крапка або число на вкладці означає, що там на тебе щось чекає.', '<strong>Signs that are the same everywhere:</strong> ⓘ beside a heading explains it. A line with ▸ opens the rest. A coloured dot or number on a tab means something waits for you there.'),
  ('Apothecary (any city), or brew them at the Herb Garden (Alchemy)', 'Аптека (у будь-якому місті), або звари їх у Трав''яному саду (Алхімія)', 'Apothecary (any city), or brew them at the Herb Garden (Alchemy)'),
  ('The Here now tab of the place you stand in', 'Вкладка «Зараз тут» місця, де ти стоїш', 'The Here now tab of the place you stand in'),
  ('Tap the monster''s name in its area: the XP and gold a win pays you (with your level gap and bonuses), then the items: its own piece first, then what only its place drops, then the rest. Tap any drop in the list to see the whole item: tier, stats, requirements, value and a comparison with what you wear.', 'Торкнися імені монстра в його місці: досвід і золото за перемогу (з твоєю різницею рівнів і бонусами), далі предмети: спершу його власний, потім ті, що випадають лише в цьому місці, потім решта. Торкнися будь-якого предмета в списку, щоб побачити його повністю: рівень, характеристики, вимоги, вартість і порівняння з тим, що на тобі.', 'Tap the monster''s name in its area: the XP and gold a win pays you (with your level gap and bonuses), then the items: its own piece first, then what only its place drops, then the rest. Tap any drop in the list to see the whole item: tier, stats, requirements, value and a comparison with what you wear.'),
  ('<strong>You wash ashore on Hearthmoor Isle</strong>, at the Wreck of the Gull below the town, with no class, an Oak Cudgel, a Worn Belt, the skill Heavy Blow, 20 Bandages and 10 Dewdrop Vials. The Adventure tab is the map; the top bar shows your HP, mana, XP and gold.', '<strong>Тебе викидає на берег острова Гартмур</strong>, біля уламків «Чайки» під містом, без класу, з дубовим кийком, зношеним поясом, умінням «Важкий удар», 20 бинтами й 10 флягами роси. Вкладка «Пригоди»: це мапа; верхня панель показує твоє здоров''я, ману, досвід і золото.', '<strong>You wash ashore on Hearthmoor Isle</strong>, at the Wreck of the Gull below the town, with no class, an Oak Cudgel, a Worn Belt, the skill Heavy Blow, 20 Bandages and 10 Dewdrop Vials. The Adventure tab is the map; the top bar shows your HP, mana, XP and gold.'),
  ('<strong>Follow the story.</strong> Captain Brannoc finds you on the shore and gives you the first story quest at once: win two fights at the wreck, then walk up to the town and hand it in at the Watch house. His story quests (most of them also give a <strong>keepsake</strong>, used once on the Hero tab for permanent points) (and the bounty board) pay gold and XP for fights you were going to have anyway. The Quests tab lists what you carry (6 at most). The <strong>next step</strong> card on the map always shows what comes next in the story; its button takes you there (road, path and street, one after another) or does it. In your kingdom''s capital the steward goes on with the story up to level 30: outside every capital there is a hunting ground for levels 6 to 10, and from there each quest leads to the next land, dungeon or boss. While the story waits for your next level, the card offers a bounty near you.', '<strong>Іди за історією.</strong> Капітан Браннок знаходить тебе на березі й одразу дає перше завдання: виграй два бої біля уламків, тоді піднімися до міста й здай його у Вартівні. Його завдання (більшість із них дає ще й <strong>пам''ятку</strong>, яку один раз використовують на вкладці «Герой» заради постійних очок) і дошка винагород платять золотом і досвідом за бої, які й так на тебе чекають. Вкладка «Завдання» показує взяті завдання (щонайбільше 6). Картка <strong>«Наступний крок»</strong> на мапі завжди показує, що далі в історії; її кнопка веде тебе туди (дорогою, стежкою й вулицею, одне за одним) або робить потрібне. У столиці твого королівства історію до 30 рівня продовжує управитель: за брамою кожної столиці є мисливське угіддя для рівнів від 6 до 10, а звідти кожне завдання веде до наступного краю, підземелля чи боса. Поки історія чекає на твій наступний рівень, картка пропонує замовлення поблизу.', '<strong>Follow the story.</strong> Captain Brannoc finds you on the shore and gives you the first story quest at once: win two fights at the wreck, then walk up to the town and hand it in at the Watch house. His story quests (most of them also give a <strong>keepsake</strong>, used once on the Hero tab for permanent points) (and the bounty board) pay gold and XP for fights you were going to have anyway. The Quests tab lists what you carry (6 at most). The <strong>next step</strong> card on the map always shows what comes next in the story; its button takes you there (road, path and street, one after another) or does it. In your kingdom''s capital the steward goes on with the story up to level 30: outside every capital there is a hunting ground for levels 6 to 10, and from there each quest leads to the next land, dungeon or boss. While the story waits for your next level, the card offers a bounty near you.'),
  ('<strong>Your first fights</strong> are at the wreck, and next in Mossy Hollow (45 seconds from the city): open Hearthmoor Isle on the map, tap an area and press Walk here. Pick a monster and press Fight. Attack until it falls; press Defend when a ⚠ warning shows; use a Bandage (key B) when you are low.', '<strong>Перші бої</strong> чекають біля уламків, а далі в Моховій Улоговині (45 секунд від міста): відкрий на мапі острів Гартмур, торкнися місцини й натисни «Іти сюди». Обери чудовисько й натисни «Бій». Атакуй, доки воно не впаде; натискай «Захист», коли з''являється попередження ⚠; використовуй бинт (клавіша B), коли здоров''я мало.', '<strong>Your first fights</strong> are at the wreck, and next in Mossy Hollow (45 seconds from the city): open Hearthmoor Isle on the map, tap an area and press Walk here. Pick a monster and press Fight. Attack until it falls; press Defend when a ⚠ warning shows; use a Bandage (key B) when you are low.'),
  ('<strong>Choose a class</strong> early: the story sends you there right after you meet the townsfolk. Walk to the Class Masters district, take an initiation quest (it is done in Mossy Hollow) and hand it in. You get the class weapon, its first skill and the class''s skill tree. The auction house opens at level 5.', '<strong>Обери клас</strong> якнайраніше: історія веде тебе туди одразу після знайомства з містянами. Іди до кварталу майстрів класів, візьми завдання-посвяту (виконується в Моховій Улоговині) і здай його. Ти отримаєш зброю класу, його перше уміння й дерево умінь. Аукціон відкривається на 5 рівні.', '<strong>Choose a class</strong> early: the story sends you there right after you meet the townsfolk. Walk to the Class Masters district, take an initiation quest (it is done in Mossy Hollow) and hand it in. You get the class weapon, its first skill and the class''s skill tree. The auction house opens at level 5.'),
  ('<strong>Level 6: choose a banner.</strong> After the Hearth Moot, go to the Harbour in Hearthmoor, pick a kingdom or the Free City of Ashcross from the Harbourmaster and sail to its capital, one way. See <em>Kingdoms & races</em> for what each side gives and takes, and report to the Steward''s hall when you land.', '<strong>6 рівень: обери стяг.</strong> Після Вогнищевого Віча йди до Гавані у Гартмурі, обери в начальника гавані королівство або Вільне місто Попелохрестя і пливи до його столиці, в один бік. Що дає і чого вимагає кожна сторона, дивися в розділі <em>Королівства й раси</em>, а після прибуття доповідай в залі Управителя.', '<strong>Level 6: choose a banner.</strong> After the Hearth Moot, go to the Harbour in Hearthmoor, pick a kingdom or the Free City of Ashcross from the Harbourmaster and sail to its capital, one way. See <em>Kingdoms & races</em> for what each side gives and takes, and report to the Steward''s hall when you land.'),
  ('<strong>Make things.</strong> The workshops and the Herb Garden turn ore, logs, herbs, hides and rags into ingots, planks, cloth, brews, weapons and armor. The benches ask only a small fee, and what you make sells for more than it cost.', '<strong>Роби речі.</strong> Майстерні й Трав''яний сад перетворюють руду, колоди, трави, шкури та ганчір''я на зливки, дошки, тканину, зілля, зброю й броню. Верстати беруть лише невелику плату, а зроблене продається дорожче, ніж коштувало.', '<strong>Make things.</strong> The workshops and the Herb Garden turn ore, logs, herbs, hides and rags into ingots, planks, cloth, brews, weapons and armor. The benches ask only a small fee, and what you make sells for more than it cost.'),
  ('<strong>Top bar</strong>: your name, level and class, your gold (big purses are shortened to 123k or 1.2M: tap and hold for the exact sum) and the sky: day or night, the season and the weather. Small red tags beside your name warn when your <strong>bag</strong> or <strong>Resource Bag</strong> is full: tap one and it opens the bag or the Materials view.', '<strong>Верхня панель</strong>: твоє ім''я, рівень і клас, твоє золото (великі суми скорочено до 123k або 1.2M: торкнися й потримай, щоб побачити точну) і небо: день чи ніч, пора року й погода. Маленькі червоні позначки біля імені попереджають, що <strong>сумка</strong> або <strong>Сумка ресурсів</strong> повна: торкнися позначки, і відкриється сумка або розділ «Матеріали».', '<strong>Top bar</strong>: your name, level and class, your gold (big purses are shortened to 123k or 1.2M: tap and hold for the exact sum) and the sky: day or night, the season and the weather. Small red tags beside your name warn when your <strong>bag</strong> or <strong>Resource Bag</strong> is full: tap one and it opens the bag or the Materials view.'),
  ('<strong>Chat</strong> sits beside the game on a wide screen (fold it with ⟩ and the game takes the whole width; the 💬 button brings it back with a count of unread messages). On a phone it is under <strong>More</strong>. <strong>Global</strong>, <strong>Location</strong>, <strong>Guild</strong> and <strong>Party</strong> are where heroes talk. <strong>News ▾</strong> opens the read-only channels: your guild''s news and <strong>System</strong> announcements.', '<strong>Чат</strong> на широкому екрані стоїть поруч із грою (згорни його кнопкою ⟩, і гра займе всю ширину; кнопка 💬 поверне його й покаже, скільки повідомлень не прочитано). На телефоні він під <strong>Ще</strong>. <strong>Загальний</strong>, <strong>Локація</strong>, <strong>Гільдія</strong> й <strong>Загін</strong>: там герої розмовляють. <strong>Новини ▾</strong> відкривають канали лише для читання: новини твоєї гільдії та оголошення <strong>Системи</strong>.', '<strong>Chat</strong> sits beside the game on a wide screen (fold it with ⟩ and the game takes the whole width; the 💬 button brings it back with a count of unread messages). On a phone it is under <strong>More</strong>. <strong>Global</strong>, <strong>Location</strong>, <strong>Guild</strong> and <strong>Party</strong> are where heroes talk. <strong>News ▾</strong> opens the read-only channels: your guild''s news and <strong>System</strong> announcements.'),
  ('Monsters far below your level give much less XP and gold (10 levels below: a tenth, and less the further you go). Monsters above your level give up to 40% more. The Adventure tab shows it next to each monster.', 'Монстри набагато нижчого за тебе рівня дають значно менше досвіду й золота (на 10 рівнів нижче десяту частину, і що далі, то менше). Монстри вищого рівня дають до 40% більше. Вкладка «Пригоди» показує це біля кожного монстра.', 'Monsters far below your level give much less XP and gold (10 levels below: a tenth, and less the further you go). Monsters above your level give up to 40% more. The Adventure tab shows it next to each monster.'),
  ('If a monster beats you, you drop <strong>10% of the gold you carry</strong> and must rest until you have HP again. Gold in the bank is safe.', 'Якщо чудовисько тебе здолає, ти губиш <strong>10% золота, яке несеш</strong>, і мусиш відпочивати, доки знову не матимеш ОЗ. Золото в банку в безпеці.', 'If a monster beats you, you drop <strong>10% of the gold you carry</strong> and must rest until you have HP again. Gold in the bank is safe.'),
  ('Every hero starts <strong>classless</strong>, washed ashore at the Wreck of the Gull below Hearthmoor. From level 1, finish an initiation quest from a trainer in the Class Masters district to join a class (see the Classes category).', 'Кожен герой починає <strong>без класу</strong>: море викинуло його біля Уламків «Чайки» під Гартмуром. Уже з 1 рівня виконай завдання посвяти в наставника у кварталі майстрів класів, щоб здобути клас (див. розділ «Класи»).', 'Every hero starts <strong>classless</strong>, washed ashore at the Wreck of the Gull below Hearthmoor. From level 1, finish an initiation quest from a trainer in the Class Masters district to join a class (see the Classes category).'),
  ('vs', 'суперник:', 'vs'),
  ('vs {0} · {1} · {2}/{3} won · +{4} XP · +{5}g · {6} drops', 'суперник: {0} · {1} · перемог: {2}/{3} · +{4} досвіду · +{5} зол. · здобичі: {6}', 'vs {0} · {1} · {2}/{3} won · +{4} XP · +{5}g · {6} drops'),
  ('⏱ Get ready… {0}', '⏱ Приготуйся… {0}', '⏱ Get ready… {0}'),
  ('You reached level {0}! +{1} stat points.', 'Ти досягаєш рівня {0}! Очки атрибутів: +{1}.', 'You reached level {0}! +{1} stat points.'),
  ('The keepers of Thornvale granted you {0} stat points.', 'Хранителі Торнвейлу дарують тобі очок атрибутів: {0}.', 'The keepers of Thornvale granted you {0} stat points.'),
  ('Spend 5 stat points per level to shape your build.', 'Витрачай 5 очок атрибутів за рівень: так герой стає твоїм.', 'Spend 5 stat points per level to shape your build.'),
  ('You use {0}: +{1} attribute points.', 'Використано: {0}. Очки атрибутів: +{1}.', 'You use {0}: +{1} attribute points.'),
  ('While you were away the dark beyond the hearth-light took the last of your strength. Lamp-wardens found you and carried you to the hearth of {0}.', 'Поки тебе не було, темрява за світлом вогнища забрала останні твої сили. Ліхтарники знайшли тебе й віднесли до вогнища: {0}.', 'While you were away the dark beyond the hearth-light took the last of your strength. Lamp-wardens found you and carried you to the hearth of {0}.'),
  ('You ask for {0} × {1} at {2} gold each. Set aside: {3} gold, {4} of it for the city tax (fee {5}).', 'Твоє замовлення: {0} × {1} по {2} золота. Відкладено золота: {3}, з них на міський податок: {4} (плата {5}).', 'You ask for {0} × {1} at {2} gold each. Set aside: {3} gold, {4} of it for the city tax (fee {5}).'),
  ('The city took less tax than you set aside for your order: {0} gold is back in your purse.', 'Місто взяло менше податку, ніж було відкладено на твоє замовлення. Золота знову у твоєму гаманці: {0}.', 'The city took less tax than you set aside for your order: {0} gold is back in your purse.'),
  ('in your own lot at the auction house', 'у твоєму лоті на аукціоні', 'in your own lot at the auction house'),
  ('The Hearth Moot ends in a real fight: the Briarsworn assassin waits in Mossy Hollow, a level 6 boss a little stronger than Mother Bramble. The Hearth Moot quest now asks you to bring him down, alone or with Call for help.', 'Вогнищеве Віче завершується справжнім боєм: у Моховій Улоговині чекає убивця-терноприсяжний, бос 6 рівня, трохи сильніший за матінку Ожину. Завдання «Вогнищеве Віче» тепер вимагає здолати його: самотужки або з «Покликати на допомогу».', 'The Hearth Moot ends in a real fight: the Briarsworn assassin waits in Mossy Hollow, a level 6 boss a little stronger than Mother Bramble. The Hearth Moot quest now asks you to bring him down, alone or with Call for help.'),
  ('<strong>The Hearth Moot.</strong> At level 5 the envoys of the crowns arrive, and the truce ends with the Briarsworn assassin in Mossy Hollow, a level 6 boss. Use <em>Call for help</em> if he is too strong alone.', '<strong>Вогнищеве Віче.</strong> На 5 рівні прибувають посланці корон, а перемир''я уриває убивця-терноприсяжний у Моховій Улоговині, бос 6 рівня. Скористайся кнопкою <em>Покликати на допомогу</em>, якщо сам на сам він надто сильний.', '<strong>The Hearth Moot.</strong> At level 5 the envoys of the crowns arrive, and the truce ends with the Briarsworn assassin in Mossy Hollow, a level 6 boss. Use <em>Call for help</em> if he is too strong alone.'),
  ('{0} invites you to join {1}. Answer on the Guild page, within a day.', '{0} запрошує тебе до гільдії {1}. Відповісти можна на сторінці «Гільдія» протягом доби.', '{0} invites you to join {1}. Answer on the Guild page, within a day.'),
  ('Bought {0} {1} for {2} gold.', 'Куплено: {1} × {0} за {2} золота.', 'Bought {0} {1} for {2} gold.'),
  ('Sold {0} × {1} for {2} gold.', 'Продано: {1} × {0} за {2} золота.', 'Sold {0} × {1} for {2} gold.'),
  ('Take back your order for {0} × {1}? The {2} gold set aside comes back to you, with the city tax in it. The fee of {3} gold does not.', 'Забрати назад замовлення: {0} × {1}? Відкладене золото ({2}) повернеться до тебе разом із міським податком, а плата ({3}) ні.', 'Take back your order for {0} × {1}? The {2} gold set aside comes back to you, with the city tax in it. The fee of {3} gold does not.'),
  ('<strong>Help an ally</strong>: a heal, shield, mana or blessing for one (not a party skill) can go to someone else. A blessing that also strikes goes to the ally and hits your target, if your weapon reaches it. In a solo or party fight, tap the hero (or your companion: only for healing) before you cast; the line above your skills says <strong>💚→</strong> and the name. Tap again to help yourself. Your skill then does nothing for you. In the ring and the battle for the land, tap the ally''s card; the strike of a blessing falls on the first foe who stands.', '<strong>Допомога союзнику</strong>: лікування, щит, ману чи благословення для одного (не вміння загону) можна віддати іншому. Благословення, яке ще й б’є, дає силу союзнику, а влучає в твою ціль, якщо твоя зброя до неї дістає. В одиночному бою чи бою загону торкнися героя (або свого супутника: лише для лікування), перш ніж застосувати вміння; рядок над уміннями показує <strong>💚→</strong> та ім’я. Торкнися ще раз, щоб допомагати собі. Тоді вміння нічого не дає тобі самому. На арені та в битві за землю торкнися картки союзника; удар благословення там припадає на першого ворога, який ще стоїть.', '<strong>Help an ally</strong>: a heal, shield, mana or blessing for one (not a party skill) can go to someone else. A blessing that also strikes goes to the ally and hits your target, if your weapon reaches it. In a solo or party fight, tap the hero (or your companion: only for healing) before you cast; the line above your skills says <strong>💚→</strong> and the name. Tap again to help yourself. Your skill then does nothing for you. In the ring and the battle for the land, tap the ally''s card; the strike of a blessing falls on the first foe who stands.'),
  ('<strong>Wanted goods</strong>: on the <strong>Wanted</strong> tab you ask for a material yourself. Say which, how many (1 to 999) and the <strong>price for one</strong>, at least what the Junk Dealer pays. The gold is set aside at once, with a fee of 2%. Any hero who carries the material can sell into your order, also in part, at an auction house or a village board, and is paid at once, less 5%. The goods come as a <strong>parcel</strong> to the city where you asked. An order stands for 7 days, and you can have 5 at a time; take one back and the gold for what is missing returns to you. In a guild''s city that taxes its auction house, the tax is set aside too, and the city gets it only for goods that come. The <strong>quartermaster</strong> of your capital asks for three raw materials every day, up to 200 pieces of each, and pays up to 1.6 times what the Junk Dealer does, but no more than the cheapest trade post asks.', '<strong>Замовлення на матеріали</strong>: на вкладці <strong>Попит</strong> можна замовити матеріал. Вкажи, який саме, скільки (від 1 до 999) і <strong>ціну за одиницю</strong>, не меншу, ніж дає Лахмітник. Золото відкладається одразу, разом із платою 2%. Будь-який герой, що має цей матеріал із собою, може продати його тобі, навіть частинами, на аукціоні або біля сільської дошки, і одразу отримує гроші, мінус 5%. Товар приходить <strong>посилкою</strong> в місто, де ти робиш замовлення. Замовлення діє 7 днів, одночасно їх може бути 5; забери замовлення назад, і золото за те, чого ще бракує, повернеться до тебе. У місті гільдії, яка бере податок з аукціону, відкладається і податок, а місто отримує його лише за товар, який прийшов. <strong>Інтендант</strong> твоєї столиці щодня просить три види сировини, до 200 штук кожного, і дає до 1,6 раза більше, ніж Лахмітник, але не більше, ніж просить найдешевший торговий пост.', '<strong>Wanted goods</strong>: on the <strong>Wanted</strong> tab you ask for a material yourself. Say which, how many (1 to 999) and the <strong>price for one</strong>, at least what the Junk Dealer pays. The gold is set aside at once, with a fee of 2%. Any hero who carries the material can sell into your order, also in part, at an auction house or a village board, and is paid at once, less 5%. The goods come as a <strong>parcel</strong> to the city where you asked. An order stands for 7 days, and you can have 5 at a time; take one back and the gold for what is missing returns to you. In a guild''s city that taxes its auction house, the tax is set aside too, and the city gets it only for goods that come. The <strong>quartermaster</strong> of your capital asks for three raw materials every day, up to 200 pieces of each, and pays up to 1.6 times what the Junk Dealer does, but no more than the cheapest trade post asks.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0350 migration'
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

-- Error codes (38)
with t(k, uk, src) as (values
  ('l_party_faces_lv', 'Твій загін ({0}) проти ворога: {1}{2} (рівень {3}){4}.', 'Your party of {0} faces {1}{2} (lv {3}){4}.'),
  ('l_combo_splash', 'Перекидається на інших, шкода разом: {0}{1}.', 'It leaps to the others: {0}{1} damage in all.'),
  ('l_suffers_from_lingering_spell', 'Твоє тривале закляття завдає шкоди: {0}{1}{2}.', 'It suffers {0}{1} from your lingering spell{2}.'),
  ('l_suffers_from_lingering_spell_2', 'Тривале закляття завдає шкоди: {0}{1}{2}.', 'It suffers {0}{1} from a lingering spell{2}.'),
  ('l_answer_opens', '{0}: стан «{1}». Розряди його.', '{0} is left {1}: cash it in.'),
  ('l_soul_side', 'Виходять обидві душі. На якусь мить вас двоє.', 'You both step out. For a moment there are two of you.'),
  ('l_party_away', '{0} поза грою. На цього героя більше ніхто не чекає: діє інстинкт, доки герой не повернеться.', '{0} is away. Nobody waits for them any more: instinct plays until they are back.'),
  ('l_sea_f_snap', 'Дзьоб завбільшки з двері клацає над твоєю палубою.', 'A beak the size of a door snaps at your deck.'),
  ('e_omen_far', 'Так далеко видно з 8 рівня', 'You see that far from level 8'),
  ('e_omen_level', 'Прикмети ти читаєш з 4 рівня', 'You read omens from level 4'),
  ('e_page_ink', 'Цього чорнила в тебе немає', 'You do not have this ink'),
  ('e_page_twice', 'Таке вміння в тебе вже є, на іншій сторінці', 'You have written this one already, on another page'),
  ('e_ink_equip', 'Чорнило йде у вміння, яке ти пишеш, а не в комірку', 'An ink goes into a skill that you write, not into a slot'),
  ('e_debt_full', 'Більше тобі не позичають, борг у ходах: {0}', 'Nobody lends you any more: you owe {0} turns'),
  ('e_debt_none', 'Боргу в тебе немає', 'You do not owe anybody a turn'),
  ('e_debt_once', 'Цього ходу позика вже була', 'You have borrowed a turn already'),
  ('e_debt_nobody', 'Тут тобі ніхто не винен ходу', 'Nobody here owes you a turn'),
  ('e_hand_none', 'Цієї карти немає у твоїй руці', 'That card is not in your hand'),
  ('e_hour_memory', 'Так далеко ти не пам''ятаєш', 'You do not remember that far back'),
  ('e_oath_none', 'Цієї клятви з тобою немає', 'You did not bring this oath'),
  ('e_oath_shame', 'Тобі ще ніхто не вірить, ходів: {0}', 'Nobody believes you yet: {0} turns'),
  ('e_oath_broken', 'Цю клятву в цьому бою вже порушено. Спершу склади іншу', 'You broke this oath in this fight. Swear another one first'),
  ('e_soul_done', 'Цього ходу душі вже мінялися місцями', 'You have changed places this turn already'),
  ('e_ghost_done', 'Цього ходу ці двері вже відчинялися', 'You have been through that door once this turn'),
  ('e_ghost_down', 'Твоє тіло лежить. Повертатися нікуди', 'Your body is down. There is nothing to step back into'),
  ('e_ghost_hands', 'Поза тілом у тебе немає рук. Спершу повернися в тіло', 'You have no hands out here. Step back into your body first'),
  ('e_order_once', 'Цього ходу наказ уже віддано', 'You have given an order this turn already'),
  ('e_banner_none', 'У тебе немає стяга, щоб іти з ним в атаку', 'You have no banner to charge with'),
  ('e_giant_auto', 'Проти велетня потрібен загін. Скористайся груповим автобоєм.', 'A giant takes a party. Use Group Auto-Battle'),
  ('e_hide_slots', 'На твоєму рівні можна носити шкур: {0}. Спершу зніми якусь', 'You can wear {0} hides at your level. Take one off first'),
  ('e_fork_taken', 'Це розвилка, і другий її бік уже обрано. Спершу поверни його', 'You stand at a fork and chose the other side. Give that one back first'),
  ('e_graft_taken', 'Твоя Щепа вже тримає вузол іншої крони. Спершу поверни його', 'Your graft already holds a node of another crown. Give that one back first'),
  ('e_crest_far', 'Спершу дійди туди: вивчи вузол поруч', 'Walk there first: learn a node next to it'),
  ('e_sigil_known', 'Ця Печатка тобі вже відома', 'You know that Sigil already'),
  ('e_shape_skill', 'Щоб зробити «{0}», треба {1} {2} (у тебе {3})', 'To make a {0} you need {1} {2} (you have {3})'),
  ('e_leave_fight', 'Ти в бою. Заверши його або втечи й повернися сюди', 'You are in a fight. Finish it or flee, then come back here'),
  ('e_not_enough_stat_points', 'Бракує очок атрибутів', 'Not enough stat points'),
  ('e_want_dear', 'Пропонуй щонайбільше 10 000 000 золота за одиницю', 'Offer 10,000,000 gold for one at most')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, pg_temp.names(l.code, t.uk), t.src, '0350 migration'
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

-- Game content (38)
with t(k, uk, src) as (values
  ('Your Bit of Ground', 'Твій клаптик землі', 'Your Bit of Ground'),
  ('You drink until your own wounds close.', 'Ти п''єш, доки не затягнуться власні рани.', 'You drink until your own wounds close.'),
  ('Quartz Band of Might', 'Кварцовий перстень сили', 'Quartz Band of Might'),
  ('Sapphire Band of Might', 'Сапфіровий перстень сили', 'Sapphire Band of Might'),
  ('The wreck of the Gull', 'Кораблетроща «Чайки»', 'The wreck of the Gull'),
  ('"Something is killing people at The Old Slipways, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.', '«Хтось убиває людей просто під нашими мурами, місце зветься «Старі стапелі». Очисть його, і тоді служи всьому королівству». Від міської брами туди веде коротка стежка. Звірі ближче до муру тобі до снаги, а ті, що далі, чекають на героя 8 рівня чи вищого.', '"Something is killing people at The Old Slipways, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.'),
  ('"Something is killing people at The Root Gardens, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.', '«Хтось убиває людей просто під нашими мурами, місце зветься «Кореневі сади». Очисть його, і тоді служи всьому королівству». Від міської брами туди веде коротка стежка. Звірі ближче до муру тобі до снаги, а ті, що далі, чекають на героя 8 рівня чи вищого.', '"Something is killing people at The Root Gardens, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.'),
  ('"Something is killing people at The Winter Folds, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.', '«Хтось убиває людей просто під нашими мурами, місце зветься «Зимові кошари». Очисть його, і тоді служи всьому королівству». Від міської брами туди веде коротка стежка. Звірі ближче до муру тобі до снаги, а ті, що далі, чекають на героя 8 рівня чи вищого.', '"Something is killing people at The Winter Folds, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.'),
  ('"Something is killing people at The Slag Terraces, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.', '«Хтось убиває людей просто під нашими мурами, місце зветься «Шлакові тераси». Очисть його, і тоді служи всьому королівству». Від міської брами туди веде коротка стежка. Звірі ближче до муру тобі до снаги, а ті, що далі, чекають на героя 8 рівня чи вищого.', '"Something is killing people at The Slag Terraces, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.'),
  ('"Something is killing people at The King''s Orchard, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.', '«Хтось убиває людей просто під нашими мурами, місце зветься «Королівський сад». Очисть його, і тоді служи всьому королівству». Від міської брами туди веде коротка стежка. Звірі ближче до муру тобі до снаги, а ті, що далі, чекають на героя 8 рівня чи вищого.', '"Something is killing people at The King''s Orchard, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.'),
  ('"Something is killing people at The Paupers'' Field, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.', '«Хтось убиває людей просто під нашими мурами, місце зветься «Поле вбогих». Очисть його, і тоді служи всьому королівству». Від міської брами туди веде коротка стежка. Звірі ближче до муру тобі до снаги, а ті, що далі, чекають на героя 8 рівня чи вищого.', '"Something is killing people at The Paupers'' Field, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.'),
  ('"Something is killing people at The Herdsmen''s Wells, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.', '«Хтось убиває людей просто під нашими мурами, місце зветься «Колодязі пастухів». Очисть його, і тоді служи всьому королівству». Від міської брами туди веде коротка стежка. Звірі ближче до муру тобі до снаги, а ті, що далі, чекають на героя 8 рівня чи вищого.', '"Something is killing people at The Herdsmen''s Wells, within sight of our own walls. Clear it, and then the realm is yours to serve." A short path leads there from the city gate. The beasts nearest the wall are your match; the ones further in want a hero of level 8 or more.'),
  ('"You have outgrown the fields by the wall. Greyton is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.', '«Поля під мурами тобі вже замалі. Край «Сіре Місто» наш на мапі, а вночі нічий. Бери їжу, бери бинти, вирушай у довгу дорогу й покажи їм, чия це земля». Перемагай у боях будь-де в тому краю. Дорога довга: є час почитати чи поговорити. Коли завдання виконано, здай його просто з журналу завдань, хоч би де ти був.', '"You have outgrown the fields by the wall. Greyton is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.'),
  ('"You have outgrown the fields by the wall. Rustpit is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.', '«Поля під мурами тобі вже замалі. Край «Іржава Яма» наш на мапі, а вночі нічий. Бери їжу, бери бинти, вирушай у довгу дорогу й покажи їм, чия це земля». Перемагай у боях будь-де в тому краю. Дорога довга: є час почитати чи поговорити. Коли завдання виконано, здай його просто з журналу завдань, хоч би де ти був.', '"You have outgrown the fields by the wall. Rustpit is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.'),
  ('"You have outgrown the fields by the wall. Greyfell is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.', '«Поля під мурами тобі вже замалі. Край «Сірий Схил» наш на мапі, а вночі нічий. Бери їжу, бери бинти, вирушай у довгу дорогу й покажи їм, чия це земля». Перемагай у боях будь-де в тому краю. Дорога довга: є час почитати чи поговорити. Коли завдання виконано, здай його просто з журналу завдань, хоч би де ти був.', '"You have outgrown the fields by the wall. Greyfell is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.'),
  ('"You have outgrown the fields by the wall. Rowanring is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.', '«Поля під мурами тобі вже замалі. Край «Горобинове Кільце» наш на мапі, а вночі нічий. Бери їжу, бери бинти, вирушай у довгу дорогу й покажи їм, чия це земля». Перемагай у боях будь-де в тому краю. Дорога довга: є час почитати чи поговорити. Коли завдання виконано, здай його просто з журналу завдань, хоч би де ти був.', '"You have outgrown the fields by the wall. Rowanring is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.'),
  ('"You have outgrown the fields by the wall. Salthithe is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.', '«Поля під мурами тобі вже замалі. Край «Соляна Пристань» наш на мапі, а вночі нічий. Бери їжу, бери бинти, вирушай у довгу дорогу й покажи їм, чия це земля». Перемагай у боях будь-де в тому краю. Дорога довга: є час почитати чи поговорити. Коли завдання виконано, здай його просто з журналу завдань, хоч би де ти був.', '"You have outgrown the fields by the wall. Salthithe is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.'),
  ('"You have outgrown the fields by the wall. Brightdune is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.', '«Поля під мурами тобі вже замалі. Край «Яскрава Дюна» наш на мапі, а вночі нічий. Бери їжу, бери бинти, вирушай у довгу дорогу й покажи їм, чия це земля». Перемагай у боях будь-де в тому краю. Дорога довга: є час почитати чи поговорити. Коли завдання виконано, здай його просто з журналу завдань, хоч би де ти був.', '"You have outgrown the fields by the wall. Brightdune is ours on the map and nobody''s at night. Take food, take bandages, take the long road, and show them whose land it is." Win fights anywhere in that land. The road is long: read or talk on the way. When it is done, you hand it in from your quest log, wherever you stand.'),
  ('"Two things every soldier of the Sunreach Dominion needs: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your friends know where you landed.', '«Кожному, хто служить під стягом «Домініон Санріч», потрібні дві речі: воєнна дошка й поштова скринька». Відкрий воєнну дошку (сторінка героя, рядок твоєї сторони), щоб побачити всі фронти, і надішли листа чи посилку з будь-якої пошти, щоб друзі знали, куди тебе занесло.', '"Two things every soldier of the Sunreach Dominion needs: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your friends know where you landed.'),
  ('"Two things every soldier of the Sylvarran Covenant needs: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your friends know where you landed.', '«Кожному, хто служить під стягом «Сильварранський Ковенант», потрібні дві речі: воєнна дошка й поштова скринька». Відкрий воєнну дошку (сторінка героя, рядок твоєї сторони), щоб побачити всі фронти, і надішли листа чи посилку з будь-якої пошти, щоб друзі знали, куди тебе занесло.', '"Two things every soldier of the Sylvarran Covenant needs: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your friends know where you landed.'),
  ('"Two things every soldier of the Free City of Ashcross needs: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your friends know where you landed.', '«Кожному, хто служить під стягом «Вільне місто Попелохрестя», потрібні дві речі: воєнна дошка й поштова скринька». Відкрий воєнну дошку (сторінка героя, рядок твоєї сторони), щоб побачити всі фронти, і надішли листа чи посилку з будь-якої пошти, щоб друзі знали, куди тебе занесло.', '"Two things every soldier of the Free City of Ashcross needs: the war board and the mailbox." Open the war board (Hero page, your side line) to see every front, and send a letter or a parcel from any post office so your friends know where you landed.'),
  ('"A sapling does not choose where it bends. You may. It is the only thing I envy your kind." Choose a subclass: open the Skill tree and take one of the two paths of your class. The grove will remember which.', '«Саджанець не обирає, куди хилитися. А ти можеш. Це єдине, чому я заздрю твоєму роду». Обери підклас: відкрий Дерево умінь і стань на один зі шляхів свого класу. Гай запамʼятає, на який.', '"A sapling does not choose where it bends. You may. It is the only thing I envy your kind." Choose a subclass: open the Skill tree and take one of the two paths of your class. The grove will remember which.'),
  ('"Iron is iron until somebody decides what it is for. I have a shelf of undecided iron. It rusts." Choose a subclass: open the Skill tree and take one of the two paths of your class. Then we stamp it on your tag.', '«Залізо це просто залізо, доки хтось не вирішить, для чого воно. У мене ціла полиця такого невирішеного. Воно іржавіє». Обери підклас: відкрий Дерево умінь і стань на один зі шляхів свого класу. А тоді вибʼємо це на твоєму жетоні.', '"Iron is iron until somebody decides what it is for. I have a shelf of undecided iron. It rusts." Choose a subclass: open the Skill tree and take one of the two paths of your class. Then we stamp it on your tag.'),
  ('"Every shield in the wall has its place, and nobody told you yours. Good. That one you pick yourself." Choose a subclass: open the Skill tree and take one of the two paths of your class. Then tell me what to call you.', '«Кожен щит у стіні має своє місце, а твого тобі ніхто не назвав. І добре: його обирають самі». Обери підклас: відкрий Дерево умінь і стань на один зі шляхів свого класу. А тоді скажеш, як тебе тепер звати.', '"Every shield in the wall has its place, and nobody told you yours. Good. That one you pick yourself." Choose a subclass: open the Skill tree and take one of the two paths of your class. Then tell me what to call you.'),
  ('"The sea asks everyone the same thing: float or sink? It accepts other answers, but you must have one." Choose a subclass: open the Skill tree and take one of the two paths of your class. I will tell the tide who to expect.', '«Море питає в кожного те саме: плисти чи тонути? Воно приймає й інші відповіді, але якась мусить бути». Обери підклас: відкрий Дерево умінь і стань на один зі шляхів свого класу. А я скажу припливу, на кого чекати.', '"The sea asks everyone the same thing: float or sink? It accepts other answers, but you must have one." Choose a subclass: open the Skill tree and take one of the two paths of your class. I will tell the tide who to expect.'),
  ('"A knight without an oath is a man in a heavy coat. I do not ask which oath. I ask that there be one." Choose a subclass: open the Skill tree and take one of the two paths of your class. Then come and be written into the rolls.', '«Лицар без обітниці це просто людина у важкому плащі. Я не питаю, яка вона. Я питаю, чи вона є». Обери підклас: відкрий Дерево умінь і стань на один зі шляхів свого класу. А тоді приходь, впишемо тебе в реєстр.', '"A knight without an oath is a man in a heavy coat. I do not ask which oath. I ask that there be one." Choose a subclass: open the Skill tree and take one of the two paths of your class. Then come and be written into the rolls.'),
  ('"In the kingdoms they ask who your father was. Here we ask what you are good at, and ''staying alive'' is a start, not an answer." Choose a subclass: open the Skill tree and take one of the two paths of your class.', '«У королівствах питають, хто твій батько. Тут питають, що ти вмієш, і «виживати» це початок, а не відповідь». Обери підклас: відкрий Дерево умінь і стань на один зі шляхів свого класу.', '"In the kingdoms they ask who your father was. Here we ask what you are good at, and ''staying alive'' is a start, not an answer." Choose a subclass: open the Skill tree and take one of the two paths of your class.'),
  ('"A blank page in a ledger is either a promise or a fraud. Let us fill yours in." Choose a subclass: open the Skill tree and take one of the two paths of your class. I will enter you under assets.', '«Порожня сторінка в книзі це або обіцянка, або шахрайство. Заповнімо твою». Обери підклас: відкрий Дерево умінь і стань на один зі шляхів свого класу. Я впишу тебе в активи.', '"A blank page in a ledger is either a promise or a fraud. Let us fill yours in." Choose a subclass: open the Skill tree and take one of the two paths of your class. I will enter you under assets.'),
  ('"The lands around the crater eat soft heroes. Learn on what is already dead." Put five Fog Wraiths to rest at The Paupers'' Field. After that, ask at the map: every road out of here is long, and the quiet lands lie at the far ends.', '«Землі довкола кратера пожирають м''яких героїв. Учися на тому, що вже мертве». Упокой п''ятьох туманних привидів, місце зветься «Поле вбогих». А тоді глянь на мапу: кожна дорога звідси довга, і тихі краї лежать на далеких кінцях.', '"The lands around the crater eat soft heroes. Learn on what is already dead." Put five Fog Wraiths to rest at The Paupers'' Field. After that, ask at the map: every road out of here is long, and the quiet lands lie at the far ends.'),
  ('Washed up beside you from the wreck of the Gull. The portrait inside is too worn to know. Holding it, you remember why you got up off the sand.', 'Море викинуло його поруч із тобою з уламків «Чайки». Портрет усередині надто стертий, щоб упізнати. Тримаючи його, згадуєш, навіщо було вставати з піску.', 'Washed up beside you from the wreck of the Gull. The portrait inside is too worn to know. Holding it, you remember why you got up off the sand.'),
  ('A smooth grey stone your trainer pressed into your hand at the initiation. Every class hall has a heap of them, and every one is warm.', 'Гладенький сірий камінь, який наставник вклав тобі в долоню на посвяті. У кожній залі класу їх ціла купа, і кожен теплий.', 'A smooth grey stone your trainer pressed into your hand at the initiation. Every class hall has a heap of them, and every one is warm.'),
  ('Sister Wren''s copy of the fall of Vael, from the Heartstone to the Accord of Ashes. Read it once and the old roads of the Thornweb open to you.', 'Примірник сестри Рен про падіння Ваеля, від Серцекаменю до Попелової Угоди. Прочитай його раз, і давні шляхи Тернової Мережі відкриються тобі.', 'Sister Wren''s copy of the fall of Vael, from the Heartstone to the Accord of Ashes. Read it once and the old roads of the Thornweb open to you.'),
  ('The seal of the banner you chose, pressed into wax on the evening tide. It opens doors in the Thornweb that stay shut to strangers.', 'Печатка стяга, який ти обираєш, відтиснута у воску на вечірньому припливі. Вона відчиняє двері в Терновій Мережі, що лишаються зачиненими для чужинців.', 'The seal of the banner you chose, pressed into wax on the evening tide. It opens doors in the Thornweb that stay shut to strangers.'),
  ('Signed by the steward of your capital: this soldier has seen the war rolls, the mailbox and blood at home. Read aloud, it steadies the hand.', 'Підписано управителем твоєї столиці: цей воїн бачив військові списки, поштову скриньку й кров удома. Прочитана вголос, вона додає руці твердості.', 'Signed by the steward of your capital: this soldier has seen the war rolls, the mailbox and blood at home. Read aloud, it steadies the hand.'),
  ('The capital sets it before those who are no longer strangers. Eat it slowly: it is the most honest thing a crown will ever give you.', 'Столиця ставить це перед тими, хто їй уже не чужий. Їж повільно: чеснішого дарунка від корони не буде.', 'The capital sets it before those who are no longer strangers. Eat it slowly: it is the most honest thing a crown will ever give you.'),
  ('A plain medal with your name on it, struck once and never again. The steward polished it personally and will deny it.', 'Проста медаль із твоїм імʼям, викарбувана один раз і більше ніколи. Управитель особисто її начистив і буде це заперечувати.', 'A plain medal with your name on it, struck once and never again. The steward polished it personally and will deny it.'),
  ('It casts its guard aside and comes at you with everything it has left.', 'Воно відкидає захист і йде на тебе з усім, що в нього лишилося.', 'It casts its guard aside and comes at you with everything it has left.'),
  ('"You closed the door. Good. Now they come up through the floor." She pushes her lamp over to you. "Somebody always stops one floor too early. That is the whole of my science." Beat the guardian of the second floor. Varrow Landing comes next. No ship goes there from Ashcross, only from the capitals of the six kingdoms: the money for a border writ and for the ship lies under the lamp. She will be there before you.', '«Двері зачинено. Добре. Тепер вони лізуть крізь підлогу». Вона підсуває тобі свою лампу. «Хтось завжди спиняється на ярус раніше, ніж треба. Оце й уся моя наука». Здолай сторожа другого ярусу. Далі на черзі Варровська Пристань. З Попелохрестя кораблі туди не ходять, лише зі столиць шести королівств: гроші на прикордонну грамоту й на корабель лежать під лампою. Сама вона буде там раніше за тебе.', '"You closed the door. Good. Now they come up through the floor." She pushes her lamp over to you. "Somebody always stops one floor too early. That is the whole of my science." Beat the guardian of the second floor. Varrow Landing comes next. No ship goes there from Ashcross, only from the capitals of the six kingdoms: the money for a border writ and for the ship lies under the lamp. She will be there before you.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, '0350 migration'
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
