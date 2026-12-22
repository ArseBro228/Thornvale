-- v0.34.8 "Living magic": enchanting, runes, Sigils and curses learn the moments of a fight (0255 combos, 0256 answers,
-- 0257 "condition:effect" keys).
--   living lines    14 enchantments that work at their moment. Ordinary enchantments whose key has two halves (night:dmg).
--   grand           9 grand enchantments. One on an item, beside its lines, kept in inventory.bonus as "grand:<id>": n
--                   (n - 1 = what it has been fed with, for the one that grows). One of a kind works at a time.
--   runes           the last 8 of the 24. Every rune has a letter and a meaning.
--   rune words      three runes in the right order spell an old name. The item carries "word:<id>": lowest rank.
--                   Half of them are secrets: their runes stay in rune_word_secrets and never go to the client.
--   Sigils          8 more. They are bound from two runes at the Enhancement Center, not found on the Thornweb.
--   bargains        6 curses that give something for what they take.
-- gear_magic() adds up what grand enchantments and rune words give; perk_bonus_map() takes it in like everything else.
-- New keys: fifth:dmg, first:taken, save:once, broke:cds, ans:shield. Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 1. Living lines
-- ---------------------------------------------------------------------------------------------------------------
/* Where a thing belongs: one grand enchantment and one kind of rune word for each. */
create or replace function public.magic_kind(p_slot text) returns text
language plpgsql immutable as $$
begin
  return case when p_slot = 'weapon' then 'weapon'
              when p_slot in ('shield', 'chest', 'head', 'legs', 'feet', 'hands', 'shoulders') then 'armor'
              when p_slot in ('ring', 'necklace', 'artifact', 'belt') then 'jewelry' end;
end $$;

create or replace function public.ench_living(p_slot text) returns text[]
language plpgsql immutable as $$
begin
  return case public.magic_kind(p_slot)
    when 'weapon' then array['combo:dmg', 'hi:dmg', 'lo:dmg', 'broke:dmg', 'night:dmg']
    when 'armor' then array['day:taken', 'hurt:taken', 'full:taken', 'start:shield']
    when 'jewelry' then array['ans:pow', 'combo:mana', 'kill:heal', 'broke:heal', 'state:dmg']
    else '{}'::text[] end;
end $$;

select pg_temp.patch('public.ench_pool(text)', '            else array[''def''] end', '            else array[''def''] end
    || public.ench_living(p_slot)   /* v0348 */');
select pg_temp.patch('public.ench_max(text,integer,integer)', '      when p_stat = ''ally_hp'' then 0.07',
$p$      when p_stat = 'ally_hp' then 0.07
      when p_stat = 'combo:dmg' then 0.06   /* v0348 */
      when p_stat in ('hi:dmg', 'night:dmg') then 0.05
      when p_stat = 'lo:dmg' then 0.06
      when p_stat = 'broke:dmg' then 0.08
      when p_stat = 'state:dmg' then 0.03
      when p_stat = 'day:taken' then -0.02
      when p_stat = 'hurt:taken' then -0.04
      when p_stat = 'full:taken' then -0.03
      when p_stat = 'start:shield' then 0.015
      when p_stat = 'ans:pow' then 0.08
      when p_stat = 'combo:mana' then 0.008
      when p_stat in ('kill:heal', 'broke:heal') then 0.012$p$);

-- Loot of level 10 and up can roll them too.
do $$ declare fn regprocedure; begin
  select p.oid::regprocedure into fn from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'roll_item';
  perform pg_temp.patch(fn, '  while (select count(*) from jsonb_object_keys(b)) < n and tries < 40 loop',
    '  if t.slot <> ''tool'' and lvl >= 10 then pool := pool || public.ench_living(t.slot); end if;   /* v0348 */
  while (select count(*) from jsonb_object_keys(b)) < n and tries < 40 loop');
  perform pg_temp.patch(fn, '    v := v * vm;', '    if position('':'' in k) > 0 then v := public.ench_max(k, lvl, 0) * (0.4 + public.rnd() * 0.5); end if;   /* v0348 */
    v := v * vm;');
end $$;

-- ---------------------------------------------------------------------------------------------------------------
-- 2. Grand enchantments, rune words and what they add up to
-- ---------------------------------------------------------------------------------------------------------------
create table if not exists public.grand_enchants (
  id text primary key, sort int not null, kind text not null check (kind in ('weapon', 'armor', 'jewelry')),
  need int not null, name text not null, line text not null, fx jsonb not null, grow jsonb);   -- grow {goal, steps}: fights won
create table if not exists public.rune_words (
  id text primary key, sort int not null, kind text not null check (kind in ('weapon', 'armor', 'jewelry')), secret boolean not null default false,
  name text not null, line text not null, riddle text, runes text[],                      -- runes: only of the open ones
  fx jsonb not null, fix jsonb not null default '{}');                                    -- fix wakes at rank III and never grows
create table if not exists public.rune_word_secrets (
  word text primary key references public.rune_words (id) on delete cascade, runes text[] not null);
create table if not exists public.hero_words (
  character_id uuid not null references public.characters (id) on delete cascade, word text not null references public.rune_words (id) on delete cascade,
  at timestamptz not null default now(), primary key (character_id, word));
create table if not exists public.rune_word_firsts (
  word text primary key references public.rune_words (id) on delete cascade, character_id uuid references public.characters (id) on delete set null,
  name text not null, at timestamptz not null default now());
create table if not exists public.hero_sigils (
  character_id uuid not null references public.characters (id) on delete cascade, sigil text not null references public.sigils (id) on delete cascade,
  at timestamptz not null default now(), primary key (character_id, sigil));
alter table public.character_runes add column if not exists pos int;             -- which socket it sits in (1 to 3)
alter table public.rune_kinds add column if not exists letter text;
alter table public.rune_kinds add column if not exists means text;
alter table public.sigils add column if not exists bind jsonb;                   -- {runes: [two kinds], level}: bound, not found
alter table public.curses add column if not exists bargain boolean not null default false;
do $$ declare t text; begin
  foreach t in array array['grand_enchants', 'rune_words', 'rune_word_secrets', 'hero_words', 'rune_word_firsts', 'hero_sigils'] loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
  foreach t in array array['rune_word_secrets', 'hero_words', 'rune_word_firsts', 'hero_sigils'] loop   -- rune_state() tells a hero what they may know
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
  foreach t in array array['grand_enchants', 'rune_words'] loop
    execute format('drop policy if exists "read %1$s" on public.%1$I', t);
    execute format('create policy "read %1$s" on public.%1$I for select using (true)', t);
    execute format('revoke insert, update, delete, truncate on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to anon, authenticated', t);
    execute format('drop trigger if exists content_note_ins on public.%I', t);
    execute format('drop trigger if exists content_note_upd on public.%I', t);
    execute format('drop trigger if exists content_note_del on public.%I', t);
    execute format('drop trigger if exists content_note_trunc on public.%I', t);
    execute format('create trigger content_note_ins after insert on public.%I referencing new table as n for each statement execute function public.content_note_ins()', t);
    execute format('create trigger content_note_upd after update on public.%I referencing old table as o new table as n for each statement execute function public.content_note_upd()', t);
    execute format('create trigger content_note_del after delete on public.%I referencing old table as o for each statement execute function public.content_note_del()', t);
    execute format('create trigger content_note_trunc after truncate on public.%I for each statement execute function public.content_note_trunc()', t);
    insert into public.content_changes (name) values (t);
  end loop;
end $$;

insert into public.grand_enchants (id, sort, kind, need, name, line, fx, grow) values
  ('fifth_bell', 1, 'weapon', 50, 'The Fifth Bell', 'Four blows to find the tone. One to ring it.', '{"fifth:dmg": 1}', null),
  ('red_harvest', 2, 'weapon', 65, 'Red Harvest', 'It waits for the moment the knees give.', '{"broke:dmg": 0.25, "broke:cds": 2}', null),
  ('old_hunger', 3, 'weapon', 80, 'Old Hunger', 'It counts. It has always counted.', '{"any:dmg": 0.2}', '{"goal": 800, "steps": 20}'),
  ('last_breath', 4, 'armor', 50, 'Last Breath', 'One breath is sewn into the lining. It is not yours.', '{"save:once": 0.15}', null),
  ('first_stone', 5, 'armor', 65, 'The First Stone', 'Whoever throws first finds out what it is made of.', '{"first:taken": -0.7, "start:shield": 0.05}', null),
  ('answering_briar', 6, 'armor', 80, 'Answering Briar', 'Strike it and it leans towards you.', '{"ans:shield": 0.08, "hurt:taken": -0.08}', null),
  ('second_voice', 7, 'jewelry', 50, 'Second Voice', 'Hum into it. Wait. It hums back.', '{"combo:keep": 1, "state:turns": 1}', null),
  ('tide_stone', 8, 'jewelry', 65, 'Tide Stone', 'What goes out comes back in. Every time.', '{"combo:mana": 0.03, "combo:heal": 0.02}', null),
  ('twice_rung', 9, 'jewelry', 80, 'Twice-Rung Bell', 'The first ring is for them. The second is for anyone who thought it was over.', '{"ans:two": 1, "ans:pow": 0.1}', null)
on conflict (id) do update set sort = excluded.sort, kind = excluded.kind, need = excluded.need, name = excluded.name, line = excluded.line, fx = excluded.fx, grow = excluded.grow;

-- The last eight runes, and what each of the 24 is called and stands for.
insert into public.rune_kinds (id, name, stat, base, glyph, blurb, sort) values
  ('fehu', 'Fehu', 'gold_pct', 0.004, 'ᚠ', 'Gold from fights', 17),
  ('nauthiz', 'Nauthiz', 'hurt:taken', -0.004, 'ᚾ', 'Damage taken under 35% health', 18),
  ('jera', 'Jera', 'kill:heal', 0.001, 'ᛃ', 'Health for every kill', 19),
  ('perthro', 'Perthro', 'crit_dmg', 0.005, 'ᛈ', 'Crit damage', 20),
  ('ehwaz', 'Ehwaz', 'dodge', 0.0015, 'ᛖ', 'Dodge', 21),
  ('ingwaz', 'Ingwaz', 'mregen', 0.0006, 'ᛜ', 'Mana recovery', 22),
  ('othala', 'Othala', 'ans:pow', 0.006, 'ᛟ', 'Answer power', 23),
  ('dagaz', 'Dagaz', 'combo:dmg', 0.004, 'ᛞ', 'Combo damage', 24)
on conflict (id) do update set name = excluded.name, stat = excluded.stat, base = excluded.base, glyph = excluded.glyph, blurb = excluded.blurb, sort = excluded.sort;
update public.rune_kinds k set letter = x.l, means = x.m from (values
  ('uruz', 'U', 'wild ox'), ('raido', 'R', 'road'), ('ansuz', 'A', 'word'), ('berkano', 'B', 'birch'), ('thurisaz', 'Th', 'thorn'), ('algiz', 'Z', 'elk'),
  ('sowilo', 'S', 'sun'), ('laguz', 'L', 'water'), ('hagalaz', 'H', 'hail'), ('eihwaz', 'Ei', 'yew'), ('kenaz', 'K', 'torch'), ('mannaz', 'M', 'man'),
  ('tiwaz', 'T', 'guiding star'), ('gebo', 'G', 'gift'), ('isa', 'I', 'ice'), ('wunjo', 'W', 'joy'), ('fehu', 'F', 'cattle'), ('nauthiz', 'N', 'need'),
  ('jera', 'J', 'harvest'), ('perthro', 'P', 'dice cup'), ('ehwaz', 'E', 'horse'), ('ingwaz', 'Ng', 'seed'), ('othala', 'O', 'home'), ('dagaz', 'D', 'day')) x(id, l, m)
 where x.id = k.id;

insert into public.rune_words (id, sort, kind, secret, name, line, riddle, runes, fx, fix) values
  ('sun', 1, 'weapon', false, 'Word of the Sun', 'Sol. It warms the hand that carved it.', null, '{sowilo,othala,laguz}', '{"day:dmg": 0.12, "crit": 0.02}', '{}'),
  ('moon', 2, 'weapon', false, 'Word of the Moon', 'Man, the old name of the moon. Read it after dark.', null, '{mannaz,ansuz,nauthiz}', '{"night:dmg": 0.12, "lifesteal": 0.015}', '{}'),
  ('wolf', 3, 'weapon', false, 'Word of the Wolf', 'Ulf. It picks the one that limps.', null, '{uruz,laguz,fehu}', '{"lo:dmg": 0.15, "kill:heal": 0.03}', '{}'),
  ('fire', 4, 'weapon', false, 'Word of Fire', 'Eld. It only needs something that already smoulders.', null, '{ehwaz,laguz,dagaz}', '{"state:dmg": 0.1, "dmg_fire": 0.06}', '{}'),
  ('bear', 5, 'armor', false, 'Word of the Bear', 'Ber. Nobody has ever hurt one twice.', null, '{berkano,ehwaz,raido}', '{"hurt:taken": -0.1, "hp_pct": 0.04}', '{}'),
  ('ash', 6, 'armor', false, 'Word of the Ash Tree', 'Ask. The first man was cut from it, and he stood.', null, '{ansuz,sowilo,kenaz}', '{"start:shield": 0.06, "tenacity": 0.03}', '{}'),
  ('healer', 7, 'jewelry', false, 'Word of the Healer', 'Eir. She sits on a hill and asks where it hurts.', null, '{ehwaz,isa,raido}', '{"heal_power": 0.08, "broke:heal": 0.03}', '{}'),
  ('thought', 8, 'jewelry', false, 'Word of Thought', 'Hug. One raven of two. It is always back first.', null, '{hagalaz,uruz,gebo}', '{"combo:mana": 0.015, "mregen": 0.004}', '{}'),
  ('thunder', 9, 'weapon', true, 'Word of Thunder', 'The sky clears its throat.', 'Red beard, a cart with goats, a hammer that comes back. Carve the name the sky shouts. The thorn stands first.', null, '{"broke:dmg": 0.15}', '{"broke:turns": 1}'),
  ('serpent', 10, 'weapon', true, 'Word of the Serpent', 'It was under the water the whole time.', 'It lies around the whole world and holds its own tail. The North has a plain word for it, the one it uses for a worm.', null, '{"dot:dmg": 0.14}', '{"state:turns": 1}'),
  ('trickster', 11, 'weapon', true, 'Word of the Trickster', 'It was a different word a moment ago.', 'Father of the wolf, and of the lie. Cut the end off his name. He would have done it to yours.', null, '{"fifth:dmg": 0.5}', '{"combo:crack": 1}'),
  ('oath_hand', 12, 'armor', true, 'Word of the Oath-Hand', 'A promise with teeth marks in it.', 'He put his hand into the wolf''s mouth and left it there to keep his word. Ice stands in the middle of his name.', null, '{"first:taken": -0.35, "near:taken": -0.06}', '{}'),
  ('net', 13, 'armor', true, 'Word of the Net', 'The knots are wet, and they hold.', 'Her net takes sailors, and her hall under the waves is full. A road leads down to her. Need waits at the end of it.', null, '{"far:taken": -0.1, "night:taken": -0.05}', '{}'),
  ('two_faced', 14, 'jewelry', true, 'Word of the Two-Faced', 'One half of it is warm.', 'Half her face is alive. Hail falls at her door, and nobody rides out again.', null, '{"kill:mana": 0.04, "save:once": 0.08}', '{}'),
  ('eldest', 15, 'jewelry', true, 'Word of the Eldest', 'She has already said it.', 'Three sisters sit by a well. The eldest only tells what has happened. In her name the day comes last.', null, '{"ans:pow": 0.15}', '{"ans:rest": 1}'),
  ('memory', 16, 'jewelry', true, 'Word of Memory', 'It came back. It took a while.', 'Two ravens fly out every morning. One is Thought, and you know how to write it. The old man fears more for the other.', null, '{"xp_pct": 0.06, "state:dmg": 0.04}', '{"combo:keep": 1}')
on conflict (id) do update set sort = excluded.sort, kind = excluded.kind, secret = excluded.secret, name = excluded.name, line = excluded.line, riddle = excluded.riddle,
  runes = excluded.runes, fx = excluded.fx, fix = excluded.fix;
insert into public.rune_word_secrets (word, runes) values
  ('thunder', '{thurisaz,othala,raido}'), ('serpent', '{othala,raido,mannaz}'), ('trickster', '{laguz,othala,kenaz}'), ('oath_hand', '{tiwaz,isa,raido}'),
  ('net', '{raido,ansuz,nauthiz}'), ('two_faced', '{hagalaz,ehwaz,laguz}'), ('eldest', '{uruz,raido,dagaz}'), ('memory', '{mannaz,uruz,nauthiz}')
on conflict (word) do update set runes = excluded.runes;

/* The word three runes spell in an item of this slot, if any. */
create or replace function public.rune_word_of(p_runes text[], p_slot text) returns text
language plpgsql stable security definer set search_path = public as $$
declare k text := public.magic_kind(p_slot); r text;
begin
  if k is null or cardinality(p_runes) <> 3 then return null; end if;
  select w.id into r from public.rune_words w left join public.rune_word_secrets s on s.word = w.id
   where w.kind = k and coalesce(s.runes, w.runes) = p_runes;
  return r;
end $$;

/* Everything the worn grand enchantments and rune words give, as effect keys. The same word counts once (its best copy), and
   of two grand enchantments of one kind the one that is harder to lay works. */
create or replace function public.gear_magic(cid uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  with worn as (
    select i.id, e.key k, (e.value #>> '{}')::numeric v
      from (select id, bonus from public.inventory where character_id = cid and equipped and coalesce(durability, 1) > 0 and jsonb_typeof(bonus) = 'object') i
      cross join lateral jsonb_each(i.bonus) e where e.key like 'grand:%' or e.key like 'word:%'
  ), w as (
    select x.fx, x.fix, max(o.v) rk from worn o join public.rune_words x on x.id = substr(o.k, 6) where o.k like 'word:%' group by x.id
  ), g as (
    select distinct on (x.kind) x.fx, case when x.grow is null then 1
             else floor(least(1, greatest(0, o.v - 1) / greatest(1, (x.grow ->> 'goal')::numeric)) * (x.grow ->> 'steps')::numeric) / (x.grow ->> 'steps')::numeric end part
      from worn o join public.grand_enchants x on x.id = substr(o.k, 7) where o.k like 'grand:%' order by x.kind, x.need desc, o.v desc, o.id
  )
  select jsonb_object_agg(k, v) into r from (
    select k, sum(v) v from (
      select e.key k, (e.value #>> '{}')::numeric * public.word_x(w.rk) v from w cross join lateral jsonb_each(w.fx) e
      union all select e.key, (e.value #>> '{}')::numeric from w cross join lateral jsonb_each(w.fix) e where w.rk >= 3
      union all select e.key, (e.value #>> '{}')::numeric * g.part from g cross join lateral jsonb_each(g.fx) e) x
    group by k) y;
  return coalesce(r, '{}'::jsonb);
end $$;
/* How strong a rune word is at this rank (of its weakest rune). */
create or replace function public.word_x(p_rank numeric) returns numeric
language plpgsql immutable as $$ begin return 0.2 + 0.3 * greatest(1, coalesce(p_rank, 1)); end $$;

select pg_temp.patch('public.perk_bonus_map(uuid)', '    ) a where a.eff is not null and a.v is not null group by a.eff) b',
$p$      union all   -- v0.34.8: grand enchantments and rune words
      select e.key, (e.value #>> '{}')::numeric from jsonb_each(public.gear_magic(cid)) e
    ) a where a.eff is not null and a.v is not null group by a.eff) b$p$);
select pg_temp.patch('public.perk_bonus_v0110_each(uuid,text)', '       + coalesce((select sum((m.ring_fx ->> eff)::numeric)   /* v0347 full circles */',
$p$       + coalesce((public.gear_magic(cid) ->> eff)::numeric, 0)   /* v0348 */
       + coalesce((select sum((m.ring_fx ->> eff)::numeric)   /* v0347 full circles */$p$);
-- The two markers are names, not effects.
select pg_temp.patch('public.when_map(uuid)', 'and coalesce(i.durability, 1) > 0 and position('':'' in e.key) > 0) x',
  'and coalesce(i.durability, 1) > 0 and position('':'' in e.key) > 0 and e.key not like ''grand:%'' and e.key not like ''word:%'' /* v0348 */) x');

-- ---------------------------------------------------------------------------------------------------------------
-- 3. At the Enhancement Center
-- ---------------------------------------------------------------------------------------------------------------
create or replace function public.grand_cost(p_tier int) returns jsonb
language plpgsql immutable as $$ begin return jsonb_build_object('essence', 20, 'cutgem', 6, 'gold', 1500 * p_tier); end $$;

create or replace function public.enchant_grand(p_inv bigint, p_grand text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; r record; g public.grand_enchants; p int; i public.inventory; rar text; k text;
begin
  c := public.city_require('smith');
  select * into g from public.grand_enchants where id = p_grand;
  if g.id is null then raise exception 'Pick a grand enchantment' using detail = public.err_ev('e_pick_grand', '[]'::jsonb); end if;
  select * into r from public.ench_item(c.id, p_inv) as x(id bigint, locked boolean, equipped boolean, slot text, name text, lvl int, tier int);
  if public.magic_kind(r.slot) is distinct from g.kind then
    raise exception '% does not fit %', g.name, r.name using detail = public.err_ev('e_grand_does_not_fit', jsonb_build_array(g.name, r.name));
  end if;
  select coalesce(x.rarity, t.rarity) into rar from public.inventory x join public.item_templates t on t.id = x.item_id where x.id = r.id;
  if public.rarity_rank(rar) < public.rarity_rank('rare') then
    raise exception 'Only rare gear and better can carry a grand enchantment' using detail = public.err_ev('e_grand_needs_rare', '[]'::jsonb);
  end if;
  p := public.prof_level(c.id, 'enchanting');
  if p < g.need then
    raise exception '% needs Enchanting % (you have %)', g.name, g.need, p using detail = public.err_ev('e_grand_needs_level', jsonb_build_array(g.name, g.need, p));
  end if;
  select * into i from public.inventory where id = r.id for update;
  if i.bonus ? ('grand:' || g.id) then
    raise exception '% already carries %', r.name, g.name using detail = public.err_ev('e_grand_already', jsonb_build_array(r.name, g.name));
  end if;
  perform public.ench_pay(c.id, r.tier, public.grand_cost(r.tier));
  i.bonus := case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}'::jsonb end;
  for k in select x from jsonb_object_keys(i.bonus) x where x like 'grand:%' loop i.bonus := i.bonus - k; end loop;
  update public.inventory set bonus = i.bonus || jsonb_build_object('grand:' || g.id, 1) where id = r.id;
  perform public.prof_gain(c.id, 'enchanting', 40 * r.tier);
  perform public.write_log(c.id, 'info', format('The Enhancement Center lays a grand enchantment on your %s: %s.', r.name, g.name));
end $$;

select pg_temp.patch('public.enchant_info()', '''cost_target_line'', public.ench_cost(', $p$'cost_grand', public.grand_cost(public.level_tier(public.ench_lvl(t))),   /* v0348 */
        'grand', (select jsonb_build_object('id', substr(x.key, 7), 'n', x.value) from jsonb_each(case when jsonb_typeof(i.bonus) = 'object' then i.bonus else '{}'::jsonb end) x where x.key like 'grand:%' limit 1),
        'cost_target_line', public.ench_cost($p$);

/* A won fight feeds what is hungry. */
create or replace function public.gear_feed(cid uuid, n int) returns void
language plpgsql security definer set search_path = public as $$
declare g text;
begin
  if cid is null or n <= 0 then return; end if;
  for g in select 'grand:' || id from public.grand_enchants where grow is not null loop
    update public.inventory i set bonus = i.bonus || jsonb_build_object(g, least(1000000000, (i.bonus ->> g)::numeric + n))
     where i.character_id = cid and i.equipped and i.bonus ? g;
  end loop;
end $$;
select pg_temp.patch('public.battle_deeds()', '  perform public.deeds_add(new.character_id, o);', '  perform public.deeds_add(new.character_id, o);
  perform public.gear_feed(new.character_id, 1);   /* v0348 */');
select pg_temp.patch('public.auto_ff_wins(uuid,bigint,text,integer,numeric)', '  perform public.war_kills(cid, c.location, n);',
  '  perform public.gear_feed(cid, n);   /* v0348 */
  perform public.war_kills(cid, c.location, n);');

-- Runes: a rune keeps its socket, and three of them may spell a word.
update public.character_runes r set pos = x.n from (select id, row_number() over (partition by socketed_in order by id) n from public.character_runes where socketed_in is not null) x
 where x.id = r.id and r.pos is null;

select pg_temp.patch('public.rune_sync(bigint)', 'k text; v numeric;
begin', 'k text; v numeric; ks text[]; rk int; w text;   /* v0348 */
begin');
select pg_temp.patch('public.rune_sync(bigint)', '  for k, v in select key, value::numeric from jsonb_each_text(nb) loop',
$p$  select array_agg(r.kind order by r.pos nulls last, r.id), min(r.rank) into ks, rk from public.character_runes r where r.socketed_in = p_inv;   /* v0348 */
  if cardinality(ks) = 3 then
    w := public.rune_word_of(ks, (select t.slot from public.item_templates t where t.id = i.item_id));
    if w is not null then nb := nb || jsonb_build_object('word:' || w, rk); end if;
  end if;
  for k, v in select key, value::numeric from jsonb_each_text(nb) loop$p$);

/* The first time a hero spells this word. */
create or replace function public.rune_word_note(cid uuid, p_word text) returns void
language plpgsql security definer set search_path = public as $$
declare n int; w public.rune_words; nm text;
begin
  insert into public.hero_words (character_id, word) values (cid, p_word) on conflict do nothing;
  get diagnostics n = row_count;
  if n = 0 then return; end if;
  select * into w from public.rune_words where id = p_word;
  select name into nm from public.characters where id = cid;
  perform public.write_log(cid, 'level', format('Your runes spell a word: %s. %s', w.name, w.line));
  if exists (select 1 from public.lab_bots where character_id = cid) then return; end if;   -- test heroes never take a first
  insert into public.rune_word_firsts (word, character_id, name) values (p_word, cid, nm) on conflict do nothing;
  get diagnostics n = row_count;
  if n > 0 and w.secret then perform public.system_chat(format('%s is the first hero of Thornvale to spell the %s!', nm, w.name)); end if;
end $$;

drop function if exists public.rune_socket(bigint, bigint);
create function public.rune_socket(p_rune bigint, p_inv bigint) returns text   -- the word the runes spell now, if any
language plpgsql security definer set search_path = public as $$
declare c public.characters; r public.character_runes; n int; at int; w text;
begin
  c := public.city_require('smith');
  r := public.rune_mine(c.id, p_rune);
  if r.socketed_in is not null then raise exception 'Take it out of its item first' using detail = public.err_ev('e_take_out_its_item', '[]'::jsonb); end if;
  if not exists (select 1 from public.inventory where id = p_inv and character_id = c.id) then raise exception 'That item is not in your bag' using detail = public.err_ev('e_that_item_not_in', '[]'::jsonb); end if;
  n := public.rune_sockets(p_inv);
  if n = 0 then raise exception 'That item has no rune sockets' using detail = public.err_ev('e_that_item_has_no', '[]'::jsonb); end if;
  if (select count(*) from public.character_runes where socketed_in = p_inv) >= n then raise exception 'All % sockets are full', n using detail = public.err_ev('e_all_sockets_are_full', jsonb_build_array(n)); end if;
  select min(g) into at from generate_series(1, 3) g where not exists (select 1 from public.character_runes where socketed_in = p_inv and pos = g);
  update public.character_runes set socketed_in = p_inv, pos = at where id = r.id;
  perform public.rune_sync(p_inv);
  select substr(k, 6) into w from public.inventory i, jsonb_object_keys(i.rune_bonus) k where i.id = p_inv and k like 'word:%' limit 1;
  if w is not null then perform public.rune_word_note(c.id, w); end if;
  return w;
end $$;
revoke all on function public.rune_socket(bigint, bigint) from public, anon;
grant execute on function public.rune_socket(bigint, bigint) to authenticated;
select pg_temp.patch('public.rune_unsocket(bigint)', 'set socketed_in = null where id = r.id', 'set socketed_in = null, pos = null where id = r.id');

select pg_temp.patch('public.rune_state()', '''socketed_in'', r.socketed_in,', '''socketed_in'', r.socketed_in, ''pos'', r.pos,');
select pg_temp.patch('public.rune_state()', '    ''items'', (select coalesce(', $p$    'bind_cost', public.sigil_bind_cost(),   /* v0348 */
    'bound', (select coalesce(jsonb_agg(h.sigil), '[]'::jsonb) from public.hero_sigils h where h.character_id = c.id),
    'found', (select coalesce(jsonb_object_agg(h.word, coalesce(s.runes, w.runes)), '{}'::jsonb)   -- a secret is told only to those who spelled it
                from public.hero_words h join public.rune_words w on w.id = h.word left join public.rune_word_secrets s on s.word = w.id where h.character_id = c.id),
    'firsts', (select coalesce(jsonb_object_agg(f.word, jsonb_build_object('hero_name', f.name)), '{}'::jsonb) from public.rune_word_firsts f),
    'items', (select coalesce($p$);

/* Sigils bound from two runes. */
create or replace function public.sigil_bind_cost() returns jsonb
language plpgsql immutable as $$ begin return '{"essence": 8, "cutgem": 2, "gold": 600, "tier": 3, "rank": 2}'::jsonb; end $$;

create or replace function public.sigil_bind(p_sigil text) returns void
language plpgsql security definer set search_path = public as $$
declare c public.characters; s public.sigils; k text; ids bigint[] := '{}'; one bigint; cost jsonb := public.sigil_bind_cost(); p int;
begin
  c := public.city_require('smith');
  select * into s from public.sigils where id = p_sigil and bind is not null;
  if s.id is null then raise exception 'That Sigil cannot be bound from runes' using detail = public.err_ev('e_sigil_not_bound', '[]'::jsonb); end if;
  if exists (select 1 from public.hero_sigils where character_id = c.id and sigil = s.id) then
    raise exception 'You know that Sigil already' using detail = public.err_ev('e_sigil_known', '[]'::jsonb);
  end if;
  p := public.prof_level(c.id, 'runecrafting');
  if p < (s.bind ->> 'level')::int then
    raise exception '% needs Runecrafting % (you have %)', s.name, s.bind ->> 'level', p using detail = public.err_ev('e_sigil_bind_level', jsonb_build_array(s.name, (s.bind ->> 'level')::int, p));
  end if;
  for k in select jsonb_array_elements_text(s.bind -> 'runes') loop
    -- The weakest one that will do.
    select r.id into one from public.character_runes r where r.character_id = c.id and r.kind = k and r.socketed_in is null and r.rank >= (cost ->> 'rank')::int
     order by r.rank, r.refine, r.id limit 1 for update;
    if one is null then
      raise exception 'You need a loose % rune of rank % or better', (select name from public.rune_kinds where id = k), cost ->> 'rank'
        using detail = public.err_ev('e_sigil_bind_rune', jsonb_build_array((select name from public.rune_kinds where id = k), (cost ->> 'rank')::int));
    end if;
    ids := ids || one;
  end loop;
  perform public.ench_pay(c.id, (cost ->> 'tier')::int, cost);
  delete from public.character_runes where id = any (ids);
  insert into public.hero_sigils (character_id, sigil) values (c.id, s.id);
  perform public.prof_gain(c.id, 'runecrafting', 60);
  perform public.write_log(c.id, 'level', format('Two runes lock into each other: you know the %s now.', s.name));
end $$;

create or replace function public.sigils_owned(cid uuid) returns text[]
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  return (select coalesce(array_agg(x.s order by x.s), '{}') from (
    select p.sigil s from public.character_perks cp join public.perks p on p.id = cp.perk_id where cp.character_id = cid and p.sigil is not null
    union select h.sigil from public.hero_sigils h where h.character_id = cid) x);   -- v0.34.8: bound ones
end $$;
select pg_temp.patch('public.set_skill_sigils(text,text[])', 'You have not unlocked that Sigil on the Thornweb', 'You do not know that Sigil yet');

insert into public.play_rules (fn, kind) values ('enchant_grand', 'act'), ('sigil_bind', 'act') on conflict do nothing;

-- ---------------------------------------------------------------------------------------------------------------
-- 4. New moments in a fight
-- ---------------------------------------------------------------------------------------------------------------
-- fifth:dmg    every fifth hit
select pg_temp.patch('public.battle_hit(public.battles,numeric,boolean,text,text)', '    mult := mult * public.when_x(w, ''dmg'', c);',
$p$    if w -> 'w' ? 'fifth:dmg' then   /* v0348 */
      b.h_state := coalesce(b.h_state, '{}'::jsonb) || jsonb_build_object('n5', (coalesce((b.h_state ->> 'n5')::int, 0) + 1) % 5);
      if (b.h_state ->> 'n5')::int = 0 then
        c := c || 'fifth'::text;
        b.log := b.log || public.log_ev(b.turn, 'hero', 'l_magic_fifth', '[]'::jsonb, 'The fifth blow rings out.');
      end if;
    end if;
    mult := mult * public.when_x(w, 'dmg', c);$p$);
-- first:taken  the first blow of a fight that lands on you
select pg_temp.patch('public.battle_hurt(public.battles,numeric,text,boolean)', 'declare a public.answers;', 'declare a public.answers; web jsonb := b.hero -> ''web''; /* v0348 */');
select pg_temp.patch('public.battle_hurt(public.battles,numeric,text,boolean)', 'raw := raw * public.when_x(b.hero -> ''web'', ''taken'', public.when_battle(b)); end if;   /* v0347 */',
$p$raw := raw * public.when_x(web, 'taken', public.when_battle(b)   /* v0347 */
      || case when web -> 'w' ? 'first:taken' and not coalesce((b.h_state ->> 'fb')::boolean, false) then array['first'] else '{}'::text[] end); end if;   /* v0348 */$p$);
-- save:once    once a fight a killing blow leaves you standing
select pg_temp.patch('public.battle_hurt(public.battles,numeric,text,boolean)', '  if b.hero_hp > 0 or b.status <> ''active'' then return b; end if;',
$p$  if web -> 'w' ? 'first:taken' and coalesce((b.h_state ->> 'last')::int, 0) > 0 then b.h_state := b.h_state || '{"fb": true}'; end if;   /* v0348 */
  if b.hero_hp <= 0 and b.status = 'active' and public.when_n(web, 'save:once') > 0 and not coalesce((b.h_state ->> 'sv')::boolean, false) then
    b.hero_hp := greatest(1, round(b.hero_max_hp * least(1, public.when_n(web, 'save:once'))))::int;
    b.h_state := b.h_state || '{"sv": true}';
    b.log := b.log || public.log_ev(b.turn, 'hero', 'l_magic_save', jsonb_build_array(b.hero_hp), format('You should be dead. Something you wear says no: you stand at %s HP.', b.hero_hp));
  end if;
  if b.hero_hp > 0 or b.status <> 'active' then return b; end if;$p$);
-- broke:cds    a broken Poise readies your skills
select pg_temp.patch('public.battle_crack(public.battles,integer)', 'public.when_n(b.hero -> ''web'', ''broke:mana'')); end if;   /* v0347 */',
$p$public.when_n(b.hero -> 'web', 'broke:mana')); end if;   /* v0347 */
  if public.when_n(b.hero -> 'web', 'broke:cds') > 0 then   /* v0348 */
    b.skill_cds := coalesce((select jsonb_object_agg(key, greatest(0, value::int - public.when_n(b.hero -> 'web', 'broke:cds')::int)) from jsonb_each_text(b.skill_cds)), '{}'::jsonb);
  end if;$p$);
-- ans:shield   a shield on top of every answer
create or replace function public.when_answer(web jsonb, fx jsonb) returns jsonb
language plpgsql stable set search_path = public as $$
declare v numeric := public.when_n(web, 'ans:pow'); s numeric := public.when_n(web, 'ans:shield'); x numeric; k text;
begin
  if v <> 0 then
    x := greatest(0.1, case when v > 0 then 1 + public.soft_log(v, 1) else 1 + v end);
    foreach k in array array['hit', 'heal', 'shield', 'mana', 'save'] loop
      if fx ? k then fx := fx || jsonb_build_object(k, round((fx ->> k)::numeric * x, 4)); end if;
    end loop;
    if fx ? 'weak' then fx := fx || jsonb_build_object('weak', jsonb_build_array(round(public.soft_up((fx -> 'weak' ->> 0)::numeric * x, 0.6), 4), fx -> 'weak' -> 1)); end if;
  end if;
  if s > 0 then fx := fx || jsonb_build_object('shield', coalesce((fx ->> 'shield')::numeric, 0) + round(public.soft_log(s, 1), 4)); end if;
  return fx;
end $$;

-- The same in the ring.
select pg_temp.patch('public.pvp_hit_v0345(public.pvp_fights,integer,integer,numeric,boolean,text,text,boolean)', '      mult := mult * public.when_x(a -> ''web'', ''dmg'', c);',
$p$      if a -> 'web' -> 'w' ? 'fifth:dmg' then   /* v0348 */
        p := public.pvp_put(p, ai, jsonb_build_object('n5', (coalesce((a ->> 'n5')::int, 0) + 1) % 5));
        if (coalesce((a ->> 'n5')::int, 0) + 1) % 5 = 0 then c := c || 'fifth'::text; p := public.pvp_say(p, a ->> 'side', format('The fifth blow of %s rings out.', a ->> 'name')); end if;
      end if;
      mult := mult * public.when_x(a -> 'web', 'dmg', c);$p$);
select pg_temp.patch('public.pvp_hit_v0345(public.pvp_fights,integer,integer,numeric,boolean,text,text,boolean)', 'when_x(t -> ''web'', ''taken'', public.when_ring(p, ti, ai)); end if;   /* v0347 */',
$p$when_x(t -> 'web', 'taken', public.when_ring(p, ti, ai)   /* v0347 */
      || case when t -> 'web' -> 'w' ? 'first:taken' and not coalesce((t ->> 'fb')::boolean, false) then array['first'] else '{}'::text[] end); end if;   /* v0348 */$p$);
select pg_temp.patch('public.pvp_hit_v0345(public.pvp_fights,integer,integer,numeric,boolean,text,text,boolean)', '  w := a -> ''web'';',
$p$  w := a -> 'web';
  if t -> 'web' ? 'w' then   /* v0348 */
    if t -> 'web' -> 'w' ? 'first:taken' and public.pvp_fn(p.state -> 'f' -> ti, 'hp') < public.pvp_fn(t, 'hp') then p := public.pvp_put(p, ti, '{"fb": true}'); end if;
    if k0 is null and p.status = 'active' and p.state -> 'f' -> ti ->> 'out' = 'ko' and public.when_n(t -> 'web', 'save:once') > 0 and not coalesce((t ->> 'sv')::boolean, false) then
      p := public.pvp_put(p, ti, jsonb_build_object('out', null, 'sv', true, 'hp', greatest(1, round(public.pvp_fn(t, 'max') * least(1, public.when_n(t -> 'web', 'save:once')) * public.pvp_heal_scale()))));
      p := public.pvp_say(p, t ->> 'side', format('%s should be down. Something they wear says no.', t ->> 'name'));
    end if;
  end if;$p$);
select pg_temp.patch('public.pvp_crack(public.pvp_fights,integer,integer)', '''web'', ''broke:mana''));
  end if;', $p$'web', 'broke:mana'));
    if public.when_n(p.state -> 'f' -> (p.state ->> 'actor')::int -> 'web', 'broke:cds') > 0 then   /* v0348 */
      p := public.pvp_put(p, (p.state ->> 'actor')::int, jsonb_build_object('cds', coalesce((
             select jsonb_object_agg(key, greatest(0, value::int - public.when_n(p.state -> 'f' -> (p.state ->> 'actor')::int -> 'web', 'broke:cds')::int))
               from jsonb_each_text(p.state -> 'f' -> (p.state ->> 'actor')::int -> 'cds')), '{}'::jsonb)));
    end if;
  end if;$p$);

-- ---------------------------------------------------------------------------------------------------------------
-- 5. Eight Sigils bound from two runes
-- ---------------------------------------------------------------------------------------------------------------
insert into public.sigils (id, name, fits, description, brand, sort, bind) values
  ('breaker', 'Breaker Sigil', 'Damage skills', 'A combo with this skill takes 2 more Poise from the foe.', false, 17, '{"runes": ["thurisaz", "uruz"], "level": 10}'),
  ('patience', 'Patience Sigil', 'Skills that hit, heal or shield', 'The skill is 5% stronger for every turn since you last used it, up to 40%.', false, 18, '{"runes": ["isa", "jera"], "level": 15}'),
  ('kindler', 'Kindler Sigil', 'Damage skills that open no combo state', 'The skill opens the combo state of its damage type instead of cashing one in. It hits 10% weaker.', false, 19, '{"runes": ["kenaz", "fehu"], "level": 20}'),
  ('closing', 'Closing Sigil', 'Damage skills that open a combo state', 'The skill opens no combo state any more. It cashes in what is open.', false, 20, '{"runes": ["dagaz", "gebo"], "level": 20}'),
  ('reaper', 'Reaper Sigil', 'Damage skills', 'The skill hits 50% harder when the foe is under 30% health and 10% weaker before that.', false, 21, '{"runes": ["nauthiz", "hagalaz"], "level": 25}'),
  ('blood', 'Blood Sigil', 'Skills that cost mana', 'The skill costs no mana. It takes 4% of your max health instead.', false, 22, '{"runes": ["berkano", "laguz"], "level": 25}'),
  ('moon', 'Moon Sigil', 'Skills that hit, heal or shield', 'The skill is 20% stronger at night and 5% weaker by day.', false, 23, '{"runes": ["mannaz", "ansuz"], "level": 30}'),
  ('bell', 'Bell Sigil', 'Any skill', 'After this skill your answer is ready again one turn sooner.', false, 24, '{"runes": ["othala", "tiwaz"], "level": 30}')
on conflict (id) do update set name = excluded.name, fits = excluded.fits, description = excluded.description, brand = excluded.brand, sort = excluded.sort, bind = excluded.bind;

select pg_temp.patch('public.sigil_fits(text,public.skills)', '    when ''echo'' then s.mult > 0 and s.summon is null',
$p$    when 'echo' then s.mult > 0 and s.summon is null
    when 'breaker' then s.mult > 0 and s.summon is null   /* v0348 */
    when 'reaper' then s.mult > 0 and s.summon is null
    when 'patience' then s.mult > 0 or s.heal_pct > 0 or s.shield_pct > 0
    when 'moon' then s.mult > 0 or s.heal_pct > 0 or s.shield_pct > 0
    when 'kindler' then s.mult > 0 and s.summon is null and public.combo_opens(s) is null
    when 'closing' then s.mult > 0 and s.summon is null and public.combo_opens(s) is not null
    when 'blood' then s.mana > 0
    when 'bell' then true$p$);
select pg_temp.patch('public.skill_sigiled(public.skills,text[],text[],integer)', '      when ''mending'' then', $p$      when 'breaker' then r.fx := r.fx || '{"crack": 2}';   /* v0348 */
      when 'patience' then r.fx := r.fx || '{"wait": 0.05}';
      when 'moon' then r.fx := r.fx || '{"moon": 0.2}';
      when 'bell' then r.fx := r.fx || '{"bell": 1}';
      when 'mending' then$p$);
-- These four look at what the others have made of the skill.
select pg_temp.patch('public.skill_sigiled(public.skills,text[],text[],integer)', '  end loop;
  return r;', $p$  end loop;
  sig := sig[1 : n];   /* v0348 */
  if 'reaper' = any (sig) and 'reaper' = any (owned) and public.sigil_fits('reaper', s) then
    r.exec_mult := round((case when r.exec_below > 0 then r.exec_mult else r.mult end) * 1.5, 4); r.exec_below := greatest(r.exec_below, 0.3); r.mult := round(r.mult * 0.9, 4);
  end if;
  if 'kindler' = any (sig) and 'kindler' = any (owned) and public.sigil_fits('kindler', s) then
    r.fx := r.fx || jsonb_build_object('opens', public.combo_state_of(r.dmg_type)); r.mult := round(r.mult * 0.9, 4);
  end if;
  if 'closing' = any (sig) and 'closing' = any (owned) and public.sigil_fits('closing', s) then r.fx := r.fx || '{"opens": ""}'; end if;
  if 'blood' = any (sig) and 'blood' = any (owned) and public.sigil_fits('blood', s) then
    r.mana := 0; r.fx := r.fx || jsonb_build_object('hp_cost', coalesce((r.fx ->> 'hp_cost')::numeric, 0) + 0.04);
  end if;
  return r;$p$);

/* A skill at this moment: how long it has rested (last = the turn it was used last), and the sky. */
create or replace function public.skill_moment(sk public.skills, tn int, last int) returns public.skills
language plpgsql stable set search_path = public as $$
declare x numeric := 1;
begin
  if sk.fx ? 'wait' then x := x * (1 + (sk.fx ->> 'wait')::numeric * least(8, greatest(0, tn - coalesce(last, 0)))); end if;
  if sk.fx ? 'moon' then x := x * case when public.world_night(now()) then 1 + (sk.fx ->> 'moon')::numeric else 0.95 end; end if;
  if x <> 1 then
    sk.mult := round(sk.mult * x, 4); sk.exec_mult := round(sk.exec_mult * x, 4);
    sk.heal_pct := round(sk.heal_pct * x, 4); sk.shield_pct := round(sk.shield_pct * x, 4);
  end if;
  return sk;
end $$;
select pg_temp.patch('public.battle_use_skill(public.battles,public.skills)', '  if b.status <> ''active'' then return public.battle_use_skill_v0344(b, sk); end if;',
$p$  if b.status <> 'active' then return public.battle_use_skill_v0344(b, sk); end if;
  if sk.fx ?| array['wait', 'moon', 'bell'] then   /* v0348 */
    sk := public.skill_moment(sk, tn, (b.h_state -> 'lu' ->> sk.id)::int);
    b.h_state := coalesce(b.h_state, '{}'::jsonb) || jsonb_build_object('lu', coalesce(b.h_state -> 'lu', '{}'::jsonb) || jsonb_build_object(sk.id, tn));
    if sk.fx ? 'bell' and b.h_state -> 'an' ? 'r' then b.h_state := jsonb_set(b.h_state, '{an,r}', to_jsonb((b.h_state -> 'an' ->> 'r')::int - 1)); end if;
  end if;$p$);
select pg_temp.patch('public.battle_use_skill(public.battles,public.skills)', '    if web ? ''w'' then   /* v0347 */
      pl :=', '    if sk.fx ? ''crack'' then pl := pl || jsonb_build_object(''crack'', (pl ->> ''crack'')::int + (sk.fx ->> ''crack'')::int); end if;   /* v0348 */
    if web ? ''w'' then   /* v0347 */
      pl :=');
select pg_temp.patch('public.pvp_use_skill(public.pvp_fights,integer,integer,public.skills)', '  t := case when ti is not null then p.state -> ''f'' -> ti end;',
$p$  if p.status = 'active' and sk.fx ?| array['wait', 'moon', 'bell'] then   /* v0348 */
    sk := public.skill_moment(sk, rnd, (a -> 'lu' ->> sk.id)::int);
    p := public.pvp_put(p, ai, jsonb_build_object('lu', coalesce(a -> 'lu', '{}'::jsonb) || jsonb_build_object(sk.id, rnd))
           || case when sk.fx ? 'bell' and a -> 'an' ? 'r' then jsonb_build_object('an', (a -> 'an') || jsonb_build_object('r', (a -> 'an' ->> 'r')::int - 1)) else '{}'::jsonb end);
    a := p.state -> 'f' -> ai;
  end if;
  t := case when ti is not null then p.state -> 'f' -> ti end;$p$);
select pg_temp.patch('public.pvp_use_skill(public.pvp_fights,integer,integer,public.skills)', '    if web ? ''w'' then   /* v0347 */
      pl :=', '    if sk.fx ? ''crack'' then pl := pl || jsonb_build_object(''crack'', (pl ->> ''crack'')::int + (sk.fx ->> ''crack'')::int); end if;   /* v0348 */
    if web ? ''w'' then   /* v0347 */
      pl :=');

-- ---------------------------------------------------------------------------------------------------------------
-- 6. Bargains
-- ---------------------------------------------------------------------------------------------------------------
insert into public.curses (id, name, blurb, stats, fx, weight, bargain) values
  ('red_thirst', 'Bargain of the Red Thirst', 'It pays well. It drinks first.', '{}', '{"skill:hp": 0.01, "any:dmg": 0.07}', 8, true),
  ('dark_moon', 'Bargain of the Dark Moon', 'It sleeps all day and wants you to sleep too.', '{}', '{"night:dmg": 0.12, "day:dmg": -0.06}', 8, true),
  ('glass', 'Bargain of Glass', 'It made you sharp. It did not say what sharp things do when they fall.', '{}', '{"any:dmg": 0.09, "any:taken": 0.07}', 8, true),
  ('miser', 'Bargain of the Miser', 'Your purse grows. Your ribs start to show.', '{}', '{"gold_pct": 0.2, "loot_pct": 0.06, "hp_pct": -0.05}', 8, true),
  ('mute_bell', 'Bargain of the Mute Bell', 'It asked for your answers and gave you better questions.', '{}', '{"combo:dmg": 0.14, "ans:pow": -0.2}', 8, true),
  ('slow_heart', 'Bargain of the Slow Heart', 'It beats once, and thinks about it. Later it does not stop.', '{}', '{"early:dmg": -0.1, "late:dmg": 0.18}', 8, true)
on conflict (id) do update set name = excluded.name, blurb = excluded.blurb, stats = excluded.stats, fx = excluded.fx, weight = excluded.weight, bargain = excluded.bargain;
select pg_temp.patch('public.curse_item(bigint)', '''fx'', fx, ''known'', false);', '''fx'', fx, ''known'', false) || case when cu.bargain then ''{"bargain": true}''::jsonb else ''{}''::jsonb end;   /* v0348 */');
select pg_temp.patch('public.battle_reveal_curses()', '    returning t.name, i.curse ->> ''name'' as cname, i.curse ->> ''blurb'' as blurb
  loop', '    returning t.name, i.curse ->> ''name'' as cname, i.curse ->> ''blurb'' as blurb, i.curse ? ''bargain'' as bargain
  loop
    if r.bargain then   /* v0348 */
      perform public.write_log(new.character_id, ''loss'', format(''Something in your %s offers you a deal: %s. %s Keep it on, or lift it at the Smith.'', r.name, r.cname, r.blurb));
      continue;
    end if;');

-- ---------------------------------------------------------------------------------------------------------------
-- 7. Around it: the admin's item giver, the Localization tab, who may call what
-- ---------------------------------------------------------------------------------------------------------------
select pg_temp.patch('public.admin_give_item(uuid,text,integer,boolean,text,text,boolean,jsonb)', '  first_name text;
begin', '  first_name text;
begin
  allowed := allowed || public.ench_living(''weapon'') || public.ench_living(''chest'') || public.ench_living(''ring'');   /* v0348 */');

do $$ declare src text := pg_get_functiondef('public.tr_content_rows()'::regprocedure); begin
  if position('public.grand_enchants' in src) = 0 then
    execute replace(src, 'union all select ''Items'', name, ''Curse: '' || id from public.curses',
      'union all select ''Items'', means, ''Rune meaning: '' || name from public.rune_kinds where means is not null
    union all select ''Items'', name, ''Grand enchantment: '' || id from public.grand_enchants
    union all select ''Items'', line, ''Grand enchantment: '' || name from public.grand_enchants
    union all select ''Items'', name, ''Rune word: '' || id from public.rune_words
    union all select ''Items'', line, ''Rune word: '' || name from public.rune_words
    union all select ''Items'', riddle, ''Rune word riddle: '' || name from public.rune_words where riddle is not null
    union all select ''Items'', name, ''Curse: '' || id from public.curses');
  end if;
  if position('public.grand_enchants' in pg_get_functiondef('public.tr_content_rows()'::regprocedure)) = 0 then
    raise exception 'tr_content_rows was not patched';
  end if;
end $$;

do $$ declare f text; begin
  foreach f in array array['rune_word_of(text[],text)', 'gear_magic(uuid)', 'gear_feed(uuid,int)', 'rune_word_note(uuid,text)', 'skill_moment(public.skills,int,int)',
    'magic_kind(text)', 'ench_living(text)', 'word_x(numeric)', 'grand_cost(int)', 'sigil_bind_cost()', 'when_answer(jsonb,jsonb)', 'sigils_owned(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array['enchant_grand(bigint,text)', 'sigil_bind(text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- Items that already hold three runes may spell something.
do $$ declare r record; begin
  for r in select socketed_in id from public.character_runes where socketed_in is not null group by 1 having count(*) = 3 loop perform public.rune_sync(r.id); end loop;
end $$;
-- ---- Ukrainian (written by scripts/l10n0258/gen.mjs) ----
-- Interface, patch notes and journal lines (108)
with t(k, uk, src) as (values
  ('★ Grand', '★ Велике', '★ Grand'),
  ('One grand enchantment fits on an item, beside its ordinary ones.', 'На предмет вміщується одне велике зачарування, поруч зі звичайними.', 'One grand enchantment fits on an item, beside its ordinary ones.'),
  ('Only rare gear and better can carry one.', 'Його тримає лише рідкісне спорядження й краще.', 'Only rare gear and better can carry one.'),
  ('A new one takes the place of the old one. A weapon, a piece of armor and a piece of jewelry can each carry one. If you wear two on gear of the same group, for example on boots and a helmet, only the one that needs more Enchanting works.', 'Нове стає на місце старого. По одному можуть нести зброя, частина броні й прикраса. Якщо на вас два з однієї групи, наприклад на чоботах і шоломі, діє лише те, що потребує більшого рівня зачаровування.', 'A new one takes the place of the old one. A weapon, a piece of armor and a piece of jewelry can each carry one. If you wear two on gear of the same group, for example on boots and a helmet, only the one that needs more Enchanting works.'),
  ('It starts asleep and grows with every fight you win while you wear it: full after {0} fights.', 'Спершу воно спить і росте з кожним боєм, який ви виграєте, маючи його на собі. Повна сила настає після стількох перемог: {0}.', 'It starts asleep and grows with every fight you win while you wear it: full after {0} fights.'),
  ('Living lines wait for their moment: a combo, the night, a foe near death. Hold the pointer over one, or pick it, to read when it works.', 'Живі рядки чекають на свою мить: комбо, ніч, ворог при смерті. Наведіть курсор або виберіть рядок, щоб прочитати, коли він діє.', 'Living lines wait for their moment: a combo, the night, a foe near death. Hold the pointer over one, or pick it, to read when it works.'),
  ('up to {0}', 'до {0}', 'up to {0}'),
  ('{0} already carries {1}. The new one takes its place, and the old one is gone.', 'На предметі «{0}» вже є «{1}». Нове стане на його місце, а старе зникне.', '{0} already carries {1}. The new one takes its place, and the old one is gone.'),
  ('{0} carries {1} now.', 'Тепер на предметі «{0}» є «{1}».', '{0} carries {1} now.'),
  ('{0} of {1} fights won', 'виграно боїв: {0} з {1}', '{0} of {1} fights won'),
  ('✓ on this item', '✓ на цьому предметі', '✓ on this item'),
  ('Enchanting {0}', 'Зачаровування {0}', 'Enchanting {0}'),
  ('Lay on {0}', 'Накласти «{0}»', 'Lay on {0}'),
  ('Pick one', 'Виберіть одне', 'Pick one'),
  ('<strong>8 more Sigils are bound from two runes</strong> at the Enhancement Center (Runes tab, see Gathering & crafting). You keep them for good: <em>Breaker</em> (a combo with the skill takes 2 more Poise), <em>Patience</em> (5% stronger for every turn since you last used it, up to 40%), <em>Kindler</em> (opens the state of its damage type instead of cashing one in, 10% weaker), <em>Closing</em> (opens nothing any more and cashes in instead), <em>Reaper</em> (50% harder on foes under 30% health, 10% weaker before that), <em>Blood</em> (no mana, but 4% of your max health), <em>Moon</em> (20% stronger at night, 5% weaker by day) and <em>Bell</em> (your answer is ready again a turn sooner).', '<strong>Ще 8 Сигіл сплітають із двох рун</strong> у Центрі посилення (вкладка «Руни», див. «Збиральництво й ремесла»). Вони лишаються у вас назавжди: <em>Злам</em> (комбо з цим умінням знімає на 2 більше стійки), <em>Терпіння</em> (на 5% сильніше за кожен хід від останнього використання, до 40%), <em>Розпал</em> (відкриває стан свого типу шкоди замість того, щоб розряджати, на 10% слабше), <em>Замикання</em> (більше нічого не відкриває, а розряджає), <em>Жнець</em> (на 50% сильніше по ворогах, у яких менш ніж 30% здоров''я, до того на 10% слабше), <em>Кров</em> (без мани, але за 4% макс. здоров''я), <em>Місяць</em> (на 20% сильніше вночі, на 5% слабше вдень) і <em>Дзвін</em> (ваша відповідь готова на хід раніше).', '<strong>8 more Sigils are bound from two runes</strong> at the Enhancement Center (Runes tab, see Gathering & crafting). You keep them for good: <em>Breaker</em> (a combo with the skill takes 2 more Poise), <em>Patience</em> (5% stronger for every turn since you last used it, up to 40%), <em>Kindler</em> (opens the state of its damage type instead of cashing one in, 10% weaker), <em>Closing</em> (opens nothing any more and cashes in instead), <em>Reaper</em> (50% harder on foes under 30% health, 10% weaker before that), <em>Blood</em> (no mana, but 4% of your max health), <em>Moon</em> (20% stronger at night, 5% weaker by day) and <em>Bell</em> (your answer is ready again a turn sooner).'),
  ('<strong>14 living lines</strong> wait for their moment. <strong>Weapons</strong>: more damage with combos, to foes above 70% or under 30% health, to foes whose Poise is broken, or at night. <strong>Shields and armor</strong>: less damage taken by day, while you are badly hurt or while you are unhurt, or a shield at the start of every fight. <strong>Rings, necklaces, artifacts and belts</strong>: a stronger answer, mana for every combo, health for every kill or every broken Poise, more damage to foes that carry a state.', '<strong>14 живих рядків</strong> чекають на свою мить. <strong>Зброя</strong>: більше шкоди від комбо, по ворогах, у яких понад 70% або менш ніж 30% здоров''я, по ворогах зі зламаною стійкою чи вночі. <strong>Щити й броня</strong>: менше отриманої шкоди вдень, коли ви тяжко поранені або коли ви неушкоджені, чи щит на початку кожного бою. <strong>Персні, намиста, артефакти й пояси</strong>: сильніша відповідь, мана за кожне комбо, здоров''я за кожного вбитого ворога чи кожну зламану стійку, більше шкоди по ворогах, на яких є стан.', '<strong>14 living lines</strong> wait for their moment. <strong>Weapons</strong>: more damage with combos, to foes above 70% or under 30% health, to foes whose Poise is broken, or at night. <strong>Shields and armor</strong>: less damage taken by day, while you are badly hurt or while you are unhurt, or a shield at the start of every fight. <strong>Rings, necklaces, artifacts and belts</strong>: a stronger answer, mana for every combo, health for every kill or every broken Poise, more damage to foes that carry a state.'),
  ('<strong>Grand enchantments</strong> have a name and a power no ordinary line has. One fits on an item of rare quality or better, beside its lines. A weapon, a piece of armor and a piece of jewelry can each carry one (a shield counts as armor, a belt and an artifact as jewelry). If you wear two of the same group, only the one that needs more Enchanting works. They cost 20 essence and 6 cut gems of the item''s tier and 1,500 gold per tier.', '<strong>Великі зачарування</strong> мають ім''я і силу, якої немає в жодного звичайного рядка. Одне вміщується на рідкісний предмет або кращий, поруч із його рядками. По одному можуть нести зброя, частина броні й прикраса (щит рахується як броня, пояс і артефакт як прикраси). Якщо на вас два з однієї групи, діє лише те, що потребує більшого рівня зачаровування. Ціна: 20 есенції й 6 огранених каменів рангу предмета та 1 500 золота за кожен ранг.', '<strong>Grand enchantments</strong> have a name and a power no ordinary line has. One fits on an item of rare quality or better, beside its lines. A weapon, a piece of armor and a piece of jewelry can each carry one (a shield counts as armor, a belt and an artifact as jewelry). If you wear two of the same group, only the one that needs more Enchanting works. They cost 20 essence and 6 cut gems of the item''s tier and 1,500 gold per tier.'),
  ('(Enhancement Center, ᚱ Runes tab): twenty-four runes, the whole old alphabet. Each is a letter and gives one stat (Uruz Strength, Raido Agility, Ansuz Intellect, Berkano Vitality, Thurisaz Attack, Algiz Armor, Sowilo Crit, Laguz Max HP, Hagalaz Lifesteal, Eihwaz Magic resistance, Kenaz Dexterity, Mannaz Spirit, Tiwaz Resolve, Gebo Accuracy, Isa Tenacity, Wunjo Healing power, Fehu Gold, Nauthiz less damage when you are badly hurt, Jera Health for kills, Perthro Crit damage, Ehwaz Dodge, Ingwaz Mana recovery, Othala Answers, Dagaz Combos).', '(Центр посилення, вкладка ᚱ «Руни»): двадцять чотири руни, уся давня абетка. Кожна є літерою і дає одну характеристику (Uruz сила, Raido спритність, Ansuz інтелект, Berkano живучість, Thurisaz атака, Algiz броня, Sowilo крит, Laguz макс. здоров''я, Hagalaz викрадення життя, Eihwaz опір магії, Kenaz вправність, Mannaz дух, Tiwaz рішучість, Gebo влучність, Isa стійкість, Wunjo сила лікування, Fehu золото, Nauthiz менше шкоди, коли ви тяжко поранені, Jera здоров''я за вбитих ворогів, Perthro критична шкода, Ehwaz ухилення, Ingwaz відновлення мани, Othala відповіді, Dagaz комбо).', '(Enhancement Center, ᚱ Runes tab): twenty-four runes, the whole old alphabet. Each is a letter and gives one stat (Uruz Strength, Raido Agility, Ansuz Intellect, Berkano Vitality, Thurisaz Attack, Algiz Armor, Sowilo Crit, Laguz Max HP, Hagalaz Lifesteal, Eihwaz Magic resistance, Kenaz Dexterity, Mannaz Spirit, Tiwaz Resolve, Gebo Accuracy, Isa Tenacity, Wunjo Healing power, Fehu Gold, Nauthiz less damage when you are badly hurt, Jera Health for kills, Perthro Crit damage, Ehwaz Dodge, Ingwaz Mana recovery, Othala Answers, Dagaz Combos).'),
  ('<strong>Rune words:</strong> three runes in one item, in the right order from the first socket to the third, can spell an old name. The item gains the power of that word on top of what its runes give. The weakest of the three runes decides how strong it is, and some powers only wake at rank III. The same word on two items works once. Eight words are written in the Runes tab. Eight more are secrets with a riddle, and the first hero of Thornvale to spell one is named for everyone.', '<strong>Рунні слова:</strong> три руни в одному предметі, у правильному порядку від першого гнізда до третього, можуть скласти давнє ім''я. Предмет дістає силу цього слова понад те, що дають самі руни. Наскільки воно сильне, вирішує найслабша з трьох рун, а деякі сили прокидаються лише з рангу III. Те саме слово на двох предметах діє один раз. Вісім слів записано на вкладці «Руни». Ще вісім є таємницями із загадкою, і ім''я першого героя Торнвейлу, який складе таке слово, почують усі.', '<strong>Rune words:</strong> three runes in one item, in the right order from the first socket to the third, can spell an old name. The item gains the power of that word on top of what its runes give. The weakest of the three runes decides how strong it is, and some powers only wake at rank III. The same word on two items works once. Eight words are written in the Runes tab. Eight more are secrets with a riddle, and the first hero of Thornvale to spell one is named for everyone.'),
  ('<strong>Sigils from two runes:</strong> two loose runes of rank II or better lock into one of eight Sigils that no node of the Thornweb holds.', '<strong>Сигіли з двох рун:</strong> дві вільні руни рангу II або кращі сплітаються в одну з восьми Сигіл, яких немає в жодному вузлі Тернової Мережі.', '<strong>Sigils from two runes:</strong> two loose runes of rank II or better lock into one of eight Sigils that no node of the Thornweb holds.'),
  ('★ Grand enchantments and rune words', '★ Великі зачарування й рунні слова', '★ Grand enchantments and rune words'),
  ('Grand enchantment', 'Велике зачарування', 'Grand enchantment'),
  ('What it does', 'Що дає', 'What it does'),
  ('Where it goes', 'На що накладають', 'Where it goes'),
  ('It starts with nothing and is full after {0} fights won while you wear it.', 'Починається з нічого й сягає повної сили, коли ви, маючи його на собі, виграєте стільки боїв: {0}.', 'It starts with nothing and is full after {0} fights won while you wear it.'),
  ('Rune word', 'Рунне слово', 'Rune word'),
  ('Runes, in this order', 'Руни, саме в такому порядку', 'Runes, in this order'),
  ('What it does at rank III', 'Що дає на ранзі III', 'What it does at rank III'),
  ('Once you spell a secret word, the Runes tab at the Enhancement Center shows its runes and its power. Jewelry here means rings, necklaces, artifacts and belts; armor means every piece of armor and shields.', 'Коли ви складете таємне слово, вкладка «Руни» в Центрі посилення покаже його руни й силу. Прикраси тут означають персні, намиста, артефакти й пояси, а броня означає всі частини броні та щити.', 'Once you spell a secret word, the Runes tab at the Enhancement Center shows its runes and its power. Jewelry here means rings, necklaces, artifacts and belts; armor means every piece of armor and shields.'),
  ('☠ Curses and bargains', '☠ Прокляття й угоди', '☠ Curses and bargains'),
  ('Odd things from the Junk Dealer''s cart can carry a <strong>curse</strong>. You find out after you have fought with the item on. The Enhancement Center lifts it for gold (Upgrades & repairs tab).', 'Дивні речі з воза Лахмітника можуть нести <strong>прокляття</strong>. Ви дізнаєтеся про нього, коли поб''єтеся з цим предметом на собі. Центр посилення зніме його за золото (вкладка «Покращення й ремонт»).', 'Odd things from the Junk Dealer''s cart can carry a <strong>curse</strong>. You find out after you have fought with the item on. The Enhancement Center lifts it for gold (Upgrades & repairs tab).'),
  ('Six of them are <strong>bargains</strong> (⚖): they take something and give something for it, for example more damage for a little of your health with every skill, or stronger nights for weaker days. Keep a bargain if it suits you. Higher-level items make bigger bargains.', 'Шість із них є <strong>угодами</strong> (⚖): вони щось беруть і щось за це дають, наприклад більше шкоди за трохи вашого здоров''я з кожним умінням або сильніші ночі за слабші дні. Лишіть угоду, якщо вона вам пасує. Що вищий рівень предмета, то більша угода.', 'Six of them are <strong>bargains</strong> (⚖): they take something and give something for it, for example more damage for a little of your health with every skill, or stronger nights for weaker days. Keep a bargain if it suits you. Higher-level items make bigger bargains.'),
  ('A weapon', 'Зброя', 'A weapon'),
  ('Armor or a shield', 'Броня або щит', 'Armor or a shield'),
  ('Jewelry or a belt', 'Прикраса або пояс', 'Jewelry or a belt'),
  ('{0} {1}: {2}. Lift it at the Enhancement Center ({3}g).', '{0} {1}: {2}. Зняти можна в Центрі посилення ({3} зол.).', '{0} {1}: {2}. Lift it at the Enhancement Center ({3}g).'),
  ('Combine 3 identical loose runes into the next rank (each rank about 2.2× stronger, up to {0}; rank N needs Runecrafting (N − 1) × 8). Refine without limit, +10% each. Set runes into gear here at the Enhancement Center: no socket on junk, 1 on common and uncommon gear, 2 on rare, 3 on epic and better. Three runes in the right order spell a rune word.', 'З''єднайте 3 однакові вільні руни в руну наступного рангу (кожен ранг приблизно в 2,2 раза сильніший, до {0}; ранг N потребує рунотворення (N − 1) × 8). Вдосконалюйте без обмежень, по +10%. Вставляйте руни в спорядження тут, у Центрі посилення: на мотлоху немає гнізд, на звичайному й незвичайному є 1, на рідкісному 2, на епічному й кращому 3. Три руни в правильному порядку складають рунне слово.', 'Combine 3 identical loose runes into the next rank (each rank about 2.2× stronger, up to {0}; rank N needs Runecrafting (N − 1) × 8). Refine without limit, +10% each. Set runes into gear here at the Enhancement Center: no socket on junk, 1 on common and uncommon gear, 2 on rare, 3 on epic and better. Three runes in the right order spell a rune word.'),
  ('The runes in it, in order', 'Руни в ньому, за порядком', 'The runes in it, in order'),
  ('In {0}', 'У предметі «{0}»', 'In {0}'),
  ('. Prising it out costs {0} gold.', '. Вийняти її коштує {0} золота.', '. Prising it out costs {0} gold.'),
  ('Rune words', 'Рунні слова', 'Rune words'),
  ('Every rune is a letter. Three of them in one item, in the right order from the first socket to the third, can spell an old name, and the item gains its power on top of what the runes give. The weakest rune decides how strong the word is: half at rank I, 80% at rank II, 110% at rank III, and 30% more with every rank after that. Some powers only wake at rank III. The same word on two items works once. Eight words are written here, eight more are secrets with a riddle: spell one and you will know it.', 'Кожна руна є літерою. Три руни в одному предметі, у правильному порядку від першого гнізда до третього, можуть скласти давнє ім''я, і предмет дістане його силу понад те, що дають руни. Наскільки слово сильне, вирішує найслабша руна: половина на ранзі I, 80% на ранзі II, 110% на ранзі III і ще 30% з кожним наступним рангом. Деякі сили прокидаються лише з рангу III. Те саме слово на двох предметах діє один раз. Вісім слів записано тут, ще вісім є таємницями із загадкою: складіть слово, і ви його знатимете.', 'Every rune is a letter. Three of them in one item, in the right order from the first socket to the third, can spell an old name, and the item gains its power on top of what the runes give. The weakest rune decides how strong the word is: half at rank I, 80% at rank II, 110% at rank III, and 30% more with every rank after that. Some powers only wake at rank III. The same word on two items works once. Eight words are written here, eight more are secrets with a riddle: spell one and you will know it.'),
  ('Rank III: {0}', 'Ранг III: {0}', 'Rank III: {0}'),
  ('First spelled by {0}', 'Першим склав герой {0}', 'First spelled by {0}'),
  ('Sigils from two runes', 'Сигіли з двох рун', 'Sigils from two runes'),
  ('Two loose runes of rank {0} or better lock into a Sigil that no node of the Thornweb holds. You keep it for good and put it into the sockets of your skills on the Skills page, like any other Sigil. The two runes are used up.', 'Дві вільні руни рангу {0} або кращі сплітаються в Сигілу, якої немає в жодному вузлі Тернової Мережі. Вона лишається у вас назавжди, і ви вставляєте її в гнізда вмінь на сторінці «Уміння», як і будь-яку іншу. Обидві руни витрачаються.', 'Two loose runes of rank {0} or better lock into a Sigil that no node of the Thornweb holds. You keep it for good and put it into the sockets of your skills on the Skills page, like any other Sigil. The two runes are used up.'),
  ('Each one costs', 'Кожна коштує', 'Each one costs'),
  ('✓ You know it', '✓ Ви її знаєте', '✓ You know it'),
  ('on a weapon', 'на зброю', 'on a weapon'),
  ('on armor or a shield', 'на броню або щит', 'on armor or a shield'),
  ('on a ring, necklace, artifact or belt', 'на перстень, намисто, артефакт або пояс', 'on a ring, necklace, artifact or belt'),
  ('Bind {0} and {1} into the {2}? Both runes are used up, the weakest loose ones that will do.', 'Сплести руни {0} і {1}? Вийде «{2}». Обидві руни буде витрачено: найслабші з вільних, які підходять.', 'Bind {0} and {1} into the {2}? Both runes are used up, the weakest loose ones that will do.'),
  ('You know the {0} now. Put it into a skill on the Skills page.', 'Тепер ви знаєте: «{0}». Вставте її в уміння на сторінці «Уміння».', 'You know the {0} now. Put it into a skill on the Skills page.'),
  ('Your runes spell a word: {0}!', 'Ваші руни складають слово: «{0}»!', 'Your runes spell a word: {0}!'),
  ('{0} of {1} found', 'знайдено {0} з {1}', '{0} of {1} found'),
  ('{0} of {1} known', 'відомо {0} з {1}', '{0} of {1} known'),
  ('Runecrafting {0}', 'Рунотворення {0}', 'Runecrafting {0}'),
  ('Bind', 'Сплести', 'Bind'),
  ('{0} Sigils are unlocked on the diamond ◆ nodes of the Thornweb (Skill tree tab), in the lands between two classes. Eight more are bound from two runes at the Enhancement Center.', '{0} Сигіли відкривають на ромбічних ◆ вузлах Тернової Мережі (вкладка «Дерево навичок»), у землях між двома класами. Ще вісім сплітають із двох рун у Центрі посилення.', '{0} Sigils are unlocked on the diamond ◆ nodes of the Thornweb (Skill tree tab), in the lands between two classes. Eight more are bound from two runes at the Enhancement Center.'),
  ('A grand enchantment', 'Велике зачарування', 'A grand enchantment'),
  ('A rune word', 'Рунне слово', 'A rune word'),
  ('Living magic', 'Жива магія', 'Living magic'),
  ('Fourteen living enchantments wait for their moment: more damage with combos, at night, or to a foe whose Poise is broken, less damage taken while you are badly hurt, health for every kill, mana for every combo. Find them at the Enhancement Center and, now and then, on loot.', 'Чотирнадцять живих зачарувань чекають на свою мить: більше шкоди від комбо, уночі чи по ворогові зі зламаною стійкою, менше отриманої шкоди, коли ви тяжко поранені, здоров''я за кожного вбитого ворога, мана за кожне комбо. Шукайте їх у Центрі посилення, а часом і на здобичі.', 'Fourteen living enchantments wait for their moment: more damage with combos, at night, or to a foe whose Poise is broken, less damage taken while you are badly hurt, health for every kill, mana for every combo. Find them at the Enhancement Center and, now and then, on loot.'),
  ('Nine grand enchantments with a name and a power no other line has. The Fifth Bell doubles every fifth hit, Last Breath keeps you standing once a fight, and Old Hunger grows with every fight you win. One fits on a weapon, one on armor and one on jewelry, on rare gear and better.', 'Дев''ять великих зачарувань з ім''ям і силою, якої немає в жодного іншого рядка. «П''ятий дзвін» подвоює кожен п''ятий удар, «Останній подих» раз на бій не дає вам упасти, а «Давній голод» росте з кожною перемогою. Одне вміщується на зброю, одне на броню й одне на прикрасу, на рідкісне спорядження й краще.', 'Nine grand enchantments with a name and a power no other line has. The Fifth Bell doubles every fifth hit, Last Breath keeps you standing once a fight, and Old Hunger grows with every fight you win. One fits on a weapon, one on armor and one on jewelry, on rare gear and better.'),
  ('The last eight runes are here, so the old alphabet is whole: 24 runes, and each one is a letter.', 'Останні вісім рун уже тут, тож давня абетка повна: 24 руни, і кожна з них є літерою.', 'The last eight runes are here, so the old alphabet is whole: 24 runes, and each one is a letter.'),
  ('Rune words: three runes in one item, in the right order, spell an old name and wake its power. Eight words are written at the Enhancement Center. Eight more are secrets with a riddle, and the first hero to spell one is named for everyone.', 'Рунні слова: три руни в одному предметі, у правильному порядку, складають давнє ім''я і будять його силу. Вісім слів записано в Центрі посилення. Ще вісім є таємницями із загадкою, і ім''я першого героя, який складе таке слово, почують усі.', 'Rune words: three runes in one item, in the right order, spell an old name and wake its power. Eight words are written at the Enhancement Center. Eight more are secrets with a riddle, and the first hero to spell one is named for everyone.'),
  ('Eight new Sigils that are not on the Thornweb. Bind them from two runes: Kindler makes a plain hit open a state, Closing does the opposite, Patience rewards a skill you save, Moon likes the night.', 'Вісім нових Сигіл, яких немає в Терновій Мережі. Сплетіть їх із двох рун: «Розпал» змушує простий удар відкривати стан, «Замикання» робить навпаки, «Терпіння» винагороджує вміння, яке ви приберегли, а «Місяць» любить ніч.', 'Eight new Sigils that are not on the Thornweb. Bind them from two runes: Kindler makes a plain hit open a state, Closing does the opposite, Patience rewards a skill you save, Moon likes the night.'),
  ('Six curses are bargains now: they take something and give something for it. Things from the Junk Dealer''s cart can carry them. Keep one or have it lifted.', 'Шість нових проклять є угодами: вони щось беруть і щось за це дають. Їх можуть нести речі з воза Лахмітника. Лишіть угоду собі або зніміть її.', 'Six curses are bargains now: they take something and give something for it. Things from the Junk Dealer''s cart can carry them. Keep one or have it lifted.'),
  ('The guide has new chapters about grand enchantments, rune words, curses and bargains.', 'У довіднику є нові розділи про великі зачарування, рунні слова, прокляття й угоди.', 'The guide has new chapters about grand enchantments, rune words, curses and bargains.'),
  ('{0} of your max HP', '{0} вашого макс. здоров''я', '{0} of your max HP'),
  ('Patience', 'Терпіння', 'Patience'),
  ('{0} stronger for every turn since you last used it, up to {1}', 'на {0} сильніше за кожен хід від останнього використання, до {1}', '{0} stronger for every turn since you last used it, up to {1}'),
  ('Moon', 'Місяць', 'Moon'),
  ('{0} stronger at night, 5% weaker by day', 'на {0} сильніше вночі, на 5% слабше вдень', '{0} stronger at night, 5% weaker by day'),
  ('a combo with it takes {0} more Poise', 'комбо з ним знімає на {0} більше стійки', 'a combo with it takes {0} more Poise'),
  ('ready again one turn sooner after this skill', 'готова на хід раніше після цього вміння', 'ready again one turn sooner after this skill'),
  ('Offence', 'Напад', 'Offence'),
  ('Living', 'Живі рядки', 'Living'),
  ('Fortune', 'Удача', 'Fortune'),
  ('Summons', 'Прикликані істоти', 'Summons'),
  ('Work', 'Робота', 'Work'),
  ('Combo damage', 'Шкода комбо', 'Combo damage'),
  ('Damage to healthy foes', 'Шкода по здорових ворогах', 'Damage to healthy foes'),
  ('Damage to dying foes', 'Шкода по ворогах при смерті', 'Damage to dying foes'),
  ('Damage to broken foes', 'Шкода по зламаних ворогах', 'Damage to broken foes'),
  ('Damage to foes with a state', 'Шкода по ворогах зі станом', 'Damage to foes with a state'),
  ('Damage at night', 'Шкода вночі', 'Damage at night'),
  ('Damage taken by day', 'Отримана шкода вдень', 'Damage taken by day'),
  ('Damage taken when hurt', 'Отримана шкода, коли поранені', 'Damage taken when hurt'),
  ('Damage taken at full health', 'Отримана шкода при повному здоров''ї', 'Damage taken at full health'),
  ('Shield at the start', 'Щит на початку бою', 'Shield at the start'),
  ('Answer power', 'Сила відповіді', 'Answer power'),
  ('Mana for every combo', 'Мана за кожне комбо', 'Mana for every combo'),
  ('Health for every kill', 'Здоров''я за вбитого ворога', 'Health for every kill'),
  ('Health for a broken Poise', 'Здоров''я за зламану стійку', 'Health for a broken Poise'),
  ('with every fifth hit', 'з кожним п''ятим ударом', 'with every fifth hit'),
  ('from the first blow that lands on you', 'від першого удару, що влучить у вас', 'from the first blow that lands on you'),
  ('when you break a foe''s Poise, your skills are ready again {0} turns sooner', 'коли ви ламаєте стійку ворога, ваші вміння готові раніше на стільки ходів: {0}', 'when you break a foe''s Poise, your skills are ready again {0} turns sooner'),
  ('once a fight, a killing blow leaves you standing with {0} of your max HP', 'раз на бій смертельний удар лишає вас на ногах із {0} макс. здоров''я', 'once a fight, a killing blow leaves you standing with {0} of your max HP'),
  ('your answer also shields you for {0} of your max HP', 'ваша відповідь ще й дає вам щит на {0} макс. здоров''я', 'your answer also shields you for {0} of your max HP'),
  ('your answer is {0} weaker', 'ваша відповідь на {0} слабша', 'your answer is {0} weaker'),
  ('{0} is the first hero of Thornvale to spell the {1}!', '{0} першим у Торнвейлі складає рунне слово: «{1}»!', '{0} is the first hero of Thornvale to spell the {1}!'),
  ('{0} should be down. Something they wear says no.', '{0} мав би впасти. Щось із його спорядження каже «ні».', '{0} should be down. Something they wear says no.'),
  ('Something in your {0} offers you a deal: {1}. {2} Keep it on, or lift it at the Smith.', 'Щось у предметі «{0}» пропонує вам угоду: «{1}». {2} Носіть далі або зніміть її в Центрі посилення.', 'Something in your {0} offers you a deal: {1}. {2} Keep it on, or lift it at the Smith.'),
  ('The Enhancement Center lays a grand enchantment on your {0}: {1}.', 'Центр посилення накладає велике зачарування на ваш предмет «{0}»: «{1}».', 'The Enhancement Center lays a grand enchantment on your {0}: {1}.'),
  ('The fifth blow of {0} rings out.', 'П''ятий удар дзвенить: б''є {0}.', 'The fifth blow of {0} rings out.'),
  ('Two runes lock into each other: you know the {0} now.', 'Дві руни сплелися: тепер ви знаєте «{0}».', 'Two runes lock into each other: you know the {0} now.'),
  ('Your runes spell a word: {0}. {1}', 'Ваші руни складають слово: «{0}». {1}', 'Your runes spell a word: {0}. {1}')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.34.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Error codes (12)
with t(k, uk, src) as (values
  ('e_grand_already', 'На предметі «{0}» вже є «{1}»', '{0} already carries {1}'),
  ('e_grand_does_not_fit', '«{0}» не підходить для предмета «{1}»', '{0} does not fit {1}'),
  ('e_grand_needs_level', '«{0}» потребує зачаровування {1} (у вас {2})', '{0} needs Enchanting {1} (you have {2})'),
  ('e_grand_needs_rare', 'Велике зачарування тримає лише рідкісне спорядження й краще', 'Only rare gear and better can carry a grand enchantment'),
  ('e_pick_grand', 'Виберіть велике зачарування', 'Pick a grand enchantment'),
  ('e_sigil_bind_level', '«{0}» потребує рунотворення {1} (у вас {2})', '{0} needs Runecrafting {1} (you have {2})'),
  ('e_sigil_bind_rune', 'Потрібна вільна руна {0} рангу {1} або кращого', 'You need a loose {0} rune of rank {1} or better'),
  ('e_sigil_known', 'Ви вже знаєте цю Сигілу', 'You know that Sigil already'),
  ('e_sigil_not_bound', 'Цю Сигілу не сплести з рун', 'That Sigil cannot be bound from runes'),
  ('e_sigil_not_unlocked', 'Ви ще не знаєте цієї Сигіли', 'You do not know that Sigil yet'),
  ('l_magic_fifth', 'П''ятий удар дзвенить.', 'The fifth blow rings out.'),
  ('l_magic_save', 'Ви мали б загинути. Щось на вас каже «ні»: ви стоїте, маючи {0} здоров''я.', 'You should be dead. Something you wear says no: you stand at {0} HP.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'code', t.k, t.uk, t.src, 'v0.34.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

-- Game content (130)
with t(k, uk, src) as (values
  ('The Fifth Bell', 'П''ятий дзвін', 'The Fifth Bell'),
  ('Four blows to find the tone. One to ring it.', 'Чотири удари, щоб знайти тон. Один, щоб задзвонити.', 'Four blows to find the tone. One to ring it.'),
  ('Red Harvest', 'Червоні жнива', 'Red Harvest'),
  ('It waits for the moment the knees give.', 'Чекає на мить, коли підгинаються коліна.', 'It waits for the moment the knees give.'),
  ('Old Hunger', 'Давній голод', 'Old Hunger'),
  ('It counts. It has always counted.', 'Він рахує. Він завжди рахував.', 'It counts. It has always counted.'),
  ('Last Breath', 'Останній подих', 'Last Breath'),
  ('One breath is sewn into the lining. It is not yours.', 'У підкладку зашито один подих. Він не ваш.', 'One breath is sewn into the lining. It is not yours.'),
  ('The First Stone', 'Перший камінь', 'The First Stone'),
  ('Whoever throws first finds out what it is made of.', 'Хто кине перший, той і дізнається, з чого вона зроблена.', 'Whoever throws first finds out what it is made of.'),
  ('Answering Briar', 'Терен, що відповідає', 'Answering Briar'),
  ('Strike it and it leans towards you.', 'Удар його, і він нахилиться до тебе.', 'Strike it and it leans towards you.'),
  ('Second Voice', 'Другий голос', 'Second Voice'),
  ('Hum into it. Wait. It hums back.', 'Наспівай у нього. Зачекай. Він наспіває у відповідь.', 'Hum into it. Wait. It hums back.'),
  ('Tide Stone', 'Камінь припливу', 'Tide Stone'),
  ('What goes out comes back in. Every time.', 'Що відпливло, те припливе. Щоразу.', 'What goes out comes back in. Every time.'),
  ('Twice-Rung Bell', 'Дзвін, що б''є двічі', 'Twice-Rung Bell'),
  ('The first ring is for them. The second is for anyone who thought it was over.', 'Перший удар для них. Другий для кожного, хто думав, що це кінець.', 'The first ring is for them. The second is for anyone who thought it was over.'),
  ('Word of the Sun', 'Слово Сонця', 'Word of the Sun'),
  ('Sol. It warms the hand that carved it.', 'Sol. Гріє руку, що його вирізала.', 'Sol. It warms the hand that carved it.'),
  ('Word of the Moon', 'Слово Місяця', 'Word of the Moon'),
  ('Man, the old name of the moon. Read it after dark.', 'Man, давнє ім''я місяця. Читати, коли стемніє.', 'Man, the old name of the moon. Read it after dark.'),
  ('Word of the Wolf', 'Слово Вовка', 'Word of the Wolf'),
  ('Ulf. It picks the one that limps.', 'Ulf. Вибирає того, хто кульгає.', 'Ulf. It picks the one that limps.'),
  ('Word of Fire', 'Слово Вогню', 'Word of Fire'),
  ('Eld. It only needs something that already smoulders.', 'Eld. Йому треба лише те, що вже тліє.', 'Eld. It only needs something that already smoulders.'),
  ('Word of the Bear', 'Слово Ведмедя', 'Word of the Bear'),
  ('Ber. Nobody has ever hurt one twice.', 'Ber. Ще ніхто не поранив його двічі.', 'Ber. Nobody has ever hurt one twice.'),
  ('Word of the Ash Tree', 'Слово Ясена', 'Word of the Ash Tree'),
  ('Ask. The first man was cut from it, and he stood.', 'Ask. З нього витесали першу людину, і вона встояла.', 'Ask. The first man was cut from it, and he stood.'),
  ('Word of the Healer', 'Слово Цілительки', 'Word of the Healer'),
  ('Eir. She sits on a hill and asks where it hurts.', 'Eir. Вона сидить на пагорбі й питає, де болить.', 'Eir. She sits on a hill and asks where it hurts.'),
  ('Word of Thought', 'Слово Думки', 'Word of Thought'),
  ('Hug. One raven of two. It is always back first.', 'Hug. Один ворон із двох. Завжди вертається першим.', 'Hug. One raven of two. It is always back first.'),
  ('Word of Thunder', 'Слово Грому', 'Word of Thunder'),
  ('The sky clears its throat.', 'Небо прокашлюється.', 'The sky clears its throat.'),
  ('Red beard, a cart with goats, a hammer that comes back. Carve the name the sky shouts. The thorn stands first.', 'Руда борода, віз із цапами, молот, що повертається. Виріж ім''я, яке вигукує небо. Першим стоїть шип.', 'Red beard, a cart with goats, a hammer that comes back. Carve the name the sky shouts. The thorn stands first.'),
  ('Word of the Serpent', 'Слово Змія', 'Word of the Serpent'),
  ('It was under the water the whole time.', 'Він увесь цей час був під водою.', 'It was under the water the whole time.'),
  ('It lies around the whole world and holds its own tail. The North has a plain word for it, the one it uses for a worm.', 'Лежить довкола цілого світу й тримає власний хвіст. На Півночі для нього є просте слово, те саме, що й для хробака.', 'It lies around the whole world and holds its own tail. The North has a plain word for it, the one it uses for a worm.'),
  ('Word of the Trickster', 'Слово Шахрая', 'Word of the Trickster'),
  ('It was a different word a moment ago.', 'Мить тому це було інше слово.', 'It was a different word a moment ago.'),
  ('Father of the wolf, and of the lie. Cut the end off his name. He would have done it to yours.', 'Батько вовка й батько брехні. Відріж кінець його імені. Він би з твоїм зробив те саме.', 'Father of the wolf, and of the lie. Cut the end off his name. He would have done it to yours.'),
  ('Word of the Oath-Hand', 'Слово Руки клятви', 'Word of the Oath-Hand'),
  ('A promise with teeth marks in it.', 'Обіцянка зі слідами зубів.', 'A promise with teeth marks in it.'),
  ('He put his hand into the wolf''s mouth and left it there to keep his word. Ice stands in the middle of his name.', 'Він поклав руку вовкові в пащу й лишив її там, щоб дотримати слова. Посеред його імені стоїть лід.', 'He put his hand into the wolf''s mouth and left it there to keep his word. Ice stands in the middle of his name.'),
  ('Word of the Net', 'Слово Сіті', 'Word of the Net'),
  ('The knots are wet, and they hold.', 'Вузли мокрі, і вони тримають.', 'The knots are wet, and they hold.'),
  ('Her net takes sailors, and her hall under the waves is full. A road leads down to her. Need waits at the end of it.', 'Її сіть ловить моряків, і зала під хвилями повна. До неї веде дорога. В кінці чекає нужда.', 'Her net takes sailors, and her hall under the waves is full. A road leads down to her. Need waits at the end of it.'),
  ('Word of the Two-Faced', 'Слово Дволикої', 'Word of the Two-Faced'),
  ('One half of it is warm.', 'Одна половина тепла.', 'One half of it is warm.'),
  ('Half her face is alive. Hail falls at her door, and nobody rides out again.', 'Пів її обличчя живе. Біля її дверей падає град, і жоден кінь не вивозить звідти вершника.', 'Half her face is alive. Hail falls at her door, and nobody rides out again.'),
  ('Word of the Eldest', 'Слово Найстаршої', 'Word of the Eldest'),
  ('She has already said it.', 'Вона вже це сказала.', 'She has already said it.'),
  ('Three sisters sit by a well. The eldest only tells what has happened. In her name the day comes last.', 'Три сестри сидять біля криниці. Найстарша розповідає лише те, що вже сталося. В її імені день приходить останнім.', 'Three sisters sit by a well. The eldest only tells what has happened. In her name the day comes last.'),
  ('Word of Memory', 'Слово Пам''яті', 'Word of Memory'),
  ('It came back. It took a while.', 'Вона повернулася. Не одразу.', 'It came back. It took a while.'),
  ('Two ravens fly out every morning. One is Thought, and you know how to write it. The old man fears more for the other.', 'Щоранку вилітають два ворони. Один із них Думка, і ви знаєте, як його записати. За другого старий боїться більше.', 'Two ravens fly out every morning. One is Thought, and you know how to write it. The old man fears more for the other.'),
  ('Fehu', 'Феху', 'Fehu'),
  ('Nauthiz', 'Наутіз', 'Nauthiz'),
  ('Jera', 'Єра', 'Jera'),
  ('Perthro', 'Пертро', 'Perthro'),
  ('Ehwaz', 'Еваз', 'Ehwaz'),
  ('Ingwaz', 'Інгваз', 'Ingwaz'),
  ('Othala', 'Отала', 'Othala'),
  ('Dagaz', 'Дагаз', 'Dagaz'),
  ('Gold from fights', 'Золото з боїв', 'Gold from fights'),
  ('Damage taken under 35% health', 'Отримана шкода, коли менш ніж 35% здоров''я', 'Damage taken under 35% health'),
  ('Health for every kill', 'Здоров''я за вбитого ворога', 'Health for every kill'),
  ('Crit damage', 'Критична шкода', 'Crit damage'),
  ('Mana recovery', 'Відновлення мани', 'Mana recovery'),
  ('Answer power', 'Сила відповіді', 'Answer power'),
  ('Combo damage', 'Шкода комбо', 'Combo damage'),
  ('wild ox', 'дикий бик', 'wild ox'),
  ('road', 'дорога', 'road'),
  ('word', 'слово', 'word'),
  ('birch', 'береза', 'birch'),
  ('thorn', 'шип', 'thorn'),
  ('elk', 'лось', 'elk'),
  ('sun', 'сонце', 'sun'),
  ('water', 'вода', 'water'),
  ('hail', 'град', 'hail'),
  ('yew', 'тис', 'yew'),
  ('torch', 'смолоскип', 'torch'),
  ('man', 'людина', 'man'),
  ('guiding star', 'провідна зоря', 'guiding star'),
  ('gift', 'дар', 'gift'),
  ('ice', 'лід', 'ice'),
  ('joy', 'радість', 'joy'),
  ('cattle', 'худоба', 'cattle'),
  ('need', 'нужда', 'need'),
  ('harvest', 'жнива', 'harvest'),
  ('dice cup', 'кубок для костей', 'dice cup'),
  ('horse', 'кінь', 'horse'),
  ('seed', 'зерно', 'seed'),
  ('home', 'дім', 'home'),
  ('day', 'день', 'day'),
  ('Breaker Sigil', 'Сигіла Зламу', 'Breaker Sigil'),
  ('A combo with this skill takes 2 more Poise from the foe.', 'Комбо з цим умінням знімає з ворога на 2 більше стійки.', 'A combo with this skill takes 2 more Poise from the foe.'),
  ('Patience Sigil', 'Сигіла Терпіння', 'Patience Sigil'),
  ('The skill is 5% stronger for every turn since you last used it, up to 40%.', 'Уміння на 5% сильніше за кожен хід від останнього використання, до 40%.', 'The skill is 5% stronger for every turn since you last used it, up to 40%.'),
  ('Kindler Sigil', 'Сигіла Розпалу', 'Kindler Sigil'),
  ('The skill opens the combo state of its damage type instead of cashing one in. It hits 10% weaker.', 'Уміння відкриває стан свого типу шкоди замість того, щоб розряджати. Б''є на 10% слабше.', 'The skill opens the combo state of its damage type instead of cashing one in. It hits 10% weaker.'),
  ('Closing Sigil', 'Сигіла Замикання', 'Closing Sigil'),
  ('The skill opens no combo state any more. It cashes in what is open.', 'Уміння більше не відкриває станів. Воно розряджає те, що відкрито.', 'The skill opens no combo state any more. It cashes in what is open.'),
  ('Reaper Sigil', 'Сигіла Женця', 'Reaper Sigil'),
  ('The skill hits 50% harder when the foe is under 30% health and 10% weaker before that.', 'Уміння б''є на 50% сильніше, коли у ворога менш ніж 30% здоров''я, і на 10% слабше до того.', 'The skill hits 50% harder when the foe is under 30% health and 10% weaker before that.'),
  ('Blood Sigil', 'Сигіла Крові', 'Blood Sigil'),
  ('The skill costs no mana. It takes 4% of your max health instead.', 'Уміння не потребує мани. Натомість воно забирає 4% вашого макс. здоров''я.', 'The skill costs no mana. It takes 4% of your max health instead.'),
  ('Moon Sigil', 'Сигіла Місяця', 'Moon Sigil'),
  ('The skill is 20% stronger at night and 5% weaker by day.', 'Уміння на 20% сильніше вночі й на 5% слабше вдень.', 'The skill is 20% stronger at night and 5% weaker by day.'),
  ('Bell Sigil', 'Сигіла Дзвону', 'Bell Sigil'),
  ('After this skill your answer is ready again one turn sooner.', 'Після цього вміння ваша відповідь готова на хід раніше.', 'After this skill your answer is ready again one turn sooner.'),
  ('Skills that hit, heal or shield', 'Уміння, що б''ють, лікують або дають щит', 'Skills that hit, heal or shield'),
  ('Damage skills that open no combo state', 'Уміння зі шкодою, що не відкривають станів для комбо', 'Damage skills that open no combo state'),
  ('Damage skills that open a combo state', 'Уміння зі шкодою, що відкривають стан для комбо', 'Damage skills that open a combo state'),
  ('Skills that cost mana', 'Уміння, що потребують мани', 'Skills that cost mana'),
  ('Any skill', 'Будь-яке вміння', 'Any skill'),
  ('Bargain of the Red Thirst', 'Угода Червоної спраги', 'Bargain of the Red Thirst'),
  ('It pays well. It drinks first.', 'Платить добре. П''є перша.', 'It pays well. It drinks first.'),
  ('Bargain of the Dark Moon', 'Угода Темного місяця', 'Bargain of the Dark Moon'),
  ('It sleeps all day and wants you to sleep too.', 'Спить цілий день і хоче, щоб спали й ви.', 'It sleeps all day and wants you to sleep too.'),
  ('Bargain of Glass', 'Скляна угода', 'Bargain of Glass'),
  ('It made you sharp. It did not say what sharp things do when they fall.', 'Зробила вас гострим. Не сказала, що буває з гострим, коли воно падає.', 'It made you sharp. It did not say what sharp things do when they fall.'),
  ('Bargain of the Miser', 'Угода Скнари', 'Bargain of the Miser'),
  ('Your purse grows. Your ribs start to show.', 'Гаманець товщає. Ребра починають проступати.', 'Your purse grows. Your ribs start to show.'),
  ('Bargain of the Mute Bell', 'Угода Німого дзвону', 'Bargain of the Mute Bell'),
  ('It asked for your answers and gave you better questions.', 'Забрала ваші відповіді й дала кращі запитання.', 'It asked for your answers and gave you better questions.'),
  ('Bargain of the Slow Heart', 'Угода Повільного серця', 'Bargain of the Slow Heart'),
  ('It beats once, and thinks about it. Later it does not stop.', 'Б''ється раз і думає про це. Згодом уже не спиняється.', 'It beats once, and thinks about it. Later it does not stop.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'content', t.k, t.uk, t.src, 'v0.34.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
