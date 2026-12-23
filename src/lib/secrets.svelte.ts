// v0.35.7: the classes that are on no list. Until a hero has found one (characters.secrets), the game does not say what it is: its crest is not on the
// tree, its skills and answers are not sent (hidden_from_me on the server), and the lists of classes leave it out.
import { CLASS_ORDER, HIDDEN_CLASSES } from './classinfo';
import { game } from './game.svelte';
import { supabase } from './supabase';
import type { ClassId } from './types';

/** Is this one of the classes nobody talks about? */
export const isSecret = (cls: string | null | undefined): boolean => !!cls && HIDDEN_CLASSES.includes(cls as ClassId);
/** May the game speak about this class with this hero? Always true for the classes everybody knows. */
export const knows = (cls: string | null | undefined) => !isSecret(cls) || game.me?.character.class === cls || !!game.me?.character.secrets?.includes(cls ?? '');
/** The classes a hero can read about: the open ones, then the hidden ones they have found. */
export const knownClasses = (): ClassId[] => [...CLASS_ORDER, ...HIDDEN_CLASSES.filter(knows)];

const key = (cls: string) => `tv-secret-${game.me?.character.id}-${cls}`;
let seen = $state(0);
/** A class this hero has found and not yet looked at on the tree. */
export function freshSecret(): ClassId | null {
  void seen;
  const c = game.me?.character;
  return ((c?.secrets ?? []) as ClassId[]).filter(isSecret).find((s) => c?.class !== s && !said.has(key(s)) && !stored(key(s))) ?? null;
}
export function sawSecret(cls: string) {
  said.add(key(cls));
  try { localStorage.setItem(key(cls), '1'); } catch { /* a browser that keeps nothing: said once a visit */ }
  seen++;
}
const said = new Set<string>();
function stored(k: string) {
  try { return !!localStorage.getItem(k); } catch { return false; }
}
/** The crest the skill tree should show next time it opens (SecretFound.svelte sets it, SkillTree.svelte takes it). */
export const crest = $state<{ show: string | null }>({ show: null });

/** How many classes are on no list, and which of them somebody has found: the guide shows it to everybody (secret_board). */
export interface SecretBoard { n: number; found: { id: string; class: string; name: string; at: string }[] }
export const board = $state<{ data: SecretBoard | null }>({ data: null });
let asking = false;
export async function loadSecretBoard() {
  if (asking) return;
  asking = true;
  const { data } = await supabase.rpc('secret_board');
  if (data) board.data = data as SecretBoard;
  asking = false;
}
