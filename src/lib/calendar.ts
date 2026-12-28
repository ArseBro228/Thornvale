// A calendar file (iCalendar, RFC 5545) for something that happens every week at the same hour in Kyiv, made on the device: the King's Night.
// The hour is written as Kyiv's own, with the rules of its clock, so that it stays right when the clocks change here or there.
// Free of Svelte so tests can import it. No text here is for players (the title and the words come with the call): i18n:skip

const two = (n: number) => String(n).padStart(2, '0');
/** 20260321T180000Z */
const utc = (t: Date) => `${t.getUTCFullYear()}${two(t.getUTCMonth() + 1)}${two(t.getUTCDate())}T${two(t.getUTCHours())}${two(t.getUTCMinutes())}${two(t.getUTCSeconds())}Z`;
/** The last Sunday of a month (1-12), 01:00 in Greenwich: then all of Europe changes its clocks. */
function change(year: number, month: number): number {
  const last = new Date(Date.UTC(year, month, 0, 1));
  return last.getTime() - last.getUTCDay() * 86400_000;
}
/** Kyiv's clock at a moment: 20260321T200000. */
export function kyivClock(t: Date): string {
  const y = t.getUTCFullYear(), summer = t.getTime() >= change(y, 3) && t.getTime() < change(y, 10);
  return utc(new Date(t.getTime() + (summer ? 3 : 2) * 3600_000)).slice(0, -1);
}
const text = (s: string) => s.replace(/[\\;,]/g, (c) => `\\${c}`).replace(/\r?\n/g, '\\n');
/** No line may be longer than 75 bytes; what goes on in the next line begins with a space. */
function fold(line: string): string {
  const size = new TextEncoder(), out: string[] = [];
  let cur = '', n = 0;
  for (const ch of line) {
    const b = size.encode(ch).length;
    if (n + b > (out.length ? 74 : 75)) { out.push(cur); cur = ''; n = 0; }
    cur += ch; n += b;
  }
  return [...out, cur].join('\r\n ');
}

export interface Weekly { uid: string; starts: Date; ends: Date; title: string; about: string; url?: string; /** minutes before it at which the calendar speaks up */ warn: number }
export function weeklyEvent(e: Weekly, made = new Date()): string {
  return [
    'BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//Thornvale//Kings Night//EN', 'CALSCALE:GREGORIAN', 'METHOD:PUBLISH',
    'BEGIN:VTIMEZONE', 'TZID:Europe/Kyiv',
    'BEGIN:DAYLIGHT', 'TZOFFSETFROM:+0200', 'TZOFFSETTO:+0300', 'TZNAME:EEST', 'DTSTART:19960331T030000', 'RRULE:FREQ=YEARLY;BYMONTH=3;BYDAY=-1SU', 'END:DAYLIGHT',
    'BEGIN:STANDARD', 'TZOFFSETFROM:+0300', 'TZOFFSETTO:+0200', 'TZNAME:EET', 'DTSTART:19961027T040000', 'RRULE:FREQ=YEARLY;BYMONTH=10;BYDAY=-1SU', 'END:STANDARD',
    'END:VTIMEZONE',
    'BEGIN:VEVENT', `UID:${e.uid}`, `DTSTAMP:${utc(made)}`, `DTSTART;TZID=Europe/Kyiv:${kyivClock(e.starts)}`, `DTEND;TZID=Europe/Kyiv:${kyivClock(e.ends)}`, 'RRULE:FREQ=WEEKLY',
    `SUMMARY:${text(e.title)}`, `DESCRIPTION:${text(e.about)}`, ...(e.url ? [`URL:${e.url}`] : []),
    'BEGIN:VALARM', 'ACTION:DISPLAY', `DESCRIPTION:${text(e.title)}`, `TRIGGER:-PT${e.warn}M`, 'END:VALARM',
    'END:VEVENT', 'END:VCALENDAR', '',
  ].map(fold).join('\r\n');
}
