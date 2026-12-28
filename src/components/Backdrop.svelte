<script lang="ts">
  // The painting behind the start page and the name of a new hero, darkened so that the words on it stay readable.
  // v0.42.4: it is imported by itself. Through art.ts the start page carried the names of all the pictures of the game.
  import painting from '../assets/art/login.webp';
  let loaded = $state(false);
</script>

<div class="back" class:loaded aria-hidden="true"><img src={painting} alt="" decoding="async" onload={() => (loaded = true)} /></div>

<style>
  .back { position: fixed; inset: 0; z-index: 0; overflow: hidden; pointer-events: none; opacity: 0; transition: opacity 0.4s; }
  .loaded { opacity: 1; }
  img { display: block; width: 100%; height: 100%; object-fit: cover; }
  .back::after { content: ''; position: absolute; inset: 0; background: linear-gradient(rgba(20, 18, 15, 0.35), rgba(20, 18, 15, 0.8)); }
  /* Tall screens (phones): the whole picture across the top, fading into the page, never cropped at the sides. */
  @media (max-aspect-ratio: 1/1) {
    img { height: auto; }
    .back::after { background: linear-gradient(rgba(20, 18, 15, 0.2), rgba(20, 18, 15, 0.45) 40vw, var(--bg) 56.25vw); }
  }
</style>
