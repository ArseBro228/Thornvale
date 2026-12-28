# The whole-game audit (December 2026)

On 24 December 2026 Arsen asked for a full audit of the game and for the improvements to be made, not only
listed. These pages hold the state of that work, so that anybody can pick it up again.

| Page | What is in it |
| --- | --- |
| [TASKS.md](TASKS.md) | Every finding with its id, priority, effort and state |
| [LOG.md](LOG.md) | What was changed, version by version, with the measurements and the tests |
| [REPORT.md](REPORT.md) | The summary: what is better, what was tested, what was not, what is next |
| [ARCHITECTURE.md](ARCHITECTURE.md) | The map of the project: parts, numbers, how a tap reaches the database |

How it was done: nine reports by separate reviewers (code, database, client, economy, speed, product, tests,
access, screens and accessibility), each with evidence from a running copy of the game; then fixes in rounds,
each with its own branch, its own database and its own tests; then one joined version, tested as a whole.
The full reports are kept outside this public repository, with the owner.

## Priorities

- **P0** things or gold can be lost or doubled, or the game can stand still. **P1** many players meet it.
  **P2** worth doing soon. **P3** when somebody is near. **P4** small.
- Effort: XS under an hour, S a few hours, M a day or two, L more.

## Roadmap

1. **Nothing is lost, nothing stands still**: done, v0.39.6 to v0.39.8 (0304 to 0306, checks on every change).
2. **Tidy rules, no dead ends, a small download**: done, v0.39.9 to v0.40.1 (0307 and 0308).
3. **Account and data**: done, v0.40.2 (0309). The owner still names the operator, a contact and a minimum age.
4. **Screens and accessibility**: done, v0.40.3 (0310): fights and trades on phones, windows and keyboard, screen readers.
5. **Second audit**: done, v0.40.5 to v0.41.0 (0312 to 0317): travel, guilds, items, party fights, first hours, one look.
6. **Third pass, part one**: done, v0.41.7 to v0.42.0 (0322 to 0330): half the work for the server, a first visit in half the
   time, work close to the hero, goals for every evening, shared parts for the screens, the golden comparison.
7. **Third pass, part two**: done, v0.42.1 to v0.42.5 (0333 to 0350): the screens rebuilt from the shared parts, fights on small phones,
   a story and goals for levels 31 to 70, orders between players, 266 pictures, six balance changes, lighter blows, tidy code.
8. **Later, when somebody is near**: the rows marked "open" in TASKS.md.

A version that is done here is on the players' site only after a release: [../RELEASES.md](../RELEASES.md).

## Third pass (27 and 28 December 2026): who did what

Arsen asked for the whole game to be made better in one long run, mostly on its own: server, storage, gameplay, screens, pictures.
First nine investigations on running copies, then nine builders, each with files nobody else touched, then one joined version.

| Piece | Files of its own | Result |
| --- | --- | --- |
| Server | 0322, 0323, 0325 | a request reads each thing once, minute jobs look only where something is due, old reports go |
| Groups | 0324 | a Group Auto-Battle whose heroes are all away: most fights are worked out, with the same pay |
| Court | 0326, 0330 | court, boards, the crown's post, places to gather, second hunting places |
| Embers | 0327 | the Day's Embers, the King's Night, the Boss tab |
| Shared parts | 0328, `src/app.css`, `ScreenHead`, `Window` and others | one way to build a screen; Ukrainian names; contrast, keyboard |
| Client | start page, `src/lib`, build | the first visit, taps, less work for phones |
| Tests | `tests/`, `scripts/test-db.mjs` | the golden comparison, tests at another moment, journeys in the browser |
| Pictures | `scripts/art/order-*.json`, `art.py` | 266 pictures painted with ComfyUI on the owner's PC, chosen by eye |

The second part, fifteen pieces:

| Piece | Migration | Result |
| --- | --- | --- |
| Fights | 0333 | nothing lies under the buttons of a small phone, the end of a fight, duels in the common frame |
| Places, workbenches, shops, first choices, towns | 0334 to 0337, 0341 | the whole window on a PC, one gold button, reasons beside buttons that are off |
| Goals | 0338 | the story "The Unfinished", the Hall of Names |
| Guilds, hero, trade, chat | 0339, 0340, 0342, 0343 | asking from anywhere, sets and feats, wanted goods, pieces shown in the chat |
| Pictures | 0344 | every monster shows what it is, companions, horses, cities, houses |
| Tidy code, blows, balance, groups | 0345 to 0348 | tests for all, lighter blows, fair fights, groups that arrive |
| Second look | 0350 | what seven fresh readers found |

The builders worked on their own branches in the same repository, because each needs its own database; the lead read their changes,
joined them and tested the whole.

## Picking the work up again

1. Read TASKS.md; "open" rows are free, the state says where the rest is.
2. The rules of the code are in [../DEVELOPMENT.md](../DEVELOPMENT.md), a release in [../RELEASES.md](../RELEASES.md).
3. `npm run check`, `npm test`, `npm run build`, `npm run test:db` must be green before a merge; GitHub runs them too.
4. Change the row in TASKS.md and add to LOG.md in the same pull request as the fix.

This repository is public. A row about safety says what is guaranteed, never how something could be misused.
