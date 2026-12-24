-- v0.39.5: the scene of the world boss and the painted sea. All of it lives in the client: this migration only brings the
-- Ukrainian texts. Safe to run again.

-- ---- Ukrainian (written by scripts/l10n0303/gen.mjs) ----
-- Interface, patch notes and journal lines (7)
with t(k, uk, src) as (values
  ('What each skill does', 'Що робить кожне вміння', 'What each skill does'),
  ('catch your breath', 'переведіть подих', 'catch your breath'),
  ('hit|hits', 'удар|удари|ударів', 'hit|hits'),
  ('Before the Throne', 'Перед троном', 'Before the Throne'),
  ('The Briar King sits in his painting now, and you stand before his throne in the gear you wear, with the three heroes beside you who have hurt him most. Your blow, his answer and the blows of everybody else are shown where they land.', 'Терновий Король тепер сидить на своїй картині, а ви стоїте перед його троном у своєму спорядженні, поруч із трьома героями, які завдали йому найбільше шкоди. Ваш удар, його відповідь і удари всіх інших видно там, де вони влучають.', 'The Briar King sits in his painting now, and you stand before his throne in the gear you wear, with the three heroes beside you who have hurt him most. Your blow, his answer and the blows of everybody else are shown where they land.'),
  ('The skills against the king are the same row of pictures as in any fight: one tap strikes. What each of them does is one line below, and the list of damage shows everybody''s share.', 'Уміння проти короля тепер такий самий ряд картинок, як у кожному бою: один дотик, і удар завдано. Що робить кожне з них, сказано рядком нижче, а список шкоди показує частку кожного.', 'The skills against the king are the same row of pictures as in any fight: one tap strikes. What each of them does is one line below, and the list of damage shows everybody''s share.'),
  ('Battles at sea have a painted sky and a painted sea, by day, at night and in the rain. Whoever stands at a post stands on the deck, in their own gear: at the helm, at the guns, at the hammers and at the rail.', 'Морські битви мають мальоване небо й мальоване море: вдень, уночі та під дощем. Хто стоїть на посту, той стоїть і на палубі у своєму спорядженні: біля штурвала, біля гармат, із молотком чи біля борту.', 'Battles at sea have a painted sky and a painted sea, by day, at night and in the rain. Whoever stands at a post stands on the deck, in their own gear: at the helm, at the guns, at the hammers and at the rail.')
), langs(code) as (
  select code from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, 'ui', t.k, t.uk, t.src, 'v0.39.5 migration'
    from t cross join langs l
  on conflict (lang, section, key) do update
    set text = excluded.text, source = excluded.source, updated_by = excluded.updated_by, updated_at = now()
    where translations.source is distinct from excluded.source  -- a text whose English changed,
       or (translations.updated_by like '%migration' and translations.text is distinct from excluded.text)  -- or whose wording was corrected here; an admin's own wording stays
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);

notify pgrst, 'reload schema';
