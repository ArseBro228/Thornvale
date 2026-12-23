<script lang="ts">
  /** v0.35.6: the deck of an Augur on the Skills page: every equipped skill is a card, two plain ones fill up a deck that is still thin, and the skills that are no cards at all. */
  import { equippedSkills, game, kitSkills } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { suitOf, type Suit } from '../lib/omens';
  import Info from './Info.svelte';
  import SkillFacts from './SkillFacts.svelte';
  import SkillIcon from './SkillIcon.svelte';
  import SuitMark from './SuitMark.svelte';

  const FULL = 5;
  const mine = $derived(equippedSkills());
  const kit = $derived(kitSkills());
  const plain = $derived(kit.filter((s) => s.fx && 'plain' in s.fx));
  const extra = $derived(kit.filter((s) => !(s.fx && 'plain' in s.fx)));
  const deck = $derived([...mine, ...(mine.length < FULL ? plain : [])]);
  const SUITS: [Suit, string, string][] = [['c', 'Cups', 'heal, shield and strengthen'], ['b', 'Blades', __t('physical')], ['s', 'Suns', 'fire and lightning'], ['m', 'Moons', 'everything else']];
  const sorted = $derived(SUITS.flatMap(([k]) => deck.filter((s) => suitOf(s) === k)));
  let open = $state<string | null>(null);
  const shown = $derived([...deck, ...extra].find((s) => s.id === open));
  const flip = (id: string) => (open = open === id ? null : id);
</script>

<div class="panel deckbook">
  <div class="spread">
    <h3>Your deck<Info label="Your deck"><p>Every skill you equip is a card. In a fight you hold three of them, and at the start of every turn your hand is full again. A card you have played stays away for 2 turns at least, so cooldowns mean nothing to you.</p><p>While you have fewer than {FULL} skills equipped, The Fool and The Full Cup fill up the deck.</p><p>A small deck brings your best cards back sooner. A large one has an answer to everything, a little later.</p><p>Effects that shorten cooldowns give a card you play a chance to go straight back into your hand.</p></Info></h3>
    <span class="small muted">{__t('Cards: {0}', [deck.length])}</span>
  </div>
  <div class="fan">
    {#each sorted as s (s.id)}
      <button class="mini" class:sel={open === s.id} class:plain={plain.includes(s)} data-suit={suitOf(s)} onclick={() => flip(s.id)} title={__t(s.description)}>
        <span class="cr"><SuitMark suit={suitOf(s)} size={15} /></span><SkillIcon skill={s} size={34} /><span class="nm">{__t(s.name)}</span>
      </button>
    {/each}
  </div>
  <div class="suits small">
    {#each SUITS as [k, name, what] (k)}<span><SuitMark suit={k} size={16} /> <b>{deck.filter((s) => suitOf(s) === k).length}</b> {__t(name)} <span class="muted">{__t(what)}</span></span>{/each}
  </div>
  {#if extra.length}
    <div class="extra"><span class="small muted">Always at hand, and no cards:</span>
      {#each extra as s (s.id)}<button class="chip small" class:on={open === s.id} onclick={() => flip(s.id)} title={__t(s.description)}>{__t(s.name)}</button>{/each}
    </div>
  {/if}
  {#if shown}
    <div class="what">
      <SkillIcon skill={shown} size={40} />
      <div><strong>{__t(shown.name)}</strong> <span class="small muted">{shown.mana ? __t('{0} mana', [shown.mana]) : __t('no mana')}</span>
        <div class="small">{__t(shown.description)}</div><SkillFacts skill={shown} compact /></div>
    </div>
  {/if}
  {#if game.me && (game.me.character.level ?? 1) < 4}<p class="small muted">From level 4 you can lay a card face down and say what the foe will do.</p>{/if}
</div>

<style>
  .deckbook { display: grid; gap: 0.6rem; }
  h3 { margin: 0; }
  .fan { display: grid; grid-template-columns: repeat(auto-fill, minmax(6.2rem, 1fr)); gap: 0.45rem; }
  .mini { --s: #b9a0ff; position: relative; display: grid; justify-items: center; align-content: start; gap: 0.3rem; min-width: 0; min-height: 6.6rem; padding: 0.6rem 0.35rem 0.4rem; border-radius: 9px; border: 1.5px solid color-mix(in srgb, var(--s) 50%, var(--line)); background: linear-gradient(180deg, color-mix(in srgb, var(--s) 16%, #1b1a20), #17161a 60%); line-height: 1.2; }
  .mini[data-suit='c'] { --s: #7cc7ea; } .mini[data-suit='b'] { --s: #d9d4c7; } .mini[data-suit='s'] { --s: #f2a34c; }
  .mini.sel { border-color: var(--accent); }
  .mini.plain { border-style: dashed; }
  .cr { position: absolute; left: 0.35rem; top: 0.3rem; line-height: 1; }
  .nm { font-size: max(0.8rem, var(--fs-min)); font-weight: 600; text-align: center; overflow-wrap: anywhere; min-width: 0; }
  .suits { display: flex; flex-wrap: wrap; gap: 0.25rem 1rem; }
  .extra { display: flex; flex-wrap: wrap; align-items: center; gap: 0.35rem; }
  .what { display: flex; gap: 0.6rem; align-items: flex-start; padding-top: 0.5rem; border-top: 1px solid var(--line); }
  .what > div { min-width: 0; }
</style>
