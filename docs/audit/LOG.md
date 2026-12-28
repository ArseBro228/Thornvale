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

# Second audit (24 December 2026, evening)

Eight reviewers played and read v0.40.4 again, by area: sea and travel, guilds and sieges, items and crafting, server,
fights in a party, first hours, look, browsers. About 95 findings; what was done stands in TASKS.md.

## v0.40.5 "Safe Harbours" (0312)

A planned road knows its fares and writs before it begins. A ship is towed only to a port it can leave again, and there is
a passage home from everywhere. Heroes who stood in a far port without a way out are brought home once. Test:
`safe_harbours`.

## v0.40.6 "Firm Guilds" (0313)

A guild has a leader at all times, invites arrive, lands earn the same however often they are read, a siege moves on by
itself. On the large test database a settlement opens in 0.28 s instead of 3.2 s and a siege in 11 ms instead of 5.5 s.
Tests: `firm_guilds`, `siege_field`, `siege_notice`.

## v0.40.7 "True Worth" (0314)

Stakes, reforges, vaults and tool savings answer to what the screen showed. Comparisons use the same worn piece everywhere.
Auto-Dismantle keeps a piece when in doubt. A login keeps its time on any clock. The duel ladder: 468 ms to 47 ms.

## v0.40.8 "Side by Side" (0315)

Fights in a party: tiles with whole names, the worst off first, the log beside the fight on a PC. A defeat costs once,
healing power counts for others, nobody waits longer than two turns for a hero who is away.

## v0.40.9 "First Steps" (0316)

The "Next step" card says what helps now: for the wounded, after a defeat, while the story waits. Fight buttons are on the
screen on arrival. Half roads on the isle for heroes without a side.

## v0.41.0 "One Hand" (0317)

One frame for windows (`Window.svelte`), one row for shops (`TradeRow.svelte`), one look for what is chosen, one style for
small titles, numbers that are written alike. The rules are in DEVELOPMENT.md. Ukrainian for all new texts.

## Checks (with v0.41.0)

161 server test files: all passed, one of them (`lighter_days`) after a fix and a second run. 148 unit tests, `svelte-check`
0 errors, first visit 565 kB of 600. The six migrations ran in one transaction on a filled copy: 0.2 s, and gold, items,
orders, ships, sieges and mail were the same before and after. Two reviewers who had not written the code read all of it;
what they found is fixed or stands open in TASKS.md. The game (v0.40.4) was also played in Firefox and in WebKitGTK.

Not tried: Safari on a Mac or iPhone, a real Android phone, the Ukrainian texts on the screen, a siege with many battles.

# Third pass (27 and 28 December 2026)

The numbers before and after are in [REPORT.md](REPORT.md), "Third pass".

## v0.41.7 "Quick Answers" (0322 to 0325)

A request reads each thing about a hero once: the bag, the bonuses and the quests are found by index or remembered until the
request ends. The city, the weather map and a fight on Auto-Battle ask less. Test heroes have no job of their own any more; they move
with the heartbeats of the players, so the server rests when nobody is there. Journal lines beyond the shown ones, reports of fights after
three days and what is left of sieges, wars and old kings after ninety days go. A Group Auto-Battle whose heroes are all away has one
real fight now and then, the rest is worked out from the latest real ones. The start page is 166 kB, everything until a hero is on the
screen 521 kB; `npm run size` holds both. Tests: `quick_answers`, `quiet_hours`, `lighter_answers`, `groups_away`, `groups_away_queue`.

## v0.41.8 "Work Close By" (0326, 0330)

The Royal Court counted only some of the ways to fight; now every way counts, and it offers only what the hero can do. Envoys' halls in nine
cities, boards in every village, the crown's post until level 15, 61 places to gather, a second hunting place at the seven capitals.
The map and the journey ask the same function for the time. Tests: `work_close_by`, `second_door`.

## v0.41.9 "Embers" (0327)

The Day's Embers (three deeds of ten a day, five days a week), the King's Night on Saturdays, a Boss tab that says what a strike brings.
Tests: `embers`, `king_night`.

## v0.42.0 "Plain Words" (0328, 0329)

One way to build a screen, tried on 356 screens in two sizes and two languages. 688 Ukrainian texts put right, one name for one
thing (`ukrainian-names.test.ts`). `npm run test:golden` compares two versions of the server call by call.

## Checks (with v0.42.0)

182 server test files with 1,483 tests: three failed at first, all three were tests that did not know something new; repaired and passed.
298 unit tests, `svelte-check` 0 errors. The golden comparison with 0321 found nothing that is not meant. The migrations ran in one
transaction beside 24 playing heroes on a copy: nobody waited longer than 1.8 s, no request failed.

Not tried: the hosted server under load, Safari, real phones, a King's Night with many real heroes.
