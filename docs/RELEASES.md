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
   1. run every migration that is on the test database but not yet live on the
      **live** database, in number order (with Arsen's OK, as always);
   2. fast-forward `release` to `main` (`git push origin main:release`).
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
