<script lang="ts">
  // v0.45.4: the story of the update as a moving map, over the whole screen: once at login for everybody who knew the old world, and whenever
  // somebody wants to see it again (the guide, "The night the rivers came back"). The drawing is in lib/riversnight.ts.
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { holdFocus } from '../lib/modal';
  import { LENGTH, paint, PARTS, prepare, type Night } from '../lib/riversnight';
  import { relief } from '../lib/mapworld';

  let { onclose }: { onclose: () => void } = $props();
  let canvas = $state<HTMLCanvasElement>();
  let t = $state(0);
  let ready = $state(false);
  const part = $derived(PARTS.reduce((n, p, i) => (t >= p.at ? i : n), 0));
  const over = $derived(t >= PARTS[PARTS.length - 1].at);
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;

  onMount(() => {
    let gone = false, frame = 0;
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
      if (gone) return;
      ready = true;
      let last = performance.now(), slow = 0, q = Math.min(1.5, devicePixelRatio || 1);
      const draw = (now: number) => {
        if (gone || !canvas) return;
        const gap = now - last;
        last = now;
        // Behind another tab the story waits.
        if (gap < 400) t = Math.min(LENGTH, t + gap / 1000);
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
    return () => { gone = true; cancelAnimationFrame(frame); };
  });
  function next() {
    if (over || !ready) return;
    t = PARTS[part + 1].at;
  }
</script>

<div class="night" role="dialog" aria-modal="true" aria-label="The Night the Rivers Came Back" tabindex="-1" {@attach holdFocus}
  onkeydown={(e) => { if (e.key === 'Escape') onclose(); else if (e.target === e.currentTarget && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); if (over) onclose(); else next(); } }}>
  <canvas bind:this={canvas} aria-hidden="true"></canvas>
  <div class="foot">
    {#if over}
      <h2>The Night the Rivers Came Back</h2>
      {#if game.me?.character.side}<p class="after">Your steward has work for whoever is not afraid of bridges.</p>{/if}
      <button class="primary" onclick={onclose}>See the new world</button>
    {:else}
      {#key part}<p class="words" aria-live="polite">{PARTS[Math.max(0, part)].text}</p>{/key}
      <div class="row">
        <button class="link small" onclick={onclose}>Skip</button>
        <button class="link small" disabled={!ready} onclick={next}>Next</button>
      </div>
    {/if}
  </div>
</div>

<style>
  .night { position: fixed; inset: 0; z-index: 80; background: #060505; outline: none; }
  canvas { width: 100%; height: 100%; display: block; }
  .foot { position: absolute; inset: auto 0 0; display: grid; justify-items: center; gap: 0.7rem; text-align: center; padding: 3.5rem 1.2rem calc(1.2rem + env(safe-area-inset-bottom)); background: linear-gradient(transparent, rgba(6, 5, 5, 0.86) 45%); }
  .words { margin: 0; max-width: 42rem; min-height: 4.6em; font: 500 1.12rem/1.5 Georgia, 'Times New Roman', serif; color: #e8dbbb; text-shadow: 0 1px 6px #000; animation: rise 1.4s ease; text-wrap: balance; }
  h2 { margin: 0; font: 700 clamp(1.5rem, 5vw, 2.5rem) Georgia, 'Times New Roman', serif; color: #e6c987; text-shadow: 0 2px 14px #000; animation: rise 1.8s ease; }
  .after { margin: 0 0 0.3rem; color: #c9bb98; }
  .row { display: flex; gap: 1.6rem; }
  .row button { min-height: 2.4rem; }
  @keyframes rise { from { opacity: 0; transform: translateY(6px); } to { opacity: 1; transform: none; } }
  @media (prefers-reduced-motion: reduce) { .words, h2 { animation: none; } }
</style>
