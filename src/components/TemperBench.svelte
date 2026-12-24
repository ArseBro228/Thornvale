<script lang="ts">
  // v0.36.4: a temper for a piece you already have, worn or in the bag, at the three gear workshops. The new one takes the place of the old one.
  // v0.38.3: the Jewelry Workshop does the same for rings, necklaces and artifacts, with a second stone. v0.38.5: the General Workshop gives tools a handle and lines belts and
  // backpacks; those take no heart.
  import { game, heartItem, temperItem, toast } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { have } from '../lib/bench.svelte';
  import { ownAt } from '../lib/homes.svelte';
  import { dressed, pictureFor } from '../lib/gearlook';
  import { heartName, heartOf, HEART_LANDS, HEARTS, heartText } from '../lib/hearts';
  import { artColors, familyName, isJewel, isKit, matColor, matName, natureName, TEMPER_TRADE, TEMPERS, temperFamily, temperFee, temperOf, temperText, temperUnits } from '../lib/temper';
  import { TIER_NEED } from '../lib/profbonus';
  import { itemTier, PROF_LABEL, profLevel, type InventoryEntry, type Station } from '../lib/types';
  import { screen } from '../lib/screen.svelte';
  import Dot from './Dot.svelte';
  import ForgeArt from './ForgeArt.svelte';
  import Metal from './Metal.svelte';
  import PhoneBar from './PhoneBar.svelte';
  import PickRow from './PickRow.svelte';
  import StepSheet from './StepSheet.svelte';
  import Swatches, { type Swatch } from './Swatches.svelte';
  import TemperMark from './TemperMark.svelte';

  let { station }: { station: Station } = $props();
  const me = $derived(game.me!);
  const jewel = $derived(station === 'jewelry');
  const kit = $derived(station === 'general');
  const pieces = $derived(me.inventory.filter((e) => temperFamily(e.item) && isJewel(e.item) === jewel && isKit(e.item) === kit)
    .sort((a, b) => Number(b.equipped) - Number(a.equipped) || itemTier(b.item) - itemTier(a.item) || a.id - b.id));
  let worn = $state(true);
  const wornN = $derived(pieces.filter((e) => e.equipped).length);
  const onlyWorn = $derived(worn && wornN > 0);
  const shown = $derived(onlyWorn ? pieces.filter((e) => e.equipped) : pieces.filter((e) => !e.equipped));
  let pickedId = $state<number | null>(null);
  const e = $derived(shown.find((x) => x.id === pickedId) ?? shown[0]);
  const fam = $derived(e ? temperFamily(e.item) : null);
  let choice = $state<Record<string, string>>({});
  const m = $derived.by(() => { const x = temperOf(choice[fam ?? '']); return x && x.family === fam && x.id !== e?.temper ? x : null; });
  const skill = $derived(fam ? profLevel(me.profs?.[TEMPER_TRADE[fam]]) : 0);
  const art = (x: InventoryEntry, t = temperOf(x.temper)) => artColors(x.item, itemTier(x.item), t);
  const tool = $derived(e?.item.slot === 'tool');
  const list = $derived<Swatch[]>(!e || !fam ? [] : TEMPERS.filter((x) => x.family === fam).map((x) => {
    const need = temperUnits(e.item), h = have(x.id), s = TIER_NEED[x.tier - 1], now = e.temper === x.id;
    return { id: x.id, color: matColor(x.family, x.tier), name: natureName(x.word), sub: temperText(x, e.item, game.weaponTypes), title: game.resources[x.id]?.name,
      note: now ? __t('its temper now') : skill < s ? `${matName(x.family, x.tier)} · ${PROF_LABEL[TEMPER_TRADE[fam]]} ${s}` : `${matName(x.family, x.tier)} · ${h.toLocaleString()} / ${need}`,
      ok: now ? undefined : skill < s ? false : h >= need ? true : undefined, dim: !now && (skill < s || h < need) };
  }));
  const units = $derived(e ? temperUnits(e.item) : 0);
  /** v0.36.5: the hero's own workshop asks no fee, and works with pieces up to its grade. v0.37.3: a host asks their own price. */
  const own = $derived(ownAt(station));
  const above = $derived(!!e && !!own && itemTier(e.item) > own.tier);
  const fee = $derived(e ? Math.ceil(temperFee(e.item) * (own?.pct ?? 1)) : 0);
  const able = $derived(!!m && !above && skill >= TIER_NEED[m.tier - 1] && have(m.id) >= units && me.character.gold >= fee);
  // v0.37.6: the same bench sets hearts. No skill is asked for, the fee is the same.
  let hpick = $state('');
  const h = $derived.by(() => { const x = heartOf(hpick); return x && x.id !== e?.heart ? x : null; });
  const hearts = $derived<Swatch[]>(!e ? [] : HEARTS.map((x) => {
    const n = have(x.id), now = e.heart === x.id;
    return { id: x.id, color: x.color, name: heartName(x), sub: heartText(x, e.item, game.weaponTypes), note: now ? __t('its heart now') : n > 0 ? __t('you have {0}', [n.toLocaleString()]) : __t('found in {0}', [HEART_LANDS[x.element]]), ok: !now && n > 0 ? true : undefined, dim: !now && n < 1 };
  }));
  const hAble = $derived(!!h && !above && have(h.id) >= 1 && me.character.gold >= fee);
  async function setHeart() {
    if (!e || !h) return;
    const text = __t('{0}: {1}.', [e.item.name, heartName(h)]);
    if (await heartItem(e.id, h.id, station)) { toast(text); hpick = ''; }
  }
  async function go() {
    if (!e || !m) return;
    const word = m.word, name = e.item.name;
    if (await temperItem(e.id, m.id, station)) toast(__t('{0}: {1}.', [name, natureName(word)]));
  }

  // v0.39.3: phones: a line for the piece, one for its temper and one for its heart; each opens its list in a sheet. What was picked waits in the bar under the thumb.
  type Step = 'piece' | 'temper' | 'heart';
  let sheet = $state<Step | null>(null);
  const steps = $derived<Step[]>(kit ? ['piece', 'temper'] : ['piece', 'temper', 'heart']);
  const STEP = $derived<Record<Step, string>>({ piece: __t('Piece'), temper: jewel ? __t('Second stone') : tool ? __t('Handle') : kit ? __t('Lining') : __t('Temper'), heart: __t('Heart') });
  const NONE = $derived(jewel ? __t('No second stone') : tool ? __t('A plain handle') : kit ? __t('No lining') : __t('No temper'));
  const lines = $derived.by<Record<Step, { value: string; sub?: string; right?: string; tone?: '' | 'good' | 'bad' }>>(() => {
    const t = list.find((x) => x.id === (m?.id ?? e?.temper)), q = hearts.find((x) => x.id === (h?.id ?? e?.heart));
    return {
      piece: { value: e?.item.name ?? '', sub: e?.equipped ? __t('Worn') : __t('In the bag') },
      temper: { value: t?.name ?? NONE, sub: t?.sub, right: m ? __t('new') : '', tone: 'good' },
      heart: { value: q?.name ?? __t('No heart'), sub: q?.sub, right: h ? __t('new') : '', tone: 'good' },
    };
  });
</script>

<!-- The parts of the bench: under each other on a PC, each behind a line of its own on a phone (v0.39.3). -->
{#snippet choose()}
  {#if wornN && wornN < pieces.length}
    <div class="row cats"><button class="chip" class:sel={onlyWorn} aria-pressed={onlyWorn} onclick={() => (worn = true)}>Worn ({wornN})</button><button class="chip" class:sel={!onlyWorn} aria-pressed={!onlyWorn} onclick={() => (worn = false)}>In the bag ({pieces.length - wornN})</button></div>
  {/if}
  <div class="list">
    {#each shown as x (x.id)}
      <button class:on={x.id === e?.id} aria-pressed={x.id === e?.id} onclick={() => (pickedId = x.id)}>
        <ForgeArt picture={pictureFor(x.item)} body={art(x).body} temper={art(x).trim} heart={heartOf(x.heart)?.color} wood={art(x).wood} size={44} anvil={false} />
        <span class="w"><span class={x.rarity ?? x.item.rarity}>{x.name}</span><span class="small muted">{#if x.temper || x.heart}<TemperMark e={x} />{:else if jewel}no second stone{:else if x.item.slot === 'tool'}a plain handle{:else if kit}no lining{:else}no temper{/if}</span></span>
      </button>
    {/each}
  </div>
{/snippet}
{#snippet about(e: InventoryEntry)}<strong>{e.item.name}</strong><span class="small"><Metal t={itemTier(e.item)} of={e.item} /></span>{#if m}<span class="small"><strong>{natureName(m.word)}</strong> {temperText(m, e.item, game.weaponTypes)}</span>{:else if e.temper}<span class="small"><TemperMark e={{ temper: e.temper, temper_bonus: e.temper_bonus }} /></span>{/if}{#if h}<span class="small"><strong>{heartName(h)}</strong> {heartText(h, e.item, game.weaponTypes)}</span>{:else if e.heart}<span class="small"><TemperMark e={{ heart: e.heart, heart_bonus: e.heart_bonus }} /></span>{/if}{/snippet}
{#snippet temperCost(e: InventoryEntry, fam: NonNullable<ReturnType<typeof temperFamily>>)}
        <div class="small cost">
          {#if m}<span class:bad={have(m.id) < units} class:good={have(m.id) >= units}>{units} × {game.resources[m.id]?.name ?? m.id} <span class="muted">({have(m.id).toLocaleString()})</span></span>
          {:else}<span class="muted">{units} units of the material you pick</span>{/if}
          {#if above}<span class="bad">needs a better workshop</span>{/if}
          {#if fee}<span class:bad={me.character.gold < fee}>{fee.toLocaleString()} gold</span>{/if}
          {#if m && skill < TIER_NEED[m.tier - 1]}<span class="bad">{PROF_LABEL[TEMPER_TRADE[fam]]} {TIER_NEED[m.tier - 1]} (you: {skill})</span>{/if}
        </div>
        {#if e.temper && m}<p class="small muted">{tool ? __t('The old handle goes; its wood does not come back.') : kit ? __t('The old lining goes; its leather does not come back.') : __t('The old temper goes; its material does not come back.')}</p>{/if}
{/snippet}
{#snippet heartCost(e: InventoryEntry)}
        <div class="small cost">
          {#if h}<span class:bad={have(h.id) < 1} class:good={have(h.id) >= 1}>1 × {heartName(h)} <span class="muted">({have(h.id).toLocaleString()})</span></span>{:else}<span class="muted">one heart, no skill needed</span>{/if}
          {#if above}<span class="bad">needs a better workshop</span>{/if}
          {#if fee}<span class:bad={me.character.gold < fee}>{fee.toLocaleString()} gold</span>{/if}
        </div>
        {#if e.heart && h}<p class="small muted">The old heart is lost.</p>{/if}
{/snippet}

{#if !pieces.length}
  {#if jewel}<p class="small muted">You have no ring, necklace or artifact to set a stone or a heart into.</p>
  {:else if kit}<p class="small muted">You have no tool, belt or backpack to fit out.</p>
  {:else}<p class="small muted">You have nothing that takes a temper or a heart. Weapons, shields and armor do; jewelry has its own workshop, and tools get a handle at the General Workshop.</p>{/if}
{:else if screen.phone && e && fam}
  {@const look = dressed({ ...e, temper: m?.id ?? e.temper, heart: h?.id ?? e.heart })}
  <div class="fp">
    <div class="art"><ForgeArt picture={pictureFor(e.item)} body={look.ink.b} temper={look.ink.t} heart={look.heart} wood={look.ink.w} rich={look.rich} label={e.name} /><div class="about">{@render about(e)}</div></div>
    <div class="rows">
      {#each steps as s (s)}
        <PickRow label={STEP[s]} {...lines[s]} onclick={() => (sheet = s)}>
          {#snippet icon()}{#if s === 'piece'}<ForgeArt picture={pictureFor(e.item)} body={art(e).body} temper={art(e).trim} wood={art(e).wood} size={40} anvil={false} />{:else if s === 'temper'}<Dot kind="gem" color={list.find((x) => x.id === (m?.id ?? e.temper))?.color} />{:else}<Dot kind="glow" color={(h ?? heartOf(e.heart))?.color} />{/if}{/snippet}
        </PickRow>
      {/each}
    </div>
    <PhoneBar>
      {#if !m && !h}<p class="small muted">{kit ? __t('Open the line above and pick what goes in.') : __t('Open a line above and pick what goes in.')}</p>{/if}
      {#if m}{@render temperCost(e, fam)}<button class="primary go" disabled={game.busy || !able} onclick={go}>{__t('Give it the {0}', [natureName(m.word)])}</button>{/if}
      {#if h}{@render heartCost(e)}<button class="primary go" disabled={game.busy || !hAble} onclick={setHeart}>{__t('Set the {0}', [heartName(h)])}</button>{/if}
    </PhoneBar>
  </div>
  {#if sheet && steps.includes(sheet)}
    {@const next = steps[steps.indexOf(sheet) + 1] ?? null}
    {#key sheet}
    <StepSheet title={STEP[sheet]} onclose={() => (sheet = null)} next={next && STEP[next]} onnext={() => (sheet = next)}>
      {#snippet art()}<ForgeArt picture={pictureFor(e.item)} body={look.ink.b} temper={look.ink.t} heart={look.heart} wood={look.ink.w} rich={look.rich} size={58} anvil={false} />{/snippet}
      {#snippet now()}<div class="about">{@render about(e)}</div>{/snippet}
      {#if sheet === 'piece'}{@render choose()}
      {:else if sheet === 'temper'}<Swatches gem label={STEP.temper} {list} value={m?.id ?? e.temper ?? ''} onpick={(id) => (choice[fam] = id)} />
      {:else}<Swatches gem glow label="Heart" list={hearts} value={h?.id ?? e.heart ?? ''} onpick={(id) => (hpick = id)} />{/if}
    </StepSheet>
    {/key}
  {/if}
{:else}
  {@render choose()}
  {#if e && fam}
    {@const look = dressed({ ...e, temper: m?.id ?? e.temper, heart: h?.id ?? e.heart })}
    <div class="wrap"><div class="bench">
      <div class="art"><ForgeArt picture={pictureFor(e.item)} body={look.ink.b} temper={look.ink.t} heart={look.heart} wood={look.ink.w} rich={look.rich} label={e.name} /><div class="about">{@render about(e)}</div></div>
      <div class="side">
        <h5>{jewel ? __t('Set a second stone into it') : tool ? __t('Give it a new handle') : kit ? __t('Line it with leather') : __t('Temper it with {0}', [familyName(fam)])}</h5>
        <Swatches gem label={jewel ? __t('Second stone') : tool ? __t('Handle') : kit ? __t('Lining') : __t('Temper')} {list} value={m?.id ?? e.temper ?? ''} onpick={(id) => (choice[fam!] = id)} />
        {@render temperCost(e, fam)}
        <button class="primary" disabled={game.busy || !able} onclick={go}>{m ? __t('Give it the {0}', [natureName(m.word)]) : jewel ? __t('Pick a stone') : tool ? __t('Pick a wood') : kit ? __t('Pick a leather') : __t('Pick a temper')}</button>
        {#if !kit}
        <h5>Set a heart into it</h5>
        <Swatches gem glow label="Heart" list={hearts} value={h?.id ?? e.heart ?? ''} onpick={(id) => (hpick = id)} />
        {@render heartCost(e)}
        <button class="primary" disabled={game.busy || !hAble} onclick={setHeart}>{h ? __t('Set the {0}', [heartName(h)]) : __t('Pick a heart')}</button>
        {/if}
      </div>
    </div></div>
  {/if}
{/if}

<style>
  .chip { min-height: 34px; padding: 0 0.75rem; border-radius: 999px; font-size: 0.85rem; }
  .chip.sel { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 20%, transparent); }
  .cats { gap: 0.35rem; }
  .list { display: grid; grid-template-columns: repeat(auto-fill, minmax(15rem, 1fr)); gap: 0.35rem; max-height: 17rem; overflow-y: auto; }
  .list button { display: flex; align-items: center; gap: 0.5rem; padding: 0.3rem 0.5rem; text-align: left; white-space: normal; line-height: 1.25; min-width: 0; }
  .list button.on { border-color: var(--accent); background: var(--panel-2); }
  .w { display: grid; min-width: 0; overflow-wrap: anywhere; }
  .wrap { container-type: inline-size; }
  .bench { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.8rem 1.1rem; align-items: start; margin-top: 0.8rem; }
  .art { display: grid; grid-template-columns: 6.4rem minmax(0, 1fr); align-items: center; gap: 0.25rem 0.7rem; padding: 0.5rem 0.7rem; border: 1px solid var(--line); border-radius: 12px; background: radial-gradient(circle at 3.6rem 45%, rgb(255 255 255 / 0.07), transparent 7rem), #120e0c; }
  .art :global(.fa) { width: 100%; height: auto; }
  .about { display: grid; gap: 0.2rem; justify-items: start; }
  @container (min-width: 720px) { .bench { grid-template-columns: 15rem minmax(0, 1fr); } .art { grid-template-columns: minmax(0, 1fr); text-align: center; } .about { justify-items: center; } }
  .side { display: grid; gap: 0.55rem; min-width: 0; grid-template-columns: minmax(0, 1fr); }
  .side h5, .side p { margin: 0; }
  .side > button { justify-self: start; }
  /* v0.39.3: phones */
  .fp { display: flex; flex-direction: column; gap: 0.5rem; min-height: 100%; }
  .rows { display: grid; gap: 0.3rem; }
  .go { min-height: 3.1rem; font-size: 1.05rem; }
  @media (max-width: 860px) {
    .list { grid-template-columns: minmax(0, 1fr); max-height: none; overflow: visible; margin-top: 0.5rem; }
    .list button { min-height: 3.6rem; }
    .chip { min-height: 2.7rem; padding: 0 0.95rem; font-size: 0.95rem; }
  }
  .cost { display: flex; flex-wrap: wrap; gap: 0.2rem 0.9rem; }
</style>
