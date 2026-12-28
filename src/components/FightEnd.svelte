<script lang="ts">
  // 0333: the end of a fight, the moment that is seen most often. First what came of it (XP, gold, the find, materials) as a row of chips,
  // then what to do. One button is gold: the way that the fight interrupted, the wounds of a hurt hero, a quest to hand in, else the next fight
  // (lib/fightend.ts). They stand in the same order after every fight. All of it is known already: nothing is asked of the server.
  import { num } from '../lib/num';
  import { __t, fmtDur, plural } from '../lib/i18n/index.svelte';
  import { gatheredIn, isReady, leadOf, linesOf, tooHurt } from '../lib/fightend';
  import { game, partyFight, startFight } from '../lib/game.svelte';
  import { isBetter, wornOf } from '../lib/gearslots';
  import { resTint } from '../lib/hearts';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { lazy } from '../lib/lazy';
  import { atTarget, bleeding, goTo, hearthTarget, loadMet, noteResult, placeName, secondsTo, stepAfterFight, trail } from '../lib/nextstep.svelte';
  import { screen } from '../lib/screen.svelte';
  import { rarityName, type Battle, type HState, type PartyFight } from '../lib/types';
  import ItemIcon from './ItemIcon.svelte';
  import NavIcon from './NavIcon.svelte';
  import OneLine from './OneLine.svelte';
  const CompareCard = lazy('CompareCard');

  let { battle, pf, othersFight, canAgain, leader, giant, bars, turnMax, slain, hp, now }: {
    battle: Battle; /** the fight of the party, when there is one */ pf: PartyFight | null; /** you fell or left, and they are still at it */ othersFight: boolean;
    /** the same monster can be fought again from here */ canAgain: boolean; leader: boolean; giant: boolean; /** health bars of the boss */ bars: number; turnMax: number;
    /** every monster that fell, when it was more than one */ slain: { name: string; n: number }[]; hp: { hp: number; max: number }; /** server time, ticks */ now: number;
  } = $props();

  const me = $derived(game.me!);
  const won = $derived(battle.status === 'won'), lost = $derived(battle.status === 'lost'), party = $derived(!!battle.group_id);
  const standing = $derived((pf?.heroes ?? []).filter((h) => h.status === 'active').length);
  /** Where a beaten hero wakes: h_state.wake, set by hero_beaten() on the server. */
  const hs = $derived((battle.h_state ?? {}) as HState);
  const wakes = $derived(hs.wake ? game.zones.find((z) => z.id === hs.wake)?.name ?? '' : '');
  const title = $derived(won ? __t('Victory') : lost ? __t('Defeat') : battle.turn > turnMax ? __t('No winner') : __t('You got away'));

  // --- What came of it --------------------------------------------------------------------------
  const lines = $derived(linesOf(me.log, battle.ended_at));
  const names = $derived(Object.values(game.resources).map((r) => [r.id, r.name] as const));
  const worn = $derived(wornOf(me.inventory));
  const brief = $derived(battle.loot_item ? game.itemBrief[battle.loot_item] : undefined);
  /** The find as it lies in the bag; undefined when it was taken apart or stayed on the ground (the journal says which). */
  const piece = $derived(battle.loot_item && battle.ended_at ? me.inventory.find((e) => e.item.id === battle.loot_item && !!e.acquired_at && Date.parse(e.acquired_at) === Date.parse(battle.ended_at!)) : undefined);
  const better = $derived(!!piece && !piece.equipped && isBetter(worn, piece));
  const lootName = $derived(piece ? piece.name ?? piece.item.name : battle.loot_item ? game.lootNames[battle.loot_item] ?? '' : '');
  const lootRar = $derived(piece?.rarity ?? piece?.item.rarity ?? brief?.rarity ?? 'common');
  /** The lines of the journal about this fight: materials become chips, the rest (a level, a broken sword, a full bag) is said as it is. */
  const said = $derived.by(() => {
    const mats: { id: string; n: number }[] = [], news: { id: number; kind: string; body: string }[] = [];
    let find = !!battle.loot_item;   // "Loot: …" stands first and has its own chip
    for (const l of lines) {
      if (l.kind === 'loot' && find) { find = false; continue; }
      // What became of a find that is not in the bag (taken apart, left on the ground) stays a sentence, also when materials are named in it.
      const m = l.kind === 'loot' && (piece || !lootName || !l.body.includes(lootName)) ? gatheredIn(l.body, names) : null;
      if (m) mats.push(m);
      else if (l.kind === 'level' || l.kind === 'loot' || (won && (l.kind === 'info' || l.kind === 'loss'))) news.push(l);
    }
    return { mats, news };
  });
  let look = $state<{ right: number; top: number } | null>(null);
  function compare(ev: MouseEvent) { const r = (ev.currentTarget as HTMLElement).getBoundingClientRect(); look = look ? null : { right: r.right, top: r.top }; }

  // --- What now ---------------------------------------------------------------------------------
  $effect.pre(() => { void me.character.id; loadMet(); });
  $effect(() => noteResult(battle));
  const step = $derived(battle.mode === 'manual' && !othersFight && !me.character.location.startsWith('sea_') ? stepAfterFight() : null);
  const there = $derived(!step?.target || atTarget(step.target));
  const secs = $derived(step?.target && !there ? secondsTo(step.target) : null);
  const stuck = $derived(game.busy || !!me.character.action || !!me.character.auto_monster);
  const hurt = $derived(!othersFight && tooHurt(hp.hp, hp.max, battle.dmg_taken, lost));
  const care = $derived(hurt ? bleeding(now) : null);
  const home = $derived.by(() => { const t = care?.kind === 'dark' ? hearthTarget() : undefined; return t && !atTarget(t) ? t : undefined; });
  // v0.42.5: a step that can be done right here without another fight (start Auto-Battle, gather) counts as well: gold is the story.
  const lead = $derived(leadOf({ trail: !!trail.to, hurt: !!care, ready: isReady(step?.key) || (!!step?.target && there && !!step.act), again: canAgain, step: !!step }));
  /** Said once by the screen reader (Fight.svelte). */
  const aloud = $derived([title, won ? __t('+{0} XP', [num(battle.xp)]) : '', battle.gold ? __t('{0} gold', [`${battle.gold > 0 ? '+' : '−'}${num(Math.abs(battle.gold))}`]) : '', lootName].filter(Boolean).join(', '));
</script>

<div class="fend result {battle.status}" data-say={aloud}>
  <div class="head">
    <h3 class="ttl">{title}</h3>
    <span class="of">{battle.monster_name} · {plural(Math.min(battle.turn, turnMax), 'turn', 'turns')}</span>
    <span class="sums">Dealt {num(battle.dmg_dealt)} · Taken {num(battle.dmg_taken)} · Best hit {num(battle.best_hit)} · Crits {battle.crits}</span>
  </div>

  {#if won || battle.gold < 0}
    <div class="got">
      {#if won}<strong class="gain xp">{__t('+{0} XP', [num(battle.xp)])}</strong>{/if}
      {#if battle.gold}<strong class="gain gold" class:less={battle.gold < 0}><NavIcon name="coin" size={17} />{__t('{0} gold', [`${battle.gold > 0 ? '+' : '−'}${num(Math.abs(battle.gold))}`])}</strong>{/if}
      {#if battle.loot_item && lootName}
        {#if piece}
          <button class="gain find bagrow {lootRar}" class:better aria-haspopup="dialog" onclick={compare}>
            <ItemIcon e={piece} size={30} /><span class="nm"><strong class={lootRar}>{lootName}</strong><span class="small">{#if better}<span class="up">▲ better than yours</span>{:else}<span class="muted">{rarityName(lootRar)}</span>{/if}</span></span>
            <span class="cmp">Compare</span>
          </button>
        {:else}<span class="gain find gone"><ItemIcon of={brief} rarity={lootRar} size={30} /><strong class={lootRar}>{lootName}</strong></span>{/if}
      {/if}
      {#each said.mats as m (m.id)}{@const r = game.resources[m.id]}
        <span class="gain"><ItemIcon kind={RESOURCE_GLYPH[r?.kind ?? 'ore'] ?? 'ore'} tint={resTint(r, RESOURCE_TINT)} size={24} />{m.n} × {r?.name ?? m.id}</span>
      {/each}
    </div>
  {/if}

  {#each said.news as l (l.id)}<p class="small news {l.kind}">{l.body}</p>{/each}
  {#if lost}
    {#if battle.gold >= 0}<p class="small muted">You lost no gold, but you need to rest.</p>{/if}
    {#if wakes && hs.lie && othersFight}<p class="small">{__t('You lie where you fell until the fight is over, then you wake in {0}.', [wakes])}</p>
    {:else if wakes && me.character.location === hs.wake}<p class="small">{__t('You wake in {0}.', [wakes])}</p>{/if}
  {:else if battle.status === 'fled' && battle.turn > turnMax}
    <p class="small">The {turnMax} turns ran out and {battle.monster_name} slunk away. Hit harder or bring a faster build next time.</p>
  {/if}
  {#if won && (party || bars > 1 || slain.length)}
    <p class="small muted">
      {#if party && Number(battle.xp_share ?? 1) < 1}{__t('Big party: {0}% of the XP and spoils, {1}% of the gold', [Math.round(Number(battle.xp_share) * 100), Math.round(Number(battle.gold_share ?? 0.75) * 100)])}.{' '}{:else if party}{__t('Party fight: full XP, 75% gold.')}{' '}{/if}
      {#if bars > 1}{__t('Two bars beaten: +50% XP and gold.')}{' '}{/if}
      {#if slain.length}Slain in this fight: {slain.map((s) => (s.n > 1 ? `${s.name} ×${s.n}` : s.name)).join(', ')} (each counts for quests){/if}
    </p>
  {/if}
  {#if othersFight && pf}
    <p class="small onfight">⚔ {__t('Your party fights on: {0} has {1}% of its health left, {2} of {3} heroes stand.', [battle.monster_name, Math.max(1, Math.round((pf.monster_hp / Math.max(1, pf.monster_max_hp)) * 100)), standing, pf.heroes.length])}</p>
  {:else if pf && !won && pf.status === 'won'}
    <p class="small good">{__t('Your party won without you.')}</p>
  {:else if pf && !won && pf.status !== 'active'}
    <p class="small muted">{__t('The fight of your party is over too, and nobody won it.')}</p>
  {/if}
  {#if care?.kind === 'dark'}
    <p class="small hurt">You are hurt ({Math.round((100 * hp.hp) / Math.max(1, hp.max))}% HP), and the dark lets no wound close here.</p>
  {:else if care}
    <p class="small hurt">You are hurt ({Math.round((100 * hp.hp) / Math.max(1, hp.max))}% HP). Rest here, about {plural(Math.max(1, Math.round(care.secs / 60)), 'minute', 'minutes')}: wounds close by themselves.</p>
  {/if}

  {#if battle.mode === 'manual'}
    <div class="row again" class:late={lead === 'step'}>
      {#if party && (leader || (giant && !game.party?.party)) && canAgain}
        <button class:primary={lead === 'again'} disabled={stuck} onclick={() => partyFight(battle.monster_id)}><NavIcon name="swords" size={18} />{giant && !leader ? __t('Fight another') : __t('Fight another together')}</button>
      {/if}
      {#if canAgain && !(party && giant)}
        <button class:primary={lead === 'again' && !(party && leader)} disabled={stuck} onclick={() => startFight(battle.monster_id)}><NavIcon name="swords" size={18} /><span>Fight another {battle.monster_name}{party ? ' alone' : ''}</span></button>
      {/if}
      {#if trail.to}<button class="primary" onclick={() => (game.lastBattle = null)}><NavIcon name="walk" size={18} />{__t('Go on to {0}', [placeName(trail.to)])}</button>{/if}
      {#if care}
        <button class:primary={lead === 'tend'} onclick={() => (game.pouchOpen = true)}><NavIcon name="pouch" size={18} />{__t('Tend your wounds')}</button>
        {#if home}{@const s = secondsTo(home)}<button disabled={stuck} onclick={() => goTo(home!)}><NavIcon name="walk" size={18} />{__t('Back to {0}', [placeName(home)])}{s ? ` · ${fmtDur(s)}` : ''}</button>{/if}
      {/if}
      <button class:primary={lead === 'back'} onclick={() => (game.lastBattle = null)}>Back to the map</button>
    </div>
    {#if step && !trail.to}
      <OneLine tone="accent" whole={screen.phone} title="{step.icon} {step.title}" sub={there || !step.target ? '' : placeName(step.target)}>
        {#snippet act()}
          {#if !there && step.target && secs !== null}<button class="go" class:primary={lead === 'step'} disabled={stuck} onclick={() => goTo(step.target!)}><NavIcon name="walk" size={17} />Take me there · {fmtDur(secs || 1)}</button>
          {:else if there && step.act}<button class:primary={lead === 'step'} disabled={step.act.disabled || hp.hp < 1} onclick={() => { const a = step.act!; if (a.tab || step.target) game.lastBattle = null; a.run(); }}>{step.act.label}</button>{/if}
        {/snippet}
      </OneLine>
    {/if}
  {/if}
</div>

{#if look && piece}<CompareCard id={piece.id} at={look} onclose={() => (look = null)} />{/if}

<style>
  .fend { --edge: var(--line); display: grid; gap: var(--s-2); padding: var(--s-3) var(--s-4); border: 1px solid color-mix(in srgb, var(--edge) 45%, var(--line)); border-left: 3px solid var(--edge); border-radius: var(--r-2); background: color-mix(in srgb, var(--edge) 7%, var(--panel-2)); }
  .won { --edge: var(--good); }
  .lost { --edge: var(--bad); }
  .head { display: flex; flex-wrap: wrap; align-items: baseline; gap: 0.1rem var(--s-3); }
  .ttl { margin: 0; font-size: var(--fs-6); letter-spacing: 0.02em; text-transform: none; color: var(--text); }
  .won .ttl { color: var(--good); }
  .lost .ttl { color: var(--bad-text); }
  .of { color: var(--text); font-size: var(--fs-3); }
  .sums { margin-left: auto; color: var(--muted); font-size: var(--fs-2); font-variant-numeric: tabular-nums; }
  p { margin: 0; }
  .got { display: flex; flex-wrap: wrap; align-items: stretch; gap: var(--s-2); }
  .gain { display: inline-flex; align-items: center; gap: 0.4rem; min-height: var(--h-3); padding: 0.15rem 0.75rem; border: 1px solid var(--line); border-radius: var(--r-2); background: var(--panel); font-size: var(--fs-3); font-variant-numeric: tabular-nums; }
  strong.gain { font-size: var(--fs-4); }
  .xp { color: #9fc4ff; border-color: color-mix(in srgb, #9fc4ff 35%, var(--line)); }
  .gold { color: var(--accent); border-color: color-mix(in srgb, var(--accent) 35%, var(--line)); }
  .gold.less { color: var(--bad-text); border-color: color-mix(in srgb, var(--bad) 45%, var(--line)); }
  .find { padding-left: 0.3rem; text-align: left; font-weight: 400; border-color: color-mix(in srgb, currentColor 40%, var(--line)); }
  .find.better { border-color: var(--good); box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--good) 45%, transparent); }
  .find .nm { display: grid; line-height: 1.2; min-width: 0; }
  .find.gone { color: var(--muted); }
  .cmp { margin-left: 0.4rem; color: var(--accent); font-size: var(--fs-2); text-decoration: underline; text-underline-offset: 3px; }
  .up { color: var(--good); font-weight: 600; }
  .news.level { color: var(--accent); }
  .news.loss, .hurt { color: var(--bad-text); }
  .onfight { color: var(--accent); }
  .again { margin-top: 0.15rem; }
  .go { display: inline-flex; align-items: center; gap: 0.35rem; }
  .again button { display: inline-flex; align-items: center; justify-content: center; gap: 0.45rem; min-height: var(--h-4); }
  @media (max-width: 860px) {
    .fend { padding: 0.6rem 0.7rem; }
    .sums { margin-left: 0; flex: 1 1 100%; }
    .find { flex: 1 1 100%; }
    .find .cmp { margin-left: auto; }
    .again button { flex: 1 1 100%; min-height: 2.9rem; }
    .again.late { order: 1; }   /* the step is the gold one: it stands above them, or it would be under the edge of the screen */
  }
</style>
