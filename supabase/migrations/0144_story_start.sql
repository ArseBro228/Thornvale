-- v0.20.7: the story start on Hearthmoor Isle (world overhaul, stage 8, part 1). Re-runnable.
--
-- * Eleven story quests from Captain Brannoc, Old Mag and Sister Wren take a new hero from the wreck of the Gull to
--   level 6, one mechanic at a time: fighting, gear, the Junk Dealer and shops, hunting a land, gathering, crafting,
--   a class, the envoys' errands (a duel, a letter, an upgrade or a companion) and at last the choice of a banner.
-- * New quest kind 'do': target is something the hero does (equip, sell, buy, gather, craft, mail, duel, upgrade,
--   companion, envoy) or a state the hero reaches (level = need, class, side).
-- * A side can only be chosen from level 6. A hero who chooses on the isle sails at once to the docks of that side's
--   capital (or Ashcross). Ships do not take heroes with a side back to the isle.
-- * Dying on Hearthmoor Isle costs no gold. There was already no PvP on the isle.
-- * Heroes who already have a side never see the story quests.

alter table public.quests drop constraint if exists quests_kind_check;
alter table public.quests add constraint quests_kind_check check (kind in ('kill', 'zone', 'land', 'do'));

insert into public.quests (id, npc, title, intro, min_level, max_level, requires, kind, target, need, target_level,
                           reward_gold, reward_xp, reward_item, reward_consumable, reward_qty, repeatable, sort, reward_class) values
 ('story_wreck', 'captain', 'The wreck of the Gull',
  'You wake on wet sand with salt in your mouth. The Gull, a refugee ship from the mainland, broke apart in a thorn storm last night, and you are the only one the sea gave back. A scarred man in a Watch cloak hauls you up. "Captain Brannoc, Hearthmoor Watch. Rats are already at the wreck. Show me you can hold a blade, and I will show you a fire." Walk to the hunting ground on the map and win your first fights: attack, guard when it hurts, and take what they drop.',
  1, null, null, 'kill', 'thornrat', 2, 1, 15, 60, null, null, 0, false, -111, null),
 ('story_clothes', 'captain', 'Dry clothes',
  '"You cannot face the Thorn in a wet shirt." Some of the cargo washed up with you. Open your bag, put on something from the wreck, and keep your bandages on your belt: the belt is what you reach for in a fight.',
  1, null, 'story_wreck', 'do', 'equip', 1, 1, 15, 60, null, null, 0, false, -110, null),
 ('story_market', 'captain', 'The Watch takes you in',
  '"Hearthmoor feeds whoever stands a watch." The captain sends you into town. The Junk Dealer buys anything, even salt-soaked trinkets, and the market sells what keeps you alive. Sell something to the Junk Dealer, then buy something you need.',
  1, null, 'story_clothes', 'do', 'sell', 1, 1, 20, 80, null, null, 0, false, -109, null),
 ('story_shop', 'captain', 'Coin for the road',
  'With a little coin in your pocket, the market of Hearthmoor is open to you: medicine at the Apothecary, arms at the stalls. Buy anything at a shop.',
  1, null, 'story_market', 'do', 'buy', 1, 1, 20, 80, null, null, 0, false, -108, null),
 ('story_mill', 'captain', 'Thorns at Millbrook',
  'Thornlings have crept up the stream to the old mill at Millbrook. "Clear them out. Take the job from my book, follow the marks on the map, and if your arm gets tired, let Auto-Battle swing for you." Win fights anywhere in Millbrook.',
  2, null, 'story_shop', 'land', 'millbrook', 5, 1, 40, 160, null, null, 0, false, -107, null),
 ('story_teller', 'wren', 'The Teller of Crowns',
  'Sister Wren keeps the Watch''s old books. "You came from the mainland and you do not know why it burns? Sit." She tells it: Vael, the empire built around the Heartstone; the Thornfall, when the stone cracked and the thorns came; the Sundering, when six great houses fled outward and each crowned itself; and the Accord of Ashes, which gave the crater to no one and built Ashcross on its rim. "Now the Briar King is waking, and the crowns are still fighting over the corpse." Grow strong enough to matter: reach level 3.',
  2, null, 'story_mill', 'do', 'level', 3, 1, 30, 120, null, null, 0, false, -106, null),
 ('story_gather', 'mag', 'Gather and mend',
  'Old Mag hands you a basket. "Bandages do not grow on trees. Well, the herbs for them do." Pick herbs, cut wood or mine ore at a gathering place.',
  3, null, 'story_teller', 'do', 'gather', 3, 1, 40, 200, null, null, 0, false, -105, null),
 ('story_craft', 'mag', 'Hands that make',
  '"Now make something with it." Every workshop and bench in town takes what you gather. Start any craft at a bench or a workshop.',
  3, null, 'story_gather', 'do', 'craft', 1, 1, 40, 200, null, null, 0, false, -104, null),
 ('story_calling', 'captain', 'Choose your calling',
  '"The Watch needs more than another sword arm." In the class hall, eight trainers each take one kind of hero. Reach level 5, take a trainer''s initiation and become one of them.',
  4, null, 'story_craft', 'do', 'class', 1, 1, 60, 300, null, null, 0, false, -103, null),
 ('story_envoys', 'captain', 'The envoys arrive',
  'Five ships dock in one morning: Kaldmark longships, a Sunreach galley, a Varnholt ore barge, a living Covenant boat and a black Ashcross cutter. The Hearth Moot, the first meeting of all the powers in forty years, is called to forge a truce against the Thorn. Each envoy wants to see what you are made of: fight a friendly duel, send a letter or a parcel by mail, upgrade a weapon at the Smith, or hire a companion at the tavern. Do any two.',
  5, null, 'story_calling', 'do', 'envoy', 2, 1, 80, 500, null, null, 0, false, -102, null),
 ('story_moot', 'captain', 'Ashes of the truce',
  'The Moot opens in the Watch hall, and the thorns open with it: briars burst through the floor and a Briarsworn assassin strikes at the envoys. On the body lie tokens that each envoy reads as proof against a rival. The truce dies before it is signed, and the wars resume. "The Watch cannot keep you," Brannoc says. "Grow strong, and choose who you sail with." Reach level 6.',
  5, null, 'story_envoys', 'do', 'level', 6, 1, 100, 600, null, null, 0, false, -101, null),
 ('story_banner', 'captain', 'Choose a banner',
  'Every envoy''s ship leaves on the evening tide, and there is a berth on each. Choose the side you will serve: one of the six crowns, or the free city of Ashcross. You sail at once and land at the docks of its capital. The ships do not come back for you.',
  6, null, 'story_moot', 'do', 'side', 1, 1, 150, 800, null, null, 0, false, -100, null)
on conflict (id) do update set target_level = excluded.target_level, npc = excluded.npc, title = excluded.title, intro = excluded.intro, min_level = excluded.min_level,
  requires = excluded.requires, kind = excluded.kind, target = excluded.target, need = excluded.need,
  reward_gold = excluded.reward_gold, reward_xp = excluded.reward_xp, sort = excluded.sort;

-- 'do' quests: something the hero did.
create or replace function public.quest_do(cid uuid, act text, n int default 1) returns void
language sql security definer set search_path = public as $$
  update public.character_quests cq
     set progress = least(q.need, cq.progress + n), status = case when cq.progress + n >= q.need then 'ready' else 'active' end
    from public.quests q
   where q.id = cq.quest_id and cq.character_id = cid and cq.status = 'active' and q.kind = 'do' and q.target = act
$$;

-- 'do' quests: a state the hero reached (level, class, side).
create or replace function public.quest_state_check(cid uuid) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters;
begin
  select * into c from public.characters where id = cid;
  if c.id is null then return; end if;
  update public.character_quests cq
     set progress = case when q.target = 'level' then least(q.need, c.level) else q.need end,
         status = case when q.target = 'level' and c.level < q.need then 'active' else 'ready' end
    from public.quests q
   where q.id = cq.quest_id and cq.character_id = cid and cq.status = 'active' and q.kind = 'do'
     and ((q.target = 'level') or (q.target = 'class' and c.class is not null) or (q.target = 'side' and c.side is not null));
end $$;

-- Wrap a player RPC once: <fn> becomes <fn>_v0206 and a new <fn> calls it, then counts the deed.
do $$
declare r record; full_args text;
begin
  for r in select * from (values
      ('equip_item', 'p_inventory_id bigint, p_slot text', 'void', 'p_inventory_id, p_slot', 'equip'),
      ('buy_item', 'p_item text, p_count integer', 'integer', 'p_item, p_count', 'buy'),
      ('buy_consumable', 'p_id text, p_qty integer', 'void', 'p_id, p_qty', 'buy'),
      ('sell_item', 'p_inventory_id bigint', 'integer', 'p_inventory_id', 'sell'),
      ('sell_items', 'p_ids bigint[]', 'json', 'p_ids', 'sell'),
      ('junk_sell_bulk', 'p_items bigint[], p_res jsonb, p_cons jsonb', 'json', 'p_items, p_res, p_cons', 'sell'),
      ('mail_send', 'p_to text, p_subject text, p_body text, p_post text, p_items bigint[], p_res jsonb, p_gold integer', 'json',
                    'p_to, p_subject, p_body, p_post, p_items, p_res, p_gold', 'mail'),
      ('upgrade_item', 'p_inventory_id bigint', 'integer', 'p_inventory_id', 'upgrade'),
      ('tavern_hire', 'p_merc text', 'text', 'p_merc', 'companion'),
      ('craft_start', 'p_recipe text, p_times integer, p_aim text', 'integer', 'p_recipe, p_times, p_aim', 'craft'),
      ('accept_quest', 'p_id text', 'void', 'p_id', null),
      ('claim_quest', 'p_id text', 'void', 'p_id', null)
    ) v(fn, args, ret, pass, act)
  loop
    if not exists (select 1 from pg_proc where proname = r.fn || '_v0206' and pronamespace = 'public'::regnamespace) then
      execute format('alter function public.%I(%s) rename to %I', r.fn, r.args, r.fn || '_v0206');
    end if;
    select pg_get_function_arguments(p.oid) into full_args from pg_proc p
     where p.proname = r.fn || '_v0206' and p.pronamespace = 'public'::regnamespace;
    execute format($f$
      create or replace function public.%1$I(%2$s) returns %3$s
      language plpgsql security definer set search_path = public as $b$
      declare cid uuid := (select id from public.my_character()); %4$s
      begin
        %5$s public.%6$I(%7$s);
        %8$s
        perform public.quest_state_check(cid);
        %9$s
      end $b$;$f$,
      r.fn, full_args, r.ret,
      case when r.ret = 'void' then '' else 'res ' || r.ret || ';' end,
      case when r.ret = 'void' then 'perform' else 'res :=' end,
      r.fn || '_v0206', r.pass,
      case when r.act is null then ''
           when r.act in ('mail', 'upgrade', 'companion') then format('perform public.quest_do(cid, %L); perform public.quest_do(cid, ''envoy'');', r.act)
           else format('perform public.quest_do(cid, %L);', r.act) end,
      case when r.ret = 'void' then '' else 'return res;' end);
    execute format('revoke execute on function public.%I(%s) from public, anon', r.fn, r.args);
    execute format('grant execute on function public.%I(%s) to authenticated', r.fn, r.args);
    execute format('revoke execute on function public.%I(%s) from public, anon, authenticated', r.fn || '_v0206', r.args);
  end loop;
end $$;

-- Story quests are for heroes who have not chosen a side yet.
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

select pg_temp.patch('public.accept_quest_core(text)'::regprocedure,
  $a$  if c.level < q.min_level then raise exception$a$,
  $b$  if q.id like 'story\_%' and c.side is not null then   /* v0207 story */
    raise exception 'The story of Hearthmoor Isle is behind you' using detail = public.err_ev('e_story_done', '[]'::jsonb);
  end if;
  if c.level < q.min_level then raise exception$b$);
select pg_temp.patch('public.get_city_state_core()'::regprocedure,
  $a$         or (q.min_level <= c.level + 2 and (q.max_level$a$,
  $b$         or (q.min_level <= c.level + 2 and not (q.id like 'story\_%' and c.side is not null) and (q.max_level$b$);

-- Gathering finished, level gained, a duel fought.
do $$ begin
  if not exists (select 1 from pg_proc where proname = 'gather_finish_v0206') then
    alter function public.gather_finish(uuid) rename to gather_finish_v0206;
  end if;
  if not exists (select 1 from pg_proc where proname = 'give_xp_v0206') then
    alter function public.give_xp(uuid, integer) rename to give_xp_v0206;
  end if;
end $$;
create or replace function public.gather_finish(cid uuid) returns boolean
language plpgsql security definer set search_path = public as $$
declare ok boolean := public.gather_finish_v0206(cid);
begin
  if ok then perform public.quest_do(cid, 'gather'); end if;
  return ok;
end $$;
create or replace function public.give_xp(cid uuid, amount integer) returns integer
language plpgsql security definer set search_path = public as $$
declare lv0 int := (select level from public.characters where id = cid); r int;
begin
  r := public.give_xp_v0206(cid, amount);
  if (select level from public.characters where id = cid) > lv0 then perform public.quest_state_check(cid); end if;
  return r;
end $$;
select pg_temp.patch('public.pvp_finish(public.pvp_fights,text)'::regprocedure,
  $a$  p := public.pvp_finish_v0204(p, win);$a$,
  $b$  p := public.pvp_finish_v0204(p, win);
  if p.siege_id is null then   /* v0207 story */
    perform public.quest_do(u, 'duel'), public.quest_do(u, 'envoy') from unnest(p.side_a || p.side_b) u;
  end if;$b$);

-- No gold lost to a death on the isle.
select pg_temp.patch('public.battle_conclude(public.battles)'::regprocedure,
  $a$when public.side_fx(c.id, 'no_death_gold') > 0 then 0$a$,
  $b$when public.side_fx(c.id, 'no_death_gold') > 0 or public.on_isle((select region from public.zones where id = c.location)) then 0$b$);

-- A side from level 6; choosing on the isle sails you to that side's capital.
select pg_temp.patch('public.choose_side(text)'::regprocedure,
  $a$  perform public.side_set(c, s.id);$a$,
  $b$  if c.level < 6 then   /* v0207 story */
    raise exception 'Finish the story on Hearthmoor Isle first: a banner is chosen at level 6' using detail = public.err_ev('e_side_story_first', '[]'::jsonb);
  end if;
  perform public.side_set(c, s.id);
  perform public.quest_state_check(c.id);
  if public.on_isle((select region from public.zones where id = c.location)) and c.action is null then
    update public.characters set location = z.id, city_spot = null, walk_to = null, walk_route = '{}',
           discovered = array(select distinct unnest(discovered || array[z.id]))
      from public.zones z where z.name = s.capital and z.city and characters.id = c.id;
    perform public.write_log(c.id, 'info', format('Your ship leaves Hearthmoor on the evening tide and lands you at the docks of %s.', s.capital));
  end if;$b$);

-- Ships do not take heroes with a side back to the isle.
do $$ begin
  if not exists (select 1 from pg_proc where proname = 'journey_v0206') then
    alter function public.journey(text) rename to journey_v0206;
  end if;
end $$;
create or replace function public.journey(p_region text) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare c public.characters := public.my_character();
begin
  if c.side is not null and public.on_isle(p_region) and not public.on_isle((select region from public.zones where id = c.location)) then
    raise exception 'No ship takes you back to Hearthmoor Isle' using detail = public.err_ev('e_no_ship_back', '[]'::jsonb);
  end if;
  return public.journey_v0206(p_region);
end $$;

revoke execute on function public.quest_do(uuid, text, integer), public.quest_state_check(uuid), public.gather_finish(uuid),
  public.gather_finish_v0206(uuid), public.give_xp(uuid, integer), public.give_xp_v0206(uuid, integer), public.journey_v0206(text)
  from public, anon, authenticated;
revoke execute on function public.journey(text) from public, anon;
grant execute on function public.journey(text) to authenticated;
