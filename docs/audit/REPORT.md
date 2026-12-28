# Report

24 December 2026. The work started from v0.39.5 (migration 0303) and ended with v0.40.3 (0310).
A second audit the same evening went from v0.40.4 to v0.41.0 (0312 to 0317).
A third pass on 27 and 28 December went from v0.41.6 (0321) to v0.42.5 (0350), in two parts.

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

The third pass added:

| For | What |
| --- | --- |
| Players | A start page in half the time. Work, fights and tasks close to home for new heroes, a story for levels 31 to 70, the Day's Embers and the King's Night, ladders that begin anew every week, feats with titles, saved sets, orders for materials from other players. Buildings, shops and workbenches use the whole window; on a small phone nothing lies under the fight buttons. 266 new pictures. |
| Balance | Duels of high heroes last as long as others, rulers are as strong as the creatures around them, 53 blessings also strike, the king of ordinary days follows what heroes really strike. |
| The server | About 40 % less work for the same play, a fifth of it while nobody is there, see below. Somebody who acts on a land waits 0.3 s behind 80 others instead of 5 to 12 s. |
| The next developer | One way to build a screen, a comparison that plays the same hours on two versions of the server, one tool for the Ukrainian of a release, a test for every server function. |

## Third pass: before and after

Every number was measured on a private copy of the game (Postgres 15.8, Data API with two connections, one four-core machine) with the same
script, the versions in turn. The hosted free server is about half as fast. v0.41.6 is the players' version, v0.42.0 the first part, v0.42.5 the second.

| What | v0.41.6 | v0.42.0 | v0.42.5 |
| --- | --- | --- | --- |
| Two players and five test heroes, server time in an hour | 94 to 100 s | 41 to 56 s | 45 to 65 s |
| Five players and ten test heroes | 114 to 117 s | 64 to 74 s | 68 to 72 s |
| Ten players and twenty test heroes | 200 to 231 s | 131 to 143 s | 140 to 147 s |
| An hour in which nobody plays | 13.9 s | 2.5 s | 2.6 s |
| 60 players at the same moment: load of a core | 30 to 32 % | 19 % | 18 to 19 % |
| 60 players: 95 of 100 answers within | 92 to 104 ms | 40 to 42 ms | 40 to 41 ms |
| A world with 1,091 heroes on the disk, right after the migrations (three lines by hand give back up to 20 MB, ../RELEASES.md, "Storage") | 163 MB | 159 MB | 163 MB |

| What did not change with the second part | before | after |
| --- | --- | --- |
| The state of a hero with 120 things and 127 passives, when nothing is new | 47 ms | 14 ms |
| Two groups on Group Auto-Battle while all are away, an hour | 72 to 78 s | 17 to 20 s |
| Start page on a slow phone (processor 4x slower, slow 4G) | 5.4 s | 2.4 s |
| New device with a login until the hero is there, English and Ukrainian | 18.0 s, 24.6 s | 11.8 s, 20.4 s |
| Longest standstill while it loads | 3.5 s | 0.75 s |
| Buttons and fields without a name for screen readers, 356 screens | 272 | 0 |

| What the second part changed | before | after |
| --- | --- | --- |
| A blow by hand on the server | 7.1 ms | 4.2 ms |
| A whole automatic fight | 63 ms | 46 ms |
| An exchange of blows in a duel | 12.6 ms | 9.4 ms |
| Longest wait of somebody who acts on a land behind 80 others that are due | 5.1 to 12.2 s | 0.09 to 0.27 s |
| Fights on a 360x740 phone where something lay under the buttons | 29 of 29 | 0 |
| Server functions without a test | 32 | 0 |
| Tools and lists in `scripts/` | 8.2 MB | 4.0 MB |

All 27 migrations from v0.41.6 to v0.42.5 in one go, as at a release, on the world with 1,091 heroes: 2.5 s; every hero and every item is still there.

Counted, not measured on a server: a fight a group had while away pays the same as before (XP 1.008, gold 1.009, materials 1.006, gear 1.046 of
the old way, over about 1,100 fights the old way and 4,000 the new way for each of 30 heroes). Estimated from the table: the same free server has
room for about half as many players again. What the hosted server really does shows only after the release.

## What was tested

Third pass: 1,672 server tests in 205 files, 393 unit tests, 16 journeys in a real browser on a PC and a phone, in English and Ukrainian, and
the golden comparison: 5,200 calls of 48 heroes on the same world with and without the new migrations, with the same dice, every difference
explained in `tests/golden/allowed.mjs`. With the numbers of the new balance taken back, only new fields were left. The pages of v0.41.6 and v0.42.0
were played against the new server (every screen, fights, a trade), because on the day of a release some are open. Five of the journeys of part one, the
chat between two players among them, were also played on the full local stack of `npm run db:local` (Postgres 17.12, accounts and live news included).
Seven readers who had built none of it played the second part with the game running and reported what they found; it is repaired in 0350.
Before that, see the end of [LOG.md](LOG.md). Speed was measured before and after with the same script on the same machine.

## What was not tested

- Safari and real phones. The browser tests run in Chromium with phone sizes; Firefox and WebKitGTK were played by hand.
- On a hosted project: headers, live news, deleting a login, a real confirmation letter. The steps are in
  [../RELEASES.md](../RELEASES.md).
- A siege and a battle at sea played by hand with the new screens.
- A crowd: many players at the same time on the hosted project. The largest crowd so far was 60 simulated players on a copy.
- The King's Night with many real heroes, and whether the new goals bring players back.

## What is next

1. The owner's part: operator, contact and minimum age on the privacy page; a lawyer's look at it; the GitHub rule that asks
   for the check "passed" before a merge.
2. After a week without reports, switch the content policy from "report" to "enforce", and close public live channels.
3. After the release: look at the hosted server on an evening with many players, and at the ladders, the orders and the new balance after a week.
4. The open rows of TASKS.md. Before the next class: ARCH-05 (fight functions). NXT-10 waits for the owner.
