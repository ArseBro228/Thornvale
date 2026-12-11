-- 0108 (v0.16.0): the crafting rework.
-- Re-runnable. Arsen's asks: attempt any recipe whatever your level, with a very high chance of a
-- failed or junk result when the requirement is not met; better skill raises the chance of
-- exceptional results; crafting takes time, and the profession's level progress is shown while
-- you work (the client reads it from the state).
--
-- * No level gate. For a recipe that asks for profession level R and a crafter at level L:
--     below it (L < R):   fail chance = min(95%, 25% + 7% per missing level), cut by Steady Hands
--     at or above (L>=R): exceptional chance = min(60%, 2% + 1% per level above + Masterwork)
--   A failed material or brew is lost. A failed item is ruined half the time and comes out as
--   Junk (crude, no bonuses, 60% stats) the other half. Materials and gold are spent either way.
--   Exceptional: a material or brew gives double; an item is rolled up to 5 times for a rarity
--   above its base and is at least Superior quality.
--   A failure teaches a third of the XP; a success above your level teaches half as much again.
-- * Thrift (Master perk): each piece has a chance to give its materials back.
-- * Time. craft() now starts a job: the hero is busy at the bench for
--     (materials 4 + 2 x tier, brews and arrows 6 + 3 x tier, items 12 + 8 x tier seconds)
--     / (1 + 1% per profession level + Quick Work), at least 3 s a piece.
--   Everything is checked when you start; materials are taken and results rolled when the job
--   ends (or, for the pieces already finished, when you stop it).
-- Every number is a first guess.

alter table public.characters add column if not exists craft_job jsonb;
alter table public.characters add column if not exists craft_last jsonb;
alter table public.characters drop constraint if exists characters_action_check;
alter table public.characters add constraint characters_action_check
  check (action in ('hunt', 'fight', 'travel', 'walk', 'gather', 'pvp', 'craft'));

create or replace function public.busy_why(c public.characters) returns text
language sql stable security definer set search_path = public as $$
  select case c.action
    when 'fight' then 'You are in a fight. Finish it first'
    when 'pvp' then 'You are in the ring. Finish the fight first'
    when 'travel' then 'You are on the road. You can do that when you arrive'
    when 'walk' then 'You are walking across town. You can do that in a moment'
    when 'gather' then 'You are gathering. Stop gathering first'
    when 'craft' then 'You are working at the bench. Wait for it or stop the work first'
    when 'hunt' then 'You are on Auto-Battle. Stop it first'
    else 'You are busy' end
$$;

create or replace function public.craft_fail_chance(p_level int, p_need int, p_safe numeric) returns numeric
language sql immutable as $$
  select case when coalesce(p_need, 0) <= p_level then 0
              else round(least(0.95, 0.25 + 0.07 * (p_need - p_level)) * (1 - least(0.40, greatest(0, coalesce(p_safe, 0)))), 4) end
$$;
create or replace function public.craft_exc_chance(p_level int, p_need int, p_exc numeric) returns numeric
language sql immutable as $$
  select case when coalesce(p_need, 0) > p_level then round(coalesce(p_exc, 0) / 2, 4)
              else least(0.60, 0.02 + 0.01 * (p_level - coalesce(p_need, 0)) + coalesce(p_exc, 0)) end
$$;
create or replace function public.craft_secs(p_kind text, p_tier int, p_level int, p_speed numeric) returns numeric
language sql immutable as $$
  select greatest(3, round((case when p_kind = 'material' then 4 + 2 * p_tier
                                 when p_kind in ('medicine', 'ammo') then 6 + 3 * p_tier
                                 else 12 + 8 * p_tier end)
                           / (1 + 0.01 * coalesce(p_level, 0) + coalesce(p_speed, 0)), 1))
$$;

-- The work itself, done at once (called when a job ends). Returns how many units came out.
create or replace function public.craft_untaxed(p_recipe text, p_times integer default 1) returns integer
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.recipes; n int := greatest(1, least(20, coalesce(p_times, 1))); k text; v int; have int;
  v_carry int; held int; pl int := 0; pf numeric := 0; pe numeric := 0; ps numeric := 0;
  ok int := 0; failed int := 0; junk int := 0; exc int := 0; saved int := 0; units int := 0; xp numeric := 0; xp1 numeric;
  inv_id bigint; inv public.inventory; base text; roll numeric;
begin
  select * into r from public.recipes where id = p_recipe;
  if r.id is null then raise exception 'No workshop has a pattern for that'; end if;
  c := public.craft_require(r.station);
  if r.prof is not null then
    pl := public.prof_level(c.id, r.prof);
    pf := public.craft_fail_chance(pl, r.prof_level, public.train_bonus(c.id, 'craft_safe', r.prof));
    pe := public.craft_exc_chance(pl, r.prof_level, public.train_bonus(c.id, 'craft_exc', r.prof));
    ps := least(0.5, public.train_bonus(c.id, 'craft_save', r.prof));
  end if;
  for k, v in select key, value::int from jsonb_each_text(r.inputs) loop
    select coalesce(sum(qty), 0) into have from public.character_resources where character_id = c.id and resource_id = k;
    if have < v * n then
      raise exception 'You need % × % (you have %)', v * n, (select name from public.resources where id = k), have;
    end if;
  end loop;
  if c.gold < r.gold::bigint * n then raise exception 'The workshop asks % gold for the work. You have %', r.gold * n, c.gold; end if;
  if r.out_kind = 'item' and r.kind <> 'ammo' and public.bag_used(c.id) + n > public.bag_capacity(c.id) then raise exception 'Your bag is full'; end if;
  if r.out_kind = 'consumable' then
    select b.carry into v_carry from public.belt_stats(c.id) b;
    select coalesce(sum(qty), 0) into held from public.character_consumables where character_id = c.id and consumable_id = r.out_id;
    if held + r.out_qty * n > v_carry and not exists (select 1 from public.admins a where a.user_id = c.user_id) then
      raise exception 'Your pouch holds % of those (you have %)', v_carry, held;
    end if;
  end if;
  for k, v in select key, value::int from jsonb_each_text(r.inputs) loop
    perform public.res_take(c.id, k, v * n);
  end loop;
  update public.characters set gold = gold - r.gold::bigint * n where id = c.id;

  xp1 := case when r.kind = 'material' then r.tier else 3 * r.tier end;
  if r.out_kind = 'item' then select rarity into base from public.item_templates where id = r.out_id; end if;
  for i in 1 .. n loop
    if random() < ps then saved := saved + 1; end if;
    roll := random();
    if roll < pf then
      failed := failed + 1;
      xp := xp + xp1 / 3.0;
      if r.out_kind = 'item' and r.kind <> 'ammo' and random() < 0.5 then
        inv_id := public.roll_item(c.id, r.out_id);
        update public.inventory set rarity = 'trash', quality = 'crude',
               quality_mult = round(0.6 * public.rarity_stat_mult('trash', base), 3), bonus = '{}'::jsonb, enchanted = false
         where id = inv_id;
        junk := junk + 1;
      end if;
      continue;
    end if;
    ok := ok + 1;
    xp := xp + xp1 * case when pf > 0 then 1.5 else 1 end;
    if r.out_kind = 'item' then
      if r.kind <> 'ammo' and random() < pe then
        exc := exc + 1;
        for t in 1 .. 5 loop
          inv_id := public.roll_item(c.id, r.out_id);
          select * into inv from public.inventory where id = inv_id;
          exit when public.rarity_rank(inv.rarity) > public.rarity_rank(base) or t = 5;
          delete from public.inventory where id = inv_id;
        end loop;
        if inv.quality in ('crude', 'normal', 'fine') then
          update public.inventory set quality = 'superior',
                 quality_mult = round(quality_mult / case inv.quality when 'crude' then 0.85 when 'normal' then 1 else 1.1 end * 1.2, 3)
           where id = inv_id;
        end if;
      else
        if r.kind = 'ammo' and random() < pe then exc := exc + 1; perform public.roll_item(c.id, r.out_id); end if;
        perform public.roll_item(c.id, r.out_id);
      end if;
      units := units + 1;
    else
      units := units + r.out_qty;
      if random() < pe then exc := exc + 1; units := units + r.out_qty; end if;
    end if;
  end loop;

  if r.out_kind = 'resource' and units > 0 then
    perform public.res_add(c.id, r.out_id, units);
  elsif r.out_kind = 'consumable' and units > 0 then
    insert into public.character_consumables (character_id, consumable_id, qty) values (c.id, r.out_id, units)
    on conflict (character_id, consumable_id) do update set qty = character_consumables.qty + units;
  end if;
  if saved > 0 then
    for k, v in select key, value::int from jsonb_each_text(r.inputs) loop
      perform public.res_add(c.id, k, v * saved);
    end loop;
  end if;
  perform public.prof_gain(c.id, r.prof, greatest(1, round(xp))::int);
  update public.characters set craft_last = jsonb_build_object('recipe', r.id, 'name', r.name, 'n', n, 'ok', ok, 'failed', failed,
           'junk', junk, 'exc', exc, 'saved', saved, 'units', units, 'at', now(), 'prof', r.prof)
   where id = c.id;
  perform public.write_log(c.id, case when ok > 0 then 'loot' else 'loss' end,
    format('%s: %s of %s came out%s%s%s%s.', r.name, ok, n,
      case when exc > 0 then format(', %s exceptional', exc) else '' end,
      case when failed > 0 then format(', %s failed', failed) else '' end,
      case when junk > 0 then format(' (%s left as junk)', junk) else '' end,
      case when saved > 0 then format(', materials kept for %s', saved) else '' end));
  return units;
end $$;

-- The old craft() did the work at once. It is now the inner step of a job.
do $$
begin
  if not exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname = 'craft_now') then
    alter function public.craft(text, integer) rename to craft_now;
  end if;
end $$;
revoke all on function public.craft_now(text, integer) from public, anon, authenticated;

create or replace function public.craft(p_recipe text, p_times integer default 1) returns integer
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.recipes; n int := greatest(1, least(20, coalesce(p_times, 1))); secs numeric;
begin
  select * into r from public.recipes where id = p_recipe;
  if r.id is null then raise exception 'No workshop has a pattern for that'; end if;
  c := public.craft_require(r.station);
  -- Dry run: everything the work would check is checked now, and undone.
  begin
    perform public.craft_now(p_recipe, n);
    raise exception using errcode = 'TVDRY', message = 'dry run';
  exception when sqlstate 'TVDRY' then null;
  end;
  secs := public.craft_secs(r.kind, r.tier, case when r.prof is null then 0 else public.prof_level(c.id, r.prof) end,
                            case when r.prof is null then 0 else public.train_bonus(c.id, 'craft_speed', r.prof) end);
  update public.characters set action = 'craft', action_zone = null, action_started_at = now(),
         action_ends_at = now() + make_interval(secs => secs * n),
         craft_job = jsonb_build_object('recipe', r.id, 'name', r.name, 'n', n, 'secs', secs, 'prof', r.prof, 'spot', c.city_spot),
         craft_last = null
   where id = c.id;
  return 0;
end $$;
revoke all on function public.craft(text, integer) from public, anon;
grant execute on function public.craft(text, integer) to authenticated;

-- Ends a job: all of it when the time is up, or the pieces already finished when stopped early.
create or replace function public.craft_finish(cid uuid, p_stop boolean default false) returns boolean
language plpgsql security definer set search_path = public as $$
declare c public.characters; j jsonb; n int; done int; made int;
begin
  select * into c from public.characters where id = cid for update;
  if c.action is distinct from 'craft' then return false; end if;
  j := coalesce(c.craft_job, '{}'::jsonb);
  n := coalesce((j ->> 'n')::int, 1);
  if now() >= c.action_ends_at then done := n;
  elsif p_stop then done := least(n, floor(extract(epoch from now() - c.action_started_at) / greatest(1, (j ->> 'secs')::numeric))::int);
  else return true;
  end if;
  update public.characters set action = null, action_zone = null, action_started_at = null, action_ends_at = null, craft_job = null
   where id = cid;
  if done > 0 and j ? 'recipe' then
    begin
      made := public.craft_now(j ->> 'recipe', done);
    exception when others then
      perform public.write_log(cid, 'loss', format('The work on %s came to nothing: %s.', j ->> 'name', sqlerrm));
      update public.characters set craft_last = jsonb_build_object('recipe', j ->> 'recipe', 'name', j ->> 'name', 'n', done, 'error', sqlerrm, 'at', now())
       where id = cid;
    end;
  elsif p_stop then
    perform public.write_log(cid, 'info', format('You put the work on %s down before the first piece was done. Nothing was spent.', j ->> 'name'));
  end if;
  return false;
end $$;
revoke all on function public.craft_finish(uuid, boolean) from public, anon, authenticated;

create or replace function public.craft_stop() returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.id is null then raise exception 'No hero'; end if;
  if c.action is distinct from 'craft' then raise exception 'You are not working at a bench'; end if;
  perform public.craft_finish(c.id, true);
end $$;
revoke all on function public.craft_stop() from public, anon;
grant execute on function public.craft_stop() to authenticated;

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn); n int;
begin
  if position(b in src) > 0 then return; end if;
  n := (length(src) - length(replace(src, a, ''))) / length(a);
  if n <> 1 then raise exception 'patch: % contains the anchor % times: %', fn, n, a; end if;
  execute replace(src, a, b);
end $$;
select pg_temp.patch('public.sync_core()'::regprocedure,
  '    elsif c.action = ''gather'' and now() >= c.action_ends_at then',
  '    elsif c.action = ''craft'' and now() >= c.action_ends_at then
      -- v0160 craft: the job at the bench is done
      perform public.craft_finish(c.id);
      exit;

    elsif c.action = ''gather'' and now() >= c.action_ends_at then');

do $$
declare f text;
begin
  foreach f in array array['craft_fail_chance(int, int, numeric)', 'craft_exc_chance(int, int, numeric)', 'craft_secs(text, int, int, numeric)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
end $$;
