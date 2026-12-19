# Developing Thornvale

Back to the [game page](../README.md).

## How it is built

| Part | Tech |
| --- | --- |
| Client | Svelte 5 + TypeScript, built with Vite, plain CSS |
| Backend | Supabase: Postgres (all game rules as SQL functions), Auth (guest + email link), Realtime (chat, boss, presence) |
| Hosting | Cloudflare Pages, auto-deploys from GitHub |

The browser never writes game tables directly. Every action (hunt, equip, attack the boss…) is a Postgres
function in `supabase/migrations/` that checks the rules on the server, so editing requests cannot cheat.

```
src/
  App.svelte              layout and tabs
  lib/game.svelte.ts      client state, realtime, and every action
  lib/patchnotes.ts       the in-game "What's new" entries
  components/             screens (Adventure, Hero, Boss, Chat, …)
supabase/migrations/
  0001_stage1.sql         tables, security rules, game logic
  0002_content.sql        zones, monsters, items, loot, boss (tune numbers here)
```

## First-time Supabase setup

1. In the Supabase dashboard open **SQL Editor**, paste all of `supabase/migrations/0001_stage1.sql`, run it,
   then do the same with `0002_content.sql`.
2. **Authentication → Sign In / Providers**: turn on **Allow anonymous sign-ins** (for "Play as guest").
   Email is on by default.
3. **Authentication → URL Configuration**: set **Site URL** to your live address (for example
   `https://thornvale.pages.dev`) and add `http://localhost:5173` under Redirect URLs.
4. **Project Settings → API Keys**: copy the **Project URL** and the **Publishable key** (`sb_publishable_…`;
   older projects call it the **anon public** key). These two are safe in the browser. Never use the
   **Secret** / `service_role` key in this app.

## Run locally

```bash
npm install
cp .env.example .env.local   # then paste your Project URL and anon key
npm run dev                  # http://localhost:5173
```

Optional fully-local backend (needs Docker): `npx supabase start`, then use the URL and anon key it prints.

## Tests

Server tests play the game through the same RPCs the client calls, with no UI, against a throwaway
copy of the database:

```bash
npm run test:db          # needs Docker: starts Postgres, applies every migration, runs tests/db
npm run test:db -- fight # only test files whose name contains "fight"
KEEP_DB=1 npm run test:db   # keep the database for faster re-runs (only new migrations are applied)
npm test                 # client unit tests in tests/unit (no Docker)
```

A test makes players with `Player.create('Name')`, calls RPCs with `player.call('start_fight', { p_monster: 'thornrat' })`
and checks the JSON that comes back (see `tests/db/helpers.mjs`). Each test runs in a transaction that is
rolled back, and the random seed is fixed, so fights play out the same way every run.

## Log lines and error messages (codes)

Since v0.17.8 every fight log line and every server error carries a code and its values, next to the
English text that older clients still read:

- log line: `{"t": 3, "w": "hero", "x": "You strike for 14.", "k": "l_hit", "p": ["You strike", 14, ...]}`
- error: message `Not enough gold`, DETAIL `{"k": "e_not_enough_gold", "p": []}` (PostgREST sends it as `details`)

The client renders text from the code (`src/lib/textcodes.ts` + the generated `src/lib/textcodes.json`), so
the same line can be shown in another language: translate the template (e.g. `{0} (lv {1}) rises before you.`)
in `ru.json`. Tests can check codes and values instead of matching sentences.

When you add a log line or an error in SQL, give it a code:

```sql
b.log := b.log || public.log_ev(b.turn, 'hero', 'l_my_new_line', jsonb_build_array(dmg), format('You do a thing for %s.', dmg));
raise exception 'Need level %', lvl using detail = public.err_ev('e_need_level_x', jsonb_build_array(lvl));
```

then run `KEEP_DB=1 npm run test:db` and `node scripts/textcodes.mjs` to add the template to the catalog.
`tests/db/textcodes.test.mjs` fails if a line or error has no code, or a code is missing from the catalog.
`node scripts/textcodes.mjs --migrate <number>` writes a migration that adds codes to every plain one it finds.

## Releasing an update

1. Work on a branch, open a pull request. Cloudflare builds a preview link for it.
2. Bump `version` in `package.json`, add an entry to `src/lib/patchnotes.ts` and `CHANGELOG.md`.
3. If the database changed, add a new numbered file in `supabase/migrations/`, run `npm run test:db`, and run
   the file in the SQL Editor before merging.
4. Merge to `main`. Cloudflare deploys it, and players see "What's new" on their next visit.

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

## Translations

English is the source text. At build time `scripts/i18n-preprocess.js` wraps the text in every component
(and labels, toasts and confirms in scripts and `src/lib/*.ts`) in `__t()`, which looks it up in the chosen
language's dictionary (keyed by the English text, `{0}` `{1}` for values). Untranslated text falls back to English.

Since v0.19.2 languages and translations live in the database (`languages`, `translations`, migration 0131) and
admins edit them in the admin panel's **Localization** tab. The build writes `/i18n-catalog.json` (every interface
text and text code, from `scripts/i18n-catalog.mjs`); the tab adds the names and descriptions from the data tables
(`admin_tr_content()`) and shows what is missing or outdated per category. Players get a language's dictionary
from `tr_dict()` (cached in localStorage); names in server answers are translated as they arrive
(`translateData` in `src/lib/i18n/index.svelte.ts`).

- Interface text needs nothing extra: new text shows up in the Localization tab as Missing after the next deploy.
- Constant tables of labels are wrapped in `trObj(...)`; the catalog reads their values too.
- A component with `<!-- i18n:skip -->` on its first line is left alone; elements with `data-noi18n` too.
- The game mounts only after the language's dictionary has loaded (`src/main.ts`), so labels built when a module
  loads (`trObj` tables, constant lists) are already translated.
- Literals in scripts are wrapped when they read like text (a sentence, or words next to a space such as
  `{0} armor`); strings compared in code (`===`, `case`, `includes`...) and ids are not. Never compare a shown text
  in code: compare the id or state behind it (`scripts/i18n-leftovers.mjs` lists prose left unwrapped).
- Counts: `${n} turn${n === 1 ? '' : 's'}` and `n === 1 ? 'land' : 'lands'` become `__t.w(n, 'turn', 'turns')`, translated
  under the key `turn|turns` with the language's own plural forms (as `plural()`); prefer writing them that way.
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
