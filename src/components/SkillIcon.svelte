<script lang="ts">
  // v0.6.9: a skill's little illustration: a filled glyph on a gradient by damage type,
  // with a gold rim for path (subclass) and tome skills.
  import { SKILL_COLORS, SKILL_GLYPHS, skillGlyph } from '../lib/icons';
  import type { Skill } from '../lib/types';

  let { skill, size = 36, dim = false }: { skill: Pick<Skill, 'name' | 'kind'> & Partial<Skill>; size?: number; dim?: boolean } = $props();
  const uid = $props.id();
  const glyph = $derived(skillGlyph(skill as Parameters<typeof skillGlyph>[0]));
  const colors = $derived(SKILL_COLORS[skill.kind === 'support' ? 'support' : (skill.dmg_type ?? 'physical')]);
  const special = $derived(skill.scope === 'subclass' || !!skill.tome);
</script>

<svg viewBox="0 0 40 40" width={size} height={size} class="sk" class:dim aria-hidden="true">
  <defs>
    <radialGradient id="g{uid}" cx="35%" cy="28%" r="80%">
      <stop offset="0" stop-color={colors[1]} />
      <stop offset="1" stop-color={colors[0]} />
    </radialGradient>
  </defs>
  <rect x="1" y="1" width="38" height="38" rx="9" fill="url(#g{uid})" stroke={special ? '#e8c66a' : 'rgba(0,0,0,0.55)'} stroke-width={special ? 2 : 1} />
  <path d="M5 6 Q20 0 35 6 L35 14 Q20 9 5 14 Z" fill="rgba(255,255,255,0.10)" />
  <g transform="translate(4 4)">
    <path d={SKILL_GLYPHS[glyph]} fill="rgba(0,0,0,0.45)" transform="translate(1 1.4)" fill-rule="evenodd" />
    <path d={SKILL_GLYPHS[glyph]} fill="#fff8e6" fill-rule="evenodd" />
  </g>
</svg>

<style>
  .sk { flex: none; display: block; border-radius: 9px; }
  .dim { filter: grayscale(0.85) brightness(0.7); }
</style>
