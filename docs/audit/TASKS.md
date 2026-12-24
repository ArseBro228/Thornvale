# Tasks

State on 24 December 2026. "done" names the version that holds it: tested, in the pull request of that round.
"open" is free to take. Effort and priority are explained in [README.md](README.md).

## Trades, items and gold

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| ECO-01 | A piece is sold, sent, stored or taken apart exactly once | P0 | S | done, v0.39.6 |
| ECO-02 | Time away is paid exactly once | P0 | XS | done, v0.39.6 |
| ECO-03 | Stat and web points are spent exactly once | P0 | S | done, v0.39.6 |
| ECO-04 | Runes stay with one owner | P0 | S | done, v0.39.6 |
| ECO-05 | A trade closes only with everything both sides offered | P1 | S | done, v0.39.6 |
| ECO-06 | Gold of open guild orders comes back when a guild ends | P1 | XS | done, v0.39.6 |
| ECO-07 | Medicine past the belt is neither paid for nor lost | P2 | S | done, v0.39.6 |
| ECO-08 | A trade closes only on the offer both sides have seen | P2 | S | done, v0.39.6 |
| ECO-09 | Materials of a ship that is broken up are not lost | P2 | XS | done, v0.39.6 |
| ECO-10 | Should trade cargo travel by letter? | P3 | XS | owner decides |
| ECO-11 | New columns of `inventory` cannot stop parcels and listings | P3 | S | done, v0.39.6 |

## Database

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| DB-01 | The state of a hero is built once | P0 | M | done, v0.39.7 |
| DB-02 | Group Auto-Battle no longer holds up players or the minute job | P0 | S | done, v0.39.7 |
| DB-03 | A light heartbeat | P1 | XS | done, v0.39.7 |
| DB-04 | Crowded places: sixty heroes and the true number | P1 | S | done, v0.39.7 |
| DB-05 | Finished duels are cleared | P1 | XS | done, v0.39.7 |
| DB-06 | Old rows are cleared once an hour | P1 | S | done, v0.39.7 |
| DB-07 | One bad row cannot stop the background work | P1 | XS | done, v0.39.7 |
| DB-08 | Backups: `scripts/backup.mjs`; somebody has to run it | P0 | S | done, v0.39.7; owner runs it |
| DB-09 | Send only the parts of the state that changed | P2 | M | open |
| DB-10 | 12.8 MB of world tables for each new device | P3 | L | open, partly eased by PERF-07 |
| DB-11 | Failing background work is shown to the admins | P2 | S | done, v0.39.7 |
| DB-12 | Missing indexes | P4 | XS | done, v0.39.7 |
| DB-13 | Two buyers at the same moment: lock order | P4 | S | done, v0.39.6 (the call is asked again) |

## Client

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| CLI-01 | A bad line at the start no longer looks like "no hero" | P1 | S | done, v0.39.8 |
| CLI-02 | Accept in a trade means the offer on the screen | P1 | S | done, v0.39.8 |
| CLI-03 | A fight whose last answer was lost ends | P1 | S | done, v0.39.8 |
| CLI-04 | Crashes reach the admin panel | P1 | M | done, v0.39.8 |
| CLI-05 | A stalled answer is given up and asked again | P2 | S | done, v0.39.8 |
| CLI-06 | Letters with a wrong device clock | P2 | XS | done, v0.39.8 |
| CLI-07 | A failed reload keeps the data that is there | P2 | S | done, v0.39.8 |
| CLI-08 | A new hero hears personal news at once | P2 | XS | done, v0.39.8 |
| CLI-09 | The game runs without browser storage | P2 | S | done, v0.39.8 |
| CLI-10 | Log out: this device only, also offline | P2 | S | done, v0.39.8 |
| CLI-11 | Chat rooms come back after an error | P2 | XS | done, v0.39.8 |
| CLI-12 | Readable errors, a login that ran out is renewed | P2 | S | done, v0.39.8 |
| CLI-13 | Windows whose file is missing say so | P2 | S | done, v0.39.8 |
| CLI-14-16 | Heartbeat, sieges and login after an error | P3 | XS | done, v0.39.8 |
| CLI-17 | Very old tabs are asked to reload | P3 | S | done, v0.39.8 |
| CLI-18-20 | Late market answers, windows outside the safety net, small ones | P3 | S | done, v0.39.8 |

## Checks

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| QA-01 | Checks on every pull request (GitHub Actions) | P1 | S | done with v0.39.8; the owner makes them required |
| QA-02 | Server tests side by side: 13 minutes down to under 4 | P1 | S | done with v0.39.8 |
| QA-03 | `migration_log`, release bundle and fingerprint | P1 | S | done, tools with v0.39.8, table with 0307 |
| QA-04 | Tests for sixty-odd player functions that had none; the rest is listed in `tests/db/untested.json` | P2 | M | done with v0.39.8, the list only shrinks |
| QA-05 | A smoke test in a real browser | P2 | S | done with v0.39.8 |
| QA-06 | Two tests that failed by chance | P2 | XS | done with v0.39.8 |
| QA-08 | A local backend with one command, docs that are true | P2 | S | done with v0.39.8 |
| QA-09, 10, 12 | Edited migrations are noticed, Node version pinned, two static checks | P3 | XS | done with v0.39.8 |
| QA-11 | Test on the same Postgres version as the hosted databases | P3 | S | needs the version from the owner |
| QA-13 | Unit tests for risky client logic | P3 | M | partly done, rest open |

## Architecture

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| ARCH-01 | Checks run by themselves | P1 | S | done with v0.39.8 |
| ARCH-02 | `npm run sql:current` writes the server as it is today | P1 | S | done with v0.39.8 |
| ARCH-03, 04 | Failed requests are not taken for missing content | P2 | S | done, v0.39.8 |
| ARCH-05 | Fight functions grew in layers: flatten before the next class | P2 | M | open |
| ARCH-06 | One action wrapper instead of twelve | P2 | M | open |
| ARCH-07 | Server functions that nothing calls | P3 | S | open |
| ARCH-08 | Timers follow the clock of the server | P2 | S | done, v0.39.8 |
| ARCH-09, 10 | Client formulas and calls are compared with the server by tests | P2 | S | done with v0.39.8 |
| ARCH-11, 12 | Split `game.svelte.ts` and `types.ts`, two import cycles | P3 | M | open |
| ARCH-13, 15 | Dead client code, outdated docs | P3 | S | done, v0.39.8 |
| ARCH-14 | One translation generator instead of 99 copies | P3 | S | open |
| ARCH-16 | Split `WorldMap.svelte` when the map changes next | P4 | L | open |

## Speed

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| PERF-01, 02 | Screens are loaded when opened; a release changes few files | P1 | M | done, v0.40.1 |
| PERF-03 | Timer bars do not repaint the page | P1 | XS | done, v0.39.8; last one v0.40.1 |
| PERF-04 to 06 | Map pictures, old tabs, service worker and icons | P2 | S | done, v0.39.8 |
| PERF-07 | World tables stay when a translation is corrected | P2 | M | done, v0.40.1 |
| PERF-08 | Map shapes are kept on the device | P3 | M | done, v0.40.1 |
| PERF-09, 10 | Old patch notes and server phrases on demand | P3 | S | done, v0.40.1 |

## Access and conduct

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| SEC-01, 11 | Each player reads their own hero and guild, not others' | P1 | S | done, v0.39.9 |
| SEC-02 | The weather is worked out once for everybody | P1 | S | done, v0.39.7 |
| SEC-03 | Limits for every kind of writing call | P2 | M | done, v0.39.9 |
| SEC-04, 08 | Requests to other players and letters follow the rules of the chat | P2 | S | done, v0.39.9 |
| SEC-05 | Links from e-mails ask before they change the account | P2 | S | done, v0.39.8 |
| SEC-06 | Live news comes from the server only | P2 | M | done, v0.39.9 |
| SEC-07 | New functions are closed until opened | P2 | S | done, v0.39.9 |
| SEC-09 | Log in by name: fairer limits | P2 | S | done, v0.39.9 |
| SEC-10 | Security headers; the content policy only reports at first | P2 | S | done, v0.39.9 |
| SEC-12 | Settings for guests and sign-ups | P3 | S | owner, steps in RELEASES.md |
| SEC-13 | Small hardening | P4 | XS | done, v0.39.9 |

## Product

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| PROD-01 | Isle quests are settled when a hero sails | P1 | S | done, v0.40.0 |
| PROD-02 | Classes can be learned after the isle | P1 | S | done, v0.40.0 |
| PROD-03 | Privacy page, terms, deleting an account, taking the data along | P1 before launch | M | done, v0.40.2; the owner fills in name, contact and minimum age |
| PROD-04, 05, 15 | Guests save their hero, crashes, password after the e-mail | P1 | S | done, v0.39.8 |
| PROD-06 | Numbers for the owner: return, story, gold | P1 | S | done, v0.40.0 |
| PROD-07 | Journal in two parts, "While you were away" | P1 | M | done, v0.40.0 |
| PROD-08 | Ten isle quests nobody could finish | P2 | S | done, v0.40.0 |
| PROD-09 | The Briar King fits those who fight him | P2 | S | done, v0.40.0 |
| PROD-10, 11 | Next step after level 30, wrong guide lines | P2 | S | done, v0.40.0 |
| PROD-12, 13 | A way to reach us, a picture for shared links | P2 | XS | done, v0.40.0 |
| PROD-14 | A call for help reaches party, guild and friends | P2 | S | done, v0.40.0 |
| PROD-16 | Court tasks show in the quest log | P2 | S | done, v0.40.0 |
| PROD-17, 18 | A question before selling good pieces, forests for tier 15 | P3 | S | done, v0.40.0 |
| O-02 | How far the first quests of each side are | idea | XS | done, v0.40.0 |
| O-01, O-03 to O-12 | Ideas (shorter first walk, push news, achievements, gear sets...) | idea | S to L | owner chooses |

## Screens and accessibility

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| UX-01 | Your own health stays in sight on phones | P1 | S | done, v0.40.3 |
| UX-02 | The steward's next step in every language | P1 | XS | done, v0.40.3 |
| UX-03 | Screen readers hear the fight and its end | P1 | S | done, v0.40.3 |
| UX-04, 05 | Keyboard focus in fights and windows | P2 | M | done, v0.40.3 |
| UX-06 | Browser Back closes a window | P2 | S | done, v0.40.3 |
| UX-07 | Cards do not cover the chat | P2 | XS | done, v0.40.3 |
| UX-08 | The hero's name on narrow phones | P2 | S | done, v0.40.3 |
| UX-09, 10 | Cut answers, broken words | P2 | XS | done, v0.40.3 |
| UX-11, 12 | Questions before losing something, clear buttons | P2 | XS | done, v0.40.3 |
| UX-13 | The end of a fight in sight | P2 | S | done, v0.40.3 |
| UX-14 | City buildings open in sight | P2 | S | done, v0.40.3 |
| UX-15, 16 | Race picker and the World button | P2 | XS | done, v0.40.3 |
| UX-17, 18 | Text boxes, the language mark | P2 | XS | done, v0.40.3 |
| UX-19 | Duels on phones like other fights | P2 | M | done, v0.40.3 |
| UX-20 | Trades on phones: both offers first | P2 | S | done, v0.40.3 |
| UX-21, 22 | Larger touch targets, announcements | P2 | XS | done, v0.40.3 |
| UX-23 to 29 | Contrast, small numbers, smaller things | P3 | S | done, v0.40.3 |
| UX-30 | Party fights: tighter rows on a 360 px phone | P3 | S | open |
| UX-31 | Duels: keep the keyboard focus when the skill bar changes | P3 | XS | open |
| UX-32 | Windows that open by themselves wait until a fight is over | P2 | XS | done, v0.40.4 |
