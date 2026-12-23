-- v0.37.5 "The Bank" (Arsen, 2026-12-23: "create banks with storages and even loan and deposit in it").
-- One bank with a door in every city of the world: an account that keeps gold safe from defeats and robbers, a vault for items and materials that opens in every
-- city, deposits that bear interest, and loans. A debt never grows for ever and never costs a hero items or a house. Re-runnable.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Content: every number of the bank
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.bank_vaults (
  grade int primary key,
  name text not null,
  gold bigint not null,      -- paid once, on top of the grades below
  items int not null,
  goods int not null         -- units of materials, all kinds together
);
insert into public.bank_vaults (grade, name, gold, items, goods) values
  (1, 'Small box', 2000, 15, 1000),
  (2, 'Large box', 8000, 30, 2500),
  (3, 'Strongroom', 30000, 50, 5000),
  (4, 'Double strongroom', 100000, 75, 10000),
  (5, 'Private vault', 300000, 100, 20000)
on conflict (grade) do update set name = excluded.name, gold = excluded.gold, items = excluded.items, goods = excluded.goods;

-- What gold earns when it is locked away for so many days, and what borrowed gold costs. Null: not offered. A loan must always cost more than a deposit of
-- the same length pays, or heroes could earn by lending the bank its own gold.
create table if not exists public.bank_terms (
  days int primary key,
  deposit numeric,
  loan numeric
);
insert into public.bank_terms (days, deposit, loan) values (3, 0.01, null), (7, 0.03, 0.08), (14, null, 0.15), (30, 0.15, 0.28)
on conflict (days) do update set deposit = excluded.deposit, loan = excluded.loan;

create table if not exists public.bank_credits (
  credit int primary key,
  name text not null,
  per_level int not null     -- how much gold a hero may borrow for each of their levels
);
insert into public.bank_credits (credit, name, per_level) values
  (0, 'New customer', 300), (1, 'Known customer', 600), (2, 'Trusted customer', 1200), (3, 'Valued customer', 2000), (4, 'Friend of the bank', 3500)
on conflict (credit) do update set name = excluded.name, per_level = excluded.per_level;

insert into public.combat_tune (key, val) values
  ('bank_deposit_cap', 5000),  -- all deposits of a hero together, per hero level: interest is new gold, so it needs a limit
  ('bank_deposit_max', 10),    -- how many deposits at once
  ('bank_loan_level', 20),     -- no loans below this hero level
  ('bank_late_fee', 0.1),      -- added once when a loan is not paid back in time
  ('bank_late_keep', 0.5),     -- then the bank keeps this part of all gold the hero gets, until the debt is paid
  ('bank_credit_days', 3),     -- a loan raises the credit when it ran at least so many days ...
  ('bank_credit_part', 0.5)    -- ... and was at least this part of the limit
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. What heroes own at the bank
-- ---------------------------------------------------------------------------------------------------------------
-- `characters` can be read by everybody, so nothing of this is a column there.
create table if not exists public.bank_accounts (
  owner_id uuid primary key references public.characters (id) on delete cascade,
  gold bigint not null default 0 check (gold >= 0),
  vault int not null default 0,           -- the grade of the vault, 0 = none
  credit int not null default 0 references public.bank_credits (credit),
  loan bigint,                            -- the gold borrowed; null = no loan, and then all of the following are null too
  loan_rate numeric,
  loan_days int,
  loan_at timestamptz,
  loan_due timestamptz,
  loan_paid bigint,                       -- paid back so far
  loan_backed boolean,                    -- it was more than the credit alone allows: the houses stand behind it and cannot be sold
  loan_counts boolean,                    -- it was big enough to raise the credit
  late bigint                             -- what is left of the debt after the day it was due; does not grow any more
);
create index if not exists bank_accounts_due on public.bank_accounts (loan_due) where loan is not null and late is null;

create table if not exists public.bank_deposits (
  id bigint generated always as identity primary key,
  owner_id uuid not null references public.characters (id) on delete cascade,
  amount bigint not null check (amount > 0),
  days int not null,
  rate numeric not null,
  since timestamptz not null default now(),
  until timestamptz not null
);
create index if not exists bank_deposits_owner on public.bank_deposits (owner_id);

-- The vault. As with a house chest an item is kept whole: a migration that rewrites rows of `inventory` must do the same to bank_items.item.
create table if not exists public.bank_items (
  id bigint primary key,                  -- the id the item had, and gets back
  owner_id uuid not null references public.characters (id) on delete cascade,
  item jsonb not null,
  stored_at timestamptz not null default now()
);
create index if not exists bank_items_owner on public.bank_items (owner_id);

create table if not exists public.bank_goods (
  owner_id uuid not null references public.characters (id) on delete cascade,
  resource_id text not null references public.resources (id),
  qty int not null check (qty > 0),
  primary key (owner_id, resource_id)
);

alter table public.bank_vaults enable row level security;
alter table public.bank_terms enable row level security;
alter table public.bank_credits enable row level security;
alter table public.bank_accounts enable row level security;
alter table public.bank_deposits enable row level security;
alter table public.bank_items enable row level security;
alter table public.bank_goods enable row level security;
revoke all on public.bank_vaults, public.bank_terms, public.bank_credits, public.bank_accounts, public.bank_deposits, public.bank_items, public.bank_goods from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------------------------
-- 3. A door in every city of the world (not on the isle, not in the cities of guilds)
-- ---------------------------------------------------------------------------------------------------------------
do $$
declare def text := (select pg_get_constraintdef(oid) from pg_constraint where conname = 'city_spots_kind_check' and conrelid = 'public.city_spots'::regclass);
begin
  -- Added to the list as it stands, so that the order of the updates does not matter.
  if position('''bank''' in def) = 0 then
    alter table public.city_spots drop constraint city_spots_kind_check;
    execute 'alter table public.city_spots add constraint city_spots_kind_check ' || replace(def, 'ARRAY[', 'ARRAY[''bank''::text, ');
  end if;
end $$;

insert into public.city_spots (id, city, name, kind, npc, area, x, y, blurb, sort)
select z.id || '_bank', z.id, 'Bank', 'bank', 'wilmot', 'market', 19, 3,
       'Thick walls, a small window and a brass scale. What you leave here you can take out in any other city.', 9
  from public.zones z
 where z.city and z.settlement is null and z.id <> 'hearthmoor'
on conflict (id) do update set name = excluded.name, kind = excluded.kind, npc = excluded.npc, area = excluded.area, x = excluded.x, y = excluded.y,
  blurb = excluded.blurb, sort = excluded.sort;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. Helpers (closed to players)
-- ---------------------------------------------------------------------------------------------------------------
-- What it takes to pay the loan back now. Interest counts for the days used, a day begun is a day; after the due day it is what is left of the debt.
create or replace function public.bank_owed(a public.bank_accounts) returns bigint language sql stable set search_path to 'public' as $$
  select case when a.loan is null then 0 when a.late is not null then a.late
    else greatest(0, a.loan - a.loan_paid + ceil(a.loan * a.loan_rate * least(a.loan_days, greatest(1, ceil(extract(epoch from now() - a.loan_at) / 86400))) / a.loan_days))::bigint end
$$;

-- What the hero's houses would bring if they were sold today.
create or replace function public.bank_house_value(cid uuid) returns bigint language sql stable security definer set search_path to 'public' as $$
  select coalesce(sum(floor(h.paid * public.ct('home_refund'))), 0)::bigint from public.homes h where h.owner_id = cid
$$;

-- Books a payment on the loan; the gold has been taken already. Returns true when nothing is left to pay.
create or replace function public.bank_book(cid uuid, n bigint) returns boolean language plpgsql security definer set search_path to 'public' as $$
declare a public.bank_accounts; up text;
begin
  select * into a from public.bank_accounts where owner_id = cid for update;
  if n < public.bank_owed(a) then
    update public.bank_accounts set loan_paid = loan_paid + n, late = late - n where owner_id = cid;
    return false;
  end if;
  if a.late is null and a.loan_counts and a.loan_at <= now() - make_interval(days => public.ct('bank_credit_days')::int) then
    select name into up from public.bank_credits where credit = a.credit + 1;
  end if;
  update public.bank_accounts set loan = null, loan_rate = null, loan_days = null, loan_at = null, loan_due = null, loan_paid = null, loan_backed = null, loan_counts = null,
         late = null, credit = credit + (up is not null)::int where owner_id = cid;
  if up is null then perform public.write_log(cid, 'info', 'Your loan at the bank is paid back.');
  else perform public.write_log(cid, 'info', format('Your loan at the bank is paid back, and you can borrow more next time. The bank calls you: %s.', up)); end if;
  return true;
end $$;

-- The day a loan is due, and every time gold comes into the account of a hero who is late: the bank takes what is owed from the account.
-- What is missing on the day grows once by the fee; the credit falls by one step.
create or replace function public.bank_settle(cid uuid) returns void language plpgsql security definer set search_path to 'public' as $$
declare a public.bank_accounts; need bigint; pay bigint;
begin
  select * into a from public.bank_accounts where owner_id = cid for update;
  if a.loan is null or (a.late is null and a.loan_due > now()) then return; end if;
  need := public.bank_owed(a); pay := least(a.gold, need);
  if pay > 0 then
    update public.bank_accounts set gold = gold - pay where owner_id = cid;
    perform public.write_log(cid, 'info', format('The bank takes %s gold from your account for your loan.', pay));
  end if;
  if (pay > 0 or need = 0) and public.bank_book(cid, pay) then return; end if;
  if a.late is null then
    need := ceil((need - pay) * (1 + public.ct('bank_late_fee')))::bigint;
    update public.bank_accounts set late = need, credit = greatest(0, credit - 1) where owner_id = cid;
    perform public.write_log(cid, 'loss', format('Your loan was due and is not paid. You owe the bank %s gold, and it keeps a part of all gold you get until that is paid.', need));
  end if;
end $$;

-- Loans that are due. The hero's row is locked first, as every act of a hero does it; who is busy right now gets their turn a minute later.
create or replace function public.bank_tick() returns void language plpgsql security definer set search_path to 'public' as $$
declare x uuid;
begin
  for x in select owner_id from public.bank_accounts where loan is not null and late is null and loan_due <= now() order by loan_due limit 200 loop
    perform 1 from public.characters where id = x for update skip locked;
    if found then perform public.bank_settle(x); end if;
  end loop;
end $$;
select pg_temp.patch('public.minute_tick()'::regprocedure,
  $a$  begin perform public.junk_settle();$a$,
  $b$  begin perform public.bank_tick(); exception when others then raise warning 'minute_tick bank_tick: %', sqlerrm; end;  /* v0375 */
  begin perform public.junk_settle();$b$);

-- A hero who is late: the bank keeps a part of every gold that comes in, wherever it comes from.
create or replace function public.bank_keep() returns trigger language plpgsql security definer set search_path to 'public' as $$
declare debt bigint; part bigint;
begin
  select late into debt from public.bank_accounts where owner_id = new.id and late is not null;
  if debt is null then return new; end if;
  part := least(debt, ceil((new.gold - old.gold) * public.ct('bank_late_keep')))::bigint;
  new.gold := new.gold - part;
  perform public.bank_book(new.id, part);
  return new;
end $$;
drop trigger if exists bank_keep on public.characters;
create trigger bank_keep before update of gold on public.characters for each row when (new.gold > old.gold) execute function public.bank_keep();

-- The hero at the counter with nothing else to do; what is due is settled first.
create or replace function public.bank_hero() returns public.characters language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.my_character();
begin
  if not exists (select 1 from public.city_spots where city = c.location and kind = 'bank') then
    raise exception 'There is no bank here' using detail = public.err_ev('e_bank_none', '[]'::jsonb);
  end if;
  c := public.home_require('bank');
  insert into public.bank_accounts (owner_id) values (c.id) on conflict do nothing;
  perform public.bank_settle(c.id);
  return c;
end $$;

-- What a hero pays at the bank comes from the account first, then from the purse.
create or replace function public.bank_pay(c public.characters, n bigint) returns void language plpgsql security definer set search_path to 'public' as $$
declare b bigint := (select gold from public.bank_accounts where owner_id = c.id for update);
begin
  if b + c.gold < n then
    raise exception 'You need % gold for this. You have %', n, b + c.gold using detail = public.err_ev('e_home_gold', jsonb_build_array(n, b + c.gold));
  end if;
  update public.bank_accounts set gold = gold - least(b, n) where owner_id = c.id;
  if n > b then update public.characters set gold = gold - (n - b) where id = c.id; end if;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 5. The account
-- ---------------------------------------------------------------------------------------------------------------
-- Null: everything.
create or replace function public.bank_put(p_gold bigint default null) returns bigint language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.bank_hero(); n bigint := least(coalesce(p_gold, c.gold), c.gold);
begin
  if n < 1 then raise exception 'There is no gold to move' using detail = public.err_ev('e_bank_nothing', '[]'::jsonb); end if;
  update public.characters set gold = gold - n where id = c.id;
  update public.bank_accounts set gold = gold + n where owner_id = c.id;
  perform public.bank_settle(c.id);
  return n;
end $$;

create or replace function public.bank_take(p_gold bigint default null) returns bigint language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.bank_hero(); n bigint;
begin
  select least(coalesce(p_gold, gold), gold, 2000000000 - c.gold) into n from public.bank_accounts where owner_id = c.id;
  if n < 1 then raise exception 'There is no gold to move' using detail = public.err_ev('e_bank_nothing', '[]'::jsonb); end if;
  update public.bank_accounts set gold = gold - n where owner_id = c.id;
  update public.characters set gold = gold + n where id = c.id;
  return n;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 6. Deposits
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.bank_lock(p_gold bigint, p_days int) returns bigint language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.bank_hero(); r numeric := (select deposit from public.bank_terms where days = p_days); cap bigint := (public.ct('bank_deposit_cap') * c.level)::bigint; has bigint; k int;
begin
  if r is null then raise exception 'Unknown choice' using detail = public.err_ev('e_bank_choice', '[]'::jsonb); end if;
  if coalesce(p_gold, 0) < 100 then raise exception 'The bank does not write a paper for less than % gold', 100 using detail = public.err_ev('e_bank_small', jsonb_build_array(100)); end if;
  select coalesce(sum(amount), 0), count(*) into has, k from public.bank_deposits where owner_id = c.id;
  if has + p_gold > cap then
    raise exception 'All your deposits together can hold % gold at your level', cap using detail = public.err_ev('e_bank_cap', jsonb_build_array(cap));
  end if;
  if k >= public.ct('bank_deposit_max') then
    raise exception 'You can have % deposits at once', public.ct('bank_deposit_max')::int using detail = public.err_ev('e_bank_many', jsonb_build_array(public.ct('bank_deposit_max')::int));
  end if;
  perform public.bank_pay(c, p_gold);
  insert into public.bank_deposits (owner_id, amount, days, rate, until) values (c.id, p_gold, p_days, r, now() + make_interval(days => p_days));
  return p_gold;
end $$;

-- Closes a deposit: with the interest when its time is over, without it before. The gold goes to the account.
create or replace function public.bank_unlock(p_id bigint) returns bigint language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.bank_hero(); d public.bank_deposits; n bigint;
begin
  delete from public.bank_deposits where id = p_id and owner_id = c.id returning * into d;
  if d.id is null then raise exception 'This deposit is closed already' using detail = public.err_ev('e_bank_gone', '[]'::jsonb); end if;
  n := d.amount + case when d.until <= now() then floor(d.amount * d.rate)::bigint else 0 end;
  update public.bank_accounts set gold = gold + n where owner_id = c.id;
  perform public.write_log(c.id, 'info', format('The bank pays %s gold from your deposit into your account.', n));
  perform public.bank_settle(c.id);
  return n;
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 7. Loans
-- ---------------------------------------------------------------------------------------------------------------
-- The gold goes to the account.
create or replace function public.bank_borrow(p_gold bigint, p_days int) returns bigint language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.bank_hero(); a public.bank_accounts; r numeric := (select loan from public.bank_terms where days = p_days); own bigint; house bigint := public.bank_house_value(c.id); total bigint;
begin
  if c.level < public.ct('bank_loan_level') then
    raise exception 'The bank lends gold to heroes from level %', public.ct('bank_loan_level')::int using detail = public.err_ev('e_bank_level', jsonb_build_array(public.ct('bank_loan_level')::int));
  end if;
  if r is null then raise exception 'Unknown choice' using detail = public.err_ev('e_bank_choice', '[]'::jsonb); end if;
  select * into a from public.bank_accounts where owner_id = c.id;
  if a.loan is not null then raise exception 'Pay back your loan first' using detail = public.err_ev('e_bank_loan', '[]'::jsonb); end if;
  if coalesce(p_gold, 0) < 100 then raise exception 'The bank does not write a paper for less than % gold', 100 using detail = public.err_ev('e_bank_small', jsonb_build_array(100)); end if;
  own := c.level * (select per_level from public.bank_credits where credit = a.credit); total := own + house;
  if p_gold > total then raise exception 'The bank lends you up to % gold', total using detail = public.err_ev('e_bank_limit', jsonb_build_array(total)); end if;
  update public.bank_accounts set gold = gold + p_gold, loan = p_gold, loan_rate = r, loan_days = p_days, loan_at = now(), loan_due = now() + make_interval(days => p_days), loan_paid = 0,
         loan_backed = p_gold > own, loan_counts = p_gold >= own * public.ct('bank_credit_part'), late = null where owner_id = c.id;
  perform public.write_log(c.id, 'info', format('The bank lends you %s gold for %s days.', p_gold, p_days));
  return p_gold;
end $$;

-- Null: all of it.
create or replace function public.bank_repay(p_gold bigint default null) returns bigint language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.bank_hero(); a public.bank_accounts; n bigint;
begin
  select * into a from public.bank_accounts where owner_id = c.id;
  if a.loan is null then raise exception 'You have no loan' using detail = public.err_ev('e_bank_no_loan', '[]'::jsonb); end if;
  n := least(coalesce(p_gold, public.bank_owed(a)), public.bank_owed(a));
  if n < 1 then raise exception 'There is no gold to move' using detail = public.err_ev('e_bank_nothing', '[]'::jsonb); end if;
  perform public.bank_pay(c, n);
  perform public.bank_book(c.id, n);
  return n;
end $$;

-- A house that stands behind a loan stays until the loan is paid.
select pg_temp.patch('public.home_sell()'::regprocedure,
  $a$  back := floor(h.paid * public.ct('home_refund'))::bigint;$a$,
  $b$  if exists (select 1 from public.bank_accounts where owner_id = c.id and loan is not null and loan_backed) then  /* v0375 */
    raise exception 'Your houses stand behind your loan at the bank. Pay it back first' using detail = public.err_ev('e_bank_house', '[]'::jsonb);
  end if;
  back := floor(h.paid * public.ct('home_refund'))::bigint;$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 8. The vault
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.bank_vault_buy() returns int language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.bank_hero(); v public.bank_vaults;
begin
  select v2.* into v from public.bank_accounts a join public.bank_vaults v2 on v2.grade = a.vault + 1 where a.owner_id = c.id;
  if v.grade is null then raise exception 'The bank has no bigger vault' using detail = public.err_ev('e_bank_biggest', '[]'::jsonb); end if;
  perform public.bank_pay(c, v.gold);
  update public.bank_accounts set vault = v.grade where owner_id = c.id;
  perform public.write_log(c.id, 'info', format('The bank gives you the key to your vault: %s.', v.name));
  return v.grade;
end $$;

-- Into the vault: items by id, materials as {"id": how many}. Materials go in as far as there is room. The twin of home_store().
create or replace function public.bank_store(p_items bigint[] default '{}', p_goods jsonb default '{}'::jsonb) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.bank_hero(); v public.bank_vaults; ids bigint[] := coalesce((select array_agg(distinct x) from unnest(coalesce(p_items, '{}')) x), '{}');
  bad text; free int; k text; q int; moved int := 0; asked boolean := false;
begin
  select v2.* into v from public.bank_accounts a join public.bank_vaults v2 on v2.grade = a.vault where a.owner_id = c.id;
  if v.grade is null then raise exception 'You have no vault yet' using detail = public.err_ev('e_bank_no_vault', '[]'::jsonb); end if;
  if cardinality(ids) > 0 then
    select string_agg(coalesce(t.name, x::text), ', ') into bad
      from unnest(ids) x left join public.inventory i on i.id = x and i.character_id = c.id left join public.item_templates t on t.id = i.item_id
     where i.id is null or i.equipped or exists (select 1 from public.character_runes cr where cr.socketed_in = i.id);
    if bad is not null then
      raise exception 'These cannot go into the vault (worn, holding runes or gone): %', bad using detail = public.err_ev('e_bank_bad_items', jsonb_build_array(bad));
    end if;
    if (select count(*) from public.bank_items where owner_id = c.id) + cardinality(ids) > v.items then
      raise exception 'Your vault holds % items', v.items using detail = public.err_ev('e_bank_vault_items', jsonb_build_array(v.items));
    end if;
    insert into public.bank_items (id, owner_id, item) select i.id, c.id, to_jsonb(i) from public.inventory i where i.id = any(ids);
    delete from public.inventory where id = any(ids);
  end if;
  free := v.goods - coalesce((select sum(qty) from public.bank_goods where owner_id = c.id), 0);
  for k, q in select r.id, least((e.value #>> '{}')::numeric, cr.qty)::int
                from jsonb_each(case when jsonb_typeof(p_goods) = 'object' then p_goods else '{}'::jsonb end) e
                join public.resources r on r.id = e.key and r.kind <> 'cargo'
                join public.character_resources cr on cr.character_id = c.id and cr.resource_id = r.id
               where jsonb_typeof(e.value) = 'number' and (e.value #>> '{}')::numeric >= 1
               order by r.sort, r.id loop
    asked := true;
    q := least(q, free);
    continue when q <= 0;
    perform public.res_take(c.id, k, q);
    insert into public.bank_goods (owner_id, resource_id, qty) values (c.id, k, q)
    on conflict (owner_id, resource_id) do update set qty = bank_goods.qty + excluded.qty;
    free := free - q; moved := moved + q;
  end loop;
  if asked and moved = 0 then
    raise exception 'Your vault holds % units of materials, and it is full', v.goods using detail = public.err_ev('e_bank_vault_goods', jsonb_build_array(v.goods));
  end if;
  return json_build_object('items', cardinality(ids), 'goods', moved);
end $$;

-- Out of the vault, into the bag and the Resource Bag, as far as there is room. The twin of home_take().
create or replace function public.bank_fetch(p_items bigint[] default '{}', p_goods jsonb default '{}'::jsonb) returns json language plpgsql security definer set search_path to 'public' as $$
declare c public.characters := public.bank_hero(); x public.bank_items; cols text; j jsonb; free int; k text; q int; moved int := 0; n int := 0; asked boolean := false;
begin
  -- What is put back is not a find: no new spikes on a shield, no Alchemy XP for the herbs.
  perform set_config('tv.restore', 'on', true);
  if cardinality(coalesce(p_items, '{}')) > 0 then
    free := public.bag_capacity(c.id) - public.bag_used(c.id);
    for x in select * from public.bank_items where owner_id = c.id and id = any(p_items) order by array_position(p_items, id) loop
      asked := true;
      exit when n >= free;
      j := x.item || jsonb_build_object('character_id', c.id, 'equipped', false, 'equip_slot', null);
      -- Only the columns the item was stored with: one that a later update added gets its default.
      select string_agg(quote_ident(a.attname), ', ' order by a.attnum) into cols
        from pg_attribute a where a.attrelid = 'public.inventory'::regclass and a.attnum > 0 and not a.attisdropped and j ? a.attname::text;
      execute format('insert into public.inventory (%1$s) overriding system value select %1$s from jsonb_populate_record(null::public.inventory, $1)', cols) using j;
      delete from public.bank_items where id = x.id;
      n := n + 1;
    end loop;
    if asked and n = 0 then raise exception 'Your bag is full' using detail = public.err_ev('e_bag_full', '[]'::jsonb); end if;
  end if;
  asked := false;
  free := public.res_cap(c.id) - public.res_used(c.id);
  for k, q in select g.resource_id, least((e.value #>> '{}')::numeric, g.qty)::int
                from jsonb_each(case when jsonb_typeof(p_goods) = 'object' then p_goods else '{}'::jsonb end) e
                join public.bank_goods g on g.owner_id = c.id and g.resource_id = e.key
                join public.resources r on r.id = g.resource_id
               where jsonb_typeof(e.value) = 'number' and (e.value #>> '{}')::numeric >= 1
               order by r.sort, r.id loop
    asked := true;
    q := least(q, free);
    continue when q <= 0;
    delete from public.bank_goods where owner_id = c.id and resource_id = k and qty = q;
    if not found then update public.bank_goods set qty = qty - q where owner_id = c.id and resource_id = k; end if;
    perform public.res_add(c.id, k, q);
    free := free - q; moved := moved + q;
  end loop;
  perform set_config('tv.restore', '', true);
  if asked and moved = 0 then raise exception 'Your Resource Bag is full' using detail = public.err_ev('e_resource_bag_full', '[]'::jsonb); end if;
  return json_build_object('items', n, 'goods', moved);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 9. What the player sees
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.bank_state() returns json language plpgsql stable security definer set search_path to 'public' as $$
declare c public.characters := public.my_character(); a public.bank_accounts;
begin
  if c.id is null then return null; end if;
  select * into a from public.bank_accounts where owner_id = c.id;
  return json_build_object(
    'gold', coalesce(a.gold, 0),
    'terms', (select json_agg(json_build_object('days', t.days, 'deposit', t.deposit, 'loan', t.loan) order by t.days) from public.bank_terms t),
    'deposits', coalesce((select json_agg(json_build_object('id', d.id, 'amount', d.amount, 'days', d.days, 'rate', d.rate, 'until', d.until) order by d.until)
                            from public.bank_deposits d where d.owner_id = c.id), '[]'::json),
    'deposit_cap', public.ct('bank_deposit_cap') * c.level, 'deposit_max', public.ct('bank_deposit_max'),
    'vaults', (select json_agg(json_build_object('grade', v.grade, 'name', v.name, 'gold', v.gold, 'items', v.items, 'goods', v.goods) order by v.grade) from public.bank_vaults v),
    'vault', coalesce(a.vault, 0),
    'items', coalesce((select json_agg((public.trade_item_json(r.i)::jsonb || jsonb_build_object('locked', (r.i).locked)) order by r.at desc, (r.i).id)
                         from (select jsonb_populate_record(null::public.inventory, x.item) as i, x.stored_at as at from public.bank_items x where x.owner_id = c.id) r), '[]'::json),
    'goods', coalesce((select json_object_agg(g.resource_id, g.qty) from public.bank_goods g where g.owner_id = c.id), '{}'::json),
    'credits', (select json_agg(json_build_object('credit', k.credit, 'name', k.name, 'limit', k.per_level * c.level) order by k.credit) from public.bank_credits k),
    'credit', coalesce(a.credit, 0),
    'house', public.bank_house_value(c.id),
    'loan', case when a.loan is not null then json_build_object('amount', a.loan, 'rate', a.loan_rate, 'days', a.loan_days, 'at', a.loan_at, 'due', a.loan_due, 'paid', a.loan_paid,
                                                                'owed', public.bank_owed(a), 'late', a.late is not null, 'backed', a.loan_backed) end,
    'rules', json_build_object('level', public.ct('bank_loan_level'), 'fee', public.ct('bank_late_fee'), 'keep', public.ct('bank_late_keep'), 'days', public.ct('bank_credit_days'), 'part', public.ct('bank_credit_part')));
end $$;

-- On every screen: what lies in the account, and a loan that has to be paid.
select pg_temp.patch('public.get_my_state_core()'::regprocedure,
  $a$    'server_time', now(),$a$,
  $b$    'bank', (select json_build_object('gold', a.gold, 'owed', public.bank_owed(a), 'due', a.loan_due, 'late', a.late is not null)
               from public.bank_accounts a where a.owner_id = c.id and (a.gold > 0 or a.loan is not null)),  /* v0375 */
    'server_time', now(),$b$);

-- ---------------------------------------------------------------------------------------------------------------
-- 10. Texts for the Localization tab, rights
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.tr_content_rows()'::regprocedure,
  $a$    union all select 'Places', name, 'City building' from public.city_facilities$a$,
  $b$    union all select 'Places', name, 'Bank: vault ' || grade from public.bank_vaults   /* v0375 */
    union all select 'Places', name, 'Bank: credit ' || credit from public.bank_credits
    union all select 'Places', name, 'City building' from public.city_facilities$b$);

revoke all on function public.bank_owed(public.bank_accounts), public.bank_house_value(uuid), public.bank_book(uuid, bigint), public.bank_settle(uuid), public.bank_tick(), public.bank_keep(),
  public.bank_hero(), public.bank_pay(public.characters, bigint) from public, anon, authenticated;
revoke all on function public.bank_state(), public.bank_put(bigint), public.bank_take(bigint), public.bank_lock(bigint, int), public.bank_unlock(bigint), public.bank_borrow(bigint, int),
  public.bank_repay(bigint), public.bank_vault_buy(), public.bank_store(bigint[], jsonb), public.bank_fetch(bigint[], jsonb) from public, anon;
grant execute on function public.bank_state(), public.bank_put(bigint), public.bank_take(bigint), public.bank_lock(bigint, int), public.bank_unlock(bigint), public.bank_borrow(bigint, int),
  public.bank_repay(bigint), public.bank_vault_buy(), public.bank_store(bigint[], jsonb), public.bank_fetch(bigint[], jsonb) to authenticated;

insert into public.play_rules (fn, kind) values
  ('bank_state', 'read'), ('bank_put', 'act'), ('bank_take', 'act'), ('bank_lock', 'act'), ('bank_unlock', 'act'), ('bank_borrow', 'act'), ('bank_repay', 'act'),
  ('bank_vault_buy', 'act'), ('bank_store', 'act'), ('bank_fetch', 'act')
on conflict (fn) do update set kind = excluded.kind;

-- ---- Ukrainian (written by scripts/l10n0284/gen.mjs) ----
-- Interface, patch notes and journal lines (113)
with t(k, uk, src) as (values
  ('Wilmot counts to the end first…', 'Вілмот спершу долічить до кінця…', 'Wilmot counts to the end first…'),
  ('In your account', 'На вашому рахунку', 'In your account'),
  ('On you', 'При вас', 'On you'),
  ('In deposits', 'У вкладах', 'In deposits'),
  ('Bank', 'Банк', 'Bank'),
  ('Gold in the account is safe. A monster that beats you takes 10% of the gold you carry, another hero 5%. You can take it out in every city, for free.', 'Золото на рахунку в безпеці. Чудовисько, що вас здолає, забирає 10% золота, яке ви несете, інший герой — 5%. Зняти його можна в кожному місті, безкоштовно.', 'Gold in the account is safe. A monster that beats you takes 10% of the gold you carry, another hero 5%. You can take it out in every city, for free.'),
  ('how much', 'скільки', 'how much'),
  ('How much gold', 'Скільки золота', 'How much gold'),
  ('Put all in ({0})', 'Покласти все ({0})', 'Put all in ({0})'),
  ('Your gold', 'Золото', 'Your gold'),
  ('Take gold out', 'Зняти', 'Take gold out'),
  ('Take all out ({0})', 'Зняти все ({0})', 'Take all out ({0})'),
  ('“I count it twice when it comes in, and twice when it goes out.”', '«Двічі лічу, коли приймаю, і двічі, коли видаю».', '“I count it twice when it comes in, and twice when it goes out.”'),
  ('A vault keeps items and materials, and you can open it in every city. It is smaller than a chest at home and costs more, but it is always near. Trade goods for the markets stay outside.', 'Сховище береже предмети й матеріали, і відкрити його можна в кожному місті. Воно менше за скриню вдома й дорожче, зате завжди поруч. Торгові товари для ринків туди не приймають.', 'A vault keeps items and materials, and you can open it in every city. It is smaller than a chest at home and costs more, but it is always near. Trade goods for the markets stay outside.'),
  ('Items: {0} → {1}. Materials: {2} → {3}.', 'Предмети: {0} → {1}. Матеріали: {2} → {3}.', 'Items: {0} → {1}. Materials: {2} → {3}.'),
  ('{0} items and {1} materials.', '{0} предметів і {1} матеріалів.', '{0} items and {1} materials.'),
  ('The bank has no bigger vault than yours.', 'Більшого сховища, ніж ваше, у банку немає.', 'The bank has no bigger vault than yours.'),
  ('All vaults', 'Усі сховища', 'All vaults'),
  ('Vault', 'Сховище', 'Vault'),
  ('Price, once', 'Ціна, один раз', 'Price, once'),
  ('You lock gold away for a time and get more back. If you need it earlier, you get it without the interest.', 'Ви замикаєте золото на певний час і отримуєте більше, ніж поклали. Якщо воно знадобиться раніше, його повернуть без відсотків.', 'You lock gold away for a time and get more back. If you need it earlier, you get it without the interest.'),
  ('As much as I can', 'Скільки можу', 'As much as I can'),
  ('Lock away', 'Замкнути', 'Lock away'),
  ('At least 100 gold. It is taken from your account first, then from the gold on you.', 'Щонайменше 100 золота. Його беруть спершу з вашого рахунку, потім із золота при вас.', 'At least 100 gold. It is taken from your account first, then from the gold on you.'),
  ('Your deposits: {0} of {1} gold at your level.', 'Ваші вклади: {0} з {1} золота на вашому рівні.', 'Your deposits: {0} of {1} gold at your level.'),
  ('This loan is overdue. The bank keeps {0} of all gold you get until the debt is paid. The debt does not grow any more, and the bank never takes items or houses.', 'Ця позика прострочена. Банк залишає собі {0} усього золота, яке ви отримуєте, доки борг не сплачено. Борг більше не росте, а предметів і домів банк ніколи не забирає.', 'This loan is overdue. The bank keeps {0} of all gold you get until the debt is paid. The debt does not grow any more, and the bank never takes items or houses.'),
  ('{0} gold for {1}', '{0} золота на {1}', '{0} gold for {1}'),
  ('Paid back now: {0}. On the last day: {1}.{2}', 'Якщо повернути зараз: {0}. В останній день: {1}.{2}', 'Paid back now: {0}. On the last day: {1}.{2}'),
  ('Pay a part', 'Сплатити частину', 'Pay a part'),
  ('Pay all ({0})', 'Сплатити все ({0})', 'Pay all ({0})'),
  ('Pay all I have ({0})', 'Сплатити, скільки маю ({0})', 'Pay all I have ({0})'),
  ('The gold is taken from your account first, then from the gold on you. {0} {1}', 'Золото беруть спершу з вашого рахунку, потім із того, що при вас. {0} {1}', 'The gold is taken from your account first, then from the gold on you. {0} {1}'),
  ('The bank lends gold to heroes from level {0}.', 'Банк позичає золото героям від {0}-го рівня.', 'The bank lends gold to heroes from level {0}.'),
  ('“Come back when you are taller. I mean it kindly.”', '«Приходьте, коли підростете. Кажу без злості».', '“Come back when you are taller. I mean it kindly.”'),
  ('The gold comes into your account. If you pay back early, you pay interest only for the days you used; a day begun is a day.', 'Золото надходить на ваш рахунок. Якщо повернути раніше, відсотки рахують лише за використані дні; розпочатий день — це день.', 'The gold comes into your account. If you pay back early, you pay interest only for the days you used; a day begun is a day.'),
  ('With more than {0} gold your houses stand behind the loan, and you cannot sell them until it is paid.', 'Якщо взяти понад {0} золота, позику забезпечують ваші доми, і продати їх не можна, доки її не сплачено.', 'With more than {0} gold your houses stand behind the loan, and you cannot sell them until it is paid.'),
  ('Borrow', 'Позичити', 'Borrow'),
  ('At least 100 gold.', 'Щонайменше 100 золота.', 'At least 100 gold.'),
  ('Your credit', 'Довіра банку', 'Your credit'),
  ('The bank calls you', 'Банк називає вас', 'The bank calls you'),
  ('Loans up to, at your level', 'Позика до, на вашому рівні', 'Loans up to, at your level'),
  ('If you do not pay in time', 'Якщо не сплатити вчасно', 'If you do not pay in time'),
  ('The bank takes what is in your account.', 'Банк забирає те, що є на вашому рахунку.', 'The bank takes what is in your account.'),
  ('If that is not enough, {0} is added once. After that the debt does not grow.', 'Якщо цього не вистачає, один раз додається {0}. Після цього борг не росте.', 'If that is not enough, {0} is added once. After that the debt does not grow.'),
  ('The bank keeps {0} of all gold you get until the debt is paid.', 'Банк залишає собі {0} усього золота, яке ви отримуєте, доки борг не сплачено.', 'The bank keeps {0} of all gold you get until the debt is paid.'),
  ('Your credit falls by one step.', 'Довіра банку падає на один щабель.', 'Your credit falls by one step.'),
  ('The bank never takes items or houses.', 'Предметів і домів банк ніколи не забирає.', 'The bank never takes items or houses.'),
  ('Pay {0} gold for this vault: {1}? You pay once, it stays yours.', 'Заплатити {0} золота за це сховище: {1}? Ви платите один раз, і воно лишається вашим.', 'Pay {0} gold for this vault: {1}? You pay once, it stays yours.'),
  ('Take {0} gold out now? You lose the interest: {1} gold.', 'Забрати {0} золота зараз? Ви втратите відсотки: {1} золота.', 'Take {0} gold out now? You lose the interest: {1} gold.'),
  ('Borrow {0} gold for {1}? You pay back {2} by {3}.', 'Позичити {0} золота на {1}? До {3} треба повернути {2}.', 'Borrow {0} gold for {1}? You pay back {2} by {3}.'),
  ('Your houses stand behind this loan: you cannot sell them until it is paid.', 'Позику забезпечують ваші доми: продати їх не можна, доки її не сплачено.', 'Your houses stand behind this loan: you cannot sell them until it is paid.'),
  ('Overdue debt', 'Прострочений борг', 'Overdue debt'),
  ('Loan to pay back', 'Позика до сплати', 'Loan to pay back'),
  ('Deposits', 'Вклади', 'Deposits'),
  ('Loans', 'Позики', 'Loans'),
  ('{0} left, until {1}', 'Ще {0}, до {1}', '{0} left, until {1}'),
  ('The time is over: collect your gold.', 'Час минув: заберіть своє золото.', 'The time is over: collect your gold.'),
  ('Take out early', 'Забрати раніше', 'Take out early'),
  ('You can lock away {0} at most.', 'Замкнути можна щонайбільше {0}.', 'You can lock away {0} at most.'),
  ('You get {0} gold back on {1}.', '{1} ви отримаєте {0} золота.', 'You get {0} gold back on {1}.'),
  ('You have paid {0} already.', 'Ви вже сплатили {0}.', 'You have paid {0} already.'),
  ('On the last day the bank takes it from your account by itself.', 'В останній день банк сам забере його з вашого рахунку.', 'On the last day the bank takes it from your account by itself.'),
  ('You can borrow up to {0} gold, {1} of it because of your houses.', 'Ви можете позичити до {0} золота, з них {1} завдяки вашим домам.', 'You can borrow up to {0} gold, {1} of it because of your houses.'),
  ('You can borrow up to {0} gold.', 'Ви можете позичити до {0} золота.', 'You can borrow up to {0} gold.'),
  ('You pay back {0} gold by {1}, less if you pay early.', 'Повернути треба {0} золота до {1}, або менше, якщо сплатите раніше.', 'You pay back {0} gold by {1}, less if you pay early.'),
  ('Next: {0}. Pay back in time a loan of at least half of your limit that you kept for {1} or longer.', 'Далі: {0}. Поверніть вчасно позику, не меншу за половину вашої межі, яку ви тримали {1} або довше.', 'Next: {0}. Pay back in time a loan of at least half of your limit that you kept for {1} or longer.'),
  ('Wilmot Grice, who counts everything twice', 'Вілмот Грайс, який усе лічить двічі', 'Wilmot Grice, who counts everything twice'),
  ('If a monster beats you, you drop <strong>10% of the gold you carry</strong> and must rest until you have HP again. Gold in the bank is safe.', 'Якщо чудовисько вас здолає, ви губите <strong>10% золота, яке несете</strong>, і мусите відпочивати, доки знову не матимете ОЗ. Золото в банку в безпеці.', 'If a monster beats you, you drop <strong>10% of the gold you carry</strong> and must rest until you have HP again. Gold in the bank is safe.'),
  ('🏦 The bank', '🏦 Банк', '🏦 The bank'),
  ('Every city of the world has a bank among its shops (Hearthmoor and the cities of guilds have none). It is <strong>one bank with many doors</strong>: your account, your vault, your deposits and your loan are the same in all of them. Wilmot Grice counts everything twice.', 'У кожному місті світу серед крамниць є банк (у Гартмурі й містах гільдій його немає). Це <strong>один банк із багатьма дверима</strong>: ваш рахунок, сховище, вклади й позика однакові в усіх. Вілмот Грайс усе лічить двічі.', 'Every city of the world has a bank among its shops (Hearthmoor and the cities of guilds have none). It is <strong>one bank with many doors</strong>: your account, your vault, your deposits and your loan are the same in all of them. Wilmot Grice counts everything twice.'),
  ('<strong>The account</strong> keeps gold safe. Every loss of gold, to a monster, to the dark or to another hero, counts only the gold you carry. Putting gold in and taking it out is free. What you buy at the bank is paid from the account first, then from the gold on you.', '<strong>Рахунок</strong> береже золото. Кожна втрата золота, чи то від чудовиська, чи від темряви, чи від іншого героя, рахується лише з того, що ви несете. Класти й знімати золото можна безкоштовно. За все, що ви купуєте в банку, беруть спершу з рахунку, потім із золота при вас.', '<strong>The account</strong> keeps gold safe. Every loss of gold, to a monster, to the dark or to another hero, counts only the gold you carry. Putting gold in and taking it out is free. What you buy at the bank is paid from the account first, then from the gold on you.'),
  ('The vault', 'Сховище', 'The vault'),
  ('keeps items and materials, like the chest of a house, but it opens in every city. A chest is bigger and cheaper and stays where it is. You pay for each size once: worn gear, gear with runes in it and trade goods stay outside.', 'береже предмети й матеріали, як скриня вдома, але відкривається в кожному місті. Скриня більша, дешевша й лишається на місці. За кожен розмір ви платите один раз. Одягнене спорядження, спорядження з рунами й торгові товари туди не приймають.', 'keeps items and materials, like the chest of a house, but it opens in every city. A chest is bigger and cheaper and stays where it is. You pay for each size once: worn gear, gear with runes in it and trade goods stay outside.'),
  ('Small box', 'Мала скринька', 'Small box'),
  ('Large box', 'Велика скринька', 'Large box'),
  ('Strongroom', 'Комора з замком', 'Strongroom'),
  ('Double strongroom', 'Подвійна комора', 'Double strongroom'),
  ('Private vault', 'Приватне сховище', 'Private vault'),
  ('<strong>Deposits:</strong> lock at least 100 gold away and get more back: 1% after 3 days, 3% after 7 days, 15% after 30 days. If you need it earlier, you get it without the interest. You can have 10 deposits, and all of them together can hold 5,000 gold for each of your levels. The gold comes into your account when you collect it.', '<strong>Вклади:</strong> замкніть щонайменше 100 золота й отримайте більше: 1% за 3 дні, 3% за 7 днів, 15% за 30 днів. Якщо воно знадобиться раніше, його повернуть без відсотків. Можна мати 10 вкладів, а разом вони вміщають 5 000 золота за кожен ваш рівень. Коли ви забираєте вклад, золото надходить на рахунок.', '<strong>Deposits:</strong> lock at least 100 gold away and get more back: 1% after 3 days, 3% after 7 days, 15% after 30 days. If you need it earlier, you get it without the interest. You can have 10 deposits, and all of them together can hold 5,000 gold for each of your levels. The gold comes into your account when you collect it.'),
  ('<strong>Loans</strong> start at level 20, one at a time: 8% for 7 days, 15% for 14 days, 28% for 30 days. If you pay back early, you pay only for the days you used (a day begun is a day). You can also pay in parts.', '<strong>Позики</strong> доступні від 20-го рівня, по одній за раз: 8% за 7 днів, 15% за 14 днів, 28% за 30 днів. Якщо повернути раніше, ви платите лише за використані дні (розпочатий день — це день). Можна платити й частинами.', '<strong>Loans</strong> start at level 20, one at a time: 8% for 7 days, 15% for 14 days, 28% for 30 days. If you pay back early, you pay only for the days you used (a day begun is a day). You can also pay in parts.'),
  ('<strong>How much you can borrow</strong> depends on your level and on what the bank thinks of you. For each of your levels it is 300 gold for a new customer, then 600, 1,200, 2,000 and at last 3,500 for a friend of the bank. You rise by one step when you pay back in time a loan of at least half of your limit that you kept for 3 days or longer.', '<strong>Скільки можна позичити</strong>, залежить від вашого рівня й від того, що про вас думає банк. За кожен ваш рівень це 300 золота для нового клієнта, далі 600, 1 200, 2 000 і нарешті 3 500 для друга банку. Ви піднімаєтеся на щабель, коли вчасно повертаєте позику, не меншу за половину вашої межі, яку тримали 3 дні або довше.', '<strong>How much you can borrow</strong> depends on your level and on what the bank thinks of you. For each of your levels it is 300 gold for a new customer, then 600, 1,200, 2,000 and at last 3,500 for a friend of the bank. You rise by one step when you pay back in time a loan of at least half of your limit that you kept for 3 days or longer.'),
  ('<strong>A house helps:</strong> what you would get for your houses is added to the limit. If you borrow more than your level alone allows, your houses stand behind the loan, and you cannot sell them until it is paid.', '<strong>Дім допомагає:</strong> те, що ви отримали б за свої доми, додається до межі. Якщо взяти більше, ніж дозволяє сам ваш рівень, позику забезпечують ваші доми, і продати їх не можна, доки її не сплачено.', '<strong>A house helps:</strong> what you would get for your houses is added to the limit. If you borrow more than your level alone allows, your houses stand behind the loan, and you cannot sell them until it is paid.'),
  ('<strong>On the last day</strong> the bank takes what you owe from your account by itself. If there is not enough, it adds 10% to the rest, once. From then on it keeps half of all gold you get until the debt is paid, and you fall by one step. The debt does not grow any more, and the bank never takes items or houses.', '<strong>В останній день</strong> банк сам забирає борг із вашого рахунку. Якщо там не вистачає, він один раз додає 10% до решти. Відтоді він залишає собі половину всього золота, яке ви отримуєте, доки борг не сплачено, а ви падаєте на один щабель. Борг більше не росте, а предметів і домів банк ніколи не забирає.', '<strong>On the last day</strong> the bank takes what you owe from your account by itself. If there is not enough, it adds 10% to the rest, once. From then on it keeps half of all gold you get until the debt is paid, and you fall by one step. The debt does not grow any more, and the bank never takes items or houses.'),
  ('🏦 In the bank: {0} gold', '🏦 У банку: {0} золота', '🏦 In the bank: {0} gold'),
  ('Your loan at the bank is overdue: the bank keeps half of all gold you get until it is paid.', 'Ваша позика в банку прострочена: банк залишає собі половину всього золота, яке ви отримуєте, доки її не сплачено.', 'Your loan at the bank is overdue: the bank keeps half of all gold you get until it is paid.'),
  ('Loan due today', 'Позику треба сплатити сьогодні', 'Loan due today'),
  ('Your loan at the bank is due within a day. On that day the bank takes the gold from your account.', 'Вашу позику в банку треба сплатити впродовж доби. Того дня банк забере золото з вашого рахунку.', 'Your loan at the bank is due within a day. On that day the bank takes the gold from your account.'),
  ('Overdue debt at the bank: {0} gold', 'Прострочений борг у банку: {0} золота', 'Overdue debt at the bank: {0} gold'),
  ('Loan to pay back: {0} gold, {1} left', 'Позика до сплати: {0} золота, ще {1}', 'Loan to pay back: {0} gold, {1} left'),
  ('Vault or bag', 'Сховище чи сумка', 'Vault or bag'),
  ('In the vault', 'У сховищі', 'In the vault'),
  ('Search the vault', 'Шукати в сховищі', 'Search the vault'),
  ('The vault has room for {0}.', 'У сховищі є місце для {0}.', 'The vault has room for {0}.'),
  ('Worn gear and gear with runes in it cannot go into the vault. Locked items stay locked.', 'Одягнене спорядження й спорядження з рунами в сховище не покласти. Замкнені предмети лишаються замкненими.', 'Worn gear and gear with runes in it cannot go into the vault. Locked items stay locked.'),
  ('No items in the vault yet. Open "In your bag" to put some in.', 'У сховищі ще немає предметів. Відкрийте «У сумці», щоб щось покласти.', 'No items in the vault yet. Open "In your bag" to put some in.'),
  ('vault', 'сховище', 'vault'),
  ('No materials in the vault or in your Resource Bag.', 'Немає матеріалів ні в сховищі, ні в Торбі ресурсів.', 'No materials in the vault or in your Resource Bag.'),
  ('Every shop: gear, arrows, medicine, horses at the Stables, the auction house, the Bank and the Junk Dealer (the only one who buys your loot).', 'Усі крамниці: спорядження, стріли, ліки, коні в Стайнях, аукціон, Банк і Лахмітник (єдиний, хто купує вашу здобич).', 'Every shop: gear, arrows, medicine, horses at the Stables, the auction house, the Bank and the Junk Dealer (the only one who buys your loot).'),
  ('The Bank', 'Банк', 'The Bank'),
  ('Every city of the world has a bank now, among its Shops. It is one bank with many doors: what you leave in one city you can take out in any other.', 'Тепер у кожному місті світу серед крамниць є банк. Це один банк із багатьма дверима: що ви лишили в одному місті, можна забрати в будь-якому іншому.', 'Every city of the world has a bank now, among its Shops. It is one bank with many doors: what you leave in one city you can take out in any other.'),
  ('The account keeps your gold safe. A monster that beats you takes 10% of the gold you carry and another hero 5%, but never what is in the bank. Putting gold in and taking it out is free.', 'Рахунок береже ваше золото. Чудовисько, що вас здолає, забирає 10% золота, яке ви несете, а інший герой 5%, але ніколи те, що в банку. Класти й знімати золото можна безкоштовно.', 'The account keeps your gold safe. A monster that beats you takes 10% of the gold you carry and another hero 5%, but never what is in the bank. Putting gold in and taking it out is free.'),
  ('The vault keeps items and materials and opens in every city. There are five sizes, from 15 items and 1,000 materials for 2,000 gold to 100 items and 20,000 materials.', 'Сховище береже предмети й матеріали й відкривається в кожному місті. Є п''ять розмірів: від 15 предметів і 1 000 матеріалів за 2 000 золота до 100 предметів і 20 000 матеріалів.', 'The vault keeps items and materials and opens in every city. There are five sizes, from 15 items and 1,000 materials for 2,000 gold to 100 items and 20,000 materials.'),
  ('Deposits: lock gold away for 3, 7 or 30 days and get 1%, 3% or 15% more back. All your deposits together can hold 5,000 gold for each of your levels.', 'Вклади: замкніть золото на 3, 7 або 30 днів і отримайте на 1%, 3% або 15% більше. Усі ваші вклади разом вміщають 5 000 золота за кожен ваш рівень.', 'Deposits: lock gold away for 3, 7 or 30 days and get 1%, 3% or 15% more back. All your deposits together can hold 5,000 gold for each of your levels.'),
  ('Loans from level 20, for 7, 14 or 30 days. The first one is small. Every loan you pay back in time lets you borrow more, and the value of your houses counts too. If you pay early, you pay less.', 'Позики від 20-го рівня, на 7, 14 або 30 днів. Перша невелика. Кожна вчасно повернена позика дозволяє позичити більше, а ціна ваших домів теж додається. Хто платить раніше, платить менше.', 'Loans from level 20, for 7, 14 or 30 days. The first one is small. Every loan you pay back in time lets you borrow more, and the value of your houses counts too. If you pay early, you pay less.'),
  ('If you do not pay in time, the bank adds 10% once and keeps half of all gold you get until the debt is paid. It never takes items or houses, and the debt never grows any further.', 'Якщо не сплатити вчасно, банк один раз додає 10% і залишає собі половину всього золота, яке ви отримуєте, доки борг не сплачено. Предметів і домів він ніколи не забирає, і далі борг не росте.', 'If you do not pay in time, the bank adds 10% once and keeps half of all gold you get until the debt is paid. It never takes items or houses, and the debt never grows any further.'),
  ('Your hero card shows the gold in the bank and when a loan is due. The guide has a new page under Cities: The bank.', 'Картка героя показує золото в банку й коли треба сплатити позику. У посібнику в розділі «Міста» з''явилася нова сторінка: «Банк».', 'Your hero card shows the gold in the bank and when a loan is due. The guide has a new page under Cities: The bank.'),
  ('The bank gives you the key to your vault: {0}.', 'Банк видає вам ключ від сховища: {0}.', 'The bank gives you the key to your vault: {0}.'),
  ('The bank lends you {0} gold for {1} days.', 'Банк позичає вам {0} золота на {1} днів.', 'The bank lends you {0} gold for {1} days.'),
  ('The bank pays {0} gold from your deposit into your account.', 'Банк виплачує {0} золота з вашого вкладу на ваш рахунок.', 'The bank pays {0} gold from your deposit into your account.'),
  ('The bank takes {0} gold from your account for your loan.', 'Банк забирає {0} золота з вашого рахунку за позику.', 'The bank takes {0} gold from your account for your loan.'),
  ('Your loan at the bank is paid back, and you can borrow more next time. The bank calls you: {0}.', 'Вашу позику в банку сплачено, і наступного разу ви зможете позичити більше. Банк називає вас: {0}.', 'Your loan at the bank is paid back, and you can borrow more next time. The bank calls you: {0}.'),
  ('Your loan at the bank is paid back.', 'Вашу позику в банку сплачено.', 'Your loan at the bank is paid back.'),
  ('Your loan was due and is not paid. You owe the bank {0} gold, and it keeps a part of all gold you get until that is paid.', 'Настав день сплати, а позику не сплачено. Ви винні банку {0} золота, і він залишає собі частину всього золота, яке ви отримуєте, доки борг не сплачено.', 'Your loan was due and is not paid. You owe the bank {0} gold, and it keeps a part of all gold you get until that is paid.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.37.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (17)
with t(k, uk, src) as (values
  ('e_bank_bad_items', 'Це не можна покласти в сховище (одягнене, з рунами або вже зникло): {0}', 'These cannot go into the vault (worn, holding runes or gone): {0}'),
  ('e_bank_biggest', 'Більшого сховища в банку немає', 'The bank has no bigger vault'),
  ('e_bank_cap', 'Усі ваші вклади разом вміщають {0} золота на вашому рівні', 'All your deposits together can hold {0} gold at your level'),
  ('e_bank_choice', 'Такого вибору немає', 'Unknown choice'),
  ('e_bank_gone', 'Цей вклад уже закрито', 'This deposit is closed already'),
  ('e_bank_house', 'Ваші доми забезпечують позику в банку. Спершу поверніть її', 'Your houses stand behind your loan at the bank. Pay it back first'),
  ('e_bank_level', 'Банк позичає золото героям від {0}-го рівня', 'The bank lends gold to heroes from level {0}'),
  ('e_bank_limit', 'Банк позичає вам до {0} золота', 'The bank lends you up to {0} gold'),
  ('e_bank_loan', 'Спершу поверніть свою позику', 'Pay back your loan first'),
  ('e_bank_many', 'Вкладів може бути щонайбільше {0} водночас', 'You can have {0} deposits at once'),
  ('e_bank_no_loan', 'У вас немає позики', 'You have no loan'),
  ('e_bank_no_vault', 'У вас ще немає сховища', 'You have no vault yet'),
  ('e_bank_none', 'Тут немає банку', 'There is no bank here'),
  ('e_bank_nothing', 'Немає золота, яке можна перемістити', 'There is no gold to move'),
  ('e_bank_small', 'Банк не пише паперів на суму, меншу за {0} золота', 'The bank does not write a paper for less than {0} gold'),
  ('e_bank_vault_goods', 'Ваше сховище вміщає {0} одиниць матеріалів, і воно повне', 'Your vault holds {0} units of materials, and it is full'),
  ('e_bank_vault_items', 'Ваше сховище вміщає {0} предметів', 'Your vault holds {0} items')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.37.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (12)
with t(k, uk, src) as (values
  ('Bank', 'Банк', 'Bank'),
  ('Thick walls, a small window and a brass scale. What you leave here you can take out in any other city.', 'Товсті стіни, маленьке віконце й мідні терези. Що ви лишите тут, можна забрати в будь-якому іншому місті.', 'Thick walls, a small window and a brass scale. What you leave here you can take out in any other city.'),
  ('Small box', 'Мала скринька', 'Small box'),
  ('Large box', 'Велика скринька', 'Large box'),
  ('Strongroom', 'Комора з замком', 'Strongroom'),
  ('Double strongroom', 'Подвійна комора', 'Double strongroom'),
  ('Private vault', 'Приватне сховище', 'Private vault'),
  ('New customer', 'Новий клієнт', 'New customer'),
  ('Known customer', 'Знайомий клієнт', 'Known customer'),
  ('Trusted customer', 'Надійний клієнт', 'Trusted customer'),
  ('Valued customer', 'Шанований клієнт', 'Valued customer'),
  ('Friend of the bank', 'Друг банку', 'Friend of the bank')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.37.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- only a text whose English changed
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
