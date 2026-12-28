<script lang="ts">
  /**
   * v0.35.9: the desk of an Unwritten on the Skills page. Twelve pages, and on each a skill made of two pages of the hero's own Combo book: the first says what it
   * reads on the foe and how it strikes, the second with which element and what it leaves behind. An ink changes it, and it needs a title.
   */
  import { STATES, TYPES, stateLook, type ComboState } from '../lib/combos';
  import { STATE_TEXT } from '../lib/combotext';
  import { crossOut, deskFill, deskPreview, effSkill, equipSkill, game, skillOpen, writeSkill } from '../lib/game.svelte';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import { DMG_INFO, type DmgType, type Skill, type Written } from '../lib/types';
  import { isBlank, isGreat, isInk } from '../lib/verses';
  import ComboTag from './ComboTag.svelte';
  import Info from './Info.svelte';
  import SkillFacts from './SkillFacts.svelte';
  import SkillIcon from './SkillIcon.svelte';

  let { sockets }: { /** the Sigil row of a skill (Skills.svelte) */ sockets: import('svelte').Snippet<[Skill]> } = $props();

  const DRAFTS = ['First Draft', 'Second Draft', 'Third Draft', 'Fourth Draft', 'Fifth Draft', 'Sixth Draft', 'Seventh Draft', 'Eighth Draft', 'Ninth Draft', 'Tenth Draft', 'Eleventh Draft', 'Twelfth Draft'];
  const TITLES = () => [
    __t('Nobody Asked, But'), __t('Regards, Fire'), __t('Part Two of a Slap'), __t('A Cold Reply'), __t('Ow, by Popular Demand'), __t('It Was Already Broken'), __t('To Whom It May Concern'), __t('Please Hold This Comet'),
    __t('The Moon Owes Me Money'), __t('Kindly Fall Over'), __t('A Duck, Probably'), __t('Rent Is Due'), __t('Grandmother Knew'), __t('The Soup Fights Back'), __t('Chapter One, Ouch'), __t('Unsolicited Advice'),
    __t('Sorry in Advance'), __t('A Very Rude Haiku'), __t('Nine Angry Commas'), __t('Somebody Else Did It'), __t('Lunch, Interrupted'), __t('Thunder, Slightly Used'), __t('Your Name in Lowercase'), __t('A Goose Did This'),
  ];
  const me = $derived(game.me!), c = $derived(me.character), book = $derived(me.written ?? { pages: {} as Record<string, Written>, rows: [] as Skill[], known: {} as Record<string, string>, great: 0 });
  const slots = $derived(game.skills.filter((s) => s.scope === 'page' && s.class === 'unwritten').sort((a, b) => a.sort - b.sort));
  const open = $derived(slots.filter((s) => s.min_level <= c.level));
  const filled = $derived(open.filter((s) => book.pages[s.id]).length);
  const inks = $derived(game.skills.filter((s) => isInk(s) && me.my_skills?.[s.id] !== undefined && skillOpen(s)).sort((a, b) => a.min_level - b.min_level || a.sort - b.sort));
  const grands = $derived(Object.keys(book.known).filter((k) => !STATES.some((s) => k.startsWith(`${s.id}_`))));
  const greats = $derived(slots.filter((s) => isGreat(s)).length);
  const fighting = $derived(c.action === 'fight');

  let slot = $state<string | null>(null), step = $state<1 | 2>(1), a = $state<string | null>(null), b = $state<string | null>(null), ink = $state<string | null>(null), name = $state(''), sure = $state(false);
  let seen = $state.raw<{ no?: string; row?: Skill } | null>(null);
  const cur = $derived(slots.find((s) => s.id === slot) ?? null);
  const no = $derived(slots.findIndex((s) => s.id === slot));
  const was = $derived(slot ? book.pages[slot] : undefined);
  const inkIn = (id: string) => Object.entries(book.pages).find(([k, p]) => p.ink === id && k !== slot)?.[1].name;
  const parts = (id: string): [ComboState, DmgType] => { const i = id.lastIndexOf('_'); return [id.slice(0, i) as ComboState, id.slice(i + 1) as DmgType]; };
  const isGrand = (id: string | null) => !!id && grands.includes(id);
  const changed = $derived(!was || was.a !== a || was.b !== b || was.ink !== ink || (name.trim() !== '' && name.trim() !== was.name));

  function pick(s: Skill) {
    if (slot === s.id) { slot = null; return; }
    const p = book.pages[s.id];
    slot = s.id; step = 1; a = p?.a ?? null; b = p?.b ?? null; ink = p?.ink ?? null; name = p && !DRAFTS.some((d) => p.name === d || p.name === __t(d)) ? p.name : ''; sure = false; seen = null;
  }
  function choose(id: string) {
    if (step === 1) { a = id; if (!b) step = 2; } else b = id;
    sure = false;
  }
  const suggest = () => { const used = Object.values(book.pages).map((p) => p.name), list = TITLES().filter((t) => !used.includes(t) && t !== name); name = list[Math.floor(Math.random() * list.length)] ?? name; };
  let asked = 0;
  $effect(() => {
    const s = slot, x = a, y = b, i = ink; void JSON.stringify(me.written);   // what is in it: the object itself stays the same (lib/share.ts)
    const at = ++asked;
    if (!s || !x || !y) { seen = null; return; }
    void deskPreview(s, x, y, i).then((r) => { if (at === asked) seen = r; });
  });
  const WHY: Record<string, () => string> = {
    same: () => __t('A page cannot be joined to itself.'), great_first: () => __t('A grand combo can only be the second page.'), great_level: () => __t('You can write a Great Work from level 25.'),
    great_full: () => __t('You have no room for one more Great Work. The second one comes at level 45.'), twice: () => __t('You have written this one already, on another page.'), ink: () => __t('You do not have this ink.'), unknown: () => __t('This page is not in your Combo book yet.'),
  };
  async function save() { if (slot && a && b) { await writeSkill(slot, { a, b, ink, name: name.trim() }); sure = false; } }
  async function drop() { if (!slot) return; if (!sure) { sure = true; return; } const s = slot; slot = null; await crossOut(s); }
  const labelOf = (id: string | null) => (id ? trData(book.known[id] ?? '') : '');
</script>

<div class="panel desk">
  <div class="spread">
    <h3>Your desk<Info label="Your desk"><p>You have no skills of your own until you write them. Join two pages of your Combo book: the first page says what the skill reads on the foe and how it strikes, the second with which element it strikes and what it leaves on the foe. If one skill leaves what the next one reads, your sentence goes on.</p><p>Four pages are there from the beginning. Every combo you land adds another one to choose from. A grand combo can be the second page: that is a Great Work, one from level 25 and two from level 45.</p><p>Skill points buy inks. An ink goes into one skill at a time, and it costs nothing to rewrite a page as often as you like.</p></Info></h3>
    <span class="small muted">{__t('Written: {0} of {1}', [filled, open.length])}{#if book.great > 0}{' · '}{__t('Great Works: {0} of {1}', [greats, book.great])}{/if}</span>
  </div>
  <div class="pages">
    {#each slots as s, i (s.id)}
      {@const locked = s.min_level > c.level}
      {@const blank = isBlank(s)}
      {#if locked}<div class="pg off"><span class="n">{i + 1}</span><span class="small">🔒 {__t('level {0}', [s.min_level])}</span></div>
      {:else}
        <button class="pg" class:sel={slot === s.id} class:blank class:great={isGreat(s)} style="--c:{blank ? 'transparent' : DMG_INFO[s.dmg_type ?? 'physical'].color}" aria-expanded={slot === s.id} onclick={() => pick(s)} title={blank ? __t('An empty page. Write something.') : __t(s.description)}>
          <span class="n">{i + 1}</span>
          {#if blank}<span class="plus" aria-hidden="true">+</span><span class="t">{__t('Empty page')}</span>
          {:else}<SkillIcon skill={s} size={32} /><span class="t">{__t(s.name)}</span><span class="f"><ComboTag skill={s} short />{#if me.my_skills?.[s.id]}<span class="eq" title={__t('In one of your skill slots')}>●</span>{/if}</span>{/if}
        </button>
      {/if}
    {/each}
  </div>
  {#if filled < open.length}<div><button class="small" disabled={game.busy || fighting} onclick={() => deskFill()} title={__t('Fills every empty page, so that each skill reads what the one before it leaves. You can change them afterwards.')}>{__t('Write the rest for me')}</button></div>{/if}

  {#if cur}
    <div class="edit">
      <div class="steps">
        <button class="step" class:on={step === 1} aria-pressed={step === 1} onclick={() => (step = 1)}>
          <span class="small muted">{__t('First page: what it reads, and how it strikes')}</span>
          {#if a}{@const [st, el] = parts(a)}<strong>{labelOf(a)}</strong><span class="small"><span style="color:{stateLook(st).color}">{stateLook(st).icon} {STATE_TEXT[st].name}</span> + <span style="color:{DMG_INFO[el].color}">{DMG_INFO[el].icon} {DMG_INFO[el].name}</span></span>{:else}<strong class="muted">{__t('Pick a page')}</strong>{/if}
        </button>
        <span class="join" aria-hidden="true">+</span>
        <button class="step" class:on={step === 2} aria-pressed={step === 2} onclick={() => (step = 2)}>
          <span class="small muted">{__t('Second page: its element, and what it leaves')}</span>
          {#if b && isGrand(b)}<strong class="gold">{labelOf(b)}</strong><span class="small gold">★ {__t('Great Work')}</span>
          {:else if b}{@const [st, el] = parts(b)}<strong>{labelOf(b)}</strong><span class="small"><span style="color:{DMG_INFO[el].color}">{DMG_INFO[el].icon} {DMG_INFO[el].name}</span> + <span style="color:{stateLook(st).color}">{stateLook(st).icon} {STATE_TEXT[st].name}</span></span>{:else}<strong class="muted">{__t('Pick a page')}</strong>{/if}
        </button>
      </div>
      <div class="book">
        <div class="mx" role="group" aria-label={__t('Pages of your Combo book')}>
          <span></span>{#each TYPES as t (t)}<span class="h" title={DMG_INFO[t].name} style="color:{DMG_INFO[t].color}">{DMG_INFO[t].icon}</span>{/each}
          {#each STATES as s (s.id)}
            <span class="h" title={STATE_TEXT[s.id].name}>{s.icon}</span>
            {#each TYPES as t (t)}
              {@const id = `${s.id}_${t}`}
              {#if book.known[id]}<button class="cell" class:on={(step === 1 ? a : b) === id} class:other={(step === 1 ? b : a) === id} disabled={(step === 1 ? b : a) === id} style="--c:{step === 1 ? s.color : DMG_INFO[t].color}" title={`${labelOf(id)}: ${STATE_TEXT[s.id].name} + ${DMG_INFO[t].name}`} aria-label={labelOf(id)} aria-pressed={(step === 1 ? a : b) === id} onclick={() => choose(id)}>{(step === 1 ? a : b) === id ? '✓' : ''}</button>
              {:else}<span class="cell no" title={__t('Not in your Combo book yet. Land this combo in a fight.')}></span>{/if}
            {/each}
          {/each}
        </div>
        <div class="hint small">
          {#if step === 1}<p><b>{__t('Row')}</b>: {__t('the state it reads.')} <b>{__t('Column')}</b>: {__t('how it strikes.')}</p>
            <p class="muted">⚔ {__t('one plain blow')} · {DMG_INFO.fire.icon} {__t('burns on')} · {DMG_INFO.frost.icon} {__t('weakens the foe')} · {DMG_INFO.lightning.icon} {__t('three hits')} · {DMG_INFO.poison.icon} {__t('a lot of poison')} · {DMG_INFO.shadow.icon} {__t('drains health')} · {DMG_INFO.arcane.icon} {__t('raises a shield')}</p>
          {:else}<p><b>{__t('Row')}</b>: {__t('the state it leaves on the foe.')} <b>{__t('Column')}</b>: {__t('the element it strikes with.')}</p>
            <div class="grand"><span class="muted">{__t('Great Works:')}</span>
              {#each grands as g (g)}<button class="chip small" class:on={b === g} disabled={book.great < 1} onclick={() => choose(g)}>★ {labelOf(g)}</button>{:else}<span class="muted">{__t('land a grand combo, and it becomes a page')}</span>{/each}
              {#if book.great < 1 && grands.length}<span class="muted">{__t('from level 25')}</span>{/if}</div>
          {/if}
          <p class="muted">{__t('Pages known: {0} of 49. Every combo you land for the first time adds one.', [Object.keys(book.known).length - grands.length])}</p>
        </div>
      </div>
      <div class="inks">
        <span class="small muted">{__t('Ink')}</span>
        <button class="chip small" class:on={!ink} aria-pressed={!ink} onclick={() => (ink = null)}>{__t('plain')}</button>
        {#each inks as k (k.id)}{@const at = inkIn(k.id)}<button class="chip small" class:on={ink === k.id} class:used={!!at} aria-pressed={ink === k.id} title={__t(k.description) + (at ? ' ' + __t('It is in “{0}” now and would move here.', [at]) : '')} onclick={() => (ink = ink === k.id ? null : k.id)}>{__t(k.name)}{#if at}{' '}↷{/if}</button>{/each}
        {#if !inks.length}<span class="small muted">{__t('You have no inks yet. Learn one below.')}</span>{/if}
        {#if ink}{@const k = inks.find((x) => x.id === ink)}{#if k}<p class="small whatink">{__t(k.description)}{#if inkIn(ink)}{' '}<span class="muted">{__t('It is in “{0}” now and would move here.', [inkIn(ink)!])}</span>{/if}</p>{/if}{/if}
      </div>
      <div class="title"><label class="small muted" for="desk-title">{__t('Title')}</label><input id="desk-title" maxlength="24" bind:value={name} placeholder={__t(DRAFTS[no] ?? '')} autocomplete="off" /><button class="small" onclick={suggest} title={__t('Another title')}>🎲</button></div>
      {#if seen?.row}
        {@const r = { ...seen.row, name: name.trim() || __t(DRAFTS[no] ?? '') }}
        <div class="look"><SkillIcon skill={r} size={42} /><div>
          <strong>{r.name}</strong> <span class="small muted">{__t('{0} mana · cd {1}', [r.mana, r.cooldown - 1])}</span> <ComboTag skill={r} />
          <div class="small said">{__t(r.description)}</div><SkillFacts skill={r} compact />
          {#if was && !changed}{@render sockets(effSkill(cur))}{/if}
        </div></div>
      {/if}
      {#if seen?.no}<p class="small bad">{WHY[seen.no]?.() ?? ''}</p>{/if}
      <div class="row">
        <button class="primary" disabled={game.busy || fighting || !a || !b || !!seen?.no || !changed} onclick={save}>{was ? __t('Write it anew') : __t('Write it')}</button>
        {#if was && me.my_skills?.[cur.id] !== undefined}<button disabled={game.busy || fighting} onclick={() => equipSkill(cur.id, !me.my_skills?.[cur.id])}>{me.my_skills?.[cur.id] ? 'Unequip' : 'Equip'}</button>{/if}
        {#if was}<button class:danger={sure} disabled={game.busy || fighting} onclick={drop}>{sure ? __t('Really cross it out?') : __t('Cross it out')}</button>{/if}
        {#if fighting}<span class="small muted">{__t('Finish your fight first')}</span>{/if}
      </div>
    </div>
  {/if}
</div>

<style>
  .desk { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.65rem; }
  h3, .hint p, .whatink { margin: 0; }
  .pages { display: grid; grid-template-columns: repeat(auto-fill, minmax(7.2rem, 1fr)); gap: 0.45rem; }
  .pg { position: relative; min-width: 0; min-height: 6.4rem; display: grid; justify-items: center; align-content: center; gap: 0.25rem; padding: 0.7rem 0.4rem 0.35rem; border-radius: 3px 9px 4px 8px; color: #2c2a33; border: 1px solid #b7a884; border-bottom: 3px solid var(--c);
    background: repeating-linear-gradient(transparent 0 1.1rem, rgb(70 90 140 / 0.15) 1.1rem calc(1.1rem + 1px)), linear-gradient(165deg, #f1e8d1, #d9cbaa); }
  .pg:hover:not(:disabled) { background: linear-gradient(165deg, #fbf4e2, #e4d8ba); }
  .pg.sel { outline: 2px solid var(--accent); outline-offset: 1px; }
  .pg.blank { background: linear-gradient(165deg, rgb(241 232 209 / 0.2), rgb(217 203 170 / 0.12)); border-style: dashed; color: var(--muted); border-bottom-width: 1px; }
  .pg.off { background: transparent; border: 1px dashed var(--line); color: var(--muted); min-height: 3rem; align-content: center; }
  .pg.great { box-shadow: 0 0 0 2px #e2b84a inset; }
  .n { position: absolute; left: 0.4rem; top: 0.2rem; font-size: 0.72rem; opacity: 0.6; font-family: Georgia, serif; }
  .t { font-family: Georgia, 'Times New Roman', serif; font-style: italic; font-weight: 700; font-size: max(0.86rem, var(--fs-min)); line-height: 1.15; text-align: center; min-width: 0; max-width: 100%; overflow-wrap: anywhere; }
  .blank .t { font-weight: 400; }
  .plus { font-size: 1.4rem; line-height: 1; }
  .f { display: inline-flex; gap: 0.4rem; align-items: center; background: rgb(28 26 34 / 0.82); color: #fff; border-radius: 9px; padding: 0 0.45rem; }
  .eq { color: #8fe0a0; font-size: 0.6rem; }
  .edit { display: grid; grid-template-columns: minmax(0, 1fr); gap: 0.7rem; padding-top: 0.7rem; border-top: 1px solid var(--line); min-width: 0; }
  .steps { display: grid; grid-template-columns: minmax(0, 1fr) auto minmax(0, 1fr); gap: 0.4rem; align-items: stretch; }
  .step { display: grid; gap: 0.1rem; justify-items: start; align-content: start; text-align: left; min-width: 0; overflow-wrap: anywhere; line-height: 1.25; padding: 0.45rem 0.6rem; }
  .step.on { border-color: var(--accent); background: var(--chosen); }
  .join { align-self: center; font-size: 1.3rem; color: var(--muted); }
  .gold { color: #f0c860; }
  .book { display: grid; grid-template-columns: auto minmax(0, 1fr); gap: 0.5rem 1rem; align-items: start; }
  .mx { display: grid; grid-template-columns: 1.6rem repeat(7, 2.1rem); gap: 3px; }
  .h { display: grid; place-items: center; min-height: 1.5rem; font-size: 0.95rem; }
  .cell { width: 2.1rem; height: 2.1rem; min-height: 0; padding: 0; display: grid; place-items: center; border-radius: 4px; font-weight: 700; color: #1c1a22; border: 1px solid color-mix(in srgb, var(--c) 70%, #000); background: color-mix(in srgb, var(--c) 72%, #d9cbaa); }
  .cell:hover:not(:disabled) { background: color-mix(in srgb, var(--c) 50%, #fff); }
  .cell.on { outline: 2px solid #fff; background: color-mix(in srgb, var(--c) 45%, #fff); }
  .cell.other { opacity: 0.35; }
  .cell.no { border: 1px dashed var(--line); background: transparent; }
  .hint { display: grid; gap: 0.4rem; min-width: 0; }
  .grand, .inks { display: flex; flex-wrap: wrap; gap: 0.35rem; align-items: center; min-width: 0; }
  .chip.used { opacity: 0.75; border-style: dashed; }
  .whatink { flex-basis: 100%; }
  .title { display: flex; gap: 0.5rem; align-items: center; }
  .title input { flex: 1 1 10rem; min-width: 0; max-width: 20rem; font-family: Georgia, 'Times New Roman', serif; font-style: italic; }
  .look { display: flex; gap: 0.7rem; align-items: flex-start; padding: 0.6rem 0.7rem; border-radius: 8px; border: 1px solid color-mix(in srgb, #e9dfc6 35%, var(--line)); background: color-mix(in srgb, #e9dfc6 7%, var(--panel-2)); }
  .look > div { min-width: 0; }
  .said { font-family: Georgia, 'Times New Roman', serif; font-style: italic; }
  .danger { border-color: var(--bad); color: var(--bad-text); }
  @media (max-width: 760px) {
    .pages { grid-template-columns: repeat(3, minmax(0, 1fr)); }
    .book { grid-template-columns: minmax(0, 1fr); }
    .mx { grid-template-columns: 1.5rem repeat(7, minmax(0, 1fr)); }
    .cell { width: 100%; height: 2.2rem; }
  }
</style>
