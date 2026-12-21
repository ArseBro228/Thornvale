<script lang="ts">
  import { confirm } from '../lib/ask.svelte';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import { allocate, atJunk, dismantle, equip, game, lockItem, resText, sell, sellMany } from '../lib/game.svelte';
  import { prefs } from '../lib/prefs.svelte';
  import { softUp } from '../lib/softcap';
  import SlotIcon from './SlotIcon.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { itemGlyph } from '../lib/icons';
  import Paperdoll from './Paperdoll.svelte';
  import NavIcon from './NavIcon.svelte';
  import HScroll from './HScroll.svelte';
  import ReqTag from './ReqTag.svelte';
  import Quiver from './Quiver.svelte';
  import { curseList } from '../lib/itemtext';
  import ItemTools from './ItemTools.svelte';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import ResourceBag from './ResourceBag.svelte';
  import AutoDismantle from './AutoDismantle.svelte';
  import { openSalvage } from '../lib/autosalv.svelte';
  import { dropItem } from '../lib/ground.svelte';
  import CompanionRoster from './CompanionRoster.svelte';
  import Proficiencies from './Proficiencies.svelte';
  import ProfStats from './ProfStats.svelte';
  import Keepsakes from './Keepsakes.svelte';
  import { raceName, loadRaces } from '../lib/races.svelte';
  import HeroPortrait from './HeroPortrait.svelte';
  import { sideOf, loadSides, sideChangeCost, SIDE_CHANGE_DAYS } from '../lib/sides.svelte';
  import { openWars, wars } from '../lib/wars.svelte';
  import WarBoard from './WarBoard.svelte';
  import SidePicker from './SidePicker.svelte';
  import { trData } from '../lib/i18n/index.svelte';
  import { modsText, CLASSES, DMG_INFO, className, DMG_TYPES, GRIP_TEXT, rarityName, gripKey, gearSpikes, handGrip, SLOTS, SLOT_LABEL, STAT_NAMES, STAT_BLURB, itemTier, tierFull, categoryText, missingReqs, describeBonus, toolPower, toolUpBonus, type BonusKey, type InventoryEntry, type StatId } from '../lib/types';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  // v0.13.8: subclass and specialization under the name.
  const ladderLine = $derived([game.roles.find((r) => r.id === c.role)?.name, game.subclasses.find((x) => x.id === c.subclass)?.name]
    .filter(Boolean).join(' · '));
  const equipped = $derived(me.inventory.filter((i) => i.equipped));
  const RARITY_RANK = { trash: 0, common: 1, uncommon: 2, rare: 3, epic: 4, legendary: 5, mythical: 6 } as const;
  const QUALITY_RANK = { crude: 0, normal: 1, fine: 2, superior: 3, masterwork: 4 } as const;
  const rarityOf = (e: InventoryEntry) => RARITY_RANK[e.rarity ?? e.item.rarity] ?? 1;
  const valueOf = (e: InventoryEntry) => e.value ?? e.item.value;
  const bag = $derived(me.inventory.filter((i) => !i.equipped));
  const bagInfo = $derived(me.bag ?? { used: bag.length, capacity: 0, from_str: 0 });
  const bagFull = $derived(bagInfo.capacity > 0 && bagInfo.used >= bagInfo.capacity);

  // Quick sell: tick items (or use a shortcut), then sell them all at once.
  // v0.9.2: only while standing at a Junk Dealer.
  const canSell = $derived(atJunk());
  let selecting = $state(false);
  let picked = $state<Set<number>>(new Set());
  const sellable = (e: InventoryEntry) => !e.locked;
  const pickedList = $derived(bag.filter((e) => picked.has(e.id) && sellable(e)));
  const pickedGold = $derived(pickedList.reduce((a, e) => a + valueOf(e), 0));
  function toggle(id: number) {
    const next = new Set(picked);
    if (next.has(id)) next.delete(id);
    else next.add(id);
    picked = next;
  }
  function pickWhere(fn: (e: InventoryEntry) => boolean) {
    picked = new Set(bag.filter((e) => sellable(e) && fn(e)).map((e) => e.id));
  }
  // v0.11.2: dismantle anywhere; the materials go to the Resource Bag.
  const canSalvage = (e: InventoryEntry) => !e.locked && Object.keys(e.salvage ?? {}).length > 0;
  const salvageList = $derived(pickedList.filter(canSalvage));
  const salvageSum = $derived.by(() => {
    const t: Record<string, number> = {};
    for (const e of salvageList) for (const [k, n] of Object.entries(e.salvage ?? {})) t[k] = (t[k] ?? 0) + n;
    return t;
  });
  async function dismantlePicked() {
    if (!salvageList.length) return;
    if (!await confirm(`Dismantle ${salvageList.length} item${salvageList.length === 1 ? '' : 's'} into ${resText(salvageSum)}?`)) return;
    if (await dismantle(salvageList.map((e) => e.id))) {
      picked = new Set();
      selecting = false;
    }
  }
  async function dismantleOne(e: InventoryEntry) {
    if (prefs.confirmDismantle && !await confirm(`Dismantle ${e.name ?? e.item.name} into ${resText(e.salvage)}?`)) return;
    void dismantle([e.id]);
  }
  // v0.11.4: drop on the ground where you stand; anyone here can pick it up for 30 minutes.
  async function dropOne(e: InventoryEntry) {
    const n = e.name ?? e.item.name;
    if (!await confirm(`Drop ${n} on the ground here? Anyone in this place can pick it up, and after 30 minutes it is gone for good.`)) return;
    void dropItem(e.id, n);
  }
  const inFight = $derived(!!me.battle && me.battle.status === 'active');
  async function sellPicked() {
    if (!pickedList.length) return;
    if (!await confirm(`Sell ${pickedList.length} item${pickedList.length === 1 ? '' : 's'} for ${pickedGold} gold?`)) return;
    if (await sellMany(pickedList.map((e) => e.id))) {
      picked = new Set();
      selecting = false;
    }
  }

  // v0.6.8: the Hero tab in three views, and a bag you can filter instead of scroll.
  // v0.22.20: five views on one row (Professions used to hide behind a second row under Stats).
  type View = 'gear' | 'stats' | 'prof' | 'materials' | 'companions';
  const VIEW_IDS: View[] = ['gear', 'stats', 'prof', 'materials', 'companions'];
  function savedView(): View {
    const v = localStorage.getItem('tv-hero-view') as View | null;
    if (v === 'stats' && localStorage.getItem('tv-stat-tab') === 'prof') return 'prof';
    return v && VIEW_IDS.includes(v) ? v : 'gear';
  }
  let view = $state<View>(savedView());
  $effect(() => {
    localStorage.setItem('tv-hero-view', view);
    localStorage.removeItem('tv-stat-tab');
  });
  // v0.18.2: the status line's bag warnings open the right view.
  $effect(() => {
    const v = game.heroView as View | null;
    if (!v) return;
    view = v;
    game.heroView = null;
  });
  let usableOnly = $state(false);
  let openId = $state<number | null>(null);
  const usable = (e: InventoryEntry) => e.item.min_level <= c.level && missingReqs(e.item, me.stats, me.profs).length === 0 && e.item.slot !== 'tome';
  // v0.9.9: shared toolbar: category, type, search and sort ('By category' groups the list).
  const bagView = new ItemView<InventoryEntry>('bag', fromEntry, (e) => SLOT_LABEL[e.item.slot] ?? e.item.slot, 'newest');
  const groups = $derived(bagView.apply(bag.filter((e) => !usableOnly || usable(e)), game.weaponTypes));
  const shownCount = $derived(groups.reduce((a, g) => a + g.items.length, 0));
  async function sellOne(e: InventoryEntry) {
    if (prefs.confirmSell && !await confirm(`Sell ${e.name ?? e.item.name} for ${valueOf(e)} gold?`)) return;
    void sell(e.id);
  }
  /** The one-line summary in the compact bag: the item's main numbers. */
  function brief(e: InventoryEntry): string {
    const t = e.item, q = e.quality_mult ?? 1;
    const parts: string[] = [];
    if (t.atk) parts.push(`${Math.round(t.atk * q)} atk`);
    if (t.def) parts.push(`${Math.round(t.def * q)} armor`);
    for (const [k, v] of Object.entries(t.mods ?? {})) {
      const n = Math.round(Number(v) * q * 100);
      if (k.startsWith('ally')) parts.push(k.endsWith('hp') ? __t('+{0}% companion HP', [n]) : __t('+{0}% companion damage', [n]));
      else parts.push(k.endsWith('hp') ? __t('+{0}% summon HP', [n]) : __t('+{0}% summon damage', [n]));
    }
    if (t.spell_power) parts.push(`+${Math.round(Number(t.spell_power) * q * 100)}% spell`);
    if (t.capacity) parts.push(`+${Math.round(t.capacity * q)} slots`);
    if (t.res_capacity) parts.push(`+${Math.round(t.res_capacity * q).toLocaleString()} res.`);
    if (t.mount_speed) parts.push(`+${Math.round(Number(t.mount_speed) * 100)}% speed`);
    const nb = Object.keys(e.bonus ?? {}).length;
    if (nb) parts.push(`${nb} bonus${nb > 1 ? 'es' : ''}`);
    return parts.join(' · ');
  }

  const statIds: StatId[] = ['str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve'];
  // v0.13.6: the attribute your weapon strikes with, and the soft cap.
  const scaleStat = $derived(({ str: 'str', dex: 'dex', int: 'intellect' } as Record<string, StatId>)[me.stats.scale ?? '']);
  const cap = $derived(me.stats.cap ?? 0);
  const p1 = (x: number | undefined) => `${Math.round((x ?? 0) * 1000) / 10}%`;
  const newSheet = $derived(me.stats.cap !== undefined);
  // v0.8.9: attack and armor straight from worn, unbroken gear (before perk percentages).
  const gearSum = (k: 'atk' | 'def') =>
    equipped
      .filter((e) => e.durability === null || e.durability > 0)
      .reduce((a, e) => a + Math.round((e.item[k] ?? 0) * (e.quality_mult ?? 1)) + Number(e.bonus?.[k] ?? 0), 0);
  const gearAtk = $derived(Math.min(me.stats.atk, gearSum('atk')));
  const gearDef = $derived(Math.min(me.stats.def, gearSum('def')));

  // Lifetime combat numbers, summed over every monster.
  const totals = $derived(
    Object.values(me.records).reduce(
      (a, r) => ({
        fights: a.fights + r.fights,
        kills: a.kills + r.kills,
        deaths: a.deaths + r.deaths,
        dealt: a.dealt + r.dmg_dealt,
        taken: a.taken + r.dmg_taken,
        crits: a.crits + r.crits,
        best: Math.max(a.best, r.best_hit),
      }),
      { fights: 0, kills: 0, deaths: 0, dealt: 0, taken: 0, crits: 0, best: 0 },
    ),
  );

  const sg = (n: number) => (n < 0 ? `−${Math.abs(n)}` : `+${n}`);
  /** Base stats after quality, then the rolled bonus attributes. */
  function baseStats(e: InventoryEntry): string {
    const t = e.item, q = e.quality_mult ?? 1;
    const parts: string[] = [];
    if (t.atk) parts.push(`${sg(Math.round(t.atk * q))} attack`);
    if (t.def) parts.push(`${sg(Math.round(t.def * q))} armor`);
    for (const s of statIds) if (t[s]) parts.push(`${sg(Math.round(t[s] * q))} ${STAT_NAMES[s]}`);
    if (t.speed) parts.push(`${sg(Number(t.speed))} attack speed`);
    parts.push(...modsText(t.mods, q));
    if (t.spell_power) parts.push(`+${Math.round(Number(t.spell_power) * q * 100)}% spell damage`);
    if (t.slot === 'arrows') parts.push(`${e.durability ?? t.ammo ?? 0} arrows left${t.atk_type ? `, ${t.atk_type} damage` : ''}`);
    if (t.capacity) parts.push(`+${Math.round(t.capacity * q)} bag slots`);
    if (t.res_capacity) parts.push(`+${Math.round(t.res_capacity * q).toLocaleString()} resource capacity`);
    if (t.mount_speed) parts.push(`+${Math.round(Number(t.mount_speed) * 100)}% travel speed`);
    if (t.slot === 'belt') {
      const up = e.upgrade ?? Number(e.name?.match(/ \+(\d+)$/)?.[1] ?? 0);
      const legend = ['epic', 'legendary', 'mythical'].includes(e.rarity ?? t.rarity) ? 1 : 0;
      parts.push(`${(t.belt_uses ?? 0) + Math.floor(up / 2) + legend} uses per fight`);
      parts.push(`carries ${Math.round((t.belt_carry ?? 0) * q) + 4 * up} of each consumable`);
    }
    return parts.join(', ');
  }
  const bonusList = (e: InventoryEntry) =>
    Object.entries(e.bonus ?? {}).map(([k, v]) => describeBonus(k as BonusKey, Number(v)));
  const broken = (e: InventoryEntry) => e.durability !== null && e.durability <= 0;
  const totalRepair = $derived(me.inventory.reduce((a, e) => a + (e.repair_cost ?? 0), 0));
  const sh = $derived(me.sheet);
  void loadRaces();
  void loadSides();
  let sideOpen = $state(false);
  const mySide = $derived(sideOf(game.me?.character.side));
  const sideWait = $derived.by(() => {
    const at = game.me?.character.side_since;
    if (!at) return 0;
    return Math.max(0, Math.ceil((new Date(at).getTime() + SIDE_CHANGE_DAYS * 86400e3 - Date.now()) / 86400e3));
  });
  // plural() answers "5 points" in the player's language; the counter draws the number itself.
  const wordOf = (counted: string) => counted.slice(counted.indexOf(' ') + 1);
  /** The Smith upgrade level: sent as `upgrade` where the server has it, else read from the "+N" at the end of the name. */
  function upLevel(e: InventoryEntry): number {
    return e.upgrade ?? Number(/\+(\d+)$/.exec(e.name ?? '')?.[1] ?? 0);
  }
</script>

<div class="stack hero-root">
  <!-- v0.22.20: one compact row. On phones only the open view spells out its name; the others are icons. -->
  <div class="views">
    <HScroll role="tablist" label="Hero">
      <button role="tab" aria-selected={view === 'gear'} class:active={view === 'gear'} title="Gear &amp; bag" onclick={() => (view = 'gear')}>
        <NavIcon name="bag" size={20} /><span class="vl wide">Gear &amp; bag</span><span class="vl narrow">Gear</span><span class="cnt" class:full={bagFull}>{bagInfo.used}{bagInfo.capacity ? `/${bagInfo.capacity}` : ''}</span>
      </button>
      <button role="tab" aria-selected={view === 'stats'} class:active={view === 'stats'} title="Stats" onclick={() => (view = 'stats')}>
        <NavIcon name="swords" size={20} /><span class="vl">Stats</span>{#if c.stat_points > 0}<span class="pts" title="Attribute points to spend">{c.stat_points}</span>{:else if (me.relics ?? []).some((r) => !r.used_at)}<span class="dot"></span>{/if}
      </button>
      <button role="tab" aria-selected={view === 'prof'} class:active={view === 'prof'} title="Professions" onclick={() => (view = 'prof')}>
        <NavIcon name="pick" size={20} /><span class="vl">Professions</span>
      </button>
      <button role="tab" aria-selected={view === 'materials'} class:active={view === 'materials'} title="Materials" onclick={() => (view = 'materials')}>
        <NavIcon name="box" size={20} /><span class="vl">Materials</span>
      </button>
      <button role="tab" aria-selected={view === 'companions'} class:active={view === 'companions'} title="Companions" onclick={() => (view = 'companions')}>
        <NavIcon name="paw" size={20} /><span class="vl">Companions</span>
      </button>
    </HScroll>
  </div>

  {#if view === 'stats'}
  <div class="panel stack">
    <div class="spread">
      <span class="hp-who"><HeroPortrait {c} size={56} /><h2>{c.name}</h2></span>
      <span class="muted">Level {c.level}{" "}{#if c.race}{raceName(c.race)}{" "}{/if}{className(c.class)}{#if ladderLine} · {ladderLine}{/if}</span>
    </div>
    <!-- v0.22.20: the points you have not spent, always in sight while you go down the list. -->
    <div class="points" class:have={c.stat_points > 0} role="status">
      <span class="pn">{c.stat_points}</span>
      <span class="pt">
        <strong>{wordOf(plural(c.stat_points, 'attribute point to spend', 'attribute points to spend'))}</strong>
        {#if c.stat_points > 0}<span class="small tuck one">Press + on an attribute. Spent points stay: only your class trainer in a city can reset them.</span>
        {:else}<span class="small muted">You get 5 more with every level.</span>{/if}
      </span>
    </div>
    {#if mySide}
      <div class="sideline" style="--c:{mySide.color}">
        <span class="sidetext"><span class="crest">{mySide.crest}</span> <strong>{trData(mySide.name)}</strong>
          <span class="muted small tuck one">· <span class="good">＋ {trData(mySide.advantage)}</span> <span class="bad">－ {trData(mySide.drawback)}</span></span></span>
        <button class="small" disabled={sideWait > 0} title={sideWait > 0 ? `You can change sides again in ${sideWait} days` : `Costs ${sideChangeCost(c.level).toLocaleString()} gold`}
          onclick={() => (sideOpen = true)}>Change side</button>
        <button class="small" onclick={openWars} title="Every front, its war meter and war contracts">⚔ War board</button>
      </div>
    {/if}
    {#if sideOpen}<SidePicker mode="change" onclose={() => (sideOpen = false)} />{/if}
    {#if wars.open}<WarBoard />{/if}
    <div class="attrs">
      {#each statIds.filter((x) => newSheet || !['dex', 'spirit', 'resolve'].includes(x)) as s (s)}
        {@const own = c[s] ?? 0}
        {@const tot = me.stats[s] ?? own}
        {@const gb = tot - own}
        <div class="attr" class:main={scaleStat === s}>
          <div class="stat">
            <span class="sl">{STAT_NAMES[s]}{scaleStat === s ? ' ⚔' : ''}{c.class && CLASSES[c.class].primary === s ? ' ★' : ''}:</span>
            <span class="sv">
              <strong class="base" title="Your own points">{own}</strong>
              {#if gb !== 0}<span class="gb" class:neg={gb < 0} title="From equipped items, the skill tree, your race and your side">({gb > 0 ? '+' : '−'}{Math.abs(gb)} bonus)</span>{/if}
              {#if gb !== 0}<span class="tot" title="Total">= {tot}</span>{/if}
              {#if cap && tot > cap}<span class="over" title="Points above {cap} count at half value at your level">over the cap</span>{/if}
            </span>
            {#if c.stat_points > 0}
              <button aria-label="Add a point to {STAT_NAMES[s]}" disabled={game.busy} onclick={() => allocate(s)}>+</button>
              {#if c.stat_points >= 10}
                <button aria-label="Add 10 points to {STAT_NAMES[s]}" disabled={game.busy} onclick={() => allocate(s, 10)}>+10</button>
              {/if}
            {/if}
          </div>
          {#if newSheet}<div class="small muted blurb tuck">{STAT_BLURB[s]}</div>{/if}
        </div>
      {/each}
    </div>
    {#if newSheet}
      <p class="small muted legend tuck">⚔ marks the attribute your weapon in hand strikes with{c.class ? ", ★ your class's usual main attribute" : ''}. The big number is your own points; <span class="gb">(+N bonus)</span> is what worn gear, the skill tree, your race and your side add (broken gear adds nothing). Past <strong>{cap}</strong> (20 + 4 per level) a point counts half for everything but health, mana and bag slots, so spreading points pays.</p>
    {:else}
      <p class="small muted legend"><strong>Base</strong> is what you put in with level-up points. <span class="gb">(+N from equipment)</span> is what your worn gear adds (broken gear adds nothing).</p>
    {/if}
    <div class="grid two">
      <div class="stat"><span class="sl">Attack:</span><span class="sv"><strong class="base">{me.stats.atk - gearAtk}</strong>{#if gearAtk}<span class="gb">(+{gearAtk} from equipment)</span>{/if}</span></div>
      <div class="stat"><span class="sl">Armor:</span><span class="sv"><strong class="base">{me.stats.def - gearDef}</strong>{#if gearDef}<span class="gb">(+{gearDef} from equipment)</span>{/if}</span></div>
    </div>
    {#if newSheet}
      <div class="sheet small">
        <div><span>Attack</span><b>{me.stats.atk}</b></div>
        <div title="What magic skills strike with"><span>Spell attack</span><b>{me.stats.matk}</b></div>
        <div><span>Max HP</span><b>{me.stats.max_hp}</b></div>
        <div><span>Mana</span><b>{me.max_mana}</b></div>
        <div><span>Armor</span><b>{me.stats.def}</b></div>
        <div title="Chance to halve a physical blow, with a shield in hand"><span>Block</span><b>{p1(me.stats.block)}</b></div>
        <div><span>Crit chance</span><b>{p1(me.stats.crit)}</b></div>
        <div title="A critical hit deals this many times the damage of a normal one (base ×2.00, more from the skill tree, masteries, enchantments and your Class Master)"><span>Crit damage</span><b>×{(sh?.crit_mult ?? 2 + (me.perk_effects?.crit_dmg ?? 0)).toFixed(2)}</b></div>
        <div title="Takes from the chance that an evasive monster slips your hit"><span>Accuracy</span><b>{p1(me.stats.acc)}</b></div>
        <div><span>Dodge</span><b>{p1(me.stats.dodge)}</b></div>
        <div><span>Attack speed</span><b>{me.stats.speed.toFixed(2)}</b></div>
        <div><span>Double strike</span><b>{p1(me.stats.double)}</b></div>
        <div title="Share of a monster's physical resistance your hits ignore"><span>Armor penetration</span><b>{p1(me.stats.pen)}</b></div>
        <div title="Share of a monster's magic resistance your spells ignore (from gear)"><span>Spell penetration</span><b>{p1(me.stats.spen)}</b></div>
        <div title="Weakens bleeding, burning, poison and roars on you; chance to shake off seals and dazes"><span>Tenacity</span><b>{p1(me.stats.tenacity)}</b></div>
        <div title="Health back each turn of a fight"><span>HP recovery</span><b>{p1(me.stats.regen)}/turn</b></div>
        <div title="Mana back each turn of a fight"><span>Mana recovery</span><b>{p1(me.stats.mregen)}/turn</b></div>
        <div title="Makes your own healing and shield skills stronger"><span>Healing power</span><b>+{p1(me.stats.heal_pow)}</b></div>
        {#if sh}
          <div title="Added to the damage of magic abilities, on top of Spell attack"><span>Spell damage</span><b>+{p1(sh.spell_dmg)}</b></div>
          <div title="Added to the damage of physical skills"><span>Skill damage</span><b>+{p1(sh.skill_dmg)}</b></div>
          <div title="Shortens the cooldown of magic abilities. Global reduction is already counted in."><span>Magic cooldowns</span><b>−{p1(softUp(sh.cdr + sh.cdr_magic, 0.5))}</b></div>
          <div title="Shortens the cooldown of physical skills. Global reduction is already counted in."><span>Skill cooldowns</span><b>−{p1(softUp(sh.cdr + sh.cdr_skill, 0.5))}</b></div>
          <div title="Shortens every cooldown, magic and skill alike"><span>Global cooldowns</span><b>−{p1(softUp(sh.cdr, 0.5))}</b></div>
        {/if}
        <div title="How much sooner Auto-Battle finds the next monster (also your walking speed). Past 40% it grows more slowly."><span>Auto-Battle speed</span><b>+{p1(me.perk_effects?.hunt_speed ?? 0)}</b></div>
        <div><span>Kills</span><b>{c.kills}</b></div>
      </div>
      {#if sh}<p class="small muted tuck">Cooldown reduction tops out at 50% and never takes a cooldown below 1 turn; a part of a turn is rolled each time (a 4-turn skill at −10% comes back in 3 turns 4 times out of 10). Spell and skill damage, cooldowns and Auto-Battle speed are trained at your Class Master in the Hall of Masters.</p>{/if}
    {:else}
      <p class="small muted">
        Attack {me.stats.atk} · Armor {me.stats.def} · Max HP {me.stats.max_hp} · Crit {Math.round(me.stats.crit * 100)}% ·
        Dodge {Math.round(me.stats.dodge * 100)}% · Attack speed {me.stats.speed.toFixed(2)} · Double strike {Math.round((me.stats.double ?? 0) * 100)}%{me.max_mana ? ` · Mana ${me.max_mana}` : ''} · Kills {c.kills}
      </p>
    {/if}
    {#if me.prof_combat && (me.prof_combat.atk_pct || me.prof_combat.spell_pct || me.prof_combat.def_pct)}
      {@const pc = me.prof_combat}
      <p class="small">⚔ Proficiency bonuses (already in the numbers above): {[pc.atk_pct ? `+${Math.round(pc.atk_pct * 1000) / 10}% attack` : '', pc.spell_pct ? `+${Math.round(pc.spell_pct * 1000) / 10}% spell damage` : '', pc.def_pct ? `+${Math.round(pc.def_pct * 1000) / 10}% armor` : ''].filter(Boolean).join(', ')}.</p>
    {/if}
    {#if me.gear}
      <p class="small grip">
        <strong>{GRIP_TEXT[gripKey(me)] ?? me.gear.grip}</strong>{me.gear.atk_type !== 'physical' ? ` · ${me.gear.atk_type} attacks` : ''}{me.gear.spell_bonus ? ` · spells +${Math.round(me.gear.spell_bonus * 100)}% from gear` : ''}{me.gear.pierce ? ` · ignores ${Math.round(me.gear.pierce * 100)}% of physical resistance` : ''}{me.gear.stun ? ` · ${Math.round(me.gear.stun * 100)}% stun` : ''}{me.gear.arrows !== null && me.gear.arrows !== undefined ? ` · ${me.gear.arrows} arrows` : ''}
      </p>
    {/if}
    {#if (me.perk_effects?.thorns ?? 0) > 0 || gearSpikes(me) > 0}
      {@const tp = me.perk_effects?.thorns ?? 0}
      {@const sp = gearSpikes(me)}
      <p class="small">✶ Reflect <strong>{Math.round((tp + sp) * 1000) / 10}%</strong> of the damage you take <span class="muted">({tp ? `${Math.round(tp * 1000) / 10}% thorns from the tree` : ''}{tp && sp ? ', ' : ''}{sp ? `${Math.round(sp * 1000) / 10}% spikes from shields` : ''})</span></p>
    {/if}
    {#if me.stats.res}
      <div class="res" aria-label="Resistances">
        {#each DMG_TYPES as t (t)}
          {@const v = me.stats.res[t] ?? 0}
          <div class="r" style="--c:{DMG_INFO[t].color}" title={t === 'physical' ? `Physical resistance from ${me.stats.def} armor at level ${c.level}` : `${DMG_INFO[t].name} resistance`}>
            <span class="ic">{DMG_INFO[t].icon}</span>
            <span class="small">{DMG_INFO[t].name}</span>
            <strong>{Math.round(v * 100)}%</strong>
          </div>
        {/each}
      </div>
      <p class="muted small tuck">Resistances: <strong>Physical</strong> comes from your armor (gear armor, 1 per 2 Vitality, 1 per 4 Strength, armor nodes of the skill tree): armor ÷ (armor + 40 + 8 × level), slower past 60%. Resolve raises fire, frost, lightning, shadow and arcane; Vitality raises poison. Gear and your race can add more; past 75% a resistance rises slowly and never reaches 100%.</p>
    {/if}
  </div>

  <Keepsakes />

  <div class="panel">
    <h3>Combat record</h3>
    <p class="small">
      Fights {totals.fights} · Won {totals.kills} · Lost {totals.deaths} · Damage dealt {totals.dealt.toLocaleString()} ·
      Damage taken {totals.taken.toLocaleString()} · Crits {totals.crits} · Best hit {totals.best}
    </p>
    <p class="muted small">Per-monster records are on the Adventure tab. Counted from v0.1.3.</p>
  </div>

  {/if}
  {#if view === 'prof'}
  <ProfStats />
  <Proficiencies />
  {/if}

  {#snippet itemInfo(e: InventoryEntry)}
    <div class="grow">
      <span class={e.rarity ?? e.item.rarity} class:ench={e.enchanted}>{e.enchanted ? '✦ ' : ''}{e.name ?? e.item.name}</span>
      <span class="muted small">{rarityName(e.rarity ?? e.item.rarity)} · <span class="tier" title="An item's tier comes from its level: {tierFull(itemTier(e.item))}">Tier {itemTier(e.item)}</span> · lv {e.item.min_level}</span>
      {#if !e.equipped && e.item.slot !== 'tome'}<ReqTag item={e.item} />{/if}
      {#if categoryText(e.item, game.weaponTypes)}<div class="small cat">{categoryText(e.item, game.weaponTypes)}</div>{/if}
      <div class="muted small">{baseStats(e)}</div>
      {#if e.item.tool_kind}{@const up = upLevel(e)}<div class="small" title="Power multiplies what the tool's tier gives: quality and Smith upgrades raise it. Rarity adds the work lines below."><span class="muted">Tool power</span> ×{toolPower(e.quality, up).toFixed(2)} <span class="muted">({e.quality ?? 'normal'} quality{#if up > 0}, +{up} upgrades +{Math.round(toolUpBonus(up) * 100)}%{/if})</span></div>{/if}
      {#each bonusList(e) as b (b)}<div class="small bonus">{b}</div>{/each}
      {#if e.curse}<div class="small cursed" title={e.curse.blurb}>☠ {e.curse.name}: {curseList(e).join(', ')}. Lift it at the Enhancement Center ({e.curse_lift?.toLocaleString()}g).</div>{/if}
      {#if e.max_durability && e.item.slot !== 'arrows'}
        <div class="small" class:bad={broken(e)} class:muted={!broken(e)}>
          Durability {e.durability}/{e.max_durability}{broken(e) ? ' · broken, gives nothing' : ''}
        </div>
      {/if}
      {#if !e.equipped && Object.keys(e.salvage ?? {}).length}<div class="small muted">🔨 Dismantles into {resText(e.salvage)}</div>{/if}
      {#if e.item.flavor && prefs.flavor}<div class="muted small"><em>{e.item.flavor}</em></div>{/if}
    </div>
  {/snippet}

  {#if view === 'gear'}
  <div class="panel">
    <div class="spread">
      <h3>Equipped</h3>
      {#if totalRepair > 0}
        <span class="small muted" title="Walk to the Enhancement Center in a city to repair">Repairs at the Enhancement Center: {totalRepair}g</span>
      {/if}
    </div>
    <Paperdoll info={itemInfo} />
    {#if (me.quiver?.length ?? 0) > 0 || me.gear?.grip === 'bow' || me.gear?.grip === 'bow_empty'}<Quiver />{/if}
  </div>


  <div class="panel">
    <div class="spread wrap">
      <h3 class:bad={bagFull}>Bag ({bagInfo.used}{bagInfo.capacity ? `/${bagInfo.capacity}` : ''})</h3>
      <div class="row">
        <button class="small" onclick={() => (game.pouchOpen = true)} title="Consumables you carry (key P)">🧪 Consumables</button>
        {#if bag.length}
          <button class="small" onclick={() => { selecting = !selecting; picked = new Set(); }} title="Tick several items, then sell or dismantle them together">{selecting ? 'Cancel' : canSell ? 'Quick sell / dismantle' : 'Quick dismantle'}</button>
        {/if}
      </div>
    </div>
    <AutoDismantle />
    {#if bagFull && !me.auto_salvage?.on}
      <p class="small bad">Your bag is full: new loot is left behind. <button class="link small" onclick={openSalvage}>Turn on auto-dismantle</button> so junk never needs a slot.</p>
    {/if}
    {#if bagInfo.capacity}
      <p class="muted small">
        {bagFull && me.auto_salvage?.on ? 'Your bag is full: drops your auto-dismantle rules don\'t take are left behind. ' : ''}20 slots, +{bagInfo.from_str} from Strength (1 per 5){equipped.some((e) => e.item.slot === 'backpack') ? ', plus your backpack' : ', and a backpack adds more'}{me.mount ? `, plus +${me.mount.bag} from your ${me.mount.name}'s saddlebags` : ', and a horse in the Mount slot adds more'}. Equipped gear does not count.
      </p>
    {/if}
    {#if !canSell && bag.length}
      <p class="muted small tuck">🦝 Selling: only the <strong>Junk Dealer</strong> buys items, at the market of Hearthmoor or any guild city. Walk to him and sell from his stall or from here.</p>
    {/if}
    {#if selecting}
      <div class="quick stack">
        <div class="row small">
          <span class="muted">Select:</span>
          <button class="small" onclick={() => pickWhere((e) => rarityOf(e) === 0 && !e.enchanted)}>All junk</button>
          <button class="small" onclick={() => pickWhere((e) => rarityOf(e) <= 1 && !e.enchanted)}>Junk + common</button>
          <button class="small" onclick={() => pickWhere((e) => rarityOf(e) <= 2 && !e.enchanted)}>Up to uncommon</button>
          <button class="small" onclick={() => pickWhere((e) => e.quality === 'crude')}>All crude</button>
          <button class="small" onclick={() => pickWhere((e) => e.item.min_level <= c.level - 5 && rarityOf(e) <= 2 && !e.enchanted)}>Low level</button>
          <button class="small" onclick={() => pickWhere(() => true)}>Everything</button>
          <button class="small" onclick={() => (picked = new Set())}>None</button>
        </div>
        <div class="row">
          {#if canSell}
            <button class="primary" disabled={game.busy || !pickedList.length} onclick={sellPicked}>
              Sell {pickedList.length} for {pickedGold}g
            </button>
          {/if}
          <button disabled={game.busy || !salvageList.length} onclick={dismantlePicked} title="Take them apart into materials for your Resource Bag">
            🔨 Dismantle {salvageList.length}
          </button>
          <span class="muted small">Locked 🔒 items are never sold or dismantled.</span>
        </div>
        {#if salvageList.length}<p class="small muted salv">Dismantling gives {resText(salvageSum)}.</p>{/if}
      </div>
    {/if}
    {#if bag.length === 0}<p class="muted small">Nothing yet. Monsters drop gear. No two drops are quite the same.</p>
    {:else}
      <ItemTools view={bagView} items={bag} placeholder="Search the bag" />
      <label class="small usable"><input type="checkbox" bind:checked={usableOnly} /> Usable now</label>
      {#if shownCount === 0}<p class="muted small">Nothing here matches.</p>{/if}
    {/if}
    {#each groups as g (g.key)}
    {#if g.label}<h5 class="ghead">{g.label} <span class="muted">{g.items.length}</span></h5>{/if}
    {#each g.items as e (e.id)}
      {@const open = !prefs.compactBag || openId === e.id || selecting}
      {@const cant = !usable(e) && e.item.slot !== 'tome'}
      <div class="item" class:compact={!open} class:cant class:picked={selecting && picked.has(e.id)}>
        {#if selecting}
          <input type="checkbox" aria-label="Select {e.name ?? e.item.name}" disabled={e.locked} checked={picked.has(e.id)} onchange={() => toggle(e.id)} />
        {/if}
        <span class="slot" title={SLOT_LABEL[e.item.slot] ?? e.item.slot}><ItemIcon kind={itemGlyph(e.item, game.weaponTypes)} rarity={e.rarity ?? e.item.rarity} size={30} locked={cant} /></span>
        {#if open}
          {#if prefs.compactBag && !selecting}
            <button class="fold" onclick={() => (openId = null)} aria-label="Fold">▴</button>
          {/if}
          {@render itemInfo(e)}
        {:else}
          <button class="line grow" onclick={() => (openId = e.id)} aria-expanded="false">
            <span class={e.rarity ?? e.item.rarity} class:ench={e.enchanted}>{e.enchanted ? '✦ ' : ''}{e.name ?? e.item.name}</span>
            {#if cant}<ReqTag item={e.item} short />{/if}
            <span class="muted small">{brief(e)}</span>
          </button>
        {/if}
        <div class="row acts" class:full={open}>
          <button class="icon" title={e.locked ? 'Locked: cannot be sold, dismantled or dropped. Click to unlock.' : 'Lock so it cannot be sold, dismantled or dropped'} aria-label={e.locked ? 'Unlock' : 'Lock'} disabled={game.busy || e.locked === undefined} onclick={() => lockItem(e.id, !e.locked)}>{e.locked ? '🔒' : '🔓'}</button>
          {#if open && (e.item.slot === 'shield' || (e.item.slot === 'weapon' && handGrip(e.item, game.weaponTypes, !!me.gear?.titan) === 'one'))}
            <button disabled={game.busy || !usable(e)} title="Equip in your off hand" onclick={() => equip(e.id, 'hand2')}>Off hand</button>
            <button disabled={game.busy || !usable(e)} title="Equip in your main hand. Two shields, two grimoires, or a grimoire and a shield: no basic attack, skills only." onclick={() => equip(e.id, 'hand1')}>Main hand</button>
          {:else if cant}
            {#if open}<button class="nope" disabled title="You cannot wear this yet">🔒 Equip</button>{/if}
          {:else}
            <button disabled={game.busy || !usable(e)} title={e.item.slot === 'camp' ? __t('Into your Camp kit: out of the bag, working at your camp (sky window)') : undefined} onclick={() => equip(e.id)}>{e.item.slot === 'camp' ? __t('⛺ Pack') : 'Equip'}</button>
          {/if}
          {#if canSell}<button disabled={game.busy || e.locked} onclick={() => sellOne(e)}>Sell {valueOf(e)}g</button>{/if}
          {#if open && canSalvage(e)}<button disabled={game.busy || inFight} title="Dismantle into {resText(e.salvage)}" onclick={() => dismantleOne(e)}>🔨 Dismantle</button>{/if}
          {#if open && !e.locked}<button disabled={game.busy || inFight} title="Drop on the ground here (others can pick it up)" onclick={() => dropOne(e)}>⤓ Drop</button>{/if}
        </div>
      </div>
    {/each}
    {/each}
  </div>
  {/if}

  {#if view === 'materials'}<ResourceBag />{/if}
  {#if view === 'companions'}
    <div class="panel stack">
      <h3>Companions</h3>
      <p class="muted small">Hired at a tavern. Call them to your side or send them back from anywhere; training happens at a tavern.</p>
      <CompanionRoster />
    </div>
  {/if}
</div>

<style>
  .hp-who { display: flex; align-items: center; gap: 0.6rem; min-width: 0; }
  .sideline { display: flex; justify-content: space-between; align-items: center; gap: 0.5rem; flex-wrap: wrap; border-left: 3px solid var(--c); padding: 0.2rem 0 0.2rem 0.6rem; }
  .sidetext { min-width: 0; flex: 1 1 12rem; }
  .sideline .good { color: var(--good, #7fbf7f); }
  .sideline .bad { color: var(--bad, #d98a7a); }
  .cursed { color: #d0644f; }
  .bad { color: var(--bad); margin: 0; }
  .hero-root { --views-h: calc(40px + 0.6rem); }
  .views { position: sticky; top: 0; z-index: 2; background: var(--bg); padding: 0.3rem 0; }
  .views button { position: relative; flex: 1 1 auto; min-width: 0; display: flex; align-items: center; justify-content: center; gap: 0.4rem; white-space: nowrap; padding: 0 0.7rem; }
  .views .vl { min-width: 0; overflow: hidden; text-overflow: ellipsis; }
  .views .vl.narrow { display: none; }
  .views button.active { border-color: var(--accent); color: var(--accent); background: color-mix(in srgb, var(--accent) 12%, var(--panel-2)); }
  .views .cnt { font-size: max(0.8rem, var(--fs-min)); color: var(--muted); font-variant-numeric: tabular-nums; }
  .views .cnt.full { color: var(--bad); }
  .views .pts { min-width: 1.35rem; height: 1.35rem; padding: 0 0.3rem; border-radius: 999px; display: inline-grid; place-items: center; background: var(--good); color: #10200c;
    font-family: var(--font-body); font-size: max(0.8rem, var(--fs-min)); font-weight: 700; line-height: 1; font-variant-numeric: tabular-nums; }
  .dot { position: absolute; top: 4px; right: 4px; width: 8px; height: 8px; border-radius: 50%; background: var(--good); }
  @media (max-width: 860px) {
    /* The row sticks to the very top of the scrolling screen, covering the gap above it. */
    .hero-root { --views-h: calc(40px + 0.3rem); --hs-gap: 0.25rem; }
    .views { top: -0.75rem; margin-top: -0.75rem; padding-top: 0.75rem; }
    /* Only the open view spells out its name; the other four are icons, so all five are one tap away.
       If a long name still does not fit, the row slides and HScroll shows the arrow. */
    .views button { flex: 0 0 auto; min-width: 40px; padding: 0 0.5rem; }
    .views button.active { flex: 1 0 auto; padding: 0 0.55rem; }
    .views .vl.wide, .views button:not(.active) .vl { display: none; }
    .views button.active .vl.narrow { display: inline; }
    /* Room for that name: the bag count stays in the Bag heading (the tab keeps it in red when the bag is
       full), and the points badge leaves the Stats tab while the big counter under it is on screen. */
    .views .cnt:not(.full), .views button.active .pts { display: none; }
  }
  /* v0.22.20: unspent attribute points, in sight all the way down the list. */
  .points { position: sticky; top: var(--views-h); z-index: 1; display: flex; align-items: center; gap: 0.7rem; padding: 0.45rem 0.7rem; border-radius: 10px;
    border: 1px solid var(--line); background: var(--panel-2); }
  .points .pn { flex: none; min-width: 2.4rem; height: 2.4rem; padding: 0 0.4rem; border-radius: 999px; display: grid; place-items: center; font-family: var(--font-body);
    font-size: 1.35rem; font-weight: 700; font-variant-numeric: tabular-nums; color: var(--muted); border: 2px solid var(--line); }
  .points .pt { display: grid; gap: 0.1rem; min-width: 0; line-height: 1.3; }
  .points.have { border-color: var(--good); background: color-mix(in srgb, var(--good) 16%, var(--panel)); box-shadow: 0 4px 14px rgba(0, 0, 0, 0.35); }
  .points.have .pn { color: #10200c; background: var(--good); border-color: var(--good); }
  .points.have strong { color: var(--good); }
  .usable { white-space: nowrap; display: flex; gap: 0.3rem; align-items: center; }
  .item.compact { padding: 0.25rem 0; flex-wrap: nowrap; }
  .line.grow { min-width: 0; }
  .line { display: flex; align-items: baseline; gap: 0.5rem; text-align: left; background: none; border: none; padding: 0.3rem 0; min-width: 0; min-height: 36px; overflow: hidden; }
  .line > span:first-child { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; flex: 0 1 auto; }
  .line > :global(.req) { flex: none; align-self: center; }
  /* v0.22.20: gear you cannot wear yet is set apart by a red edge, a locked icon and a lock on its button. */
  .item.cant { box-shadow: inset 3px 0 0 var(--bad); padding-left: 0.55rem; background: linear-gradient(90deg, color-mix(in srgb, var(--bad) 9%, transparent), transparent 55%); }
  .item.cant .line > span:first-child, .item.cant :global(.grow > span:first-child) { opacity: 0.8; }
  .acts button.nope { border-style: dashed; border-color: color-mix(in srgb, var(--bad) 70%, var(--line)); color: #ffd9cf; opacity: 0.85; }
  .line > span.muted { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; flex: 1 1 0; min-width: 0; }
  .fold { min-width: 32px; min-height: 28px; padding: 0; order: 9; }
  .acts { flex-wrap: nowrap; }
  .acts.full { flex-wrap: wrap; }
  .acts button { white-space: nowrap; }
  @media (max-width: 520px) {
    .item.compact .acts button:not(.icon) { padding: 0 0.45rem; font-size: 0.8rem; }
    .item.compact .acts { gap: 0.25rem; }
    .item.compact .acts .icon { min-width: 34px; }
    .item.compact .line > span.muted { display: none; }
    /* v0.22.12: a long name takes two lines instead of ending in "…". */
    .item.compact .line { align-items: center; }
    .item.compact .line > span:first-child { white-space: normal; display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; line-clamp: 2; line-height: 1.2; overflow-wrap: anywhere; }
  }
  .grid { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.5rem; }
  .attrs { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.5rem; }
  .attr { display: grid; gap: 0.15rem; align-content: start; padding: 0.35rem 0.5rem; border: 1px solid var(--line); border-radius: 8px; background: var(--panel-2); }
  .attr.main { border-color: color-mix(in srgb, var(--accent) 55%, var(--line)); }
  .attr .blurb { line-height: 1.3; }
  .over { font-size: max(0.72rem, var(--fs-min)); color: var(--bad); border: 1px solid color-mix(in srgb, var(--bad) 50%, transparent); border-radius: 999px; padding: 0 0.4rem; margin-left: 0.3rem; }
  .sheet { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.25rem 0.9rem; }
  .sheet div { display: flex; justify-content: space-between; gap: 0.5rem; border-bottom: 1px dotted var(--line); padding: 0.1rem 0; }
  .sheet span { color: var(--muted); }
  @media (max-width: 700px) { .sheet { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
  @media (max-width: 520px) { .attrs { grid-template-columns: 1fr; } .sheet { grid-template-columns: 1fr; } }
  .stat { display: flex; align-items: center; gap: 0.5rem; background: var(--panel-2); border-radius: 8px; padding: 0.4rem 0.6rem; }
  .stat .sl { flex: none; }
  .stat .sv { flex: 1; display: flex; flex-wrap: wrap; align-items: baseline; gap: 0.35rem; font-variant-numeric: tabular-nums; }
  .base { font-size: 1.1rem; }
  .gb { color: var(--good); font-size: 0.85rem; }
  .gb.neg { color: var(--bad); }
  .tot { color: var(--muted); font-size: 0.8rem; margin-left: auto; }
  .legend { margin: 0.2rem 0 0; }
  @media (max-width: 520px) { .grid { grid-template-columns: 1fr; } }
  .stat button { min-height: 30px; padding: 0 0.6rem; }
  .item { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0; border-bottom: 1px solid var(--line); flex-wrap: wrap; }
  .slot { display: grid; place-items: center; flex: none; }
  .grow { flex: 1; min-width: 10rem; }
  .bonus { color: var(--uncommon); }
  .cat { color: #cdbf9c; }
  .wrap { flex-wrap: wrap; }
  .salv { margin: 0; }
  .quick { background: var(--panel-2); border-radius: 8px; padding: 0.6rem; margin: 0.5rem 0; }
  .item.picked { background: rgba(201, 161, 74, 0.08); }
  .icon { min-width: 40px; padding: 0.3rem; }
  .bad { color: var(--bad); }
  .ench { text-shadow: 0 0 8px rgba(201, 161, 74, 0.8); }
  .res { display: grid; grid-template-columns: repeat(auto-fill, minmax(118px, 1fr)); gap: 0.35rem; margin-top: 0.5rem; }
  .res .r { display: flex; align-items: center; gap: 0.35rem; padding: 0.25rem 0.5rem; border-radius: 8px; background: var(--panel-2); border: 1px solid color-mix(in srgb, var(--c) 30%, var(--line)); }
  .res .ic { color: var(--c); }
  .res strong { margin-left: auto; font-variant-numeric: tabular-nums; }
</style>
