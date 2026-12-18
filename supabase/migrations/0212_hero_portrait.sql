-- v0.29.5: hero portraits. A hero picks a look (m / f); the client shows the painting
-- hero-<race>-<class>-<look>. Re-runnable.
alter table public.characters add column if not exists portrait text;
alter table public.characters drop constraint if exists characters_portrait_chk;
alter table public.characters add constraint characters_portrait_chk check (portrait is null or portrait in ('m', 'f'));
comment on column public.characters.portrait is 'v0.29.5: the look of the hero portrait (m / f), null until picked.';

create or replace function public.set_portrait(p_look text) returns text
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  c := public.my_character();
  if c.id is null then raise exception 'No hero' using detail = public.err_ev('e_no_hero', '[]'::jsonb); end if;
  if p_look is null or p_look not in ('m', 'f') then
    raise exception 'Unknown portrait' using detail = public.err_ev('e_portrait_unknown', '[]'::jsonb);
  end if;
  update public.characters set portrait = p_look where id = c.id;
  return p_look;
end $$;

revoke all on function public.set_portrait(text) from public, anon;
grant execute on function public.set_portrait(text) to authenticated;
