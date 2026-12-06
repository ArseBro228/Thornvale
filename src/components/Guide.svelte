<script lang="ts">
  // "How to play" guide. Numbers here mirror the server rules in
  // supabase/migrations/0001_stage1.sql (char_stats, finish_hunt, attack_boss):
  // keep them in sync when balance changes.
  let { onclose }: { onclose: () => void } = $props();
</script>

<div class="backdrop" role="presentation" onclick={onclose}>
  <div
    class="panel modal"
    role="dialog"
    aria-label="How to play"
    tabindex="-1"
    onclick={(e) => e.stopPropagation()}
    onkeydown={(e) => e.key === 'Escape' && onclose()}
  >
    <div class="spread head">
      <h1>How to play</h1>
      <button onclick={onclose} aria-label="Close guide">✕</button>
    </div>

    <section>
      <h2>The basics</h2>
      <ul>
        <li><strong>Hunt</strong> in a zone from the Adventure tab. A hunt takes 10 to 25 seconds, then you fight one monster automatically.</li>
        <li>Winning gives <strong>XP</strong>, <strong>gold</strong> and sometimes <strong>gear</strong>. Your Journal shows every fight.</li>
        <li>Each level gives <strong>5 stat points</strong> and fully heals you. The level cap is 20 for now.</li>
        <li><strong>HP</strong> refills on its own: from empty to full in about 2 minutes.</li>
        <li>If a monster beats you, you drop <strong>10% of your gold</strong> and must rest until you have HP again.</li>
        <li>New zones open at levels 4, 8 and 13. Tougher zones give more XP, gold and better loot.</li>
      </ul>
    </section>

    <section>
      <h2>Stats</h2>
      <p class="muted small">Spend points on the Hero tab with the + buttons. Points cannot be taken back yet, so plan your build.</p>
      <table>
        <tbody>
          <tr>
            <th>Strength</th>
            <td><strong>Warden's main stat:</strong> +2 attack per point. Wardens also get +1 armor for every 3 Strength.</td>
          </tr>
          <tr>
            <th>Agility</th>
            <td>
              <strong>Ranger's main stat:</strong> +2 attack per point. For <em>every</em> class: +0.5% critical hit chance
              (crits deal double damage, max 40%) and +0.3% dodge chance (max 25%).
            </td>
          </tr>
          <tr>
            <th>Intellect</th>
            <td><strong>Arcanist's main stat:</strong> +2.4 attack per point, the most attack of any stat.</td>
          </tr>
          <tr>
            <th>Vitality</th>
            <td>For every class: +8 max HP and +1 armor for every 2 points. Armor lowers the damage you take.</td>
          </tr>
        </tbody>
      </table>
      <p class="small">
        Only your class's main stat (marked ★) raises attack. Other stats still help through crits, dodge, HP and armor.
      </p>
    </section>

    <section>
      <h2>Suggested builds</h2>
      <ul>
        <li><strong>Warden:</strong> mostly Strength, with Vitality every few levels. You hit hard and are the hardest to kill.</li>
        <li><strong>Arcanist:</strong> mostly Intellect for big hits, plus some Vitality, because you start with the least HP.</li>
        <li><strong>Ranger:</strong> mostly Agility. It gives attack, crits and dodge all at once. Add Vitality if you die often.</li>
        <li><strong>Safe rule:</strong> about 3 or 4 points in your ★ stat and 1 or 2 in Vitality each level.</li>
      </ul>
    </section>

    <section>
      <h2>Paths and perks</h2>
      <ul>
        <li>At <strong>level 5</strong>, open the Perks tab and choose one of three <strong>paths</strong> (subclasses) for your class.</li>
        <li>From level 5 on, every level gives <strong>1 perk point</strong>, so you have 16 by level 20.</li>
        <li>Each path has 7 perks in 4 tiers. Tier 2 needs level 10 and 3 points spent, tier 3 needs level 15 and 6 points, and the capstone needs level 20 and 10 points.</li>
        <li>The tree has 17 ranks but you only get 16 points, so you can't take everything.</li>
        <li>Resetting your path and perks costs 25 gold per level.</li>
      </ul>
      <table>
        <tbody>
          <tr><th>Warden</th><td><strong>Bulwark</strong> (armor, HP, weakens foes) · <strong>Thornguard</strong> (reflects damage back) · <strong>Warbringer</strong> (big hits, cleaves, boss damage)</td></tr>
          <tr><th>Arcanist</th><td><strong>Emberwright</strong> (huge first hits and crits) · <strong>Hexweaver</strong> (curses, life drain, gold) · <strong>Rootcaller</strong> (living vines, loot, faster hunts)</td></tr>
          <tr><th>Ranger</th><td><strong>Sharpshooter</strong> (crit chance and crit damage) · <strong>Shadowstalker</strong> (dodge, double strikes, gold) · <strong>Beastmaster</strong> (wolf companion, faster hunts, XP)</td></tr>
        </tbody>
      </table>
    </section>

    <section>
      <h2>Auto-battle</h2>
      <ul>
        <li>Unlocks after <strong>50 monster kills</strong>. Your progress shows at the top of the Adventure tab.</li>
        <li>Pick a zone and press Start. A new hunt begins as soon as the last one ends.</li>
        <li>If your HP drops below 35%, you rest until it's back, then keep going.</li>
        <li>It only runs while the game is open. "Give up" or Stop turns it off.</li>
      </ul>
    </section>

    <section>
      <h2>Gear</h2>
      <ul>
        <li>You have three slots: <strong>weapon</strong> (attack), <strong>armor</strong> (armor and HP) and <strong>trinket</strong> (stats).</li>
        <li>Rarity goes <span class="common">common</span>, <span class="uncommon">uncommon</span>, <span class="rare">rare</span>, <span class="epic">epic</span>.</li>
        <li>Some items need a minimum level. Sell gear you don't use for gold.</li>
        <li>Bonus stats on gear count the same as stat points, so a Strength trinket helps a Warden's attack.</li>
      </ul>
    </section>

    <section>
      <h2>The Briar King (world boss)</h2>
      <ul>
        <li>Every player fights the same boss. Open the World boss tab from <strong>level 3</strong>.</li>
        <li>You can strike once every <strong>30 seconds</strong>. A strike deals about 3× your attack. The king hits back, but it never kills you.</li>
        <li>When it falls, everyone who hit it gets XP and gold based on their share of the damage.</li>
        <li>The top damage dealer always gets an <span class="epic">epic</span> item, and everyone else has a 25% chance of one.</li>
        <li>It then regrows with 15% more HP, so it takes the whole valley working together.</li>
      </ul>
    </section>

    <section>
      <h2>Your account</h2>
      <p class="small">
        Guest heroes live in this browser only. To keep your hero and play on another device, add your email on the Hero tab.
      </p>
    </section>

    <button class="primary" onclick={onclose}>Got it</button>
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.65); display: grid; place-items: center; z-index: 25; padding: 1rem; }
  .modal { max-width: 620px; width: 100%; max-height: 88vh; overflow: auto; }
  .head { position: sticky; top: -1rem; background: var(--panel); padding-top: 0.25rem; }
  .head button { min-height: 34px; padding: 0 0.7rem; }
  section { margin: 1rem 0; }
  ul { padding-left: 1.2rem; margin: 0.3rem 0; }
  li { margin: 0.25rem 0; }
  table { border-collapse: collapse; width: 100%; font-size: 0.95rem; }
  th { text-align: left; vertical-align: top; padding: 0.4rem 0.75rem 0.4rem 0; color: var(--accent); white-space: nowrap; }
  td { padding: 0.4rem 0; border-bottom: 1px solid var(--line); }
  tr:first-child td { border-top: 1px solid var(--line); }
</style>
