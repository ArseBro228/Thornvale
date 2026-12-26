# Report

24 December 2026. The work started from v0.39.5 (migration 0303) and ended with v0.40.3 (0310).
A second audit the same evening went from v0.40.4 to v0.41.0 (0312 to 0317).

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

## What was tested

See the end of [LOG.md](LOG.md). Speed was measured before and after with the same script on the same machine.

## What was not tested

- Safari and real phones. The browser tests run in Chromium with phone sizes; Firefox and WebKitGTK were played by hand.
- On a hosted project: headers, live news, deleting a login, a real confirmation letter. The steps are in
  [../RELEASES.md](../RELEASES.md).
- A crowd: many players at the same time on the hosted project.

## What is next

1. The owner's part: operator, contact and minimum age on the privacy page; a lawyer's look at it; the GitHub rule that asks
   for the check "passed" before a merge.
2. After a week without reports, switch the content policy from "report" to "enforce", and close public live channels.
3. The open rows of TASKS.md. Before the next class: ARCH-05 (fight functions). (DB-09, only what changed, is done: v0.41.6.) The second audit left NXT-01 to NXT-10; NXT-10 waits for the owner.
