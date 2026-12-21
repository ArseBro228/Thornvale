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

The admin Test lab (docs/DEVELOPMENT.md, "The test lab") is switched on by hand on the **test** database
(`update public.lab_switch set enabled = true;`). Its migration reaches the live database at a release like any
other, but the switch stays off there and the server also refuses the lab on the live project by its ref.
Never switch it on on live.
