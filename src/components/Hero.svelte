<script lang="ts">
  import { num } from '../lib/num';
  import { lazy } from '../lib/lazy';
  import { screen } from '../lib/screen.svelte';
  import { store } from '../lib/store';
  import Fold from './Fold.svelte';
  import Tabs from './Tabs.svelte';
  import Info from './Info.svelte';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import { allocate, game, serverNow } from '../lib/game.svelte';
  import { softUp } from '../lib/softcap';
  import GearView from './GearView.svelte';
  import ResourceBag from './ResourceBag.svelte';
  import CompanionRoster from './CompanionRoster.svelte';
  import Proficiencies from './Proficiencies.svelte';
  import ProfStats from './ProfStats.svelte';
  import Keepsakes from './Keepsakes.svelte';
  import { raceName, loadRaces } from '../lib/races.svelte';
  import HeroPortrait from './HeroPortrait.svelte';
  import { sideOf, loadSides, sideChangeCost, SIDE_CHANGE_DAYS } from '../lib/sides.svelte';
  import { openWars, wars } from '../lib/wars.svelte';
  import WarBoard from './WarBoard.svelte';
  const SidePicker = lazy('SidePicker');
  const Deeds = lazy('Deeds');
  import { trData } from '../lib/i18n/index.svelte';
  import { CLASSES, DMG_INFO, elWord, className, DMG_TYPES, ammoCount, gripText, gearSpikes, STAT_NAMES, STAT_BLURB, type StatId } from '../lib/types';
  import { CLASS_DMG, pointDamage } from '../lib/classdmg';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  // v0.13.8: subclass and specialization under the name.
  const ladderLine = $derived([game.roles.find((r) => r.id === c.role)?.name, game.subclasses.find((x) => x.id === c.subclass)?.name]
    .filter(Boolean).join(' · '));
  const equipped = $derived(me.inventory.filter((i) => i.equipped));
  const bag = $derived(me.inventory.filter((i) => !i.equipped));
  const bagInfo = $derived(me.bag ?? { used: bag.length, capacity: 0, from_str: 0 });
  const bagFull = $derived(bagInfo.capacity > 0 && bagInfo.used >= bagInfo.capacity);

  // v0.22.20: five views on one row (Professions used to hide behind a second row under Stats).
  type View = 'gear' | 'bag' | 'stats' | 'prof' | 'materials' | 'companions' | 'feats';
  const VIEW_IDS: View[] = ['gear', 'bag', 'stats', 'prof', 'materials', 'companions', 'feats'];
  function savedView(): View {
    const v = store.get('tv-hero-view') as View | null;
    if (v === 'stats' && store.get('tv-stat-tab') === 'prof') return 'prof';
    return v && VIEW_IDS.includes(v) ? v : 'gear';
  }
  let view = $state<View>(savedView());
  // v0342: on a phone the figure and the bag are two views, so that what was found is on the first page; on a PC they stand side by side in one.
  const shown = $derived<View>(view === 'bag' && !screen.phone ? 'gear' : view);
  const room = $derived({ count: `${bagInfo.used}${bagInfo.capacity ? `/${bagInfo.capacity}` : ''}`, full: bagFull });
  $effect(() => {
    store.set('tv-hero-view', view);
    store.del('tv-stat-tab');
  });
  // v0.18.2: the status line's bag warnings open the right view.
  $effect(() => {
    const v = game.heroView as View | null;
    if (!v) return;
    view = v === 'gear' && screen.phone ? 'bag' : v;   // whoever sends the player here means the bag
    game.heroView = null;
  });
  const statIds: StatId[] = ['str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve'];
  // v0.13.6: the attribute your weapon strikes with, and the soft cap.
  const scaleStat = $derived(({ str: 'str', dex: 'dex', int: 'intellect', agi: 'agi', resolve: 'resolve', spirit: 'spirit' } as Record<string, StatId>)[me.stats.scale ?? '']);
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

  const sh = $derived(me.sheet);
  void loadRaces();
  void loadSides();
  let sideOpen = $state(false);
  const mySide = $derived(sideOf(game.me?.character.side));
  const sideWait = $derived.by(() => {
    const at = game.me?.character.side_since;
    if (!at) return 0;
    return Math.max(0, Math.ceil((new Date(at).getTime() + SIDE_CHANGE_DAYS * 86400e3 - serverNow()) / 86400e3));
  });
  // plural() answers "5 points" in the player's language; the counter draws the number itself.
  const wordOf = (counted: string) => counted.slice(counted.indexOf(' ') + 1);
</script>

<div class="stack hero-root">
  <div class="views">
    <Tabs label="Hero" value={shown} onpick={(v) => (view = v as typeof view)} tabs={[
      ...(screen.phone ? [{ id: 'gear', label: __t('Gear') }, { id: 'bag', label: __t('Bag'), ...room }] : [{ id: 'gear', label: __t('Gear & bag'), ...room }]),
      { id: 'stats', label: 'Stats', points: c.stat_points || undefined, dot: (me.relics ?? []).some((r) => !r.used_at), title: c.stat_points ? 'Attribute points to spend' : undefined },
      { id: 'prof', label: 'Professions' }, { id: 'materials', label: 'Materials' }, { id: 'companions', label: 'Companions' },
      { id: 'feats', label: 'Feats' },
    ]} />
  </div>

  {#if view === 'stats'}
  <div class="panel stack">
    <div class="hp-who">
      <HeroPortrait {c} size={56} />
      <div class="who">
        <h2>{c.name}</h2>
        {#if c.title}<div class="ttl">{c.title}</div>{/if}
        <div class="muted small">Level {c.level}{" "}{#if c.race}{raceName(c.race)}{" "}{/if}{className(c.class)}{#if ladderLine}{' · '}{ladderLine}{/if}</div>
        {#if mySide}<div class="small side"><span class="crest">{mySide.crest}</span> {trData(mySide.name)}<Info><p><span class="good">＋ {trData(mySide.advantage)}</span></p><p><span class="bad">－ {trData(mySide.drawback)}</span></p></Info></div>{/if}
      </div>
      {#if mySide}
        <div class="who-b">
          <button class="small" onclick={openWars} title="Every front, its war meter and war contracts">⚔ War board</button>
          <button class="link small" disabled={sideWait > 0} title={sideWait > 0 ? `You can change sides again in ${sideWait} days` : `Costs ${sideChangeCost(c.level).toLocaleString()} gold`}
            onclick={() => (sideOpen = true)}>Change side</button>
        </div>
      {/if}
    </div>
    <!-- v0.22.20: the points you have not spent, always in sight while you go down the list. -->
    {#if c.stat_points > 0}
      <div class="points have" role="status">
        <span class="pn">{c.stat_points}</span>
        <strong>{wordOf(plural(c.stat_points, 'attribute point to spend', 'attribute points to spend'))}</strong>
        <Info>Press + on an attribute. Spent points stay: only your class trainer in a city can reset them.</Info>
      </div>
    {/if}
    {#if sideOpen}<SidePicker mode="change" onclose={() => (sideOpen = false)} />{/if}
    {#if wars.open}<WarBoard />{/if}
    <h3>Attributes<Info><p>⚔ marks the attribute your weapon in hand strikes with{c.class ? ", ★ your class's usual main attribute" : ''}. The big number is your own points; <span class="gb">(+N bonus)</span> is what worn gear, the skill tree, your race and your side add (broken gear adds nothing). Past <strong>{cap}</strong> (20 + 4 per level) a point counts half for everything but health, mana and bag slots, so spreading points pays.</p>{#if newSheet}{#if c.class && CLASS_DMG[c.class] !== 1}<p>The attack numbers below are before your class. Yours multiplies them by {CLASS_DMG[c.class].toLocaleString()}, so a point of {STAT_NAMES[CLASSES[c.class].primary]} adds {pointDamage(c.class).toLocaleString(undefined, { maximumFractionDigits: 1 })} damage.</p>{/if}{#each statIds as s (s)}<p><strong>{STAT_NAMES[s]}</strong>: {STAT_BLURB[s]}</p>{/each}{/if}<p>You get 5 more with every level.</p></Info></h3>
    <div class="attrs" class:spend={c.stat_points > 0}>
      {#each statIds.filter((x) => newSheet || !['dex', 'spirit', 'resolve'].includes(x)) as s (s)}
        {@const own = c[s] ?? 0}
        {@const tot = me.stats[s] ?? own}
        {@const gb = tot - own}
        <div class="attr" class:main={scaleStat === s} title={newSheet ? STAT_BLURB[s] : undefined}>
          <span class="sl">{STAT_NAMES[s]}{scaleStat === s ? ' ⚔' : ''}{c.class && CLASSES[c.class].primary === s ? ' ★' : ''}</span>
          {#if cap && tot > cap}<span class="over" title="Points above {cap} count at half value at your level">over the cap</span>{/if}
          {#if gb !== 0}<span class="small muted parts"><span title="Your own points">{own}</span> <span class="gb" class:neg={gb < 0} title="From equipped items, the skill tree, your race and your side">{gb > 0 ? '+' : '−'}{Math.abs(gb)}</span></span>{/if}
          <strong class="base" title="Total">{tot}</strong>
          {#if c.stat_points > 0}
            <button aria-label="Add a point to {STAT_NAMES[s]}" disabled={game.busy} onclick={() => allocate(s)}>+</button>
            {#if c.stat_points >= 10}
              <button aria-label="Add 10 points to {STAT_NAMES[s]}" disabled={game.busy} onclick={() => allocate(s, 10)}>+10</button>
            {/if}
          {/if}
        </div>
      {/each}
    </div>
    {#if !newSheet}
      <p class="small muted legend"><strong>Base</strong> is what you put in with level-up points. <span class="gb">(+N from equipment)</span> is what your worn gear adds (broken gear adds nothing).</p>
    {/if}
  </div>

  <div class="panel stack">
    {#if newSheet}
      <div class="sheet small">
        <section>
          <h4>Attack</h4>
          <div class="rows">
            <div title={gearAtk ? `${me.stats.atk - gearAtk} (+${gearAtk} from equipment)` : undefined}><span>Attack</span><b>{num(me.stats.atk)}</b></div>
            <div title="What magic skills strike with"><span>Spell attack</span><b>{num(me.stats.matk)}</b></div>
            {#if sh}
              <div title="Added to the damage of physical skills"><span>Skill damage</span><b>+{p1(sh.skill_dmg)}</b></div>
              <div title="Added to the damage of magic abilities, on top of Spell attack"><span>Spell damage</span><b>+{p1(sh.spell_dmg)}</b></div>
            {/if}
            <div><span>Crit chance</span><b>{p1(me.stats.crit)}</b></div>
            <div title="A critical hit deals this many times the damage of a normal one (base ×2.00, more from the skill tree, masteries, enchantments and your Class Master)"><span>Crit damage</span><b>×{(sh?.crit_mult ?? 2 + (me.perk_effects?.crit_dmg ?? 0)).toFixed(2)}</b></div>
            <div><span>Attack speed</span><b>{me.stats.speed.toFixed(2)}</b></div>
            <div><span>Double strike</span><b>{p1(me.stats.double)}</b></div>
            <div title="Takes from the chance that an evasive monster slips your hit"><span>Accuracy</span><b>{p1(me.stats.acc)}</b></div>
            <div title="Share of a monster's physical resistance your hits ignore"><span>Armor penetration</span><b>{p1(me.stats.pen)}</b></div>
            <div title="Share of a monster's magic resistance your spells ignore (from gear)"><span>Spell penetration</span><b>{p1(me.stats.spen)}</b></div>
          </div>
        </section>
        <section>
          <h4>Defence</h4>
          <div class="rows">
            <div><span>Max HP</span><b>{num(me.stats.max_hp)}</b></div>
            <div title={gearDef ? `${me.stats.def - gearDef} (+${gearDef} from equipment)` : undefined}><span>Armor</span><b>{num(me.stats.def)}</b></div>
            <div><span>Dodge</span><b>{p1(me.stats.dodge)}</b></div>
            <div title="Chance to halve a physical blow, with a shield in hand"><span>Block</span><b>{p1(me.stats.block)}</b></div>
            <div title="Weakens bleeding, burning, poison and roars on you; chance to shake off seals and dazes"><span>Tenacity</span><b>{p1(me.stats.tenacity)}</b></div>
          </div>
        </section>
        <section>
          <h4>Recovery</h4>
          <div class="rows">
            <div><span>Mana</span><b>{num(me.max_mana)}</b></div>
            <div title="Health back each turn of a fight"><span>HP recovery</span><b>{p1(me.stats.regen)}/turn</b></div>
            <div title="Mana back each turn of a fight"><span>Mana recovery</span><b>{p1(me.stats.mregen)}/turn</b></div>
            <div title="Makes your own healing and shield skills stronger"><span>Healing power</span><b>{(me.stats.heal_pow ?? 0) < 0 ? '−' : '+'}{p1(Math.abs(me.stats.heal_pow ?? 0))}</b></div>
          </div>
        </section>
        <section>
          <h4>Speed and cooldowns{#if sh}<Info>Cooldown reduction tops out at 50% and never takes a cooldown below 1 turn; a part of a turn is rolled each time (a 4-turn skill at −10% comes back in 3 turns 4 times out of 10). Spell and skill damage, cooldowns and Auto-Battle speed are trained at your Class Master in the Hall of Masters.</Info>{/if}</h4>
          <div class="rows">
            <div title="How much sooner Auto-Battle finds the next monster (also your walking speed). Past 40% it grows more slowly."><span>Auto-Battle speed</span><b>+{p1(me.perk_effects?.hunt_speed ?? 0)}</b></div>
            {#if sh}
              <div title="Shortens the cooldown of physical skills. Global reduction is already counted in."><span>Skill cooldowns</span><b>−{p1(softUp(sh.cdr + sh.cdr_skill, 0.5))}</b></div>
              <div title="Shortens the cooldown of magic abilities. Global reduction is already counted in."><span>Magic cooldowns</span><b>−{p1(softUp(sh.cdr + sh.cdr_magic, 0.5))}</b></div>
              <div title="Shortens every cooldown, magic and skill alike"><span>Global cooldowns</span><b>−{p1(softUp(sh.cdr, 0.5))}</b></div>
            {/if}
          </div>
        </section>
      </div>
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
        <strong>{gripText(me)}</strong>{me.gear.atk_type !== 'physical' ? ` · ${elWord(me.gear.atk_type)} attacks` : ''}{me.gear.spell_bonus ? ` · spells +${Math.round(me.gear.spell_bonus * 100)}% from gear` : ''}{me.gear.pierce ? ` · ignores ${Math.round(me.gear.pierce * 100)}% of physical resistance` : ''}{me.gear.stun ? ` · ${Math.round(me.gear.stun * 100)}% stun` : ''}{me.gear.arrows !== null && me.gear.arrows !== undefined ? ` · ${ammoCount(me.gear.ammo_kind ?? 'arrow', me.gear.arrows)}` : ''}
      </p>
    {/if}
    {#if (me.perk_effects?.thorns ?? 0) > 0 || gearSpikes(me) > 0}
      {@const tp = me.perk_effects?.thorns ?? 0}
      {@const sp = gearSpikes(me)}
      <p class="small">✶ Reflect <strong>{Math.round((tp + sp) * 1000) / 10}%</strong> of the damage you take <span class="muted">({tp ? `${Math.round(tp * 1000) / 10}% thorns from the tree` : ''}{tp && sp ? ', ' : ''}{sp ? `${Math.round(sp * 1000) / 10}% spikes from shields` : ''})</span></p>
    {/if}
    {#if me.stats.res}
      <h4 class="rh">Resistances<Info>Resistances: <strong>Physical</strong> comes from your armor (gear armor, 1 per 2 Vitality, 1 per 4 Strength, armor nodes of the skill tree): armor ÷ (armor + 40 + 8 × level), slower past 60%. Resolve raises fire, frost, lightning, shadow and arcane; Vitality raises poison. Gear and your race can add more; past 75% a resistance rises slowly and never reaches 100%.</Info></h4>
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
    {/if}
  </div>

  <Keepsakes />

  <Fold id="record" title="Combat record" note={__t('{0} won, {1} lost', [totals.kills.toLocaleString(), totals.deaths.toLocaleString()])}>
    <p class="small">
      Fights {totals.fights} · Won {totals.kills} · Lost {totals.deaths} · Damage dealt {totals.dealt.toLocaleString()} ·
      Damage taken {totals.taken.toLocaleString()} · Crits {totals.crits} · Best hit {totals.best}
    </p>
    <p class="muted small">Per-monster records are on the Adventure tab. Counted from v0.1.3.</p>
  </Fold>

  {/if}
  {#if view === 'prof'}
  <ProfStats />
  <Proficiencies />
  {/if}

  {#if shown === 'gear' || shown === 'bag'}<GearView part={screen.phone ? shown : 'both'} />{/if}
  {#if view === 'materials'}<ResourceBag />{/if}
  {#if view === 'feats'}<Deeds />{/if}
  {#if view === 'companions'}
    <div class="panel stack">
      <h3>Companions<Info>Hired at a tavern. Call them to your side or send them back from anywhere; training happens at a tavern.</Info></h3>
      <CompanionRoster />
    </div>
  {/if}
</div>

<style>
  .hp-who { display: flex; align-items: center; gap: 0.6rem; min-width: 0; }
  .who { flex: 1; min-width: 0; }
  .who h2 { margin: 0; }
  .who-b { display: flex; flex-direction: column; align-items: flex-end; gap: 0.2rem; flex: none; }
  .ttl { color: var(--accent); font-style: italic; line-height: 1.25; }
  .bad { color: var(--bad-text); margin: 0; }
  /* The row of views stays in sight; on phones it covers the gap above it. */
  .views { position: sticky; top: 0; z-index: 2; background: var(--bg); }
  @media (max-width: 860px) { .views { top: -0.75rem; padding-top: 0.4rem; } .who-b button.small { min-height: 40px; } }
  /* v0.22.20: unspent attribute points, in sight all the way down the list. */
  .points { position: sticky; top: 3rem; z-index: 1; display: flex; align-items: center; gap: 0.6rem; padding: 0.35rem 0.6rem; border-radius: 10px;
    border: 1px solid var(--good); background: color-mix(in srgb, var(--good) 16%, var(--panel)); }
  @media (max-width: 860px) { .points { min-height: 3.9rem; } }   /* its words take one line or two, by the number: the + buttons under it stay where they are */
  .points .pn { flex: none; min-width: 1.9rem; height: 1.9rem; padding: 0 0.4rem; border-radius: 999px; display: grid; place-items: center; font-family: var(--font-body);
    font-weight: 700; font-variant-numeric: tabular-nums; color: #10200c; background: var(--good); }
  .points strong { color: var(--good); }
  .attrs { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0 1.6rem; }
  .attr { display: flex; align-items: center; gap: 0.5rem; min-height: 2rem; border-bottom: 1px solid var(--line); }
  .spend .attr { min-height: 2.5rem; }   /* room for the + buttons only while there is something to spend */
  .attr .sl { flex: 1; min-width: 0; }
  .attr.main .sl { color: var(--accent); }
  .attr .parts { white-space: nowrap; font-variant-numeric: tabular-nums; }
  .attr button { min-height: 32px; min-width: 32px; padding: 0 0.6rem; }
  .base { min-width: 2.2rem; text-align: right; font-size: 1.1rem; font-variant-numeric: tabular-nums; }
  .over { font-size: max(0.72rem, var(--fs-min)); color: var(--bad-text); border: 1px solid color-mix(in srgb, var(--bad) 50%, transparent); border-radius: 999px; padding: 0 0.4rem; }
  .sheet { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 1rem 1.6rem; align-items: start; }
  .sheet h4, .rh { margin: 0 0 0.3rem; color: var(--accent); font-size: 0.95rem; }
  .rows div { display: flex; justify-content: space-between; gap: 0.5rem; padding: 0.15rem 0; }
  .rows span { color: var(--muted); }
  .rows b { font-variant-numeric: tabular-nums; }
  @media (max-width: 520px) { .attrs, .sheet { grid-template-columns: minmax(0, 1fr); } }
  .gb { color: var(--good); }
  .gb.neg { color: var(--bad-text); }
  .legend { margin: 0.2rem 0 0; }
  .bad { color: var(--bad-text); }
  .res { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(100%, 7.4rem), 1fr)); gap: 0.35rem; margin-top: 0.5rem; }
  .res .r { display: flex; align-items: center; gap: 0.35rem; padding: 0.25rem 0.5rem; border-radius: 8px; background: var(--panel-2); border: 1px solid color-mix(in srgb, var(--c) 30%, var(--line)); }
  .res .ic { color: var(--c); }
  .res strong { margin-left: auto; font-variant-numeric: tabular-nums; }
</style>
