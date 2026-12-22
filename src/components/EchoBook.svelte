<script lang="ts">
  // v0.35.0: the Echo book of a Mimic, a page of its own beside the Skills: what is worn (slots of its own), the twenty moves, the great Echoes of
  // the sixty last guardians, and the hides a Ravener wears. What is still missing says where to learn it.
  import type { Snippet } from 'svelte';
  import Info from './Info.svelte';
  import Tabs from './Tabs.svelte';
  import SkillIcon from './SkillIcon.svelte';
  import SkillFacts from './SkillFacts.svelte';
  import ComboTag from './ComboTag.svelte';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import { effSkill, equipSkill, game, wearHide } from '../lib/game.svelte';
  import { describeEffect, DMG_INFO, type Hide, type Monster, type PerkEffect, type Skill } from '../lib/types';
  import { ECHO_SLOT_AT, HIDE_SLOT_AT, echoDungeon, echoGreatSlots, echoOf, echoSlots, hideSlots, isEcho, isGreat, plainEcho } from '../lib/echoes';

  let { sockets }: { /** the sockets of a skill, drawn by the Skills page */ sockets: Snippet<[Skill]> } = $props();

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const mine = $derived(me.my_skills ?? {});
  const fighting = $derived(c.action === 'fight');
  const all = $derived(game.skills.filter((s) => isEcho(s) && s.class === c.class));
  const common = $derived(all.filter((s) => !isGreat(s)).sort((a, b) => a.sort - b.sort));
  const great = $derived(all.filter(isGreat).sort((a, b) => a.min_level - b.min_level || a.sort - b.sort));
  const knows = (s: Skill) => mine[s.id] !== undefined;
  const wornCommon = $derived(common.filter((s) => mine[s.id] === true));
  const wornGreat = $derived(great.filter((s) => mine[s.id] === true));
  const nSlots = $derived(echoSlots(c.level)), nGreat = $derived(echoGreatSlots(c.level)), nHides = $derived(hideSlots(c.level));
  const ravener = $derived(c.role === 'ravener');
  const hides = $derived(me.hides ?? {});
  const wornHides = $derived(game.hides.filter((h) => hides[h.trait]));

  let view = $state<'moves' | 'great' | 'hides'>('moves');
  let open = $state<string | null>(null);
  const tabs = $derived([
    { id: 'moves', label: 'Moves', count: `${common.filter(knows).length}/${common.length}` },
    { id: 'great', label: 'Great Echoes', count: `${great.filter(knows).length}/${great.length}` },
    { id: 'hides', label: 'Hides', count: `${Object.keys(hides).length}/${game.hides.length}` },
  ]);

  // Where a move or a trait can be met: monsters no stronger than you first, the closest to your level in front.
  const zoneOf = $derived(new Map(game.zones.map((z) => [z.id, z])));
  function near(has: (m: Monster) => boolean): string {
    const seen = new Set<string>(), out: Monster[] = [];
    const far = (m: Monster) => (m.level <= c.level + 1 ? c.level + 1 - m.level : 100 + m.level - c.level);
    for (const m of game.monsters.filter((x) => (x.kind === 'normal' || x.kind === 'boss') && zoneOf.has(x.zone_id) && has(x)).sort((a, b) => far(a) - far(b) || Number(a.kind === 'boss') - Number(b.kind === 'boss'))) {
      if (seen.has(m.name)) continue;
      seen.add(m.name); out.push(m);
      if (out.length === 3) break;
    }
    return out.map((m) => `${trData(m.name)} (${__t('lv {0}', [m.level])}, ${trData(zoneOf.get(m.zone_id)!.name)})`).join(' · ');
  }
  const teachers = $derived(Object.fromEntries(common.map((s) => { const e = echoOf(s)!; return [s.id, knows(s) ? '' : near((m) => !!m.moves?.includes(e) || !!m.phase2?.moves?.includes(e) || (e === 'heavy' && !!m.heavy_every && !m.moves?.length))]; })));
  const wearers = $derived(view === 'hides' ? Object.fromEntries(game.hides.map((h) => [h.trait, h.trait in hides ? '' : near((m) => !!m.traits?.includes(h.trait))])) : {});
  const dungeon = (s: Skill) => game.dungeons.find((d) => d.id === echoDungeon(s));

  const typeColor = (s: Skill) => (s.kind === 'support' ? '#8fd1a0' : DMG_INFO[s.dmg_type ?? 'physical'].color);
  const line = (s0: Skill) => { const s = effSkill(s0); return s.mana ? __t('{0} mana · cd {1}', [s.mana, s.cooldown - 1]) : __t('no mana · cd {0}', [s.cooldown - 1]); };
  /** Room for one more, or (the great Echo) a swap. */
  async function wear(s: Skill) {
    if (isGreat(s) && wornGreat.length >= nGreat) await equipSkill(wornGreat[0].id, false);
    await equipSkill(s.id, true);
  }
  const room = (s: Skill) => (isGreat(s) ? nGreat > 0 : wornCommon.length < nSlots) && c.level >= s.min_level;
  function why(s: Skill): string {
    if (c.level < s.min_level) return __t('level {0}', [s.min_level]);
    if (isGreat(s)) return nGreat ? '' : __t('from level {0}', [10]);
    return wornCommon.length >= nSlots ? __t('all slots taken') : '';
  }
  const does = (h: Hide) => Object.entries(h.effects).map(([k, v]) => describeEffect(k as PerkEffect, Number(v))).join(', ');
</script>

{#snippet slot(s: Skill | undefined, label: string, empty: string)}
  {#if s}
    <button class="tile on" class:sel={open === s.id} style="--c:{typeColor(s)}" title={__t(s.description)} onclick={() => { open = open === s.id ? null : s.id; view = isGreat(s) ? 'great' : 'moves'; }}>
      <SkillIcon skill={s} size={34} />
      <span class="tx"><strong>{plainEcho(__t(s.name))}</strong><span class="small muted">{line(s)}</span></span>
    </button>
  {:else}
    <div class="tile none"><span class="plus">{empty}</span><span class="tx small muted">{label}</span></div>
  {/if}
{/snippet}

{#snippet card(s: Skill)}
  {@const known = knows(s)}
  {@const worn = mine[s.id] === true}
  {@const d = isGreat(s) ? dungeon(s) : null}
  <div class="card" class:worn class:dim={!known} style="--c:{typeColor(s)}">
    <button class="head" aria-expanded={open === s.id} onclick={() => (open = open === s.id ? null : s.id)}>
      <SkillIcon skill={s} size={36} dim={!known} />
      <span class="tx"><strong>{plainEcho(__t(s.name))}</strong><span class="small muted">{line(s)}{#if s.kind !== 'support'}{' '}<ComboTag skill={effSkill(s)} short />{/if}</span></span>
      {#if worn}<span class="tag">worn</span>{/if}
    </button>
    {#if d}<span class="small muted">🕳 {trData(d.name)} · {__t('level {0}', [d.min_level])}</span>{/if}
    {#if !d && !known}<span class="small where">{#if teachers[s.id]}Learn it from: {teachers[s.id]}{:else}Nobody you know of does this.{/if}</span>{/if}
    {#if open === s.id || !isGreat(s)}<span class="small">{__t(s.description)}</span>{/if}
    {#if open === s.id}
      <SkillFacts skill={known ? effSkill(s) : s} compact />
      {#if known}{@render sockets(s)}{/if}
    {/if}
    {#if known}
      <span class="do">
        {#if worn}<button class="small" disabled={game.busy || fighting} onclick={() => equipSkill(s.id, false)}>Take off</button>
        {:else}<button class="small" class:primary={room(s)} disabled={game.busy || fighting || !room(s)} onclick={() => wear(s)}>{isGreat(s) && wornGreat.length && room(s) ? 'Swap in' : 'Wear'}</button>{#if why(s)}<span class="small muted">{why(s)}</span>{/if}{/if}
      </span>
    {/if}
  </div>
{/snippet}

<div class="panel book">
  <div class="spread">
    <h2>Echo book<Info label="How Echoes work"><p>Live through a <strong>special move</strong> of a foe, win the fight, and the move is yours. Echoes have <strong>slots of their own</strong>, so they never take room from your other skills: 1 at first, 2 from level 6, 3 from 14 and 4 from 26.</p><p><strong>Clash:</strong> the fight screen shows what the foe is about to do. Use the Echo of that same move in that turn: it hits 50% harder, the foe loses its move and its strike, and its Poise cracks twice.</p><p>The last guardian of each of the sixty dungeons teaches a <strong>great Echo</strong>. You wear one, from level 10.</p><p>A <strong>Ravener</strong> also wears <strong>hides</strong>, the traits of monsters it has beaten: one from level 10, two from level 30. Changing what you wear is free outside a fight.</p></Info></h2>
    <span class="small muted">{__t('{0} / {1} slots used', [wornCommon.length + wornGreat.length, nSlots + nGreat])}</span>
  </div>
  <div class="tiles">
    {#each ECHO_SLOT_AT as at, i (at)}{@render slot(wornCommon[i], i < nSlots ? __t('empty: pick a move below') : __t('level {0}', [at]), i < nSlots ? '+' : '🔒')}{/each}
    {@render slot(wornGreat[0], nGreat ? __t('great Echo: empty') : __t('great Echo · level {0}', [10]), nGreat ? '★' : '🔒')}
  </div>
  {#if ravener}
    <div class="hrow small"><span class="muted">Hides</span>
      {#each HIDE_SLOT_AT as at, i (at)}
        {@const h = wornHides[i]}
        {#if h}<button class="hp on" title={does(h)} disabled={game.busy || fighting} onclick={() => wearHide(h.trait, false)}>🐾 {game.monsterTraits[h.trait]?.name ?? h.trait}: {does(h)} <span class="muted">✕</span></button>
        {:else}<span class="hp">{i < nHides ? 'empty' : __t('level {0}', [at])}</span>{/if}
      {/each}
    </div>
  {/if}

  <Tabs label="Echo book" {tabs} value={view} onpick={(v) => { view = v as typeof view; open = null; }} />
  {#if view === 'hides'}
    {#if !ravener}<p class="small muted">Only a Ravener wears hides. Yours are kept: every hide you win stays in the book, whatever path you take.</p>{/if}
    <div class="cards">
      {#each game.hides as h (h.trait)}
        {@const has = h.trait in hides}
        {@const on = !!hides[h.trait]}
        <div class="card" class:worn={on && ravener} class:dim={!has} style="--c:#c98f5a">
          <span class="htop"><strong>🐾 {game.monsterTraits[h.trait]?.name ?? h.trait}</strong>{#if on && ravener}<span class="tag">worn</span>{/if}</span>
          <p class="small does">{does(h)}</p>
          <span class="small muted">{__t(h.flavor)}</span>
          {#if !has}<span class="small where">{#if wearers[h.trait]}Beat one: {wearers[h.trait]}{/if}</span>
          {:else if ravener}<span class="do">
            {#if on}<button class="small" disabled={game.busy || fighting} onclick={() => wearHide(h.trait, false)}>Take off</button>
            {:else}<button class="small" class:primary={wornHides.length < nHides} disabled={game.busy || fighting || wornHides.length >= nHides} onclick={() => wearHide(h.trait, true)}>Wear</button>{#if wornHides.length >= nHides}<span class="small muted">{nHides ? 'both places taken' : __t('from level {0}', [10])}</span>{/if}{/if}
          </span>{/if}
        </div>
      {/each}
    </div>
  {:else}
    {#if view === 'great'}<p class="small muted">Every dungeon has one. Beat its last guardian, and its move is yours.</p>{/if}
    <div class="cards">{#each view === 'great' ? great : common as s (s.id)}{@render card(s)}{/each}</div>
  {/if}
</div>

<style>
  .book { display: flex; flex-direction: column; gap: 0.55rem; }
  .book h2 { margin: 0; }
  .tiles { display: grid; grid-template-columns: repeat(5, minmax(0, 1fr)); gap: 0.4rem; }
  .tile { display: flex; gap: 0.45rem; align-items: center; min-height: 3.1rem; min-width: 0; padding: 0.3rem 0.45rem; border-radius: 10px; border: 1px solid var(--line); background: var(--panel-2); color: var(--text); text-align: left; font-weight: 400; }
  .tile.on { border-color: color-mix(in srgb, var(--c) 60%, var(--line)); border-left: 4px solid var(--c); }
  .tile.sel { outline: 2px solid var(--accent); outline-offset: 1px; }
  .tile.none { border-style: dashed; }
  .plus { flex: none; width: 34px; height: 34px; display: grid; place-items: center; border-radius: 8px; border: 1px dashed var(--line); color: var(--muted); }
  .tx { display: flex; flex-direction: column; min-width: 0; line-height: 1.25; overflow-wrap: anywhere; flex: 1; }
  .hrow { display: flex; flex-wrap: wrap; gap: 0.35rem; align-items: center; }
  .hp { border: 1px dashed var(--line); border-radius: 999px; padding: 0.15rem 0.7rem; min-height: 30px; background: var(--panel-2); color: var(--muted); font-size: max(0.8rem, var(--fs-min)); display: inline-flex; align-items: center; gap: 0.3rem; font-weight: 400; }
  .hp.on { border: 1px solid #c98f5a; color: #e0b184; }
  .cards { display: grid; grid-template-columns: repeat(auto-fill, minmax(min(17rem, 100%), 1fr)); gap: 0.5rem; }
  .card { display: flex; flex-direction: column; gap: 0.3rem; min-width: 0; overflow-wrap: anywhere; padding: 0.5rem 0.6rem; border-radius: 10px; border: 1px solid var(--line); border-left: 4px solid var(--c); background: var(--panel-2); line-height: 1.35; }
  .card.worn { border-color: var(--accent); border-left-color: var(--c); background: color-mix(in srgb, var(--accent) 8%, var(--panel-2)); }
  .card.dim { border-left-style: dashed; }
  .card.dim .head strong, .card.dim .htop strong { color: var(--muted); }
  .head { display: flex; gap: 0.5rem; align-items: center; min-height: 0; padding: 0; border: 0; background: none; color: inherit; font: inherit; text-align: left; cursor: pointer; }
  .htop { display: flex; justify-content: space-between; gap: 0.5rem; }
  .where { color: var(--accent); }
  .do { display: flex; flex-wrap: wrap; gap: 0.5rem; align-items: center; margin-top: auto; }
  .tag { font-size: max(0.75rem, var(--fs-min)); border: 1px solid var(--accent); color: var(--accent); border-radius: 6px; padding: 0 0.35rem; }
  p { margin: 0; }
  .cards .does::first-letter { text-transform: uppercase; }
  @media (max-width: 860px) { .tiles { grid-template-columns: repeat(2, minmax(0, 1fr)); } .tile:last-child { grid-column: 1 / -1; } }
</style>
