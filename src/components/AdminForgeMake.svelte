<script lang="ts">
  // v0.44.5: the choices of the anvil in the Free Forge: the shape the piece is made in, its temper and its heart.
  import { game } from '../lib/game.svelte';
  import { HEARTS, heartName, heartOf, heartText, takesHeart } from '../lib/hearts';
  import { __t } from '../lib/i18n/index.svelte';
  import { shapeOf, shapeName, shapesFor } from '../lib/shapes';
  import { artColors, isJewel, matColor, matName, natureName, temperFamily, temperOf, TEMPERS, temperText } from '../lib/temper';
  import { itemTier, type ItemTemplate } from '../lib/types';
  import Fold from './Fold.svelte';
  import Shapes from './Shapes.svelte';
  import Swatches, { type Swatch } from './Swatches.svelte';

  let { base, level, toolTier, shape, temper, heart, onshape, ontemper, onheart }: {
    base: ItemTemplate; level: number; toolTier: number; shape: string; temper: string; heart: string;
    onshape: (id: string) => void; ontemper: (id: string) => void; onheart: (id: string) => void;
  } = $props();

  /** The base at the level the design has: what a temper and a heart give grows with it. */
  const piece = $derived({ ...base, min_level: level || base.min_level, tool_tier: base.slot === 'tool' ? toolTier || 1 : base.tool_tier });
  const forms = $derived(shapesFor(base));
  const family = $derived(temperFamily(base));
  const art = $derived(artColors(base, itemTier(piece), temperOf(temper)));
  /** What the temper is called on this kind of thing, as at the anvil. */
  const T = $derived(isJewel(base) ? { name: __t('Second stone'), none: __t('No second stone'), plain: __t('Without a second stone: a plain piece.') }
    : base.slot === 'tool' ? { name: __t('Handle'), none: __t('A plain handle'), plain: __t('With a plain handle: it does its work, no more.') }
    : base.slot === 'belt' || base.slot === 'backpack' ? { name: __t('Lining'), none: __t('No lining'), plain: __t('Without a lining: a plain piece.') }
    : { name: __t('Temper'), none: __t('No temper'), plain: __t('Without a temper: as plain as a piece from a shop.') });
  const tempers = $derived<Swatch[]>(!family ? [] : [
    { id: '', color: null, name: T.none, sub: T.plain },
    ...TEMPERS.filter((m) => m.family === family).map((m) => ({ id: m.id, color: matColor(m.family, m.tier), name: natureName(m.word), sub: temperText(m, piece, game.weaponTypes), note: matName(m.family, m.tier) })),
  ]);
  const hearts = $derived<Swatch[]>(!takesHeart(base) ? [] : [
    { id: '', color: null, name: __t('No heart') },
    ...HEARTS.map((h) => ({ id: h.id, color: h.color, name: heartName(h), sub: heartText(h, piece, game.weaponTypes) })),
  ]);
  const chosen = $derived(shapeOf(shape));
</script>

{#if forms.length}
  <h5>{__t('Shape')}{#if chosen}{' '}<span class="muted">· {shapeName(chosen)}</span>{/if}</h5>
  <Shapes t={base} list={forms} value={shape} onpick={onshape} body={art.body} trim={art.trim} wood={art.wood} />
{/if}
{#if tempers.length}
  <Fold id="forge-temper" plain title={T.name} note={tempers.find((x) => x.id === temper)?.name ?? T.none}>
    <Swatches gem label={T.name} list={tempers} value={temper} onpick={ontemper} />
  </Fold>
{/if}
{#if hearts.length}
  <Fold id="forge-heart" plain title={__t('Heart')} note={heartOf(heart) ? heartName(heartOf(heart)!) : __t('No heart')}>
    <Swatches gem glow label={__t('Heart')} list={hearts} value={heart} onpick={onheart} />
  </Fold>
{/if}

<style>
  h5 { margin: var(--s-1) 0 0; font-size: var(--fs-2); font-family: var(--font-title); font-weight: 600; }
  h5 span { font-weight: 400; }
</style>
