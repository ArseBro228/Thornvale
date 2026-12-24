// v0.39.8: the game's loader (see loadinto.ts), and what each screen could not load (shown by components/LoadLine.svelte).
import { supabase } from './supabase';
import { errText } from './logtext.svelte';
import { makeLoader, type Why } from './loadinto';

/** By the name of the server's function (or the key given to loadInto). */
export const trouble = $state<Record<string, { why: Why; text: string } | null>>({});

export const loadInto = makeLoader(
  (fn, args) => supabase.rpc(fn, args),
  (key, why, error) => { if (why || trouble[key]) trouble[key] = why && { why, text: why === 'no' ? errText(error) : '' }; },
);
