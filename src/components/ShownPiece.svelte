<script lang="ts">
  // v0.43.0: a piece somebody showed in the chat (0340): the picture of the moment it was shown, beside what you wear yourself.
  import { game } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { show } from '../lib/showpiece.svelte';
  import ItemDetails from './ItemDetails.svelte';
  import Window from './Window.svelte';

  const s = $derived(show.card!);
  const close = () => (show.card = null);
  // "Where it comes from" opens the guide: this window makes room for it.
  $effect(() => { if (game.guideOpen) close(); });
</script>

<Window title={__t('Shown by {0}', [s.author])} onclose={close} width={460}>
  <ItemDetails entry={s.item} compare={s.author !== game.me?.character.name} />
  <p class="small muted">This is how it was at the moment it was shown.</p>
</Window>
