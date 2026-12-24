# The map of the project

State: v0.39.8. The rules for writing code are in [../DEVELOPMENT.md](../DEVELOPMENT.md); this page is for finding the way.

## Parts

| Part | Where | Size |
| --- | --- | --- |
| Client | `src/components` (screens), `src/lib` (state, formulas, texts) | Svelte 5 + TypeScript, about 68,000 lines |
| Server | `supabase/migrations`, in order | about 2,330 SQL functions, 247 tables, 108 row rules |
| Regular work | pg_cron: `minute_run()` and a few smaller jobs | everything that happens while nobody looks |
| Checks | `tests/db` (server), `tests/unit` (client), `tests/e2e` (browser) | about 1,120, 90 and 11 tests |
| Content | tables filled by migrations | 974 lands, 4,829 places, 5,898 monsters, 2,061 quests |
| Languages | tables, edited in the admin panel; new texts are seeded by migrations | English in the source, Ukrainian |

There is no server program of our own. The browser talks to Supabase, and every rule of the game is a
database function. That is why one repository of SQL and one of Svelte are the whole game.

## What happens on a tap

1. A component calls `act('name', args)` or a store function (`src/lib/*.svelte.ts`).
2. `src/lib/net.ts` puts calls made close together into one request, `play()`, with a time limit and a retry.
3. `before_request()` runs first in the database: one account's writing calls stand in one queue (0304).
4. The function checks the rules, writes, and answers with codes; the client makes the sentence in the player's language.
5. `get_my_state()` sends the new state; `game.me` changes and the screens follow.
6. Other players hear of it over private realtime topics (`rt_send`) or with their next heartbeat (`pulse()`).

## Places to know

- `src/lib/types.ts`, `src/lib/game.svelte.ts` and `src/lib/i18n` are imported nearly everywhere: change them with care.
- Some fight functions are layers over older ones (`battle_act` over `battle_act_v0358` and so on). `npm run sql:current`
  writes the functions as they are today into `supabase/current/`; read that, never an old migration.
- Client formulas that mirror the server are held together by `tests/db/mirrors.test.mjs`.
- World tables are kept on the player's device (IndexedDB) and asked for again only when `content_revs` says so.

## Sites

`main` goes to the testers' site with the test database, `release` to the players' site with the live one.
A migration runs on the test database after the merge and on the live one with a release. See ../RELEASES.md.
