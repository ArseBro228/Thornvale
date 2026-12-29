<script lang="ts">
  import { confirm } from '../lib/ask.svelte';
  // v0.18.1: one auto-dismantle rule, built as a sentence: "Dismantle <rarities> that <conditions>".
  // Nothing is live until "Save rule". A rule with no rarity needs the deliberate "Any rarity" pick.
  import { game } from '../lib/game.svelte';
  import { ARMOR, explain, QUALS, RARS, ruleName, ruleSentence, SLOTS } from '../lib/autosalv.svelte';
  import { QUALITY_LABEL, RARITY_LABEL, SLOT_LABEL, TIER_LEVELS, tierName, type AutoSalvage, type SalvageRule } from '../lib/types';

  let { rule, isNew, keep, onsave, ondelete, onback }: {
    rule: SalvageRule; isNew: boolean; keep: AutoSalvage['keep'];
    onsave: (r: SalvageRule) => void; ondelete: () => void; onback: () => void;
  } = $props();

  // svelte-ignore state_referenced_locally
  let r = $state<SalvageRule>(JSON.parse(JSON.stringify(rule)));
  // svelte-ignore state_referenced_locally
  const start = JSON.stringify(rule);
  // svelte-ignore state_referenced_locally
  let anyRarity = $state(!isNew && !rule.rarities?.length);
  const dirty = $derived(JSON.stringify(r) !== start);
  const wtypes = $derived(Object.values(game.weaponTypes).sort((a, b) => (a.sort ?? 0) - (b.sort ?? 0)));
  const wname = (id: string) => game.weaponTypes[id]?.name ?? id;
  const level = $derived(game.me?.character.level ?? 1);

  type Cond = 'qualities' | 'slots' | 'armor' | 'wtypes' | 'level' | 'below' | 'tier' | 'bonuses' | 'unusable' | 'name';
  const COND_LABEL: Record<Cond, string> = {
    below: 'Levels below mine', tier: 'Tool tier', bonuses: 'Bonus lines', qualities: 'Quality', slots: 'Slot', wtypes: 'Weapon type', armor: 'Armor type',
    level: 'Item level range', unusable: "Gear I can't wear yet", name: 'Name contains',
  };
  const has = (k: Cond): boolean => {
    switch (k) {
      case 'qualities': case 'slots': case 'armor': case 'wtypes': return r[k] !== undefined;
      case 'level': return r.lvl_min != null || r.lvl_max != null;
      case 'below': return r.below != null;
      case 'tier': return r.tool_tier_max != null;
      case 'bonuses': return r.max_bonuses != null;
      case 'unusable': return !!r.unusable;
      case 'name': return r.name_has !== undefined;
    }
  };
  const active = $derived((Object.keys(COND_LABEL) as Cond[]).filter((k) => has(k)));
  const free = $derived((Object.keys(COND_LABEL) as Cond[]).filter((k) => !active.includes(k)));
  function add(k: Cond) {
    switch (k) {
      case 'qualities': case 'slots': case 'armor': case 'wtypes': r[k] = []; break;
      case 'level': r.lvl_min = 1; r.lvl_max = Math.max(1, level - 5); break;
      case 'below': r.below = 5; break;
      case 'tier': r.tool_tier_max = 1; break;
      case 'bonuses': r.max_bonuses = 0; break;
      case 'unusable': r.unusable = true; break;
      case 'name': r.name_has = ''; break;
    }
  }
  function drop(k: Cond) {
    switch (k) {
      case 'qualities': case 'slots': case 'armor': case 'wtypes': delete r[k]; break;
      case 'level': delete r.lvl_min; delete r.lvl_max; break;
      case 'below': delete r.below; break;
      case 'tier': delete r.tool_tier_max; break;
      case 'bonuses': delete r.max_bonuses; break;
      case 'unusable': delete r.unusable; break;
      case 'name': delete r.name_has; break;
    }
  }
  const toggleIn = (l: string[] | undefined, v: string) => ((l ?? []).includes(v) ? (l ?? []).filter((x) => x !== v) : [...(l ?? []), v]);
  function pickRarity(x: string) {
    anyRarity = false;
    r.rarities = toggleIn(r.rarities, x).sort((a, b) => RARS.indexOf(a) - RARS.indexOf(b));
  }
  function pickAny() {
    anyRarity = !anyRarity;
    if (anyRarity) r.rarities = [];
  }
  const num = (v: string, lo: number, hi: number) => (v.trim() === '' ? null : Math.min(hi, Math.max(lo, Math.round(Number(v)) || 0)));
  const emptyList = $derived(active.some((k) => ['qualities', 'slots', 'armor', 'wtypes'].includes(k) && !(r[k as 'slots'] ?? []).length));
  const problem = $derived(
    !r.rarities?.length && !anyRarity ? 'Pick at least one rarity (or "Any rarity").'
      : emptyList ? 'A condition has nothing picked: pick something or remove it.'
        : r.name_has !== undefined && !r.name_has.trim() ? 'Type a name to look for, or remove that condition.'
          : '');
  /** The rule as it would be saved: empty lists removed. */
  const clean = (x: SalvageRule): SalvageRule => {
    const o = JSON.parse(JSON.stringify(x)) as SalvageRule;
    for (const k of ['qualities', 'slots', 'armor', 'wtypes'] as const) if (o[k] && !o[k]!.length) delete o[k];
    if (o.name_has !== undefined && !o.name_has.trim()) delete o.name_has;
    o.name = (o.name ?? '').trim();
    return o;
  };

  // "In your bag now": this rule alone, with your protections.
  let matches = $state<number | null>(null);
  let t: ReturnType<typeof setTimeout> | undefined;
  $effect(() => {
    const draft = clean(r);
    const ok = !problem;
    clearTimeout(t);
    t = setTimeout(async () => {
      if (!ok) return void (matches = null);
      const v = await explain({ on: true, keep, rules: [{ ...draft, on: true, name: 'x' }] });
      matches = v ? v.filter((x) => x.rule).length : null;
    }, 300);
    return () => clearTimeout(t);
  });

  async function back() {
    if (dirty && !await confirm('Discard your changes to this rule?', { yes: 'Discard', danger: true })) return;
    onback();
  }
  function save() {
    if (problem) return;
    const o = clean(r);
    if (!o.name) o.name = ruleName(o, wname);
    onsave(o);
  }
  async function del() {
    if (await confirm('Delete this rule?', { yes: 'Delete', danger: true })) ondelete();
  }
</script>

<div class="ed">
  <div class="edbar">
    <button onclick={back}>‹ Back</button>
    <strong class="ttl">{isNew ? 'New rule' : 'Edit rule'}</strong>
    <button class="primary" disabled={!!problem || (!dirty && !isNew)} onclick={save}>Save rule</button>
  </div>
  <div class="body">
    <p class="sentence">{ruleSentence(clean(r), wname)}</p>

    <section>
      <h3>Dismantle</h3>
      <div class="chips">
        {#each RARS as x (x)}
          <button class="chip" style="color: var(--{x})" class:on={r.rarities?.includes(x)} aria-pressed={!!r.rarities?.includes(x)} onclick={() => pickRarity(x)}>{RARITY_LABEL[x]}</button>
        {/each}
        <button class="chip anyc" class:on={anyRarity} aria-pressed={anyRarity} onclick={pickAny}>⚠ Any rarity</button>
      </div>
      {#if anyRarity}<p class="small warn">Every rarity, up to {keep.min_rarity ? `just below ${RARITY_LABEL[keep.min_rarity]} (your protection)` : 'Mythical: you have no rarity protection'}.</p>{/if}
    </section>

    {#each active as k (k)}
      <section class="cond">
        <div class="spread"><h3>{COND_LABEL[k]}</h3><button class="link small" onclick={() => drop(k)} aria-label="Remove {COND_LABEL[k]}">✕ remove</button></div>
        {#if k === 'qualities'}
          <div class="chips">{#each QUALS as x (x)}<button class="chip" class:on={r.qualities?.includes(x)} onclick={() => (r.qualities = toggleIn(r.qualities, x))}>{QUALITY_LABEL[x]}</button>{/each}</div>
        {:else if k === 'slots'}
          <div class="chips">{#each SLOTS as x (x)}<button class="chip" class:on={r.slots?.includes(x)} onclick={() => (r.slots = toggleIn(r.slots, x))}>{SLOT_LABEL[x as keyof typeof SLOT_LABEL] ?? x}</button>{/each}</div>
        {:else if k === 'armor'}
          <div class="chips">{#each Object.entries(ARMOR) as [x, label] (x)}<button class="chip" class:on={r.armor?.includes(x)} onclick={() => (r.armor = toggleIn(r.armor, x))}>{label}</button>{/each}</div>
        {:else if k === 'wtypes'}
          <div class="chips">{#each wtypes as w (w.id)}<button class="chip" class:on={r.wtypes?.includes(w.id)} onclick={() => (r.wtypes = toggleIn(r.wtypes, w.id))}>{w.name}</button>{/each}</div>
        {:else if k === 'level'}
          <div class="nums"><label>From <input type="number" min="1" max="40" value={r.lvl_min ?? ''} oninput={(e) => (r.lvl_min = num(e.currentTarget.value, 1, 40))} /></label>
            <label>to <input type="number" min="1" max="40" value={r.lvl_max ?? ''} oninput={(e) => (r.lvl_max = num(e.currentTarget.value, 1, 40))} /></label></div>
        {:else if k === 'below'}
          <div class="nums"><label>At least <input type="number" min="1" max="39" value={r.below ?? ''} oninput={(e) => (r.below = num(e.currentTarget.value, 1, 39) ?? 1)} /> levels below me</label>
            <span class="small muted">today: item level {Math.max(0, level - (r.below ?? 0))} or lower</span></div>
        {:else if k === 'tier'}
          <div class="nums"><label>Up to <select value={r.tool_tier_max ?? 1} onchange={(e) => (r.tool_tier_max = Number(e.currentTarget.value))}>
            {#each TIER_LEVELS as _, i (i)}<option value={i + 1}>{i + 1}: {tierName(i + 1)}</option>{/each}</select></label></div>
          <p class="small muted">Only tools of this tier or lower. Tools have no item level, so this is how a rule tells old tools from new ones.</p>
        {:else if k === 'bonuses'}
          <div class="nums"><label>At most <select value={r.max_bonuses ?? 0} onchange={(e) => (r.max_bonuses = Number(e.currentTarget.value))}>
            {#each [0, 1, 2, 3, 4] as n (n)}<option value={n}>{n === 0 ? 'none (plain items)' : n}</option>{/each}</select> bonus lines</label></div>
        {:else if k === 'unusable'}
          <p class="small muted">Only items you can't put on now (missing Strength, Agility, Intellect, Dexterity or weapon skill).</p>
        {:else if k === 'name'}
          <input type="text" maxlength="30" placeholder="e.g. Rusty" bind:value={r.name_has} />
        {/if}
      </section>
    {/each}

    {#if free.length}
      <select class="addc" aria-label="Add a condition" value="" onchange={(e) => { const k = e.currentTarget.value as Cond; e.currentTarget.value = ''; if (k) add(k); }}>
        <option value="">+ Add a condition…</option>
        {#each free as k (k)}<option value={k}>{COND_LABEL[k]}</option>{/each}
      </select>
    {/if}

    {#if problem}<p class="small warn">{problem}</p>
    {:else}<p class="small">In your bag now: <strong>{matches ?? '…'}</strong> item{matches === 1 ? '' : 's'} would go by this rule <span class="muted">(after your protections)</span>.</p>{/if}

    <section>
      <h3>Name <span class="muted small">(optional)</span></h3>
      <input type="text" maxlength="30" placeholder="e.g. Low level" bind:value={r.name} />
    </section>
    {#if !isNew}<button class="danger del" onclick={del}>Delete rule</button>{/if}
  </div>
</div>

<style>
  .ed { flex: 1; display: flex; flex-direction: column; min-height: 0; }
  .edbar { display: flex; align-items: center; gap: 0.6rem; padding: 0.5rem 1rem; border-bottom: 1px solid var(--line); }
  .edbar button { min-height: 44px; }
  .ttl { flex: 1; text-align: center; }
  .body { flex: 1; overflow-y: auto; padding: 0.8rem 1rem 1.5rem; display: flex; flex-direction: column; gap: 0.9rem; }
  .edbar, .body > * { flex-shrink: 0; }
  .sentence { margin: 0; padding: 0.6rem 0.8rem; border-radius: 10px; background: var(--panel-2); border-left: 3px solid var(--accent); font-size: 1.02rem; }
  section { display: flex; flex-direction: column; gap: 0.45rem; }
  section h3 { margin: 0; font-size: 0.8rem; text-transform: uppercase; letter-spacing: 0.08em; color: var(--muted); }
  .cond { padding: 0.55rem 0.7rem; border: 1px solid var(--line); border-radius: 10px; }
  .chips { display: flex; flex-wrap: wrap; gap: 0.5rem; }
  .chip.on::before { content: '✓ '; }
  .anyc { color: var(--bad-text); }
  .warn { color: var(--bad-text); margin: 0; }
  .nums { display: flex; flex-wrap: wrap; gap: 0.5rem 1rem; align-items: center; }
  .nums input { width: 4.5rem; }
  .addc { min-height: 44px; align-self: flex-start; }
  .del { align-self: flex-start; min-height: 44px; }
</style>
