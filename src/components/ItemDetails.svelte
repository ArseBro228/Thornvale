<script lang="ts">
  // v0.15.4: one panel with everything about an item, a material or a consumable: tier, every stat,
  // every requirement (ticked or crossed for your hero), what the weapon or armor type does, value,
  // durability, known curses and the flavor line. Used wherever a shop row has no room for it all:
  // the Junk Dealer's cart and sell list, every workshop bench, the auction house.
  import { forgeRules } from '../lib/forgerules';
  import TemperMark from './TemperMark.svelte';
  import Metal from './Metal.svelte';
  import ItemCompare from './ItemCompare.svelte';
  import RarityNote from './RarityNote.svelte';
  import AimNote from './AimNote.svelte';
  import BrewIcon from './BrewIcon.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { city } from '../lib/city.svelte';
  import { fullItem, game, openItemDb } from '../lib/game.svelte';
  import { HEART_LANDS, heartOf, heartSaved, resTint } from '../lib/hearts';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { baseStatList, bonusList, curseList, grandLine } from '../lib/itemtext';
  import { atRarity, rarityEffect } from '../lib/itemnums';
  import { __t } from '../lib/i18n/index.svelte';
  import { ammoKind } from '../lib/ammo';
  import { ammoCount, holderHoldsText, holderPerkText } from '../lib/types';
  import { prefs } from '../lib/prefs.svelte';
  import { shapeIn } from '../lib/shapes';
  import {
    ARMOR_INFO, QUALITY_LABEL, RARITY_ORDER, RESOURCE_KIND, SLOT_LABEL, MAX_LEVEL, TIER_LEVELS, TOOL_INFO, CAMP_INFO, type CampKind, consumableText, toolPower, toolUpBonus, QUALITY_POWER, itemTier, levelTier, rarityName, type EquipSlot, type InventoryEntry, type ItemTemplate,
    elWord, modsText, tierName, plainValue,
  } from '../lib/types';

  let { item = null, itemId = null, entry = null, resource = null, consumable = null, qty = 0, compare = true, compareOpen = false, place = null, head = true, rarity = null }: {
    /** A plain template (shop stock, a recipe's result, a lot on the cart). */
    item?: ItemTemplate | null;
    /** Or just its id: the whole template is fetched (lists keep only a few columns). */
    itemId?: string | null;
    /** A real rolled copy (your bag, an auction lot). Wins over `item`. */
    entry?: InventoryEntry | null;
    /** A material id. */
    resource?: string | null;
    /** A consumable id. */
    consumable?: string | null;
    /** How many come in the bundle (materials and consumables). */
    qty?: number;
    /** Offer the comparison with what the hero wears. */
    compare?: boolean;
    /** v0.39.0: the comparison is open from the start (the card of the bag). */
    compareOpen?: boolean;
    /** The place it would go to, when that is settled: the comparison is measured there. */
    place?: EquipSlot | null;
    /** Draw the icon and name row (off when the caller's row already shows them). */
    head?: boolean;
    /** v0.16.4: preview a template as it comes out at this rarity (the Workshop's Rarity picker). */
    rarity?: string | null;
  } = $props();

  const me = $derived(game.me!);
  let fetched = $state<ItemTemplate | null>(null);
  let failed = $state(false);
  $effect(() => {
    const id = itemId;
    fetched = null;
    failed = false;
    if (id && !entry && !item) void fullItem(id).then((x) => { if (itemId === id) { fetched = x; failed = !x; } });
  });
  const t = $derived(entry?.item ?? item ?? fetched);
  /** The template as a plain, unrolled copy, so the same wording works for both. */
  // v0.16.4: the picked rarity, when it is above the template's own, at a normal make (atRarity). inv_value(): x1.5 a step, +25% a bonus.
  const steps = $derived(!entry && t && rarity ? Math.max(0, RARITY_ORDER.indexOf(rarity) - Math.max(0, RARITY_ORDER.indexOf(t.rarity))) : 0);
  const aimed = $derived(steps > 0 ? rarity! : null);
  const aimValue = (n: number) => Math.max(1, Math.round((t?.made_value || (t?.value ?? 0)) * (1 + 0.1 * steps) * (1 + 0.25 * n) * Math.pow(1.5, steps)));
  const e = $derived<InventoryEntry | null>(entry ?? (!t ? null : aimed ? atRarity(t, aimed) : { ...atRarity(t, t.rarity), value: plainValue(t) }));
  /** How many random bonuses a piece of the rarity aimed for rolls, fewest and most. */
  const nb = $derived(aimed && e ? rarityEffect(e).count : [0, 0]);
  const rar = $derived(e ? (e.rarity ?? e.item.rarity) : 'common');
  const wt = $derived(t?.wtype ? game.weaponTypes[t.wtype] : null);
  const pc = (x: number, d = 0) => `${(x * 100).toFixed(d).replace(/\.0+$/, '')}%`;
  /** What the weapon type does, as short facts. */
  const wfacts = $derived.by(() => {
    if (!wt) return [] as string[];
    const f: string[] = [wt.hands === 2 ? 'Two hands' : 'One hand', `reach ${wt.reach} ${wt.reach === 1 ? 'step' : 'steps'}`];
    if (wt.speed_mult && wt.speed_mult !== 1) f.push(`attack speed ×${wt.speed_mult}`);
    if (wt.crit) f.push(`+${pc(wt.crit, 1)} crit`);
    if (wt.dbl) f.push(`+${pc(wt.dbl, 1)} double strike`);
    if (wt.dodge) f.push(`${wt.dodge > 0 ? '+' : '−'}${pc(Math.abs(wt.dodge), 1)} dodge`);
    if (wt.pierce) f.push(`ignores ${pc(wt.pierce)} of armor`);
    if (wt.stun) f.push(`${pc(wt.stun, 1)} stun chance`);
    if (wt.far) f.push(`long shot +${pc(wt.far)}`);
    if (wt.near) f.push(wt.near > 0 ? `point blank −${pc(wt.near)}` : `point blank +${pc(-wt.near)}`);
    if (wt.brace) f.push(`brace strike +${pc(wt.brace)}`);
    if (wt.magic) f.push('casts with spell attack');
    return f;
  });
  const tool = $derived(t?.slot === 'tool' && t.tool_kind ? TOOL_INFO[t.tool_kind] : null);
  const campInfo = $derived(t?.slot === 'camp' && t.camp_kind ? CAMP_INFO[t.camp_kind as CampKind] ?? null : null);
  // svelte-ignore state_referenced_locally
  let cmp = $state(compareOpen);
  const canCompare = $derived(compare && !!t && !['tome', 'arrows', 'camp', 'holder'].includes(t.slot) && !entry?.equipped);

  const res = $derived(resource ? game.resources[resource] : null);
  const hrt = $derived(heartOf(resource));
  const held = $derived(resource ? (me.resources?.[resource] ?? 0) : 0);
  const usedIn = $derived(resource ? game.recipes.filter((r) => r.inputs[resource!]) : []);
  const madeBy = $derived(resource ? game.recipes.filter((r) => r.out_kind === 'resource' && r.out_id === resource) : []);
  const con = $derived(consumable ? city.state?.shop.find((k) => k.id === consumable) ?? null : null);
  const conPool = $derived(con?.slot === 'mana' ? 'mana' : con?.slot === 'other' ? 'other' : 'healing');
</script>

<div class="det">
  {#if e && t}
    {#if head}
      <div class="hd">
        <ItemIcon e={e} size={44} />
        <div><strong class={rar}>{e.enchanted ? '✦ ' : ''}{e.name ?? t.name}</strong></div>
      </div>
    {/if}
    <div class="tags small">
      {#if t.forge}<span class="tag forged">✦ Exclusive</span>{#if entry && !entry.max_durability && ['weapon', 'shield', 'head', 'shoulders', 'chest', 'hands', 'legs', 'feet'].includes(t.slot)}<span class="tag">Unbreakable</span>{/if}{/if}
      <Metal t={itemTier(t)} of={t} />{#if !t.tool_tier}<span class="tag">lv {TIER_LEVELS[itemTier(t) - 1]}</span>{/if}
      <span class="tag {rar}">{rarityName(rar)}</span>
      <span class="tag">{SLOT_LABEL[t.slot] ?? t.slot}</span>
      {#if wt}<span class="tag">{wt.name}</span>{/if}
      {#if t.armor_type}<span class="tag">{ARMOR_INFO[t.armor_type].name}</span>{/if}
      <span class="tag">Item level {t.min_level}</span>{#if t.min_level > MAX_LEVEL}<span class="tag">worn from level {MAX_LEVEL}</span>{/if}
      {#if entry && entry.quality && entry.quality !== 'normal'}<span class="tag">{QUALITY_LABEL[entry.quality].toLowerCase()} make</span>{/if}
      {#if entry?.maker}<span class="tag maker">{__t('made by {0}', [entry.maker])}</span>{/if}
      {#if entry?.reforged}<span class="tag">{entry.reforged === t.name ? __t('reforged') : __t('reforged from {0}', [entry.reforged])}</span>{/if}
      {#if (entry?.upgrade ?? 0) > 0}<span class="tag">Upgraded +{entry!.upgrade}</span>{/if}
    </div>
    {#if baseStatList(e).length || bonusList(e).length || e.temper || e.heart}
      <div class="chips">
        {#each baseStatList(e) as s}<span class="st" class:neg={s.startsWith('−') || s.startsWith('-')}>{s}</span>{/each}
        {#if e.temper || e.heart}<span class="st"><TemperMark {e} /></span>{/if}
        {#each bonusList(e) as b}<span class="st bonus" class:grand={grandLine(b)}>{b}</span>{/each}
      </div>
    {/if}
    {#if aimed}
      <AimNote {e} />
      {#if aimed !== 'mythical'}<div class="small muted">It can still come out rarer.</div>{/if}
    {/if}
    <!-- v0.43.1: on a tool a shape's gain grows with the make, not with the +N (shape_work). -->
    {#each modsText(t.mods, t.slot === 'tool' ? QUALITY_POWER[entry?.quality ?? 'normal'] : e.quality_mult ?? 1) as m}<div class="small mod">{shapeIn(t.id) ? '◈' : '☠'} {m}</div>{/each}
    {#if t.spell_power}<div class="small">+{pc(Number(t.spell_power) * (e.quality_mult ?? 1))} spell damage</div>{/if}
    {#if t.ammo}<div class="small">{__t('{0} in a bundle, {1}.', [ammoCount(ammoKind(t.id), t.ammo), t.atk_type ? __t('{0} damage', [elWord(t.atk_type)]) : __t('physical damage')])} They go to your ammunition slot, not your bag.</div>{/if}
    {#if t.slot === 'holder' && t.ammo_kind}<div class="small">{holderHoldsText(t.ammo_kind, t.holds ?? 0)}. <span class="mod">{holderPerkText(t.ammo_kind, Number(t.perk ?? 0))}</span></div>{/if}
    {#if wt}
      <div class="small"><span class="muted">{wt.name}:</span> {wfacts.join(' · ')}.{#if wt.blurb}{' '}<span class="muted">{wt.blurb}</span>{/if}</div>
    {/if}
    {#if t.armor_type}<div class="small"><span class="muted">{ARMOR_INFO[t.armor_type].name}:</span> {ARMOR_INFO[t.armor_type].perk}.</div>{/if}
    {#if entry && !t.forge && !['tome', 'arrows', 'camp', 'mount', 'holder'].includes(t.slot)}<RarityNote e={entry} />{/if}
    {#if tool}<div class="small"><span class="muted">{tool.name}:</span> worn in its own tool slot, it helps with {tool.does} ({__t(tool.prof)}). This one is made for places of the {tierName(t.tool_tier ?? 1)} tier (lands of level {TIER_LEVELS[(t.tool_tier ?? 1) - 1]}).</div>{/if}
    {#if tool && entry}
      <div class="small"><span class="muted">Power ×{toolPower(entry.quality, entry.upgrade ?? 0).toFixed(2)}:</span> {QUALITY_LABEL[entry.quality ?? 'normal'].toLowerCase()} quality{#if (entry.upgrade ?? 0) > 0}, +{entry.upgrade} upgrades (+{Math.round(toolUpBonus(entry.upgrade ?? 0) * 100)}%){/if}. Power multiplies what the tier gives; rarity adds work lines.</div>
    {/if}
    {#if campInfo}<div class="small"><span class="muted">{campInfo.icon} {campInfo.name}:</span> {campInfo.does(t.tool_tier ?? 1, shapeIn(t.id)?.k)} {__t('Pack it into your Camp kit (one of each kind): it leaves your bag and works at your camp, for everyone at your fire. Quality does not count.')}</div>{/if}
    {#if t.slot === 'tome'}<div class="small">Spent when you learn one of the strongest skills.</div>{/if}
    {#if t.slot !== 'tome' && t.slot !== 'arrows' && t.slot !== 'camp' && t.slot !== 'holder'}
      {#key e.id}<ItemCompare {e} {place} compare={cmp && canCompare} />{/key}
      {#if canCompare}<button class="link small" onclick={() => (cmp = !cmp)}>{cmp ? 'Hide comparison' : '⇄ Compare with what I wear'}</button>{/if}
    {/if}
    {#if entry?.curse}<div class="small cursed" class:bargain={entry.curse.bargain}>{entry.curse.bargain ? '⚖' : '☠'} {entry.curse.name}: {curseList(entry).join(', ')}.{#if entry.curse_lift}{' '}Lift it at the Enhancement Center ({entry.curse_lift.toLocaleString()}g).{/if}</div>{/if}
    {#if entry?.max_durability && t.slot !== 'arrows'}
      <div class="small" class:bad={(entry.durability ?? 1) <= 0}>Durability {entry.durability}/{entry.max_durability}{(entry.durability ?? 1) <= 0 ? ' · broken, gives nothing until repaired' : ''}</div>
    {/if}
    {#if entry && !(t.forge && (t.forge.bound ?? true)) && Object.keys(entry.salvage ?? {}).length}
      <div class="small muted">🔨 Dismantles into {Object.entries(entry.salvage!).map(([k, v]) => `${v} × ${game.resources[k]?.name ?? k}`).join(', ')}{heartSaved(entry)}.</div>
    {/if}
    {#if t.forge && (t.forge.bound ?? true)}<div class="small muted">Bound to you: it cannot be sold, traded, dropped or dismantled.</div>
    {:else}
    <div class="small muted">
      {#if aimed}The Junk Dealer pays about {aimValue(nb[0]).toLocaleString()}{nb[1] > nb[0] ? ` to ${aimValue(nb[1]).toLocaleString()}` : ''} gold for a {rarityName(aimed)} one of normal make (a usual one: {(t.made_value || plainValue(t)).toLocaleString()}). The make (crude to masterwork) still moves the numbers by −15% to +30%.{:else}{#if t.slot !== 'tome'}{#if entry}The Junk Dealer pays {(e.value ?? 0).toLocaleString()} gold.{' '}{:else if t.slot === 'holder'}The Junk Dealer pays about {(t.made_value ?? 0).toLocaleString()} gold for one that a hero made.{' '}{:else if t.made_value}The Junk Dealer pays about {t.made_value.toLocaleString()} gold for one that a hero made, and {plainValue(t).toLocaleString()} for one from a shop or a monster.{' '}{:else}The Junk Dealer pays {plainValue(t).toLocaleString()} gold for a plain one.{' '}{/if}{/if}{#if !entry && t.slot !== 'holder'}These are base numbers: a drop, a crafted piece or a lot from the cart rolls its own quality, rarity and bonuses.{/if}{/if}
    </div>
    {/if}
    {#if t.flavor && prefs.flavor}<div class="small muted"><em>{t.flavor}</em></div>{/if}
    {#if t.forge}{@const rules = forgeRules(t)}{#if rules}<div class="small muted">{rules}</div>{/if}<div class="small muted">Forged by the keepers of Thornvale. There is no other place to get it.</div>
    {:else}<button class="link small" onclick={() => openItemDb(t.name)}>🔎 Where it comes from (Item database)</button>{/if}
  {:else if itemId}
    <span class="small muted">{failed ? 'The details could not be loaded. Try again in a moment.' : 'Looking it up…'}</span>
  {:else if res}
    {#if head}
      <div class="hd">
        <ItemIcon kind={RESOURCE_GLYPH[res.kind] ?? 'ore'} tint={resTint(res, RESOURCE_TINT)} size={36} />
        <div><strong>{qty > 1 ? `${qty.toLocaleString()} × ` : ''}{res.name}</strong></div>
      </div>
    {/if}
    <div class="tags small">
      {#if !hrt}<Metal t={res.tier} />{/if}
      <span class="tag">{RESOURCE_KIND[res.kind] ?? res.kind}</span>
      <span class="tag">Material</span>
    </div>
    <div class="small">{hrt ? __t('Found in {0}, while gathering and on monsters. It has no tier: set it into any weapon, shield or piece of armor at the Melee, Ranged or Arcane Workshop, and the piece gets its element.', [HEART_LANDS[hrt.element]]) : res.tier === 16 ? __t('Found on Whalefall and used for gear of item level {0}.', [TIER_LEVELS[res.tier - 1]]) : res.tier === 17 ? __t('Found on the Sunless Coast and used for gear of item level {0}.', [TIER_LEVELS[res.tier - 1]]) : res.tier > 17 ? __t('Found in Worldsend and used for gear of item level {0}.', [TIER_LEVELS[res.tier - 1]]) : __t('Found in lands of level {0} and used for gear of that level.', [TIER_LEVELS[res.tier - 1]])} Kept in the Resource Bag: you hold <strong>{held.toLocaleString()}</strong>.</div>
    <div class="small">The Junk Dealer pays {res.value.toLocaleString()} gold each{qty > 1 ? ` (${(qty * res.value).toLocaleString()} for ${qty.toLocaleString()})` : ''}. Materials can also be listed at the auction house.</div>
    {#if madeBy.length}<div class="small muted">Made by: {madeBy.slice(0, 3).map((r) => r.name).join(', ')}.</div>{/if}
    {#if usedIn.length}
      <div class="small muted">Used in {usedIn.length} {usedIn.length === 1 ? 'recipe' : 'recipes'}: {usedIn.slice(0, 6).map((r) => r.name).join(', ')}{usedIn.length > 6 ? ` and ${usedIn.length - 6} more` : ''}.</div>
    {/if}
    <button class="link small" onclick={() => openItemDb(res.name)}>🔎 Where it comes from (Item database)</button>
  {:else if consumable}
    {#if head}
      <div class="hd">
        <BrewIcon k={{ id: consumable, slot: conPool }} size={40} />
        <div><strong>{qty > 1 ? `${qty.toLocaleString()} × ` : ''}{con?.name ?? consumable}</strong></div>
      </div>
    {/if}
    {#if con}
      <div class="tags small">
        <Metal t={levelTier(Math.max(1, con.min_level))} />
        <span class="tag">Consumable</span>
        <span class="tag">Level {con.min_level}</span>
      </div>
      <div class="small"><strong>{consumableText(con as Parameters<typeof consumableText>[0])}</strong>. Using it in a fight ends your turn and counts against your belt's {conPool} uses for that fight.</div>
      <div class="small muted">Kept in the consumables pouch (no bag space).{con.price ? ` The Apothecary's price is ${con.price.toLocaleString()} gold.` : ''}</div>
      {#if con.flavor}<div class="small muted"><em>{con.flavor}</em></div>{/if}
    {/if}
    <button class="link small" onclick={() => openItemDb(con?.name ?? '')}>🔎 Where it comes from (Item database)</button>
  {/if}
</div>

<style>
  .det { display: flex; flex-direction: column; gap: 0.3rem; align-items: flex-start; padding: 0.5rem 0.6rem; border: 1px solid var(--line); border-radius: 8px; background: var(--bg); min-width: 0; width: 100%; box-sizing: border-box; }
  .hd { display: flex; gap: 0.5rem; align-items: center; }
  .tags, .chips { display: flex; flex-wrap: wrap; gap: 0.25rem; }
  .tag { padding: 0 0.45rem; border-radius: 999px; border: 1px solid var(--line); text-transform: capitalize; white-space: nowrap; }
  .tag.forged { color: var(--accent); border-color: color-mix(in srgb, var(--accent) 60%, var(--line)); background: color-mix(in srgb, var(--accent) 10%, transparent); }
  .st { font-size: max(0.75rem, var(--fs-min)); padding: 0.05rem 0.45rem; border-radius: 6px; background: var(--panel); border: 1px solid var(--line); }
  .st.neg { color: var(--bad-text); }
  .st.bonus { color: var(--accent); }
  .st.grand { color: #f0c45c; border-color: color-mix(in srgb, #f0c45c 55%, var(--line)); }
  .cursed { color: #e58a77; }
  .cursed.bargain { color: #e0a860; }
  .trash { color: var(--trash); } .common { color: var(--common); } .uncommon { color: var(--uncommon); } .rare { color: var(--rare); }
  .epic { color: var(--epic); } .legendary { color: var(--legendary); } .mythical { color: var(--mythical); } .secret { color: var(--secret); }
</style>
