-- Is this database the same as another one? Paste into the SQL editor of both and compare: one row for each part, the same
-- md5 = the same thing. Reads only, takes less than a second. Not looked at: the rows of the content tables.
-- "execute grant" and "table grant" of a local `supabase start` differ from a hosted database, which opens nothing by itself.
with f as (
  select 'function' part, p.oid::regprocedure::text || ' ' || md5(p.prosrc || '|' || p.prosecdef || '|' || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
         || '|' || pg_get_function_result(p.oid)) line
    from pg_proc p where p.pronamespace = 'public'::regnamespace and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
  union all select 'execute grant', p.oid::regprocedure::text || ' ' || r
    from pg_proc p, unnest(array['anon', 'authenticated']) r where p.pronamespace = 'public'::regnamespace and has_function_privilege(r, p.oid, 'execute')
     and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
  union all select 'column', c.oid::regclass || '.' || a.attname || ' ' || format_type(a.atttypid, a.atttypmod) || ' ' || a.attnotnull || ' ' || coalesce(pg_get_expr(ad.adbin, ad.adrelid), '')
    from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped left join pg_attrdef ad on ad.adrelid = c.oid and ad.adnum = a.attnum
   where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'm', 'p') and c.relname !~ '^_'
  union all select 'table grant', c.oid::regclass || ' ' || r || ' ' || pr || ' rls=' || c.relrowsecurity
    from pg_class c, unnest(array['anon', 'authenticated']) r, unnest(array['select', 'insert', 'update', 'delete']) pr
   where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'm', 'p') and c.relname !~ '^_' and has_table_privilege(r, c.oid, pr)
  union all select 'index', indexdef from pg_indexes where schemaname = 'public' and tablename !~ '^_'
  union all select 'policy', concat_ws('|', tablename, policyname, cmd, roles::text, qual, with_check) from pg_policies where schemaname = 'public'
  union all select 'trigger', pg_get_triggerdef(t.oid) || ' ' || t.tgenabled::text from pg_trigger t join pg_class c on c.oid = t.tgrelid where c.relnamespace = 'public'::regnamespace and not t.tgisinternal
  union all select 'constraint', conrelid::regclass || ' ' || conname || ' ' || pg_get_constraintdef(oid) from pg_constraint where connamespace = 'public'::regnamespace and contype <> 'n' and conrelid <> 0 and conrelid::regclass::text !~ '^(public\.)?_'
  union all select 'realtime', schemaname || '.' || tablename from pg_publication_tables where pubname = 'supabase_realtime'
  union all select 'cron', schedule || ' ' || command from cron.job
)
select part, count(*) things, md5(string_agg(line, E'\n' order by line collate "C")) md5 from f group by part order by part;
