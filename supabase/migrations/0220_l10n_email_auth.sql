-- v0.30.8: Ukrainian for email confirmation and password reset. Texts only; re-runnable.
with t(k, uk, src) as (values
  ('Email confirmation and password reset', 'Підтвердження пошти та скидання пароля', 'Email confirmation and password reset'),
  ('New accounts confirm their email: the game sends a letter with a Confirm my email button, and pressing it brings you straight back in, logged in. Lost the letter? Send the letter again from the login screen.', 'Нові акаунти підтверджують пошту: гра надсилає лист із кнопкою «Підтвердити пошту», і після натискання ви одразу повертаєтеся в гру, вже увійшовши. Загубили лист? Надішліть його ще раз з екрана входу.', 'New accounts confirm their email: the game sends a letter with a Confirm my email button, and pressing it brings you straight back in, logged in. Lost the letter? Send the letter again from the login screen.'),
  ('Forgot your password? on the login screen now really sends a letter with a Set a new password button. An expired link tells you so instead of failing quietly.', '«Забули пароль?» на екрані входу тепер справді надсилає лист із кнопкою «Задати новий пароль». Якщо посилання застаріло, гра про це скаже.', 'Forgot your password? on the login screen now really sends a letter with a Set a new password button. An expired link tells you so instead of failing quietly.'),
  ('Confirm your email', 'Підтвердьте пошту', 'Confirm your email'),
  ('Send the letter again', 'Надіслати лист ще раз', 'Send the letter again'),
  ('Sent. Check your inbox and your spam folder.', 'Надіслано. Перевірте вхідні та папку «Спам».', 'Sent. Check your inbox and your spam folder.'),
  ('Confirm your email first: open the link we sent you.', 'Спершу підтвердьте пошту: відкрийте посилання з нашого листа.', 'Confirm your email first: open the link we sent you.'),
  ('Email confirmed. Welcome to Thornvale!', 'Пошту підтверджено. Ласкаво просимо до Торнвейлу!', 'Email confirmed. Welcome to Thornvale!'),
  ('That email link has expired or was already used. Ask for a new one.', 'Це посилання з листа застаріло або вже використане. Попросіть нове.', 'That email link has expired or was already used. Ask for a new one.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.30.8 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
