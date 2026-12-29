<script lang="ts">
  import { holdFocus } from '../lib/modal';
  import { tabKeys } from '../lib/tabkeys';
  import { store } from '../lib/store';
  import { confirm } from '../lib/ask.svelte';
  // v0.18.1: the auto-dismantle settings, redesigned (direction B of the UX review): Simple mode is a
  // rarity ladder, Rules mode lists rules as sentences, protections are shared, and the bag below
  // shows live what would go and what stays. Everything saves at once with a short Undo, except a
  // rule being edited, which goes live on "Save rule".
  import { dismantle, game, lockItem, resText } from '../lib/game.svelte';
  import {
    asSimple, explain, fromSimple, KEEP_WHY, LADDER, RARS, ruleSentence, salv, saveSalvage, SIMPLE_BELOW, undoSalvage, type SimpleCfg,
  } from '../lib/autosalv.svelte';
  import { BONUS_INFO, groupLabel, RARITY_LABEL, type AutoSalvage, type BonusKey, type SalvageRule } from '../lib/types';
  import ItemIcon from './ItemIcon.svelte';
  import SalvageRuleEditor from './SalvageRuleEditor.svelte';

  const me = $derived(game.me!);
  const c = $derived(salv.cfg);
  const simple = $derived(asSimple(c));
  let mode = $state<'simple' | 'rules'>(store.get('tv-salv-mode') === 'rules' || !asSimple(salv.cfg) ? 'rules' : 'simple');
  $effect(() => store.set('tv-salv-mode', mode));
  let editing = $state<{ ix: number | null; rule: SalvageRule } | null>(null);
  const clone = <T,>(x: T): T => JSON.parse(JSON.stringify(x));
  const wname = (id: string) => game.weaponTypes[id]?.name ?? id;

  async function close() {
    if (editing && !await confirm('Leave without saving this rule?', { yes: 'Leave', danger: true })) return;
    editing = null;
    salv.open = false;
  }
  const edit = (f: (n: AutoSalvage) => void, what?: string) => {
    const n = clone(c);
    f(n);
    return saveSalvage(n, what);
  };

  // --- on / off -----------------------------------------------------------
  const setOn = (on: boolean) => edit((n) => (n.on = on), on ? 'Auto-dismantle is on' : 'Auto-dismantle is off');

  // --- Simple ---------------------------------------------------------------
  function pickSimple(s: SimpleCfg) {
    const n = fromSimple(c, s);
    // The first level picked on empty settings also switches it on: that is what the player wants.
    if (!c.rules.length && s.upto && !c.on) n.on = true;
    return saveSalvage(n, !c.rules.length && s.upto && !c.on ? 'Auto-dismantle is on' : 'Saved');
  }
  const sIx = $derived(simple?.upto ? LADDER.indexOf(simple.upto) : -1);
  // v0.43.8: a rarity protection at or below the picked level wins over it; say so instead of promising more.
  const guard = $derived(c.keep.min_rarity ? RARS.indexOf(c.keep.min_rarity) : -1);
  const held = $derived(sIx >= 0 && guard >= 0 && guard <= sIx);

  // --- Rules ------------------------------------------------------------------
  const PRESETS: { label: string; rule: SalvageRule }[] = [
    { label: 'All Junk', rule: { name: 'All Junk', on: true, rarities: ['trash'] } },
    { label: 'Plain Junk and Common', rule: { name: 'Plain Junk + Common', on: true, rarities: ['trash', 'common'], max_bonuses: 0 } },
    { label: `Low level (${SIMPLE_BELOW}+ below me)`, rule: { name: 'Low level', on: true, rarities: ['trash', 'common', 'uncommon'], below: SIMPLE_BELOW } },
    { label: "Gear I can't wear yet", rule: { name: "Can't use", on: true, rarities: ['trash', 'common', 'uncommon', 'rare'], unusable: true } },
    { label: 'Crude quality', rule: { name: 'Crude', on: true, rarities: ['trash', 'common', 'uncommon'], qualities: ['crude'] } },
    { label: 'Tools up to Rare', rule: { name: 'Tools', on: true, rarities: ['trash', 'common', 'uncommon', 'rare'], slots: ['tool'] } },
  ];
  async function saveRule(rule: SalvageRule) {
    if (!editing) return;
    const ix = editing.ix;
    const ok = await edit((n) => {
      if (ix == null) n.rules.push(rule);
      else n.rules[ix] = rule;
    }, ix == null ? 'Rule added' : 'Rule saved');
    if (ok) editing = null;
  }
  async function deleteRule() {
    if (!editing || editing.ix == null) return void (editing = null);
    const ix = editing.ix;
    if (await edit((n) => n.rules.splice(ix, 1), 'Rule deleted')) editing = null;
  }
  async function toSimple() {
    if (!await confirm(`Simple mode replaces your ${c.rules.length} rule${c.rules.length === 1 ? '' : 's'} with one rarity level. Your protections stay. Go on?`)) return;
    if (await pickSimple({ upto: 'trash', plain: false, low: false })) mode = 'simple';
  }

  // --- Protections --------------------------------------------------------------
  const GROUPS = [...new Set(Object.values(BONUS_INFO).map((b) => b.group))];
  const kept = $derived(c.keep.bonus_keys ?? []);

  // --- Your bag right now -------------------------------------------------------
  const rows = $derived.by(() => {
    const inv = new Map(me.inventory.map((e) => [e.id, e]));
    return (salv.verdicts ?? []).map((v) => ({ v, e: inv.get(v.id) })).filter((x) => x.e)
      .sort((a, b) => Number(!a.v.rule) - Number(!b.v.rule));
  });
  const going = $derived(rows.filter((r) => r.v.rule));
  const staying = $derived(rows.length - going.length);
  // Loot that drops (or items sold) while the sheet is open: check the bag again.
  let seenBag = -1;
  $effect(() => {
    const n = me.inventory.length;
    if (seenBag >= 0 && n !== seenBag) void explain();
    seenBag = n;
  });
  let showAll = $state(false);
  const shown = $derived(showAll ? rows : rows.slice(0, 8));
  const yieldOf = $derived.by(() => {
    const t: Record<string, number> = {};
    for (const x of going) for (const [k, n] of Object.entries(x.e!.salvage ?? {})) t[k] = (t[k] ?? 0) + n;
    return t;
  });
  let running = $state(false);
  async function runNow() {
    const ids = going.map((x) => x.v.id);
    if (!ids.length || !await confirm(`Dismantle these ${ids.length} item${ids.length === 1 ? '' : 's'} from your bag now, into ${resText(yieldOf)}? This can't be undone.`, { yes: 'Dismantle', danger: true })) return;
    running = true;
    await dismantle(ids);
    running = false;
    await explain();
  }
  async function lock(id: number) {
    await lockItem(id, true);
    await explain();
  }
  const why = (k: string | undefined) => (k ? (KEEP_WHY[k] ?? k) : '');
</script>

<div class="backdrop" role="presentation" onclick={(e) => e.target === e.currentTarget && close()}>
  <div class="sheet" role="dialog" aria-modal="true" aria-label="Auto-dismantle" tabindex="-1" {@attach holdFocus} onkeydown={(e) => e.key === 'Escape' && close()}>
    <header>
      <h2>🔨 Auto-dismantle</h2>
      <label class="sw" class:on={c.on}>
        <input type="checkbox" checked={c.on} disabled={salv.saving} onchange={(e) => setOn(e.currentTarget.checked)} />
        <span class="track"><span class="knob"></span></span><span class="swl">{c.on ? 'On' : 'Off'}</span>
      </label>
      <button class="x" onclick={close} aria-label="Close">✕</button>
    </header>

    {#if editing}
      <SalvageRuleEditor rule={editing.rule} isNew={editing.ix == null} keep={c.keep} onsave={saveRule} ondelete={deleteRule} onback={() => (editing = null)} />
    {:else}
      <div class="body">
        {#if !c.on}
          <p class="intro">{c.rules.length ? 'Auto-dismantle is off: every drop goes to your bag (or is left behind when the bag is full). Switch it on above.' : 'Pick what to dismantle and it is taken apart the moment it drops, even with a full bag, and the materials go to your Resource Bag. Locked and worn gear is never touched.'}</p>
        {/if}

        <div class="tabs" role="tablist" aria-label="Kind of settings" use:tabKeys>
          <button role="tab" aria-selected={mode === 'simple'} class:sel={mode === 'simple'} onclick={() => (mode = 'simple')}>Simple</button>
          <button role="tab" aria-selected={mode === 'rules'} class:sel={mode === 'rules'} onclick={() => (mode = 'rules')}>Rules{c.rules.length && !simple ? ` (${c.rules.length})` : ''}</button>
        </div>

        {#if mode === 'simple'}
          {#if simple}
            <section>
              <h3>Dismantle new drops up to</h3>
              <div class="ladder" role="radiogroup" aria-label="Dismantle up to">
                <button role="radio" aria-checked={!simple.upto} class:sel={!simple.upto} disabled={salv.saving} onclick={() => pickSimple({ ...simple, upto: null })}>Nothing</button>
                {#each LADDER as r, i (r)}
                  <button role="radio" aria-checked={simple.upto === r} style="color: var(--{r})" class:sel={simple.upto === r} class:inc={sIx >= i} disabled={salv.saving} onclick={() => pickSimple({ ...simple, upto: r })}>{RARITY_LABEL[r]}</button>
                {/each}
              </div>
              {#if held}
                <div class="held">
                  <p class="small">Your rarity protection below keeps {RARITY_LABEL[RARS[guard]]} and better, so {guard === 1 ? 'only Junk is dismantled.' : `only Junk to ${RARITY_LABEL[RARS[guard - 1]]} is dismantled.`}</p>
                  <button disabled={salv.saving} onclick={() => edit((n) => (n.keep.min_rarity = RARS[sIx + 1]))}>Let {RARITY_LABEL[simple.upto!]} go too</button>
                </div>
              {:else if simple.upto}
                <p class="small muted">{simple.upto === 'trash' ? 'Only Junk is dismantled.' : `Junk to ${RARITY_LABEL[simple.upto]} is dismantled.`}
                  {RARITY_LABEL[RARS[sIx + 1]]} and better always stay.</p>
              {/if}
              <label class="row-opt"><input type="checkbox" checked={simple.plain} disabled={!simple.upto || salv.saving} onchange={(e) => pickSimple({ ...simple, plain: e.currentTarget.checked })} />
                <span><strong>Only plain items</strong> <span class="muted">(no bonus lines)</span></span></label>
              <label class="row-opt"><input type="checkbox" checked={simple.low} disabled={!simple.upto || salv.saving} onchange={(e) => pickSimple({ ...simple, low: e.currentTarget.checked })} />
                <span><strong>Only if {SIMPLE_BELOW}+ levels below me</strong> <span class="muted">(today: item level {Math.max(0, me.character.level - SIMPLE_BELOW)} or lower)</span></span></label>
            </section>
          {:else}
            <section class="custom">
              <p>You use custom rules ({c.rules.length}). Simple mode would replace them with one rarity level.</p>
              <div class="row"><button onclick={() => (mode = 'rules')}>Show my rules</button><button class="danger" onclick={toSimple}>Switch to simple</button></div>
            </section>
          {/if}
        {:else}
          <section>
            <h3>Rules</h3>
            <p class="small muted">A drop is dismantled if <strong>any</strong> rule matches it, unless something below protects it.</p>
            {#each c.rules as r, ix (ix)}
              <div class="rule" class:off={r.on === false}>
                <label class="sw small" title={r.on === false ? 'Rule is off' : 'Rule is on'}>
                  <input type="checkbox" checked={r.on !== false} disabled={salv.saving} onchange={(e) => edit((n) => (n.rules[ix].on = e.currentTarget.checked), e.currentTarget.checked ? 'Rule on' : 'Rule off')} aria-label="Rule on" />
                  <span class="track"><span class="knob"></span></span>
                </label>
                <button class="rtext" onclick={() => (editing = { ix, rule: clone(r) })}>
                  <span>{ruleSentence(r, wname)}</span>
                  {#if !r.rarities?.length}<span class="anyr">⚠ Any rarity: only your protections stop it</span>{/if}
                  <span class="muted small">{r.name || `Rule ${ix + 1}`}{salv.verdicts ? ` · takes ${going.filter((x) => x.v.rule === (r.name?.trim() || `Rule ${ix + 1}`)).length} in your bag now` : ''}</span>
                </button>
                <span class="chev" aria-hidden="true">›</span>
              </div>
            {:else}
              <p class="small muted">No rules yet. Start from a preset, or write your own.</p>
            {/each}
            {#if c.rules.length < 12}
              <div class="row adds">
                <button onclick={() => (editing = { ix: null, rule: { name: '', on: true, rarities: ['trash'] } })}>+ New rule</button>
                <select aria-label="Add a preset rule" value="" onchange={(e) => { const p = PRESETS[Number(e.currentTarget.value)]; e.currentTarget.value = ''; if (p) void edit((n) => n.rules.push(clone(p.rule)), 'Rule added'); }}>
                  <option value="">+ From a preset…</option>
                  {#each PRESETS as p, i (i)}<option value={i}>{p.label}</option>{/each}
                </select>
              </div>
            {:else}<p class="small muted">12 rules is the most you can have.</p>{/if}
          </section>
        {/if}

        <section>
          <h3>Never dismantle</h3>
          <label class="row-opt"><input type="checkbox" checked={c.keep.enchanted ?? true} disabled={salv.saving} onchange={(e) => edit((n) => (n.keep.enchanted = e.currentTarget.checked))} />
            <span><strong>Enchanted items</strong></span></label>
          <label class="row-opt"><input type="checkbox" checked={c.keep.tempered ?? true} disabled={salv.saving} onchange={(e) => edit((n) => (n.keep.tempered = e.currentTarget.checked))} />
            <span><strong>Tempered items</strong> <span class="muted small">many tools are tempered: untick to take them apart too, and half of the temper's material comes back</span></span></label>
          <label class="row-opt"><input type="checkbox" checked={c.keep.hearted ?? true} disabled={salv.saving} onchange={(e) => edit((n) => (n.keep.hearted = e.currentTarget.checked))} />
            <span><strong>Items with a heart</strong> <span class="muted small">taken apart, a heart is saved one time in two</span></span></label>
          <label class="row-opt"><input type="checkbox" checked={c.keep.tools ?? false} disabled={salv.saving} onchange={(e) => edit((n) => (n.keep.tools = e.currentTarget.checked))} />
            <span><strong>Tools</strong> <span class="muted small">keeps every pickaxe, rod, needle and other tool</span></span></label>
          <label class="row-opt"><input type="checkbox" checked={c.keep.better ?? false} disabled={salv.saving} onchange={(e) => edit((n) => (n.keep.better = e.currentTarget.checked))} />
            <span><strong>Possible upgrades</strong> <span class="muted small">gear you can wear now that is better than what you wear, or may be: when in doubt it stays (also what fills an empty slot); weapons only of the kind you fight with; only the best copy. A tool stays unless the one you work with, or a copy in your bag, is at least as good in every way</span></span></label>
          <label class="row-opt"><input type="checkbox" checked={c.keep.spikes ?? false} disabled={salv.saving} onchange={(e) => edit((n) => (n.keep.spikes = e.currentTarget.checked))} />
            <span><strong>Shields with Spikes</strong></span></label>
          <label class="row-opt sel-opt"><span><strong>Rarity</strong></span>
            <select value={c.keep.min_rarity ?? ''} disabled={salv.saving} class:warnsel={!c.keep.min_rarity} onchange={(e) => edit((n) => (n.keep.min_rarity = e.currentTarget.value || null))}>
              {#each RARS.slice(1) as r (r)}<option value={r}>{RARITY_LABEL[r]} and better</option>{/each}
              <option value="">⚠ No rarity protection</option>
            </select></label>
          <label class="row-opt sel-opt"><span><strong>Many bonus lines</strong></span>
            <select value={c.keep.min_bonuses ?? ''} disabled={salv.saving} onchange={(e) => edit((n) => (n.keep.min_bonuses = e.currentTarget.value ? Number(e.currentTarget.value) : null))}>
              <option value="">Off</option>
              {#each [1, 2, 3, 4, 5] as k (k)}<option value={k}>{k} or more lines</option>{/each}
            </select></label>
          <div class="row-opt col"><span><strong>Items with any of these bonuses</strong></span>
            <div class="chips">
              {#each kept as k (k)}<button class="chip on" onclick={() => edit((n) => (n.keep.bonus_keys = kept.filter((x) => x !== k)))} aria-label="Stop keeping {BONUS_INFO[k as BonusKey]?.label ?? k}">{BONUS_INFO[k as BonusKey]?.label ?? k} ✕</button>{/each}
              <select aria-label="Add a bonus to keep" value="" onchange={(e) => { const k = e.currentTarget.value; e.currentTarget.value = ''; if (k) void edit((n) => (n.keep.bonus_keys = [...kept, k])); }}>
                <option value="">+ Add a bonus…</option>
                {#each GROUPS as g (g)}
                  <optgroup label={groupLabel(g)}>
                    {#each Object.entries(BONUS_INFO).filter(([k, b]) => b.group === g && !kept.includes(k)) as [k, b] (k)}<option value={k}>{b.label}</option>{/each}
                  </optgroup>
                {/each}
              </select>
            </div>
          </div>
          <p class="small muted">🔒 Locked and worn items are never touched.</p>
        </section>

        <section class="bag">
          <div class="spread"><h3>Your bag right now</h3>
            {#if salv.verdicts}<span class="small"><strong class:badc={going.length}>{going.length} would go</strong> · {staying} stay</span>{/if}</div>
          {#if !salv.verdicts}<p class="small muted">{salv.failed ? "Couldn't check your bag right now." : 'Checking your bag…'}</p>
          {:else if !rows.length}<p class="small muted">Your bag is empty.</p>
          {:else}
            {#if !c.on && going.length}<p class="small muted">Auto-dismantle is off, so this is what it <em>would</em> do.</p>{/if}
            <ul class="items">
              {#each shown as x (x.v.id)}
                {@const e = x.e!}
                <li class:go={!!x.v.rule}>
                  <ItemIcon e={e} size={26} />
                  <span class="nm {e.rarity ?? e.item.rarity}">{e.name ?? e.item.name}</span>
                  <span class="fate small">{#if x.v.rule}🔨 <span class="muted">by</span> {x.v.rule}{:else}✓ <span class="muted">{why(x.v.keep)}</span>{/if}</span>
                  {#if x.v.rule}<button class="lk" title="Lock it so nothing can dismantle or sell it" aria-label="Lock {e.name ?? e.item.name}" disabled={game.busy} onclick={() => lock(e.id)}>🔒</button>{/if}
                </li>
              {/each}
            </ul>
            {#if rows.length > 8}<button class="link small" onclick={() => (showAll = !showAll)}>{showAll ? 'Show less' : `Show all ${rows.length}`}</button>{/if}
          {/if}
        </section>
      </div>
      {#if salv.undo || going.length}<footer>
        {#if salv.undo}
          <div class="saved" role="status"><span>✓ {salv.undo.note}</span><button class="link" onclick={undoSalvage}>Undo</button></div>
        {/if}
        {#if going.length}
          <button class="primary" disabled={running || game.busy} onclick={runNow}>🔨 Dismantle these {going.length} now</button>
          <span class="small muted" title={resText(yieldOf)}>→ {Object.values(yieldOf).reduce((a, b) => a + b, 0)} materials for your Resource Bag</span>
        {/if}
      </footer>{/if}
    {/if}
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; z-index: 62; padding-inline: var(--notch-l) var(--notch-r); background: rgba(0, 0, 0, 0.55); display: flex; justify-content: flex-end; }
  .sheet { width: min(580px, 100vw); height: 100%; background: var(--panel); border-left: 1px solid var(--line); display: flex; flex-direction: column; box-shadow: -10px 0 30px rgba(0, 0, 0, 0.5); }
  header { display: flex; align-items: center; gap: 0.75rem; padding: 0.7rem 1rem; border-bottom: 1px solid var(--line); background: var(--panel); }
  header h2 { margin: 0; flex: 1; font-size: 1.15rem; }
  .x { min-width: 44px; min-height: 44px; }
  .body { flex: 1; overflow: hidden auto; padding: 0.8rem 1rem 1rem; display: flex; flex-direction: column; gap: 1rem; }
  footer { border-top: 1px solid var(--line); padding: 0.6rem 1rem calc(0.6rem + env(safe-area-inset-bottom)); display: flex; flex-wrap: wrap; align-items: center; gap: 0.5rem 0.8rem; background: var(--panel); }
  header, footer, .body > * { flex-shrink: 0; }
  section { display: flex; flex-direction: column; gap: 0.5rem; }
  section h3 { margin: 0; font-size: 0.8rem; text-transform: uppercase; letter-spacing: 0.08em; color: var(--muted); }
  .intro { margin: 0; padding: 0.6rem 0.8rem; border-radius: 10px; background: var(--panel-2); border: 1px solid var(--line); }
  .tabs { display: flex; gap: 0; border: 1px solid var(--line); border-radius: 10px; overflow: hidden; align-self: flex-start; }
  .tabs button { border: 0; border-radius: 0; min-height: 40px; padding: 0 1.2rem; background: transparent; }
  .tabs button.sel { background: color-mix(in srgb, var(--accent) 22%, transparent); color: var(--accent); font-weight: 600; }
  .ladder { display: grid; grid-template-columns: repeat(5, minmax(0, 1fr)); border: 1px solid var(--line); border-radius: 10px; overflow: hidden; }
  .ladder button { border: 0; border-radius: 0; border-left: 1px solid var(--line); min-height: 48px; padding: 0 0.2rem; font-size: 0.9rem; background: var(--panel-2); }
  @media (max-width: 480px) { .ladder button { min-width: 0; font-size: max(0.74rem, var(--fs-min)); line-height: 1.15; overflow-wrap: anywhere; hyphens: auto; } }
  .ladder button:first-child { border-left: 0; color: var(--muted); }
  .ladder button.inc { background: color-mix(in srgb, currentColor 16%, var(--panel-2)); }
  .ladder button.sel { box-shadow: inset 0 -3px 0 currentColor; font-weight: 700; }
  .ladder button:first-child.sel { background: var(--chosen); color: var(--text); box-shadow: inset 0 -3px 0 var(--accent); }
  .row-opt { display: flex; gap: 0.6rem; align-items: flex-start; min-height: 40px; padding: 0.25rem 0; cursor: pointer; }
  .row-opt input[type='checkbox'] { flex: none; width: 22px; height: 22px; margin: 0.1rem 0 0; }
  .row-opt.sel-opt { align-items: center; justify-content: space-between; }
  .row-opt.col { flex-direction: column; gap: 0.4rem; cursor: default; }
  .row-opt .muted.small { display: block; }
  .warnsel { border-color: var(--bad); color: var(--bad-text); }
  .warnc { color: var(--accent); }
  .chips { display: flex; flex-wrap: wrap; gap: 0.5rem; align-items: center; }
  .held { display: flex; flex-direction: column; align-items: flex-start; gap: 0.4rem; padding: 0.6rem 0.8rem; border-radius: 10px; border: 1px solid var(--accent); }
  .held p { margin: 0; }
  .held button { min-height: 44px; }
  .custom { padding: 0.7rem 0.8rem; border: 1px dashed var(--line); border-radius: 10px; }
  .custom p { margin: 0; }
  .rule { display: flex; align-items: center; gap: 0.6rem; background: var(--panel-2); border: 1px solid var(--line); border-radius: 10px; padding: 0.4rem 0.6rem; }
  .rule.off .rtext { opacity: 0.55; }
  .rtext { flex: 1; display: flex; flex-direction: column; align-items: flex-start; gap: 0.15rem; text-align: left; border: 0; background: transparent; padding: 0.35rem 0; min-height: 44px; font: inherit; color: inherit; }
  .chev { color: var(--muted); font-size: 1.3rem; }
  .anyr { color: var(--bad-text); font-size: 0.85rem; font-weight: 600; }
  .adds { flex-wrap: wrap; gap: 0.5rem; }
  .adds select, .adds button { min-height: 44px; }
  .items { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 0.25rem; }
  .items li { display: grid; grid-template-columns: auto minmax(0, 1fr) auto auto; align-items: center; gap: 0.5rem; padding: 0.3rem 0.5rem; border-radius: 8px; background: var(--panel-2); }
  .items li.go { border-left: 3px solid var(--bad); }
  .items .nm { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .items .fate { white-space: nowrap; text-align: right; }
  .lk { min-width: 36px; min-height: 36px; padding: 0; }
  .badc { color: var(--bad-text); }
  .saved { display: flex; gap: 0.6rem; align-items: center; width: 100%; font-size: 0.9rem; color: var(--good); }
  .saved .link { margin-left: auto; font-weight: 600; }
  .sw { display: inline-flex; align-items: center; gap: 0.4rem; cursor: pointer; }
  .sw input { position: absolute; opacity: 0; width: 1px; height: 1px; }
  .sw .track { width: 46px; height: 26px; border-radius: 999px; background: var(--line); position: relative; transition: background 0.15s; }
  .sw .knob { position: absolute; top: 3px; left: 3px; width: 20px; height: 20px; border-radius: 50%; background: var(--text); transition: left 0.15s; }
  .sw input:checked + .track { background: var(--good); }
  .sw input:checked + .track .knob { left: 23px; }
  .sw input:focus-visible + .track { outline: 2px solid var(--accent); outline-offset: 2px; }
  .sw.small .track { width: 40px; height: 24px; }
  .sw.small .knob { width: 18px; height: 18px; }
  .sw.small input:checked + .track .knob { left: 19px; }
  .swl { font-weight: 600; min-width: 2em; }
  .sw.on .swl { color: var(--good); }
  @media (max-width: 720px) {
    .sheet { width: 100vw; border-left: 0; }
    .items .fate { max-width: 45vw; overflow: hidden; text-overflow: ellipsis; }
  }
</style>
