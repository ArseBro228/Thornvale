-- v0.27.6: the battle for the land lasts 120 rounds, and tavern companions fight in live PvP and siege battles.
-- Re-runnable. Needs 0207.
--
-- Arsen (2026-12-16, after the 9-against-9 siege test): companions must take part in battles, and the siege turn
-- limit goes from 30 to at least 120.
--
-- 1) Rounds: duels in the ring keep 30 (pvp_live_rounds); a battle for the land has siege_live_rounds() = 120.
--    With four times the rounds, a battle fought on instinct is now played in slices of about two seconds:
--    pvp_begin stops after a slice and marks the fight 'resume', and the next settle (any player's refresh, or the
--    once-a-minute cron) carries on. That keeps every call far under the 8 s request limit.
-- 2) Companions: the active tavern companions of a hero join their hero in a live fight, next to class pets and
--    summons. Each strikes with its share of the hero's attack, as in hunts. Healers among them mend their hero
--    each turn. Like pets, they cannot be struck.

create or replace function public.siege_live_rounds() returns int language sql immutable as $$ select 120 $$;

create or replace function public.pvp_rounds_of(p public.pvp_fights) returns int
language sql immutable set search_path = public as $$
  select case when p.siege_id is not null then public.siege_live_rounds() else public.pvp_live_rounds() end
$$;
revoke all on function public.pvp_rounds_of(public.pvp_fights) from public, anon, authenticated;

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;       -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- 1) The round limit of each fight.
select pg_temp.patch('public.pvp_time_up(public.pvp_fights)'::regprocedure, 'public.pvp_live_rounds()', 'public.pvp_rounds_of(p)');
select pg_temp.patch('public.siege_field_end(public.pvp_fights,text)'::regprocedure, 'public.pvp_live_rounds()', 'public.pvp_rounds_of(p)');
select pg_temp.patch('public.pvp_finish_v0204(public.pvp_fights,text)'::regprocedure, 'public.pvp_live_rounds()', 'public.pvp_rounds_of(p)');
select pg_temp.patch('public.pvp_live_json(public.pvp_fights,uuid)'::regprocedure, 'public.pvp_live_rounds()', 'public.pvp_rounds_of(p)');
select pg_temp.patch('public.pvp_begin(public.pvp_fights,timestamp with time zone)'::regprocedure, 'public.pvp_live_rounds()', 'public.pvp_rounds_of(p)');

-- Slices: pvp_begin plays at most ~2 s of server turns per call in a battle for the land.
select pg_temp.patch('public.pvp_begin(public.pvp_fights,timestamp with time zone)'::regprocedure,
  $a$  sw int; cds jsonb;
begin$a$,
  $b$  sw int; cds jsonb; t0 timestamptz := clock_timestamp();  /* v0276 */
begin$b$);
select pg_temp.patch('public.pvp_begin(public.pvp_fights,timestamp with time zone)'::regprocedure,
  $a$    exit when p.status <> 'active';
    pos := (p.state ->> 'pos')::int; rnd := (p.state ->> 'round')::int;$a$,
  $b$    exit when p.status <> 'active';
    if p.siege_id is not null and clock_timestamp() - t0 > interval '2 seconds' then  /* v0276: carry on at the next settle */
      p.state := p.state || jsonb_build_object('resume', true, 'actor', null);
      p.turn_ends_at := now();
      return p;
    end if;
    pos := (p.state ->> 'pos')::int; rnd := (p.state ->> 'round')::int;$b$);

-- A fight left to resume carries on instead of counting a missed turn.
select pg_temp.patch('public.pvp_timeout(public.pvp_fights)'::regprocedure,
  $a$begin
  afk := public.pvp_fn(f, 'afk')::int + 1;$a$,
  $b$begin
  if coalesce((p.state ->> 'resume')::boolean, false) then  /* v0276 */
    p.state := p.state - 'resume';
    return public.pvp_begin(p, now());
  end if;
  afk := public.pvp_fn(f, 'afk')::int + 1;$b$);

-- One settle call stops after ~3 s too (the cron or the next refresh goes on from there).
select pg_temp.patch('public.pvp_settle(bigint)'::regprocedure,
  $a$declare p public.pvp_fights; changed boolean := false;$a$,
  $b$declare p public.pvp_fights; changed boolean := false; t0 timestamptz := clock_timestamp();  /* v0276 */$b$);
select pg_temp.patch('public.pvp_settle(bigint)'::regprocedure,
  $a$    exit when p.status <> 'active' or p.turn_ends_at is null or p.turn_ends_at > now();$a$,
  $b$    exit when p.status <> 'active' or p.turn_ends_at is null or p.turn_ends_at > now() or clock_timestamp() - t0 > interval '3 seconds';$b$);

-- 2) Tavern companions in live fights.
select pg_temp.patch('public.pvp_fighter_live(uuid,text)'::regprocedure,
  $a$  f := f || jsonb_build_object('role', c.role, 'web', public.web_dmg(cid));   /* v0186 */$a$,
  $b$  f := f || jsonb_build_object('role', c.role, 'web', public.web_dmg(cid));   /* v0186 */
  -- v0276: the hero's active tavern companions fight beside them.
  f := f || jsonb_build_object('pets', coalesce(f -> 'pets', '[]'::jsonb)
         || public.hired_pets(cid, (select to_jsonb(s) from public.char_stats(cid) s)));$b$);

select pg_temp.patch('public.pvp_turn_over_v0170(public.pvp_fights,integer)'::regprocedure,
  $a$      if x ? 'turns' then$a$,
  $b$      if p.status = 'active' and coalesce((x ->> 'heal')::numeric, 0) > 0
         and public.pvp_fn(p.state -> 'f' -> i, 'hp') < public.pvp_fn(p.state -> 'f' -> i, 'max') then  /* v0276 healer companions */
        p := public.pvp_heal(p, i, (x ->> 'heal')::numeric);
        if public.pvp_fn(p.state -> 'f' -> i, 'last_heal') > 0 then
          p := public.pvp_say(p, f ->> 'side', format('%s''s %s mends them for %s HP.', f ->> 'name', x ->> 'name',
                 public.pvp_fn(p.state -> 'f' -> i, 'last_heal')::int));
        end if;
      end if;
      if x ? 'turns' then$b$);

-- ---- Ukrainian (written by scripts/l10n0208/gen.mjs) ----
-- Interface, patch notes and journal lines (8)
with t(k, uk, src) as (values
  ('A longer field', 'Довше поле бою', 'A longer field'),
  ('The battle for the land lasts up to 120 rounds instead of 30 (duels in the ring keep 30). Long stretches played by the server are fought in short slices, so the battle never stalls the game.', 'Битва за землю тепер триває до 120 раундів замість 30 (поєдинки на арені лишаються по 30). Довгі відрізки, які грає сервер, розбито на короткі частини, тож битва ніколи не гальмує гру.', 'The battle for the land lasts up to 120 rounds instead of 30 (duels in the ring keep 30). Long stretches played by the server are fought in short slices, so the battle never stalls the game.'),
  ('Tavern companions now fight in the ring and in the battle for the land: your active companions strike after your turn with their share of your attack, and healer companions mend you. Like pets and summons, they cannot be struck.', 'Супутники з таверни тепер бʼються на арені й у битві за землю: ваші активні супутники бʼють після вашого ходу своєю часткою вашої атаки, а супутники-цілителі лікують вас. Як улюбленців і викликаних істот, їх не можна вразити.', 'Tavern companions now fight in the ring and in the battle for the land: your active companions strike after your turn with their share of your attack, and healer companions mend you. Like pets and summons, they cannot be struck.'),
  ('Phones: the live battle screen scrolls as one column, so on your turn the list of fighters stays in view above your skills instead of shrinking to a sliver.', 'Телефони: екран живої битви тепер прокручується однією колонкою, тож під час вашого ходу список бійців лишається на виду над уміннями, а не стискається у вузьку смужку.', 'Phones: the live battle screen scrolls as one column, so on your turn the list of fighters stays in view above your skills instead of shrinking to a sliver.'),
  ('A fight lasts at most <strong>30 rounds</strong> (a battle for the land, 120). After that the side with the larger share of its health left wins; exactly equal is a draw.', 'Бій триває щонайбільше <strong>30 раундів</strong> (битва за землю — 120). Після цього перемагає бік, у якого лишилася більша частка здоровʼя; точна рівність — нічия.', 'A fight lasts at most <strong>30 rounds</strong> (a battle for the land, 120). After that the side with the larger share of its health left wins; exactly equal is a draw.'),
  ('Your class pet, your summons and your <strong>active tavern companions</strong> fight beside you: each strikes with its share of your attack after your turn, and healer companions mend you. They cannot be struck.', 'Улюбленець вашого класу, ваші викликані істоти та ваші <strong>активні супутники з таверни</strong> бʼються поруч із вами: кожен бʼє своєю часткою вашої атаки після вашого ходу, а супутники-цілителі лікують вас. Їх не можна вразити.', 'Your class pet, your summons and your <strong>active tavern companions</strong> fight beside you: each strikes with its share of your attack after your turn, and healer companions mend you. They cannot be struck.'),
  ('<strong>Who wins.</strong> The side with someone left standing. After 120 rounds (duels in the ring stop at 30), the side with the larger share of its HP left holds the field. A draw means the defenders hold. If no besieger stands in the land when the muster ends, the defenders win; if nobody defends, the land falls at once.', '<strong>Хто перемагає.</strong> Бік, у якого хтось лишився на ногах. Після 120 раундів (поєдинки на арені закінчуються на 30) поле тримає бік, у якого лишилася більша частка здоровʼя. Нічия означає, що захисники встояли. Якщо після збору в землі немає жодного облогувальника, перемагають захисники; якщо ніхто не захищає, земля падає одразу.', '<strong>Who wins.</strong> The side with someone left standing. After 120 rounds (duels in the ring stop at 30), the side with the larger share of its HP left holds the field. A draw means the defenders hold. If no besieger stands in the land when the muster ends, the defenders win; if nobody defends, the land falls at once.'),
  ('{0}''s {1} mends them for {2} HP.', '{1} ({0}) лікує на {2} здоровʼя.', '{0}''s {1} mends them for {2} HP.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.27.6 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
