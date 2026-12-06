import { createClient, type SupabaseClient } from '@supabase/supabase-js';

const url = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const key = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined;

export const configured = Boolean(url && key);

// When the env vars are missing we still export a client object so imports
// work; the app shows a setup screen instead of using it.
export const supabase: SupabaseClient = createClient(
  url || 'http://localhost:54321',
  key || 'missing-anon-key',
  { auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true } },
);
