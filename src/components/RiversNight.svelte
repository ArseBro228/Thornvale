<script lang="ts">
  // v0.45.4: the story of the update as a moving map, over the whole screen: once at login for everybody who knew the old world, and whenever
  // somebody wants to see it again (the guide, "The night the rivers came back"). The drawing is in lib/riversnight.ts.
  // v0.45.6: whoever saw it or skipped it finds the story as a text at the end (RiversTale).
  // v0.45.5: with a storyteller and sounds (lib/riverssound.ts). A browser plays nothing before the first touch of a page: then the story waits for "Begin".
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { holdFocus } from '../lib/modal';
  import { LENGTH, paint, PARTS, prepare, type Night } from '../lib/riversnight';
  import { pace, stage, voices, type Sound } from '../lib/riverssound';
  import { relief } from '../lib/mapworld';
  import { i18n } from '../lib/i18n/index.svelte';
  import { store } from '../lib/store';
  import RiversTale from './RiversTale.svelte';

  let { onclose }: { onclose: () => void } = $props();
  let canvas = $state<HTMLCanvasElement>();
  let t = $state(0);
  let ready = $state(false);
  let begun = $state(false);
  let quiet = $state(store.get('tv-story-quiet') === '1');
  const part = $derived(PARTS.reduce((n, p, i) => (t >= p.at ? i : n), 0));
  const over = $derived(t >= PARTS[PARTS.length - 1].at);
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;

  let ctx: AudioContext | null = null, loud: GainNode | null = null, sound: Sound | null = null, spoken: (AudioBuffer | null)[] = [];
  /** Builds the sounds while the pictures are made ready. Without them the story is told in writing, as before. */
  async function listen() {
    try {
      ctx = new AudioContext();
      loud = ctx.createGain();
      loud.gain.value = quiet ? 0 : 1;
      loud.connect(ctx.destination);
      // A slow line does not hold the story up for long: then nobody reads it aloud.
      spoken = await Promise.race([voices(ctx, i18n.lang), new Promise<null[]>((r) => setTimeout(() => r([]), 6000))]);
      sound = stage(ctx, loud, spoken);
    } catch { sound = null; }
  }
  function hush(no: boolean) {
    quiet = no;
    store.set('tv-story-quiet', no ? '1' : '0');
    if (ctx && loud) loud.gain.setTargetAtTime(no ? 0 : 1, ctx.currentTime, 0.08);
  }
  function begin(no: boolean) {
    hush(no);
    void ctx?.resume();
    begun = true;
  }

  onMount(() => {
    let gone = false, frame = 0;
    const heard = listen();
    // Behind another tab the story waits, and so does the voice.
    const away = () => void (document.hidden ? ctx?.suspend() : begun && ctx?.resume());
    document.addEventListener('visibilitychange', away);
    void (async () => {
      let night: Night, url: Awaited<ReturnType<typeof relief>> | null;
      try {
        // The old places are not among the files fetched ahead (vite.config.ts): one scene, once per hero.
        const [old, paper] = await Promise.all([import('../lib/oldworld.json'), relief().catch(() => null)]);
        url = paper;
        night = await prepare(game.regions, game.roads, old.default as unknown as Record<string, [number, number]>);
      } catch {
        onclose();   // a story is never worth a broken page
        return;
      }
      const g = canvas?.getContext('2d', { alpha: false });
      if (gone || !canvas || !g) return;
      let ground: CanvasPattern | null = null;
      if (url) {
        const img = new Image();
        img.src = url;
        await img.decode().then(() => (ground = g.createPattern(img, 'repeat')), () => {});
      }
      await heard;
      if (gone) return;
      ready = true;
      // Whether it may sound is the browser's word. Where nothing can sound, there is nothing to wait for.
      if (!ctx || (ctx as AudioContext).state === 'running') begun = true;
      let told = -1;
      let last = performance.now(), slow = 0, q = Math.min(1.5, devicePixelRatio || 1);
      const draw = (now: number) => {
        if (gone || !canvas) return;
        const gap = now - last;
        last = now;
        if (begun && gap < 400) t = Math.min(LENGTH, t + (gap / 1000) * (quiet ? 1 : pace(part, spoken)));
        if (begun && sound) {
          if (told !== part) sound.read(told = part);
          sound.at(t);
        }
        // A device that cannot keep up gets fewer pixels, then a ground without hills.
        slow = gap > 42 && gap < 400 ? slow + 1 : Math.max(0, slow - 0.2);
        if (slow > 12) { slow = 0; if (q > 1) q = 1; else if (ground) ground = null; else q = Math.max(0.6, q * 0.8); }
        const w = Math.round(canvas.clientWidth * q), h = Math.round(canvas.clientHeight * q);
        if (canvas.width !== w) canvas.width = w;
        if (canvas.height !== h) canvas.height = h;
        paint(g, night, t, w, h, ground, calm);
        if (t < LENGTH) frame = requestAnimationFrame(draw);
      };
      frame = requestAnimationFrame(draw);
    })();
    return () => {
      gone = true;
      cancelAnimationFrame(frame);
      document.removeEventListener('visibilitychange', away);
      if (!ctx || !loud) return;
      // It fades with the scene, not with a click.
      loud.gain.setTargetAtTime(0, ctx.currentTime, 0.25);
      const c = ctx;
      setTimeout(() => void c.close(), 1500);
    };
  });
  function next() {
    if (over || !ready) return;
    t = PARTS[part + 1].at;
  }
  /** Past the pictures, to the text. */
  function skip() {
    if (over || !ready) return onclose();
    begun = true;
    t = PARTS[PARTS.length - 1].at;
  }
</script>

<div class="night" role="dialog" aria-modal="true" aria-label="The Night the Rivers Came Back" tabindex="-1" {@attach holdFocus}
  onkeydown={(e) => { if (e.key === 'Escape') skip(); else if (e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); if (over) onclose(); else if (!begun) begin(false); else next(); } }}>
  <canvas bind:this={canvas} aria-hidden="true"></canvas>
  {#if begun}
    <button class="ear" aria-pressed={!quiet} aria-label="Sound" title="Sound" onclick={() => hush(!quiet)}>{quiet ? '🔇' : '🔊'}</button>
  {/if}
  <div class="foot" class:first={!begun} class:tale={begun && over}>
    {#if !begun}
      <h2>The Night the Rivers Came Back</h2>
      <button class="primary" disabled={!ready} onclick={() => begin(false)}>Begin</button>
      <div class="row">
        <button class="link small" disabled={!ready} onclick={() => begin(true)}>Begin without sound</button>
        <button class="link small" onclick={skip}>Skip</button>
      </div>
    {:else if over}
      <h2>The Night the Rivers Came Back</h2>
      <!-- svelte-ignore a11y_no_noninteractive_tabindex (it scrolls on a phone, also by keyboard) -->
      <div class="text" role="region" aria-label="The Night the Rivers Came Back" tabindex="0"><RiversTale /></div>
      {#if game.me?.character.side}<p class="after">Your steward has work for whoever is not afraid of bridges.</p>{/if}
      <button class="primary" onclick={onclose}>See the new world</button>
    {:else}
      {#if part === 2}<p class="hour">3:00 at night</p>{/if}
      {#key part}<p class="words" aria-live="polite">{PARTS[Math.max(0, part)].text}</p>{/key}
      <div class="row">
        <button class="link small" onclick={skip}>Skip</button>
        <button class="link small" disabled={!ready} onclick={next}>Next</button>
      </div>
    {/if}
  </div>
</div>

<style>
  .night { position: fixed; inset: 0; z-index: 80; background: #060505; outline: none; }
  canvas { width: 100%; height: 100%; display: block; }
  .foot { position: absolute; inset: auto 0 0; display: grid; justify-items: center; gap: 0.7rem; text-align: center; padding: 3.5rem 1.2rem calc(1.2rem + env(safe-area-inset-bottom)); background: linear-gradient(transparent, rgba(6, 5, 5, 0.86) 45%); }
  .first { inset: 0; align-content: center; gap: 1.2rem; background: none; }
  .tale { inset: 0; align-content: center; background: rgba(6, 5, 5, 0.62); padding-top: calc(4rem + env(safe-area-inset-top)); grid-template-rows: auto minmax(0, max-content) auto auto; }
  .text { max-width: 40rem; overflow-y: auto; padding: 0.9rem 1.3rem; border: 1px solid rgba(230, 201, 135, 0.35); border-radius: 10px; background: rgba(14, 11, 9, 0.86); text-align: left; font: 500 1.02rem/1.6 Georgia, 'Times New Roman', serif; color: #e8dbbb; animation: rise 1.8s ease; }
  .text :global(p) { margin: 0 0 0.8em; }
  .text :global(p:last-child) { margin-bottom: 0; }
  .hour { margin: 0; font: 700 1.5rem Georgia, 'Times New Roman', serif; letter-spacing: 0.06em; color: #e6c987; text-shadow: 0 1px 8px #000; animation: rise 1.4s ease; }
  .ear { position: absolute; z-index: 1; top: calc(0.8rem + env(safe-area-inset-top)); right: 0.9rem; min-width: 2.75rem; min-height: 2.75rem; padding: 0; font-size: 1.15rem; background: rgba(6, 5, 5, 0.5); }
  .words { margin: 0; max-width: 42rem; min-height: 4.6em; font: 500 1.12rem/1.5 Georgia, 'Times New Roman', serif; color: #e8dbbb; text-shadow: 0 1px 6px #000; animation: rise 1.4s ease; text-wrap: balance; }
  h2 { margin: 0; font: 700 clamp(1.5rem, 5vw, 2.5rem) Georgia, 'Times New Roman', serif; color: #e6c987; text-shadow: 0 2px 14px #000; animation: rise 1.8s ease; }
  .after { margin: 0 0 0.3rem; color: #c9bb98; }
  .row { display: flex; gap: 1.6rem; }
  .row button { min-height: 2.4rem; }
  @keyframes rise { from { opacity: 0; transform: translateY(6px); } to { opacity: 1; transform: none; } }
  @media (prefers-reduced-motion: reduce) { .words, .hour, .text, h2 { animation: none; } }
</style>
