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
