# Developing Thornvale

Back to the [game page](../README.md).

## How it is built

| Part | Tech |
| --- | --- |
| Client | Svelte 5 + TypeScript, built with Vite, plain CSS |
| Backend | Supabase: Postgres (all game rules as SQL functions), Auth (guest + email link), Realtime (chat, boss, duels, nudges) |
| Hosting | Cloudflare Pages: players get the branch `release`, testers get `main` ([RELEASES.md](RELEASES.md)) |

The browser never writes game tables directly. Every action (hunt, equip, attack the boss…) is a Postgres
function in `supabase/migrations/` that checks the rules on the server, so editing requests cannot cheat.

```
src/
  App.svelte              layout and tabs
  lib/game.svelte.ts      client state, realtime, and every action
  lib/patchnotes.ts       the in-game "What's new" entries
  components/             screens (Adventure, Hero, Boss, Chat, …)
supabase/migrations/      every change to the database since the first day, one numbered file each; never edit an old one
tests/                    unit (client), db (server), e2e (browser), load
scripts/                  tools; scripts/README.md says which ones are in use
```

**Where is a function?** A function that was changed ten times stands in ten migrations; only the database knows the one that
counts. `npm run sql:current` writes every function and table as it is now into `supabase/current/` (not in git), one file each,
to read, search and compare: run it before and after a migration and look at `diff -r`.

## First-time Supabase setup

This is for a new hosted project. To work on the game you do not need one: see "Run locally".

1. The database needs **every** file of `supabase/migrations/`, in the order of their numbers, each one run on its own.
   With the connection string of the project (**Connect** in the dashboard) `psql` does it:
   `for f in supabase/migrations/*.sql; do psql "$DB" -v ON_ERROR_STOP=1 --single-transaction -f "$f" || break; done`
   and then `node scripts/release-bundle.mjs --after 0307 --log` prints the statement that notes the later files in `migration_log`: run it, too
   (pasting them into the **SQL Editor** one by one works too). Before the first file run the three `alter default
   privileges` lines of `scripts/lib/migrate.mjs`, so that nothing new is open to players unless a migration says so. How an existing project gets the new ones: [RELEASES.md](RELEASES.md).
2. **Authentication → Sign In / Providers**: turn on **Allow anonymous sign-ins** (for "Play as guest").
   Email is on by default.
3. **Authentication → URL Configuration**: set **Site URL** to your live address (for example
   `https://thornvale.pages.dev`) and add `http://localhost:5173` under Redirect URLs.
4. **Project Settings → API Keys**: copy the **Project URL** and the **Publishable key** (`sb_publishable_…`;
   older projects call it the **anon public** key). These two are safe in the browser. Never use the
   **Secret** / `service_role` key in this app.

## Run locally

Needs Node 22.18 or newer (`.node-version`) and Docker.

```bash
npm ci
npm run db:local             # the whole backend on your machine, with every migration; writes .env.local if there is none
npm run dev                  # http://localhost:5173
```

The first `db:local` downloads Supabase's images and applies every migration (some minutes); later ones only add what is
new. `npx supabase stop` stops it and keeps your heroes, `npx supabase stop --no-backup` forgets them. `npx supabase start`
alone gives an empty database: `supabase/config.jsonc` says why.

Without Docker, or to look at a hosted database: `cp .env.example .env.local`, then paste its Project URL and publishable key.

## Tests

Server tests play the game through the same RPCs the client calls, with no UI, against a throwaway
copy of the database:

```bash
npm run check            # types, and spaces that Svelte would drop
npm test                 # client unit tests in tests/unit (no Docker)
npm run test:db          # needs Docker: starts Postgres, applies every migration, runs tests/db
npm run test:db -- fight # only test files whose name contains "fight"
KEEP_DB=1 npm run test:db   # keep the database running for faster re-runs (only new migrations are applied)
npm run test:golden      # what do players get that is different? See below
npm run test:e2e         # a few minutes in a real browser, see below
```

**How `test:db` works.** It migrates one database, makes a copy of it for each worker and runs that many files at a time
(`SHARDS=2` for fewer). The first run takes some minutes for the migrations; then the migrated data folder is kept in
`node_modules/.cache`, and the next run starts from it in seconds and applies only what is newer. An edited migration is
noticed: the saved folder is not used, and a database kept with `KEEP_DB` is refused. At the end it lists the slowest files
and prints every failure in full. All settings are at the top of `scripts/test-db.mjs`; `npm run test:db -- --times` saves
how long each file takes, so that the slowest start first.

**Tests that watch the whole project:**

| File in `tests/db` | Fails when |
| --- | --- |
| `client_calls` | the client calls a function that does not exist, may not be called by a player, or has other parameters |
| `untested` | a function players may call is used by no test and is not on the list `untested.json`. The list may only get shorter: write a test, then `SHORTEN=1 npm run test:db -- untested` takes the name off |
| `sql_lint` | `plpgsql_check` finds an error in a function (a column that is gone, a wrong type), also in branches no test runs |
| `mirrors` | a formula the client works out itself gives another number than the server's |

**A test must not need a certain hour, day or machine.** Nights, weather, market days and the days of Kyiv come from the clock:
a test that needs one of them arranges it (`clime({ night: true })`, `steady()` in `night_weather.test.mjs`, rows moved into the past).
`TEST_DB_AT=2027-01-02T23:30Z npm run test:db -- weather` runs tests as if it were then, on the server and in the test, to find
those that do not. How many milliseconds something takes says more about the machine than about the game: count
statements, rows or calls instead. On a busy machine a request may say that it is still catching up (`catching_up`) or that a part of it
was not run (`{"s": 2}`): the test asks again, as the game does. A test that opens connections of its own imports `./clock.mjs`.

**The golden comparison.** `npm run test:golden` plays the same five thousand calls on the game before a change and after it,
at the same frozen moment and with the same dice, and prints every answer and every table that is different. Run it for a
rewrite that must not change anything (no difference may be left) and before a release (every difference is one you meant).
[tests/golden/README.md](../tests/golden/README.md) says more.

**In a browser.** `npm run test:e2e` plays the first minutes of the game (guest login, a new hero, a fight, the tabs) on a
desktop and a phone screen, then three things that go through many hands: a sword is made in the workshop and worn, two heroes
trade it for gold, two heroes fight one monster together. It runs against the local backend of `npm run db:local` and refuses any
other. `E2E_URL` names a site that is served already and `E2E_DB` its database (a journey gives its hero what a new one does not
have yet). The chat test needs the Realtime server; where none answers it is skipped and says so. Playwright is not a
dependency of the project: `npm i -g playwright && npx playwright install chromium` once. It is not part of the checks of a pull request.

**On GitHub** `.github/workflows/ci.yml` runs types, unit tests, the build and the server tests for every pull request and
for `main`.

A test makes players with `Player.create('Name')`, calls RPCs with `player.call('start_fight', { p_monster: 'thornrat' })`
and checks the JSON that comes back (see `tests/db/helpers.mjs`). Each test runs in a transaction that is
rolled back, and the random seed is fixed, so fights play out the same way every run.

An error `pldbgapi2 statement call stack is broken` or `cannot find parent statement on pldbgapi2 call stack` is not the game's: the
extension plpgsql_check 2.7 loses its place when the server drops its caches while a function runs (somebody else on the same
server creates a database or thousands of tables). Run the file again.

## Requests, batches and random numbers (v0.31.1)

**One request for many calls.** The client still writes `supabase.rpc(fn, args)` everywhere. Underneath,
`src/lib/net.ts` (the Supabase client's `fetch`) sends calls that are made close together as one request to
`play()` (migration 0221), which runs them in order, each in its own savepoint, and answers each one.

- What may travel together is the table `play_rules` on the server (`read` = safe to run again, `act` = changes
  only the caller's own hero). The client learns the list from `play_info()`. **Anything not listed is sent at
  once, on its own**: fights, PvP, trades between players, auctions, guilds, sieges, parties, chat. Keep it that
  way: do not add a function to `play_rules` if it touches another player, a shared fight or the market.
- `play()` runs with the caller's own rights (not `SECURITY DEFINER`), so a batch can never call anything the
  player could not call directly.
- A batch with actions carries an idempotency key, a sequence number and the time it was sent. If the answer is
  lost, `net.ts` sends the same batch again and the server answers from `play_done` instead of acting twice.
- `act()` in `game.svelte.ts` sends an action together with the `sync` that follows it as one chain: if the action
  is refused, the server skips the rest of the chain. What else the screen shows of the action goes along:
  `act('companion_train', args, true, { ok: 'Trained.', also: [loadTavern, 'tavern_state'] })`, with the names of the reads that asks for. So one tap is one request. Do not write
  another copy of it (busy, call, toast, load again). Guild, settlement, siege, trade, mail and friends still have theirs.
- Limits are rows in `net_tune` (calls per batch, calls and requests per minute and account, time budget).
- **Transaction-local settings.** Game functions pass hints to each other in `tv.*` settings
  (`set_config('tv.x', ..., true)`). A request used to be one call; in a batch every such setting is cleared
  between calls by `play_tidy()`. The list is collected from the functions' own text (`play_gucs_refresh()`), and
  `tests/db/play.test.mjs` fails if a `tv.*` setting is used that the list does not know. A new setting needs
  nothing else, but never read a `tv.*` setting expecting a value from an *earlier request*. One stays on purpose: `tv.cs_gen` only
  counts up, it says which memories of a stat sheet are out of date.

**One heartbeat instead of many timers.** `src/lib/pulse.ts` asks `pulse()` for one short stamp per feature
(party, trade, pvp, mail, friends, ground) and reloads a feature only when its stamp changed. The database also
nudges the hero over Realtime (`poke()` on `tv:me:<hero>`, sent by the `zz_poke` triggers) so news arrives at once.
A new feature that would poll should instead add a stamp to `pulse()` (and a trigger if it should be instant) and
subscribe with `onPulse(key, load)`; something that must ride along every heartbeat uses `onBeat(load)`.
Effects that load data must depend on values (`$derived` keys), not on `game.me` itself, which is replaced on
every sync.

**Only what changed (v0.41.6).** The big answers that are asked for again and again (`IN_PARTS` in `src/lib/parts.ts`: the hero's state,
the town, the city, who is here...) travel in parts. The client says which ones it holds, by a short hash each; `play_parts()` compares and
sends the others; `parts.ts` puts the whole answer together again. A turn of a fight does the same on its own (`fight_action(..., p_held)`).
The functions know nothing of it: they return the whole answer, and tests call them directly. What it means for new code:

- A field costs its bytes when it changes, not with every action. So send a point in time instead of the seconds left, and give every
  `json_agg` an order: what comes out differently each time travels each time.
- A list whose rows all have an `id` of their own travels row by row. Without ids one change sends the whole list.
- Something that every action needs belongs into `get_my_state()` rather than into a request of its own: `quests_now`, `pouch` and `tally` (the
  running Auto-Battle) came that way, and the city and the list of sessions are no longer fetched after every fight.
- `tests/db/light_travel.test.mjs` lives through a hero's day and compares the parts with the whole at every step.
- **The hero's things are not even built when nothing about them changed (v0.42.0, 0325).** `play()` tells the state what the player holds (`tv.inv_held`), and
  `inv_parts()` compares a hash of what goes *in*: the version (`xmin`, `ctid`) of the rows of `inventory`, `item_templates` and `weapon_types`, and of the functions named in
  `inv_rules()`. A new field of a thing goes into `inv_row()`, a function it calls into `inv_rules()`. If one of them ever reads something else (another table, a setting, the
  hero, the clock), that has to go into the hash as well, or the player keeps looking at an old list. `tests/db/lighter_answers.test.mjs` follows the texts of the
  functions and changes every column once; without `play()` (a direct call, a test) `inv_list()` gives the whole list.

**A crowd that comes back at once.** Catching up a hero after hours of Auto-Battle or gathering is the most expensive thing the server
does. `sync_core_v0166()` does it for one hero at a time once somebody is more than three minutes behind (an advisory lock); the others get
`catching_up` with `catch_wait` (seconds until it is worth asking again), and can play on.

**Random numbers.**

- Every gameplay roll in SQL uses `public.rnd()` (the operating system's secure generator), never `random()`;
  `tests/db/rng.test.mjs` fails if a function calls `random()`. Tests set `tv.rng_pg = '1'` (done by `useDb()`),
  which makes `rnd()` use `random()` so that `setseed()` still fixes a fight; `secureDice()` turns that off.
- Every `DELETE` and `UPDATE` in a function needs a `WHERE` (`where true` to touch the whole table). The hosted API refuses
  one without, also inside functions, while cron and the SQL editor accept it; `tests/db/war_fixes.test.mjs` checks this.
- `rng_float / rng_int / rng_pick (key, stream, index)` is a counter-based generator (HMAC-SHA-256): any index,
  any order, nothing stored, no modulo bias. `src/lib/rng.ts` gives bit-for-bit the same values in the browser.
- Keys come from one master key (`rng_keys`, readable by nobody) through `rng_key(label)`. Labels starting with
  `pub` are the only ones ever sent to a client (`rng_seeds()`: the hero's current and next seed and the world's,
  30 minutes each). **Public seeds are for things that do not matter** (spreading timers, cosmetic variety).
  Never roll loot, hits, rewards or anything with a price from a key a client can know; use `rnd()`, or a
  server stream such as `rng_key('srv|weather')` when the result must be the same for everyone.

**The stat sheet.** Passive bonuses are summed in one pass (`perk_bonus_map`) while a stat sheet is worked out:
inside a replay and inside `get_my_state()` as before, and since 0221 also for any single `char_stats()` /
`perk_set()` call (the fronts remember for the length of that one call and forget right after). A new source of
passive bonuses must be added to `perk_bonus_map` *and* `perk_bonus_v0110_each`; `tests/db/play.test.mjs`
compares the two. Since v0.41.6 everything else that `perk_bonus()` adds (trainings, gear, race, kingdom, food) is summed in one go too:
a source that `perk_bonus_calc()` gets goes into `perk_bonus_sheet()` as well, and `tests/db/light_travel.test.mjs` compares them.
Small helpers that run thousands of times are written in plpgsql: an SQL function with a `search_path` of its own is planned anew at every call.

**The tools of the admins ask little (v0.42.9).** The live server works on two requests at once, for everybody, so `net.ts`
sends `admin_*` and `lab_*` calls one at a time, and nothing holds them back on the server: keep it that way in a new screen.
What a screen can take from the game (`game.zones`, `game.monsters`, `game.resources`, `game.roles`) or keep on the device
(`keptRows`, `keptQuery`) it does not read again at every visit, and a big list is fetched when it is needed, not when the panel opens.

**Load tests** live in `tests/load/` (see its README). They only run against a local stack.

## One thing at a time (v0.39.6)

What a player asks for counts once, however many requests arrive together. Two layers, and each holds without the other:

- **The queue.** PostgREST calls `before_request()` before every request (`pgrst.db_pre_request` of the role `authenticator`, set by
  0304). A request that may write takes the lock of its account (`account_queue()`), held to the end of the request. Tables, stable functions,
  'read' calls of `play_rules`, screens (`*_state`), `admin_*` and `lab_*` do not queue; `play()` queues itself when it carries an act or `sync`.
  Four requests of one account wait for five seconds at most; the rest get `e_play_busy` at once, and `net.ts` asks again quietly.
  Give a function that changes something no name on `_state`. Off switch: `alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';`
  (it takes the limits below with it; one limit alone: `update public.net_tune set val = 0 where key = 'direct_per_min';`).
- **The functions.** Row locks in one order: ship, then trade / order / lot, then heroes by id, then items by id.
  - Start with the locked hero: `my_hero()` (not `my_character()`), `city_require()`, `craft_require()`, `home_require()`. A deal between two heroes begins with
    `heroes_lock(array[a, b])`, before anything that locks one of them.
  - What leaves a bag leaves it with `inv_take(hero, ids)`: all of the pieces, still there, not worn, not locked, or an error. Lock them (`for update`) before you
    work out a price. What comes back comes with `inv_restore(json, hero)`, which also survives new columns of `inventory`.
  - `tests/db/steady_hands.test.mjs` refuses a new function that deletes from `inventory` by itself.
- **Trades:** `trade_json` has a `stamp` of both offers, and `trade_accept(p_trade, p_seen)` counts only for that offer. When it does not count, the answer
  is the trade as it is now, with `refused: { message, details }`.
- **Questions (0314).** A `play()` batch without an act and without `sync` takes no place in the queue: `play_look(n)` gives it one of the account's seats
  (`play_reads`; `net_tune`: `read_seats`) and counts it with the same limits. It waits a second at most for a locked row; then (55P03, 40P01) the call
  is answered with `s: 2`, and `net.ts` asks again. A function that only reads must not wait for a hero's row either (`skip locked`, or leave the upkeep to the next call).
- **A call on its own, once (0352).** `net.ts` puts a key into `x-client-info` (` tv/<16 hex>`), `call_count()` keeps the last 20 of an account
  (`call_counts.keys`), and a call that comes with one of them is answered with `e_call_done`: it went through, only the answer was lost. After a lost answer the client sends the
  same call again with its key, and the player's own next try within two minutes has it too. On `e_call_done` everything on the screen is loaded anew (`net.onWent`).
  A new function needs nothing for it. Questions, `admin_*`, `lab_*` and the login carry no key.
- **The record of a batch** (`play_end`) is written by the batch itself and by nothing else; an account keeps the newest 50, 2 MB at most.
- **What the screen showed.** A step that can be asked for twice says what it saw (`reforge_item(p_from)`, `bank_vault_buy(p_grade)`), and the server refuses when that has changed.
- `tests/db/steady_queue.test.mjs` uses two connections and saved heroes, and deletes them at the end.

## What a piece is worth (v0.40.7)

`item_lines(piece, template)` lists every number of a piece, `line_worth(line, level)` weighs one, `lines_beat(a, b, level)` says that `a` is better
without a doubt. The client has the same in `lib/itemnums.ts` (`itemNums`, `lineWorth`, `linesBeat`), and `tests/db/true_worth.test.mjs` compares the two: a
new line on items goes into both. "Possible upgrades" keeps a piece in doubt; the green arrow (`allBetter`) shows only when no line is worse. Both compare with the
worn piece that `against()` (`lib/gearslots.ts`) picks. `craft_last.made` has the ids of the made pieces (twenty at most), `craft_last.paid` the gold
the workshop took: what a tool saves is a share of that. Stakes: `pvp_stakers(fight)` are the two who put the gold up. A post that is torn down hands
its parcels on (`mail_post_gone`).

## What things cost and pay (v0.42.6, migration 0351)

Every price and every reward is measured in wins of its level: `fight_income(level)` is what one ordinary win pays, sixty of them are an hour of
fights (5,700 gold at level 15, 12,900 at 35, 21,900 at 60). Write a new reward as so many wins (`quest_gold`, `court_reward`, the orders of the
towns, the cart of the Junk Dealer), never as a sum of gold: then it stays right at every level and can be compared.

- **A trade post counts piece by piece** (`trade_run`): one deal over n pieces costs and brings what the n pieces would one after the other. The
  price moves by half for every `trade_appetite()` pieces and comes back by half every `trade_fade_hours()`. It never asks less than 1.1 x the value
  of a good, and once it has had enough it never pays more than 1 x the value.
- **What a piece costs at a post is always more than what it brings there**, for every good, every post and every rank. So no rank brings the spread
  under 4% (`trade_my_spread`). Whoever changes appetites, spreads or the two bottoms runs `tests/db/fair_scales.test.mjs`, which looks at all of them.
- **A delivery contract pays by the price of the day** at the place it goes to, not by the usual price (`contract_offers`).
- **The Junk Dealer pays for the piece itself** (`junk_pay_plain`): the lines it was found or made with, its quality and rarity. What is added later
  (runes, enchantments, grand ones, tempers, hearts) adds nothing. A new kind of addition must be left out there and in `town_order_pick()`.
- **His cart** is priced in minutes of fights by rarity (`junk_item_price`, `junk_start_bid`), so a hero of the piece's level can afford it.
- **`resources.value`** is what he pays for a material, and the posts, the contracts, the tolls and the orders count from it: a new value moves them all.

## Who may read, call and hear what (v0.39.9)

Migration 0307. The rule everywhere: closed, until a migration opens it by name.

- **Rows.** A player reads the rows of their own hero (`characters` and what hangs on it) and of their own guild. What the game shows of
  others comes from functions (`nearby`, `hero_look`, `friends_state`...), which choose the columns. Admins read every hero: `/watch` does.
  Players write no table: there is no grant for it, and `tests/db/house_rules.test.mjs` keeps it so.
- **Functions.** Postgres opens every new function to everybody (PUBLIC); 0307 took that away for old and new ones. A function the client
  calls needs `grant execute on function public.x(...) to authenticated;` in its migration. **So does a plain helper (not `security definer`)
  that `play()` or another plain function calls**: it runs with the player's rights. Helpers of `security definer` functions need nothing.
  `create or replace` keeps the rights, `drop` and `create` loses them. `tests/db/client_calls.test.mjs` and `house_rules.test.mjs` notice.
- **Only what the game calls can be run (0358).** A player keeps the right to run a function only when something asks for it in the player's name: the
  client (also the Test lab, the admin screens and `/watch`), `play()` and `play_rules`, a plain function, a row rule, Realtime, `lab_try()`. So grant
  nothing "just in case", and when the last caller goes, revoke. `tests/db/open_calls.test.mjs` checks both directions; a word of the client that is
  spelt like a function and is no call stands in its `NOT_CALLS`. Run it with `CLIENT_SRC` against the released source before a release, as
  `client_calls`. What 0358 took back is listed in `closed_calls`, and its head has the one statement that gives it back.
- **Visitors** (no account) may call what `visitor_functions()` lists, seven functions, and the test holds the same list. One more is a decision:
  its cost is paid for everybody on the internet. The list is applied by the migration that changes it (revoke and grant), not by itself. They read no table:
  `world_page()` gives them the world, a page of 1,000 rows at a time (the tables of `content_changes`, with their row rules). The build of the site reads it so.
- **How much and how often (0352).** `play()` counts its calls (`net_tune`: `reqs_per_min`, `calls_per_min`). For what travels on its own `before_request()` counts:
  what changes something by account in `call_count()` (`direct_per_min`, 300 a minute; three windows with a fight each need about a hundred), questions and pages of tables by
  account in `ask_count()` (`asks_per_min`, 600; `ask_weight()` names what counts for more), and whatever visitors ask by address (`visitor_per_min`, 400). Questions run
  in transactions that may not write, so their numbers live in the connection of the Data API (`req.asks`), and the limit holds for each of its connections. 0 = no
  limit. Any trouble in a counter lets the call through; a call that fails is not counted. A page of a table has three seconds (`read_ms`), a request two megabytes,
  for visitors 100 KB (`admin_*` and `lab_*`: no limit). `before_request()` runs before every request: `play()`, which carries nearly everything a page
  asks for, is through after two statements, and it stays so (64 µs; a form that looked at more things first took 83).
- **Plain questions (0352).** The row rule of every table that players read begins with `(select public.asked_plain()) and ...`: the Data API answers questions to
  one table, without joins, patterns (`match`, full text) and endless lists of columns. The one exception are the shelves of the shops, which come with their pieces. A new table
  that players read needs it in its rule, `tests/db/good_order.test.mjs` notices. What needs more than that is a function. `asked_plain()` reads the statement that the
  Data API wrote. If tables answer `e_play_bad` after an upgrade of the Data API: `update public.net_tune set val = 0 where key = 'plain_only';` at once, then correct the function.
- **Whole rows are the server's.** No function that players may call takes or gives a row of a table (`characters`, `inventory`...): the Data API would offer it as a column
  of that table. Such helpers stay closed; `security definer` functions call them all the same.
- **Contact.** Whatever reaches another hero unasked (friend, party, guild, trade, duel) goes through `contact_gate(from, to, name, kind)`: true = write
  the line into their log. A new kind of request to another hero uses it too.
- **Words.** What a player says to others passes `chat_gate()` (muted?) and `chat_clean()` (filter). Letters do since 0307, and `report_chat` knows them as `mail`.
- **Support (v0.41.1, 0318).** One line for each hero with the administration: `support_lines` (who waits, closed, what was seen) and `support_messages` (`admin_name` null = the player).
  The player's functions begin with `support_hero()`, not `my_character()`: a banned hero may write too. They never say which admin answered. `support_say` and `admin_support_say` nudge the other
  side (`tv:admin` event `support`; `poke(hero, 'support')`) without the words; the stamp in `pulse()` is the number of answers not seen. Client: `lib/support.svelte.ts`, `Support.svelte`, `AdminSupport.svelte`.
- **Realtime.** Private topics only, sent by the database (`rt_send`), and `rt_can_listen()` says who may join: `tv:world`, `tv:me:<hero>`, `tv:guild:<id>`,
  `tv:party:<id>`, `tv:place:<zone>`, `tv:admin`, `tv:pvp:<fight>` (fighters and who stands there), `tv:settlements`, `tv:sieges`, `tv:boss` (only while the Boss page is open). The client listens with
  `listen()` or `watchLands()`, never with `supabase.channel()`. Who is online is `online_now()`: whose game sent a batch in the last four minutes.
- **Login by hero name** (`login_email`). Wrong passwords are counted for a name, for an address and for both together; an address the account has
  logged in from before answers only for its own. The numbers stand in the function. The address comes from `cf-connecting-ip` or the first `x-forwarded-for`,
  and is kept as a keyed hash. Without either header everybody counts as one address.

## What a request costs (v0.39.7)

`sync()` answers every action, so whatever is added to it is paid thousands of times a minute. Until v0.39.6 an eighth of a second
went into it for an experienced hero, nearly all of it for nothing. What to keep to:

- **`get_my_state_core()` is one `select` that builds the whole state.** Add a key to it. Never wrap it in a new function that
  takes the answer apart and adds something (there were a dozen of those: each one parsed and printed the whole state again).
  `tests/db/state_flat.test.mjs` compares every key with the old chain (tests/db/reference); a new key is added to the reference
  or named in the test, on purpose.
- **A function called per row must be cheap to start.** A `language sql` function that is not inlined (it has `security definer`
  or a `set`) plans its queries again at every call; plpgsql keeps the plan. Constants come from one call before the loop.
  It is not inlined either when it calls itself `immutable` and uses something that is only `stable`, such as `extract(epoch from t)` of a `timestamptz` (`weather_block()` did, 1,900
  calls for one weather map), or when a parameter that costs something occurs twice in it (`cm_priority()`: a millisecond of planning for every choice of a skill). `explain (verbose)` shows
  whether its name is still in the plan. And a small function that is called hundreds of times and writes out every name (`ct()`) needs no `set search_path`: that alone is a quarter of its time.
- **No function call on the other side of an index**: `where id = f(x)` runs `f` for every row when `f` is volatile. Put it into a
  variable, or `(select f(x))`. The same in a row policy: `user_id = (select auth.uid())`, or every hero is looked at. And a page that reads a table itself
  names the hero (`.eq('character_id', ...)`): the policy hides the rows of others, it does not find your own.
- **The Data API plans once for all heroes (v0.42.0, 0322).** Its login role has two settings: `plan_cache_mode = force_generic_plan` (a statement in a function
  is planned at the first call of a connection and never again for the one hero) and `random_page_cost = 1.1` (the data lies in memory). `select rolconfig from pg_roles where rolname =
  'authenticator'` shows them. Your own psql has neither: set both before you look at a plan or measure a function. A statement that is only good with the plan for one
  value (a rare `status` with an index of its own, `p_x is null or ...` over a large table) needs that value written out, or a branch of its own.
- **Every statement costs memory in every connection, for good.** A line `x := a + b;` in plpgsql keeps about 17 KB for each connection that ever ran it, so three thousand of them
  are most of the 75 to 83 MB a connection holds (docs/RELEASES.md, "Memory"). Rather one `select ... into a, b, c` than ten assignments, and no
  copy of a large function for one more case.
- **What the worn pieces say stands in two places:** `gear_info()` for whoever wants only that, `gear_look()` (its key `g` is the same answer) for the stat sheet and the state, with
  what they would ask next. Whoever changes one changes the other; `tests/db/quick_answers.test.mjs` compares them.
- **One stat sheet per request, one list of skills per fight.** `stats_keep(true)` remembers them (`stats_remember(kind, hero, text)`), `stats_forget()` drops them when the hero has changed.
  A new kind goes into the list in `stats_forget_one()`, and every table it is made of has the trigger `zz_perk_bonus_forget`.
- **A heartbeat reads.** `pulse()` and `nearby()` come from everybody every few seconds: `seen_at` is written at most every 45 s
  (the shortest thing that looks at it waits 3 minutes), and the night watch looks into the dark once a minute.
- A list of heroes has an end: `nearby()` gives 60 (own party and guild first) and the true number in `here_n`.
- `clime_map()` reads the weather from `weather_now`, filled by the minute; a row that is missing or old is worked out on the
  spot, so nothing is wrong without it. Changing `weather_kinds`, `rng_keys` or the terrain of regions empties it.

**The background work.** Cron calls the procedure `minute_run()`. Its parts are the list in `tick_parts()`; each part and each group in
Auto-Battle is saved by itself (a commit), so nobody waits for the whole minute. A new periodic job is a new line in `tick_parts()`.
A function that goes over many things gives each of them a `begin ... exception when others then perform public.tick_fail(what,
sqlerrm); end;`, so that one bad row does not stop the rest. `tick_log` keeps for each part the last run, how long it took, the last
good run and the last failure; the admin panel shows it (`admin_health()`). Parts that went well are noted together (`tick_notes`), one that fails at once.
`minute_tick()` does the same in one transaction, for tests and by hand. A part looks first whether there is anything to do: a row of `weather_now` says how long it
holds (`until`), and lands are worked out every 30 minutes (every five while somebody of a guild that builds there is online), because whoever acts on a land brings it up to date first. A table that grows with every fight, deal or letter needs a line in `retention_sweep()` (once an hour): first
look up what the client and the admin panel still read, and never delete anything that holds gold, items or a parcel.

## The test lab (v0.31.4)

Admin panel, tab "🧪 Test lab": crowds of test heroes that do what they are told, for trying features by hand
and from scripts. It works on every server where it is switched on. Since v0.31.5 (migration 0224, Arsen's
call) that may be the players' server too, with the same powers: there real players see the test heroes in
places, in chat and on the duel ladder and can trade with, duel and fight beside them, and the lab screen says so
in red (`lab_info().release`, `tvlab.info().release`).

**Switching it on** (once per database, by hand; `set enabled = false` switches it off again):

```sql
update public.lab_switch set enabled = true;   -- and `set max_bots = 300` is the ceiling for test heroes
```

**One lock.** `lab_switch.enabled` is false after the migration and only SQL can change it. Up to v0.31.4 the
server also refused the lab on the live project by its ref and the client never asked there; v0.31.5 removed both.
Every lab function starts with `lab_check()` (an admin + the switch); the pieces that act for a hero are not
callable by players at all, and only test heroes can be acted for. On the players' server keep in mind: autopilot
runs from the admin's open tab (close the tab and the heroes stand still), each step is a real request against
the players' database, a time skip "with their guilds" can open a siege on a real guild's land without its 12
hours of warning, and gold or items a test hero hands to a player are real. `/watch` leaves test heroes out of its
lists (`lab_hero_names()`).

**Life on the server (v0.31.6; since v0.42.0 with the heartbeats, migration 0323).** Autopilot needs an admin's open tab; "🌙 Live on the server"
does not. `lab_live_set(bots, mode)` marks heroes as living (`lab_bots.live`, null stops it). There is no job for them: every `pulse()` of a
player calls `lab_beat(hero, place)`, which moves at most one of them, over the connection that is open anyway, and only one at a time on the whole server
(an advisory lock). Nobody online = no turn and no cost. Who is next:

1. whoever this player has asked for something (`lab_asked()`: party, friend, guild, trade, duel), three seconds later, as if it had to think;
2. whoever stands beside the player, every 25 to 65 seconds;
3. the others every 10 to 20 minutes, or when they arrive somewhere.

A request that only asks (`play_look()` marks it with `lab.look`) takes a turn that is due; one that a player waits for takes it only when nobody has for another
40 seconds. One turn (`lab_live_one`) is: the hero's own `sync()` where something is to be settled, answers to what waits for it (`lab_step_core`), then one of: a
blow in its fight, a walk to a neighbouring place (rather one with a player in it, as long as fewer than two living heroes stand there), a fight with a normal monster of its level
(only where a player can see it), or standing about. In a party led by a player it stays ready beside the leader and follows. In a group's fight it plays on instinct
from the first round (`h_state.away`), so nobody waits for it. `lab_rest()` stops the clock of its own fight and of an Auto-Battle between two turns: ten minutes without a turn are never played
out. Every action is a player call made as the hero (`lab_try`), so the game's rules hold. A turn that fails is rolled back and noted in `live_did`; it never spoils the
heartbeat, waits 0.2 seconds at most for a row, and puts the player's own request back as it was (`lab_unwear`, `lock_timeout`). Its settings are called `lab.*`
because `play_tidy()` wipes `tv.*` between two calls. A turn takes 15 to 25 ms of the processor. `tests/db/lab_heartbeat.test.mjs` and
`lab_crowd.test.mjs` (eight heartbeats at once) play it.

**Chat lines.** `lab_say()` takes a line from `lab_phrases` (lang, kind any/wild/city, scope both/place/global,
`{place}` and `{monster}` filled in; among the fifteen lines that waited longest, so the list goes round before a
line returns) and says it as the hero: in Location chat seven times in ten when a real player stands in the same
place, otherwise in Global. Waiting times in `lab_switch`: `chat_gap_hero` (1500 s between two lines of one
hero), `chat_gap_global` (300 s between any two lines of test heroes in Global), `chat_gap_place` (180 s per
place). Living heroes roll 3% ("rare"), 8% or 20% for every 195 seconds since their last turn before that. Autopilot's `chat` uses the same list and
waiting times; `chat_free: true` skips them (the "Busy chat" scenario). A hero's language is drawn from the
`langs` given when it starts living. Admins edit the lines on the lab screen (`lab_phrases_add/_del/_list`).

**Time limits.** A logged-in player's request is cut off after 8 seconds on the hosted servers. The lab's heavy
calls (`lab_spawn`, `lab_setup`, `lab_as`, `lab_step`, `lab_warp`, `lab_remove`) carry `statement_timeout = '55s'`
on the function, which the API applies to the request; the screen also sends heroes in small batches and asks once
more after a cut-off request (it changed nothing). On the small test database one fully kitted hero takes 0.5 to
6 seconds, against 0.2 locally.

**Test heroes** are ordinary heroes (`characters` rows with a real `auth.users` row that has no password and an
`@bots.thornvale.invalid` address), listed in `lab_bots`. Everything the game does to players happens to them.
`lab_remove()` deletes the hero, its account and a guild it leaves empty.

**Orders.** `lab_as(bots, fn, args)` makes each hero call a player function as itself (`auth.uid()` is the hero's
for the length of that call). Only functions players may call are allowed, never `admin_*`, `lab_*`, `play*`
or `tr_*`, and only test heroes can be acted for. One hero's refusal does not stop the others; the answer lists
every hero with `ok` or its error. Values may use words the server fills in for each hero:
`$me $me_name $me_zone $me_region` (the admin), `$self $self_name $self_region`, `$first $prev $next` (+`_name`), `$i $n`, `$monster`,
`$party $duel $trade $guild_invite $friend_req` (what waits for that hero), `$guild $first_guild $me_guild`,
`$item`, `$fight`.

**Kits.** `lab_spawn(count, {name, squad, set})` and `lab_setup(bots, set)` take a kit: `level`, `class` /
`role` / `spec` / `race` / `side` (an id, `'spread'` or `'random'`; `side: 'mine'` is the admin's side, or the first side when the admin has none yet), `stats: 'auto'`,
`gear: 'auto'`, `skills: 'auto'`, `profs`, `gold`, `items`, `consumables`, `resources`,
`place` (`'$me'`, a zone id or `{zone, spot}`), `heal`, `hp_pct`, `squad`, `free` (drop fights, parties, travel).

**Autopilot** (`lab_step(bots, mode)`): one step of acting alone. `answer` accepts invitations, friend requests,
duels and trades; `duel` plays duel and land-battle turns; `siege` strikes the walls of the land the hero stands
in (besiegers) or mends them (defenders); `fight: 'attack' | 'skills' | 'defend'` plays fights; `hunt` starts
fights (`monster` to choose one); `chat` is a chance to say something. The admin's tab calls it every few
seconds, so nothing runs on the server once the tab is closed.

**Time** (`lab_warp(ids, secs, guild)`): "that much time has passed" for test heroes and the admin's own hero.
It moves every timestamp on the hero's rows back and then syncs the hero, so journeys end, cooldowns run out,
crafts finish. It does not touch other players or the world's clock (weather, sieges, auctions of others).

**Sieges.** A siege is clocks (12 h of warning, a minute of breath between strikes, 5 min of muster) plus actions
heroes take, so the lab carries a whole one: `siege_declare` as the guild's leader (`p_region: '$self_region'`),
skip the warning with `guild: true` (the siege belongs to the guild, so the guild's clocks must move), the `siege`
autopilot for the walls, skip the muster, the `duel` autopilot for the battle for the land. In a scenario
`{ do: 'step', mode: { siege: true }, times: 60, skip: 61 }` strikes again and again with the breath skipped and
stops when nobody can strike any more. Ready: Orders, Siege and the scenarios "A siege opens here", "A whole siege
in a minute", "An army for my guild". `tests/db/lab.test.mjs` plays both kinds (a ruler's land, guild against guild).

**From scripts** (`window.tvlab`, present for admins where the lab is on; `tvlab.help()` prints this):

```js
await tvlab.spawn(6, { squad: 'a', set: { level: 20, class: 'spread', gear: 'auto', skills: 'auto', stats: 'auto' } });
await tvlab.order('first:1', 'party_invite_id', { p_char: '$each' }, { each: 'rest' });
await tvlab.step('rest', { answer: true });
await tvlab.mine('pvp_accept', { p_id: '$each_duel' }, 'squad:duel'); // YOU answer each hero: $each_duel / $each_party / $each_guild
await tvlab.me('start_fight', { p_monster: 'gull_thornrat' });          // one thing YOU do as your own hero
tvlab.startAuto('squad:a', { hunt: true, fight: 'skills' }, 3);
await tvlab.run([{ do: 'spawn', count: 3 }, { do: 'order', fn: 'friend_add', args: { p_name: '$me_name' } }]);
tvlab.log();      // what each hero answered
```

A scenario is a list of steps: `spawn`, `setup`, `order`, `me` (something the admin's own hero does to each
ticked hero), `step`, `auto`, `auto_stop`, `warp`, `wait`, `select`, `remove`. `who` is `'selected'`, `'all'`,
`'squad:x'`, `'first:n'`, `'rest'`, `'odd'`, `'even'`, `'name:part'` or a list of ids or names. Saved scenarios
(`lab_scenarios`) are shared by all admins of that server.

New player functions need nothing to work in the lab: `lab_catalog()` reads them from the database. Add a ready
order to `src/lib/labcommands.ts` when a feature deserves one button. `tests/db/lab.test.mjs` covers the locks.

## Log lines and error messages (codes)

Since v0.17.8 every fight log line and every server error carries a code and its values, next to the
English text that older clients still read:

- log line: `{"t": 3, "w": "hero", "x": "You strike for 14.", "k": "l_hit", "p": ["You strike", 14, ...]}`
- error: message `Not enough gold`, DETAIL `{"k": "e_not_enough_gold", "p": []}` (PostgREST sends it as `details`)

The client renders text from the code (`src/lib/textcodes.ts` + the generated `src/lib/textcodes.json`), so
the same line can be shown in another language: translate the template (e.g. `{0} (lv {1}) rises before you.`)
in the admin panel, tab Localization, or in the migration that adds the line. Tests can check codes and values instead of matching sentences.

When you add a log line or an error in SQL, give it a code:

```sql
b.log := b.log || public.log_ev(b.turn, 'hero', 'l_my_new_line', jsonb_build_array(dmg), format('You do a thing for %s.', dmg));
raise exception 'Need level %', lvl using detail = public.err_ev('e_need_level_x', jsonb_build_array(lvl));
```

then run `KEEP_DB=1 npm run test:db` and `node scripts/textcodes.mjs` to add the template to the catalog.

A line that **deals damage, heals or gives mana or a shield** also gets a row in `FIGURES` (`src/lib/battlelog.ts`): which of its
values is the number. The fight log then sets that number in colour and counts it into the sums at the top of the turn. A move
the foe announces (`l_w_…`) and a combo stand out by their code (`lineStyle()`), and a line in which the monster in front speaks of
itself may be listed in `OWN_DEED`, so that its name is not repeated under its heading.
`tests/db/textcodes.test.mjs` fails if a line or error has no code, or a code is missing from the catalog.
`node scripts/textcodes.mjs --migrate <number>` writes a migration that adds codes to every plain one it finds.

**When a line happened** (v0.45.3). `write_log()` stamps a line with `tv.log_at`, else with `play_now()`; outside a replay both are `now()`. Whatever settles something of the past
(a new kind of work, a journey) calls `log_at(t)` before it writes and `log_at(null)` after. In a stretch that is worked out in one go, `play_at(ids, start)` comes first and
`log_at(end)` second: `prof_gain()` then puts a new level somewhere in between. Readers sort by `created_at`, then `id`; `id` alone is the order of writing. Test: `true_times`.

## What a player downloads (v0.40.1)

`npm run build && npm run size` prints the numbers (compressed) and fails when they are over the budget at the top of `scripts/size.mjs`; every pull request runs it.

| Step | What | Budget |
|---|---|---|
| The start page | `Gate.svelte` and the login, for a visitor who is not logged in. The build names its files in the head of the page. | 170 kB |
| A hero on the screen | what `App.svelte` imports. The script in `index.html` asks for these files (`tvFiles`): at once for a login on the device, else behind the start page. | 560 kB |
| Behind the first screen | the screens a hero opens next (`ahead()` in `App.svelte`) and the drawings of gear | 1,700 kB |

- **The start page knows nothing of the game.** `src/Gate.svelte` may import what needs no hero: `lib/login.svelte.ts` (`door`, `toast`), `lib/errtext.ts`, the words. One import of `game.svelte.ts`
  brings 400 kB back, and `npm run size` says so.
- **While somebody reads the start page** the game's files, the words and the world's tables come (`fetchWorldAhead()` in `lib/contentcache.ts`: from the website, never from the game server, and
  not on a device that saves data). Whoever logs in after that waits for the hero alone.
- **The drawings of gear** are `lib/forgeart.ts`, 60 kB, and only `lib/gearart.svelte.ts` may load it. Take `drawing(…)` or `pictureOf(…)` from there; until they are here it answers with nothing and the
  tile shows its sign.
- **A new screen or window**: a line in `src/lib/screens.ts`, and `const Name = lazy('Name');` instead of the import where it is used. It is then used like
  the component itself, only `bind:` does not reach through. One plain import of it anywhere puts it back into the start (`tests/unit/screens.test.ts`).
  A window that decides by itself whether it shows must be mounted only when there is something to show (see `PvpArena`, `SeaBattle` in `App.svelte`), with `quiet`.
- **The addresses of the painted pictures** come from `virtual:pictures/art` and `virtual:pictures/stage`, which `scripts/lib/pictures.mjs` writes in the build: every file of the two folders in one short text.
  Do not list pictures with `import.meta.glob`: it writes every name three times. The start page does not load the list, it imports its one painting by itself (`Backdrop.svelte`).
- **Which file a module goes into**: `scripts/lib/chunks.mjs`. The files form layers and import only downwards. `boot` stays apart from the game because labels are
  built while modules load, and the language must be there first.
- **What a release costs**: only files whose own content changed. A file that merely names a changed file has a new name too, but the service worker makes it out of the old one
  (`/parts.json`, `scripts/lib/parts.mjs`, `remade()` in `pwa/sw.js`), checks it against a checksum, and downloads it when anything is wrong. One changed line in `types.ts`
  renames about 100 files and costs 22 kB. So keep what differs from release to release out of the code: the version stands in the start page (`<html data-version>`;
  `__APP_VERSION__` reads it there).
- **Patch notes** are written in `src/lib/patchnotes.ts` as before. The build puts the newest minor versions into What's new and the rest into a file that only "Show older updates" loads.
- **World data** (`lib/contentcache.ts`): a translated player keeps the English rows as well, so a corrected word is put in on the device (`lib/contentcopy.ts`). A `load` for `keptRows`
  must put `en(...)` around its queries.

## Releasing an update

1. Work on a branch, open a pull request. Cloudflare builds a preview link for it, on the test database.
2. Bump `version` in `package.json`, add an entry to `src/lib/patchnotes.ts` and `CHANGELOG.md`.
3. If the database changed, add a new numbered file in `supabase/migrations/`. What locks a table (`alter`, a trigger, a rule for rows, an index) comes last in it. The release
   takes all tables at one moment before the first file (`release-bundle.mjs`), because a request that holds one table and wants the next must never meet a migration that does it the other
   way round. A file that changes many tables and may be run by itself does the same in front of them (0352, chapter 5). `create`, `alter` and `drop policy` take more than
   their own table: on a hosted project each of them borrows `auth.users`, `realtime.messages` and others until the end of the transaction. Try a release as `postgres`, not as the superuser.
4. `npm run check`, `npm test` and `npm run test:db` pass (GitHub runs them too).
5. Run the new migration on the **test** database, then merge to `main`: testers have it.
6. Players get it when `release` is moved to `main`, after the live database has the migrations: [RELEASES.md](RELEASES.md).

## Fights with several monsters (v0.41.4)

- One monster stands in front (the columns of `battles`); the others wait in `m_state.pack`. Those with `in` are at the flank, the rest arrive in turn `arrive`. **Every monster that has arrived acts in every round**, alone (`battle_monster_turn_v0170()`) and in a party (`party_monster_turn()`):
  - in reach, the front one does its move and each one at the flank strikes (`battle_pack_round()`: 30%, 50% under a pack leader, `pack_flank()` and `PACK` in `types.ts`);
  - out of reach they share the distance of the front one and walk with it (`battle_pack_walk()`);
  - in the round of a kill (`m_state.fresh`) the one that steps up strikes from the flank once more if it was there before (`fresh_in`, `m_stepped()`), and `tv.spare` keeps every blow from knocking a hero out.
- A pack stands around the hero from round 1. Only helpers who hear the noise, are called or belong to a Group Auto-Battle of several heroes come later.
- `npm run sim -- --packs` measures fights with packs. v0.41.4 against v0.41.3: the same share of wins, 5 to 15% more damage taken.

## What a blow costs (migration 0346)

A blow by hand takes the server 4 to 5 ms of processor time, the start of a fight 11 to 12, its last blow about 20, an exchange in a duel about 10. The way of a blow: `fight_action()` → `fight_step()` (reads the row once and locks it) → `battle_act()` → the monster's round → `battle_save()` → `fight_parts()`.

- **The class is asked once, in front.** `battle_act()` sends the four classes that change every action to their own layer (`_v0358` tidecaller, `_v0357` deathless, `_v0356` augur, `_v0355` hourkeeper) and everybody else to `_v0354`; `battle_use_skill()` asks the same way which skills an addition belongs to. A new class gets a branch there, not one more layer around all the others: every function that takes and returns `public.battles` copies the whole row, hero sheet and log included, and costs each class its share.
- **Only its own lines.** `fight_step()` takes the lines of earlier turns off `b.log` and puts them back at the end. Inside a blow the log therefore begins with this blow: count from `jsonb_array_length(b.log)` at the start of your function, never from the start of the fight.
- **One skill, not the list.** `battle_skill(b, id)` is the row that `battle_skills(b)` has for it. Whoever needs one skill asks for one. A step that changes skills goes into both (`tests/db/lighter_blows.test.mjs` compares them).
- **`battle_save()` names `status` and `ended_at` only when the fight has ended.** Postgres fires a trigger `after update of status` whenever the column is named, changed or not; there are sixteen of them. So a trigger that should see every blow must not wait for `status`, and a function that ends a fight sets `ended_at`, too.
- **`fight_parts()` is `play_parts()` for a fight alone**: it knows which fields are large. A new large field (jsonb) of `battles` belongs on its list; a column that is not on the list is sent whole when it changes.
- **`language sql` is planned anew at every call unless Postgres can build it into the query that calls it.** It cannot when the function has a `set` or `security definer`, reads a table, or says `immutable` and uses something that is not (`jsonb_build_object()`, `format()`, `concat_ws()`, `ct()`): 0.1 to 0.2 ms for a small one, 1.2 ms for the list of a duel's skills. Then write it in plpgsql, which keeps the plan. The other way round, every connection keeps its plans, and wide rows make them large: `battle_skill()` as one statement with all its steps side by side kept twice as much as the same steps one after the other.
- **Dice.** The number and the order of `rnd()` in a blow are part of its result: a change for speed leaves them alone, and `npm run test:golden` shows when it did not.

## Blows between heroes, blessings and rulers (migration 0347)

- **A blow between heroes** counts `pvp_dmg_scale(level)` of what it would do to a creature: 45% from level 7 to 20, then less with the root of the level (28% at 50, 24% at 70), so that a duel lasts about five rounds at every level. Companies of a siege have a scale of their own: whatever a class adds to a blow asks `pvp_scale_vs(fight, target)`, which knows both.
- **A support skill stays one when it also strikes.** Ask `kind = 'support'`, not `mult = 0`: 53 blessings of attack and critical hits also hit for 70%. A blow of its own is `mult > 0 and kind <> 'support'`: only that opens a fight on half its waiting time, spends or gathers what a class saves up (Grit, Chi, Aim, Zeal, the tide), and closes a combo. A blessing can be given to an ally, a group's supporter keeps it up, and the Monk's harmony counts it. It strikes what its hero's weapon reaches: from further away `skill_no_blow()` hands on the same skill without its blow (in a group's fight and in a siege nobody stands far away), and against the Briar King it raises the hero's own strike. Outside a fight it only blesses. For whoever watches (`skill_move()`, `plan_judge()`) it is a rally, not a blow. The client asks the same in `src/lib/targeting.ts`, `combos.ts` and `tides.ts`.
- **Rulers** of level 19 to 74 took one step up (`combat_tune.rulers_step`); a ruler that is added later is written with its final numbers. A notice about one pays 12 `fight_income()` of its level (`quest_gold()`).
- `pack_mounts.on_sale`: what the embassy sells. Whoever owns a beast that is not on sale sees it there and drives it.

## Time away (v0.38.9)

- Auto-Battle and Auto-Gathering of a hero whose player was away are worked out over several requests: each one stops after about 1.5 to 4 seconds, `characters.action_ends_at` then still lies in the past, and `sync()` answers `catching_up`.
- Between two such requests the hero is only half way through the night. **Nothing may judge the hero by `now()` while `action_ends_at <= now()`**: `hp_at(hero, now())` counts hours that have not been worked out yet. `night_watch()` once did and carried nearly every gatherer in a dark land home after two ambushes, for 5% of their gold. The replay finds the right moment itself (`dark_at`) and calls `gloom_fall(hero, true)`, which is free.
- `npm run sim` plays every class at every level with shop gear of its tier. To see what an update does to heroes that exist already, run the new migrations on a database of the old version with heroes in it and compare the tables row by row: new databases never show what old rows do.

### A group whose heroes are all away (v0.42.0)

- **When a fight may be worked out.** `party_auto_run()` fights every fight of a Group Auto-Battle for real while one of its players is at the game (`party_auto_seen()`: `seen_at` within five minutes; test heroes that live on the server do not count). It works fights out (`party_auto_ff()`) when nobody can have seen them: all players have been away for five minutes, or the fight is overdue by more than three (the server stood still, or a group of more than six cannot keep up).
- **Looks.** For a group that nobody watches the job of the minute comes by every `group_look_mins` (`party_autos.look_at`), fights one fight for real and works out the rest since the last look. Three real fights under the same circumstances (`group_min_sample`) are enough for a block of nine, four for sixteen and so on; what starts the sample over is in `party_auto_sample()` and `auto_sample_add()`. A block also ends at a level, a defeat, a broken piece, an empty belt or quiver, at the next night, weather or meal and where the week does (Monday 00:00 UTC, for the ladder), and a real fight follows. `party_autos.known` lets the first request of a hero who comes back settle everything without waiting for a real fight.
- **Mana goes on through a block from fight to fight** (`ms` and `mp` in the sample, a tonic below 30%). Whatever takes many fights to settle has to be followed like this: taken from the fight that was drawn last, it would stay for hours where the first real fights had it. HP settles within a fight or two and comes from the draw.
- **Between two looks the heroes are up to a quarter of an hour behind**, a group whose gear breaks piece by piece up to `group_lag_mins` and one look (every broken piece, like every change of weather, asks for three real fights, and a group gets at most 1/240 of the server; further behind than that the rest is worked out from what is known): do not judge them by `now()` (see above). Before a hero is taken out of a run (a siege) call `party_auto_settle(run)`, or the fights since the last look are missing.
- **Whoever stops or leaves by himself goes through `party_auto_part(run, hero)`** (0348). For `group_rest_secs` the fights are looked at as always, then the rest is worked out; where nothing is known one real fight shows it. After `group_wait_secs` he has his answer in any case. What is open then stays open: `party_autos.asks` remembers who has asked to go and when, the next request of anybody in the group or the job of the minute goes on from `next_at` (up to there everything is booked) to that moment, and then he goes. Until then he is still in the run, also when his party has parted, and `party_state()` shows it to him. Asking counts as a visit (`party_auto_seen()`).
- **A run belongs to its leader, and it goes on without him.** Whoever goes for good (leaves, is kicked or banned, deletes the hero) hands it on with `party_auto_hand_on()`, to somebody who has not asked to go himself; the trigger `party_auto_on_death` catches a hero who is deleted by any other hand. `party_auto_heads()` says how many a run counts, with those who have left Thornvale while hours with them are still open.
- **What a won fight gives stands in two places**: in `battle_conclude()` and the triggers of `battles` for real fights, in `auto_ff_wins()` (what is found and learned) and `auto_ff_book()` (records, deeds, gold, wear, XP, the session) for worked-out ones, alone and in a group. Something new belongs into both.
- **Rare things come in clusters.** A worked-out fight repeats one of the latest real ones, and one fight in five to fifteen is real. On average everything is as often as in real fights, but what happens once in a thousand fights (somebody falls while the others win) comes less often and then several times. Finds are rolled anew for every fight. More looks (`group_look_mins`) make it smoother and cost more.
- **Locks** are taken in the order party, run, heroes. The job goes past a group or a hero that is held; only a hero who stops or leaves waits (`party_auto_settle()` takes the party and the run also when there is nothing to do). Heroes are held `for no key update`, never `for update`: a request writes down the hero's visit, which refers to the hero, before it asks for the hero's row, and a stronger lock later on in the group's transaction would make the two wait for each other.
- `tests/db/groups_away.test.mjs` and `groups_away_queue.test.mjs` (several requests at the same moment) hold all this.

## The world map (v0.34.1)

The map is one canvas the size of its window, drawn once per frame while something moves (`src/lib/mapdraw.ts`).

- **Background** (`maptiledraw.ts`, `maptiles.ts`): ground, water, symbols, borders and fog are square tiles of 512 pixels
  in seven steps of detail, drawn in a worker (or on the page where a worker can't). A missing tile is covered by a
  coarser or finer one. Anything new that stays put on the map belongs here.
- **Shapes** (outlines, borders, what the tiles are painted from) are worked out in the same worker from plain data (`Lay` in `maplay.ts`, the work in `mapshapes.ts`) and kept on the device
  (`geocache.ts`). Raise `SHAPES` in `maplay.ts` when one comes out differently; `tests/unit/mapgeo.test.ts` notices it. Never call `mapshapes.ts` from the page: it is seconds of a slow phone.
- **Markers, names and roads** are drawn over the tiles every frame from the `scene` in `WorldMap.svelte`. Their sizes are
  screen pixels. Draw text and markers through `sprite()`, never with `fillText` in a frame.
- **Camera** (`mapcam.svelte.ts`): the only thing that moves the map. Layout that is costly follows `cam.zoom` (set when it
  comes to rest), not `cam.at` (every frame).
- **The room** (v0.42.1). In a building of a city the panel beside the map takes 65 % of the frame (640 to 900 px, a PC from 1100 px on): `room` in `WorldMap.svelte`, true from the
  first drawing on, never with a transition, because every step of a width would draw the map anew. The map then gets its new size once, and `newWidth()` moves the camera in the same
  step: what you just tapped stays under the finger, otherwise the place of the hero is in the middle. `clearOf()` (`placeview.ts`) keeps that place out from under the docked chat (`dock`).
  The effect that measures the frame must not read the camera: a second watcher in the same drawing makes the browser complain in the console, and the journeys fail on that.
- **The region view and guild buildings** are SVG over the canvas, moved as a whole by the same camera.
- **Sections of guild cities** (`CityWards.svelte`): one ward for each section, at least three, between as many main streets
  (`wardSeats` and `cityWards` in `plots.ts`). A new section needs an entry in `DISTRICTS` and a rule in `districtOf`; its
  place in `WARD_RING` (`areas.ts`) and its colour (`TINT`) are optional. They are buttons once a circle of 22 pixels fits
  into the narrowest one (`WARD_PX`); below that a tap brings the city closer.
- Pulsing rings are small elements animated by CSS. Do not animate anything on the canvas while the map is at rest.
- The shapes of the terrain symbols are in `MapSymbols.svelte`, where they stand is in `mapterrain.ts`.

## Places inside lands (spots)

Every place a land shows on its region map (hunting ground, lair, dungeon, gathering spot, village, city) stands on a
saved spot in `place_spots`: an offset from the land's point (`regions.x`, `regions.y`), in map steps. Moving a land
moves its places with it; nothing is ever laid out again on its own (`src/lib/layout.ts`).

- A migration that adds places must also save their spots. Apply it to the test database, then run
  `TEST_DB_URL=postgres://postgres:postgres@127.0.0.1:54329/postgres npx tsx scripts/placegen.ts` and keep only the
  `insert into public.place_spots` part of its output in your migration (saved spots are never touched).
  `tests/db/place_spots.test.mjs` fails while a place has no spot; until then the game lays it out on the fly.
- Admins move and lock places in the admin panel (Places tab).
- Guild buildings keep world coordinates; a trigger moves them when their land moves.

## The wide sea: islands, ports and far lands (v0.36.6)

- **Islands** are ordinary lands with `regions.continent = 'isle_*'` and no side. No road or ferry leads to them. Rules that pick a place from the whole world
  must leave them out with `public.isle_land(region)` (contracts, trade news and road bandits already do). Robbery there is a crime, as in the kingdoms.
- **Port cities** stand inside a coast land. The land's `entry` is still its hunting place, so the land stays open to everybody, and the port is one more
  walk away. Their buildings are copied from Varrow Landing: a new kind of city building must be added to the six ports too.
- **Far lands** (71 to 100): `src/lib/farlands.ts` has their points, and `wideSea()` turns the big world on when the islands are in the database. A far land without rows in `regions` is a drawing only; all three have them now: Whalefall since v0.38.2, the Sunless Coast since v0.38.6, Worldsend since v0.38.8 (see below).
- The migration is made in three steps, on a database that has every migration before it:
  `node scripts/islegen.mjs > supabase/migrations/0276_islands.sql`; run it; `npx tsx scripts/placegen.ts --shore --rows > scripts/lib/islespots.txt`, then the
  first step again on a database without it. The Ukrainian of a new part comes with `npm run l10n`. Names are in `scripts/lib/islefauna.mjs`,
  the rules in `scripts/islegen-body.sql`.

## Ships and the open sea (v0.37.2)

- **A water is a zone.** `sea_waters` holds 739 of them (`id`, middle, outline, `kind` 1 to 4, neighbours `near`, lands on the shore), and each has a place `sea_<id>` with `region = null`.
  So a hero at sea stands in a place like everybody else and can fish and chat there. Rules that need a land must take `region is null` into account.
- **Where a ship is:** `ships.state` is `building`, `docked` (in `city`), `anchored` (in `water`), `sailing` (from `from_x/y` to `to_water`, then `route`, then `dock_at`) or `coming` (a pilot brings it).
  `ship_settle()` moves it on; it is called by the sync of everybody aboard and by `ship_state()`. Lock the ship before the heroes.
- **Who is on it:** `ship_aboard`. A hero under way has the action `sail`. Whoever leaves the ship in any other way (a defeat, an admin) is taken off by the trigger `ship_left`.
- **What a ship can do** comes from the hull (`ship_hulls`), the build (`ship_builds`) and what each material does (`ship_natures.fx`, summed by `ship_fx()`). `ship_spec()` and `ship_secs()` have mirrors in
  `src/lib/ships.ts`, and `tests/db/ships.test.mjs` compares both. Change them together. Tuning is in `combat_tune` (`ship_*`).
- **Wind and sights** (`sea_wind`, `sea_sight`) are rolled from the server's own key by time block, so nothing about them is stored and nobody can work them out ahead.
- **Which port takes somebody in** (v0.40.5): only `tow_port(x, y, water)` decides. Heroes always get a port on a home continent; a ship (give it `ship_spec() ->> 'water'`) also one in a far land (`far_land()`), if it can leave it by itself.
  `sea_passage(hero)` says where a boat would bring a hero without a ship, for how much and how long; `sea_rescue()` and `ship_state().stranded` both use it. What was paid stands in `sea_fares` with the start of that journey, so that `cancel_travel()` can give it back.
- **A hull under a tenth** does not sail. `ship_json().tow` is there exactly when `ship_tow()` works. A new rule that keeps a ship from sailing needs a way out like this one.
- **A planned road** goes on in `route_next()`, called by the sync. What `journey_leg()` raises ends the route there, never the sync; only errors worth another try (locks, deadlocks) are passed on. A new cost of a road belongs into `leg_cost()` and `plan_route_check()`.
- **A new port:** add it to the lists in section 1 of `scripts/ships/body.sql`. The migration is written by `npx tsx scripts/seagen.ts --write`; the words of the sea are in `scripts/ships/seawords.mjs`.
- The client draws the sea on the world map: `seadraw.ts` (canvas), `SeaMarks.svelte` (what can be tapped), `SeaPanel.svelte` (the panel), `shipart.ts` (the picture of a ship from its parts).

## Battles at sea (v0.37.7)

- **One row of `sea_battles` per battle**, with everything about how it stands in `st` (jsonb; the letters are explained above `sea_odds()` in 0283). `sea_play(st, orders)` turns one state into the next and touches no table,
  so a rule can be tried out by calling it in a loop. `sea_plan()` picks what the other side does next, `sea_mates()` what the mates would do.
- **Status:** `active` (turns), `boarding` (an ordinary `party_fights` row with `party_id` null; `sea_stormed()` picks it up when it is over) or `over` (kept two days for the result window). The ship has the state `battle`, its heroes the action `sail` without an end.
- **Nothing runs in the background.** `ship_settle()` calls `sea_settle()`, which plays the turns whose time is up. After two turns without any order, or when nobody aboard is awake (`sea_awake()`: seen within 3 minutes), `sea_alone()` plays the rest at once.
- **Fairness:** `sea_match()` compares a ship with what is usual for that level: `give` (its guns), `take` (its hull) and `worth` (1 = equal). A foe has the same numbers at every level (`sea_foes`), so tune the foe, not the level.
- `sea_cannot()` and the sums of `sea_play()` have mirrors in `src/lib/seabattle.ts` (what the buttons say); `tests/db/seabattle.test.mjs` compares them. Change them together.
- A new foe needs a row in `sea_foes`, a drawing in `shipart.ts` (`BEASTS`, `corsairLook()`), and, for a new plan, a branch in `sea_play()` and in `answer()` and a line in `PLAN` (`seabattle.svelte.ts`).
- The corsair captains are monsters of the place `corsair_deck`, which has no land and is not on the map. `sea_storm()` takes the one nearest to the level of the ship.
- Client: `SeaBattle.svelte` (the window, open on every page), `SeaScene.svelte` (the picture), `ShipGuns.svelte` (the shipyard).

## Robbery at sea (v0.37.9)

- **One row of `sea_duels` per battle between two ships of players** (`a` attacked), with both sides in `st -> 'a'` and `st -> 'b'` (the letters are explained above `sea_side()` in 0287). `sea_clash(st, orders of a, orders of b)` turns one state into the next and touches no table. Battle numbers come from the sequence of `sea_battles`, so that the client knows which battle is the newest.
- `sea_view(st, side)` turns the state round into the shape of `sea_battles.st`: that is why one window (`SeaBattle.svelte`) and one function (`sea_battle()`) serve both kinds. What the client works out itself stands in `src/lib/seaduel.ts`; `tests/db/searobbery.test.mjs` compares it with `sea_clash()`. Change them together.
- **Orders** of both sides are kept hidden until the turn is played: when everybody who is awake is ready, or when the clock runs out (`duel_step()`). What a side has loaded is public. Posts without an order get what `duel_mates()` thinks is right; that is also what a sleeping crew does (`ships.mood`: run or fight).
- **Status:** `active`, `boarding` (an ordinary `pvp_fights` row with `state.sea = true`: no rating, no loss of health; `duel_boarded()` picks it up) or `over` (kept two days).
- **Who may be attacked:** `sea_rob_no()` gives the reason why not, `duel_begin()` decides about `crime` (home waters, `sea_waters.kind = 1`: Wanted, bounty) and `gank` (10 levels below: no loot, no loss, a bounty). Hours of peace are `ship_calm` and `ship_again` in `combat_tune`.
- **Locks:** always the battle first, then both ships in the order of their ids, then the heroes in the order of theirs. `sea_rob()` locks both ships before `sea_hero()` does, because two captains can attack each other at the same moment. Whoever only looks (`duel_settle()`) skips what is locked.
- **Balance** was tuned with simulated battles between crews of mates: numbers of one volley are in `sea_blow()`, everything else in `sea_clash()`. No player has tried them yet.
- Client: `sails.svelte.ts` (other ships, asked for every 15 seconds while the chart is open), `SeaMarks.svelte` (on the chart), `SeaPanel.svelte` (the list and the attack), `PvpArena.svelte` (the fight on the deck).

## Giants (v0.38.2)

- **A monster with anything in `monsters.tricks`** (`grip`, `blow`, `sweep`; on the Sunless Coast also `snuff` and `stare`, in Worldsend `chain` and `ledge`) is a giant. It is always fought as a `party_fights` row, also by one hero and without a party (`party_id` null); `start_fight` and `start_auto` refuse it. `group_hp()` and `group_strikes()` count at least `giant_min` (3) heroes (see "Big parties" for more than four).
- **State** is `m_state.gi` (the letters are explained above `gi_set()` in 0288). `giant_plan()` at the start of a turn says what comes (`turn % 6`: 2 grip, 3 the long breath or the chain, 4 the blow is announced, 5 it falls, 0 the hungry eye or the breaking ground, 1 the sweep, not in turn 1), `giant_act()` at the end of the turn does it, `giant_free()` after every blow looks whether the held hero is torn loose, `gi_rises()` whether it gets up again. A held hero has `h_state.grip` and `daze`.
- A new way to hurt a monster must pass the damage to `gi_hit()`, or it does not count for tearing loose and for "two must finish it".
- **Numbers** are in `combat_tune` (`giant_*`) with a mirror in `src/lib/giants.ts`; `tests/db/whalefall.test.mjs` compares them. Tuned with simulated Group Auto-Battle of level-70 heroes in plain shop gear: alone 4 of 64 won, pairs about 60%, three heroes 65 to 100%, four nearly always; the Undying Heart needs four with a healer. No player has tried them yet.
- Rules that pick a monster for a hero who is alone (ambushes, night, lairs) must leave giants out: `cardinality(tricks) = 0`.
- Client: `GiantCard.svelte` in the fight window, `giantwords.ts` (the words), `isGiant()`.

## Big parties (v0.38.4)

- **Up to 20 heroes** in a party (`party_max()`) and in a fight somebody called for help in (`help_max()`); `PARTY_MAX` in the client. Up to four heroes every rule is the one of before: the numbers past that are `party_*` in `combat_tune` with a mirror in `src/lib/bigparty.ts`, compared by `tests/db/big_parties.test.mjs`.
- **The monster:** `group_hp()` (+0.75 of its health per hero up to the fourth, +1.5 past it), `group_strikes()` (one strike for every two heroes, fewer again when heroes fall: `party_monster_turn()`), `group_atk()` (blows 5% harder per standing hero past the fourth), and the great blow of a giant 25% per hero. Past four, party heals and blessings reach so many that every hero is worth more than one: that is why it grows faster than the party.
- **The share:** `party_share(n)` = 0.95 for every hero past the fourth. XP and gold have it in `battles.xp_share` and `gold_share`. **Everything else a won fight gives must ask for it:** `loot_share(battle)` for a chance or an amount, `loot_rolls(battle, n)` for a number of rolls. A new reward per hero that forgets this makes 20 heroes twenty times as rich. Group Auto-Battle has its own 0.95 per hero from the first one on (`group_farm_mult`), which already covers XP, gold and gear; its materials follow `party_share`.
- **The work for the server** grows with the square of the party (everybody looks at everybody), so:
  - The stat sheet and the sums of bonuses are remembered per hero inside a transaction (`stats_recall` / `stats_remember`, 256 drawers). Something that changes a hero's numbers calls `stats_forget_one(hero)` or `stats_forget()`.
  - The full health of others comes from `vitals_max()` (table `hero_vitals`, up to 20 seconds old). Never call `char_stats()` for every member of a party in something the client polls.
  - `party_state(p_fight, p_since, p_stamp)` answers `{same: true}` when nothing happened since the stamp, and leaves the members out while a fight is on (`joinParty()` in `logjoin.ts` puts them back).
  - Heroes of a big party keep the last 40 lines of the log in their own battle row; the shared row goes away an hour after the last hero's row has (`party_fights_sweep()`, a part of `minute_run`).
  - One fight of a Group Auto-Battle of 20 takes seconds, and a player's call is stopped after 8: groups of more than `party_auto_self` (6) are fought by the background work only (`minute_run()`).
- **Balance** was tuned with simulated Group Auto-Battle of level 20, 45 and 70 heroes in shop gear. No player has tried it yet.
- Client (v0.40.8): `PartyTiles.svelte` shows the others of every party, 1 to 19 of them; what is shown first, the signs and the ranks in the picture are in `src/lib/mates.ts`. On a phone more than six are the five worst off and a tile that opens everybody; the order is asked for only when a new turn begins, so that no tile moves under a thumb. The heroes behind the first four are drawn in figures that are loaded already: nobody calls `hero_look()` for sixteen more. The dense lists in `Party.svelte` and `GroupAuto.svelte`; the table in the guide.

## Fallen or away in a party fight (v0.40.8)

- **A defeat costs once.** `hero_beaten(battle)` (called by `battle_conclude`) says where the hero wakes, in one journal line, and puts the place into `h_state.wake`. While the party fights on, `h_state.lie` holds the place where the hero lies: `night_watch` leaves such a hero alone (`lies_in_fight()`), and `party_fallen_home()` brings the fallen home when the fight ends. Dungeons and the isle have their own rule there.
- **Away.** `h_state.away` counts the turns in a row whose time ran out on a hero; from two on (`hero_away()`) nobody waits any more: `party_after_action` lets instinct play for them (`party_instinct()`) as soon as all the others are done. Any action of their own ends it.
- **Turns that ran out while nobody looked** are played by `party_catch_up()`, at most half a second in one call of a player; `party_fights_late()` in the minute job does the rest, three seconds a minute. A new loop over turns needs such a limit too.
- `party_state` gives the fight to the fallen until two minutes after its end. A result stays on the screen: the client never sets `lastBattle` to null for a hero whose own battle is over.

## Whalefall (v0.38.2)

- **121 lands** with `continent = 'whalefall'`, no side, not contestable, ruled by the lord who lives there. `isle_land()` holds for them, so contracts, trade news and road bandits leave them out; for robbery between heroes they are open land, not home waters. Heroes stay level 70: a check against `min_level` must go through `wear_level()`.
- **The beat** (`beat_no`, `beat_wait`, `beat_open`; mirror `src/lib/beat.ts`, compared by the test): blocks of three hours. `region_roads.beat` null = always open, else closed when `(block + beat) % 3 = 0`; a closed road is no error, `journey_leg_untolled()` adds the waiting. `regions.beat` is the number of the land; its ground is open when `(beat * 7 + block * 5) % 11 = 0`. Nothing is stored and no job runs.
- **What is found:** `foe_tier(monster, level)` instead of `level_tier(level)`: the far lands leave tiers 16, 17 and 18, all others 15 at most. Named pieces are `wf_*`.
- **The migration** is written by `scripts/whalefall/gen.mjs` (see its head for the steps) from `engine.sql`, `body.sql`, `fauna.mjs` (names) and `items.mjs`; `npm run l10n` appends the Ukrainian. Edit these, not the file.
- **Landings** are the lands in `sea_waters.shore`; the list is `LANDINGS` in `gen.mjs`.

## The Sunless Coast (v0.38.6)

- **94 lands** with `continent = 'sunless'` and ids `sl_*` (hunting grounds `sp_*`), built like Whalefall: no side, not contestable, ruled by the lord who lives there. The waters around it are dark water (kind 3, level 70).
- **It is always night there, except where a lamp burns.** `sun_phase(region, t)` and `sun_night(region, t)` are the only places that know it: whatever asks "is it night?" for a place or a hero must ask them (or `hero_night(hero, t)`), never `clime_phase()` or `world_night()`. Those two still give the sky of the rest of the world.
- **Lamps** are rows of `lamp_lights` with a start and an end. `lamp_feed(logs)` makes the last row longer or starts a new one: `lamp_secs` for a log, `lamp_hours` at most. Old rows stay for some days, because the hours of a hero who was away are worked out later and must find the light that was there.
- **Dark is rich:** `dark_tries()` raises the rolls for materials by `dark_rich` where no lamp burns. It stands inside `loot_rolls()`, so the share of a big party comes on top.
- **Two more tricks of giants:** `snuff` (one of five heroes must Defend, else everybody strikes 35% weaker for two turns: `gi_flame()`, `gi_keeps()` for Group Auto-Battle) and `stare` (it strikes whoever did the most damage in the turn, by their share of it). Both are done in `giant_light()`; the mirror is `flamesNeed()` and `starePart()` in `src/lib/giants.ts`.
- **What is found:** tier 17 (`foe_tier()`), named pieces `sl_*`. All monsters of one name share a piece.
- **Boards:** on the far lands `board_posts()` shows twelve hunts and twelve lords a day, picked by the date.
- **Numbers** were tuned with simulated Group Auto-Battle of level-70 heroes in gear of item level 80: alone 0 of 64 won, pairs 10 of 48, three heroes about half, four with a healer nearly always. She Who Ate the Sun: four heroes won 3 of 4, eight 2 of 4, twelve 2 of 3 (with `party_turns`: 5 turns more for every hero past the fourth). No player has tried it yet.
- **The migration** is written by `scripts/sunless/gen.mjs` (its head has the steps) from `engine.sql`, `body.sql`, `fauna.mjs` and `items.mjs` through `scripts/lib/farland.mjs`, which the next far land can use too; `npm run l10n` appends the Ukrainian. Edit these, not the file.
- `tests/db/sunless.test.mjs` covers all of it, and the numbers the client has.

## Worldsend (v0.38.8)

- **130 lands** with `continent = 'worldsend'` and ids `we_*` (hunting grounds `ep_*`), built like the two other far lands. The waters around it are the edge of the world (kind 4, level 70). The city is `brink`.
- **Chains** are roads with `region_roads.chain`: the direction from `a` to `b` in eighths of a turn, counted like the wind (0 = right, 2 = down). `sea_wind(t)` changes every 5,400 seconds. `chain_course(chain, wind)` says 1 with the wind, -1 against it, 0 across; `chain_wait(chain, t)` is the time until it no longer blows across, `chain_turns` (3) winds at most, and `chain_pace(chain, t)` is 0.75 or 1.25. `journey_leg_untolled()` adds both. From `b` to `a` the direction is `(chain + 4) % 8`. Nothing is stored and no job runs.
- **The edge:** `regions.rim` is the direction out of the world. While the wind blows in over it (`rim_open()`), `beat_rich()` doubles what is gathered there, as the open ground of Whalefall does.
- **The client** gets the next five winds in `clime_map()` and works out the rest itself: `src/lib/chains.ts` is the mirror, and the route finder in `WorldMap.svelte` counts the waiting at the hour when the hero would be at the chain.
- **Two more tricks of giants:** `chain` (turn 3: one pair for every five heroes, exactly one of the two must Defend: `giant_chain()`, `giant_break()`) and `ledge` (turn 6: at least half of the heroes who stand must Defend: `gi_stand()`). `gi_duty(fight, hero)` tells Group Auto-Battle who holds and who strikes. `GIANT.chain` and `GIANT.ledge` in `src/lib/giants.ts` are the mirror.
- **What is found:** tier 18 (`foe_tier()`), named pieces `we_*`; the pieces of the Leviathan are in `maw_pieces`.
- **Numbers** were tuned with simulated Group Auto-Battle of level-70 heroes in gear of item level 80: alone 0 of 88 won, pairs about a quarter, three heroes 4 to 6 of 9, four nearly always, at level 100 only with gear of item level 90. The Last Titan (gear 90): eight heroes won twice, after 100 and 128 of their 140 turns, twelve after about 80; four ran out of turns while it had 4% left. No player has tried it yet.
- **The migration** is written by `scripts/worldsend/gen.mjs` (its head has the steps) from `engine.sql`, `galleon.sql`, `leviathan.sql`, `body.sql`, `fauna.mjs` and `items.mjs`; `npm run l10n` appends the Ukrainian. Edit these, not the file.
- `tests/db/worldsend.test.mjs` covers this section and the next two.

## The galleon of a guild (v0.38.8)

- **A galleon is a ship with `ships.guild_id`**, one for each guild. `owner_id` is whoever has the helm, so every rule that asks for the captain works as before. It must never be null: `galleon_on_leave` and `galleon_on_death` hand the helm on (`galleon_heir()`: the leader, then officers) when the captain leaves the guild or is deleted. When a guild is dissolved the ship stays with its captain as an ordinary ship.
- `ship_friend(ship, hero)` decides who may board, bring materials and use the hold; for a galleon that is the guild and nobody else, whatever `open_to` says.
- `galleon_pay()` takes the gold for the keel from the treasury (officer or leader), `ship_helm()` changes the captain, `ship_store()` moves the hold into `guild_resources`. A galleon does not count towards the three ships of a captain.

## The Leviathan (v0.38.8)

- **When:** `leviathan_no(t)` is the number of the block of six hours while it is up (the first two hours), else null. The row in `leviathans` is made when somebody looks (`leviathan_get()`) or by the minute job, which also tells the world chat (`leviathan_tick()`).
- **One body:** every ship has its own row in `sea_battles` with `foe = 'leviathan'` and `st.lev`. `leviathan_step()` stands between `sea_step()` and `sea_play()`: it puts the health of `leviathans.hp` in before the turn and takes the damage out of it after the turn, under a lock. `leviathan_ships.hurt` is what each ship has done.
- **The share** is `hurt` against `maw_full` (a tenth of its health is a full share). Ships that are still fighting get it at the end of their battle; for all others `leviathan_owed()` pays as soon as somebody aboard, or the captain, looks at the game (`ship_settle_hero()`).
- **`maw`** is its own plan in `sea_play()`, with a mirror in `answer()`: within one step it hits hard, then everybody is one step closer. Without orders the mates always turn round.
- **Numbers:** 3,500 health, might 2.6. In a simulation with the best orders each turn a good frigate did about 800 before it had to leave, a good galleon 1,100 to 1,700, one lucky ship 2,800. No player has tried it yet.

## Tiers of gear and materials (v0.36.8)

There are 18 tiers. `tier` is always the rank by level: a new one every five levels up to 70, then item levels 75, 80 and 90, which a hero of level 70 wears with skill 90, 95 and 100.

- **The number at the end of an id is not the tier.** Tiers 8, 9 and 10 of the old ten are ranks 9, 11 and 13 now, but their ids stayed (`ingot_8` is Duskiron, tier 9). The new ones end in 11 to 18. Never cut a tier out of an id: read `resources.tier` or `level_tier(min_level)`. To build an id use `mat_no(tier)` (client: `matNo()`, `matId()`).
- **Formulas use `tier_pow(tier)`** (client: `tierPow()`), the old scale of ten with halves in between. Times, yields and bonuses were tuned with it.
- Other helpers, each with a mirror in `src/lib/types.ts` or `src/lib/profbonus.ts`: `tier_level()`, `tier_name()`, `prof_need()` (skill), `wear_level()` (never above 70), `food_tier()`, `material_worth()`, `tier_bulk()`. `tests/db/eighteen_tiers.test.mjs` compares both sides.
- Item levels above 70 are sold nowhere. Those of level 75 lie on Whalefall, those of 80 on the Sunless Coast, those of 90 in Worldsend. `deep_hoard()` leaves those of level 70 on every floor of dungeons of level 65 and more.
- The names of the eight new tiers and their gear stand in `scripts/tiers18/words.mjs`; `node scripts/tiers18/gen.mjs` prints the second half of the migration.

## The first hours (v0.34.2)

- `src/lib/nextstep.svelte.ts` works out the one thing a young hero should do next: rest, spend points, wear found gear
  (`getReady`), then the story quest at hand (`storyStep`). `NextStep.svelte` shows it on the map, on the other pages and
  after a fight. A new story quest needs a branch there only when a player must do something other than walk and fight.
- The hunting ground outside each capital (levels 6 to 10) is written by `node scripts/homehunt.mjs` into migration 0250:
  places, monsters, loot, the steward's quests and their Ukrainian. Change the script, not the SQL. Once 0250 is on the
  hosted databases, a change needs a new migration.

## Houses and own workshops

- Tables: `home_sizes`, `home_shop_grades` and `home_shop_mats` hold every number (prices, materials, chest, bed, building time, bonuses); `homes`, `home_items`, `home_goods` and `home_shops` hold what players own. Tuning is an `update` of the first three, no code.
- `homes_state()` is the one read; `home_*` and `shop_*` are the acts. All of them only touch the caller's own things, so they are in `play_rules`.
- An item in a chest is not in `inventory`. The whole row lies in `home_items.item` (jsonb) under its old id and comes back with it. **A migration that rewrites rows of `inventory` has to rewrite `home_items.item` too.**
- Material ids also live in `home_goods`, `home_shops.brought`, `home_sizes.mats` and `home_shop_mats.mats`.
- `homes.size` is raised when the builders start; until `ready_at` the house still counts as one size smaller. Ask `home_size(h)`, not the column. The same goes for `home_shops.grade` and `shop_grade(s)`; grade 0 is a building site, and `brought` holds what waits there for the next grade.
- Rooms (v0.37.0, 0279): `home_sizes.rooms` says how many fit, `home_room_kinds` and `home_room_levels` hold the kinds and what every level costs and does (`fx`), `home_rooms` what a house has. Ask `home_room(home, kind)` for the `fx` in force: while the builders are at work it is still the level below, and null without the room. `home_builders(h)` is true while they work on the house or on any room.
- The chest's real size is `home_space(h)` (house plus Cellar), never `home_sizes` alone. `home_kitchen(hero, 'q' | 'burn' | 'speed')` is what the Kitchen adds while its owner stands on Home Street in that city, 0 anywhere else.
- Open doors (v0.37.3, 0281): who may enter a house is `homes.door`, who may work in a workshop `home_shops.open_to`; ask `lets_in(owner, door, hero)` for both (blocks, friends, guild). `home_renown(h)` is the ✦ of a house.
- Whose bench a hero stands at is `shop_here(hero, station)`: owner, city, grade and the part of the city's fee that is paid. `characters.shop_host` is the host, and a trigger clears it when the hero walks away. A job keeps the terms of its start: `craft()` writes them into `craft_job.shop`, `craft_finish()` lays them down as `tv.shop_job` while `craft_now()` runs. Any new fee at a workshop must be multiplied by `shop_pct(hero, station)` and then given to `shop_earn(hero, station, gold)`; the client counts with `ownAt(station).pct`. Guests pay into `home_shops.till`, never into the owner's purse, so two heroes who work for each other cannot lock each other's rows.
- Guild cities get Home Street as a city work (`city_facilities.homes`); Craftsmen's Row comes with it by a trigger on `city_spots`. When these spots are deleted (the city falls, or Home Street is torn down), `homes_spot_gone()` moves every house and workshop to the nearest city of the world. Guest books are moderated like the chats, channel `book`.
- `home_plants` lists what a Garden can grow. The herbs of tiers 16 to 18 are left out on purpose: they take a party to find. A new plant needs a row there.
- A sleep writes `characters.rested_work` (Study) and `rested_fight` (trophies) next to `rested_pct`. XP from fights goes through `rested_fight_x()`, XP from work through `rested_work_x()`.
- `own_shop_grade(hero, station)` says whether the hero stands in a workshop of their own, and how good it is (0 = no). `craft_untaxed()` then takes the fee away, checks the grade's level limit and adds its quality; `craft()` adds its speed.
- Rested: `characters.rested_since / rested_until / rested_pct`, read through `rested_x(hero, moment)`. New sources of XP should multiply by it. Time away is cut into pieces at its edges by `meal_edge()`.

## The bank

- `bank_vaults`, `bank_terms` and `bank_credits` hold the numbers, `combat_tune` (`bank_*`) the rest; `bank_accounts`, `bank_deposits`, `bank_items` and `bank_goods` hold what heroes own. None of it is a column of `characters`, because every player can read that table. `bank_state()` is the one read, `bank_*` the acts; they only touch the caller's own things, so they are in `play_rules`.
- A loan must always cost more than a deposit pays, for the same days and for one day of either; `bank.test.mjs` checks it. Interest on deposits is new gold in the world: that is why they have a limit per level.
- What a loan takes to pay back is `bank_owed(account)`, never the columns. `bank_book(hero, gold)` books a payment, closes the loan and raises the credit; the gold has to be taken before.
- The day a loan is due, `bank_tick()` (every minute, a part of `minute_run()`) calls `bank_settle()`: it takes the account, writes the rest plus one fee into `bank_accounts.late`, and lowers the credit. From then on the trigger `bank_keep` on `characters` keeps half of every rise of `characters.gold`, wherever it comes from. A function that gives gold needs nothing for that, but it must not count on the whole sum staying in the purse.
- Locks: the hero's row in `characters` first, then `bank_accounts`.
- `bank_items.item` is a whole row of `inventory`, as in `home_items.item`, and `bank_goods` holds material ids: **a migration that rewrites items or renames materials has to cover them too.** The chest of a house and the vault are the same component, `Stash.svelte`.

## Translations

English is the source text. At build time `scripts/i18n-preprocess.js` wraps the text in every component
(and labels, toasts and confirms in scripts and `src/lib/*.ts`) in `__t()`, which looks it up in the chosen
language's dictionary (keyed by the English text, `{0}` `{1}` for values). Untranslated text falls back to English.

Since v0.19.2 languages and translations live in the database (`languages`, `translations`, migration 0131) and
admins edit them in the admin panel's **Localization** tab. The build writes `/i18n-catalog.json` (every interface
text and text code, from `scripts/i18n-catalog.mjs`); the tab adds the names and descriptions from the data tables
(`admin_tr_content()`) and shows what is missing or outdated per category. Players get a language's dictionary
as files of the website (the shelf: the build writes the words and the world's tables beside the game, `scripts/lib/shelf.mjs`), and what is newer than their copy from `tr_news()`; the browser keeps it. Names in
server answers are translated as they arrive (`translateData` in `src/lib/i18n/index.svelte.ts`).

- Interface text needs nothing extra: new text shows up in the Localization tab as Missing after the next deploy.
- In the markup of a component every word that is shown is asked for, also a lone lower-case one (`{out ? 'sold' : …}`), and so are the
  attributes title, label, placeholder, alt, aria-label, and sub, text, yes and no of the shared parts.
- In a script a single word may be a label or an id, and the build cannot tell: a table of labels goes into `trObj({ … })`, a lone word
  into `__t('never')`. An id is shown through its table (`SLOT_LABEL[x.slot]`, `QUALITY_LABEL`, `PROF_LABEL`, `elWord()`), a name of the
  server through `trData(name)`. `tests/unit/one-word-labels.test.ts` finds single words and ids that are shown as they are.
- A component with `<!-- i18n:skip -->` on its first line is left alone; elements with `data-noi18n` too.
- **The words come in pieces** (v0.42.0). `/shelf.json` holds the texts of the start page itself and names three files for each language: `ui` (all other texts of the client), `names` (names and descriptions out of
  the game's tables, server sentences) and `books` (guide, What's new, admin panel). `pieceOf` in `scripts/lib/wordcut.mjs` sorts a text by who uses it, so a new text needs nothing. The game mounts when `ui` is
  here (`wordsFor('ui')` in `src/main.ts`), so labels built when a module loads (`trObj` tables, constant lists) are already translated; answers of the server wait for `names`. The whole dictionary stays on
  the shelf for pages of an older release, and a page that finds no pieces takes it. `books` is asked for six seconds after `names`, so the line belongs to the first screen.
- A browser that asks for a language in `OFFERED` (`lib/i18n/words.ts`, today Ukrainian) gets it at the first visit. A language is offered when it is translated as a whole.
- Literals in scripts are wrapped when they read like text (a sentence, or words next to a space such as
  `{0} armor`); strings compared in code (`===`, `case`, `includes`...) and ids are not. Never compare a shown text
  in code: compare the id or state behind it (`scripts/i18n-leftovers.mjs` lists prose left unwrapped).
- A few small words in a script that are all names of styles as well ("at sea") look like a list of classes and need `__t('at sea')`; the same
  test knows every phrase the build took for one.
- Counts: `${n} turn${n === 1 ? '' : 's'}` and `n === 1 ? 'land' : 'lands'` become `__t.w(n, 'turn', 'turns')`, translated
  under the key `turn|turns` with the language's own plural forms (as `plural()`); prefer writing them that way.
- Many languages bend a name inside a sentence, and the dictionary has only its basic form. So give the translator the whole sentence with the name in it
  (`Swear to {0}`, not `Swear to` and then the name): the Ukrainian row then puts it behind a colon or in brackets («Присягнути: {0}»).
  One English word with two meanings is two texts ("Keep as a friend", not "Keep", which is also the tower of a castle).
- The make of a piece and its temper stand behind its name when the language has the rows "Fine make", "Superior make" and so on (`trServer()`): «Залізний меч +1 · добротна якість».
- New Ukrainian texts come with a migration of the release: `scripts/l10n<number>/uk.mjs` holds the pairs, `npm run l10n -- <number>` checks every key and writes them to the end of the migration (`scripts/l10n.mjs`). What an admin typed stays; what an admin loaded from a file, twenty texts and more in a second, is corrected like the texts of a migration.
- **Ukrainian speaks to the player with "ти", and one thing has one name** (migration 0328 put the old texts right; `tests/unit/ukrainian-names.test.ts` finds an old name in new ones):

  | English | Ukrainian |
  |---|---|
  | Resource Bag, bag, backpack, pouch, quiver | Сумка ресурсів, сумка, наплічник, торбинка, сагайдак |
  | storehouse, vault, treasury | склад, сховище, скарбниця |
  | HP, stats, attribute | ОЗ, характеристики, атрибут |
  | Skill tree, a skill of a hero, a skill of a trade | Дерево умінь, уміння, навичка |
  | subclass, specialization | підклас, спеціалізація |
  | frost, shadow, arcane damage | шкода холодом, темрявою, таємною магією |
  | map, sea chart, playing card | мапа, морська карта, карта |
  | Guide, party, banner, camp fire | Посібник, загін, стяг, табірне вогнище |
  | bounty, Bounty board, a price on a hero's head | винагорода, Дошка винагород, нагорода за голову |
  | steward, governor, surveyor | управитель, намісник, землемірка |
  | feat, its seals, title, saved set | звитяга, її ступені, титул, набір |

  English endings have no place in a Ukrainian sentence: put a number or a name behind a colon («Солдатів: {0}», «Не для твого класу: {0}»), so that no word has to bend.
- `<!-- i18n:rich -->` on a component's first line (the guide) keeps `<strong>`/`<em>`/`<br>` inside one sentence
  key (`__tH`); translators keep the same tags.
- Every string field of a server answer is looked up (content names first). Lowercase one-word values are ids and are
  left alone, as are player-chosen names (heroes, guilds, chat).
- Plain English the server still builds (PvP and party lines, siege and guild news, journal, busy notices) is listed
  in `src/lib/serverphrases.json` by `node scripts/serverphrases.mjs` (run on a `KEEP_DB=1 npm run test:db`
  database; a DB test fails when it is out of date). The client matches incoming text against the translated
  templates. Prefer `log_ev` / `err_ev` codes for new lines anyway.
- The guide has a hand-written Russian copy, `src/components/GuideRu.svelte` (Russian only); other languages translate
  the English guide sentence by sentence.
- A new data table with player-facing names must be added to `admin_tr_content()` to be translatable.

## Orders of the town (v0.37.1)

- Orders belong to one hero (`town_orders`, two or three per city workshop). `town_orders_state()` makes the missing ones when the hero stands in a workshop (`city_spots.kind = 'craft'`), so nothing runs on a timer. Changes to a hero's skill do not change an order that exists.
- `town_order_goods(station, special)` says what can be asked for: no arrows, tomes or raw materials, and nothing above tier 15 (its materials come from the deepest guardians only). New finished materials must be added to its list of kinds.
- Pay = 1.25 x `town_order_worth()` (what the Junk Dealer pays) + 24 / 36 / 54 x `fight_income()` of the tier's level (v0.39.2; before it 1 x and 8 / 12 / 18). The day's limit (6 to 10 orders) keeps it in bounds. Ranks: `town_rank()` in SQL and `RANKS` in `src/lib/townorders.svelte.ts` must agree.
- **Own work (0352).** A craft is learned by one's own work, each piece once. `res_add()` is for goods that change hands or come back; material that comes into the world by the hero's hand goes through `res_gain()` (`res_fresh()` when it lands in a chest): it counts as own work (`character_proficiencies.own_work`, in the worth of `order_worth()`), and herbs teach a little Alchemy. What is made calls `own_work(hero, craft, worth)`. An order of the guild teaches as far as there is own work (`own_work_taught()`) and pays for all of it. A new way to gather or make something uses these.
- `town_order_pick()` chooses the pieces. A new way to make a piece dear to its owner (like runes or enchantments) must be left out there too.

## Wanted goods (migration 0343)

- **An order** is a row of `want_orders`: a hero (`buyer_id`) or the quartermaster of a side (`crown`) asks for `qty` of one material at `unit_price`. `want_post()` takes the gold for all of
  it out of the purse at once, and a fee of 2% (`side_auction_fee()`, the same for every reach); `want_sell()` pays the seller out of `kept`, less the 5% of the auction house. The check
  `want_orders_kept` holds `kept` to exactly the price of what is still missing and the tax for it: whoever writes a new way to change an order cannot lose a coin without an error.
- **The city's tax** (`auction_tax`, `city_rate(settlement, hero, kind)`: nothing where no guild owns the city, nothing from its members) lies with the order too: `tax` is all of it, `tax_left` what is
  still there, inside `kept`. With every sale the guild gets the part of those goods, all parts together are the whole tax, and what is left at the end goes back to the buyer.
- **Locks:** the order first, then its heroes with `heroes_lock()`. `want_tick()` (a part of the minute) closes what has run out and leaves out what somebody holds, order or buyer, until the next minute. `hero_leaves()` locks the
  orders of the hero who goes before the hero; the row goes with the hero, and so does the gold in it.
- **The goods** travel as a parcel (`mail`) from the post of the seller to the city of the order, sent by "Auction house" without a `from_id`: it cannot be sent back to somebody who has been paid,
  and waits until it is collected (like every parcel whose sender is gone).
  Sales of the same quarter of an hour go into one parcel. `mail_post_gone()` moves the city of open orders along with the parcels, to the nearest city; every settlement that goes calls it
  (`settlement_post_on_delete()`). A hero who sails from Hearthmoor Isle takes orders and parcels along to the capital (`choose_side()`), because no ship goes back.
- **A full purse** (2,000,000,000): a sale and "Take back" are refused; an order that runs out keeps its gold (`status` expired, `kept` > 0) and its place until the hero takes it.
- Orders are posted in an auction house and filled there or at the board of a village (`want_place()`). Who may not see a lot does not see an order either: `auction_can_see()`.
- **The quartermasters** (`want_crown_day()`) ask for `want_crown_n` raw materials a day, one of tiers 1 to 5, 6 to 10 and 11 to 15: the ones the auction houses were offered least of in seven
  days. They pay `want_crown_pay` times the Junk Dealer's price, but no more than the cheapest trade post asks for as much of it at that moment, so nobody carries goods from one counter to the next.
  It is new gold, the goods are used up, and only their own kingdom sees them. `want_crown_n` 0 in `combat_tune` ends it.
- `want_list()` is the only reading question; it is asked when the page opens and after a deal. Material searches (`want_list`, `auction_browse_resources`) take several names with `|`
  between them (`name_marks()`, 400 at most): the client adds the English names that fit in the player's language (`src/lib/matsearch.ts`). Gear has too many names for that: `auction_browse()` gets
  the language among its filters (`lang`) and looks the names up itself.
- In the auction house every lot is a `TradeRow`; your own lots, stacks and orders stand under "My own" (`MyTrades.svelte`) and are left out of the lists of the others.

## The Day's Embers and the King's Night (migration 0327)

- **A deed** is one line, `perform public.ember_do(hero, 'gather');`, after the thing is done: it never refuses, and a deed that counts already costs one look by key. The ten kinds are
  bits in `ember_bit()`; `src/lib/deeds.ts` names them and `embers.svelte.ts` knows the way to each (`tests/db/embers.test.mjs` compares). `quest_do()` hears of most deeds; whoever
  writes a new way to do one of the ten calls `ember_do()` there.
- One row per hero (`hero_embers`), for this day and this week. Day and week are those of the court: `court_day()`, `court_key('weekly')`. `embers` in `get_my_state()` carries all that the
  panel, the sign on the "Next step" card and the dot need; `embers.ts` reads it for the moment somebody looks, so an answer from before midnight shows the new day.
- What an ember, the hearth chest and the night's chest are worth is counted in fights of the hero's level: `fights_worth(level, fights)`, with the numbers in `combat_tune` (`ember_*`, `king_*`).
- **The night** is `king_night(t)`: weekday, hour (20.5 is half past eight) and minutes from `combat_tune`, in Kyiv's time; `king_mins` 0 = no nights. A night that has begun keeps its hours
  (`king_nights`). `king_night_tick()` in `tick_parts()` rings the bells, begins, tires the king, closes and pays; the first strike begins the night, too, when it comes before the minute.
- **His health in the night** is `king_strikes` strikes of everybody who struck him in the last ten minutes. `king_strike_each()` says what one strike of a hero does: all strikes of this
  night count, those of the three days before weigh like five more. On other days it is `boss_health()`, which leaves the strikes of a night out (`boss_damage.night`).
- The device knows the hour from `king` in `get_city_state()` and the clock of the game (`serverNow()`, once a minute): there is no timer. Nobody asks for the king when the night begins.
- **Who hears of the king:** only the topic `tv:boss`, joined by `watchKing()` while the Boss page is open; `boss_tell()` sends at most one message in two seconds, and one at once when he
  falls. `boss_now()` is the whole page in one question, and `attack_boss()` answers with it.
- On the Quests tab the embers are one line (`Embers.svelte`); ▾ opens the panel, and the device remembers how it was left.
- To see a night on a local copy: `update combat_tune set val = <hour now> where key = 'king_from'` (and `king_dow`), then `call minute_run()`. In tests `king_mins` is 0 unless a test sets it.

## The surveyor's story and the Hall of Names (migration 0338)

- **A kingdom of players has the steward's fifteen as well** (0357): `first_crown_1` to `_15`, one set for all of them, with the places, goals and pay of Ashcross. `accept_quest_core()`,
  `get_city_state_core()`, `quest_afar()` and `stewardSide()` in `nextstep.svelte.ts` read `crown_<n>` as `crown`. Whoever has finished a steward's fifteen elsewhere is not offered them.
  A change to Ashcross's first fifteen (a goal, a reward) belongs to these rows too: `tests/db/kingdom_story.test.mjs` compares them.
- **"The Unfinished"** goes on where the steward stops: `first_<side>_16` to `_30`, levels 31 to 70, giver `surveyor` (Perpetua Thwaite). The name does most of the work: the offer in
  `get_city_state_core()`, the card "Next step", the scene when a quest is taken and the Chronicle look for `first_<side>_`. By whose name a hero has them says `story_side(hero, side)`: their own side's, and in
  a kingdom of players, which has no quests of that kind, those they carry already (Ashcross for somebody who has not begun). No. 16 follows the fifteenth of any steward. No. 16 to 19 lie at home and differ by side, the others are the
  same for everybody. Their list stands in the migration as two small tables; the pay is the steward's (20 or 33 fights and a tenth or 13% of the level), with the fare of the next ship on top.
- Her tables have the kind `survey` in `city_spots`, because pages of older versions stop at a place with quests whose giver they do not know. `loadTown()` turns it into `quests`: nothing
  else in the client knows the kind. They stand where a steward or the envoys have a hall. Every quest of hers is handed in from where the hero stands (`quest_afar()`).
- The trigger `story_follow` takes her quests along, whatever way the banner changes: a choice, an admin, a crowning, a vassal's oath, the fall of a kingdom. What is under way at home begins again, the rest goes on.
- `quest_do(hero, 'king')` is one strike at the Briar King; it tells the embers as well, so `attack_boss()` calls nothing else.
- `story_ends` (hero, when) has a row for everybody who handed in no. 30. The end scene is `UNFINISHED` in `city.svelte.ts`.
- **Experience past the last level** goes into `characters.xp_over`. It is counted and nothing is paid for it. `hero_days` keeps `level` and `xp` (the experience in the level, and `xp_over`)
  of the start of a day: together they say where a hero stood, also after `xp_to_next()` has changed. The first visit of the day opens the line (`hero_visit()`), `hero_day_start()` fills it before the first
  fight of this week is worked out, or when nothing is left to catch up: what was won on Sunday night belongs to the old week, also when it is booked on Monday. A fight booked for somebody who has not come that week opens the line itself (`seen` false: not counted among those who came that day; `hero_visit()` sets it).
- **`ladder('week' | 'level' | 'duels' | 'guilds')`** is one question per tab, asked when the tab opens (`ladders.svelte.ts`). `ladder_fill()` works a list out when it is older than ten
  minutes and writes only the lines that changed; `ladder_rank()` says who stands where, `ladder_places` keeps all of them, not only the fifty that are shown, for the caller's own place.
  Names, classes and banners are read when somebody looks. Test heroes and banned ones are on no list.
- The week begins on Monday at 00:00 UTC, like the days of `hero_days`, and counts wins at the hero's own level: experience divided by what a win gives at the level it was won at
  (`ladder_week_wins()`). It runs from the first day in the week that has its numbers to now, for a week that is over to the first such day after it. A block of worked-out fights ends where the week does.
- `ladder_week_turn()` (a part of the minute, and before anybody sees the list) writes the three first of a finished week into `ladder_firsts` (week, place, hero, wins); a banned hero is left out when somebody looks, and every line says its place. Whoever gives
  something for it reads that table; this part gives nothing.

## What monsters leave, and cloth (v0.37.4)

- What a monster leaves follows from what it is (`monsters.kin`), not from the damage it deals. The table `kin_spoils` holds it: kind of material, base chance, the trade whose skill and tool raise the chance, and a factor on the amount. A row `magic` holds for every other monster that strikes with an element or with magic. A new `kin` needs a row there and a name in `src/lib/spoils.ts`.
- One function takes it all: `spoils_take(hero, monster, damage type, tier, kind, n)`. A won fight calls it with n = 1 (`battle_material_drop`), fights won while the hero was away with the whole number (`auto_ff_wins`). A new material from kills belongs into the table, not into either of them.
- `spoil_chance()` and `spoil_amount()` have mirrors in `src/lib/spoils.ts`; `tests/db/cloth.test.mjs` compares them.
- Rags (`rag_N`) and cloth (`cloth_N`) are materials of all 18 tiers. Three rags make one cloth (Tailoring, Arcane Workshop). Robes, packs and tents are made of cloth, paper hats and bedrolls of rags.
- Robes belong to the temper family `cloth` (`temper_family()`), and the 18 cloths give an armor line only, because no weapon and no shield is made of cloth.

## The six hearts (v0.37.6)

- A heart (`resources.kind = 'heart'`, table `hearts`) has no tier: its `tier` column says 1 because the column wants a number, and no screen may show it. Use `MatMark.svelte` instead of `Metal.svelte` wherever a list can hold materials of every kind, and `resTint()` for its color.
- `heart_of(zones)` says which heart a place has, from `regions.terrain` (a zone without a region is open sea and counts as coast). A new terrain needs a row in `hearts.lands` and in `src/lib/hearts.ts`; `tests/db/hearts.test.mjs` compares the two.
- Finds: `heart_gather()` (one find in 40, scaled by the time a find takes, so speed does not raise it per hour) and `heart_kill_chance()` for monsters. Both are called from the places that also serve time away, with the whole number of finds or kills. Weather doubles them, `heart_sky()`.
- A piece keeps `inventory.heart` and, in `heart_bonus`, what the heart added to `bonus`. Never write `heart` alone: call `heart_sync()` after it, as `temper_sync()` for tempers. It takes the old lines out and puts the new ones in, so it can be called again after the item level of a piece changed.
- Lines: `strike:<element>` on weapons (`heart_strike()` in fights with monsters, `heart_strike_p()` in the ring), `res_<element>` and `dmg_<element>` on armor and shields.
- `strike:<element>` is the share of every landed blow that is dealt again as damage of the element (v0.44.6; before, one blow in five struck for five times as much). It goes through the foe's resistance, with monsters it counts critical hits, and in the heart's own weather it is doubled. One blow in five (two in five in that weather) opens the combo state of the element on a foe with none.
- In the ring `heart_strike_p()` marks the striker with `hsh`, the share, while the part lands: `pvp_hit_v0170()` counts that share of the flat defense and `pvp_hit_v0185()` does not take it for a second blow against the other hero's class. It is not dodged on its own.
- `heart_luck()` puts hearts into gear of bosses and dungeon chests. A new source of boss gear should call it.

## Shapes (v0.38.0 weapons and shields, v0.38.1 armor, v0.38.3 jewelry, v0.38.5 the rest)

- A weapon or shield of the workshops is made after a pattern (its tier) in one of several shapes: an Iron Sword, an Iron Sabre, an Iron Falchion. `scripts/shapes/data.mjs` is the one place to change them: `node scripts/shapes/gen.mjs` writes `src/lib/shapesdata.ts`, and with the name of a new migration behind it also the tables `shapes` and `shape_words` into that file (between `-- >>> shapes` and `-- <<< shapes`). The older migrations have run and stay as they are.
- A shape becomes a template of its own the first time somebody makes it (`shape_template()`): id `<pattern>~<shape>`, `base_id` = the pattern, `shape` = the shape. Name and numbers come from `shape_numbers()`, on the client from `shaped()` in `src/lib/shapes.ts`; `tests/db/shapes.test.mjs` compares the lists. The rules for ids with a `~` are the same as for reforged pieces (see below). `recipes_price()` ends with `shapes_refresh()`, so the shapes follow when their patterns change.
- `k` is what is left of attack, spell power and armor, `speed` and `mods` are added. Every shape needs a plus and a minus. The lines in `mods` grow with the quality of the piece, attack speed does not. The themes in data.mjs keep them near each other: about 0 to 2% less plain damage for a line that only counts now and then.
- Lines with a condition (`lo:dmg`, `first:taken` ...) and lines of the fight (`crit_dmg`, `thorns` ...) of a shape lie on its template, not on the bag row. `when_map()`, `gear_fx()` and `char_stats_calc()` read them there; a test wears one shape for every line there is, so a new kind of line that nobody counts fails it.
- Armor has a family for every category and place (`heavy_chest`, `robe_hands` ...), 24 in all; `shape_family()` finds it from the pattern. Only the usual head pieces (`shop_<category>_head_*`) have shapes: blindfolds, plumed helms, circlets and paper hats are shapes of their own already. The numbers come from `ARMOR_THEMES`, scaled by how much of the armor a place carries (chest 1, legs 0.6, the others 0.5): the plus of a glove is half the plus of a robe.
- Jewelry has a family for every pattern (`craft_might_*`, `craft_ward_*` ...), 8 in all. It has no attack, so `k` (0.8 for all) also counts for its attributes, in `shape_numbers()` and in `shaped()`. `JEWEL_WEIGHT` says how strong the lines of a family are: a fifth of a Band of Swiftness is worth more than a fifth of a Band of Might. Idols are named after their wood (`carved`), the rest after the stone (`gem`).
- `craft_start(..., p_shape)` passes the shape on in `tv.shape`, the same way as the temper (`tv.temper`) and the heart; `craft_job.shape` keeps it until `craft_finish()`.
- Names are not stored for the translators one by one: "Copper {0}" and "Sabre" are two texts of the content, `lib/i18n` makes "Copper Sabre" from them.
- Drawings: `src/lib/shapeart.ts` (weapons, shields), `src/lib/armorart.ts` (armor) `src/lib/jewelart.ts` (jewelry, the plain ones too) and `src/lib/toolart.ts` (tools, bags, camp gear, arrows), one for each shape, made with the tools of `artkit.ts`. After changing one run `scripts/shapes/fit.mjs`, it brings the big ones back onto the canvas.
- A new shape: add it in data.mjs at the end of its family (the order says which skill it asks for), draw it, run gen and fit, add its Ukrainian name in data.mjs. The table is filled by a migration, so a later one has to insert it.
- **The name says what the body is made of (v0.39.2).** `bodyFamily()` in `src/lib/temper.ts` answers what that is, for the "Body" tiles, the colors of the drawing, the badge (`<Metal of={item}>`) and the names. The words stand in `WORDS` of data.mjs, the names of the plain patterns in `scripts/names/data.mjs` (`gen.mjs` there wrote them into 0300). Some families keep names of their own (a Raven Quill, a Village Clock Hand), but no name may speak of a material the piece is not made of: `tests/db/names.test.mjs` goes through all of them.

## Second stones and hearts in jewelry (v0.38.3)

- The temper of a ring, a necklace or an artifact is a cut gem: the family `cutgem` in `tempers` and in `src/lib/temper.ts`, trade gemcutting. Its natures stand in the column of armor (`a_key`). Everything that asks `temper_family()` therefore works for jewelry too: crafting, dismantling, reforging, special town orders, hearts from bosses.
- Units: half the tier step, rounded up (gems are dear). Strength: a ring 0.4, a necklace and an artifact 0.6 of what a chest would get. Hearts: a ring gives damage (1.4 x the armor value), a necklace resistance (0.8 x), an artifact both (0.7 x and 0.4 x). `heart_line()` and `heartLine()` in `src/lib/hearts.ts` must agree; tests compare them.
- `temper_item()` and `heart_item()` take the station `jewelry` for jewelry only, and the three gear stations for everything else. `temper_noun()` makes "Clear stone" or "Pure temper" for the journal.
- Drawings: `artColors()` gives body and wood. For jewelry the body is the stone (the wood of an idol) and "wood" is the metal of the setting, so both follow the tier.
- The numbers `lo` and `hi` in `tempers` belong to tier 1 and to Heartstone (13). The last tier lies a third above `hi`; texts for players should name the real last tier (`TemperTable.svelte`).

## Tools, bags, camp gear and arrows (v0.38.5)

- They have shapes like everything else (`TOOLS`, `BAGS`, `CAMP`, `ARROWS` in `scripts/shapes/data.mjs`); `tests/db/kits.test.mjs` makes each of them once in every tier. Families: `tool_<kind>`, `belt`, `pack`, `camp_<kind>`, `arrows`. Tools and camp gear are for level 1, so their tier stands in `tool_tier`: ask `tpl_tier()`, never the level. Two arrow patterns share a tier, so their names go by `arrow_no()`.
- Tools have no number to give up (`k` = 1), a shape trades one work line for another. `shape_work()` hands the lines to `tool_work()`: what a shape gives grows with the quality, what it takes does not. Work lines can therefore be below zero (`tool_stat()` stops at -50%); less yield means a find that is one smaller now and then.
- Belts and backpacks have two numbers: `k` for the uses in a fight or the bag slots, `k2` for what a belt carries of each remedy or for the space for resources.
- Camp gear: `k` is what is left of what the piece does, the `c_*` lines work at the whole camp. `camp_kit()` puts them beside the tiers, as `k_<kind>` and `c_*`, into the gear of a camp; `camp_num()` reads them. On the client only `CAMP_INFO` knows the kinds, so filter by it when you list the gear.
- Arrows: the line of a shape is a line with a condition. `arrow_lines()` adds it to `when_map()` for the arrow on the string, with a bow in the hands.
- Handles and linings are tempers: a tool takes a wood (`tempers.work`, parts of a rolled line of `work_base()`), a belt and a backpack a leather (0.35 of a chest). The General Workshop fits them (`temper_item()` with the station `general`). None of them takes a heart: ask `takes_heart()`, not `temper_family()`.
- Drawings: `src/lib/toolart.ts`. The plain ones are there too, by `tool_<kind>`, `belt`, `pack`, `camp_<kind>` and `arrows`.

## Ammunition and guns (v0.43.6, migration 0371)

- Ammunition is an item of the slot `arrows` with an `ammo_kind` (arrow, bolt, shot) and lies in `character_arrows`, the hero's ammunition slot. `weapon_types.ammo_kind` says what a weapon shoots: a bow arrows, a crossbow bolts, a pistol, a musket and a blunderbuss shot. `src/lib/ammo.ts` mirrors it for the client.
- The ammunition's attack is added once for every weapon that shoots, times that weapon's quality, and is no part of `raw_atk`. With none, the weapon hits for 60%.
- So a weapon that shoots is weaker on paper than one that strikes: its pattern's `atk` is the whole blow minus `plain_ammo_atk(min_level)`, the plain ammunition of its level. A new bow, crossbow or gun must be made the same way, and `shape_numbers()` and `shaped()` give a shape its share of the whole blow. `tests/db/ranged.test.mjs` checks the ladder in `plain_ammo_atk()` against `plainAmmoAtk()` in `src/lib/ammo.ts`.
- Bolts and shot mirror the 19 arrows one for one (same attack, element and level) and are crafted at the ranged station at half the arrows' skill. They have no shapes; arrows do. Since v0.44.2 the Fletcher sells all three at the arrow's price (`shop_stock`).
- v0.45.0 (0385): `weapon_types.pellets` (5 for the blunderbuss) makes a shot that many hits. `gear_info()` hands `pellets` to a fight while shot is loaded;
  the attack and the weapon skills go through `battle_shot()` / `pvp_shot()`, spells and everything else through `battle_hit()` / `pvp_hit()`. Each pellet rolls,
  turns critical and meets 'unbreakable' (in the ring the flat defense, by its share) alone; all else counts once a shot. A new source of a weapon blow calls `battle_shot()`.
- v0.45.1 (0386): ammunition changes hands from the ammunition slot, never through the bag. Trade window: by the piece, key `ammo:<item id>` among the trade goods. Auction house: `resource_listings.ammo_id`, by the hundred (`AMMO_LOT`; `qty` counts hundreds and the price is for 100, because 1 gold a piece would be too dear). Junk Dealer: `ammo_pay()`, half the bundle value (a sixth of the Fletcher's price), rounded down over the whole sale, so that neither buying ammunition nor crafting it to sell to him makes gold. Whoever receives keeps to `ammo_holds()`, and `ammo_take()` refuses during a fight, because a fight's hits are taken from the slot only when it ends. Taking apart (`ammo_dismantle()`, `ammo_yield()`, mirrored by `ammoBundleYield()`): by the bundle, raw logs or ore of its tier worth a quarter of the recipe (at least 1 a bundle). Never more than that: a crafter with every Thrift and Masterwork spends little more than a quarter of the recipe per bundle, so a higher return would let materials multiply.
- Guns are the families `pistol`, `musket` and `blunderbuss` in `scripts/shapes/data.mjs`, their plain drawings in `src/lib/gunart.ts`.
- What may be held together is `hands_clash()` on the server and `clash()` in `src/lib/gearslots.ts`.
- v0.44.1 (migration 0376): a quiver, bolt pouch or shot bag is gear of the slot `holder`; its `ammo_kind` says which kind it serves. Since v0.44.2 (0377) all of them share the one place `holder`, so a hero wears one. Without one of its kind a hero carries 500 of a kind (`ammo_holds()`, `NO_HOLDER` in `src/lib/ammo.ts`), with one `item_templates.holds`; `perk` is crit, armor pierce or stun by kind and counts only while that kind is shot. `ammo_room_check()` stops buying and crafting at the limit, the last bundle may go over, and ammunition already owned is never removed. Holders are crafted (ranged station, Leatherworking), valued from their materials, and cannot be improved by the Smith; up to level 70 the Fletcher sells them at the markup of the shop's crossbow of that level.

## Brews and extra herbs (v0.38.7)

- A remedy, potion, oil or flask has a family (`brew_family()`: salve, draught, vial, oil, flask) with four forms each, and takes one of 18 extra herbs. One source for both: `scripts/brews/data.mjs`; `node scripts/brews/gen.mjs` writes the tables `brew_forms` and `herbs`, `consumables.stem` and `src/lib/brewsdata.ts`. Every form gives something and takes something: keep it so.
- A made-up brew is a row of `consumables` of its own, written the first time somebody makes it (`brew_template()`): id `<brew>~<form>~<herb>` (either part may be missing), `base_id` = the brew. Its numbers stand in the columns that fights, duels and the pouch read anyway. Whatever picks brews by a rule must say `base_id is null`; client queries over the whole table leave out `%~%`. `brews_refresh()` counts them all again after a change of the numbers.
- `brew_numbers()` on the server and `brewed()` in `src/lib/brews.ts` do the same sum, and `brew_recipe()` and `brewRecipe()` too: change both. The form travels in the `shape` of a craft, the herb in its `temper`.
- A new brew needs a stem in `STEMS` ("Healing {0}"), a plain drawing and a colour in `src/lib/brewart.ts`. A new form needs a drawing there; then run `scripts/shapes/fit.mjs`, which centres it.
- In a fight `brew_idle()` says whether a boost could only do less than what is working already; `battle_use()` and `pvp_use_item()` then refuse before the thing is spent.
- Food: `cook_core()` and `cook_preview()` take the herb, `herb_dish()` says what it adds (`dishes.herb`, `herb_v`, `herb_x`). A dish with a herb is a row of `dishes` with a `base_id` and a stack of its own in the larder, but the discovery and the cookbook belong to the pot without it.
- Shops, town orders and the shelf of the Junk Dealer know only plain brews.

## Starting the game while a release spreads (v0.39.1)

- For some seconds a release is not on every Cloudflare server yet. A missing `/assets/...` file is answered with the start page, status 200, and `public/_headers` tells the browser to keep it for a year. The browser then holds a page under the name of a script and the game stays black. The script in `index.html` repairs that (`tvMend`): it walks through the files the page starts with (the start page's in its head, the game's in `tvFiles`), asks for wrong ones again with `cache: 'reload'` and reloads the page (three times at most, count in `sessionStorage['tv-mend']`). `pwa/sw.js` does the same for its own files (`real()`), and `NewVersion.svelte` waits a minute before it offers the reload.
- After `git push origin main:release` do not open the players' site before a minute has passed.

## When the server or a file does not answer (v0.39.8)
- **Logins**: `kept()` (`lib/supabase.ts`) is the account stored on the device, also while it cannot be renewed. Over a kept login the start page never shows;
  the game says "The road is blocked" and tries again by itself (`initAuth` in `lib/game.svelte.ts`). Log-out and a change of account reload the page.
- **Reading a screen's data**: `loadInto('rpc_name', apply)` from `lib/loading.svelte.ts`. It keeps what the screen shows when the call fails, and `<LoadLine />` says so
  with a Try again. `noFunction(error)` (`lib/textcodes.ts`) is the only test for "this server does not know the function yet".
- **Windows and screens in files of their own**: see the next section. `LazyHost.svelte` shows the loading, a retry, and "a new version is out" when the
  file belongs to an older release, and it is the `<Safe>` of the screen: give a window its `onclose`.
- **The device's storage**: only through `lib/store.ts`; with storage blocked it lasts as long as the page.
- **Server times**: compare them with `serverNow()`, never with `Date.now()` (`tests/unit/linetrouble.test.ts` looks for it).
- **Error reports**: `report(kind, error, place)` (`lib/report.ts`) sends a crash to `report_error` (migration 0306): cut short, without e-mail addresses, tokens
  or typed text, once per trouble and five per page. Admin panel, Errors. 30 days are kept (`error_sweep`, called hourly by `trade_tick`).
- **Pages that are too old**: `insert into net_tune` / `update net_tune` key `min_client` with major*1000000 + minor*1000 + patch (0.39.8 = 39008); older pages
  ask to be reloaded. 0 is off. Pages before v0.39.8 do not know it.

## Tables that the client reads (v0.39.1)

- A new table on the hosted projects is closed to players until a migration says `grant select on public.x to authenticated;` (visitors read no table: "Who may read, call and hear what"). A policy alone is not enough, and it begins with `(select public.asked_plain()) and`. `scripts/test-db.mjs` takes the image's own default grants away, so `tests/db/client_tables.test.mjs` notices a forgotten grant (every table named in `.from()`, `content()`, `allRows()`, `all()`).

## No dead ends (v0.40.0, migration 0308)

- `isle_quests_settle(hero)` runs when a hero sails: it pays ready quests of the isle through `quest_pay()` and strikes out the others. A quest for the mainland must therefore have a giver there. `no_dead_ends.test.mjs` fails for a quest that is given on the isle and done beyond the sea.
- Trials of a class: on the isle only Mossy Hollow counts, with a side every monster of `trial_level()` or higher. Three functions count wins (`battle_quest_progress`, `kill_credit`, `auto_ff_wins`): a new way to win has to ask there too.
- The Briar King of ordinary days (0345): `boss_health()` is made of real strikes. What one strike of a hero does is the average of theirs of three days, never less than `boss_strike(level)`; `boss_strikes(level)`
  of them (40, `boss_strikes` in `combat_tune`; more below level 7, where his flat gold is worth most) make a fall for a hero alone, and as many of each when there are ten. Weak strikes count in the average, so
  mixing them in makes no fall cheaper; `tests/db/everyday_king.test.mjs` holds that, and that an hour of strikes pays less than an hour of fights. `boss_pay()` and `boss_drop()` say what he leaves.
- `while_away()` gives what happened since the last visit (`hero_visits`), from tables that exist anyway. The client shows it once, in the same window as the report of Auto-Battle (`AutoReport.svelte`): do not add a second window at the start.
- The journal keeps 50 fights and finds and 50 of everything else. A new kind of log line falls under "News" unless the function that trims it says otherwise.
- `help_send()` tells party, guild and friends (`help_circle()`), `help_far()` lists their calls with the way there. Joining needs what it always needed: to stand in the same place.
- `hero_days` (who played on which day) and `world_days` (one line a day: heroes, gold, sales) are written by the part `days` of `minute_run()`. `admin_stats()` reads them for Admin > Numbers. No outside service counts players.
- The picture for shared links is `public/og.jpg`, made by `scripts/og-image.py`. The address of the game stands in full in `index.html`, because link previews do not follow relative ones.
- The Discord invite is one constant in `src/lib/contact.ts`.

## Your account and data (v0.40.2, migration 0309)

Settings, Account: a fold with the file of one's data, another e-mail address and deleting the account (`AccountData.svelte`,
`src/lib/account.ts`). The same fold stands where there are no Settings: before a hero is made and on the ban screen.

**Deleting.** `delete_my_account(name)` takes no id: it can only mean the caller. The hero's name is typed as the confirmation.
`hero_leaves` settles what others have a share in, then the hero's row goes (its tables follow by foreign key), then the row in
`auth.users` (logins, sessions and identities follow). It refuses with a code while others wait: a fight (`e_leave_fight`; a fight
alone that runs by itself is no reason), a battle at sea (`e_leave_sea`), a trade both are in (`e_leave_trade`), the assault of a siege when
the hero is the last of the guild (`e_leave_siege`), and for admins (`e_leave_admin`).

| What | What happens |
| --- | --- |
| Hero, bags, skills, quests, journal, bank, homes, camps, own ships, own lots, court, deeds, days, places on the ladders | go with the hero (cascade). A loan is written off |
| Guild | led by the next in rank, then the longest in it; without anybody it ends like when its last member leaves. The galleon is handed on |
| Party | goes on under another leader; `party_tidy` ends one of a single hero |
| People aboard a ship of the hero | are brought to the nearest harbour, free |
| Parcels to the hero nobody collected | go back to the sender |
| Letters by the hero, chat lines | stay with the others as long as any line does, by "a hero who left" |
| Highest bid at the Junk Dealer | the lot is free again |
| Finished duels | go for both sides |
| Maker's name on pieces of others | `farewell_run` (every minute, twenty heroes at a time) writes "a hero who left" |
| First to find a dish, combo, rune word or secret, lamps, the admins' log | the entry stays without the name |
| Reports by the hero | stay without the writer; those about the hero go |
| Gifts of the Free Forge | the ledger keeps the gift (an edition still counts), the name goes |
| A running ban | `banned_mails`: a keyed hash of the address and the end. The next hero of that address takes the ban over |

`tests/db/your_account.test.mjs` fails when a new column names a hero and nobody has decided what happens: a foreign key to
`characters` needs `on delete cascade` or `set null`, an id without one a line in `LOOSE`, and a table of the hero belongs into
`export_tables()` or `NOT_EXPORTED`. Text columns with a name in them are not found by the test: think of `hero_leaves`.

**The file.** `export_my_data()`: three times in 24 hours. Ids of others are left out; names stand only where the player sees them anyway.

**Another e-mail address.** `supabase.auth.updateUser`. A saved account always gets letters, also where new players need none.
With "Secure email change" on, both the old and the new address have to be confirmed. Where no letter can be sent nothing changes,
and the player is told so.

**Privacy and terms.** `public/privacy.html`, `public/terms.html` and `-uk`: no scripts, not part of the game's pages in the service worker.
They name how long things are kept. Whoever changes `retention_sweep`, the length of a chat or the journal, `login_email` or
`report_error`, or stores something new about players, changes these pages too, with their date.

## Guilds, sieges and guild lands (v0.40.6, migration 0313)

- **Ranks.** Whatever changes a rank, removes a member or lets one go calls `guild_rolls(guild)` first: it locks the rolls and then the guild, so that two changes at once cannot leave a guild without a leader. Order of locks: hero, rolls, guild.
- **Orders.** `guild_orders_on_leave()` locks the hero, then the orders, and only then adds up what goes back.
- **Land economy.** `economy_tick(land)` may run as often as you like: what is less than a coin or a unit waits in `land_economy.tax_rest` and in the part of the hour that `stash_at` has not used yet. One long tick and many short ones pay the same (within 1%). Do not round a running amount.
- **Lists only read.** `settlement_state()` and `siege_state()` are asked for by everybody. They bring only the land of the hero up to date (`economy_tick_here()`, `siege_tick_here()`); all others move with the parts `lands`, `garrisons` and `sieges` of `minute_run()`. An action works out its own land first (`siege_settle(id)`, `economy_tick(land)`).
- **A building's numbers are worked out once** (`lighter_lands.test.mjs`). `stl_numbers()` goes over a building's improvements in one pass, and `economy_tick()` keeps what it got and shares out the people from the housing it added up, so it never asks `settlement_pop_mult()` (which adds up the whole land) for each building. `settlement_state()` sends the prices of a building (`upgrade_cost`, `improve_costs`, `governor`) to the guild that owns it only: a screen that wants another field of it sends it on purpose, it is not there by habit.
- **Sieges** are saved one by one: `siege_due()` lists the ones whose clock has run out, `siege_settle(id)` moves one on, and the minute commits after each. **Lands** the same way (0345): `lands_due()` lists at most 80, the oldest first, `land_turn(land)` works one out and gives way after half a second when somebody is busy with it, and the minute commits after each. Whoever acts on a land waits for that land at most. `lands_tick()` does them in one go, for `minute_tick()`.
- **News.** A change of the walls alone goes out as `wall` (`{id, hp, sfx}`) on `tv:sieges` and the client writes it into the siege it has. `news` means: load the list again. Takings and stores of a building are no news.
- **Before the gold is paid**: `siege_quote(land)` says how thick the walls are, how hard this hero strikes, how often, and how many strikes there is time for. It must follow `siege_strike()`; `siege_walls()` is used by both the quote and the declaration.
- **Invites** are a part of `my_guild()` for a hero without a guild. The nudge and the stamp are called `guild` (see The heartbeat); `HelpCards.svelte` shows the card, and one for a land just taken.
- `game.mapLand = <land>` opens the map on a land with its panel; `buildIn(land)` also opens the list of buildings.
- **Asking and joining work from everywhere** (migration 0339), founding needs a Guild hall. `guild_join_now()` holds the row of the guild, so a guild never has more than `guild_max_members()` and nobody joins one that is just ending.
- **Somebody was here last on a day, never at an hour**: `seen` in `guild_list()` and `seen_at` of the members in `my_guild()` are dates, worked out from `hero_visits` and `characters.seen_at`. `src/lib/lastseen.ts` turns them into words. The list names the guilds of the last seven days first.
- **A request ends by itself**: `guild_requests_fade()` is a part of the hourly `retention_sweep()`. It takes requests older than `guild_ask_days()` and those a guild may no longer accept, and writes one line into the hero's journal for each.
- **The Guild page** is put together in `Guild.svelte`: what waits for an answer first (`OneLine`), then `GuildMembers`, lands and settings; `GuildTreasury` is a page of its own and `GuildFinder` is what a hero without a guild sees. The ids of its pages (`guild`, `stores`, `diplomacy`, `hall`) are used from outside (`guildView.tab`).
- A name a player chose must stand under a key that says so (`hero_name`, `leader_name`) or in a row that is known as a hero (`seen_at` and others, `HERO_MARKERS` in `lib/i18n/index.svelte.ts`). Under a plain `name` it is looked up in the dictionary and may come out as the name of a place.

## First steps (v0.40.9, migration 0316)

- `isle_pace(hero, from, to)` is 0.5 for a hero without a side on the roads of the isle, else 1. `travel()`, `walk_leg_secs()` and `journey_leg_untolled()` multiply with it, the client with `isleMul()` (`src/lib/types.ts`): a new way to count a road needs both.
- `quest_afar(quest)` says whether a steward's quest ends in another land than its capital. Such a quest is paid wherever the hero stands, only not in a fight; the town's state sends it as `afar`. Taking the next quest still needs the steward. Those of the surveyor (0338) are all paid that way.
- The bounties `gate_<city>_1` (any win at the hunting ground by the capital) and `gate_<city>_2` (its level 8 monster) are paid by the formula of the `land_` bounties.
- `while_away()` leaves defeats out, but not lines that begin with "While you were away": whoever writes such a line for a sleeping hero keeps that beginning.
- The card "Next step" (`nextstep.svelte.ts`): what can be decided without the client's state (wounds, the open quest, the court) is in `nextpick.ts`, with `tests/unit/nextstep.test.ts`.
- `FIRST_CLASSES` in `src/lib/classinfo.ts` are the four under "Good for a first hero". Every class on the list stays choosable.
- **The first choices (0337)** stand in one frame, `Chooser.svelte`. A new people needs its line in `LINE` and in `FITS` (the classes it fits, the first one is its portrait) of `RacePicker.svelte`; `tests/unit/chooser.test.ts` misses it otherwise.
- `sides_people()` says for every side how many heroes were here in the last two weeks and how many of its guilds take newcomers. It answers with numbers only, no names, and is asked once when the choice of a side opens. It reads `hero_visits` (one row for each hero). A guild counts when one of its heroes was here in the same two weeks.

## Work close to the hero (v0.42.0, migration 0326)

- **What the Court counts.** `battle_conclude()` and `auto_ff()` tell `court_kills()` about the monster that was fought, `kill_credit()` about what fell beside it. A new way to win has to do the same, once per win.
- **What the Court offers.** `court_offers(hero)` draws from the tasks a hero can do. A task that needs a dungeon has `court_tasks.needs = 'dungeon'` and is offered from the first dungeon on that the hero may walk to. From level `court_free_from` (41) on, lands without a crown count like the own ones.
- **Halls of the envoys** are places `<city>_envoys` (`city_spots.kind = 'court'`) in the cities that have an embassy and no Court. `court_require()` lets every sworn hero take and settle tasks there; a charter is unlocked only at the Court of the own capital. A new city with an embassy needs a hall.
- **The board of bounties** hangs in every place with a trade post (`zones.trade`). `quest_giver_require()` decides that; the pay, the limits and the waiting times are those of the city. In the client `giverTarget()` finds the nearest one.
- **How long a road takes** is counted twice, step by step in the same order: `journey_leg_untolled()` on the server and `roadSeconds()` in `src/lib/roads.ts` for the map, the bar of a journey and the card "Next step". `myPace()` collects what the hero brings: skill tree, horse, pack animal (`PACK_DRAG` = `pack_mounts`), the crown's post (`postRide()` = `post_ride()`) and the traits of the side. `clime_map().roads` sends what the season and the weather make of it. Whoever changes one side changes the other: `tests/db/mirrors.test.mjs` compares them.
- **The crown's post:** up to level `post_level` a sworn hero without a horse and without a load rides the long roads at `post_speed`, the pace of a Hill Pony.
- **Who waits by a road** is chosen by `road_ambusher(land, land, level)`: first of all somebody at most `ambush_over` levels above the hero. Below `ambush_calm_level` nobody comes where only stronger ones live.
- **The second place by each capital** (levels 11 to 41, behind the field at the gate) is written by `node scripts/seconddoor.mjs` into migration 0330: places, monsters, loot, bounties, Ukrainian. Change the script, not the SQL; once 0330 is on the hosted databases, a change needs a new migration. A monster's English name decides its picture (`src/lib/mobfamily.ts`) and what it leaves (`monster_kin()`): try both before you settle on a name.
- `tests/db/work_close_by.test.mjs` fails when a city loses its last ore, wood or herbs of a tier up to 7 within an hour on foot, or when a land with a village has no board.

## State, clocks and questions in the client (v0.42.0)

A phone is slow and most of what a page does is for nobody. Four rules keep it quiet; `tests/unit/share`, `state`, `seen`, `ticker` and `net` watch them.

- **State is written by its differences.** `game.me` is one live object that stays. `showMe(state)` and `patchMe(part)` in `game.svelte.ts` compare a new answer with the last one (`share()`) and write only what
  differs (`show()`, `lib/share.ts`); rows with an `id` are found by it. So: never assign `game.me` or a part of it anywhere else, and never compare a value read from it with one read before an `await`: it is the
  same object and has moved on. An effect or `$derived` that reads one field runs when that field changes, not with every answer. One that must run with every new state reads `game.fetchedAt`. World
  tables are `$state.raw`: replace the list, do not write into it.
- **Asking by the clock** goes through `lib/seen.ts`: `whileSeen(ask, ms)` and `onceSeen(fn, ms)` rest behind another tab and ask at once when the page is looked at again. `setInterval` is for what is on the
  screen, and an effect gives back the way to stop it. News need no clock at all: they come with the heartbeat (`onPulse`).
- **Every read is conditional.** `net.ts` sends the hash of the answer it holds and gets "unchanged"; the caller gets the whole answer all the same. So a read may be asked again without a second thought, if it has
  an order (`json_agg(... order by ...)`) and says nothing that is different each time. Tiny answers and those that always differ are in `ALWAYS_WHOLE`.
- **What moves by itself is moved by the browser.** `<RunBar from to />` for everything that fills from one moment to another, and `transform`, never a `width` that follows the clock: that lays out the whole page.
  Behind another tab, and behind another screen on a phone, the map rests.

Where the hero stands inside a city is `standsAt()` (`city.svelte.ts`), not `city.town.spot`: the town's answer can be older than the hero's.

How to measure: a processor four times slower and "Slow 4G" in the browser's tools, a phone's size, the second visit as well as the first. Blocks over 50 ms are what a finger feels.

## How a screen is built (v0.42.0)

Read this before you draw or change a screen. Nearly everything is there already: the rules in `src/app.css`, the parts in `src/components`. Take a part, give it your words, and write only the rules that nobody else needs.

**Phone or PC.** A phone is a window up to 860 px wide: `@media (max-width: 860px)`, in a script `screen.phone`. Above that is a PC, and there the width of the window says little: menu, map and chat take their part, and of 1280 px one screen gets 386 and another 812. So a wide form asks its own box, never the window:

```css
.shop { container-type: inline-size; }
@container (min-width: 600px) { .row { grid-template-columns: 40px 1fr auto; } }
```

In some browsers such a box also holds whatever is `position: fixed` inside it. `Window` and `PhoneSheet` hang on the page itself and `Info` lies over it, so use them and no window of your own.

**Sizes come from a scale.** The names stand at the top of `src/app.css`. A new rule takes the nearest one and brings no number of its own.

| Name | What it is for |
|---|---|
| `--fs-1` to `--fs-7` | Text: 1 counts and tags, 2 quiet lines and chips (`.small`), 3 rows and buttons, 4 running text, 5 the name on a card, 6 the title of a panel or window (`h2`), 7 `h1`. 1 and 2 never get smaller than `--fs-min`, the smallest text of a phone. |
| `--s-1` to `--s-5` | Gaps and paddings: 0.25, 0.5, 0.75, 1 and 1.5 rem |
| `--r-1`, `--r-2`, `--r-3` | Corners: marks (4), buttons, rows and fields (8), panels and windows (12). A pill is 999px, a dot 50%. |
| `--h-1` to `--h-4` | What you press: 30 inside a row, 36 chips and the buttons of a row, 40 the usual, 44 the foot of a window and whatever a finger must hit |
| `--z-dock` `--z-card` `--z-place` `--z-fight` `--z-win` `--z-over` `--z-call` `--z-gate` `--z-toast` | What lies over what, from below: 8, 20, 23, 24, 25, 60, 70, 90, 200. A window that belongs to a place (`z={23}`) is covered by a fight, the settings are not. |
| `--text` `--muted` `--accent` `--good` `--bad-text` | Words. `--bad` is for bars and borders: as a word it is too dark. Words on a colour somebody chose (the banner of a guild): `style={guildColors(g.color)}` or `inkOn(color)` from `src/lib/ink.ts`. |
| `--notch-l` `--notch-r` | What the notch of a turned phone takes: added to the padding of whatever reaches the edge of the screen |

Old numbers in rem: up to .77 is 1, .78 to .9 is 2, .92 to .98 is 3, 1 to 1.07 is 4, 1.1 to 1.2 is 5, 1.25 to 1.45 is 6, more is 7.

**One gold button.** Filled gold (`class="primary"`) is the one action of a screen, or something ready to hand in: one on a screen, never one in every row. Rows of a list have plain buttons. Gold outline = chosen (`--chosen` behind it). Green = you are here, or ready.

**The parts.** `?` = may be left out; { } = a snippet. More is said in the first lines of each file.

| Part | Use it for |
|---|---|
| `ScreenHead` `title?` `art?` `flat?` {`sub` `info` `right`} | The top of a screen: its name, one line, numbers at the right end, its painting. On a PC the painting stands small beside the name, on a phone above it. One painting on a screen. Inside a window: `flat` and no `title`. |
| `Tabs` `tabs` `value` `onpick` `label` `fill?` | The views of a screen: words on a line. A tab is `{ id, label, icon?, count?, full?, points?, alert?, disabled? }`: `count` a quiet number, red when `full`; `points` a green one, something to spend or read. A filter is no tab but a chip: `<button class="chip" class:on={…} aria-pressed={…}>` (`.small` in tight rows). |
| `HScroll` `role?` `label?` | A row that slides sideways and shows it. A row of tabs of your own is `role="tablist"` with `aria-label` and `use:tabKeys` (`src/lib/tabkeys.ts`; `HScroll` and `Tabs` have it): arrows, Home and End walk along it. |
| `Window` `title` `onclose` `width?` `steady?` `book?` `at?` `z?` {`head` `info` `side` `tabs` `foot`} | A window: name and ✕, tabs, a middle that scrolls, a foot that stays. All hang at the same height; `steady` gives one whose content changes a least size (`tabs` does it by itself), `at` = which view is open: a new one begins at its top. On a phone a workbench or a choice is a `PhoneSheet` `title` `onclose` `full?` {`head` `foot`}. An `ArtSlot` right inside `Window` or `TradeRow` needs a `<div>` around it, because its property is called `slot`. |
| `Chooser` `title` `kind` `rows` `pick` `yes` `onyes` `sub?` `note?` `busy?` `onclose?` `z?` {`detail` `heading` `intro` `tools`} | A choice that makes a hero: people, side, class, subclass, specialization. Names at the left, the one you look at on the right, and a foot with the only gold button and a line on what changing it later costs. On a phone the names come first and each opens as a page with a way back. `rows` are `Choice`s (`src/lib/choice.ts`): picture or sign, name, what it is good for in one line, a number at the end. The parts of a detail (`.top` `.say` `.pm` `.facts` `.lore`) are drawn by the frame. |
| `confirm()` `alert()` `prompt()` | Questions, from `src/lib/ask.svelte.ts`: `await confirm('Sell it?', { yes: 'Sell', danger: true })`. `danger` = something is lost for good, so Enter says No. |
| `OneLine` `tone?` `title?` `sub?` `role?` `whole?` `onclose?` {`act`} | Something that goes on or waits, in one line with its button: the next step, a job that is done, what lies on the ground. `tone` is the edge: `accent` do this next, `good` done, `bad` something is wrong, `line` only to know. `whole` cuts nothing: the button goes below the words where there is no room (an empty screen). Several of them under each other instead of several cards. |
| `Fold` `id` `title` `note?` `start?` `plain?` {`info`} | A part of a screen that most visits do not need: one line with its main fact (`note`), opened by a tap and remembered. |
| `TradeRow` `price?` `why?` `mine?` `two?` {`pic` `name` `sub` `left` `act`} | A row of a shop, one line per thing: picture, name, what it is (`sub`: tier, level, kind, numbers), then the price with its button at the end. Only an amount (`left`) or four buttons (`two`) take a foot of their own beside the map or on a phone. Requirements stand once, as chips; why nothing can be bought goes into `why`. How many: `QtyInput` `value` `max?` `onchange`. |
| `Versus` `e?` `item?` | "Better or worse than yours" in one line: the two numbers that change the most, green or red, or that the place is free. For rows of a list; the whole table is `ItemCompare` on the card of a piece. |
| `Price` `n` `short?` | Gold in a row, on a card, beside a button: `<Price n={30659} short={gold < 30659} />`. The button beside it is only the verb. In a sentence write "30,659 gold". |
| `Why` `text` `end?` {`children(by)`} | A button that is off says why, under it: `<Why text={full ? 'All 3 places are taken: send one back first.' : null}>{#snippet children(by)}<button disabled={full} aria-describedby={by}>…`. Say what is missing and what helps. |
| `Invitation` `icon` `art?` `secs?` `yes?` `no?` `busy?` `onyes` `onno` `ongone` | Another hero asks for something (a trade; a party, a duel). One card at the upper right, all of them in one stack; after a minute it goes (`ongone`) and `ownLine()` leaves a line in the chat that says how to answer later. |
| `Story` `small?` | Words that only tell a story: two lines and "more". Never for a rule, a goal or a price; those are read whole. (The class `story` and its click handler in `App.svelte` are the old way: two places in `City.svelte` and one in `BoardList.svelte` take `Story`, the task in `RoyalCourt.svelte` shows its whole text; then both go.) |
| `Info` `label?` | An explanation behind a small ⓘ, at the end of a title or a line |
| `LoadLine` `of` `again` | Where a list will be while it loads, and "Try again" when it did not come |
| `RunBar` `from` `to` `high?` `tone?` | A bar that runs with the clock: a walk, a rest, a building. Never a `width` that grows with a timer. |
| `BenchDesk` `steps` `open` `color?` `light?` {`art` `about` `cost?` `odds?` `make` `body(id)`} | A workbench on a PC: the piece, what it takes and its one button stay in sight, the choices are lines beside it, one open at a time ("Workbenches on a PC"). |
| `BenchCost` `mats` `gold?` `skill?` `above?` | What a piece of work takes, the same at every bench: green what you have, red what is missing. |
| `ItemIcon` `e` or `of` `size?` | A piece of gear as it looks |
| `MatIcon` `id` `kind` `size?` | A material as it looks: its sign in the colour of its kind, a heart in its own |
| `NavIcon` `name` `size?` | The line icons. On a button they stand instead of an emoji: an emoji looks different on every system, keeps its colour when the button is off, and is read aloud. |

**The panel of a place** (`AreaPanel.svelte`, v0.42.1). The one painting stands beside the name (`pic`: the building, its quarter, the city, the hunting ground), so what is inside a building
draws none. The box is wide on a PC: an inside that wants columns asks its own box (`container-type: inline-size`), never the window. Next step, party and a group run that is over are one line
each; the longer form is one tap away. At most one monster has the gold Fight button (`goldFight()` in `placeview.ts`): the one a quest asks for, otherwise the fair one for the level.

**Why a button is off**, in words that exist already: `heldBy()` (a fight, Auto-Battle, a walk, gathering, a workbench, the sea) and `goldShort(price)` from `src/lib/held.ts`, both `null` when nothing is in the
way: `<Why text={heldBy() ?? goldShort(cost)}>`. What an upgrade of the smith gives, tools too, comes from `upgradeGain()` (`src/lib/upgradegain.ts`); `tests/db/upgrade_gain.test.mjs` holds it to what the server does.

**Titles in a panel** are `h4`/`h5` as they are; `class="sub"` makes the quiet line of capitals over a list. Links, checkboxes and sliders are gold by themselves. `class="sr"` = words only for a screen reader.

**Words.** Short sentences in plain English, no jargon. What stands in the markup is translated by itself, with its `title`, `label`, `placeholder` and `aria-label`. In a script a sentence is too, but a lone word needs `__t('…')` and a table of labels `trObj({ … })`; `__t(cond ? 'a' : 'b')` asks for both. An id is never shown as it is. `num(n)` from `src/lib/num.ts` prints gold and whatever can pass a thousand, `plural(n, 'quest', 'quests')` the number with its word. New texts bring their Ukrainian along, in the words the game already uses: the list stands under "Translations" above.

**Rules**
- On a PC the first thing a screen is for starts above y = 330 at 1280x800.
- No `opacity` on a box with words: they get too faint to read, and those are the words that say why something is not possible. A row that is off has a dashed border, its picture `opacity: .5; filter: grayscale(.65)`, its name in `--muted` and the reason in full colour.
- Svelte drops a space at the edge of an element or a block: `gold{#if n} (…){/if}` prints "gold(…)". Write `{' '}`; `node scripts/spaces.mjs --fix` puts the lost ones in.
- Long lists on a phone show the first ones and "Show all"; no box that scrolls inside the panel that scrolls.
- Everything works with the keyboard: a real `<button>`, never a `<div onclick>`; the ring of the focus stays visible. A button with only a sign on it, and a field without a label, have an `aria-label`; a placeholder is none.
- A letter or a digit as a shortcut asks `shortcut(e)` from `src/lib/shortcuts.ts` first: Settings can switch them off, and nobody may lose a turn while typing.
- What a finger presses is 36 px high or more; `class="tiny"` in a row looks smaller and gets 6 px above and below.
- Look at it at 1366x768 and 390 wide, in English and in Ukrainian (the words are longer).

**What the checks forbid.** `npm run check` finds wrong types and lost spaces; `npm test` finds:

| Test | What it does not let through |
|---|---|
| `looks` | `color: var(--bad)`; a colour of words that is under 4.5:1 on one of the grounds |
| `keys` | a `role="tablist"` without `use:tabKeys` or without a name; a letter from the keyboard without `shortcut(e)` |
| `windows` | a `role="dialog"` without `{@attach holdFocus}` (`Window` and `PhoneSheet` have it); Escape heard on the whole page |
| `no-native-dialogs` | the browser's own `confirm`, `alert`, `prompt` |
| `one-word-labels` | a lone word or an id that is shown and never asked for in the dictionary |
| `list-keys` | `{#each … (x.name)}`: a text as a key. Two entries can have the same words in one of the languages, and then the whole screen stays empty. Take the id, or no key. |
| `plural-once` | a counted word with its number printed twice |
| `seen` | a timer that asks the server while nobody looks (`whileSeen()`), a bar moved by a timer (`RunBar`) |
| `store` | `localStorage` (`src/lib/store.ts` works in browsers that forbid it) |
| `screens` | a big screen imported in the plain way: it has its line in `src/lib/screens.ts` and loads when it is opened ("What a player downloads") |

## The frame of the game, its keys and a piece in the chat (v0.42.3, migration 0340)

- **The kept frame.** `lib/frame.ts` keeps a picture of the bar and the menu whenever the page goes out of sight; the script in `index.html` shows it (`#hull`, paler, `inert`) from the first moment of the next
  start, and `App.svelte` takes it away when the real one stands. Only for the account this device is logged in as, and only in the same release, language and kind of screen. What tells a time is emptied: give it
  the class `tm`, `rp` or `lt`. A server on your own machine that reads `_headers` once has to be started anew after a build: the hash of this script is in the policy.
- **Messages.** `game.toast = {…}` or `toast()`, whoever writes: one clock (`toastClock()`, an effect of `Toasts.svelte`) takes them away after 3.5 seconds, an error after 6. Nobody sets a clock of their own.
- **Labels.** The build makes the texts of a table that stands in a module into getters (`liveLabels()` in `scripts/i18n-preprocess.js`): they are read when they are shown. A list made from such a table while the
  file loads (`TABLE.map((x) => x.name)`) is still read once: make it in a function or a `$derived`. The start page changes its language in place (`i18n.turn`, `Gate.svelte`); in the game the page starts anew,
  because the names of things came from the server in the language of that moment. Words that come after the game has begun (ten seconds without one) turn it too: `App.svelte` draws what stands on the screen anew, as
  soon as no window is open and nobody writes.
- **Keys on a PC.** 1 to 7 are the screens in the order of `railTabs`, Enter goes to the chat, Esc out of it; not over a window (`topWindow()`) or a fight, and only while Settings allow single keys (`shortcut()`).
- **A piece in the chat.** `showPiece(entry)` lays it beside the message box; the four ways to speak take it as `p_item`. The server keeps two things with the line: `shown` (name and rarity, which goes to everybody)
  and `item` (the whole card of that moment, asked for by a tap through `chat_item()`). A line without a word says `[name]`, so a client that knows only words shows something.
- **The skill tree** is one canvas (v0.45.2), moved by the camera of the world map (`MapCam`). `lib/treeart.ts` says where things stand and what they look like, `lib/treedraw.ts` paints them, `TreeCanvas.svelte` says when:
  when something about the tree changes, when the edge of the painting comes into sight, and at rest. In between the canvas is only shifted and stretched, so nothing may move inside it; the rims that breathe are
  elements over it. A node is painted once for each look and size (`stamp()`), so whatever changes its look belongs in the key there, and how far it reaches in `SPAN`. In the page there is only an invisible button
  for each named node in sight (`.sheet button[data-i]`, for the Tab key, screen readers and tests); `nodeAt()` says which node a click means. Whoever needs a node goes there first (`centreOn(id)`).

## The scene of a fight (v0.39.4)

- `BattleStage.svelte` draws a fight: the painting of the place (`sceneOf()`), the heroes in their gear, the monster, what the last turn did. It has no rules and no state of the server: `Fight.svelte` and `PvpArena.svelte` give it numbers, and blows are the differences between two of them. A new `foeKey` means somebody else stands in front, so nothing flies up.
- The monsters are the portraits `assets/art/mob-*.webp` cut out of their background: `assets/stage/<family>.webp`, written by `scripts/art/cutouts.py` (how is said at its top). **A new family of monsters needs a cutout too**, and a line in `TALL` of `lib/stage.ts` (as a ruler or a huge one it grows, but only so far that its head stays in the picture: `ROOM`); until there is one, the fight shows the next best picture that has a cutout. Beast, demon, stag, undead and wolf are cut out of a second painting of the whole body, because their portraits show only the head and the shoulders. The same goes for one monster with a portrait of its own (`mob-<name>.webp`, like `mob-thorn-rabbit`): cutout and `TALL` under its name. `TURN` holds the pictures that look to the right. What stands beside the hero shows its painting too: `petArt()` in `lib/art.ts`, by the `merc` that a hired companion carries in a fight and in the ring.
- Which portrait a monster has says `lib/mobfamily.ts`, by its English name: its own, its family's (the first rule that fits, on the name without its dungeon prefix), else a `STAND_IN` for a picture that is not painted yet. A new kind of creature is a line in `RULES`, a line in `STAND_IN` and a name in `tests/unit/mobfamily.test.ts`; its picture may come later, as a file alone. Once it is there, its line in `STAND_IN` goes (since v0.42.4 the list is empty). `tests/db/pictures.test.mjs` goes through all names of the database: every monster needs a portrait and a figure of the same creature, a name with an animal in it that animal, every city, companion, mount, house and dungeon its painting; and a painting that nothing shows is an error as well.
- New pictures: the lists are `scripts/art/order-*.json`, and `scripts/art/art.py` paints them on a PC with ComfyUI (two versions each), makes contact sheets and saves the chosen ones; `scripts/art/cutouts.py --from <folder>` cuts the figures out of the big pictures. Look at the sheets for letters: no painting may have any.
- The portrait of a hero is `hero-<race>-<class>-<m or f>`. While something covers the face it is `hero-any-<class>`; what covers it says `OVER_FACE` in `lib/gearlook.ts`, and a new closed helmet of the mannequin needs its word there (`tests/unit/pictures.test.ts`). The first eight classes have no such painting and keep their face.
- Other heroes: `lib/figures.svelte.ts` asks `hero_look()` once in ten minutes for a name, three heroes of a party at most.
- The row of skills is `SkillBar.svelte`. Its tiles and the list under "Skills ▾" must agree on when a skill can be used: a new reason goes into both.
- On phones the clock, the skills and the buttons (`.dock`) stay at the bottom of the screen. Everything above them has to fit into about 400 pixels at 360x740, so chips are one line that slides, what is on the hero is the first line of the dock, and the lists of skills and items come up in a `PhoneSheet` with `z="var(--z-win)"`.
- A class with a card of its own has one line in that dock instead: `classLine()` in `lib/classline.ts` gives the meter, a few words and at most two deeds that can be done now, each on its own side (`side`), and `ClassLine.svelte` draws it, always equally high. The card comes up whole in the sheet. A new card needs its case there and in `tests/unit/classline.test.ts`. On a PC the cards stand above the dock.
- The end of a fight is `FightEnd.svelte`. What came of it is read out of the journal that came with the hero (`lib/fightend.ts`: its lines carry the moment of the end), so nothing more is asked. `leadOf()` says which one of its buttons is gold. `CompareCard` hangs the card of a piece from the bag over any window; the report of Auto-Battle uses it too.
- A duel (`PvpArena.svelte`) stands in the same frame with the same words. Its buttons stay in their places while the other one moves (`aria-disabled`), so the keyboard and the thumb do.
- On a PC the dock is held at the lower edge of the window too, and from 1100 px on the log stands in a column of its own (v0.40.8): it takes no height from the fight. Look at a change at 1366x768 as well, with twelve skills.
- The world boss (v0.39.5) is part of his painting: `painted` says how far to the right he sits. There the two health bars tell nothing, because everybody strikes the same king: `Boss.svelte` hands over every blow as a `Blow`, its own from the answer of `attack_boss()`, those of the others from the new sums on the board.
- Battles at sea keep `SeaScene.svelte` with the drawn ships and beasts, which show every wound. Their sky and water are `assets/stage/sea-*.webp`, cut out of our own paintings by `scripts/art/seas.py`. Heroes at a post stand on the deck at `POST_X`.

## The rivers (v0.45.4, migration 0390)

- **What they are.** `regions.bank` says which side of the water a land lies on (a kingdom, the Thornwild, the crater); wherever two banks meet on the map there is a river (`riversOf()` in `mapshapes.ts`), so a river
  never needs points of its own. `region_roads.crossing` says how a road gets over: `bridge` (the main bridge of a border, with a `name`, no delay), `ford` (+20 min) or `swim` (+60 min). `seconds` holds the delay already,
  so everything that counts road time stays as it was. `journey_leg_untolled()` writes the line about the crossing and moves the quests on (`do`: `bridge`, `ford`).
- **The generator.** `scripts/rivers/gen.ts` writes the migration from `layout.json` (where every land goes, the new lands, the roads), `lands.mjs` (names, families, bosses), `waters.txt` (`npx tsx scripts/seagen.ts --write`,
  which keeps id, name, kind and level of the old waters), `spots.txt` (`scripts/placegen.ts --rows`) and the rules in `body.sql`. It needs a database **without** 0390 (`TEST_DB_URL`), then `npm run l10n -- 0390`; the
  Ukrainian of lands, monsters and loot is `ua.json`, which it writes too. It is frozen once the migration has run on a hosted database.
- **The scene at login.** `RiversNight.svelte` plays `lib/riversnight.ts` on one canvas: `prepare()` counts the old and the new shape of every land once, from `lib/oldworld.json` (the points before 0390) and the world of the
  server, `paint(t)` draws any second of it, so it can be cut, skipped and tested. `story.night` opens it (App.svelte, once for each hero who has fought or passed level 1, before the patch notes; the guide, Chronicle).
- **Its voice and its sounds (v0.45.5).** `scripts/rivers/voice/narrate.py` makes the storyteller's files (`src/assets/voice`, a free voice made by a machine). A language without files of its own hears the English ones; the Ukrainian was recorded by Arsen (`rivers-uk-1.mp3` to `-7.mp3`, made from the recordings by `scripts/rivers/voice/recorded.py`). At the end stands the story as a text, `RiversTale.svelte`, the same as in the guide's Chronicle. The words
  there are those of `PARTS` with commas for the breath: change both. `lib/riverssound.ts` makes everything else on the device: `LEVELS` says how loud each lasting sound is at a second of the story, `SINGLE` when one sound falls.
  `pace()` slows the pictures down where the voice needs longer. A browser plays nothing on a page nobody has touched, so after a reload the scene waits for "Begin". The files are not fetched ahead.
- **The look of the map.** `TINT` in `mapshapes.ts` are the colours of the ground, all dark; the light comes from `relief()` in `mapworld.ts`, hills shaded from the north-west in one tile of `GRAIN` units that fits to itself.
  The drawings (`MapSymbols.svelte`) are ink and one lighter edge: no flat bright shapes.

## How a piece looks, the mannequin and the bag (v0.39.0)

- One answer for every item: `dressed(entry)` in `src/lib/gearlook.ts`. `lookKey(t)` picks the drawing: the shape in the id (`~`), else the plain drawing of its kind, and for found pieces a word of the English name (`SAYS`), else a stable choice by id. New shapes need no work here; a new kind of item needs a plain drawing in `forgeart.ts` and, if finds of it exist, its words in `SAYS`.
- `name_en` stays on item templates when the game is translated (`walk()` in the i18n module), so a piece looks the same in every language.
- Colors: body = tier, trim = temper (without one the rarity), glow = heart. `richOf()` adds engraving (tier 6), a gilded edge (11) and the shine (15); legendary and mythical finds have it earlier.
- `ItemIcon` takes `e={entry}` or `of={template}` and draws the piece. Give `kind` only for things that are not items. `gearUrl()` caches the picture of a look as a data URI.
- The mannequin is `figureArt()` in `src/lib/dollart.ts`: where each kind of drawing sits on the body, in which order. A new drawing that sits badly gets a line there.
- What goes where, what is better and what a tried-on piece takes off: `src/lib/gearslots.ts`. Whatever compares two pieces asks `swapOf(worn, e)`: a free ring finger is a gain, a two-handed weapon stands against both hands together, everything else against the weaker one of its kind. `bestPlace(worn, e)` is the place where a piece gains most, `swapDiff()` the numbers of that change (with what goes off beside it), `isBetter()` the verdict. The view is `GearView.svelte` with `GearTile` and `GearCard`.
- `hero_look(name)` is all that others may see of a hero: name, race, class, level, side, guild and the worn gear without tools.

## Saved sets, feats and titles (migration 0342)

- A **set** (`hero_sets`) is a snapshot by id: pieces by their place, the skills with their Sigils, the belt. Three of them, five from level 40 (`gearset_max`). `gearset_wear(no)` puts it on and never fails for one piece: what cannot go on
  is answered in `missing` with a reason (`w`, words in `src/lib/gearsets.svelte.ts`), the rest goes on. The places of gear and hands become exactly those of the set, but the hands stay as they are when its weapon is not at hand (`gear_armed()`): nobody ends up with a shield and no weapon. Tools, backpack and mount stay when the set has none. What was worn until then is
  kept as **number 0** ("Before"), so a tap loses nothing. Pieces go on through `equip_item`, the same way as by hand, in up to four rounds, because one piece may lend the Strength for the next.
- Whatever takes a piece away for good says so when it stands in a set: `inSets(id)` names the sets, `setLoss(list)` is the sentence for the question, `SetMark.svelte` the small hanger on the piece. Buttons that pick many pieces at once leave them out.
- `gearset_free(c)` says when nobody changes their set: in a fight, in a battle at sea, in an open trade, while the own challenge waits for an answer. A set that would not fit into the bag stops before the first change. A new place where a hero
  must not change gear gets its line there.
- **Feats** (`deed_defs`, 24 rows in six groups; in the code and the database they are deeds, to players "deeds" are the tasks of the Day's Embers): `deed_counts(hero)` works every number out of what is counted anyway, only when the page is
  opened. Nothing is written while somebody plays. A step that is reached waits until the player takes its seal (`deeds_seal`); what is sealed (`hero_titles`) stays, also when the number falls later. A new feat = a row in `deed_defs`, a line in
  `deed_counts`, its texts in the l10n file. If its rows are swept (`retention_sweep()`), a bare number goes into `deed_tally` where it happens,
  as `king_chest_pay` does with the chests of the King's Night: the privacy page says how long the rows themselves stay.
- A **title** is the text `characters.title`, a key into `deed_defs(title)`: it travels in the state by itself, and in `hero_look`, `nearby` and the party beside the name. Titles give no power, and there is no gold for feats.
- On a phone "Gear" and "Bag" are two views of the Hero tab (`GearView part="gear" | "bag"`); on a PC they stand side by side in one. Whoever sends the player there with `game.heroView = 'gear'` means the bag.

## Workbenches on phones (v0.39.3)

- On a phone (`screen.phone`, up to 860 px) the panel of a workshop shows only tiles (`ways` in `Workshop.svelte`); a tap opens the bench in a `PhoneSheet` with `full`. On a PC the same parts stand under each other. The parts are snippets, used by both: change a list there, not in one of the layouts.
- `PickRow` = one choice, one line: what it is about, what is picked, what it gives, how much of it you have. It opens a `StepSheet` with that list; the piece and its numbers stay above the list, the foot leads to the next choice. A new choice at a bench needs its name in `STEP`, its line in `line2` / `lines` and its list.
- `PhoneBar` is the foot of a bench: the button and what is missing. It must be the last thing inside a `PhoneSheet`. `CraftActs` brings its own.
- `PhoneSheet` hangs on `document.body`, so a panel cannot cut it off. Back and Escape close the topmost window (`pwa.svelte.ts` sends Escape to the last `role="dialog"`).
- Do not name a class `.bar` in a component: `app.css` has a global one (a 10 px progress bar that hides what is taller).

## Workbenches on a PC (v0.42.1)

- `BenchDesk.svelte` is the frame of the Forge, of brewing, tempering and reforging. It asks its own box: from 600 px the desk stands at the left and sticks, the choices stand at the right; in a narrow panel the piece comes first, then the choices, and cost and button stick to the lower edge. The odds are in both forms once (`.odds` is there twice, CSS shows one).
- A bench gives it `steps` (`BenchStep` in `src/lib/benchsteps.ts`) and one snippet `body(id)`. `stepAfter()` says what opens after a choice: the first time the next choice nobody has made, later nothing changes, so that two metals can be compared. `quiet` steps are only to read.
- There is one gold button. When it is off, the reason stands under it (`aria-describedby`) and the missing things are red in the cost above it. `Max` only sets the number.
- Words on a coloured tile (`Swatches.svelte`) use its own `--quiet`, `--ok` and `--no`; `tests/unit/bench.test.ts` counts their contrast on every material. A stronger colour of a tile fails there first.
- Recipes of materials (`Workshop.svelte`): one line each, in the two lists of `splitRecipes()` (`src/lib/recipelist.ts`); the chosen one stands beside them, or under its line where it is narrow. Do not sort "now" by the number that can be made: the lines would jump while the work runs.
- The kitchen names what stands in the way before it asks the server: `src/lib/pot.ts` (`potTrouble()`, `fitsMethod()`, `lacking()`). Its limits mirror `pot_dish()`; `tests/db/kitchen_words.test.mjs` cooks every family in every way and compares.

## The quest log (v0.42.2)

- `QuestLog.svelte` is a list and one quest. From 640 px of its own width the chosen quest stands beside the list (`QuestView`, with its buttons in `QuestActs`); in a narrower box a tap opens it in a `PhoneSheet`.
- The order is `questOrder()` in `src/lib/questrows.ts`: ready to hand in, then the story, then the nearest by road, and it is the same for quests, tasks of the court and orders of a town. `stepRow()` moves the choice with the arrow keys.
- One gold button: the main one of the chosen quest, unless the hearth chest of the embers waits. A new kind of quest needs a row there and its case in `QuestActs`, nothing else.
- The next quest of the story that waits at its giver is a row as well (`storyStep()` in `nextstep.svelte.ts`), so the story never drops out of the list between two quests.

## Buildings of a town on a PC (v0.42.1)

- The panel asks its own box (container queries): about 820 px beside a city's map, about 410 px beside a land's. From 600 px on a screen has two columns: what you came for at the left, the rest at the right. One button is gold: the next thing that can be done. A button that is off says why (`Why`, `heldBy()`, `goldShort()`).
- `SettlementActs.svelte` holds everything that is done with a building of a guild (collect, level, soldiers, improvements, laws, raid). The card of the building (`SettlementInside`, with `main`) and the list of a land (`SettlementsPanel`) both use it, so a new deed is written once. `src/lib/settleview.ts` says what waits there and what stands in the way, in the order the server asks.
- Enchanting and the shipyard stand on `BenchDesk`. `ShipPart.svelte` picks the material of one part and shows first what the hero has (`src/lib/yard.ts`); the only gold button of the yard belongs to `job` in `Shipyard.svelte`: licence, bring, repair, build.
- `countsFor()` in `court.svelte.ts` says in numbers which fights a task of the Royal Court counts. It mirrors `court_kills()`: change both.

## Reforging (v0.37.8)

- `reforge_item(inv, station, keep)` takes a piece of the bag one tier up; `reforge_look(inv, keep)` says what comes out and what it costs. Both go through `reforge_plan()`, so the page and the work cannot disagree.
- A piece made after a pattern gets the next pattern of its family as `item_id`. A named piece gets a template of its own, made the first time somebody asks: id `<piece>~<item level>`, `item_templates.base_id` = the piece. `reforged_template()` always starts from the piece itself, so nothing is rounded twice.
- Templates with a `base_id` are the same piece at another level, nobody's loot. Whatever picks templates by a rule (level, slot, chance) must say `base_id is null`; `junk_refresh()`, `lab_setup_one()` and `tr_content_rows()` do. The client never loads them: queries over the whole table leave out ids with a `~`. A bag row brings its own template, `fullItem(id)` fetches one, `briefOf(id)` works it out for lists.
- Numbers: `reforge_grow(was, usual, next)`. A piece becomes a usual named piece of the new level (`named_item_fit()`), up to a tenth better or worse if it was so before, and nothing goes down. Keep the end of a tenth: small numbers of level 1 pieces are far from usual only through rounding.
- `reforge_piece()` moves the lines of `bonus`: own and enchanted lines grow with `ench_max()` of the line, runes stay, temper and heart are counted anew. A new kind of line on `inventory` that lies inside `bonus` must be taken out and put back there.
- `inventory.reforged` is the id the piece had before its first reforging. `junk_pay()` pays for that one, otherwise every rare find would turn materials into gold; town orders take reforged pieces last.
- `src/lib/itemnums.ts` holds the numbers of a piece for tables that compare two (item cards, the Reforge page).

## The Free Forge (v0.44.3, migration 0378)

- A design is a row of `item_templates` of its own, `forge~<n>`, built on a piece of the game (`base_id`), plus a row of `forge_designs` (the extra lines, the rules) and the ledger `forge_gifts`. `item_templates.forge` = `{bound, look, color, trim, glow}` tells the client how to draw it. Because of `base_id` and the `~`, it stays out of the catalogue the client downloads, out of translations, shops and drops; a hero's bag brings the whole template with it.
- What must stay true when something new reads `item_templates`: a random pick takes `base_id is null`, and nothing may turn a forged piece back into its base (`reforge_recipe()` answers nothing for it).
- A bound copy is `locked`, and `lock_item()` refuses to unlock it: everything that sells, drops, trades or dismantles already refuses locked pieces.
- Editing a design changes the copies that are out (`forge_rebonus()` keeps lines added later). `forge_copies()` lists every place a copy can lie; a new place where items are kept belongs there, in `admin_forge_save` and in `admin_forge_take`.
- `forge_keys()` mirrors the client's `BONUS_INFO` without the camp lines (`tests/db/forge.test.mjs` compares them).
- v0.44.4 (0379): the form asks `admin_forge_defaults()` for what the game would make of the base: its numbers (at another item level, those of the ladder `shop_*`, `craft_*`, quivers and bags), times `rarity_stat_mult` and the quality, and lines from `forge_roll_lines()`. That function holds a copy of `roll_item()`'s pool and line sizes: whoever changes them there changes them here (a test compares the two texts). `forge.typed` are the numbers an admin typed and `forge.rolled` the lines the rules gave, so a later change of rarity keeps the admin's own.
- v0.44.5 (0380): a design may have a `shape` (`shape_numbers()` on the server, the workshop's `Shapes.svelte` in the form; `item_templates.shape` stays null, so that `shapes_refresh()` never rewrites a forged piece), a `temper` and a `heart`. The last two go onto every copy as on a crafted piece (`temper_sync()`, `heart_sync()`), and a change of the design reaches the copies that still carry what the design gave (`forge_recopy()`).
- v0.45.2 (0388): the rarity `secret` stands above mythical (`rarity_rank()` 7) and is only given here: no drop, workshop, shop or `admin_give_item()` makes it. The first of its kind is the mount "Exclusive sorries for first players" (worn from level 25), one for every hero there was on that day. Its two texts are in the dictionary although a design is otherwise left out of it, so the answers of `admin_forge_*` pass the client untranslated (`supabase.ts`): a name read in Ukrainian would be saved as the design's own.
- v0.45.7 (0393): the maker says what may be done later: `forge.reforge: true` (off unless said) and `forge.upgrade: false` (on unless said). A reforged exclusive piece gets a template of its own, `forge~<n>~<level>` (a tool `forge~<n>~t<tier>`), made by `forge_grow()` from the design, never from the last step, with `forge.of` naming the design. Whatever looks for the copies of a design takes all of `forge_ids()`; a change of the design makes these templates anew and grows the design's lines as `reforge_piece()` did (`forge_scaled()`).
- Client: the screens are `src/components/AdminForge*.svelte`, the helpers `src/lib/adminforge.ts`; the chosen look and colors are applied in `gearlook.ts` (`dressed()`, `lookKey()`).
