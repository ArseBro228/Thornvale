<script lang="ts">
  import { holdFocus } from '../lib/modal';
  // v0.22.15: the conversation window. One person at a time: their portrait, what has been said, and what you can
  // say back: their quests (new ones, ones to hand in, ones in progress) and the things you can ask them about.
  import { artUrl } from '../lib/art';
  import { game, serverNow } from '../lib/game.svelte';
  import { supabase } from '../lib/supabase';
  import {
    acceptQuest, askAbandon, city, claimQuest, dialogue, loadCity, questGoal, questPlace, questRewards, refreshQuests, standsAt,
    type Quest,
  } from '../lib/city.svelte';
  import { TOWNSFOLK, greetingFor, heard, loadHeard, markHeard, openTopics, type Topic } from '../lib/townsfolk.svelte';
  import { STORY } from '../lib/storyline';
  import { atTarget, giverTarget, goTo, nextStep, noteMet, placeName, secondsTo, trail } from '../lib/nextstep.svelte';
  import StoryTag from './StoryTag.svelte';
  import { fmtDur, trData } from '../lib/i18n/index.svelte';

  type Line = { who: 'you' | 'them' | 'note' | 'narr'; text: string };

  const me = $derived(game.me);
  const c = $derived(me?.character);
  const p = $derived(dialogue.with ? (TOWNSFOLK.find((x) => x.id === dialogue.with) ?? null) : null);
  const spot = $derived(p?.spot ? city.spots.find((s) => s.id === p.spot) : undefined);
  const zone = $derived(p?.zone ? game.zones.find((z) => z.id === p.zone) : undefined);
  const where = $derived(spot ? trData(spot.name) : zone ? trData(zone.name) : '');
  const mySpot = $derived(standsAt());
  const walking = $derived(c?.action === 'walk');
  // v0.34.2: "Walk there" leads from anywhere: over the road, into town and to the right door.
  const heading = $derived(!!trail.to && (spot ? trail.to.spot === spot.id : trail.to.zone === p?.zone));
  const walkingThere = $derived(heading || (walking && !!spot && (city.town?.walk_to ?? c?.walk_to) === spot.id));
  /** Standing where this person stands: quests can be taken and handed in. */
  const there = $derived(
    !!c && (spot ? c.location === spot.city && mySpot === spot.id && !walking : !!zone && c.location === zone.id && c.action !== 'travel'),
  );

  const quests = $derived(p && city.state ? city.state.quests.filter((q) => (p.gives ?? []).includes(q.npc)) : []);
  const ready = $derived(quests.filter((q) => q.status === 'ready'));
  const active = $derived(quests.filter((q) => q.status === 'active'));
  const offered = $derived(quests.filter((q) => !q.status || (q.repeatable && q.status === 'claimed' && (!q.available_at || new Date(q.available_at).getTime() <= serverNow()))));
  const open = $derived(offered.filter((q) => q.min_level <= (c?.level ?? 1)));
  const soon = $derived(offered.filter((q) => q.min_level > (c?.level ?? 1)));
  const topics = $derived(p && c ? openTopics(p, c.level) : []);
  const fresh = $derived(p ? topics.filter((t) => !heard(p, t)) : []);
  const old = $derived(p ? topics.filter((t) => heard(p, t)) : []);
  const full = $derived((city.state?.quests ?? []).filter((q) => q.status === 'active' || q.status === 'ready').length >= (city.state?.quest_max_active ?? 6));

  let lines = $state<Line[]>([]);
  /** The quest being talked about: its card shows under the conversation. */
  let focus = $state<string | null>(null);
  const fq = $derived(focus ? (quests.find((q) => q.id === focus) ?? null) : null);
  /** A quest was handed in during this talk: the way to the next step is offered. */
  let handed = $state(false);
  /** v0.43.1: phones: the words about the person are folded to one line, to leave the room to the talk. */
  let told = $state(false);
  const onward = $derived.by(() => { const t = handed ? nextStep()?.target : undefined; return t && !atTarget(t) ? t : null; });
  let box = $state<HTMLDivElement | null>(null);
  let shownFor = '';

  $effect.pre(() => {
    void c?.id;
    loadHeard();
  });
  /** Counts for "talk to the townsfolk": each person once. */
  function hearOut(id: string) {
    noteMet(id);
    void supabase.rpc('story_talk', { p_npc: id }).then(({ error }) => { if (!error) refreshQuests(); });
  }
  // A new conversation: greet, and let the story know you talked.
  $effect(() => {
    const id = dialogue.with;
    if (!id || !p || !c || shownFor === id) return;
    shownFor = id;
    focus = null;
    handed = false;
    told = false;
    lines = [{ who: 'them', text: greetingFor(p, c.class) }];
    if (!city.state) void loadCity();
    // v0.34.2: opened from the next-step card: straight to that quest.
    const q = dialogue.quest ? quests.find((x) => x.id === dialogue.quest) : undefined;
    dialogue.quest = null;
    if (q) talkQuest(q);
    hearOut(p.id);
  });
  $effect(() => {
    if (!dialogue.with) shownFor = '';
  });

  function scroll() {
    queueMicrotask(() => box?.scrollTo({ top: box.scrollHeight, behavior: 'smooth' }));
  }
  function say(...l: Line[]) {
    lines = [...lines, ...l];
    scroll();
  }
  function ask(t: Topic) {
    if (!p) return;
    focus = null;
    say({ who: 'you', text: t.ask }, ...t.say.map((x) => ({ who: 'them' as const, text: x })));
    markHeard(p, t);
  }
  /** Splits a quest's story into what is told (narration, in italics) and what is said (in quotes, as speech). */
  function speeches(text: string): Line[] {
    const out: Line[] = [];
    const parts = text.split(/("[^"]*")/g);
    for (const part of parts) {
      const t = part.trim();
      if (!t) continue;
      if (t.startsWith('"') && t.endsWith('"')) out.push({ who: 'them', text: t.slice(1, -1) });
      else out.push({ who: 'narr', text: t });
    }
    return out;
  }
  function talkQuest(q: Quest) {
    focus = q.id;
    if (q.status === 'ready') say({ who: 'you', text: `It is done: ${q.title}.` }, { who: 'them', text: 'Is it now? Let me see.' });
    else if (q.status === 'active') say({ who: 'you', text: `About ${q.title}…` }, { who: 'them', text: `${questGoal(q)}. You are at ${q.progress} of ${q.need}. Come back when it is done.` });
    else say({ who: 'you', text: `Is there work for me? (${q.title})` }, ...speeches(q.intro));
  }
  async function accept(q: Quest) {
    const r = await acceptQuest(q.id, true);
    if (r === null) return;
    say({ who: 'note', text: `Quest taken: ${q.title}` }, { who: 'them', text: 'Good. Come back to me when it is done.' });
    if (p && q.kind === 'do' && q.target === 'talk') hearOut(p.id); // whoever sends you round is the first of them
  }
  async function handIn(q: Quest) {
    const r = await claimQuest(q.id, true);
    if (r !== null) {
      focus = null;
      say({ who: 'note', text: `Quest done: ${q.title}. ${questRewards(q)}` }, { who: 'them', text: 'Well done. That is worth more than the coin, though the coin is yours.' });
      // v0.34.2: the same person has the next part of the story: they go straight on.
      const next = STORY[q.id]?.main ? open.find((x) => STORY[x.id]?.main) : undefined;
      if (next) talkQuest(next);
      else handed = !!STORY[q.id]?.main || q.id.startsWith('first_');
    }
  }
  async function drop(q: Quest) {
    const r = await askAbandon(q);
    if (r !== null) { focus = null; say({ who: 'them', text: 'Another time, then.' }); }
  }
  function close() {
    dialogue.with = null;
  }
  const hue = (id: string) => [...id].reduce((a, ch) => (a * 31 + ch.charCodeAt(0)) % 360, 7);
</script>


{#if p && c}
  <div class="backdrop" role="presentation" onclick={close}>
    <div class="dlg" role="dialog" aria-modal="true" aria-label={p.name} tabindex="-1" {@attach holdFocus} onclick={(e) => e.stopPropagation()} onkeydown={(e) => e.key === 'Escape' && close()}>
      <header class="head">
        <div class="portrait" style="--h:{hue(p.id)}" aria-hidden="true">{#if artUrl(`npc-${p.id}`)}<img src={artUrl(`npc-${p.id}`)} alt="" decoding="async" />{:else}<span>{p.icon}</span>{/if}</div>
        <div class="who">
          <div class="name">{p.name}</div>
          <div class="role small">{p.role}{where ? ` · ${where}` : ''}</div>
        </div>
        <button class="x" onclick={close} aria-label="Close" title="Goodbye">✕</button>
      </header>
      <button type="button" class="look small" class:told aria-expanded={told} onclick={() => (told = !told)}><em>{p.look}</em><span class="turn" aria-hidden="true">{told ? '▴' : '▾'}</span></button>

      <div class="lines" bind:this={box}>
        {#each lines as l, i (i)}
          {#if l.who === 'you'}
            <p class="you">{l.text}</p>
          {:else if l.who === 'narr'}
            <p class="narr">{l.text}</p>
          {:else if l.who === 'note'}
            <p class="note small">✦ {l.text}</p>
          {:else}
            <p class="them" class:fresh={i === lines.length - 1}>{l.text}</p>
          {/if}
        {/each}
        {#if fq}
          <div class="card" class:story={fq.id in STORY} class:ready={fq.status === 'ready'}>
            <StoryTag id={fq.id} />
            <strong class="qt">{fq.title}</strong>
            <div class="small goal">🎯 {questGoal(fq)}{#if questPlace(fq) && fq.kind !== 'land'}<span class="muted">{` · ${questPlace(fq)}`}</span>{/if}</div>
            {#if fq.status === 'active' || fq.status === 'ready'}
              <div class="track"><div style="width:{(fq.progress / fq.need) * 100}%"></div></div>
            {/if}
            <div class="small muted">🎁 {questRewards(fq)}</div>
            {#if !there}
              <p class="small away">{walkingThere ? 'Walking over…' : `Go to ${where} to ${fq.status === 'ready' ? 'hand it in' : 'take it'}.`}</p>
            {/if}
          </div>
        {/if}
      </div>

      {#if fq}
        <!-- v0.34.2: pinned under the talk, so the answer to a quest is in sight on a phone too. -->
        <div class="answer">
          <div class="row">
            {#if !there && fq.status !== 'active'}
              <!-- The way there takes the place of a button that could not be pressed. -->
              {@const t = giverTarget(fq)}
              {#if t && !walkingThere}<button class="primary" disabled={game.busy || !!c.action || !!c.auto_monster} onclick={() => goTo(t)}>🚶 Walk there{secondsTo(t) ? ` · ${fmtDur(secondsTo(t) ?? 0)}` : ''}</button>{/if}
            {:else if fq.status === 'ready'}
              <button class="primary" disabled={game.busy} onclick={() => handIn(fq)}>Hand in</button>
            {:else if fq.status === 'active'}
              {@const s = nextStep()}
              <!-- The quest just taken: straight on to it. -->
              {#if s?.key === `do:${fq.id}` && s.target && !atTarget(s.target)}
                {@const t = s.target}
                <button class="primary" disabled={game.busy || !!c.action || !!c.auto_monster} onclick={() => { close(); goTo(t); }}>🚶 Take me there{secondsTo(t) ? ` · ${fmtDur(secondsTo(t) ?? 0)}` : ''}</button>
              {:else if s?.key === `do:${fq.id}` && s.act}
                {@const a = s.act}
                <button class="primary" disabled={a.disabled} onclick={() => { close(); a.run(); }}>{a.label}</button>
              {:else}
                <button class="primary" onclick={close}>All right</button>
              {/if}
              <button class="small" disabled={game.busy} onclick={() => drop(fq)}>Abandon</button>
            {:else}
              <button class="primary" disabled={game.busy || full} onclick={() => accept(fq)} title={full ? 'Your quest log is full' : ''}>Accept</button>
              <button class="small" onclick={() => { focus = null; say({ who: 'you', text: 'Not now.' }, { who: 'them', text: 'The offer stands.' }); }}>Not now</button>
            {/if}
          </div>
          {#if full && !fq.status}<p class="small bad">Your quest log is full. Hand in or abandon a quest first.</p>{/if}
        </div>
      {/if}
      {#if !fq && onward}
        <!-- v0.34.2: after handing in, when the story goes on with somebody else or somewhere else. -->
        {@const t = onward}
        <div class="answer">
          <p class="small muted">{nextStep()?.title}</p>
          <button class="primary" disabled={game.busy || !!c.action || !!c.auto_monster} onclick={() => { close(); goTo(t); }}>🚶 Take me there · {placeName(t)}{secondsTo(t) ? ` · ${fmtDur(secondsTo(t) ?? 0)}` : ''}</button>
        </div>
      {/if}
      <footer class="choices" class:tight={!!fq}>
        {#each ready as q (q.id)}
          <button class="opt q ready" onclick={() => talkQuest(q)}><span class="mk">?</span><span class="t">{q.title}</span>{#if q.id in STORY}<span class="sprout" title="Beginner quest">🌱</span>{/if}</button>
        {/each}
        {#each open as q (q.id)}
          <button class="opt q new" onclick={() => talkQuest(q)}><span class="mk">!</span><span class="t">{q.title}</span>{#if q.id in STORY}<span class="sprout" title="Beginner quest">🌱</span>{/if}</button>
        {/each}
        {#each active as q (q.id)}
          <button class="opt q" onclick={() => talkQuest(q)}><span class="mk dim">…</span><span class="t">{q.title} <span class="muted small">{q.progress}/{q.need}</span></span></button>
        {/each}
        {#each soon as q (q.id)}
          <div class="opt q locked small"><span class="mk dim">🔒</span><span class="t">{q.title} <span class="muted">· level {q.min_level}</span></span></div>
        {/each}
        {#each fresh as t (t.id)}
          <button class="opt ask" onclick={() => ask(t)}><span class="mk talk">💬</span><span class="t">{t.ask}</span><span class="dot" title="Not asked yet"></span></button>
        {/each}
        {#if old.length}
          <details>
            <summary class="muted small">Ask again ({old.length})</summary>
            {#each old as t (t.id)}
              <button class="opt ask heard" onclick={() => ask(t)}><span class="mk talk">↺</span><span class="t">{t.ask}</span></button>
            {/each}
          </details>
        {/if}
        {#if !fresh.length && p.topics.length > topics.length}
          <p class="muted small more">{p.name.split(' ').at(-1)} has more to tell, once you have seen more.</p>
        {/if}
        <button class="opt bye" onclick={close}><span class="mk">⤺</span><span class="t">Goodbye</span></button>
      </footer>
    </div>
  </div>
{/if}

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.66); display: grid; place-items: center; z-index: 40; padding: 1rem; }
  .dlg { width: min(640px, 100%); max-height: min(90vh, 900px); display: flex; flex-direction: column; overflow: hidden;
    background: linear-gradient(180deg, color-mix(in srgb, var(--accent) 7%, var(--panel)) 0%, var(--panel) 30%);
    border: 1px solid color-mix(in srgb, var(--accent) 45%, var(--line)); border-radius: 14px; box-shadow: 0 18px 60px rgba(0, 0, 0, 0.55); }
  .head { display: grid; grid-template-columns: auto minmax(0, 1fr) auto; gap: 0.75rem; align-items: center; padding: 0.85rem 0.9rem 0.3rem; }
  .portrait { width: 64px; height: 64px; border-radius: 50%; display: grid; place-items: center; font-size: 2rem;
    background: radial-gradient(circle at 35% 30%, hsl(var(--h) 35% 34%), hsl(var(--h) 30% 14%));
    border: 2px solid var(--accent); box-shadow: 0 0 0 3px color-mix(in srgb, var(--accent) 18%, transparent), inset 0 -6px 14px rgba(0, 0, 0, 0.45); }
  .who { min-width: 0; }
  .name { font-size: 1.15rem; font-weight: 700; color: var(--accent); overflow-wrap: anywhere; }
  .role { color: var(--muted); overflow-wrap: anywhere; }
  .x { background: none; border: 1px solid var(--line); border-radius: 50%; width: 2.1rem; height: 2.1rem; min-height: 0; padding: 0; }
  .look { display: flex; gap: 0.4rem; align-items: baseline; margin: 0 0.9rem 0.4rem; padding: 0 0 0.55rem; min-height: 0; color: var(--muted); text-align: left; white-space: normal; line-height: 1.4;
    background: none; border: 0; border-bottom: 1px solid var(--line); border-radius: 0; cursor: default; }
  .look em { min-width: 0; overflow-wrap: anywhere; }
  .turn { display: none; }
  .lines { flex: 1 1 auto; min-height: 7rem; overflow-y: auto; overflow-x: hidden; padding: 0.3rem 0.9rem 0.6rem; display: flex; flex-direction: column; gap: 0.5rem; }
  /* Nothing in the talk may be squeezed: the quest card used to shrink to a line when the talk grew long. */
  .lines > :global(*) { flex: none; }
  .lines p { margin: 0; line-height: 1.5; overflow-wrap: anywhere; }
  .them { align-self: flex-start; max-width: 92%; background: var(--panel-2); border: 1px solid var(--line); border-radius: 4px 12px 12px 12px; padding: 0.5rem 0.7rem; }
  .them.fresh { animation: fade 0.35s ease; }
  .you { align-self: flex-end; max-width: 85%; color: #1a1408; background: color-mix(in srgb, var(--accent) 85%, #fff 0%); border-radius: 12px 4px 12px 12px; padding: 0.4rem 0.7rem; font-size: 0.92rem; }
  .narr { font-style: italic; color: var(--muted); padding: 0 0.3rem; border-left: 2px solid color-mix(in srgb, var(--accent) 40%, transparent); }
  .note { align-self: center; color: var(--good); text-align: center; }
  .card { display: grid; gap: 0.35rem; border: 1px solid var(--line); border-left: 4px solid var(--accent); border-radius: 10px; padding: 0.6rem 0.7rem; background: var(--bg); }
  .card.story { border-color: color-mix(in srgb, var(--good) 45%, var(--line)); border-left-color: var(--good);
    background: linear-gradient(135deg, color-mix(in srgb, var(--good) 9%, var(--bg)), var(--bg) 60%); }
  .card.ready { box-shadow: 0 0 0 1px var(--good) inset; }
  .qt { font-size: 1.02rem; overflow-wrap: anywhere; }
  .goal { overflow-wrap: anywhere; }
  .away { margin: 0; color: var(--muted); }
  .track { height: 6px; border-radius: 3px; background: var(--line); overflow: hidden; }
  .track div { height: 100%; background: var(--good); }
  .row { display: flex; flex-wrap: wrap; gap: 0.45rem; align-items: center; }
  .choices { border-top: 1px solid var(--line); padding: 0.55rem 0.7rem 0.7rem; display: flex; flex-direction: column; gap: 0.3rem; max-height: 42vh; overflow-y: auto; background: color-mix(in srgb, var(--bg) 60%, var(--panel)); }
  .choices.tight { max-height: 27vh; }
  .choices > :global(*) { flex: none; }   /* v0.40.3: they scroll; squeezed, a long line lay under the next answer */
  .answer { display: grid; gap: 0.3rem; padding: 0.15rem 0.9rem 0.6rem; }
  .answer:not(:has(button, p)) { display: none; }
  .answer button.primary { flex: 1 1 auto; }
  .answer p { margin: 0; }
  .opt { display: grid; grid-template-columns: 1.7rem minmax(0, 1fr) auto; align-items: center; gap: 0.45rem; text-align: left; width: 100%; padding: 0.42rem 0.55rem; font-size: 0.92rem; }
  .opt .t { overflow-wrap: anywhere; }
  .mk { width: 1.5rem; height: 1.5rem; border-radius: 50%; display: grid; place-items: center; font-weight: 800; font-size: 0.9rem; }
  .q.new { border-color: color-mix(in srgb, var(--accent) 70%, var(--line)); }
  .q.new .mk { background: var(--accent); color: #1a1408; }
  .q.ready { border-color: var(--good); }
  .q.ready .mk { background: var(--good); color: #10200a; }
  .mk.dim { color: var(--muted); border: 1px solid var(--line); }
  .mk.talk { font-size: 0.95rem; }
  .locked { color: var(--muted); border: 1px dashed var(--line); border-radius: 8px; }
  .sprout { font-size: 0.9rem; }
  .dot { width: 8px; height: 8px; border-radius: 50%; background: var(--good); }
  .ask.heard { margin-top: 0.3rem; color: var(--muted); }
  .bye { color: var(--muted); }
  .more { margin: 0.1rem 0.2rem; }
  summary { cursor: pointer; padding: 0.2rem 0.2rem; }
  @keyframes fade { from { opacity: 0; transform: translateY(4px); } to { opacity: 1; transform: none; } }
  @media (max-width: 560px) {
    .backdrop { padding: 0; place-items: end stretch; }
    /* v0.43.1: the window keeps one height, so the talk does not jump, and the talk never gets less than room for a few lines of it:
       the answers give way and scroll. */
    .dlg { width: 100%; height: 94dvh; max-height: 94dvh; border-radius: 14px 14px 0 0; }
    .head { gap: 0.6rem; padding: 0.5rem 0.7rem 0.2rem; }
    .portrait { width: 40px; height: 40px; font-size: 1.3rem; }
    .name { font-size: 1.05rem; line-height: 1.2; }
    .role { line-height: 1.25; }
    .look { margin: 0 0.7rem; padding: 0.15rem 0 0.35rem; cursor: pointer; }
    .look:not(.told) em { overflow: hidden; white-space: nowrap; text-overflow: ellipsis; overflow-wrap: normal; }
    .look .turn { display: inline; margin-left: auto; }
    .lines { flex: 1 1 0; min-height: 44dvh; padding: 0.4rem 0.7rem; gap: 0.4rem; }
    .lines p { line-height: 1.4; font-size: 0.93rem; }
    .them { max-width: 96%; }
    .choices { flex: 0 1 auto; min-height: 7rem; max-height: none; padding: 0.4rem 0.6rem 0.55rem; gap: 0.25rem; }
    .choices.tight { max-height: 22dvh; min-height: 0; }
    .opt { padding: 0.3rem 0.5rem; min-height: 2.5rem; }
  }
  .portrait img { width: 100%; height: 100%; object-fit: cover; border-radius: inherit; }
</style>
