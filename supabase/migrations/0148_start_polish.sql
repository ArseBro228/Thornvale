-- v0.21.2: the new-player start, polished. Re-runnable.
--
-- * Leaving Hearthmoor Isle: only the Harbourmaster's ship leaves the isle, and only once. The last story quest,
--   "Passage off the isle", is the Harbourmaster's: you choose your banner at the harbour and sail at once to its
--   capital. No road or sea lane leaves the isle, and no ship goes back. Heroes from level 10 who skipped the story
--   may still board.
-- * Border writs: entering the lands of a kingdom that is not yours costs a writ of 100 gold per level (at least 600),
--   good for 24 hours in that kingdom. Ashcross, the Thornwild and your own kingdom are free, and so is the enemy of
--   a front you hold a war contract on.
-- * Keepsakes: story quests (and the steward's last first-days quest) give a unique keepsake that cannot be traded,
--   sold, mailed or dropped. Using it once gives skill tree (Thornweb) points or attribute points for good.
-- * Fixes in the story: the wreck now gives you something to wear for "Dry clothes", seven envoys (not five), the
--   market quest asks only for a sale, a new hero wakes on the shore instead of "the gate", and a banner quest that
--   could never be handed in (its giver stayed on the isle) is completed for everyone stuck with it.

-- ---------------------------------------------------------------------------------------------------------------
-- Keepsakes
create table if not exists public.story_relics (
  id text primary key,
  name text not null,
  flavor text not null,
  kind text not null check (kind in ('perk', 'stat')),
  amount int not null check (amount > 0),
  icon text not null default '📜',
  sort int not null default 0
);
create table if not exists public.character_relics (
  character_id uuid not null references public.characters(id) on delete cascade,
  relic_id text not null references public.story_relics(id),
  got_at timestamptz not null default now(),
  used_at timestamptz,
  primary key (character_id, relic_id)
);
alter table public.story_relics enable row level security;
alter table public.character_relics enable row level security;
revoke all on public.story_relics, public.character_relics from anon, authenticated;

alter table public.characters add column if not exists bonus_perk_points int not null default 0;
alter table public.quests add column if not exists reward_relic text references public.story_relics(id);

insert into public.story_relics (id, name, flavor, kind, amount, icon, sort) values
 ('relic_locket', 'Salt-Stained Locket', 'Washed up beside you from the wreck of the Gull. The portrait inside is too worn to know. Holding it, you remember why you got up off the sand.', 'stat', 2, '🧿', 1),
 ('relic_almanac', 'Miller''s Almanac', 'The Millbrook miller''s notes on the seasons, the stream and the thorns. Between the lines: how the Thorn moves, and how to move against it.', 'perk', 1, '📗', 2),
 ('relic_codex', 'Wren''s Codex of Vael', 'Sister Wren''s copy of the fall of Vael, from the Heartstone to the Accord of Ashes. Read it once and the old roads of the Thornweb open to you.', 'perk', 1, '📕', 3),
 ('relic_rootcharm', 'Mag''s Rootcharm', 'A knot of roots Old Mag tied while muttering. "Wear it till it falls apart, then you won''t need it." She is right.', 'stat', 2, '🌿', 4),
 ('relic_oathstone', 'Trainer''s Oathstone', 'A smooth grey stone your trainer pressed into your hand at the initiation. Every class hall has a heap of them, and every one is warm.', 'perk', 1, '🪨', 5),
 ('relic_heartwood', 'Briarsworn Heartwood', 'The living core cut from the Briarsworn assassin. Burned in a hearth, its smoke makes a body harder to kill.', 'stat', 3, '🪵', 6),
 ('relic_seal', 'Envoy''s Seal', 'The seal of the banner you chose, pressed into wax on the evening tide. It opens doors in the Thornweb that stay shut to strangers.', 'perk', 1, '🔏', 7),
 ('relic_commendation', 'Steward''s Commendation', 'Signed by the steward of your capital: this soldier has seen the war rolls, the mailbox and blood at home. Read aloud, it steadies the hand.', 'stat', 2, '📜', 8)
on conflict (id) do update set name = excluded.name, flavor = excluded.flavor, kind = excluded.kind, amount = excluded.amount,
  icon = excluded.icon, sort = excluded.sort;

update public.quests set reward_relic = v.relic from (values
  ('story_wreck', 'relic_locket'), ('story_mill', 'relic_almanac'), ('story_teller', 'relic_codex'),
  ('story_craft', 'relic_rootcharm'), ('story_calling', 'relic_oathstone'), ('story_moot', 'relic_heartwood'),
  ('story_banner', 'relic_seal')) v(q, relic)
 where quests.id = v.q;
update public.quests set reward_relic = 'relic_commendation' where id like 'first\_%\_3';

-- Grant a quest's keepsake (once per hero).
create or replace function public.relic_grant(cid uuid, p_relic text) returns void
language plpgsql security definer set search_path = public as $$
declare r public.story_relics;
begin
  select * into r from public.story_relics where id = p_relic;
  if r.id is null then return; end if;
  insert into public.character_relics (character_id, relic_id) values (cid, r.id) on conflict do nothing;
  if found then
    perform public.write_log(cid, 'level', format('You receive a keepsake: %s. Use it from your Hero page.', r.name));
  end if;
end $$;

-- Use a keepsake: once, for good.
create or replace function public.use_relic(p_relic text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); r public.story_relics; cr public.character_relics;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  select * into cr from public.character_relics where character_id = c.id and relic_id = p_relic for update;
  if cr.relic_id is null then raise exception 'You do not have that keepsake' using detail = public.err_ev('e_relic_missing', '[]'::jsonb); end if;
  if cr.used_at is not null then raise exception 'You already used that keepsake' using detail = public.err_ev('e_relic_used', '[]'::jsonb); end if;
  select * into r from public.story_relics where id = p_relic;
  update public.character_relics set used_at = now() where character_id = c.id and relic_id = p_relic;
  if r.kind = 'perk' then
    update public.characters set bonus_perk_points = bonus_perk_points + r.amount where id = c.id;
    perform public.write_log(c.id, 'level', format('You use %s: +%s Thornweb points.', r.name, r.amount));
  else
    update public.characters set stat_points = stat_points + r.amount where id = c.id;
    perform public.write_log(c.id, 'level', format('You use %s: +%s attribute points.', r.name, r.amount));
  end if;
  return jsonb_build_object('kind', r.kind, 'amount', r.amount);
end $$;
revoke execute on function public.use_relic(text) from public, anon;
grant execute on function public.use_relic(text) to authenticated;
revoke execute on function public.relic_grant(uuid, text) from public, anon, authenticated;

create or replace function public.my_relics(cid uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'flavor', r.flavor, 'kind', r.kind, 'amount', r.amount,
                                               'icon', r.icon, 'got_at', cr.got_at, 'used_at', cr.used_at) order by r.sort), '[]'::jsonb)
    from public.character_relics cr join public.story_relics r on r.id = cr.relic_id
   where cr.character_id = cid
$$;
revoke execute on function public.my_relics(uuid) from public, anon, authenticated;

-- Handing in a quest gives its keepsake.
create or replace function public.claim_quest(p_id text) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid := (select id from public.my_character()); rel text := (select reward_relic from public.quests where id = p_id);
begin
  perform public.claim_quest_v0206(p_id);
  if rel is not null then perform public.relic_grant(cid, rel); end if;   /* v0211 keepsakes */
  perform public.quest_state_check(cid);
end $$;
revoke execute on function public.claim_quest(text) from public, anon;
grant execute on function public.claim_quest(text) to authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- Patches (each checks whether it already ran).
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- Thornweb points from keepsakes count in the budget.
select pg_temp.patch('public.learn_perk_core(text)'::regprocedure,
  $a$budget := public.perk_points_total(c.level);$a$,
  $b$budget := public.perk_points_total(c.level) + c.bonus_perk_points;   /* v0211 keepsakes */$b$);
select pg_temp.patch('public.get_my_state()'::regprocedure,
  $a$'perk_points', public.perk_points_total(c.level) - public.perk_tree_spent(c.id, 'web'),$a$,
  $b$'perk_points', public.perk_points_total(c.level) + c.bonus_perk_points - public.perk_tree_spent(c.id, 'web'),
    'relics', public.my_relics(c.id),   /* v0211 keepsakes, border writs */
    'border_writs', coalesce((select jsonb_object_agg(w.side, w.until) from public.border_writs w where w.character_id = c.id and w.until > now()), '{}'::jsonb),
    'border_fee', public.border_fee(c.level),$b$);
-- Quest lists name the keepsake reward.
select pg_temp.patch('public.get_city_state_core()'::regprocedure,
  $a$'reward_qty', q.reward_qty,$a$,
  $b$'reward_qty', q.reward_qty, 'reward_relic', (select name from public.story_relics where id = q.reward_relic),$b$);
-- Keepsakes in the admin Localization tab.
select pg_temp.patch('public.admin_tr_content()'::regprocedure,
  $a$      union all select 'Hero & races', name, 'Race: ' || id from public.races$a$,
  $b$      union all select 'Items', name, 'Keepsake: ' || id from public.story_relics
      union all select 'Items', flavor, 'Keepsake: ' || name from public.story_relics
      union all select 'Hero & races', name, 'Race: ' || id from public.races$b$);
-- A new hero wakes on the shore of the isle.
select pg_temp.patch('public.create_character(text,text)'::regprocedure,
  $a$'You arrive at the gate of Hearthmoor with a cudgel and your name. The trainers in the class hall are looking for recruits.'$a$,
  $b$'You wake on the shore of Hearthmoor Isle with a cudgel and your name. Captain Brannoc waits for you at the Watch house.'$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Border writs
create table if not exists public.border_writs (
  character_id uuid not null references public.characters(id) on delete cascade,
  side text not null references public.sides(id),
  until timestamptz not null,
  primary key (character_id, side)
);
alter table public.border_writs enable row level security;
revoke all on public.border_writs from anon, authenticated;

create or replace function public.border_fee(lvl int) returns int
language sql immutable as $$ select greatest(600, 100 * greatest(1, lvl)) $$;

-- The kingdom whose writ this leg needs (null when it is free).
create or replace function public.border_due(cid uuid, p_from text, p_to text) returns text
language sql stable security definer set search_path = public as $$
  select r.side
    from public.regions r
    join public.sides s on s.id = r.side and s.kind = 'kingdom'
    join public.characters c on c.id = cid
   where r.id = p_to
     and r.side is distinct from c.side
     and r.side is distinct from (select f.side from public.regions f where f.id = p_from)
     and not exists (select 1 from public.border_writs w where w.character_id = cid and w.side = r.side and w.until > now())
     and not exists (select 1 from public.war_contracts wc join public.war_fronts f on f.id = wc.front
                      where wc.character_id = cid and wc.expires_at > now() and r.side in (f.a, f.b) and c.side in (f.a, f.b))
$$;

-- Legs that nobody may take: off the isle by road or lane, or back onto it.
create or replace function public.leg_block(p_from text, p_to text) returns text
language sql immutable as $$
  select case when public.on_isle(p_from) and not public.on_isle(p_to) then 'isle_out'
              when not public.on_isle(p_from) and public.on_isle(p_to) then 'isle_in' end
$$;

create or replace function public.leg_ok(cid uuid, p_to text) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; cur text;
begin
  select * into c from public.characters where id = cid;
  select region into cur from public.zones where id = c.location;
  if public.leg_block(cur, p_to) is not null then return false; end if;
  return public.border_due(cid, cur, p_to) is null or c.gold >= public.border_fee(c.level);
end $$;

do $$ begin
  if not exists (select 1 from pg_proc where proname = 'journey_leg_v0211') then
    alter function public.journey_leg(uuid, text, timestamptz) rename to journey_leg_v0211;
  end if;
end $$;
create or replace function public.journey_leg(cid uuid, p_region text, p_at timestamptz) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters; cur text; due text; fee int; sname text;
begin
  select * into c from public.characters where id = cid for update;
  select region into cur from public.zones where id = c.location;
  case public.leg_block(cur, p_region)
    when 'isle_out' then
      raise exception 'Only the Harbourmaster''s ship leaves Hearthmoor Isle' using detail = public.err_ev('e_isle_harbour_only', '[]'::jsonb);
    when 'isle_in' then
      raise exception 'No ship takes you back to Hearthmoor Isle' using detail = public.err_ev('e_no_ship_back', '[]'::jsonb);
    else null;
  end case;
  due := public.border_due(cid, cur, p_region);
  if due is not null then
    fee := public.border_fee(c.level);
    select name into sname from public.sides where id = due;
    if c.gold < fee then
      raise exception 'Entering % needs a border writ: % gold', sname, fee using detail = public.err_ev('e_border_writ', jsonb_build_array(sname, fee));
    end if;
    update public.characters set gold = gold - fee where id = cid;
    insert into public.border_writs (character_id, side, until) values (cid, due, now() + interval '24 hours')
    on conflict (character_id, side) do update set until = excluded.until;
    perform public.write_log(cid, 'info', format('You buy a border writ for %s: %s gold, good for 24 hours.', sname, fee));
  end if;
  return public.journey_leg_v0211(cid, p_region, p_at);
end $$;
revoke execute on function public.journey_leg(uuid, text, timestamptz), public.journey_leg_v0211(uuid, text, timestamptz),
  public.border_due(uuid, text, text), public.leg_ok(uuid, text) from public, anon, authenticated;

-- A planned route stops at a border it cannot pay for (offline too), instead of failing.
select pg_temp.patch('public.sync_core_v0166()'::regprocedure,
  $a$and exists (select 1 from public.regions r where r.id = c.route[1] and r.open) then$a$,
  $b$and exists (select 1 from public.regions r where r.id = c.route[1] and r.open) and public.leg_ok(c.id, c.route[1]) /* v0211 */ then$b$);

-- A route is checked whole before you set out: no leg off or onto the isle, and gold for every writ on the way.
create or replace function public.plan_route_check(cid uuid, p_regions text[]) returns void
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; cur text; nxt text; due text; dues text[] := '{}'; total int;
begin
  select * into c from public.characters where id = cid;
  select region into cur from public.zones where id = c.location;
  foreach nxt in array p_regions loop
    case public.leg_block(cur, nxt)
      when 'isle_out' then raise exception 'Only the Harbourmaster''s ship leaves Hearthmoor Isle' using detail = public.err_ev('e_isle_harbour_only', '[]'::jsonb);
      when 'isle_in' then raise exception 'No ship takes you back to Hearthmoor Isle' using detail = public.err_ev('e_no_ship_back', '[]'::jsonb);
      else null;
    end case;
    due := public.border_due(cid, cur, nxt);
    if due is not null and not (due = any(dues)) then dues := dues || due; end if;
    cur := nxt;
  end loop;
  total := cardinality(dues) * public.border_fee(c.level);
  if total > c.gold then
    raise exception 'This route crosses % border(s): the writs cost % gold', cardinality(dues), total
      using detail = public.err_ev('e_border_route', jsonb_build_array(cardinality(dues), total));
  end if;
end $$;
revoke execute on function public.plan_route_check(uuid, text[]) from public, anon, authenticated;
select pg_temp.patch('public.plan_route(text[])'::regprocedure,
  $a$  ends := public.journey_leg(c.id, p_regions[1], now());$a$,
  $b$  perform public.plan_route_check(c.id, p_regions);   /* v0211 */
  ends := public.journey_leg(c.id, p_regions[1], now());$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- The harbour of Hearthmoor and the Harbourmaster.
insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort, station)
values ('hm_harbour', 'hearthmoor', 'Harbour', 'quests', 'harbourmaster', 'town', 1, 13,
        'The only way off the isle. Envoy ships wait at the quay for heroes who have chosen a banner; none of them come back.', 0, null)
on conflict (id) do update set name = excluded.name, kind = excluded.kind, npc = excluded.npc, blurb = excluded.blurb;

-- Story text fixes.
update public.quests set reward_item = 'shop_light_chest_1',
  intro = 'You wake on wet sand with salt in your mouth. The Gull, a refugee ship from the mainland, broke apart in a thorn storm last night, and you are the only one the sea gave back. A scarred man in a Watch cloak hauls you up. "Captain Brannoc, Hearthmoor Watch. Rats are already at the wreck. Show me you can hold a blade, and I will show you a fire." Walk to Mossy Hollow on the map and win your first fights: attack, guard when it hurts, and take what they drop. Whatever the rats leave of the cargo is yours.'
 where id = 'story_wreck';
update public.quests set
  intro = '"You cannot face the Thorn in a wet shirt." A jerkin from the Gull''s cargo washed up with you. Open your bag on the Hero page and put it on, and keep your bandages on your belt: the belt is what you reach for in a fight.'
 where id = 'story_clothes';
update public.quests set
  intro = '"Hearthmoor feeds whoever stands a watch." The captain sends you to the market. The Junk Dealer buys anything, even salt-soaked trinkets. Sell something to the Junk Dealer or at a shop.'
 where id = 'story_market';
update public.quests set
  intro = 'Seven ships dock in one morning: Kaldmark longships, a black-sailed Duskmere hulk, a Sunreach galley, a Varnholt ore barge, a living Covenant boat, a Valdremar warship and an Ashcross cutter. The Hearth Moot, the first meeting of all the powers in forty years, is called to forge a truce against the Thorn. Each envoy wants to see what you are made of: fight a friendly duel, send a letter or a parcel by mail, upgrade a weapon at the Smith, or hire a companion at the tavern. Do any two.'
 where id = 'story_envoys';
update public.quests set
  intro = 'The Moot opens in the Watch hall, and the thorns open with it: briars burst through the floor and a Briarsworn assassin strikes at the envoys, then flees into Mossy Hollow. Hunt it down. If it is too strong for you alone, press Call for help in the fight, or join another hero''s fight from the area. On the body lie tokens that each envoy reads as proof against a rival, and the truce dies before it is signed. "The Watch cannot keep you," Brannoc says. "When you are ready, go down to the harbour."'
 where id = 'story_moot';
update public.quests set npc = 'harbourmaster', title = 'Passage off the isle',
  intro = 'Old Osric Harrow has run the harbour of Hearthmoor for thirty years. "Every envoy''s ship leaves on the evening tide, and there is a berth on each for a hero who has stood in the Moot. Choose the side you will serve: one of the six crowns, or the free city of Ashcross. You sail at once and land at the docks of its capital. Mark me: no ship comes back for you, and the lands of the other crowns charge strangers dearly at the border." Take the passage, then choose your banner here at the harbour.'
 where id = 'story_banner';

-- Heroes who chose a banner before this update are stuck with "Choose a banner" ready but no one to hand it to
-- (the Captain stays on the isle): finish it for them, with its reward.
do $$
declare r record;
begin
  for r in select cq.character_id cid, q.* from public.character_quests cq join public.quests q on q.id = cq.quest_id
            where cq.quest_id = 'story_banner' and cq.status in ('active', 'ready')
              and exists (select 1 from public.characters c where c.id = cq.character_id and c.side is not null)
  loop
    update public.character_quests set status = 'claimed', claimed_at = now(), times_done = times_done + 1
     where character_id = r.cid and quest_id = 'story_banner';
    update public.characters set gold = gold + r.reward_gold where id = r.cid;
    perform public.write_log(r.cid, 'level', format('Quest done: %s. Reward: %s.', r.title, array_to_string(array[format('%s gold', r.reward_gold), format('%s XP', r.reward_xp)], ', ')));
    perform public.give_xp(r.cid, r.reward_xp);
    perform public.relic_grant(r.cid, 'relic_seal');
  end loop;
end $$;

-- Story quests already handed in give their keepsakes too.
insert into public.character_relics (character_id, relic_id)
select cq.character_id, q.reward_relic from public.character_quests cq join public.quests q on q.id = cq.quest_id
 where q.reward_relic is not null and cq.times_done > 0
on conflict do nothing;

-- Choosing a banner on the isle happens at the harbour, after the Moot, and completes the Harbourmaster's quest.
create or replace function public.choose_side(p_side text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character(); s public.sides; isle boolean;
begin
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if c.side is not null then raise exception 'You already chose your side' using detail = public.err_ev('e_side_already_chosen', '[]'::jsonb); end if;
  select * into s from public.sides where id = p_side;
  if s.id is null then raise exception 'There is no such side' using detail = public.err_ev('e_unknown_side', '[]'::jsonb); end if;
  if c.level < 6 then   /* v0207 story */
    raise exception 'Finish the story on Hearthmoor Isle first: a banner is chosen at level 6' using detail = public.err_ev('e_side_story_first', '[]'::jsonb);
  end if;
  perform public.city_settle(c.id);
  select * into c from public.characters where id = c.id;
  isle := public.on_isle((select region from public.zones where id = c.location));
  if isle then   /* v0211 the harbour */
    if c.location <> 'hearthmoor' or c.city_spot is distinct from 'hm_harbour' then
      raise exception 'Ships leave only from the harbour of Hearthmoor: talk to the Harbourmaster there' using detail = public.err_ev('e_side_at_harbour', '[]'::jsonb);
    end if;
    if c.action is not null then raise exception '%', public.busy_why(c); end if;
    if c.level < 10 and not exists (select 1 from public.character_quests where character_id = c.id and quest_id = 'story_moot' and times_done > 0) then
      raise exception 'The Harbourmaster takes no one aboard before the Hearth Moot is over' using detail = public.err_ev('e_harbour_after_moot', '[]'::jsonb);
    end if;
  end if;
  perform public.side_set(c, s.id);
  perform public.quest_state_check(c.id);
  if isle then
    if exists (select 1 from public.character_quests where character_id = c.id and quest_id = 'story_banner' and status = 'ready') then
      perform public.claim_quest('story_banner');
    end if;
    update public.characters set location = z.id, city_spot = null, walk_to = null, walk_route = '{}', route = '{}',
           discovered = array(select distinct unnest(discovered || array[z.id]))
      from public.zones z where z.name = s.capital and z.city and characters.id = c.id;
    perform public.write_log(c.id, 'info', format('Your ship leaves Hearthmoor on the evening tide and lands you at the docks of %s.', s.capital));
  end if;
  perform public.write_log(c.id, 'info', case when s.kind = 'neutral' then format('You swore to no crown. You are a free citizen of %s.', s.name)
                                         else format('You swore your oath to %s.', s.name) end);
end $$;
revoke execute on function public.choose_side(text) from public, anon;
grant execute on function public.choose_side(text) to authenticated;
