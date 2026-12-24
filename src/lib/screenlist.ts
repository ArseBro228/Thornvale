// v0.40.1: where lazy.ts finds the list of screens. main.ts puts it here (see screens.ts for why nobody else imports that list).
export interface Screen {
  get: () => Promise<{ default: unknown }>;
  /** English, for the report about a crash. */
  name: string;
  /** Shown as a window while it is on its way, and when it does not come. */
  window?: boolean;
  /** It opens by itself (a trade offer, a duel): nothing is shown while its file is on the way. */
  quiet?: boolean;
}
export const screens: { list: Record<string, Screen> | null } = { list: null };
