-- v0.39.8: crashes in the players' browsers are told to the server, and an admin sees them in the admin panel (Errors).
-- Until now a crash was a line in a console that nobody reads.
--
-- Kept: the error's own words and where in the code it happened, the version of the game, the screen, the browser's name, the
-- language, how often, and the last hero who met it. Not kept: anything a player typed, addresses, tokens (the game takes
-- them out before it sends; report_error does it once more). Gone after 30 days without a new report.
--
-- Also: play_info() tells the oldest version of the game that may still play (net_tune: min_client; 0 = any).
-- Safe to run again.

drop function if exists pg_temp.patch(regprocedure, text, text);
create or replace function pg_temp.patch(fn regprocedure, a text, b text) returns void language plpgsql as $$
declare src text := pg_get_functiondef(fn);
begin
  if position(b in src) > 0 then return; end if;    -- already patched (re-run)
  if position(a in src) = 0 then raise exception 'patch: % does not contain %', fn, a; end if;
  execute replace(src, a, b);
end $$;

-- One row for each trouble (fp) in each version of the game.
create table if not exists public.error_reports (
  fp text not null,
  version text not null,
  kind text not null,
  message text not null,
  stack text not null default '',
  place text not null default '',
  ua text not null default '',
  lang text not null default '',
  n int not null default 1,
  first_at timestamptz not null default now(),
  last_at timestamptz not null default now(),
  last_hero uuid references public.characters(id) on delete set null,
  primary key (fp, version)
);
create index if not exists error_reports_last_at on public.error_reports (last_at);
create index if not exists error_reports_last_hero on public.error_reports (last_hero) where last_hero is not null;
alter table public.error_reports enable row level security;     -- no policy: only the functions below
revoke all on public.error_reports from public, anon, authenticated;

-- How many reports came this hour, by account; everybody who is not logged in counts as one.
create table if not exists public.error_counts (
  who text not null,
  hour timestamptz not null,
  n int not null default 1,
  primary key (who, hour)
);
alter table public.error_counts enable row level security;
revoke all on public.error_counts from public, anon, authenticated;

create or replace function public.error_sweep() returns void
 language plpgsql security definer set search_path to 'public' as $f$
begin
  delete from public.error_reports where last_at < now() - interval '30 days';
  delete from public.error_counts where hour < now() - interval '1 day';
end $f$;
revoke all on function public.error_sweep() from public, anon, authenticated;

-- A piece of a report: cut to size, without e-mail addresses and tokens.
create or replace function public.error_clean(t text, len int) returns text
 language plpgsql immutable set search_path to 'public' as $f$
begin
  return left(regexp_replace(regexp_replace(left(coalesce(t, ''), len * 2),
    'eyJ[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)*', '<token>', 'g'),
    '[A-Za-z0-9_.+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+', '<email>', 'g'), len);
end $f$;
revoke all on function public.error_clean(text, int) from public, anon, authenticated;

-- Takes one report. Says nothing back and never fails: a page in trouble must not get more of it.
create or replace function public.report_error(p jsonb) returns void
 language plpgsql security definer set search_path to 'public' as $f$
declare
  uid uuid := auth.uid();
  hr timestamptz := date_trunc('hour', now());
  cnt int; most int; id text; ver text; msg text; stk text; knd text; hero uuid;
begin
  if p is null or jsonb_typeof(p) <> 'object' or length(p::text) > 8000 then return; end if;
  knd := public.error_clean(p ->> 'kind', 40);
  msg := public.error_clean(p ->> 'message', 300);
  stk := public.error_clean(p ->> 'stack', 2000);
  ver := coalesce(substring(p ->> 'version' from '^\d{1,3}\.\d{1,3}(?:\.\d{1,3})?$'), '?');
  if knd = '' or (msg = '' and stk = '') then return; end if;
  -- At most 20 an hour from one account, 300 from everybody who is not logged in.
  insert into public.error_counts as c (who, hour) values (coalesce(uid::text, 'anon'), hr)
    on conflict (who, hour) do update set n = c.n + 1 returning c.n into cnt;
  most := case when uid is null then 300 else 20 end;
  if cnt > most then return; end if;
  -- The same trouble: the same words (numbers apart) at the same place in the code.
  id := md5(knd || '|' || regexp_replace(msg, '\d+', '#', 'g') || '|' || coalesce(substring(stk from '[^\n]*:\d+:\d+[^\n]*'), ''));
  if uid is not null then select c.id into hero from public.characters c where c.user_id = uid; end if;
  update public.error_reports e
     set n = e.n + 1, last_at = now(), last_hero = coalesce(hero, e.last_hero),
         place = public.error_clean(p ->> 'place', 120), ua = public.error_clean(p ->> 'ua', 60), lang = public.error_clean(p ->> 'lang', 12)
   where e.fp = id and e.version = ver;
  if found then return; end if;
  -- New ones: the old ones make room, and a day brings 300 at most.
  perform public.error_sweep();
  if (select count(*) from public.error_reports where first_at > now() - interval '1 day') >= 300 then return; end if;
  insert into public.error_reports (fp, version, kind, message, stack, place, ua, lang, last_hero)
    values (id, ver, knd, msg, stk, public.error_clean(p ->> 'place', 120), public.error_clean(p ->> 'ua', 60), public.error_clean(p ->> 'lang', 12), hero)
    on conflict (fp, version) do update set n = error_reports.n + 1, last_at = now();
exception when others then
  raise warning 'report_error %', sqlerrm;
end $f$;
revoke all on function public.report_error(jsonb) from public;
grant execute on function public.report_error(jsonb) to anon, authenticated;

-- The admin panel: the newest 300, and clearing one of them, a version or all.
create or replace function public.admin_errors() returns jsonb
 language plpgsql stable security definer set search_path to 'public' as $f$
begin
  perform public.admin_check();
  return coalesce((select jsonb_agg(to_jsonb(x) order by x.last_at desc) from (
    select e.fp, e.version, e.kind, e.message, e.stack, e.place, e.ua, e.lang, e.n, e.first_at, e.last_at, c.name as hero
      from public.error_reports e left join public.characters c on c.id = e.last_hero
     order by e.last_at desc limit 300) x), '[]'::jsonb);
end $f$;
create or replace function public.admin_errors_clear(p_version text default null, p_fp text default null) returns int
 language plpgsql security definer set search_path to 'public' as $f$
declare k int;
begin
  perform public.admin_check();
  delete from public.error_reports where (p_version is null or version = p_version) and (p_fp is null or fp = p_fp);
  get diagnostics k = row_count;
  return k;
end $f$;
revoke all on function public.admin_errors() from public, anon, authenticated;
revoke all on function public.admin_errors_clear(text, text) from public, anon, authenticated;
grant execute on function public.admin_errors() to authenticated;
grant execute on function public.admin_errors_clear(text, text) to authenticated;

-- The 30 days are also kept when no new trouble comes: the hourly work looks after it.
select pg_temp.patch('public.trade_tick()', $a$  delete from public.trade_events where ends_at < now() - interval '3 days';$a$,
  $b$  begin perform public.error_sweep(); exception when others then raise warning 'error_sweep %', sqlerrm; end;   /* v0398 */
  delete from public.trade_events where ends_at < now() - interval '3 days';$b$);

-- An old page has to reload when it no longer works with the server. To use it: update public.net_tune set val = 39008 where key = 'min_client';
insert into public.net_tune (key, val, note) values
  ('min_client', 0, 'Oldest version of the game that may still play, as a number: 0.39.8 = 39008, 1.2.3 = 1002003. Older pages show a bar that asks to reload. 0 = any')
  on conflict (key) do nothing;
select pg_temp.patch('public.play_info()', $a$    'max', coalesce(public.net_tune('batch_max'), 24)::int,$a$,
  $b$    'max', coalesce(public.net_tune('batch_max'), 24)::int,
    'min_client', (select case when v.n > 0 then concat_ws('.', v.n / 1000000, v.n / 1000 % 1000, v.n % 1000) end from (select coalesce(public.net_tune('min_client'), 0)::int as n) v),   /* v0398 */$b$);

-- ---- Ukrainian (written by scripts/l10n0306/gen.mjs) ----
-- Interface, patch notes and journal lines (56)
with t(k, uk, src) as (values
  ('There is no connection to the server, so your hero could not be loaded. Your progress is safe. The game goes on by itself when the connection is back.', 'Немає з''єднання із сервером, тож вашого героя не вдалося завантажити. Ваш поступ у безпеці. Гра продовжиться сама, щойно з''єднання повернеться.', 'There is no connection to the server, so your hero could not be loaded. Your progress is safe. The game goes on by itself when the connection is back.'),
  ('No connection to the server. The game goes on by itself when it is back.', 'Немає з''єднання із сервером. Гра продовжиться сама, щойно воно повернеться.', 'No connection to the server. The game goes on by itself when it is back.'),
  ('⚡ Offline', '⚡ Немає зв''язку', '⚡ Offline'),
  ('No connection to the server. Try again in a moment.', 'Немає з''єднання із сервером. Спробуйте ще раз за мить.', 'No connection to the server. Try again in a moment.'),
  ('Your login could not be checked. Try again in a moment, or reload the game.', 'Не вдалося перевірити ваш вхід. Спробуйте ще раз за мить або перезавантажте гру.', 'Your login could not be checked. Try again in a moment, or reload the game.'),
  ('Too many requests. Wait a little and try again.', 'Забагато запитів. Зачекайте трохи й спробуйте ще раз.', 'Too many requests. Wait a little and try again.'),
  ('The server is busy. Try again in a moment.', 'Сервер перевантажений. Спробуйте ще раз за мить.', 'The server is busy. Try again in a moment.'),
  ('The server has not been updated for this version yet. Try again in a few minutes.', 'Сервер ще не оновлено до цієї версії. Спробуйте ще раз за кілька хвилин.', 'The server has not been updated for this version yet. Try again in a few minutes.'),
  ('Could not load this.', 'Не вдалося це завантажити.', 'Could not load this.'),
  ('A new version of Thornvale is out, and this part belongs to the old one. Reload the game to open it. Nothing of your hero is lost.', 'Вийшла нова версія Thornvale, а ця частина належить до старої. Перезавантажте гру, щоб її відкрити. Ваш герой нічого не втратить.', 'A new version of Thornvale is out, and this part belongs to the old one. Reload the game to open it. Nothing of your hero is lost.'),
  ('No connection: this part of the game could not be loaded.', 'Немає з''єднання: цю частину гри не вдалося завантажити.', 'No connection: this part of the game could not be loaded.'),
  ('This part of the game could not be loaded.', 'Цю частину гри не вдалося завантажити.', 'This part of the game could not be loaded.'),
  ('Reload the game', 'Перезавантажити гру', 'Reload the game'),
  ('Not loaded', 'Не завантажено', 'Not loaded'),
  ('This page is too old for the server. Reload to go on playing: your hero is safe.', 'Ця сторінка застаріла для сервера. Перезавантажте її, щоб грати далі: ваш герой у безпеці.', 'This page is too old for the server. Reload to go on playing: your hero is safe.'),
  ('Guide (Russian)', 'Посібник (російською)', 'Guide (Russian)'),
  ('Save your hero', 'Збережіть свого героя', 'Save your hero'),
  ('You play as a guest: if this browser is cleared or the device is lost, {0} is gone. An email and a password keep your hero.', 'Ви граєте як гість: якщо очистити цей браузер або втратити пристрій, {0} зникне. Пошта й пароль збережуть вашого героя.', 'You play as a guest: if this browser is cleared or the device is lost, {0} is gone. An email and a password keep your hero.'),
  ('Set your password', 'Задайте пароль', 'Set your password'),
  ('Set password', 'Задати пароль', 'Set password'),
  ('Without a password you cannot log in on another device.', 'Без пароля ви не зможете увійти з іншого пристрою.', 'Without a password you cannot log in on another device.'),
  ('. Open the link in it, then set your password here. Look in the spam folder too.', '. Відкрийте посилання в ньому, а тоді задайте тут пароль. Зазирніть і в папку зі спамом.', '. Open the link in it, then set your password here. Look in the spam folder too.'),
  ('I opened the link', 'Посилання відкрито', 'I opened the link'),
  ('Send it again', 'Надіслати ще раз', 'Send it again'),
  ('Your email', 'Ваша пошта', 'Your email'),
  ('is saved.', 'збережена.', 'is saved.'),
  ('Now set your password:', 'Тепер задайте пароль:', 'Now set your password:'),
  ('without it you cannot log in on another device.', 'без нього ви не зможете увійти з іншого пристрою.', 'without it you cannot log in on another device.'),
  ('Next you choose a password.', 'Далі ви оберете пароль.', 'Next you choose a password.'),
  ('We sent you a letter. Open the link in it, then set your password.', 'Ми надіслали вам листа. Відкрийте посилання в ньому, а тоді задайте пароль.', 'We sent you a letter. Open the link in it, then set your password.'),
  ('The link was not opened yet. The letter can take a few minutes.', 'Посилання ще не відкрито. Лист може йти кілька хвилин.', 'The link was not opened yet. The letter can take a few minutes.'),
  ('This hero has no password yet. Without one you can only get back in with a letter to your email (Forgot your password?). Log out anyway?', 'У цього героя ще немає пароля. Без нього повернутися можна лише через лист на вашу пошту («Забули пароль?»). Усе одно вийти?', 'This hero has no password yet. Without one you can only get back in with a letter to your email (Forgot your password?). Log out anyway?'),
  ('This link belongs to another account. On this device you play a guest hero that is not saved: after switching you cannot get back to it. Switch anyway?', 'Це посилання належить іншому обліковому запису. На цьому пристрої ви граєте гостьовим героєм, якого не збережено: після переходу повернутися до нього не можна. Усе одно перейти?', 'This link belongs to another account. On this device you play a guest hero that is not saved: after switching you cannot get back to it. Switch anyway?'),
  ('This link belongs to another account than the one you play on this device. Switch to it?', 'Це посилання належить не тому обліковому запису, яким ви граєте на цьому пристрої. Перейти на нього?', 'This link belongs to another account than the one you play on this device. Switch to it?'),
  ('A guest hero that is not saved is still on this device. If you log in to another account you cannot get back to it. Go on?', 'На цьому пристрої ще є гостьовий герой, якого не збережено. Якщо увійти в інший обліковий запис, повернутися до нього не можна. Продовжити?', 'A guest hero that is not saved is still on this device. If you log in to another account you cannot get back to it. Go on?'),
  ('Errors', 'Помилки', 'Errors'),
  ('Crashes in the players'' browsers. The same trouble is one line for each version, with how often it came. What players type, e-mail addresses and logins are never sent. A line goes 30 days after it was last seen.', 'Збої в браузерах гравців. Та сама помилка займає один рядок на кожну версію, з кількістю разів. Те, що пишуть гравці, адреси пошти та дані входу ніколи не надсилаються. Рядок зникає через 30 днів після останнього разу.', 'Crashes in the players'' browsers. The same trouble is one line for each version, with how often it came. What players type, e-mail addresses and logins are never sent. A line goes 30 days after it was last seen.'),
  ('↻ Refresh', '↻ Оновити', '↻ Refresh'),
  ('Clear all', 'Очистити все', 'Clear all'),
  ('Clear all errors?', 'Очистити всі помилки?', 'Clear all errors?'),
  ('Clear the errors of v{0}?', 'Очистити помилки версії v{0}?', 'Clear the errors of v{0}?'),
  ('Clear this error?', 'Очистити цю помилку?', 'Clear this error?'),
  ('No errors. All quiet.', 'Помилок немає. Усе спокійно.', 'No errors. All quiet.'),
  ('(this version)', '(ця версія)', '(this version)'),
  ('How often', 'Скільки разів', 'How often'),
  ('{0} · {1} · first seen {2}', '{0} · {1} · уперше {2}', '{0} · {1} · first seen {2}'),
  ('error|errors', 'помилка|помилки|помилок', 'error|errors'),
  ('Safe Roads', 'Безпечні дороги', 'Safe Roads'),
  ('A lost connection no longer leaves you stuck. The game says that it is offline and goes on by itself when the line is back, a fight whose last answer was lost ends as it should, and screens that could not load say so and try again.', 'Втрачене з''єднання більше не заганяє вас у глухий кут. Гра каже, що немає зв''язку, і продовжується сама, щойно він повернеться; бій, остання відповідь якого загубилася, закінчується як слід, а екрани, що не завантажилися, кажуть про це й пробують ще раз.', 'A lost connection no longer leaves you stuck. The game says that it is offline and goes on by itself when the line is back, a fight whose last answer was lost ends as it should, and screens that could not load say so and try again.'),
  ('When the server cannot be reached at the start, the game says so and keeps your place. It no longer shows the start page as if you had no hero.', 'Якщо на початку сервер недосяжний, гра так і каже й береже ваше місце. Вона більше не показує початкову сторінку, ніби у вас немає героя.', 'When the server cannot be reached at the start, the game says so and keeps your place. It no longer shows the start page as if you had no hero.'),
  ('Guests: save your hero. A red dot on Settings and a small card at level 5, at the harbour and at level 10 remind you, because a guest hero is gone when the browser is cleared. First comes the email, then the password, also when you have to open a letter in between.', 'Гостям: збережіть свого героя. Про це нагадають червона цятка на Налаштуваннях і невелика картка на 5-му рівні, у гавані та на 10-му рівні, бо гостьовий герой зникає, якщо очистити браузер. Спершу пошта, потім пароль, навіть якщо між ними треба відкрити листа.', 'Guests: save your hero. A red dot on Settings and a small card at level 5, at the harbour and at level 10 remind you, because a guest hero is gone when the browser is cleared. First comes the email, then the password, also when you have to open a letter in between.'),
  ('An email link for another account asks before it takes the place of the hero you play on this device.', 'Посилання з листа для іншого облікового запису спершу запитає, перш ніж замінити героя, яким ви граєте на цьому пристрої.', 'An email link for another account asks before it takes the place of the hero you play on this device.'),
  ('Fights are lighter for your phone: the timer bars take about a third of the work they did, so it stays cooler and the battery lasts longer.', 'Бої легші для вашого телефона: смуги таймерів забирають приблизно третину колишньої роботи, тож він менше гріється, а батарея тримає довше.', 'Fights are lighter for your phone: the timer bars take about a third of the work they did, so it stays cooler and the battery lasts longer.'),
  ('Timers, letters and the chat are right even when the clock of your device is wrong.', 'Таймери, листи й чат працюють правильно, навіть якщо годинник вашого пристрою збився.', 'Timers, letters and the chat are right even when the clock of your device is wrong.'),
  ('Log out works without a connection too, and it logs out this device only.', 'Вийти тепер можна й без з''єднання, і вихід стосується лише цього пристрою.', 'Log out works without a connection too, and it logs out this device only.'),
  ('When something breaks in the game, the makers learn of it: a short note about the error goes to the server, without your messages, your email or your login. After 30 days it is deleted.', 'Якщо в грі щось ламається, розробники про це дізнаються: на сервер іде коротка нотатка про помилку, без ваших повідомлень, пошти чи даних входу. Через 30 днів її видаляють.', 'When something breaks in the game, the makers learn of it: a short note about the error goes to the server, without your messages, your email or your login. After 30 days it is deleted.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.39.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
