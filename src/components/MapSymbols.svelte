<script lang="ts">
  // The little drawings of the world map's terrain (trees, reeds, hills, peaks, landmarks), each drawn once around 0,0.
  // v0.34.1: they are never shown from here: their markup is read once and stamped onto the map's tiles
  // (lib/maptiles.ts). Where each one stands is worked out in lib/mapterrain.ts.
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
      <ellipse cx="2" cy="7" rx="7" ry="2.5" fill="#493d2e" opacity="0.25" />
      <path d="M0 7 V1" stroke="#514437" stroke-width="2" />
      <circle cy="-2" r="6.5" fill="#5e644b" stroke="#454a36" stroke-width="1.2" />
      <circle cx="-2" cy="-4" r="2.5" fill="#757b5f" opacity="0.7" />
    {:else if k === 'trees'}
      <ellipse cx="1" cy="9" rx="14" ry="3" fill="#493d2e" opacity="0.25" />
      {#each [[-7, 1, 6], [6, 2, 6.5], [0, -4, 7]] as [x, y, r] (x)}
        <circle cx={x} cy={y} r={r} fill="#596147" stroke="#434834" stroke-width="1.2" />
        <circle cx={x - 2} cy={y - 2} r={r * 0.4} fill="#757b5f" opacity="0.7" />
      {/each}
    {:else if k === 'field'}
      <g transform="rotate(-14)">
        <rect x="-11" y="-6" width="22" height="12" fill="#857653" stroke="#4f4430" stroke-width="1" opacity="0.7" />
        <path d="M-9 -2 H9 M-9 2 H9" stroke="#5c5038" stroke-width="0.8" />
      </g>
    {:else if k === 'pool'}
      <ellipse rx="13" ry="6" fill="#737f7d" stroke="#566160" stroke-width="1.3" opacity="0.85" />
      <path d="M-6 -1 h6" stroke="#959d99" stroke-width="1" />
    {:else if k === 'reeds'}
      <path d="M-5 6 Q-6 -2 -8 -7 M0 6 V-9 M5 6 Q6 -1 8 -6 M-9 6 H9" stroke="#5b624f" stroke-width="1.4" fill="none" stroke-linecap="round" />
      <ellipse cy="-9" rx="1.4" ry="3" fill="#635443" />
    {:else if k === 'hill'}
      <path d="M-16 6 Q-4 -12 14 6 Z" fill="#89856b" stroke="#5e5945" stroke-width="1.3" />
      <path d="M-2 -3 Q4 -1 9 5" stroke="#6e6952" stroke-width="1" fill="none" />
    {:else if k === 'thorn'}
      <path d="M0 8 V-6 M0 -1 L-6 -7 M0 -3 L6 -9 M0 2 L5 -2 M-3 -4 l-2 -1 M3 -6 l2 -1" stroke="#4c4337" stroke-width="1.5" fill="none" stroke-linecap="round" />
    {:else if k === 'dune'}
      <path d="M-14 4 Q-4 -5 8 4 M-4 9 Q6 2 15 9" stroke="#6c5748" stroke-width="1.5" fill="none" />
    {:else if k === 'stump'}
      <path d="M0 7 V-5 M0 -1 L-4 -5 M0 -3 L3 -7" stroke="#42362c" stroke-width="1.8" fill="none" stroke-linecap="round" />
      <ellipse cx="0" cy="7.5" rx="6" ry="1.8" fill="#524439" opacity="0.4" />
      <circle cx="-7" cy="4" r="1" fill="#8e6959" opacity="0.8" />
    {:else if k === 'dead'}
      <path d="M0 9 V-4 M0 -1 L-6 -8 M0 -4 L5 -10 M-3 -5 L-7 -6 M3 -7 L7 -6 M0 3 L5 -1" stroke="#4f464b" stroke-width="1.5" fill="none" stroke-linecap="round" />
      <ellipse cx="1" cy="9" rx="7" ry="2" fill="#493d2e" opacity="0.2" />
    {:else if k === 'crack'}
      <path d="M-12 -2 L-4 2 L1 -3 L8 3 L13 0 M1 -3 L3 -8" stroke="#5f5558" stroke-width="1.1" fill="none" />
    {:else if k === 'peak' || k === 'snowpeak'}
      <polygon points="-17,10 0,-15 17,10" fill="#9a9081" stroke="#54493c" stroke-width="1.3" stroke-linejoin="round" />
      <polygon points="0,-15 17,10 3,10" fill="#7a6f61" />
      {#if k === 'snowpeak'}<polygon points="-5,-7.5 0,-15 5,-7.5 2,-9 0,-7 -2,-9" fill="#c2b9ab" />{/if}
    {:else if k === 'mushroom'}
      <path d="M-1.5 8 V0 M1.5 8 V0" stroke="#b7ae9c" stroke-width="2" />
      <path d="M-9 1 Q0 -12 9 1 Z" fill="#7c687e" stroke="#4d414a" stroke-width="1.2" />
      <circle cx="-3" cy="-3" r="1.3" fill="#adb38d" /><circle cx="3" cy="-1.5" r="1" fill="#adb38d" />
    {:else if k === 'darktree'}
      <ellipse cx="1" cy="9" rx="9" ry="2.5" fill="#39332a" opacity="0.3" />
      <path d="M0 9 V2" stroke="#41392f" stroke-width="2" />
      <polygon points="0,-12 -8,3 8,3" fill="#4a4f3f" stroke="#3b3d30" stroke-width="1.2" />
      <polygon points="0,-16 -6,-4 6,-4" fill="#505543" stroke="#3b3d30" stroke-width="1" />
    {:else if k === 'web'}
      <path d="M-9 -9 L9 9 M9 -9 L-9 9 M0 -11 V11 M-11 0 H11" stroke="#bfb7a9" stroke-width="0.7" opacity="0.8" />
      <circle r="4" fill="none" stroke="#bfb7a9" stroke-width="0.7" opacity="0.8" /><circle r="8" fill="none" stroke="#bfb7a9" stroke-width="0.7" opacity="0.7" />
    {:else if k === 'wave'}
      <path d="M-12 2 q3 -4 6 0 t6 0 t6 0 t6 0" stroke="#4d5b5e" stroke-width="1.5" fill="none" stroke-linecap="round" />
    {:else if k === 'rock'}
      <path d="M-7 5 L-4 -3 L2 -5 L7 4 Z" fill="#6b665e" stroke="#4a443c" stroke-width="1.2" />
      <path d="M-11 7 q4 -2 8 0 t8 0 t8 0" stroke="#bbbeb9" stroke-width="1" fill="none" opacity="0.8" />
    {:else if k === 'ship'}
      <path d="M-11 3 H11 L7 8 H-7 Z" fill="#635242" stroke="#493b2e" stroke-width="1.2" />
      <path d="M0 3 V-13" stroke="#493b2e" stroke-width="1.3" />
      <path d="M1 -12 Q9 -6 1 0 Z" fill="#bdb3a1" stroke="#655b4d" stroke-width="0.8" />
    {:else if k === 'vent'}
      <polygon points="-10,7 -3,-5 3,-5 10,7" fill="#4a3e37" stroke="#392f27" stroke-width="1.2" />
      <path d="M-3 -5 Q0 -2 3 -5" fill="#d28148" stroke="#a64e33" stroke-width="1" />
      <path d="M0 -6 q-3 -5 0 -9 q3 -4 0 -8" stroke="#6a625a" stroke-width="2" fill="none" opacity="0.5" />
    {:else if k === 'lavacrack'}
      <path d="M-12 -1 L-5 2 L0 -2 L6 3 L12 0" stroke="#49352b" stroke-width="3.5" fill="none" stroke-linecap="round" />
      <path d="M-12 -1 L-5 2 L0 -2 L6 3 L12 0" stroke="#d0763f" stroke-width="1.6" fill="none" stroke-linecap="round" />
    {:else if k === 'smoke'}
      <ellipse rx="14" ry="6" fill="#5e5751" opacity="0.4" filter="url(#tv-soft)" />
    {:else if k === 'blackrock'}
      <polygon points="-8,6 -6,-4 1,-8 8,-2 7,6" fill="#423b35" stroke="#342c25" stroke-width="1" />
      <path d="M-2 -6 L1 -1" stroke="#6a625b" stroke-width="1" />
    {:else if k === 'sanddune'}
      <path d="M-15 5 Q-3 -6 13 5 Z" fill="#c1a873" stroke="#7b6a50" stroke-width="1.1" />
      <path d="M-3 -1 Q5 1 11 4" stroke="#89775c" stroke-width="0.9" fill="none" />
    {:else if k === 'pillar'}
      <rect x="-3.5" y="-10" width="7" height="17" fill="#a69982" stroke="#6b5d49" stroke-width="1.1" />
      <rect x="-5.5" y="-12" width="11" height="3" fill="#9c8e76" stroke="#6b5d49" stroke-width="1" />
      <path d="M-10 8 Q0 3 10 8" fill="#c1a873" stroke="#7b6a50" stroke-width="1" />
    {:else if k === 'bones'}
      <path d="M-8 2 Q0 -6 8 2 M-5 -1 v4 M-1 -3 v4 M3 -2 v4" stroke="#beb5a5" stroke-width="1.4" fill="none" stroke-linecap="round" />
    {:else if k === 'palm'}
      <path d="M0 8 Q2 0 0 -8" stroke="#635242" stroke-width="1.8" fill="none" />
      <path d="M0 -8 Q-7 -10 -10 -5 M0 -8 Q7 -10 10 -5 M0 -8 Q-4 -14 -8 -13 M0 -8 Q4 -14 8 -13" stroke="#596147" stroke-width="1.8" fill="none" stroke-linecap="round" />
    {:else if k === 'icepeak'}
      <polygon points="-15,9 0,-14 15,9" fill="#b9bdbc" stroke="#606769" stroke-width="1.3" stroke-linejoin="round" />
      <polygon points="0,-14 15,9 4,9" fill="#98a1a3" />
    {:else if k === 'snowpine'}
      <path d="M0 9 V4" stroke="#493f34" stroke-width="2" />
      <polygon points="0,-12 -8,5 8,5" fill="#51584e" stroke="#3e433a" stroke-width="1" />
      <polygon points="0,-12 -4,-4 4,-4" fill="#c1c1be" /><path d="M-7 3 h14" stroke="#c1c1be" stroke-width="1.5" />
    {:else if k === 'icecrack'}
      <path d="M-12 0 L-4 -3 L2 2 L10 -1 M2 2 L4 7" stroke="#768083" stroke-width="1.2" fill="none" />
    {:else if k === 'cave'}
      <path d="M-14 8 Q-12 -10 0 -11 Q12 -10 14 8 Z" fill="#7b7267" stroke="#4b4339" stroke-width="1.3" />
      <path d="M-6 8 Q-6 -3 0 -3 Q6 -3 6 8 Z" fill="#373028" />
    {:else if k === 'boulder'}
      <path d="M-8 6 Q-10 -2 -3 -6 Q5 -8 8 -1 Q10 6 2 7 Z" fill="#847b70" stroke="#534a40" stroke-width="1.2" />
      <path d="M-3 -3 Q1 -5 4 -2" stroke="#9f9589" stroke-width="1" fill="none" />
    {:else if k === 'stalag'}
      <polygon points="-7,8 -5,-6 -3,8" fill="#7d7469" stroke="#534a40" stroke-width="1" />
      <polygon points="-1,8 2,-10 5,8" fill="#8a8075" stroke="#534a40" stroke-width="1" />
      <polygon points="6,8 8,-2 10,8" fill="#7d7469" stroke="#534a40" stroke-width="1" />
    {:else if k === 'darkpeak'}
      <polygon points="-17,10 0,-15 17,10" fill="#787475" stroke="#454042" stroke-width="1.3" stroke-linejoin="round" />
      <polygon points="0,-15 17,10 3,10" fill="#5f5b5f" />
    {:else if k === 'stormcloud'}
      <ellipse cx="0" cy="-4" rx="16" ry="7" fill="#666367" opacity="0.75" />
      <ellipse cx="-7" cy="-7" rx="8" ry="6" fill="#726e72" opacity="0.8" />
      <path d="M2 1 L-2 8 L2 8 L-1 15" stroke="#c9a14a" stroke-width="1.8" fill="none" stroke-linejoin="round" />
    {:else if k === 'crystal'}
      <polygon points="-6,8 -4,-6 -1,-10 1,8" fill="#a796b0" stroke="#594c5e" stroke-width="1" />
      <polygon points="1,8 3,-13 7,-6 7,8" fill="#92a5a8" stroke="#4d5a5d" stroke-width="1" />
      <polygon points="-11,8 -9,-1 -6,8" fill="#b6a4c0" stroke="#594c5e" stroke-width="0.8" />
    {:else if k === 'shard'}
      <polygon points="-2,6 0,-7 3,6" fill="#b2a4b8" stroke="#594c5e" stroke-width="0.9" />
    {:else if k === 'volcano'}
      <ellipse cx="0" cy="30" rx="58" ry="8" fill="#40332b" opacity="0.3" />
      <polygon points="-56,28 -14,-26 14,-26 56,28" fill="#5a4a40" stroke="#3d3027" stroke-width="2" stroke-linejoin="round" />
      <polygon points="0,-26 14,-26 56,28 12,28" fill="#4b3d34" />
      <path d="M-14 -26 Q0 -18 14 -26" fill="#d28148" stroke="#9f4732" stroke-width="1.5" />
      <path d="M-4 -22 L-10 -4 L-4 8 L-12 26" stroke="#d0763f" stroke-width="3" fill="none" stroke-linejoin="round" />
      <path d="M6 -22 L10 0 L18 26" stroke="#d0763f" stroke-width="2.4" fill="none" />
      <ellipse cx="0" cy="-42" rx="22" ry="10" fill="#544d46" opacity="0.55" filter="url(#tv-soft)" />
      <ellipse cx="8" cy="-58" rx="16" ry="8" fill="#544d46" opacity="0.4" filter="url(#tv-soft)" />
    {:else if k === 'temple'}
      <path d="M-44 22 Q0 6 44 22 Z" fill="#c1a873" stroke="#7b6a50" stroke-width="1.2" />
      <polygon points="-26,14 0,-28 26,14" fill="#a69982" stroke="#635644" stroke-width="1.6" stroke-linejoin="round" />
      <polygon points="0,-28 26,14 8,14" fill="#90836c" />
      <path d="M-16 -2 H16 M-21 6 H21 M-10 -12 H10" stroke="#746652" stroke-width="1" />
      <rect x="-4" y="4" width="8" height="10" fill="#493d30" />
    {:else if k === 'glacier'}
      <polygon points="-50,22 -26,-24 -6,4 10,-34 34,0 50,22" fill="#bdc1bf" stroke="#606769" stroke-width="1.8" stroke-linejoin="round" />
      <polygon points="10,-34 34,0 50,22 22,22" fill="#9fa7a9" />
      <polygon points="-26,-24 -6,4 -14,22 -30,22" fill="#adb3b3" />
    {:else if k === 'cavemouth'}
      <path d="M-46 24 Q-44 -22 -8 -30 Q30 -32 46 24 Z" fill="#7b7267" stroke="#4b4339" stroke-width="1.8" />
      <path d="M-18 24 Q-18 -8 0 -10 Q18 -8 18 24 Z" fill="#342d25" />
      <polygon points="-12,-6 -9,4 -6,-6" fill="#7b7267" /><polygon points="4,-8 7,2 10,-8" fill="#7b7267" />
    {:else if k === 'thunderpeak'}
      <polygon points="-40,24 0,-30 40,24" fill="#787475" stroke="#454042" stroke-width="1.8" stroke-linejoin="round" />
      <polygon points="0,-30 40,24 8,24" fill="#5f5b5f" />
      <ellipse cx="0" cy="-38" rx="36" ry="12" fill="#5d595e" opacity="0.85" />
      <ellipse cx="-14" cy="-44" rx="16" ry="10" fill="#6a666b" opacity="0.9" />
      <path d="M6 -28 L-2 -12 L6 -12 L-4 6" stroke="#c9a14a" stroke-width="2.6" fill="none" stroke-linejoin="round" />
    {:else if k === 'spire'}
      <polygon points="-10,24 -4,-40 4,-48 10,24" fill="#a796b0" stroke="#594c5e" stroke-width="1.6" />
      <polygon points="4,-48 10,24 2,24" fill="#8c7c94" />
      <polygon points="-26,24 -20,-12 -14,24" fill="#92a5a8" stroke="#4d5a5d" stroke-width="1.2" />
      <polygon points="16,24 22,-18 28,24" fill="#b6a4c0" stroke="#594c5e" stroke-width="1.2" />
      <circle cx="0" cy="-40" r="10" fill="#c0b0c4" opacity="0.35" filter="url(#tv-soft)" />
    {:else if k === 'bigshroom'}
      <path d="M-5 26 Q-7 0 -4 -6 H4 Q7 0 5 26 Z" fill="#b7ae9c" stroke="#655b4d" stroke-width="1.4" />
      <path d="M-34 -4 Q0 -44 34 -4 Q0 4 -34 -4 Z" fill="#7c687e" stroke="#4d414a" stroke-width="1.8" />
      <circle cx="-14" cy="-16" r="4" fill="#adb38d" /><circle cx="6" cy="-22" r="3" fill="#adb38d" /><circle cx="18" cy="-10" r="3.5" fill="#adb38d" />
      <circle cx="0" cy="-14" r="28" fill="#a2ad7b" opacity="0.12" filter="url(#tv-soft)" />
    {:else if k === 'lighthouse'}
      <path d="M-30 26 Q-20 14 -6 16 Q10 12 30 26 Z" fill="#726c63" stroke="#4a443c" stroke-width="1.4" />
      <polygon points="-7,16 -4,-22 4,-22 7,16" fill="#bdb3a1" stroke="#52473b" stroke-width="1.4" />
      <path d="M-6 6 H6 M-5 -6 H5" stroke="#95503c" stroke-width="4" />
      <rect x="-5" y="-30" width="10" height="8" fill="#d8b25e" stroke="#52473b" stroke-width="1.2" />
      <polygon points="-7,-30 0,-37 7,-30" fill="#95503c" stroke="#52473b" stroke-width="1" />
      <circle cx="0" cy="-26" r="18" fill="#e0c27a" opacity="0.25" filter="url(#tv-soft)" />
    {:else if k === 'fog'}
      <ellipse rx="26" ry="8" fill="#cac2b5" opacity="0.8" filter="url(#tv-soft)" />
      <path d="M-18 0 q6 -4 12 0 t12 0 t12 0" stroke="#817b7d" stroke-width="1.2" fill="none" opacity="0.6" />
    {/if}
{/snippet}
