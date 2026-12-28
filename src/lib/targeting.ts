// v0.25.7: whom a skill can be aimed at. A support skill for one (a heal, shield, mana or blessing that deals no
// damage and is not a party skill) can go to an ally in every kind of fight; the server checks the same rule
// (skill_for_one in migration 0189). A blessing that also strikes is one of them since 0347: its kind is 'support'.
import type { Skill } from './types';

export function forOne(s: Pick<Skill, 'kind' | 'mult' | 'party' | 'heal_pct' | 'shield_pct' | 'buff_k' | 'mana_pct'> | null | undefined): boolean {
  if (!s) return false;
  return (!(s.mult ?? 0) || s.kind === 'support') && !s.party && ((s.heal_pct ?? 0) > 0 || (s.shield_pct ?? 0) > 0 || !!s.buff_k || (s.mana_pct ?? 0) > 0);
}

/** An ally a support skill can be aimed at in a solo or party fight: a party member ('a') or a companion/summon ('p'). */
export type HelpAim = { k: 'a'; id: string; name: string } | { k: 'p'; i: number; name: string };

/** The action suffix for a skill aimed at an ally, or '' when it goes to yourself. Companions only take healing. */
export function helpSuffix(s: Skill, aim: HelpAim | null): string {
  if (!aim || !forOne(s)) return '';
  if (aim.k === 'p') return (s.heal_pct ?? 0) > 0 ? `@p:${aim.i}` : '';
  return `@a:${aim.id}`;
}
