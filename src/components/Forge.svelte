<script lang="ts">
  import { untrack } from 'svelte';
  /**
   * v0.36.4: making weapons and armor, v0.38.3: jewelry, v0.38.5: tools, belts, bags, camp gear and arrows. You say what it is, what its body is made of (how strong it is, the
   * tier) and what it is tempered with (what it is like; for jewelry a second stone, for a tool its handle), and see the piece before you make it. Costs and chances come from
   * lib/bench.svelte.ts.
   */
  import { fullItem, game } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { above, bench, canAim, aimChoices, aimCost, canMake, goldOf, have, lacks, needs, skillOf } from '../lib/bench.svelte';
  import { richOf } from '../lib/gearlook';
  import { pictureOf } from '../lib/forgeart';
  import { itemCat } from '../lib/itemsort';
  import { baseStatList } from '../lib/itemtext';
  import { heartName, heartOf, HEART_LANDS, HEARTS, heartText, takesHeart } from '../lib/hearts';
  import { artColors, bodyFamily, familyName, matColor, matName, natureName, TEMPER_TRADE, TEMPERS, temperFamily, temperOf, temperText, temperUnits, type TemperFamily } from '../lib/temper';
  import { TIER_NEED } from '../lib/profbonus';
  import { shapeFamily, shapeName, shapeOf, shaped, shapedId, shapeLines, shapesFor } from '../lib/shapes';
  import { CAMP_INFO, MAX_LEVEL, PROF_LABEL, profLevel, modsText, rarityName, wearLevel, TOOL_INFO, type CampKind, type InventoryEntry, type ItemTemplate, type Recipe, type Station } from '../lib/types';
  import CraftActs from './CraftActs.svelte';
  import CraftOdds from './CraftOdds.svelte';
  import ForgeArt from './ForgeArt.svelte';
  import Info from './Info.svelte';
  import ItemDetails from './ItemDetails.svelte';
  import Metal from './Metal.svelte';
  import Shapes from './Shapes.svelte';
  import Swatches, { type Swatch } from './Swatches.svelte';

  let { station, kind, working }: { station: Station; kind: Exclude<Recipe['kind'], 'material' | 'medicine'>; working: boolean } = $props();
  const me = $derived(game.me!);

  const SLOTS = ['head', 'shoulders', 'chest', 'hands', 'legs', 'feet'];
  const SLOT_NAME: Record<string, string> = { head: 'Head', shoulders: 'Shoulders', chest: 'Chest', hands: 'Hands', legs: 'Legs', feet: 'Feet' };
  /** One line of patterns: the same piece in 18 tiers ("shop_heavy_head_1" to "_18"). Plain arrows are one line; those with an element come in one tier each. */
  const lineOf = (r: Recipe) => (kind === 'ammo' ? game.itemBrief[r.out_id]?.atk_type ?? 'arrows' : r.id.replace(/_\d+$/, ''));
  /** Tools in three groups: what brings things home, what makes something of them, and what a camp needs. */
  const GATHER = ['pick', 'axe', 'sickle', 'skinknife', 'fishrod'];
  const toolCat = (t: ItemTemplate): [string, string, number] => (t.slot === 'camp' ? ['camp', 'Camp gear', 2] : GATHER.includes(t.tool_kind ?? '') ? ['gather', 'Gathering tools', 0] : ['craft', 'Crafting tools', 1]);
  interface Kind { key: string; cat: string; catLabel: string; label: string; order: number; lines: string[]; t: ItemTemplate }
  const mine = $derived(game.recipes.filter((r) => (r.station ?? 'general') === station && r.kind === kind && game.itemBrief[r.out_id]));
  const kinds = $derived.by(() => {
    const m = new Map<string, Kind>();
    for (const r of [...mine].sort((a, b) => a.tier - b.tier || a.sort - b.sort)) {
      const t = game.itemBrief[r.out_id], c = itemCat(t, game.weaponTypes), body = c.cat === 'armor';
      const key = body ? `${c.sub}:${t.slot}` : c.sub;
      const k = m.get(key), [cat, catLabel, n] = kind === 'tool' ? toolCat(t) : body ? [c.sub, c.subLabel, 0] : [c.cat, c.catLabel, 0];
      if (!k) m.set(key, { key, cat, catLabel, label: kind === 'ammo' ? 'Arrows' : body ? SLOT_NAME[t.slot] : c.subLabel, order: n * 10000 + c.catOrder * 1000 + c.subOrder * 20 + Math.max(0, SLOTS.indexOf(t.slot)), lines: [lineOf(r)], t });
      else if (!k.lines.includes(lineOf(r))) k.lines.push(lineOf(r));
    }
    return [...m.values()].sort((a, b) => a.order - b.order);
  });
  const cats = $derived([...new Map(kinds.map((k) => [k.cat, k.catLabel])).entries()]);

  // What was picked last at this bench is picked again.
  interface Pick { key?: string; line?: Record<string, string>; tier?: number; temper?: Record<string, string>; heart?: string; /** v0.38.0: by the family of shapes */ shape?: Record<string, string> }
  const slotId = $derived(`tv-forge-${station}-${kind}`);
  let picks = $state<Record<string, Pick>>({});
  const p = $derived.by<Pick>(() => {
    if (picks[slotId]) return picks[slotId];
    try { return JSON.parse(localStorage.getItem(slotId) ?? '{}') as Pick; } catch { return {}; }
  });
  function set(x: Partial<Pick>) {
    picks[slotId] = { ...p, ...x };
    try { localStorage.setItem(slotId, JSON.stringify(picks[slotId])); } catch { /* private window */ }
  }

  // v0.37.1: "Make it" on a town order picks its piece, tier, temper and rarity.
  $effect(() => {
    const o = bench.order;
    if (!o || o.shown) return;
    untrack(() => {
      const x = mine.find((q) => q.id === o.recipe), k = x && kinds.find((q) => q.lines.includes(lineOf(x)));
      if (!x || !k) return;
      const fam = temperFamily(game.itemBrief[x.out_id]);
      set({ key: k.key, line: { ...p.line, [k.key]: lineOf(x) }, tier: x.tier, heart: '', shape: { ...p.shape, [shapeFamily(game.itemBrief[x.out_id]) ?? '']: '' }, ...(fam ? { temper: { ...p.temper, [fam]: o.temper ?? '' } } : {}) });
      if (o.rarity) aims[x.id] = o.rarity; else delete aims[x.id];
      choosing = false; o.shown = true;
    });
  });

  const K = $derived(kinds.find((k) => k.key === p.key) ?? kinds[0]);
  const line = $derived(K && K.lines.includes(p.line?.[K.key] ?? '') ? p.line![K.key] : K?.lines[0]);
  const ofLine = $derived(mine.filter((r) => lineOf(r) === line).sort((a, b) => a.tier - b.tier));
  /** Tools and camp gear are for everybody, so skill decides what to begin with. */
  const forAll = $derived(kind === 'tool');
  /** The best tier the hero can wear (and their own workshop can make), until one is picked. */
  const start = $derived(Math.max(1, ...ofLine.filter((r) => (forAll ? !lacks(r) : wearLevel(game.itemBrief[r.out_id]?.min_level ?? 1) <= me.character.level) && !above(r)).map((r) => r.tier)));
  /** Not every tier has an arrow of its own: then the one below. */
  const r = $derived(ofLine.filter((x) => x.tier <= (p.tier ?? start)).at(-1) ?? ofLine[0]);
  const plain = $derived(r ? game.itemBrief[r.out_id] : undefined);
  /** v0.38.0: the shape it is made in: another name and look, a plus and a minus. */
  const forms = $derived(plain ? shapesFor(plain) : []);
  const shape = $derived.by(() => { const s = plain ? shapeOf(p.shape?.[shapeFamily(plain) ?? '']) : null; return s && forms.includes(s) ? s : null; });
  const brief = $derived(plain ? shaped(plain, shape) : undefined);
  const name = $derived(shape && brief ? brief.name : r?.name ?? '');

  /** The material the body is mostly made of. */
  const jewel = $derived(kind === 'jewelry');
  const bodyMat = $derived<TemperFamily>(plain ? bodyFamily(plain) : 'cloth');
  const temperFam = $derived(brief ? temperFamily(brief) : null);
  const temper = $derived.by(() => { const m = temperOf(p.temper?.[temperFam ?? '']); return m && m.family === temperFam ? m : null; });
  const art = $derived(plain && r ? artColors(plain, r.tier, temper) : { body: '', wood: '', trim: null });
  /** What the temper is called on this kind of thing. */
  const T = $derived(jewel ? { name: __t('Second stone'), none: __t('No second stone'), later: __t('A plain piece. One can be set into it later.'), plain: __t('Without a second stone: a plain piece.') }
    : kind === 'tool' ? { name: __t('Handle'), none: __t('A plain handle'), later: __t('Nothing special. It can get a better one later.'), plain: __t('With a plain handle: it does its work, no more.') }
    : kind === 'gear' ? { name: __t('Lining'), none: __t('No lining'), later: __t('A plain piece. It can be lined later.'), plain: __t('Without a lining: a plain piece.') }
    : { name: __t('Temper'), none: __t('No temper'), later: __t('A plain piece. It can be tempered later.'), plain: __t('Without a temper: as plain as a piece from a shop.') });

  /** v0.37.6: its heart, the element. Tools, belts and backpacks have none. */
  const hearted = $derived(!!brief && takesHeart(brief));
  const heart = $derived(hearted ? heartOf(p.heart) : null);

  /** The list of pieces closes once something is picked: the materials are what you come back for. */
  let choosing = $state(false);

  let aims = $state<Record<string, string>>({});
  const aim = $derived(r && canAim(r) && aimChoices(r).includes(aims[r.id] ?? '') ? aims[r.id] : '');

  const skill = $derived(temperFam ? profLevel(me.profs?.[TEMPER_TRADE[temperFam]]) : 0);
  const unskilled = $derived(temper && skill < TIER_NEED[temper.tier - 1]
    ? ((v) => (jewel ? __t('To set {0} you need {1} {2} (you have {3})', v) : __t('To temper with {0} you need {1} {2} (you have {3})', v)))([game.resources[temper.id]?.name ?? temper.id, PROF_LABEL[TEMPER_TRADE[temper.family]], TIER_NEED[temper.tier - 1], skill]) : null);

  const closed = $derived(shape && r?.prof && skillOf(r) < shape.need ? __t('To make a {0} you need {1} {2} (you have {3})', [shapeName(shape), PROF_LABEL[r.prof], shape.need, skillOf(r)]) : null);

  /** v0.36.5: the hero's own workshop has to be good enough for the body. */
  const blocked = $derived(r && above(r) ? __t('Your workshop is not good enough for this pattern yet') : closed ?? unskilled);

  const bodies = $derived<Swatch[]>(ofLine.map((x) => {
    const n = canMake(x), lv = game.itemBrief[x.out_id]?.min_level ?? 1;
    return { id: String(x.tier), color: matColor(bodyMat, x.tier), name: matName(bodyMat, x.tier), sub: forAll && x.prof ? `${PROF_LABEL[x.prof]} ${x.prof_level ?? 0}` : __t('level {0}', [lv]), note: above(x) ? __t('needs a better workshop') : n > 0 ? __t('enough for {0}', [n.toLocaleString()]) : undefined, ok: !above(x), dim: n < 1,
      title: lacks(x) ? __t('{0} {1} for a sure hand, you have {2}. Below it most pieces fail.', [PROF_LABEL[x.prof!], x.prof_level ?? 0, skillOf(x)]) : undefined };
  }));
  const tempers = $derived<Swatch[]>(!temperFam || !brief ? [] : [
    { id: '', color: null, name: T.none, sub: T.later },
    ...TEMPERS.filter((m) => m.family === temperFam).map((m) => {
      const need = temperUnits(brief), h = have(m.id), s = TIER_NEED[m.tier - 1];
      return { id: m.id, color: matColor(m.family, m.tier), name: natureName(m.word), sub: temperText(m, brief, game.weaponTypes), note: skill < s ? `${matName(m.family, m.tier)} · ${PROF_LABEL[TEMPER_TRADE[m.family]]} ${s}` : `${matName(m.family, m.tier)} · ${h.toLocaleString()} / ${need}`,
        ok: skill < s ? false : h >= need ? true : undefined, dim: skill < s || h < need, title: game.resources[m.id]?.name };
    }),
  ]);

  const hearts = $derived<Swatch[]>(!hearted || !brief ? [] : [
    { id: '', color: null, name: __t('No heart'), sub: __t('One can be set into it later.') },
    ...HEARTS.map((h) => {
      const n = have(h.id);
      return { id: h.id, color: h.color, name: heartName(h), sub: heartText(h, brief, game.weaponTypes), note: n > 0 ? __t('you have {0}', [n.toLocaleString()]) : __t('found in {0}', [HEART_LANDS[h.element]]), ok: n > 0 ? true : undefined, dim: n < 1 };
    }),
  ]);

  let full = $state<ItemTemplate | null>(null);
  $effect(() => {
    const id = r?.out_id;
    if (!id) return;
    void fullItem(id).then((x) => { if (r?.out_id === id) full = x; });
  });
  const made = $derived(full && full.id === r?.out_id ? shaped(full, shape) : null);
  /** What a tool or a piece of camp gear is good for: they have no numbers of their own. */
  const use = $derived(!brief || !r ? '' : brief.slot === 'tool' ? __t('For {0} in places of the {1} tier', [__t(TOOL_INFO[brief.tool_kind ?? '']?.does ?? ''), matName('ingot', r.tier)]) : brief.slot === 'camp' ? CAMP_INFO[brief.camp_kind as CampKind]?.does(r.tier, shape?.k ?? 1) ?? '' : '');
  const stats = $derived([...(use ? [use] : []), ...(made ? [...baseStatList({ item: made, quality_mult: 1, rarity: made.rarity, upgrade: 0 } as unknown as InventoryEntry), ...(brief?.slot === 'tool' && shape ? [...shapeLines(shape, brief).plus, ...shapeLines(shape, brief).minus] : modsText(made.mods))] : [])]);
  const cost = $derived(r ? Object.entries(needs(r, aim, temper?.id ?? null, heart?.id ?? null)) : []);
  let open = $state(false);
  const resColor = (id: string) => { const hc = heartOf(id)?.color; if (hc) return hc; const x = game.resources[id]; return x && (x.kind === 'ingot' || x.kind === 'plank' || x.kind === 'leather' || x.kind === 'cloth' || x.kind === 'cutgem') ? matColor(x.kind, x.tier) : 'var(--muted)'; };
</script>

{#if K && r && brief}
  <div class="wrap"><div class="forge">
    <section class="stage" style:--c={matColor(bodyMat, r.tier)} style:--t={temper ? matColor(temper.family, temper.tier) : matColor(bodyMat, r.tier)}>
      <ForgeArt picture={pictureOf(brief)} body={art.body} temper={art.trim} heart={heart?.color} wood={art.wood} label={name} rich={richOf(r.tier)} />
      <div class="about">
      <h4>{name}</h4>
      <div class="small"><Metal t={r.tier} of={brief} /> {#if !forAll}<span class:bad={wearLevel(brief.min_level) > me.character.level} class:muted={wearLevel(brief.min_level) <= me.character.level}>lv {brief.min_level}</span>{/if} {#if brief.min_level > MAX_LEVEL}<span class="muted">· worn from level {MAX_LEVEL}</span>{/if} {#if kind !== 'ammo'}<span class="muted">· {rarityName(brief.rarity)}+</span>{/if}</div>
      <div class="stats small">{#each stats as s (s)}<span>{s}</span>{/each}</div>
      <p class="nature small" aria-live="polite">{#if temper}<strong>{natureName(temper.word)}</strong> {temperText(temper, brief, game.weaponTypes)}{:else if temperFam}<span class="muted">{T.plain}</span>{/if}</p>
      {#if heart}<p class="nature small" style:--t={heart.color}><strong>{heartName(heart)}</strong> {heartText(heart, brief, game.weaponTypes)}</p>{/if}
      <button class="link small" aria-expanded={open} onclick={() => (open = !open)}>{open ? 'Hide details ▴' : 'All details ▾'}</button>
      </div>
    </section>

    <section class="picks">
      <div>
        <h5>What do you make?{#if p.key} <button class="link small" aria-expanded={choosing} onclick={() => (choosing = !choosing)}>{choosing ? 'Close ▴' : 'Something else ▾'}</button>{/if}</h5>
        {#if choosing || !p.key}
        {#if cats.length > 1}
          <div class="row cats">{#each cats as [id, l] (id)}<button class="chip" class:sel={K.cat === id} aria-pressed={K.cat === id} onclick={() => { const same = kinds.find((k) => k.cat === id && k.label === K.label) ?? kinds.find((k) => k.cat === id); if (same) { set({ key: same.key }); choosing = true; } }}>{l}</button>{/each}</div>
        {/if}
        <div class="kinds">
          {#each kinds.filter((k) => k.cat === K.cat) as k (k.key)}
            <button class:on={k.key === K.key} aria-pressed={k.key === K.key} onclick={() => { set({ key: k.key }); choosing = false; }}>
              <ForgeArt picture={pictureOf(k.t)} body={artColors(k.t, r.tier).body} temper={artColors(k.t, r.tier).trim} wood={artColors(k.t, r.tier).wood} size={42} anvil={false} /><span>{k.label}</span>
            </button>
          {/each}
        </div>
        {:else}<p class="now"><ForgeArt picture={pictureOf(plain ?? K.t)} body={art.body} temper={plain && artColors(plain, r.tier).trim} wood={art.wood} size={34} anvil={false} /> {K.label}{#if cats.length > 1} <span class="muted small">{K.catLabel}</span>{/if}</p>{/if}
        {#if K.lines.length > 1}
          <div class="row cats" role="group" aria-label="Pattern">
            {#each K.lines as l (l)}{@const x = mine.find((q) => lineOf(q) === l && q.tier === r.tier) ?? (kind === 'ammo' ? mine.filter((q) => lineOf(q) === l && q.tier < r.tier).at(-1) ?? mine.find((q) => lineOf(q) === l) : undefined)}
              {#if x}<button class="chip" class:sel={l === line} aria-pressed={l === line} onclick={() => set({ line: { ...p.line, [K.key]: l } })}>{kind === 'ammo' ? game.itemBrief[x.out_id]?.name : x.name}</button>{/if}
            {/each}
          </div>
        {/if}
      </div>

      {#if forms.length && plain}
        <div>
          <h5>Shape <span class="muted">its look, a plus and a minus</span> <Info label="Shape"><p>One pattern, several shapes. Each has a name and a look of its own, gives something and takes something: none is simply better than another.</p>
            {#if forAll || kind === 'gear' || kind === 'ammo'}<p>All shapes take the same materials. More skill opens more of them.</p>{:else}<p>All shapes take the same materials and need the same strength to be used. More skill opens more of them.</p>{/if}{#if !forAll && kind !== 'ammo'}<p>Reforging keeps the shape, and a town order takes the piece in any shape.</p>{/if}</Info></h5>
          <Shapes t={plain} list={forms} value={shape?.id ?? ''} onpick={(id) => set({ shape: { ...p.shape, [shapeFamily(plain!) ?? '']: id } })} body={art.body} trim={art.trim} wood={art.wood}
            skill={r.prof ? skillOf(r) : Infinity} prof={r.prof ? PROF_LABEL[r.prof] : ''} />
        </div>
      {/if}

      <div>
        {#if jewel}<h5>{bodyMat === 'plank' ? __t('Wood') : __t('Stone')} <span class="muted">how strong it is: the tier</span></h5>{:else}<h5>Body <span class="muted">how strong it is: the tier</span></h5>{/if}
        <Swatches long={bodyMat === 'cloth' || bodyMat === 'leather' || forAll} label={jewel ? (bodyMat === 'plank' ? __t('Wood') : __t('Stone')) : __t('Body')} list={bodies} value={String(r.tier)} onpick={(id) => set({ tier: +id })} />
      </div>

      {#if temperFam}
        <div>
          {#if jewel}
            <h5>Second stone <span class="muted">what it is like</span> <Info label="Second stone"><p>Every cut gem has a nature of its own, and any tier goes into any piece: old gems stay useful. What it gives grows with the tier of the piece. A ring gets two thirds of what a necklace or an artifact gets.</p>
              <p>A piece takes 1 to 7 stones, by its tier. Only pieces that come out use them. To set a gem you need the Gemcutting its tier asks for.</p>
              <p>A finished piece can get a second stone later, or another one: open "Stone and heart" above.</p></Info></h5>
          {:else if kind === 'tool'}
            <h5>Handle <span class="muted">what it is like</span> <Info label="Handle"><p>Every wood has a nature of its own, and any tier fits any tool: old planks stay useful. A handle gives one, two or three work lines; they grow with the tier of the tool.</p>
              <p>Work speed makes the work faster. Yield can bring one more unit or piece. Finesse finds rarer things and makes better quality. Steady hand means fewer ambushes and fewer failed pieces. Learning gives more experience.</p>
              <p>A handle takes 1 to 7 planks, by the tier of the tool. Only tools that come out use them. To work a wood you need the Woodworking its tier asks for.</p>
              <p>A finished tool can get another handle later: open "Handle and lining" above.</p></Info></h5>
          {:else if kind === 'gear'}
            <h5>Lining <span class="muted">what it is like</span> <Info label="Lining"><p>Every leather has a nature of its own, and any tier goes into any belt or backpack: old leather stays useful. What it gives grows with the tier of the piece. It is about a third of what a chest piece gets.</p>
              <p>A lining takes 1 unit for every tier of the piece. Only pieces that come out use it. To work a leather you need the Leatherworking its tier asks for.</p>
              <p>A finished piece can get a lining later, or another one: open "Handle and lining" above.</p></Info></h5>
          {:else}
            <h5>Temper <span class="muted">what it is like</span> <Info label="Temper"><p>Every {familyName(temperFam)} has a nature of its own, and any tier works with any body: old materials stay useful. What it gives grows with the tier of the piece.</p>
              <p>A big piece (weapon, shield, chest, legs) takes 2 units for every tier of its body, a small one takes 1. Only pieces that come out use the temper. To work a material you need the skill its tier asks for.</p>
              <p>A finished piece can get a temper later, or another one: open "Temper" above.</p></Info></h5>
          {/if}
          <Swatches gem label={T.name} list={tempers} value={temper?.id ?? ''} onpick={(id) => set({ temper: { ...p.temper, [temperFam!]: id } })} />
        </div>
      {/if}

      {#if hearted}
        <div>
          <h5>Heart <span class="muted">its element</span> <Info label="Heart"><p>Hearts are rare finds without a tier: any of them goes into any weapon, shield, piece of armor or jewelry. A weapon with a heart strikes again with its element now and then and leaves the foe open for a combo. Armor with a heart resists the element and makes your own blows of it a little stronger. A ring does only the second, a necklace only the first, an artifact a little of both.</p>
            <p>You find them while you gather, about one in 40 finds, and on the monsters of the same lands. In its own weather a heart is found twice as often, and a weapon strikes with it twice as often.</p>
            {#if jewel}<p>One heart goes into one piece. A finished piece can get one later, or another one: open "Stone and heart" above.</p>{:else}<p>One heart goes into one piece. A finished piece can get one later, or another one: open "Temper and heart" above.</p>{/if}</Info></h5>
          <Swatches gem glow label="Heart" list={hearts} value={heart?.id ?? ''} onpick={(id) => set({ heart: id })} />
        </div>
      {/if}

      <div class="make">
        <h5>It takes</h5>
        <div class="cost">
          {#each cost as [k, v] (k)}<span class:short={have(k) < v}><i style:background={resColor(k)}></i><strong>{v}</strong> {game.resources[k]?.name ?? k} <span class="muted">({have(k).toLocaleString()})</span></span>{/each}
          {#if goldOf(r, aim)}<span class:short={me.character.gold < goldOf(r, aim)}><i style:background="#e0b34c"></i>{goldOf(r, aim).toLocaleString()} gold</span>{/if}
          {#if r.prof}<span class:short={lacks(r)}>{PROF_LABEL[r.prof]} {r.prof_level ?? 0}{lacks(r) ? ` (you: ${skillOf(r)})` : ''}</span>{/if}
          {#if aimCost(r, aim) > 1}<span class="aimed" title="Aiming for {rarityName(aim)} takes more materials and a higher fee for every piece">×{aimCost(r, aim)} cost</span>{/if}
        </div>
        <CraftOdds {r} {aim} temper={temper?.id ?? null} heart={heart?.id ?? null} />
        {#if blocked}<p class="small bad">{blocked}</p>{/if}
        <CraftActs {r} {aim} onaim={(a) => (aims[r.id] = a)} temper={temper?.id ?? null} heart={heart?.id ?? null} shape={shape?.id ?? null} {name} {working} {blocked} />
      </div>
    </section>
    {#if open}<div class="full"><ItemDetails itemId={shapedId(r.out_id, shape)} head={false} rarity={aim || null} /></div>{/if}
  </div></div>
{/if}

<style>
  /* The workshop stands in the side panel of the map (narrow) or fills a phone; only a wide place gets two columns. */
  .wrap { container-type: inline-size; }
  .forge { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.9rem 1.2rem; align-items: start; }
  .stage {
    position: sticky; top: 0; z-index: 2; display: grid; grid-template-columns: 7.6rem minmax(0, 1fr); align-items: center; gap: 0.2rem 0.8rem; padding: 0.5rem 0.7rem; border-radius: 12px; border: 1px solid var(--line);
    background: radial-gradient(circle at 4.2rem 45%, color-mix(in srgb, var(--t) 30%, transparent), transparent 9rem), linear-gradient(180deg, color-mix(in srgb, var(--c) 10%, #14100e), #0f0c0a); box-shadow: 0 -0.9rem 0 0 var(--panel), 0 6px 14px -8px #000;
  }
  .stage :global(.fa) { width: 100%; height: auto; }
  .about { display: grid; gap: 0.2rem; min-width: 0; justify-items: start; }
  h4 { margin: 0; font-size: 1.1rem; line-height: 1.2; }
  .stats { display: flex; flex-wrap: wrap; gap: 0 0.7rem; }
  .nature { margin: 0; color: color-mix(in srgb, var(--t) 45%, #fff); line-height: 1.3; }
  @container (min-width: 720px) {
    .forge { grid-template-columns: 17rem minmax(0, 1fr); }
    .stage { grid-template-columns: minmax(0, 1fr); padding: 0.8rem; text-align: center; background: radial-gradient(circle at 50% 34%, color-mix(in srgb, var(--t) 24%, transparent), transparent 62%), linear-gradient(180deg, color-mix(in srgb, var(--c) 8%, #14100e), #0f0c0a); }
    .about { justify-items: center; }
    .stats { justify-content: center; }
  }
  .picks { display: grid; gap: 1rem; min-width: 0; grid-template-columns: minmax(0, 1fr); }
  h5 { margin: 0 0 0.4rem; font-size: 1rem; }
  h5 .muted, h5 .link { font-weight: 400; font-size: 0.86em; }
  h5 .link { margin-left: 0.5rem; }
  .chip { min-height: 34px; padding: 0 0.75rem; border-radius: 999px; font-size: 0.85rem; }
  .chip.sel { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 20%, transparent); }
  .cats { gap: 0.35rem; margin-bottom: 0.4rem; flex-wrap: wrap; }
  .kinds { display: grid; grid-template-columns: repeat(auto-fill, minmax(5.2rem, 1fr)); gap: 0.25rem; margin-bottom: 0.4rem; }
  .kinds button { display: grid; justify-items: center; align-content: start; gap: 0.15rem; padding: 0.35rem 0.2rem; font-size: 0.78em; line-height: 1.15; white-space: normal; overflow-wrap: anywhere; background: none; border: 1px solid transparent; border-radius: 8px; }
  .kinds button.on { background: var(--panel-2); border-color: var(--accent); }
  .now { display: flex; align-items: center; gap: 0.5rem; margin: 0 0 0.4rem; }
  .cost { display: flex; flex-wrap: wrap; gap: 0.25rem 0.9rem; }
  .cost > span { color: var(--good); } .cost > span.short { color: var(--bad); }
  .cost i { display: inline-block; width: 0.65em; height: 0.65em; border-radius: 50%; margin-right: 0.35em; }
  .aimed, .cost > span.aimed { color: #b58cff; }
  .make { display: grid; gap: 0.35rem; padding: 0.7rem 0.8rem; border: 1px solid var(--line); border-radius: 10px; background: var(--panel-2); }
  .make h5, .make p { margin: 0; }
  .full { grid-column: 1 / -1; }
</style>
