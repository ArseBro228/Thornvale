# Sites, databases and releases

Thornvale runs as three sites on one Cloudflare Pages project (`thornvale`)
and two Supabase databases.

| Site | Who | Branch | Database |
| --- | --- | --- | --- |
| https://thornvale.pages.dev | players | `release` (production branch) | live `xziudquvqhtipdupznku` |
| https://test.thornvale.pages.dev | testers | `test` (a copy of `main`, kept equal by .github/workflows/mirror-test.yml) | test `lbtgkxpsjhgdwwnicthx` |
| https://dev.thornvale.pages.dev | Arsen only (Cloudflare Access) | `dev` | test `lbtgkxpsjhgdwwnicthx` |

Cloudflare picks the database from the build's environment: Production
variables point at the live database, Preview variables at the test database.
Every other branch (`claude/...`) also gets a preview site on the test database.

## How a change travels

1. Open the PR against `main` as before. Run its new migration on the
   **test** database. Merging reaches testers and Arsen's private site, never players.
2. Release to players when Arsen says so:
   1. make a backup of the live database (`node scripts/backup.mjs`, see "Backups"): before **every** migration on live;
   2. run every migration that is on the test database but not yet live on the
      **live** database, in number order (with Arsen's OK, as always): see
      "Migrations on a hosted database" below;
   3. fast-forward `release` to `main` (`git push origin main:release`).
   Cloudflare then builds the players' site. The build reads the world's data and the dictionaries from the live database and puts
   them beside the game (since v0.41.6, see "The shelf"), so it has to come **after** the migrations. If it came first, nothing breaks: the
   game asks the server for what is newer. Look at https://thornvale.pages.dev/shelf.json afterwards; if it is missing, run the build again.

Never apply a migration to the live database for a change that is not being
released, and never push to `release` without a release.

The database goes first, the site second: for some minutes the old client talks to
the new database, and tabs that players left open do so for hours. A migration must
therefore not break the calls the released client makes.

`dev` is Arsen's own sandbox: bring it up to `main` with
`git push origin main:dev`, or push work there for him to try first.

## Migrations on a hosted database

`public.migration_log` (since 0307) says which files a database has: `name`, `md5` of the file and `applied_at`.

1. What does it have? In its SQL editor:
   `select name from public.migration_log order by name desc limit 1;`
2. Make the text and try it. It holds every newer migration in one transaction, and the trial undoes everything at the end:
   ```bash
   node scripts/release-bundle.mjs --after 0307 > trial.sql
   node scripts/release-bundle.mjs --after 0307 --go > release.sql
   ```
   Paste `trial.sql` into the SQL editor. It answers "TRIAL OK, nothing was changed" if everything would work.
3. Paste `release.sql`. All files are in and noted in `migration_log`, or none is.
4. Compare with the test database: run `scripts/fingerprint.sql` in both SQL editors. The same md5 in a row means the same
   functions, rights, columns, triggers, indexes and cron jobs. (Rows of content tables are not compared.)
5. Now move `release`.

- The text refuses a database that is not where `--after` says, one with a gap before it, and a second run.
- A database without `migration_log` (before 0307) needs `--no-log`. Nothing can be checked then, so compare fingerprints
  first: the live database must equal a local one that stops at the same number.
- `--to 0306` stops early.
- One transaction keeps its locks until the end, and players wait that long: the trial, too. It takes every table of the game at one moment, before the
  first file (v0.42.6): taken one after the other, the migration and a player's request could wait for each other, and one of them would be ended. If the
  game is so busy that there is no such moment for half a minute, it gives up and has changed nothing: try again. With many or slow
  migrations choose a quiet hour. A request waits 8 seconds at most, then the page says that the server is busy: what was clicked in that time has to be clicked again.
- Tables of the login and of the live channels are among them, because a hosted project borrows them for every change of a row rule. Nobody can sign in meanwhile; whoever is
  signed in stays so (a renewal of the login that fails with 5xx is tried again), and the pages join their channels again by themselves.
- What takes long while the locks are held shows with `\timing on` before the trial in `psql`. New items are the slowest part: `named_item_fit()` took 36 ms for each. Since 0325
  the plain items have an index and the text plans every question once: 5 ms. A whole table is tidied by hand ("Storage"), not in the release.
- The SQL editor has limits for the length of a text and for time that have not been tried with these files. If it refuses,
  run the file with `psql "$DB" -v ON_ERROR_STOP=1 -f release.sql` and the connection string from **Connect**, or make
  smaller steps with `--to`.
- An applied migration is never edited. A mistake in one is corrected by the next.

## After 0307 (v0.39.9)

Look once, first on the test project:

- `select proname from pg_proc where pronamespace = 'public'::regnamespace and has_function_privilege('anon', oid, 'execute') order by 1;` names
  those of `select public.visitor_functions();`, and no other.
- Which address does the login see? After one wrong login by hero name: `select name_lower, addr from public.login_attempts order by at desc limit 3;`.
  `addr` holds a long code, and another one from another connection (a phone without Wi-Fi). Empty: the server is told no address, and the limit
  counts by name alone, as before.
- Tabs that were open before the release keep the way they listen. **A week after the release** it is not needed any more:
  switch off **Realtime → Settings → Allow public access**, and in a later migration take `settlements` and `sieges` out of the publication
  `supabase_realtime`.

## After 0309 (v0.40.2)

Once on the test project, with accounts made for it (never with a real player's):

- Delete an account under Settings, Account. Then `select count(*) from auth.users where id = '...';` answers 0, and the same for
  `auth.identities` and `auth.sessions` by `user_id`. The function runs as `postgres`, which may delete from `auth.users` on the local
  Supabase; on a hosted one this is the first thing to look at.
- `select * from public.tick_log where part = 'farewell';` has run in the last two minutes and has no `last_error`.
- Change the e-mail address of a saved account: which letters come, and does the link bring the player back? See docs/EMAIL.md for the
  sender and "Secure email change". The address must be among the redirect addresses.
- `/privacy`, `/privacy-uk`, `/terms` and `/terms-uk` open on the site, also in a browser that had the game open before.

## After 0352 (v0.42.6)

First on the test project, with the site of `test`:

- **Every call once.** In the game send a letter or give the guild a coin, then `select n, keys from public.call_counts order by win desc limit 3;`: your
  account has a key or two. None: the header `x-client-info` does not reach the database, and a lost answer is not noticed. Nothing else changes.
- **How often.** `update public.net_tune set val = 10 where key = 'asks_per_min';` and reload the game a few times: "Too many requests" appears.
  Then set it back to 600. It never appears: the Data API opens a new connection for every request, and the counters of questions rest.
- **Tables.** `select count(*) from information_schema.role_table_grants where table_schema = 'public' and grantee = 'anon';` answers 0. The shops still
  show their goods, the bestiary its loot, `/watch` its heroes.
- **The shelf.** The log of the next build names no table as "left out": it reads the world with `world_page()` now.
- **A password from the administration.** Only on the test project, with an account made for it: log in, let the admin panel set a new password for its hero, then
  `select (select count(*) from auth.sessions where user_id = '...') + (select count(*) from auth.refresh_tokens where user_id = '...');` answers 0. If the admin panel shows an error
  instead, the function may not delete there on a hosted project: tell the developer, nothing else is touched by it.
- **Errors.** The admin panel, Errors, has the kind `server` now: inner errors of the database that players ran into. Look there on the first evening.
- After every upgrade of the Data API by Supabase look at the shops once more: `asked_plain()` knows what the questions of the game look like. If lists stay empty and the browser's
  console says "Bad request": `update public.net_tune set val = 0 where key = 'plain_only';` helps at once.

**Going back.** The site alone: in Cloudflare Pages choose the deployment before and "Rollback". Do not build the old version anew: before v0.42.6 the build read the tables as a visitor, and
visitors read no table any more, so the site would come without its shelf. The database stays as it is, the old site works with it. One limit too tight: its row in `net_tune` (0 = no limit).
All of the looks at requests: `alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';` (and back with `set pgrst.db_pre_request = 'public.before_request'`).

## Security headers

`public/_headers` tells the browser what a page of the site may do. The build works out the content security policy (`scripts/headers.mjs`) and
writes it into `dist/_headers`; `vite preview` and so `npm run test:e2e` run with the policy enforced. On the sites it only reports, for now:
what it would have stopped is in the admin panel, Errors, kind `policy`. To enforce it, take `-Report-Only` off the name of the header, when

1. test.thornvale.pages.dev was played with Safari, Firefox and a phone (map, fight, hero screens, guide, `/watch`), and
2. a week on the players' site brought no `policy` line that belongs to the game.

If Cloudflare Web Analytics is switched on for the project, its script (`static.cloudflareinsights.com`) shows up there: allow it or switch it off.
Something new on a page (a font, a picture or a service from another address) has to be allowed in `scripts/headers.mjs` first.

## Settings for new accounts

These are switches in the dashboards, by hand, on both projects:

1. Supabase → **Authentication → Rate Limits**: keep the limit for anonymous sign-ins per hour and address low (30 is the default) and look at the ones for
   sign-ups and token refreshes. Several players behind one mobile network share an address, so do not go far below it.
2. Admin panel → **Moderation → chat settings**: global chat from level 3 to 5. It holds for everybody, not only for guests.
3. A captcha (Supabase → **Authentication → Attack Protection**, Cloudflare Turnstile) is the real answer, but **do not switch it on yet**: the game does not send
   the captcha's token, so nobody could log in or start as a guest. The client has to learn it first (`options.captchaToken` in the calls of
   `supabase.auth`, and `https://challenges.cloudflare.com` in `script-src` and `frame-src` of the policy).

## What GitHub should ask for

`.github/workflows/ci.yml` checks every pull request; nothing makes GitHub wait for it until a rule says so. By hand, once
(repository **Settings → Rules → Rulesets**), for `main` and `release`: require the status check `passed`, block force pushes
and deletions. Not for `test`: the mirror pushes to it by force.

## The test lab

The admin Test lab (docs/DEVELOPMENT.md, "The test lab") is switched on by hand, per database
(`update public.lab_switch set enabled = true;`, off again with `false`). Its migrations (0222, 0224) reach the
live database at a release like any other and the switch starts off there. Since v0.31.5 it may be switched on on
live too (Arsen's call, 2026-12-21): the same lab, and real players see and meet its test heroes there.
Test heroes that live on the server move with the heartbeats of the players since 0323 (v0.42.0): nobody online, no turn. The cron job `tv-lab-life` of
0225 is gone; `select jobname from cron.job` names `tv-minute`, `tv-trade-tick` and `tv-war-tick`.

## Memory

The database of the free plan has about 400 MB of memory, of which its own cache takes 224 MB. A connection of the Data API starts with 1 MB
and keeps the prepared work of every function it has ever run: 34 MB after the first hero's state, 54 MB after a blow, **75 to 83 MB** once its
players have done a bit of everything. Two of them and the cache fill 380 of the 400 MB; a third does not fit. When memory is short, the server
moves it to the disk and back and every request waits, while the processor has nothing to do (2026-12-26, with two players online). So:

- **Pool size of the Data API: 2** on the live database (dashboard, Integrations, Data API, Settings). Never more on this plan. Empty means ten. Measured
  with 60 players on a copy of the same size: with ten connections 9 of 10 requests failed, with four 3 of 4, with two none.
- A connection renews itself after half an hour and begins small again. `select usename, count(*), min(backend_start) from pg_stat_activity group by 1;`
  shows how many there are; two of `authenticator` are right.
- Background work has connections of its own on top: the minute takes 17 MB for a moment, with a group in Auto-Battle 110 to 120 MB. The test heroes have
  none since 0323: they move over the players' connections.
- The client has at most four requests on their way beside a batch (`lanes` in `src/lib/net.ts`).
- Keep the dashboard of the live database open only as long as you need it: its pages run heavy questions of their own.
- Signs of it: the memory and swap charts under Observability, "canceling statement due to statement timeout" in the
  Postgres log, and `cron.job_run_details` with jobs that take minutes instead of a second.
- The lasting cure is more memory: the Pro plan with its 1 GB, and then the pool may grow again.

## How many players fit

Measured for v0.41.6 with `tests/load` on a small copy (170 MB of memory, 0.8 of a processor core, two connections; its README says how), with
players who stand about, run Auto-Battle, fight by hand and click:

| At once | Failed requests | A request takes | Processor |
| --- | --- | --- | --- |
| 60 players | none | 62 ms, 95 of 100 under 0.13 s | 31% of a core |
| 120 players | none | 156 ms, 95 of 100 under 0.6 s | 58% of a core |
| 60 who all reload at the same moment | 1 of 100 (the game asks again) | 2.2 s, all in after 20 s | |
| 30 who come back together after 8 hours of Auto-Battle, 30 who play | none | 0.6 s; the replays take turns | 67% of a core |

v0.42.5 needs two fifths less processor for the same 60 players (31 -> 19% of a core on a copy with 0.8 of a core and 600 MB, both versions measured in turn), a third
less for ten players with twenty test heroes, and 3 instead of 14 seconds for an hour in which nobody plays. The more a hero owns, the more it is.

The hosted server is slower than that machine, and its core is shared. What a month of the free plan allows, for all databases of the
organization together:

- **Traffic, 5 GB:** about 1 MB per player and hour. A first visit costs the server 33 KB, one after an update 29 KB.
- **Logs, 1 GB:** every request to the Data API writes 1.6 to 1.8 KB of logs, so this limit comes first. "Errors only" under Project Settings,
  Logs ("Log volume control", a feature preview) stops counting requests that went well; they are not shown either then.
- **Realtime, 200 connections:** one per open game.
- **Database, 500 MB**, see the next chapter.

## Storage

At 500 MB the database of the free plan only answers questions and takes nothing new. `select pg_size_pretty(pg_database_size(current_database()));` says where it stands, and
`select relname, pg_size_pretty(pg_total_relation_size(relid)) from pg_statio_user_tables order by pg_total_relation_size(relid) desc limit 15;` where it goes.

- A changed or deleted row keeps its room on the disk until a new one takes it; the file never gets smaller by itself. That holds for a **trial** as well: it undoes what it wrote, and
  the room it took stays. So a migration does not change a whole big table. Such tidying is run by hand after the release, once, at a quiet hour.
- **After 0323 (v0.42.0)**, a day later, when the hourly sweep has emptied the old reports of fights: each line on its own in the SQL editor. The table is locked for up to two
  seconds each time. A world of 1,091 heroes had 163 MB before the release, 159 after it, and 138 after these lines when all its fights were more than three days old (156 when all
  of them were newer):
  ```sql
  update public.translations set source = null where source = key;   -- the English a second time, 63,000 rows; nobody loads the dictionary anew
  vacuum (full, analyze) public.translations;
  vacuum (full, analyze) public.battles;
  ```

## The shelf

A new device needs 4.5 MB of lands, monsters, items, skills and words, and the hosting of the website has no limit of traffic. So the build of
`release` and `test` (`theShelf()` in `vite.config.ts`, `scripts/lib/shelf.mjs`) reads them once from the site's own database and lays them
beside the game: `/shelf.json` names every file and its revision, `/shelf/*` are the files. The game uses a copy only if the server
(`content_revs()`) names the same revision, and asks the server for everything else, so a missing or old shelf costs traffic and nothing more.

- What the site has already is taken from the site: a build costs the database only what is new.
- Since v0.42.0 the dictionaries lie there twice: whole (`words`) for pages of an older release, and in three pieces (`pieces`) that come one after another; `/shelf.json` itself carries
  the texts of the start page. Without `pieces` a player with a translation waits for the whole dictionary, as before.
- Also since v0.42.0 a visitor of the start page loads the world's tables from here while reading (0.9 MB, not on a device that saves data).
- Every other branch builds without it. `SHELF=1 npm run build` lays it out from the database in `.env`.
- On `test` the build at the merge comes before the migration of the test database. The next build catches up.

## Backups

Nobody else keeps one: a wrong migration or a slip in the admin panel is final without your own copy.

`node scripts/backup.mjs` on your own computer (`--test` for the test database). It needs Docker Desktop running, or the
PostgreSQL 17 programs `pg_dump` and `psql`. The first time it asks for the host of the session pooler (Supabase: Connect ->
Session pooler; the direct address works only over IPv6, the transaction pooler on port 6543 cannot be used for a dump).
It asks for the database password every time and keeps it nowhere. The file goes to `ThornvaleBackups` in your home folder; the
newest 14 stay. It says how many heroes it saw: compare that with the admin panel.

- When: before every migration on the live database, and at least once a week.
- The files hold e-mail addresses and password hashes. Never into the repository, an artifact of a build, a chat or a shared folder.
- What is in it: the schemas `public` (the game) and `auth` (accounts and logins). Not in it: the settings of the Supabase dashboard, files in Storage,
  and what the game needs outside those schemas: the cron jobs, the policy "tv listen" on `realtime.messages` (without it nobody hears live news)
  and three settings of the Data API's role: the look at every request (0304, `pgrst.db_pre_request`) and how it plans (0322, `plan_cache_mode`, `random_page_cost`).
  `OUTSIDE` in `scripts/lib/pgtools.mjs` holds these, and `restore.mjs` puts them back.

**Putting one back.** Into a new or a spare project, never straight over the live one:

```
node scripts/restore.mjs <your home folder>/ThornvaleBackups/tv-20261224-1830.dump <reference of the project>
```

The reference is the first part of the project's address, before `.supabase.co`. The script asks for the host of that project's session pooler and for its
password, says what stands in the project, and replaces all of it once you type the reference. At the end it compares the project with the file: heroes, items,
accounts and their logins, tables, functions, who may read and call what, the jobs. "All of it is there" is the only good end. Use the script and not
`pg_restore` alone: the tables of the logins belong to the host and stay empty then, and a new project has rights of its own that must go first.

What is left to do by hand:

1. The settings of a new project: docs/DEVELOPMENT.md, "First-time Supabase setup", steps 2 to 4, and "Memory" and "Settings for new accounts" on this page.
2. The settings of the site at Cloudflare: `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` of the new project, and `VITE_SUPABASE_MOVED_FROM` with
   the reference of the **old** one. A browser keeps its login under the name of the project. With this setting it takes the login along, so nobody has to log in
   again, and guests, who have no password, keep their hero. Then build the site anew.
3. Log in once as an admin, once by hero name and password, and open the game once in a browser that was a guest before.

This was tried on 2026-12-28 on a local database set up like a hosted project (the owner of the database may not change the tables of the logins): every hero,
item, account, login, function and right came back, and the game ran on it. **Not yet on a hosted project**: do it once on a spare one, so that the first time
is not the day you need it. Only two projects are free, so the test project can be the spare one: make a backup of it first (`node scripts/backup.mjs --test`) and put
that one back afterwards, because the data of real players has no place in it.

## The background work (since 0305)

Migration 0305 (v0.39.7) switches the cron jobs over by itself. After running it look at
`select jobname, command from cron.job`: `tv-minute` must say `call public.minute_run()`, `tv-trade-tick` and `tv-war-tick` must
call `public.tick_part(...)`. If the migration warned that the jobs were not changed, run its last block by hand. Two minutes
later the admin panel (World, Overview) shows "Background work: last run ... ago"; it also names parts that fail or are late,
and warns when the database is over 350 MB.
