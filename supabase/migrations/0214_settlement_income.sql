-- v0.30.0: settlement income grows with the people who live there.
--
-- Arsen (Dec 19): keep the base income of villages and camps, but multiply it by their population; without a
-- multiplier a level 3 village made 60 gold an hour against a 34,560 gold upgrade.
--
-- Residents of a building = the land's population x (the building's housing / all housing in the land), so a
-- village that houses 120 of the land's 120 beds counts all of its people, and two villages share them.
-- Income multiplier = 1 + residents / settle_pop_per_x (2, Arsen's pick; in combat_tune so it can be tuned without a patch).
--   level 3 village, land full (120 people):  60 x 61   = 3,660 gold an hour
--   the same village, land starving (19 people): 60 x 10.5 = 630 gold an hour
-- The stash holds the same hours of income as before (its cap is multiplied too), so it does not fill up in
-- an hour. Land taxes (economy_tick) are unchanged and come on top.
--
-- Re-runnable.

create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

insert into public.combat_tune (key, val, note) values
  ('settle_pop_per_x', 2, 'settlement gold income: x1 plus x1 for every this many residents (land population shared by housing)')
on conflict (key) do nothing;

-- How many of the land's people live in this building (shared out by housing).
create or replace function public.settlement_residents(s public.settlements) returns numeric
language sql stable security definer set search_path = public as $$
  with h as (
    select coalesce(sum((public.stl_numbers(o) ->> 'housing')::numeric), 0) as total
      from public.settlements o where o.region = s.region
  )
  select case when h.total <= 0 then 0
              else least(coalesce(e.population, 0), h.total) * coalesce((public.stl_numbers(s) ->> 'housing')::numeric, 0) / h.total end
    from h left join public.land_economy e on e.region = s.region
$$;

-- The population multiplier on a building's gold income and stash.
create or replace function public.settlement_pop_mult(s public.settlements) returns numeric
language sql stable security definer set search_path = public as $$
  select round(1 + public.settlement_residents(s) / greatest(1, public.ct('settle_pop_per_x')), 2)
$$;

-- Gold an hour into the stash, and how much the stash holds.
create or replace function public.settlement_gold_hour(s public.settlements) returns numeric
language sql stable security definer set search_path = public as $$
  select case when t.gold_hour <= 0 or t.id = 'city' then 0 else
    t.gold_hour * public.settlement_mult(s.level) * (1 + public.stl_eff(s, t, 'gold')) * public.settlement_pop_mult(s) end
    from public.settlement_types t where t.id = s.type
$$;
create or replace function public.settlement_stash_cap(s public.settlements) returns bigint
language sql stable security definer set search_path = public as $$
  select least(4e18, t.stash_cap * public.settlement_mult(s.level) * public.settlement_pop_mult(s))::bigint
    from public.settlement_types t where t.id = s.type
$$;

-- Gold stash (was base x level x improvements only).
create or replace function public.settlement_stash(s public.settlements) returns bigint
language sql stable security definer set search_path = public as $$
  select case when t.id = 'city' then s.stash else
    least(greatest(s.stash, public.settlement_stash_cap(s)),
          s.stash + floor(public.settlement_gold_hour(s) *
           greatest(0, extract(epoch from now() - greatest(s.stash_at, coalesce(s.rest_until, s.stash_at)))) / 3600.0)::bigint) end
    from public.settlement_types t where t.id = s.type
$$;

select pg_temp.patch('public.settlement_state()'::regprocedure,
  $a$        'gold_hour', floor(t.gold_hour * public.settlement_mult(s.level) * (1 + public.stl_eff(s, t, 'gold'))),
        'stash_cap', case when t.id = 'city' then null else floor(t.stash_cap * public.settlement_mult(s.level)) end,$a$,
  $b$        'gold_hour', floor(public.settlement_gold_hour(s)),   /* v0300 population */
        'base_gold_hour', floor(t.gold_hour * public.settlement_mult(s.level) * (1 + public.stl_eff(s, t, 'gold'))),
        'pop_mult', public.settlement_pop_mult(s), 'residents', floor(public.settlement_residents(s)),
        'stash_cap', case when t.id = 'city' then null else public.settlement_stash_cap(s) end,$b$);

revoke all on function public.settlement_residents(public.settlements), public.settlement_pop_mult(public.settlements),
  public.settlement_gold_hour(public.settlements), public.settlement_stash_cap(public.settlements) from public, anon, authenticated;

-- ---- Ukrainian (written by scripts/l10n0214/gen.mjs) ----
-- Interface, patch notes and journal lines (14)
with t(k, uk, src) as (values
  ('Question', 'Питання', 'Question'),
  ('No', 'Ні', 'No'),
  ('Yes', 'Так', 'Yes'),
  ('<strong>Camp</strong> (1,500): 40 gold an hour, houses 15. <strong>Village</strong> (8,000): houses 60, 30 gold an hour, +5 stability. Their gold (and how much the stash holds) is <strong>multiplied by the people living there</strong>: ×1, plus ×1 for every 2 residents. A land''s people are shared out among its camps, villages and cities by housing, so a level 3 village (60 gold an hour, 120 beds) in a full land earns 3,660 gold an hour, and only 630 if hunger has driven the land down to 19 people. Feed the land to keep it full.', '<strong>Табір</strong> (1 500): 40 золота на годину, житло для 15. <strong>Село</strong> (8 000): житло для 60, 30 золота на годину, +5 стабільності. Їхнє золото (і місткість схованки) <strong>множиться на кількість мешканців</strong>: ×1 і ще ×1 за кожних 2 мешканців. Люди краю розподіляються між його таборами, селами й містами за житлом, тож село 3 рівня (60 золота на годину, 120 місць) у повному краї заробляє 3 660 золота на годину, а лише 630, якщо голод зменшив населення краю до 19 людей. Годуйте край, щоб він був повним.', '<strong>Camp</strong> (1,500): 40 gold an hour, houses 15. <strong>Village</strong> (8,000): houses 60, 30 gold an hour, +5 stability. Their gold (and how much the stash holds) is <strong>multiplied by the people living there</strong>: ×1, plus ×1 for every 2 residents. A land''s people are shared out among its camps, villages and cities by housing, so a level 3 village (60 gold an hour, 120 beds) in a full land earns 3,660 gold an hour, and only 630 if hunger has driven the land down to 19 people. Feed the land to keep it full.'),
  ('👥 {0} residents: gold ×{1} (×1, +1 per 2 residents)', '👥 Мешканців: {0}, золото ×{1} (×1, +1 за кожних 2 мешканців)', '👥 {0} residents: gold ×{1} (×1, +1 per 2 residents)'),
  ('Soldiers in the garrison', 'Воїнів у гарнізоні', 'Soldiers in the garrison'),
  ('Type how many soldiers you want, then press Enter', 'Введіть, скільки воїнів потрібно, і натисніть Enter', 'Type how many soldiers you want, then press Enter'),
  ('As many as the garrison holds and the treasury can pay for', 'Стільки, скільки вміщує гарнізон і за скільки може заплатити скарбниця', 'As many as the garrison holds and the treasury can pay for'),
  ('Fill ({0})', 'Заповнити ({0})', 'Fill ({0})'),
  ('Fills {0} gold an hour, up to {1}, times its people (×1, +1 per 2 residents).', 'Дає {0} золота на годину, до {1}, помножене на мешканців (×1, +1 за кожних 2 мешканців).', 'Fills {0} gold an hour, up to {1}, times its people (×1, +1 per 2 residents).'),
  ('Settlements that pay', 'Поселення, що приносять дохід', 'Settlements that pay'),
  ('Settlements earn with their people. A camp''s or village''s gold an hour, and how much its stash holds, is now multiplied by the people living there: ×1, plus ×1 for every 2 residents. A land''s people are shared out among its camps, villages and cities by housing. A level 3 village in a full land earns 3,660 gold an hour instead of 60; if hunger drives the land down to 19 people it earns 630. Land taxes come on top as before. The building''s panel shows its residents and multiplier.', 'Поселення заробляють завдяки своїм людям. Золото табору чи села на годину й місткість його схованки тепер множаться на кількість мешканців: ×1 і ще ×1 за кожних 2 мешканців. Люди краю розподіляються між його таборами, селами й містами за житлом. Село 3 рівня в повному краї заробляє 3 660 золота на годину замість 60; якщо голод зменшить населення краю до 19 людей, воно заробить 630. Земельні податки, як і раніше, йдуть зверху. Панель будівлі показує мешканців і множник.', 'Settlements earn with their people. A camp''s or village''s gold an hour, and how much its stash holds, is now multiplied by the people living there: ×1, plus ×1 for every 2 residents. A land''s people are shared out among its camps, villages and cities by housing. A level 3 village in a full land earns 3,660 gold an hour instead of 60; if hunger drives the land down to 19 people it earns 630. Land taxes come on top as before. The building''s panel shows its residents and multiplier.'),
  ('Garrisons: type how many soldiers you want and press Enter, or use +5 and Fill (as many as the garrison holds and the treasury can pay for), instead of hiring one at a time.', 'Гарнізони: введіть, скільки воїнів потрібно, і натисніть Enter, або скористайтеся кнопками +5 і «Заповнити» (стільки, скільки вміщує гарнізон і за скільки може заплатити скарбниця), замість наймати по одному.', 'Garrisons: type how many soldiers you want and press Enter, or use +5 and Fill (as many as the garrison holds and the treasury can pay for), instead of hiring one at a time.'),
  ('Questions like "Raise this village to level 4?" now open in the game''s own window instead of the browser''s. If you had ticked "Don''t let this page create more dialogs" (or your browser blocks pop-ups), the browser answered No by itself and buttons such as Upgrade, Hire, Buy and Dismantle seemed to do nothing. That can no longer happen.', 'Питання на кшталт «Підняти це село до 4 рівня?» тепер відкриваються у власному вікні гри, а не браузера. Якщо ви поставили позначку «Заборонити цій сторінці створювати діалоги» (або браузер блокує спливні вікна), браузер сам відповідав «Ні», і кнопки на кшталт «Покращити», «Найняти», «Купити» чи «Розібрати» ніби нічого не робили. Тепер такого не станеться.', 'Questions like "Raise this village to level 4?" now open in the game''s own window instead of the browser''s. If you had ticked "Don''t let this page create more dialogs" (or your browser blocks pop-ups), the browser answered No by itself and buttons such as Upgrade, Hire, Buy and Dismantle seemed to do nothing. That can no longer happen.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.30.0 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
