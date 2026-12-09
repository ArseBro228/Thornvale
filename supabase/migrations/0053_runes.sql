-- v0.7.6: Rune crafting (stage 10 of the second update). At the Workshop, ᚱ Runes tab:
-- * Inscribe a rank 1 rune of the kind you choose (essence, a cut gem and gold).
-- * Combine 3 identical runes (same kind and rank) into 1 of the next rank: each rank is 2.2x the last, up to 10.
-- * Refine a rune like a Smith upgrade: +10% of its rank value per level, no cap, each level pricier (x1.5).
-- * Socket runes into gear: sockets by rarity (common/uncommon 1, rare/epic 2, legendary/mythical 3), weapons,
--   armour, shields and jewellery. Socketing is free; taking a rune out costs a little gold. A rune in an item that
--   is sold or broken comes back to your rune pouch.
-- * New proficiency Runecrafting: needed for higher ranks (rank r needs (r-1) x 8), and every level makes
--   refining 0.5% cheaper (max 40%). Bosses sometimes drop a rank 1 rune.
-- Rune stats are added into inventory.bonus (kept apart in inventory.rune_bonus), so they count everywhere.
-- Numbers are guesses to tune.

insert into public.proficiencies (id, name, kind, blurb, sort) values
  ('runecrafting', 'Runecrafting', 'crafting', 'Inscribe, combine and refine runes.', 17)
on conflict (id) do nothing;

create table if not exists public.rune_kinds (
  id    text primary key,
  name  text not null,
  stat  text not null,
  base  numeric not null,
  glyph text not null,
  blurb text not null,
  sort  int not null
);
alter table public.rune_kinds enable row level security;
drop policy if exists rune_kinds_read on public.rune_kinds;
create policy rune_kinds_read on public.rune_kinds for select using (true);
grant select on public.rune_kinds to anon, authenticated;

insert into public.rune_kinds (id, name, stat, base, glyph, blurb, sort) values
  ('uruz',    'Uruz',    'str',       1,     'ᚢ', 'Strength',          1),
  ('raido',   'Raido',   'agi',       1,     'ᚱ', 'Agility',           2),
  ('ansuz',   'Ansuz',   'intellect', 1,     'ᚨ', 'Intellect',         3),
  ('berkano', 'Berkano', 'vit',       1,     'ᛒ', 'Vitality',          4),
  ('thurisaz','Thurisaz','atk',       2,     'ᚦ', 'Attack',            5),
  ('algiz',   'Algiz',   'def',       2,     'ᛉ', 'Armor',             6),
  ('sowilo',  'Sowilo',  'crit',      0.002, 'ᛊ', 'Crit chance',       7),
  ('laguz',   'Laguz',   'hp_pct',    0.005, 'ᛚ', 'Max HP',            8),
  ('hagalaz', 'Hagalaz', 'lifesteal', 0.002, 'ᚺ', 'Lifesteal',         9),
  ('eihwaz',  'Eihwaz',  'res_magic', 0.004, 'ᛇ', 'Magic resistance', 10)
on conflict (id) do update set name = excluded.name, stat = excluded.stat, base = excluded.base, glyph = excluded.glyph,
  blurb = excluded.blurb, sort = excluded.sort;

create table if not exists public.character_runes (
  id           bigint generated always as identity primary key,
  character_id uuid not null references public.characters(id) on delete cascade,
  kind         text not null references public.rune_kinds(id),
  rank         int not null default 1 check (rank between 1 and 10),
  refine       int not null default 0 check (refine >= 0),
  socketed_in  bigint references public.inventory(id) on delete set null,
  created_at   timestamptz not null default now()
);
create index if not exists character_runes_char on public.character_runes (character_id);
create index if not exists character_runes_item on public.character_runes (socketed_in);
alter table public.character_runes enable row level security;

alter table public.inventory add column if not exists rune_bonus jsonb not null default '{}';

create or replace function public.rune_max_rank() returns int language sql immutable as $$ select 10 $$;
create or replace function public.rune_rank_need(p_rank int) returns int language sql immutable as $$ select (p_rank - 1) * 8 $$;

create or replace function public.rune_value(p_kind text, p_rank int, p_refine int) returns numeric
language sql stable security definer set search_path = public as $$
  select case when k.stat in ('str', 'agi', 'intellect', 'vit', 'atk', 'def')
              then round(k.base * power(2.2, p_rank - 1) * (1 + 0.1 * p_refine))
              else round(k.base * power(2.2, p_rank - 1) * (1 + 0.1 * p_refine), 4) end
    from public.rune_kinds k where k.id = p_kind
$$;

create or replace function public.rune_sockets(p_inv bigint) returns int
language sql stable security definer set search_path = public as $$
  select case when not (t.slot = any(public.ench_slots())) then 0
              else case coalesce(i.rarity, t.rarity) when 'trash' then 0 when 'common' then 1 when 'uncommon' then 1
                     when 'rare' then 2 when 'epic' then 2 else 3 end end
    from public.inventory i join public.item_templates t on t.id = i.item_id where i.id = p_inv
$$;

-- Refining cost: rank and level both make it dearer; Runecrafting makes it cheaper.
create or replace function public.rune_refine_cost(cid uuid, p_rank int, p_refine int) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'essence', ceil((2 + p_refine) * least(7, greatest(1, p_rank)) * 0.5)::int,
    'essence_tier', least(7, greatest(1, (p_rank + 1) / 2 + 1)),
    'gold', least(2000000000, round(25 * p_rank * power(1.5, p_refine) * (1 - least(0.4, 0.005 * public.prof_level(cid, 'runecrafting')))))::bigint)
$$;

-- Put an item's rune stats into its bonus (take the old ones out first).
create or replace function public.rune_sync(p_inv bigint) returns void
language plpgsql security definer set search_path = public as $$
declare i public.inventory; b jsonb; nb jsonb := '{}'; k text; v numeric;
begin
  select * into i from public.inventory where id = p_inv for update;
  if i.id is null then return; end if;
  b := case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}'::jsonb end;
  for k, v in select key, value::numeric from jsonb_each_text(i.rune_bonus) loop
    if b ? k then
      if abs((b ->> k)::numeric - v) < 0.00005 then b := b - k;
      else b := b || jsonb_build_object(k, round((b ->> k)::numeric - v, 4)); end if;
    end if;
  end loop;
  select coalesce(jsonb_object_agg(stat, val), '{}'::jsonb) into nb from (
    select rk.stat, sum(public.rune_value(r.kind, r.rank, r.refine)) val
      from public.character_runes r join public.rune_kinds rk on rk.id = r.kind
     where r.socketed_in = p_inv group by rk.stat) s;
  for k, v in select key, value::numeric from jsonb_each_text(nb) loop
    b := b || jsonb_build_object(k, round(coalesce((b ->> k)::numeric, 0) + v, 4));
  end loop;
  update public.inventory set bonus = b, rune_bonus = nb where id = p_inv;
end $$;

-- An item leaving the bag (sold, broken, disenchanted): its runes come back loose (FK sets socketed_in null).
-- Before an item is deleted nothing else is needed; the bonus goes with it.

create or replace function public.rune_mine(cid uuid, p_rune bigint) returns public.character_runes
language plpgsql security definer set search_path = public as $$
declare r public.character_runes;
begin
  select * into r from public.character_runes where id = p_rune and character_id = cid for update;
  if r.id is null then raise exception 'That rune is not yours'; end if;
  return r;
end $$;

create or replace function public.rune_inscribe(p_kind text) returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters; k public.rune_kinds; nid bigint;
begin
  c := public.city_require('craft', 'tilda');
  select * into k from public.rune_kinds where id = p_kind;
  if k.id is null then raise exception 'Unknown rune'; end if;
  if c.gold < 40 then raise exception 'Inscribing costs 40 gold'; end if;
  perform public.res_take(c.id, 'essence_1', 4);
  perform public.res_take(c.id, 'cutgem_1', 1);
  update public.characters set gold = gold - 40 where id = c.id;
  insert into public.character_runes (character_id, kind) values (c.id, k.id) returning id into nid;
  perform public.prof_gain(c.id, 'runecrafting', 6);
  return nid;
end $$;

-- Combine 3 identical loose runes into one of the next rank. The result keeps the best refine of the three, halved.
create or replace function public.rune_combine(p_rune bigint) returns bigint
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.character_runes; ids bigint[]; best int; nid bigint;
begin
  c := public.city_require('craft', 'tilda');
  r := public.rune_mine(c.id, p_rune);
  if r.rank >= public.rune_max_rank() then raise exception 'That rune is already at the highest rank'; end if;
  if public.prof_level(c.id, 'runecrafting') < public.rune_rank_need(r.rank + 1) then
    raise exception 'A rank % rune needs Runecrafting % (you have %)', r.rank + 1, public.rune_rank_need(r.rank + 1),
      public.prof_level(c.id, 'runecrafting');
  end if;
  ids := array(select id from public.character_runes
                where character_id = c.id and kind = r.kind and rank = r.rank and socketed_in is null
                order by (id = r.id) desc, refine desc, id limit 3);
  if cardinality(ids) < 3 then raise exception 'You need 3 loose runes of the same kind and rank'; end if;
  select max(refine) into best from public.character_runes where id = any(ids);
  perform public.res_take(c.id, 'essence_' || least(7, r.rank + 1), r.rank * 2);
  delete from public.character_runes where id = any(ids);
  insert into public.character_runes (character_id, kind, rank, refine) values (c.id, r.kind, r.rank + 1, best / 2) returning id into nid;
  perform public.prof_gain(c.id, 'runecrafting', 10 * (r.rank + 1));
  return nid;
end $$;

create or replace function public.rune_refine(p_rune bigint) returns int
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.character_runes; cost jsonb;
begin
  c := public.city_require('craft', 'tilda');
  r := public.rune_mine(c.id, p_rune);
  cost := public.rune_refine_cost(c.id, r.rank, r.refine);
  if c.gold < (cost ->> 'gold')::bigint then raise exception 'Refining costs % gold', cost ->> 'gold'; end if;
  perform public.res_take(c.id, 'essence_' || (cost ->> 'essence_tier'), (cost ->> 'essence')::int);
  update public.characters set gold = gold - (cost ->> 'gold')::bigint where id = c.id;
  update public.character_runes set refine = refine + 1 where id = r.id;
  if r.socketed_in is not null then perform public.rune_sync(r.socketed_in); end if;
  perform public.prof_gain(c.id, 'runecrafting', 4 + r.rank);
  return r.refine + 1;
end $$;

create or replace function public.rune_socket(p_rune bigint, p_inv bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.character_runes; n int;
begin
  c := public.city_require('craft', 'tilda');
  r := public.rune_mine(c.id, p_rune);
  if r.socketed_in is not null then raise exception 'Take it out of its item first'; end if;
  if not exists (select 1 from public.inventory where id = p_inv and character_id = c.id) then raise exception 'That item is not in your bag'; end if;
  n := public.rune_sockets(p_inv);
  if n = 0 then raise exception 'That item has no rune sockets'; end if;
  if (select count(*) from public.character_runes where socketed_in = p_inv) >= n then raise exception 'All % sockets are full', n; end if;
  update public.character_runes set socketed_in = p_inv where id = r.id;
  perform public.rune_sync(p_inv);
end $$;

create or replace function public.rune_unsocket(p_rune bigint) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.character_runes; inv bigint; g int;
begin
  c := public.city_require('craft', 'tilda');
  r := public.rune_mine(c.id, p_rune);
  if r.socketed_in is null then return; end if;
  g := 10 * r.rank;
  if c.gold < g then raise exception 'Prising it out costs % gold', g; end if;
  update public.characters set gold = gold - g where id = c.id;
  inv := r.socketed_in;
  update public.character_runes set socketed_in = null where id = r.id;
  perform public.rune_sync(inv);
end $$;

-- Bosses sometimes leave a rune.
create or replace function public.battle_rune_drop() returns trigger
language plpgsql security definer set search_path = public as $$
declare k text;
begin
  if old.status <> 'active' or new.status <> 'won' or new.settlement_id is not null then return new; end if;
  if (select kind from public.monsters where id = new.monster_id) <> 'boss' or random() >= 0.12 then return new; end if;
  select id into k from public.rune_kinds order by random() limit 1;
  insert into public.character_runes (character_id, kind) values (new.character_id, k);
  perform public.write_log(new.character_id, 'loot', format('The %s leaves a %s rune behind.', new.monster_name,
    (select name from public.rune_kinds where id = k)));
  return new;
end $$;
drop trigger if exists battle_rune_drop on public.battles;
create trigger battle_rune_drop after update of status on public.battles
  for each row execute function public.battle_rune_drop();

create or replace function public.rune_state() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.characters := public.my_character(); p int;
begin
  if c.id is null then return null; end if;
  p := public.prof_level(c.id, 'runecrafting');
  return jsonb_build_object(
    'level', p, 'max_rank', public.rune_max_rank(),
    'inscribe', jsonb_build_object('essence', 4, 'cutgem', 1, 'gold', 40),
    'rank_need', (select jsonb_agg(public.rune_rank_need(x) order by x) from generate_series(1, public.rune_max_rank()) x),
    'runes', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', r.id, 'kind', r.kind, 'rank', r.rank, 'refine', r.refine, 'socketed_in', r.socketed_in,
        'value', public.rune_value(r.kind, r.rank, r.refine), 'next_value', public.rune_value(r.kind, r.rank, r.refine + 1),
        'refine_cost', public.rune_refine_cost(c.id, r.rank, r.refine),
        'combine_essence', jsonb_build_object('tier', least(7, r.rank + 1), 'qty', r.rank * 2)
      ) order by r.kind, r.rank desc, r.refine desc, r.id), '[]'::jsonb)
      from public.character_runes r where r.character_id = c.id),
    'items', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', i.id, 'name', t.name, 'slot', t.slot, 'rarity', coalesce(i.rarity, t.rarity), 'equipped', i.equipped,
        'sockets', public.rune_sockets(i.id), 'used', (select count(*) from public.character_runes r where r.socketed_in = i.id)
      ) order by i.equipped desc, t.min_level desc, t.name), '[]'::jsonb)
      from public.inventory i join public.item_templates t on t.id = i.item_id
     where i.character_id = c.id and public.rune_sockets(i.id) > 0));
end $$;

revoke execute on function public.rune_sync(bigint), public.rune_mine(uuid, bigint), public.battle_rune_drop()
  from public, anon, authenticated;
grant execute on function public.rune_inscribe(text), public.rune_combine(bigint), public.rune_refine(bigint),
  public.rune_socket(bigint, bigint), public.rune_unsocket(bigint), public.rune_state() to authenticated;

select public.system_chat('Runes have come to the Workshop: inscribe them, combine three into a stronger one, refine them without limit and set them into your gear.');
