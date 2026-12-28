# The map of the project

State: v0.42.0. The rules for writing code are in [../DEVELOPMENT.md](../DEVELOPMENT.md); this page is for finding the way.

## Parts

| Part | Where | Size |
| --- | --- | --- |
| Client | `src/components` (screens), `src/lib` (state, formulas, texts) | Svelte 5 + TypeScript, about 75,000 lines |
| Server | `supabase/migrations`, in order | about 2,470 SQL functions, 271 tables, 107 row rules |
| Regular work | pg_cron: `minute_run()` and a few smaller jobs | everything that happens while nobody looks |
| Checks | `tests/db` (server), `tests/unit` (client), `tests/e2e` (browser) | about 1,480, 300 and 14 tests; `npm run test:golden` compares two versions of the server |
| Content | tables filled by migrations | 974 lands, 4,900 places, 5,926 monsters, 2,082 quests |
| Languages | tables, edited in the admin panel; new texts are seeded by migrations | English in the source, Ukrainian |

There is no server program of our own. The browser talks to Supabase, and every rule of the game is a
database function. That is why one repository of SQL and one of Svelte are the whole game.

## What happens on a tap

1. A component calls `act('name', args)` or a store function (`src/lib/*.svelte.ts`).
2. `src/lib/net.ts` puts calls made close together into one request, `play()`, with a time limit and a retry.
3. `before_request()` runs first in the database: one account's writing calls stand in one queue (0304).
4. The function checks the rules, writes, and answers with codes; the client makes the sentence in the player's language.
5. The answer carries the parts of the hero's state that have changed since the last one (`play_parts()`, `src/lib/parts.ts`);
   `game.me` changes and the screens follow.
6. Other players hear of it over private realtime topics (`rt_send`) or with their next heartbeat (`pulse()`).

## Places to know

- `src/lib/types.ts`, `src/lib/game.svelte.ts` and `src/lib/i18n` are imported nearly everywhere: change them with care.
- Some fight functions are layers over older ones (`battle_act` over `battle_act_v0358` and so on). `npm run sql:current`
  writes the functions as they are today into `supabase/current/`; read that, never an old migration.
- Client formulas that mirror the server are held together by `tests/db/mirrors.test.mjs`.
- World tables and dictionaries lie beside the game on the website's hosting ("the shelf"), are kept on the player's device
  (IndexedDB) and asked for again only when `content_revs` says so.
- New screens are built from the shared parts: ../DEVELOPMENT.md, "How a screen is built".

## Decisions

| Decision | Why |
| --- | --- |
| Rules stay in SQL functions, the client only shows | nothing a player's browser says is believed; no second server to pay for |
| Work for heroes who are away is done when somebody looks, in blocks | a minute job for everybody would keep the free server busy all night |
| Real fights as samples, the rest worked out from them (heroes alone since v0.38.9, groups since v0.42.0) | the same pay for a quarter of the work, counted over thousands of fights |
| Test heroes act on an event or a longer beat, not by a job of their own | five of them took more of the server than two players |
| Old blow by blow reports go after three days, the fight itself after 14 | they were the fastest growing part of the 500 MB |
| Two settings of the login role for query plans (0322) instead of rewriting a hundred functions | one line, can be taken back at once |
| New goals count what the server writes down anyway | no extra request for the Day's Embers |
| Two parts instead of one big change | the lighter server reaches players weeks earlier, and each part can be tested as a whole |
| ComfyUI is a tool of the owner's PC, never a part of the game | the game runs without it; only finished WebP files are in the repository |

## Sites

`main` goes to the testers' site with the test database, `release` to the players' site with the live one.
A migration runs on the test database after the merge and on the live one with a release. See ../RELEASES.md.
