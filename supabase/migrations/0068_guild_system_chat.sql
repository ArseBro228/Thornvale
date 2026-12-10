-- v0.10.3: Guild System Messages (Arsen's update 6, point 8). Safe to run again.
-- Guild news (joins, ranks, sieges, settlements, raids, treasury...) already went into guild_chat
-- with kind 'system'; the client now shows it in its own channel. Here each stream keeps its own
-- last 300 lines, so a busy war no longer pushes the members' talk out of the history.

create or replace function public.guild_note(p_guild uuid, p_msg text) returns void
language sql security definer set search_path = public as $$
  insert into public.guild_chat (guild_id, author, kind, body) values (p_guild, 'Guild', 'system', left(p_msg, 280));
  delete from public.guild_chat where guild_id = p_guild and kind = 'system'
     and id < (select max(id) - 300 from public.guild_chat where guild_id = p_guild and kind = 'system');
$$;

create or replace function public.guild_say(p_body text) returns void
language plpgsql security definer set search_path = public as $$
declare m public.guild_members := public.guild_require('member'); c public.characters; b text := btrim(coalesce(p_body, ''));
begin
  select * into c from public.characters where id = m.character_id;
  if b = '' then return; end if;
  if c.last_chat_at is not null and now() - c.last_chat_at < interval '2 seconds' then
    raise exception 'Slow down a little';
  end if;
  update public.characters set last_chat_at = now() where id = c.id;
  insert into public.guild_chat (guild_id, character_id, author, body) values (m.guild_id, c.id, c.name, left(b, 280));
  delete from public.guild_chat where guild_id = m.guild_id and kind is distinct from 'system'
     and id < (select max(id) - 300 from public.guild_chat where guild_id = m.guild_id and kind is distinct from 'system');
end $$;

create index if not exists guild_chat_guild_kind on public.guild_chat (guild_id, kind, id desc);
