-- v0.27.5: heals and shields on garrison companies and siege engines scale like on a hero. Re-runnable. Needs 0206.
--
-- Found in a 9-against-9 siege test (2026-12-16): a healer's or bard's party heal and shield is a share of each
-- target's max HP. Garrison companies (a castle company had 49,000 HP) and ballistae (19,700 HP) are far bigger
-- than any hero, so one party shield gave a castle company ~5,000 shield, stacking every cast: at the end of the
-- battle the castle company carried a 37,000 shield and the defenders' ballistae soaked every bolt.
-- Now aid on a company or an engine is worked out from the biggest standing hero on its side (or its own max
-- HP when that is smaller). Heroes are not changed.

create or replace function public.pvp_aid_max(p public.pvp_fights, i int) returns numeric
language sql immutable set search_path = public as $$
  select case when (p.state -> 'f' -> i ->> 'company') is null then public.pvp_fn(p.state -> 'f' -> i, 'max')
    else least(public.pvp_fn(p.state -> 'f' -> i, 'max'),
               coalesce((select max(public.pvp_fn(x, 'max')) from jsonb_array_elements(p.state -> 'f') x
                          where x ->> 'side' = p.state -> 'f' -> i ->> 'side' and (x ->> 'company') is null),
                        public.pvp_fn(p.state -> 'f' -> i, 'max'))) end
$$;
revoke all on function public.pvp_aid_max(public.pvp_fights, int) from public, anon, authenticated;

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;       -- already patched
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- Heals (skills, songs and potions all go through pvp_heal).
select pg_temp.patch('public.pvp_heal(public.pvp_fights,integer,numeric)'::regprocedure,
  $a$round(public.pvp_fn(f, 'max') * pct * public.pvp_heal_scale())$a$,
  $b$round(public.pvp_aid_max(p, i) * pct * public.pvp_heal_scale())  /* v0275 */$b$);

-- Shields from skills.
select pg_temp.patch('public.pvp_use_skill_v0170(public.pvp_fights,integer,integer,public.skills)'::regprocedure,
  $a$sh := round(public.pvp_fn(al, 'max') * sk.shield_pct * hp_mult * public.pvp_heal_scale())::int;$a$,
  $b$sh := round(public.pvp_aid_max(p, j) * sk.shield_pct * hp_mult * public.pvp_heal_scale())::int;  /* v0275 */$b$);

-- Shields from class mechanics (songs, reactions).
select pg_temp.patch('public.cm_apply_p(public.pvp_fights,integer,integer,jsonb)'::regprocedure,
  $a$+ round(public.pvp_fn(p.state -> 'f' -> j, 'max') * (x ->> 'p')::numeric * hpm * public.pvp_heal_scale())$a$,
  $b$+ round(public.pvp_aid_max(p, j) * (x ->> 'p')::numeric * hpm * public.pvp_heal_scale())  /* v0275 */$b$);

-- Night prowlers leave alone the heroes of both guilds standing in a land whose assault is open. Before, a night
-- ambush during the assault put a hero in a fight, and a hero in a fight is not called to the battle for the land.
select pg_temp.patch('public.night_watch(uuid)'::regprocedure,
  $a$  if c.prowl_at is null then
    if public.world_night(now()) then$a$,
  $b$  if exists (select 1 from public.sieges s join public.zones zz on zz.region = s.region  /* v0275 */
              where zz.id = c.location and s.status = 'pending' and s.starts_at <= now()
                and public.guild_of(cid) is not null
                and (s.attacker = public.guild_of(cid) or (s.defender_kind = 'guild' and s.defender_ref = public.guild_of(cid)::text))) then
    if c.prowl_at is not null then update public.characters set prowl_at = null where id = cid; end if;
    return;
  end if;
  if c.prowl_at is null then
    if public.world_night(now()) then$b$);

-- The battle report counted ballistae and caught beasts as garrison soldiers ("25 of 28 soldiers left standing"
-- with 22 soldiers in the garrison). Engines are no longer counted as soldiers.
select pg_temp.patch('public.siege_field_end(public.pvp_fights,text)'::regprocedure,
  $a$      sold_n := sold_n + public.pvp_fn(fx, 'men')::int; sold_left := sold_left + left_n;$a$,
  $b$      if (fx ->> 'engine') is null then  /* v0275 engines are not garrison soldiers */
        sold_n := sold_n + public.pvp_fn(fx, 'men')::int; sold_left := sold_left + left_n;
      end if;$b$);

-- ---- Ukrainian (written by scripts/l10n0207/gen.mjs) ----
-- Interface, patch notes and journal lines (6)
with t(k, uk, src) as (values
  ('Shields on the field', 'Щити на полі бою', 'Shields on the field'),
  ('Sieges: a healer''s or bard''s party heal and shield was a share of each target''s max HP, so garrison companies and ballistae (far bigger than any hero) got huge shields that stacked every cast. Aid on them now counts from the biggest hero on their side.', 'Облоги: зцілення і щит цілителя чи барда для всього загону рахувалися як частка найбільшого здоровʼя кожної цілі, тож загони гарнізону й балісти (набагато більші за будь-якого героя) отримували величезні щити, що накопичувалися з кожним закляттям. Тепер допомога їм рахується від найбільшого героя їхнього боку.', 'Sieges: a healer''s or bard''s party heal and shield was a share of each target''s max HP, so garrison companies and ballistae (far bigger than any hero) got huge shields that stacked every cast. Aid on them now counts from the biggest hero on their side.'),
  ('Sieges: night prowlers no longer ambush the heroes of the two guilds in a land whose assault is open. Before, a hero caught in a night fight was left out of the battle for the land.', 'Облоги: нічні хижаки більше не нападають на героїв обох гільдій у землі, де йде штурм. Раніше герой, якого застав нічний бій, не потрапляв до битви за землю.', 'Sieges: night prowlers no longer ambush the heroes of the two guilds in a land whose assault is open. Before, a hero caught in a night fight was left out of the battle for the land.'),
  ('The battle report no longer counts ballistae and caught beasts as garrison soldiers.', 'Звіт про битву більше не рахує балісти й спійманих звірів як солдатів гарнізону.', 'The battle report no longer counts ballistae and caught beasts as garrison soldiers.'),
  ('On a wide screen the siege panel on the map stops above the chat and scrolls, instead of hiding under it.', 'На широкому екрані панель облоги на мапі тепер закінчується над чатом і прокручується, а не ховається під ним.', 'On a wide screen the siege panel on the map stops above the chat and scrolls, instead of hiding under it.'),
  ('On phones the assault buttons come right under the garrison bar, and the list of who will fight folds away until the walls fall.', 'На телефонах кнопки штурму тепер одразу під смугою гарнізону, а список тих, хто битиметься, згорнуто, доки не впадуть стіни.', 'On phones the assault buttons come right under the garrison bar, and the list of who will fight folds away until the walls fall.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.27.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
