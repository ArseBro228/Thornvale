-- v0.18.1: auto-dismantle redesign. The settings sheet lists every item in the bag with what the
-- rules would do to it ("dismantled by Low level" / "kept: enchanted"), live as the player edits.
-- auto_salvage_explain(cfg) = auto_salvage_check() for each item in the bag (not worn), with the
-- given settings, or the saved ones when cfg is null. Read-only. Safe to run again.

create or replace function public.auto_salvage_explain(p_cfg jsonb default null) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', i.id) || public.auto_salvage_check(c.id, i, p_cfg) order by i.id), '[]')
    from public.my_character() c join public.inventory i on i.character_id = c.id
   where not i.equipped and i.equip_slot is null
$$;

revoke execute on function public.auto_salvage_explain(jsonb) from public, anon;
grant execute on function public.auto_salvage_explain(jsonb) to authenticated;
