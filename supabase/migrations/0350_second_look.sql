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
