// Every item of the game, for the admin panel (the "Give item" picker and the Free Forge). It is some 3.6 MB, so it is
// read only when one of the two is opened, and the device keeps it until the items change (v0.42.9).
import { keptRows } from './contentcache';
import { supabase } from './supabase';
import type { ItemTemplate } from './types';
import { allRows } from './worldtables';

let rows = $state.raw<ItemTemplate[]>([]);
let asked = false;

export const adminItems = {
  /** Sorted by level, then name. Designs of the Free Forge are left out: they are given from the forge. */
  get list() { return rows; },
};

export async function loadAdminItems() {
  if (asked) return;
  asked = true;
  const got = await keptRows<ItemTemplate>('admin_items', 'item_templates', (en) => allRows<ItemTemplate>(supabase, { table: 'item_templates', order: ['id'] }, en));
  if (!got) { asked = false; return; }   // the next visit tries again
  rows = got.filter((t) => !t.id.startsWith('forge~')).sort((a, b) => a.min_level - b.min_level || a.name.localeCompare(b.name));
}
