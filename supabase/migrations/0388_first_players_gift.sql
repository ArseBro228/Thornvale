-- v0.45.2: the rarity Secret, and a mount for everybody who plays already.
-- Arsen, 2026-12-30: "give for all players free 1 exclusive mount with name: "Exclusive sorries for first players" and "secret"
-- rarity, that cannot be traded or selled", and on the day of the release: "release it with giving to players an exclusive mount
-- that must be in exclusive items panel in admins panel".
-- 1. `secret` stands above mythical. Only the Free Forge gives it: nothing drops it, no workshop can aim for it, no shop sells it
--    and the plain gift of the admin panel (admin_give_item) does not know it.
-- 2. The mount is a design of the Free Forge (0378) like any other: it stands in that list, a change reaches every copy, and it can
--    be given again or taken back. It is bound to its hero, which is what keeps a piece from being sold, traded, sent or dropped.
-- 3. One copy for every hero there is, those of the test lab left out. Who starts later does not get one.
-- Re-runnable: the gift is given once.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ------------------------------------------------------------------------------------------------
-- 1. The rarity
-- ------------------------------------------------------------------------------------------------
alter table public.item_templates drop constraint if exists item_templates_rarity_check;
alter table public.item_templates add constraint item_templates_rarity_check
  check (rarity in ('trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical', 'secret'));
alter table public.inventory drop constraint if exists inventory_rarity_check;
alter table public.inventory add constraint inventory_rarity_check
  check (rarity in ('trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical', 'secret'));

create or replace function public.rarity_rank(r text) returns int language sql immutable as $$
  select case r when 'trash' then 0 when 'common' then 1 when 'uncommon' then 2 when 'rare' then 3
                when 'epic' then 4 when 'legendary' then 5 when 'mythical' then 6 when 'secret' then 7 else 1 end
$$;
-- Nothing grows into it: a mythical piece stays mythical, a secret one stays secret.
create or replace function public.rarity_next(r text) returns text language sql immutable as $$
  select case r when 'trash' then 'common' when 'common' then 'uncommon' when 'uncommon' then 'rare'
                when 'rare' then 'epic' when 'epic' then 'legendary' when 'secret' then 'secret' else 'mythical' end
$$;
create or replace function public.rarity_price_mult(r text) returns numeric language sql immutable as $$
  select case r when 'trash' then 0.5 when 'common' then 1 when 'uncommon' then 1.6 when 'rare' then 2.5
                when 'epic' then 4 when 'legendary' then 6.5 when 'mythical' then 10 when 'secret' then 15 else 1 end::numeric
$$;
-- What the forge rolls for it by itself: one line more than on a mythical piece, and stronger ones.
create or replace function public.work_lines(p_rarity text) returns int language sql immutable as $$
  select case p_rarity when 'uncommon' then 1 when 'rare' then 2 when 'epic' then 2 when 'legendary' then 3 when 'mythical' then 4 when 'secret' then 5 else 0 end
$$;
create or replace function public.work_line_mult(p_rarity text) returns numeric language sql immutable as $$
  select case p_rarity when 'epic' then 1.25 when 'legendary' then 1.4 when 'mythical' then 1.6 when 'secret' then 1.8 else 1 end
$$;
select pg_temp.patch('public.forge_roll_lines(public.item_templates, text, integer)', $a$when 'legendary' then 3 else 4 end;$a$, $b$when 'legendary' then 3 when 'secret' then 5 else 4 end;$b$);
select pg_temp.patch('public.forge_roll_lines(public.item_templates, text, integer)', $a$when 'mythical' then 1.5 else 1 end;$a$, $b$when 'mythical' then 1.5 when 'secret' then 1.75 else 1 end;$b$);

-- The forge takes it, the lists put it on top, and essence is drawn out of it as out of anything rarer than mythical.
select pg_temp.patch('public.admin_forge_save(jsonb, bigint)', $a$'epic','legendary','mythical')$a$, $b$'epic','legendary','mythical','secret')$b$);
select pg_temp.patch('public.admin_forge_defaults(text, text, integer, text, integer, text)', $a$'epic','legendary','mythical')$a$, $b$'epic','legendary','mythical','secret')$b$);
select pg_temp.patch('public.auction_browse(text, text, text, integer, jsonb)', $a$'epic','legendary','mythical']$a$, $b$'epic','legendary','mythical','secret']$b$);
select pg_temp.patch('public.disenchant(bigint)', $a$'epic', 'legendary', 'mythical']$a$, $b$'epic', 'legendary', 'mythical', 'secret']$b$);
select pg_temp.patch('public.enchant_info()', $a$'epic', 'legendary', 'mythical']$a$, $b$'epic', 'legendary', 'mythical', 'secret']$b$);

-- ------------------------------------------------------------------------------------------------
-- 2. The mount, and one for everybody (tests/db/first_players.test.mjs runs this block again with heroes around)
-- ------------------------------------------------------------------------------------------------
do $gift$
declare
  nm constant text := 'Exclusive sorries for first players'; who constant text := 'v0.45.2';
  base public.item_templates; t public.item_templates; d bigint; n int; was text;
begin
  if exists (select 1 from public.forge_designs x join public.item_templates i on i.id = x.template_id where i.name = nm) then return; end if;
  select * into strict base from public.item_templates where id = 'thornbred';
  d := nextval(pg_get_serial_sequence('public.forge_designs', 'id'));
  -- Faster than a Fen Courser (+250%, 60,000 gold, level 20) and slower than a Thornbred Charger (+400%, 250,000 gold, level 30), and
  -- so are its bags. It is worn from level 25 on, between the two, and the best horse of the stables is still worth its price.
  t := jsonb_populate_record(base, jsonb_build_object('id', 'forge~' || d, 'base_id', base.id, 'shape', null, 'made_value', 0, 'mods', '{}'::jsonb,
    'name', nm, 'flavor', 'For those who were here first and stayed through every bump in the road. Thank you, and sorry.', 'rarity', 'secret', 'min_level', 25, 'value', 0,
    'mount_speed', 3.0, 'capacity', 27, 'res_capacity', 2700,
    'forge', jsonb_build_object('bound', true, 'typed', jsonb_build_array('mount_speed', 'capacity', 'res_capacity', 'value'), 'rolled', '[]'::jsonb)));
  insert into public.item_templates select (t).*;
  insert into public.forge_designs (id, template_id, base_id, created_by) values (d, t.id, base.id, who);

  was := coalesce(current_setting('tv.restore', true), '');
  perform set_config('tv.restore', 'on', true);   -- exactly what was designed, as in admin_forge_give
  insert into public.inventory (character_id, item_id, rarity, bonus, locked)
  select c.id, t.id, t.rarity, '{}', true from public.characters c
   where not exists (select 1 from public.lab_bots b where b.character_id = c.id) order by c.id;
  get diagnostics n = row_count;
  perform set_config('tv.restore', was, true);
  insert into public.forge_gifts (design_id, character_id, hero_name, qty, given_by)
  select d, c.id, c.name, 1, who from public.characters c join public.inventory i on i.character_id = c.id and i.item_id = t.id order by c.id;
  perform public.write_log(g.character_id, 'loot', format('The keepers of Thornvale gave you %s.', nm)) from public.forge_gifts g where g.design_id = d order by g.id;
  if n > 0 then perform public.admin_note_world(who, format('everyone (%s)', n), 'forge_give', format('1 × %s', nm)); end if;
end $gift$;

-- ---- Ukrainian (written by npm run l10n -- 0388) ----
drop function if exists pg_temp.names(text, text);
create function pg_temp.names(p_lang text, t text) returns text language plpgsql as $$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(t, '\{\{([^}]+)\}\}', 'g') x loop
    t := replace(t, '{{' || m || '}}', coalesce((select tr.text from public.translations tr
           where tr.lang = p_lang and tr.section = 'content' and tr.key = m and tr.text <> ''), m));
  end loop;
  return t;
end $$;
-- Twenty texts and more by one hand within a second came with a file (Localization tab): they are corrected like those of a migration.
drop table if exists pg_temp.came_in_bulk;
create temp table came_in_bulk as
  select lang, updated_by as who, date_trunc('second', updated_at) as at from public.translations where updated_by is null or updated_by not like '%migration'
   group by 1, 2, 3 having count(*) >= 20;

-- Interface, patch notes and journal lines (3)
with t(k, uk, src) as (values
  ('Secret', 'Секретний', 'Secret'),
  ('stands above them all. Such a piece is never found, made or sold: the keepers of Thornvale give it, and most stay with their hero for good.', 'стоїть над усіма. Такої речі не знайти, не зробити й не купити: її дарують Хранителі Торнвейлу, і здебільшого вона назавжди лишається зі своїм героєм.', 'stands above them all. Such a piece is never found, made or sold: the keepers of Thornvale give it, and most stay with their hero for good.'),
  ('A gift for everybody who plays already: the mount “Exclusive sorries for first players” is in your bag. It is the first piece of a new rarity, Secret. You can ride it from level 25 on: you travel 300% faster and have 27 more bag slots and 2,700 more resource capacity. It stays with your hero and cannot be sold or traded.', 'Подарунок усім, хто вже грає: у твоїй сумці чекає скакун «Ексклюзивні вибачення для перших гравців». Це перша річ нової рідкості «Секретний». Їздити на ньому можна з 25 рівня: ти подорожуєш на 300% швидше, маєш на 27 слотів сумки й на 2700 місткості ресурсів більше. Він лишається з твоїм героєм, його не можна продати чи обміняти.', 'A gift for everybody who plays already: the mount “Exclusive sorries for first players” is in your bag. It is the first piece of a new rarity, Secret. You can ride it from level 25 on: you travel 300% faster and have 27 more bag slots and 2,700 more resource capacity. It stays with your hero and cannot be sold or traded.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0388 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (2)
with t(k, uk, src) as (values
  ('Exclusive sorries for first players', 'Ексклюзивні вибачення для перших гравців', 'Exclusive sorries for first players'),
  ('For those who were here first and stayed through every bump in the road. Thank you, and sorry.', 'Для тих, хто був тут першим і не зійшов з дороги на жодній вибоїні. Дякуємо і перепрошуємо.', 'For those who were here first and stayed through every bump in the road. Thank you, and sorry.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, pg_temp.names(l.code, t.uk), t.src, '0388 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.text is distinct from excluded.text      -- or whose wording was corrected here; what an admin typed stays
           and (translations.updated_by like '%migration' or exists (select 1 from came_in_bulk b
                 where b.lang = translations.lang and b.at = date_trunc('second', translations.updated_at) and b.who is not distinct from translations.updated_by)))
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

drop table if exists pg_temp.came_in_bulk;
notify pgrst, 'reload schema';
