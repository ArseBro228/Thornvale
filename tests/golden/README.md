# The golden comparison

Does a change of the server change what players get? This tool makes two copies of the same small world, one with the
change and one without, and plays the same hours of the game on both, call by call: at the same frozen moment and with the
same dice. Whatever the server answers differently, or writes differently into a table, is a difference. So a rewrite for
speed can be proved to be only that, and a change of the rules shows all it touches.

```bash
npm run test:golden                              # what this branch has on top of main
npm run test:golden -- 0321                      # everything here after migration 0321, against the game at 0321
npm run test:golden -- 0321 0321,my.sql          # only this file, on top of 0321
npm run test:golden -- 0321,old.sql 0321,new.sql # two ways to do the same thing
npm run test:golden -- FOLDER1 FOLDER2           # two folders of migrations, or two data folders of stopped Postgres servers
```

The two words are the side **before** and the side **after** (left out: main, and this folder). It needs Docker and a C
compiler, and takes a few minutes. It ends with 0 when there is no difference that is not allowed, with 1 when there is one,
and with 2 when the comparison itself could not be made.

| Option | |
| --- | --- |
| `--only fights,sea` | only these scenarios; `--list` names all of them |
| `--most 100` | show more kinds of differences (40) |
| `--allow FILE` | another list of allowed differences than `allowed.mjs` |
| `--dice 0.42` | every roll of the dice gives this number. For a change that rolls more often or in another order: with real dice all that comes after the first extra roll is different |
| `--at 2027-01-01T23:00Z` | another moment (usually noon of the next Tuesday) |
| `--times` | how long each function took on both sides |
| `--jobs 2` | how many scenarios are played at once (1). With more it is done sooner, but group_auto may then find differences that are none: see the last lines here |
| `--refused` | show the calls that were refused on the side before: scenarios that no longer do what they should |

`GOLDEN_NAME` and `GOLDEN_PORT` are the name and the port of the container.

## Reading the result

```
✖ fights             850 steps (31 refused)      30 s   12 differences
...
  1. fights, step 212: Gmonk → fight_action({"p_action":"skill:flurry",…})
     hero.crit
       before: 0.0827
       after : 0.0927
       and 11 more like this (Gmonk, Gwarden)
```

Alike differences stand together, the first one with the call it came from. The first line is about rows the change itself
wrote before anybody played ("the change itself"). A difference that is meant belongs in [allowed.mjs](allowed.mjs), with
the reason; the tool says which of the rules it did not need. "Functions that did not run" are changed ones no scenario
touches: the comparison says nothing about them.

When two rows only have other numbers (an extra row was written before them), they count as the same row.

## How it works

- `world.mjs` makes about fifty heroes, each in a situation of its own, two guilds, a siege, letters, lots. It is made with
  the code before the change, because on the live server the heroes are there before the change comes, too.
- `scenarios.mjs` is what is played. Every scenario begins on fresh copies of both databases, so none depends on another one.
  What the player does next follows from the answer before the change. To add one, write a function and put it on the list
  at the end of the file.
- `scripts/lib/clock.c` is loaded into the Postgres server (it is built when the tool starts) and answers for the clock and
  the random numbers. Time only goes by when a scenario says so.
- `compare.mjs` compares, `play.mjs` does one step on both sides, `server.mjs` is the server and a player's hand.

Good to know: the clock stands still inside a call, so a function that stops "after 2 seconds" never does; a call that hangs
is stopped after five minutes and counts as refused. Small SQL functions may be built into the query that calls them, and then
do not count as having run.

Some functions roll dice for rows they have not sorted (which piece wears out, whom the monster hits). Then the order in which
Postgres happens to find the rows decides, and that depends on where it had room for them. The server is set up so that this is
the same on both sides, as long as nothing else plays on it. If a difference looks like that, compare the side before with
itself: `npm run test:golden -- 0321 0321 --only group_auto` must find nothing.
