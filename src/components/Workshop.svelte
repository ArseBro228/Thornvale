<script lang="ts">
  import ItemDetails from './ItemDetails.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  // v0.10.7: four workshops, each with its own trade (Arsen's update 6, point 12).
  // Enchanting and runes moved to the Enhancement Center (the old Smithy).
  // v0.15.3: jewelry has a workshop of its own, and alchemy is done at the Herb Garden.
  import { act, craft, game, serverNow } from '../lib/game.svelte';
  import ProfProgress from './ProfProgress.svelte';
  import { trData } from '../lib/i18n/index.svelte';
  import { itemCat } from '../lib/itemsort';
  import { craftAim, craftAimCost, craftExc, craftFail, craftQuality, craftSecs, qualityChances, QUALITIES, QUALITY_LABEL, RARITY_ORDER, rarityName, PROF_LABEL, profLevel, TIER_LEVELS, type ProfSheet, type Recipe, type Station } from '../lib/types';
  import { supabase } from '../lib/supabase';

  let { npc = 'tilda', station: at = null }: { npc?: string | null; station?: Station | null } = $props();

  const me = $derived(game.me!);
  const have = (id: string) => me.resources?.[id] ?? 0;
  const resName = (id: string) => game.resources[id]?.name ?? id;

  type Kind = Recipe['kind'];
  const KIND_LABEL: Record<Kind, string> = { material: 'Materials', tool: 'Tools', medicine: '⚗ Alchemy', weapon: 'Weapons', armor: 'Armor', ammo: 'Arrows', gear: 'Gear', jewelry: 'Jewelry' };
  const KIND_BLURB: Record<string, string> = {
    'general:material': 'Smelt ore into ingots, saw logs into planks, tan hides into leather, cut gems.',
    'general:gear': 'Backpacks and belts, made by Leatherworking. Crafted pieces roll quality and rarity, so a good pack carries more.',
    'general:tool': 'Pickaxes for mines, woodaxes for timber, sickles for herbs, rods for fishing. Better tools, better hauls.',
    'alchemy:material': 'Transmute three herbs of a tier into one of the next.',
    'alchemy:medicine': 'Every salve, draught, mana potion, oil, charm and flask, plus brews no shop sells. Herbalism and Alchemy give a chance of extra brews.',
    'melee:weapon': 'Swords, axes, daggers, maces, polearms, quarterstaves, brass knuckles and spiked gauntlets. Crafted pieces roll quality and rarity, so they can beat the shop.',
    'melee:armor': 'Heavy and medium armor and every shield, spiked ones too, with a rolled quality and rarity.',
    'ranged:weapon': 'Bows and lutes of every tier, with a rolled quality and rarity.',
    'ranged:armor': 'Light armor for archers, skirmishers and bards, feathered hats included.',
    'ranged:ammo': 'Arrows, from planks and a little metal for the heads. They go straight to your quiver.',
    'arcane:weapon': 'Staves, wands, grimoires, scythes and totems, with a rolled quality and rarity.',
    'arcane:armor': 'Robes and the rest of a caster\'s wardrobe, bone circlets included.',
    'jewelry:jewelry': 'Rings and pendants (Gemcutting) and artifacts (Enchanting), with a rolled quality and rarity.',
    'arcane:material': 'Fuse three essences into one of the next tier, or split one into two of the tier below.',
  };
  const STATIONS: Record<Station, { name: string; who: string; quote: string; kinds: Kind[] }> = {
    general: { name: 'General Workshop', who: 'Tilda Brandt', kinds: ['material', 'tool', 'gear'],
      quote: 'Bring me the stuff, pay for the coal, and use my benches. Peaceful work only: weapons are next door.' },
    melee: { name: 'Melee Workshop', who: 'Brann Ironhand', kinds: ['weapon', 'armor'],
      quote: 'Steel for people who like to stand close. Ingots in, edges out.' },
    ranged: { name: 'Ranged Workshop', who: 'Ysolde Quill', kinds: ['weapon', 'ammo', 'armor'],
      quote: 'A good bow is light, a good arrow is straight, and a good archer is somewhere else when the swinging starts.' },
    arcane: { name: 'Arcane Workshop', who: 'Orrin Vael', kinds: ['weapon', 'armor', 'material'],
      quote: 'Mind the essence. It remembers who spilled it.' },
    jewelry: { name: 'Jewelry Workshop', who: 'Linnea Goldwright', kinds: ['jewelry'],
      quote: 'Small work, steady hands. Bring ingots and cut gems, and do not breathe on the bench.' },
    alchemy: { name: 'Herb Garden', who: 'Alchemy bench', kinds: ['medicine', 'material'],
      quote: 'Pick it, dry it, boil it, bottle it. Mind the kettle, and do not step on the beds.' },
  };
  const NPC_STATION: Record<string, Station> = { tilda: 'general', brann: 'melee', ysolde: 'ranged', orrin: 'arcane', linnea: 'jewelry', herbalist: 'alchemy' };
  const station = $derived<Station>(at ?? NPC_STATION[npc ?? 'tilda'] ?? 'general');
  const S = $derived(STATIONS[station]);
  const mine = $derived(game.recipes.filter((r) => (r.station ?? 'general') === station));
  const kinds = $derived(S.kinds.filter((k) => mine.some((r) => r.kind === k)));

  let picked = $state<Kind | null>(null);
  const tab = $derived<Kind>(picked && kinds.includes(picked) ? picked : (kinds[0] ?? 'material'));
  $effect(() => {
    const saved = localStorage.getItem(`tv-workshop-${station}`) as Kind | null;
    picked = saved;
  });
  function pick(k: Kind) { picked = k; localStorage.setItem(`tv-workshop-${station}`, k); }

  // v0.15.4: what a recipe makes, in full, under its row.
  let openRecipe = $state<string | null>(null);
  let tier = $state<number | 0>(0);
  let group = $state('');
  const extraPct = $derived(Math.min(60, 0.5 * profLevel(me.profs?.herbalism) + 0.25 * profLevel(me.profs?.alchemy)).toFixed(1).replace(/\.0$/, ''));
  let onlyCan = $state(false);

  /** How many times the recipe can be made from the Resource Bag and purse. */
  const lacks = (r: Recipe) => !!r.prof && profLevel(me.profs?.[r.prof]) < (r.prof_level ?? 0);
  // v0.16.0: anything may be attempted; below the asked level the work mostly fails. Jobs take time.
  const timed = $derived(me.character.craft_job !== undefined);
  const tb = (prof: string | null | undefined, eff: string) =>
    !prof ? 0 : game.trainings.filter((t) => t.kind === 'prof' && t.master === prof && t.effect === eff).reduce((a, t) => a + t.per_rank * (me.trainings?.[t.id] ?? 0), 0);
  const plv = (r: Recipe) => (r.prof ? profLevel(me.profs?.[r.prof]) : 0);
  const failP = (r: Recipe) => (r.prof ? craftFail(plv(r), r.prof_level ?? 0, tb(r.prof, 'craft_safe')) : 0);
  const excP = (r: Recipe) => (r.prof ? craftExc(plv(r), r.prof_level ?? 0, tb(r.prof, 'craft_exc')) : 0);
  const secsOf = (r: Recipe) => craftSecs(r.kind, r.tier, plv(r), tb(r.prof, 'craft_speed'));
  const pc = (v: number) => `${Math.round(v * 100)}%`;
  const dur = (s: number) => (s >= 3600 ? `${Math.floor(s / 3600)}h ${Math.round((s % 3600) / 60)}m` : s >= 60 ? `${Math.floor(s / 60)}m ${Math.round(s % 60)}s` : `${Math.round(s * 10) / 10}s`);
  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 500); return () => clearInterval(t); });
  const job = $derived(me.character.action === 'craft' ? me.character.craft_job ?? null : null);
  const jobStart = $derived(job && me.character.action_started_at ? new Date(me.character.action_started_at).getTime() : 0);
  const jobEnd = $derived(job && me.character.action_ends_at ? new Date(me.character.action_ends_at).getTime() : 0);
  const jobDone = $derived(job ? Math.min(job.n, Math.floor((now - jobStart) / 1000 / Math.max(1, job.secs))) : 0);
  const jobLeft = $derived(Math.max(0, (jobEnd - now) / 1000));
  const last = $derived(me.character.craft_last ?? null);
  function canMake(r: Recipe) {
    if (!timed && lacks(r)) return 0;
    let n = Infinity;
    for (const [k, v] of Object.entries(r.inputs)) n = Math.min(n, Math.floor(have(k) / needOf(r, v)));
    if (r.gold > 0) n = Math.min(n, Math.floor(me.character.gold / goldOf(r)));
    return Number.isFinite(n) ? n : 0;
  }
  // v0.16.1: Craft takes a quantity, and Craft max makes all that materials, gold and bag space allow.
  /**
   * Mirrors craft_batch_max(). v0.31.3: it was 500 and cut big jobs short; now it is only a guard (100,000), and a
   * job is bound by materials, gold and room. A server without migration 0223 still quietly makes 500 at most.
   */
  const BATCH_MAX = 100000;
  const bagBound = (r: Recipe) => r.out_kind === 'item' && r.kind !== 'ammo';
  const bagFree = $derived(me.bag ? Math.max(0, me.bag.capacity - me.bag.used) : Infinity);
  // v0.31.3: a recipe that gives back more than it takes (splitting essence) must fit in the Resource Bag,
  // or the server would drop what does not fit.
  const resFree = $derived(Math.max(0, (me.res_cap ?? 10000) - Object.values(me.resources ?? {}).reduce((a, b) => a + b, 0)));
  const resGrow = (r: Recipe) => (r.out_kind === 'resource' ? r.out_qty - Object.values(r.inputs).reduce((a, v) => a + needOf(r, v), 0) : 0);
  const resBound = (r: Recipe) => resGrow(r) > 0;
  const maxOf = (r: Recipe) => Math.max(0, Math.min(BATCH_MAX, canMake(r), bagBound(r) ? bagFree : Infinity, resBound(r) ? Math.floor(resFree / resGrow(r)) : Infinity));
  let qty = $state<Record<string, number>>({});
  const qtyOf = (r: Recipe) => Math.max(1, Math.min(Math.max(1, maxOf(r)), qty[r.id] ?? 1));
  function setQty(r: Recipe, v: number) { qty[r.id] = Number.isFinite(v) ? Math.max(1, Math.floor(v)) : 1; }
  // v0.16.2: aim for a rarity above the pattern's own; each step up makes the piece less likely to come out.
  let aims = $state<Record<string, string>>({});
  const baseRar = (r: Recipe) => game.itemBrief[r.out_id]?.rarity ?? 'common';
  const canAim = (r: Recipe) => timed && r.out_kind === 'item' && r.kind !== 'ammo' && game.itemBrief[r.out_id]?.slot !== 'tome';
  const aimChoices = (r: Recipe) => RARITY_ORDER.slice(Math.max(1, RARITY_ORDER.indexOf(baseRar(r)) + 1));
  const aimOf = (r: Recipe) => (canAim(r) && aimChoices(r).includes(aims[r.id]) ? aims[r.id] : '');
  const aimP = (r: Recipe, a: string) => craftAim(RARITY_ORDER.indexOf(a) - RARITY_ORDER.indexOf(baseRar(r)), plv(r) - (r.prof_level ?? 0));
  /** v0.16.3: an aimed piece takes more of every material and a higher fee (x1.5 one step up, +0.5 a step). */
  const costMul = (r: Recipe) => (aimOf(r) ? craftAimCost(RARITY_ORDER.indexOf(aimOf(r)) - RARITY_ORDER.indexOf(baseRar(r))) : 1);
  const needOf = (r: Recipe, v: number) => Math.ceil(v * costMul(r));
  const goldOf = (r: Recipe) => Math.ceil(r.gold * costMul(r));
  /** The chance that one piece does not come out, with the aim counted in. */
  // v0.16.5: the quality bonus of a piece, from the profession sheet (skill, crafting tool, its upgrades, Fine Finish).
  let qsheet = $state<ProfSheet['quality'] | null>(null);
  let qseen = '';
  $effect(() => {
    const key = JSON.stringify(me.trainings ?? {}) + me.inventory.filter((e) => e.equipped).map((e) => `${e.id}+${e.upgrade ?? 0}`).join(',');
    if (key === qseen) return;
    qseen = key;
    void supabase.rpc('profession_sheet').then(({ data }) => { qsheet = (data as ProfSheet | null)?.quality ?? null; });
  });
  const hasQ = (r: Recipe) => r.out_kind === 'item' && r.kind !== 'ammo' && !!r.prof && !!qsheet?.[r.prof] && game.itemBrief[r.out_id]?.slot !== 'tome';
  const qOf = (r: Recipe) => craftQuality(qsheet?.[r.prof ?? ''], r.prof_level ?? 0);
  const qTip = (r: Recipe) => {
    const p = qsheet![r.prof!], c = qualityChances(qOf(r));
    const skill = Math.min(0.3, 0.01 * Math.max(0, p.level - (r.prof_level ?? 0)));
    return `Quality bonus ${pc(qOf(r))}: skill above the pattern +${pc(skill)}, crafting tool (tier ${p.tool_tier}) +${pc(p.tool)}, its upgrades (+${p.upgrade_lv}) +${pc(p.upgrade)}, Fine Finish +${pc(p.train)}. `
      + `A piece that comes out: ${QUALITIES.map((k, i) => `${QUALITY_LABEL[k]} ${pc(c[i])}`).join(', ')}. Exceptional work is at least Superior.`;
  };
  const missP = (r: Recipe) => 1 - (1 - failP(r)) * (aimOf(r) ? aimP(r, aimOf(r)) : 1);
  const SLOT_ORDER = ['weapon', 'shield', 'head', 'shoulders', 'chest', 'hands', 'legs', 'feet'];
  const SLOT_NAME: Record<string, string> = { head: 'Head', shoulders: 'Shoulders', chest: 'Chest', hands: 'Hands', legs: 'Legs', feet: 'Feet' };
  /** Group of a recipe inside its tab: weapon type, armor category + slot, resource kind, or tier. */
  function groupOf(r: Recipe): { key: string; label: string; order: number } {
    if (r.out_kind === 'item') {
      const t = game.itemBrief[r.out_id];
      if (t && r.kind !== 'ammo' && r.kind !== 'tool') {
        const c = itemCat(t, game.weaponTypes);
        if (c.cat === 'armor' && SLOT_NAME[t.slot]) {
          return { key: `${c.sub}:${t.slot}`, label: `${c.subLabel} · ${SLOT_NAME[t.slot]}`, order: c.catOrder * 1000 + c.subOrder * 20 + SLOT_ORDER.indexOf(t.slot) };
        }
        return { key: c.sub, label: c.subLabel, order: c.catOrder * 1000 + c.subOrder * 20 };
      }
      if (t && r.kind === 'tool') { const c = itemCat(t, game.weaponTypes); return { key: c.sub, label: c.subLabel, order: c.subOrder }; }
    }
    if (r.out_kind === 'resource') {
      const res = game.resources[r.out_id];
      const k = res?.kind ?? 'other';
      const label = r.id.includes('_down_') ? 'Split essence' : r.id.includes('_up_') ? 'Fuse essence' : (({ ingot: 'Ingots', plank: 'Planks', leather: 'Leather', cutgem: 'Cut gems' } as Record<string, string>)[k] ?? k);
      return { key: label, label, order: ['Ingots', 'Planks', 'Leather', 'Cut gems', 'Fuse essence', 'Split essence'].indexOf(label) };
    }
    return { key: `t${r.tier}`, label: `Tier ${r.tier} (lv ${TIER_LEVELS[r.tier - 1] ?? 1})`, order: r.tier };
  }
  const inTab = $derived(mine.filter((r) => r.kind === tab));
  const groupsAll = $derived.by(() => {
    const m = new Map<string, { key: string; label: string; order: number; n: number }>();
    for (const r of inTab) { const g = groupOf(r); const e = m.get(g.key); if (e) e.n++; else m.set(g.key, { ...g, n: 1 }); }
    return [...m.values()].sort((a, b) => a.order - b.order);
  });
  const groups = $derived.by(() => {
    const list = inTab.filter((r) => (!tier || r.tier === tier) && (!onlyCan || canMake(r) > 0) && (!group || groupOf(r).key === group));
    const m = new Map<string, { key: string; label: string; order: number; items: Recipe[] }>();
    for (const r of list) { const g = groupOf(r); const e = m.get(g.key); if (e) e.items.push(r); else m.set(g.key, { ...g, items: [r] }); }
    const out = [...m.values()].sort((a, b) => a.order - b.order);
    for (const g of out) g.items.sort((a, b) => a.tier - b.tier || a.sort - b.sort);
    return out;
  });
  const shownCount = $derived(groups.reduce((a, g) => a + g.items.length, 0));
  const rName = (r: Recipe) => (r.out_kind === 'consumable' ? trData(r.name, 'Consumable') : r.name);
  const outName = (r: Recipe) => (r.out_qty > 1 ? `${r.out_qty} × ${rName(r)}` : rName(r));
  function outIcon(r: { kind: string; out_kind: string; out_id: string }): { kind: string; tint?: string } {
    if (r.out_kind === 'resource') {
      const k = game.resources[r.out_id]?.kind ?? 'ore';
      return { kind: RESOURCE_GLYPH[k] ?? 'ore', tint: RESOURCE_TINT[k] };
    }
    const t = game.itemBrief[r.out_id];
    if (t && r.kind === 'armor') return { kind: t.slot === 'shield' ? 'shield' : t.slot };
    if (t && (r.kind === 'gear' || r.kind === 'jewelry')) return { kind: t.slot };
    const m: Record<string, string> = { tool: 'tool', medicine: 'bandage', weapon: 'weapon', armor: 'chest', ammo: 'arrows' };
    return { kind: m[r.kind] ?? 'scroll' };
  }
</script>

<div class="panel stack">
  <h2>{station === 'alchemy' ? '⚗ Alchemy' : S.name} <span class="muted small">· {station === 'alchemy' && npc === 'mag' ? 'Old Mag\'s bench' : S.who}</span></h2>
  <p class="small muted tuck"><em>"{S.quote}"</em>
    Resource Bag {Object.values(me.resources ?? {}).reduce((a, b) => a + b, 0).toLocaleString()}/{(me.res_cap ?? 10000).toLocaleString()}.</p>
  <p class="small muted">Other benches: {#each Object.entries(STATIONS).filter(([id]) => id !== station) as [id, o], i (id)}{i ? ' · ' : ''}<strong>{o.name}</strong> ({o.kinds.map((k) => KIND_LABEL[k].replace('⚗ ', '').toLowerCase()).join(', ')}){/each}. Enchanting, runes and upgrades are at the Enhancement Center.</p>
  {#if job}
    <div class="job stack">
      <div class="spread"><strong>⚒ Making {job.name}{#if job.aim} <span class="aimed small">◆ aiming for {rarityName(job.aim)}</span>{/if}</strong><span>{jobLeft > 0 ? dur(jobLeft) + ' left' : 'finishing…'}</span></div>
      <div class="jbar"><i style:width="{jobEnd > jobStart ? Math.min(100, ((now - jobStart) / (jobEnd - jobStart)) * 100) : 100}%"></i></div>
      <div class="spread small"><span class="muted">Piece {Math.min(job.n, jobDone + 1)} of {job.n} · {dur(job.secs)} each. Materials are used and results rolled when the work ends.</span>
        <button disabled={game.busy} title="Finished pieces are made; the rest costs nothing" onclick={() => void act('craft_stop')}>Stop</button></div>
      {#if job.prof}<ProfProgress prof={job.prof} />{/if}
    </div>
  {:else if last}
    <div class="job stack" class:failed={!!last.error || ((last.ok ?? 0) === 0 && (last.failed ?? 0) > 0)}>
      {#if last.error}
        <div><strong>{last.name}</strong>: the work came to nothing. <span class="muted">{last.error}</span></div>
      {:else}
        <div><strong>{last.name}</strong>{#if last.aim} <span class="muted">(aimed for {rarityName(last.aim)})</span>{/if}: {last.ok} of {last.n} came out{#if last.up}, <span class="good">◆ {last.up} rarer than the aim</span>{/if}{#if last.exc}, <span class="good">★ {last.exc} exceptional</span>{/if}{#if last.failed}, <span class="bad">{last.failed} failed</span>{#if last.junk} <span class="muted">({last.junk} left as junk in your bag)</span>{/if}{/if}{#if last.saved}, <span class="good">materials kept for {last.saved}</span>{/if}.</div>
      {/if}
      {#if last.prof}<ProfProgress prof={last.prof} />{/if}
    </div>
  {/if}
  {#if kinds.length > 1}
  <div class="subnav">
    {#each kinds as k (k)}
      <button class:active={tab === k} onclick={() => { pick(k); group = ''; }}>{KIND_LABEL[k]} <span class="muted">{mine.filter((r) => r.kind === k).length}</span></button>
    {/each}
  </div>
  {/if}
  <p class="small muted tuck">{KIND_BLURB[`${station}:${tab}`] ?? ''} Tap a recipe's name to see everything about what it makes: tier, stats and what you need to wear it.</p>
  {#if tab === 'medicine'}
    <p class="small">Extra brew chance: <strong>{extraPct}%</strong> <span class="muted">(Herbalism {profLevel(me.profs?.herbalism)} × 0.5% + Alchemy {profLevel(me.profs?.alchemy)} × 0.25%, max 60%)</span></p>
  {/if}
  <div class="row small filters">
    {#if groupsAll.length > 1}
    <label>Type
      <select bind:value={group}>
        <option value="">All ({inTab.length})</option>
        {#each groupsAll as g (g.key)}<option value={g.key}>{g.label} ({g.n})</option>{/each}
      </select>
    </label>
    {/if}
    <label>Tier
      <select bind:value={tier}>
        <option value={0}>All</option>
        {#each TIER_LEVELS as lv, i (i)}<option value={i + 1}>{i + 1} (lv {lv})</option>{/each}
      </select>
    </label>
    <label><input type="checkbox" bind:checked={onlyCan} /> Only what I can make</label>
  </div>

  {#if !shownCount}<p class="small muted">Nothing here{onlyCan ? ' you can make with what you carry' : ''}.</p>{/if}
  {#each groups as g (g.key)}
  {#if groups.length > 1 || !group}<h5 class="ghead">{g.label} <span class="muted">{g.items.length}</span></h5>{/if}
  {#each g.items as r (r.id)}
    {@const n = canMake(r)}
    {@const oi = outIcon(r)}
    <div class="recipe">
      <ItemIcon kind={oi.kind} tint={oi.tint} size={32} />
      <div class="grow">
        <button class="link name" title="Show all details" aria-expanded={openRecipe === r.id} onclick={() => (openRecipe = openRecipe === r.id ? null : r.id)}><strong>{outName(r)}</strong> <span class="muted">{openRecipe === r.id ? '▴' : '▾'}</span></button>
        <span class="small tier" title="Tier {r.tier}: level {TIER_LEVELS[r.tier - 1] ?? '30+'}">Tier {r.tier}</span>{#if r.out_kind === 'item' && (game.itemBrief[r.out_id]?.min_level ?? 1) > 1}<span class="small muted">{' '}· lv {game.itemBrief[r.out_id].min_level}</span>{/if}
        <div class="small inputs">
          {#each Object.entries(r.inputs) as [k, v] (k)}
            <span class:bad={have(k) < needOf(r, v)} class:good={have(k) >= needOf(r, v)}>{needOf(r, v)} × {resName(k)} <span class="muted">({have(k)})</span></span>
          {/each}
          {#if r.gold}<span class:bad={me.character.gold < goldOf(r)}>{goldOf(r).toLocaleString()} gold</span>{/if}
          {#if costMul(r) > 1}<span class="aimed" title="Aiming for {rarityName(aimOf(r))} takes more materials and a higher fee for every piece">×{costMul(r)} cost</span>{/if}
          {#if r.prof}<span class:bad={lacks(r)} class:muted={!lacks(r)}>{PROF_LABEL[r.prof]} {r.prof_level ?? 0}{lacks(r) ? ` (you: ${profLevel(me.profs?.[r.prof])})` : ''}</span>{/if}
        </div>
        {#if timed}
          <div class="small odds">
            <span class="muted">⏱ {dur(secsOf(r))} a piece</span>
            {#if missP(r) > 0}<span class="bad" title="{failP(r) > 0 ? 'Below the level the pattern asks for: 25% + 7% for every missing level, at most 95%. ' : ''}{aimOf(r) ? `Aiming for ${rarityName(aimOf(r))}: each step above the pattern's rarity multiplies the chance to come out by 45% (a little better for every level you are above the pattern). ` : ''}A failed piece spends its materials.">✗ {pc(missP(r))} fails</span>{/if}
            {#if aimOf(r)}<span class="aimed" title="A piece that comes out is at least {rarityName(aimOf(r))}, and can still roll rarer">◆ at least {rarityName(aimOf(r))}</span>{/if}
            {#if hasQ(r)}<span class="qual" title={qTip(r)}>◈ quality +{pc(qOf(r))} · {pc(qualityChances(qOf(r))[2] + qualityChances(qOf(r))[3] + qualityChances(qOf(r))[4])} Fine or better</span>{/if}
            {#if excP(r) > 0}<span class="good" title={r.out_kind === 'item' && r.kind !== 'ammo' ? 'Exceptional: at least Superior quality and five tries at a higher rarity' : 'Exceptional: double the amount'}>★ {pc(excP(r))} exceptional</span>{/if}
          </div>
        {/if}
      </div>
      <div class="acts">
        {#if canAim(r)}
          <label class="qty small" title="Aim for a rarity above the pattern's own. The higher you aim, the more pieces fail and the more materials and gold each piece takes; a piece that comes out can still be rarer than the aim.">Rarity
            <select value={aimOf(r)} disabled={!!job} onchange={(e) => (aims[r.id] = (e.currentTarget as HTMLSelectElement).value)} aria-label="Rarity to aim for with {rName(r)}">
              <option value="">As it comes ({rarityName(baseRar(r))}+)</option>
              {#each aimChoices(r) as a (a)}<option value={a}>{rarityName(a)} · {pc((1 - failP(r)) * aimP(r, a))} comes out · ×{craftAimCost(RARITY_ORDER.indexOf(a) - RARITY_ORDER.indexOf(baseRar(r)))} cost</option>{/each}
            </select>
          </label>
        {/if}
        {#if timed}
          {@const cap = maxOf(r)}
          {@const q = qtyOf(r)}
          <label class="qty small" title="How many to make in one job">×
            <input type="number" inputmode="numeric" min="1" max={Math.max(1, cap)} value={q} disabled={!!job || cap < 1}
              oninput={(e) => setQty(r, +(e.currentTarget as HTMLInputElement).value)} aria-label="Quantity of {rName(r)}" />
          </label>
          <button class="primary" disabled={game.busy || cap < 1 || !!job} title="{q} {q === 1 ? 'piece' : 'pieces'} · about {dur(secsOf(r) * q)}" onclick={() => craft(r.id, q, aimOf(r) || null)}>{missP(r) > 0 ? 'Attempt' : 'Craft'}</button>
          <button disabled={game.busy || cap < 1 || !!job} title={cap < 1 ? (n > 0 ? 'No room for what this makes' : 'You lack the materials') : `Everything your materials, gold${bagBound(r) ? ' and bag space' : ''}${resBound(r) ? ' and Resource Bag room' : ''} allow: ${cap.toLocaleString()} · about ${dur(secsOf(r) * cap)}`} onclick={() => craft(r.id, cap, aimOf(r) || null)}>Craft max{cap > 0 ? ` (${cap.toLocaleString()})` : ''}</button>
        {:else}
          <button class="primary" disabled={game.busy || n < 1 || !!job} onclick={() => craft(r.id, 1)}>Make</button>
          {#if n > 1}<button disabled={game.busy || !!job} onclick={() => craft(r.id, Math.min(20, n))}>×{Math.min(20, n)}</button>{/if}
        {/if}
      </div>
      {#if openRecipe === r.id}
        <div class="full">
          {#if r.out_kind === 'item'}<ItemDetails itemId={r.out_id} head={false} rarity={aimOf(r) || null} />
          {:else if r.out_kind === 'resource'}<ItemDetails resource={r.out_id} qty={r.out_qty} head={false} />
          {:else if r.out_kind === 'consumable'}<ItemDetails consumable={r.out_id} qty={r.out_qty} head={false} />{/if}
        </div>
      {/if}
    </div>
  {/each}
  {/each}
</div>

<style>
  .subnav { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  @media (max-width: 600px) {
    .subnav { flex-wrap: nowrap; overflow-x: auto; scrollbar-width: none; margin: 0 -0.25rem; padding: 0 0.25rem 0.2rem; }
    .subnav button { flex: 0 0 auto; }
  }
  .subnav button.active { border-color: var(--accent); color: var(--accent); }
  .filters { gap: 1rem; align-items: center; }
  .recipe { display: flex; gap: 0.6rem; align-items: center; padding: 0.45rem 0; border-top: 1px solid var(--line); flex-wrap: wrap; }
  .grow { flex: 1; min-width: 12rem; }
  .inputs { display: flex; flex-wrap: wrap; gap: 0.2rem 0.8rem; margin-top: 0.15rem; }
  .acts { display: flex; gap: 0.4rem; align-items: center; flex-wrap: wrap; }
  .qty { display: inline-flex; align-items: center; gap: 0.2rem; }
  .qty select { max-width: 16rem; padding: 0.3rem 0.35rem; }
  .aimed { color: #b58cff; }
  .qual { color: #6fb7d9; cursor: help; }
  .qty input { width: 4.2rem; padding: 0.3rem 0.35rem; text-align: right; }
  .name { text-decoration: none; color: var(--text); text-align: left; padding: 0; min-height: 0; }
  .tier { color: var(--accent); }
  .full { flex-basis: 100%; }
  .job { border: 1px solid var(--accent, #c9a14a); border-radius: 8px; padding: 0.55rem 0.7rem; background: var(--panel-2); }
  .job.failed { border-color: var(--danger, #c0564b); }
  .jbar { height: 9px; border-radius: 5px; background: var(--bg); border: 1px solid var(--border); overflow: hidden; }
  .jbar i { display: block; height: 100%; background: var(--good); transition: width 0.5s linear; }
  .odds { display: flex; flex-wrap: wrap; gap: 0.2rem 0.7rem; margin-top: 0.15rem; }
</style>
