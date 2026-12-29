# Tasks

State on 29 December 2026. "done" names the version that holds it: tested, in the pull request of that round.
"open" is free to take. Effort and priority are explained in [README.md](README.md).

## Trades, items and gold

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| ECO-01 | A piece is sold, sent, stored or taken apart exactly once | P0 | S | done, v0.39.6 |
| ECO-02 | Time away is paid exactly once | P0 | XS | done, v0.39.6 |
| ECO-03 | Stat and web points are spent exactly once | P0 | S | done, v0.39.6 |
| ECO-04 | Runes stay with one owner | P0 | S | done, v0.39.6 |
| ECO-05 | A trade closes only with everything both sides offered | P1 | S | done, v0.39.6 |
| ECO-06 | Gold of open guild orders comes back when a guild ends | P1 | XS | done, v0.39.6 |
| ECO-07 | Medicine past the belt is neither paid for nor lost | P2 | S | done, v0.39.6 |
| ECO-08 | A trade closes only on the offer both sides have seen | P2 | S | done, v0.39.6 |
| ECO-09 | Materials of a ship that is broken up are not lost | P2 | XS | done, v0.39.6 |
| ECO-10 | Should trade cargo travel by letter? | P3 | XS | owner decides |
| ECO-11 | New columns of `inventory` cannot stop parcels and listings | P3 | S | done, v0.39.6 |

## Database

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| DB-01 | The state of a hero is built once | P0 | M | done, v0.39.7 |
| DB-02 | Group Auto-Battle no longer holds up players or the minute job | P0 | S | done, v0.39.7 |
| DB-03 | A light heartbeat | P1 | XS | done, v0.39.7 |
| DB-04 | Crowded places: sixty heroes and the true number | P1 | S | done, v0.39.7 |
| DB-05 | Finished duels are cleared | P1 | XS | done, v0.39.7 |
| DB-06 | Old rows are cleared once an hour | P1 | S | done, v0.39.7 |
| DB-07 | One bad row cannot stop the background work | P1 | XS | done, v0.39.7 |
| DB-08 | Backups: `scripts/backup.mjs`; somebody has to run it | P0 | S | done, v0.39.7; owner runs it |
| DB-09 | Send only the parts of the state that changed | P2 | M | done, v0.41.6 |
| DB-10 | 12.8 MB of world tables for each new device | P3 | L | eased by PERF-07; since v0.41.6 they come from the website's hosting, not from the server |
| DB-11 | Failing background work is shown to the admins | P2 | S | done, v0.39.7 |
| DB-12 | Missing indexes | P4 | XS | done, v0.39.7 |
| DB-13 | Two buyers at the same moment: lock order | P4 | S | done, v0.39.6 (the call is asked again) |

## Client

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| CLI-01 | A bad line at the start no longer looks like "no hero" | P1 | S | done, v0.39.8 |
| CLI-02 | Accept in a trade means the offer on the screen | P1 | S | done, v0.39.8 |
| CLI-03 | A fight whose last answer was lost ends | P1 | S | done, v0.39.8 |
| CLI-04 | Crashes reach the admin panel | P1 | M | done, v0.39.8 |
| CLI-05 | A stalled answer is given up and asked again | P2 | S | done, v0.39.8 |
| CLI-06 | Letters with a wrong device clock | P2 | XS | done, v0.39.8 |
| CLI-07 | A failed reload keeps the data that is there | P2 | S | done, v0.39.8 |
| CLI-08 | A new hero hears personal news at once | P2 | XS | done, v0.39.8 |
| CLI-09 | The game runs without browser storage | P2 | S | done, v0.39.8 |
| CLI-10 | Log out: this device only, also offline | P2 | S | done, v0.39.8 |
| CLI-11 | Chat rooms come back after an error | P2 | XS | done, v0.39.8 |
| CLI-12 | Readable errors, a login that ran out is renewed | P2 | S | done, v0.39.8 |
| CLI-13 | Windows whose file is missing say so | P2 | S | done, v0.39.8 |
| CLI-14-16 | Heartbeat, sieges and login after an error | P3 | XS | done, v0.39.8 |
| CLI-17 | Very old tabs are asked to reload | P3 | S | done, v0.39.8 |
| CLI-18-20 | Late market answers, windows outside the safety net, small ones | P3 | S | done, v0.39.8 |

## Checks

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| QA-01 | Checks on every pull request (GitHub Actions) | P1 | S | done with v0.39.8; the owner makes them required |
| QA-02 | Server tests side by side: 13 minutes down to under 4 | P1 | S | done with v0.39.8 |
| QA-03 | `migration_log`, release bundle and fingerprint | P1 | S | done, tools with v0.39.8, table with 0307 |
| QA-04 | Tests for sixty-odd player functions that had none; the rest is listed in `tests/db/untested.json` | P2 | M | done with v0.39.8, the list only shrinks |
| QA-05 | A smoke test in a real browser | P2 | S | done with v0.39.8 |
| QA-06 | Two tests that failed by chance | P2 | XS | done with v0.39.8 |
| QA-08 | A local backend with one command, docs that are true | P2 | S | done with v0.39.8 |
| QA-09, 10, 12 | Edited migrations are noticed, Node version pinned, two static checks | P3 | XS | done with v0.39.8 |
| QA-11 | Test on the same Postgres version as the hosted databases | P3 | S | the tests run on 15.8; all migrations and five journeys also ran on 17.12 (`npm run db:local`); the hosted test database has 17.12, the live one is to be looked up |
| QA-13 | Unit tests for risky client logic | P3 | M | mostly done, v0.42.5 (heartbeat, trade window, start, words, comparisons, saved sets, search, step card); open: chat, map |

## Architecture

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| ARCH-01 | Checks run by themselves | P1 | S | done with v0.39.8 |
| ARCH-02 | `npm run sql:current` writes the server as it is today | P1 | S | done with v0.39.8 |
| ARCH-03, 04 | Failed requests are not taken for missing content | P2 | S | done, v0.39.8 |
| ARCH-05 | Fight functions grew in layers: flatten before the next class | P2 | M | eased, v0.42.5: a blow is worked out in one pass, the class is asked once in front; the layers that are left cost nothing |
| ARCH-06 | One action wrapper instead of twelve | P2 | M | done, v0.42.5; the trade window keeps its own, because a refusal stands inside the window |
| ARCH-07 | Server functions that nothing calls | P3 | S | done, v0.42.5: ten more are gone; `pvp_ladder` stays until pages of v0.42.0 are gone |
| ARCH-08 | Timers follow the clock of the server | P2 | S | done, v0.39.8 |
| ARCH-09, 10 | Client formulas and calls are compared with the server by tests | P2 | S | done with v0.39.8 |
| ARCH-11, 12 | Split `game.svelte.ts` and `types.ts`, two import cycles | P3 | M | open; the import cycles are three now, each inside functions only, so no order of loading can break them |
| ARCH-13, 15 | Dead client code, outdated docs | P3 | S | done, v0.39.8 |
| ARCH-14 | One translation generator instead of 99 copies | P3 | S | done, v0.42.5: 100 old folders are gone, `npm run l10n` writes all texts |
| ARCH-16 | Split `WorldMap.svelte` when the map changes next | P4 | L | open |

## Speed

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| PERF-01, 02 | Screens are loaded when opened; a release changes few files | P1 | M | done, v0.40.1 |
| PERF-03 | Timer bars do not repaint the page | P1 | XS | done, v0.39.8; last one v0.40.1 |
| PERF-04 to 06 | Map pictures, old tabs, service worker and icons | P2 | S | done, v0.39.8 |
| PERF-07 | World tables stay when a translation is corrected | P2 | M | done, v0.40.1 |
| PERF-08 | Map shapes are kept on the device | P3 | M | done, v0.40.1 |
| PERF-09, 10 | Old patch notes and server phrases on demand | P3 | S | done, v0.40.1 |

## Access and conduct

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| SEC-01, 11 | Each player reads their own hero and guild, not others' | P1 | S | done, v0.39.9 |
| SEC-02 | The weather is worked out once for everybody | P1 | S | done, v0.39.7 |
| SEC-03 | Limits for every kind of writing call | P2 | M | done, v0.39.9 |
| SEC-04, 08 | Requests to other players and letters follow the rules of the chat | P2 | S | done, v0.39.9 |
| SEC-05 | Links from e-mails ask before they change the account | P2 | S | done, v0.39.8 |
| SEC-06 | Live news comes from the server only | P2 | M | done, v0.39.9 |
| SEC-07 | New functions are closed until opened | P2 | S | done, v0.39.9 |
| SEC-09 | Log in by name: fairer limits | P2 | S | done, v0.39.9 |
| SEC-10 | Security headers; the content policy only reports at first | P2 | S | done, v0.39.9 |
| SEC-12 | Settings for guests and sign-ups | P3 | S | owner, steps in RELEASES.md |
| SEC-13 | Small hardening | P4 | XS | done, v0.39.9 |

## Product

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| PROD-01 | Isle quests are settled when a hero sails | P1 | S | done, v0.40.0 |
| PROD-02 | Classes can be learned after the isle | P1 | S | done, v0.40.0 |
| PROD-03 | Privacy page, terms, deleting an account, taking the data along | P1 before launch | M | done, v0.40.2; the owner fills in name, contact and minimum age |
| PROD-04, 05, 15 | Guests save their hero, crashes, password after the e-mail | P1 | S | done, v0.39.8 |
| PROD-06 | Numbers for the owner: return, story, gold | P1 | S | done, v0.40.0 |
| PROD-07 | Journal in two parts, "While you were away" | P1 | M | done, v0.40.0 |
| PROD-08 | Ten isle quests nobody could finish | P2 | S | done, v0.40.0 |
| PROD-09 | The Briar King fits those who fight him | P2 | S | done, v0.40.0 |
| PROD-10, 11 | Next step after level 30, wrong guide lines | P2 | S | done, v0.40.0 |
| PROD-12, 13 | A way to reach us, a picture for shared links | P2 | XS | done, v0.40.0 |
| PROD-14 | A call for help reaches party, guild and friends | P2 | S | done, v0.40.0 |
| PROD-16 | Court tasks show in the quest log | P2 | S | done, v0.40.0 |
| PROD-17, 18 | A question before selling good pieces, forests for tier 15 | P3 | S | done, v0.40.0 |
| O-02 | How far the first quests of each side are | idea | XS | done, v0.40.0 |
| O-01, O-03 to O-12 | Ideas (shorter first walk, push news, achievements, gear sets...) | idea | S to L | owner chooses |

## Screens and accessibility

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| UX-01 | Your own health stays in sight on phones | P1 | S | done, v0.40.3 |
| UX-02 | The steward's next step in every language | P1 | XS | done, v0.40.3 |
| UX-03 | Screen readers hear the fight and its end | P1 | S | done, v0.40.3 |
| UX-04, 05 | Keyboard focus in fights and windows | P2 | M | done, v0.40.3 |
| UX-06 | Browser Back closes a window | P2 | S | done, v0.40.3 |
| UX-07 | Cards do not cover the chat | P2 | XS | done, v0.40.3 |
| UX-08 | The hero's name on narrow phones | P2 | S | done, v0.40.3 |
| UX-09, 10 | Cut answers, broken words | P2 | XS | done, v0.40.3 |
| UX-11, 12 | Questions before losing something, clear buttons | P2 | XS | done, v0.40.3 |
| UX-13 | The end of a fight in sight | P2 | S | done, v0.40.3 |
| UX-14 | City buildings open in sight | P2 | S | done, v0.40.3 |
| UX-15, 16 | Race picker and the World button | P2 | XS | done, v0.40.3 |
| UX-17, 18 | Text boxes, the language mark | P2 | XS | done, v0.40.3 |
| UX-19 | Duels on phones like other fights | P2 | M | done, v0.40.3 |
| UX-20 | Trades on phones: both offers first | P2 | S | done, v0.40.3 |
| UX-21, 22 | Larger touch targets, announcements | P2 | XS | done, v0.40.3 |
| UX-23 to 29 | Contrast, small numbers, smaller things | P3 | S | done, v0.40.3 |
| UX-30 | Party fights: tighter rows on a 360 px phone | P3 | S | done, v0.42.1 |
| UX-31 | Duels: keep the keyboard focus when the skill bar changes | P3 | XS | done, v0.42.1: the buttons of a duel stay where they are while the other one moves |
| UX-32 | Windows that open by themselves wait until a fight is over | P2 | XS | done, v0.40.4 |

# Second audit (24 December 2026, evening)

## Sea and travel

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| SEA-01 | A planned road counts passages and writs before it begins, and a road that cannot go on ends where the hero stands | P0 | S | done, v0.40.5 |
| SEA-02 | A ship is only towed to a far port that it can leave again; heroes always come to a home port | P1 | S | done, v0.40.5 |
| SEA-03 | From the far lands and their ports there is always a passage home | P1 | S | done, v0.40.5 |
| SEA-04 | A ship whose hull no longer sails can be towed from where it lies at anchor | P1 | S | done, v0.40.5 |
| SEA-05 | A guest in open water can leave by a fishing boat | P1 | XS | done, v0.40.5 |
| SEA-06 | The hold stays shut during a battle | P2 | XS | done, v0.40.5 |
| SEA-07 | A guest who has been away for a day does not hold a ship back and comes to the port with it | P2 | S | done, v0.40.5 |
| SEA-08 | The end of a sea battle opens by itself, also when its window was put away | P2 | XS | done, v0.40.5 |
| SEA-09 | The hold says to whom loaded goods belong | P3 | XS | done, v0.40.5 |
| SEA-10 | Everybody aboard sees at once who comes and who goes | P3 | XS | done, v0.40.5 |
| SEA-11 | A fishing boat that is sent back returns its gold | P4 | XS | done, v0.40.5 |

## Guilds and sieges

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| GLD-01 | Gold set aside for a guild order is counted once | P0 | S | done, v0.40.6 |
| GLD-02 | A guild has a leader at all times; guilds without one got one | P1 | S | done, v0.40.6 |
| GLD-03 | A land earns the same however often it is brought up to date | P1 | S | done, v0.40.6 |
| GLD-04 | A siege moves on by itself, each one saved alone; a strike changes the walls on every screen without a new list | P1 | M | done, v0.40.6 |
| GLD-05 | Lists of lands only read; the minute brings lands up to date; takings and stores are no news | P2 | M | done, v0.40.6; the slimmer list v0.43.0 |
| GLD-06 | An invite to a guild reaches the hero wherever they are and waits on the Guild page for a day | P2 | S | done, v0.40.6 |
| GLD-07 | A guild in a siege cannot be disbanded, and its last member cannot leave | P2 | S | done, v0.40.6 |
| GLD-08 | Walls, own strike and the way are told before a siege is paid for; ruler's land and guild land have their own texts | P2 | M | done, v0.40.6 |
| GLD-09 | On a phone the siege card stands on top of the open panel, its button first | P2 | S | done, v0.40.6 |
| GLD-10 | A land just taken leads to the treasury and the buildings; lands on the Guild page open on the map | P2 | S | done, v0.40.6 |
| GLD-11 | Texts on sieges, the city till and turns say what is so | P3 | S | done, v0.40.6 |
| GLD-12 | Battles that are due start one by one, each saved by itself; the call of a player moves only the siege of the land they stand in | P3 | S | done, v0.40.6 |
| SRV-02 | A place can go while guilds and heroes still name it | P2 | XS | done, v0.40.6 |
| SRV-06 | A guild's storehouse is seen by its members | P3 | XS | done, v0.40.6 |
| SRV-08 | The list of other guilds is read in one go (diplomacy part) | P4 | S | done, v0.40.6 |

## Items, money and server

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| SRV-01 | The stake of a party fight binds the two who agreed to it, and nobody else | P1 | S | done, v0.40.7 |
| SRV-03 | The record of a batch is written by the batch itself, and an account keeps a bounded number of them | P2 | XS | done, v0.40.7 |
| SRV-04 | Questions wait for no action and have a bounded number of seats per account | P2 | S | done, v0.40.7 |
| SRV-05 | Parcels of a post that is torn down move to the nearest city | P3 | S | done, v0.40.7 |
| SRV-07 | The duel ladder reads each duellist once | P3 | XS | done, v0.40.7 |
| SRV-08 | The mailbox reads the list of posts once (mailbox part) | P4 | S | done, v0.40.7 |
| SRV-09 | Helpers that work with any hero are for the server alone | P4 | XS | done, v0.40.7 |
| SRV-10 | Twenty helpers nothing called are gone | P4 | S | done, v0.40.7 |
| CRF-01 | "Possible upgrades" counts every line of a piece and keeps it when in doubt | P1 | S | done, v0.40.7 |
| CRF-02 | What a tool saves is a bounded share of the gold paid | P2 | XS | done, v0.40.7 |
| CRF-03 | Belts and mounts are compared by what they are for | P2 | XS | done, v0.40.7 |
| CRF-04 | Bag, card and auction house compare with the same worn piece and name it | P2 | S | done, v0.40.7 |
| CRF-05 | The bench shows the pieces it made, with make and bonuses | P2 | S | done, v0.40.7 |
| CRF-06 | The price form of the auction is in view after the tap | P2 | XS | done, v0.40.7 |
| CRF-07 | A reforge and a vault answer to what the screen showed | P3 | XS | done, v0.40.7 |
| CRF-08 | What is made of wood comes apart into wood | P3 | XS | done, v0.40.7 |
| BRW-01 | A login keeps its time on any clock, and a busy login server does not end it | P1 | S | done, v0.40.7 |
| BRW-05 | The name form does not wait for the world; the loading shows how far it is | P2 | S | done, v0.40.7 |
| BRW-06 | A full browser storage does not stop the game | P3 | XS | done, v0.40.7 |

## Fights in a party

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| FGT-01, FGT-07, NEW-01 | A defeat is told once, costs once and says where the hero wakes; a fallen member stays with the fight of the party | P1 | M | done, v0.40.8 |
| FGT-02 | Healing power counts for every heal and shield given to others | P1 | S | done, v0.40.8 |
| FGT-03 | A hero who is away holds the others up for two turns at most; an unattended party fight ends by itself | P1 | M | done, v0.40.8 |
| FGT-04, FGT-05 | Party tiles with whole names; the worst off first in a big party; a tap aims the help | P2 | M | done, v0.40.8 |
| FGT-06, LOK-03 | On a PC the main buttons are always in the window and the log stands beside the fight | P1 | S | done, v0.40.8 |
| FGT-08, FGT-11, FGT-12 | A late click never acts in the next turn; texts and lock order of party fights | P3 | S | done, v0.40.8 |
| FGT-09, FGT-10, LOK-04 | The picture shows the coming attack and the distance in full, and the whole party | P2 | S | done, v0.40.8 |
| LOK-07 (fight), BRW-03 | Skill names are not broken inside a word; one meaning for every style class of the fight | P3 | XS | done, v0.40.8 |

## First hours

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| NEW-02 | The card tells a wounded hero what helps where they stand: rest by day, a bandage or the way home in the dark | P1 | S | done, v0.40.9 |
| NEW-03 | A quest that can be taken now comes before a wait for a level | P1 | XS | done, v0.40.9 |
| NEW-04 | From level 6 the card leads to the tasks of the court while the story waits; two bounties per capital for its hunting ground | P1 | S | done, v0.40.9 |
| NEW-05 | A steward's quest that ends in another land is handed in from the quest log; the texts say what can be done on the road (the borrowed pony is not built) | P1 | M | done, v0.40.9 |
| NEW-06 | The story on the isle introduces Auto-Battle once it is unlocked | P2 | XS | done, v0.40.9 |
| NEW-07 | With points to spend the skill tree is on the screen at once; the card names them from three points on, at any level | P2 | XS | done, v0.40.9 |
| NEW-08 | Whoever was carried home in the dark while away reads it on return, and the game opens on the map | P2 | XS | done, v0.40.9 |
| NEW-09 | After a defeat the card names what would help before the next try | P2 | S | done, v0.40.9 |
| NEW-10 | The list of classes begins with four that suit a first hero; all stay choosable | P2 | XS | done, v0.40.9 |
| NEW-11 | Small lines of the first hours say what is true (the line on the Guild page belongs to the guild part) | P3 | XS | done, v0.40.9 |
| NEW-12 | Heroes without a side walk the isle's roads in half the time, and every place that shows a time says so | P3 | XS | done, v0.40.9 |
| LOK-01 | The button of a story scene is always on the screen of a phone | P1 | XS | done, v0.40.9 |
| LOK-02 | On arrival at a hunting ground or a dungeon floor a phone shows the first Fight button (on 360x740 only with the card folded); the paintings keep their size | P1 | S | done, v0.40.9 |
| BRW-02 | Guests on an iPhone are asked to save their hero before they add the game to the home screen | P1 | S | done, v0.40.9 |

## Look and browsers

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| LOK-05 | Links, checkboxes, sliders and scroll bars have the colours of the game on every screen | P2 | XS | done, v0.41.0 |
| LOK-06 | A number stands once beside its word (unit test over every component); signs and spaces in three texts are right | P2 | XS | done, v0.41.0 |
| LOK-07 | A skill tile shows the whole name and unbroken numbers at 360 px and with the Biggest text; equipped has one sign in the list | P2 | S | done, v0.41.0 (Skills screen) |
| LOK-08 | One TradeRow for grocer, market, shops, apothecary, stables and embassy; requirements stand once | P2 | M | done, v0.41.0 |
| LOK-09 | Kitchen and Junk Dealer have no list that scrolls inside the page on a phone | P2 | XS | done, v0.41.0 |
| LOK-10 | One look for what is chosen: .chip.on and --chosen | P3 | S | done, v0.41.0 |
| LOK-11 | Rows of a list have plain buttons; gold is the one action or something ready to hand in | P3 | XS | done, v0.42.1 |
| LOK-12 | h4 and h5 have one style | P3 | XS | done, v0.41.0 |
| LOK-13 | One Window for fifteen windows; it hangs on the page and holds ✕, tabs and foot in place | P3 | M | done, v0.41.0; left as they are: hero look, conversations, choosers, fights, trade |
| LOK-14 | Horses stand in the frame of items | P3 | S | done, v0.42.4: paintings of horses, carts and beasts |
| LOK-15 | num(n) for numbers that pass a thousand; header figures of 12 px; small gaps and contrasts | P4 | S | done, v0.42.3 (header buttons of 40 px); open: the grip of a sheet, double ids of patterns |
| BRW-04 | The ⓘ opens its card in browsers without popovers | P2 | S | done, v0.41.0 |
| BRW-07 | Skill tiles go to one column where two do not fit | P3 | XS | done, v0.41.0 |
| BRW-08 | Scroll bars are dark in Firefox too | P4 | XS | done, v0.41.0 |

## Left open by the second audit

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| NXT-01 | The lands of one minute are brought up to date in one transaction; one by one would be calmer with hundreds of lands | P3 | S | done, v0.42.5: each land is saved by itself |
| NXT-02 | Joining a guild in the moment its last member leaves ends in a plain error text | P4 | XS | done, v0.43.0 |
| NXT-03 | The test of the server calls in the client does not see calls that go through a helper | P3 | XS | done, v0.42.5 |
| NXT-04 | A tow and a departure could wait for guests who are still in a fight | P3 | XS | done, v0.43.0 |
| NXT-05 | On 360x740 the cards of four classes reach under the bar at the bottom | P3 | XS | done, v0.42.1: the card of a class is one line on a phone |
| NXT-06 | The picture of a settlement sends more than its screen needs | P3 | S | done, v0.43.0 |
| NXT-07 | The Russian guide still tells the old siege rules | P4 | S | open |
| NXT-08 | The road time in the side picker is not counted again after a choice | P4 | XS | done, v0.41.8 |
| NXT-09 | A borrowed pony for the first long road | P3 | S | done, v0.41.8: the crown's post until level 15 |
| NXT-10 | Owner's choice: an officer steps in for a leader who is long away; siege length for guilds of one to five; what others see of a settlement; the price of ferries for heroes without a ship; the upper end of tool savings | P2 | S | waits for the owner |

# Third pass (27 and 28 December 2026)

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| LOAD-01 | A request reads each thing about a hero once | P0 | M | done, v0.41.7 |
| LOAD-02 | Test heroes move with the heartbeats of the players, not by a job of their own | P0 | M | done, v0.41.7 |
| LOAD-03 | A group whose heroes are all away is worked out in blocks | P0 | L | done, v0.41.7 |
| LOAD-04 | Old reports, journal lines and finished wars make room | P1 | S | done, v0.41.7; three lines by hand give the room back (../RELEASES.md) |
| LOAD-05 | The page of the economy works out all prices of a land at once; with hundreds of guild lands it grows with the square | P3 | M | done, v0.43.0 |
| LOAD-06 | Names and descriptions of the world in two files: a new device waits for the names only | P3 | S | not built: measured, it saves about 0.7 MB once for a new Ukrainian device and nothing in English, for changes in many places |
| PLAY-01 | The court counts every fight and offers what can be done | P1 | S | done, v0.41.8 |
| PLAY-02 | Something to do close by: boards, places to gather, a second hunting place | P1 | M | done, v0.41.8 |
| PLAY-03 | A reason to come back: the Day's Embers, the King's Night | P1 | M | done, v0.41.9 |
| PLAY-04 | Where the people are, ladders, a story for levels 31 to 70, titles, things shown in the chat, saved sets, wanted goods | P1 | L | done, v0.42.2 (story, Hall of Names, feats and titles, saved sets) and v0.42.3 (wanted goods, things in the chat) |
| VIEW-01 | Shared parts for every screen, contrast, keyboard, names for screen readers | P1 | M | done, v0.42.0 |
| VIEW-02 | The screens themselves rebuilt from these parts | P1 | L | done, v0.42.1 to v0.42.3; left as they are: sieges, battles at sea, the map |
| VIEW-03 | Fights, party fights and duels on small phones (with UX-30, UX-31) | P1 | M | done, v0.42.1 |
| VIEW-04 | About twenty places write a message on the screen that no timer takes away | P2 | XS | done, v0.42.3 |
| VIEW-05 | "Ти" and "ви" are mixed in about 3,900 Ukrainian texts | P3 | L | done, v0.42.7 |
| PIC-01 | Monsters, heroes, companions and cities with pictures that show what they are | P1 | L | done, v0.42.4 |
| PIC-02 | Portraits for the three newest classes (Deathless, Tidecaller, Unwritten) and backdrops for the trees of their six paths: until then a sign and the shared backdrop | P3 | M | open |
| TEST-01 | The golden comparison, tests at another moment, faster suite | P1 | M | done, v0.42.0 |
| TEST-02 | 28 functions of the admin panel and four of the players have no test (`tests/db/untested.json`) | P3 | M | done, v0.42.5: `untested.json` is empty |
| KNOWN-01 | Rare things come in clusters in worked-out fights: on average as often as before, but several at once | P4 | S | open; 6 minutes was measured and not taken: it can double the processor time of groups that nobody watches |
| KNOWN-02 | A group whose gear breaks piece by piece at night is up to 75 minutes behind, and catches up when somebody comes back | P4 | S | open |

## Part two (28 December 2026)

| Id | What | Priority | Effort | State |
| --- | --- | --- | --- | --- |
| BLOW-01 | A blow is worked out in one pass, on Auto-Battle and in a duel too | P1 | L | done, v0.42.5 |
| BAL-01 | Duels of high heroes last five or six rounds | P1 | S | done, v0.42.5 |
| BAL-02 | Rulers from level 19 up are as strong as the creatures around them, a notice about one pays twelve wins | P1 | S | done, v0.42.5 |
| BAL-03 | 53 blessings strike as well | P2 | M | done, v0.42.5 |
| BAL-04 | The king of ordinary days follows what heroes really strike | P2 | S | done, v0.42.5 |
| BAL-05 | Measure the pay of dungeon guardians again, now that rulers are stronger | P3 | S | done, measured for v0.43.0: a repeat run pays 1.1 to 2.7 times ordinary fights per minute, nothing changed |
| GRP-01 | A Group Auto-Battle can be stopped and left at any moment without losing a fight, and goes on when its leader leaves | P1 | M | done, v0.42.5 |
| GRP-02 | A leader who is banned while hours of a dungeon group are open can only be taken out by the others leaving | P4 | XS | done, v0.43.0 |
| STY-01 | In a kingdom of players the steward has no quests of the story's first part (1 to 15): whoever swears to one early goes on with the surveyor at level 31 | P3 | M | done, v0.43.0 |
| LAD-01 | A fight of Sunday night that is worked out on Monday counts for the week it took place in; fights in the hours between two visits over midnight on Sunday count in neither week | P4 | XS | done in part, v0.43.0: fights before the first visit of a week count; Sunday fights not yet worked out at the first minute of Monday still miss the last week's list |
| DEB-01 | A hero who comes back late with a debt gets half of returned gold taken by the bank, and the message names all of it | P4 | XS | done, v0.43.0 |
| SEE-01 | Nobody has looked at these in a browser yet: a siege, a battle at sea, the King's Night in play, a tablet | P2 | M | done: looked at, the faults repaired in v0.42.7 |
| UK-01 | The Ukrainian game says «ти» to the player everywhere | P2 | M | done, v0.42.7 (0353) |
