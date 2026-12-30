// v0.44.3: what admin_dashboard() answers.
import type { ClassId } from './types';

export interface Dash {
  heroes: number; online: number; today: number; new_week: number;
  /** Waiting: support lines, open chat reports, errors reported in the last day. */
  support: number; reports: number; errors: number;
  /** The database in bytes, and where it starts to be worth a word. */
  size: number; size_warn: number;
  /** Parts of the server's clock that are late or failing. */
  trouble: string[];
  designs: number;
  newest: { id: string; name: string; class: ClassId | null; level: number; created_at: string }[];
  recent: { id: number; admin_name: string; target_name: string | null; action: string; detail: string; created_at: string }[];
}
