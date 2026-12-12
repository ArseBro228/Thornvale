-- v0.17.7: fight answers carry only the new log lines.
--
-- Until now every fight action answered with the whole battle, log included, and the party poll sent
-- the party fight's whole log (twice: once for the fight, once for your own battle row) every
-- second or two. A long boss fight resent the same lines hundreds of times.
--
-- Now the client says how many lines it already has (p_since) and for which fight (p_battle /
-- p_fight). If that fight is still the one the answer is about, the answer's `log` holds only the
-- lines after p_since and `log_from` = p_since; the client glues them onto what it has. Without the
-- new arguments (older clients) answers are exactly as before.

-- A battle-shaped JSON object with its log cut to the lines after p_since. Unchanged when p_since is
-- missing or does not fit (then the caller gets the full log, which is always safe).
create or replace function public.log_tail(j jsonb, p_since int) returns jsonb
language sql immutable as $$
  select case
    when j is null or p_since is null or p_since < 0
         or jsonb_typeof(j -> 'log') is distinct from 'array'
         or p_since > jsonb_array_length(j -> 'log') then j
    else j || jsonb_build_object(
      'log', coalesce((select jsonb_agg(e order by o) from jsonb_array_elements(j -> 'log') with ordinality x(e, o)
                        where o > p_since), '[]'::jsonb),
      'log_from', p_since)
  end
$$;

do $$
begin
  if not exists (select 1 from pg_proc where proname = 'fight_action_v0177' and pronamespace = 'public'::regnamespace) then
    alter function public.fight_action(text) rename to fight_action_v0177;
  end if;
  if not exists (select 1 from pg_proc where proname = 'party_state_v0177' and pronamespace = 'public'::regnamespace) then
    alter function public.party_state() rename to party_state_v0177;
  end if;
end $$;

-- One action in your fight. p_since/p_battle: the log lines the client already has for that battle.
-- Party fights always answer in full: their live log comes from party_state.
create or replace function public.fight_action(p_action text, p_since int default null, p_battle bigint default null)
returns json
language plpgsql security definer set search_path = public as $$
declare j jsonb;
begin
  j := public.fight_action_v0177(p_action)::jsonb;
  if p_battle is not null and (j ->> 'id')::bigint = p_battle and j ->> 'group_id' is null then
    j := public.log_tail(j, p_since);
  end if;
  return j::json;
end $$;

-- The party screen. p_fight/p_since: the party fight the client shows and how many of its log lines
-- it has. While that fight runs, your own battle row (`fight.mine`) comes without its log
-- (`log_omitted`): the fight window shows the shared log. Once it ends, `mine` keeps its full log,
-- or says `log_shared` when it is the same as the fight's.
create or replace function public.party_state(p_fight bigint default null, p_since int default null)
returns json
language plpgsql security definer set search_path = public as $$
declare j jsonb; f jsonb; full_log jsonb;
begin
  j := public.party_state_v0177()::jsonb;
  if j is null or p_fight is null or jsonb_typeof(j -> 'fight') is distinct from 'object'
     or (j -> 'fight' ->> 'id')::bigint is distinct from p_fight then
    return j::json;
  end if;
  f := j -> 'fight';
  full_log := f -> 'log';
  f := public.log_tail(f, p_since);
  if jsonb_typeof(f -> 'mine') = 'object' then
    if f ->> 'status' = 'active' then
      f := jsonb_set(f, '{mine}', (f -> 'mine') - 'log' || jsonb_build_object('log_omitted', true));
    elsif f -> 'mine' -> 'log' = full_log then
      f := jsonb_set(f, '{mine}', (f -> 'mine') - 'log' || jsonb_build_object('log_shared', true));
    end if;
  end if;
  return (j || jsonb_build_object('fight', f))::json;
end $$;

revoke all on function public.log_tail(jsonb, int) from public, anon;
revoke all on function public.fight_action_v0177(text) from public, anon, authenticated;
revoke all on function public.party_state_v0177() from public, anon, authenticated;
revoke all on function public.fight_action(text, int, bigint) from public, anon;
revoke all on function public.party_state(bigint, int) from public, anon;
grant execute on function public.fight_action(text, int, bigint) to authenticated, service_role;
grant execute on function public.party_state(bigint, int) to authenticated, service_role;
grant execute on function public.log_tail(jsonb, int) to authenticated, service_role;

notify pgrst, 'reload schema';
