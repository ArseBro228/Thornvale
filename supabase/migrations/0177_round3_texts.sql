-- v0.22.25: third test pass. Ukrainian for the new fight and Auto-Battle texts and the patch notes.
-- Texts only, re-runnable. Needs 0176.

with t(k, uk, src) as (values
  ('(+1 under way)', '(+1 триває)', '(+1 under way)'),
  ('On the way: {0}', 'Уже біжать: {0}', 'On the way: {0}'),
  ('{0} (lv {1}, turn {2})', '{0} (рів. {1}, хід {2})', '{0} (lv {1}, turn {2})'),
  ('Third test pass: tidier fights', 'Третя перевірка: охайніші бої', 'Third test pass: tidier fights'),
  ('In a fight, monsters still on their way now share one line ("On the way: …", soonest first), so the cards of the ones at your flank and the buttons sit higher on a phone.', 'У бою монстри, які ще біжать до тебе, тепер займають один рядок («Уже біжать: …», найближчі першими), тож картки тих, що з флангу, і кнопки на телефоні розташовані вище.', 'In a fight, monsters still on their way now share one line ("On the way: …", soonest first), so the cards of the ones at your flank and the buttons sit higher on a phone.'),
  ('The Auto-Battle window no longer gives away the fight it is replaying: the session count leaves that fight out until its replay ends and says "(+1 under way)" meanwhile.', 'Вікно автобою більше не видає бій, який зараз відтворює: лічильник сесії не враховує цей бій, доки відтворення не скінчиться, а тим часом пише «(+1 триває)».', 'The Auto-Battle window no longer gives away the fight it is replaying: the session count leaves that fight out until its replay ends and says "(+1 under way)" meanwhile.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.22.25 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
