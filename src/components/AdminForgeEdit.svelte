<script lang="ts">
  // v0.44.3: the form of the Free Forge, with the piece as it will be seen beside it.
  import AdminForgeMake from './AdminForgeMake.svelte';
  import AdminItemPicker from './AdminItemPicker.svelte';
  import Fold from './Fold.svelte';
  import ItemDetails from './ItemDetails.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { adminItems } from '../lib/adminitems.svelte';
  import { applyDefaults, canBase, draftFromBase, draftFromDesign, fields, FORGE_KEYS, isShare, lineMax, lineText, payload, preview, STATS, STAT_LABEL, wears, type Draft, type ForgeDefaults, type ForgeDesign } from '../lib/adminforge';
  import { adminCall, game, toast } from '../lib/game.svelte';
  import { reforges, smiths } from '../lib/forgerules';
  import { lookKey, looksFor } from '../lib/gearlook';
  import { trObj } from '../lib/i18n/index.svelte';
  import { shapedId, shapeOf, shapesFor } from '../lib/shapes';
  import { BONUS_GROUPS, BONUS_INFO, itemTier, QUALITY_LABEL, rarityName, type BonusKey, type ItemTemplate, type Quality, type Rarity } from '../lib/types';
  import { untrack } from 'svelte';

  let { design = null, onsaved, oncancel }: { /** the design that is changed; null makes a new one */ design?: ForgeDesign | null; onsaved: (d: ForgeDesign) => void; oncancel: () => void } = $props();

  const RARITIES: Rarity[] = ['trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical', 'secret'];
  const COLORS = ['#c9ced6', '#e2b552', '#a8673c', '#3f4452', '#2f7d8f', '#7d44a8', '#a8323a', '#2f7a44', '#e9e3d3'];
  const QUALITIES: Quality[] = ['crude', 'normal', 'fine', 'superior', 'masterwork'];
  const PARTS = [{ key: 'color', label: 'Body' }, { key: 'trim', label: 'Trim' }, { key: 'glow', label: 'Glow' }] as const;
  const labels = trObj(STAT_LABEL);

  let picked = $state('');
  let choosing = $state(untrack(() => !design));
  let draft = $state<Draft | null>(null);
  const baseId = $derived(design?.base_id ?? picked);
  const base = $derived(adminItems.list.find((t) => t.id === baseId) ?? null);
  const bases = $derived(adminItems.list.filter(canBase));

  // The form of a design that is changed is filled once, when its base has arrived.
  $effect(() => {
    if (design && base) untrack(() => (draft ??= draftFromDesign($state.snapshot(design) as ForgeDesign, base)));
  });

  function useBase() {
    const t = adminItems.list.find((x) => x.id === picked);
    if (!t) return;
    const fresh = draftFromBase(t);
    // A name typed already stays when the base is changed.
    if (draft?.name && draft.name !== draft.given) fresh.name = draft.name;
    draft = fresh;
    choosing = false;
    void follow(true);
  }

  // v0.44.4: the numbers come from the game's own rules (admin_forge_defaults), asked for again whenever rarity, item level,
  // quality or a tool's tier changes. Only the answer to the newest question is used.
  let asked = 0, wantLines = false;
  let reckoning = $state(false);
  async function follow(lines: boolean) {
    if (!draft || !base) return;
    wantLines ||= lines;
    const n = ++asked;
    reckoning = true;
    const d = await adminCall<ForgeDefaults>('admin_forge_defaults', { p_base: base.id, p_rarity: draft.rarity, p_level: Math.round(draft.min_level || base.min_level),
      p_quality: draft.quality, p_tool_tier: base.slot === 'tool' ? Math.round(draft.nums.tool_tier || 1) : null, p_shape: draft.shape || null });
    if (n !== asked) return;
    reckoning = false;
    if (d && draft) draft = applyDefaults(draft, d, wantLines);
    wantLines = false;
  }
  /** A shape brings its own name, look, plus and minus: the numbers and the lines are asked for again. */
  function setShape(id: string) {
    if (!draft || !base) return;
    const s = shapeOf(id), same = draft.shape === id;
    draft.shape = id;
    draft.look = s ? lookKey({ ...base, id: shapedId(base.id, s) }) : lookKey(base);
    if (!same) void follow(true);
  }
  function setRarity(r: Rarity) {
    if (!draft || draft.rarity === r) return;
    draft.rarity = r;
    void follow(true);
  }
  /** A number typed by hand is the admin's own from now on. */
  function typed(k: string) {
    if (draft && !draft.typed.includes(k)) draft.typed = [...draft.typed, k];
  }
  /** The field was left: emptied, it takes the game's number again. */
  function left(k: string) {
    if (!draft) return;
    const v = k === 'value' ? draft.value : draft.nums[k];
    if (v === null || v === undefined) {
      draft.typed = draft.typed.filter((x) => x !== k);
      void follow(false);
    } else if (k === 'tool_tier') void follow(true);
  }
  function takeBack() {
    if (!draft) return;
    draft.typed = [];
    void follow(false);
  }

  let lineKey = $state<BonusKey>('crit');
  let lineValue = $state(5);
  function addLine() {
    if (!draft || !lineValue) return;
    const lim = lineMax(lineKey), v = Math.max(-lim, Math.min(lim, lineValue));
    draft.bonus = { ...draft.bonus, [lineKey]: isShare(lineKey) ? Math.round(v * 1000) / 100000 : v };
    draft.rolled = draft.rolled.filter((k) => k !== lineKey);
  }
  function dropLine(k: string) {
    if (!draft) return;
    const { [k]: _, ...rest } = draft.bonus;
    draft.bonus = rest;
    draft.rolled = draft.rolled.filter((x) => x !== k);
  }

  const entry = $derived(draft && base ? preview(draft, base, game.weaponTypes) : null);
  const looks = $derived(base ? looksFor(base) : []);
  const withLook = (t: ItemTemplate, look: string) => ({ ...t, forge: { ...t.forge, look } });
  const ready = $derived(!!draft && !!base && draft.name.trim().length >= 2);

  async function save() {
    if (!draft || !base || !ready || reckoning) return;
    const d = await adminCall<ForgeDesign>('admin_forge_save', { p_design: payload(draft, base), p_id: design?.id ?? null });
    if (!d) return;
    toast(design ? 'Design saved.' : 'Forged. Now give it to someone.');
    onsaved(d);
  }
</script>

<div class="edit" class:solo={!entry || choosing}>
  <div class="panel stack form">
    <div class="spread">
      <h3>{design ? 'Change the design' : 'New exclusive item'}</h3>
      <button class="link" onclick={oncancel}>Cancel</button>
    </div>

    <section class="stack">
      <h4>1. Built on</h4>
      {#if !adminItems.list.length}
        <p class="muted small">Loading…</p>
      {:else if choosing}
        <p class="muted small">Pick the piece it starts from. It starts as the game makes it, with its own numbers, and you can change all of it below.</p>
        <AdminItemPicker items={bases} bind:value={picked} />
        <div class="row">
          <button class="primary" disabled={!picked} onclick={useBase}>Build on this</button>
          {#if draft}<button onclick={() => (choosing = false)}>Keep the old one</button>{/if}
        </div>
      {:else if base}
        <div class="row chosen">
          <ItemIcon of={base} size={34} />
          <span class={base.rarity}>{base.name}</span>
          <span class="muted small">lv {base.min_level}</span>
          {#if !design}<button class="link small" onclick={() => (choosing = true)}>Change</button>{/if}
        </div>
        {#if draft}
          <AdminForgeMake {base} level={draft.min_level} toolTier={draft.nums.tool_tier} shape={draft.shape} temper={draft.temper} heart={draft.heart}
            onshape={setShape} ontemper={(id) => (draft!.temper = id)} onheart={(id) => (draft!.heart = id)} />
        {/if}
      {/if}
    </section>

    {#if draft && base && !choosing}
      <section class="stack">
        <h4>2. Name and rank</h4>
        <label class="field">Name <input type="text" maxlength="60" bind:value={draft.name} /></label>
        <label class="field">Description <textarea rows="2" maxlength="300" bind:value={draft.flavor}></textarea></label>
        <div class="row" role="group" aria-label="Rarity">
          {#each RARITIES as r (r)}<button class="chip r {r}" class:on={draft.rarity === r} aria-pressed={draft.rarity === r} onclick={() => setRarity(r)}>{rarityName(r)}</button>{/each}
        </div>
        <div class="row two">
          <label class="field">Item level <input type="number" min="1" max="90" bind:value={draft.min_level} onchange={() => follow(true)} /></label>
          {#if base.slot !== 'holder'}
            <label class="field">Quality
              <select bind:value={draft.quality} onchange={() => follow(false)}>
                {#each QUALITIES as q (q)}<option value={q}>{QUALITY_LABEL[q]}</option>{/each}
              </select>
            </label>
          {/if}
        </div>
      </section>

      <section class="stack">
        <h4>3. Numbers</h4>
        <p class="muted small">They follow rarity, item level and quality, as in the game. A number you type stays; empty its field to take it back.</p>
        {#if base.slot === 'holder'}<p class="muted small">The game gives no storage a bonus for its rarity or quality.</p>{/if}
        <div class="nums">
          {#each STATS as k (k)}
            <label class="num" class:own={draft.typed.includes(k)}>{labels[k]} <input type="number" bind:value={draft.nums[k]} oninput={() => typed(k)} onchange={() => left(k)} /></label>
          {/each}
          {#each fields(base.slot, draft.nums) as x (x.key)}
            <label class="num" class:own={draft.typed.includes(x.key)}>{x.label}{x.unit ? ` ${x.unit}` : ''} <input type="number" step="any" bind:value={draft.nums[x.key]} oninput={() => typed(x.key)} onchange={() => left(x.key)} /></label>
          {/each}
        </div>
        {#if draft.typed.length}<div class="row"><button class="link small" onclick={takeBack}>Use the game's numbers</button></div>{/if}
      </section>

      <section class="stack">
        <h4>4. Extra lines</h4>
        {#if Object.keys(draft.bonus).length}
          <ul class="lines">
            {#each Object.entries(draft.bonus) as [k, v] (k)}
              <li><span>{lineText(k, v)}</span><button class="link" aria-label="Remove line" onclick={() => dropLine(k)}>×</button></li>
            {/each}
          </ul>
        {:else}<p class="muted small">None yet: lifesteal, critical hits, experience and the like.</p>{/if}
        <div class="row">
          <select bind:value={lineKey} aria-label="Line" style="flex:1;min-width:11rem">
            {#each BONUS_GROUPS as g (g)}
              <optgroup label={g}>
                {#each FORGE_KEYS.filter((k) => BONUS_INFO[k].group === g) as k (k)}<option value={k}>{BONUS_INFO[k].label}</option>{/each}
              </optgroup>
            {/each}
          </select>
          <input type="number" step="any" bind:value={lineValue} aria-label="How much" style="width:6rem" />
          <span class="muted small pct">{isShare(lineKey) ? '%' : ''}</span>
          <button onclick={addLine}>Add line</button>
        </div>
        {#if base.slot !== 'holder' && draft.rarity !== 'trash'}<div class="row"><button class="link small" onclick={() => follow(true)}>Roll the lines again</button></div>{/if}
      </section>

      <section class="stack">
        <h4>5. Look</h4>
        {#if entry && looks.length > 1 && base.slot !== 'mount' && !shapesFor(base).length}
          <div class="looks" role="radiogroup" aria-label="Look">
            {#each looks as k (k)}
              <button role="radio" aria-checked={draft.look === k} aria-label={k} class="look" class:on={draft.look === k} onclick={() => (draft!.look = k)}>
                <ItemIcon of={withLook(entry.item, k)} size={46} />
              </button>
            {/each}
          </div>
        {/if}
        {#each PARTS as part (part.key)}
          <div class="row swatches" role="group" aria-label={part.label}>
            <span class="small part">{part.label}</span>
            <button class="chip" class:on={!draft[part.key]} aria-pressed={!draft[part.key]} onclick={() => (draft![part.key] = '')}>Usual</button>
            {#each COLORS as c (c)}<button class="sw" class:on={draft[part.key] === c} aria-pressed={draft[part.key] === c} aria-label={c} style="background:{c}" onclick={() => (draft![part.key] = c)}></button>{/each}
            <input type="color" aria-label="Another color" value={draft[part.key] || '#888888'} oninput={(e) => (draft![part.key] = e.currentTarget.value.toLowerCase())} />
          </div>
        {/each}
      </section>

      <section class="stack">
        <h4>6. Rules</h4>
        <label class="check"><input type="checkbox" bind:checked={draft.bound} /> Stays with its hero: it cannot be sold, traded or dropped</label>
        {#if wears(base.slot)}<label class="check"><input type="checkbox" bind:checked={draft.unbreakable} /> Never wears down</label>{/if}
        {#if reforges(base.slot)}
          <label class="check"><input type="checkbox" bind:checked={draft.reforge} /> Can be reforged: a workshop takes it a tier up, for materials and gold</label>
          {#if draft.reforge && entry && itemTier(entry.item) >= 18}<p class="muted small">It is of the last tier already, so there is nothing to reforge it into.</p>{/if}
        {/if}
        {#if smiths(base.slot)}<label class="check"><input type="checkbox" bind:checked={draft.upgrade} /> Can be upgraded at the smith (+1, +2 and on)</label>{/if}
        <label class="field narrow">How many may ever exist <input type="number" min="1" placeholder="no limit" bind:value={draft.max_copies} /></label>
        <Fold id="forge-req" plain title="What a hero needs to wear it, and its price">
          <div class="nums">
            <label class="num" class:own={draft.typed.includes('req_str')}>Strength <input type="number" min="0" bind:value={draft.nums.req_str} oninput={() => typed('req_str')} onchange={() => left('req_str')} /></label>
            <label class="num" class:own={draft.typed.includes('req_dex')}>Dexterity <input type="number" min="0" bind:value={draft.nums.req_dex} oninput={() => typed('req_dex')} onchange={() => left('req_dex')} /></label>
            <label class="num" class:own={draft.typed.includes('req_agi')}>Agility <input type="number" min="0" bind:value={draft.nums.req_agi} oninput={() => typed('req_agi')} onchange={() => left('req_agi')} /></label>
            <label class="num" class:own={draft.typed.includes('req_int')}>Intellect <input type="number" min="0" bind:value={draft.nums.req_int} oninput={() => typed('req_int')} onchange={() => left('req_int')} /></label>
            <label class="num" class:own={draft.typed.includes('prof_level')}>Weapon or armor skill <input type="number" min="0" bind:value={draft.nums.prof_level} oninput={() => typed('prof_level')} onchange={() => left('prof_level')} /></label>
            {#if !draft.bound}<label class="num" class:own={draft.typed.includes('value')}>Junk Dealer's price <input type="number" min="0" bind:value={draft.value} oninput={() => typed('value')} onchange={() => left('value')} /></label>{/if}
          </div>
        </Fold>
      </section>

      <div class="row">
        <button class="primary" disabled={game.busy || reckoning || !ready} onclick={save}>{design ? 'Save changes' : 'Forge it'}</button>
        <span class="muted small">{design ? 'The copies that heroes have change with it.' : 'It costs nothing.'}</span>
      </div>
    {/if}
  </div>

  {#if entry && !choosing}
    <aside class="see" aria-label="Preview">
      <div class="big"><ItemIcon e={entry} size={120} /></div>
      <ItemDetails {entry} compare={false} />
    </aside>
  {/if}
</div>

<style>
  .edit { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-4); align-items: start; }
  @container (min-width: 720px) {
    .edit:not(.solo) { grid-template-columns: minmax(0, 1fr) minmax(15rem, 19rem); }
    .see { position: sticky; top: var(--s-3); }
  }
  @container (max-width: 719px) { .big { display: none; } }
  section { gap: var(--s-2); border-top: 1px solid var(--line); padding-top: var(--s-3); }
  h4 { margin: 0; font-size: var(--fs-3); }
  .chosen { align-items: center; gap: var(--s-2); }
  .field { display: flex; flex-direction: column; gap: 0.2rem; font-size: var(--fs-2); color: var(--muted); }
  .field.narrow { max-width: 14rem; }
  .two { gap: var(--s-2); }
  .two .field { flex: 1; min-width: 8rem; max-width: 14rem; }
  .num.own { color: var(--accent); }
  .num.own input { border-color: var(--accent); }
  .field input, .field textarea { width: 100%; box-sizing: border-box; }
  .nums { display: grid; grid-template-columns: repeat(auto-fill, minmax(8rem, 1fr)); gap: var(--s-2); }
  .num { display: flex; flex-direction: column; justify-content: flex-end; gap: 0.2rem; font-size: var(--fs-1); color: var(--muted); min-width: 0; }
  .num input { width: 100%; box-sizing: border-box; }
  .lines { list-style: none; margin: 0; padding: 0; display: flex; flex-wrap: wrap; gap: var(--s-1); }
  .lines li { display: inline-flex; gap: var(--s-1); align-items: center; border: 1px solid var(--line); border-radius: var(--r-2); padding: 0.1rem 0.5rem; color: var(--accent); font-size: var(--fs-2); }
  .pct { width: 1rem; }
  .looks { display: flex; flex-wrap: wrap; gap: var(--s-1); max-height: 13rem; overflow: auto; padding: 2px; }
  .look { padding: 3px; line-height: 0; }
  .look.on { border-color: var(--accent); box-shadow: 0 0 0 1px var(--accent) inset; }
  .swatches { align-items: center; gap: var(--s-1); }
  .part { width: 3.2rem; color: var(--muted); }
  .sw { width: 1.45rem; height: 1.45rem; min-height: 0; padding: 0; border-radius: 50%; border: 2px solid var(--line); flex: none; }
  .sw.on { border-color: var(--text); box-shadow: 0 0 0 2px var(--accent); }
  input[type='color'] { width: 2.2rem; height: 1.6rem; padding: 0; border: 1px solid var(--line); border-radius: var(--r-1); background: none; }
  .check { display: flex; gap: var(--s-2); align-items: flex-start; font-size: var(--fs-2); }
  .check input { margin: 0.12rem 0 0; width: 18px; height: 18px; min-height: 0; padding: 0; flex: none; }
  .big { display: flex; justify-content: center; padding: var(--s-2) 0; }
  .see { display: flex; flex-direction: column; gap: var(--s-2); min-width: 0; }
  .chip.r { color: var(--rc, inherit); }
  .chip.r.trash { --rc: var(--trash); } .chip.r.common { --rc: var(--common); } .chip.r.uncommon { --rc: var(--uncommon); } .chip.r.rare { --rc: var(--rare); }
  .chip.r.epic { --rc: var(--epic); } .chip.r.legendary { --rc: var(--legendary); } .chip.r.mythical { --rc: var(--mythical); } .chip.r.secret { --rc: var(--secret); }
  .chip.r.on { border-color: var(--rc); background: color-mix(in srgb, var(--rc) 14%, transparent); }
  .trash { color: var(--trash); } .common { color: var(--common); } .uncommon { color: var(--uncommon); } .rare { color: var(--rare); }
  .epic { color: var(--epic); } .legendary { color: var(--legendary); } .mythical { color: var(--mythical); } .secret { color: var(--secret); }
</style>
