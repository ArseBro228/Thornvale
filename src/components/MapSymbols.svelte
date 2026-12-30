<script lang="ts">
  // The little drawings of the world map's terrain (trees, reeds, hills, peaks, landmarks), each drawn once around 0,0.
  // v0.34.1: they are never shown from here: their markup is read once and stamped onto the map's tiles
  // (lib/maptiles.ts). Where each one stands is worked out in lib/mapterrain.ts.
  // v0.45.4: drawn as an old engraver would: near-black ink, hatching on the side away from the light, one thin line of light, no round shadows.
  import { onMount } from 'svelte';
  import { SYM_KINDS } from '../lib/mapterrain';

  let { onshapes }: { onshapes: (m: Map<string, string>) => void } = $props();
  let shapes = $state<SVGGElement>();
  onMount(() => {
    if (shapes) onshapes(new Map(Array.from(shapes.children).map((g) => [g.id.replace('tvs-', ''), g.outerHTML])));
  });
</script>

<svg width="0" height="0" aria-hidden="true" style="position:absolute">
  <defs>
    <g bind:this={shapes}>{#each SYM_KINDS as k (k)}<g id="tvs-{k}">{@render shape(k)}</g>{/each}</g>
  </defs>
</svg>

{#snippet shape(k: string)}
    {#if k === 'tree'}
      <path d="M0 8 V2" stroke="#14100a" stroke-width="1.6" />
      <path d="M0 -9 Q5 -8 5 -4 Q8 -1 5 2 Q2 5 -1 3 Q-6 4 -6 -1 Q-7 -5 -4 -6 Q-3 -9 0 -9 Z" fill="#2c3222" stroke="#0f0d08" stroke-width="1" />
      <path d="M1 -7 Q4 -5 3 -2 M2 0 Q5 0 5 -2 M-1 2 Q2 2 3 1" stroke="#0f0d08" stroke-width="0.8" fill="none" /><path d="M-4 -4 Q-3 -7 0 -7" stroke="#6d7150" stroke-width="0.9" fill="none" />
    {:else if k === 'trees'}
      {#each [[-8, 1, 0.85], [7, 2, 0.9], [0, -4, 1.05]] as [x, y, k] (x)}
        <g transform="translate({x} {y}) scale({k})">
          <path d="M0 9 V3" stroke="#14100a" stroke-width="1.6" />
          <path d="M0 -9 Q5 -8 5 -4 Q8 -1 5 2 Q2 5 -1 3 Q-6 4 -6 -1 Q-7 -5 -4 -6 Q-3 -9 0 -9 Z" fill="#282e1f" stroke="#0f0d08" stroke-width="1" />
          <path d="M1 -7 Q4 -5 3 -2 M2 0 Q5 0 5 -2 M-1 2 Q2 2 3 1" stroke="#0f0d08" stroke-width="0.8" fill="none" /><path d="M-4 -4 Q-3 -7 0 -7" stroke="#62664a" stroke-width="0.9" fill="none" />
        </g>
      {/each}
    {:else if k === 'field'}
      <g transform="rotate(-14)" opacity="0.75">
        <path d="M-12 -6 L10 -7 L12 5 L-10 7 Z" fill="#4c4226" stroke="#15100a" stroke-width="0.8" />
        <path d="M-11 -3 L10.5 -4 M-10.8 0 L11 -1 M-10.5 3.5 L11.5 2" stroke="#1d160c" stroke-width="0.7" stroke-dasharray="3 1.2" />
      </g>
    {:else if k === 'pool'}
      <path d="M-13 0 Q-9 -6 0 -5 Q10 -6 13 0 Q9 6 -1 5 Q-10 6 -13 0 Z" fill="#17282a" stroke="#0b0f0e" stroke-width="1.1" />
      <path d="M-7 -1 h7 M1 2 h6" stroke="#54706c" stroke-width="0.7" />
    {:else if k === 'reeds'}
      <path d="M-6 6 Q-7 -1 -9 -7 M-2 6 Q-3 -3 -2 -10 M2 6 Q3 -2 5 -9 M6 6 Q7 0 10 -5 M-10 6.5 Q0 4.5 11 6.5" stroke="#15180f" stroke-width="1.1" fill="none" stroke-linecap="round" />
      <path d="M-2 -10 v-3 M5 -9 l0.8 -3" stroke="#4a3b26" stroke-width="2" stroke-linecap="round" />
    {:else if k === 'hill'}
      <path d="M-17 6 Q-10 -3 -3 -7 Q2 -9 6 -4 Q12 0 16 6 Q0 4 -17 6 Z" fill="#3d3923" stroke="none" />
      <path d="M-17 6 Q-10 -3 -3 -7 Q2 -9 6 -4 Q12 0 16 6" stroke="#0f0c07" stroke-width="1.2" fill="none" stroke-linecap="round" />
      <path d="M1 -7 Q2 -2 0 4 M4 -5 Q6 -1 5 4 M7 -2.5 Q9 1 9 4.5 M10.5 0.5 Q12 3 12.5 5" stroke="#0f0c07" stroke-width="0.8" fill="none" />
      <path d="M-13 3 Q-8 -3 -3 -5" stroke="#7b7350" stroke-width="0.8" fill="none" opacity="0.8" />
    {:else if k === 'thorn'}
      <path d="M-8 7 Q-4 -7 3 -6 Q9 -4 6 1 Q3 4 1 0 Q0 -5 9 -8 M-2 7 Q-1 1 -6 -5" stroke="#0f0b08" stroke-width="1.5" fill="none" stroke-linecap="round" />
      <path d="M-6 1 l-3 -1 M-3 -4 l-2 -3 M3 -6 l1 -3 M7 -3 l3 0 M-3 2 l3 0 M5 -7 l-1 -3" stroke="#0f0b08" stroke-width="0.9" stroke-linecap="round" />
    {:else if k === 'dune'}
      <path d="M-15 4 Q-7 -1 -3 -3 Q4 -1 13 3" stroke="#120c08" stroke-width="1" fill="none" stroke-linecap="round" />
      <path d="M-2 -2.5 Q-1 1 -4 4 M1 -2 Q3 1 1 4 M4.5 -1 Q7 1.5 6 4 M8 0.5 Q10 2 10 4" stroke="#120c08" stroke-width="0.7" fill="none" opacity="0.8" />
    {:else if k === 'stump'}
      <path d="M-3 7 L-2 -3 L-4 -8 L-1 -5 L1 -11 L2 -4 L4 -6 L3 7 Z" fill="#17110c" stroke="#0a0704" stroke-width="0.9" />
      <path d="M-8 8 Q0 5 9 8" stroke="#0a0704" stroke-width="0.8" fill="none" /><path d="M0 4 V-3" stroke="#6b3a24" stroke-width="0.8" />
    {:else if k === 'dead'}
      <path d="M-1 9 Q1 3 -1 -1 Q-3 -5 -7 -8 M-1 0 Q3 -4 3 -11 M0 -3 Q-1 -8 -3 -11 M2 -5 Q6 -7 8 -11 M0 4 Q5 2 7 -2 M-4 -5 Q-8 -5 -10 -3 M5 -7 Q8 -7 11 -6" stroke="#0e0a0c" stroke-width="1.2" fill="none" stroke-linecap="round" />
      <path d="M-1.5 9 Q0.5 3 -1 -1" stroke="#0e0a0c" stroke-width="2.4" fill="none" stroke-linecap="round" />
      <path d="M-6 9.5 Q0 7 7 9.5" stroke="#0e0a0c" stroke-width="0.7" fill="none" />
    {:else if k === 'crack'}
      <path d="M-13 -2 L-8 0 L-4 2 L-1 -2 L2 -3 L6 1 L9 3 L14 0 M2 -3 L3 -7 L5 -9 M-4 2 L-5 6" stroke="#0c080a" stroke-width="1" fill="none" />
    {:else if k === 'peak' || k === 'snowpeak'}
      <path d="M-18 10 L-11 1 L-6 -4 L0 -16 L4 -9 L9 -3 L18 10 Z" fill="#4b443a" stroke="#0c0a07" stroke-width="1.1" stroke-linejoin="round" />
      <path d="M0 -16 L4 -9 L9 -3 L18 10 H4 L6 2 L1 -5 Z" fill="#1b1712" /><path d="M-2 -10 L-7 -1 M-4 -3 L-10 6 M-2 1 L-6 9" stroke="#0c0a07" stroke-width="0.7" />
      {#if k === 'snowpeak'}<path d="M-5 -6 L0 -16 L4 -9 L2 -8 L0 -5 L-2 -8 Z" fill="#a19a8c" />{/if}
    {:else if k === 'mushroom'}
      <path d="M-1.6 8 Q-1 3 -1.4 0 H1.4 Q1 3 1.8 8 Z" fill="#6f6553" stroke="#0f0c08" stroke-width="0.8" />
      <path d="M-8 1 Q-7 -8 0 -9 Q8 -8 8 1 Q0 -2 -8 1 Z" fill="#3e2f3c" stroke="#0f0a0e" stroke-width="1" />
      <path d="M2 -8 Q5 -5 5 -1 M4.5 -7 Q7 -4 7 0" stroke="#0f0a0e" stroke-width="0.7" fill="none" /><circle cx="-3" cy="-4" r="1" fill="#8d9466" />
    {:else if k === 'darktree'}
      <path d="M0 10 V4" stroke="#0c0a07" stroke-width="1.8" />
      <path d="M0 -17 L2 -11 L6 -8 L3 -7 L8 -1 L4 -1 L9 5 L0 4 L-9 5 L-4 -1 L-8 -1 L-3 -7 L-6 -8 L-2 -11 Z" fill="#191d14" stroke="#080906" stroke-width="0.9" stroke-linejoin="round" />
      <path d="M-2 -10 L-4 -8 M-3 -4 L-6 -1.5 M-4 2 L-7 4" stroke="#525a3e" stroke-width="0.8" />
    {:else if k === 'web'}
      <path d="M-9 -9 L9 9 M9 -9 L-9 9 M0 -11 V11 M-11 0 H11 M-6 -6 Q0 -4 6 -6 Q4 0 6 6 Q0 4 -6 6 Q-4 0 -6 -6 M-3 -3 Q0 -2 3 -3 Q2 0 3 3 Q0 2 -3 3 Q-2 0 -3 -3" stroke="#8d8674" stroke-width="0.5" fill="none" opacity="0.7" />
    {:else if k === 'wave'}
      <path d="M-12 1 q3 -3 6 0 q3 -3 6 0 M2 5 q3 -3 6 0" stroke="#4a625f" stroke-width="0.9" fill="none" stroke-linecap="round" opacity="0.8" />
    {:else if k === 'rock'}
      <path d="M-8 5 L-5 -2 L-1 -7 L2 -3 L5 -5 L8 5 Z" fill="#2b2a26" stroke="#080807" stroke-width="1" />
      <path d="M-1 -7 L0 4 M5 -5 L5 4" stroke="#080807" stroke-width="0.7" /><path d="M-11 6.5 q3.5 -1.6 7 0 t7 0 t7 0" stroke="#7f9690" stroke-width="0.7" fill="none" opacity="0.7" />
    {:else if k === 'ship'}
      <path d="M-11 3 Q0 5 11 2 L7 8 H-7 Z" fill="#241a11" stroke="#070503" stroke-width="1" />
      <path d="M0 3 V-14 M-6 3 V-7" stroke="#070503" stroke-width="1" />
      <path d="M1 -13 Q8 -7 1 0 Z M-5.5 -6 Q-1 -3 -5.5 1 Z" fill="#8a7e65" stroke="#15100a" stroke-width="0.7" />
    {:else if k === 'vent'}
      <path d="M-11 7 L-6 0 L-3 -5 L3 -5 L5 0 L11 7 Z" fill="#1c1411" stroke="#080504" stroke-width="1" />
      <path d="M-3 -5 Q0 -2.5 3 -5" fill="#b5501f" stroke="#5a1d0c" stroke-width="0.8" /><path d="M1 -3 L3 6 M4 -1 L7 6" stroke="#080504" stroke-width="0.7" />
      <path d="M0 -7 q-3 -4 0 -8 q3 -4 0 -8" stroke="#3b332d" stroke-width="1.6" fill="none" opacity="0.6" />
    {:else if k === 'lavacrack'}
      <path d="M-13 -1 L-8 1 L-5 3 L-1 -2 L2 -1 L6 3 L10 2 L13 -1 M-1 -2 L0 -6" stroke="#0c0604" stroke-width="3" fill="none" stroke-linecap="round" />
      <path d="M-13 -1 L-8 1 L-5 3 L-1 -2 L2 -1 L6 3 L10 2 L13 -1" stroke="#bb4d1c" stroke-width="1" fill="none" stroke-linecap="round" />
    {:else if k === 'smoke'}
      <ellipse rx="15" ry="6" fill="#191412" opacity="0.5" filter="url(#tv-soft)" />
    {:else if k === 'blackrock'}
      <path d="M-8 6 L-6 -3 L-2 -9 L1 -4 L4 -7 L8 6 Z" fill="#120d0b" stroke="#050302" stroke-width="0.9" />
      <path d="M-2 -8 L-4 2 M4 -6 L3 3" stroke="#54443b" stroke-width="0.7" />
    {:else if k === 'sanddune'}
      <path d="M-16 5 Q-8 1 -3 -4 Q3 -1 14 5 Q0 3 -16 5 Z" fill="#4a371b" opacity="0.7" />
      <path d="M-16 5 Q-8 1 -3 -4 Q3 -1 14 5" stroke="#140d05" stroke-width="0.9" fill="none" stroke-linecap="round" />
      <path d="M-3 -4 Q-1 0 -5 4 M0 -2.5 Q2 1 0 4 M3.5 -0.8 Q5.5 1.5 4.5 4.2 M7 0.8 Q8.5 2.5 8.5 4.4" stroke="#140d05" stroke-width="0.7" fill="none" />
      <path d="M-12 3 Q-7 0 -4 -3" stroke="#a98a54" stroke-width="0.7" fill="none" opacity="0.7" />
    {:else if k === 'pillar'}
      <path d="M-3.5 7 V-7 L-1 -10 L1 -7 L3.5 -9 V7 Z" fill="#5e513a" stroke="#120d06" stroke-width="1" />
      <path d="M1 -6 V7 M2.3 -7 V7 M-3 -2 H3.5 M-3 3 H3.5" stroke="#120d06" stroke-width="0.6" /><path d="M-9 8 Q0 5.5 10 8 M5 6 l4 -1 l1 2" stroke="#120d06" stroke-width="0.8" fill="none" />
    {:else if k === 'bones'}
      <path d="M-9 4 Q-2 -7 8 2 M-6 0 Q-7 3 -5 6 M-3 -2 Q-4 2 -2 6 M0.5 -2.6 Q0 2 2 5.6 M4 -1.6 Q4 2 6 5" stroke="#8c8068" stroke-width="1" fill="none" stroke-linecap="round" />
    {:else if k === 'palm'}
      <path d="M-1 9 Q2 1 1 -8" stroke="#140f08" stroke-width="1.5" fill="none" />
      <path d="M1 -8 Q-5 -11 -9 -5 Q-5 -8 1 -8 Q7 -11 11 -4 Q6 -8 1 -8 Q-3 -14 -8 -13 Q-3 -11 1 -8 Q5 -14 10 -12 Q5 -11 1 -8 Q-3 -6 -4 -1 Q-2 -6 1 -8 Z" fill="#20261a" stroke="#0d0f08" stroke-width="0.7" />
    {:else if k === 'icepeak'}
      <path d="M-15 9 L-9 0 L-5 -5 L0 -15 L4 -8 L8 -3 L15 9 Z" fill="#5b686d" stroke="#0d1214" stroke-width="1.1" stroke-linejoin="round" />
      <path d="M0 -15 L4 -8 L8 -3 L15 9 L3 9 L4 1 L1 -4 Z" fill="#27323a" /><path d="M-3 -9 L0 -15 L1 -4 L-2 -1 L-4 -4 L-8 -1 Z" fill="#a9b6b8" />
    {:else if k === 'snowpine'}
      <path d="M0 10 V5" stroke="#0c0a07" stroke-width="1.6" />
      <path d="M0 -14 L3 -8 L6 -5 L3.5 -4 L8 2 L4 2 L8.5 6 L-8.5 6 L-4 2 L-8 2 L-3.5 -4 L-6 -5 L-3 -8 Z" fill="#1d2622" stroke="#090c0b" stroke-width="0.8" stroke-linejoin="round" />
      <path d="M0 -13 L-3 -7.5 M-3 -4 L-7 1 M-4 2.5 L-7.5 5.5" stroke="#a9b5b3" stroke-width="1.2" />
    {:else if k === 'icecrack'}
      <path d="M-13 0 L-8 -1 L-4 -3 L-1 0 L2 2 L7 -1 L11 -1 M2 2 L3 5 L5 8 M-4 -3 L-5 -6" stroke="#1a262b" stroke-width="0.9" fill="none" />
    {:else if k === 'cave'}
      <path d="M-15 8 Q-14 -2 -8 -8 Q-3 -13 3 -11 Q12 -8 15 8 Z" fill="#2f2a24" stroke="#0b0907" stroke-width="1.1" />
      <path d="M-6 8 Q-6 -3 -1 -4 Q5 -3 6 8 Z" fill="#060504" /><path d="M5 -9 Q10 -4 10 6 M8 -7 Q13 -2 13 6" stroke="#0b0907" stroke-width="0.7" fill="none" /><path d="M-11 0 Q-9 -7 -3 -10" stroke="#6f6556" stroke-width="0.8" fill="none" />
    {:else if k === 'boulder'}
      <path d="M-8 6 L-9 0 L-4 -6 L2 -7 L8 -2 L9 5 L2 7 Z" fill="#332e28" stroke="#0b0907" stroke-width="1" />
      <path d="M2 -7 L1 -1 L2 7 M1 -1 L8 -2 M4 1 L5 6 M6 0 L7 5" stroke="#0b0907" stroke-width="0.7" fill="none" /><path d="M-7 0 L-3 -5" stroke="#7a705f" stroke-width="0.8" />
    {:else if k === 'stalag'}
      <path d="M-8 8 L-6 -1 L-5 -7 L-3 8 Z M-2 8 L1 -3 L2 -12 L4 -1 L5 8 Z M6 8 L8 -3 L11 8 Z" fill="#2f2a24" stroke="#0b0907" stroke-width="0.9" stroke-linejoin="round" />
      <path d="M2 -9 L3 7 M-5 -5 L-4.4 7" stroke="#0b0907" stroke-width="0.7" />
    {:else if k === 'darkpeak'}
      <path d="M-18 10 L-11 1 L-6 -4 L0 -16 L4 -9 L9 -3 L18 10 Z" fill="#363642" stroke="#0a0a0f" stroke-width="1.1" stroke-linejoin="round" />
      <path d="M0 -16 L4 -9 L9 -3 L18 10 H4 L6 2 L1 -5 Z" fill="#13131b" /><path d="M-2 -10 L-7 -1 M-4 -3 L-10 6 M-2 1 L-6 9" stroke="#0a0a0f" stroke-width="0.7" />
    {:else if k === 'stormcloud'}
      <path d="M-15 0 Q-17 -7 -9 -8 Q-6 -14 1 -11 Q8 -14 11 -8 Q17 -6 14 0 Q0 -3 -15 0 Z" fill="#1d1e27" opacity="0.9" />
      <path d="M-9 -7 Q-5 -11 0 -9 M3 -10 Q8 -10 10 -6" stroke="#55586a" stroke-width="0.8" fill="none" />
      <path d="M2 -1 L-1 5 L2 5 L-2 13" stroke="#b9933f" stroke-width="1.1" fill="none" stroke-linejoin="round" />
    {:else if k === 'crystal'}
      <path d="M-6 8 L-4.5 -5 L-2 -10 L1 8 Z M1 8 L2.5 -10 L4 -14 L7 -6 L7 8 Z M-12 8 L-9.5 -1 L-6 8 Z" fill="#4c405f" stroke="#120d18" stroke-width="0.9" stroke-linejoin="round" />
      <path d="M4 -13 L4.5 8 L7 8 L7 -6 Z M-2 -9 L-1.5 8 L1 8 Z" fill="#231c30" /><path d="M2.6 -8 L1.8 6 M-4 -4 L-5 6" stroke="#a694bd" stroke-width="0.7" />
    {:else if k === 'shard'}
      <path d="M-3 6 L-1 -8 L3 6 Z" fill="#4c405f" stroke="#120d18" stroke-width="0.8" /><path d="M-1 -7 L0.4 6 L3 6 Z" fill="#231c30" />
    {:else if k === 'volcano'}
      <path d="M-57 28 L-38 4 L-24 -11 L-14 -26 L14 -26 L23 -10 L39 6 L57 28 Z" fill="#241a16" stroke="#080504" stroke-width="1.6" stroke-linejoin="round" />
      <path d="M2 -24 L14 -26 L23 -10 L39 6 L57 28 H14 L16 8 L6 -8 Z" fill="#0f0a08" />
      <path d="M-14 -26 Q0 -19 14 -26" fill="#b9501d" stroke="#4e190a" stroke-width="1.2" />
      <path d="M-4 -23 L-9 -8 L-5 4 L-12 14 L-11 27" stroke="#b84c1b" stroke-width="1.8" fill="none" stroke-linejoin="round" /><path d="M5 -23 L9 -4 L15 8 L19 27" stroke="#8c3614" stroke-width="1.3" fill="none" />
      <ellipse cx="0" cy="-42" rx="23" ry="10" fill="#14100e" opacity="0.6" filter="url(#tv-soft)" /><ellipse cx="9" cy="-58" rx="17" ry="8" fill="#14100e" opacity="0.45" filter="url(#tv-soft)" />
    {:else if k === 'temple'}
      <path d="M-46 22 Q0 10 46 22 Z" fill="#3b2c15" opacity="0.6" />
      <path d="M-27 15 L-3 -27 L2 -27 L27 15 Z" fill="#66563a" stroke="#120c05" stroke-width="1.4" stroke-linejoin="round" />
      <path d="M2 -27 L27 15 L7 15 Z" fill="#2e2412" />
      <path d="M-7 -20 H4 M-12 -11 H8 M-17 -2 H13 M-22 7 H19 M-3 -20 V-11 M-7 -11 V-2 M0 -11 V-2 M-11 -2 V7 M-3 -2 V7" stroke="#120c05" stroke-width="0.7" />
      <path d="M-6 15 V6 Q-3 3 0 6 V15 Z" fill="#070502" />
    {:else if k === 'glacier'}
      <path d="M-50 22 L-37 -2 L-27 -25 L-17 -6 L-8 3 L2 -16 L10 -35 L20 -14 L33 0 L50 22 Z" fill="#56646a" stroke="#0c1113" stroke-width="1.5" stroke-linejoin="round" />
      <path d="M10 -35 L20 -14 L33 0 L50 22 H20 L22 4 L13 -10 Z M-27 -25 L-17 -6 L-8 3 L-12 22 H-24 L-19 6 Z" fill="#1f2a31" />
      <path d="M10 -35 L2 -16 L-3 -6 L4 -9 L8 -2 L13 -10 Z M-27 -25 L-37 -2 L-29 -7 L-24 -1 L-22 -8 Z" fill="#aab7ba" />
    {:else if k === 'cavemouth'}
      <path d="M-47 24 Q-46 2 -34 -14 Q-20 -31 2 -31 Q26 -29 37 -8 Q45 6 47 24 Z" fill="#2d2822" stroke="#0a0806" stroke-width="1.5" />
      <path d="M-19 24 Q-20 -4 -4 -11 Q14 -11 19 24 Z" fill="#040303" />
      <path d="M-13 -5 L-9 5 L-6 -9 M4 -11 L7 1 L10 -7" fill="#2d2822" stroke="#0a0806" stroke-width="0.8" />
      <path d="M12 -29 Q28 -12 31 23 M22 -24 Q37 -8 39 23 M30 -16 Q43 2 44 23" stroke="#0a0806" stroke-width="1" fill="none" /><path d="M-38 0 Q-28 -20 -10 -27" stroke="#75695a" stroke-width="1.1" fill="none" />
    {:else if k === 'thunderpeak'}
      <path d="M-41 24 L-26 2 L-13 -12 L0 -32 L12 -13 L24 1 L41 24 Z" fill="#363642" stroke="#0a0a0f" stroke-width="1.5" stroke-linejoin="round" />
      <path d="M0 -32 L12 -13 L24 1 L41 24 H9 L12 6 L4 -8 Z" fill="#14141c" /><path d="M-3 -22 L-15 -7 M-8 -9 L-24 8 M-6 2 L-20 18" stroke="#73758a" stroke-width="0.9" />
      <path d="M-34 -31 Q-37 -43 -20 -43 Q-12 -53 2 -48 Q16 -54 24 -43 Q38 -42 34 -31 Q0 -37 -34 -31 Z" fill="#191a23" opacity="0.94" />
      <path d="M6 -33 L0 -18 L6 -18 L-2 -1" stroke="#c39a42" stroke-width="1.7" fill="none" stroke-linejoin="round" />
    {:else if k === 'spire'}
      <path d="M-10 24 L-5 -36 L2 -50 L8 -34 L11 24 Z M-27 24 L-21 -14 L-14 24 Z M15 24 L22 -20 L29 24 Z" fill="#4a3f60" stroke="#110c17" stroke-width="1.3" stroke-linejoin="round" />
      <path d="M2 -50 L8 -34 L11 24 H3 Z M-21 -14 L-19 24 H-14 Z M22 -20 L23 24 H29 Z" fill="#1f192d" /><path d="M-3 -34 L-7 20 M-21.6 -6 L-25 20" stroke="#a592c2" stroke-width="1" />
      <circle cx="1" cy="-38" r="11" fill="#8f7bb0" opacity="0.22" filter="url(#tv-soft)" />
    {:else if k === 'bigshroom'}
      <path d="M-6 26 Q-4 8 -5 -6 H4 Q4 8 8 26 Z" fill="#5f5646" stroke="#0e0b07" stroke-width="1.2" /><path d="M1 -5 Q1 10 4 26 M3 -5 Q4 10 6 26" stroke="#0e0b07" stroke-width="0.8" fill="none" />
      <path d="M-34 -2 Q-31 -26 -3 -31 Q28 -30 34 -3 Q16 -11 0 -8 Q-20 -10 -34 -2 Z" fill="#382a37" stroke="#0e090d" stroke-width="1.4" />
      <path d="M8 -29 Q22 -20 24 -8 M16 -27 Q30 -17 31 -5 M1 -30 Q12 -22 15 -10" stroke="#0e090d" stroke-width="0.9" fill="none" />
      <circle cx="-15" cy="-17" r="3" fill="#7f875a" /><circle cx="-3" cy="-23" r="2" fill="#7f875a" /><circle cx="-24" cy="-9" r="1.8" fill="#7f875a" />
      <circle cx="0" cy="-14" r="28" fill="#7f8c52" opacity="0.1" filter="url(#tv-soft)" />
    {:else if k === 'lighthouse'}
      <path d="M-31 26 L-22 17 L-12 18 L-6 14 L7 15 L16 18 L22 16 L31 26 Z" fill="#282723" stroke="#080807" stroke-width="1.2" />
      <path d="M-7 15 L-4 -22 H4 L7 15 Z" fill="#6b6353" stroke="#0d0a07" stroke-width="1.2" /><path d="M1 -22 L3 15 H7 L4 -22 Z" fill="#2a251d" />
      <path d="M-6 5 H6.3 M-5 -7 H5.2" stroke="#4b2318" stroke-width="3" /><path d="M-5 -30 H5 V-22 H-5 Z" fill="#c4963c" stroke="#0d0a07" stroke-width="1" />
      <path d="M-7 -30 L0 -38 L7 -30 Z" fill="#30180f" stroke="#0d0a07" stroke-width="1" /><circle cx="0" cy="-26" r="17" fill="#d8a94a" opacity="0.2" filter="url(#tv-soft)" />
    {:else if k === 'fog'}
      <ellipse rx="26" ry="8" fill="#86837c" opacity="0.4" filter="url(#tv-soft)" />
      <path d="M-18 0 q6 -4 12 0 t12 0 t12 0" stroke="#2a2829" stroke-width="0.9" fill="none" opacity="0.5" />
    {/if}
{/snippet}
