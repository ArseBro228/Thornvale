# Thornvale patch notes

Every release gets an entry here and in `src/lib/patchnotes.ts` (which powers the in-game "What's new" window).

## v0.45.7 — The Keepers Decide (2026-12-31)

- The keepers now choose for each exclusive piece whether it can be reforged and whether the smith can upgrade it. Its card says which.
- (Developers) Migration `0393_forge_rules.sql`: `forge.reforge` and `forge.upgrade` of a design; a reforged exclusive piece is a template `forge~<n>~<level>`.

## v0.45.6 — Three at Night (2026-12-31)

- The storyteller of the night the rivers came back speaks Ukrainian now, too, for everybody who plays in Ukrainian.
- After the moving map, the whole story stands in a window as a text, to read at your own pace. Whoever skips the pictures gets there at once, and it is in the guide under Chronicle as well.
- The night has its hour now: it happened at 3:00.
- (Developers) Migration `0392_three_at_night.sql` has Ukrainian texts only. Seven recordings by hand become `rivers-uk-1.mp3` to `-7.mp3` with `scripts/rivers/voice/recorded.py`. The text is `RiversTale.svelte`.

## v0.45.5 — A Voice in the Dark (2026-12-31)

- The night the rivers came back has a storyteller now. A deep voice reads it aloud in English, and the pictures wait for it. In every other language you read along.
- It sounds, too: wind over the dry land, one beat of the Heartstone, thorns that let go, water, the sea, and hammers at dawn.
- The button in the upper corner turns voice and sounds off, and the game remembers it. Want to hear it again? Guide, Chronicle, “Watch that night again”.
- (Developers) Migration `0391_voice_words.sql` has Ukrainian texts only. The voice is made by `scripts/rivers/voice/narrate.py`, the sounds by `src/lib/riverssound.ts` in the browser.

## v0.45.4 — The Night the Rivers Came Back (2026-12-31)

- The Heartstone under Ashcross beat once, and the rivers came back. At your first login a moving map shows how the old world became the new one, in about a minute. You can skip it and watch it again in the guide, under Chronicle.
- The main continent has grown by 150 lands. Around the capital of every kingdom lie 18 new ones of levels 6 to 13 with short roads of about 10 minutes, so a new hero has a home to grow up in. The other 42 lie along the borders. They have monsters, loot, bounties and places to gather of their own.
- Rivers run along every border and around the crater. In the middle of every border stands one great bridge that costs no extra time. A ford takes 20 minutes more on foot, straight through the water an hour more. The card of a land says which rivers are on your way.
- The world is wider. The far side of the continent is a longer journey than before, the ocean is bigger with 105 new waters, and the other continents and islands lie further out. Every land you know kept its places, monsters and owners and only moved.
- Hearthmoor Isle has four new lands of levels 3 to 6: Gull Meadows, Driftwood Shore, Cloudberry Moor and Beacon Hill.
- The world map is drawn in a new way: dark, like an old engraving, with hills, rivers and shores in place of bright colours and round shapes.
- Your steward has two new tasks about the rivers, from levels 8 and 10. Old Mag, Osric Harrow, Corwin Salt and Hobb Tanner on the isle have something to say about that night too.
- Whoever chooses a side is warned about Ashcross now: beyond its own hunting ground every land there is level 35 to 40, and anyone may attack you. You can still choose it.
- The Southern Pass is gone from the map. No road ever led there.
- (Developers) Migration `0390_rivers.sql`, written by `scripts/rivers/gen.ts` from a layout of points and roads. New columns `regions.bank`, `region_roads.crossing` and `region_roads.name`. It goes to the database before the site.
- (Developers) The waters come from `scripts/seagen.ts --write`, the old ones keep id and name. The scene at login is `src/lib/riversnight.ts`. See docs/DEVELOPMENT.md, "The rivers".

## v0.45.3 — The Hour It Happened (2026-12-30)

- “While you were away” and the News of the journal now say when a thing really happened. After hours of gathering every line used to say it was a few seconds ago. It counts for gathering and what the dark does to you there, Auto-Battle, journeys, crafting and ships.
- The news of your time away stands in the order it happened, the newest first. Lines from before this update keep the times they had.
- The line about the end of your gathering is translated as a whole again. Some of its endings came out half in English.
- (Developers) Migration `0389_true_times.sql`, functions only: `write_log()` stamps a line with `tv.log_at` or `play_now()`, `log_at(t)` says when the next lines happened. It goes to the database before the site.
- (Developers) `trServer()` reads several sentences run by run (`trSentences`), so that no template takes the end of one sentence for a value of its own.

## v0.45.2 — The Great Web (2026-12-30)

- A gift for everybody who plays already: the mount “Exclusive sorries for first players” is in your bag. It is the first piece of a new rarity, Secret. You can ride it from level 25 on: you travel 300% faster and have 27 more bag slots and 2,700 more resource capacity. It stays with your hero and cannot be sold or traded.
- The Thornweb is more than three times as big: over 4,100 nodes in place of 1,200. Behind every class lie seven new belts of land, with 235 new named nodes, great wheels, 16 more pairs of forks, new cursed, growing, combo and answer nodes and 17 new keystones.
- No node asks for a hero level any more, in the Thornweb and in the subclass trees. What is strong simply stands further out: a keystone behind the ring takes about 16 points to reach, one of the last sixteen on the very edge about 50.
- The 36 subclass trees grew from 96 to 142 nodes each. The crowns stand further apart, and the way to their keystones is longer. You have as many points as before in both trees.
- What your hero owns stays, as long as it still hangs together with your start. What does not is planted again as near as it goes, and the points that are left are free. Everybody gets 7 days of free resets and refunds.
- The class starts stand twice as far from each other, and the land behind each of them moved out with it.
- Seen from far away the small nodes are dots and the named ones stand out. On a phone a tap on the far tree goes there.
- Moving and zooming the trees is smooth, although they are so much bigger. A tree you drag and let go glides on, like the map.
- (Developers) The tree is painted on one canvas: `src/lib/treedraw.ts`, moved by `MapCam`.
- (Developers) Migration `0387_great_web.sql`, data only: the nodes are written by `scripts/greatweb.mjs`, the subclass trees grow in the migration, `pg_temp.regrow()` moves the heroes. The tree screen takes its sizes, fog and crowns from the nodes, so it draws the old tree too.
- (Developers) Migration `0388_first_players_gift.sql`: the rarity `secret`, which only the Free Forge gives, and the mount, a design of the Free Forge with one copy for every hero. Both migrations go to the database before the site.

## v0.45.1 — Powder for Sale (2026-12-30)

- Ammunition can change hands. Put arrows, bolts or shot from your ammunition slot into a trade with another hero, by the piece.
- The auction house sells ammunition too, on the Materials and ammunition side. You list it by the hundred and set the price for 100.
- The Junk Dealer now buys ammunition, for a sixth of what the Fletcher asks.
- Ammunition can be taken apart. In the ammunition slot, a bundle of arrows or bolts gives back logs of its tier and a bundle of shot gives back ore.
- Nobody can be handed or buy more ammunition than they can carry (the last hundred you buy may go a little over), and ammunition does not change hands in the middle of a fight.
- (Developers) Migration `0386_ammo_market.sql`: `resource_listings.ammo_id`, `auction_list_ammo()`, `ammo_dismantle()`, ammunition in the trade goods and in `junk_sell_bulk()`. It goes to the database before the site.

## v0.45.0 — Buckshot (2026-12-30)

- The blunderbuss now fires 5 pellets with every shot. Each deals its own damage and can turn critical on its own, and the fight log lists them all. Together they hit as hard as the one blow did before, on average, and a shot still uses one piece of ammunition.
- Against monsters with the unbreakable trait the blunderbuss now loses less of its shot, because each pellet is measured against the limit on its own.
- (Developers) Migration `0385_blunderbuss_pellets.sql`: `weapon_types.pellets`, `battle_shot()`, `pvp_shot()`, patches of the hit functions. It goes to the database before the site.

## v0.44.9 — Nobody Uninvited (2026-12-30)

- Fixed: a nameless companion could fight beside you although you had never hired one, and an Arcanist could get a Thornling without being a Rootcaller. Only a Ranger's wolf, a Rootcaller's Thornling, your hired companion and your summons fight for you now.
- Companion power no longer brings anybody by itself. Without a wolf or a Thornling it makes your hired companion hit harder (a Necromancer's stays with the summons), and it still adds a fifth of its value to your summons and machines.
- (Developers) Migration `0384_no_stray_companion.sql`: `hero_pets()` and `hired_pets()`. It goes to the database before the site.

## v0.44.8 — A Clearer Fight Log (2026-12-30)

- The fight log is redrawn. Every turn is a card of its own, with what your side dealt and what you lost at the top, and each line stands beside a sign that says who it is about: you, your companions or the foe. The foe's name heads its lines and is no longer repeated in each of them.
- The numbers that matter are set in colour: your damage in gold or in the colour of its element, damage you take in red, healing in green. Critical hits are larger, and warnings of a special move and combos stand out.
- Battle history in the Journal is easier to read: one row for each fight, marked with how it ended, and its report opens under it.
- (Developers) The layout is in `src/lib/battlelog.ts` and `BattleLog.svelte`. A new line that deals damage or heals gets a row in `FIGURES` to show its number. Migration `0383_fight_log_words.sql` is Ukrainian texts only.

## v0.44.6 — Hearts in Every Blow (2026-12-30)

- A heart in a weapon no longer strikes by chance. Every blow that lands now also deals a part of its damage with the heart's element: 4% with a two-handed weapon of the first tier up to 9% with one of the last (one-handed weapons 60% of that). On average it is as strong as before, without the luck.
- One blow in five still leaves the foe open for a combo, and in its own weather a heart deals twice as much. Weapons that already have a heart work this way too. In duels the heart's damage can no longer be dodged apart from the blow.
- Fixed: a hero with the Proofreader's Strike It Out perks and a heart in the weapon could get a second, nameless strike.
- (Developers) Migration `0381_heart_share.sql`: `heart_line()`, `heart_strike()`, `heart_strike_p()`, patches to `pvp_hit_v0170()` and `pvp_hit_v0185()`, every stored `strike:<element>` line divided by five. It goes to the database before the site.

## v0.44.5 — The Keepers' Anvil (2026-12-30)

- Exclusive gear from the keepers can now come in any shape the workshops make, with a temper and a heart.
- (Admins) The Free Forge has the anvil's choices: the shapes of the kind, each with its name, plus and minus (they replace the bare row of drawings), then the temper (a second stone for jewelry, a handle for a tool, a lining for a belt or a bag) and the heart. They change the numbers and lines as they do on a crafted piece.
- (Developers) Migration `0380_forge_shapes.sql`: `admin_forge_defaults()` takes `p_shape`, `shape`, `temper`, `heart` in `item_templates.forge`, `forge_recopy()`. It goes to the database before the site.

## v0.44.4 — The Keepers' True Measure (2026-12-30)

- Exclusive gear from the keepers now follows the game's own rules: its numbers, requirements and bonus lines grow with its rarity, item level and quality.
- (Admins) The Free Forge starts from the item as the game makes it: its own rarity, numbers, requirements and price. Changing rarity, item level or quality works them out again, with the bonus lines that rarity rolls (a button rolls new ones). A number you type stays. A quality can be chosen, and a design built on a piece above item level 70 can now be saved.
- (Developers) Migration `0379_forge_defaults.sql`: `admin_forge_defaults()`, and `quality`, `typed`, `rolled` in `item_templates.forge`. It goes to the database before the site.

## v0.44.3 — Gifts of the Keepers (2026-12-30)

- The keepers of Thornvale can now forge exclusive gear and give it to heroes: pieces with a name, numbers and colors of their own that are found nowhere else. A gift lands in your bag, with a line about it in your journal.
- An exclusive piece is marked ✦ Exclusive. Most are bound to their hero: they cannot be sold, traded, dropped or dismantled. They are not reforged either.
- (Admins) The panel has a new layout: a menu by task, a front page with what waits for someone, and a reworked hero screen and history.
- (Admins) The Free Forge: design a piece of gear on any weapon, armor, jewel, belt, bag, horse, tool or ammunition storage (name, rarity, numbers, extra lines, shape and colors), give it to chosen heroes, everyone online or everyone, take it back, put the design away. It costs nothing.
- (Developers) Migration `0378_free_forge.sql`: `item_templates.forge`, `forge_designs`, `forge_gifts`, `admin_forge_*`, `admin_dashboard()`. It goes to the database before the site.

## v0.44.2 — The Fletcher Stocks Up (2026-12-30)

- The Fletcher of every city now sells bolts and shot, at the same prices as arrows. Making them at the Ranged Workshop still costs less.
- The Fletcher also sells quivers, bolt pouches and shot bags up to level 70. The three highest tiers are still only made by hand.
- You now wear one ammunition storage at a time: a quiver, a bolt pouch or a shot bag. It raises the limit of its own kind; without it a kind holds 500.
- If you wore more than one, you keep the one that fits your weapon and the others are in your bag. No ammunition is lost.
- (Developers) Migration `0377_fletcher_ammo.sql`: the three storage places are the one place `holder`, and `shop_stock` gets bolts, shot and storages. It goes to the database before the site.

## v0.44.1 — Quivers and Pouches (2026-12-29)

- Quivers, bolt pouches and shot bags: a storage for each kind of ammunition, each with its own place in the ammunition slot. They come in all 18 tiers. You make them at the Ranged Workshop with Leatherworking, or buy them from other players at the auction house.
- Without one you carry up to 500 arrows, 500 bolts and 500 shot. A storage raises that to between 1,000 and 10,000, and helps while you shoot its kind: a quiver adds critical chance, a bolt pouch ignores more armor, a shot bag stuns more often.
- No ammunition you own is taken away. Over the limit you only cannot buy or make more.
- Every Artificer has been given a Scrap Leather Bolt Pouch.
- Ammunition has shorter names: the Quiver of Rough Arrows is now Rough Arrows, and bolts and shot lost their cases and pouches the same way.
- (Developers) Migration `0376_ammo_holders.sql`: item slot `holder`, equip places `holder_arrow`, `holder_bolt` and `holder_shot`, `item_templates.holds` and `perk`, and the carry limit `ammo_holds()` / `ammo_room_check()`. It goes to the database before the site.

## v0.44.0 — Bolts and Shot on the Bench (2026-12-29)

- The Ranged Workshop's Ammunition tab showed an error, and bolts and shot were mixed in with the arrows. Arrows, bolts and shot now each have their own button there, and choosing the metal works again.
- A correction: the game said that other players could sell you bolts and shot. They can't yet, so each hero makes their own.
- (Developers) `forgeLine` in `src/lib/ammo.ts` names a forge line: ammunition by its kind and element. The guide's Item database filter for ammunition is now called Ammunition. Migration `0375_notes_0440.sql` holds only the Ukrainian of the note.

## v0.43.9 — Class by Class (2026-12-29)

- The guide's Classes page now begins with all the classes side by side: what 10 more points of the main stat add in damage, extra HP and mana, weapons and the starting weapon. It fits a phone without sliding sideways, and a tap on a column sorts it.
- The story card's Compare the classes window now opens from there too: press the button above the table, or tap a class to see that one.
- That window now shows extra HP, extra mana and the starting weapon. If you already have a class, it marks yours, says what changing costs and leads you to the nearest trainer.
- (Developers) Migration `0374_notes_0439.sql` holds only the Ukrainian of these texts. The table is `src/components/ClassCompare.svelte`; `story.classes` may now name the class that the chooser opens on.

## v0.43.8 — Spare Tools (2026-12-29)

- Auto-dismantle can now take your tools apart. It always kept tempered pieces, which many tools are. There is now a Tempered items tick under Never dismantle: it is on as before, so untick it to let them go.
- Two more ticks there: Items with a heart, on as before, and Tools, which keeps every tool. Possible upgrades now looks at tools too: a tool stays unless one at hand is at least as good in every way.
- Tools you find while gathering or in a dungeon chest are now dismantled like other loot, when your rules take them.
- A rule can now ask for a tool's tier, and there is a ready-made rule for tools up to Rare.
- When your rarity protection keeps something the Simple level would dismantle, the window now says so, with a button that lets it go.
- (Developers) Migration `0373_dismantle_choices.sql`. New settings in `auto_salvage.keep`: `tempered` and `hearted` (on unless false), `tools`; new rule condition `tool_tier_max`; `auto_salvage_found()` for found tools. It goes to the database before the site.

## v0.43.7 — The Tree in Your Hand (2026-12-29)

- On phones the skill tree now fills the whole screen. The arrow at the top takes you back to your skills.
- A node you tap opens in a card at the bottom. Its button is always in sight and the tree stays visible above it. Tap an empty spot to close the card.
- Search, filters and your effects open from the magnifier button.
- The explanations behind the small i no longer run off the side of a phone screen.
- (Developers) Migration `0372_tree_in_hand.sql` holds only the Ukrainian of these texts. The phone view is in `SkillTree.svelte` (`screen.hand`); a PC is unchanged. A text the tree shows must be in one of its snippets, so that both layouts have it.

## v0.43.6 — Bolts and Shot (2026-12-29)

- Crossbows now need bolts, one for each hit. No shop sells them: you make them at the Ranged Workshop with Woodworking, or buy them from other players.
- Everyone who owns a crossbow, and every Artificer, has been given 5,000 bolts, so no crossbow is left unable to shoot. A new Artificer starts with 1,000.
- New ranged weapons in all 18 tiers: the one-handed pistol, the long musket and the blunderbuss, each with three shapes of its own. The Fletcher sells them, and you can cast them at the Ranged Workshop.
- Guns shoot shot, made at the Ranged Workshop with Smithing, and train the new Firearms skill.
- The quiver is now an ammunition slot beside your mount on the Hero screen. It holds arrows, bolts and shot, and you pick which of each to shoot.
- Arrows add their attack again: since the quiver arrived they had added nothing. Bows and crossbows were lowered to match, so with plain ammunition of their level they hit exactly as hard as before. Better ammunition now hits harder, and cheaper ammunition softer.
- (Developers) Migration `0371_bolts_and_shot.sql`. Ammunition is an item of the slot `arrows` with an `ammo_kind` (arrow, bolt or shot), and `weapon_types.ammo_kind` says what a weapon shoots. `plain_ammo_atk()` on the server and `plainAmmoAtk()` in `src/lib/ammo.ts` hold the same ladder; `tests/db/ranged.test.mjs` compares them.

## v0.43.5 — Out From Underfoot (2026-12-29)

- The card with the next step of the story now stands at the bottom of the screen, so you no longer press its button by accident right after walking somewhere. While you look at another place, Walk here is the gold button.
- On phones the card is a single line there. Tap ▾ to read the whole step.
- (Developers) Migration `0370_notes_0435.sql` holds only the Ukrainian of these texts. `NextStep.svelte` has two new props: `foot` (stands under what scrolls; one line on a phone) and `quiet` (no gold button).

## v0.43.4 — What a Point Is Worth (2026-12-29)

- When you compare classes, and at a class trainer, you now see how much damage one point of the class's main attribute adds.
- The guide shows the same number for every class, and the Hero screen says by how much your class multiplies attack.
- (Developers) Migration `0369_point_worth.sql` holds only the Ukrainian of these texts. The numbers are in `src/lib/classdmg.ts`; `tests/db/class_damage.test.mjs` asks the server's stat sheet, so a change of `class_balance.dmg` or of the 1.5 fails there.

## v0.43.3 — Aim and See (2026-12-29)

- In a workshop, picking a rarity to aim for now changes the card of the piece: it shows that rarity, the numbers the piece gets at it and how many random bonuses come with it.
- In All details, a tool aimed at a higher rarity now speaks of its work lines, not of stronger base stats. The shape's own lines there now grow with the rarity too.
- Camp gear no longer offers a rarity to aim for. It always comes out plain, so there was nothing to aim at.
- (Developers) Migration `0368_aim_and_see.sql`: Ukrainian texts only.

## v0.43.2 — Smooth Scrolling (2026-12-29)

- On phones a swipe that starts on your character scrolls the Hero screen again, and the page no longer jumps when the top block folds away.
- (Developers) Migration `0367_notes_0432.sql` holds only the Ukrainian of this note. A box with `overscroll-behavior` that scrolls inside a page traps the swipe even when it has nothing to scroll (Chrome 144 and later).

## v0.43.1 — Nothing Lost (2026-12-29)

- What you craft, win at the Junk Dealer or earn from a Royal task is no longer lost when there is no room for it. It waits, and arrives by itself once you have room. Your bag shows what is waiting, and the workbench shows how many places are free.
- Tools can be reforged at the General Workshop, by the same rules as other gear.
- The upgrade arrow of a tool now counts its tier and power, and a tool's card compares it with the one in your tool slot.
- On phones a conversation shows more of the talk, the top of the Hero screen tucks away as you scroll, and long item names no longer break in the middle of a word.
- The workbench shows the experience a running job will give you when it ends.
- Towns now order only what you can get in the lands you have reached. An order that could not be filled is swapped, at no cost to you.
- An item's card shows in numbers what its rarity changes.
- In Ukrainian, a work line of tools no longer reads as giving up, and the line about what you are wearing under a comparison is worded correctly.
- (Developers) Migrations `0359_nothing_lost.sql` to `0366_notes_0431.sql`. Run them before the site: the new screens read what they add.

## v0.43.0 — Finishing Touches (2026-12-29)

- Deathless, Tidecaller and Unwritten heroes have portraits of their own, and their six paths have their own pictures behind the skill tree.
- In a kingdom of players the steward now has the first part of the story too, for levels 1 to 15, with the same pay as in the other kingdoms.
- The Settlements page loads faster, above all where buildings are many.
- A ship no longer sails or is towed while a guest aboard is in a fight.
- A hero who is banned now leaves a Group Auto-Battle, and it goes on for the others.
- Fights your group wins before you first open the game in a week now count on the weekly ladder.
- When gold comes back to you while you owe the bank, the journal says how much of it the bank keeps.
- If the treasury is too small to hire soldiers, the game now always says what they cost.
- (Developers) Migrations `0356_lighter_lands.sql`, `0357_rare_loose_ends.sql` and `0358_only_what_is_called.sql`. After 0358 players can run only the functions the game asks for: docs/DEVELOPMENT.md, "Only what the game calls can be run", says how to keep it so and how to give the rights back.

## v0.42.9 — One Thing at a Time (2026-12-29)

- The admin panel now asks the server for far less, and its own requests go one after another, so players wait less while an admin works in it.
- The admin panel opens sooner, and its Localization tab keeps what it has loaded until you close the page.
- (Developers) Migration `0355_steady_panel.sql`: the two lists of the Localization tab are read in pages that start where the one before ended. The answers are the same.

## v0.42.8 — Lost Letters (2026-12-29)

- Creating an account with an email that already has one now says so. The game used to say a letter was on its way, but none was sent.
- A link from a letter that no longer works now says so on the log-in screen and stays there, with how to get a new one.
- (Developers) Migration `0354_lost_letters.sql`: Ukrainian texts only.

## v0.42.7 — One Voice (2026-12-29)

- In Ukrainian the game now says «ти» to you on every screen.
- The siege card on the Adventure tab keeps the time, the button and the walls, and the rest folds into one line. The siege sign in the top bar takes you to that land on the map.
- Sea battles: the newest lines of the log are no longer hidden, and a tablet shows a larger picture of the ships.
- At night the warning about the gloom stays readable beside your guild's war sign.
- The English game writes dates and weekdays in English, whatever language your browser is set to.
- (Developers) Migration `0353_one_voice.sql`: Ukrainian texts only. It changes a text only while it is exactly the one that was read for it.

## v0.42.6 — Fair Scales (2026-12-29)

- Every land from level 6 on drops armor of all four kinds now: 90 new pieces of robes, light, medium and heavy armor join the ones you know.
- Trade posts count a load piece by piece, and a post is back at its usual price within hours, not a day. A delivery contract pays by the price of the day at the place you bring the goods to.
- The Junk Dealer pays for a piece as it was found or made: runes, enchantments, tempers and hearts add nothing to his price. The lots on his own cart cost what a hero of their level can afford.
- Siegewrights: your machines hit two and a half times as hard as those of other Artificers.
- If your connection drops in the middle of a gift, a letter or a bid, the game asks again by itself, and nothing is done twice. If it went through the first time, it tells you so.
- Your own work teaches you your craft, each piece once: what you gather, brew, cook and forge yourself. A guild order teaches you for your own work, too. Goods that came from somebody else bring the gold and no lesson.
- A house that stands behind your loan at the bank keeps its rooms until the loan is paid back. A guest leaves one line in your journal, however often they write in the guest book.
- When something goes wrong on the server, the game says so in plain words and lets us know by itself.
- (Developers) Migrations `0351_fair_scales.sql` and `0352_good_order.sql`. docs/DEVELOPMENT.md has the rules for prices ("What things cost and pay") and for requests ("How much and how often", "Plain questions", "Own work"). `0352` is the last migration of its release; docs/RELEASES.md, "After 0352", says what to look at.

## v0.42.5 — Fair Fights (2026-12-28)

- Duels between high heroes last as long as others again. Above level 20 a blow between heroes counts a little less with every level, so at level 50 or 70 a duel takes five or six rounds, not three.
- Rulers of lands and dungeons from level 19 to 74 are as strong as the creatures around them: take bandages and tonics along. A Wanted notice now pays about half: as much as twelve fights of its level, in the lands above level 72 more.
- 53 blessings also strike: they raise your attack or your critical hits and hit for 70% in the same turn, if your weapon reaches the foe. They are ready from the first turn, and you can still give them to an ally.
- On ordinary days the Briar King measures himself by the heroes who strike him: from level 7 on a hero alone brings him down with about forty strikes, and ten heroes together need about as many each.
- The Merchant Embassy sells the Pack Mule alone until the trade posts can take bigger loads. A wagon you own stays yours. The Junk Dealer pays only a fifth of the old price for most of the relics companions ascend with.
- Stop a Group Auto-Battle or leave it after hours away, and every fight up to that moment still counts, also when the server is busy. When its leader leaves, the next hero leads on.
- A fight by hand costs the server a third less work, one of Auto-Battle a quarter less. That leaves more room in the busy hours. Your blows and the dice are what they were.
- The card with your next step puts the story first, with one gold button, and on a phone it scrolls away with the place. When the connection breaks in the middle of something, the game says so and looks what went through.
- Old faults repaired: every hero gets the file with their own data, the inbox shows first what you can still take out, and a quest that asks you to spend a point counts the points you spent before.
- (Developers) Migrations `0345_clean_up.sql` (the king of ordinary days, a minute that saves each land by itself, ten functions nothing called are gone, and every server function has a test now: `tests/db/untested.json` is empty), `0346_lighter_blows.sql` (a blow is worked out in one pass; docs/DEVELOPMENT.md, "What a blow costs"), `0347_fair_fights.sql` (six balance changes), `0348_groups_get_there.sql` and `0350_second_look.sql` (what a second look at v0.42.1 to v0.42.5 found; docs/DEVELOPMENT.md has the rules in the chapters they belong to).

## v0.42.4 — True Faces (2026-12-28)

- More than 260 new paintings. Every monster shows what it is: a wyvern, a yeti, a siren, a king of the barrows, and sixteen rulers have a painting of their own. In a fight the wolf, the stag and the walking dead no longer end at the shoulders.
- The Artificer, the Augur, the Hourkeeper, the Marshal, the Mimic, the Oathsworn and the Twinsoul have portraits: a man and a woman of every people. Put on a closed helmet or a deep hood, and the portrait hides its face too.
- Hired companions have a painted face in the tavern, in a fight and in the ring. So have the horses and carts of the stables, the houses, the crests of the kingdoms, 27 cities and the trees of fourteen subclasses.
- (Developers) Migration `0344_companion_faces.sql`. The pictures were painted with ComfyUI from the lists in `scripts/art/order-*.json`; the game needs none of that to run. `tests/db/pictures.test.mjs` holds every monster's name against its picture and every picture against a place that shows it. The build writes the lists of pictures itself (`scripts/lib/pictures.mjs`).

## v0.42.3 — Wanted Goods (2026-12-28)

- Wanted goods: at the auction house you can now ask for a material. Say how many and what you pay for one, and the gold is set aside. Whoever carries it sells it to you, in part too, at any auction house or village board, and is paid at once. A cart brings the goods to your city.
- The quartermaster of your capital asks for three materials every day, those the market offers least of, and pays up to 1.6 times what the Junk Dealer does. Look at the tab Wanted, or under the board of a village.
- The auction house is a list now, a line for each lot, and the line says whether the piece is better than yours. Everything of your own, lots, stacks and orders, stands behind one tab, My own. Gear and materials are found by the name you read, in Ukrainian too.
- Show what you found: the card of every piece you own has a button that puts it into the chat. Whoever taps its name sees the piece as it was at that moment, beside what they wear.
- Whoever comes back sees the bar and the menu at once, and the skill tree opens about five times faster on a phone.
- On a PC the keys 1 to 7 open the screens, Enter goes to the chat and Escape comes back. "Save your hero" and the other lines of the bar stand side by side and cover nothing.
- Friends and mail share one look, an empty screen tells you what to do first, messages go away by themselves, and materials are sold only after a question.
- (Developers) Migrations `0340_show_it.sql` (`chat_pieces`; the four ways to say something take the piece as a second value) and `0343_wanted_goods.sql` (`want_orders`; the kept gold is held to exactly the price of what is missing). docs/DEVELOPMENT.md, "Wanted goods".

## v0.42.2 — The Unfinished (2026-12-28)

- The Unfinished: from level 31 to 70 the story goes on. Perpetua Thwaite, surveyor of the Accord, has measured the thorns for eleven years and sits at a table in every capital and in the cities beyond the sea. Fifteen tasks lead from your own lands over Varrow Landing, Dustwater and Last Wharf to the Briar King, with the fare for the ships and four keepsakes on the way. You hand them in wherever you stand.
- The Hall of Names: the first fifty of this week, by level, by duels, and of the guilds, with your own line always at the foot. The week counts what you win at your own level, so a hero of level 12 can stand before one of level 70. It opens from Social, from the World news and from the Duel ladder. Experience past level 70 is counted now: it pays nothing, but it keeps your place in the Hall.
- Feats: a page of the Hero tab counts what you have done since your first day, 24 feats with three seals each. They bring titles, no power: wear one under your name, and everybody around reads it.
- Saved sets: the Hero tab keeps what you wear, your skills with their Sigils and your belt, and one tap puts it all on again. You have three sets, and five from level 40. What is missing is named, the rest goes on, and what you wore until then waits under Before.
- The quest log is a list now: what is ready first, then your story, then the nearest. Beside it, or behind a tap on a phone, stands one quest with everything about it and one gold button that takes you there.
- Ask any guild to take you, from wherever you are. The list says when somebody of a guild was last there and names those of this week first. A request nobody answers falls away after 7 days, and your journal tells you.
- The Guild page begins with what waits for you. Every member is one line, with the day they were last here, and the treasury has a page of its own. What cannot be undone asks first, with its price and what follows.
- On a phone, Gear and Bag are two pages of the Hero tab: your whole figure on one, everything you found on the other.
- (Developers) Migrations `0338_hall_of_names.sql`, `0339_ask_from_anywhere.sql` and `0342_sets_and_deeds.sql`. `ladder_page()` answers for all ladders, `questOrder()` sorts the log, `deeds_state()` works the feats out from what is counted anyway. docs/DEVELOPMENT.md has a chapter for each.

## v0.42.1 — Room to Work (2026-12-28)

- On a PC a building has room now: what it offers takes most of the window and begins right under its name, with the painting beside it and the map next to it.
- Every workbench is a desk: the piece, what it takes, the odds and the button stay in sight at the left, and at the right you choose, one line for each choice. The list of materials starts with what you can make now, and the kitchen says why a pot cannot be cooked and what helps.
- Shops show one line per thing, with the numbers that change against what you wear in green or red, and the price at the end. A ring counts as a gain while a finger is free, and a two-handed weapon stands against both hands together.
- The Junk Dealer is one table now, cheapest first: tick what you want to sell and press one button at the bottom. The pouch opens with your things on top. The trade window says who has accepted and, in words, what the other side changed since you looked.
- The end of a fight shows what it brought: XP, gold, the piece you found with its picture and whether it is better than yours, and the materials. One gold button is what is wise now: the next fight, looking after your wounds, or your next step.
- On phones nothing you need in your own turn lies under the buttons any more. The card of your class is one line above your skills, with what you can do right now; a tap opens the whole card. Duels look and play like every other fight, with the same keys.
- On a hunting ground the monsters come first, with a full party too, and one Fight button is gold: at the monster your quest asks for, or at the one that is a fair fight for your level. A button that is off says why, in words under it.
- Race, side, class, subclass and specialization are chosen in one window: all the names at once, what the one you look at gives and what it costs. A side says how many heroes were there in the last two weeks and how many guilds take newcomers, so you can go where the people are.
- Everything you do with a building of your guild stands on one card. The Royal Court says on every task which fights count for you, Enchanting shows what a piece gets and loses before you pay, and the shipyard does one job at a time with the materials you have first.
- Ukrainian: the first steps, the story of the isle, the towns and the whole fight log say «ти», and every place and king there has one name.
- (Developers) Migrations `0333_two_words.sql`, `0334_places_and_reasons.sql`, `0335_workbench_words.sql`, `0336_shop_words.sql` and `0341_town_words.sql` hold only Ukrainian texts, `0337_first_choices.sql` also `sides_people()`. New shared parts: `BenchDesk`, `Versus`, `Chooser`, `FightEnd`, `ClassLine`, `held.ts`. Texts are written by one tool now: `npm run l10n -- <number>`. docs/DEVELOPMENT.md, "The parts".

## v0.42.0 — Plain Words (2026-12-28)

- On a PC every screen begins higher: its painting stands small beside the name, and what you came for is on the first page.
- An offer to trade is a card at the upper right now, not a window over your fight. After a minute it goes, and a line in the chat says how to answer later.
- Ukrainian: many words that had stayed English are translated, one thing has one name everywhere, and the Skills screen opens for every specialization again. A browser that asks for Ukrainian gets it by itself.
- By keyboard the arrows walk along every row of tabs, and Settings can switch the single letters off.
- (Developers) Shared parts for every screen: `ScreenHead`, `HScroll`, `Window`, `Story`, `Price`, `Why`, `Invitation` and the tokens in `src/app.css`; docs/DEVELOPMENT.md, "How a screen is built". Migration `0328_plain_words.sql` puts the old Ukrainian texts right, `0329_what_is_new.sql` holds the Ukrainian of these notes. `npm run test:golden` plays the same hours of the game on the server before and after a change and shows every answer that differs (tests/golden/README.md).

## v0.41.9 — Embers (2026-12-28)

- Every day has an ember now. Any three of ten deeds light it: strike the Briar King, cook a pot, gather, answer a bounty and more. Five embers in a week open the hearth chest, with gold, XP, a piece of gear for your level and a Guild Cipher. A day you miss costs you nothing. You find it on top of the Quests tab.
- The King's Night: every Saturday from 20:00 to 21:00 in Kyiv the Briar King gets up again after every fall. Strike him ten times, from wherever you are, and carry a chest home. The more often he falls, the fuller it is. The Boss tab shows the hour on your own clock and puts it into your calendar.
- The Boss tab says what the King leaves: what your share would pay you now, what a single strike brings, and what all his wounds are worth.
- (Developers) Migration `0327_embers_and_kings_night.sql`. The ten deeds are counted from what the server writes down anyway, so a deed costs no request of its own. docs/DEVELOPMENT.md, "The Day's Embers and the King's Night".

## v0.41.8 — Work Close By (2026-12-28)

- The Royal Court counts every monster you fight, by hand, on Auto-Battle and while you were away, and offers only tasks you can do. From level 41 on, lands without a crown count for it too. The envoys of all crowns now keep a hall in nine cities far from home, where you take tasks and hand them in.
- The Bounty board hangs in every village, hamlet and town with a trade post: take a notice where you are, hand it in at the next door.
- Until level 15 the crown's post carries you over the long roads as fast as a Hill Pony, free of charge. Whoever waits by the road is no longer far above you.
- 61 new places to gather: iron, oak and bloodmoss two minutes from every capital, and the higher tiers within an hour on foot.
- Behind the field at the gate of every capital lies a second hunting place, two minutes from the city: the Sunken Baths at Aurelis (levels 11 to 17), the Singing Rows at Lirethal (19 to 29), the Flooded Warehouses at Saltgrave (21 to 32), the Ice Cellars at Skarnhold (22 to 32), the King's Menagerie at Crownwatch (23 to 37), the Paid Graves at Ashcross (29 to 36) and the Old Flues at Emberdeep (32 to 41). 28 new monsters, 42 new pieces, a bounty for each place.
- The time the map names for a road is the time it takes: with your horse, your side's roads, the season and the weather.
- Two heroes of one party can fight a duel without leaving the party.
- (Developers) Migrations `0326_work_close_by.sql` and `0330_second_door.sql` (written by `scripts/seconddoor.mjs`). Every place that ends a fight calls `court_kills()`; `mount_road_speed()` is the one answer to how fast a hero travels, for the map and for the journey. docs/DEVELOPMENT.md, "Work close to the hero".

## v0.41.7 — Quick Answers (2026-12-28)

- The server needs about half the work it needed before to tell you how your hero is doing. You notice it most with a full bag and many passives, and when many play at once.
- The start page is there in half the time, and the game is ready behind it: whoever reads it for a moment is in the game much sooner. On a new device the first screen comes about a third sooner and stands still while it fills.
- Taps in the city, the tavern and at the workbenches answer in half the time on a slow connection. The city and the weather map open faster.
- Bars, the map and tabs in the background ask less of your phone and its battery.
- The heroes that live in the realm on their own answer an invitation, a trade or a challenge after a few seconds, no longer after a minute and a half.
- A Group Auto-Battle still goes on for up to twelve hours after everybody has closed the game. Now the server really fights one of its fights every now and then and works out the others from the group's latest real ones, with the same chances for XP, gold, gear and materials. When you come back, everything up to that moment is already there, and the summary says how many fights nobody saw. While one of you is at the game, every fight is fought as before.
- The Journal shows your last 30 fights and finds. The blow by blow report of a finished fight is kept for three days, the fight itself for 14 days as before.
- Fixed: a group with an Augur who plays as support got stuck as soon as the Augur wanted to heal somebody.
- (Developers) Migrations `0322_quick_answers.sql`, `0323_quiet_hours.sql` and `0325_lighter_answers.sql`: a request reads each thing about a hero once, the minute jobs look only where something is due, and old reports go. `0324_groups_while_away.sql`: `party_auto_look()` and the shared `auto_ff_book()` (docs/DEVELOPMENT.md, "A group whose heroes are all away"). The start page loads the game behind itself (`src/main.ts`), pictures and words come from the website's own hosting. Measured before and after in docs/audit/REPORT.md.

## v0.41.6 — Travelling Light (2026-12-26)

- After every step and every blow the server now sends only what has changed, not your whole hero again. The game needs about a third of the traffic it needed before, which helps most on a phone with mobile data.
- After an update the game no longer loads the whole dictionary and the whole world again, only what is new in them. So the server keeps up when everybody reloads at the same moment.
- When many heroes come back at the same moment after hours of Auto-Battle, the server works out their hours one hero after another. The window about it tells you when yours is in line, and everybody else plays on.
- Fixed: after you changed gear or spent a point, attack and health could now and then stay as they were until your next action.
- (Developers) Migration `0321_travelling_light.sql`: `play()` answers in parts and the client says which ones it holds (`play_parts()`, `src/lib/parts.ts`); all bonuses of a hero come from one sheet (`perk_bonus_sheet()`); `tr_news()` gives the news of a language; heroes that are hours behind are caught up one at a time; quests, pouch and the running Auto-Battle come with the hero's state. The build puts the dictionaries and the world's data beside the game (`scripts/lib/shelf.mjs`, `src/lib/shelf.ts`), so on a release the migration comes first and the build after it. docs/DEVELOPMENT.md, "Only what changed"; docs/RELEASES.md, "Memory".

## v0.41.5 — Room to Breathe (2026-12-26)

- The game asks the server for a few things at a time instead of thirty at once. Somebody opening the game or the admin panel leaves more room for everybody else.
- (Developers) Migration `0320_room_to_breathe.sql`: `lab_live_run()` runs every third minute, rests ten minutes after a slow round and steps aside while the Data API opens connections (`lab_live_wait()`); `admin_health()` no longer opens every table. `net.ts` sends at most four requests at once beside a batch. The Data API's Pool size belongs to it: docs/RELEASES.md, "Memory".

## v0.41.4 — All at Once (2026-12-26)

- In a fight with several monsters, every one of them now acts every turn, alone and in a party. Before, a pack came one by one, and after a kill the others stood still until the next turn.
- The whole pack takes its places around you in turn 1 and strikes from turn 2. So you can turn on any of them, and your splashing combos reach them, from the start.
- Blows from the flank are a little lighter for it: 30% of a monster's strength, 50% while a pack leader stands (before: 35% and 60%).
- In the turn of a kill the others can wound you, but not knock you out.
- The picture shows it: each monster at your flank leaps at you when it strikes.

## v0.41.3 — Long Ears (2026-12-26)

- The Thorn Rabbit is a rabbit now. It had borrowed the picture of the plant monsters, a big beast of briar; now it has long ears, a short tail and a tangle of thorns on its back, in the fight and in the lists.

## v0.41.2 — Asked Once (2026-12-26)

- Admins: opening a hero in the admin panel works again. It asked the server the same question about a thousand times in a row, lost the connection and closed the list.

## v0.41.1 — An Open Line (2026-12-25)

- Support is new in the menu (on a phone under More): your own private line to the administration, like a chat for two. Only you and the administration can read it.
- The answer comes to the same place. A message and a dot on Support tell you about it, also when you were away.
- Support stays open when you are muted or banned, so you can ask why.
- “Download my data” holds this conversation too, and it goes with your account when you delete it.

## v0.41.0 — One Hand (2026-12-24)

- Every shop looks the same now: picture, name, price, and on a phone the buttons side by side under them. What a piece needs is said once, and a button that is off says why.
- Settings, Pouch, Cooking, Guide, What's new and most other windows have one frame. The name, the ✕ and the tabs stay where they are when you scroll or change the tab.
- Skills on a phone show their whole name, and their numbers are no longer broken in two.
- In the kitchen and at the Junk Dealer a long list shows its first rows and a button for all of them, so the pot and the prices are quickly in reach.
- Gold means one thing: a gold button is what to do here, a gold outline is what you have chosen. Links, checkboxes and sliders are gold too, no longer blue.
- Horses stand in the same frame as items, in the colour of their metal.
- Numbers are easier to read: thousands are set apart, the bars on top have larger figures, and nothing is counted twice in one line.
- The Auto-Battle button in a monster's window works: it opens the settings of Auto-Battle.

## v0.40.9 — First Steps (2026-12-24)

- The first evening is calmer: on Hearthmoor Isle a new hero walks the roads in half the time, and the map shows it.
- The Next step card gives better advice: how to heal by day and at night, what helps after a defeat, and when Auto-Battle can fight for you.
- From level 6, when the story waits, the card leads to the tasks of the court, and each capital has two new bounties for the hunting ground at its gate.
- The steward's quests in other lands are handed in from the quest log as soon as they are done, wherever you stand.
- Four classes are marked as good for a first hero. All the others can still be chosen at once.
- With points to spend the skill tree opens right away, and "While you were away" tells you if the dark brought your hero down.
- On a phone the Fight button and the story button are on the screen as soon as you arrive.
- Guests on an iPhone are told how to keep their hero before they add the game to the home screen.

## v0.40.8 — Side by Side (2026-12-24)

- Party fights look new on the phone: every hero has a tile with the whole name, health and mana, and your own bar stands on the buttons. Tap a hero, and your heals and shields go there.
- In a big party you see the five who are worst off at once, and All opens everybody. The picture now shows the whole party, not only four heroes.
- On a computer the log stands beside the fight, and Attack and Defend are always in sight.
- A defeat costs you once. In a land under the gloom you wake at its hearth, and the result of the fight says where. In a party you lie where you fell until the fight is over.
- A party no longer waits for a hero who is away: after two missed turns instinct plays for them at once, until they are back.
- Heals and shields you give to others now grow with your healing power, as your own always did.
- The picture never cuts off the coming attack or the distance any more, and skill names are not broken inside a word.

## v0.40.7 — True Worth (2026-12-24)

- The workshop shows what you made: every piece with its make and its bonuses. Tap one to wear it, compare it or take it apart, without leaving the bench.
- A stake in a party duel is now between the two who agreed to it: the challenger and the hero who accepts. Party members fight for honour; their gold is never touched.
- Belts are compared by uses per fight and by how much they carry. The bag, the item card and the auction house compare with the same worn piece and name it.
- Auto-Dismantle's "Possible upgrades" counts every bonus of a piece and keeps it when in doubt.
- Selling at the auction: on a phone the price comes in a window of its own; on a computer the page brings it into view.
- New heroes choose their name at once, while the world is still loading, and see how far it is. A device with a wrong clock or a full browser storage stays logged in.
- When a settlement loses its post, the parcels that waited there move to the nearest city, and a letter says where.
- What a workshop tool saves is a share of the gold you really paid. Decks, quills and rods come apart into wood.

## v0.40.6 — Firm Guilds (2026-12-24)

- An invite to a guild comes up on your screen at once, wherever you are. For a day you also find it on the Guild page.
- Before you declare a siege, you see how strong the walls are, how hard you strike and how many heroes it takes. You are warned when the way there is longer than the siege.
- Sieges now say what decides them: for a ruler's land the walls must fall in time, for a guild's land a battle is fought.
- On a phone the siege card stands at the top of the open panel, with its button right under the name.
- When your guild takes a land, a card shows the next steps: the treasury and the list of buildings. The names of your lands on the Guild page open them on the map.
- Buildings of a guild earn every coin they should: nothing is lost in rounding, however often somebody looks.
- A guild always has a leader. Guilds that had none got one: the highest rank, then the longest in the guild.
- Lands and sieges load much faster, and you see the walls fall strike by strike.

## v0.40.5 — Safe Harbours (2026-12-24)

- A planned route now adds up all ship passages and border writs before you set out. If the gold is gone on the way, you stay where you have arrived, and the journal says why.
- A beaten ship is only towed to Whalefall, the Sunless Coast or Worldsend if it can leave from there again. Otherwise it goes to the nearest port at home.
- Passage home: a pilot takes you home from the far lands and their ports, even with little gold. Heroes who were stuck there without a ship have been brought home for free.
- Is the hull too weak to sail on? "Call for a tow" at anchor brings the ship to a port, for the same price as a lost battle.
- Guests on a ship in open water can wave for a fishing boat when the captain is away. If you turn a boat back, you get your gold again.
- The result of a sea battle opens by itself, also when you were looking at the map.
- The hold stays shut during a battle. What you load on somebody else's ship belongs to them, and the hold says so now.
- A guest who has been away for a day no longer keeps you from sending for your ship. They come to the port with it.

## v0.40.4 — Steady Watch (2026-12-24)

- "While you were away", the summary of an Auto-Battle run and the patch notes no longer open over a fight, a duel or a battle at sea. They wait until it is over and you have closed its result.

## v0.40.3 — Clear View (2026-12-24)

- On a phone your own health and mana now stay in sight in every fight: they stand right above the skill bar.
- When a fight ends, the result and the way back to the map stand right under the scene, and the log stays at the last blow.
- Duels on a phone have the same skill bar and the same big buttons as every other fight.
- The browser's Back button closes the open window instead of leaving the game, and after a reload you are back on the screen you were on.
- You can play a whole fight with the keyboard alone, and screen readers now read out the fight log, the result and the messages of the game.
- Escape in a fight puts it away to the map, like "Hide to map". The fight goes on; one press brings it back.
- The "Save your hero" card no longer covers the chat box, and messages of the game on a phone come at the top, away from the buttons.
- With the biggest text on a small phone the hero's name is back in the header, and the words on the fight buttons stay whole.
- Small arrows and links are easier to hit with a finger.
- A trade on a phone shows both offers first, and Accept stays in sight with a line that says what you give and what you get.
- Places are easier to use on a phone: your party takes one line, a building opens so far that you see what it offers, and the button of the race you picked stays under your thumb.
- Questions name the deed now: "Abandon", "Sell" or "Remove" instead of "Yes". Dropping a quest and removing somebody from the party ask first, and where something would be lost the Enter key answers "No".
- In a translated game the card "Next step" finds the steward of your capital again, and cities and places show their paintings.
- "Dry clothes" counts the vest you already wear.
- A wrong password or a name that is taken is told right under the field.
- The "World" button always shows the whole world. Long answers in conversations are no longer cut, and a sea battle fits a small phone with the biggest text.
- The Kingdom page of the Guild tab tells a guild what it still needs for a kingdom of its own.
- Essences, gems and every other material can be put into a trade by hand again, not only wood, ore and herbs.

## v0.40.2 — Your Account and Data (2026-12-24)

- New in Settings, Account: "Your account and data". Download everything the game keeps about you as one file, up to three times a day.
- You can delete your account there, also as a guest. Your hero and all they own are gone for good. What belongs to others goes back to them, and your guild gets a new leader.
- You can change the email address of your account.
- Two new pages tell what is kept, for how long and who sees it, and the few rules of the game. You find them on the login screen and in Settings.

## v0.40.1 — Light Boots (2026-12-24)

- The very first start downloads less than half of what it did. Every other screen comes quietly while you play, or at the moment you open it.
- From the next update on, a new version downloads only the parts that changed, not the whole game again.
- If you play in another language, a corrected translation no longer makes the game download its whole world again.
- The patch notes open with the latest versions. The older ones come when you ask for them.
- The map keeps the shapes of its seas and lands on your device, so it is ready sooner when you start the game again.

## v0.40.0 — The Road Goes On (2026-12-24)

- Your hero always knows what comes next. After the first thirty levels too, the card "Next step" names a dungeon you have not beaten, a task of the court or a place for your level.
- Leaving Hearthmoor Isle leaves nothing hanging: the ship pays the quests you have finished and strikes out the rest, and tells you so before you sail. Heroes who are already across get the same, once.
- You can join a class on the mainland. For a trainer's trial every win counts over a monster at most five levels below you, wherever you fight.
- Ten quests that nobody could take now hang on the boards of the mainland.
- The Briar King measures himself by those who fought him in the last three days, so he can be beaten again. His gold, XP and finds follow your level; nobody gets less than before.
- While you were away: one window at the start tells you what was sold, which letters came, what was finished, and what waits for you.
- The Journal has a page "News" of its own, so a long hunt no longer pushes your sales, letters and guild news out.
- A call for help reaches your party, your guild and your friends wherever they are. A card says where you fight and leads them there.
- The tasks of the court stand in your Quest log, wherever you are.
- The game asks before you sell a rare, upgraded or enchanted item. You can switch this off in Settings.
- Three forests in Worldthorn, for woodcutters and hunters of level 70 to 74.
- Statements of the Guide that no longer fitted the game are put right.
- Questions, trouble or ideas? The way to our Discord is on the login page, in the Guide and in Settings.

## v0.39.9 — House Rules (2026-12-24)

- In fights between heroes every move is told by the server itself, so the other side's turn shows at once, also to those who watch.
- A letter can be reported now, like a line in the chat: open it and press 🚩 Report. The rules of the chat hold for letters too: whoever is muted cannot write them. A parcel without words may always travel.
- Friend requests, invites, trades and challenges from the same hero leave one line in your log every ten minutes, not one for every try.
- The list of who is online comes from the server now. A hero whose player closed the game leaves it after about four minutes.
- Logging in with the name of your hero: on a connection you have used before, only your own wrong tries count.

## v0.39.8 — Safe Roads (2026-12-24)

- A lost connection no longer leaves you stuck. The game says that it is offline and goes on by itself when the line is back, a fight whose last answer was lost ends as it should, and screens that could not load say so and try again.
- When the server cannot be reached at the start, the game says so and keeps your place. It no longer shows the start page as if you had no hero.
- Guests: save your hero. A red dot on Settings and a small card at level 5, at the harbour and at level 10 remind you, because a guest hero is gone when the browser is cleared. First comes the email, then the password, also when you have to open a letter in between.
- An email link for another account asks before it takes the place of the hero you play on this device.
- Fights are lighter for your phone: the timer bars take about a third of the work they did, so it stays cooler and the battery lasts longer.
- Timers, letters and the chat are right even when the clock of your device is wrong.
- Log out works without a connection too, and it logs out this device only.
- When something breaks in the game, the makers learn of it: a short note about the error goes to the server, without your messages, your email or your login. After 30 days it is deleted.

## v0.39.7 — Lighter Days (2026-12-24)

- The game answers faster. Every tap costs the server about a quarter of what it did for an experienced hero, and less than half for a new one, so there is less waiting when many heroes play at once.
- Groups in Auto-Battle no longer hold each other up: each group fights and is saved by itself, and a trouble in one no longer undoes the fights of the others.
- In a crowded place the list shows sixty heroes, your party and your guild first, and says how many more are there. The number on the map counts everybody.
- Old records are cleared away: the journal keeps your last 15 fights for two weeks, and letters you have thrown away are gone after two days. Nothing that holds gold, items or goods is ever cleared.

## v0.39.6 — Steady Hands (2026-12-24)

- Every sale, trade, craft and spent point counts exactly once now, also when the connection stutters or the game is open in two windows. If two of your actions arrive together, the second one waits its turn for a moment.
- A trade closes only on the offer you have seen. When the other side changes theirs, both accepts are cleared, and Accept rests for two seconds so that you can look first.
- Take the runes out of a piece before you list it at the auction or put it into a trade. Runes that had stayed in a piece somebody else owns are back with the hero they belong to, and gear shows only the stats of the runes that are really in it.
- When a guild ends, the gold set aside for its open orders goes back to those who posted them. The question before you disband a guild says what is lost.
- Medicine that does not fit on the belt is no longer lost: an order takes and pays for what fits, and the Junk Dealer gives back the gold for the rest.
- Breaking up a ship, or giving it other parts or guns, waits until your Resource Bag has room for the materials that come back.

## v0.39.5 — Before the Throne (2026-12-24)

- The Briar King sits in his painting now, and you stand before his throne in the gear you wear, with the three heroes beside you who have hurt him most. Your blow, his answer and the blows of everybody else are shown where they land.
- The skills against the king are the same row of pictures as in any fight: one tap strikes. What each of them does is one line below, and the list of damage shows everybody's share.
- Battles at sea have a painted sky and a painted sea, by day, at night and in the rain. Whoever stands at a post stands on the deck, in their own gear: at the helm, at the guns, at the hammers and at the rail.

## v0.39.4 — Face to Face (2026-12-24)

- A fight is a scene now. Behind you is the painting of the land, on the left stands your hero in the gear you really wear, on the right the monster, as near or as far as the steps between you. Blows shake whoever takes them, numbers fly up, critical hits are golden, and the words above the monster say what it is about to do.
- The monsters at your flank stand in the scene too, each with its health: tap one to turn on it. In a party your friends stand beside you in their own gear.
- Your skills are one tap away: a row of pictures above Attack, with their mana, the turns until they are ready, and a glow when one would close a combo or meet the monster's move. Skills ▾ still tells what each of them does.
- On a phone the skills, Attack and Defend are always in sight, whatever stands above them.
- Duels have the same scene: both heroes stand in the ring in their full gear.
- Cooking: your ingredients have pictures and are sorted by kind, and the pot stays close to them.
- Smaller things: tidy checkboxes in Settings, no empty groups in the pouch, no doubled quotation marks in quests, and “An Ash Rider” instead of “A Ash Rider”.

## v0.39.3 — Room at the Bench (2026-12-24)

- The workshops are made anew for phones. A bench has the whole screen, and a piece fits on it: the drawing on top, one line for every choice, and the Craft button always under your thumb. Until today making one sword took twelve screens of scrolling.
- Tap a line (what you make, shape, body, temper, heart, rarity) and only its list opens. The piece and its numbers stay in sight and change with every tap. What you can use now comes first, the rest stands below it.
- If something is missing, the bench says what and how much, right above the button.
- The alchemy bench, tempering, reforging, enchanting and runes work the same way on a phone.
- Materials are a tidy list: pick a type, show only what you can make, and tap a line to make it.
- The orders of the town wait folded under the bench, so the bench comes first. The Back button closes one window at a time.
- On a computer the workshops stay as they were.

## v0.39.2 — Called by Its Name (2026-12-24)

- A piece from the workshops is named after the material you choose: oak planks make an Oak Quarterstaff, silver a Silver Sword. Until today many weapons, shields and pieces of armor of the first seven tiers carried the name of another material. Only names change: your pieces keep their numbers, and the ones you own are renamed too.
- The small badge beside a piece from a workshop shows what it is made of, such as Oak or Light Leather, and no longer the metal of its tier. Materials and finds keep the metal badge.
- Medium armor is named after its leather, because most of it is leather.
- The orders of the town in the workshops pay about twice as much. The orders that wait for you already are raised too.
- Fixed: now and then a workshop had one order too few for a master of its craft.

## v0.39.1 — Clear Waters (2026-12-24)

- Fixed: the waters of the sea did not load on the map, so a captain sailed without a chart.
- Fixed: the window of a monster tells you what materials it leaves.
- Fixed: a black screen for players who opened the game in the seconds in which a new version came out. If a file of the game is missing at the start, the game fetches it again and starts by itself.
- The bar that tells you about a new version comes a minute later, when the new version has reached every server.

## v0.39.0 — In Full Dress (2026-12-23)

- Your hero wears what you made. The Hero tab shows your hero, of your race, in the real drawing of every piece: the wolf helm, the winged cuirass, the feather mantle, the belt with the flasks, the hammer in hand. A heart glows on the piece it sits in.
- Every item is drawn now, all 5,600 of them, the finds from monsters and the named pieces too. The form comes from the shape or the name, the color from the tier, the trim from the temper. Better tiers are engraved, then gilded, and the best ones shine.
- The bag is a grid of drawn pieces. A green ▲ marks what is better than your own gear and worse in nothing, and a small light marks what is new. If you like the list more, one button brings it back.
- Tap a piece and your hero tries it on at once. The card beside it compares it with what you wear and has everything you can do with it. Two quick taps put a piece on, and with a mouse you can drag it to its place.
- Look at other heroes. “See the hero” shows anybody in full gear: from the list of heroes in a place, from your friends, your party, your guild, the chat and the duel ladder. A tap on a piece compares it with yours. Nobody sees your bag, your gold or your tools.
- The same drawings are everywhere now: in shops, at the auction, in the trade window, in the mail, on the ground, in the summary of Auto-Battle and in the Item database.
- The setting “Compact bag” is gone. The two buttons above the bag do its work.
- The guide has it all under Gear, Your gear screen.

## v0.38.9 — The Whole Night's Work (2026-12-23)

- Fixed: a long night of gathering in a dark land is worked out to the end. Until today a hero whose player was away was carried to the hearth after the second ambush, paid gold for it, and nobody said what had been gathered. Now you get the finds of the whole night. If the dark does take your strength, the journal first tells you what you gathered, and it costs nothing while you are away.
- Fixed: founding a settlement where there is no land, on open water or in a dungeon, tells you why it cannot be done.
- Fixed: the line that says what a piece with a heart comes apart into is translated.

## v0.38.8 — Worldsend (2026-12-23)

- Worldsend is open, the last of the far lands: 130 lands for levels 91 to 100. The world has broken to pieces there, and 42 chains hold them together. You get there with a ship that can take the edge of the world. Brink is its harbour city, and every house in it is tied to the next one.
- The wind decides who gets over a chain. Behind you it makes the way shorter, in your face longer, and while it blows across nobody can walk. The map shows which chains are shut and for how long, and plans your route around them.
- When the wind blows in over the edge of the world, there is twice as much to gather in the outermost lands. They are marked 🌬️.
- 44 new kinds of giants, and a lord in every land. They know two new tricks. One chains two heroes together: exactly one of them must Defend. The other breaks the ground: at least half of the party must Defend to hold it. Group Auto-Battle knows both.
- The Last Titan, level 100, stands behind the last chain and knows all seven tricks. Come with eight heroes or more.
- The materials for gear of item level 90 lie there and nowhere else. The guardians under the dungeons no longer lie on them: on every floor they now hide those of level 70.
- A guild can build a Galleon now: 32 guns, 20,000 in the hold and room for eight heroes. The treasury pays, everybody brings materials, an officer takes the helm, and in every harbour the cargo can go into the store of the guild.
- The Leviathan comes up at the edge of the world every six hours and stays for two. All ships fight the same beast, no ship can kill it alone, and every ship that wounds it gets a share.
- 75 new pieces of item level 90: one for every kind of beast, one for every part of the land, six that the Last Titan keeps, and five that lie between the teeth of the Leviathan.
- The board in Brink pays for giants, for lords, and for walking over the chains.
- New pages in the guide under World & travel: Worldsend, A galleon for the guild and The Leviathan.

## v0.38.7 — Cordials, Squibs and a Pinch of Frostleaf (2026-12-23)

- Everything of the alchemy bench can be made in five forms now. A Healing Draught can be a Healing Dram, a Healing Cordial, Healing Bitters or a Healing Decoction, a Firepot a Fire Squib or a Fire Cask. That makes 132 new brews, and each of the 20 new forms has its own drawing.
- Each form gives something and takes something. Gauze, drams, drops, powder and squibs come out twice as many, but weaker. A Plaster or a Decoction is stronger and takes half as many materials again. A Cordial heals a little less and wakes your mana too, a Censer burns and then protects you with its smoke.
- One extra herb can go into every brew, and each of the 18 herbs brings something else: Frostleaf resistances, Stormroot critical hits, Sunspear health and attack. In a flask you throw, most herbs also change the kind of damage. So old herbs stay useful.
- The same herbs go into food. One herb in a pot adds a bonus of its own on top of the dish. The dish stays the same, and so does its discovery.
- The Herb Garden has the same window as the workshops: pick the brew, its form and its herb, and see the bottle and its numbers before you make it.
- Bandages, potions, oils and flasks have pictures of their own everywhere: in the pouch, in a fight, at the Apothecary, at the Junk Dealer's and in the item database.
- In a fight a weak boost no longer ends a strong one of the same kind: the stronger one stays. If something could only do less than what is already working, the game tells you and you keep it.
- The guide shows all forms and herbs under Gathering & crafting.
- Fixed: in the Kitchen you can see again which way of cooking is chosen.

## v0.38.6 — The Sunless Coast (2026-12-23)

- The Sunless Coast is open: 94 lands in the far south for levels 81 to 90, where it is always night. You get there with a ship that can take the dark water. Wickhaven at the end of the bay is its harbour city, and its lamps have never gone out.
- Every land there has a lamp. Put wood into it, and it is day in the whole land for everybody: the dark takes nothing, and the beasts stop hunting. The map shows which lamps burn.
- Light is safe, but dark is rich: where no lamp burns, every beast leaves about half as much again in materials.
- 44 new kinds of giants, and a lord in every land. They know two new tricks. When one of them draws a long breath, somebody has to Defend to shelter the light, or the whole party hits weaker for two turns. And its hungry eye strikes whoever has hurt it the most in that turn. Group Auto-Battle knows both.
- The materials for gear of item level 80 lie there and nowhere else. They no longer lie under the dungeons, where floors 4 to 6 now hide those of level 70 instead.
- 71 new pieces of item level 80: one for every kind of beast, one for every part of the coast, and six that She Who Ate the Sun keeps, a lord of level 90.
- The shipwrights build the Frigate now, from Sailing 60: 24 guns, 5,000 in the hold, and faster than anything else on the water.
- The boards of Ribharbour and Wickhaven show other giants every day, and now also ask for the lords. In Wickhaven you are paid for feeding the lamps, too.
- Fixed: eleven lords on Whalefall had as much health as the Undying Heart and left its pieces. Now they have pieces of their own part of the body, and only the Heart is that strong.
- Monsters stay longer for big parties: 5 turns more for every hero past the fourth. Until now a party of twelve could run out of turns before a lord fell.
- New page in the guide: The Sunless Coast, under World & travel.

## v0.38.5 — Mattocks, Money Belts and a Samovar (2026-12-23)

- Tools, belts, backpacks, camp gear and arrows have shapes now: 66 new ones, each with its own name and its own drawing. With that, everything the workshops make to wear or to use can be made in several shapes.
- Tools: a Light Pick is faster but brings less, a Mattock brings more but is slow, a Prospector's Hammer finds more gems. Every one of the 13 kinds of tools has three such shapes, from a Hatchet and a Fly Rod to an Alembic and a Tuning Fork.
- A tool takes a handle: any wood, each of the 18 with a nature of its own. It gives one to three work lines, such as speed, yield or learning, so old planks stay useful.
- Belts and backpacks: a Flask Belt gives more uses in a fight, a Pack Basket has more space for resources, a Money Belt brings gold, a Tool Belt makes all your work faster. They take a lining: any leather, with its own nature.
- Camp gear: a Hammock, a Yurt, a Grill, a Samovar, a Bread Oven, a Scarecrow and six more. Many of them change the whole camp: how fast you heal, how long the logs burn, how late the dark finds you.
- Arrows: Flight Arrows are good from afar, Whistling Arrows in the first turns, Blunt Arrows against a foe whose Poise is broken, Forked and Hooked Arrows against the wounded and the bleeding. They hit less hard, and what they give works with a bow in your hands.
- The General Workshop has the same window as the other workshops: pick the piece, its shape, its tier and its handle or lining, and see it before you make it. For tools, belts and backpacks you already have there is the new tab Handle and lining.
- Fixed: a tool or a piece of camp gear that you take apart gives back the material of its own tier. Until now even the best ones gave copper.

## v0.38.4 — Warbands (2026-12-23)

- A party can have 20 heroes now instead of 4. The same is true for a fight in which you call for help.
- Up to four heroes nothing changes. From the fifth hero on everybody gets less: 5% less XP, gold, materials, runes, food and chance to find an item for each further hero. That is 95% each with 5 heroes, 81% with 8, 74% with 10 and 44% with 20. In a big party a boss no longer has something for everybody.
- Monsters grow faster than a big party does. Every hero past the fourth gives them one and a half times their own health more, their blows get 5% harder, and from 6 heroes on they strike once for every two of you. When heroes fall, the strikes get fewer again.
- So a big party is for foes that four heroes cannot beat, not for quick gold. In simulated fights against a level 80 lord of Whalefall, 4 heroes of level 70 won 1 of 6, and 20 heroes won all 4.
- The fight window shows big parties as small tiles with a health bar each. On a phone they fold into one line. If you have skills that help one hero, tap a tile to pick whom they help.
- The party panel shows what everybody gets with the heroes you have, and keeps a long list short.
- Group Auto-Battle works with 20 heroes too. Groups of more than six fight on the server's own clock, up to a minute after the rest is over, and the time is made up for.
- The game asks the server for much less while a party fights, so party fights run smoother for everybody.
- The guide has a table of big parties under Party & PvP.

## v0.38.3 — Signets, Lockets and a Wooden Hedgehog (2026-12-23)

- Rings, necklaces and artifacts have shapes now, like weapons and armor: 34 new ones. A Band of Might can be a signet or a bear ring, a Ward Amulet a locket or a gorget, a Carved Idol a turtle, a war horn or a hedgehog, a Ground Lens a compass or a music box. Each has its own name and its own drawing.
- A shape of jewelry gives up a fifth of the attributes (and of the armor, where there is any) for something of its own: critical hits, dodge, health, mana, stronger healing, damage of your allies, gold and more.
- Jewelry takes a second stone: any cut gem, each of the 18 with a nature of its own. A lucky stone brings gold, a crimson one heals you with every kill, a stormy one makes critical hits hit harder. It works like a temper, so old gems stay useful.
- Jewelry takes a heart too. In a ring it makes your own blows of its element stronger, in a necklace it protects you from the element, in an artifact it does a little of both.
- The Jewelry Workshop has the same window as the other workshops: pick the piece, its shape, its stone, a second stone and a heart, and see it before you make it. For jewelry you already have there is the new tab Stone and heart.
- Jewelry from bosses and dungeon chests has a heart one time in four, like other gear.
- The guide shows all shapes of jewelry and all second stones. The numbers in the tables of tempers and hearts are now those of the real last tier.

## v0.38.2 — Whalefall (2026-12-23)

- Whalefall is open: the body of a dead god in the sea in the south-west, 121 lands for levels 71 to 80. You get there with your own ship, or with a friend's, across the outer ocean. Ribharbour at the tip of the first rib is its harbour city.
- Giants live there: 48 kinds of them, and a lord in every land. They are made for parties. A giant always fights as if at least three heroes had come, however few you are.
- It takes a hero in its grip, and the others have to tear them loose. Its great blow is announced a turn ahead, and everybody who Defends takes a share of it. Its sweep hits the whole party. And if only one hero strikes it in the turn it falls, it gets up once more. The fight window shows all of this.
- The heart of the god still beats, every three hours. Then a third of the side roads on Whalefall closes and others open, and in eleven lands the ground gives twice as much. The map shows it and finds the way around.
- The materials for gear of item level 75 lie there and nowhere else. They no longer lie under the dungeons, where the upper floors now hide those of level 70 instead.
- 78 new pieces of item level 75: one for every kind of beast, one for every part of the body, and six that the Undying Heart keeps, a lord of level 80 in the middle of it all.
- The board of Ribharbour pays for giants and for every lord. Group Auto-Battle knows how to fight giants: everybody Defends together when the great blow falls.
- New pages in the guide: Giants, under Combat, and Whalefall, under World & travel.
- Fixed: in Ukrainian the monsters had no pictures. Now they do, everywhere.

## v0.38.1 — Great Helms, Kaftans and Wizard Hats (2026-12-23)

- Armor and robes have shapes now, as weapons and shields do: 80 new ones, each with its own name and its own drawing. A breastplate can be a lamellar, a field harness, a spiked or a winged cuirass. A robe can be a kaftan, a battle robe, a vestment, a rune robe or a stargazer's robe.
- A shape gives up a part of the armor for something else: critical hits, dodge, health, mana, stronger healing, thorns, less damage from the first blow. Or it gives more armor and costs a little attack speed.
- Every place on the body has at least three, so two heroes in Moonplate no longer have to look or fight the same. Mix them as you like.
- They open with your skill in the trade at 5, 15, 25, 40 and 55, and cost what the plain piece costs.
- Masks, plumed helms, circlets, paper hats and the other special things for the head stay as they are.
- The page about shapes in the guide shows the armor too.

## v0.38.0 — Sabres, Flails and Harps (2026-12-23)

- One pattern, many weapons: everything the workshops make as a weapon or a shield now comes in several shapes. A sword can be a sabre, a battle axe, a falchion, a broadsword or a cutlass. There are 104 new shapes, each with its own name and its own drawing.
- Every shape gives something and takes something. A sabre is quicker but hits less hard, a flail strikes twice more often, a buckler helps you dodge but has less armor. None is simply the best one.
- You pick the shape in the forge window, right under the kind of piece you make. The materials, the fee, the level and the attributes you need stay the same.
- The plain shape is always open. The others open with your skill in the trade: at 5, 15, 25, 40 and 55.
- A temper, a heart, enchantments and runes work on every shape. Reforging keeps the shape, and a town order takes the piece in any shape.
- New in the guide, under Gathering & crafting: Shapes, with a picture of every one.

## v0.37.9 — Robbery at Sea (2026-12-23)

- Other players' ships are on the chart now, with the name and level of the captain, and the Ship tab says how strong each one is beside yours. Drop anchor in the same water, and you can attack.
- Both crews give their orders at the same time. What you load is fired in the next turn, and the others can see it, just as you see theirs. If one ship closes in and the other pulls away, the faster one gets its way.
- Side by side you can storm their ship. The heroes of both ships then fight on the deck, turn by turn as in the ring, and the winners have the ship.
- The beaten ship is towed to the nearest port and loses a quarter of its cargo. The winner gets it, or half of it if the ship was sunk. Nobody loses the ship, gear or gold.
- In home waters robbery is a crime: the captain is Wanted, a bounty goes on their head, and no harbour lets them in. The watch there protects captains far below your level and ships whose crew is asleep.
- In the outer ocean and the dark water every ship may be attacked, also one whose crew is asleep. Drop anchor in home waters or in a harbour before you go to bed.
- A beaten ship is left alone for two hours. Your own guild and party cannot be attacked, and against captains far below your level there is nothing to win.
- New page in the guide, under World & travel: Robbery at sea.

## v0.37.8 — Reforging (2026-12-23)

- Reforging: take a piece you love one tier up. It keeps its rarity, quality, bonuses, enchantments, runes, temper, heart and the +N of the smith. It never fails, and you can do it again up to the last tier.
- A piece made after a pattern becomes the next pattern: an Iron Sword turns into a Silver Sword. A piece with a name of its own keeps its name and becomes as strong as a piece of the new level.
- You find it in the new Reforge tab. Weapons, shields and armor go to the Melee, Ranged or Arcane Workshop, rings, necklaces and artifacts to the Jewelry Workshop.
- It costs twice the materials and twice the gold of making a piece of the new tier, and asks for the same skill. For a piece the smith has improved you also pay what the +N would cost more, or you leave the +N behind.
- The page shows every number before and after, what stays as it is, and whether you can wear the new piece.
- The Junk Dealer pays for a reforged piece what he paid before. It is made to be worn, not to be sold to him.
- Comparing two pieces now shows every bonus, also Dexterity, Spirit, Resolve, resistances, tempers and hearts. Before, some lines were missing.
- Item cards in your bag now show how far the smith has improved a piece.

## v0.37.7 — Battles at Sea (2026-12-23)

- The lookout has more to report. Corsairs and sea beasts are on the chart now, with their level and how strong they are beside your ship.
- In home waters they leave you alone, and you choose whether to attack. Further out the corsairs come after you, and in the dark water the beasts do too.
- A battle is fought in turns, and you always see what the other side is about to do. Hull, sails and crew can break, and there are four posts to answer from: the helm, the guns, the deck and the boarders.
- Sail with friends and everybody takes a post. A hero at a post does better than the mates.
- Sink a ship and half of its cargo floats. Storm its deck and fight the captain there, and all of it is yours. Seven corsair captains each have a piece that nobody else drops.
- Four beasts wait in the deep: the Saltback Turtle, the Long Serpent, the Kraken and the Lantern Whale.
- The Shipyard casts guns now: cannons, long guns and smashers, from any of the 18 metals. Each metal does something of its own.
- New hull: the Brig, from Sailing 35. Four heroes, ten guns, and room for 4,000 materials.
- New build: Sly. It has a hidden hold, and whoever beats you finds only a tenth of the cargo.
- While you are away the mates look after the ship. Tell them on the Ship tab whether to run or to fight.
- A beaten ship is still never lost. It is towed to the nearest port, and a quarter of its cargo is gone.
- New page in the guide, under World & travel: Battles at sea.

## v0.37.6 — Six Hearts (2026-12-23)

- Six new rare finds: Live Coal, Rime Shard, Storm Glass, Venom Rose, Night Pearl and Prism Splinter. They are hearts, and they have no tier. Set one into a weapon, a shield or a piece of armor, and the piece gets an element.
- A weapon with a heart strikes a second time with its element, about one blow in five. The second strike can also open a combo state, so a hero without any fire skill can now set a foe alight.
- Armor and shields with a heart resist the element, up to 14% for the big pieces of the last tier, and make your own blows of that element a little stronger.
- Every heart has its lands. You find it there while you gather, about one find in 40, and on the monsters of that land: rarely on common ones, one time in four on bosses. The card of a place tells you which heart it has.
- Weather matters. In a thunderstorm Storm Glass strikes twice as often, and you find twice as much of it. Each heart has weather of its own.
- Choose a heart in the forge window while you craft a piece, or set it later in the Temper and heart tab of the Melee, Ranged and Arcane Workshop. Any old piece can get one.
- Gear from bosses and from dungeon chests comes with a heart one time in four. You see it in the name, as in Iron Sword of Rime. Shops sell only plain pieces.
- Hearts can be sold, traded and auctioned like any other material. Dismantling a piece saves its heart one time in two, and auto-dismantle never touches a piece that has one.
- The guide has a new page under Gathering & crafting: The six hearts.

## v0.37.5 — The Bank (2026-12-23)

- Every city of the world has a bank now, among its Shops. It is one bank with many doors: what you leave in one city you can take out in any other.
- The account keeps your gold safe. A monster that beats you takes 10% of the gold you carry and another hero 5%, but never what is in the bank. Putting gold in and taking it out is free.
- The vault keeps items and materials and opens in every city. There are five sizes, from 15 items and 1,000 materials for 2,000 gold to 100 items and 20,000 materials.
- Deposits: lock gold away for 3, 7 or 30 days and get 1%, 3% or 15% more back. All your deposits together can hold 5,000 gold for each of your levels.
- Loans from level 20, for 7, 14 or 30 days. The first one is small. Every loan you pay back in time lets you borrow more, and the value of your houses counts too. If you pay early, you pay less.
- If you do not pay in time, the bank adds 10% once and keeps half of all gold you get until the debt is paid. It never takes items or houses, and the debt never grows any further.
- Your hero card shows the gold in the bank and when a loan is due. The guide has a new page under Cities: The bank.

## v0.37.4 — Cloth and Bone (2026-12-23)

- What a monster leaves depends on what it is now. Beasts leave hides, people leave rags and sometimes a gem, the dead and the spirits leave essence, golems and elementals ore and gems, plants herbs and wood. Before, only the damage a monster dealt decided it.
- The list of monsters of a place shows small marks for what each of them leaves, and a monster's window tells you how often and how much. So you can choose your hunt by what you need.
- New material: cloth. Weave three rags into one cloth at the Arcane Workshop. There are 18 kinds, from Homespun to Worldwoven, and Tailoring makes them.
- Robes are made of cloth now, with a few herbs for the dye. Before, each of them took cut gems. Backpacks and tents need some cloth too, and paper hats are made of rags.
- Robes can be tempered, like all other armor. The 18 cloths give 18 new tempers made for casters: more health or mana, a shield at the start of a fight, stronger spells, better healing, and more.
- The trade that works with a material helps you find it: the better your Tailoring and your needle, the more often people leave rags. The same goes for Mining and Herbalism with golems and plants, and for Skinning with beasts, as before.
- Taking a robe apart gives cloth or rags, and the towns order cloth as well.
- The guide has a new page under Gathering & crafting: What monsters leave.

## v0.37.3 — Open Doors (2026-12-23)

- Your house can have guests. You decide who may come in: nobody, your friends, your guild or everybody. Guests see your rooms, your trophies and the guest book, never your chest.
- Every guest can leave one line in the guest book.
- Guest room, the sixth kind of room: a guest who sleeps there gets full health and mana and learns up to 16% more for 12 hours. It takes up to 8 guests a day.
- Home Street has a second page, Other houses: the houses of your friends and your guild, and the ten finest houses of the city. Size, rooms, trophies and guests make a house fine.
- Your workshop can be open to others, for free or for a part of the city's fee. They bring their own materials and work with the bonuses of your workshop, and the gold waits in your till.
- Craftsmen's Row shows which workshops of other heroes are open to you, with grade and price. A masterwork workshop can now serve a whole guild.
- Guilds can build Home Street in their own cities. A fifth of the gold paid for houses and rooms there goes to the city. If the city falls, houses and workshops move to the nearest city of the world and nobody loses anything.
- Your items and materials are together under The chest now.
- The guide has a new page under Cities: Guests and other houses.

## v0.37.2 — Ships of Your Own (2026-12-23)

- You can own a ship. Nine cities have a new Port section with a Shipyard and a Harbour: Kaldhavn, Bellquay, Lionhaven, Cindermouth, Mosshithe, Bannerhaven, Varrow Landing, Dustwater and Last Wharf.
- First comes the shipwrights' licence. It costs 25,000 gold, once, and it is good in every port.
- Then you build. Choose a hull, one of four builds, and the material of every part: planks, fittings, sails, the gem of the figurehead and the paint. Any tier will do. Each of the 90 materials gives the ship something of its own and changes how it looks.
- The gold is paid when the keel is laid. Bring the materials bit by bit, from your bag or your house in the city, and let friends bring some too.
- Two hulls to begin with: the Skiff for two heroes, and the Cutter for four, from Sailing 15. The Brig, the Frigate and the Galleon come later.
- Hire sailors, buy rations, open the chart and set sail. The sea is made of 634 waters, and you sail from one to the next, wherever you like. Tap a water or choose a port, and the quickest way is drawn on the map. The voyage goes on while you are away.
- The sea is not the land. The wind turns and helps or hinders you. The lookout sees storms, waters without wind, shoals full of fish and wrecks to search. Far out the water gets rougher, and only a well-built ship gets through.
- Drop anchor anywhere: fish, go ashore on any land by the water, and row back to your ship later. This is the way to the seven groups of islands. No ferry goes there.
- Friends can come along. The captain chooses the way.
- The hold carries materials beside your Resource Bag: 500 in a Skiff, 1,500 in a Cutter.
- A ship is never lost. When the hull is gone, it is towed to the nearest port, and a quarter of its cargo stays in the sea.
- Sailing is a new skill. It grows with every mile, and faster in storms.
- Two new pages in the guide, under World & travel: A ship of your own, and At sea.

## v0.37.1 — Orders of the Town (2026-12-23)

- The craftsmen of the cities ask you for work now. Walk into any city workshop, and its craftsman has two orders for you: a few swords, a dozen planks, some healing draughts. They ask only for what your own skill can make.
- Orders pay well: what the Junk Dealer would give for the goods, and on top of it as much as 8 to 18 ordinary fights of that level bring. They also teach you the craft.
- You can fill 6 orders a day in all cities together. The more you have filled, the better the craftsmen know you: five ranks, from New here to Master of the towns. Each rank pays 10% more and allows one more order a day.
- From the second rank on they also ask for special work: a piece with one certain temper, of a higher rarity or of better quality.
- "Make it" on an order opens the right pattern in the workshop, with the temper, the rarity and the number already picked. Pieces another player made are welcome too, but only your own work teaches you.
- The Quests tab lists your open orders and leads you back to the workshop that asked.
- The guide has a new page under Gathering & crafting: Orders of the town.

## v0.37.0 — Room by Room (2026-12-23)

- A house has rooms now. A cottage has space for one, a town house for two, a stone house for three, and a manor or a great house for all five. Each room has three levels.
- Cellar: the chest holds more, up to 100 more items and 40,000 more units of materials.
- Kitchen: what you cook at home gets better, burns less often and is done sooner.
- Garden: put one herb, vegetable or grain into a bed, come back hours later and pick up to twelve. It teaches Herbalism, and one button picks everything and plants again.
- Study: while you are Rested you learn up to 30% more from gathering and crafting.
- Trophy hall: hang up the bosses you have beaten. Each one gives 1% more XP from fights while you are Rested.
- The guide has a new page under Cities: The rooms of a house.

## v0.36.9 — Walls of Your Own (2026-12-23)

- You can build a workshop of your own. On Craftsmen's Row, next to Home Street, there are six building plots in every city. Bring planks and other materials, in as many trips as you like, and the builders put the workshop up. It costs no gold, it stays yours, and you pay no fee for the work there, tempering included, however much you make.
- Your own workshop has five grades, up to a masterwork workshop. Each grade takes more planks and materials, makes better patterns possible, gives the pieces more quality and lets you work faster. You can use the workshop while it is improved.
- With a house in the same city, the builders take what is missing straight from its chest.
- The city's own workshops stay as they are.
- The guide has a new page under Cities: Your own workshop.

## v0.36.8 — Eighteen Tiers (2026-12-23)

- Gear and materials have eighteen tiers now instead of ten. Up to level 70 a new tier opens every five levels, so the next better sword is never ten levels away.
- Five new tiers lie between the old ones and at the end of them: Rimesteel (level 35), Moonsteel (45), Sunbrass (55), Kingsgold (65) and Vaelsteel (70). Each one has its own ore, wood, hide, herb, gem and essence.
- Lands give what fits their own level. A mine in a land of level 45 gave Duskiron, now it gives Moonsteel. Duskiron itself comes from lands of level 40 to 44.
- Three more tiers are for masters: Godmarrow (item level 75), Gloomsilver (80) and Worldsteel (90). A hero of level 70 can wear them with a skill of 90, 95 and 100 in that kind of weapon or armor. A craftsman needs the same skill in the trade to make them.
- No shop, no trade post and no Junk Dealer sells anything of the three highest tiers. Their raw materials lie under dungeon guardians of level 65 and more: Godmarrow on the first three floors, Gloomsilver from the fourth floor on, Worldsteel under the seventh.
- 80 new materials and 776 new pieces of gear, tools, arrows and camp gear, each with a pattern in the workshops. Shops sell the ones up to level 70 too.
- 24 new tempers. Rimesteel, Moonwillow, Griffin Leather and the others each have a nature of their own, and like every temper they work with a body of any tier.
- What you have stays as it was. The old ten tiers keep their names, their strength, their price and the skill they ask for. The skill for the new ones lies in between: 55, 65, 75, 84 and 88.
- A piece above item level 70 says so: its level is shown, and next to it that it is worn from level 70.
- The guide has new tables with all eighteen tiers: level, skill, names of every material and what an hour of work brings.
- Fixed: the box for how many pieces to make could show a bigger number than the workshop would really make.

## v0.36.6 — A Wider Sea (2026-12-23)

- The world map is two and a half times as big. Every kingdom, capital, city and land stands where it was. All of the new room is sea, and what lies in it.
- Seven groups of islands rise from the water, 53 islands for levels 20 to 70: the Candle Isles, the Cutpurse Keys, the Parrot Isles, the Giant's Steps, the Saltbones, the Long Floes and the Storm Teeth.
- 265 new monsters live there. Every island has its own lord, its own loot, a mine, a wood or a herb patch, and a place to fish. Every group has a harbour village with a trade post and a hearth.
- No ferry sails to the islands. You will need a ship of your own to get there, and that is what comes next: a shipyard licence, ships built from the materials you choose, and a sea you cross step by step.
- Six new port cities: Kaldhavn in Kaldmark, Bellquay in Duskmere, Lionhaven in Sunreach, Cindermouth in Varnholt, Mosshithe in Sylvarran and Bannerhaven in Valdremar. You can walk there today. Each has everything a city has, a Merchant Embassy and Home Street included, and a wharf to fish from.
- At the edge of the world three lands show through the mist: Whalefall (levels 71 to 80), the Sunless Coast (81 to 90) and Worldsend (91 to 100). Nobody can land there yet. They are meant for parties.
- An anchor on the map marks a land with a port city. Seen from far away, the map has smaller dots and names, so the whole world fits on a screen.
- The guide has the ports, the islands and the far lands.

## v0.36.5 — A Door of Your Own (2026-12-23)

- You can buy a house. Every city of the world has a new section, Homes, and on Home Street Petra Lockett sells you a cottage for 3,000 gold. One house in each city, and every further one costs twice as much as the one before. A house has no upkeep.
- Your house has a chest for items and materials. What lies in it takes no room in your bag and cannot be sold or dismantled by mistake. It stays in that city.
- Your house has a bed. Sleep in it and you have full health and mana at once, and for 12 hours you are Rested: 10% to 20% more XP from fights (Auto-Battle too), gathering and crafting.
- A house grows in five sizes, from the cottage to the great house. A bigger one takes gold, planks, ingots and some time, and gives you a bigger chest and a better bed.
- The guide has a new page under Cities: Your own house.

## v0.36.4 — Temper and Honest Pay (2026-12-23)

- Work pays. An ingot, a plank, a sheet of leather or a cut gem sells for a fifth more than its raw materials and the fee, and a weapon, a piece of armor or a ring that you made sells for about 30% more than it cost. Before, most of them were made at a loss.
- The workshops ask a tenth of what the materials are worth instead of up to 13,328 gold. In return the better metals take more of themselves: a heavy chest plate is 2 ingots of Copper, 5 of Starsilver and 15 of Heartstone.
- Raw materials sell for more: 4 gold for Copper, 30 for Starsilver, 49 for Heartstone. An hour of gathering now brings about as much as an hour of fights.
- Under every recipe you see what it costs and what it sells for.
- Monsters carry a third of the coins they did (half at level 1). They leave two to four hides at once instead of one, twice as many when they ambush you and five times as many when they are a boss. Magical ones leave two essences from Emberite on. A monster's window now lists its materials.
- Every quest, every bounty and every task of the Royal Court pays two thirds more gold. That is the best way to earn it now.
- The Junk Dealer pays the full price for gear that a hero made, and half for gear that was found or bought.
- Gear of the higher tiers comes apart into more material, about a third of what it takes to make. The smallest pieces of the low tiers give raw materials instead of a whole ingot.
- Weapons, shields, heavy, medium and light armor can now have a temper: a second material that says what the piece is like. The body still says how strong it is.
- Thirty natures, one for every metal, wood and leather. Copper is lively and strikes faster, Silver is pure and burns undead and spirits, Blackiron is heavy and cracks Poise, Starsilver finds the weak spot, Thornheart bites back, Heartstone grows with you.
- Any tier works with any body, so old materials stay useful for good. What a temper gives grows with the tier of the piece.
- A new window for making weapons and armor: pick the piece, the body and the temper, and see it on the anvil in its two colors before you make it. All 28 kinds of weapons and every piece of armor have a drawing.
- The new Temper tab at the Melee, Ranged and Arcane Workshop tempers gear you already have, also from shops and monsters. A piece has one temper, and a new one takes the place of the old.
- Item cards, the auction house and trades show the temper on a line of its own, and the name of a tempered piece says it: a Pure Iron Sword.
- Auto-dismantle never touches a tempered piece. Taking one apart by hand gives half of the temper's material back.
- Robes take no temper yet. They wait for cloth.
- The guide has a page about it, with all thirty natures.

## v0.36.3 — Room to Breathe (2026-12-23)

- The shared skill tree is drawn much wider. Circles and perks stand well apart, and the perks are as big as before. Only the drawing changed: the same perks, the same roads, the same costs, and every point you spent is where it was.
- Every name in the shared tree now looks for a free place beside its perk, so names no longer lie on top of each other.
- From further away the perks are drawn a little larger. "Whole tree" leaves out the land you cannot see yet, so the rest is bigger.
- The four perks of the Wanderer's Path stand a little further round the middle, where nothing covers them.
- The tree of your subclass keeps its trunk and leaves when you look at the shared tree and come back. Until today only the perks came back.
- In other languages than English: after an update the game starts with the new words and keeps them on your device. Until today the Ukrainian words had grown too big to be saved, so new names stayed English.

## v0.36.2 — What the Work Is Worth (2026-12-23)

- Materials are worth the work they take. An hour of gathering, sold to the Junk Dealer, now brings about 60% of what an hour of fights does, at every level. Before, it was half at level 1 and twenty times as much at level 62.
- Copper, Iron and Silver materials sell for more than before, Blackiron for about the same, everything above for less: raw materials go from 3 gold (Copper) to 29 (Heartstone), and refined materials, gems, essence, fish and ingredients follow them. Oath materials, charter relics and caravan cargo keep their price.
- Gear that needs them costs the same fee as before, so the best materials are now for crafting, not for selling.
- The last three tiers of gear, tools and materials open at level 40, 50 and 60 instead of 42, 52 and 62. The gear is as strong as before and asks for a little less Strength, Dexterity, Agility or Intellect. Lands of level 40-41, 50-51 and 60-61 give the materials of the next tier.
- Every tier has the name and the color of a metal: Copper, Iron, Silver, Blackiron, Starsilver, Emberite, Thornheart, Duskiron, Skyforge, Heartstone. You see it as a badge or a coin beside items, materials, recipes and gathering places. No more "tier 3" and "T7".
- Filters by tier in the Resource Bag and the Item database know all ten tiers.
- The word tier is no longer used for rarity, for guild upgrades or for the lands of a guild war.
- Belts, backpacks, rings and other crafted jewelry sell for less at the Junk Dealer, like crafted weapons and armor do. Eighteen of the cheapest shop pieces cost 3 to 11 gold more.
- At night the gathering panel tells you before you start what working there would cost you, and a second helping of the same meal no longer resets the first one for a night away.
- The guide has the new numbers and all ten tiers.

## v0.36.1 — A Night's Work (2026-12-23)

- Auto-Battle, Group Auto-Battle and Auto-Gathering were taken apart and checked with all eighteen classes. The time you are away is now worked out hour by hour, each hour as it really was.
- Auto-Battle: combos, blows taken and broken Poise count for your growing nodes. Until today most of them were lost. A Mimic learns new Echoes in Auto-Battle too.
- Auto-Battle: a long night of a Necromancer or a Deathless is worked out in seconds, like everybody else's. Until today it was replayed blow by blow when you came back.
- Meals and drinks work for the hours they last, also while you are away. Until today an evening meal did nothing for the night, and with Auto-eat one breakfast fed all of it.
- Auto-Gathering: weather, drinks and ambushes count hour by hour, not as they are when you come back.
- Auto-Gathering in the wild: the dark now does what the guide always said, also while you are away. When it takes the last of your strength, the work ends. You keep what you gathered, and the lamp-wardens carry you to the nearest hearth for nothing. A town's own works and a guild's works are safe all night.
- The gathering panel warns you about the night, and in the dark it tells you how long your strength will last.
- Group Auto-Battle: beyond the hearth-light a group rests as slowly as a hero alone. When no camp fire can keep up with the dark, the run ends and says so.
- The Auto-Battle summary shows when a run really ended, and why. A group's finished run no longer says "Still running".
- Fights are worked out faster, most of all for groups and for heroes with many skills.

## v0.36.0 — A Calm Look Round (2026-12-23)

- Before the big update reaches everybody, all eighteen classes were sent through tens of thousands of moves of fights, parties, duels and Auto-Battle. This is what came to light and is put right now.
- Duels: a duel no longer stops when an Oathsworn forbids a skill, and a hero with an enchantment on the first blow can fall back again.
- Duels: a Mimic still knows your last skill after you have struck a plain blow.
- A fight begins two to three times faster for a hero with a big skill tree. The numbers are the same.
- The log of a party fight names the heroes properly: your own lines speak to you, the others' lines tell you who did what.
- The log of a duel puts its sentences together correctly for every class.
- In other languages than English: the logs of duels and of party fights can be read in your language now, down to the last line. Until today they were mostly English.
- The Ukrainian game has about 300 more texts, from the map and the market to the item database, and the newest classes use the words you already know from the rest of the game.

## v0.35.9 — An Empty Page (2026-12-23)

- There is a third class in Thornvale that is on no list. It is the last of them for now, and we know the least about it. It has nothing to do with the first two, and a hero of any class can find it.
- What we can say: close to the very middle of the Thornweb, a line has been left out. The next one has been rubbed out. Hold it up to the light.
- A writing desk stands in the open air at the edge of the Class Masters district. It always rains there. Ann O'Nym sits at it, and she says that a combo is only a sentence with two words in it.
- If you have already done what it takes, you do not have to do it again. The first hero of Thornvale to find the class is named to everybody. Taking it costs no gold: the points you have spent come back, and level and gear stay.
- The Curio shop sells quills in all ten tiers: feathers as long as a spear. They hit with Intellect and with half of your Spirit, reach 4. The Armorer has paper hats for people in robes. Twelve quills with a name of their own lie about in the wild. One of them was torn out of the end of something.
- A blot has come off its page and moved into the tavern. It is for hire. Hold it by the edges.
- The figure on your Hero page now holds the weapon you really carry. Until today it held a sword for every chain blade, lute, trident and deck of cards.
- The guide counts the classes that are on no list: there are three of them now.

## v0.35.8 — The Sea Keeps Accounts (2026-12-23)

- There is a second class in Thornvale that is on no list. We say as much about it as we did about the first one. It is for you to find, with a hero of any class, and it has nothing to do with the first.
- What we can say: far out on the Thornweb, past the Turning Glass, somebody has left wet footprints. There is a shell at the end of them. It is listening.
- An old boat lies keel up at the edge of the Class Masters district, with smoke coming out of it. Nan Saltmarrow lives there. There is always tea, and she has opinions about fish.
- What you have caught you can put back. Wherever you can fish, the Resource Bag has a button for it next to every fish and shellfish. Most of them only swim off.
- The first hero of Thornvale to find the class is named to everybody. Taking it costs no gold: the points you have spent come back, and level and gear stay.
- The Weaponsmith sells tridents in all ten tiers. They hit with Agility and with half of your Intellect, reach 3. The Armorer has sou'westers, light hats for people who expect rain. Twelve tridents with a name of their own lie about in the wild, and not all of them near water.
- A crab in a teacup has moved into the tavern. It is for hire. Do not ask about the teacup.
- The guide counts the classes that are on no list: there are two of them now.

## v0.35.7 — Somebody Is Digging (2026-12-23)

- There is a class in Thornvale that is on no list. No trainer teaches it, the guide does not describe it, and we are not going to tell you what it is. It is for you to find, with a hero of any class.
- What we can say: far out on the Thornweb, past the Grave Legion, there are two new nodes. They lead nowhere.
- A small hut has been built behind the last wall of the Class Masters district. The gravedigger, Old Tolliver, answers questions there. They are not always the questions you have asked.
- Watch your journal. Somebody may have a word for you when a fight has gone badly, or when it has gone well.
- The first hero of Thornvale to find the class is named to everybody. How it was done stays between them and whoever was watching.
- Whoever finds it may keep their old class. Taking the new one costs no gold: the points you have spent come back, and level and gear stay.
- The Weaponsmith sells grave spades in all ten tiers. They hit with Vitality, and he does not know who asked for them. The Armorer has shrouds, which fit everybody. Twelve spades with a name of their own lie about in the wild, mostly where you would expect them.
- A dog has been sitting by the door of the tavern for days. It is for hire. Marda has written "stray" on the card, because she had to write something.
- The guide has a page about classes that are on no list, and says how many of them there are and who found them.

## v0.35.6 — The Augur (2026-12-23)

- A fifteenth class: the Augur. It fights with Spirit and a deck of cards, in a robe and a veil, and it has known all along that you would read this. Its trainer, Madame Perhaps, waits in the Class Masters district in a tent with a lamp in it, and in every city that has class trainers.
- Your skills are a deck. You hold three of them at a time, a card you play goes away for a while, and at the start of every turn your hand is full again. An Augur has no cooldowns, only luck.
- Omens: lay a card face down and say what the foe is going to do, and when. If you are right, the card strikes by itself, and the bolder the guess, the harder it hits. It takes no turn.
- Certainty: every omen that comes true makes you surer, and every Certainty makes you stronger. A wrong omen takes one away.
- Doomreaders expect the worst. Their Certainty counts double, and It Is Written makes everything they have foretold happen at once, whatever the foe thinks about it.
- Fatebinders play for a row of three: a pair, three suits or, best of all, one suit. They toss a coin for double or nothing, throw away a hand they do not like, and take a wrong omen back before anybody has seen it.
- In a fight you see your hand as real cards, the omens that wait on the cloth in front of you, and an open eye for each Certainty. When you foretell, a table shows what every guess is worth. Your deck has a place of its own on the Skills page.
- In the ring your rival sees that a card is lying there, and not what it says. Auto-Battle can count the turns of a foe.
- Ten specializations: Nightreader, Stargazer, Bonecaster, Doomsayer and Hexturner; Gambler, Croupier, High Roller, Trickhand and Weirdkeeper. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.
- New gear: decks of cards and veils in all ten tiers, at the Curio shop, the Armorer and the Arcane Workshop. Thirteen decks with a name of their own wait in the wild.
- Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about the hand, omens and Certainty in the guide.
- The blindfold and the plumed helm now count as heavy armor, and the nightcap as a robe, like the rest of what their classes wear. They are made where the rest is made.
- The Augur's crest on the Thornweb is open. Its portraits are still being painted.

## v0.35.5 — The Hourkeeper (2026-12-23)

- A fourteenth class: the Hourkeeper. It fights with Intellect and the hand of a tower clock, in a robe and a nightcap, and it does not agree that what has happened has happened. Its trainer, Ottilie Late, waits in the Class Masters district among forty clocks, and in every city that has class trainers.
- Sand: you gain one every turn. For 2, 3 or 4 of it you take back one, two or three turns. Most of the health you have lost since then comes back, bleeding, burning and poison are gone, and a blow of yours that missed lands after all. It takes no turn.
- Remembrancers live in the past: what they did in the turns they take back happens again. They can also stop the clock, and then the foe forgets what it was about to do.
- Spendthrifts live on borrowed time: they act once more now and owe that turn. The more they owe, the harder they hit. Then the foe comes and takes its turn back, unless they have paid in Sand or won.
- Some skills land twice: once now, and once more two or three turns later.
- In a fight you see an hourglass with your Sand and a strip of time. On the left are the last turns, with what each of them would give back. On the right you see when an owed turn is wanted and when a blow of yours is going to land.
- In the ring anybody can take back the turn that a Spendthrift owes, whenever they like, and it is stronger the longer they wait. Auto-Battle knows what time it is.
- Ten specializations: Mainspring, Archivist, Bellringer, Nostalgist and Sandman; Early Bird, Procrastinator, Defaulter, Time Thief and Centenarian. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.
- Intellect makes an Hourkeeper faster as well: 0.3% attack speed for each point.
- New gear: clock hands and nightcaps in all ten tiers, at the Weaponsmith, the Armorer and the Melee Workshop. Twelve clock hands with a name of their own wait in the wild.
- Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about Sand, turns taken back and turns owed in the guide.
- The Hourkeeper's crest on the Thornweb is open. Its portraits are still being painted.

## v0.35.4 — The Marshal (2026-12-23)

- A thirteenth class: the Marshal. It fights with Strength and a banner spear, in heavy armor, and it tells everybody else when. Its trainer, Agatha Bellows, waits in the Class Masters district with nine geese, and in every city that has class trainers.
- Command: you gain one every turn and spend it on orders. An order takes no turn. Strike! makes somebody act once more: you, your companion, or a hero of your party. Shields up! guards you while you still act. Focus! turns every hand to one foe, and each new hand makes all blows on it stronger.
- Linebreakers plant a banner. Everybody by it hits harder and is hurt less, and more with every turn it stands. An order reaches the whole party there. Then you pull it out and charge.
- Tacticians write down three turns in advance: attack, skill, defend, in any order. Every step that comes true pays, and the last one decides how the plan ends. A defence that you planned for a heavy blow leaves little of it.
- Countermand: the foe forgets the move it has just announced.
- Orders work in party fights: one Marshal makes four heroes better. The banner and the hands under Focus! are seen by everybody.
- Ten specializations: Banneret, Lancer, Shieldcaptain, Drillmaster and Quartermaster; Strategist, Feinter, Skirmisher, Spymaster and Signaller. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.
- In a fight you see your Command as five pennants, the banner with a stripe for every turn, and the plan on a map. A green flag marks the buttons that keep to the plan.
- It all works in the ring and in battles for a land too. A rival sees that you have a plan, and not what it says. Auto-Battle knows how to command.
- New gear: banner spears and plumed helms in all ten tiers, at the Weaponsmith, the Armorer and the Melee Workshop. Twelve banner spears with a name of their own wait in the wild.
- Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about orders, the banner and the plan in the guide.
- The Marshal's crest on the Thornweb is open. Its portraits are still being painted.

## v0.35.3 — The Twinsoul (2026-12-23)

- A twelfth class: the Twinsoul. Two people live in one body, the Day and the Night, and each of them has a health bar of its own. It fights with Spirit and a twinblade, in light armor. Its trainers, Ilse and Otto, wait in the Class Masters district, and in every city that has class trainers. You will only ever meet one of them.
- Changing places: once a turn the one inside can step out. It takes no turn. Whoever is inside heals, and its bleeding, burning and poison wait with it. You fall only when both have fallen.
- The Day hits harder, the Night takes less. The world knows what time it is: by day the Day is twice as good at it, by night the Night is.
- Skills with a sun and skills with a moon: some things only one of them can do. Press such a skill, and they change places for it.
- The Kindred take turns kindly. Whoever has rested comes out stronger, and whoever goes in leaves a shield or some mana behind. Side by Side brings both of them out for two turns.
- The Riven do not. The one inside counts every insult and strikes with all of them when the door opens. At six it opens the door by itself.
- When one of them falls, the other stands up at once and fights alone, harder than before.
- Ten specializations: Lamplighter, Gardener, Go-Between, Night Porter and Dreamer; Firebrand, Rival, Quarreller, Cutthroat and Lodger. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.
- In a fight you see both of them, a sun and a moon, with the health of each and what it would mean to change places now.
- Two souls work in the ring, in party fights and in battles for a land too. Auto-Battle knows when to change.
- New gear: twinblades and two-sided hoods in all ten tiers, at the Weaponsmith, the Armorer and the Melee Workshop. Twelve twinblades with a name of their own wait in the wild.
- Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about the two souls in the guide.
- The Twinsoul's crest on the Thornweb is open. Its portraits are still being painted.

## v0.35.2 — The Oathsworn (2026-12-23)

- An eleventh class: the Oathsworn. It fights with Resolve and a two-handed vowblade, in heavy armor. Its trainer, Aldous Plainword, waits in the Class Masters district, and in every city that has class trainers.
- Oaths: you swear one before the first blow. I will not take one step back. Not a drop until it is over. It will be over before this candle is. Nineteen of them, and you bring three into a fight.
- Weight: every turn you keep your oath makes you hit harder. Harder promises carry more seals, and with four seals each turn is worth twice as much. Break your word by accident and all of it falls on you, followed by three turns of Shame.
- The Vowkeeper keeps the oath. The heavier it is, the less they feel. By My Word doubles the Weight for two turns, and nothing in the world can break the oath while it lasts.
- The Forsworn breaks it on purpose. Break It throws all the Weight at the foe, with no pain and no Shame, and the next oath can be sworn in the same turn.
- Forbidden moves: a Judge can tell the foe not to use its special moves. It may do it all the same. It will regret it.
- The oath book on the Skills page keeps your three oaths in order and counts the fights won with each. Ten great oaths wait behind the keystones of the subclass trees, one for each specialization.
- In a fight your oath lies in front of you on a sheet of paper, with its seals. A cracked seal on a button means that pressing it breaks the oath.
- Ten specializations: Judge, Pilgrim, Silentiary, Martyr and Gatewarden; Perjurer, Turncoat, Avenger, Renegade and Blackguard. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.
- Oaths work in the ring, in party fights and in battles for a land too, and your rival can read yours. Auto-Battle keeps its word.
- New gear: vowblades and blindfolds in all ten tiers, at the Weaponsmith, the Armorer and the Melee Workshop. Twelve vowblades with a name of their own wait in the wild.
- Also new: three answers, a companion for hire at the tavern with a tree of its own, lessons at the trainer, and a chapter about oaths in the guide.
- The Oathsworn's crest on the Thornweb is open. Its portraits are still being painted.

## v0.35.1 — The Artificer (2026-12-23)

- A tenth class: the Artificer. It shoots with Dexterity and a crossbow, and it carries a boiler on its back. Its trainer, Odile Brasswick, waits in the Class Masters district, and in every city that has class trainers.
- Pressure: the boiler heats up every turn and with every skill, and the hotter it is, the harder your machines and mixtures hit. At 10 it bursts over everyone, you included. Defend to let some steam out, or vent all of it at the foe.
- The Siegewright builds machines in the middle of a fight: a turret, a wall, a coil, a battering ram. Use the same skill again and the machine gets another part, up to three. A Siegewright's machines never run down. They stand until somebody breaks them.
- The Flaskmaster carries four reagents. Tap any two and throw. There are ten mixtures, nobody tells you what they do, and each one gets its page in your recipe book after a fight you win with it.
- Mixtures cost no mana and have no cooldown. You can throw one every turn for as long as the vials last, and one vial fills up again each turn.
- Ten specializations: Turretmaster, Ironclad, Clockmaker, Saboteur and Boilermaker; Bombardier, Distiller, Mutagenist, Smokemaker and Gilder. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.
- Machines, mixtures and the burst work in the ring and in battles for a land too. Auto-Battle builds, mixes and opens the valve in time.
- New gear: crossbows, which reach 4 steps and go through part of the armor, and goggles, in all ten tiers, at the Fletcher, the Armorer and the workshops. Twelve crossbows with a name of their own wait in the wild.
- Also new: three answers, the Brass Porter for hire at the tavern, a companion tree, lessons at the trainer, and a chapter in the guide about the boiler, the machines and the mixtures.
- The Artificer's crest on the Thornweb is open. Its portraits are still being painted.

## v0.35.0 — The Mimic (2026-12-22)

- A ninth class: the Mimic. It fights with Agility and a chain blade, and it learns by being hit. Its trainer, Tamsin Twice, waits in the Class Masters district, and in every city that has class trainers.
- Echoes: live through a special move of a monster, win the fight, and the move is yours. Twenty moves are out there. Echoes have slots of their own, so they never take room from your other skills.
- Sixty great Echoes, one for the last guardian of every dungeon, from Gnawed Through to the ones at level 70. A Mimic wears one of them from level 10.
- Clash: use the Echo of a move in the very turn the foe is about to make it. Yours hits 50% harder, its move and its strike are lost, and its Poise cracks twice. The fight screen marks the moment.
- The Ravener eats what it beats. Hunger grows every turn, and the next Echo swallows all of it for more power and health. It also wears hides, the traits of beaten monsters: eighteen of them, from a shell to a pocket full of gold.
- The Doppelganger becomes the one it fights. The more alike you are, the softer you are hit, and at full Likeness your next Echo is a perfect copy that clashes with anything. Borrowed Face does whatever the foe is about to do.
- Ten specializations: Stonehide, Wyrmblood, Packlord, Gorger and Broodmother; Copycat, Facestealer, Understudy, Nullblade and Echoer. Each has skills, a crown and leaves of its own on two new subclass trees with 192 nodes.
- In the ring a Mimic clashes with the last skill of its rival and can repeat it. Everyone's last skill is shown to it under their name.
- New gear: chain blades, the first weapon that hits with Agility, and beast masks, in all ten tiers, at the Weaponsmith, the Armorer and the workshops. Twelve chain blades with a name of their own wait in the wild.
- Also new: three answers, a hired Masked Stranger at the tavern, a companion tree, lessons at the trainer, and a chapter in the guide with every move and what its Echo does.
- The Mimic's crest on the Thornweb is open. Its portraits are still being painted.

## v0.34.9 — Sixteen trees (2026-12-22)

- Every subclass branch is now a tree of its own: sixteen trees with about ninety nodes each, painted with a trunk, roots and five crowns with their own leaves and colours. There are 560 new nodes in all.
- The fork in the trunk changes your signature mechanic. A Warlord's Momentum can survive a heavy blow or hit harder for every step, a Skald's song can climb higher or play on after its finale.
- Each specialization has a crown: a fork, a circle of eight nodes around its keystone, a node that grows with your deeds, and two late powers with names of their own. The nodes that were all called Ascension and Pinnacle are gone.
- The Graft, from level 45, lets you take one named node from the crown of another specialization.
- Many powers now rewrite your skills: poison that lands all at once, creatures that stay longer, healing that leaves a shield, executions that work earlier, skills that cost nothing or are ready again at once. Skill cards show the numbers with everything counted in.
- New moments to build around: a critical hit that heals, a dodge that shields you, a fight that makes you stronger with every turn, a song, a boon or a creature at your side.
- The roots hold the late levels, with a node for combos or answers and a cursed node that gives a lot and takes something.
- More branch points: 1 at level 10, then 2 every 5 levels, 25 at level 70 (it was 21).
- Your hero is moved to the new tree and keeps the named nodes that fit. Resets and refunds are free for 7 days.

## v0.34.8 — Living magic (2026-12-22)

- Fourteen living enchantments wait for their moment: more damage with combos, at night, or to a foe whose Poise is broken, less damage taken while you are badly hurt, health for every kill, mana for every combo. Find them at the Enhancement Center and, now and then, on loot.
- Nine grand enchantments with a name and a power no other line has. The Fifth Bell doubles every fifth hit, Last Breath keeps you standing once a fight, and Old Hunger grows with every fight you win. One fits on a weapon, one on armor and one on jewelry, on rare gear and better.
- The last eight runes are here, so the old alphabet is whole: 24 runes, and each one is a letter.
- Rune words: three runes in one item, in the right order, spell an old name and wake its power. Eight words are written at the Enhancement Center. Eight more are secrets with a riddle, and the first hero to spell one is named for everyone.
- Eight new Sigils that are not on the Thornweb. Bind them from two runes: Kindler makes a plain hit open a state, Closing does the opposite, Patience rewards a skill you save, Moon likes the night.
- Six curses are bargains now: they take something and give something for it. Things from the Junk Dealer's cart can carry them. Keep one or have it lifted.
- The guide has new chapters about grand enchantments, rune words, curses and bargains.

## v0.34.7 — The wide web (2026-12-22)

- The Thornweb, the skill tree shared by all classes, is new: 1,191 nodes instead of 838, with a new painted look. Vines of bronze, gems that light up when you own them, painted crests and a road of gold that shows your hero's way.
- Seven new lands stand between the old ones: Mimic, Artificer, Oathsworn, Twinsoul, Marshal, Hourkeeper and Augur. These classes come one by one in the next updates and their crests stay closed until then, but everyone can use the powers of their lands today.
- Gates: four pairs stand on opposite sides of the tree. Opening a pair costs 3 points and puts you on the other side, and you can grow from both gates. A hero can keep one pair open. The road from the Warden to the Priest used to cost about 28 points.
- Circles: own a whole circle of nodes and it wakes one more power, from a shield at the start of every fight to mana for every combo.
- Forks give you one of two powers, never both: stronger against fresh foes or against dying ones, stronger at night or safer by day, a quicker answer or a stronger one.
- Growing nodes get stronger with what your hero does: blows taken, fights won at night, combos landed, bosses defeated. What you do counts even before you learn the node.
- Cursed nodes give a lot and take something for it. Combo and answer nodes change how combos and answers work: a second answer before it has to rest, a combo that leaves its state on the foe, health and mana for a foe whose Poise you break.
- Fourteen new keystones with new ways to fight, seven on the outer ring and seven at the far edge.
- The far edge of the tree lies in fog. It opens where your hero owns a node near it.
- Every hero moved to the new tree: it was grown again from your crest towards everything you owned, and points that did not fit are free to spend. Resets and refunds of single nodes are free for 7 days, so try things out.
- Find and filter lists what it finds with the price of the road, and can light up one kind of node. The road to a node tells you which forks and curses stand on it.
- The tree moves smoothly on phones, and small nodes and names step back when you look from far away.

## v0.34.6 — Answers (2026-12-22)

- Every class has answers now: skills that fire by themselves on the enemy's turn. A Warden catches a crushing blow on the shield and throws it back, an Arcanist blinks away and leaves a fire behind, a Priest does not let a friend fall.
- There are 24, three for each class, at levels 12, 18 and 24. You keep one ready on the Skills page and change it for free outside a fight. An answer costs no mana and no turn, and rests for a few turns after it fires.
- Each waits for its own moment: an announced blow, a wound, a dodge, a foe that steps up to you, little health left, or a blow that would kill.
- Answers feed your combos. Many leave a foe Burning, Chilled, Cursed or Off balance, so your next skill can cash that in.
- Some answers also protect the members of your party: Last Wall, Not Yet, Mercy, Second Spring and One More Song.
- Answers work in the ring and in the battle for a land, with smaller numbers. Your rival sees which one you had ready only when it fires. Auto-Battle uses them too.
- In a fight a small chip shows whether your answer is ready. The guide has a chapter about answers under Combat.

## v0.34.5 — Skill combos (2026-12-22)

- Skills work together now. A skill that leaves something behind (a stun, a wound, fire, frost, poison, a curse or a mark) opens a state on the foe for 3 turns, and the next skill that only hits cashes it in: bigger hits, healing, poison that strikes all at once, fire that leaps to the whole pack. Seven states and seven damage types make 49 combos, and no two are the same.
- Every skill says what it opens or that it cashes in. In a fight the open states stand under the foe's health bar with the turns left, and a skill that would land a combo now lights up and says what it wins.
- Poise: every combo cracks a foe's Poise. When it breaks, the foe drops the move it was about to make, cannot strike that turn and takes 30% more damage until the end of your next turn. A combo at the right moment stops a wound-up blow.
- Duets: in a party you can cash in what a friend has opened. It hits harder, cracks more Poise and gives mana to both of you. Combos close together make a chain, and each link is stronger than the last.
- The Combo book, a new page under Skills. It writes down every combo you land, and every page makes all your combos a little stronger.
- Twelve secret grand combos. The book has only an old riddle for each. The first hero of Thornvale to land one is announced to everybody and stays in the book of every player.
- Combos work in the ring and in the battle for a land too, with smaller numbers. Auto-Battle uses them on its own.
- The guide has a chapter about combos under Combat.

## v0.34.4 — The road to level 30 (2026-12-22)

- The story of your banner goes on. The steward in your capital now has quests all the way from level 10 to 30: a different story for each of the seven sides, with lands, dungeon guardians and bosses. Three of them pay with a gift of the crown made for your class: a ring around level 15, a necklace around 21 and an artifact at 30.
- The Free City of Ashcross gets three new places right under its square: the Toll Cellars (levels 11 to 15), the Glass Gardens (16 to 21) and the Crater Stair (22 to 30), with twelve new monsters and three bosses.
- Every city and port has a Bounty board by its gate. Until now the only one hung in Hearthmoor, where nobody can go back. Every land has a bounty, every land with a boss a Wanted notice, and a board shows the ones that suit you best with the length of the road.
- The Next step card stays with you up to level 30. It shows the way to lands and through dungeons, tells you when a subclass, a specialization or skill tree points wait for you, and offers a bounty near you while the story waits for your next level.
- Fairer fights at levels 11 to 21: ordinary monsters had grown faster than your gear and skills, and one fight in six was lost at level 14. They have less health and attack there now, and reach their full strength at level 22.
- Other monsters hear the noise of a fight only during its first 8 turns, and a little less often (12% a turn instead of 15%), so a long fight no longer gets longer and longer.
- Bows deal 10% less damage at point blank instead of 25%.
- Proctor Varian in the Buried Archive has less health and no longer regrows it: a bard could hardly beat him.
- The choice of a subclass or a specialization stands at the top of the Skills page when it is open.
- About a thousand monsters of the outer lands had only a small symbol. Each now has a painted portrait of its kind.

## v0.34.3 — City sections you can hit (2026-12-22)

- The Shops, Workshops and Class Masters of a guild city are now coloured blocks between its main streets, with a big picture and a name. The whole block is the button, not just its picture.
- Tap a guild city that is small on the map and the map brings it closer, so that its sections are easy to hit. On a phone the panel folds away for it and opens again when you pick a section.
- The picture of the city in the panel works the same way: tap a section there to open it. The city's name under a section's title takes you back to the square.
- A city has as many blocks as it has sections, whatever their number. With three sections or fewer, each one has its own fixed place, the same in every guild city.
- Fixed: picking another guild city in the land you stand in could show the place you stand in instead.

## v0.34.2 — A better first hour (2026-12-22)

- New heroes get a Next step card on the map: what the story asks for now, and one button that walks you there (road, path and street, one after another) or does it. It is also a line on the other pages and on the result of a fight.
- The card looks after a young hero (up to level 10): it spends attribute points for you if you like, puts found gear on empty slots with one press, and tells you to rest before a fight when you are badly hurt.
- The first page has one big button, Play now. Making a hero asks for a name and starts; you choose your class on the isle, much earlier than before, in a window that compares all eight classes with your own portrait in each.
- Every capital has a hunting ground outside its gate for levels 6 to 10: seven new places, 28 monsters and 42 pieces of gear. Until now the nearest monsters were 30 to 50 minutes away and often far too strong. The steward's first quests lead there, and then to the land next door.
- Roads on Hearthmoor Isle take about 3 minutes instead of about 30. The long roads of the big world stay as they are.
- Fairer first fights: the Shingle Crab, the Moss Beetle, the Mouth Guard and the Briarsworn Assassin have less health, and nothing on the isle ambushes you if it is more than one level above you. A class initiation asks for three wins.
- Fixed: single presses of Gather and ordinary crafts did not count for quests (the story, errands and the Royal Court). They do now.
- Talking to people is quicker: the window opens at the quest, the answer buttons stay in view, and Take me there leads you to the place the quest is about. On the choice of a kingdom, the button to swear stays in view.

## v0.34.1 — A smoother map (2026-12-22)

- The world map is drawn in a new way. Zooming with the wheel, the buttons or two fingers is smooth from the whole world down to one street, and so is dragging: the map keeps sliding a little when you let go.
- The map opens faster and uses less memory. A slow phone draws it a little softer while it moves and sharp again when it stops.
- You can zoom out until the whole world fits on the screen. From there you see kingdoms, capitals and towns; the other lands get their markers and names as you come closer.
- Markers and names keep a readable size at every zoom, and names make room for each other instead of piling up.
- A tidier look: roads are pale tracks that bend instead of dotted lines, travel times sit on small plates, borders are fine ink lines with a soft band of the kingdom's colour, coasts have engraved shorelines, and trees and hills stand in groves.
- While you travel, your portrait moves along the road on the map.
- Less clutter: the shield on a marker now means that a guild or a hero holds the land (monster rulers are named in the panel), and the title, the compass and the stray river line are gone.

## v0.34.0 — A simpler screen (2026-12-21)

- The game has one menu now: a strip on the left on a computer, the bar at the bottom with More on a phone. The rows of buttons at the top are gone.
- Every section was tidied up. What you came for is at the top, one page at a time; explanations are under a small ⓘ beside their heading, and parts you rarely need fold away behind ▸.
- Places: the panel names the building you stand in, with the other buildings of the city in one row under it. A monster is one row: tap its name for its card. Forming a party moved to the Here now tab.
- City: shops, workshops, trainers, the tavern, stables, auction house, Junk Dealer and trade posts share one layout, with filters in one row. Cooking & camp has three tabs: Cook, Eat & drink and Camp.
- Hero: attributes are rows with their + buttons, the numbers are grouped (attack, defence, recovery, speed), and the tools fold away under the figure. Quests show the goal and your progress first and the story after it.
- The fight window keeps the bars, the monster's intent and the buttons, and puts its rules and special attacks under ⓘ. The panel of a land on the map starts with its ruler and the way there.
- Settings has three pages: Display, Account and App. Text on a computer uses the same clear face as on a phone.
- The guide has a new page, Where everything is, and every category is a list of headings: tap one to open it. The search still looks through everything.
- Admin panel: a hero opens beside the list, with pages for Give, Change, Items, Account and Log; moderation is split into Reports, Find a hero, Muted and banned, and Chat rules.

## v0.33.9 — Cooking & camp (2026-12-21)

- New 🍲 Cooking & camp window: a button in the top bar (or key K, or More on phones) opens it from anywhere. The Cook & eat tab holds the pot, the Larder, Hunger and Thirst. The Camp tab holds everything about your camp: making it, feeding the fire, who may sit at it, other fires in the place, and your camp upgrades. The Pouch and the sky window point there.
- Camp upgrades are easy to find now. For each kind of camp gear (bedroll, tent, spit, cauldron, clay oven, ward stakes, Hearth-Stone) the Camp tab shows what you have packed, what it does, what the next tier does and how to get it: the Toolmaker's tier 1 with its price, and the General Workshop recipe for the next tier with your profession level and the materials you hold. In a city, buttons walk you to the Toolmaker or the workshop; standing there you can buy or craft right from the tab, and pack the result.
- Every burning camp is now a cooking fire: pots cooked there (yours, or one you sit at) roll quality a little better, a quarter of a Kitchen's bonus for every method but Raw. A spit, cauldron or clay oven in the kit still raises its own methods up to the full Kitchen bonus.
- Auto-eat (a switch on the Cook & eat tab, off until you turn it on): when a fight starts with no meal working, you eat the strongest meal in your Larder, and when you start gathering with no drink working, the strongest drink. Auto-Battle eats too.

## v0.33.8 — Winning lands back, allies at the walls (2026-12-21)

- Winning a land back: the defenders of a war can now besiege a claimed land they lost in it. A land that changed hands rests 12 hours before the next siege of the same war. A land won back returns to the guild it was taken from, also when an ally wins the battle, and it gives the defenders the same 40 points of war score.
- Allies at the walls: heroes of allied guilds that joined the war can now strike the walls or repair them for their side, with siege engines from their own guild's armoury. When a siege is declared, the allies of both sides are told in their guild chat.
- The Guild tab has four pages now: Members, Treasury, Diplomacy and Kingdom, with a number on the page where an offer waits for an answer. The war badge opens Diplomacy.
- Besieging the capital of a player kingdom: the confirmation now says that the battle comes after 3 hours, not 30 minutes.
- Fixed: a battle for a land could hang forever if soldiers left the garrison while it was being fought. It also held up other battles and duels on the server.

## v0.33.7 — War and kingdoms: the big check (2026-12-21)

- The war, siege and kingdom rules of the last nine updates were played through from start to end and corrected. These are the changes you may notice.
- Allies: a guild that joins an alliance while a war is still mobilising now gets the call to arms too. In a war only the allies who answered the call fight in its battles, on either side, and they now see the siege, its countdown and their part in it.
- Guilds at war with each other can no longer swear a pact or an alliance, and a guild cannot join the kingdom of a guild it is fighting.
- Peace: the paying side must really hold the gold and the land it promises when the peace is made. No peace can be made in the middle of a battle for a land; a siege whose battle has not begun is lifted by it. At the 7 day limit a war waits for the battle of a siege already declared.
- Sieges: an undefended guild land falls only when the 30 minutes run out, even if its walls are broken sooner, so its defenders always have the full half hour. The limit of 2 sieges a day and the 12 hours of rest after a siege that failed now count for each side of a war, so a friendly guild can no longer use them up to shield a land.
- Glory: at most 30 Glory from the same enemy guild in 30 days, the 6 Glory for holding every claimed land needs a war of at least a day, and the same hero counts for the war score at most 3 times a day.
- Fixed: giving up the crown failed with an error, and so would taking in or losing a vassal.
- Fixed: in the battle for a land on a computer the picture covered the title and the turn clock. On phones the siege buttons now come before the explanation. The war badge opens the Guild tab right at Diplomacy.

## v0.33.6 — Living kingdoms (2026-12-21)

- Player kingdoms are alive now. Any hero can join one, from the harbour of Hearthmoor or by changing sides, as long as there is room: 15 heroes for each land the kingdom holds. The side picker shows who rules it and how full it is.
- Vassals: independent guilds in the founders' alliance can pledge themselves before the crowning, and their lands count toward the 8 the realm needs. Later any independent guild with land may ask, and the Monarch accepts. A vassal keeps its lands, treasury and leader, its heroes become citizens for free, and it can leave by declaring independence.
- Crown treasury: the Monarch sets a tax of 0 to 10% on the gold the kingdom's guilds collect from their settlements and cities. Anyone in the kingdom can give gold, and the Monarch can grant it to the kingdom's guilds. Upkeep is 500 gold a day per crown land; from the third unpaid day the outermost land leaves the crown, one a day, until the upkeep is paid again.
- Fronts: 14 days after the crowning up to two bordering kingdoms open a front against the new one. A full war meter there wins 5,000 gold in tribute; a crown that cannot pay loses its outermost land. The capital has its own war board, Royal Court and Guild Hall upgrades (once the guild has built a Guild hall there).
- The War of the crown: a capital can be claimed and besieged only while its kingdom has 4 crown lands or fewer. That battle comes 3 hours after the siege is declared, behind walls six times as thick, with 30 crown soldiers and the vassals' heroes on the defenders' side. If the capital falls, so does the kingdom: the conqueror takes the city, the crown treasury and 20 Glory, guilds become independent and keep their other lands, and every hero may choose a new side once for free.
- The Monarch can also give up the crown. A guild whose kingdom ended waits 30 days before founding another.
- Fixed: the refusal when there are already 2 player kingdoms showed the wrong text in Ukrainian.

## v0.33.5 — Founding a kingdom (2026-12-21)

- Founding a kingdom: an independent guild with the Royal charter, holding 8 lands joined by roads with a guild city among them, can proclaim a kingdom of its own on the Guild tab, for 100,000 gold and the Crown regalia (30 Heartstone Ingots, 30 Heartwood Planks, 60 Starsilver Ingots). The leader names it, chooses which of the guild's cities becomes the capital (the others stay as its towns) and picks one of six royal edicts, each an advantage with a drawback.
- The coronation takes 7 days. The whole server is told, and any guild may declare war on the founders, with no new-land shield and no outnumber surcharge. If the realm drops below 8 joined lands or loses its capital, the coronation fails and half the gold is lost; the leader may also give it up for half back.
- On day 7 the kingdom is crowned as a new side: the guild swears to it and all its heroes become its citizens. At most 2 player kingdoms can exist (or be crowned) at a time. Other heroes joining, vassals, a crown treasury, fronts with the old kingdoms and the War of the crown come in a later update.

## v0.33.4 — Guild Hall upgrades (2026-12-21)

- Guild Hall upgrades: every guild star opens one tier of upgrades, bought by the guild leader at the Guild Hall of a kingdom capital (Skarnhold, Emberdeep, Lirethal, Saltgrave, Aurelis, Crownwatch or Ashcross) with gold from the treasury and materials. Stars are never spent. Find them on the Guild tab, under Diplomacy.
- Tier 1: War banner (your banner over your lands on the World map and on the Guild ladder) and Quartermaster (garrison soldiers 10% cheaper to hire). Tier 2: Mason's guild (siege repairs 25% stronger) and War chest (declaring war 10% cheaper). Tier 3: Fourth claim (a war may claim 4 lands) and Outriders (faster to a land your guild besieges or defends). Tier 4: Barracks (garrisons hold 25% more soldiers) and Drill yard (garrison soldiers +15% health in the battle for the land). Tier 5: the Royal charter, the right to found a kingdom, with a gold-rimmed crest.
- A guild that loses stars as Glory fades keeps what it bought, but upgrades above its stars switch off until it earns the stars back. Upgrades never raise heroes' own combat stats.

## v0.33.3 — War badge and war map (2026-12-21)

- A war badge beside your hero's name: while your guild is at war it counts down to the next thing that matters (a war opening, the battle of a siege by or against your guild) and opens the Guild tab. It updates with the game's heartbeat, with no extra requests.
- The war layer on the World map: lands of guilds you are at war with are ringed in red, your allies' lands in blue, and the lands your guild's wars claim carry a ⚑ flag.

## v0.33.2 — Kingdoms and the battle for the land (2026-12-21)

- Kingdoms and the battle for the land, the fifth part of the new war system. A land a guild takes in a siege from a guild of another kingdom now pushes the kingdom front between the two kingdoms 10 points toward the winners.
- More war score: plundering a settlement of the enemy gives +3 (at most 5 a day per side), and a war or supply contract done on a front against the kingdom of a guild you are at war with gives +2 (at most 10 a day per side).
- No glory in bullying: declaring war on a side with under half your heroes costs 5 Standing, 10 under a third and 15 under a quarter.
- Underdog bonus: when the attackers' heroes on the field outnumber the defenders' by more than 1.5 to 1, the defenders get +10% health and damage for every further 0.5 of the ratio, up to +30%.
- Reinforcements: a hero of either side who reaches the land after the battle for it began joins the battle at the start of every 10th round (rounds 11, 21, 31 and on).
- A siege can now be declared from the land itself or from a land next to it by road.
- Crown soldiers: a kingdom guild defending its land against a guild of another kingdom, or an independent guild, can hire up to 30 crown soldiers for that one siege, at the garrison price each, until the battle begins. They fight beside the defenders as one company.

## v0.33.1 — War score, peace terms and Glory (2026-12-21)

- War score, peace terms and Glory, the fourth part of the new war system. Each side of an open war now earns points: +40 to the attackers for a claimed land taken in a siege, +25 to the defenders for a siege beaten off, +5 to the defenders for each claimed land they still hold at the end of each war day, and +1 for each enemy hero beaten in the field (at most 15 a day per side, nothing for beating a hero 10 or more levels below you). The score and what earned it show on the war card on the Diplomacy page.
- Peace terms: a peace offer can now carry terms: gold one side pays the other, one claimed land the paying side holds handed over, and a pact of 3 or 7 days after the truce. The other side accepts the terms as written, refuses, or answers with its own terms. Peace without terms is a draw.
- Enforced terms: a side 100 points ahead may end the war on its own terms and take 20% of the loser's treasury. At 150 points ahead it may also take one claimed land the loser holds.
- At the end of its 7 days a war is won by the side with more points. A war that ends because the attacker cannot pay its upkeep is won by the defenders.
- Glory and guild stars: a siege won against a guild gives 3 Glory, a siege held 2, a ruler's or crown land taken 1, a war won 10, defenders who kept every claimed land 6, and each ally on the winning side 4. Glory is halved when the enemy side has under half your heroes, and none is given under a quarter. Guilds earn stars at 10, 30, 75, 150 and 300 Glory; Glory fades by 10% each month. Stars show beside guild names on the Diplomacy page.
- Guild ladder: the Diplomacy page lists the guilds with the most Glory, with their wars won and lost, sieges won and held, and pacts kept and broken.

## v0.33.0 — Sieges with 30 minutes' notice (2026-12-21)

- Sieges with 30 minutes' notice, the third part of the new war system. Declaring a siege starts a 30 minute encirclement at once, in place of the 12 hours of warning and the 2 hour assault. Attackers strike the walls and defenders repair them as before; the walls start at a quarter of their old strength to fit the shorter time.
- A guild's land goes to the battle for the land at minute 30, walls or no walls. What is left of the walls shields the defenders for the whole battle: +25% armour at full walls, +2.5% for every 10%. Walls broken to nothing give the attackers Breach: +10% attack for their first 10 turns. Breaking the walls early no longer brings the battle forward.
- A ruler's land, or one held by no guild, must still have its walls broken inside the 30 minutes, or the siege fails.
- Allies fight: heroes of guilds in the same alliance as the besiegers or the defenders who stand in the land join the battle on their side.
- Quiet hours: no battle for a land may start between 00:00 and 08:00 Kyiv time, so the last siege of the evening is declared at 23:30. A battle already running at midnight is fought to the end.
- Limits: a land that held is safe for 12 hours (a land that changed hands for 24, as before), and a guild can face at most 2 sieges a day.

## v0.32.9 — Guild wars (2026-12-21)

- Guild wars, the second part of the new war system. A guild's land can now be besieged only during an open war with that guild, and only if the war claims that land. Lands held by no one, by a world ruler or by a kingdom's crown can still be besieged without a war.
- Declaring: the guild leader picks a guild that holds land, claims 1 to 3 of its lands and chooses when the war opens: 3 to 48 hours ahead. Both guilds, their allies and the whole server are told at once.
- Cost, from the guild treasury: 2,000 gold plus 1,000 for each claimed land's tier (1 to 5 by its level). It costs more if your side has over 1.5 times their heroes (times that ratio) or if your Standing is below 30 (×1.5), and half if your two kingdoms fight on a front. An open war takes 300 gold a day; a treasury that cannot pay ends the war.
- Not allowed: a war within one kingdom (independent guilds may fight anyone), on an ally, during a truce, on a guild with no land or whose first land is under 48 hours old, or more than 2 wars your guild declared at once. A pact can be broken by declaring anyway: Standing -25 and the Oathbreaker mark for 7 days.
- Mobilisation: until the war opens, the allies of both guilds get a call to arms and must accept to fight in it. The attacker can call the war off before it opens: half the cost back, Standing -5.
- Open war: heroes of the two sides can attack each other anywhere outside cities and the isle, whatever their kingdoms (shown as ⚔ At war beside their name). The attacking side can besiege the claimed lands.
- Ending: a war ends when one side offers peace and the other accepts (peace before it opens gives the attacker half the cost back), or after 7 days. Every war ends in a 72 hour truce. Leaving an alliance while it fights a war on your side is betrayal: Standing -20 and no alliance for 48 hours.
- All of this lives on the Diplomacy part of the Guild tab: a ⚔ War button beside each guild opens the declaration with the cost worked out, and each war shows its claims, sides, countdown and peace buttons.

## v0.32.8 — Alliances and pacts (2026-12-21)

- Diplomacy between guilds, the first part of the new war system. The Guild tab has a Diplomacy part: every other guild with its kingdom, members, lands, Standing and your relation to it (Allied, Pact or Neutral).
- Alliances: a guild leader offers another guild an alliance for 7 or 14 days, and its leader accepts or refuses. Up to 4 guilds can be in one alliance; a guild that joins later stays until the term ends. When the term ends the alliance ends, and the guilds can swear a new one. Leaving takes 24 hours' notice, which can be taken back. Guilds of two kingdoms at war on a front cannot be allies; independent guilds can ally with anyone. The founding guild's leader names the alliance and picks its colour.
- Pacts: two leaders agree on 3 or 7 days of peace. When wars come in the next part, guilds under a pact cannot declare war on each other.
- Standing: every guild has a Standing from 0 to 100, starting at 50. Each kept pact or alliance adds 2. Later, breaking your word will cost Standing, and low Standing will make wars dearer.
- Offers last a day. If a guild offers you what you have already offered it, the two offers meet and it is done at once.

## v0.32.7 — Trading goods (2026-12-21)

- The trade window takes materials and dishes too. Under Materials and dishes, put in up to 12 kinds of goods by count from your Resource Bag (ore, logs, herbs, ingots, ingredients and every other material) and your Larder (cooked dishes and drinks), then press Update goods. They change hands with the items and gold when you both accept.
- As with items, any change clears both accepts. The swap checks again that each side still has the goods, and that each Resource Bag has room for what comes in. Dishes go straight to the Larder and need no room.

## v0.32.6 — Camp gear (2026-12-21)

- Cooking and camps, part 5: camp gear. Six kinds in tiers 1 to 10: a Bedroll (healing at your camp ×1.5, up to ×2), a Tent (weather adds no gloom at your camp, and the night takes 3% less per tier), a Roasting Spit, Camp Cauldron and Clay Oven (pots cooked at your camp roll quality like in a Kitchen: roast and fry on the spit; boil, stew and brew in the cauldron; bake in the oven), and Ward Stakes (the dark finds you at camp 7.5% less often per tier).
- Pack one piece of each kind into your Camp kit with ⛺ Pack in the bag or from the sky window. Packed gear leaves your bag and works at your own camp, for every guest at your fire too. Camp gear has no rarity lines; only its tier counts.
- Where to get it: the Toolmaker sells tier 1 of each. The General Workshop makes tiers 1 to 10 with the same level steps as tools: bedrolls by Tailoring (herbs and leather), tents by Leatherworking (leather and planks), spits, cauldrons and clay ovens by Smithing (ingots, plus planks or ore), ward stakes by Woodworking (planks and essence). Any piece can be sold at the auction house, traded or mailed.
- The rare Hearth-Stone stops the gloom at your fire altogether. Only the last chest of a dungeon holds one (10%, the first time you reach the bottom).

## v0.32.5 — Where tools come from (2026-12-21)

- Better tools are easier to get. Every tool a smith or carpenter makes has extra chances to come out a rarity higher: 12%, plus 1% for each profession level above the recipe, up to 45%, and each further step is a bit less likely. A skilled smith now makes Rare and Epic tools now and then.
- Gatherers now and then find a forgotten tool where they work, at least Uncommon, of any profession.
- A dungeon guardian's chest holds a tool 30% of the time, at least Uncommon and better on deeper floors.
- Bag and tool slot details show a tool's power (quality and Smith upgrades).
- (Developers) Migration `0233_tool_sources.sql`: `tool_set_rarity`, `tool_rarity_bump` (hooked into `craft_untaxed` for recipes of kind 'tool'), `tool_find`, `tool_find_gather` (in `gather_finish_v0206`), `tool_find_chest` (in `dungeon_floor_cleared`); slot 'tool' only. Tunables `tool_up_*`, `tool_find_*` in `combat_tune`. Tests: `tests/db/tool_sources.test.mjs`.

## v0.32.4 — Tools that work (2026-12-21)

- Tools work for their trade now. A tool's quality and Smith upgrades give it power (Crude ×0.85 up to Masterwork ×1.3, +2% a level for the first 10 upgrades and +1% a level after, with no cap), and power multiplies everything its tier gives: gathering speed, extra units, gold back and extra pieces at a workshop, crafting quality.
- Rarity gives a tool work lines instead of combat stats: Uncommon 1, Rare 2, Epic 2 (stronger), Legendary 3, Mythical 4. Work speed, Yield, Finesse (gems and the next tier's material, better crafting quality), Steady hand (fewer ambushes at wild sites, fewer failed crafts), Thrift (crafting tools keep a piece's materials) and Learning (more profession experience).
- Tools you already own: their combat stats have become work lines, at least as many as their rarity gives now.
- Work enchantments: tools can be enchanted at the Enhancement Center, with work lines only. A line for the tool's own profession is the strongest; lines for every gathering profession, every crafting profession or every profession are weaker but help from any tool or jewelry you wear. Rings, necklaces and artifacts can be enchanted for work too, and now and then roll small work lines that help every profession.
- Cooking has its own tool: the Chef's Pot, in ten tiers, forged by smiths and sold beside the smithing hammers.
- The guide has a new part, How tools work, and item details show a tool's power.
- (Developers) Migration `0227_tool_work_stats.sql`: `tool_work(cid, prof)` (every key always there, 0 when nothing helps; the Cooking thread uses it), work keys `w_*` (the tool's profession), `wg_*` / `wc_*` / `wa_*` (every gathering / crafting / profession), `roll_item` work lines, gathering and crafting hooks, tools in `ench_slots()`, `prof_tool('cooking') = 'cookpot'`. Tests: `tests/db/tool_work.test.mjs`.

## v0.32.3 — Around the fire (2026-12-21)

- Cooking and camps, part 6: shared fires. Heroes in the same place can sit at your burning camp from the sky window and get its night rules while they stay. Pick who may sit: everyone, your party, guild and friends (the default), or only you. You learn a little Cooking for every hour a guest spends at your fire.
- Feasts: at a burning camp or in a city Kitchen, Serve a feast cooks a pot with three times the ingredients and serves it at once to everyone at the fire (your party, in a Kitchen). Each diner gets the bonus and fills Hunger and Thirst without using their Larder, and the cook keeps the portions.
- Camp gear (bedroll, tent, cooking stations, ward stakes, hearth-stone) comes after the tool update.
- (Developers) Migration `0232_shared_fires.sql`: `characters.camp_sit` / `camp_sit_at`, `hero_pitch()` counts the camp a hero sits at, `camp_may_sit()`, `camp_stamp_all()`, `camp_guest_pay()`, trigger `characters_camp_leave`, `camp_sit()` / `camp_leave()` / `camp_open()` / `camps_here()`, `cook_feast()`, `clime_state.sit_camp`.

## v0.32.2 — Make camp (2026-12-21)

- Cooking and camps, part 4: pitched camps. In the wild, make camp with 10 logs of firewood from the sky window (tap the sky chip in the top bar). A log burns 12 minutes and you can stack up to 12 hours. While you stay by your burning camp the night gloom takes a quarter instead of half, you heal at 75% of the usual speed at least, also while gathering and crafting, Auto-Battle rests by those numbers, and the dark finds you three times less often when you stand idle.
- One camp per hero, marked ⛺ on the region map. Any log burns, cheapest first, and every Grocer now sells Birch Logs as firewood. The free fire on Auto-Battle, gathering and the road works as before.
- (Developers) Migration `0231_camps.sql`: `camps` table (one per hero; `open_to` and `gear` kept for the next steps), `hero_pitch()`, `camp_parts()`, the camp's fire end as a break in `gloom_hp`, `rest_secs` and `night_watch` patched, `clime_state` gains `pitched` and `my_camp`, `camp_make()` / `camp_feed(p_logs)` / `camp_strike()`, Birch Logs in `grocer_goods` / `buy_food`.

## v0.32.1 — Food on the market (2026-12-21)

- Cooking, part 3: food for sale. Dishes and drinks from your Larder can now be sold on the auction house, on the Materials side: pick one under From your Larder, say how many and the price for one. Buyers see its quality, what it does and how long it lasts, and pick Dishes and drinks in the kind filter to see only food. What you buy goes to your Larder.
- Dishes and drinks also travel by mail: add them to a parcel from your Larder, and the receiver collects them into theirs.
- (Developers) Migration `0230_dish_market.sql`: `resource_listings.dish_id` (with `resource_id` now nullable, exactly one of them set), `dish_give()` / `dish_take()`, `auction_list_dish()`, dish fields in `resource_listing_json()` and a `p_kind = 'dish'` filter in `auction_browse_resources()`; buying and taking back a dish listing use the Larder; mail parcels carry `dish:<id>` keys in `res`.

## v0.32.0 — Hunger and thirst (2026-12-21)

- Cooking, part 2: Hunger and Thirst. Two new meters in the Larder, 0 to 100. Eating a dish fills both by what is in it (stews, broths and brews carry the most water), and a sip of water from your Resource Bag fills Thirst. Each drops 10 an hour. At 50 or more a full stomach heals you 25% faster outside fights, and a full flask takes 10% off the night gloom and adds 5% to what you gather. Going empty costs nothing.
- Discoveries matter more. A pot nobody has cooked yet now shows only its main virtue and a strength range, so the first cook really finds it out, and learns five times as much Cooking from that first pot.
- The Master Cook gives a tasting tip once a day in any city's Kitchen: two ingredients of your tiers that suit a virtue, and the way to cook them, with a button that fills the pot. The Guide lists which tastes go together.
- (Developers) Migration `0229_hunger_thirst.sql`: `characters.hunger` / `thirst` / `food_at` (lazy drain, `hero_hunger()` / `hero_thirst()`, `meter_until()`), `food_fill()`, `dish_portion()`, `drink_water(p_res)`, `quench_gather()` in `side_fx`, fed/quenched breaks in `gloom_hp`; `cook_preview` hides undiscovered pots (`hidden`, `strength_lo/hi`); first-cook XP in `cook_core`; `cook_hint()` + `characters.cook_hint_at` / `cook_hints`; `larder()` adds `hunger`, `thirst`, `hints`, `hint_at`. Bonus-only meters: Arsen's pick, 2026-12-21.

## v0.31.9 — Better cooks, better food (2026-12-21)

- Cooking, part 1 of the new cooking and camps update. Every pot now comes out Plain, Good, Fine or Masterwork. Good is 15% stronger, Fine 30%, Masterwork 50%, and stronger dishes last longer. Your Cooking skill above the dish's tier makes better pots, and so does a city Kitchen, which also burns 25% less. The cooking window shows your chances before you cook, and each quality has its own line in the Larder.
- Meals and drinks now do different jobs. Meals still help in fights and are 50% stronger than before (the Vigor regeneration bonus is four times as strong). Drinks now help work and travel: less gloom damage at night (Hearty), faster crafting (Fiery), fewer ambushes on roads and while gathering (Stony), more gathering yield (Keen), shorter journeys (Swift), more profession XP (Bright), faster healing outside fights (Vigor) and extra finds while gathering (Lucky). Drinks already in your Larder switch to the new bonuses.
- Cooking takes a little time: 6 seconds plus 2 per tier for each pot. It runs like other crafting, so you can walk off, and Stop keeps the pots already done. A notice tells you what came out of the pot.
- (Developers) Migration `0228_cooking_quality.sql`: `dishes.quality` + `base_id` (one row per quality, sig `<base sig>#q<n>`, made by `dish_at()`), `cook_q_base` / `cook_q_roll` / `cook_q_odds`, `tool_stat(cid, prof, stat)` (reads `tool_work()` from the tool update once it exists), `food_effect` / `food_coef` with a drink flag, drink effects hooked into `side_fx` (craft_speed, gather_pct, road_pct), `prof_gain`, `road_ambush_chance`, `gather_finish_v0206` and `gloom_hp`; `cook()` now starts a crafting job (`craft_job.cook`) and `craft_finish` runs `cook_core()`; `cook_v0215` dropped. Tests use `Player.cook()` and `plainCooking()`.

## v0.31.7 — Tool filter fix (2026-12-21)

- Fixed: in the tool filters of the bag, the workshops and the auction house, every crafting tool (hammers, saws, needles, knives, mortars, chisels, rods) showed up as "Tools". Each kind now has its own name.
- (Developers) Migration `0226_tool_group_names.sql`: Ukrainian for the tool group names (texts only).

## v0.31.6 — Location chat (2026-12-21)

- New chat tab: 📍 Location. What you say there is heard only by the heroes who stand in the same place as you: ask who is hunting here, find a party at the gate, greet whoever walks in. The tab follows you from place to place and shows what was said there in the last two hours. Lines can be reported like anywhere else.
- Behind the scenes: more tools for the team's test lab.
- (Staff) Test lab, new tab "🌙 Live on the server". Ticked test heroes can live on the server itself, with no browser open: every minute or few each one takes a turn (fights the monsters of its place by hand until Auto-Battle opens for them, walks to neighbouring places of its level, answers party, friend and guild invitations and trades, optionally duels) and counts in the "online" list. Start, Stop and "A turn now" are on the tab; the hero list marks them with 🌙 and shows what each did last.
- (Staff) Test heroes speak far less and say far more: about 230 lines in English and Ukrainian (editable on the same tab) replace the ten built-in ones. A hero speaks at most once in 25 minutes, all of them together at most one line in 5 minutes in Global chat and one in 3 minutes per place (the pace can be changed on the tab). Beside a real player they mostly use Location chat. "Busy chat" is the one scenario that skips the waiting times.
- (Staff) "ordinary names" when making heroes: Morwen, Talerik or GrimBard instead of Bot_001. New ready scenario: "Residents who live on the server".
- (Developers) Migration `0225_lab_life.sql`: `place_chat` + `place_say()` + topic `tv:place:<zone>` (`rt_can_listen`, `rt_chat_row`), channel `place` in `report_chat` / `chat_drop` / `chat_purge` / `admin_mod_delete` / `admin_mod_hero`; `online_now()`; `lab_phrases`, `lab_say()`, `lab_step_core()`; `lab_live_set()`, `lab_live_poke()`, `lab_live_config()`, `lab_live_tick()` and the procedure `lab_live_run()` that the new cron job `tv-lab-life` calls every minute (small batches, each committed, so no hero's row stays locked for long). The job does nothing while the lab is switched off or nobody lives. See docs/DEVELOPMENT.md, "The test lab".
- (Developers) For scripts: `tvlab.live(who, mode | null)`, `tvlab.liveNow(who)`, `tvlab.life()`, `tvlab.liveConfig({...})`, `tvlab.phrases()`, `tvlab.addPhrases()`, `tvlab.deletePhrases()`, `tvlab.spawn(n, { natural: true })`, scenario step `{ do: 'live', who, mode }`.

## v0.31.5 — The test lab, on every server (2026-12-21)

- Behind the scenes: the team's test lab now works on every server where the team switches it on.
- (Staff) The "🧪 Test lab" tab can now be switched on on the players' server too, with the same powers as on the testers' one. There it carries a red "release server" notice: real players see the test heroes in places, in chat and on the duel ladder, and can trade with, duel and fight beside them; whatever a test hero gives away or takes is real. Autopilot runs only while the admin's tab stays open. The `/watch` page leaves test heroes out of "New heroes" and "Last online" and sends no alert for them.
- (Developers) Migration `0224_lab_release.sql`: `lab_on()` is the switch alone (the refusal by the live project's ref is gone, and so is the client's own check), `lab_info()` reports `release`, `lab_hero_names()` gives admins the test heroes' names. Switching on stays a manual SQL step per database: `update public.lab_switch set enabled = true;`.
- (Developers) For scripts: `tvlab.me(fn, args)` does one thing as your own hero, and `tvlab.mine()` understands `$each_duel`, `$each_party` and `$each_guild` (what that hero has open), so a script can accept a hero's duel or invitation.

## v0.31.4 — The test lab (2026-12-21)

- Fixed: a hero with an attribute below zero (a Hrim arcanist's Dexterity, for one) was refused every piece of gear with the message "You need 0 Dexterity". Gear that asks for none of an attribute can always be worn now.
- Behind the scenes: the team has a test lab on the testers' server. Whole crowds of test heroes can be made in seconds and sent through parties, duels, trades, guilds and fights, so new features get tried far more thoroughly before they reach you.
- (Staff) Admin panel, tab "🧪 Test lab" (testers' and private sites only; the tab does not exist on the players' site). Make up to 25 test heroes at a time with a kit (level, class, race, kingdom, gear, skills, gold, place), tick some and give them orders: any of the 600+ things a player can do, each hero doing it as itself. Ready orders cover chat, friends, parties, fights, duels, trades, guilds, travel and work. Autopilot keeps heroes answering invitations, hunting, fighting and duelling while the tab is open. Time skips hours or days for the ticked heroes (and for you). Sieges can be played whole in a minute: test heroes found a guild, declare, the 12 hours of warning and the breath between strikes are skipped, the walls fall and the battle for the land is fought, with you as the defender if the land is your guild's. Ready scenarios set up a whole situation with one press, and your own orders can be written down and saved as a scenario for all admins.
- (Developers) Migration `0222_test_lab.sql`. Test heroes are ordinary heroes with an account nobody can log in to (`lab_bots`). `lab_as()` runs a player function as each hero; only functions players may call, never `admin_*`/`lab_*`/`play*`, and only test heroes can be acted for. Two server locks: `lab_switch.enabled` (off by default, switched on by SQL on the test database only) and a refusal whenever the request carries the live project's ref; the client never asks on the live database either. `window.tvlab` is the same tool for scripts (and for Claude). See docs/DEVELOPMENT.md, "The test lab".
- (Developers) `admin_note()` can be silenced inside one lab call (`lab.quiet`), and `gear_req_error()` no longer counts a requirement of 0 as unmet.

## v0.31.3 — Big workshop jobs and where to sell (2026-12-21)

- Workshops no longer stop at 500 pieces. Craft max and the quantity box now take everything your materials and gold allow in one job (for gear, also what fits in your bag), so 3,000 ore becomes 1,000 ingots in a single go. The time is still per piece, and Stop still makes the pieces already finished.
- A gold coin ◉ now marks every place where you can sell: on the map (a city's Shops quarter, villages and guild settlements with a trade post) and on the buildings of a city, with what the place buys: Buys your items (Junk Dealer), Buys trade goods (Market, trade posts), Sell to other heroes (auction house).
- The Junk Dealer's stall has two clear tabs, Sell to him and Buy from his cart, and it opens on selling. Before, the sell list sat under his whole cart and was easy to miss.
- Splitting essence can no longer overfill your Resource Bag: Craft max stops at what fits.
- Fixed: big batches of arrows are worked out much faster, and crafting arrows no longer now and then announced a "Thornblessed" bundle in chat.
- (Developers) Migration `0223_craft_no_batch_limit.sql`: `craft_batch_max()` is 100,000 (a guard for the arithmetic, no longer a game rule); `craft_untaxed()` counts arrow bundles in its loop and adds them to the quiver once instead of rolling each as gear. `tests/db/craft_batch.test.mjs` covers jobs of 2,000+ pieces, stopping, and arrows.
- (Developers) `sellsAt(spot)` in `src/lib/city.svelte.ts` says what a building buys; `SellTag.svelte` is the coin mark. A new kind of building that buys from players only needs a line in `sellsAt`.

## v0.31.1 — A lighter, quicker game (2026-12-20)

- The game talks to the server far less. Spending a point, equipping or buying used to take about six requests and now takes one; an open game that just stands there asks 4 times a minute instead of 46; an Auto-Battle fight costs about 2 requests instead of 15. The game reacts quicker on a slow connection and the server can carry many more players.
- News arrives at once: a party invitation, a duel challenge, a trade request, a letter or a friend request reaches you the moment it happens instead of at the next check.
- A lost connection can no longer double an action. If the answer to a purchase, a craft or a learned node gets lost on the way, the game asks again by itself and the server answers from its record instead of doing it twice.
- Fairer dice: every roll (hits, crits, loot, rewards) now comes from a secure generator that nobody can predict, and the weather can no longer be worked out ahead of time.
- Behind the scenes: the hero's sheet is worked out faster on the server, five once-a-minute jobs became one, and fights, duels, trades, auctions, guilds and sieges are still sent at once, each on its own.
- (Developers) Migration `0221_net_perf.sql`: `play()` runs an ordered batch of calls in one request (per-call savepoints, idempotency keys, sequence numbers, a per-account rate limit, the caller's own rights); `pulse()` and Realtime nudges replace five polling timers; `rnd()` replaces `random()` in all 74 rolling functions; `rng_*` is a counter-based generator (HMAC-SHA-256) with public cosmetic seeds per hero; passive bonuses are summed in one pass (also for a stat sheet asked for on its own); 46 SQL helpers written since v0.22.19 keep their plans inside plpgsql shells; one `tv-minute` cron job. See docs/DEVELOPMENT.md, "Requests, batches and random numbers".
- (Developers) `tests/load/` holds the load tests (old client against new client, 50 to 1,000 synthetic players on a local stack) and the simultaneous-request checks.
- (Developers) Known and not changed here: the "who is here" list (`nearby()`) is built whole for every player in a place, so its cost and size grow with the crowd. It needs a cap or paging before hundreds of players stand in one spot.

## v0.31.0 — Keeping watch (2026-12-20)

- Behind the scenes: the team's new-hero alert page is now for admins only, and it also shows who was online last, for the players' server and the testers' server side by side.
- (Staff) `/watch` asks you to log in with your admin hero on each server (hero name or email + password); the guest sign-in is gone. Each server has a New heroes list and a Last online list with a count of who is online now.

## v0.30.9 — Welcoming new heroes (2026-12-19)

- Behind the scenes: the team now gets an alert the moment a new hero is created, so newcomers can be greeted (and helped) quickly.
- (Staff) `/watch` is a tiny page that checks once a minute for new heroes and shows a desktop notification with a sound. It signs in as a guest once and reads only the hero list, so it costs the database almost nothing.

## v0.30.8 — Email confirmation and password reset (2026-12-19)

- New accounts confirm their email: the game sends a letter with a Confirm my email button, and pressing it brings you straight back in, logged in. Lost the letter? Send the letter again from the login screen.
- Forgot your password? on the login screen now really sends a letter with a Set a new password button. An expired link tells you so instead of failing quietly.

## v0.30.7 — Painted skill trees (2026-12-19)

- Painted skill trees: the Thornweb now sits over a painting of the great thorn tree under the night sky, and every subclass branch has its own picture, from the Guardian's fortress gate and the Elementalist's storm tower to the Bonelord's crypt and the Trickster's masquerade. The picture stays still while you drag the tree and is dimmed so every node stays easy to read.

## v0.30.6 — Tidier top bar on phones (2026-12-19)

- Phones: the top bar is tidier. Gold sits above your Royal Reputation, and the warnings, the sky and the Consumables button sit together in one small group, so your hero's name has room again.

## v0.30.5 — Water, Buy max and cooking anywhere (2026-12-19)

- Royal Reputation, the second currency, now sits next to your gold at the top of the screen (👑). It shows what you hold with your own kingdom; hover or tap it to see the rest.
- Trade posts and Markets: type any amount to buy or sell (or tap 1, 10 or 100). Buy max buys as many as your gold and Resource Bag allow, even as the price climbs; Sell all sells every one you carry. The Grocer has the same box and a Buy max button.
- Cook anywhere: the campfire in the Consumables window (🧪) now cooks every method and every tier, in the wild or in any city street, like a Kitchen. Only a fight or a journey stops you.
- Water from many places, all free: Well Water at any city well, River, Sea and Marsh Water and Glacier Melt at fishing spots, Rainwater while it rains and Snowmelt while it snows. The cooking window shows 💧 Water here with a Draw button, and each water brings its own virtue and taste to the pot.
- The Guide explains all of it: Royal Reputation, amounts and Buy max at trade posts, where to cook and every source of water.

## v0.30.4 — English names (2026-12-19)

- When you name a new hero, found a guild, raise a guild building or found works on a cleared resource site, a note now says that names must be written in English (Latin letters A-Z).

## v0.30.3 — Ukrainian catches up (2026-12-19)

- Ukrainian now covers everything from the last two days: the hero portrait picker, trade at guild holdings, the region map guide and the What's new notes of the painted-art patches. 64 lines of text and 2 messages had been showing in English.

## v0.30.2 — Land markers (2026-12-19)

- Lands on the world map have painted markers instead of plain circles: open country, a land with a city (peaceful ground), and a kingdom's capital, which is drawn larger with a gold ring. Lands you have not visited still show a question mark.

## v0.30.1 — Trade at every holding (2026-12-19)

- Your guild's villages, watchtowers, castles and cities now trade. Each Village, Watchtower and Castle has a trade post in its own place (a tower's is small, a village or castle from level 5 is a market town), and every guild City has a Market beside its gate from the day it is founded. Prices follow the land: what it makes is cheap, what it lacks is dear. Anyone may trade there.
- Buying at a guild City's Market pays the city's shop tax to its guild, as at its other shops.

## v0.30.0 — Settlements that pay (2026-12-19)

- Settlements earn with their people. A camp's or village's gold an hour, and how much its stash holds, is now multiplied by the people living there: ×1, plus ×1 for every 6 residents. A land's people are shared out among its camps, villages and cities by housing. A level 3 village in a full land earns 1,260 gold an hour instead of 60; if hunger drives the land down to 19 people it earns 250. Land taxes come on top as before. The building's panel shows its residents and multiplier.
- Garrisons: type how many soldiers you want and press Enter, or use +5 and Fill (as many as the garrison holds and the treasury can pay for), instead of hiring one at a time.
- Questions like "Raise this village to level 4?" now open in the game's own window instead of the browser's. If you had ticked "Don't let this page create more dialogs" (or your browser blocks pop-ups), the browser answered No by itself and buttons such as Upgrade, Hire, Buy and Dismantle seemed to do nothing. That can no longer happen.

## v0.29.9 — Places that stay put (2026-12-19)

- Every place inside a land now has a spot of its own that is saved for good. Before, each land was cut into slices from its outline every time the map was drawn, so any change to the world map shuffled every hunting ground, lair, dungeon and gathering spot. Now a place only moves with its land.
- A new look for the region map: each place is a clearing on the land, joined to the others by winding trails with their walking times, instead of a slice of the land. Lairs stand beside their hunting grounds, dungeons beside the place their way in opens from, and a city is one walled town with its districts inside.
- Guild buildings move with their land too, and buildings that earlier map changes had left outside their land are brought back inside it.
- Admins: a new Places tab in the admin panel. Drag places on a land's map, lock them where they are, and let the game lay out the rest again.

## v0.29.8 — Ink and vellum (2026-12-19)

- The world map is repainted to match the icons and the lore: old smoke-darkened vellum with ink and muted earth colours instead of bright parchment, dark medallion markers with gold rims for every land and place, a gold-on-soot title and compass, a cold dark sea and gloom over unexplored land, and a bramble of thorns around the edge of the world.

## v0.29.7 — A painted map (2026-12-18)

- New painted map icons: every place on the map now has its own medallion instead of an emoji. Hunting grounds show their land (fen, desert, ice, volcano and more), and there are icons for boss lairs, each kind of dungeon, villages and towns, city quarters, gathering spots and every guild building.

## v0.29.6 — You are here (2026-12-18)

- Your portrait now marks where you stand on the map, in place of the little elf. Pick a portrait in the hero card to see it.

## v0.29.5 — Faces of the heroes (2026-12-18)

- Hero portraits: 96 paintings, one for every race and class, as a man or a woman. Open the hero card (tap your name) and pick your portrait; it follows your class if you change it, and shows in the hero card and on the Hero screen.

## v0.29.4 — The scarecrow, properly (2026-12-18)

- Scarecrows (the Scarecrow Thing, the Burnt and Rotting Scarecrows and Old Hob) now have their own painting: a ragged sack-headed scarecrow with a crow on its shoulder.

## v0.29.3 — No monster left unpainted (2026-12-18)

- Every monster now has a painted portrait. Named bosses and a few odd ones (the Scarecrow Thing, the Ashen Vulture, the Iceworm and others) were left with only an emoji, and the Scarecrow Thing was even showing a bird. Each of them now gets the painting that fits its story.

## v0.29.2 — Monsters, painted (2026-12-18)

- All 36 kinds of monster now have their painted portrait: wolves, spiders, wraiths, the undead, bandits, soldiers, drakes, golems, witches, imps, fairies, elementals and more. You see it in the monster info window, in the list of monsters in a place, and next to the name in a fight.

## v0.29.1 — Faces of the wild (2026-12-18)

- Monsters can now show a painted portrait in their info window, in the list of monsters in a place, and next to their name in a fight. Each of 36 kinds of monster (wolves, wraiths, the undead, drakes, golems, witches and more) gets one painting, and any monster can get its own. Pictures arrive as they are painted.

## v0.29.0 — Painted halls and workshops (2026-12-18)

- 39 new paintings are in: the guild hall, war board, battle for a land, siege engines, city works, all nine guild buildings, the royal court, embassy, charters, shops, forge, alchemy, enchanting, runes, kitchen, campfire, grocer, junk dealer, stables, trade post, trainers, the PvP ring and ladder, companions, quest log, mail, friends, keepsakes, world news and the sky by day and night.

## v0.28.9 — More paintings (2026-12-18)

- Forty more places and screens can show a painting: the guild hall, war board, siege engines, city works, every kind of guild building, the royal court, embassy, charters, shops, workshops, alchemy, enchanting, runes, kitchen and campfire, grocer, junk dealer, stables, trade post, trainers, the PvP ring and ladder, the battle for a land, companions, quest log, mail, friends, keepsakes, world news and the sky by day and night. Pictures arrive as they are painted.
- Inside a city, the building you stand in shows its own painting in place of the district's, never both.

## v0.28.8 — Slower mana springs (2026-12-18)

- Mana comes back much more slowly in fights. Spirit counted twice before: it made your mana bar bigger and also raised the share of that bar you got back each turn, so a level 70 Priest regained about 240 mana a turn and a level 70 Arcanist about 180, more than any skill costs.
- Mana recovery is now 4% a turn plus 0.02% per Spirit (was 5% plus 0.05%), bending past 12% (was 15%), and it counts your mana bar only up to 100 + 5 per level (150 at level 10, 450 at level 70). A bigger bar is a reserve to spend, not a faster spring. A level 70 Priest now regains about 43 mana a turn, an Arcanist about 41.
- A blow that lands on you gives 4% of the same counted bar (was 4% of the whole bar).
- Warriors with small mana bars lose little: a Warden or Ranger gets back about 4% a turn (was about 5%).


## v0.28.7 — One picture in town (2026-12-18)

- In a city, the land's painting no longer shows above the city's own picture: only the city or district picture is shown.

## v0.28.6 — A new front door (2026-12-18)

- The game's page on GitHub has a new look, with the paintings of the world, the heroes and the war for the lands.

## v0.28.5 — Faces of Hearthmoor (2026-12-18)

- The people of Hearthmoor have painted portraits in the talk window: the gatekeeper, the Watch, the herbalist, the smith, the trainers, the harbourmaster and the rest of the twenty townsfolk.

## v0.28.4 — Lands in paint (2026-12-18)

- Every land now shows a painting of its terrain at the top of its panel: meadow, fen, highland, ash plains, withered woods, mountains, fog, fungal forest, coast, volcano, desert, ice, cavern, storm crags and crystal fields.

## v0.28.3 — A painted world (2026-12-18)

- 28 new paintings: the kingdom choice, all six capitals and Ashcross, the five districts of every city, Hearthmoor Isle and six of its places (the Wreck of the Gull, the shore, Hollin Farm, the Gnawed Deep, Millbrook, the Whisperwood), dungeons, the tavern, the auction house, the world boss, sieges and the Board of the fallen.
- The race picker shows the six peoples, and the kingdom choice shows the six crown banners around the Heartstone crater.

## v0.28.2 — The whole picture (2026-12-18)

- Phones: the login picture is shown whole across the top of the screen, with the login form below it, instead of a narrow cut from its middle.
- The pictures at the top of the race picker and the city view are shown whole, no longer cut at the top and bottom.

## v0.28.1 — Painted pictures (2026-12-18)

- The login screen, the race picker and the town of Hearthmoor now have painted pictures, the first of a series. More places, lands and the people of Hearthmoor will get theirs over the coming updates.
- Pictures load only when you see them and are kept on your device after that, so the game starts as fast as before on phones.

## v0.28.0 — A lantern in the thorns (2026-12-18)

- The game has a new icon: a hearth lantern in a ring of thorns. You see it on the browser tab, and on your home screen or desktop if you installed the game as an app (an installed app may keep the old picture until you reinstall it or your phone refreshes it).

## v0.27.9 — Quicker turns, gentler night (2026-12-17)

- Battle for the land: a round lasts 20 seconds plus 3 for each hero playing their own turns, shared between them (was 30 seconds for every hero). With 24 heroes a turn is about 4 seconds; alone, 23.
- Battle for the land: if your clock runs out, the server plays that one turn for you, skills and all, and you keep command. The lock-out after three missed turns is gone.
- Necromancers fight with less health in the ring and in the battle for the land: Bonelords ×2.0 (was ×2.6), Plaguebringers ×1.6 (was ×1.9).
- Sieges at night: while the assault on a land is open, the gloom takes only a quarter as much from the heroes of both guilds standing in it.

## v0.27.8 — Room on the field (2026-12-16)

- Phones: at night outside a city, the gloom warning beside the Tend button no longer makes the page wider than the screen (the whole game slid sideways and the left edge was cut off).
- Phones: in a battle with many fighters, the second column of fighter cards stays on screen. Long names and the damage dealt wrap inside the card.
- The battle screen no longer throws an error when two fighters, pets or effects share a name, such as two ballistae of one guild in the report of a battle for the land.

## v0.27.7 — A light of your own (2026-12-16)

- You can tend yourself outside a fight. The Pouch (key P, or the new Tend button beside the gloom warning) has a Use button on medicine, healing potions and mana potions: one every 20 seconds, with no per-fight limit.
- Skills outside a fight. Equipped support skills that heal, restore mana or raise a shield can be used from the Pouch for their mana. Each turn of cooldown lasts 15 seconds. A shield becomes a ward against the gloom: a 30% shield keeps the dark off for a minute and a half.
- The dark now reaches gathering sites. While you gather in the wild at night (by hand or on Auto-Gathering) your fire still halves what the gloom takes, but it no longer heals you, so your HP goes down. Before, the fire out-healed the dark and the night did nothing.
- Protected works are safe at any hour: a town's own mine, timber yard, garden and fishing place, and a guild's works founded on a site. No gloom and no night ambushes there.
- A hero felled by the dark while gathering keeps everything gathered up to then.

## v0.27.6 — A longer field (2026-12-16)

- The battle for the land lasts up to 120 rounds instead of 30 (duels in the ring keep 30). Long stretches played by the server are fought in short slices, so the battle never stalls the game.
- Tavern companions now fight in the ring and in the battle for the land: your active companions strike after your turn with their share of your attack, and healer companions mend you. Like pets and summons, they cannot be struck.
- Phones: the live battle screen scrolls as one column, so on your turn the list of fighters stays in view above your skills instead of shrinking to a sliver.

## v0.27.5 — Shields on the field (2026-12-16)

- Sieges: a healer's or bard's party heal and shield was a share of each target's max HP, so garrison companies and ballistae (far bigger than any hero) got huge shields that stacked every cast. Aid on them now counts from the biggest hero on their side.
- Sieges: night prowlers no longer ambush the heroes of the two guilds in a land whose assault is open. Before, a hero caught in a night fight was left out of the battle for the land.
- The battle report no longer counts ballistae and caught beasts as garrison soldiers.
- On a wide screen the siege panel on the map stops above the chat and scrolls, instead of hiding under it.
- On phones the assault buttons come right under the garrison bar, and the list of who will fight folds away until the walls fall.

## v0.27.4 — Pick an amount (2026-12-16)

- Buying or selling 0 goods at a trade post now asks you to pick an amount, instead of saying that your Resource Bag is full.

## v0.27.3 — Walking, timed (2026-12-16)

- Walking inside a land over several stops: the status line now shows the time to your last stop ("6m 24s in all") with one progress fill for the whole walk, and the next stop with its own time under it. The walk window lists every stop with its time.
- Fixed English words left in Ukrainian lines, such as "Walking" on the status line, "Auto-gathering", "Someone calls for help" and "The defenders hold".
- The trade post says how many goods you bought or sold ("You buy 10 × Pottery Crates for 90 gold").
- The turn clock settings could not be read by the game and fell back to built-in numbers on every login (the numbers were the same, so fights were not affected). Fixed.
- The Adventure tab redraws its timers once a second instead of four times, which is lighter on phones.

## v0.27.2 — Night at the walls (2026-12-16)

- The gloom now starts at the city walls. Outside cities, villages and guild settlements the dark takes HP at night everywhere, Hearthmoor Isle included: 0.6% of your HP every 5 seconds in the land around a city, and more with every land farther out. Before, a city's whole land and the whole isle were covered.
- By day the dark takes nothing at all, and you heal at the usual speed everywhere. Dungeons are free of the gloom at any hour.
- Heroes below level 3 are spared by the gloom, as they are by night ambushes. Auto-Battle, gathering and travel still keep a fire that halves the damage and keeps you healing.
- The sky window, the map and the guide now show the gloom of a land as a number: 1 around a city, growing with distance.

## v0.27.1 — The dark has an edge (2026-12-16)

- The world has a clock now, the same for every player: Kyiv time. Night falls at dusk and ends at dawn, about 21:00 to 05:00. A new sky chip in the top bar shows night or day, the season and the weather; tap it for the full picture.
- Night is dangerous. From dusk to dawn every ordinary monster outside cities, villages and guild settlements turns aggressive: they ambush you when you arrive, on the road, while you gather and on Auto-Battle, they come running to the noise of a fight more often, and a hero standing idle in the wild is found and attacked. In return a fight won out there at night pays 15% more XP, and more the farther you are from a city.
- Hearths and the gloom. Every city keeps a Great Hearth whose light is a barrier over the city's own land (a capital's reaches one land further, Hearthmoor's covers the whole isle). Beyond the barriers the dark takes a share of your HP every 5 seconds, and more with every land farther out: by day a little, with slower natural healing; at night three times as much, with no natural healing at all.
- Villages and guild settlements keep a hearth-stone: the place itself is safe, so rest there. A hero who drops to 0 HP in the gloom is carried to the nearest hearth and loses 5% of their gold (nothing on Hearthmoor Isle, and nothing if it happens while you are away from the game).
- Auto-Battle and gathering keep a camp fire, and travellers carry a torch: the dark takes half as much and you still heal at a third of the usual speed, so a night away still works, only slower and with more ambushes. Where even the camp fire cannot keep up, Auto-Battle stops and says so.
- Seasons: Winter, Spring, Summer and Autumn, one week each. Each has its own bonuses (Spring herbs and timber, Summer fast roads and full nets, Autumn food and XP, Winter ore) and its own weather. Nights are longest at midwinter (20:00 to 06:00) and shortest at midsummer (22:00 to 04:00), and change a little every day.
- Weather: fair skies, bright skies, fair wind, rain, fog, thunderstorms, snow, blizzards, heatwaves, sandstorms and ashfall, depending on the land and the season. It is the same for everyone in a land, turns about every 3 hours, and changes travel time, ambushes, the damage of the dark, XP and what you gather: rain gives 25% more herbs and more fish and food, fog brings ambushes, a blizzard slows the road by a third.
- The map's land panel shows how far a land lies beyond a hearth barrier and its weather. Tobin at the gate and Sister Wren in the chapel have new things to say about the night and the hearth-fire. The guide has a new section, Night, hearths and weather.

## v0.27.0 — Hunt your own size (2026-12-16)

- Monsters far below your level now pay much less. Up to 2 levels below you still pay in full; each level further down pays a quarter less than the one before: 5 levels below 42%, 10 below 10%, 15 below 2.4%. This now counts for gold too, not only XP.
- Gear drops from monsters far below you fall too, more gently: 10 levels below, an item drops at about a third of the usual chance. Materials and quest kills are unchanged.
- Auto-Battle and the time-away fast-forward use the same rules. The monster card shows what a win pays you now, with your level gap and bonuses.
- Fixed the v0.26.7 note: there are 46 kinds of world events, not 45.

## v0.26.9 — Roads and rivals (2026-12-16)

- Bandits watch the trade roads. A hero hauling trade goods meets highwaymen, raiders or cutthroats on one long road in four, and loses a fifth of the load if beaten.
- Escorts: registered merchants can hire guards at any Merchant Embassy (25 gold × level an hour, up to 6 hours). Escorted, you meet bandits half as often and lose half as much.
- Rob a caravan: any hero may attack a hero hauling trade goods anywhere outside cities and villages, even on their own side. Win and you take a quarter of the load.
- Robbery in the kingdom lands is a crime. The robber is Wanted for 6 hours with a bounty on their head: anyone may attack them, and no city will let them in. In the neutral lands it is no crime.
- Guild caravan tolls: a guild that holds lands can take 0 to 10% of the value of the trade goods that outsiders carry into them, paid into the guild treasury.

## v0.26.8 — The merchants' league (2026-12-16)

- Merchant Embassies open in every capital, Ashcross and the three continent ports. Register there as a merchant (level 10, 2,000 gold) and you trade at every post at a narrower margin.
- Five merchant ranks, from Peddler to Merchant Prince, rise with your trade volume. Each rank takes one more point off the margin (11% down to 7%).
- Pack beasts, sold only at an Embassy: the Pack Mule, Ox Cart, Covered Wagon and Merchant Caravan add 4,000 to 60,000 units to your Resource Bag, but make every road 15% to 60% slower. Each needs a merchant rank.
- Hauling more than 200 units of trade goods means no Auto-Battle, no dungeons and 20% less XP from fights until you sell down.
- Delivery contracts: three offers a day, one at a time, a load of trade goods to a village near your level within 48 hours. They pay well over the goods' price and count towards your rank. The trade post shows your contract and a Deliver button.

## v0.26.7 — Prices that move (2026-12-16)

- Prices now move. Droughts, floods, plague, mine collapses, wolves at the farms, storms at sea, festivals, noble weddings, bandits on the roads, royal taxes and more: 46 kinds of world events strike one trade post, a whole land or a whole kingdom for some hours to a few days, and make some goods dearer or cheaper there.
- About twenty events are going on at any time. Kingdom-wide events and some land events are announced in the System channel.
- Each kingdom's price levels drift a little every 6 hours and are always pulled back towards the usual.
- World news (📰 on the world map, and a tab of every trade post) lists what is happening where, how each event moves prices and when it ends, plus each kingdom's dearest and cheapest goods. Lands with an event show its sign on the map.
- A trade post shows the events that touch it, and marks goods that events made dearer (▲) or cheaper (▼).

## v0.26.6 — Villages and trade posts (2026-12-16)

- 161 villages, hamlets and market towns now dot the world, in every kingdom, the neutral lands and the three continents. Each is a short walk from its land's way in and has a trade post. Every city also has a Market in its market square.
- Every trade post has its own prices. What a place makes is cheap there, and what it lacks sells for much more. Kingdoms differ too: each crown has its own cheap and dear goods. Buy where goods are made and sell where they are wanted.
- Trade posts deal in materials, food and 16 new bulk goods for traders: grain sacks, salt, wool, coal, ale, pottery, lamp oil, timber beams, cloth, tools, wine, dyes, medicine, glassware, spices and silk.
- A post sells 12% above its price and buys 12% below it, so trading in one place always loses. Selling a lot of one good gluts that post and lowers its price for a few hours, so big loads sell best spread over several towns.
- The Price ledger remembers the prices at every trade post you have stood at, with when you saw them, and shows the best offer you have seen for each good you carry.

## v0.26.5 — Login no longer gets stuck (2026-12-16)

- If the server is busy while you log in, the game now asks again a few times by itself instead of staying on the loading screen. If it still cannot load your hero, you get a Try again button (your progress is always safe).

## v0.26.4 — A faster map (2026-12-16)

- Coming back to the Adventure tab is instant: the map is now built once and kept while you look at other tabs (it was rebuilt every time, up to 2-3 seconds on a phone). It also stays where you left it, with the region and place you had open.
- Zooming is much smoother: the terrain (trees, hills, peaks, landmarks) is drawn as ready-made pictures in the background, and only the lands near the screen are kept on the page instead of the whole world.
- Scrolling to parts of the map you have not seen yet no longer stutters while the new terrain appears.
- The map opens sooner after you log in: the shapes of the lands and the places of the terrain are kept on your device, and each land is only split into its areas when you come near it.

## v0.26.3 — Clearer maps and fewer cut-off labels (2026-12-16)

- Region maps no longer pile labels on top of each other: when several long roads leave from the same place (the north shore of Hearthmoor Isle has five), each road sign slides out along its own road, place names keep clear of the walking times, and on phones a name with no free spot folds away until you tap the place.
- Phones: building cards in a town no longer push their 💬 sign past the right edge of the screen.
- Skill slots show names and costs on up to two lines instead of cutting them to a few letters.
- Escape now closes the window on top (monster info, item details and others) even when you have not clicked into it first.
- On wide screens the tabs of a place (Buildings, People, Here now, Ground, Journal) wrap onto a second row instead of hiding behind a scroll bar.

## v0.26.2 — The People tab shows its people (2026-12-15)

- In Ukrainian the People tab of Central Square stayed empty, and the town panel could go blank: a word used inside the game to link one conversation topic to the next was translated by mistake, the topic could not be found and the panel stopped drawing. Links like that are never translated now.
- If one part of a screen ever fails to draw, only that part shows a short notice with Try again; the rest of the game keeps working.

## v0.26.1 — The People tab stays open (2026-12-15)

- Opening the People tab of a place (or Here now, Ground or Journal) could throw you back to the first tab a moment later, so the People button seemed to do nothing. The map rebuilt its places whenever any guild building changed anywhere, and the open panel took that as a new place. Tabs now stay where you put them until you open another place, and dungeon floors you picked stay picked too.
- The game no longer downloads every place and road of the world again each time a guild building changes.

## v0.26.0 — A way off the beach (2026-12-15)

- New heroes could not leave the Wreck of the Gull: no path led from the beach anywhere else, so walking and travelling from there failed. The wreck is now a one-minute walk from Hearthmoor, and heroes already stuck there can walk to town at once.

## v0.25.9 — Thornvale as an app (2026-12-15)

- Install Thornvale as an app on your phone or computer: it gets its own icon and window, without the browser's bars. Find it in Settings under App, or in More on phones (on iPhone and iPad: Safari's Share, then Add to Home Screen). It is the same game and the same hero, and it updates itself like the website.
- No more accidental reloads: pulling down or scrolling past the end of a screen on a phone no longer refreshes the game or makes the page bounce.
- The game's files are downloaded once and kept on your device: it starts faster, every window (Guide, Skill tree, Admin) opens at once, and on a slow or lost connection the game starts from the copy on your device. A new version still arrives as soon as it is out.
- More of the world is kept on your device: races, kingdoms, horses, companion trees and the Guide's tables are downloaded again only when they change.
- In the installed app, the phone's Back button closes the open window instead of the whole game. With nothing open, press it twice to leave.
- The new texts are in Ukrainian too.

## v0.25.8 — Bigger packs for bigger groups (2026-12-15)

- Group Auto-Battle: a bigger group draws a bigger pack. For every hero past the first, one more monster of the land answers the call, one per turn from turn 2, with 60% of its health. What they pay is shared by the group, so a bigger group fights longer for a little more each.
- Group farming efficiency: in Group Auto-Battle, XP, gold and the chance of an item drop are multiplied by 0.95 for each hero in the group (0.95^n): 90% for two heroes, 86% for three, 77% for five, 60% for ten.
- Hand-played party fights are not changed.
- The new texts are in Ukrainian too.

## v0.25.7 — Pick your target (2026-12-15)

- Pick your target, everywhere: in every kind of fight you choose whom you strike and whom you help. This is now a rule of combat in solo fights, party fights, duels, the battle for the land and Group Auto-Battle.
- Help an ally: a heal, shield, mana or blessing for one (not a party skill) can go to someone else. In solo and party fights, pick them under 💚 Help above your skills (companions and summons take healing). In the ring and the battle for the land, tap the ally's card. The skill then does nothing for you.
- Party fights: every hero now picks their own foe with 🎯 Target, as in solo fights. Your blows and skills go to the one you picked, whatever the others chose.
- Group Auto-Battle healers use their heals for one on whoever is hurt most, and heroes fighting on instinct in the battle for the land heal a wounded ally.
- The new texts are in Ukrainian too.

## v0.25.6 — Battle for the land fixes (2026-12-15)

- The battle for the land: soldiers, ballistae, beasts and heroes on instinct no longer all pile onto the weakest besieger. Each picks a foe that few of its side are fighting yet and keeps at it until it falls. Ballistae aim at enemy engines and companies, soldiers and beasts at the heroes in front of them.
- Heroes now strike soldiers, ballistae and beasts at 75% instead of the 45% meant for fights between heroes. Garrisons and siege engines hit as hard as before.
- Ballistae still standing when the battle for the land ends go back to their guild's armoury. The battle report shows which came back and which were destroyed.
- The siege panel now shows when the walls are burning after a fire pot, when the Bastion Crystal holds the garrison and when a trebuchet has already struck.
- The new texts are in Ukrainian too.

## v0.25.5 — Siege engines (2026-12-15)

- Siege engines: every charter perk now works. Woodworking specialists build battering rams, ballistae and trebuchets at the Woodworking Master, Alchemy specialists brew fire pots at the Alchemy Master. They go to the guild armoury, and Quick Assembly makes them cheaper.
- In an assault, any member can strike with a ram (adds 3% of the garrison) or throw a fire pot (a 50% stronger strike). Wildfire pots burn through wall wards and halve the defenders' repairs for a minute. A trebuchet strikes 8% off a garrison from a neighbouring land, once per siege. Up to 3 ballistae of each side join the battle for the land as companies.
- The battle for the land: Engine Crews toughen ballistae and beasts, Beast Pit sends a caught beast to fight for the guild, Second Wind may get fallen heroes up, Lifeline gets them all up once, Rally brings the broken companies back once, Field Packs make belt healing stronger, Landing Party calls heroes from lands with a ship passage, Bastion Crystal holds the garrison at a tenth for two minutes once per siege, and Scouts lengthen the muster.
- Everywhere: Potent Brews (potions heal more), Bound Essence (cheaper enchanting), Sea Lanes (shorter sea passages), Muster Kits (quicker roads to your guild's sieges), Net Haul (more fish in your guild's lands), Victory Feast (+10% XP and gold for an hour after a siege won or a land held) and Raised Overnight (finish a guild city project in its last quarter, once a day).
- Guild orders: a new order board in the Guild tab. Post an order for gear, potions, dishes or materials with the gold put aside; a specialist with Work Orders or Supply Contracts in that profession's charter fills it by parcel to your post, is paid for each piece and earns profession XP.
- The new texts are in Ukrainian too.

## v0.25.4 — Guild service (2026-12-15)

- Guild service: most perks of the charters' Guild service branch now work, for the whole guild. For each perk the guild's best specialist counts, and perks of different professions that do the same thing add up.
- Sieges: Wall Mender makes repairs stronger, Undermine makes assault strikes stronger (Countermine answers it), Wall Runes let the garrison take less (Unbinding answers it), Rune of Haste shortens the breather between strikes, and Palisades and Ward Stones give lands your guild holds a bigger garrison.
- The battle for the land: your guild's heroes get more HP, armor, dodge, accuracy, spell power, HP and mana each round and tenacity from Standard Bearer, Siege Rations, Field Forge, Light Harness, Prism Lenses, Focusing Gems, Battlefield Herbs, Field Tonics, Tents and Bedrolls, Camp Cook and Antidotes. Garrison Arms, Guild Colours, War Banner, Garrison Kitchens and Salted Stores make your settlement soldiers stronger; Snare Lines and Smoke Screens weaken the enemy's.
- Guild cities and enterprises: Gatehouse Smith and Ore Tithe lower the ingots and gems projects need, Swift Raising builds faster, Scaffolds lets one more project go up at ranks 5 and 10; Deep Shafts, Gem Tithe, Sawmill Foreman, Garden Steward and Fishing Fleet make guild mines, sawmills, gardens and fishing huts bring home more. Lair Hunter weakens lair broods and Tanner's Trade gives the whole guild more hides.
- Guild capstones that work now: Breaker of Gates, Collapse, Rune of Thorns and Outriders. Hunter's Cover and Hearty Fare help you yourself.
- Siege engines, fire pots, rallies, revives, Work Orders and Supply Contracts and a few more perks are marked and come with the siege engines update. A perk no longer waits for a perk before it that is not in force yet.
- The new texts are in Ukrainian too.

## v0.25.3 — Specialist Charters (2026-12-15)

- Specialist Charters: every gathering and crafting profession (13 of them) now has a charter that makes you its specialist: a top craftsman, or the Siege Engineer, Field Medic or Master Builder a guild needs. Each charter has three branches of 4 perks (Mastery, Guild service, Workshop) and two capstones, of which you hold one.
- Unlock a charter at your side's Royal Court: profession level 50, 200,000 gold for your first charter and 400,000 more for each further one (200k, 600k, 1M...), 1,500 Royal Reputation for each charter you would then hold, and the Master's Trial: gear crafters hand in one exceptional piece of tier 7 or higher that they made themselves, the others bring 200 to 500 materials of tier 7 or higher.
- Perks have 10 ranks and are raised at the profession's Master in any city. A rank needs profession level 50 to 95, gold (1,000 for rank 1 up to about 52,000 for rank 10), charter relics (Guild Ciphers, then Master's Seals, then Founders' Codex) and the profession's materials of tier 6 to 10. Each perk needs the one before it in its branch.
- Mastery perks for crafters: fewer failed crafts, more exceptional results, better quality, materials kept. For gatherers: more units per haul, finds from the next tier up, faster work and fewer ambushes at wild sites. Cooking, Alchemy, Fishing and Skinning have perks that fit their work.
- Workshop perks: Maker's Mark (one more bonus property on gear you make), Apprentices (your whole guild learns the profession faster), Fair Prices (lower workshop fees and aimed-craft costs), Haggler (lower auction fees on your materials) and Pack Mule (a bigger Resource Bag).
- Capstones: Grandmaster (exceptional gear may rise one more rarity, and one aimed craft a day has no extra cost) or Motherlode (a 2% chance that a haul is worth five) for level 80, 150,000 gold, 1,000 Royal Reputation and 3 Founders' Codex. The Guild service branch and the guild capstones are shown already and come into force with the guild update.
- Crafted gear now carries the name of the hero who made it.
- The guide has a new section on charters (Gathering & crafting tab).
- The new texts are in Ukrainian too.

## v0.25.2 — The Royal Court (2026-12-15)

- Every capital has a new place: the Royal Court, beside the Steward's hall (in Ashcross the Free Council). Its Herald gives tasks for the crown only to heroes of that side.
- Each day the Herald offers you 3 daily tasks and 1 hard task, and each week 2 weekly tasks, picked for your level: clear your kingdom's roads, stock the royal stores, work for the crown, beat dungeon guardians or a land ruler, reach the bottom of a dungeon and more. Days turn at midnight Kyiv time, weeks on Monday.
- Take a task at the Court, do it anywhere, and hand it in there. Kill tasks count monsters in your own kingdom's lands no more than 5 levels below you, Auto-Battle and the fast-forward for time away included. Your open tasks are also listed on the Quests tab.
- Tasks pay gold and XP by your level, sometimes an item (always for weekly tasks) and a new currency, Royal Reputation: 10 for a daily task, 25 for the hard one, 100 for a weekly one. Reputation is kept per side and will open the profession Specialist Charters.
- New charter relics: Guild Cipher, Master's Seal and Founders' Codex. The hard task pays a Guild Cipher and weekly tasks a Master's Seal (two Ciphers below level 25), with a chance of a Founders' Codex from level 40. Dungeon guardians drop them too, deeper and harder dungeons the rarer ones.
- The guide has a new section on the Royal Court (Kingdoms tab), and the item database says where charter relics come from.
- The new texts are in Ukrainian too.

## v0.25.1 — Full bag drops lie on the ground (2026-12-15)

- Loot that does not fit in a full bag no longer vanishes: it lands on the ground where you fought and lies there for 30 minutes, for you (or anyone there) to pick up. This works in hand-played fights, in Auto-Battle and in the fast-forward after time away (at most the last 30 finds of one hero stay in one place).
- The Ground tab of a place shows how many items lie there, says when the ground is empty, and marks finds a full bag left behind.
- Auto-Battle shows again what auto-dismantle did with each drop while it runs: on the Auto card and in the Auto-Battle window every recent drop is marked 🔨 dismantled, ⤓ on the ground or kept, the last drop's fate is spelled out (with the rule that took it apart), and a line counts kept, dismantled and on the ground.
- The new texts are in Ukrainian too.

## v0.22.30 — Fifth test pass: honest kill counts (2026-12-15)

- A monster's line in a place now says "Kills" instead of "Won", because the packmates and helpers of its kind you kill count there too. A monster you have only killed as a helper shows its kills instead of "Never fought".
- The Auto-Battle setup says how many kills of a monster unlock auto-combat for it, and that its packmates and helpers count.
- The hero card you open by tapping your name now also covers the tab bar on phones, so the screen can't change underneath it. Tap outside the card to close it.
- The new texts are in Ukrainian too.

## v0.22.29 — Every kill counts (2026-12-15)

- Monsters come to each other's help much more often, while the one you fight is still standing: from the 2nd turn, 15% a turn (half that for a second one), up to two per fight, for heroes of level 3 and up. A helper joins at your flank the next turn and strikes from there; you can turn on it with 🎯 Target.
- Every monster you kill counts on its own. Two beetles killed in one fight count 2 for a beetle quest, place and land quests count every monster, and each kind gets the kill on its record and in your kill tally, even when you lose the fight afterwards. Halves of a monster that splits are pieces of one kill.
- Auto-Battle, Group fights and the fast-forward for time away count every kill the same way.
- The fight result lists everyone slain when more than one fell.
- The new texts are in Ukrainian too.

## v0.22.28 — A cleaner top bar on phones (2026-12-15)

- The top bar on phones is redesigned. Your level sits in a round badge whose ring fills with XP, your name and class are under each other so neither gets cut off, gold is a coin and a number, and a full bag shows as a red bag icon instead of a squeezed label.
- Tap your name (on PC too) to open your hero card: level, race and class, XP, gold and anything that blocks you, with buttons to the Hero screen, Skills and Settings.
- The status line on phones is quieter: its progress is a thin line along the bottom instead of a block behind the words.
- The new texts are in Ukrainian too.

## v0.22.27 — Fourth test pass: safer gold, honest recruits (2026-12-15)

- Gold can no longer drop below zero. Two purchases sent at the same moment (a double tap, or two open tabs) could both go through and leave a hero in debt; now the second one is refused with "Not enough gold" and nothing is paid or given for it.
- Recruits on the tavern board now show their real strength. One whose rarity keeps it below your level says how far below and at what strength it would fight, instead of showing full numbers that dropped once hired.
- Companion cards keep "Lv 20/20" on one line on phones.
- The new texts are in Ukrainian too.

## v0.22.26 — Companions grow: rarities, classes and their own trees (2026-12-15)

- Every hired companion now has a rarity: Common, Uncommon, Rare, Epic, Legendary or Mythical. Rarity sets the highest level it can reach (20, 30, 40, 50, 60, 70), makes it stronger (+8% Uncommon up to +50% Mythical) and decides how big its tree is. A companion is never higher level than you.
- Companions have the hero classes now. Five new people come to the taverns: the Temple Acolyte (Priest), Wandering Bard (Bard), Wandering Monk (Monk), Grave Scholar (Necromancer) and Grove Keeper (Druid). The old ten are Wardens, Rangers, Arcanists and Druids.
- Each companion has its own tree and its own points (1 per level). It holds the two branches of its class (Bulwark and Warlord for Wardens, Elementalist and Occultist for Arcanists, and so on) plus Guard, Might, Bond (bonuses for you), Instinct and Ascendant, opening with rarity. Deeper branches reach notables, companion skills the companion uses on its own every few turns, and keystones. Open it from Hero › Companions or the tavern with the Tree button.
- Companions level up with you: they get the XP you get from every won fight (half if they fell), on Auto-Battle and while you are away too. Gold training at a tavern still works, up to your level and the rarity's cap.
- The tavern now has a board of 4 recruits with rolled rarities (Common 55%, Uncommon 27%, Rare 12%, Epic 5%, Legendary 1%), new every 6 hours or now for a little gold. Rarer recruits cost more.
- Ascension: a companion at the top level of its rarity can climb one rarity at a tavern, for gold and Oath materials. The five Oath materials (Fealty Shard, Oathstone, Heartbound Ember, Kingsworn Seal, Thornfather's Tear) drop only in dungeons: floor guardians always leave some, other dungeon monsters now and then. Mythical companions come only this way.
- Companions you already have keep their level and get the lowest rarity that fits it, with all their points free to spend.
- Guide: companions, rarities, trees, the recruit board, Ascension and Oath materials. The new texts are in Ukrainian too.

## v0.22.25 — Third test pass: tidier fights (2026-12-15)

- In a fight, monsters still on their way now share one line ("On the way: …", soonest first), so the cards of the ones at your flank and the buttons sit higher on a phone.
- The Auto-Battle window no longer gives away the fight it is replaying: the session count leaves that fight out until its replay ends and says "(+1 under way)" meanwhile.
- The new texts are in Ukrainian too.

## v0.22.24 — Steady turns (2026-12-15)

- Fix: you could win a fight and at once see a defeat screen. Two things did it. A win can draw an ambusher, and its free first strike could finish a wounded hero before they could act. And when the monster in front fell, the next one of its pack stepped up and struck, with the rest of the pack, in that same turn.
- An ambusher's first strike now wounds but never knocks you out: every fight gives you at least one turn to fight, heal or flee. When the monster in front of you falls and the next steps up, nothing strikes you for the rest of that turn. If a win draws an ambusher, the fight window says how the win went before the new fight.
- A turn clock for every fight. A turn lasts at least 2 seconds and at most 30, in solo fights, party fights, the ring and the battle for a land (party turns were 15 seconds to 2 minutes by size, land battles 60 seconds). A bar above the buttons shows the time left. When it runs out your hero fights on instinct with your Auto-Battle settings, also while you are away, so no fight hangs forever.
- Auto-Battle fights now take 2 seconds a turn instead of no time at all, a little faster than the quickest hand. The next search starts when the fight is over. Open the Auto-Battle window to watch the fight turn by turn; the bar at the top says Fighting while it lasts. Group Auto-Battle works the same way.
- Monsters come to each other's aid. From the 3rd turn of a fight against an ordinary monster or an ambusher (heroes of level 4 and up), another monster of the same place may hear the noise and come running to help, packmates first: a 6% chance each turn, at most one per fight. It joins at your flank and pays 60% of its XP and gold on top.
- Choose your target: every enemy at your flank now has a card with its health and a 🎯 Target button. Turning on one is free; the one you leave keeps its wounds, stuns and burns and strikes from the flank. The monster you attacked is marked ★.
- Guide: the turn clock, no knockout before you can act, help that comes running and choosing a target.

## v0.22.23 — Second test pass: phone fixes (2026-12-15)

- On phones, the line that says a monster is not a usual one (its size and rarity) folds to one line in a fight; tap it to read it all. "Turn 1 of 80" no longer breaks before the number.
- On phones, a siege card on the map scrolls when it is taller than the space above the panel, so the Assault the walls button can always be reached.
- The first line of a live duel now reads "The fight begins: A against B." instead of "A face B.", which sounded wrong for two single heroes.
- The new texts are in Ukrainian too.

## v0.22.22 — Fixes from a full test pass (2026-12-15)

- On phones, walking up to a building in a city now opens its panel at full height, so the counter is not hidden under the map. Tap ▾ to see the map again.
- Uncommon and Large monsters now appear from level 3, so the first fights on Hearthmoor Isle are against plain monsters.
- A new hero whose race adds health now starts the story at full health instead of a little hurt.
- In a trade, the other side's list says "No items, only gold." when they offer gold alone.
- Admin panel: setting a hero's side works again.
- The new texts are in Ukrainian too, as are the notes of v0.22.21.

## v0.22.21 — One button to close What's new (2026-12-15)

- The What's new window has no ✕ any more. Close it with Skip all (or Close when there is only one note) at the top, Onward at the bottom, or a tap outside the window.

## v0.22.20 — Monsters of every size, and a tidier Hero screen (2026-12-15)

- No two monsters are alike any more. Each ordinary monster and ambusher has a little more or less health (up to 10%) and hits a little harder or softer (up to 8%). Some are Small, Large or Huge, and some are of a rarer kind: Uncommon, Rare, Epic or Legendary. Bigger and rarer ones are tougher and hit harder, and they pay more XP and gold; rarer ones also drop gear more often.
- Badges beside a monster's name in a fight show what you met, with its numbers under the health bar. The monster's ⓘ card lists every size and rarity with its chance ("No two are alike"), and the guide has a new section in Combat.
- Huge and Rare monsters appear from level 4, Epic from level 8 and Legendary from level 12. Bosses, monsters with two health bars, guards and party fights stay as they were. Auto-Battle meets the new monsters too, also in the time worked out while you were away, so a hero that only just wins its usual fights can now lose to a strong one.
- Points waiting to be spent are hard to miss. While you have attribute points, a big counter stays at the top of the Stats view and a green number sits on its button. The skill tree shows the points left on each of its tabs and in a green label beside them.
- The attribute descriptions are rewritten with what a point gives today, and the notes around them are shorter and correct.
- The buttons at the top of the Hero screen are one compact row: Gear & bag, Stats, Professions, Materials and Companions. The second row (Combat and Professions) is gone: Professions is a view of its own. On phones the row shows icons with the name on the open one, arrows at the edges show that it slides, and nothing hides under it any more.
- Skill cards on the Skills tab are shorter: name, cost and what the skill does. Tap a card for its full numbers, tags and place in the tree.
- Gear you cannot wear yet has a lock on its picture and a red tag that says what it asks for (a level or attribute points), in the bag, at shops and at the auction, instead of a small line of text.
- Skill tree filters are brighter: a chosen filter is filled with its colour, the nodes it matches glow and the rest fade further.
- Ukrainian: counted words (1 очко, 3 очки, 7 очок) and dates now take the right form on devices whose own language is not Ukrainian.
- The new texts are in Ukrainian too.

## v0.22.19 — Time away is worked out at once (2026-12-15)

- Coming back after hours of Auto-Battle no longer means minutes of catching up. The game used to replay every missed fight turn by turn. Now it plays a few fights for real and works the rest out at once from your hero's latest real fights, so a whole night arrives in a second or two.
- The worked-out fights give what played fights give: XP, gold, gear drops (auto-dismantle rules still apply), hides, gems, food, essence, quest kills, proficiency, wear on your gear and used bandages, potions and arrows, all rolled with the same chances. Ambushes and defeats happen as often as they did in your recent fights.
- A level-up, a defeat or supplies running low end the working-out, and real fights take over until the game knows how your hero fares now. Changing gear, skills or the Auto-Battle style does the same.
- The Auto-Battle summary says how many of the fights were worked out.
- Everything answers faster. Every refresh of your hero (after each action and each timer) used to cost the server about nine times more work than needed; the same goes for starting a fight and for each Auto-Battle fight played for real.
- Auto-Gathering after a long time away is worked out about ten times faster.
- The new texts are in Ukrainian too.

## v0.22.18 — The Localization tab loads in pieces (2026-12-15)

- The admin Localization tab opens again. It used to ask the server for every game text and every translation in two huge answers, and on a busy server those ran past the time limit ("canceling statement due to statement timeout"). Now the texts arrive in small pieces, and a line counts them as they load.
- If the server is too busy, the tab asks for smaller pieces and tries again by itself. If that fails too, it says so and offers to try again instead of loading forever.
- Saving a translation no longer downloads the whole language again: the saved lines are updated in place and the list stays where it was.

## v0.22.17 — A phone screen you can read (2026-12-15)

- On phones the game has a new look. Text is bigger and clearer everywhere, and the smallest labels are no longer tiny. The PC layout has not changed.
- The two rows of text tabs at the bottom of a phone screen are now one row of icons: Adventure, Quests, Hero, Skills and More. More opens Guild, Social, Boss, Chat, Pouch, Guide, Settings and What's new.
- The top bar is shorter on phones: name, level, gold and pouch on one line, thicker health and mana bars with a thin XP line under them, and one line for what your hero is doing. Tap your name to open the Hero tab.
- Long explanations show only their first lines on phones. Tap one to read all of it.
- A fight fills the whole phone screen, and the action buttons stay at the bottom where your thumb is.
- The map has more room on phones. The floating Auto-Battle and travel strips are gone (tap the status line in the top bar instead), monsters are cards with big buttons, the list of first steps folds into one line, and in town the building you stand in opens first, with the other buildings one tap away.
- Settings has a Text size choice (Standard, Bigger, Biggest). It works on phones and on PC.
- The new labels are in Ukrainian too.

## v0.22.15 — Hearthmoor Isle, the long way round (2026-12-14)

- Talking to people is a conversation now. Each person has a portrait, what they said stays on screen, and your answers are buttons: their quests come first (❗ new, ? to hand in, … in progress), then what you can ask them. You can take and hand in quests right in the conversation.
- Every place has a People tab next to Here now, Ground and Journal. It lists everyone who stands there, marks who has work for you and who has something new to say, and Talk walks you over to them in town.
- The story of Hearthmoor Isle is longer: three new story quests (Faces of Hearthmoor, The thorn-wax seal and The Gnawed Deep) follow the Briarsworn letter that washed up with you, from the chapel to the Whisperwood and down into the isle's dungeon, before the envoys arrive.
- Twelve beginner errands from people all over the isle, each a first try of one thing: fishing, cooking, dismantling, wild resource sites, Auto-Battle, attributes, the skill tree, bounties, fighting beside another hero, the auction house and the second floor of the Gnawed Deep. Seven new people to meet: a beachcomber, an angler, a farmer, a quarryman, the Watch's cook, the landlady of the tavern and the harbourmaster.
- Beginner quests look the part: a 🌱 ribbon says whether it is a story quest or an errand, its chapter and what it teaches. The quest log has the beginner's path, five chapters with everything you have tried so far.
- On Hearthmoor Isle, Auto-Battle against a monster unlocks after 5 wins instead of 20 (not in the Gnawed Deep). Two new keepsakes: the Thorn-Wax Seal and the Brood Token.
- All the new people, quests and windows are in Ukrainian too.

## v0.22.14 — Announcements in every language (2026-12-14)

- System channel announcements with a hero's name in them ("Bardensen reached level 5!") are translated through one template each, so they show in your language for every hero. The admin Localization tab lists those templates under Server messages instead of one line per message under Announcements.
- Four announcements that could not be translated before (a rare find, a defeated boss, a plundered settlement and a land returning to the wild when its guild is gone) now can, with Ukrainian and Russian. A stray line of code ("{hearthmoor,gull_wreck}") is gone from the Localization tab.

## v0.22.13 — Every language, today's patches (2026-12-14)

- Ukrainian and Russian for everything added today: dungeons (all 60, with their floors, guardians, monsters, relics and chests), resource sites and town works, monster intents and the new moves, longer fights, the guide's Tempo, Dungeons and Resource sites sections, fight-log warnings, errors and patch notes.
- Dungeons are now in the admin Localization tab (Places), with their names, descriptions and floor names, and floor names show in the chosen language.

## v0.22.12 — Phone screens that fit (2026-12-14)

- Monster info on a phone: the window no longer slides sideways. Resistances, the special-attack box and the drop table fit the screen, with long names and "every win" wrapping onto a second line.
- Fight buttons on a phone: the three columns always fit the window, however long the words are in your language. A state such as "(recovering)" sits on its own small line under Skills instead of pushing Defend and the belt buttons off the screen. The PvP ring's buttons follow the same rule.
- Bottom tabs on a phone show their whole names. When they do not fit in one row they take a second row instead of shrinking to one letter.
- Long item names wrap onto a second line instead of being cut after a few letters: in your bag, in the Junk Dealer's sell list and in the auction's Sell tab.
- The quiver on a phone gives each arrow's name and numbers the whole row, with the count and the Shoot button below.
- The auto-dismantle rarity ladder and a few two- and three-column blocks (hero sheet, belt, siege and duel cards) can no longer grow wider than the screen.

## v0.22.11 — Resource sites (2026-12-14)

- Every mine, timberwood, herb glade and fishing spot is now a resource site. In lands that can be conquered a site is wild by default: a monster lair. The region map marks wild sites with ☠ and safe ones with 🛡, and the site's panel explains its state.
- Hunting at wild sites: the land's ordinary monsters roam them, so you can Fight, Auto-Battle and fight as a party there, under "Roaming here", just like at a hunting place.
- Gathering at a wild site is risky. Something attacks about once every 10 minutes of work (never before level 3, less often when the monsters are far below you). Gathering by hand, the run stops with your haul kept and you fight it yourself. On Auto-Gather your hero fights on instinct with your Auto-Battle settings and goes back to work after a win; a defeat ends the run. In return, every find on untouched ground has a 25% chance of one more unit.
- Safe town works: every city now has a Town Mine, a Timber Yard and Herb Beds (and a Wharf where there is water) a short walk from its gate, with no monsters and no ambushes. The four sites of Hearthmoor Isle are safe too.
- Guilds can tame a site. A member of the guild that holds the land clears the lair in a hard solo fight against its brood. The site then stays quiet for 24 hours, and an officer can found the works that fit it from the treasury: a Mine at a mine, a Sawmill in a timberwood, a Garden in a herb glade, a Fishing Hut at a fishing spot.
- The works stand on the site itself and are an ordinary guild building: levels, improvements, garrison, Collect and raids. The site is safe for everyone; guild members keep the 25% bonus, and outsiders who gather there leave a fifth of their ore, logs or herbs in the works' storage. Tear the works down or lose the land to its old ruler, and the monsters return.
- Mines, sawmills, gardens and fishing huts can no longer be raised on a free plot. The ones that already stand stay as they are.
- The guide has a new section, Resource sites, under Gathering & crafting. All numbers here are first guesses.

## v0.22.10 — Going down (2026-12-14)

- Dungeons: 60 of them now lie scattered over the whole world, about one land in nine, in every kingdom and on all three continents, plus one under the Old Quarry Road on Hearthmoor Isle. Crypts, abandoned mines, imperial ruins, sea caves, warrens, old forges and ice caves. On the map a dungeon is a dark marker in its land; walk in from that land's hunting place.
- Floors: a dungeon goes down 3 to 7 floors, deeper in higher lands. Each floor has three kinds of monsters and a guardian. Beat a floor's guardian once and the stair to the next floor stays open to you for good.
- Deeper is harder: each floor is two levels above the last, and its monsters are tougher than the same monsters outside (8% more health and 4% more attack per floor).
- Deeper pays better: +10% XP, gold and drop chance per floor, a chest of gold and the floor's best piece the first time you beat each guardian, and at the very bottom a relic of that dungeon that drops nowhere else (60 new named rings, necklaces and artifacts).
- Fights, Auto-Battle, parties, Call for help and Join fight all work in dungeons. Lose a fight down there and you wake at the entrance; your open stairs stay open.
- The guide has a Dungeons section (World & travel). All dungeon numbers are a first guess and will be tuned.

## v0.22.9 — Full mana, softer start (2026-12-14)

- Full mana from the first turn: the rule that a fight starts with at most 40% of your mana ready is gone, and so is the reserve. You start with all the mana you carry. Fights keep their length (about 8-10 turns for a normal monster of your level), because big damage skills still start half cooled down.
- An easier start: normal monsters of levels 1-5 have 20% less health and hit 40% softer than they did before the combat rebalance, and the bigger bars of v0.22.5 arrive gradually from level 6 up to level 15. A fresh hero now wins a fight of their own level in about 8-12 turns and loses about a third of their health, instead of 13-20 turns and half to most of it.
- Bosses, garrison guards and everything from level 15 up are unchanged.

## v0.22.8 — Washed ashore (2026-12-14)

- You really wake on the beach now. New heroes start at the Wreck of the Gull, a new level 1 hunting place on the shore of Hearthmoor Isle, instead of at the city gate. Captain Brannoc finds you there, and his first story quest is already in your Quests tab: win two fights at the wreck, then climb up to the town and hand it in at the Watch house.
- The wreck has its own Thornrats, Shingle Crabs and Wreck Gulls, each with its own drop, and two keepsakes of the place: the Gull Deckhand's Knit Cap and the Signet of the Gull's Captain.
- Join a class from level 1: every trainer in the Class Masters district now takes recruits at once. The Priest's initiation asks for four wins anywhere in Mossy Hollow, since its wisps are level 3.
- The race picker has a short stats guide: what Strength, Dexterity, Agility, Intellect, Spirit, Vitality and Resolve do, and which classes want them.
- One history for the whole game. The people of Hearthmoor now tell the same story as the prologue and the story quests: the Thornfall forty years ago, which the folk of the Lisle valley across the Sound call the Waking, and Lord Aldric Vane, who rode into the briars to bargain and came out as the Briar King. Their villages, the spire and the steppe lie across the water, not up the road.
- Every topic of the townsfolk can be heard on the isle: the ones that needed level 8 to 20 now open by level 6, before you sail. Captain Brannoc also tells why he was on the shore when you washed up.
- The prologue ends where you wake, and First steps, the guide and the quest texts follow the new start.

## v0.22.7 — A gentler start (2026-12-14)

- Levels 1-14 keep their pace: the bigger monster health bars and harder hits of v0.22.5 now arrive gradually. A normal monster has 1.3 times its old health at level 1, rising to the full double at level 15, and hits no harder at level 1, rising to the full 25% at level 15. A new hero's first fights went from about 10 turns to over 20 with v0.22.5; they are now about 13.
- Bosses and garrison guards are unchanged, and so is everything from level 15 up.

## v0.22.6 — Read the foe (2026-12-14)

- Monsters show their intent: under a monster's health bar the fight now says what it will do this turn, a plain Attack or the name of its move. Most monsters use a move every 2nd turn instead of every 3rd or 4th.
- Three new moves make those turns decisions. Guard: it does not attack and your hits do only 40% this turn, so use buffs, heals, shields and lingering damage and save your big skill. Wind-up: it does not attack, then unleashes a blow for 250% the next turn; stun it on that turn to waste the blow, or Defend to halve it. Rally: deal 15% of its health that turn to break it, or it heals 15% of its bar.
- Every monster with special moves has Wind-up, about half have Guard, and bosses and about a third of the rest have Rally. Bosses' second bars wind up and rally too.
- Auto-Battle and offline fights read intents: no big skills into a guard, a ready stun or Defend against an unleashed blow, and mana potions only once your reserve has run dry.

## v0.22.5 — Longer fights (2026-12-14)

- Fights last longer and every class gets there at a similar pace. Before, arcanists, rangers, necromancers and bards won a normal fight in 2-5 turns while wardens and druids needed 8-25. Now every class needs about 7-12 turns for a normal monster of its level and 15-25 for a warlord.
- Bigger health bars on both sides: monsters have twice the health (bosses and garrison guards 1.4 times) and normal monsters hit 25% harder (10% harder from level 50 up to 70, bosses and guards 10%). Heroes have 40% more health, and arcanists and rangers more on top, so two hits no longer kill a caster.
- A damage band per class: wardens, priests, monks, necromancers, druids and bards hit harder, arcanists a little softer. You see it on your stat sheet (attack, spell attack and health).
- Tempo: a fight starts with at most 40% of your mana ready. The rest of what you carried waits in a reserve and flows in, 10% of your bar a turn, and whatever is left goes back to your pool when the fight ends. Taking a blow gives you 4% of your mana bar.
- Damage skills with a cooldown of 6 or more start every fight half cooled down: open with smaller skills and buffs, then land the big one.
- Stun fatigue: a monster that was stunned shrugs off stuns for the next 3 turns (5 with Tenacity), so stuns can no longer lock a monster for a whole fight.
- Piercing blow: a new announced move in every monster's kit. It hits for 150%, ignores half of your resistance and cannot be blocked; Defend halves it.
- Turn limits doubled: 80 turns (120 for a boss with two health bars, 20 for a Hoarder).
- Monsters of levels 23-39 have up to 35% more health on top, because that stretch was easier than the rest of the road.
- XP, gold and loot per kill are unchanged; Auto-Battle still fights at the same pace.

## v0.22.4 — A map that keeps up (2026-12-13)

- The world map moves smoothly again on the bigger world. Its painted terrain was one picture of some 28,000 little trees, dunes and peaks, and the browser went through all of them for every strip of map you scrolled into view. It is now cut into small pieces and only the ones on screen are drawn: scrolling the map takes about a fifth of the drawing work it did.
- Zoomed out, the terrain is shown as ready-made pictures that your device makes once (a few seconds, the first time you look at a part of the world from afar) and then keeps. Zooming far out and back no longer stalls for a second.
- The game now keeps the world's data on your device: lands, places, monsters, items, skills and the rest. A login used to download about 5.5 MB of it every time; now it asks the server what has changed and downloads only that, usually nothing. Logging in is quicker, most of all on a phone or a slow connection, and the server has less to do.
- The game's own files are kept on the device too, so opening the game again does not wait for the network to hand them over.
- A well-travelled hero's map no longer carries every known place of the whole world at once: the small place marks are added for the lands near the screen as you move. Places, clicks and routes work as before.
- Fixed: with more than 1,000 buildings and city places in the world, the last ones could be missing from a city. All of them load now.

## v0.22.3 — The Cradle in your language (2026-12-13)

- Ukrainian and Russian for the third continent, the Briar Cradle: its 75 lands, their hunting places and gathering spots, the 30 kinds of monsters and their warlords, garrisons, Last Wharf and all the loot that drops there.
- Also translated: the fishing spots in the kingdoms and the old lands, the tier 8 to 10 shop and crafted gear, the fishing rods and the new arrows. With this, the whole road to level 70 reads in Ukrainian and Russian.

## v0.22.2 — The Wastes in your language (2026-12-13)

- Ukrainian and Russian for the second continent, the Kharzul Wastes: its 80 lands, their hunting places and gathering spots, the 30 kinds of monsters and their warlords, garrisons, the port of Dustwater and all the loot that drops there.

## v0.22.1 — Varrowmere in your language (2026-12-13)

- Ukrainian and Russian for the first continent, Varrowmere: its 84 lands, their hunting places and gathering spots, the 30 kinds of monsters and their warlords, garrisons, and all the loot that drops there.
- Names of lands and places are translated, not just spelled out, so a land keeps its meaning: Drownmere reads as the Drowned Lake. Item names show the place they come from in brackets.

## v0.22.0 — Every word in its place (2026-12-13)

- Ukrainian and Russian for everything added on the road to level 70: the new screens (Grocer, Kitchen, Larder, granaries, ship passages, border writs), the guide sections, the patch notes since v0.21.1, the new error messages and journal lines, and the hand-written game text (ingredients, keepsakes, potions, story quests, the new skills and tree nodes, trainings, city spots and settlement types).
- Dishes now read naturally in every language: their names are built from the kind of dish and its main ingredient, so the adjective agrees with the dish.
- The generated world of the three continents (lands, places, monsters and their loot) gets its translations in the next update.

## v0.21.9 — Bread for the frontier (2026-12-13)

- Food in the lands is real now: Farms, Gardens and the new Orchards and Fishing Huts fill each land's granary with ingredients of the land's tier (grain, milk, greens, fruit, honey, the fish of its waters), and the people eat from it. A Fishing Hut needs a land with a fishing spot.
- How a land eats shows on its settlements card, with what is in store: well fed lands gain stability, a stronger siege garrison and cheaper food at their Grocer; hungry and starving lands lose people, their garrison weakens and food gets dearer. A starving land is the easiest to besiege.
- Deliver food: stand in a land with settlements and hand ingredients or cooked dishes to its granary. The hungrier the land, the better it pays (up to 150% of their value), and a cooked portion feeds 1.5 times its share of the pot.
- Supply contracts on the war board: deliver 600 food in one front's lands within 24 hours, for the same gold and war push as a monster contract.

## v0.21.8 — What's in the pot (2026-12-13)

- Cooking: every city has a Kitchen. Put 2 to 6 ingredients in the pot, pick a method (boil, stew, roast, fry, bake, raw or brew), and the dish is worked out from what went in: there is no recipe list. The window shows the dish before you cook, the same pot always makes the same dish, and the first hero to cook a pot discovers it.
- Meals and drinks: one meal and one drink can work at a time, for 30 to 90 minutes, in every fight and in Auto-Battle. Each gives a main bonus and a smaller second one (max health, attack, armor, max mana, crit, dodge, regeneration or gold), stronger with higher-tier ingredients, tastes that go together and a pot that leans one way.
- Outside cities you can cook at a campfire from the Consumables window: roast and boil, with ingredients up to tier 3. Your dishes wait in the Larder, there and in the Kitchen.
- Cooking skill decides how often a pot burns and earns XP with every pot; the Master Cook in the Profession Masters district teaches three lessons.

## v0.21.7 — Rods and ingredients (2026-12-13)

- Fishing, the fifth gathering trade: about half the lands now have a fishing spot by the water (335 in all): shores on the coasts and across the sea, lakes and rivers inland, fen pools and ice holes. It works like the other gathering, with ×10, ×50 and Auto-Gather, a Fishing skill up to 100 and a fishing rod in its own tool slot (tiers 1-10; the Toolmaker sells the first two, the rest are made at the General Workshop). A Master Angler teaches three lessons in every city with Profession Masters.
- Ingredients: 103 new materials for the pot, in ten tiers. Fish, shellfish, roe and kelp from fishing; meat from beasts (30% of wins, more with Skinning), and sometimes fat, bones, eggs, honeycomb or a venom gland; herbs, spices and berries from herb glades, nuts, mushrooms, fruit and honey from timberwoods and salt from mines, now and then with a find; and grain, vegetables, milk, eggs and cheese from the new Grocer in every city's market, with well water for nothing.
- Every ingredient carries eight virtues and six tastes for Cooking, which comes in the next update: you will put what you like in the pot, and the dish is worked out from what went in.
- The Professions tab now shows Fishing beside Mining, Woodcutting and Herbalism, and the best tier it shows now goes up to tier 10 (it stopped at 6).

## v0.21.6 — The long climb (2026-12-13)

- Levels 41 to 70 come faster: past level 40 each level now needs the level-40 amount times (level ÷ 40)^1.3, so level 50 needs about 541,000 XP (was 707,000) and level 69 about 823,000 (was 1.58 million). The whole road from 40 to 70 is about 18 million XP instead of 28 million. Levels 1 to 40 are unchanged.
- Monsters above level 62 grow more gently (+4.5% health and +3.5% attack a level instead of +6% and +4.5%), because the last gear tier arrives at 62. A level 70 monster now has about 11% less health and 7% less attack.
- Arrows for the far shores: Quivers of Duskiron (level 42), Skyforge (52) and Heartstone (62) arrows, at the fletcher and the Ranged Workshop.
- Behind the scenes: a fight simulator (npm run sim) builds a hero of every class at any level and runs real fights against monsters and warlords, so balance changes can be checked before they ship.

## v0.21.5 — A proper start (2026-12-13)

- Leaving Hearthmoor Isle is now part of the story. The last story quest, Passage off the isle, belongs to Osric Harrow, the Harbourmaster, at the new Harbour in Hearthmoor. After the Hearth Moot you choose your banner there and sail at once to its capital. It is one way: no road or sea lane leaves the isle any more, and no ship comes back. Heroes of level 10 or more who skipped the story may still board.
- Border writs: entering the lands of another kingdom now costs a writ of 100 gold per level (at least 600), good for 24 hours in that kingdom. Your own kingdom, the neutral lands of Ashcross and the Thornwild stay free, and a war contract lets you cross into that front's enemy for free. The map shows the writs a route needs before you set out, and a planned route stops at a border you cannot pay for.
- Keepsakes: seven story quests and the steward's last first-days quest now give a unique keepsake, such as the Salt-Stained Locket or Wren's Codex of Vael. Keepsakes never enter the bag, so they cannot be traded, sold, mailed or dropped. Use each once on the Hero tab (Stats) for Thornweb points or attribute points, for good. Story quests you already handed in give theirs now.
- New heroes hear a short prologue about the fall of Vael and the wreck of the Gull, then wake on the shore of the isle (not at the city gate).
- Story fixes: the wreck now gives you a Rawhide Jerkin, so Dry clothes can always be done; seven envoys arrive for the Moot, not five; the market quest asks only for a sale; and Choose a banner, which could never be handed in once you had sailed, is completed for everyone who was stuck with it.
- The language can be chosen on the login and Create your hero screens.
- First time here? The patch notes now open as a short welcome with only the newest update and a Start playing button, instead of nearly 200 updates to scroll. Long lists of new updates show the newest three first, with Skip all at the top.
- Quests from your steward now say to hand them in at the Steward's hall in your capital (they said Hearthmoor).
## v0.21.4 — Across the Open Sea (2026-12-13)

- Three new continents lie across the Open Sea, for levels 41 to 70: Varrowmere (41-50), the drowned ruins of a fallen empire where dead legions still march and giants walk the moors; the Kharzul Wastes (50-60), dunes, storms and the forges of dead sorcerer-kings; and the Briar Cradle (60-70), where the thorn was born. 239 new lands with 717 monsters of 18 new families, a warlord and a garrison in every land, and a signature drop for every monster and two keepsakes for every place.
- Each continent has a free port town with every service of a capital: Varrow Landing, Dustwater and Last Wharf. Ships sail from every kingdom's capital to Varrow Landing (400 gold), from there to Dustwater (1,200 gold) and on to Last Wharf (3,000 gold). The fare is paid when the ship sails, both ways.
- Beyond the sea no kingdom keeps the peace: outside the three ports, anyone may attack anyone, as around Ashcross. The lands have no owners yet; their warlords rule them, and guilds can besiege them like any other land.
- Gear of tiers 8, 9 and 10 (levels 42, 52 and 62): every weapon, armour piece, shield, belt, pack and jewel of tier 7 now comes in Duskiron, Skyforged and Heartstone (and their woods, leathers, cloths and gems), sold in the shops and made in the workshops from the new materials. Every land beyond the sea has a mine and a wood or herb patch of its tier, and the gathering cap of each tier now sits just above the next tier's need (tier 7 gathering now teaches up to 70).
- Six new brews for the far shores, made at the alchemy bench: Duskbloom Salve, Void Bomb, Skyreed Tonic, Titan Brew, Heartstone Ward and Heartvine Draught.
- The world map draws the sea around the round world and the continents, with their coasts and names. Monsters past level 40 follow the old curve for now; the rebalance for levels 41 to 70 comes in the next update.

## v0.21.3 — Higher branches (2026-12-13)

- The Thornweb grows an outer ring for levels 41 to 70: 288 new nodes. Past each class's far cluster lie two Ascendant clusters (notables from level 50), a second keystone of that class further out (level 60), and between every two neighbours an outer bridge (level 55). Travel nodes out there give +6 to an attribute.
- Every subclass branch grows too: four new trunk nodes below the root (levels 40 to 55), and six more nodes past each specialization's apex, with an Ascension notable at level 50 and a Pinnacle at 65. With 21 branch points at level 70 you fill your trunk and twig with one to spare.
- 24 new class skills, three per class at levels 45, 55 and 65, from Bulwark Slam and Last Stand to Falling Star, Requiem, Opus Magnum and Palm of Heaven.
- Class and Profession Masters teach three more ranks of every lesson (two more for Mastery studies), on the same level and price steps.
- Every hero gets a free tree reset for the next 7 days to rebuild with the new nodes.

## v0.21.1 — The road to seventy (2026-12-13)

- The level cap rises from 40 to 70. Heroes at level 40 keep the XP they banked and start toward 41 right away. Levels 1 to 40 work exactly as before; the XP curve, attribute points, passive points, branch points and skill points simply carry on to 70.
- Skills get a 4th Sigil socket at level 50 and a 5th at level 65. The loadout gets an 11th skill slot at level 50 and a 12th at level 60.
- Tiers 8, 9 and 10 for everything that has tiers: from level 42, 52 and 62. Every material gets three new tiers (Duskiron, Skyforge and Heartstone ore and ingots, Abyssal Opal, Stormheart Ruby and Heartstone gems, Ghostbark, Skyroot and Heartwood timber, Duskbloom, Skyreed and Heartvine, Wyrm, Titan and Heartbeast hides and leather, Void, Celestial and Heartstone Essence), with refining, fusing, splitting and herb transmuting. Every tool comes in Duskiron, Skyforge and Heartstone.
- Professions reach the new tiers at 60, 70 and 80 for gear and tools, and at 36, 42 and 48 for refining materials. The guide's tables now run to level 70 and tier 10.
- This is the first step of the road to level 70. The new lands, monsters, gear, skills and tree nodes for levels 41 to 70 come in the next updates.

## v0.21.0 — A lighter map (2026-12-13)

- The world map is fast again. With 334 lands it had grown to 86,000 drawn pieces, and two pulsing rings made the whole map repaint on every frame (8 frames a second on a PC, 2 on a phone). It now pans at full speed on both, and looks the same.
- Zooming no longer redraws the map at every step: the map scales smoothly while you turn the wheel or pinch, then sharpens once.
- The painted background (paper, colour washes and the 20,000 little trees, hills and waves) is drawn once and reused, instead of being rebuilt as live pieces. On a phone the map is ready about three times sooner and uses about a fifth of the memory.
- Opening a land and going back to the world map is quicker: the world layer stays ready in the background.
- The game starts from a smaller download: the guide, the admin panel, the patch notes and the skill tree load the first time you open them. The game's places, monsters and roads now load all at once instead of in ten rounds.

## v0.20.9 — Every banner (2026-12-13)

- New guide tab, Kingdoms & races: from Hearthmoor Isle to a banner, the six races, the six kingdoms and the Free City side by side, open-world PvP and the endless wars, all in one place.
- First steps follows the new start: talk to Captain Brannoc, win a fight, spend your points, join a class, choose a banner at level 6 and report to the Steward in your capital.
- The last side perks are live. Ashcross heroes earn +10% XP and gold from monsters in the neutral lands, and the Ashcross war board pays them for contracts on any front (gold only, no push on the meter). Valdremar travels 10% faster on roads between its own lands. Sunreach's crown lands have 15% weaker walls in a siege.
- Story scenes no longer cut a quoted line in half.

## v0.20.8 — The Moot's end (2026-12-13)

- The Hearth Moot ends in a real fight: the Briarsworn assassin waits in Mossy Hollow, a level 6 boss a little stronger than Mother Bramble. The Hearth Moot quest now asks you to bring him down, alone or with Call for help.
- Story scenes: when Captain Brannoc, Old Mag, Sister Wren or a steward gives you a story quest, their words open as a short scene you can read through or skip.
- First days in your kingdom: every capital (and Ashcross) has a Steward's hall. The Steward gives three quests only to heroes of that side: read the war board, use the mailbox, and clear a threat at home (Ashcross asks you to reach level 8 instead).
- The Chronicle: a new Guide tab keeps every story page you have heard, in order, so you can read the tale again.
- Fixed: the last patch notes said eleven story quests; there are twelve.

## v0.20.7 — Washed ashore (2026-12-13)

- The story start: new heroes wash ashore on Hearthmoor Isle after the wreck of the Gull. Twelve story quests from Captain Brannoc, Old Mag and Sister Wren teach one thing at a time (fighting, gear, shops, hunting a land, gathering, crafting, a class) and tell the history of Vael, the Thornfall and the Sundering, up to the Hearth Moot and the truce that dies before it is signed.
- Choose a banner: a side is now chosen from level 6. Choosing on Hearthmoor Isle sails you at once to the docks of that side's capital (or Ashcross). The ships do not take heroes with a side back to the isle.
- The envoys' errands count a friendly duel, a letter or parcel, an upgrade at the Smith or a companion from the tavern. New quest goals show what to do ("Buy something at a shop", "Reach level 6").
- Dying on Hearthmoor Isle no longer costs gold. Heroes who already chose a side never see the story quests.

## v0.20.6 — The endless wars (2026-12-13)

- The endless wars: seven fronts burn between the crowns: the Drowned Raids (Kaldmark and Duskmere), the Pearl War (Duskmere and Sunreach), the Debt War (Sunreach and Varnholt), the Grove War (the Covenant and Valdremar), the Crown War (Valdremar and Kaldmark), and the Ember Line and the Green Line, where Varnholt and the Covenant hold back the Thornwild.
- Each front has a war meter. Every 6 hours it moves a little by chance and by what heroes did: monsters slain in the front's lands, open-world fights won against the other side and war contracts finished. The Briar King pushes on his own, so the Thornwild lines need holding. When a meter is full, the loser's front land nearest the line falls to the winner and world chat hears of it. Cities, towns and guild-held lands never fall this way.
- ⚔ War board: open it from your side line on the Hero page to see every front, its meter, its lands and the latest lands won. At the war board in your own capital you can take one war contract at a time: slay 25 monsters in a front's lands within 24 hours for 20 gold a level, and a big push for your side.

## v0.20.5 — Open-world PvP (2026-12-13)

- Open-world PvP: tap a hero under Heroes here and press 🗡 Attack. The fight starts at once on the live ring, 30 seconds a turn; a defender who does not act fights on instinct. Heroes who are hunting, gathering or walking can be attacked (their Auto-Battle stops); heroes already in a fight cannot.
- Where: nobody may fight in cities, towns, guild cities, settlements or on Hearthmoor Isle. In kingdom lands and the Thornwild you may attack heroes of other sides, but not your own guild or anyone 8 or more levels below you. In the neutral lands around Ashcross anyone may attack anyone. A line at the top of Heroes here tells you which rule holds where you stand.
- Nobody is hurt for real, but the loser drops 5% of the gold they carry to the winner and is safe from attacks for 10 minutes. You cannot attack the same hero again for 30 minutes, and attacking ends your own protection.
- Ganking: attacking a hero 10 or more levels below you in the neutral lands wins no gold and puts a bounty on your head (25 gold a level). Whoever beats you in the open world claims it. Bounties show as 💰 beside a hero's name.
- Side perks now work in open-world fights: Kaldmark's Shieldwall (+5% damage and health, and the crown pays 10 gold a level for each enemy-kingdom hero beaten) and Sunreach's hired armies (-5% health).
- Ranked duels (rating and ladder) now only count in the six capitals and Ashcross. Friendly challenges still work everywhere else, unranked.

## v0.20.4 — New lands, monsters and drops (2026-12-13)

- New hunting lands: 217 new lands fill the kingdoms, the Thornwild and the neutral middle. Each kingdom has its own monster families (frost trolls and wolves in Kaldmark, drowned crews in Duskmere, scorpions and djinn in Sunreach, and many more), from about level 8 near the capitals to level 35 at the crater and the coast. The Thornwild holds level 32-38 lands and the lands around Ashcross level 36-40.
- Every new land has a hunting ground with three monsters, a warlord's lair, a garrison, a mine and a herb patch or wood. Every monster drops its own signature piece and every land has its own keepsake, beside the usual drops of its level. Warlords rule their lands until a guild takes them.
- The world grew to make room: lands spread out further and roads were rebuilt between neighbours. Ships still sail from Hearthmoor. If you are on the road, your journey goes on as planned.
- Varnholt is squeezed by the bay, so it got fewer new lands than the other kingdoms for now.

## v0.20.3 — The round world (2026-12-13)

- The round world: the map is now a disc. The neutral Free City of Ashcross and its towns Waystone and Lastlight stand around the sealed Heartstone Crater in the middle, and six kingdoms each hold a wedge from the middle to the coast. The Thornwild in the south belongs to no one yet.
- 21 new cities: every kingdom has a capital and two towns, and Ashcross has two towns. Each has the same services as Hearthmoor: shops, auction house, Junk Dealer, apothecary, Enhancement Center, workshops, tavern, guild hall, stables, class trainers and Profession Masters.
- Every land kept its monsters, rulers and owners and moved into the kingdom that fits its landscape. Roads were rebuilt between neighbouring lands. If you are already on the road, your journey goes on as planned.
- Hearthmoor is now Hearthmoor Isle, in a bay off the south coast. Ships (40 minutes) sail from Hearthmoor to every capital and to Ashcross, and they are drawn as blue lanes on the map. Kingdoms get wide coloured borders and big names.
- More hunting lands, monsters and drops for every kingdom come in the next update.

## v0.20.2 — Auction scopes (2026-12-13)

- Auction scopes: when you list an item or a stack of materials, choose who may buy it. My guild costs half the listing fee, My kingdom the normal fee, and Everyone one and a half times the fee. Your side's auction perk applies first.
- Guild and kingdom listings are hidden from everyone else and show a ⚑ or ♜ mark. The auction filters have a new Sold to row. Listings from before this update stay open to everyone.

## v0.20.1 — Chat moderation and live chat (2026-12-13)

- Chat moderation: tap a player's line in Global, Guild or Party chat to report it (spam, insults, scams, hate or your own reason) or block them. Reports keep a copy of the line and go straight to the admins.
- Admins can delete single lines, clear a hero's recent lines, warn, mute (no Global, Guild or Party chat) for 15 minutes up to for good, and ban a hero from the game. Players always see the reason and how long it lasts; a banned hero sees a screen with both.
- A new Moderation tab in the admin panel: the report queue, every hero's moderation history and recent lines, who is muted or banned now (lift with one click), a word filter that stars out words, and a slow mode and minimum level for Global chat.
- Chat and the world boss now update through Realtime Broadcast: new lines, deleted lines, the boss's HP and the damage board arrive instantly with much less work for the server than before. After a lost connection the chat and board reload what you missed.
- The guide explains reporting, mutes and bans under Basics.

## v0.20.0 — Kingdoms (2026-12-13)

- Kingdoms: six kingdoms (Kaldmark, Duskmere, Sunreach, Varnholt, the Sylvarran Covenant and Valdremar) and the neutral Free City of Ashcross. Every hero chooses a side once, right after the race; heroes from before see the choice on their next login.
- Each side has its own advantage and drawback: cheaper or dearer shops and auction fees, free postage, no gold lost when you lose a fight, faster crafting or alchemy, more from gathering, cheaper Smith upgrades, more HP or healing, slower roads, less gold from monsters. Parts that need open-world PvP, the kingdom wars or the new world map start with those updates; the side cards say which.
- Changing sides costs 500 gold per level, works in a city, and then waits 7 days. Your side shows on the Hero tab, in the guild roster and in the guild list.
- Kingdom guilds: a guild belongs to its founder's side and only takes heroes of that side. A leader can declare the guild independent (5,000 gold; free for older guilds until Dec 27), and an independent guild takes heroes of every side. After 7 days it can swear to a kingdom again. Ashcross guilds are independent from the start.
- The guide has a new Kingdoms and the Free City section under Guilds & lands. The capitals and towns themselves come with the new world map, next.

## v0.19.8 — Mail (2026-12-13)

- Mail: every city and every guild village or city has a post. Send a letter to any hero by name (5 gold, arrives in about a minute, read it anywhere).
- Parcels: up to 6 stacks of items and materials plus gold (10 gold + 2 per stack). Pick the post where it should wait; it takes 5 to 30 minutes by distance and the receiver collects it there. Mail yourself to move things between cities.
- The receiver can send a parcel back for free; a parcel left for 14 days goes back by itself. Up to 30 sends a day, and blocked heroes can't mail each other.
- The Friends tab is now the Social tab, with Friends and Mail halves. A dot shows new mail, and each friend has a Mail button. The guide explains mail under Party & PvP.

## v0.19.7 — Friends and blocking (2026-12-13)

- Friends: a new Friends tab with up to 100 friends. Add a hero by name or from Heroes here; they accept or decline. You see who is online, where each friend is and when they were last seen, and can invite them to your party or trade from the list.
- A notice when a friend comes online (Settings can turn it off), and a dot on the Friends tab when someone asks to be your friend.
- Block list: a blocked hero's chat lines are hidden, and neither of you can send the other friend requests, party or guild invites, trades or duel challenges. Block from Heroes here or by name on the Friends tab.
- The guide explains friends and blocking under Party & PvP.

## v0.19.6 — Playable races (2026-12-13)

- Six playable races: Human, Sylvan, Stonekin, Hrim, Pell and Thornblood. Each adds a few attribute points and a perk (more XP, a resistance, extra bag slots, more gold, thorns, faster walking in their own lands...) and has a weakness (a weaker resistance, fewer points somewhere, slower horses, weaker healing...).
- Every hero chooses a race once: new heroes right after naming their hero, everyone else on their first login after this update. Humans also get their free attribute points for the levels they already have (one per 10 levels).
- Racial points are a bonus on top of your own points, so stat resets never touch them. The Hero tab shows them in each attribute's bonus, and your race next to your level. The guide has a new Races table under Hero & build.
- This is the first step of the big world overhaul: kingdoms, a neutral free city, a much bigger world, a story start on Hearthmoor Isle, mail, friends and open-world PvP come in the next updates.

## v0.19.5 — Journal in your language (2026-12-13)

- The Journal now speaks your language: wins, loot, Auto-Battle summaries, crafting, gathering, buying and selling, hiring, travel and challenges are written as whole sentences that can be translated, instead of English pieces glued together. Loot also shows its rarity the way the rest of the game does (Junk, Common...).
- Ukrainian and Russian now have every text added in the last two updates, including the skill facts (cooldown, damage, damage over time) and the map's monster counts.

## v0.19.4 — Even more of the game translated (2026-12-13)

- More of the game follows your language: counts now use each language's own plural forms ("5 turns", "7 monsters", arrows, steps, points), and many remaining English bits are translatable: skill facts on the Skills list, land labels on the map, gathering tiers and tools, requirement lists ("and"), skill damage lines and about 80 more.

## v0.19.3 — More of the game translated (2026-12-13)

- Much more of the game now follows your language. Lists and labels that used to stay in English (class and district names, chat channels, item and stat labels, tooltips, pop-up messages, confirmations) are now translated, because the game waits for your language to load before it starts.
- The guide, the item database, item details and the material market can now be translated, sentence by sentence. Bold and italic words stay inside one sentence, so translators see the whole thought.
- Messages the server still writes as plain English (PvP and party fight lines, siege and guild news, journal entries, 'you are busy' notices and others, about 500) are now listed under a new Server messages category in the Localization tab and shown translated once they are.
- Summon names, Sigil 'fits' lines, tree node rules and branch names, and class roles joined the translatable game content. Hero, guild and settlement names and what players type in chat stay as written.

## v0.19.2 — Languages managed in the game (2026-12-12)

- Admins can now manage the game's languages in the admin panel's new Localization tab: add a language, keep it hidden while it is being translated, preview it, then publish it for everyone.
- Every text in the game can be translated there: the interface, NPC dialogue, fight log lines and error messages, and the names and descriptions of items, skills, tree nodes, monsters, places, quests and companions (about 11,700 texts). Each category shows its progress, and the list filters by Missing, Outdated (the English changed after it was translated) and Translated, with search.
- Translations are checked as you type: a lost {0} slot is flagged. Export the texts of any filter as a file, translate it elsewhere, and import it back in one go.
- Settings lists every published language. Anything not translated yet shows in English. Russian moved from the game files into the database with all its existing words, so nothing changes for Russian players; names of items, monsters and places can now be translated too.

## v0.19.1 — Rule-changing keystones for every class (2026-12-12)

- The 8 keystones on the Thornweb's far ring now each change a rule of combat, at a cost, and open at level 20: Iron Oath (every skill also shields you for 6% of max health; you can never dodge), Blight Bloom (all your damage is poison), Blood Price (skills cost 5% of max health instead of mana), Glass Lantern (your spells always crit, 30% less health), One Voice (healing, shields and buffs reach your whole party and buffs last 2 turns longer; damage skills 25% weaker), Thousand Cuts (damage skills hit twice as many times at 55% each; you never crit), Last Ember (double damage while under 35% health) and Unbroken (+100% tenacity against stuns; every cooldown 1 turn longer).
- Titan's Grip (wield two two-handed weapons) now has its own node on the shared tree, past Heavy Hand on the Warden's far side, so every class can take it from level 20. Warbringers keep theirs. Crown of Thorns was already open to all.
- The rules work in hunts, Auto-Battle, the PvP ring and land battles. All numbers are first guesses.

## v0.19.0 — No more stat caps (2026-12-12)

- No more hard caps on any stat. Crit, dodge, block, lifesteal, thorns, tenacity, resistances, attack speed, double strike, accuracy, penetration, regeneration, cooldown cut, boss damage, tree bonuses, weaken, Auto-Battle speed, summon modifiers, gathering and crafting chances: each works exactly as before up to its old limit (its knee), then keeps growing, more slowly.
- Chances that must never reach 100% (dodge, block, tenacity, resistances, cooldown cut, weaken, travel speed) creep toward it past the knee: dodge 60% before the curve shows as 53%, 100% as 68%, 200% as 82%. Amounts with no natural ceiling (lifesteal, thorns, boss damage, speed, tree bonuses, penetration) keep growing forever: lifesteal 50% gives 33%, 100% gives 43%, 200% gives 54%.
- Critical hits count half past 50%. Past 100% the rest becomes a chance of a Devastating crit: the crit applies again at half strength. Double strike counts half past 35%, and past 100% it becomes a chance of triple strikes and more.
- Unbreakable bosses no longer throw away damage past 12% of their bar: a quarter of the rest now gets through.
- The PvP ring uses the same curves in place of its own tighter caps. Admin test items of any size stay safe: the only limits left keep numbers small enough for the database.
- Guide: new 'Stats past their knee' section in the Combat tab; every 'at most' in the guide and on the Hero sheet is updated.

## v0.18.9 — Where masteries live now (2026-12-12)

- Masteries are no longer chosen or worn in slots. Each one is a node on your subclass branch (Skills tab, Skill tree, the branch tab next to the Thornweb): learn the node with a branch point and it works all the time. The node's panel now says it is a mastery.
- Class Masters' Mastery studies now say which branch node each study strengthens and whether you own it yet. A study only counts once you have learned that mastery's node.

## v0.18.8 — Subclass picker is back on the Skill tree (2026-12-12)

- Fixed: since the Thornweb update the Skill tree no longer showed the subclass picker, so heroes at level 10 had nowhere obvious to choose one. The picker is back at the top of the Skill tree (and in the Skills list) until you have a subclass and, from level 20, a specialization. Choosing is free.
- Your class trainer now says where to choose your subclass or specialization if you have not yet, and still lets you change them later for gold.

## v0.18.7 — Skill rework: tags, sockets and Sigils (2026-12-12)

- Every skill now has tags, the same as the Thornweb's (Melee, Ranged, Spell, Summon, Song, Party, the seven damage types, Life, Block...). They show on every skill, and tree nodes with a matching damage tag make it stronger: an equipped skill's card shows how much your tree adds.
- Sockets: every skill has 1 socket from level 10, 2 from level 20 and 3 from level 35. Tap a skill in your loadout to fill them. Changing them is free outside a fight.
- 16 Sigils change how a skill works: Split (twice the hits at 60% each), Echo (one more strike), Swift (shorter cooldown), Leech (health back), Bulwark (a shield), Overcharge (+35% power, +50% mana), Chorus (reaches your party), Hex, Rot, Mending, and six Brands that change the damage type (Stone, Venom, Frost, Arcana, Storm, Ember; one per skill). Each fits only some skills. You unlock them on the diamond Sigil nodes of the Thornweb, in the mixed areas between two classes.
- Sigils work in hunts, Auto-Battle, the PvP ring and land battles. A Sigil whose tree node you give back simply stops working until you take the node again.
- Cleanup: 41 damage skills that hit much softer than others of their level and cooldown were raised to a fair floor. No skill was removed or weakened. All numbers are first guesses and will be tuned.

## v0.18.6 — The Thornweb: one shared passive tree (2026-12-12)

- The class trees are gone. Every class now shares one huge passive tree, the Thornweb: about 550 nodes on the Skills tab. Each class starts at its own crest on the outer ring and grows outward from there, into its own clusters, the mixed areas between neighbouring classes, or the general clusters around the centre.
- Node kinds: travel nodes (+4 to an attribute), minor nodes, larger notables, diamond Sigil nodes in the mixed areas, and 8 octagon keystones on the far ring that are very strong but cost you something. Every node has one rank. Points are unchanged: 1 a level plus 1 every 5 levels (48 at level 40).
- Every node carries tags (melee, ranged, spell, summon, the seven damage types, defence and utility). Find and filter lights up nodes by name or tag. Tap any node to see the shortest route to it, then Learn the route spends all its points at once.
- New passive effects: attributes, damage by element (+% fire, frost, poison...), melee and ranged damage, and more mana. They work in hunts, Auto-Battle and the PvP ring.
- Subclass branch: at level 10 your subclass opens a smaller tree of its own with its own points (1 at level 10, then 1 every 3 levels, 11 at 40). At level 20 it forks into five twigs, one per specialization, holding that specialization's masteries, capstone and apex. Masteries are no longer worn in slots: they are nodes on your branch. A full branch holds six of them instead of three worn ones, so each gives half its old numbers.
- Take back a single node at your class trainer (10 gold a level) as long as the rest stays connected to your start. Every hero got all tree points and masteries back, and resets and refunds are free for the next 7 days. All numbers are first guesses and will be tuned.

## v0.18.5 — XP and gold in monster info (2026-12-12)

- A monster's ⓘ Info now shows what a win pays you: the XP (its base, the level gap against your level and your XP bonuses from skills and gear) and the gold range (with your gold bonuses; hoarders pay three times). Bosses with two bars count both bars, and pack members that join add 60% of their own on top.

## v0.18.4 — Every drop is tagged by where it comes from (2026-12-12)

- Every drop in a monster's ⓘ Info now has a tag: its own (only this monster), this place (only this place), the land's name (only places in that land, like Hearthmoor Vale), or N places (common gear, mostly plain set pieces, found in many places across several lands).

## v0.18.3 — Every monster and place has its own loot (2026-12-12)

- Every monster now drops a piece of its own. Each of the 423 ordinary monsters and ambushers has one item no other monster drops, made from what it is: Bramble Wolves give a Hide Mantle, Fire Imps an Ember Wand, Thorn Knights a Greatsword, Marsh Wisps an Essence. About 3% a win, ambushers three times that, at the monster's level.
- Every hunting place now has loot of its own: two items found nowhere else, themed on its land (a Rotting Mire Glowcap Lantern, a Dune Sea Scimitar...). An uncommon piece at about 2% a win and a rare keepsake under 1%, dropped by any monster there.
- The plain set pieces that many places share drop half as often, so you find gear about as often as before, but now mostly things you can only get there. Nothing was taken out: every item still drops where it did. The new pieces sell for a bit less than other named drops. All chances are first guesses and will be tuned.
- A monster's ⓘ Info lists its own piece first (marked its own), then the place's own items (this place), then the rest. Search a monster's or a place's name in the Item database to see what it drops; each new item says which monster or place gives it. The guide has a new Where gear drops section (Gear).

## v0.18.2 — Tap the status line, and a new guide (2026-12-12)

- Tap the status line under your name and a window opens on what your hero is doing, from any tab. Travel shows the journey road by road (or your walk stop by stop) with Turn back and Stop at the next land or place. Gathering shows the place, tries and finds, the haul so far, your skill's XP and the room left in your Resource Bag. Crafting shows the pieces done, the time per piece and your profession's XP. Auto-Battle shows this session's wins, XP, gold, latest drops and the last fight's log. Group Auto-Battle shows the party's run. Each window has Stop and a button to the place on the map.
- During a fight, tapping the status line brings a hidden fight window back. The ⏳ replay line after a night away explains what is being replayed. The red Bag full and Resources full tags open your bag or your Materials.
- The guide is redesigned: categories down the side with the sections of the open one, each section a card, a search that lists its hits at the top, and on phones a category strip and a Jump to a section picker.
- A new Classes category covers all eight classes: a card for each, how to join and switch, and for every subclass its stat changes, its signature mechanic, its PvP ring health share and all five specializations, read straight from the game's data so it never goes out of date.
- Guide text brought up to date: the Necromancer, Druid and Bard everywhere classes are listed (health, mana, trainers, builds, weapons, shops, proficiencies), the corrected Agility speed (+0.006 a point) and the Plaguebringer's 20% damage. Long sections are split (gear, crafting, Hearthmoor, guilds) and there is a new Party & PvP category.

## v0.18.1 — Auto-dismantle redesign (2026-12-12)

- Auto-dismantle, redesigned. It now lives in a 🔨 strip at the top of your bag that shows at a glance whether it is on and what it takes. Tap it to open the settings.
- Simple mode: one choice, "dismantle new drops up to" Junk, Common, Uncommon or Rare, plus two optional limits (only plain items; only items 5+ levels below you). Picking a level the first time also switches auto-dismantle on.
- Rules mode, for full control: every rule reads as a sentence ("Dismantle Uncommon or worse that are 5+ levels below me"), shows how many bag items it takes, and is built from a list of conditions instead of walls of buttons. A rule must name its rarities, or you pick "Any rarity" on purpose.
- "Never dismantle" protections are shorter and clearer, and bonuses you want to keep are picked from a grouped list instead of 47 buttons.
- Your bag right now: the settings show every item in your bag with what would happen to it (dismantled by which rule, or kept and why), live as you change things. Lock an item from there, or dismantle exactly the listed items at once.
- Every change saves at once with an Undo for a few seconds. No more Save button, and nothing is saved behind your back when you leave the tab. A rule you are editing goes live when you press Save rule.
- When your bag is full and auto-dismantle is off, the bag offers to turn it on, and the Auto-Battle summary links straight to the settings.

## v0.18.0 — Clearer trade notices, safer bag dismantle (2026-12-12)

- Trading: when a bag is too full for the trade, the reason now shows in red inside the trade window instead of behind it. Each side also gets a warning in the window as soon as their own bag can't hold what they would receive, with how many slots to free.
- Error and status messages now always appear above open windows (trade, duel ring, setups, the full skill tree), errors stay on screen a little longer, and you can tap one to close it.
- Auto-dismantle: "Check my bag" now clears as soon as you change a rule, and "Dismantle these N now" takes apart exactly the items in the list (it used to run your saved rules again, which could take more or fewer items than shown).
- Auto-dismantle: a rule with no rarity picked now shows a red warning, because it can take items of any rarity up to your rarity protection.
- Necromancer tree: the companion bonus nodes now just say "+X damage dealt by your summons" (Necromancers have no companion). Other classes read "(summons: +X damage)" instead of "(a Necromancer's summons: ...)".

## v0.17.9 — Lighter Auto-Battle catch-up (2026-12-12)

- Fix: Auto-Battle could overload the server. When you come back after a long time away, the game replays the fights your hero had while you were gone. It did that in big batches back to back, and on our small server that could use up memory and slow everyone down until requests failed. Batches are now half as long, the game pauses briefly between them, and after a failed batch it waits 10 seconds instead of asking again at once.

## v0.17.8 — Fight log and errors as codes (2026-12-12)

- Behind the scenes: every fight log line and every error message from the server now comes with a code and its numbers, and your game turns that into text. Nothing looks different today, but it lets the fight log and error messages be translated (Russian later) and lets automated tests check fights by their numbers instead of reading sentences.
- About 94% of the lines in a typical fight have a code (the rest are a few class-mechanic and effect-summary lines that still come as plain text), and all 689 error messages do.

## v0.17.7 — Lighter fight updates and server tests (2026-12-12)

- Fights send less data: each action now answers with only the new lines of the fight log instead of the whole log again, and the party fight check every 2 seconds does the same (it also no longer sends your own copy of the log while the fight runs). In a 40-action fight that is about 40% less data, more in longer boss fights.
- Behind the scenes: the game now has automated server tests that play fights through the same calls the game uses, so combat and party changes can be checked before they reach you.

## v0.17.6 — Summons rework (2026-12-12)

- Summons now have their own HP (a share of your max HP set by the creature) and armor, and monsters can hit them. A summon at 0 HP is smashed.
- Monsters turn on your summons about a third of the time (more with several summons, a taunting one or while you Defend, at most half). Special attacks other than Flurry still come at you.
- Each summon has its own reach: Bone Archers 4, wraiths 3, Fly Swarms 2, most others 1. A summon out of reach closes in first, and an engaged summon can hold the monster up.
- Big summons (Grave Knights, Abominations, Bone Giants, Flesh Golems...) taunt: they draw blows more often.
- Necromancers no longer start with a stray companion. The Bonelord path's pet bonus now works on summons (+20% damage).
- New Bonelord notable Dread Command (Legion branch, level 25, 2 ranks): summons gain 20% of your spell damage bonus per rank as damage, HP and armor.
- New modifiers: summon damage, summon HP, summon armor, summon lifesteal, summon taunt (summons only), companion damage and companion HP (every companion and summon).
- Scythes' main stat is now summon damage and summon HP (spell power halved). New Bonebound grimoires (summon modifiers) and Spiritcaller totems (companion modifiers) at the shops.
- Summon and companion modifiers roll as bonus lines on scythes, summoning grimoires and totems, and can be enchanted on them and on jewellery.
- Plaguebringer path damage bonus raised from 8% to 20%.
- Summons show an HP bar, their reach and a taunt mark under your health bar.

## v0.17.5 — Auto-dismantle switch saves at once (2026-12-12)

- Auto-dismantle fix: the "Auto-dismantle new loot" switch only took effect after you pressed Save at the bottom of the panel, so leaving the tab quietly switched it back off. The switch now saves the moment you tick it, and it also sits in the panel's title so you can flip it without opening Set up.
- Unsaved rule changes are no longer lost either: if you leave the Hero tab with edits you haven't saved, they are saved for you.

## v0.17.4 — Auto-dismantle fix and selling in bulk (2026-12-12)

- Auto-dismantle fix: the "keep items better than what I wear" protection (on by default) kept almost every drop. It counted plate for a robe wearer, swords for a scythe wielder, gear whose stats you don't have yet, and every copy of the same upgrade. Now it only protects gear you could put on now, a weapon of the kind you already fight with, and only the best copy of it in your bag (two for rings). Everything else goes to your rules as intended, also when you press Dismantle now.
- Junk Dealer: sell as much as you like in one go. Tick any number of bag items, type how many of each material to sell (any amount, "all" or "Pick all shown"), add spare consumables from your pouch, then press Sell once. One-kind material sales take any amount too, not only 1 or all.
- Spare consumables (bandages, potions, brews, scrolls) can now be sold to the Junk Dealer for a quarter of the Apothecary price (a first guess).

## v0.17.3 — Balance pass across all eight classes (2026-12-12)

- We simulated every one of the 80 specializations at level 30 against normal monsters and three bosses, and every subclass against every other in the PvP ring, then tuned the outliers. All numbers are still first guesses and will move with your feedback.
- Fragile burst specializations now survive bosses: the first mastery of the Starcaller, Prismatist, Ironshot, Sharpshooter, Spellfletcher, Exorcist, Inquisitor, Shadow Palm, Thunder Leg, Tiger Claw, Iron Fist, Venomfang, Shadowstalker, Headhunter, Windrunner, Blademaster, Giantslayer, Jester, Enchanter, Dissonant, Hearthsinger, Warchanter and Bladesinger adds 6-10% max HP and 4-6% lifesteal. Several of them used to win almost no solo boss fight; now every specialization wins about half or more.
- Stalker: damage +4% → +10%, max HP 0 → +6%. It was the weakest subclass in normal fights and in duels.
- Emberwright: Wildfire Soul critical damage +40% → +25%. It was the strongest specialization both against monsters and in the ring.
- PvP ring toughness factors: Stalkers 150% → 200% of their health, Shepherds 130% → 160%, Sages 130% → 150%, Bonelords 190% → 260%, Plaguebringers 160% → 190%, Elementalists 100% → 80%, Skalds 130% → 115%.
- Result: the duel win rates of the 16 subclasses went from a spread of 80% to 21% down to 66% to 39%. Every specialization now wins 79-100% of normal fights.

## v0.17.2 — Three new classes: the Necromancer, the Druid and the Bard (2026-12-12)

- Three new classes join the class hall in Hearthmoor, each with its own mentor and an initiation quest from level 5: Vesna Hollowmere teaches the Necromancer, Old Briar the Druid and Lark Fennimore the Bard. Guild cities can hire all three trainers.
- Necromancer (Intellect, scythe): skills raise undead that fight beside you for several turns. Every fallen foe and every turn your dead or your blight are at work gives a Soul (max 6). Undying: once a fight, a killing blow with 3+ Souls leaves you standing. Blood magic spells cost health as well as mana. The least health of any class.
- Necromancer subclasses: the Bonelord keeps up to 3 raised dead at once and feeds them Souls (+15% power and +1 turn each); the Plaguebringer stacks Blight on the foe (up to 6 stacks of poison every turn) and pays for power with blood.
- Druid (Intellect, totem): form skills shift you into Bear form (25% less damage taken), Wolf form (20% more damage and crits) or Tree form (stronger heals and shields, 3% health back a turn). Spells pull you back to your own shape; after a shift you cannot change again for 2 turns, and every shift sheds bleeding, burning and poison.
- Druid subclasses: the Wildshaper fights as a bear or a wolf (a shield when you become the bear, a sure crit when you become the wolf); the Grovewarden roots itself as a tree, heals the party over time and binds the foe with roots.
- Bard (Dexterity, lute): a song skill starts a song that plays every turn on its own, blessing the party, healing, cursing or hurting the foe, and builds Crescendo (each step +20%, up to 5). A Finale ends the song for +30% per Crescendo. A song's buff never replaces a stronger buff of the same kind.
- Bard subclasses: the Skald's basic hits add Crescendo, so its Finales come twice as fast; the Trickster's songs can charm the foe so it misses, and its tricks weaken and confuse.
- Each new class has 7 class skills, 4 skills per subclass, 5 specializations per subclass with 8 skills each (30 new specializations in all, from the Gravelord and the Lichborn to the Ursine, the Bloomcaller, the Warchanter and the Siren), a 131-node skill tree, 24 masteries and Class Master drills and studies.
- New weapons: scythes (two-handed, cut with your spell attack, reach 2), totems (one-handed, spell attack and spell damage, reach 2) and lutes (two-handed, Dexterity, reach 4, so a Bard stands in a party's back row), with their own proficiencies. The Weaponsmith sells scythes and the Curio shop totems and lutes, levels 1 to 30.
- New class headgear any hero may wear: the bone circlet (robe; Intellect, Resolve), the antler crown (medium; Intellect, Vitality) and the feathered hat (light; Dexterity, Spirit), sold by the Armorer at levels 1 to 30.
- Crafting: every tier of the new weapons and headgear has a pattern. Scythes (Smithing) and totems (Woodworking) are made at the Arcane Workshop, lutes and feathered hats at the Ranged Workshop, bone circlets (Tailoring) at the Arcane Workshop, antler crowns at the Melee Workshop.
- On instinct (land battles, missed turns in the ring) a hero now starts songs, raises the dead and takes a beast shape by themselves.
- PvP ring: the frail new subclasses get the same toughness factor as other fragile ones (Bonelords fight with 190% of their health, Plaguebringers 160%, Tricksters 150%, Skalds 130%), while Wildshapers (80%) and Grovewardens (90%) get less, like Guardians.
- Fixed: a raised servant fed with Souls in the PvP ring made the skill fail.
- Balance check at level 30: the 30 new specializations win 81-100% of normal fights in 6 to 26 turns, and 33-100% of boss fights. Druids beat every boss tested and Necromancers nearly every one; Bards are the weakest against bosses. All numbers are first guesses.
- Guide: a new section on the three classes, their subclasses, weapons and headgear (Hero & build), plus the reach table and the workshops.


## v0.17.1 — A signature mechanic for every subclass (2026-12-12)

- Every subclass now has a signature mechanic of its own, shown as a chip above your actions in a fight and under each fighter in the PvP ring. It works the same by hand, on Auto-Battle, in parties and in the ring.
- Guardian, Grit: blows you take (even on your shield) build Grit, Defend builds 2. Each Grit cuts damage taken by 3% and answers every blow with a riposte; at 3+ your next damaging skill spends it for more damage and a shield.
- Warlord, Momentum: every attack that lands adds +4% damage, up to 5 stacks; executions and big finishers cash it in, but one heavy blow (over 12% of your health) breaks it.
- Elementalist, Reactions: switching element between damage spells sets off a reaction (+30% damage plus burn, chill, stun or mana back). Repeating an element does nothing.
- Occultist, Hex: spells, curses, stuns and summons lay Hexes that make all your hits land harder; an execution spends them for a huge blow.
- Marksman, Aim: ending a turn at range (or in a party) builds Aim; your next skill spends it for more damage and critical chance. Getting hit costs Aim.
- Stalker, Opening: every dodge or block gives an Opening; your next hit is a critical strike, 15% harder.
- Shepherd, Grace: overhealing becomes a shield for you and your allies, and every heal or shield also smites the foe (Atonement). Healers can finally win fights alone.
- Purifier, Zeal: every damaging skill builds Zeal; at 4 it bursts into a free Purge that also heals you.
- Striker, Chi: basic hits and dodges build Chi; your next skill spends it, and at 5 Chi it starts with a perfect strike.
- Sage, Harmony: alternating support and attack makes each one 40% stronger, and support after an attack gives back mana.
- Subclass stat packages were evened out to make room for the mechanics: Guardians deal 10% more damage, Shepherds 10% more (still -5%), Sages lose their -10% damage, Warlords lose their -10% defense, Stalkers their -5% health.
- Auto-Battle now Defends against an announced heavy blow when it has no guard skill and little shield, and it knows how to use every mechanic (when to spend Grit, Aim or Chi, when to switch element, alternating for Harmony).
- PvP ring: Guardians fight with 60% of their health, Stalkers with 150%, Shepherds, Purifiers and Sages with 130%, so tanks no longer win almost every duel by outlasting. Grit's riposte deals 40% of its usual damage there.
- Balance check at level 30 (all 50 specializations): normal fights now take 2 to 18 turns, where tanks and healers used to need up to 36. Duel win rates of the 10 subclasses now spread from 75% to 14% (before: 85% to 9%); Stalkers still lose the most duels and the frailest specs still struggle with bosses. All numbers are first guesses, and the next updates add the Necromancer, Druid and Bard.
- Guide: a new Subclass mechanics section (Hero & build), and the subclass picker shows each mechanic.


## v0.17.0 — Cities built from scratch, a Junk Dealer in every city, walking routes (2026-12-12)

- Guild cities are now built from nothing. A new city is just a gate; every shop, workshop, the auction house, the Enhancement Center, the tavern and the rest is a building project with its own gold, materials and build time.
- City works: an officer starts a building, then any member in the city brings gold from their purse or materials from their Resource Bag (officers can also pay from the treasury and storehouse). When everything is delivered, the builders need 10 to 45 minutes, and the building opens by itself. Up to 2 buildings go up at once in a city.
- The specialised workshops and the Enhancement Center need the General Workshop first. A project can be called off before the builders start; what was delivered goes back to the guild.
- Each city keeps its own progress. Hearthmoor stays fully built. Guild cities that already stood were cleared down to their gate, and what their guild paid for buildings went back to its treasury and storehouse. Hired trainers stayed.
- Guild cities grow quarters like Hearthmoor: the city's plot is the Central Square, and the Shops, Workshops and Class Masters quarters appear inside its walls on the region map as soon as their first building stands.
- Every city has its own Junk Dealer with his own hourly cart and his own auctions. In a guild city he has to be built first, and his cart leans towards finds for the land's level.
- Walking inside a land: Walk here now takes the whole shortest path, stop after stop, without clicking each area, offline too. Or press 🧭 Plan my own route, tap the places to pass through, and Walk this route. The route is drawn on the map, the status line shows the stops left, and Stop at the next place ends it.
- Admin: a City building tab to change what each building costs and how long it takes, and to restock any city's Junk Dealer; each guild city shows its projects with Deliver all, Finish now and Cancel + refund, and can start one.
- Guide: City works, quarters, the Junk Dealer and walking routes are updated. All costs and times are first guesses.

## v0.16.9 — Drop details and journey segments (2026-12-12)

- Monster info: tap any item in the Possible drops list to open its full details right there: tier, every stat, requirements, what its weapon or armor type does, value, and a comparison with what you wear. Tap it again to close.
- Long journeys: when you travel over several roads, the status line now shows a bar cut into one segment per road, each as wide as its road takes. Each segment shows its own time: ✓ for roads already behind you, a live countdown for the road you are on, and about how long for the roads ahead.
- The status line also says which road you are on (for example road 2 of 4), where the journey ends, and the time left for the whole journey. On a phone the segments show only their times.
- Guide: the status line and the monster drop list are updated.

## v0.16.8 — The battle for the land, played by hand (2026-12-12)

- The battle for the land after the walls fall is now a live battle played by hand, built on the PvP ring. Every hero of both guilds in the land takes part, turn by turn.
- On your turn you pick your target (tap an enemy card), then attack, use skills and belt items, defend or wait. Turns are 60 seconds in a siege (30 in the ring).
- The regional garrison fights beside the defenders: each building with soldiers is a company with the HP of all its soldiers. Companies act at once, played by the server, and strike with as many soldiers as can reach.
- Heroes who are away when the battle begins, or miss three turns in a row, fight on instinct (healing when low, best skill on the weakest foe) until they press Take command. Anyone can hand over with Fight on instinct.
- Heroes on Auto-Battle, Group Auto-Battle or gathering in the land are called to the field when the battle starts.
- Anyone standing in the land can watch the battle from the siege panel. The report keeps everyone's final state and the whole fight log.
- 30 rounds, then the side in better shape takes it. A draw means the defenders hold. As in the ring, nobody is hurt for real.
- Guide: the battle for the land is rewritten.
- Server migration 0115.

## v0.16.7 — Group Auto-Battle (2026-12-11)

- Group Auto-Battle. A party leader presses 👥⟳ next to a regular monster and the whole party that is there and free keeps fighting it together, again and again, without anyone pressing anything. It runs with everyone offline too.
- Every hero picks a group role in the Party panel. Damage hits as hard as it can. Support heals and shields the party when anyone drops under a level you set, keeps blessings up and fights the rest of the time. Defender defends on heavy strikes and when an ally is hurt, which draws the monster onto them.
- Each hero also sets when to use their own bandage and whether to drink mana potions, and can switch off being pulled into a run.
- Group fights use the party fight rules: +75% monster HP per extra hero, a second strike from 3 heroes. Everyone gets full XP, 75% of the gold and their own roll for drops, whatever their role. The run panel shows what each member has earned, and every member gets their own Auto-Battle summary.
- Between fights the group rests until everyone is back at the percentage the leader chose. The run ends when the leader stops it, fewer than two members are left, the group is beaten (unless told to keep going), or nobody of the group has opened the game for 12 hours. Any member can leave the run on their own.
- The status line under your name shows a running Group Auto-Battle with its countdown, and a notice tells you when it ends.
- Fix: in party fights the reward of a win was worked out a moment after the win was written, so auto-dismantle rules and Auto-Battle summaries never saw it. Now drops from party fights follow your auto-dismantle rules.
- Monster rows in the area panel wrap on narrow screens so the buttons no longer squeeze the name.
- Guide: new section Group Auto-Battle under Combat.
- Server migration 0114.

## v0.16.6 — Building plots and the battle for the land (2026-12-11)

- Guild buildings are back on the map. Since the unified map they were left out of the region layer, so nobody could walk to them. Every building now has its own plot inside its land, on the World map and on the region map.
- Each kind of building is drawn as what it is: farms with fields around a farmhouse and barn, walled cities with towers, gates and streets, castles with a moat and a keep, villages around a well, mines with a pit and spoil heaps, sawmills by a stream, gardens with flower beds, camps inside a palisade, archer towers. Plots grow with the building's level, and improvements show on the drawing.
- Tap a plot to open the building. Its panel shows the view from inside with its parts named, what it gives the land, a Walk here button, and everything you could do before: collect, upgrade, improve, garrison, set city laws, or raid it.
- Guild cities open their shops, workshops and trainers from the city's own plot.
- Sieges: the battle for the land. When the walls of a guild's land fall, the land is no longer lost at once. After 5 minutes of muster, every member of the besieging guild standing in the land fights every member of the holding guild there plus the regional garrison: the soldiers of every building in the whole land. The winner holds the land.
- The battle is fought in rounds on the server, online or not. Castles raise the soldiers' HP and Archer Towers their damage. Fallen heroes get up at 1 HP; soldiers that fall are gone. If the besiegers win, the old garrisons are scattered.
- The land's panel shows the muster countdown and who stands on the field, and afterwards a battle report with a round by round replay. Lands with soldiers show their regional garrison before any siege.
- Lands of the world's rulers still fall as soon as their garrison breaks.
- Guilds now hold up to 30 members (was 20), and a guild of one can declare a siege (it took 3).
- Admins: a Next stage button on a running siege (open the assault, break the walls, or fight the battle now).
- Guide: Guilds now covers building plots and the battle for the land in full. Battle numbers are first guesses and will be tuned.
- Server migration 0113.

## v0.16.5 — Item quality (2026-12-11)

- Item quality is now something you can work on. Gear you craft rolls its make (Crude, Normal, Fine, Superior, Masterwork) with a quality bonus that moves chance from Crude and Normal to the better makes. Drops and shop goods keep the plain 15 / 50 / 25 / 9 / 1% chances.
- The quality bonus adds up from four things: +1% for every profession level above the pattern (at most +30%), +4% per tier of the crafting tool you carry, +2% per upgrade level of that tool (at most +20%), and the new Master lesson Fine Finish (+6% a rank, 5 ranks). The cap is +150%.
- Fine Finish is taught by the Masters of Smithing, Woodworking, Leatherworking, Tailoring, Gemcutting and Enchanting in the Profession Masters district.
- Hero, Stats, Professions has a new Item quality panel: the plain chances, and for each craft your bonus split into its parts with the five chances it gives you.
- Every gear recipe in a workshop shows its quality bonus and the chance of Fine or better; hover for the parts and all five chances.
- Guide: a full Item quality section under Gathering and crafting (the formula, a table of chances, every source, how each Master lesson plays in, and the order of the rolls).
- Server migration 0112.

## v0.16.4 — Recipe details follow the rarity you pick (2026-12-11)

- Workshops: the details under a recipe now change with the Rarity picker. They show the picked rarity, the base stats at that rarity (+10% a step), how many random bonuses it rolls, and about what the Junk Dealer pays for one.
- The comparison with what you wear uses the picked rarity too.
- Guide: Aim for a rarity updated.

## v0.16.3 — Rarer work takes more (2026-12-11)

- Aiming for a rarity at the bench now costs more: each aimed piece takes 1.5 times the pattern's materials and fee for one rarity step up, 2 times for two, and 0.5 more for every further step (up to 4 times).
- The recipe row shows the raised amounts, and the Rarity picker the cost of every choice, as soon as you pick one. Craft max counts with the raised cost.
- Guide: Aim for a rarity updated.
- Server: migration 0111.

## v0.16.2 — Aim for a rarity at the bench (2026-12-11)

- Workshops: every gear recipe has a Rarity picker. Aim above the pattern's own rarity and each piece that comes out is at least that rare, but fewer come out: 45% for one step up, 20% for two, 9% for three, 4% for four, 2% for five, a little better for every profession level above the pattern.
- A piece that comes out can still roll rarer than the aim, and exceptional work tries five times for it. A piece that does not come out is an ordinary failure (materials spent, sometimes Junk left).
- The picker lists the chance for every rarity; the job panel, the result line and the finish notice show the aim and how many pieces beat it.
- Guide: Aim for a rarity (Gathering and crafting).
- Server: migration 0110 (craft_start with an aim, rarity floor while rolling an aimed piece).

## v0.16.1 — Two wings of the Hall, craft any quantity, and a status line that never hides (2026-12-11)

- The Hall of Masters is split into two districts on the Hearthmoor map: Class Masters (the five class trainers) and Profession Masters (the twelve gathering and crafting Masters).
- Workshops: every recipe has a quantity box and two buttons. Craft makes the number you typed; Craft max makes everything your materials, gold and free bag slots allow, up to 500 pieces in one job (was 20). Hover for the total time.
- Status line: what you are doing now has its own row under your name, the same for every activity, with a detail, the time left and a progress fill. Auto-gathering shows the place, the countdown of the current try and what you found; crafting shows the item and which piece of how many; travel shows how many lands follow; Auto-Battle names the monster.
- Notices at the top of the screen when something ends on its own: a crafting job (made, exceptional, failed), a gathering run (the haul, or a full bag), arriving after a road, Auto-Battle stopping, a new level, a new profession level, a full bag. Tap to dismiss.
- Red tags beside your name warn while your bag or Resource Bag is full.
- Guide updated: status line and notices, the two wings of the Hall, craft quantities.
- Server: migration 0109 (a crafting job holds up to 500 pieces).

## v0.16.0 — Crafting rework (2026-12-11)

- Any pattern can be attempted at any level. Below the asked level each piece fails with 25% + 7% per missing level (at most 95%); a failed item is ruined or comes out as Junk.
- Exceptional work at or above the level: 2% + 1% per level above. Double amount for materials and brews, at least Superior quality and five tries at a higher rarity for items.
- Crafting takes time, a few seconds to about a minute a piece, faster with skill. The bench shows a progress bar and a Stop button.
- Your profession level and XP bar are shown while you craft and while you gather.
- Master perks apply: fewer failures, more exceptional work, materials kept, faster work.
- Guide: crafting section rewritten for the new rules.

## v0.15.9 — Masters, training and new stats (2026-12-11)

- Class Masters: every class trainer now sells training in ranks. Mastery Focus, spell or skill damage, cooldowns, critical damage, health, Auto-Battle speed, one lesson for each subclass and a study for each general mastery.
- Hall of Masters: a Master for each of the 12 gathering and crafting professions, with lasting perks bought for gold at profession levels.
- New stats on the sheet: Crit damage, Spell damage, Skill damage, Magic, Skill and Global cooldown reduction, Auto-Battle speed.
- Stats has two tabs: Combat and Professions. Professions shows Auto-Gathering efficiency (units an hour and where the speed comes from), hide chance, crafting levels and Master perks.
- Guide: Masters and training, the Stats panel.

## v0.15.8 — Monster packs and 38 new monsters (2026-12-11)

- Monster packs: wolves, vermin, bandits, the risen dead and flocks may answer when you attack one of them (level 4 and up). Helpers arrive over the first turns, strike from your flank at 35% strength and step up one by one when the monster in front falls. Each pays 60% of its XP and gold on top and adds 10 turns to the limit.
- Pack leaders always bring their pack, and it flanks at 60% while the leader stands.
- Nine new monster traits: Pack leader, Frenzy, Shell, Phasing, Death burst, Splitter, Caller, Coward and Hoarder. Two new special attacks: Hex and Snatch (steals gold until you win).
- 38 new monsters, one for every hunting ground of the 17 great lands, each built around the new traits. About 160 existing monsters now hunt in packs and about 60 gained a trait that fits their name.
- The fight screen lists the pack with arrival turns, the monster list marks pack monsters with a paw, and the monster card explains the odds. Auto-Battle and party fights follow the same rules.
- Guide: new section Monster packs, new traits and attacks, turn limits.

## v0.15.7 — Bounties for every land, Wanted notices, and the board of the fallen (2026-12-11)

- The Bounty Board covers the whole world: one repeatable bounty for every open land (win 15 fights anywhere in it) and a Wanted notice for the ruler boss of each of the 17 great lands. The old board only knew the 13 places of the first five lands; those bounties are retired (one you already hold can still be finished).
- The board shows what is near your level (up to 2 above, 8 below), nearest first, with the rest behind Show all.
- Board of the fallen, beside the Bounty Board: a hero beaten by a monster their quest asked for is posted with the monster and the place. A Bounty Board contract is lost with that fight and must be taken again; quests from people keep their progress.
- Avenge the fallen: beat the monster that put another hero on the board within a day and the Watch pays you a purse (about three fights' gold at that monster's level). Both heroes are told.
- Every quest now says where to go in the map's words: the place and its land, and the lair for a boss. Quest texts for places outside the Vale name their land. Quest rewards follow one formula tied to what a fight pays at the target's level; most pay more than before, boss quests much more.
- Quest markers on the map and in fights understand land bounties.
- Guide, Hearthmoor: quests, the Bounty Board and the board of the fallen.

## v0.15.6 — Named gear rebuilt on the current curves (2026-12-11)

- The 142 named pieces that monsters, bosses and quests give were still on numbers from before the rebalance: a rare boss breastplate of level 17 had 24 armor where the plain shop plate of level 15 has 33. Each is now the plain value for its kind and level, +6% per rarity step (common +6%, uncommon +12%, rare +18%, epic +24%). Most got stronger; two that had copied a heavier piece's armor (a robe and a shield) came down to their own kind.
- Their attributes now suit them: no more Strength on robes, Intellect on light armor or five attributes on one ring. Heavy armor carries Strength, Vitality and Resolve; medium Strength, Dexterity and Vitality; light Dexterity, Agility and Vitality; robes Intellect, Spirit and Resolve; weapons what they strike with. A piece keeps at most three, weighted by what it had, and rarer pieces carry more points.
- Requirements of named gear match a plain piece of the same kind and level, and sale values follow one formula by level and rarity.
- Gear you already own changes with its template, so check your hero. The plain sets, crafted jewelry, belts, backpacks, arrows, tools, horses and the Junk Dealer's oddities are untouched. All numbers are first guesses.
- Guide, Gear: a new paragraph on named gear.

## v0.15.5 — A more comfortable mannequin: the slot list stays beside the slot (2026-12-11)

- Hero, Gear & bag: the list of what fits a slot now opens beside the slot you tapped and follows you as you scroll. Before, it sat at the very top of the panel, so tapping a tool at the bottom opened a list you had to scroll up to find.
- The eleven tool slots are small tiles in two rows instead of three tall rows, and the long explanation of tools is folded behind What do tools do?, so the whole mannequin is shorter.
- On a phone the slot you tapped scrolls clear of the sheet that slides up, so you see the slot and the list together.
- Guide, Gear: the mannequin section describes the new layout.

## v0.15.4 — Full item details, skill filters, the turn limit in view, materials at auction, and tiers (2026-12-11)

- Every lot on the Junk Dealer's cart, everything you sell him and every workshop recipe now opens into a full details panel: tap All details on a lot, or the name of an item or recipe. It shows the tier, rarity, slot, weapon or armor type and what that type does, every stat and bonus, each requirement ticked or crossed for your hero (level, Strength, Dexterity, Agility, Intellect, proficiency), a comparison with what you wear, durability, a known curse, what it dismantles into, the Junk Dealer's price and a link to the Item database. Materials and brews have the same panel.
- Skills menu: a row of buttons filters the list by category (All, General, Class, Subclass, Specialization, Waiting), each with a count. A second row narrows by type (Physical, Magic, Support) and by state (Equipped, Learned, Can learn now, Level too low). Your choice is remembered. Universal skills are now headed General skills.
- The turn limit is shown before and during a fight. A monster stays for 40 turns (60 for a boss with two health bars); if you have not won by then it loses interest and slinks away with no reward and no penalty. The monster list and the monster's Info card say how many turns you get, the fight shows Turn 7 of 40 with a reminder on the first turn, and a warning counts down the last 10 turns. A fight that ran out of turns now says so.
- Materials can be sold at the auction house. The Buy, Sell and My listings tabs each have an Items side and a Materials side. Pick a material from your Resource Bag, say how many and the price for one; buyers can take any part of the stack, so one listing can sell to many heroes. The fees are the same as for items: 2% of the whole stack when you list it and a 5% cut of each sale. Listings last 48 hours, and what is left comes back to your Resource Bag when you collect it. You can have 10 material listings up, apart from your 10 item listings.
- Every item and material shows its Tier. An item's tier comes from its level: tier 1 is level 1-4, tier 2 is 5-9, then 10-14, 15-19, 20-24, 25-29, and tier 7 is level 30 and up. Tools show their own tool tier. You will see it in your bag and on worn gear, in shops, at the Stables, at the auction house, on the Junk Dealer's cart, in workshops, in the Resource Bag (T1 to T7 beside each material), on ground drops, in a monster's drop list and in the Item database.
- Guide: Basics, Combat, Hero & build, Gear, Gathering & crafting and Hearthmoor cover the details panel, the skill filters, the turn limit, material auctions and tiers.

## v0.15.3 — A Jewelry Workshop, and alchemy at the Herb Garden (2026-12-11)

- Hearthmoor has a fifth workshop: the Jewelry Workshop, in the Workshops district next to the Arcane Workshop. Linnea Goldwright makes every ring, pendant and artifact there. The Arcane Workshop no longer makes jewelry; it keeps staves, wands, grimoires, robes and essence.
- Alchemy moved to the Herb Garden. Old Mag's garden now has an alchemy bench under her quests: every salve, draught, mana potion, oil, charm and flask is brewed there, and herbs are transmuted there. The General Workshop keeps materials, tools, backpacks and belts.
- Nothing else about the recipes changed: the same materials, gold, proficiency levels, tool bonuses and extra-brew chance. Only the place you stand in is different, and the game tells you where to walk if you try at the wrong bench.
- Guild cities get a Jewelry Workshop and a Herb Garden with an alchemy bench too.
- The Jewelry Workshop has its own icon (a bench with a gem ring), and the Herb Garden's icon gained a flask.
- Guide (Gathering & crafting, Hearthmoor, Where to find things) and the Item database now name the Jewelry Workshop and the Herb Garden as the place for each recipe.

## v0.15.2 — Second pass: new-version notice, rematches and a turn alert (2026-12-11)

- When a new version of Thornvale comes out while you have the game open, a small bar at the bottom says so and offers a Reload button. An old tab talking to a newer server was behind several "it fixed itself" bug reports.
- The ring: after a duel both heroes get a Rematch button, which sends a new challenge with the same stake.
- The ring: when your turn begins the browser tab's title changes to "Your turn!" and a phone gives a short buzz, so a 30 second turn is harder to miss while you read chat or look at another tab.
- Guide: Your first hour mentions the First steps card; the PvP section covers rematches and the turn alert; Settings, chat and the screen covers the new-version bar.

## v0.15.1 — Polish: clearer messages, tidier maps, first steps and the full combat rules (2026-12-11)

- You can change gear whenever you are not in the middle of a fight: while travelling, gathering or between Auto-Battle fights. Before, the game answered "Finish your hunt first" for all of these; it was the error players ran into most.
- "You are busy" is gone. When something cannot be done the game now says what you are doing and what to do about it, for example "You are on Auto-Battle. Stop it first" or "You are on the road".
- Fight another is only offered when the monster can really be fought again from where you stand. After an ambush or a fight you joined elsewhere, the button no longer leads to "That monster is not here".
- Region maps: place names no longer print on top of each other. Mines, woods and glades drop the land's name from their label, and labels move aside when two would overlap.
- New heroes get a small First steps card on the map: take a quest, win a fight, spend your points, join a class. Each step ticks itself off, and the card can be hidden.
- Fight log wording: "Your blow stuns the Thornrat" and "You close in on the Thornrat" instead of a capital The in the middle of a sentence.
- Guide, Combat: a new section, How a turn is worked out, step by step. It gives the exact order of a turn, everything that happens to one of your hits and to one of the monster's blows, every affliction with its numbers, and the rules for XP, gold, defeat, fleeing, gear wear and ambushes.
- Guide, Combat: PvP has its own full section (turns and the clock, what differs from fighting monsters, stakes, rating and the ladder).

## v0.15.0 — Live PvP: fight other heroes turn by turn (2026-12-11)

- Fights between heroes are now played live. When a challenge is accepted the ring opens for everyone in it and each hero takes their own turns: attack, skills from your loadout, defend, belt items, advance and fall back. Before, the whole fight was decided in an instant.
- Heroes act fastest first. You have 30 seconds for a turn; if the time runs out your hero fights on instinct, and three missed turns in a row yield the fight. A fight lasts at most 30 rounds, then the side with more of its health left wins.
- Everyone enters the ring at full HP and mana and leaves with exactly what they had before. Losing no longer drops you to 1 HP. Only the stake is at risk.
- Duels have distance, like fights with monsters: you start 3 steps apart, and weapon reach, long shot and point blank all count. Fights with more than two heroes have no distance; tap an enemy's card to pick your target.
- Damage is scaled down in the ring so a fight takes several rounds (45% from level 7), and heals and shields work at half strength. Stuns cost one turn and cannot be chained. Class pets and summons fight; hired tavern companions stay out. Belt items are really used up; arrows and durability are not.
- A challenge now pops up at the top of the screen wherever you are in the game, with Accept and Refuse.
- Duel rating and ladder: every hero starts at 1,000 and 1v1 duels move it. Beating a stronger hero is worth more, and repeated fights against the same hero within a day are worth less. The top 20 are on the Duel ladder (Here now tab).
- Fights going on where you stand can be watched live from Here now, and finished ones reopened.
- The numbers (turn time, damage scale, rating) are starting values and will be tuned from real fights.

## v0.14.9 — Back in the game at once after a night of Auto-Battle (2026-12-11)

- Logging in after a long night of Auto-Battle no longer leaves you staring at the loading screen. You are in the game after a few seconds, and the fights from while you were away are replayed in the background.
- While that runs, a line under your name shows how far it has got and how many hours of fights are left. Your level, gold and loot grow as it catches up. You can open your bag, the guide or the chat meanwhile; whatever you do goes first.
- The replay itself is about four times faster: a full 12 hours of quick fights now takes around a minute instead of several, and a typical night a few seconds.
- Nothing about the fights changed: every fight still counts, with the same 12 hour limit.
- Guide: What keeps going while you are away mentions the replay.

## v0.14.8 — The guide is now a full reference (2026-12-11)

- Search the whole guide: type a word (toll, tenacity, saddlebags, auto-gather) and only the sections that mention it are shown, from every category. Each category also lists its sections under On this page.
- New in Basics: How to use this guide, Your first hour (a step by step start), Levels, experience and rewards (the XP and gold formulas and what unlocks at each level), What keeps going while you are away, Settings, chat and the screen, Common questions, and Words the game uses.
- Gathering & crafting is rewritten: The Resource Bag (how its size is worked out, what fills it, what happens when it is full), Gathering (chance, time and haul formulas with examples, tools, skill XP) and Auto-Gathering.
- New category, Tables & numbers: the level table (XP, points, slots, base HP, soft cap for all 40 levels), every material by tier, gathering chance, time and units per hour, backpacks and mounts, weapon kinds, rarity and quality, every consumable, monster traits and special attacks, runes, proficiencies and guild buildings. The tables are read from the game's own data, so they stay right.
- The guide window is wider, and the Item database from v0.14.7 sits in it as its own category.
- Russian interface: the Russian guide stopped at v0.8.6, so the guide now opens in English with everything current, and a link at the top opens the old Russian text.

## v0.14.7 — Item database (2026-12-11)

- New: the item database, in the Guide (the 🔎 Item database tab, or the link on your Resource Bag). It lists every item, material and consumable in the game, more than 700 entries, with a search.
- Where to get it: every entry lists all its sources. Gathering places by name and land, the monsters and bosses that drop it with the chance, the workshop recipe with its materials, gold and skill, the shop and price, quest rewards, dismantling, guild buildings and the Junk Dealer's cart.
- What it is for: every recipe a material goes into (by workshop), enchanting and rune costs, city works, what a tool does, what a piece of gear breaks down into, and what it sells for.
- Everything is linked: tap a material in a recipe to open its own entry, and tap a recipe's result from the material. Back takes you the way you came.
- Filters: by kind (materials, weapons, armor, jewelry, bags and mounts, tools, arrows, consumables), by tier, and by source (crafted, sold, boss drop, monster drop, quest reward, gathered).
- The database is built from the same tables the game rolls on, so it stays right when content changes.

## v0.14.6 — Resource Bag size from your backpack and your hero (2026-12-11)

- The Resource Bag is no longer a flat 10,000. Its size is 3,000 + 30 per point of Strength + 10 per point of Vitality + your worn backpack + your mount.
- Every backpack now has a second number next to its bag slots: resource capacity, 200 per bag slot (from +800 on a Rope Satchel to +6,000 on a Thornhide Trekker's Pack). Quality and Smith upgrades raise it together with the bag slots.
- Mounts carry resources too: 100 per bag slot (+900 for a Hill Pony, +3,300 for a Thornbred Charger), and every Saddlebags training level adds 200 more.
- The Resource Bag panel on the Hero tab shows where your room comes from. Item cards, the comparison window and the Stables show resource capacity.
- Nothing is taken away: if you hold more than your new size you keep it all, you just cannot add more until there is room.

## v0.14.5 — Auto-Gathering (2026-12-11)

- Auto-Gather: a new button at every mine, timberwood and herb glade. Your hero keeps gathering until you press Stop or the Resource Bag is full, and carries on while you are away (the last 12 hours count, like Auto-Battle). Gather, ×10 and ×50 work as before.
- Your gathering skill now makes you faster: every level of Mining, Woodcutting or Herbalism adds 2% gathering speed at its kind of place. Since a hero can now gather all night, a place teaches in full only up to a point (skill 15 at tier 1, then 20, 30, 40, 50, 60; tier 7 has no limit); past it every try gives 1 XP, so higher skill means moving to richer ground.
- Tools matter twice: every tier of the worn pickaxe, woodaxe or sickle adds 10% gathering speed and a 12% chance of one more unit on every find. A pickaxe also adds 1% gem chance per tier in a mine (15% without).
- The gathering panel shows the numbers for the place you stand in: chance, seconds per try with the skill and tool bonuses, the average haul and how much you can expect per hour.
- While you gather you see a progress bar and the running haul. A run ends with one line in the journal (what you gathered, in how many tries) instead of one line per try, and the panel keeps the last run.
- A long night of gathering is now worked out in one go when you come back, so there is no slow catching up.

## v0.14.4 — Skill slots: your loadout at a glance (2026-12-10)

- The top of the Skills tab is now your loadout: one tile per skill slot with the skill's icon, name, mana cost and cooldown. It stays in view while you scroll the skill lists.
- Tap an equipped skill to read what it does and take it off. Tap an empty slot to pick one of the skills you have learned but not equipped.
- Slots you have not opened yet show the level that opens them (2 slots at the start, one more every 5 levels, 10 at level 40).
- The long explanation at the top is now behind "How skills work".
- Guide: the specialization table lists all fifty, and the skill tree, masteries and skills sections describe the new screens.

## v0.14.3 — The skill tree is one workspace (2026-12-10)

- The Skill tree is now a single screen: the tree on the left and one panel on the right (under the tree on a phone). It takes the whole window, like the map.
- Tap a node and the panel shows what it does at every rank, what it needs, and the button to learn it or rank it up. On a phone a bar under the tree shows the node and the button, so you never scroll away from the tree to spend a point.
- Your effects: the panel adds up everything you have from the tree, masteries and curses, grouped into offense, defense and rewards, and says where each comes from. Tap an effect to light up the nodes that give it.
- The bonuses of your subclass are listed in the same panel.
- Masteries moved into the same panel: put them on and take them off without leaving the tree. The separate Masteries tab is gone.
- The specialization names of your own subclass are bright in the tree; the other subclass's are dimmed. The chat starts folded on this screen so it does not cover the tree.

## v0.14.2 — Five specializations for every subclass (2026-12-10)

- Every subclass now has five specializations to choose from at level 20 instead of two or three: 25 new ones, 50 in all. Each has 8 skills of its own, a branch in the skill tree with a capstone and an apex, and 2 masteries.
- Warden: Sentinel (spears and halberds, strike first), Runewarden (rune wards against spells), Oathkeeper (protects the party), Blademaster (swords, ripostes, planned crits), Giantslayer (armor breaking, the most damage to bosses).
- Arcanist: Starcaller (arcane force, mana from the sky), Prismatist (all four elements), Bonecaller (raises the dead to fight for you), Chronomancer (stuns, rewinds wounds, control over damage), Mirrorweaver (mirror images and phantoms).
- Ranger: Trapper (snares, spikes, pits), Ironshot (few slow armor-piercing shots), Spellfletcher (elemental arrows), Headhunter (marks, boss damage, more gold and loot), Wildheart (rages, healing bites, thick hide).
- Priest: Hymnist (songs that make the whole party stronger), Lifebinder (drains the foe to heal the party), Spiritcaller (ancestor spirits fight beside you), Exorcist (stuns, weakening seals, a rite against bosses), Penitent (thorns and suffering returned).
- Monk: Stone Hermit (shields, stuns, heavy palms), Cloud Dancer (dodge and wind shields), Tide Disciple (weakening palms, healing waves), Tiger Claw (bleeds, pins, kills on weakened prey), Thunder Leg (the longest kick chains, ending in a stun).
- The skill tree grew from 81 to 131 nodes per class: ten specialization branches and five general ones. Nodes you already own stay yours, and neighbouring branches are linked near the centre.
- New passive effects in the tree: block, tenacity, accuracy, armor pierce, spell pierce, HP every turn and mana every turn.
- "Damage to bosses" now counts against every boss, not only the world boss (up to +60%).
- Each class has 24 masteries now (4 for the class, 2 for each specialization).
- Your current specialization, skills, tree and masteries are untouched. To try a new specialization, switch at your class trainer.

## v0.14.1 — Prices that fit what you earn (2026-12-10)

- Prices are now tied to income. An ordinary fight at your level brings about 6 gold per level plus 5 (with loot sold), and every price is set as a number of fights.
- Shop gear is unchanged up to about level 12 and much cheaper above it: a level 20 weapon costs about 9,800 gold (was 20,900), a level 30 weapon about 21,600 (was 108,900). A full shop set of your tier now takes about half of what you earn while levelling through it; before, a level 30 set cost more than twice everything you earned.
- Medicine and mana potions cost about one fight's income at their level: a Phoenix Draught is 298 gold (was 5,569), a Greater Healing Draught 119 (was 1,210). With harder monsters you drink more of them, so they had to be affordable.
- Arrows are ammunition, not gear: a quiver costs three times its sale value. Thorn arrows are 900 gold for 400 (were 42,264), so an archer no longer pays more per fight than the fight earns.
- Junk Dealer goods follow the same gentler curve above level 10. Recipes for consumables and arrows never ask more gold than a third of the shop price of the batch.
- Gear attributes filled in: heavy armor now adds Vitality next to Strength, medium armor adds Dexterity next to Vitality, robe chests add Resolve, and shields and necklaces carry Resolve. No item lost anything.
- Not changed: what monsters pay, what loot sells for, skill prices, smith upgrades, enchanting fees, horses and mercenaries.

## v0.14.0 — More enchantments (2026-12-10)

- 21 new enchantment lines on top of the old 18: Dexterity, Spirit and Resolve; accuracy, armor penetration, spell penetration, critical damage, first strike and world boss damage; block, tenacity, health recovery and thorns; max mana, mana recovery and healing power; and four fortune lines: experience, gold, loot and companion power.
- What a piece can take now depends on what it is: weapons take offence, shields and armor take defence, rings, necklaces and artifacts take magic and fortune, belts take recovery. The targeted enchant list is shown in groups, with each line's best roll.
- Dropped gear can roll the new lines too, so a rare ring may come with gold find and a rare chestpiece with tenacity.
- Six new runes: Kenaz (Dexterity), Mannaz (Spirit), Tiwaz (Resolve), Gebo (Accuracy), Isa (Tenacity) and Wunjo (Healing power).
- Item cards now spell out every line in plain words, including resistances, which used to show as raw names.
- Bag filters, auto-dismantle rules and the admin item maker know the new lines.

## v0.13.9 — Weapon range and the bow (2026-12-10)

- Every weapon kind has its own reach now: fists, daggers and one-handed weapons 1; two-handed swords, mauls and warpicks 2; short spears and quarterstaves 2; halberds 3; wands and staves 5; bows 7. Spells reach 6.
- Fights start further apart: 4 steps (bosses 5). A bow opens every fight 2 steps further away, a wand or staff 1.
- Bows: Long shot gives +15% damage from 4 steps or more, Point blank takes 25% off with the monster 1 step away or closer. The fight screen shows which one applies.
- Fall back now covers your whole move and can be used once every 4 turns. With a bow, wand or staff you loose a parting shot at 50% as you go. A monster that has to step in again does not strike that turn, so a well-timed step back also dodges an announced blow.
- Charge: your first advance of a fight covers one extra step, and you never walk in closer than your own reach.
- Brace: with a polearm or quarterstaff, a monster that steps closer inside your reach takes a free strike (40%, halberds 60%).
- Thorned hide and Counter stance only answer blows landed from inside the monster's reach. Shields block 10% more often against blows from 2 steps or more.
- Monsters still far off run (one extra step), and bosses cover at least 2 steps a turn, so the opening volleys are an edge, not a free win.
- Parties have two rows. Bows, wands and staves stand in the back row: while a front-row hero or a companion stands, the monster picks them far less often, bows count as long shots, and thorns and counters cannot reach them.
- Balance from the fight simulator: critical chance is +0.25% per Dexterity, attack speed +0.006 per Agility, and the 17 skills that always crit deal about 30% less (Arrow of Ages, Heartseeker, Killshot and others). A level 40 archer no longer ends an ordinary fight in one turn.
- Guardians hit 25% harder with a shield in hand, so a tank can finish a boss alone.

## v0.13.8 — Class, subclass, specialization (2026-12-10)

- Heroes now grow in three steps: a class at level 5, a subclass at level 10 and a specialization at level 20. Choose each on the Skills tab when you reach its level.
- Ten subclasses, two per class, each a role with its own strengths and a price: Guardian and Warlord (Warden), Elementalist and Occultist (Arcanist), Marksman and Stalker (Ranger), Shepherd and Purifier (Priest), Striker and Sage (Monk). For example a Guardian gets +20% armor, +15% max HP, +10% block and +10% tenacity, while a Warlord gets +18% damage and +5% crit but 10% less armor.
- Every subclass has 4 skills of its own at levels 10, 13, 16 and 19: 40 new skills in all.
- The 25 specializations now sit under a subclass (Bulwark and Thornguard under Guardian, and so on). Their 8 skills moved to levels 20, 22, 24, 27, 30, 33, 36 and 40.
- A hero follows one specialization. The second specialization is removed; the gold, skill points and Ancient Tomes spent on its skills came back.
- One-time refund: every skill tree point is back in your hands, and specialization skills you are now too low for were refunded in full. Heroes of level 10 and up were placed in the subclass of their specialization; heroes below level 20 choose their specialization again at 20.
- Class trainers now take pupils from level 5 (heroes who already have a class keep it). The trainer can change your subclass for the same price as a specialization switch.
- Your subclass and specialization show under your name on the Hero tab, and the guide explains every package.

## v0.13.7 — Harder monsters at higher levels (2026-12-10)

- Ordinary monsters and ambushers above level 10 are tougher the higher you go: +4% health and +2% attack for every level past 10 (level 20: +40% and +20%, level 40: +120% and +60%). An even fight now takes 4 to 10 turns and costs real health.
- Bosses are re-tuned for their two bars and the new attribute rules: each bar is smaller than the old single bar, but together they are larger, and with traits and special attacks an even boss fight runs 20 to 40 turns and several doses of medicine.
- Retribution now answers hits above 10% of a bar with 15% thrown back; Thorned hide throws back 8% of physical hits. Both hurt less per hit than first planned so that fast builds are not punished for every blow.
- All numbers come from a fight simulator run for every class at levels 12, 20, 28 and 40, and will keep being adjusted.

## v0.13.6 — Seven attributes, and Intelligence cut down to size (2026-12-10)

- Three new attributes: Dexterity, Spirit and Resolve. Strength is attack with heavy melee weapons, Dexterity is attack with bows, daggers, fists and quarterstaves plus crits and accuracy, Agility is dodge, speed and double strikes only, Intellect is spell attack only, Spirit is mana and healing, Vitality is health, Resolve is magic resistance and tenacity.
- One damage rule for every class: attack = weapon + 1.5 x the weapon's attribute + level. Magic skills strike with spell attack (weapon + 1.5 x Intellect + level). Intellect's second multiplier (+2.5% per point on top) is gone, so a mage's big spell now hits about ten times lighter than before and in line with other classes.
- Skill tree bonuses to skill and spell damage add up to at most +100%. Lifesteal is capped at 15% and thorns at 30%.
- Soft cap: an attribute above 20 + 4 per level counts at half value past that point.
- New stats on the Hero tab: spell attack, accuracy, armor penetration, spell penetration, block (with a shield), tenacity, health and mana recovery each turn, healing power.
- Mana now comes from Spirit instead of Intellect. Magic resistance now comes from Resolve. Attack speed tops out at 2.5 attacks a turn.
- All heroes get their attribute points back, free, to spend on the new sheet. Open Hero, Stats (a +10 button appears while you have 10 or more points). Auto-Battle was stopped for everyone at the refund, so no hero fights with unspent points; a line in your adventure log says so.
- Gear follows: bows, daggers, knuckles and quarterstaves give and require Dexterity instead of Agility; other Agility gear is split between the two, and a third of the Intellect on gear became Spirit.
- Every hero has more health: 8 per level and 10 per Vitality (was 5 and 8).
- Guide: Attributes and Suggested builds rewritten.

## v0.13.5 — Monsters fight back: special attacks, boss traits and second health bars (2026-12-10)

- Monsters from level 8 use special attacks on a fixed beat and in a fixed order: flurries, bleeding, burning, poison, armor-tearing Sunder, draining bites, healing, barriers and a roar that cuts your damage. Higher-level monsters know more of them and use them more often.
- Every boss now has two health bars. When the first is emptied it rises again at full health with a larger bar, harder hits, a special attack every 2nd turn and new traits. Beating both bars pays 50% more XP and gold.
- Bosses have traits that answer strong builds. Unbreakable: no single hit takes more than 12% of a bar. Retribution: very large hits are partly thrown back. Adaptive hide: repeating one damage type builds resistance. Devour and Regrowth: the boss heals. Also Thorned hide, Tenacity, Evasive and Enrage.
- Dangerous boss attacks are announced with a banner as the turn begins: Crushing blow, Stunning blow, Sealing shriek, Mana burn and Counter stance. Defend that turn to halve or avoid them.
- The fight screen shows both bars, the boss's traits and its attack order (tap the line under its health bar), its barrier and rage, and what ails you with the turns left.
- A monster's info card on the map lists its traits, special attacks and what its second bar adds.
- Fixed: thrown flasks ignored the monster's weakness or resistance to their element.
- Guide: new section Monster traits and special attacks.

## v0.13.4 — Strike the Briar King with skills (2026-12-10)

- World boss: you can now strike the Briar King with any skill you have equipped instead of a plain strike. The skill uses its own damage, hits and effects, and costs its mana from your normal pool.
- Skills with no blow of their own (heals, shields, wards) add their effect to a plain strike. A stun stops the king's answer, Defend-style skills halve it and a shield soaks it up.
- On the king each skill recovers on its own clock: its cooldown × 30 seconds. The 30 second wait between strikes is unchanged.

## v0.13.3 — Dismantling no longer trains crafts (2026-12-10)

- Dismantling gear, by hand or by an auto-dismantle rule, no longer raises crafting proficiencies. It gives materials only; proficiencies rise from the craft itself. Levels already earned are kept.

## v0.13.2 — Auto-dismantle that always works (2026-12-10)

- Auto-dismantle now works even when your bag is full: a drop that one of your rules takes apart never needs a bag slot, online or away. Drops no rule takes are left behind as before.
- The Auto-Battle summary marks every drop clearly: In your bag (and why it was kept), Dismantled (and by which rule) or Left behind, with filters for each.
- The summary tells you when nothing was dismantled because auto-dismantle is off or has no rules.
- The status at the top no longer sticks at 0s: if the server isn't ready yet, the game asks again within seconds.

## v0.13.1 — Always running, trading and better shopping (2026-12-10)

- Travel, planned routes, walks across town, gathering and Auto-Battle now keep going on every tab: the next leg of a route starts by itself, and the status at the top counts down live.
- Junk Dealer auctions are settled by the server every minute, even when nobody has the game open.
- Trade with heroes standing in the same place: tap them under Here now and press Trade. Both sides put in items and gold, and the swap happens only when both accept the same offer.
- Auction house filters: rarity, level, price, weapon or armor type, and only what you can wear, can afford or is Thornblessed. New sort: best rarity.
- Every listing shows its requirements ticked for your hero, and Compare with what I wear lines it up stat by stat against your worn item.
- More filters when picking items to sell or dismantle: quality, value, worse than worn, can't wear, duplicates. The Junk Dealer gets All shown below and material filters.
- Item icons in Auto-Battle results, the Auto card and the session summary.
- New line icons for every place in Hearthmoor; each workshop has its own.
- Admin panel: the Give item picker is an icon grid with search, slot chips, filters and sorting; a new Player activity view shows trades, help fights, Auto-Battle and Junk auctions.

## v0.13.0 — Walled Hearthmoor, a cleaner phone map and Auto-Battle summaries (2026-12-10)

- Hearthmoor looks like a real town on the region map: stone-paved streets, rows of houses, a city wall with towers, and gates where the paths leave town.
- Auto-Battle keeps a tally of every session: fights won and lost, XP, gold, every item dropped (by rarity, and which ones auto-dismantle took apart) and every material gained. When the session ends, even while you were away, a summary pops up; the Auto card shows the totals so far.
- Phone: travel and auto-combat show as one slim strip on the map instead of big cards, the route plan text is gone from the middle of the map, and the bottom sheet is taller and can be dragged to full height.
- The status chip at the top shows where you are going, the time left and a progress fill (for walks, long roads, gathering and auto-combat rests).

## v0.12.9 — Map guide (2026-12-10)

- The guide has a new page, The map (World & travel): the two map layers, areas and their panel, Info and drop chances, fights over the map and Call for help.
- Travel, Hearthmoor, Parties, Heroes here and Where to find what now describe the map instead of the old Adventure panels.

## v0.12.8 — Call for help (2026-12-10)

- In a manual fight, press 📣 Call for help: heroes standing in the same area see your fight under Here now and can join it, up to 4 heroes.
- Here now lists the fights in your area with the monster's HP and who is in them; a 🆘 count on the tab shows open calls.
- Join fight puts you straight into the fight. Each hero who joins adds 75% of the monster's base HP, and from 3 heroes it strikes twice a turn, as in a party fight.
- Everyone in a joined fight gets full XP and 75% of the gold. Calls are not possible on road ambushes or settlement raids.

## v0.12.7 — Hearthmoor's districts (2026-12-10)

- Hearthmoor is split on the region map into four districts: Central Square, Shops, Workshops and Trainers.
- Each district opens its own panel with a coloured banner and a grid of building tiles, each showing who works there and how long the walk is.
- Your hero token moves between districts as you walk from building to building; the open building's service (shop, trainer, workshop) shows under the tiles.
- The party box sits under the city buildings now, so the buildings come first.

## v0.12.6 — The unified map (2026-12-10)

- Adventure is now one big map. You start on the world map, and the whole screen is the map: drag to look around, wheel or pinch to zoom, no more fighting the page scroll.
- Every land is split into areas on the map: each hunting ground, a lair for each boss, the timberwood, mine and herb glade, and the city. Click a land to see it, then Open the region map (or double-click) to zoom in on its areas, the walks between them and the long roads out.
- Pick an area to open its panel beside the map (a sheet under it on phones): its monsters with Fight, Auto-Battle and Info, gathering, the city, who is here, what lies on the ground, and your journal. Walk to an area straight from its panel.
- Info shows a monster's stats, weaknesses, your record and every item it can drop, with the chance for each, worked out from the same loot tables the server uses.
- Fights open in a window over the map. Hide to map lets you look around while the fight waits; a button brings you back. Travel and Auto-Battle show as small cards on the map.
- On wide screens the map takes the whole width and the chat floats over its corner (fold it away with its button).

## v0.12.5 — Guide for update 7 (2026-12-10)

- The guide covers everything new in update 7: prices, dismantling and auto-dismantle, dropping items on the ground, skill details, the new bars, craftable backpacks, belts and jewelry, brass knuckles and spiked gauntlets, proficiency combat bonuses, skills-only hands, tool slots and the Toolmaker, and the Junk Dealer's auctions.

## v0.12.4 — Junk Dealer auctions (2026-12-10)

- Everything on Magpie Venn's cart is now auctioned. The first bid must meet the starting price and each new bid must beat the last by 5%. When nobody outbids for 5 minutes, the top bidder wins.
- Your bid's gold is held while you lead and comes back (with a note in your log) if someone outbids you. You get what you win even while you are away.
- More on the cart every hour: 3 oddities, 2 pawned finds (one of them a high-end piece), a crafted piece, a tool, a bundle of brews and a bundle of materials.
- Starting bids climb steeply with item level: cheap junk opens lower than the old price, level 30 pieces at about 1.6x, level 40 pieces at about 2.4x.
- Lots nobody bid on still go away at the top of the hour; a lot with bids stays up until it is won.

## v0.12.3 — Jewelry and belts to craft (2026-12-10)

- New Jewelry trade at the Arcane Workshop: rings (Might, Swiftness, Insight) and pendants (Ward, Fang, Focus) by Gemcutting, artifacts (Carved Idol, Ground Lens) by Enchanting. Seven tiers each, levels 1 to 30.
- Seven crafted belts at the General Workshop (Leatherworking), with more potion uses and carry weight as the tiers go up.
- 63 new crafted pieces in all. Like every crafted item they roll quality and rarity.

## v0.12.2 — Tool slots and the Toolmaker (2026-12-10)

- Your hero now has a Tools row with a slot for every tool: pickaxe, woodaxe, sickle, skinning knife, smithing hammer, carpenter's saw, tanner's knife, tailor's needle, mortar and pestle, gem chisel and enchanter's rod. Only worn tools work, and worn tools take no bag room.
- Your best usable tool of each kind was equipped for you.
- Gathering tools set your gathering chance as before. A skinning knife makes hides drop more often from beasts.
- A crafting tool makes its trade's Workshop fee cheaper (4% per tier) and gives a chance (3% per tier) of one extra resource or brew.
- New shop: Pell Cooper's Toolmaker in the market sells plain starter tools. Better tools are crafted at the General Workshop.

## v0.12.1 — Slimmer bars, labels inside (2026-12-10)

- The HP, Mana and XP labels now sit inside their bars, next to the numbers, instead of on a line above them.
- Out of a fight the bars at the top are slimmer, and on phones HP/Mana and XP share one row, so more of the screen is left for the game. In a fight they grow back to full size.
- Bag rows on phones are tidier: folded rows show only Lock and Equip (and Sell at the Junk Dealer); tap an item to see Off hand / Main hand, 🔨 Dismantle and ⤓ Drop.

## v0.12.0 — Shields and grimoires: skills only (2026-12-10)

- Two shields, two grimoires, or a grimoire in one hand and a shield in the other now all mean no basic attack: the Attack button becomes Channel (gather 12% of your mana, ends your turn) and you fight with skills.
- Everything you hold still counts: both shields' armor and Spikes, the grimoire's spell damage (two grimoires still combine ×1.3).
- A grimoire and a shield is a new combination for casters who want to stand their ground. One shield or one grimoire next to a weapon works as before.
- Every one-handed weapon now has Main hand and Off hand buttons in the bag, so you can put things exactly where you want them.

## v0.11.9 — Proficiencies make you stronger (2026-12-10)

- Weapon proficiencies now add +0.5% attack per level (up to +50% at 100) while you fight with that kind of weapon. With two weapons you get the average of the two; bare hands and fist weapons use Unarmed combat.
- Wands, Magic staves and Grimoires also add +0.5% spell damage per level while you hold them.
- Armor proficiencies add +0.4% armor per level (up to +40%), counted by how much of your armor each worn piece gives. Shields count with Heavy armor.
- The bonuses are already in your Attack and Armor on the Stats page, which now lists them, and each proficiency shows what its level gives.

## v0.11.8 — Brass knuckles, spiked gauntlets and Unarmed combat (2026-12-10)

- Two new one-handed weapon types, both unarmed: Brass knuckles (+3% crit, +3% double strike, 5% faster) and Spiked gauntlets (5% stun, ignore 10% of physical resistance, a little armor).
- A Monk wearing only these (one, two, or none) still fights bare-handed: the Monk's fist damage and every unarmed bonus from the skill tree still count, and the weapon's attack comes on top. Any other weapon or shield in either hand ends that.
- Seven tiers of each (Bronze to Thornsteel) at the Weaponsmith and the Melee Workshop (Smithing).
- New weapon proficiency: Unarmed combat (fists, knuckles and gauntlets). It gates their tiers like the other weapon proficiencies and grows when you win fighting bare-handed or with them. Monks start with what their level would have taught them.

## v0.11.7 — Craftable backpacks (2026-12-10)

- New at the General Workshop (Tilda Brandt): a Gear trade with seven backpacks to craft, one per tier, from the Hide Satchel (level 1, +6 bag slots) to the Thornhide Trekker's Pack (level 30, +30 slots).
- Made by Leatherworking from leather and planks (the frame), with ingots for the buckles from tier 3. Like all crafted gear they roll quality and rarity, so a good roll carries even more.

## v0.11.6 — Back to the top after a fight (2026-12-10)

- When a fight ends, the page now scrolls back to the top, where the result is, instead of staying at the bottom where the fight buttons were.

## v0.11.5 — Clearer skill numbers (2026-12-10)

- Every skill now spells out its numbers on the Skills tab, in the fight menu and in the specialization lists: damage (per hit, number of hits, damage type, and roughly how much that is for you right now), stun, cooldown and mana.
- Stun is always shown: "Stun: yes, 1 turn: the foe misses its next attack" or "Stun: no".
- Also shown where a skill has them: damage over time per turn and for how many turns, finishers, guaranteed crits, weakening, heals, drain, shields, mana, buffs, summons and party effects.
- The damage estimate is before the monster's armor and resistances, and hits vary by ±15%.

## v0.11.4 — Drop items on the ground (2026-12-10)

- Drop any unlocked bag item on the ground where you stand with ⤓ (not during a fight).
- It lies there for 30 minutes. Everyone in the same place sees it under "On the ground" (with who dropped it and a countdown) and can pick it up: first come, first served, if they have bag room. After 30 minutes it crumbles away for good.
- A dropped item keeps everything it had: quality, rarity, bonuses, enchantments, upgrades and durability. Socketed runes stay with you, loose. Worn and locked items can't be dropped.

## v0.11.3 — Auto-dismantle (2026-12-10)

- New on the Hero tab under your bag: 🔨 Auto-dismantle. Turn it on and loot that matches your rules is taken apart the moment it drops, straight into your Resource Bag.
- Up to 12 rules, each with its own name and on/off switch. A rule can pick rarities, qualities, slots, armor types, weapon types, an item level range, "at least N levels below mine", "at most N bonus lines", "only items I can't wear" and "name contains". Anything you leave empty means any.
- Presets to start from: All Junk, plain Junk + Common, low level, gear I can't use, crude quality.
- Always-keep protections win over every rule: enchanted items, a rarity and up (Epic by default), items better than what you wear in that slot, items with N or more bonus lines, items with chosen bonuses (Strength, Crit, Lifesteal…), shields with Spikes. Locked items are never touched.
- Check my bag shows which bag items your rules would catch and what they give; Dismantle them now runs the rules over your bag.

## v0.11.2 — Dismantle anywhere (2026-12-10)

- Take any item apart straight from your bag, wherever you are (not mid-fight): tap 🔨 on an item, or use Quick dismantle to tick several at once. No need to walk to a city.
- The materials go into your Resource Bag: metal weapons, shields, tools and heavy armor give ingots; bows, staves and wands give planks; light armor, belts and backpacks give leather; medium armor ingots and leather; robes and grimoires herbs and leather; rings and necklaces gems; artifacts essence. The tier follows the item's level.
- Bigger pieces, rarer items, superior or masterwork quality and upgrade levels all give more. Rare and better items also give magical essence, epic and better a cut gem, and every enchantment one more essence.
- Each item shows what it dismantles into before you do it. Locked and worn items are never touched; horses, skill tomes and arrows can't be dismantled. Dismantling trains the matching crafting proficiency a little.
- Settings: "Ask before dismantling a single item" (on by default).

## v0.11.1 — Prices up, steeply by level (2026-12-10)

- Everything costs more again, and much more the higher the item's level: level-40 gear should be a level-40 hero's goal, not a level-20 shopping trip.
- Shop gear now costs its old price × (1.5 + (level ÷ 10)²): ×1.5 at level 1, ×2.5 at level 10, ×5.5 at level 20, ×10.5 at level 30, ×17.5 at level 40. Junk Dealer goods follow the same curve (a level-40 epic find is around 2 million gold).
- Consumables × (1.5 + level ÷ 20). Workshop fees, tavern companions, horses, Smith upgrades, enchanting gold, curse lifting, and horse and companion training all cost twice as much. Repairs cost 50% more.
- What the Junk Dealer pays you and the gold monsters drop are unchanged. All numbers are first guesses and will be tuned.

## v0.11.0 — Login fix after long auto-combat (2026-12-10)

- Fixed: heroes who left auto-combat running for many hours (overnight) could not log in. Catching up on all those fights took longer than the server allows, so it was cancelled and started over on every login.
- Auto-combat that finished while you were away is now replayed in short chunks. You may see "Catching up on auto-combat while you were away…" for a few seconds; every fight still counts, with the same 12-hour limit as before.

## v0.10.9 — Guide for update 6 (2026-12-10)

- The guide covers everything new: skill level bonuses, two shields and Spikes, the quiver, sorting and filters, prices and Junk Dealer curses, the new rarity ladder (Junk to Mythical), the Shops district, Guild System Messages, skill tree navigation, the turn timer, fight menus, the four workshops and the Enhancement Center.

## v0.10.8 — Advanced item filters (2026-12-10)

- Every item list (bag, Junk Dealer, Enhancement Center, enchanting, auction house selling) has a Filters button: rarity, slot, level range, stats, and more (can wear now, worn, has bonuses, enchanted, upgraded, locked, cursed, broken).
- Pick several choices in one row to see any of them; rows narrow each other down. Filters are remembered per list until you clear them.

## v0.10.7 — Four workshops and the Enhancement Center (2026-12-10)

- The Workshop is now four: the Melee Workshop (Brann Ironhand: melee weapons, heavy and medium armor, shields), the Ranged Workshop (Ysolde Quill: bows, arrows, light armor), the Arcane Workshop (Orrin Vael: staves, wands, grimoires, robes, essence) and the General Workshop (Tilda Brandt: materials, tools, alchemy).
- The Smithy is now the Enhancement Center: upgrades, repairs, curse lifting, enchanting and runes all in one place.
- Workshop recipes are grouped by weapon type, armor category and slot, with a Type filter. Guild cities get the same four workshops.

## v0.10.6 — Fight menus (2026-12-10)

- The skills list in a fight stays open between turns (and between fights) until you close it.
- Skills and Items are now clearly dropdowns: dashed outline and a ▾ caret. Opening them never uses your turn; picking a skill or item does.

## v0.10.5 — Turn timer by fight size (2026-12-10)

- Party fight turns now last 15 seconds with up to 6 fighters (heroes, companions, summons and the monster), growing to 2 minutes with 20 or more.

## v0.10.4 — Skill tree navigation (2026-12-10)

- The skill tree can be dragged to move around, zoomed with the mouse wheel, pinch or the +/− buttons, and opened full screen.
- New buttons jump to the centre, your specialization's branch or the selected node; Fit shows the whole tree.
- Keyboard: + and − zoom, arrows move, 0 fits, Esc closes full screen.

## v0.10.3 — Guild System Messages (2026-12-10)

- New chat channel: Guild System Messages (🏰 Guild sys). Joins, leaves, rank changes, sieges, settlements, raids and other guild news go there, read-only.
- The Guild channel is now only what members say.
- Each keeps its own history of the last 300 lines, so a busy war no longer pushes your guild's talk out.

## v0.10.2 — Stables in the Shops (2026-12-10)

- The city's Market district is now called Shops, and the Stables moved into it, next to the other shops. The Crafts district keeps repairs, upgrades, the Workshop and the herb garden.
- The same goes for guild cities.

## v0.10.1 — Rarities shift down: Junk (2026-12-10)

- The lowest rarity is now called Junk. Every item that was Common is now Junk, and the rest moved down a tier: Uncommon became Common, Rare became Uncommon, Epic became Rare, Legendary became Epic and Mythical became Legendary. Your items keep their stats and value; only the tier name changed.
- The early game is harder: Junk drops (most early loot and all market gear) roll no bonus attributes and only 6% rise to Common, and old Uncommon drops (now Common) carry a bonus 30% of the time instead of always.
- Rising a tier is a little rarer (5% below Rare, 1.5% to Epic and Legendary, 8% to Mythical).
- Belts now get their extra use per fight from Epic up, so no belt lost one. Pawned finds at the Junk Dealer are Uncommon and up.

## v0.10.0 — Dearer goods and hidden curses (2026-12-10)

- Prices are up across the board. Market gear costs its value x (4 + level / 4) instead of x3: about 40% more at level 1, 3 times as much at level 20, nearly 4 times at level 30. Quivers too.
- Medicine and other consumables cost 2-4 times as much (more for stronger ones). Workshop fees and tavern companions cost double.
- The Junk Dealer now prices his goods by value, rarity and level: a level-40 epic find costs around 110,000 gold instead of 9,000. What he pays you is unchanged.
- Hidden curses: the Junk Dealer's oddities (35%) and pawned finds (25%) may be cursed. Nothing shows it when you buy. The curse works as soon as you wear the item (lower attributes, attack, armor or HP, clumsiness, fumbled crits, less XP, gold or loot, slower hunts, weaker skills) and reveals itself after your first fight in it.
- The Smith can lift a known curse for 5 times the item's value (at least 200 gold).

## v0.9.9 — Sorting by category (2026-12-10)

- New 'By category' sort, shared by every big item list: weapons grouped by weapon type, shields (plain and spiked), armor by category (robes, light, medium, heavy), accessories, belts, bags and mounts, tools by kind, and tomes, each under its own heading.
- The same toolbar everywhere: category chips with counts, a type picker inside a category, search and sort. Each list remembers its own choice.
- It's in your bag, the Junk Dealer's sell list, the Smith, the enchanting table and the auction house (sell list, and the buy page can group what it shows).
- The Resource Bag keeps its groups by material type and gains sorting (tier, amount, total value, name), a tier filter and search.

## v0.9.8 — The quiver (2026-12-10)

- Arrows have their own storage: a quiver on the Hero tab, next to your gear. Arrows take no bag space and no hand.
- A bow now fills both hands. Its arrows come from the quiver, one per hit, used up when the fight ends; the fight screen shows how many you have left.
- Buy quivers at the Fletcher (now also 5 at a time without bag space) or craft them at the Workshop: each adds its 300-400 arrows to the quiver.
- Pick which arrows to shoot, or let the game nock the strongest kind you can use.
- Quivers you already had, worn or in your bag, were emptied into the quiver with every arrow left.

## v0.9.7 — Two shields and Spikes (2026-12-10)

- You can carry a shield in each hand: shields in your bag now have Off hand and Main hand buttons (or use the Main hand slot on the paper doll). Both shields' armor counts.
- New shield attribute: Spikes. Spikes reflect a share of the damage you take back at the attacker, added to thorns from the skill tree, and follow the same rules (the Crown of Thorns counts the full blow).
- Spiked shields in 7 tiers (6% to 12% spikes) at the Armorer and the Workshop.
- Any rolled shield has a 20% chance of a Spikes bonus (2-6%, more on rarer shields), and enchanting can put Spikes on shields.
- The Stats view shows your total reflect, split into thorns and spikes.

## v0.9.6 — Skill level bonuses (2026-12-10)

- Proficiencies show what every level gives: tap one on the Hero tab to see your bonuses now, what the next level adds, and every milestone (new gear tiers, extra hauls, enchantment lines, rune ranks).
- Gathering, skinning, alchemy, enchanting and runecrafting bonuses are listed with their exact numbers.
- Skill tree nodes with several ranks show the bonus at every rank and your total after the next one.

## v0.9.5 — Guide for update 5 (2026-12-09)

- The guide now covers chat channels, the stats split, the Junk Dealer, the new auction house, classless skills, and the Priest and Monk with their specializations and party skills.


## v0.9.4 — Priest and Monk (2026-12-09)

- Two new classes with trainers in the Hearthmoor class hall: the Priest (Intellect, holy and shadow spells, heals and blessings) and the Monk (Agility, martial arts, the most dodge).
- Priest specializations: Lightbringer (party healer), Inquisitor, Shadowpriest, Oracle, Zealot.
- Monk specializations: Lotus Sage (party support), Iron Fist (unarmed, fists hit like a weapon of your level), Staffmaster (quarterstaff), Shadow Palm, Ember Ascetic.
- Each class has 7 class skills, 8 skills per specialization, an 81-node skill tree and 14 masteries.
- Some skills now heal, shield, restore mana or buff your whole party, marked 'whole party'.
- Guild cities can hire Priest and Monk trainers too.


## v0.9.3 — The Wanderer's Path (2026-12-09)

- Classless heroes no longer see a green dot on Skills: there is nothing to pick until you have a class.
- 15 new classless skills from level 2 to 39 (Dirty Kick, Road-Worn Resolve and more), usable only while you have no class.
- A secret awaits heroes who reach level 25 without ever joining a class.
- Masteries and the skill tree now work for that secret too; any class trainer can reset it.


## v0.9.2 — The Junk Dealer (2026-12-09)

- Selling now happens in cities only, to the Junk Dealer: Magpie Venn in Hearthmoor's market, and a cousin of his at every guild city's market. He buys items and materials at the same prices as before. Your bag's Sell and Quick sell buttons work while you stand at his stall.
- His cart holds a small, odd stock that changes at the top of every hour: 3 oddities, 1 pawned find (a rare or better drop), 1 bundle of potions or medicine (often brews no shop sells) and 1 bundle of materials.
- Everyone shops from the same cart. When something sells out it's gone for everyone until the next load, so check back often.
- 24 oddities sold only by him, from Grandmother's Iron Spoon and the Left Boot of a Giant to Seven-League Stilts and the Snow Globe of Old Thornvale. Some have a drawback (minus Agility or attack speed). They are rolled when you buy them, like a drop.
- The curio shops no longer buy materials.


## v0.9.1 — Chat channels and a chat you can hide (2026-12-09)

- The chat has six channels: Global, Guild, Party, System, Admin and Admin System. Each has its own colour and icon, and channels with new lines show how many you haven't read.
- Global is for players only now; level-ups, rare finds and other news from the world move to the System channel.
- Party chat: talk only to your party; it also says when someone joins or leaves.
- Admins get two more channels: Admin, to talk to each other, and Admin System, a live log of every admin action.
- On a computer, the ⟩ button hides the chat and the game spreads over the whole width. The 💬 Chat button in the corner brings it back and shows how many new lines are waiting. Settings has the same switch.


## v0.9.0 — Stats: base and equipment shown apart (2026-12-09)

- Hero → Stats now shows each attribute as your own points plus what your gear adds, for example "Strength: 20 (+5 from equipment)", with the total next to it.
- Attack and armor get the same split: the base part and the part your worn gear adds (before skill tree percentages). Broken gear adds nothing, so it does not count.


## v0.8.9 — A better-looking auction house (2026-12-09)

- The auction house is redrawn as a market board with three tabs: Buy, Sell and My listings.
- Items show as cards tinted by rarity, with a bigger icon, their stats as small tags, the level they need (red if you are too low), time left, and how much attack or armor they add over what you wear.
- Filter by slot with icon chips instead of a dropdown.
- Selling: pick an item from a grid of your bag, set a price with quick buttons (shop value, ×2, ×5) and see the fee, the house cut and what you will get before you list.
- My listings: each listing has a status tag (On sale, Sold, Expired, Taken back) and a bar showing the time left; the tab shows how many expired items are waiting to be collected.


## v0.8.8 — Bigger skill trees, masteries and 15 specializations (2026-12-09)

- Skill trees are rebuilt and much larger: 81 nodes and 191 ranks per class (was 34 and 82), with 5 specialization branches and 5 general branches woven together. Each specialization branch ends in a capstone (level 20) and a new apex (level 35). New node effects: all skill damage, magic skill damage and every resistance. Zoom the tree with − and +.
- Passive points: 1 per level plus 1 bonus every 5 levels (48 at level 40). The tree changed shape, so every hero's passive points were refunded once: spend them again on the Skills tab.
- Masteries: very strong perks with two or three big bonuses each (a few with a drawback). Wear up to 3 at once; slots open at levels 10, 25 and 40. 14 per class: 4 for the whole class and 2 for each specialization. Swap them freely outside fights on Skills → Masteries.
- 5 specializations per class: new Stormhammer and Bloodsworn (Warden), Frostbinder and Stormcaller (Arcanist), Venomfang and Windrunner (Ranger).
- Every specialization now has 8 skills (levels 5, 8, 12, 18, 24, 28, 32 and 38) instead of 3: 93 new skills in all.
- Second specialization at level 25: its skills, capstone, apex and masteries open too. Your class trainer can switch either specialization for 10 gold per level, and you keep every skill you learned: skills of a specialization you leave wait until you switch back.
- Skill points: 1 every 2 levels plus 1 bonus every 10 levels (24 at level 40). Skill slots go up to 10; keys 1-9 and 0 pick skills in fights.
- Guide: new Masteries section, and the skill tree and specializations section is rewritten.

## v0.8.7 — HP bar and mannequin fixes (2026-12-09)

- The HP bar at the top now always shows the same HP as your fight: during a fight it follows your fight HP (it used to keep regenerating as if you were resting), and after the fight both bars show your live HP.
- Mannequin: worn items now show their own icon on a rarity-coloured tile in each slot, and tapping a slot shows the icon next to what you wear there and next to every bag item that fits it.

## v0.8.6 — Review and polish (2026-12-09)

- Russian: city places and their descriptions, skills and specializations, every consumable, guild buildings and all townsfolk dialogue are now translated.
- Russian: times use Russian units (30 мин 52 с), dates and chat times use the 24-hour clock, and words like "steps" agree with their numbers.
- Escape now closes Settings, the Guide and the pouch even when nothing inside them is selected.
- Small fixes: lost spaces in the top bar buttons, physical skills no longer list their damage type twice, and the world map says how long a long road takes.
- Guide: the mannequin and the consumables pouch are covered under Gear and in Basics, with the P key in the keyboard list.

## v0.8.5 — A better mannequin (2026-12-09)

- The hero mannequin on the Hero tab is redrawn: a shaded figure with proper shoulders, arms, hands, knees and feet, standing on a lit stage.
- Worn gear now shows on the mannequin in its rarity colour: helmet, pauldrons, chest piece, gloves, belt, trousers, boots and necklace, plus your weapon, shield, bow or grimoire in hand.
- Tap a slot and its part of the body lights up. Filled slots glow softly in their rarity colour.

## v0.8.4 — Consumables pouch (2026-12-09)

- Consumables pouch: open it on its own with 🧪 Pouch in the top bar, the Consumables button by your bag, or the P key, from anywhere. It lists everything you carry by group (medical, healing potions, mana, other) with how full each stack is.
- Put medicine and mana potions on your belt or take them off right from the pouch, wherever you are. The belt's two quick slots are shown at the top.

## v0.8.3 — Russian language (2026-12-09)

- Russian language: switch between English and Русский in Settings (⚙). The whole interface, the admin panel and the guide are translated.
- The guide has a full Russian edition with the same chapters.
- Monster, item and place names, battle logs and some server messages stay in English for now.
- The Hero tab's view buttons wrap onto a second line on narrow screens.

## v0.8.2 — Guide update (2026-12-09)

- Guide: new Where to find what table in Basics, a Hired companions section in Combat, the tavern in Hearthmoor and City works, and the new road and horse times in World & travel.

## v0.8.1 — Companions for hire (2026-12-09)

- Taverns: hire companions at The Thorn & Tankard in Hearthmoor. Guilds can build a tavern in their own city from City works (4,000 gold and 40 birch planks).
- 10 companions for hire from level 1 to 35: fighters, archers, mages with their own damage types, healers who mend you every turn, and guardians who draw the monster's blows.
- Companions fight beside you as their own units, like the Ranger's wolf: their own HP bar, a strike every turn after yours, and the monster sometimes attacks them instead of you. One that falls is back for the next fight. They join manual, auto, offline and party fights (not PvP yet).
- Keep up to 3 companions; 1 fights beside you (2 from level 25). A companion joins at your level and falls behind as you grow: train them at any tavern. Manage them on the Hero tab under Companions.

## v0.8.0 — Long roads, fast horses (2026-12-09)

- Long roads between lands now take 30 to 60 minutes on foot, so walking across the world is a real journey.
- On long roads a horse now counts five times its speed bonus: a road takes about 6-13 minutes on a Hill Pony, 3.5-7 on a Vale Cob, 2-4.5 on a Fen Courser and 1.5-3 on a Thornbred. Gait training counts five times there too. City walks and paths inside a land are unchanged.
- Journeys already under way keep their old times.

## v0.7.9 — A bigger admin panel (2026-12-09)

- Admin panel: new Heroes / World / History sections.
- Heroes: filter by online now, admins or guests; see each hero's guild, place and when they were last seen.
- Heroes: give or take resources and essences, medicine and potions (not limited by the belt), runes of any rank, set any proficiency level, set horse training, fill mana, and teleport a hero anywhere.
- World: game overview (heroes online, gold in the economy, guilds, settlements, sieges), announcements in world chat, guild treasuries and storehouses, settlement level and soldiers, delete settlements, add or remove city buildings and trainers for free.
- Lands: hand any land to a guild or back to its lore ruler, set population, food and stability, and call off sieges.

## v0.7.8 — Cities that grow (2026-12-09)

- Guild cities can grow into full towns: officers open 🏗 City works at the gate to build a bounty board, stables and a guild hall, paid from the treasury and the storehouse.
- Faction leaders: hire the Warden, Arcanist and Ranger trainers for a guild city (12,000 gold each), or invite them for free when the land has 120 people and stability 60.
- Selling materials now works at the curio shop of any city, not only Hearthmoor's.

## v0.7.7 — Polish and fixes (2026-12-09)

- Fix: farms now feed a land at full rate whatever its stability, so a land that once went hungry can recover. With an empty granary, people only move in while the farms can feed them.
- Workshop tabs scroll sideways on phones instead of taking three rows.
- Guild tab: updated intro (storehouse, cities, invites from Heroes here).
- Apothecary notes that the strongest brews come only from alchemists.
- Checked every new screen on phone and desktop: no sideways scrolling, no console errors.

## v0.7.6 — Rune crafting (2026-12-09)

- Rune crafting at the Workshop (new ᚱ Runes tab): ten runes, each adding one stat.
- Inscribe rank I runes from essence and cut gems; bosses sometimes leave one.
- Combine 3 identical runes into 1 of the next rank (about 2.2× stronger, up to rank X), and refine any rune without limit like a Smith upgrade.
- Gear gets rune sockets by rarity: 1 on common and uncommon, 2 on rare and epic, 3 on legendary and mythical. Runes come back to you if the item is sold.
- New proficiency: Runecrafting. It unlocks higher ranks and makes refining cheaper.

## v0.7.5 — Alchemy (2026-12-09)

- Alchemy is a full profession: the Workshop's Medicine tab is now ⚗ Alchemy, with every potion and combat item in the game, including the Apothecary's oils, charms and flasks.
- 8 new brews only alchemists can make: Thornmend Wrap, Greater Healing Draught, Phoenix Draught, Primal Draught, Ironbark Tonic, Venom Phial, Shadowflask and Elixir of Might.
- Tied to Herbalism: each brew has a chance of an extra one (+0.5% per Herbalism level, +0.25% per Alchemy level, max 60%), and gathering herbs teaches some Alchemy.
- Transmute 3 herbs into 1 of the next tier. Magical brews use essence.

## v0.7.4 — Enchanting (2026-12-09)

- Enchanting at every Workshop (new ✧ Enchanting tab): put magic into weapons, armour, shields, jewellery, artifacts and belts.
- Random enchants are cheap: a little essence and gold for random stats. Targeted enchants (Enchanting 10+) cost more essence, a cut gem and more gold, but you pick the stats and they roll higher.
- Enchanting has its own progression: every level makes rolls stronger, and you get a second enchantment line at 25 and a third at 60.
- Disenchant gear you don't need into essence.
- 18 stats to choose from, including elemental resistances, lifesteal, attack speed and double strike.

## v0.7.3 — Magical Essence (2026-12-09)

- Magical Essence, a new material in 7 tiers. Magical creatures (arcane, fire, frost, lightning and shadow) always drop it: 1 from normal ones, 2 from aggressive ones, 5 from bosses. Other creatures drop it now and then.
- New proficiency: Enchanting. It grows as you gather essence and fuse it.
- Workshop: fuse 3 essence into 1 of the next tier, or split 1 into 2 of the tier below.
- Wands, staves and grimoires made at the Workshop now take 1 essence of their tier.

## v0.7.2 — Heroes nearby, invites and PvP (2026-12-09)

- New Heroes here panel on the Adventure tab: see every hero in the same place, with their level, class, guild and PvP record.
- Invite a hero there to your party with one tap. Guild leaders and officers can invite heroes to the guild, and they can accept from anywhere.
- PvP: challenge a hero to a duel. If you or they are in a party, the party members who are there join in, so fights can be 1v1, party vs one or party vs party.
- Challenges last 3 minutes and can carry a gold stake that the winners share. The fight plays out from everyone's real stats and you get the full log. Nobody dies: losers drop to 1 HP.
- The guide's Combat tab explains all of it.

## v0.7.1 — Land economy, storehouse and cities (2026-12-09)

- Lands now have an economy: people, food and stability. Villages, camps and cities house people, farms feed them, and every working building needs people to staff it.
- New buildings: Farm, Sawmill, Garden and City. Mines and sawmills now fill the guild storehouse with ore, gems and logs of the land's tier instead of gold.
- Buildings earn more and have no top level. Each one also has two improvements to buy step by step (for example Hunters, Granary, Irrigation, Longbows, Thicker walls).
- Garrisons are much stronger: each soldier makes its guards 60% tougher (was 25%). Castles give the whole land's garrison +35% HP and the Watchtower is now an Archer Tower giving +20% damage, in raids and sieges.
- Guild storehouse on the Guild tab: members give materials, officers hand them out.
- Cities: a guild can raise one City per land, with its own shops, smithy, auction house and workshop. Its laws set a road toll and taxes on shopping, auctions and crafting for outsiders, paid into its treasury, with an optional share for a governor.
- Raiders now also carry off half a building's goods. The guide's Guilds tab covers all of it.

## v0.7.0 — Items in combat (2026-12-09)

- A new Items button in fights (key I) opens all your consumables, grouped as Medical supplies, Healing potions, Mana and Other. Use any of them, not only what is on your belt. Using one ends your turn.
- Your belt now sets uses per fight for three pools: healing (medical and potions), mana, and other. The starting belt gives 3 of each.
- New "other" consumables at the Apothecary: Whetstone Oil (+20% attack for 3 turns), Warding Charm (+15% all resistances), Hawkeye Drops (+12% crit), Berserker Brew (+40% attack), and throwing flasks: Firepot (fire), Frost Flask (frost) and Stormglass (lightning).
- Active buffs show under the fight buttons with the turns they have left.
- The belt's medicine and mana slots stay as quick slots: keys B and M, and what auto-combat uses.
- Items now leave your pouch the moment you use them.

## v0.6.9 — Icons (2026-12-09)

- Icons everywhere: every item in your bag, the shops, the Smith, the auction house and the Apothecary has an icon for its kind (swords, axes, bows, staves, armor pieces, rings, belts, horses, tools...), on a tile coloured by its rarity.
- Materials in the Resource Bag and the Workshop have their own icons too: ore, ingots, gems, wood, planks, herbs and hides.
- Every skill has a small painted icon, coloured by its damage type (fire, frost, lightning, poison, shadow, arcane, physical) or green-gold for support skills. Specialization and tome skills get a gold rim. You'll see them on the Skills tab and in fights.

## v0.6.8 — Settings and a tidier bag (2026-12-09)

- New Settings menu: the ⚙ button at the top right. Your account (save a guest hero, change password, log out) moved there from the Hero tab, along with display options.
- The Hero tab has three views: Gear & bag, Stats and Materials, so your inventory is no longer buried under stats.
- The bag is compact: one line per item with its main numbers. Tap a line for the details.
- Filter the bag by category (Weapons, Armor, Jewelry, Bags & mounts, Tools & tomes), search it by name or rarity, or show only what you can equip now.
- The Admin button on phones now shows a shield, so it is not confused with Settings.

## v0.6.7 — Faster horses (2026-12-09)

- Horses really are fast now. A horse's bonus is true speed: the Thornbred Charger gives +400%, so a long road takes a fifth of the time it takes on foot. Hill Pony +75%, Vale Cob +150%, Fen Courser +250%.
- Gait training at the Stables gives +10% speed per level (was +3%), and the old 75% limit is gone. A fully trained Thornbred rides at +500%.
- Bigger saddlebags on every horse: +9, +15, +22 and +33 bag slots.
- Checked: horses always sped up city walks, paths, long roads and planned routes. The old numbers just saved less time than they sounded like.

## v0.6.6 — A guide in chapters (2026-12-09)

- The guide is now split into categories: Basics, Hero & build, Combat, Gear, World & travel, Gathering & crafting, Hearthmoor and Guilds. It remembers the last one you opened.
- The guide covers everything up to v0.6.5, including the top bar and Hearthmoor's districts.

## v0.6.5 — Polish (2026-12-09)

- The top bar now shows what you are doing from every tab (on the road, gathering, walking, fighting, auto-combat) with the time left. Tap it to jump to Adventure.
- Big purses fit on phones: gold over 100,000 shows as 123k or 1.2M (tap and hold for the exact sum). On small phones Admin and Guide shrink to icons.
- An empty Party panel takes less room.

## v0.6.4 — A tidier Hearthmoor (2026-12-09)

- Hearthmoor is laid out in four districts: Square, Market, Crafts and Class hall. One is open at a time, the one you stand in by default, and a dot marks a district with a quest ready to hand in.
- Every place in town has its own icon, so the Workshop, the shops, the Stables and the trainers are quick to find on a phone.

## v0.6.3 — Practice makes the hand (2026-12-09)

- Proficiencies: 22 passive skills from 0 to 100 that grow with use. Weapons and armor grow when you win fights with them, gathering skills when you gather or skin, crafting skills at the Workshop. See them on the Hero tab.
- Better gear now needs them: weapons, armor and tools of tier 2 need 5, tier 3 needs 10, then 20, 30, 40 and 50. Workshop patterns need the crafting skill too. Accessories, shields and arrows need none.
- Nobody is stripped: every hero starts with the proficiency their worn gear needs.
- Gathering skill adds to every try and, well above a place's tier, to every haul. Skinning makes monsters leave hides more often.

## v0.6.2 — Pick, axe and anvil (2026-12-09)

- Gathering: every land now has mines, timberwoods or herb glades (Hearthmoor Vale has all three), marked on the World map. Gather ore, gems, logs and herbs, once or up to 50 times in a row, offline too.
- Tools: pickaxes, woodaxes and sickles in 7 tiers. The right tool of the place's tier or better gives fair odds; better tools, bigger hauls. Any tool, or bare hands, may still be tried anywhere. Copper and iron tools are sold by the Weaponsmith.
- A new Resource Bag (Hero tab) holds up to 10,000 materials, apart from your item bag. Monsters now leave hides (beasts and brutes) or gems (elemental and magic foes). The Arcane curios buys materials.
- The Workshop in Hearthmoor: Tilda Brandt smelts ingots, saws planks, tans leather and cuts gems, and makes tools, medicine, mana potions and every Market weapon, armor piece and quiver. Crafted gear rolls its quality and rarity, so it can beat the shop.

## v0.6.1 — Holdings on the map (2026-12-09)

- Settlements and strategic points are now real places in their land. A path leads to each from the land's entry, longer the further out it stands. Travel there like any other place.
- Collecting a stash, raiding and upgrading now happen at the building itself, so raiders have to make the trip. There is no level check on raids any more: try anything, at your own risk.
- Guild officers choose where to build: tap 📍 Choose the spot on the map, then tap a spot inside the land. Leave it, and the builders pick one.
- Buildings now have levels 1 to 5, raised at the building from the guild treasury (the building's cost times its current level). Each level adds 50% gold an hour and stash, 50% more soldiers, tougher guards, and a stronger siege bonus for strategic points.

## v0.6.0 — Fog, routes and roadside danger (2026-12-09)

- The world map now reveals itself as you explore. Lands you have been to are drawn in full, the lands next to them show as unexplored outlines (?), and everything else lies under fog.
- No more level locks: you may travel to any land or place and fight any monster, however far above your level, at your own risk. Dangerous lands and paths are marked ⚠ instead.
- Plan routes on the world map: pick any known land and set out, and the shortest known way is taken, one long road after another. Or tap + Plan a route with stops to choose your own stops in order. You stop in every land on the way and go on by yourself, offline too.
- On the road you can stop at the next land, or turn back. A route that was interrupted can be continued from the Adventure tab.
- Road ambushes: each long road has a 30% chance that a monster from one of the two lands attacks you on the way (10% less per level of horse Barding). You fight where you are. Win or flee and the journey goes on; lose and you limp back to where you set out from, and the route ends.

## v0.5.9 — Long roads, good horses (2026-12-09)

- Journeys take longer: every path between places and every long road between lands takes 1.5 times as long as before.
- Hobb at the Stables now trains the horse in your Mount slot along three tracks: Gait (+3% travel speed per level, up to 10), Saddlebags (+2 bag slots per level, up to 5) and Barding (10% fewer road ambushes per level, up to 5, for the road dangers coming next).
- Each training level costs more than the last (6% of the horse's price, x1.6 per level). Training belongs to the horse, so a trained horse is worth more at the auction house. A horse can save at most 75% of travel time.
- The Smith no longer upgrades horses: Hobb's training replaces it.

## v0.5.8 — Keep your distance (2026-12-09)

- Fights now have distance. Solo fights start 3 steps apart (bosses 4, ambushes face to face), shown as a strip between you and the monster.
- You can only strike within your weapon's reach: 1 for swords, maces and daggers, 2 for spears and quarterstaves, 3 for halberds, 4 for wands and staves, 6 for bows. Out of reach, Attack becomes Advance. Agility lets you close in faster; heavy armor slows you.
- Monsters must close in too, 1 step a turn (2 for quick beasts like wolves, bats and wasps), so archers and mages get free shots at melee monsters. Casters and archers among the monsters reach 4, breathing beasts 3, so melee heroes have to walk up to them.
- New Fall back button (key R) opens one step. Physical skills need your weapon's reach, magic skills reach 5, and support skills work at any distance. Auto-combat advances on its own. Party fights are unchanged (face to face).

## v0.5.7 — Steel, string and spellbook (2026-12-09)

- Weapons now come in kinds: one- and two-handed slashing, piercing, blunt and polearms, quarterstaves, bows, wands, magic staves and grimoires. Slashing crits more, piercing ignores part of a monster's physical resistance, blunt can stun, polearms reach further. Two-handers hit much harder but swing slower.
- Both hands are yours to fill: a one-hander and a shield, two one-handers, two shields, a wand and a grimoire, two grimoires, a two-hander, or a bow with arrows. Two attacking weapons strike together for (first + second) / 2 x 1.05.
- Mages: wands and staves strike with arcane bolts and add spell damage. Two grimoires take away your basic attack (it becomes Channel, +12% mana), but combine their spell bonuses x1.3. Robes add 2% spell damage per piece.
- Armor comes as robes, light, medium and heavy, each with its own perk and drawback. Weapons, shields and armor now need Strength, Agility or Intellect to equip. Gear you already wear stays on.
- Bows need arrows: a quiver goes in your other hand and loses one arrow per hit. Every hero holding a bow gets a free Quiver of Rough Arrows. Fire, frost and lightning arrows change your damage type.
- Wardens with the Warlord keystone (level 20) gain Titan's Grip: two two-handed weapons at once, (first + second) / 2 x 1.35, at 10% slower attacks.
- Hearthmoor has a Market: the Weaponsmith, the Armorer, the Fletcher and Arcane curios sell plain gear of every kind for levels 1 to 30. Existing two-handers hit 25% harder, and the Ashen Tome is now a grimoire.

## v0.5.6 — Dressed for the road (2026-12-09)

- Your gear is now a paper doll on the Hero tab: a silhouette with apparel slots around it, then accessories, weapons and travel gear. Tap any slot to see what you wear there and what in your bag fits it, then equip or swap in one tap. On phones the slot opens from the bottom of the screen.
- Armor is split by body part: head, shoulders, chest, hands, belt, legs and feet. Body armor you already have is now a chest piece, helmets and masks go on the head, and shields have their own place.
- New accessory slots: two rings, a necklace and an artifact. Old trinkets became one of these (or gloves or a crown) depending on what they are. Everything you were wearing stays on.
- Two hand slots: your weapon goes in the main hand and a shield in the off hand. Dual wielding, two-handed weapons, bows with arrows and mage gear come in the next update.
- 36 new pieces drop in lands of their level: caps, pauldrons, gloves, greaves and boots in seven tiers from Patched (level 1) to Throne-root (level 36), plus a Copper Band ring at level 2. Numbers are first guesses.

## v0.5.5 — Fits in your pocket (2026-12-09)

- On phones the Admin panel no longer pushes the screen sideways. Admins now open it from a small ⚙ Admin button in the hero bar, so the tab row always fits, even on narrow phones.
- On phones the world map takes half the screen instead of most of it, so there is room above and below it to scroll the page with your finger. When you reach the map's edge, the page keeps scrolling.
- New Full screen button on the map: the map fills the whole screen for exploring, and ✕ Close (or Esc) brings you back.
- Tap a land on a phone and a button appears at the bottom of the map with its name: tap it to jump straight to that land's details. ↓ Below the map does the same for the legend and realm list.

## v0.5.4 — Saddle up (2026-12-08)

- Horses are gear now. There is a new Mount slot on the Hero tab, next to the belt. Equip a horse there and only that horse counts: faster travel and its saddlebag slots.
- A horse from the Stables is saddled straight away if your Mount slot is empty. Otherwise it goes into your bag (you need a free slot), and you can swap horses on the Hero tab whenever you are not busy.
- No more trade-in at the Stables: sell a spare horse for half its price like any item, or trade it with other players at the auction house.
- Anyone who bought a horse in v0.5.3 finds it already equipped in their Mount slot.

## v0.5.3 — Horses (2026-12-08)

- Hearthmoor has Stables, just inside the gate. Hobb Tanner sells four horses, and they are very expensive: the Hill Pony (level 5, 6,000 gold), the Vale Cob (level 12, 30,000), the Fen Courser (level 20, 120,000) and the Thornbred Charger (level 30, 500,000).
- A horse makes every journey faster: walks across the city, paths between places and the long roads between lands, from 10% (Hill Pony) to 40% (Thornbred Charger). It stacks with travel bonuses from the skill tree.
- Its saddlebags add bag slots: +6, +10, +15 or +22.
- You ride one horse at a time. Buy a better one and Hobb takes your old horse back for half of what it cost. He won't trade you down.
- Hobb has stories too: walk to the Stables and Talk.

## v0.5.2 — To the open sea (2026-12-08)

- The sea by Hearthmoor now opens to the ocean: past the Gull Isles and Smugglers' Cove, the Open Sea runs out to the south-eastern edge of the map. Nobody rules it and no road goes there, yet.

## v0.5.1 — Smaller lands, closer looks (2026-12-08)

- Many more, smaller lands: every big land is split into more provinces, 83 lands in all (up from 38). 41 new provinces, each with one place, three monsters that fit its landscape and a warlord boss, from Hollin Farm (lv 2) next to Hearthmoor to the Molten Falls (lv 39). Every one of them can be besieged. 196 new monsters in all, counting the four edge lands.
- The sea is only on Hearthmoor's side for now: the Saltreach Coast, the Gull Isles, the Drowned Bay, Seal Rocks, Lantern Point and Smugglers' Cove.
- Zoom. Use the ＋ and － buttons, the mouse wheel, or two fingers on a phone. Whole map shows everything at once, and ⌂ Where am I takes you back to your land.
- Guide: the Travel section explains the rings and zoom.

## v0.5.0 — The world in rings (2026-12-08)

- The world map is redrawn in rings around Hearthmoor. The further you travel from Hearthmoor, in any direction, the more dangerous the lands get: easy lands close by, middle lands in the next ring, and the hardest lands all around the edge of the map instead of crowded into the north.
- Four new lands on the edge of the world, each with two places and a ruler who drops their own epic item: the Blightmarsh (lv 33, the Plague Mother), the Glass Sea (lv 35, the Glass Pharaoh), the Frozen Crown (lv 36, Vorhal the Frost Wyrm) and the Ember Deeps (lv 37, Ignaroth the Cinder Wyrm).
- Roads are rebuilt: every two lands that share a border are now linked, so there are many more ways across the world. Heroes already on the road arrive as planned, and settlements moved with their land. Road times show only on roads from where you are and from the land you have picked.

## v0.4.9 — Banners on every hill (2026-12-08)

- 25 new provinces on the World map: smaller lands around the big ones, from Millbrook (lv 3) and the Eastmarch Farms near Hearthmoor to the Gallows Moor (30) and Shardmere (37). Each has one place with three monsters that fit its land and a warlord boss who drops what the bosses of that land drop. 100 new monsters in all.
- Realms. All the lands one ruler holds now form a realm, drawn inside one coloured border with the realm's name on the map, like the Realm of the Charred Khan (the Ashen Marches, the Khan's Road and the Burned Steppe). Every province starts in the realm of the land next to it. A list under the map shows each realm and how many lands it holds. Tap one to jump to it.
- Every province can be besieged on its own, so guilds have 38 lands to fight over instead of 13. When a guild takes lands, they show as that guild's realm.
- 42 new roads (3 to 6 minutes) link each province to its land and to a neighbour.
- The land card says which realm a land belongs to and which lands are in it.
- Guide: provinces and realms in the Travel section.

## v0.4.8 — Beyond the hedges (2026-12-08)

- The World map is much bigger. It is drawn full size now: drag it (or scroll, or swipe on a phone) to explore, and press ⌂ Where am I to jump back to your land.
- Eight new lands, each with two places of six monsters and a boss ruler, 96 new monsters in all: the Gloomwood (lv 5, fungus woods and giant spiders), the Saltreach Coast (lv 10, wreckers, crabs and sirens), the Emberfall Caldera (lv 15, fire and lava creatures), the Sunscour Barrens (lv 18, dunes, scorpions and a buried temple), the Rimefang Reach (lv 22, frost beasts and ice tombs), the Hollow Deep (lv 26, caves and a lost dwarf forge), the Stormcrag Peaks (lv 30, lightning-struck heights) and the Crystal Wastes (lv 34, living crystal).
- Every land looks like what lives there: mushrooms and webs in the Gloomwood, waves and ships on the coast, lava cracks and a smoking volcano in the Caldera, dunes and a half-buried pyramid in the Barrens, glaciers in the Reach, cave mouths in the Deep, storm clouds over the Peaks and crystal spires in the Wastes. Monsters in each land deal and resist the damage type that fits it, so bring fire resistance to the volcano.
- Each new boss drops its own epic item, 16 in all (for example Slagplate, Saltbones' Cutlass and Skyrender's Bow).
- The old five lands moved a little on the map to make room. Roads link every new land to its neighbours (4 to 11 minutes). Your hero stays where they are.
- The new lands are held by their boss rulers and can be besieged by guilds, and guilds can build settlements there.
- Guide: Travel section lists all thirteen lands.

## v0.4.7 — A drop of starwater (2026-12-08)

- Mana potions. Your belt now has two slots: one for medicine (bandages, salves, tonics) and a new one for mana potions. In a fight the new mana potion button drinks one and ends your turn (key M). Each slot gets your belt's uses per fight, so the Worn Belt gives 3 bandages and 3 potions.
- The Apothecary in Hearthmoor sells six mana potions: Dewdrop Vial (lv 1, 25% mana, 5g), Moonwort Tincture (lv 6, 35%, 16g), Blue Thistle Draught (lv 12, 45%, 42g), Starwater Flask (lv 20, 55%, 85g), Ember of Lore (lv 28, 65%, 160g) and Wellspring Essence (lv 35, 80%, 320g). The first one you buy goes on your mana slot.
- Every hero gets 10 Dewdrop Vials on the mana slot to start with.
- Auto-combat drinks a mana potion when skills are on and your mana is under 30%.
- Guide: belts, the Apothecary and fight controls mention the mana slot.

## v0.4.6 — Stone and stockade (2026-12-08)

- Settlements and strategic points. A guild that holds a land can now build in it: ⛺ Camps, ⛏ Mines and 🏠 Villages fill a stash with gold over time, and 🏹 Watchtowers and 🏰 Castles are strategic points that make the land's garrison 15% or 35% tougher when it is besieged. Up to 5 buildings per land. Each shows on the World map as a small marker in the guild's colour.
- Guild treasury. Members give gold on the Guild tab. Officers spend it to build (from 1,500 gold for a camp to 15,000 for a castle) while standing in the land. Any member standing in the land can bring a settlement's stash home to the treasury.
- Garrisons. Guilds hire soldiers for each building (2 for a camp up to 10 for a castle). Each soldier makes its guards tougher and costs 60 gold a day from the treasury. If the treasury runs dry, soldiers leave. Without soldiers only a few settlers defend it.
- Raids. Any player outside the owning guild, in a guild or not, can raid a settlement at any time, with no war needed. Stand in the land and press Raid to fight its garrison. Win and you carry off half its stash (a watchtower or castle is burned instead and gives no siege bonus). Either way the owners hear about it in guild chat. A raided building recovers for 6 hours before it can be raided again.
- If another guild takes the land in a siege, the buildings become theirs. If the land goes back to its old ruler, they burn.
- Guide: Settlements, garrisons and raids in the Guilds section.

## v0.4.5 — Banners at the walls (2026-12-08)

- Sieges. Guilds can now fight for the lands of the valley. An officer or the leader declares a siege on a land from the World map, while standing in that land. It costs the declarer 1,000 gold, and the guild needs at least 3 members.
- The land's holders get 12 hours of warning, announced in world chat and in their guild chat. Then the assault opens for 2 hours.
- During the assault, members of the besieging guild who stand in the land press Assault the walls once a minute to wear down the land's garrison. The walls hit back. When a guild holds the land, its members press Repair the walls to shore it up again.
- If the garrison falls inside the 2 hours, the land and every place in it belong to the besieging guild: its name and banner colour show on the World map. If the garrison stands, the siege fails. Either way the land then has a 24 hour truce.
- The Lisle Fens, Thornspire Heights, the Ashen Marches and the Withered Reach can be besieged. Hearthmoor Vale stays with the Watch.
- A siege under way shows a pulsing ⚔ mark on the World map, a siege panel on the Adventure tab while you are in that land, and a line on the Guild tab. If a guild that holds land disbands, the land goes back to its old ruler.
- Guide: new Sieges part in the Guilds section.

## v0.4.4 — Banners in the hall (2026-12-08)

- Guilds have come to Hearthmoor. There is a new Guild hall in town, where Odile Varn keeps the rolls. Walk there to found a guild or ask to join one.
- Founding a guild costs 500 gold and needs level 10. Pick a name and a 2-4 letter tag (like [EMB]), and add a motto if you like. You become its leader.
- To join, pick a guild from the list at the Guild hall and ask. An officer or the leader accepts or refuses. You can have up to 3 requests out at once. Guilds can also be set to open, so anyone at a guild hall joins straight away. A guild holds up to 20 members.
- New Guild tab. It shows your guild's banner, motto and members (with who is online), and from anywhere lets officers answer requests and the leader promote, demote, hand over leadership or disband. Officers can remove members, change the motto and banner colour, and open or close joining.
- Guild chat. If you are in a guild, the chat panel has World and Guild tabs. Guild chat is only seen by your guild and also shows who joined, left or changed rank.
- This is the first part of guilds and land conquest. Next, guilds will be able to besiege the lands of the valley and take them from their rulers or from other guilds.
- Guide: new Guilds section.

## v0.4.3 — The cartographer's valley (2026-12-08)

- The World map is now a painted parchment map of the valley: forests and fields in Hearthmoor Vale, reeds, pools and a lake in the Lisle Fens, hills and thorn trees on Thornspire Heights, burned steppe in the Ashen Marches, dead trees in the Withered Reach, and a ring of mountains around it all. The river Lisle runs from the Withered Reach down into the Fens. A title scroll and a compass finish it off.
- Each land now shows its own places as small marks next to it: filled once you have found them, hollow while they are still unexplored, and a little house for a city. Hover or tap the land to see the names.
- Lands are sealed from each other: no path leads from one land into the next, and the game now refuses any path that would. The only way between lands is a long road on the World map.
- Guide: the Travel section explains the painted map and the place marks.

## v0.4.2 — Who holds the land (2026-12-08)

- Every land on the World map now has a ruler. The Hearthmoor Watch holds the Vale. Morwen the Fen Hag rules the Lisle Fens, the Thornwarden holds Thornspire Heights, the Charred Khan rides the Ashen Marches and the Thornfather rules the Withered Reach. Tap a land to see who holds it, a line about how they hold it, and where you can challenge a boss ruler.
- A banner on each land shows its ruler: ⚑ for a faction, ☠ for a boss. Guilds will be able to fight for lands in a later update.
- Lands are now real regions on the map. Each one has its own hand-drawn border and a background that matches it: meadows in the Vale, reeds and black water in the Fens, briar uplands in the Heights, burned steppe in the Marches, dead ground in the Withered Reach, and mountains and fog over the sealed lands. The land you are in has a solid border. Tap anywhere inside a land to select it.
- Guide: the Travel section explains land rulers.

## v0.4.1 — The long roads (2026-12-08)

- New World map. Travel now has two scales: the valley is split into five lands (Hearthmoor Vale, the Lisle Fens, Thornspire Heights, the Ashen Marches and the Withered Reach), each holding several places. Open it with 🗺 World map on the Adventure tab.
- Inside a land nothing changes: you travel place to place along the paths, as before. Between lands you take a long road on the World map. Journeys take 5 to 12 minutes, arrive at the land's first place and may end in an ambush. Further lands are more dangerous, and each needs a level (8, 13, 20 and 29).
- The paths that used to cross from one land into the next (for example Old Mill Road to the Weeping Fen) are gone; the long roads replace them. Two more lands are drawn on the map but sealed for now: the Southern Pass and the Unmapped North.
- No more City button. When you are in Hearthmoor, the city opens right on the Adventure tab, with its paths and the World map below it.
- The Adventure tab shows where you are on both scales at the top (land › place). Tap the land's name to open the map.
- Guide: the Travel and Hearthmoor sections explain lands, long roads and the city on the Adventure tab.

## v0.4.0 — What the well holds (2026-12-08)

- Mana now carries over between fights. When a fight ends you keep the mana you have left, so the next fight starts with that instead of a full bar. Spend it wisely on long hunts.
- Between fights mana refills slowly by itself, from empty to full in 5 minutes (HP still takes 2). The bar at the top shows it refilling.
- In a fight nothing changes: mana still recovers 5% of the max each turn, and Focus, Meditation and belt tonics (Briarblood Tonic, King's Elixir) still restore it. Leveling up refills your mana, like your HP.
- Auto-combat, offline auto-combat and party fights all keep mana between fights too. Auto-combat uses skills only when there is mana for them, and attacks otherwise.
- Guide and Skills tab: the mana sections explain the new rules.

## v0.3.9 — Keys to the gate (2026-12-08)

- New login: log in with your hero name or your email, plus a password. Your hero name works as your username, and other players never see your email.
- Create account: sign up with an email and a password (at least 8 characters), then name your hero. No confirmation email to wait for.
- Guests can now save their hero with an email and a password, on the Hero tab under Account. It is the same hero, with its items, gold, quests and progress (and admin rights) kept. The game warns you before you log out of a guest hero, because a guest can't log back in.
- Change your password any time on the Hero tab. Forgot it? "Forgot your password?" on the login screen sends a reset link, and admins can now set a new password for a player's hero from the Admin panel.
- After 5 wrong passwords for one hero name, logging in with that name pauses for 15 minutes. Logging in with your email still works.
- The old "email me a sign-in link" option is gone. If you used it, log in with your email after an admin sets a password for you, or use "Forgot your password?".
- Guide: the account section explains logging in, saving a guest hero and resetting your password.

## v0.3.8 — Voices of Hearthmoor (2026-12-08)

- New Quests tab: your quest log. It shows every quest you carry, wherever you are: what to beat and where, your progress, the reward, and who to hand it in to. Finished quests are listed first, and the tab gets a green dot when one is ready.
- You can still carry at most 6 quests at once, class initiations included. The quest log shows your 6 slots, and a finished quest keeps its slot until you hand it in. You can abandon a quest from the log anywhere.
- Quest monsters are marked. On the Adventure tab, every monster that counts toward one of your quests has a 📜 and a gold edge, with the quest and your progress under its name. For "win fights in a place" quests every monster there is marked. Paths that lead to places with quest monsters show "📜 quest", and a fight against a quest monster shows a 📜 Quest tag.
- The people of Hearthmoor will talk to you now. Eleven townsfolk stand around the city: Tobin the gatekeeper, Pell the Watch clerk at the bounty board, Captain Brannoc, Jory at the apothecary, Old Mag in her garden, Dunmar the smith, Orsolya the auctioneer, Sister Wren and the three class trainers. Walk to them on the City tab and choose Talk.
- Ask them about themselves and about the valley: the Waking, the lost villages, the Briar King, the Burning, the closed pass. Some answers open new questions, and some people only share certain things once you have seen more of the valley (higher level). A 💬 on a city spot means someone there has something new to tell you.
- Guide: the city section explains the quest log, quest markers and talking to townsfolk.

## v0.3.7 — Thorn and steel (2026-12-08)

- Physical Resistance works now. It comes from your armor (gear armor, Vitality, a Warden's Strength and armor perks) and grows with diminishing returns: armor ÷ (armor + 40 + 8 × your level), up to 60%. The Hero tab shows the real number, and hovering it shows the armor behind it.
- Physical blows from monsters and the Briar King are now reduced by that resistance instead of losing a flat half of your armor, so what you see is exactly what combat uses. Damage taken stays about the same at most levels; well-armored high-level heroes take a little less.
- Reflected damage reworked: thorns perks reflect the damage that gets through to you. The Crown of Thorns perk now makes reflect count the full blow, before your armor and Physical Resistance soften it. This is no longer a Thornguard bonus, and the Crown is open to every Warden who reaches it at level 20. Its tree card says so.
- Paths are now specializations: at level 5 you choose which family of skills you want to master. Each choice lists its three specialist skills with their levels and effects, plus its capstone, and you can pick it from the Skill tree or the Skills tab.
- Guide: updated sections on resistances, reflected damage and specializations.

## v0.3.5 — Through the gate (2026-12-08)

- Hearthmoor is now a place on the map, next to Mossy Hollow (45 s) and the Old Mill Road (90 s). To shop, take quests or upgrade gear you have to travel there first. Every hero already knows the way.
- Inside the city you walk from place to place: the gate, the bounty board, the Watch house, the apothecary, Old Mag's garden, the smithy, the chapel steps, the auction house and the new class hall. Each walk takes a few seconds, and each service only works where it stands.
- New: the class hall, with a trainer for every class. Marshal Hedda Strand trains Wardens, Ember-reader Osk trains Arcanists and Fenna Longstride trains Rangers. Each gives an initiation quest you can finish at level 1; hand it in to join the class.
- New heroes start classless at the gate of Hearthmoor, with even stats, an Oak Cudgel and Heavy Blow. Joining a class sets your stats to its base, refunds every point you spent, and gives you the class weapon and first class skill.
- Every existing hero is classless again too. Levels, XP, gold, gear and quests stay. All your stat points, passive points and the skill points paid for class and path skills are refunded, and you get an Oak Cudgel in your bag. Visit the class hall to be initiated again (free the first time).
- You can switch class later, but it is very expensive: do another trainer's initiation and pay 1,000 gold per level. Stats, tree and path are reset with points refunded, and your old class skills are forgotten (skill points back).
- Stat resets are new, and only your own class trainer can do them (25 gold per level). Skill tree and path resets moved there too (same price). You can no longer reset from the Skills tab.
- Repairs are now done only at the smithy. The Hero tab shows what your repairs will cost.
- Guide: new section on classes and the class hall, and the city section explains travel and walking.

## v0.3.4 — Not alone (2026-12-08)

- Companions are real now. Every Ranger has a Young Wolf from level 1, Beastmasters raise a stronger Grey Wolf (Alpha Wolf with the Alpha capstone), and Rootcaller Arcanists fight beside a Thornling made of living vines.
- You can see them: companions stand under your health bar in every fight with their own HP bar, and on each hero's card in party fights.
- Companions attack after you every turn, in fights by hand, auto-combat, offline auto and party fights. The monster now goes for your companion about 30% of the time (never with a crushing blow). A fallen companion sits out the rest of the fight and is back for the next one.
- Companion nodes in the skill tree (Wolf Companion, Alpha, Thornlash, Heart of the Grove) now make your companion hit harder instead of adding an invisible extra hit.
- Wild Growth now summons Thorny Vines that lash the monster for 4 turns, shown with a turn counter. They no longer use up the lingering-damage slot, so they stack with poisons and curses.
- Beastmaster skills (Maul, Pack Hunt, Alpha's Call) are now done by your wolf while it stands.
- Guide: new section on companions and summons.

## v0.3.3 — No ceiling at the forge (2026-12-08)

- Smith upgrades have no limit any more: keep upgrading any gear past +5, belts included.
- Each level costs about 1.5 times more than the last, on top of the item's rising value. For an item worth 100 gold: 60 for +1, about 2,000 for +5, 40,000 for +10, and millions past +20. Upgrades you already paid for are kept; the next level costs the new price.
- Belts keep growing too: every second upgrade level (+2, +4, +6 and so on) adds one more use per fight, and every level adds 4 to what they carry.
- Guide updated for uncapped upgrades.

## v0.3.1 — Buckle up (2026-12-08)

- The belt is now real gear: a new belt slot on the Hero tab. Belts drop as loot with their own quality, rarity and bonus attributes, can be sold or put on the auction house, and the Smith upgrades them +1 to +5.
- Your belt decides how many consumables you can use in one fight and how many of each you can carry. Better belts drop in later zones: from the Worn Belt (3 per fight, carries 30) up to the King's Baldric (7 per fight, carries 200).
- Rarer and better-quality belts carry more. Each Smith upgrade adds 4 to what you carry, and +2 and +4 each add one more use per fight. Legendary and mythical belts give one more use too.
- Every hero has been given a Worn Belt, already worn, so you still get 3 uses per fight. With no belt at all you get 1 use and carry 20.
- Nothing in your pouch was taken away. If you carry more than your belt holds, you keep it all, but you can't buy or earn more of that kind until you are under the limit.
- Guide updated: the Gear section explains belts.

## v0.3.0 — Heart and mind (2026-12-08)

- One bar for health and mana: the bar at the top of the screen now shows HP on the left half and mana on the right half. Lost HP empties from the left edge toward the middle, and spent mana empties from the right edge toward the middle.
- The same bar is used in fights and on every hero's card in party fights, with the damage trail, floating numbers, shields and low-HP glow from the last update. Heroes with no mana get a plain HP bar.
- On phones the health and mana bar now gets the full width at the top.
- Guide updated for today's features: a section on the new bar, plus notes on smith upgrades, auction listings (up to 10 at once) and party fight cards.
- Behind the scenes: checked that today's five updates (rarity tiers, skill tree, Hearthmoor, damage types and parties, the HP fix) all work together, on the live server too.
- Fixed: in the admin panel, older items in a hero's bag showed no rarity colour.

## v0.2.9 — Fire, frost and friends (2026-12-08)

- Parties: invite up to 3 other heroes from the new Party panel on the Adventure tab. The leader picks a monster with Fight together, and everyone in the party who is there and free joins the fight.
- Party fights: everyone acts each turn, then the monster strikes. It has +75% HP per extra hero, strikes twice a turn against 3 or more, and goes for Wardens and defenders more often. Every hero gets full XP, 75% of the gold and their own loot roll.
- Damage types: every hit is now physical, fire, frost, lightning, poison, shadow or arcane. Spells and poisons carry their element.
- Monsters now deal their own type of damage and have resistances and weak spots, shown under their names (fire creatures fear frost, briars burn, the dead ignore poison, spirits shrug off steel). Hitting a weak spot deals more damage.
- Hero resistances: Intellect now gives resistance to fire, frost, lightning, shadow and arcane, and Vitality gives poison resistance. See them on the Hero tab.
- Intellect is stronger: magic skills now get +2.5% damage per point (was 1.5%), and every other damaging skill gets +0.5% per point.
- New health and mana bars: smoother, easier to read, with a trail that shows how much a hit took, floating numbers, shields shown on the bar, and a warning glow when HP is low.
- Auto-combat and the Skills shortcut now prefer skills that hit a monster's weak spot.
- Fixed: in fights you play by hand, mana, shields and lingering damage were not kept between turns (mana was always full).

## v0.2.8 — Hearthmoor, the Starting City (2026-12-08)

- New City tab: Hearthmoor, the last walls before the thorns.
- Quests: Captain Brannoc, Old Mag and Sister Wren each give a chain of quests with gold, XP, gear and potions as rewards. A bounty board posts repeatable bounties near your level every 20 hours.
- New belt slot for consumables. Bandages are no longer free in every fight: they come from your belt, up to 3 per fight, and every hero gets 20 to start. Buy more, and stronger potions (some restore mana), at the Apothecary.
- The Smith repairs gear and upgrades it from +1 to +5. Each level adds 8% to the item's base stats.
- Auction house from level 5: sell your finds to other players at your own price and buy theirs. 2% listing fee, 5% cut on sale, listings last 48 hours.

## v0.2.6 — The skill tree (2026-12-08)

- The old perk lists are now one branching passive skill tree for each class, on the Skills tab. Start in the centre and grow outward in any direction.
- You get a passive point every level again (40 by level 40). Everyone's passive points were refunded, and your path stays chosen.
- Each tree has 34 nodes in six branches: one for each of your three paths and three general ones (Might, Grit, Focus, Ward, Edge, Wilds and Spoils). You can reach into any branch; only a path's capstone needs that path and level 20.
- Path perks give 70% of their old values, because you now get more than twice as many points.
- New: skill points. You get 1 every 2 levels, and learning a skill now costs skill points as well as gold (1 point, or 2 for skills that need an Ancient Tome). Skills you already know stay learned.

## v0.2.5 — Trash to Mythical (2026-12-08)

- Seven rarity tiers: Trash, Common, Uncommon, Rare, Epic, and the new Legendary (orange) and Mythical (red).
- Some common and uncommon drops now come out as Trash: 25% weaker, no bonus attributes, made for selling.
- Each rarity tier above an item's usual one adds 10% to its stats. Items you already own that rolled above their usual rarity get this boost too.
- Epic drops turn Legendary 2% of the time, and one in ten of those becomes Mythical. Legendary items get 3 bonus attributes (25% stronger) and Mythical 4 (50% stronger). Both are announced to the whole valley.
- Thornblessed stays a blessing on top of rarity and now also lifts the item one tier.
- Bulk sell has new quick picks: All trash, Trash + common, Up to uncommon.

## v0.2.4 — A clearer guide (2026-12-08)

- The How to play guide now explains Intellect fully: +2.4 attack per point for Arcanists, and for every class +4 max mana and 1.5% stronger magic skills per point.
- The guide now explains mana (how much you have and how it recovers) and how skill damage is worked out.
- The guide's Stats table now lists every effect: Strength adds bag slots, Agility adds double strike chance, and every level adds 1 attack.
- Fixed the guide saying there are eight places. There are fourteen.

## v0.2.3 — Fixes (2026-12-08)

- Fixed heroes with very strong gear failing to load with "integer out of range".
- Hero stats are now worked out safely for any gear size, so admin test items can be as strong as needed without breaking a hero.

## v0.2.2 — The road to forty (2026-12-07)

- Every hero starts again at level 1 with their name and first weapon. The valley is bigger and much harder now.
- The level cap is now 40. Leveling is much slower: level 10 takes about 100 wins and the last levels several hundred each, so every level is an achievement.
- Every monster is much stronger. Monsters in the old places have about 70% more HP and hit 50% harder. Bosses have 60% more HP and hit 30% harder.
- Wardens now get 6 extra max HP per level, so they can hold the line against the new monsters.
- Monsters far below your level give much less XP: 15% less for each level past 2 below you, down to 10%. Monsters above your level give up to 40% more.
- Six new places past the Heart of the Briars: the Ashen Steppe, Hollowcrown Barrow, Glasswater Mire, the Witherdeep, Gallows Peak and the Briar Throne.
- 42 new monsters up to level 42, including six new bosses. The last one is the Thornfather.
- 28 new rare and epic items for levels 22, 28, 34 and 40, dropped in the new places and by their bosses.
- 18 new skills: late universal skills (Whirlwind, Meditation, Sunder, Vampiric Strike, Stoneskin, Doom), a level 32 capstone for every path, and a level 38 capstone for every class.
- Perk points now come every 2 levels (18 by level 40). Perk tiers need 2, 4 and 7 points spent.

## v0.2.1 — Skills and mana (2026-12-07)

- New Skills tab. Skills come in three kinds: universal skills anyone can learn, skills for your class, and skills for your path. There are 43 in all.
- Learn a skill with gold once you reach its level, then equip it. Only equipped skills can be used in fights and auto-combat.
- Skill slots are limited: 2 to start, plus 1 every 5 levels, up to 8.
- The strongest skills also need an Ancient Tome. Every boss can drop one.
- Mana: most skills cost mana. It is full at the start of every fight and recovers 5% each turn.
- Intellect now gives more mana, and every point makes magic skills hit 1.5% harder.
- New skill effects: shields, poison and burning, life drain, and skills that restore mana.
- Your class's starting skill, plus any class skills your level already unlocked, are learned and equipped for free.

## v0.2.0 — Room in the pack (2026-12-07)

- Your bag now has a size: 20 slots, plus 1 for every 5 Strength. Equipped gear does not count. When the bag is full, new loot is left behind.
- New equipment slot: backpacks. Four of them drop in the wild, adding 4 to 16 bag slots.
- Sort your bag by newest, rarity, value, slot, level or name.
- Quick sell: tick items, or pick all common, all crude or low-level items in one tap, and sell them together.
- Lock items you want to keep. Locked items can never be sold.

## v0.1.6 — Keepers of Thornvale (2026-12-07)

- New admin panel for the game's keepers: they can look up heroes and grant XP, gold, stat points and items, heal heroes, and fix problems. Players see what was given in their log.

## v0.1.5 — Sharper thorns (2026-12-07)

- Monsters are much tougher: a fight against a monster of your level now takes 4 to 6 turns. XP and gold from fights went up by half to match.
- New Skills menu: every class now has 3 skills (learned at levels 1, 5 and 10), and you pick which one to use.
- Guard is now Defend, and there is a new Skip turn button.
- Double strike: every Attack has a chance to hit twice, from Agility and gear.
- No two drops are the same: items roll quality, sometimes higher rarity, and random bonus attributes. Extremely rarely an item drops Thornblessed.
- Weapons and armor now have durability. Broken gear gives nothing until you repair it on the Hero tab.
- Thornguards now reflect damage before armor reduces it.

## v0.1.4 — Paths into the thorns (2026-12-07)

- The valley is hidden: you only see the places you have been and the paths out of where you are. Travel between places takes 1 to 3 minutes.
- Four new places: Whisperwood, the Sunken Quarry, the Drowned Chapel and the Heart of the Briars, for eight in total.
- Many more monsters: 54 in all, 5 to choose from in every place.
- Bosses in six places. Every 3rd turn they wind up a crushing blow (Guard!), they always drop an item from their own loot, and they return 30 minutes after a defeat.
- Ambushers: rare monsters that attack you first. The weaker and more wounded you are, the more likely they come. Heroes below level 3 are safe.
- Auto-combat keeps going while the game is closed, for up to 12 hours. The Journal sums up what happened while you were away.
- New auto-combat option: keep going after a defeat (off by default).
- 28 new items, including two drops for every boss.

## v0.1.3 — Blade in hand (2026-12-07)

- Turn-based fights: pick a monster and fight it yourself. Press Attack on your turn; with enough attack speed you strike more than once per turn.
- New stat: attack speed. Agility, some weapons and trinkets, and the old double strike perks now raise it.
- Every class has a skill (Shield Bash, Firebolt, Aimed Shot), and every fight has Guard, Bandage and Flee.
- Battle history: the full turn-by-turn log of your last 30 fights, with a snapshot of your stats.
- Combat record: wins, losses, damage and best hit for every monster and in total.
- Auto-combat now unlocks per monster after 20 wins against it, and each monster gets its own style: skill use, when to bandage, when to flee and how long to rest.
- Hunting a whole zone is gone: you choose your monster. Hunts in progress and auto-battles from v0.1.2 were stopped, and kills before this update do not count toward per-monster unlocks.

## v0.1.2 — Paths of the valley (2026-12-07)

- Paths: at level 5 choose one of three subclasses for your class (9 in total).
- Perk trees: earn 1 perk point per level from level 5 and spend it on 7 perks in 4 tiers, capstone at level 20.
- New perk effects: lifesteal, double strikes, reflected damage, curses, companions, faster hunts and more.
- Auto-battle: after 50 kills, hunt a zone on repeat. You rest automatically when wounded.
- The guide explains paths, perks and auto-battle.

## v0.1.1 — A guide for new heroes (2026-12-07)

- New "? Guide" button at the top of the screen: how hunting, stats, builds, gear and the world boss work.
- Fixed the game not loading data on the live site.

## v0.1.0 — The thorns awaken (2026-12-07)

- Create a hero: Warden, Arcanist or Ranger.
- Hunt in four zones, from Mossy Hollow to the Thornspire Ruins.
- Find and equip weapons, armor and trinkets. Sell what you do not need.
- Spend 5 stat points per level to shape your build.
- World chat and a list of who is online.
- The Briar King: a world boss every player fights together. Everyone who hits it shares the reward.
