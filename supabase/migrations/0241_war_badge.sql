-- v0.33.3: the war badge and the war layer on the map, stage 5 (client part) of the war and diplomacy design
-- (Arsen, 2026-12-21). Re-runnable.
--
-- * pulse() gets a 'war' stamp: it changes when one of our guild's wars changes (opens, peace offered, score) or a
--   siege by or against our guild is declared or decided, so the top bar's war badge reloads only then.
-- * war_state() lists the pending sieges by and against our guild, for the badge's countdown.

create function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;   -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- A short text that changes whenever our guild's wars or sieges change.
create or replace function public.war_stamp(p_char uuid) returns text
language plpgsql stable security definer set search_path = public as $$
declare gid uuid;
begin
  select guild_id into gid from public.guild_members where character_id = p_char;
  if gid is null then return '-'; end if;
  return concat_ws('|',
    (select coalesce(string_agg(concat_ws(':', w.id, w.status, coalesce(w.peace_from::text, '-'), w.score_a, w.score_d), ',' order by w.id), '-')
       from public.guild_wars w
      where w.status <> 'ended' and exists (select 1 from public.war_sides s where s.war_id = w.id and s.guild_id = gid)),
    (select coalesce(string_agg(concat_ws(':', s.id, s.status, coalesce(s.battle ->> 'pvp_id', '-')), ',' order by s.id), '-')
       from public.sieges s
      where s.status = 'pending' and (s.attacker = gid or (s.defender_kind = 'guild' and s.defender_ref = gid::text))));
end $$;

select pg_temp.patch('public.pulse()'::regprocedure,
  $a$    'ground', (select concat_ws(':', count(*), coalesce(max(g.id), 0)) from public.ground_items g$a$,
  $b$    'war', public.war_stamp(c.id),   /* v0241 */
    'ground', (select concat_ws(':', count(*), coalesce(max(g.id), 0)) from public.ground_items g$b$);

select pg_temp.patch('public.war_state()'::regprocedure,
  $a$    'truces', (select coalesce(jsonb_agg(jsonb_build_object('guild', x.id, 'name', x.name, 'tag', x.tag, 'until', t.until) order by t.until), '[]'::jsonb)$a$,
  $b$    'sieges', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'region', s.region, 'land', r.name,   /* v0241 */
                  'attacking', s.attacker = gid, 'ends_at', s.ends_at, 'battle_at', s.battle_at,
                  'live', coalesce((s.battle ->> 'live')::boolean, false)) order by s.ends_at), '[]'::jsonb)
                 from public.sieges s join public.regions r on r.id = s.region
                where s.status = 'pending' and (s.attacker = gid or (s.defender_kind = 'guild' and s.defender_ref = gid::text))),
    'truces', (select coalesce(jsonb_agg(jsonb_build_object('guild', x.id, 'name', x.name, 'tag', x.tag, 'until', t.until) order by t.until), '[]'::jsonb)$b$);

revoke all on function public.war_stamp(uuid) from public, anon, authenticated;

-- ---- Ukrainian (written by scripts/l10n0241/gen.mjs) ----
-- Interface, patch notes and journal lines (12)
with t(k, uk, src) as (values
  ('<strong>Keeping watch:</strong> while your guild is at war, a badge beside your name counts down to the next thing that matters (a war opening, a siege''s battle) and opens the Guild tab. On the World map, lands of guilds you fight are ringed in red, your allies'' in blue, and the lands your wars claim carry a ⚑ flag.', '<strong>Пильність:</strong> поки ваша гільдія воює, значок біля вашого імені відлічує час до наступної важливої події (початку війни, битви облоги) і відкриває вкладку Гільдії. На мапі світу землі гільдій, з якими ви воюєте, обведено червоним, землі союзників — синім, а землі, на які претендують ваші війни, позначено прапорцем ⚑.', '<strong>Keeping watch:</strong> while your guild is at war, a badge beside your name counts down to the next thing that matters (a war opening, a siege''s battle) and opens the Guild tab. On the World map, lands of guilds you fight are ringed in red, your allies'' in blue, and the lands your wars claim carry a ⚑ flag.'),
  ('Battle for {0}', 'Битва за {0}', 'Battle for {0}'),
  ('The battle for the land is being fought', 'Іде битва за землю', 'The battle for the land is being fought'),
  ('Siege of {0} {1}', 'Облога {0} {1}', 'Siege of {0} {1}'),
  ('Our siege: the battle for the land begins when the countdown ends', 'Наша облога: битва за землю почнеться, коли скінчиться відлік', 'Our siege: the battle for the land begins when the countdown ends'),
  ('Our land is besieged: the battle begins when the countdown ends', 'Нашу землю обложено: битва почнеться, коли скінчиться відлік', 'Our land is besieged: the battle begins when the countdown ends'),
  ('Mobilising {0}', 'Мобілізація {0}', 'Mobilising {0}'),
  ('A war of our guild opens when the countdown ends', 'Війна нашої гільдії почнеться, коли скінчиться відлік', 'A war of our guild opens when the countdown ends'),
  ('Our guild is at war', 'Наша гільдія воює', 'Our guild is at war'),
  ('War badge and war map', 'Значок війни та мапа війни', 'War badge and war map'),
  ('A war badge beside your hero''s name: while your guild is at war it counts down to the next thing that matters (a war opening, the battle of a siege by or against your guild) and opens the Guild tab. It updates with the game''s heartbeat, with no extra requests.', 'Значок війни біля імені вашого героя: поки ваша гільдія воює, він відлічує час до наступної важливої події (початку війни, битви облоги вашої гільдії чи проти неї) і відкриває вкладку Гільдії. Він оновлюється разом із серцебиттям гри, без зайвих запитів.', 'A war badge beside your hero''s name: while your guild is at war it counts down to the next thing that matters (a war opening, the battle of a siege by or against your guild) and opens the Guild tab. It updates with the game''s heartbeat, with no extra requests.'),
  ('The war layer on the World map: lands of guilds you are at war with are ringed in red, your allies'' lands in blue, and the lands your guild''s wars claim carry a ⚑ flag.', 'Шар війни на мапі світу: землі гільдій, з якими ви воюєте, обведено червоним, землі ваших союзників — синім, а землі, на які претендують війни вашої гільдії, позначено прапорцем ⚑.', 'The war layer on the World map: lands of guilds you are at war with are ringed in red, your allies'' lands in blue, and the lands your guild''s wars claim carry a ⚑ flag.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.33.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
