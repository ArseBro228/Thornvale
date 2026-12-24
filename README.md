<p align="center">
  <img src="docs/icon-160.png" width="120" alt="Thornvale icon: a hearth lantern in a ring of thorns">
</p>

<h1 align="center">Thornvale</h1>

<p align="center">
  <em>The thorns took the valley. Keep your lantern lit.</em><br>
  A free online multiplayer fantasy RPG, told in text and painted pictures, that plays in the browser on PC and phones.
</p>

<p align="center">
  <a href="https://thornvale.pages.dev"><img alt="Play free in your browser" src="https://img.shields.io/badge/play-free%20in%20your%20browser-c9a14a?style=for-the-badge&labelColor=1d1a16"></a>
  <a href="CHANGELOG.md"><img alt="Version" src="https://img.shields.io/github/package-json/v/arsebro228/thornvale?style=for-the-badge&label=version&color=4b5a3c&labelColor=1d1a16"></a>
  <img alt="PC and mobile" src="https://img.shields.io/badge/PC%20%26%20mobile-installable%20app-5b6670?style=for-the-badge&labelColor=1d1a16">
</p>

<p align="center">
  <img src="src/assets/art/login.webp" alt="A traveller with a lantern on a cliff above the thorn-choked valley" width="100%">
</p>

---

## The world

A ship called the *Gull* breaks on the rocks of Hearthmoor Isle, and you wash up on the beach with nothing but your
name. Beyond the harbour lies the mainland: six kingdoms, the free town of Ashcross, and a wild that the thorns
creep back into every night. Hearth fires keep the gloom away. Out past the walls, you are on your own, unless you
bring friends.

<table>
  <tr>
    <td width="50%"><img src="src/assets/art/place-the-wreck-of-the-gull.webp" alt="The Wreck of the Gull"><br><sub><b>The Wreck of the Gull</b>: where every story starts</sub></td>
    <td width="50%"><img src="src/assets/art/city-hearthmoor.webp" alt="Hearthmoor harbour town"><br><sub><b>Hearthmoor</b>: the harbour town of the isle</sub></td>
  </tr>
</table>

## Make your hero

Pick one of six peoples and one of fifteen classes (Warden, Ranger, Arcanist, Priest, Monk, Necromancer, Druid,
Bard, Mimic, Artificer, Oathsworn, Twinsoul, Marshal, Hourkeeper, Augur), then grow a build on the **Thornweb**, a passive tree shared by every class, with subclasses,
specializations, skill sockets and Sigils that change how a skill works. No hard stat caps: stack what you like.

<p align="center"><img src="src/assets/art/race-picker.webp" alt="The six peoples around a camp fire" width="80%"></p>

## Fight, alone or together

Turn-based fights where you read the monster's next move, pick targets and spend mana with care. Multi-floor
dungeons with guardians and relics, a world boss that the whole server fights at once, a live PvP ring with a duel
ladder, and Auto-Battle for the grind while you are away.

<table>
  <tr>
    <td width="50%"><img src="src/assets/art/scene-dungeon.webp" alt="Stairs down into a dungeon"><br><sub><b>Dungeons</b>: 60 of them, 3 to 7 floors deep</sub></td>
    <td width="50%"><img src="src/assets/art/scene-briar-king.webp" alt="The Briar King on his throne of thorns"><br><sub><b>The Briar King</b>: a world boss for everyone</sub></td>
  </tr>
</table>

## Guilds, sieges and cities

Join a guild, take lands in sieges fought out live on the field, and build your guild's own city from bare ground,
quarter by quarter. Clear monster lairs and found mines, sawmills and fishing huts on them.

<table>
  <tr>
    <td width="50%"><img src="src/assets/art/scene-siege.webp" alt="A siege at a castle wall"><br><sub><b>Sieges</b>: the land goes to whoever holds the field</sub></td>
    <td width="50%"><img src="src/assets/art/side-picker.webp" alt="Six crown banners at the Heartstone crater"><br><sub><b>Six crowns</b>: choose the kingdom you fight for</sub></td>
  </tr>
</table>

## Trade, craft and live in it

Gather, fish and cook, craft in five workshops, enchant and upgrade your gear, then sell it at the auction house or
trade it hand to hand. Hire companions at the tavern, ride horses on long roads, and watch out at night.

<table>
  <tr>
    <td width="33%"><img src="src/assets/art/scene-auction.webp" alt="The auction house"><br><sub><b>Auction house</b></sub></td>
    <td width="33%"><img src="src/assets/art/district-market.webp" alt="A market street at dusk"><br><sub><b>Markets</b></sub></td>
    <td width="33%"><img src="src/assets/art/scene-tavern.webp" alt="A tavern with a warm fire"><br><sub><b>Taverns</b></sub></td>
  </tr>
</table>

## Free, for good

Thornvale is free for everyone, with no paywalls. It runs in any modern browser and installs as an app on your phone
or desktop. Updates ship often, each one with patch notes: see the in-game **What's new** window or
[CHANGELOG.md](CHANGELOG.md). It is in active development, and numbers are still being tuned.

**[Play now at thornvale.pages.dev](https://thornvale.pages.dev)**

---

## For developers

| Part | Tech |
| --- | --- |
| Client | Svelte 5 + TypeScript, Vite, plain CSS, installable PWA |
| Backend | Supabase: Postgres (every game rule is a SQL function), Auth, Realtime |
| Hosting | Cloudflare Pages, players' site from `release`, testers' site from `main` ([docs/RELEASES.md](docs/RELEASES.md)) |

The browser never writes game tables directly: every action is a Postgres function in `supabase/migrations/` that
checks the rules on the server. Setup, local running, tests, release steps and translations are in
**[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)**.

<p align="center"><sub>Paintings: the Thornvale art set, in <code>src/assets/art/</code>.</sub></p>
