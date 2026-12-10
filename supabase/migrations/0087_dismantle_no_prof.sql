-- v0.13.3: dismantling no longer raises crafting proficiencies (Arsen, 2026-12-10).
-- Taking gear apart (by hand or by an auto-dismantle rule) gave a little proficiency XP for the
-- matching craft, so professions rose without crafting anything. Now it only gives the materials.
-- Proficiency already earned is kept (it was never recorded where it came from). Safe to run again.

create or replace function public.dismantle_core(cid uuid, p_inv bigint, p_quiet boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
declare i public.inventory; t public.item_templates; y jsonb; k text; v int;
begin
  select * into i from public.inventory where id = p_inv and character_id = cid;
  if i.id is null then raise exception 'That item is not in your bag'; end if;
  select * into t from public.item_templates where id = i.item_id;
  if i.equipped or i.equip_slot is not null then raise exception 'Take off % first', t.name; end if;
  if i.locked then raise exception '% is locked', t.name; end if;
  y := public.dismantle_yield(i, t);
  if y = '{}'::jsonb then raise exception '% cannot be dismantled', t.name; end if;
  if public.res_used(cid) + (select sum(value::int) from jsonb_each_text(y)) > public.res_cap() then
    raise exception 'Your Resource Bag is full';
  end if;
  for k, v in select key, value::int from jsonb_each_text(y) loop
    perform public.res_add(cid, k, v);
  end loop;
  delete from public.inventory where id = i.id;
  if not p_quiet then
    perform public.write_log(cid, 'info', format('You take %s apart: %s.', public.inv_name(i, t), public.res_text(y)));
  end if;
  return y;
end $$;
revoke execute on function public.dismantle_core(uuid, bigint, boolean) from public, anon, authenticated;
