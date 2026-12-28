// v0.42.0: words on a colour somebody chose, such as the banner of a guild: black or white, whichever is easier to read (at least 4.5:1, WCAG AA).
const lin = (hex: string) => { const c = parseInt(hex, 16) / 255; return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; };

export function inkOn(color: string | null | undefined): '#000' | '#fff' {
  const m = /^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i.exec(color ?? '');
  if (!m) return '#000';   // no colour: the tag is gold
  const light = 0.2126 * lin(m[1]) + 0.7152 * lin(m[2]) + 0.0722 * lin(m[3]);
  return (light + 0.05) ** 2 >= 1.05 * 0.05 ? '#000' : '#fff';
}

/** A guild's colours for `style`: --gc is the ground of its tag, --gi the words on it. */
export const guildColors = (color: string | null | undefined) => (color ? `--gc:${color};--gi:${inkOn(color)}` : '');
