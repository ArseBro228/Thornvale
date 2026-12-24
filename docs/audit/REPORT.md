# Report

24 December 2026. The work started from v0.39.5 (migration 0303) and ends with v0.40.3 (0310).

## What is better

| For | What |
| --- | --- |
| Players | Trades, auctions, mail and orders keep every item and coin, also with two tabs open. Isle quests can all be finished. Phone fights show your own health. A first visit loads less than half. Accounts can be deleted, their data downloaded. |
| The server | A tap of an experienced hero takes 34 ms instead of 137. The list of heroes nearby takes 5 ms instead of 46 (with 300 heroes). Background work is one job, part by part, visible to the admin. |
| The owner | Every change is tested on GitHub: types, unit tests, build, download size, all server tests. Numbers about returning players. Error reports from players' devices. A backup script. |
| The next developer | The rules in [../DEVELOPMENT.md](../DEVELOPMENT.md), a map in [ARCHITECTURE.md](ARCHITECTURE.md), open work in [TASKS.md](TASKS.md). |

## What was tested

See the end of [LOG.md](LOG.md). Speed was measured before and after with the same script on the same machine.

## What was not tested

- Safari, Firefox and real phones. All browser tests ran in Chromium with phone sizes.
- On a hosted project: headers, live news, deleting a login, a real confirmation letter. The steps are in
  [../RELEASES.md](../RELEASES.md).
- A crowd: many players at the same time on the hosted project.

## What is next

1. The owner's part: operator, contact and minimum age on the privacy page; a lawyer's look at it; the GitHub rule that asks
   for the check "passed" before a merge.
2. After a week without reports, switch the content policy from "report" to "enforce", and close public live channels.
3. The open rows of TASKS.md. Before the next class: ARCH-05 (fight functions). When the database grows: DB-09.
