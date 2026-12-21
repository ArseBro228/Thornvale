-- v0.33.1: war score, peace terms, Glory and guild stars, stage 4 of the war and diplomacy design (Arsen, 2026-12-21).
-- Re-runnable.
--
-- * War score: each side of an open war earns points. A claimed land taken in a siege +40 to the attackers, a siege
--   beaten off +25 to the defenders, +5 to the defenders for each claimed land they still hold at the end of each war
--   day, +1 for each enemy hero beaten in the field (at most 15 a day per side; nothing for beating a hero 10 or more
--   levels below you). The last events show on the war page.
-- * Peace terms: a peace offer may carry terms: gold one side pays the other, one claimed land the paying side holds
--   handed over, and a pact of 3 or 7 days after the truce. The other side accepts the terms as written, or answers
--   with its own terms (a counter-offer). Peace without terms is a draw.
-- * Enforced terms: a side 100 points ahead may end the war on its own terms: 20% of the loser's treasury. 150 points
--   ahead it may also take one claimed land the loser holds.
-- * At the 7 day limit the side with more points wins. A war ended for unpaid upkeep is won by the defenders.
-- * Glory (Arsen 17:37 UTC: "Guild with many success battles and wars will get stars for that"): siege won 3, siege
--   held 2, ruler or crown land taken 1, war won 10, defenders who kept every claim 6, ally on the winning side 4.
--   Halved when the enemy side has under half your heroes, nothing under a quarter. Glory fades 10% a month.
--   Stars at 10, 30, 75, 150 and 300 Glory. Stars are a mark of honour (Guild Hall upgrades come in a later stage).
-- * Guild ladder: guilds by Glory, with wars won and lost, sieges won and held, pacts kept and broken.
-- Player RPCs: war_peace(p_war, p_terms), war_enforce(p_war, p_land), guild_ladder().
-- Helpers: war_score_add, glory_add, guild_stars, war_field_kill, war_siege_done, war_terms.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('war_pts_siege', 40, 'war score: attackers take a claimed land in a siege'),
  ('war_pts_held', 25, 'war score: defenders beat off a siege of a claimed land'),
  ('war_pts_day', 5, 'war score: defenders, per claimed land still held at the end of each war day'),
  ('war_pts_kill', 1, 'war score: an enemy hero beaten in the field'),
  ('war_kill_cap', 15, 'war score: most field kills a side scores in a day'),
  ('war_kill_gap', 10, 'war score: no points for beating a hero this many levels below you'),
  ('war_enforce_lead', 100, 'war score: lead needed to enforce terms (tribute)'),
  ('war_enforce_land_lead', 150, 'war score: lead needed to also take a claimed land'),
  ('war_enforce_gold_pct', 0.2, 'war score: share of the loser''s treasury taken by enforced terms'),
  ('glory_siege', 3, 'glory: a siege won against a guild'),
  ('glory_held', 2, 'glory: a siege held against a guild'),
  ('glory_crown', 1, 'glory: a ruler or crown land taken'),
  ('glory_war', 10, 'glory: a war won (the leading guild of the winning side)'),
  ('glory_defend', 6, 'glory: defenders who kept every claimed land through an open war'),
  ('glory_ally', 4, 'glory: an ally on the winning side'),
  ('glory_fade', 0.9, 'glory: kept each month (fades 10%)'),
  ('star_1', 10, 'guild stars: Glory for the 1st star'),
  ('star_2', 30, 'guild stars: Glory for the 2nd star'),
  ('star_3', 75, 'guild stars: Glory for the 3rd star'),
  ('star_4', 150, 'guild stars: Glory for the 4th star'),
  ('star_5', 300, 'guild stars: Glory for the 5th star')
on conflict (key) do nothing;

alter table public.guild_wars add column if not exists score_a int not null default 0;
alter table public.guild_wars add column if not exists score_d int not null default 0;
alter table public.guild_wars add column if not exists winner text check (winner in ('a', 'd'));
alter table public.guild_wars add column if not exists held_days int not null default 0;
alter table public.guild_wars add column if not exists peace_terms jsonb;

alter table public.guilds add column if not exists glory numeric not null default 0;
alter table public.guilds add column if not exists glory_month date not null default date_trunc('month', now())::date;
alter table public.guilds add column if not exists wars_won int not null default 0;
alter table public.guilds add column if not exists wars_lost int not null default 0;
alter table public.guilds add column if not exists sieges_won int not null default 0;
alter table public.guilds add column if not exists sieges_held int not null default 0;
alter table public.guilds add column if not exists pacts_kept int not null default 0;
alter table public.guilds add column if not exists pacts_broken int not null default 0;
create index if not exists guilds_glory on public.guilds (glory desc) where glory > 0;

-- What earned points in a war; data holds names and numbers, the client writes the line.
create table if not exists public.war_events (
  id bigserial primary key,
  war_id bigint not null references public.guild_wars(id) on delete cascade,
  at timestamptz not null default now(),
  side text not null check (side in ('a', 'd')),
  kind text not null,
  pts int not null default 0,
  data jsonb not null default '{}'::jsonb
);
create index if not exists war_events_war on public.war_events (war_id, id desc);
alter table public.war_events enable row level security;
revoke all on public.war_events from anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.guild_stars(p_glory numeric) returns int
language plpgsql stable security definer set search_path = public as $$
declare n int := 0; i int;
begin
  for i in 1..5 loop
    if coalesce(p_glory, 0) >= public.ct('star_' || i) then n := i; end if;
  end loop;
  return n;
end $$;

-- Adds Glory to a guild; halved when the enemy side has under half its heroes, none under a quarter.
-- Returns what was given.
create or replace function public.glory_add(p_guild uuid, p_pts numeric, p_enemy uuid) returns numeric
language plpgsql security definer set search_path = public as $$
declare mine int; theirs int; pts numeric := p_pts; s0 int; s1 int; g public.guilds;
begin
  if p_guild is null or coalesce(p_pts, 0) <= 0 then return 0; end if;
  if p_enemy is not null then
    mine := public.war_side_heroes(p_guild);
    theirs := public.war_side_heroes(p_enemy);
    if theirs * 4 < mine then pts := 0;
    elsif theirs * 2 < mine then pts := pts / 2; end if;
  end if;
  if pts <= 0 then return 0; end if;
  select * into g from public.guilds where id = p_guild for update;
  if g.id is null then return 0; end if;
  s0 := public.guild_stars(g.glory);
  update public.guilds set glory = glory + pts where id = g.id returning * into g;
  s1 := public.guild_stars(g.glory);
  perform public.guild_note(g.id, format('Our guild gains %s Glory.', pts));
  if s1 > s0 then
    perform public.system_chat(format('%s [%s] has risen to %s stars of Glory!', g.name, g.tag, s1));
  end if;
  return pts;
end $$;

-- Adds points to one side of a war and records why.
create or replace function public.war_score_add(p_war bigint, p_side text, p_kind text, p_pts int, p_data jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_side = 'a' then update public.guild_wars set score_a = score_a + p_pts where id = p_war;
  else update public.guild_wars set score_d = score_d + p_pts where id = p_war; end if;
  insert into public.war_events (war_id, side, kind, pts, data) values (p_war, p_side, p_kind, p_pts, coalesce(p_data, '{}'::jsonb));
end $$;

-- A hero beat another in the field: a point for the winner's side when they fight an open war.
create or replace function public.war_field_kill(p_w uuid, p_l uuid) returns void
language plpgsql security definer set search_path = public as $$
declare w public.characters; l public.characters; gw uuid; gl uuid; v_war bigint; v_side text;
begin
  if not public.war_foes(p_w, p_l) then return; end if;
  select * into w from public.characters where id = p_w;
  select * into l from public.characters where id = p_l;
  if l.level <= w.level - public.ct('war_kill_gap') then return; end if;
  select guild_id into gw from public.guild_members where character_id = w.id;
  select guild_id into gl from public.guild_members where character_id = l.id;
  select ww.id, x.side into v_war, v_side from public.guild_wars ww
    join public.war_sides x on x.war_id = ww.id and x.guild_id = gw and x.joined_at is not null
    join public.war_sides y on y.war_id = ww.id and y.guild_id = gl and y.joined_at is not null and y.side <> x.side
   where ww.status = 'open' order by ww.id limit 1;
  if v_war is null then return; end if;
  if (select count(*) from public.war_events where war_id = v_war and side = v_side and kind = 'kill'
         and at >= date_trunc('day', now())) >= public.ct('war_kill_cap') then return; end if;
  perform public.war_score_add(v_war, v_side, 'kill', public.ct('war_pts_kill')::int,
                               jsonb_build_object('winner', w.name, 'loser', l.name));
end $$;

-- A siege ended: war score, Glory and the guilds' records.
create or replace function public.war_siege_done(p_siege bigint, p_won boolean) returns void
language plpgsql security definer set search_path = public as $$
declare s public.sieges; d uuid; war bigint; land text;
begin
  select * into s from public.sieges where id = p_siege;
  if s.id is null or s.attacker is null then return; end if;
  select name into land from public.regions where id = s.region;
  if s.defender_kind = 'guild' and exists (select 1 from public.guilds where id::text = s.defender_ref) then
    d := s.defender_ref::uuid;
    select w.id into war from public.guild_wars w
      join public.war_sides x on x.war_id = w.id and x.guild_id = s.attacker and x.side = 'a' and x.joined_at is not null
     where w.status = 'open' and w.defender = d and s.region = any (w.claims)
     order by w.id limit 1;
    if p_won then
      update public.guilds set sieges_won = sieges_won + 1 where id = s.attacker;
      if war is not null then perform public.war_score_add(war, 'a', 'siege_won', public.ct('war_pts_siege')::int, jsonb_build_object('land', land)); end if;
      perform public.glory_add(s.attacker, public.ct('glory_siege'), d);
    else
      update public.guilds set sieges_held = sieges_held + 1 where id = d;
      if war is not null then perform public.war_score_add(war, 'd', 'siege_held', public.ct('war_pts_held')::int, jsonb_build_object('land', land)); end if;
      perform public.glory_add(d, public.ct('glory_held'), s.attacker);
    end if;
  elsif p_won then
    update public.guilds set sieges_won = sieges_won + 1 where id = s.attacker;
    perform public.glory_add(s.attacker, public.ct('glory_crown'), null);
  end if;
end $$;

-- Checks peace terms against the war and returns them tidied: gold, payer ('a' or 'd'), land, pact_days.
create or replace function public.war_terms(w public.guild_wars, p jsonb) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare gold bigint := 0; payer text; land text; pact int := 0; holder uuid;
begin
  if p is null or p = 'null'::jsonb then return null; end if;
  gold := greatest(0, coalesce((p ->> 'gold')::bigint, 0));
  payer := nullif(p ->> 'payer', '');
  land := nullif(p ->> 'land', '');
  pact := coalesce((p ->> 'pact_days')::int, 0);
  if gold > 1000000000 then gold := 1000000000; end if;
  if pact not in (0, 3, 7) then
    raise exception 'A pact after the war lasts 3 or 7 days' using detail = public.err_ev('e_war_terms_pact', '[]'::jsonb);
  end if;
  if (gold > 0 or land is not null) and payer is distinct from 'a' and payer is distinct from 'd' then
    raise exception 'Say which side pays' using detail = public.err_ev('e_war_terms_payer', '[]'::jsonb);
  end if;
  if land is not null then
    holder := case when payer = 'a' then w.attacker else w.defender end;
    if not (land = any (w.claims)) or not exists (select 1 from public.regions r where r.id = land and r.owner_kind = 'guild' and r.owner_ref = holder::text) then
      raise exception 'Only a claimed land the paying side holds can be handed over'
        using detail = public.err_ev('e_war_terms_land', '[]'::jsonb);
    end if;
  end if;
  if gold = 0 and land is null then payer := null; end if;
  if gold = 0 and land is null and pact = 0 then return null; end if;
  return jsonb_build_object('gold', gold, 'payer', payer, 'land', land, 'pact_days', pact);
end $$;

-- Pays gold and hands a land from the paying side to the other. Returns what moved.
create or replace function public.war_pay(w public.guild_wars, p_payer text, p_gold bigint, p_land text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare from_g uuid := case when p_payer = 'a' then w.attacker else w.defender end;
  to_g uuid := case when p_payer = 'a' then w.defender else w.attacker end; paid bigint := 0; lname text;
begin
  if coalesce(p_gold, 0) > 0 then
    select least(treasury, p_gold) into paid from public.guilds where id = from_g for update;
    paid := coalesce(paid, 0);
    update public.guilds set treasury = treasury - paid where id = from_g;
    update public.guilds set treasury = treasury + paid where id = to_g;
  end if;
  if p_land is not null and exists (select 1 from public.regions where id = p_land and owner_kind = 'guild' and owner_ref = from_g::text) then
    select name into lname from public.regions where id = p_land;
    update public.settlements set soldiers = 0 where region = p_land and soldiers > 0;
    perform public.land_set_owner(p_land, to_g);
  end if;
  return jsonb_build_object('gold', paid, 'land', lname);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Ending a war now gives Glory
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.war_end(p_war bigint, p_result text) returns void
language plpgsql security definer set search_path = public as $$
declare w public.guild_wars; ga public.guilds; gd public.guilds; h int := public.ct('war_truce_hours')::int; msg text;
  win text; lead_g uuid; lose_g uuid; al record;
begin
  update public.guild_wars set status = 'ended', result = p_result, ended_at = now(), peace_from = null, peace_at = null
   where id = p_war and status <> 'ended' returning * into w;
  if w.id is null then return; end if;
  select * into ga from public.guilds where id = w.attacker;
  select * into gd from public.guilds where id = w.defender;
  win := case p_result
    when 'time' then case when w.score_a > w.score_d then 'a' when w.score_d > w.score_a then 'd' end
    when 'unpaid' then 'd'
    when 'called_off' then null
    else w.winner end;
  update public.guild_wars set winner = win where id = w.id;
  insert into public.guild_truces (a, b, until)
    select least(x.guild_id, y.guild_id), greatest(x.guild_id, y.guild_id), now() + make_interval(hours => h)
      from public.war_sides x join public.war_sides y on y.war_id = x.war_id and y.side <> x.side
     where x.war_id = w.id and x.side = 'a' and x.joined_at is not null and y.joined_at is not null
  on conflict (a, b) do update set until = greatest(public.guild_truces.until, excluded.until);
  msg := case p_result
    when 'peace' then format('The war between %s [%s] and %s [%s] has ended in peace. A truce of %s hours begins.', ga.name, ga.tag, gd.name, gd.tag, h)
    when 'time' then format('The war between %s [%s] and %s [%s] has run its 7 days and ended. A truce of %s hours begins.', ga.name, ga.tag, gd.name, gd.tag, h)
    when 'called_off' then format('%s [%s] has called off its war on %s [%s]. A truce of %s hours begins.', ga.name, ga.tag, gd.name, gd.tag, h)
    when 'enforced' then format('%s [%s] has won the war against %s [%s] and enforced its terms. A truce of %s hours begins.',
                                case when win = 'a' then ga.name else gd.name end, case when win = 'a' then ga.tag else gd.tag end,
                                case when win = 'a' then gd.name else ga.name end, case when win = 'a' then gd.tag else ga.tag end, h)
    else format('%s [%s] could not pay for its war on %s [%s], and the war has ended. A truce of %s hours begins.', ga.name, ga.tag, gd.name, gd.tag, h) end;
  perform public.guild_note(s.guild_id, msg) from public.war_sides s where s.war_id = w.id and s.joined_at is not null;
  perform public.system_chat(msg);
  -- Victory: Glory and the record.
  if win is not null and p_result <> 'called_off' then
    lead_g := case when win = 'a' then w.attacker else w.defender end;
    lose_g := case when win = 'a' then w.defender else w.attacker end;
    update public.guilds set wars_won = wars_won + 1 where id = lead_g;
    update public.guilds set wars_lost = wars_lost + 1 where id = lose_g;
    if p_result <> 'peace' or w.opens_at <= now() then
      perform public.system_chat(format('%s [%s] has won the war against %s [%s] (%s to %s).',
        case when win = 'a' then ga.name else gd.name end, case when win = 'a' then ga.tag else gd.tag end,
        case when win = 'a' then gd.name else ga.name end, case when win = 'a' then gd.tag else ga.tag end,
        greatest(w.score_a, w.score_d), least(w.score_a, w.score_d)));
    end if;
    perform public.glory_add(lead_g, public.ct('glory_war'), lose_g);
    for al in select s.guild_id from public.war_sides s where s.war_id = w.id and s.side = win and s.joined_at is not null and s.guild_id <> lead_g loop
      perform public.glory_add(al.guild_id, public.ct('glory_ally'), lose_g);
    end loop;
  end if;
  -- Defenders who kept every claim through an open war.
  if p_result <> 'called_off' and w.opens_at <= now()
     and not exists (select 1 from unnest(w.claims) c
                      where not exists (select 1 from public.regions r where r.id = c and r.owner_kind = 'guild' and r.owner_ref = w.defender::text)) then
    perform public.glory_add(w.defender, public.ct('glory_defend'), w.attacker);
  end if;
  delete from public.war_sides where war_id = w.id and joined_at is null;
end $$;

-- Opens wars, takes upkeep, scores held lands each war day, ends wars past their time, fades Glory monthly.
create or replace function public.war_settle() returns void
language plpgsql security definer set search_path = public as $$
declare w public.guild_wars; ga public.guilds; gd public.guilds; due int; up bigint := public.ct('war_upkeep')::bigint;
  days int; held int; mon date := date_trunc('month', now())::date;
begin
  if exists (select 1 from public.guilds where glory_month < mon) then
    update public.guilds
       set glory = round(glory * power(public.ct('glory_fade'), (extract(year from age(mon, glory_month)) * 12 + extract(month from age(mon, glory_month)))::int), 2),
           glory_month = mon
     where glory_month < mon;
  end if;
  if not exists (select 1 from public.guild_wars where status <> 'ended') then
    delete from public.guild_truces where until <= now();
    return;
  end if;
  for w in select * from public.guild_wars where status = 'mobilising' and opens_at <= now() for update skip locked loop
    update public.guild_wars set status = 'open' where id = w.id;
    delete from public.war_sides where war_id = w.id and joined_at is null;
    select * into ga from public.guilds where id = w.attacker;
    select * into gd from public.guilds where id = w.defender;
    perform public.guild_note(s.guild_id, format('The war between %s [%s] and %s [%s] is open! Their heroes may be fought anywhere outside the cities.',
              ga.name, ga.tag, gd.name, gd.tag))
       from public.war_sides s where s.war_id = w.id;
    perform public.system_chat(format('War! %s [%s] and %s [%s] are now at war.', ga.name, ga.tag, gd.name, gd.tag));
  end loop;
  for w in select * from public.guild_wars where status = 'open' for update skip locked loop
    -- Each full war day, the defenders score for every claimed land they still hold.
    days := least(public.ct('war_days')::int, floor(extract(epoch from least(now(), w.ends_at) - w.opens_at) / 86400)::int);
    while w.held_days < days loop
      w.held_days := w.held_days + 1;
      select count(*) into held from unnest(w.claims) c
       where exists (select 1 from public.regions r where r.id = c and r.owner_kind = 'guild' and r.owner_ref = w.defender::text);
      update public.guild_wars set held_days = w.held_days where id = w.id;
      if held > 0 then
        perform public.war_score_add(w.id, 'd', 'held', held * public.ct('war_pts_day')::int, jsonb_build_object('lands', held, 'day', w.held_days));
      end if;
    end loop;
    if w.ends_at <= now() then
      perform public.war_end(w.id, 'time');
      continue;
    end if;
    due := least(public.ct('war_days')::int - 1, floor(extract(epoch from now() - w.opens_at) / 86400)::int);
    while w.upkeep_days < due loop
      update public.guilds set treasury = treasury - up where id = w.attacker and treasury >= up;
      if not found then
        perform public.war_end(w.id, 'unpaid');
        exit;
      end if;
      w.upkeep_days := w.upkeep_days + 1;
      update public.guild_wars set upkeep_days = w.upkeep_days where id = w.id;
      perform public.guild_note(w.attacker, format('War upkeep paid: %s gold from the treasury.', up));
    end loop;
  end loop;
  delete from public.guild_truces where until <= now();
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- Peace with terms, enforced terms
-- ---------------------------------------------------------------------------------------------------------------
drop function if exists public.war_peace(bigint);

-- Offers peace (with terms or none), answers their offer with other terms, or accepts their offer (no terms given).
create or replace function public.war_peace(p_war bigint, p_terms jsonb default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.guild_members; w public.guild_wars; g public.guilds; other uuid; o public.guilds; t jsonb; counter boolean;
begin
  perform public.war_settle();
  m := public.guild_require('leader');
  select * into w from public.guild_wars where id = p_war and m.guild_id in (attacker, defender) and status <> 'ended' for update;
  if w.id is null then raise exception 'That war is over' using detail = public.err_ev('e_war_gone', '[]'::jsonb); end if;
  other := case when w.attacker = m.guild_id then w.defender else w.attacker end;
  if w.peace_from = other and (p_terms is null or p_terms = 'null'::jsonb) then
    perform public.war_peace_answer(p_war, true);
    return jsonb_build_object('ended', true);
  end if;
  t := public.war_terms(w, p_terms);
  counter := w.peace_from = other;
  if w.peace_from = m.guild_id and t is not distinct from w.peace_terms then return jsonb_build_object('offered', true); end if;
  update public.guild_wars set peace_from = m.guild_id, peace_at = now(), peace_terms = t where id = w.id;
  select * into g from public.guilds where id = m.guild_id;
  select * into o from public.guilds where id = other;
  if counter then
    perform public.guild_note(other, format('%s [%s] answers our peace offer with other terms. Our leader can see them on the Diplomacy page.', g.name, g.tag));
  else
    perform public.guild_note(other, format('%s [%s] offers peace. Our leader can accept it on the Diplomacy page.', g.name, g.tag));
  end if;
  perform public.guild_note(g.id, format('We offered peace to %s [%s].', o.name, o.tag));
  return jsonb_build_object('offered', true);
end $$;

-- Accepts or turns down the peace the other side offered, with its terms. Peace before the war opens gives the
-- attacker half back.
create or replace function public.war_peace_answer(p_war bigint, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members; w public.guild_wars; g public.guilds; back bigint; t jsonb; paid jsonb; win text;
begin
  m := public.guild_require('leader');
  select * into w from public.guild_wars where id = p_war and m.guild_id in (attacker, defender) and status <> 'ended' for update;
  if w.id is null or w.peace_from is null or w.peace_from = m.guild_id then
    raise exception 'There is no peace offer to answer' using detail = public.err_ev('e_war_no_peace', '[]'::jsonb);
  end if;
  select * into g from public.guilds where id = m.guild_id;
  if not p_accept then
    update public.guild_wars set peace_from = null, peace_at = null, peace_terms = null where id = w.id;
    perform public.guild_note(w.peace_from, format('%s [%s] turned down our peace offer.', g.name, g.tag));
    return;
  end if;
  if w.status = 'mobilising' then
    back := w.cost / 2;
    update public.guilds set treasury = treasury + back where id = w.attacker;
    perform public.guild_note(w.attacker, format('Peace before the war opened: %s gold back to the treasury.', back));
  end if;
  t := w.peace_terms;
  if t is not null and (t ->> 'payer') is not null then
    paid := public.war_pay(w, t ->> 'payer', (t ->> 'gold')::bigint, t ->> 'land');
    win := case when t ->> 'payer' = 'a' then 'd' else 'a' end;
    update public.guild_wars set winner = win where id = w.id;
    insert into public.war_events (war_id, side, kind, pts, data) values (w.id, win, 'terms', 0, paid);
    if (paid ->> 'gold')::bigint > 0 then
      perform public.guild_note(case when win = 'a' then w.attacker else w.defender end, format('Peace terms: we receive %s gold.', paid ->> 'gold'));
      perform public.guild_note(case when win = 'a' then w.defender else w.attacker end, format('Peace terms: we pay %s gold.', paid ->> 'gold'));
    end if;
    if paid ->> 'land' is not null then
      perform public.system_chat(format('By the peace terms, %s passes to %s [%s].', paid ->> 'land',
        (select name from public.guilds where id = case when win = 'a' then w.attacker else w.defender end),
        (select tag from public.guilds where id = case when win = 'a' then w.attacker else w.defender end)));
    end if;
  end if;
  perform public.war_end(w.id, 'peace');
  if coalesce((t ->> 'pact_days')::int, 0) > 0 then
    insert into public.guild_pacts (a, b, ends_at)
    values (least(w.attacker, w.defender), greatest(w.attacker, w.defender), now() + make_interval(days => (t ->> 'pact_days')::int))
    on conflict (a, b) do update set ends_at = excluded.ends_at;
    perform public.guild_note(x, format('Peace terms: a pact of %s days begins.', (t ->> 'pact_days')::int)) from unnest(array[w.attacker, w.defender]) x;
  end if;
end $$;

-- A side far enough ahead ends the war on its own terms: tribute, and a claimed land at a bigger lead.
create or replace function public.war_enforce(p_war bigint, p_land text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.guild_members; w public.guild_wars; side text; lead int; loser uuid; gold bigint; paid jsonb;
begin
  perform public.war_settle();
  m := public.guild_require('leader');
  select * into w from public.guild_wars where id = p_war and m.guild_id in (attacker, defender) and status <> 'ended' for update;
  if w.id is null then raise exception 'That war is over' using detail = public.err_ev('e_war_gone', '[]'::jsonb); end if;
  if w.status <> 'open' then
    raise exception 'Terms can be enforced only while the war is open' using detail = public.err_ev('e_war_not_open', '[]'::jsonb);
  end if;
  side := case when w.attacker = m.guild_id then 'a' else 'd' end;
  lead := case when side = 'a' then w.score_a - w.score_d else w.score_d - w.score_a end;
  if lead < public.ct('war_enforce_lead') then
    raise exception 'You need a lead of % points to enforce terms', public.ct('war_enforce_lead')::int
      using detail = public.err_ev('e_war_lead', jsonb_build_array(public.ct('war_enforce_lead')::int));
  end if;
  loser := case when side = 'a' then w.defender else w.attacker end;
  p_land := nullif(p_land, '');
  if p_land is not null then
    if lead < public.ct('war_enforce_land_lead') then
      raise exception 'Taking a land needs a lead of % points', public.ct('war_enforce_land_lead')::int
        using detail = public.err_ev('e_war_land_lead', jsonb_build_array(public.ct('war_enforce_land_lead')::int));
    end if;
    if not (p_land = any (w.claims)) or not exists (select 1 from public.regions where id = p_land and owner_kind = 'guild' and owner_ref = loser::text) then
      raise exception 'Only a claimed land the paying side holds can be handed over' using detail = public.err_ev('e_war_terms_land', '[]'::jsonb);
    end if;
  end if;
  select floor(treasury * public.ct('war_enforce_gold_pct'))::bigint into gold from public.guilds where id = loser;
  paid := public.war_pay(w, case when side = 'a' then 'd' else 'a' end, gold, p_land);
  update public.guild_wars set winner = side where id = w.id;
  insert into public.war_events (war_id, side, kind, pts, data) values (w.id, side, 'enforced', 0, paid);
  perform public.guild_note(m.guild_id, format('Terms enforced: we take %s gold.', paid ->> 'gold'));
  perform public.guild_note(loser, format('Terms enforced on us: we pay %s gold.', paid ->> 'gold'));
  if paid ->> 'land' is not null then
    perform public.system_chat(format('By the enforced terms, %s passes to %s [%s].', paid ->> 'land',
      (select name from public.guilds where id = m.guild_id), (select tag from public.guilds where id = m.guild_id)));
  end if;
  perform public.war_end(w.id, 'enforced');
  return paid;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- What the pages show
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.war_json(w public.guild_wars, me uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', w.id, 'status', w.status, 'result', w.result,
    'declared_at', w.declared_at, 'opens_at', w.opens_at, 'ends_at', w.ends_at, 'ended_at', w.ended_at, 'cost', w.cost,
    'attacker', w.attacker, 'defender', w.defender, 'peace_from', w.peace_from, 'peace_at', w.peace_at,
    'peace_terms', w.peace_terms, 'score_a', w.score_a, 'score_d', w.score_d, 'winner', w.winner,
    'my_side', (select s.side from public.war_sides s where s.war_id = w.id and s.guild_id = me),
    'my_joined', (select s.joined_at is not null from public.war_sides s where s.war_id = w.id and s.guild_id = me),
    'sides', (select coalesce(jsonb_agg(jsonb_build_object('guild', x.id, 'name', x.name, 'tag', x.tag, 'color', x.color,
                'side', s.side, 'joined', s.joined_at is not null, 'standing', x.standing, 'stars', public.guild_stars(x.glory),
                'members', (select count(*) from public.guild_members gm where gm.guild_id = x.id))
               order by s.side, s.called_at), '[]'::jsonb)
                from public.war_sides s join public.guilds x on x.id = s.guild_id where s.war_id = w.id),
    'claims', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name, 'min_level', r.min_level,
                 'tier', public.war_tier(r.min_level), 'held', r.owner_kind = 'guild' and r.owner_ref = w.defender::text,
                 'taken', r.owner_kind = 'guild' and r.owner_ref = w.attacker::text,
                 'owner', r.owner_name) order by r.name), '[]'::jsonb)
                 from public.regions r where r.id = any (w.claims)),
    'events', (select coalesce(jsonb_agg(jsonb_build_object('at', e.at, 'side', e.side, 'kind', e.kind, 'pts', e.pts, 'data', e.data)
                 order by e.id desc), '[]'::jsonb)
                 from (select * from public.war_events where war_id = w.id order by id desc limit 12) e))
$$;

select pg_temp.patch('public.war_state()'::regprocedure,
  $a$'days', public.ct('war_days')::int,$a$,
  $b$'days', public.ct('war_days')::int, 'enforce_lead', public.ct('war_enforce_lead')::int,
    'enforce_land_lead', public.ct('war_enforce_land_lead')::int, 'enforce_pct', public.ct('war_enforce_gold_pct'),$b$);

-- The guild ladder: guilds by Glory.
create or replace function public.guild_ladder() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters; gid uuid;
begin
  c := public.my_character();
  select guild_id into gid from public.guild_members where character_id = c.id;
  return jsonb_build_object(
    'me', gid,
    'stars', jsonb_build_array(public.ct('star_1'), public.ct('star_2'), public.ct('star_3'), public.ct('star_4'), public.ct('star_5')),
    'guilds', (select coalesce(jsonb_agg(row order by (row ->> 'glory')::numeric desc, row ->> 'name'), '[]'::jsonb) from (
      select jsonb_build_object('id', x.id, 'name', x.name, 'tag', x.tag, 'color', x.color, 'side', x.side, 'independent', x.independent,
               'glory', round(x.glory, 1), 'stars', public.guild_stars(x.glory), 'standing', x.standing,
               'wars_won', x.wars_won, 'wars_lost', x.wars_lost, 'sieges_won', x.sieges_won, 'sieges_held', x.sieges_held,
               'pacts_kept', x.pacts_kept, 'pacts_broken', x.pacts_broken,
               'members', (select count(*) from public.guild_members gm where gm.guild_id = x.id),
               'lands', (select count(*) from public.regions r where r.owner_kind = 'guild' and r.owner_ref = x.id::text)) row
        from public.guilds x
       where x.glory > 0 or x.wars_won + x.wars_lost + x.sieges_won + x.sieges_held > 0 or x.id = gid
       order by x.glory desc, x.name limit 50) q));
end $$;

select pg_temp.patch('public.diplo_state()'::regprocedure,
  $a$'guild', g.id, 'rank', m.rank, 'standing', g.standing,$a$,
  $b$'guild', g.id, 'rank', m.rank, 'standing', g.standing, 'glory', round(g.glory, 1), 'stars', public.guild_stars(g.glory),$b$);
select pg_temp.patch('public.diplo_state()'::regprocedure,
  $a$                 'relation', public.guild_relation(g.id, x.id),$a$,
  $b$                 'relation', public.guild_relation(g.id, x.id), 'stars', public.guild_stars(x.glory),$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- Hooks: sieges, field fights, pacts
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.siege_won(bigint,text)'::regprocedure,
  $a$  perform public.siege_feast(s.id, s.attacker);  /* v0255 */$a$,
  $b$  perform public.war_siege_done(s.id, true);   /* v0239 war score */
  perform public.siege_feast(s.id, s.attacker);  /* v0255 */$b$);

select pg_temp.patch('public.siege_lost(bigint,text)'::regprocedure,
  $a$    perform public.siege_feast(s.id, s.defender_ref::uuid);  /* v0255 */$a$,
  $b$    perform public.siege_feast(s.id, s.defender_ref::uuid);  /* v0255 */
    perform public.war_siege_done(s.id, false);   /* v0239 war score */$b$);

select pg_temp.patch('public.pvp_finish(public.pvp_fights,text)'::regprocedure,
  $a$  perform public.war_push_sides(w.side, l.side, public.war_pvp_push());   /* v0206 wars */$a$,
  $b$  perform public.war_push_sides(w.side, l.side, public.war_pvp_push());   /* v0206 wars */
  perform public.war_field_kill(w.id, l.id);   /* v0239 war score */$b$);

select pg_temp.patch('public.diplo_settle()'::regprocedure,
  $a$    update public.guilds set standing = least(100, standing + k) where id in (p.a, p.b);$a$,
  $b$    update public.guilds set standing = least(100, standing + k), pacts_kept = pacts_kept + 1 where id in (p.a, p.b);$b$);

select pg_temp.patch('public.war_declare(uuid,text[],integer,boolean)'::regprocedure,
  $a$           oathbreaker_until = now() + make_interval(days => public.ct('oathbreaker_days')::int)$a$,
  $b$           oathbreaker_until = now() + make_interval(days => public.ct('oathbreaker_days')::int), pacts_broken = pacts_broken + 1$b$);

revoke all on function public.guild_stars(numeric), public.glory_add(uuid, numeric, uuid),
  public.war_score_add(bigint, text, text, int, jsonb), public.war_field_kill(uuid, uuid), public.war_siege_done(bigint, boolean),
  public.war_terms(public.guild_wars, jsonb), public.war_pay(public.guild_wars, text, bigint, text),
  public.war_end(bigint, text), public.war_settle(), public.war_json(public.guild_wars, uuid)
  from public, anon, authenticated;
revoke all on function public.war_peace(bigint, jsonb), public.war_enforce(bigint, text), public.guild_ladder() from public, anon;
grant execute on function public.war_peace(bigint, jsonb), public.war_enforce(bigint, text), public.guild_ladder() to authenticated;

-- ---- Ukrainian (written by scripts/l10n0239/gen.mjs) ----
-- Interface, patch notes and journal lines (83)
with t(k, uk, src) as (values
  ('Glory comes from sieges and wars won. Stars at 10, 30, 75, 150 and 300 Glory; it fades 10% a month.', 'Слава приходить за виграні облоги й війни. Зірки на 10, 30, 75, 150 і 300 Слави; щомісяця вона згасає на 10%.', 'Glory comes from sieges and wars won. Stars at 10, 30, 75, 150 and 300 Glory; it fades 10% a month.'),
  ('Glory', 'Слава', 'Glory'),
  ('{0} ⚔ {1}: {2} · {3} to {4}', '{0} ⚔ {1}: {2} · {3} проти {4}', '{0} ⚔ {1}: {2} · {3} to {4}'),
  ('· won by {0}', '· перемога: {0}', '· won by {0}'),
  ('· a draw', '· нічия', '· a draw'),
  ('Hide the guild ladder', 'Сховати рейтинг гільдій', 'Hide the guild ladder'),
  ('Guild ladder: Glory and war records', 'Рейтинг гільдій: Слава й воєнні звершення', 'Guild ladder: Glory and war records'),
  ('No guild has won Glory yet.', 'Жодна гільдія ще не здобула Слави.', 'No guild has won Glory yet.'),
  ('Wars won and lost', 'Війни виграні й програні', 'Wars won and lost'),
  ('Wars', 'Війни', 'Wars'),
  ('Sieges won and held', 'Облоги виграні й відбиті', 'Sieges won and held'),
  ('Sieges', 'Облоги', 'Sieges'),
  ('Pacts kept and broken', 'Пакти дотримані й порушені', 'Pacts kept and broken'),
  ('Guild stars', 'Зірки гільдії', 'Guild stars'),
  ('ended with terms enforced', 'завершилася нав’язаними умовами', 'ended with terms enforced'),
  ('<strong>War score:</strong> each side of an open war earns points. A claimed land taken in a siege gives the attackers <strong>+40</strong>; a siege beaten off gives the defenders <strong>+25</strong>; at the end of each war day the defenders get <strong>+5</strong> for each claimed land they still hold; each enemy hero beaten in the field gives <strong>+1</strong> (at most 15 a day per side, nothing for a hero 10 or more levels below you). The war card shows the score and what earned it.', '<strong>Рахунок війни:</strong> кожна сторона відкритої війни заробляє очки. Заявлена земля, взята в облозі, дає нападникам <strong>+40</strong>; відбита облога дає оборонцям <strong>+25</strong>; наприкінці кожного дня війни оборонці отримують <strong>+5</strong> за кожну заявлену землю, яку ще тримають; кожен ворожий герой, переможений у полі, дає <strong>+1</strong> (щонайбільше 15 на добу для сторони, нічого за героя на 10 і більше рівнів нижчого за вас). Картка війни показує рахунок і за що його здобуто.', '<strong>War score:</strong> each side of an open war earns points. A claimed land taken in a siege gives the attackers <strong>+40</strong>; a siege beaten off gives the defenders <strong>+25</strong>; at the end of each war day the defenders get <strong>+5</strong> for each claimed land they still hold; each enemy hero beaten in the field gives <strong>+1</strong> (at most 15 a day per side, nothing for a hero 10 or more levels below you). The war card shows the score and what earned it.'),
  ('<strong>Peace terms:</strong> a peace offer can carry terms: gold one side pays, one claimed land the paying side holds handed over, and a pact of 3 or 7 days after the truce. The other side accepts, refuses, or answers with its own terms. Gold is capped at what the payer''s treasury holds when the peace is made. Peace without terms is a draw.', '<strong>Умови миру:</strong> пропозиція миру може містити умови: золото, яке платить одна сторона, одну заявлену землю, яку платник тримає і передає, і пакт на 3 або 7 днів після перемир’я. Інша сторона приймає, відмовляє або відповідає власними умовами. Золото обмежене тим, що є в скарбниці платника на момент миру. Мир без умов — це нічия.', '<strong>Peace terms:</strong> a peace offer can carry terms: gold one side pays, one claimed land the paying side holds handed over, and a pact of 3 or 7 days after the truce. The other side accepts, refuses, or answers with its own terms. Gold is capped at what the payer''s treasury holds when the peace is made. Peace without terms is a draw.'),
  ('<strong>Enforced terms:</strong> a side <strong>100 points</strong> ahead may end the war on its own terms and take 20% of the loser''s treasury; <strong>150 points</strong> ahead it may also take one claimed land the loser holds.', '<strong>Нав’язані умови:</strong> сторона, що випереджає на <strong>100 очок</strong>, може завершити війну на своїх умовах і забрати 20% скарбниці переможеного; з перевагою в <strong>150 очок</strong> вона може також забрати одну заявлену землю, яку тримає переможений.', '<strong>Enforced terms:</strong> a side <strong>100 points</strong> ahead may end the war on its own terms and take 20% of the loser''s treasury; <strong>150 points</strong> ahead it may also take one claimed land the loser holds.'),
  ('<strong>Who wins:</strong> the side that receives the peace terms or enforces its own; at the 7 day limit, the side with more points; the defenders if the attacker cannot pay its upkeep.', '<strong>Хто перемагає:</strong> сторона, що отримує за умовами миру або нав’язує власні; після 7 днів — сторона з більшим рахунком; оборонці, якщо нападник не може сплатити утримання.', '<strong>Who wins:</strong> the side that receives the peace terms or enforces its own; at the 7 day limit, the side with more points; the defenders if the attacker cannot pay its upkeep.'),
  ('★ Glory and guild stars', '★ Слава та зірки гільдій', '★ Glory and guild stars'),
  ('<strong>Glory</strong> is a guild''s record of victory: a siege won against a guild <strong>3</strong>, a siege held <strong>2</strong>, a ruler''s or crown land taken <strong>1</strong>, a war won <strong>10</strong>, defenders who kept every claimed land through an open war <strong>6</strong>, each ally on the winning side <strong>4</strong>.', '<strong>Слава</strong> — це літопис перемог гільдії: облога, виграна проти гільдії, <strong>3</strong>, відбита облога <strong>2</strong>, взята земля володаря чи корони <strong>1</strong>, виграна війна <strong>10</strong>, оборонці, що втримали всі заявлені землі за відкритої війни, <strong>6</strong>, кожен союзник на боці переможців <strong>4</strong>.', '<strong>Glory</strong> is a guild''s record of victory: a siege won against a guild <strong>3</strong>, a siege held <strong>2</strong>, a ruler''s or crown land taken <strong>1</strong>, a war won <strong>10</strong>, defenders who kept every claimed land through an open war <strong>6</strong>, each ally on the winning side <strong>4</strong>.'),
  ('No glory in beating the weak: Glory is <strong>halved</strong> when the enemy side has under half your heroes, and <strong>none</strong> is given under a quarter.', 'Немає слави в перемозі над слабким: Слава <strong>удвічі менша</strong>, коли у ворожої сторони менше половини ваших героїв, і <strong>жодної</strong>, коли менше чверті.', 'No glory in beating the weak: Glory is <strong>halved</strong> when the enemy side has under half your heroes, and <strong>none</strong> is given under a quarter.'),
  ('<strong>Stars</strong> come at 10, 30, 75, 150 and 300 Glory and show beside the guild''s name. Glory fades by <strong>10% each month</strong>, so stars must be kept by fighting.', '<strong>Зірки</strong> приходять на 10, 30, 75, 150 і 300 Слави й показуються біля назви гільдії. Слава згасає на <strong>10% щомісяця</strong>, тож зірки треба втримувати в боях.', '<strong>Stars</strong> come at 10, 30, 75, 150 and 300 Glory and show beside the guild''s name. Glory fades by <strong>10% each month</strong>, so stars must be kept by fighting.'),
  ('The <strong>guild ladder</strong> on the Diplomacy page ranks guilds by Glory and shows their wars won and lost, sieges won and held, and pacts kept and broken.', '<strong>Рейтинг гільдій</strong> на сторінці Дипломатії впорядковує гільдії за Славою й показує їхні виграні й програні війни, виграні й відбиті облоги, дотримані й порушені пакти.', 'The <strong>guild ladder</strong> on the Diplomacy page ranks guilds by Glory and shows their wars won and lost, sieges won and held, and pacts kept and broken.'),
  ('Attackers {0}', 'Нападники {0}', 'Attackers {0}'),
  ('War score', 'Рахунок війни', 'War score'),
  ('{0} Defenders', '{0} Оборонці', '{0} Defenders'),
  ('We can enforce terms.', 'Ми можемо нав’язати умови.', 'We can enforce terms.'),
  ('At {0} we can enforce terms.', 'При {0} ми зможемо нав’язати умови.', 'At {0} we can enforce terms.'),
  ('We lead by {0} points. {1}', 'Ми попереду на {0} очок. {1}', 'We lead by {0} points. {1}'),
  ('What happened ({0})', 'Що сталося ({0})', 'What happened ({0})'),
  ('Other terms', 'Інші умови', 'Other terms'),
  ('Change our terms', 'Змінити наші умови', 'Change our terms'),
  ('Offer peace', 'Запропонувати мир', 'Offer peace'),
  ('Who pays', 'Хто платить', 'Who pays'),
  ('Nobody (a draw)', 'Ніхто (нічия)', 'Nobody (a draw)'),
  ('We pay', 'Платимо ми', 'We pay'),
  ('They pay', 'Платять вони', 'They pay'),
  ('Land', 'Земля', 'Land'),
  ('Gold is capped at what their treasury holds when the peace is made. Only a claimed land the paying side holds can be handed over.', 'Золото обмежене тим, що є в їхній скарбниці на момент миру. Передати можна лише заявлену землю, яку тримає сторона-платник.', 'Gold is capped at what their treasury holds when the peace is made. Only a claimed land the paying side holds can be handed over.'),
  ('Pact afterwards', 'Пакт після', 'Pact afterwards'),
  ('Send our terms', 'Надіслати наші умови', 'Send our terms'),
  (' We may also take one claimed land they hold.', ' Ми можемо також забрати одну заявлену землю, яку вони тримають.', ' We may also take one claimed land they hold.'),
  (' At {0} points we could also take a land.', ' При {0} очках ми змогли б забрати й землю.', ' At {0} points we could also take a land.'),
  ('We lead by {0}: we may end the war on our terms and take {1}% of their treasury.{2}', 'Ми попереду на {0}: можемо завершити війну на своїх умовах і забрати {1}% їхньої скарбниці.{2}', 'We lead by {0}: we may end the war on our terms and take {1}% of their treasury.{2}'),
  ('No land', 'Без землі', 'No land'),
  ('⚖ Enforce terms', '⚖ Нав’язати умови', '⚖ Enforce terms'),
  ('{0} beat {1} in the field.', '{0} переміг {1} у полі.', '{0} beat {1} in the field.'),
  ('{0} took {1} in a siege.', '{0} взяли {1} в облозі.', '{0} took {1} in a siege.'),
  ('{0} held {1} against a siege.', '{0} відбили облогу {1}.', '{0} held {1} against a siege.'),
  ('{0} still holds {1} claimed lands at the end of day {2}.', '{0} наприкінці дня {2} досі тримає заявлених земель: {1}.', '{0} still holds {1} claimed lands at the end of day {2}.'),
  ('Peace terms: {0} receives {1} gold{2}.', 'Умови миру: {0} отримує {1} золота{2}.', 'Peace terms: {0} receives {1} gold{2}.'),
  ('{0} enforced its terms: {1} gold{2}.', '{0} нав’язали свої умови: {1} золота{2}.', '{0} enforced its terms: {1} gold{2}.'),
  ('No terms: a draw.', 'Без умов: нічия.', 'No terms: a draw.'),
  ('We pay {0} gold', 'Ми платимо {0} золота', 'We pay {0} gold'),
  ('They pay {0} gold', 'Вони платять {0} золота', 'They pay {0} gold'),
  ('We hand over {0}', 'Ми передаємо {0}', 'We hand over {0}'),
  ('They hand over {0}', 'Вони передають {0}', 'They hand over {0}'),
  ('then a pact of {0} days', 'потім пакт на {0} днів', 'then a pact of {0} days'),
  ('Answer their offer with these terms? {0}', 'Відповісти на їхню пропозицію цими умовами? {0}', 'Answer their offer with these terms? {0}'),
  ('Offer peace? {0} The war ends only if the other side accepts.', 'Запропонувати мир? {0} Війна закінчиться, лише якщо інша сторона погодиться.', 'Offer peace? {0} The war ends only if the other side accepts.'),
  ('Accept peace on these terms? {0}', 'Прийняти мир на цих умовах? {0}', 'Accept peace on these terms? {0}'),
  ('End the war on our terms? We take {0}% of their treasury', 'Завершити війну на наших умовах? Ми забираємо {0}% їхньої скарбниці', 'End the war on our terms? We take {0}% of their treasury'),
  ('Terms enforced.', 'Умови нав’язано.', 'Terms enforced.'),
  ('War score, peace terms and Glory', 'Рахунок війни, умови миру та Слава', 'War score, peace terms and Glory'),
  ('War score, peace terms and Glory, the fourth part of the new war system. Each side of an open war now earns points: +40 to the attackers for a claimed land taken in a siege, +25 to the defenders for a siege beaten off, +5 to the defenders for each claimed land they still hold at the end of each war day, and +1 for each enemy hero beaten in the field (at most 15 a day per side, nothing for beating a hero 10 or more levels below you). The score and what earned it show on the war card on the Diplomacy page.', 'Рахунок війни, умови миру та Слава — четверта частина нової системи війн. Кожна сторона відкритої війни тепер заробляє очки: +40 нападникам за заявлену землю, взяту в облозі, +25 оборонцям за відбиту облогу, +5 оборонцям за кожну заявлену землю, яку вони ще тримають наприкінці кожного дня війни, і +1 за кожного ворожого героя, переможеного в полі (щонайбільше 15 на добу для сторони, нічого за перемогу над героєм на 10 і більше рівнів нижчим). Рахунок і за що його здобуто показано на картці війни на сторінці Дипломатії.', 'War score, peace terms and Glory, the fourth part of the new war system. Each side of an open war now earns points: +40 to the attackers for a claimed land taken in a siege, +25 to the defenders for a siege beaten off, +5 to the defenders for each claimed land they still hold at the end of each war day, and +1 for each enemy hero beaten in the field (at most 15 a day per side, nothing for beating a hero 10 or more levels below you). The score and what earned it show on the war card on the Diplomacy page.'),
  ('Peace terms: a peace offer can now carry terms: gold one side pays the other, one claimed land the paying side holds handed over, and a pact of 3 or 7 days after the truce. The other side accepts the terms as written, refuses, or answers with its own terms. Peace without terms is a draw.', 'Умови миру: пропозиція миру тепер може містити умови: золото, яке одна сторона платить іншій, одну заявлену землю, яку тримає платник, і пакт на 3 або 7 днів після перемир’я. Інша сторона приймає умови як є, відмовляє або відповідає власними. Мир без умов — це нічия.', 'Peace terms: a peace offer can now carry terms: gold one side pays the other, one claimed land the paying side holds handed over, and a pact of 3 or 7 days after the truce. The other side accepts the terms as written, refuses, or answers with its own terms. Peace without terms is a draw.'),
  ('Enforced terms: a side 100 points ahead may end the war on its own terms and take 20% of the loser''s treasury. At 150 points ahead it may also take one claimed land the loser holds.', 'Нав’язані умови: сторона, що випереджає на 100 очок, може завершити війну на своїх умовах і забрати 20% скарбниці переможеного. З перевагою в 150 очок вона може також забрати одну заявлену землю, яку тримає переможений.', 'Enforced terms: a side 100 points ahead may end the war on its own terms and take 20% of the loser''s treasury. At 150 points ahead it may also take one claimed land the loser holds.'),
  ('At the end of its 7 days a war is won by the side with more points. A war that ends because the attacker cannot pay its upkeep is won by the defenders.', 'Після 7 днів війну виграє сторона з більшим рахунком. Війну, що закінчилася через те, що нападник не може сплатити утримання, виграють оборонці.', 'At the end of its 7 days a war is won by the side with more points. A war that ends because the attacker cannot pay its upkeep is won by the defenders.'),
  ('Glory and guild stars: a siege won against a guild gives 3 Glory, a siege held 2, a ruler''s or crown land taken 1, a war won 10, defenders who kept every claimed land 6, and each ally on the winning side 4. Glory is halved when the enemy side has under half your heroes, and none is given under a quarter. Guilds earn stars at 10, 30, 75, 150 and 300 Glory; Glory fades by 10% each month. Stars show beside guild names on the Diplomacy page.', 'Слава та зірки гільдій: облога, виграна проти гільдії, дає 3 Слави, відбита облога 2, взята земля володаря чи корони 1, виграна війна 10, оборонці, що втримали всі заявлені землі, 6, а кожен союзник на боці переможців 4. Слава вдвічі менша, коли у ворожої сторони менше половини ваших героїв, і жодної, коли менше чверті. Гільдії отримують зірки на 10, 30, 75, 150 і 300 Слави; щомісяця Слава згасає на 10%. Зірки показано біля назв гільдій на сторінці Дипломатії.', 'Glory and guild stars: a siege won against a guild gives 3 Glory, a siege held 2, a ruler''s or crown land taken 1, a war won 10, defenders who kept every claimed land 6, and each ally on the winning side 4. Glory is halved when the enemy side has under half your heroes, and none is given under a quarter. Guilds earn stars at 10, 30, 75, 150 and 300 Glory; Glory fades by 10% each month. Stars show beside guild names on the Diplomacy page.'),
  ('Guild ladder: the Diplomacy page lists the guilds with the most Glory, with their wars won and lost, sieges won and held, and pacts kept and broken.', 'Рейтинг гільдій: сторінка Дипломатії показує гільдії з найбільшою Славою, їхні виграні й програні війни, виграні й відбиті облоги, дотримані й порушені пакти.', 'Guild ladder: the Diplomacy page lists the guilds with the most Glory, with their wars won and lost, sieges won and held, and pacts kept and broken.'),
  ('{0} [{1}] answers our peace offer with other terms. Our leader can see them on the Diplomacy page.', '{0} [{1}] відповідає на нашу пропозицію миру іншими умовами. Наш лідер може переглянути їх на сторінці Дипломатії.', '{0} [{1}] answers our peace offer with other terms. Our leader can see them on the Diplomacy page.'),
  ('{0} [{1}] has risen to {2} stars of Glory!', '{0} [{1}] здобуває {2} зірок Слави!', '{0} [{1}] has risen to {2} stars of Glory!'),
  ('{0} [{1}] has won the war against {2} [{3}] ({4} to {5}).', '{0} [{1}] перемагає у війні проти {2} [{3}] ({4} проти {5}).', '{0} [{1}] has won the war against {2} [{3}] ({4} to {5}).'),
  ('{0} [{1}] has won the war against {2} [{3}] and enforced its terms. A truce of {4} hours begins.', '{0} [{1}] перемагає у війні проти {2} [{3}] і нав’язує свої умови. Починається перемир’я на {4} год.', '{0} [{1}] has won the war against {2} [{3}] and enforced its terms. A truce of {4} hours begins.'),
  ('By the enforced terms, {0} passes to {1} [{2}].', 'За нав’язаними умовами {0} переходить до {1} [{2}].', 'By the enforced terms, {0} passes to {1} [{2}].'),
  ('By the peace terms, {0} passes to {1} [{2}].', 'За умовами миру {0} переходить до {1} [{2}].', 'By the peace terms, {0} passes to {1} [{2}].'),
  ('Our guild gains {0} Glory.', 'Наша гільдія здобуває {0} Слави.', 'Our guild gains {0} Glory.'),
  ('Peace terms: a pact of {0} days begins.', 'Умови миру: починається пакт на {0} днів.', 'Peace terms: a pact of {0} days begins.'),
  ('Peace terms: we pay {0} gold.', 'Умови миру: ми платимо {0} золота.', 'Peace terms: we pay {0} gold.'),
  ('Peace terms: we receive {0} gold.', 'Умови миру: ми отримуємо {0} золота.', 'Peace terms: we receive {0} gold.'),
  ('Terms enforced on us: we pay {0} gold.', 'Нам нав’язали умови: ми платимо {0} золота.', 'Terms enforced on us: we pay {0} gold.'),
  ('Terms enforced: we take {0} gold.', 'Умови нав’язано: ми забираємо {0} золота.', 'Terms enforced: we take {0} gold.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.33.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (6)
with t(k, uk, src) as (values
  ('e_war_land_lead', 'Щоб забрати землю, потрібна перевага в {0} очок', 'Taking a land needs a lead of {0} points'),
  ('e_war_lead', 'Щоб нав’язати умови, потрібна перевага в {0} очок', 'You need a lead of {0} points to enforce terms'),
  ('e_war_not_open', 'Нав’язати умови можна лише під час відкритої війни', 'Terms can be enforced only while the war is open'),
  ('e_war_terms_land', 'Передати можна лише заявлену землю, яку тримає сторона-платник', 'Only a claimed land the paying side holds can be handed over'),
  ('e_war_terms_pact', 'Пакт після війни триває 3 або 7 днів', 'A pact after the war lasts 3 or 7 days'),
  ('e_war_terms_payer', 'Вкажіть, яка сторона платить', 'Say which side pays')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.33.1 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
