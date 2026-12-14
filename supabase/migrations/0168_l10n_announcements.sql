-- v0.22.14: System channel announcements are translated once, as templates.
--
-- "Bardensen reached level 5!" is shown in the player's language through the template "{0} reached level {1}!"
-- (Server messages in the admin Localization tab); the tab no longer lists each such message under Announcements
-- (client change). Four announcement templates were never in the list ("{0} found {1} ({2}) in {3}!" and others):
-- here are their Ukrainian and Russian texts, plus a piece of the guild-works line and this patch's notes.
--
-- Ukrainian goes to any language that looks Ukrainian (code uk/ua or the name), Russian to 'ru' if it exists.
-- Rows an admin already wrote are kept (on conflict do nothing). Re-runnable.

with t(k, uk, ru) as (values
  ('Announcements in every language', 'Оголошення будь-якою мовою', 'Объявления на любом языке'),
  ('System channel announcements with a hero''s name in them ("Bardensen reached level 5!") are translated through one template each, so they show in your language for every hero. The admin Localization tab lists those templates under Server messages instead of one line per message under Announcements.', 'Оголошення в системному каналі з іменем героя («Bardensen досягає 5 рівня!») перекладаються через один шаблон, тож показуються твоєю мовою для будь-якого героя. Вкладка локалізації в адмінці показує ці шаблони в розділі «Повідомлення сервера», а не окремий рядок на кожне повідомлення в «Оголошеннях».', 'Объявления в системном канале с именем героя («Bardensen достигает 5 уровня!») переводятся через один шаблон, поэтому показываются на вашем языке для любого героя. Вкладка локализации в админке показывает эти шаблоны в разделе «Сообщения сервера», а не отдельную строку на каждое сообщение в «Объявлениях».'),
  ('Four announcements that could not be translated before (a rare find, a defeated boss, a plundered settlement and a land returning to the wild when its guild is gone) now can, with Ukrainian and Russian. A stray line of code ("{hearthmoor,gull_wreck}") is gone from the Localization tab.', 'Чотири оголошення, які раніше не можна було перекласти (рідкісна знахідка, переможений бос, пограбоване поселення і земля, що дичавіє, коли її гільдії більше немає), тепер перекладаються, з українським і російським текстом. Зайвий рядок коду («{hearthmoor,gull_wreck}») зник із вкладки локалізації.', 'Четыре объявления, которые раньше нельзя было перевести (редкая находка, побеждённый босс, разграбленное поселение и земля, которая дичает, когда её гильдии больше нет), теперь переводятся, с украинским и русским текстом. Лишняя строка кода («{hearthmoor,gull_wreck}») пропала из вкладки локализации.'),
  ('{0} defeated {1} in {2}!', '{0} перемагає {1} у локації «{2}»!', '{0} побеждает {1} в локации «{2}»!'),
  ('{0} found {1} ({2}) in {3}!', '{0} знаходить {1} ({2}) у локації «{3}»!', '{0} находит {1} ({2}) в локации «{3}»!'),
  ('{0} plundered {1} in {2}.', '{0} грабує {1} ({2}).', '{0} грабит {1} ({2}).'),
  ('With {0} gone, {1} returns to {2}.', 'Гільдії {0} більше немає, тож {1} повертається до: {2}.', 'Гильдии {0} больше нет, и {1} возвращается к: {2}.'),
  ('for {0} gold', 'за {0} золота', 'за {0} золота')
), langs(code, col) as (
  select code, 'uk' from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
  union select code, 'ru' from public.languages where code = 'ru'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, case l.col when 'uk' then t.uk else t.ru end, t.k, 'v0.22.14 migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
