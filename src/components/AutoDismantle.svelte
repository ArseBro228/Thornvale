<script lang="ts">
  import { errText } from '../lib/logtext.svelte';
  // v0.11.3: auto-dismantle. Loot that matches a rule is taken apart the moment it drops.
  import { onDestroy } from 'svelte';
  import { supabase } from '../lib/supabase';
  import { dismantle, game, refresh, toast, resText } from '../lib/game.svelte';
  import { BONUS_INFO, RARITY_LABEL, SLOT_LABEL, type AutoSalvage, type SalvageRule } from '../lib/types';

  const me = $derived(game.me!);
  const DEFAULT: AutoSalvage = { on: false, keep: { enchanted: true, min_rarity: 'epic', better: true }, rules: [] };
  const clone = <T,>(x: T): T => JSON.parse(JSON.stringify(x));
  let cfg = $state<AutoSalvage>(clone(game.me?.auto_salvage ?? DEFAULT));
  let saved = $state(JSON.stringify(game.me?.auto_salvage ?? DEFAULT));
  const dirty = $derived(JSON.stringify(cfg) !== saved);
  let open = $state(localStorage.getItem('tv-autosalv-open') === '1');
  $effect(() => localStorage.setItem('tv-autosalv-open', open ? '1' : '0'));
  let editing = $state<number | null>(null);
  let preview = $state<{ id: number; rule: string }[] | null>(null);
  let busy = $state(false);
  // v0.18.0: any change to the rules makes an old bag check stale, so it is cleared.
  $effect(() => {
    JSON.stringify(cfg);
    preview = null;
  });

  const RARS = ['trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical'];
  const QUALS = ['crude', 'normal', 'fine', 'superior', 'masterwork'];
  const SLOTS = ['weapon', 'shield', 'head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'ring', 'necklace', 'artifact', 'belt', 'backpack', 'tool'];
  const ARMOR: Record<string, string> = { robe: 'Robe', light: 'Light', medium: 'Medium', heavy: 'Heavy', '-': 'No armor type' };
  const BONUS: Record<string, string> = {
    ...Object.fromEntries(Object.entries(BONUS_INFO).map(([k, v]) => [k, v.label])),
    str: 'Strength', agi: 'Agility', intellect: 'Intellect', vit: 'Vitality', dex: 'Dexterity', spirit: 'Spirit', resolve: 'Resolve', atk: 'Attack', def: 'Armor', hp_pct: 'Max HP',
    crit: 'Crit', dodge: 'Dodge', speed: 'Speed', double: 'Double strike', lifesteal: 'Lifesteal', spikes: 'Spikes',
  };
  const wtypes = $derived(Object.values(game.weaponTypes).sort((a, b) => (a.sort ?? 0) - (b.sort ?? 0)));

  function toggleIn(list: string[] | undefined, v: string): string[] {
    const l = list ?? [];
    return l.includes(v) ? l.filter((x) => x !== v) : [...l, v];
  }
  function addRule(preset?: SalvageRule) {
    if (cfg.rules.length >= 12) return;
    cfg.rules.push(preset ?? { name: `Rule ${cfg.rules.length + 1}`, on: true, rarities: ['trash', 'common'] });
    editing = cfg.rules.length - 1;
  }
  const PRESETS: { label: string; rule: SalvageRule }[] = [
    { label: 'All Junk', rule: { name: 'All Junk', on: true, rarities: ['trash'] } },
    { label: 'Junk + Common, no bonuses', rule: { name: 'Plain Junk + Common', on: true, rarities: ['trash', 'common'], max_bonuses: 0 } },
    { label: 'Low level (5+ below me)', rule: { name: 'Low level', on: true, rarities: ['trash', 'common', 'uncommon'], below: 5 } },
    { label: "Gear I can't use", rule: { name: "Can't use", on: true, rarities: ['trash', 'common', 'uncommon', 'rare'], unusable: true } },
    { label: 'Crude quality', rule: { name: 'Crude', on: true, qualities: ['crude'] } },
  ];
  function summary(r: SalvageRule): string {
    const p: string[] = [];
    p.push(r.rarities?.length ? r.rarities.map((x) => RARITY_LABEL[x] ?? x).join('/') : '⚠ ANY rarity');
    if (r.qualities?.length) p.push(r.qualities.join('/'));
    if (r.slots?.length) p.push(r.slots.map((s) => SLOT_LABEL[s as keyof typeof SLOT_LABEL] ?? s).join(', '));
    if (r.armor?.length) p.push(r.armor.map((a) => ARMOR[a]).join('/') + ' armor');
    if (r.wtypes?.length) p.push(r.wtypes.map((w) => game.weaponTypes[w]?.name ?? w).join(', '));
    if (r.lvl_min != null || r.lvl_max != null) p.push(`item lv ${r.lvl_min ?? 1}-${r.lvl_max ?? 40}`);
    if (r.below != null) p.push(`${r.below}+ levels below mine`);
    if (r.max_bonuses != null) p.push(`≤ ${r.max_bonuses} bonus lines`);
    if (r.unusable) p.push("only what I can't wear");
    if (r.name_has?.trim()) p.push(`name has "${r.name_has.trim()}"`);
    return p.join(' · ');
  }
  async function save() {
    busy = true;
    const { error } = await supabase.rpc('set_auto_salvage', { p_cfg: cfg });
    busy = false;
    if (error) return toast(errText(error), 'error');
    saved = JSON.stringify(cfg);
    toast('Auto-dismantle saved.');
    await refresh();
  }
  // v0.17.4: the on/off switch saves at once (it used to wait for Save, so leaving the tab
  // quietly switched auto-dismantle back off), and unsaved rule edits are kept when you leave.
  async function setOn(on: boolean) {
    cfg.on = on;
    const base = JSON.parse(saved) as AutoSalvage;
    base.on = on;
    busy = true;
    const { error } = await supabase.rpc('set_auto_salvage', { p_cfg: base });
    busy = false;
    if (error) { cfg.on = !on; return toast(errText(error), 'error'); }
    saved = JSON.stringify(base);
    if (game.me) game.me.auto_salvage = base;
    toast(on ? 'Auto-dismantle is on: new loot that matches a rule is taken apart.' : 'Auto-dismantle is off.');
  }
  onDestroy(() => {
    if (!dirty) return;
    const snap = JSON.parse(JSON.stringify(cfg)) as AutoSalvage;
    void supabase.rpc('set_auto_salvage', { p_cfg: snap }).then(({ error }) => {
      if (error) toast(`Auto-dismantle changes not saved: ${errText(error)}`, 'error');
      else { if (game.me) game.me.auto_salvage = snap; toast('Auto-dismantle changes saved.'); }
    });
  });
  async function check() {
    busy = true;
    const { data, error } = await supabase.rpc('auto_salvage_preview', { p_cfg: cfg });
    busy = false;
    if (error) return toast(errText(error), 'error');
    preview = data as { id: number; rule: string }[];
  }
  const previewItems = $derived((preview ?? []).map((p) => ({ ...p, e: me.inventory.find((e) => e.id === p.id) })).filter((x) => x.e));
  const previewYield = $derived.by(() => {
    const t: Record<string, number> = {};
    for (const x of previewItems) for (const [k, n] of Object.entries(x.e!.salvage ?? {})) t[k] = (t[k] ?? 0) + n;
    return t;
  });
  // v0.18.0: takes apart exactly the items listed by the check (it used to run the saved rules again,
  // which could take more or fewer items than the list showed).
  async function runNow() {
    const ids = previewItems.map((x) => x.id);
    if (!ids.length) return;
    if (!confirm(`Dismantle the ${ids.length} listed item${ids.length === 1 ? '' : 's'} from your bag now, into ${resText(previewYield)}?`)) return;
    busy = true;
    const r = await dismantle(ids);
    busy = false;
    if (r && !r.items) toast('Nothing to dismantle.');
    preview = null;
  }
  const num = (v: string) => (v.trim() === '' ? null : Math.max(0, Math.round(Number(v)) || 0));
</script>

<div class="panel stack ad">
  <div class="spread">
    <h3>🔨 Auto-dismantle <label class="small hdon" class:on={cfg.on} class:muted={!cfg.on}><input type="checkbox" checked={cfg.on} disabled={busy} onchange={(e) => setOn(e.currentTarget.checked)} /> {cfg.on ? 'on' : 'off'}</label></h3>
    <button class="link small" onclick={() => (open = !open)}>{open ? 'Hide' : 'Set up'}</button>
  </div>
  {#if open}
    <p class="small muted">Loot that matches any enabled rule is taken apart the moment it drops, and the materials go to your Resource Bag. Protections below always win. Locked items are never touched.</p>
    <label class="opt big"><input type="checkbox" checked={cfg.on} disabled={busy} onchange={(e) => setOn(e.currentTarget.checked)} /> <span>Auto-dismantle new loot <span class="muted small">(saved at once)</span></span></label>

    <h4>Always keep</h4>
    <div class="keep">
      <label class="opt"><input type="checkbox" checked={cfg.keep.enchanted ?? true} onchange={(e) => (cfg.keep.enchanted = e.currentTarget.checked)} /> <span>Enchanted items</span></label>
      <label class="opt"><input type="checkbox" checked={cfg.keep.better ?? false} onchange={(e) => (cfg.keep.better = e.currentTarget.checked)} /> <span>Items better than what I wear in that slot (or for an empty slot). Only gear I can wear now, of the weapon kind I use, and only the best copy</span></label>
      <label class="opt"><input type="checkbox" checked={cfg.keep.spikes ?? false} onchange={(e) => (cfg.keep.spikes = e.currentTarget.checked)} /> <span>Shields with Spikes</span></label>
      <label class="opt">
        <span>Rarity at or above</span>
        <select value={cfg.keep.min_rarity ?? ''} onchange={(e) => (cfg.keep.min_rarity = e.currentTarget.value || null)}>
          <option value="">(no limit)</option>
          {#each RARS.slice(1) as r (r)}<option value={r}>{RARITY_LABEL[r]}</option>{/each}
        </select>
      </label>
      <label class="opt">
        <span>Items with at least</span>
        <input type="number" min="0" max="9" class="n" value={cfg.keep.min_bonuses ?? ''} placeholder="–" oninput={(e) => (cfg.keep.min_bonuses = num(e.currentTarget.value))} />
        <span>bonus lines</span>
      </label>
      <div class="small muted">Items with any of these bonuses:</div>
      <div class="chips">
        {#each Object.entries(BONUS) as [k, label] (k)}
          <button class="chip" class:sel={cfg.keep.bonus_keys?.includes(k)} onclick={() => (cfg.keep.bonus_keys = toggleIn(cfg.keep.bonus_keys, k))}>{label}</button>
        {/each}
      </div>
    </div>

    <div class="spread"><h4>Rules <span class="muted small">{cfg.rules.length}/12</span></h4></div>
    {#if !cfg.rules.length}<p class="small muted">No rules yet: nothing is dismantled. Start from a preset or a blank rule.</p>{/if}
    {#each cfg.rules as r, ix (ix)}
      <div class="rule" class:off={r.on === false}>
        <div class="spread">
          <label class="opt"><input type="checkbox" checked={r.on !== false} onchange={(e) => (r.on = e.currentTarget.checked)} /> <strong>{r.name || `Rule ${ix + 1}`}</strong></label>
          <div class="row">
            <button class="small" onclick={() => (editing = editing === ix ? null : ix)}>{editing === ix ? 'Done' : 'Edit'}</button>
            <button class="small" aria-label="Remove rule" onclick={() => { cfg.rules.splice(ix, 1); editing = null; }}>✕</button>
          </div>
        </div>
        <div class="small muted">{summary(r)}</div>
        {#if !r.rarities?.length && r.on !== false}<div class="small anyr">⚠ No rarity picked: this rule can take items of every rarity{cfg.keep.min_rarity ? `, up to just below ${RARITY_LABEL[cfg.keep.min_rarity]} (your protection)` : ', even Legendary and Mythical'}.</div>{/if}
        {#if editing === ix}
          <div class="edit stack">
            <label class="opt"><span>Name</span><input type="text" maxlength="30" bind:value={r.name} /></label>
            <div class="small muted">Rarity (none picked = any)</div>
            <div class="chips">{#each RARS as x (x)}<button class="chip {x}" class:sel={r.rarities?.includes(x)} onclick={() => (r.rarities = toggleIn(r.rarities, x))}>{RARITY_LABEL[x]}</button>{/each}</div>
            <div class="small muted">Quality</div>
            <div class="chips">{#each QUALS as x (x)}<button class="chip" class:sel={r.qualities?.includes(x)} onclick={() => (r.qualities = toggleIn(r.qualities, x))}>{x}</button>{/each}</div>
            <div class="small muted">Slot</div>
            <div class="chips">{#each SLOTS as x (x)}<button class="chip" class:sel={r.slots?.includes(x)} onclick={() => (r.slots = toggleIn(r.slots, x))}>{SLOT_LABEL[x as keyof typeof SLOT_LABEL] ?? x}</button>{/each}</div>
            <div class="small muted">Armor type</div>
            <div class="chips">{#each Object.entries(ARMOR) as [x, label] (x)}<button class="chip" class:sel={r.armor?.includes(x)} onclick={() => (r.armor = toggleIn(r.armor, x))}>{label}</button>{/each}</div>
            <div class="small muted">Weapon type</div>
            <div class="chips">{#each wtypes as w (w.id)}<button class="chip" class:sel={r.wtypes?.includes(w.id)} onclick={() => (r.wtypes = toggleIn(r.wtypes, w.id))}>{w.name}</button>{/each}</div>
            <div class="nums">
              <label>Item level from <input type="number" min="1" max="40" class="n" value={r.lvl_min ?? ''} placeholder="1" oninput={(e) => (r.lvl_min = num(e.currentTarget.value))} /></label>
              <label>to <input type="number" min="1" max="40" class="n" value={r.lvl_max ?? ''} placeholder="40" oninput={(e) => (r.lvl_max = num(e.currentTarget.value))} /></label>
              <label>At least <input type="number" min="0" max="40" class="n" value={r.below ?? ''} placeholder="–" oninput={(e) => (r.below = num(e.currentTarget.value))} /> levels below mine</label>
              <label>At most <input type="number" min="0" max="9" class="n" value={r.max_bonuses ?? ''} placeholder="–" oninput={(e) => (r.max_bonuses = num(e.currentTarget.value))} /> bonus lines</label>
            </div>
            <label class="opt"><input type="checkbox" checked={r.unusable ?? false} onchange={(e) => (r.unusable = e.currentTarget.checked)} /> <span>Only items I can't wear (missing Strength, Agility, Intellect or proficiency)</span></label>
            <label class="opt"><span>Name contains</span><input type="text" maxlength="30" bind:value={r.name_has} placeholder="e.g. Rusty" /></label>
          </div>
        {/if}
      </div>
    {/each}
    {#if cfg.rules.length < 12}
      <div class="chips">
        <button class="small" onclick={() => addRule()}>+ Blank rule</button>
        {#each PRESETS as p (p.label)}<button class="small" onclick={() => addRule(clone(p.rule))}>+ {p.label}</button>{/each}
      </div>
    {/if}

    <div class="row acts">
      <button class="primary" disabled={busy || !dirty} onclick={save}>{dirty ? 'Save' : 'Saved'}</button>
      {#if dirty}<button disabled={busy} onclick={() => { cfg = JSON.parse(saved); editing = null; }}>Undo changes</button>{/if}
      <button disabled={busy} onclick={check}>Check my bag</button>
    </div>
    {#if preview}
      {#if !previewItems.length}<p class="small muted">Nothing in your bag matches these rules.</p>
      {:else}
        <p class="small">{previewItems.length} item{previewItems.length === 1 ? '' : 's'} in your bag match{previewItems.length === 1 ? 'es' : ''}: <span class="muted">{previewItems.slice(0, 12).map((x) => `${x.e!.name ?? x.e!.item.name} (${x.rule})`).join(', ')}{previewItems.length > 12 ? ', …' : ''}</span></p>
        <p class="small muted">They would give {resText(previewYield)}.</p>
        <button disabled={busy} onclick={runNow}>🔨 Dismantle these {previewItems.length} now</button>
      {/if}
    {/if}
  {/if}
</div>

<style>
  .ad h4 { margin: 0.4rem 0 0; }
  .on { color: var(--good); }
  .hdon { display: inline-flex; gap: 0.25rem; align-items: center; font-weight: 400; text-transform: none; cursor: pointer; }
  .opt { display: flex; gap: 0.4rem; align-items: center; flex-wrap: wrap; }
  .opt.big { font-weight: 600; }
  .keep { display: flex; flex-direction: column; gap: 0.35rem; }
  .chips { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .chip { padding: 0.15rem 0.55rem; min-height: 28px; font-size: 0.8rem; border-radius: 999px; }
  .chip.sel { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 18%, transparent); }
  .rule { background: var(--panel-2); border-radius: 8px; padding: 0.5rem 0.6rem; }
  .rule.off { opacity: 0.6; }
  .anyr { color: var(--bad); font-weight: 600; margin-top: 0.15rem; }
  .edit { margin-top: 0.4rem; gap: 0.35rem; }
  .nums { display: flex; flex-wrap: wrap; gap: 0.4rem 0.9rem; font-size: 0.85rem; }
  .n { width: 4.2rem; }
  .acts { flex-wrap: wrap; }
</style>
