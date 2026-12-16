-- v0.26.3: UI sweep fixes (client only). This migration only adds the Ukrainian patch notes. Re-runnable.

with t(k, uk) as (values
  ('Clearer maps and fewer cut-off labels', 'Зрозуміліші мапи й менше обрізаних підписів'),
  ('Region maps no longer pile labels on top of each other: when several long roads leave from the same place (the north shore of Hearthmoor Isle has five), each road sign slides out along its own road, place names keep clear of the walking times, and on phones a name with no free spot folds away until you tap the place.', 'Мапи регіонів більше не накладають підписи один на одного: коли кілька довгих доріг виходять з одного місця (на північному березі острова Гартмур їх п''ять), кожен дорожній знак відсувається вздовж своєї дороги, назви місць не налазять на час ходьби, а на телефонах назва, якій немає вільного місця, ховається, доки ви не торкнетеся місця.'),
  ('Phones: building cards in a town no longer push their 💬 sign past the right edge of the screen.', 'Телефони: картки будівель у місті більше не виштовхують знак 💬 за правий край екрана.'),
  ('Skill slots show names and costs on up to two lines instead of cutting them to a few letters.', 'Слоти умінь показують назви й вартість у два рядки, а не обрізають їх до кількох літер.'),
  ('Escape now closes the window on top (monster info, item details and others) even when you have not clicked into it first.', 'Escape тепер закриває верхнє вікно (відомості про чудовисько, подробиці предмета тощо), навіть якщо ви ще не клацнули в нього.'),
  ('On wide screens the tabs of a place (Buildings, People, Here now, Ground, Journal) wrap onto a second row instead of hiding behind a scroll bar.', 'На широких екранах вкладки місця («Будівлі», «Люди», «Зараз тут», «Земля», «Журнал») переносяться на другий рядок, а не ховаються за смугою прокрутки.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.k, 'v0.26.3 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
