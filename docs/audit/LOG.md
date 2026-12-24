# What was changed

Measured on one shared four-core machine with a local copy of the game, before and after with the same script.

## v0.39.6 "Steady Hands" (0304)

One account's writing calls run one after another (`before_request()`), and everything that is handed out for a piece
takes the piece under a lock first. Trades carry a stamp of the offer. Orders, belt and ships no longer lose anything.
Tests: `steady_hands`, `steady_queue`.

On a hosted project: 0304 switches the queue on with `alter role authenticator`. If that is refused, the migration says
"The queue is not switched on". To switch it off:
`alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';`

## v0.39.7 "Lighter Days" (0305)

| | before | after |
| --- | --- | --- |
| A tap of an experienced hero (server time) | 137 ms | 34 ms |
| A tap of a new hero | 62 ms | 23 ms |
| Heartbeat | 10 ms | 2.4 ms |
| "Here now" with 300 heroes | 46 ms | 5 ms |

Background work runs in `minute_run()`, part by part, and shows in the admin panel. Tests: `lighter_days`, `minute_run`,
`state_flat` (the new state equals the old one, field by field).

## v0.39.8 "Safe Roads" (0306)

Errors on the way to the server, guests, clocks, windows that load late, error reports. The main thread of a phone-like
browser in a fight: 487 ms of every second down to 127. Unit tests 54 to 87.

Not tried: a real confirmation letter, Safari, Firefox, Ukrainian screens.

## Checks (with v0.39.8)

GitHub Actions run types, unit tests, the build and all server tests. The server tests run side by side: about 13 minutes
of tests down to about 3 and a half.

Joined version of the three: 153 test files, 1,119 tests, all passed. `svelte-check` 0 errors, 87 unit tests passed.

## v0.39.9 "House Rules" (0307)

What a player may read, call and hear is closed until a migration opens it by name. Fair limits for every kind of writing
call, one gate for everything that reaches another hero unasked, live news on private topics, security headers (the content
policy only reports at first), a log of the migrations that were run. Tests: `house_rules`, `headers`.

## v0.40.0 "The Road Goes On" (0308)

Isle quests are settled when a hero sails, ten quests that nobody could finish can be finished, "Next step" goes on after
level 30, "While you were away" is one window, the Briar King fits those who fight him, the admin panel shows how many players
come back. Tests: `no_dead_ends`, `precious`.

## v0.40.1 "Light Boots"

Screens are separate files, fetched ahead quietly. A first visit loads 565 kB (packed), less than half of before; a new
release loads only the files that changed. `npm run size` keeps the limits and runs on GitHub. Tests: `screens`, `sw`,
`contentcopy`, `patchnotes`.

## v0.40.2 "Your Account and Data" (0309)

Delete the account, download its data, change its e-mail; pages about privacy and rules in two languages. What belongs to
others goes back to them first. Tests: `your_account`, `legal`, a browser test.

## v0.40.3 "Clear View" (0310)

Own health in sight in every phone fight, duels like other fights, Back closes a window, focus stays in windows, screen
readers hear the fight, trades show both offers first, questions name the deed. The game opens without a connection from
the files on the device and goes on by itself about 3 seconds after the connection is back. Tests: `windows`,
`translated-names`, `trade_goods`, browser tests.

## Checks (with v0.40.3)

156 server test files with 1,177 tests, 121 unit tests, 11 browser tests (2 more are for other sizes and skip themselves),
`svelte-check` 0 errors. Two reviewers who had not written the code read all of it and tried it; what they found is fixed or
stands open in TASKS.md (UX-30, UX-31). Updating a filled database from 0306 to 0310 took 1.5 seconds with 56 heroes.

## v0.40.4 "Steady Watch" (0311, Ukrainian texts only)

"While you were away", the summary of an Auto-Battle run and the patch notes could open over a running fight. They wait now
until no fight is on and its result is closed (`src/lib/greeting.ts`). Tried in the browser against v0.40.3 with a battle at
sea and a fight on land; the duel is covered by the unit test `greeting` only.
