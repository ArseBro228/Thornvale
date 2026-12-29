<script lang="ts">
  // v0.34.2: the classes side by side, with your own hero in each one's gear, before you walk to a trainer.
  // Until then a new hero had to walk from trainer to trainer to compare them. Choosing here only leads to the
  // trainer; the class itself still comes with the initiation.
  // v0.43.9: also opened from the guide's comparison, by any hero: it marks the class they have, says what changing
  // costs, and off the isle it leads to the nearest trainer (no ship goes back to Hearthmoor).
  import { act, game } from '../lib/game.svelte';
  import { TRAINERS, city, questGoal, story, trialLevel } from '../lib/city.svelte';
  import { CLASSES, type ClassId } from '../lib/types';
  import { ATTR, CLASS_INFO, CLASS_ORDER, CLASS_START, FIRST_CLASSES, FIRST_WAY } from '../lib/classinfo';
  import { giverTarget, goTo, placeName, secondsTo } from '../lib/nextstep.svelte';
  import { heroArt } from '../lib/art';
  import { screen } from '../lib/screen.svelte';
  import { __t, fmtDur, plural, trData } from '../lib/i18n/index.svelte';
  import type { Choice } from '../lib/choice';
  import Chooser from './Chooser.svelte';
  import ClassDamage from './ClassDamage.svelte';

  let { onclose }: { onclose: () => void } = $props();

  const c = $derived(game.me!.character);
  const order = [...FIRST_CLASSES, ...CLASS_ORDER.filter((x) => !FIRST_CLASSES.includes(x))];
  // The class that was tapped in the guide, if one was. Else on a PC one is open from the start: the hero's own, the
  // trainer's before whom they stand, or the first; on a phone the names come first.
  // svelte-ignore state_referenced_locally
  let pick = $state<string | null>(typeof story.classes === 'string' ? story.classes : screen.phone ? null
    : order.find((x) => x === c.class) ?? CLASS_ORDER.find((x) => c.city_spot === `hm_${x}`) ?? FIRST_CLASSES[0]);
  const cls = $derived(pick as ClassId | null);
  // svelte-ignore state_referenced_locally
  let look = $state<'m' | 'f'>((game.me?.character.portrait as 'm' | 'f' | null) ?? 'm');
  const own = $derived(!!cls && cls === c.class);
  // On the isle the trainer in Hearthmoor, later the one who is nearest by road.
  const target = $derived(cls && !own ? giverTarget({ id: '', npc: cls }) ?? null : null);
  const secs = $derived(target ? secondsTo(target) : null);
  const noRoad = $derived(!!target && secs === null);
  const blocked = $derived(game.busy || !!c.action || !!c.auto_monster || !!game.me?.battle);
  const firstSkill = $derived(game.skills.filter((s) => s.class === cls && s.scope === 'class').sort((a, b) => a.min_level - b.min_level || a.sort - b.sort)[0]);
  const paths = $derived(game.roles.filter((r) => r.class === cls).sort((a, b) => a.sort - b.sort).map((r) => trData(r.name)).join(', '));
  const trial = $derived(cls ? city.town?.initiations.find((i) => i.npc === cls) : undefined);
  /** "Raiser of the dead.": the first sentence of its text. */
  const short = (text: string) => /^.+?[.!?](?=\s|$)/.exec(text)?.[0] ?? text;

  const rows = $derived<Choice[]>(order.map((id) => ({ id, name: CLASSES[id].name, line: FIRST_WAY[id] ?? short(CLASSES[id].blurb), art: heroArt(c.race, id, look), sign: CLASS_INFO[id].icon, tag: id === c.class ? __t('Your class') : undefined })));
  const price = $derived(city.town?.class_switch_cost);
  const note = $derived(noRoad && target ? __t('{0}: no road leads there from here.', [placeName(target)])
    : blocked && cls && !own ? __t('First finish what you are doing.')
    : !c.class ? __t('You can change your class later, but that costs a lot of gold.')
    : price ? __t('Changing your class costs {0} gold, paid when you hand in the trial.', [price.toLocaleString()])
    : __t('Changing your class costs a lot of gold.'));

  async function go() {
    if (!target) return;
    if (look !== c.portrait) await act('set_portrait', { p_look: look });
    onclose();
    // Opened from the guide: put it away and show the walk.
    game.guideOpen = false;
    game.wantTab = 'adventure';
    goTo(target);
  }
</script>

<Chooser kind="cls" title={c.class ? __t('Compare the classes') : __t('Choose your class')}
  sub={c.class ? __t('Look at them side by side. A class trainer can take you into another one.') : __t('How do you want to fight? Compare them here; the trainer in the town takes you in.')}
  {rows} bind:pick busy={blocked || own || noRoad} z="var(--z-over)" {onclose} onyes={go}
  yes={!cls ? __t('Choose a class') : own ? __t('This is your class') : __t('Go to {0}', [TRAINERS[cls].name]) + (secs ? ` · ${fmtDur(secs)}` : '')}
  {note}>
  {#snippet heading(r: Choice)}
    {#if r.id === FIRST_CLASSES[0]}<h3 class="part">Good for a first hero <span>One for each way to fight, and none has a rule of its own to learn first.</span></h3>
    {:else if r.id === order[FIRST_CLASSES.length]}<h3 class="part">More unusual <span>Most fight by a rule of their own. You can take any of them right now too.</span></h3>{/if}
  {/snippet}
  {#snippet detail()}
    {#if cls}
      {@const k = CLASSES[cls]}
      {@const url = heroArt(c.race, cls, look)}
      <div class="top" class:bare={!url}>
        {#if url}<img src={url} alt="" width="256" height="256" decoding="async" />{/if}
        <div class="say">
          <h3>{k.name}</h3>
          {#if FIRST_WAY[cls]}<p class="way">{FIRST_WAY[cls]}</p>{/if}
          <p>{k.blurb}</p>
        </div>
        {#if url}<div class="pm"><button class="small" onclick={() => (look = look === 'm' ? 'f' : 'm')}>The other portrait</button></div>{/if}
      </div>
      <dl class="facts">
        <dt>Strikes with</dt><dd>{ATTR[k.primary]}</dd>
        <dt>Damage</dt><dd><ClassDamage {cls} note /></dd>
        <dt>Gear</dt><dd>{CLASS_INFO[cls].gear}</dd>
        {#if game.itemBrief[CLASS_START[cls]]}<dt>Starts with</dt><dd>{game.itemBrief[CLASS_START[cls]].name}</dd>{/if}
        <dt>Extra HP</dt><dd>{CLASS_INFO[cls].hp}</dd>
        <dt>Extra mana</dt><dd>{CLASS_INFO[cls].mana ? `+${CLASS_INFO[cls].mana}` : '-'}</dd>
        {#if firstSkill}<dt>First skill</dt><dd>{__t(firstSkill.name)}: {__t(firstSkill.description)}</dd>{/if}
        {#if paths}<dt>At level 10</dt><dd>You choose a path: {paths}.</dd>{/if}
        {#if trial}<dt>To join</dt>{#if trialLevel(trial)}<dd>{trial.title}: {questGoal(trial)}.</dd>{:else}<dd>{trial.title}: {plural(trial.need, 'easy fight', 'easy fights')} in Mossy Hollow.</dd>{/if}{/if}
      </dl>
    {/if}
  {/snippet}
</Chooser>

<style>
  .part { margin: 0.5rem 0 0.1rem; font-size: var(--fs-4); }
  .part:first-child { margin-top: 0; }
  .part span { display: block; margin-top: 0.1rem; font: normal var(--fs-2)/1.35 var(--font-body); text-transform: none; letter-spacing: 0; }
  .way { color: var(--good); }
</style>
