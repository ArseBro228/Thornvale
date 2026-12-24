// v0.30.0: the game's own Yes/No, notice and number windows, in place of the browser's confirm(), alert()
// and prompt(). A browser lets a player tick "Don't let this page create more dialogs" (or blocks them
// outright); after that its confirm() answers No at once without showing anything, so buttons that asked
// first (raise a settlement, hire, buy, dismantle...) silently did nothing. These windows are drawn by the
// game and cannot be blocked. Keep the names confirm / alert / prompt: the i18n preprocessor translates
// the text passed to calls with these names.

export interface Ask {
  id: number;
  kind: 'confirm' | 'alert' | 'prompt';
  text: string;
  value: string;
  /** a prompt for a word: the phone shows letters, not digits */
  letters?: boolean;
  /** v0.40.3: the word on the button that goes on ("Abandon"), instead of Yes. */
  yes?: string;
  /** v0.40.3: something is lost for good: No is the answer that has the focus, so Enter does not go on. */
  danger?: boolean;
  done: (v: string | boolean | null) => void;
}

export const asks = $state<{ list: Ask[] }>({ list: [] });
let seq = 0;

function open(kind: Ask['kind'], text: string, value = '', how: Pick<Ask, 'yes' | 'danger' | 'letters'> = {}): Promise<string | boolean | null> {
  return new Promise((resolve) => {
    const id = ++seq;
    asks.list = [...asks.list, {
      id, kind, text: String(text ?? ''), value, ...how,
      done: (v) => {
        asks.list = asks.list.filter((a) => a.id !== id);
        resolve(v);
      },
    }];
  });
}

/** Yes/No window. Resolves true for Yes, false for No, Escape or a tap outside. `yes` names the deed on the button; `danger` is for what cannot be taken back. */
export const confirm = (text: string, how?: Pick<Ask, 'yes' | 'danger'>) => open('confirm', text, '', how) as Promise<boolean>;
/** A notice with one OK button. */
export const alert = async (text: string) => { await open('alert', text); };
/** Asks for a line of text: a number, or a word with `letters`. Resolves null on Cancel, like the browser's prompt(). */
export const prompt = (text: string, value = '', letters = false) => open('prompt', text, value, { letters }) as Promise<string | null>;
