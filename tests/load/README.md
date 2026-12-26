# Load tests

These compare the **old client** (v0.30.9: one HTTP request per call, five polling timers) with the **new
client** (`play()` batches and one heartbeat since v0.31.1, only what changed since v0.41.6) under many simultaneous
players, and check the things that only show with truly simultaneous requests.

**They only run against a local, throwaway stack.** `lib.mjs` refuses any API or database that is not on
`127.0.0.1` / `localhost`. Never point them at the live game or at the testers' database: they create accounts,
change heroes and flood the API on purpose.

## Setting up

```bash
mkdir ~/sb && cd ~/sb && npx supabase init
# supabase/config.toml: [auth] enable_anonymous_sign_ins = true
npx supabase start -x studio,imgproxy,storage-api,edge-runtime,logflare,vector,supavisor,postgres-meta,mailpit
# apply every migration, one psql session per file (as test-db.mjs does), to postgresql://postgres:postgres@127.0.0.1:54322/postgres
# optional, to make the database the small machine it is in production:
docker update --cpus 2 --memory 1g --memory-swap 1g supabase_db_sb
```

## Running

```bash
node tests/load/run.mjs --mode old --work mix --players 250 --secs 60   # one test
node tests/load/matrix.mjs main  results/      # baseline vs optimized, 50 to 1,000 players, per kind of play
node tests/load/matrix.mjs extra results/      # idle players, a 10-minute run, repeats
node tests/load/checks.mjs                     # double spends, replays, forged tokens, rate limit (real concurrency)
```

At 1,000 players the overloaded old client holds thousands of connections open, and Docker's port forwarder
for the API died of it. From 500 players up, aim at the API container itself (finished runs are kept, so a
stopped plan can be started again):

```bash
LOAD_API=http://$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' supabase_kong_sb):8000 \
  node tests/load/matrix.mjs main results/
```

`--work`: `idle` (game open, nothing done), `clicks` (a small action every 5 s), `auto` (Auto-Battle), `fight`
(fights by hand, an attack every 2.1 s), `mix` (35% idle, 25% Auto-Battle, 20% fighting, 20% clicking),
`reconnect` (everyone loads the game in the same moment; with `--words whole` everyone also fetches the Ukrainian
dictionary, as clients before v0.41.6 did after a release, with `--words news` what is new in it), `return` (every
second player comes back at once after `--hours 8` of Auto-Battle, the others play the mix), `bigbatch` (24-call
batches), `flood` (a client sending batches as fast as it can).

`LOAD_WHOLE=1` makes the new client ask for whole answers, as before v0.41.6. `LOAD_CONTAINERS` and `LOAD_CGROUP` name
the containers to watch, when they are not those of the Supabase CLI.

The players' server is smaller than any of this: some 400 MB of memory for everything, a shared part of one core, and two
connections for the Data API (docs/RELEASES.md, "Memory"). The numbers there come from a database container with
`--cpus 0.8`, a disk held to 20 MB and 1,000 operations a second, and 170 MB of memory, its cache included (written into
`memory.limit_in_bytes` of its cgroup once the cache is warm, so that the rest goes to swap); PostgREST had
`PGRST_DB_POOL=2`. With a pool of ten that copy failed as the players' server did on 2026-12-26.

## What a virtual player sends

Both clients were recorded in a real browser (headless Chromium against the same local stack) and the virtual
players replay those request patterns:

| | old client | new client (v0.31.1; what v0.41.6 changed stands below) |
|---|---|---|
| always | `pvp_poll` 6 s, `nearby` 15 s, `ground_here` 15 s, `trade_state` 12 s, `party_state` 15 s, `mail_count` 2 min | one `play[pulse, nearby]` every 15 s unless a sync just carried the pulse |
| fetching the hero | `sync` + `get_skill_points`, then `pvp_poll`, `ground_here` (+ `get_town`, `get_city_state`, `nearby`) | one `play[sync, get_skill_points, pulse]` |
| an action | the action, then "fetching the hero" | one `play[action, sync, get_skill_points, pulse]` |
| an Auto-Battle fight | "fetching the hero", then `battles`, `auto_sessions_mine`, `get_town`, `get_city_state`, `nearby` | `play[sync, ...]`, then `play[battles_recent, auto_sessions_mine, get_town, get_city_state]` |
| a turn of a fight | `fight_action` | `fight_action` (fights never travel in a batch) |

Since v0.41.6 the new client says which parts of an answer it holds and gets only the others, a turn of a fight included.
After a fight it asks for the city only when something in it can be different (`src/lib/citykey.ts`), for the ground only
when its stamp changed, and for the running Auto-Battle not at all: that comes with the hero's state.

Synthetic players are heroes `Zz00001...` (level 12, 14 items in the bag, 12 passives). They stand 25 to a
place (`LOAD_PER_PLACE`): Mossy Hollow and local copies of it (`zz_load_NNN`, each with its own copy of the
Thornrat), so everyone plays the same fights. Players in one place see each other (`nearby()`), and that list
costs more the bigger the crowd, so everyone in one spot is its own test: the `crowd` runs of the `extra` plan
(`LOAD_PER_PLACE=100000`). Their
tokens are signed locally with the local stack's demo secret, so the auth service is not part of the test.
Every run starts from the same clean state (`reset()` in `lib.mjs`).

## What is measured

- From the players' side: requests, requests per second, latency (average, P50, P95, P99) per HTTP request,
  errors, and the time of each **action** from the click to the fresh state on screen.
- Network: bytes of request and answer bodies, plus a flat 420 bytes of request headers and 250 bytes of answer
  headers per HTTP request (measured once on a real request). `zip_kb_per_player_min` and `zip_mb_per_player_hour` count
  what the hosted plan counts: the answers only, gzipped. `by_call` shows which call of a batch weighs how much, the first
  time and later.
- From the server: CPU time and memory of the database, PostgREST and Kong containers (kernel cgroup counters,
  100% = one core), and the database's own counters (statements, commits, rows read and written, WAL).
- A run counts as **stable** when under 1% of requests fail, 95% of requests take under 1 s and fewer than 1 in
  100 actions take over 2 s.

## What it does not tell you

The numbers describe this machine and this local stack, not Supabase's hosted platform: no network distance,
no TLS, no connection pooler, no Realtime traffic, a different CPU. Use them to compare old against new and to
see where the curve bends, not as a promise about production.
