// v0.45.5: what the night the rivers came back sounds like. Everything but the storyteller is made here, by the device itself, so there is nothing to
// download for it: wind over the dry land, one beat of the Heartstone, the thorns that let go, water, the ground that moves, the sea, the masons at dawn.
// The English storyteller is made by a machine from the words of PARTS, the Ukrainian one is recorded (scripts/rivers/voice, docs/DEVELOPMENT.md "The rivers").
import { BEAT, PARTS } from './riversnight';

const VOICES = import.meta.glob<string>('../assets/voice/rivers-*.mp3', { query: '?url', import: 'default', eager: true });

const clamp = (v: number) => (v < 0 ? 0 : v > 1 ? 1 : v);
const span = (t: number, a: number, b: number) => clamp((t - a) / (b - a));
/** Up between a and b, down between c and d. */
const hill = (t: number, a: number, b: number, c: number, d: number) => span(t, a, b) * (1 - span(t, c, d));

/** How loud each sound is at a moment of the story. */
const LEVELS = {
  wind: (t: number) => 0.3 * span(t, 0, 3) * (1 - 0.75 * span(t, 18, 24)),
  dark: (t: number) => 0.2 * span(t, 0.5, 6) * (1 - 0.7 * hill(t, BEAT - 1.2, BEAT - 0.2, BEAT + 1.5, BEAT + 4)) * (1 - span(t, 42, 46)),
  water: (t: number) => 0.34 * hill(t, 19, 26, 34, 40) + 0.09 * span(t, 34, 40),
  ground: (t: number) => 0.7 * hill(t, BEAT, BEAT + 0.4, BEAT + 1, BEAT + 3.2) + 0.85 * hill(t, 27, 30, 33, 37),
  sea: (t: number) => 0.4 * hill(t, 35, 38.5, 43, 48),
  dawn: (t: number) => 0.2 * span(t, 43, 48),
};
type Name = keyof typeof LEVELS;

/** Single sounds, each at its moment: the beat, the thorns that break, the hammers, the last chord. */
const SINGLE: { at: number; play: (s: Stage, when: number) => void }[] = [
  { at: BEAT, play: (s, w) => { thump(s, w, 1); bell(s, w + 0.02, 73.4, 0.3, 6); } },
  ...Array.from({ length: 34 }, (_, i) => ({ at: 19 + 7.6 * (i / 34) ** 0.8, play: (s: Stage, w: number) => crack(s, w + Math.random() * 0.2) })),
  ...[0, 0.52, 1.04, 1.7, 2.22, 2.74, 3.5, 4.02].map((d, i) => ({ at: 44.2 + d, play: (s: Stage, w: number) => hammer(s, w, i % 3) })),
  { at: 50, play: (s, w) => { thump(s, w, 0.6); for (const [i, f] of [146.8, 220, 293.7, 370, 587.3].entries()) bell(s, w + i * 0.13, f, 0.16, 5); } },
];

type Stage = { ctx: BaseAudioContext; out: AudioNode; hall: AudioNode; noise: AudioBuffer };

function noiseOf(ctx: BaseAudioContext, seconds: number): AudioBuffer {
  const b = ctx.createBuffer(1, Math.round(ctx.sampleRate * seconds), ctx.sampleRate), d = b.getChannelData(0);
  for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
  return b;
}

/** A gain that jumps up and dies away. */
function fading(s: Stage, when: number, loud: number, seconds: number, rise = 0.004): GainNode {
  const g = s.ctx.createGain();
  g.gain.setValueAtTime(0.0001, when);
  g.gain.exponentialRampToValueAtTime(loud, when + rise);
  g.gain.exponentialRampToValueAtTime(0.0001, when + rise + seconds);
  g.connect(s.out);
  g.connect(s.hall);
  return g;
}

function tone(s: Stage, when: number, type: OscillatorType, from: number, to: number, loud: number, seconds: number, rise?: number) {
  const o = s.ctx.createOscillator();
  o.type = type;
  o.frequency.setValueAtTime(from, when);
  if (to !== from) o.frequency.exponentialRampToValueAtTime(to, when + seconds * 0.6);
  o.connect(fading(s, when, loud, seconds, rise));
  o.start(when);
  o.stop(when + seconds + 0.1);
}

function burst(s: Stage, when: number, type: BiquadFilterType, freq: number, q: number, loud: number, seconds: number) {
  const n = s.ctx.createBufferSource(), f = s.ctx.createBiquadFilter();
  n.buffer = s.noise;
  f.type = type;
  f.frequency.value = freq;
  f.Q.value = q;
  n.connect(f).connect(fading(s, when, loud, seconds));
  n.start(when, Math.random() * 3);
  n.stop(when + seconds + 0.1);
}

function thump(s: Stage, when: number, loud: number) {
  tone(s, when, 'sine', 120, 38, 0.95 * loud, 1.7);
  tone(s, when, 'triangle', 64, 30, 0.5 * loud, 0.8);   // a small loudspeaker cannot play the deep one
  burst(s, when, 'lowpass', 260, 0.7, 0.6 * loud, 0.28);
}
function bell(s: Stage, when: number, f: number, loud: number, seconds: number) {
  tone(s, when, 'sine', f, f, loud, seconds, 0.02);
  tone(s, when, 'sine', f * 2.01, f * 2.01, loud * 0.35, seconds * 0.55, 0.01);
  tone(s, when, 'sine', f * 3.02, f * 3.02, loud * 0.14, seconds * 0.3, 0.01);
}
function crack(s: Stage, when: number) {
  const loud = 0.1 + Math.random() * 0.22;
  burst(s, when, 'bandpass', 900 + Math.random() * 2600, 2.5, loud, 0.05 + Math.random() * 0.07);
  if (Math.random() < 0.5) burst(s, when + 0.03 + Math.random() * 0.05, 'bandpass', 500 + Math.random() * 900, 3, loud * 0.8, 0.08);
}
function hammer(s: Stage, when: number, kind: number) {
  const f = [1980, 2230, 1760][kind];
  tone(s, when, 'sine', f, f, 0.07, 0.35, 0.001);
  tone(s, when, 'sine', f * 2.71, f * 2.71, 0.03, 0.16, 0.001);
  burst(s, when, 'bandpass', 1500, 1.2, 0.16, 0.05);
}

export type Sound = {
  /** The story stands at `t`: fades the lasting sounds and plays the single ones that were passed since the last call. `when` = the moment on the clock of the sound. */
  at: (t: number, when?: number) => void;
  /** The storyteller reads part `i`, and whoever was still reading falls silent. */
  read: (i: number, when?: number) => void;
};

/** Builds everything that sounds on `ctx`. The scene plays it live; a recording of the scene gives it an OfflineAudioContext. */
export function stage(ctx: BaseAudioContext, to: AudioNode, voice: (AudioBuffer | null)[]): Sound {
  const press = ctx.createDynamicsCompressor(), out = ctx.createGain(), hall = ctx.createConvolver(), wet = ctx.createGain(), speaker = ctx.createGain(), all = ctx.createGain();
  press.threshold.value = -14;
  press.ratio.value = 4;
  all.gain.value = 0.8;
  press.connect(all).connect(to);
  out.gain.value = OPEN;
  out.connect(press);
  speaker.gain.value = 1.1;
  speaker.connect(press);
  // The hall: three seconds of dying noise.
  const room = ctx.createBuffer(2, Math.round(ctx.sampleRate * 3), ctx.sampleRate);
  for (let c = 0; c < 2; c++) { const d = room.getChannelData(c); for (let i = 0; i < d.length; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / d.length) ** 3.2; }
  hall.buffer = room;
  wet.gain.value = 0.32;
  hall.connect(wet).connect(out);
  const s: Stage = { ctx, out, hall, noise: noiseOf(ctx, 5) };

  const beds = {} as Record<Name, GainNode>;
  for (const k of Object.keys(LEVELS) as Name[]) { beds[k] = ctx.createGain(); beds[k].gain.value = 0; beds[k].connect(out); }
  const lasting = (to: Name, type: BiquadFilterType, freq: number, q: number, sway: [number, number] | null, loud = 1, breath: [number, number] | null = null) => {
    const n = ctx.createBufferSource(), f = ctx.createBiquadFilter(), g = ctx.createGain();
    n.buffer = s.noise;
    n.loop = true;
    f.type = type;
    f.frequency.value = freq;
    f.Q.value = q;
    g.gain.value = loud;
    // `sway` moves the pitch, `breath` the loudness: [times a second, how far].
    for (const [move, param] of [[sway, f.frequency], [breath, g.gain]] as const) if (move) {
      const o = ctx.createOscillator(), far = ctx.createGain();
      o.frequency.value = move[0];
      far.gain.value = move[1];
      o.connect(far).connect(param);
      o.start();
    }
    n.connect(f).connect(g).connect(beds[to]);
    n.start(0, Math.random() * 4);
  };
  lasting('wind', 'bandpass', 420, 1.6, [0.11, 190], 0.9);
  lasting('wind', 'bandpass', 900, 5, [0.07, 330], 0.35, [0.19, 0.25]);
  lasting('water', 'bandpass', 720, 0.7, [0.31, 160], 0.7);
  lasting('water', 'bandpass', 2300, 0.9, [0.83, 500], 0.3, [1.7, 0.12]);
  lasting('ground', 'lowpass', 95, 0.9, [0.9, 25], 1.7);
  lasting('ground', 'bandpass', 170, 1.4, [2.3, 40], 0.7, [3.1, 0.3]);
  lasting('sea', 'lowpass', 620, 0.4, [0.16, 330], 0.6, [0.16, 0.42]);
  lasting('sea', 'highpass', 2600, 0.4, null, 0.1, [0.16, 0.09]);
  const chord = (to: Name, notes: number[], soft: number) => {
    const f = ctx.createBiquadFilter();
    f.type = 'lowpass';
    f.frequency.value = soft;
    f.connect(beds[to]);
    f.connect(hall);
    for (const [i, n] of notes.entries()) for (const off of [-3, 4]) {
      const o = ctx.createOscillator(), g = ctx.createGain();
      o.type = 'sawtooth';
      o.frequency.value = n;
      o.detune.value = off + i;
      g.gain.value = 0.34 / notes.length;
      o.connect(g).connect(f);
      o.start();
    }
    return f;
  };
  // Both chords also go through their bed only: the hall gets what the bed lets through.
  for (const [k, notes, soft] of [['dark', [55, 73.4, 110, 130.8], 300], ['dawn', [73.4, 146.8, 220, 293.7, 370], 760]] as const) {
    const f = chord(k, [...notes], soft);
    f.disconnect(hall);
    beds[k].connect(hall);
  }

  let last = -1, reading: { src: AudioBufferSourceNode; g: GainNode } | null = null;
  return {
    at(t, when = ctx.currentTime) {
      for (const k of Object.keys(LEVELS) as Name[]) beds[k].gain.setTargetAtTime(LEVELS[k](t), when, 0.18);
      // "Next" jumps: what lies between is not heard all at once.
      for (const x of SINGLE) if (x.at > last && x.at <= t && t - x.at < 0.6) x.play(s, when + 0.01);
      last = t;
    },
    read(i, when = ctx.currentTime) {
      if (reading) { reading.g.gain.setTargetAtTime(0, when, 0.06); reading.src.stop(when + 0.5); reading = null; }
      const b = voice[i];
      if (!b) return;
      const src = ctx.createBufferSource(), g = ctx.createGain();
      src.buffer = b;
      src.connect(g).connect(speaker);
      src.start(when + WAIT);
      reading = { src, g };
      // The world is quieter while somebody speaks.
      out.gain.setTargetAtTime(OPEN * 0.62, when, 0.25);
      out.gain.setTargetAtTime(OPEN, when + WAIT + Math.max(0.2, b.duration - 0.8), 0.5);
    },
  };
}

/** Seconds before the storyteller begins a part; the loudness of everything else while nobody speaks. */
const WAIT = 0.25, OPEN = 1.3;

/** How fast the story runs in part `i`: slower where the storyteller needs longer than the pictures. */
export function pace(i: number, voice: (AudioBuffer | null)[]): number {
  const b = voice[i], next = PARTS[i + 1];
  return b && next ? Math.min(1, (next.at - PARTS[i].at) / (b.duration + WAIT + 0.2)) : 1;
}

/** The storyteller in the language of the game, or in English while nobody has read it in that language. A part that does not come is only written. */
export function voices(ctx: BaseAudioContext, lang: string): Promise<(AudioBuffer | null)[]> {
  const own = lang === 'ua' ? 'uk' : lang, who = VOICES[`../assets/voice/rivers-${own}-1.mp3`] ? own : 'en';
  return Promise.all(PARTS.map(async (_, i) => {
    const url = VOICES[`../assets/voice/rivers-${who}-${i + 1}.mp3`];
    if (!url) return null;
    try { return await ctx.decodeAudioData(await (await fetch(url)).arrayBuffer()); } catch { return null; }
  }));
}
