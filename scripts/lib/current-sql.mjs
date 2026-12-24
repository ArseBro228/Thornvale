// The server as it is today, read from a migrated database: one file for each function name and for each table. Used by
// scripts/sql-current.mjs, which writes supabase/current/.

const HEAD = '-- Written by `npm run sql:current`, do not edit: only a new migration changes the server.\n';
const FN = `p.pronamespace = 'public'::regnamespace and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')`;
const ROLES = `array['anon', 'authenticated', 'service_role']`;

/** Path in supabase/current/ -> text. `query(sql)` answers with rows. */
export async function currentSql(query) {
  const files = new Map();
  const add = (path, text) => files.set(path, (files.get(path) ?? HEAD) + text);
  const bySort = (rows, key) => [...rows].sort((a, b) => (a[key] < b[key] ? -1 : a[key] > b[key] ? 1 : 0));

  const fns = await query(`select p.proname n, p.oid::regprocedure::text sig, pg_get_functiondef(p.oid) def,
      (select string_agg(r, ', ' order by i) from unnest(${ROLES}) with ordinality q(r, i) where has_function_privilege(r, p.oid, 'execute')) who
    from pg_proc p where ${FN} and p.prokind in ('f', 'p')`);
  for (const f of bySort(fns, 'sig')) add(`functions/${f.n}.sql`, `\n-- ${f.sig}: ${f.who ? `may be called by ${f.who}` : 'only for the server itself'}\n${f.def.trimEnd()};\n`);

  const tables = await query(`select c.oid::int id, c.relname n, c.relrowsecurity rls,
      (select json_agg(format('  %I %s%s%s', a.attname, format_type(a.atttypid, a.atttypmod), case when a.attnotnull then ' not null' else '' end,
         case when a.attidentity <> '' then ' generated ' || case a.attidentity when 'a' then 'always' else 'by default' end || ' as identity'
              when a.attgenerated <> '' then ' generated always as (' || pg_get_expr(d.adbin, d.adrelid) || ') stored'
              when d.adbin is not null then ' default ' || pg_get_expr(d.adbin, d.adrelid) else '' end) order by a.attnum)
         from pg_attribute a left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped) cols,
      (select json_agg(format('  constraint %I %s', conname, pg_get_constraintdef(k.oid)) order by contype <> 'p', conname collate "C") from pg_constraint k where k.conrelid = c.oid and k.contype not in ('t', 'n')) cons,
      (select json_agg(pg_get_indexdef(i.indexrelid) || ';' order by i.indexrelid::regclass::text collate "C") from pg_index i where i.indrelid = c.oid
         and not exists (select 1 from pg_constraint k where k.conindid = i.indexrelid and k.conrelid = c.oid and k.contype in ('p', 'u', 'x'))) idx,
      (select json_agg(format('grant %s on public.%I to %s;', what, c.relname, r) order by i) from (
         select r, i, (select string_agg(p, ', ' order by j) from unnest(array['select', 'insert', 'update', 'delete']) with ordinality x(p, j) where has_table_privilege(r, c.oid, p)) what
           from unnest(${ROLES}) with ordinality q(r, i)) g where what is not null) grants,
      (select json_agg(format('create policy %I on public.%I for %s to %s%s%s;', policyname, c.relname, lower(cmd), array_to_string(roles, ', '),
         ' using (' || qual || ')', ' with check (' || with_check || ')') order by policyname collate "C") from pg_policies where schemaname = 'public' and tablename = c.relname) pol,
      (select json_agg(pg_get_triggerdef(t.oid) || case t.tgenabled when 'D' then '; -- switched off' else ';' end order by tgname collate "C") from pg_trigger t where t.tgrelid = c.oid and not t.tgisinternal) trg,
      exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = c.relname) live
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p') and c.relname !~ '^_'`);
  for (const t of bySort(tables, 'n')) {
    const parts = [
      `create table public.${t.n} (\n${[...t.cols, ...(t.cons ?? [])].join(',\n')}\n);`,
      ...(t.idx ?? []),
      t.rls ? `alter table public.${t.n} enable row level security;` : '-- row level security is off',
      ...(t.pol ?? []), ...(t.grants ?? ['-- nobody but the server itself reads or writes it']), ...(t.trg ?? []),
      ...(t.live ? [`alter publication supabase_realtime add table public.${t.n};`] : []),
    ];
    add(`tables/${t.n}.sql`, `\n${parts.join('\n')}\n`);
  }

  const cron = await query('select jobname, schedule, command from cron.job');
  for (const j of bySort(cron, 'jobname')) add('cron.sql', `\n-- ${j.jobname}: ${j.schedule}\n${j.command.trim().replace(/;$/, '')};\n`);
  return files;
}
