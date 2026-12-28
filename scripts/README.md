# Scripts

**In use** (the head of each file says how):

| Script | What for |
| --- | --- |
| `db-local.mjs` | `npm run db:local`: the whole backend on your own machine |
| `test-db.mjs` | `npm run test:db`: the server tests |
| `size.mjs` | `npm run size`: what a player downloads, against a budget |
| `spaces.mjs` | part of `npm run check`: words that run together because Svelte dropped the space between them (`--fix` writes it) |
| `sql-current.mjs` | `npm run sql:current`: writes `supabase/current/` (not in git): the server as it is now |
| `release-bundle.mjs`, `fingerprint.sql` | a release to a hosted database ([docs/RELEASES.md](../docs/RELEASES.md)) |
| `sim.mjs` | `npm run sim`: fight simulator for balance |
| `textcodes.mjs` (with `sqlscan.mjs`, `textcodes-*.sql`) | codes of log lines and errors |
| `i18n-*`, `serverphrases.mjs` | texts to translate; the preprocessor is part of the build |
| `placegen.ts` | spots for new places on the map |
| `shapes/fit.mjs` | measures the drawings of shapes and brews, after one has changed |
| `icons.mjs`, `art/` | icons and pictures |
| `headers.mjs` | the security headers of the site: part of the build ([docs/RELEASES.md](../docs/RELEASES.md), "Security headers") |
| `lib/` | what several of them share: applying migrations (`migrate.mjs`), a throwaway Postgres (`dbbox.mjs`), and a clock and dice for it (`clock.mjs`, `clock.c`) |

**Sources of old migrations.** Everything else wrote one migration, and is kept because the
migration names it as its source. Those migrations have run and are never edited, so the paths in them have to stay true:
do not move or rename these folders. Copy the newest one to start something similar; do not run an old one again.
One kind is gone: the copies of the text generator that migrations up to 0327 name (`l10nNNNN/gen.mjs` and its word list). `npm run l10n` is
the one that is left, and git keeps the old ones.
