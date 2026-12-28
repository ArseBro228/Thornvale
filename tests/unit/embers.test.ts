// The Day's Embers and the King's Night, the part that is worked out on the device: what the sign and the panel show when the server's last
// answer is a little old, what comes later, and the calendar file. The server's part is in tests/db/embers.test.mjs and king_night.test.mjs.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { emberView, type Embers } from '../../src/lib/embers.ts';
import { DEEDS, laterOn, leviathanAt } from '../../src/lib/deeds.ts';
import { kyivClock, weeklyEvent } from '../../src/lib/calendar.ts';

const at = (s: string) => Date.parse(s);
/** Thursday, two deeds done, Monday and Wednesday lit. Midnight in Kyiv is 22:00 in Greenwich in winter. */
const thursday: Embers = { done: 1 | 32, need: 3, days: 1 | 4, week: 5, today: 4, waits: false, opened: false, pay: [894, 1176], chest: [5960, 7840],
  day_ends: '2026-12-31T22:00:00Z', week_ends: '2027-01-03T22:00:00Z' };

test('the day and the week as they are', () => {
  const v = emberView(thursday, at('2026-12-31T12:00:00Z'));
  assert.deepEqual([v.n, v.need, v.lit, v.burning, v.week], [2, 3, false, 2, 5]);
  assert.deepEqual(v.days, ['lit', 'missed', 'lit', 'today', 'ahead', 'ahead', 'ahead']);
});

test('a lit ember stays three of three, whatever is done after it', () => {
  const v = emberView({ ...thursday, done: 1 | 32 | 128 | 16 | 2, days: 1 | 4 | 8 }, at('2026-12-31T12:00:00Z'));
  assert.deepEqual([v.n, v.lit, v.burning], [3, true, 3]);
  assert.equal(v.days[3], 'lit');
  assert.equal(emberView({ ...thursday, done: 1023, need: 3 }, at('2026-12-31T12:00:00Z')).n, 3, 'never "10/3"');
});

test('an answer from before midnight: the new day begins with no deeds, the week goes on', () => {
  const v = emberView({ ...thursday, days: 1 | 4 | 8 }, at('2026-12-31T22:00:00Z'));
  assert.deepEqual([v.done, v.n, v.lit, v.burning], [0, 0, false, 3]);
  assert.deepEqual(v.days, ['lit', 'missed', 'lit', 'lit', 'today', 'ahead', 'ahead']);
});

test('an answer from Sunday, looked at on Monday: a new week, and a full chest still waits', () => {
  const sunday: Embers = { ...thursday, today: 7, days: 1 | 2 | 4 | 8 | 64, done: 7, waits: true, opened: true, day_ends: '2027-01-03T22:00:00Z' };
  const v = emberView(sunday, at('2027-01-03T22:00:01Z'));
  assert.deepEqual([v.burning, v.n, v.waits, v.opened], [0, 0, true, false]);
  assert.deepEqual(v.days, ['today', 'ahead', 'ahead', 'ahead', 'ahead', 'ahead', 'ahead']);
});

test('ten deeds, each with a bit of its own', () => {
  assert.equal(DEEDS.length, 10);
  assert.equal(DEEDS.reduce((a, d) => a | d.bit, 0), 1023);
  assert.equal(new Set(DEEDS.map((d) => d.id)).size, 10);
});

test('later: the soonest first, nothing that is over, the Leviathan only for those who can meet it', () => {
  const now = at('2026-12-31T19:00:00Z'), day = at('2026-12-31T22:00:00Z'), night = at('2027-01-02T18:00:00Z');
  assert.equal(leviathanAt(now), at('2027-01-01T00:00:00Z'));
  assert.equal(leviathanAt(at('2026-12-31T18:00:00Z')), at('2027-01-01T00:00:00Z'), 'the one that has just come up is not later');
  assert.deepEqual(laterOn(now, { day, night, sea: true }).map((x) => x.what), ['deeds', 'leviathan', 'king']);
  assert.deepEqual(laterOn(now, { night }).map((x) => x.what), ['king']);
  assert.deepEqual(laterOn(night, { night }), [], 'it has begun');
});

test('Kyiv\'s clock, also at the hour when it is changed', () => {
  assert.equal(kyivClock(new Date('2027-01-02T18:00:00Z')), '20270102T200000');
  assert.equal(kyivClock(new Date('2027-07-03T17:00:00Z')), '20270703T200000');
  assert.equal(kyivClock(new Date('2027-03-28T00:59:59Z')), '20270328T025959');
  assert.equal(kyivClock(new Date('2027-03-28T01:00:00Z')), '20270328T040000');
  assert.equal(kyivClock(new Date('2027-10-31T00:59:59Z')), '20271031T035959');
  assert.equal(kyivClock(new Date('2027-10-31T01:00:00Z')), '20271031T030000');
  // As the browser's own tables of time zones have it, for some years.
  for (let t = at('2026-01-01T11:00:00Z'); t < at('2032-01-01T00:00:00Z'); t += 5 * 86400_000 + 3600_000) {
    const p = Object.fromEntries(new Intl.DateTimeFormat('en-GB', { timeZone: 'Europe/Kyiv', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit' }).formatToParts(t).map((x) => [x.type, x.value]));
    assert.equal(kyivClock(new Date(t)), `${p.year}${p.month}${p.day}T${p.hour}${p.minute}${p.second}`, new Date(t).toISOString());
  }
});

test('the calendar file: every week at the hour of Kyiv, with lines that any calendar can read', () => {
  const about = 'Король не лежить: він встає, знову й знову; бий його десять разів, і скриня твоя.\nПриходь, де б ти не був.';
  const file = weeklyEvent({ uid: 'kings-night@thornvale', starts: new Date('2027-01-02T18:00:00Z'), ends: new Date('2027-01-02T19:00:00Z'), title: 'Thornvale: Ніч Короля', about, url: 'https://example.com/', warn: 15 }, new Date('2026-12-28T00:00:00Z'));
  const raw = file.split('\r\n');
  assert.equal(raw.at(-1), '');
  assert.ok(!/[^\r]\n/.test(file), 'every line ends with CRLF');
  for (const l of raw) { assert.ok(new TextEncoder().encode(l).length <= 75, `${l} is too long`); assert.ok(!l.includes('\uFFFD')); }
  const lines = file.replace(/\r\n /g, '').split('\r\n');
  for (const l of ['BEGIN:VCALENDAR', 'UID:kings-night@thornvale', 'DTSTAMP:20261228T000000Z', 'DTSTART;TZID=Europe/Kyiv:20270102T200000', 'DTEND;TZID=Europe/Kyiv:20270102T210000', 'RRULE:FREQ=WEEKLY',
    'SUMMARY:Thornvale: Ніч Короля', 'URL:https://example.com/', 'TRIGGER:-PT15M', 'END:VCALENDAR']) assert.ok(lines.includes(l), l);
  assert.ok(lines.includes(`DESCRIPTION:${about.replace(/[;,]/g, (c) => `\\${c}`).replace('\n', '\\n')}`), 'signs with a meaning of their own are marked, nothing is lost');
  const open: string[] = [];
  for (const l of lines) { const [w, what] = l.split(':'); if (w === 'BEGIN') open.push(what); if (w === 'END') assert.equal(open.pop(), what); }
  assert.deepEqual(open, []);
});
