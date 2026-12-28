<script lang="ts">
  // v0.42.0: the start page, for somebody who has no login on this device (main.ts decides). It knows nothing of the game: the files of the
  // game come while it is read (index.html, tvFiles), and `enter` puts the game in its place once somebody is in.
  import { onMount } from 'svelte';
  import AskWindow from './components/AskWindow.svelte';
  import Login from './components/Login.svelte';
  import Toasts from './components/Toasts.svelte';
  import { i18n, leaveGate } from './lib/i18n/index.svelte';
  import { onKept } from './lib/login.svelte';
  import { supabase } from './lib/supabase';

  let { enter }: { enter: () => unknown } = $props();
  let going = $state(false);
  function go() {
    if (going) return;
    going = true;
    leaveGate();
    enter();
  }
  onKept(go);   // logged in from another tab meanwhile
  onMount(() => {
    const { data } = supabase.auth.onAuthStateChange((_, session) => { if (session) go(); });
    return () => data.subscription.unsubscribe();
  });
</script>

{#if going}
  <p class="lanterns muted">Lighting the lanterns…</p>
{:else}
  <!-- Another language: every word is read anew. -->
  {#key i18n.turn}<Login />{/key}
{/if}
{#key i18n.turn}<AskWindow />{/key}
<Toasts />
