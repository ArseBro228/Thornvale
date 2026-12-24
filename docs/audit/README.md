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
6. **Later, when somebody is near**: the rows marked "open" in TASKS.md.

A version that is done here is on the players' site only after a release: [../RELEASES.md](../RELEASES.md).

## Picking the work up again

1. Read TASKS.md; "open" rows are free, the state says where the rest is.
2. The rules of the code are in [../DEVELOPMENT.md](../DEVELOPMENT.md), a release in [../RELEASES.md](../RELEASES.md).
3. `npm run check`, `npm test`, `npm run build`, `npm run test:db` must be green before a merge; GitHub runs them too.
4. Change the row in TASKS.md and add to LOG.md in the same pull request as the fix.

This repository is public. A row about safety says what is guaranteed, never how something could be misused.
