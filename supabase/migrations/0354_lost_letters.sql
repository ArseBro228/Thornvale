-- Ukrainian texts, and nothing else. It may be run again.

-- ---- Ukrainian (written by npm run l10n -- 0354) ----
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

-- Interface, patch notes and journal lines (6)
with t(k, uk, src) as (values
  ('That email already has an account, so no letter was sent. Log in, or press “Forgot your password?”.', 'На цю пошту вже є акаунт, тому листа не надіслано. Увійди або натисни «Не пам''ятаєш пароля?».', 'That email already has an account, so no letter was sent. Log in, or press “Forgot your password?”.'),
  ('That email link has expired or was already used. To get a new confirmation letter, log in with your email and password. For a new password, press “Forgot your password?”.', 'Це посилання з листа застаріло або вже використане. Щоб отримати новий лист для підтвердження, увійди з поштою та паролем. Щоб задати новий пароль, натисни «Не пам''ятаєш пароля?».', 'That email link has expired or was already used. To get a new confirmation letter, log in with your email and password. For a new password, press “Forgot your password?”.'),
  ('If you open the link too late, log in here and have the letter sent again.', 'Якщо посилання вже застаріло, увійди тут і надішли лист ще раз.', 'If you open the link too late, log in here and have the letter sent again.'),
  ('Lost Letters', 'Загублені листи', 'Lost Letters'),
  ('Creating an account with an email that already has one now says so. The game used to say a letter was on its way, but none was sent.', 'Якщо створювати акаунт на пошту, на яку він уже є, гра тепер так і каже. Раніше вона писала, що надіслала лист, хоча нічого не надсилала.', 'Creating an account with an email that already has one now says so. The game used to say a letter was on its way, but none was sent.'),
  ('A link from a letter that no longer works now says so on the log-in screen and stays there, with how to get a new one.', 'Якщо посилання з листа вже не діє, повідомлення про це тепер не зникає з екрана входу й пояснює, як отримати нове.', 'A link from a letter that no longer works now says so on the log-in screen and stays there, with how to get a new one.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, pg_temp.names(l.code, t.uk), t.src, '0354 migration'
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
