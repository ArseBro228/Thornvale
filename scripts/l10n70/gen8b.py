import json, sys
# usage: gen8b.py out.sql version "header line" out_a.json [out_b.json ...] [--patch patch.json]
out, ver, head, *files = sys.argv[1:]
rows = {}
for f in files:
    for k, v in json.load(open(f)).items(): rows[k] = v
q = lambda s: "'" + s.replace("'", "''") + "'"
def block(sec, items):
    vals = ',\n'.join('  (%s, %s, %s)' % (q(k), q(u), q(r)) for k, (u, r) in items)
    return f'''with t(k, uk, ru) as (values
{vals}
), langs(code, col) as (
  select code, 'uk' from public.languages
   where code in ('uk', 'ua', 'uk-ua', 'uk_ua') or name ilike 'ukrain%' or native ilike 'україн%'
  union select code, 'ru' from public.languages where code = 'ru'
), ins as (
  insert into public.translations (lang, section, key, text, source, updated_by)
  select l.code, '{sec}', t.k, case l.col when 'uk' then t.uk else t.ru end, t.k, 'v{ver} migration'
    from t cross join langs l
  on conflict (lang, section, key) do nothing
  returning lang
)
update public.languages set rev = rev + 1, updated_at = now() where code in (select distinct lang from ins);
'''
ui = {k: v for k, v in rows.items() if k.startswith('UI::')}
ct = [(k, v) for k, v in rows.items() if not k.startswith('UI::')]
parts = [head]
for i in range(0, len(ct), 1000): parts.append(block('content', ct[i:i + 1000]))
if ui: parts.append(block('ui', [(k[4:], v) for k, v in ui.items()]))
open(out, 'w').write('\n'.join(parts))
print(len(ct), 'content', len(ui), 'ui')
