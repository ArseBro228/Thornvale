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
      **live** database, in number order (with Arsen's OK, as always);
   3. fast-forward `release` to `main` (`git push origin main:release`).
   Cloudflare then builds the players' site.

Never apply a migration to the live database for a change that is not being
released, and never push to `release` without a release.

`dev` is Arsen's own sandbox: bring it up to `main` with
`git push origin main:dev`, or push work there for him to try first.

## The test lab

The admin Test lab (docs/DEVELOPMENT.md, "The test lab") is switched on by hand, per database
(`update public.lab_switch set enabled = true;`, off again with `false`). Its migrations (0222, 0224) reach the
live database at a release like any other and the switch starts off there. Since v0.31.5 it may be switched on on
live too (Arsen's call, 2026-12-21): the same lab, and real players see and meet its test heroes there.
Migration 0225 (v0.31.6) adds a cron job, `tv-lab-life` (`call public.lab_live_run()` every minute), for test
heroes that live on the server; it does nothing while the lab is off or no hero has been told to live. After
running 0225 check `select jobname, command from cron.job` and, a minute later,
`select status, return_message from cron.job_run_details order by start_time desc limit 3`.

## Backups

Nobody else keeps one: a wrong migration or a slip in the admin panel is final without your own copy.

`node scripts/backup.mjs` on your own computer (`--test` for the test database). It needs Docker Desktop running, or the
PostgreSQL 17 programs `pg_dump` and `psql`. The first time it asks for the host of the session pooler (Supabase: Connect ->
Session pooler; the direct address works only over IPv6, the transaction pooler on port 6543 cannot be used for a dump).
It asks for the database password every time and keeps it nowhere. The file goes to `ThornvaleBackups` in your home folder; the
newest 14 stay. It says how many heroes it saw: compare that with the admin panel.

- When: before every migration on the live database, and at least once a week.
- The files hold e-mail addresses and password hashes. Never into the repository, an artifact of a build, a chat or a shared folder.
- What is in it: the schemas `public` (the game) and `auth` (accounts). Not in it: the cron jobs (they come back with migrations
  0305 and 0225: run the last block of 0305 again), settings of the Supabase dashboard, files in Storage.

**Putting one back.** Into a new or a spare project, never straight over the live one:

```
docker run --rm -it -v "<your home folder>/ThornvaleBackups:/b" postgres:17 pg_restore --clean --if-exists --no-owner -h <pooler host> -p 5432 -U postgres.<project> -d postgres -W /b/tv-20261224-1830.dump
```

Some lines about roles, the schema `auth` and things that are already there are normal ("errors ignored on restore"). Then
compare `select count(*) from public.characters`, `auth.users` and `public.inventory` with the original, and sign in once. This
was tried on a local copy of the database (every hero, item, function and right came back), **not yet on a hosted project**: do it
once on a spare project, so that the first time is not the day you need it. Accounts are the part to look at there, because the
host owns the schema `auth`.

## The background work (since 0305)

Migration 0305 (v0.39.7) switches the cron jobs over by itself. After running it look at
`select jobname, command from cron.job`: `tv-minute` must say `call public.minute_run()`, `tv-trade-tick` and `tv-war-tick` must
call `public.tick_part(...)`. If the migration warned that the jobs were not changed, run its last block by hand. Two minutes
later the admin panel (World, Overview) shows "Background work: last run ... ago"; it also names parts that fail or are late,
and warns when the database is over 350 MB.
