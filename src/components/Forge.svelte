<script lang="ts">
  import { untrack } from 'svelte';
  /**
   * v0.36.4: making weapons and armor, v0.38.3: jewelry, v0.38.5: tools, belts, bags, camp gear and arrows. You say what it is, what its body is made of (how strong it is, the
   * tier) and what it is tempered with (what it is like; for jewelry a second stone, for a tool its handle), and see the piece before you make it. Costs and chances come from
   * lib/bench.svelte.ts.
   */
  import { fullItem, game } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { above, aimP, baseRar, bench, canAim, aimChoices, aimCost, canMake, failP, goldOf, have, lacks, needs, pct, skillOf } from '../lib/bench.svelte';
  import { richOf } from '../lib/gearlook';
  import { pictureOf } from '../lib/forgeart';
  import { itemCat } from '../lib/itemsort';
  import { baseStatList } from '../lib/itemtext';
  import { heartName, heartOf, HEART_LANDS, HEARTS, heartText, takesHeart } from '../lib/hearts';
  import { artColors, bodyFamily, familyName, matColor, matName, natureName, TEMPER_TRADE, TEMPERS, temperFamily, temperOf, temperText, temperUnits, type TemperFamily } from '../lib/temper';
  import { TIER_NEED } from '../lib/profbonus';
  import { shapeFamily, shapeName, shapeOf, shaped, shapedId, shapeLines, shapesFor } from '../lib/shapes';
  import { CAMP_INFO, MAX_LEVEL, PROF_LABEL, profLevel, modsText, rarityName, wearLevel, TOOL_INFO, type CampKind, type InventoryEntry, type ItemTemplate, type Recipe, type Station } from '../lib/types';
  import { screen } from '../lib/screen.svelte';
  import CraftActs from './CraftActs.svelte';
  import CraftOdds from './CraftOdds.svelte';
  import Dot from './Dot.svelte';
  import ForgeArt from './ForgeArt.svelte';
  import Info from './Info.svelte';
  import ItemDetails from './ItemDetails.svelte';
  import Metal from './Metal.svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  import PickRow from './PickRow.svelte';
  import Shapes from './Shapes.svelte';
  import StepSheet from './StepSheet.svelte';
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
      return { id: m.id, color: matColor(m.family, m.tier), name: natureName(m.word), sub: temperText(m, brief, game.weaponTypes), note: skill < s ? `${matName(m.family, m.tier)} · ${PROF_LABEL[TEMPER_TRADE[m.family]]} ${s}` : `${matName(m.family, m.tier)} · ${h.toLocaleString()} / ${need}`,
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

  // v0.39.3: phones: one line for every choice, each opens its list in a sheet.
  type Step = 'piece' | 'shape' | 'body' | 'temper' | 'heart' | 'rarity';
  let sheet = $state<Step | 'details' | null>(null);
  const steps = $derived<Step[]>(!r ? [] : (['piece', forms.length ? 'shape' : '', 'body', temperFam ? 'temper' : '', hearted ? 'heart' : '', canAim(r) ? 'rarity' : ''] as (Step | '')[]).filter((x): x is Step => !!x));
  const bodyName = $derived(jewel ? (bodyMat === 'plank' ? __t('Wood') : __t('Stone')) : __t('Body'));
  const STEP = $derived<Record<Step, { name: string }>>({ piece: { name: __t('What do you make?') }, shape: { name: __t('Shape') }, body: { name: bodyName }, temper: { name: T.name }, heart: { name: __t('Heart') }, rarity: { name: __t('Rarity') } });
  interface Line { value: string; sub?: string; right?: string; tone?: '' | 'good' | 'bad' }
  const line2 = $derived.by<Record<Step, Line>>(() => {
    const b = bodies.find((x) => x.id === String(r?.tier)), t = tempers.find((x) => x.id === temper?.id), h = hearts.find((x) => x.id === heart?.id), x = shape && brief ? shapeLines(shape, brief) : null;
    return {
      piece: { value: K?.label ?? '', sub: K && K.lines.length > 1 ? r?.name : cats.length > 1 ? K?.catLabel : '' },
      shape: { value: shape ? shapeName(shape) : __t('Plain'), sub: x ? [...x.plus, ...x.minus].join(' · ') : '', tone: 'bad', right: shape && r?.prof && skillOf(r) < shape.need ? `${PROF_LABEL[r.prof]} ${shape.need}` : '' },
      body: { value: b?.name ?? '', sub: forAll ? b?.sub : '', right: b?.note ?? __t('not enough'), tone: b?.note && b.ok ? 'good' : 'bad' },
      temper: { value: t?.name ?? T.none, sub: t?.sub, right: t?.note?.split(' · ').at(-1), tone: !t ? '' : t.dim ? 'bad' : 'good' },
      heart: { value: h?.name ?? __t('No heart'), sub: h?.sub, right: h?.note, tone: !h ? '' : h.dim ? 'bad' : 'good' },
      rarity: { value: aim ? rarityName(aim) : r ? __t('As it comes ({0}+)', [rarityName(baseRar(r))]) : '', right: aim && r ? __t('×{0} cost', [aimCost(r, aim)]) : '' },
    };
  });
</script>

<!-- The parts of the forge: on a PC they stand under each other, on a phone each opens from its own line (v0.39.3). -->
{#snippet drawing(b: ItemTemplate)}
      <ForgeArt picture={pictureOf(b)} body={art.body} temper={art.trim} heart={heart?.color} wood={art.wood} label={name} rich={richOf(r.tier)} />
{/snippet}
{#snippet about(b: ItemTemplate)}
      <h4>{name}</h4>
      <div class="small"><Metal t={r.tier} of={b} /> {#if !forAll}<span class:bad={wearLevel(b.min_level) > me.character.level} class:muted={wearLevel(b.min_level) <= me.character.level}>lv {b.min_level}</span>{/if} {#if b.min_level > MAX_LEVEL}<span class="muted">· worn from level {MAX_LEVEL}</span>{/if} {#if kind !== 'ammo'}<span class="muted">· {rarityName(b.rarity)}+</span>{/if}</div>
      <div class="stats small">{#each stats as s (s)}<span>{s}</span>{/each}</div>
      <p class="nature small" aria-live="polite">{#if temper}<strong>{natureName(temper.word)}</strong> {temperText(temper, b, game.weaponTypes)}{:else if temperFam}<span class="muted">{T.plain}</span>{/if}</p>
      {#if heart}<p class="nature small" style:--t={heart.color}><strong>{heartName(heart)}</strong> {heartText(heart, b, game.weaponTypes)}</p>{/if}
{/snippet}
{#snippet pieces()}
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
{/snippet}
{#snippet patterns()}
        {#if K.lines.length > 1}
          <div class="row cats" role="group" aria-label="Pattern">
            {#each K.lines as l (l)}{@const x = mine.find((q) => lineOf(q) === l && q.tier === r.tier) ?? (kind === 'ammo' ? mine.filter((q) => lineOf(q) === l && q.tier < r.tier).at(-1) ?? mine.find((q) => lineOf(q) === l) : undefined)}
              {#if x}<button class="chip" class:sel={l === line} aria-pressed={l === line} onclick={() => set({ line: { ...p.line, [K.key]: l } })}>{kind === 'ammo' ? game.itemBrief[x.out_id]?.name : x.name}</button>{/if}
            {/each}
          </div>
        {/if}
{/snippet}
{#snippet shapeInfo()}<Info label="Shape"><p>One pattern, several shapes. Each has a name and a look of its own, gives something and takes something: none is simply better than another.</p>
            {#if forAll || kind === 'gear' || kind === 'ammo'}<p>All shapes take the same materials. More skill opens more of them.</p>{:else}<p>All shapes take the same materials and need the same strength to be used. More skill opens more of them.</p>{/if}{#if !forAll && kind !== 'ammo'}<p>Reforging keeps the shape, and a town order takes the piece in any shape.</p>{/if}</Info>{/snippet}
{#snippet shapeList()}{#if plain}
          <Shapes t={plain} list={forms} value={shape?.id ?? ''} onpick={(id) => set({ shape: { ...p.shape, [shapeFamily(plain!) ?? '']: id } })} body={art.body} trim={art.trim} wood={art.wood}
            skill={r.prof ? skillOf(r) : Infinity} prof={r.prof ? PROF_LABEL[r.prof] : ''} />
{/if}{/snippet}
{#snippet bodyList()}<Swatches long={bodyMat === 'cloth' || bodyMat === 'leather' || forAll} label={jewel ? (bodyMat === 'plank' ? __t('Wood') : __t('Stone')) : __t('Body')} list={bodies} value={String(r.tier)} onpick={(id) => set({ tier: +id })} />{/snippet}
{#snippet temperInfo()}
  {#if jewel}<Info label="Second stone"><p>Every cut gem has a nature of its own, and any tier goes into any piece: old gems stay useful. What it gives grows with the tier of the piece. A ring gets two thirds of what a necklace or an artifact gets.</p>
              <p>A piece takes 1 to 7 stones, by its tier. Only pieces that come out use them. To set a gem you need the Gemcutting its tier asks for.</p>
              <p>A finished piece can get a second stone later, or another one: open "Stone and heart" above.</p></Info>
  {:else if kind === 'tool'}<Info label="Handle"><p>Every wood has a nature of its own, and any tier fits any tool: old planks stay useful. A handle gives one, two or three work lines; they grow with the tier of the tool.</p>
              <p>Work speed makes the work faster. Yield can bring one more unit or piece. Finesse finds rarer things and makes better quality. Steady hand means fewer ambushes and fewer failed pieces. Learning gives more experience.</p>
              <p>A handle takes 1 to 7 planks, by the tier of the tool. Only tools that come out use them. To work a wood you need the Woodworking its tier asks for.</p>
              <p>A finished tool can get another handle later: open "Handle and lining" above.</p></Info>
  {:else if kind === 'gear'}<Info label="Lining"><p>Every leather has a nature of its own, and any tier goes into any belt or backpack: old leather stays useful. What it gives grows with the tier of the piece. It is about a third of what a chest piece gets.</p>
              <p>A lining takes 1 unit for every tier of the piece. Only pieces that come out use it. To work a leather you need the Leatherworking its tier asks for.</p>
              <p>A finished piece can get a lining later, or another one: open "Handle and lining" above.</p></Info>
  {:else}<Info label="Temper"><p>Every {familyName(temperFam!)} has a nature of its own, and any tier works with any body: old materials stay useful. What it gives grows with the tier of the piece.</p>
              <p>A big piece (weapon, shield, chest, legs) takes 2 units for every tier of its body, a small one takes 1. Only pieces that come out use the temper. To work a material you need the skill its tier asks for.</p>
              <p>A finished piece can get a temper later, or another one: open "Temper" above.</p></Info>{/if}
{/snippet}
{#snippet temperList()}<Swatches gem label={T.name} list={tempers} value={temper?.id ?? ''} onpick={(id) => set({ temper: { ...p.temper, [temperFam!]: id } })} />{/snippet}
{#snippet heartInfo()}<Info label="Heart"><p>Hearts are rare finds without a tier: any of them goes into any weapon, shield, piece of armor or jewelry. A weapon with a heart strikes again with its element now and then and leaves the foe open for a combo. Armor with a heart resists the element and makes your own blows of it a little stronger. A ring does only the second, a necklace only the first, an artifact a little of both.</p>
            <p>You find them while you gather, about one in 40 finds, and on the monsters of the same lands. In its own weather a heart is found twice as often, and a weapon strikes with it twice as often.</p>
            {#if jewel}<p>One heart goes into one piece. A finished piece can get one later, or another one: open "Stone and heart" above.</p>{:else}<p>One heart goes into one piece. A finished piece can get one later, or another one: open "Temper and heart" above.</p>{/if}</Info>{/snippet}
{#snippet heartList()}<Swatches gem glow label="Heart" list={hearts} value={heart?.id ?? ''} onpick={(id) => set({ heart: id })} />{/snippet}
{#snippet takes()}
        <div class="cost">
          {#each cost as [k, v] (k)}<span class:short={have(k) < v}><i style:background={resColor(k)}></i><strong>{v}</strong> {game.resources[k]?.name ?? k} <span class="muted">({have(k).toLocaleString()})</span></span>{/each}
          {#if goldOf(r, aim)}<span class:short={me.character.gold < goldOf(r, aim)}><i style:background="#e0b34c"></i>{goldOf(r, aim).toLocaleString()} gold</span>{/if}
          {#if r.prof}<span class:short={lacks(r)}>{PROF_LABEL[r.prof]} {r.prof_level ?? 0}{lacks(r) ? ` (you: ${skillOf(r)})` : ''}</span>{/if}
          {#if aimCost(r, aim) > 1}<span class="aimed" title="Aiming for {rarityName(aim)} takes more materials and a higher fee for every piece">×{aimCost(r, aim)} cost</span>{/if}
        </div>
        <CraftOdds {r} {aim} temper={temper?.id ?? null} heart={heart?.id ?? null} />
{/snippet}

{#if K && r && brief && screen.phone}
  <!-- v0.39.3: on a phone the whole piece fits on one screen: the drawing, one line for every choice, what it takes, and the button under the thumb. -->
  <div class="fp" style:--c={matColor(bodyMat, r.tier)} style:--t={temper ? matColor(temper.family, temper.tier) : matColor(bodyMat, r.tier)}>
    <section class="stage">
      {@render drawing(brief)}
      <div class="about">{@render about(brief)}<button class="link small more" aria-haspopup="dialog" onclick={() => (sheet = 'details')}>All details ›</button></div>
    </section>
    <div class="rows">
      {#each steps as s (s)}
        <PickRow label={STEP[s].name} {...line2[s]} onclick={() => (sheet = s)}>
          {#snippet icon()}
            {#if s === 'piece'}<ForgeArt picture={pictureOf(plain ?? K.t)} body={art.body} temper={art.trim} wood={art.wood} size={40} anvil={false} />
            {:else if s === 'shape'}<ForgeArt picture={pictureOf(brief)} body={art.body} temper={art.trim} wood={art.wood} size={40} anvil={false} />
            {:else if s === 'body'}<Dot color={matColor(bodyMat, r.tier)} />
            {:else if s === 'temper'}<Dot kind="gem" color={temper && matColor(temper.family, temper.tier)} />
            {:else if s === 'heart'}<Dot kind="glow" color={heart?.color} />
            {:else}<Dot kind="gem" color="var(--{aim || baseRar(r)})" />{/if}
          {/snippet}
        </PickRow>
      {/each}
    </div>
    <div class="takes">{@render takes()}</div>
    <CraftActs {r} {aim} onaim={(a) => (aims[r.id] = a)} temper={temper?.id ?? null} heart={heart?.id ?? null} shape={shape?.id ?? null} {name} {working} {blocked} />
  </div>
  {#if sheet === 'details'}
    <PhoneSheet title={name} onclose={() => (sheet = null)}><ItemDetails itemId={shapedId(r.out_id, shape)} head={false} rarity={aim || null} /></PhoneSheet>
  {:else if sheet && steps.includes(sheet)}
    {@const art0 = art}{@const next = steps[steps.indexOf(sheet) + 1] ?? null}
    {#key sheet}
    <StepSheet title={STEP[sheet].name} onclose={() => (sheet = null)} next={next && STEP[next].name} onnext={() => (sheet = next)}>
      {#snippet info()}{#if sheet === 'shape'}{@render shapeInfo()}{:else if sheet === 'temper'}{@render temperInfo()}{:else if sheet === 'heart'}{@render heartInfo()}{/if}{/snippet}
      {#snippet art()}<ForgeArt picture={pictureOf(brief)} body={art0.body} temper={art0.trim} heart={heart?.color} wood={art0.wood} size={58} anvil={false} rich={richOf(r.tier)} />{/snippet}
      {#snippet now()}<strong>{name}</strong> <span class="small"><Metal t={r.tier} of={brief} /></span><div class="stats small">{#each stats as s (s)}<span>{s}</span>{/each}</div>{/snippet}
      {#if sheet === 'piece'}{@render pieces()}{@render patterns()}
      {:else if sheet === 'shape'}{@render shapeList()}
      {:else if sheet === 'body'}{@render bodyList()}
      {:else if sheet === 'temper'}{@render temperList()}
      {:else if sheet === 'heart'}{@render heartList()}
      {:else}
        <p class="small muted">The higher you aim, the more pieces fail and the more each one takes. A piece that comes out can still be rarer than the aim.</p>
        <div class="aims" role="group" aria-label="Rarity">
          <button class:on={!aim} aria-pressed={!aim} onclick={() => (aims[r.id] = '')}><strong>{__t('As it comes')}</strong><span class="small muted">{rarityName(baseRar(r))}+ · {__t('{0} comes out', [pct(1 - failP(r))])}</span></button>
          {#each aimChoices(r) as a (a)}<button class:on={aim === a} aria-pressed={aim === a} onclick={() => (aims[r.id] = a)}><strong class={a}>{rarityName(a)}</strong><span class="small muted">{__t('{0} comes out', [pct((1 - failP(r)) * aimP(r, a))])} · {__t('×{0} cost', [aimCost(r, a)])}</span></button>{/each}
        </div>
      {/if}
    </StepSheet>
    {/key}
  {/if}
{:else if K && r && brief}
  <div class="wrap"><div class="forge">
    <section class="stage" style:--c={matColor(bodyMat, r.tier)} style:--t={temper ? matColor(temper.family, temper.tier) : matColor(bodyMat, r.tier)}>
      {@render drawing(brief)}
      <div class="about">
      {@render about(brief)}
      <button class="link small" aria-expanded={open} onclick={() => (open = !open)}>{open ? 'Hide details ▴' : 'All details ▾'}</button>
      </div>
    </section>

    <section class="picks">
      <div>
        <h5>What do you make?{#if p.key} <button class="link small" aria-expanded={choosing} onclick={() => (choosing = !choosing)}>{choosing ? 'Close ▴' : 'Something else ▾'}</button>{/if}</h5>
        {#if choosing || !p.key}
        {@render pieces()}
        {:else}<p class="now"><ForgeArt picture={pictureOf(plain ?? K.t)} body={art.body} temper={plain && artColors(plain, r.tier).trim} wood={art.wood} size={34} anvil={false} /> {K.label}{#if cats.length > 1} <span class="muted small">{K.catLabel}</span>{/if}</p>{/if}
        {@render patterns()}
      </div>

      {#if forms.length && plain}
        <div>
          <h5>Shape <span class="muted">its look, a plus and a minus</span> {@render shapeInfo()}</h5>
          {@render shapeList()}
        </div>
      {/if}

      <div>
        {#if jewel}<h5>{bodyMat === 'plank' ? __t('Wood') : __t('Stone')} <span class="muted">how strong it is: the tier</span></h5>{:else}<h5>Body <span class="muted">how strong it is: the tier</span></h5>{/if}
        {@render bodyList()}
      </div>

      {#if temperFam}
        <div>
          {#if jewel}
            <h5>Second stone <span class="muted">what it is like</span> {@render temperInfo()}</h5>
          {:else if kind === 'tool'}
            <h5>Handle <span class="muted">what it is like</span> {@render temperInfo()}</h5>
          {:else if kind === 'gear'}
            <h5>Lining <span class="muted">what it is like</span> {@render temperInfo()}</h5>
          {:else}
            <h5>Temper <span class="muted">what it is like</span> {@render temperInfo()}</h5>
          {/if}
          {@render temperList()}
        </div>
      {/if}

      {#if hearted}
        <div>
          <h5>Heart <span class="muted">its element</span> {@render heartInfo()}</h5>
          {@render heartList()}
        </div>
      {/if}

      <div class="make">
        <h5>It takes</h5>
        {@render takes()}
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
  /* v0.39.3: phones */
  .fp { display: flex; flex-direction: column; gap: 0.5rem; min-height: 100%; }
  .fp .stage { position: relative; grid-template-columns: 6.4rem minmax(0, 1fr); padding: 0.4rem 0.7rem; box-shadow: none; }
  .more::after { content: ''; position: absolute; inset: 0; }   /* a tap anywhere on the drawing opens them */
  .rows { display: grid; gap: 0.3rem; }
  .takes { padding: 0.1rem 0.2rem 0; }
  .aims { display: grid; gap: 0.45rem; }
  .aims button { display: grid; gap: 0.1rem; padding: 0.55rem 0.8rem; text-align: left; }
  .aims button.on { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 16%, var(--panel-2)); box-shadow: 0 0 0 1px var(--accent); }
  @media (max-width: 860px) {
    .kinds { grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.4rem; margin: 0.6rem 0; }
    .kinds button { font-size: 0.85rem; padding: 0.5rem 0.25rem; border-color: var(--line); background: var(--panel-2); }
    .kinds button.on { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 16%, var(--panel-2)); }
    .chip { min-height: 2.7rem; padding: 0 0.95rem; font-size: 0.95rem; }
  }
</style>
