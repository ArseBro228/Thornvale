# Report

24 December 2026. The work started from v0.39.5 (migration 0303) and ended with v0.40.3 (0310).
A second audit the same evening went from v0.40.4 to v0.41.0 (0312 to 0317).
A third pass on 27 and 28 December went from v0.41.6 (0321) to v0.42.0 (0330); its second part is in work.

## What is better

| For | What |
| --- | --- |
| Players | Trades, auctions, mail and orders keep every item and coin, also with two tabs open. Isle quests can all be finished. Phone fights show your own health. A first visit loads less than half. Accounts can be deleted, their data downloaded. |
| The server | A tap of an experienced hero takes 34 ms instead of 137. The list of heroes nearby takes 5 ms instead of 46 (with 300 heroes). Background work is one job, part by part, visible to the admin. |
| The owner | Every change is tested on GitHub: types, unit tests, build, download size, all server tests. Numbers about returning players. Error reports from players' devices. A backup script. |
| The next developer | The rules in [../DEVELOPMENT.md](../DEVELOPMENT.md), a map in [ARCHITECTURE.md](ARCHITECTURE.md), open work in [TASKS.md](TASKS.md). |

The second audit added:

| For | What |
| --- | --- |
| Players | A way home from every far port. Party fights that show everybody and wait for nobody who is away. A "Next step" that helps after a wound or a defeat. Windows and shops that look and behave alike. |
| Guilds | A leader at all times, invites that arrive, sieges that move on by themselves and say what they ask for. |
| The server | On the large test database a settlement opens in 0.28 s instead of 3.2 s, a siege in 11 ms instead of 5.5 s. |

## Third pass: before and after

Every number was measured on a private copy of the game (Postgres 15.8, Data API with two connections, one four-core machine), before
and after with the same script. The hosted free server is about half as fast. "Before" is v0.41.6, "after" is v0.42.0.

| What | before | after |
| --- | --- | --- |
| Two players and five test heroes, server time in an hour | 86 to 91 s | 47 to 56 s |
| The same with 5 players and 10 test heroes, 10 and 20 | | 35 % and 34 % less |
| An hour in which nobody plays | 15.6 s | 2.2 s |
| 60 players at the same moment: load of a core, 95 of 100 answers within | 20 %, 77 to 111 ms | 16 %, 53 to 92 ms |
| The state of a hero with 120 things and 127 passives, when nothing is new | 47 ms | 14 ms |
| Two groups on Group Auto-Battle while all are away, an hour | 72 to 78 s | 17 to 20 s |
| Database of a world with 1,091 heroes | 163 MB | 159 MB, 138 to 156 MB after three lines by hand (../RELEASES.md, "Storage") |
| Start page on a slow phone (processor 4x slower, slow 4G) | 5.4 s | 2.4 s |
| New device with a login until the hero is there, English and Ukrainian | 18.0 s, 24.6 s | 11.8 s, 20.4 s |
| Longest standstill while it loads | 3.5 s | 0.75 s |
| Buttons and fields without a name for screen readers, 356 screens | 272 | 0 |

Counted, not measured on a server: a fight a group had while away pays the same as before (XP 1.008, gold 1.009, materials 1.006, gear 1.046 of
the old way, over about 1,100 fights the old way and 4,000 the new way for each of 30 heroes). Estimated from the table: the same free server has
room for about half as many players again. What the hosted server really does shows only after the release.

## What was tested

Third pass: 1,486 server tests in 183 files, 298 unit tests, 18 journeys in a real browser on a PC and a phone, and the golden comparison: 5,400
calls of 48 heroes on the old and the new server with the same dice, every difference explained in `tests/golden/allowed.mjs`.
Five of the journeys, the chat between two players among them, were also played on the full local stack of `npm run db:local`
(Postgres 17.12, accounts and live news included), where all 330 migrations run in 137 seconds.
Before that, see the end of [LOG.md](LOG.md). Speed was measured before and after with the same script on the same machine.

## What was not tested

- Safari and real phones. The browser tests run in Chromium with phone sizes; Firefox and WebKitGTK were played by hand.
- On a hosted project: headers, live news, deleting a login, a real confirmation letter. The steps are in
  [../RELEASES.md](../RELEASES.md).
- A crowd: many players at the same time on the hosted project. The largest crowd so far was 60 simulated players on a copy.
- The King's Night with many real heroes, and whether the new goals bring players back.

## What is next

1. The owner's part: operator, contact and minimum age on the privacy page; a lawyer's look at it; the GitHub rule that asks
   for the check "passed" before a merge.
2. After a week without reports, switch the content policy from "report" to "enforce", and close public live channels.
3. Part two of the third pass: screens, fights on small phones, goals for levels 31 to 70, pictures (README.md, "Roadmap").
4. The open rows of TASKS.md. Before the next class: ARCH-05 (fight functions). NXT-10 waits for the owner.
