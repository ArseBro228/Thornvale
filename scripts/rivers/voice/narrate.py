#!/usr/bin/env python3
"""The storyteller of the night the rivers came back (v0.45.5): writes src/assets/voice/rivers-en-<part>.mp3 from the words below.
They are the words of PARTS (src/lib/riversnight.ts) with other commas for the breath. After a change of PARTS run it again:

  python3 -m venv v && v/bin/pip install sherpa-onnx numpy soundfile        (and ffmpeg)
  B=https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models
  curl -L $B/kokoro-multi-lang-v1_0.tar.bz2 | tar xj
  v/bin/python narrate.py <folder with the model> <folder of the repository>

The voice is made by a machine and may be used in a game: Kokoro (Apache 2.0), speaker bm_george. Arsen will read the Ukrainian himself (2026-12-31): seven
recordings through film(src, dst, 1) become rivers-uk-1.mp3 to rivers-uk-7.mp3, and the game finds them by their names.
"""
import subprocess, sys
from pathlib import Path
import numpy as np, sherpa_onnx, soundfile as sf

MODELS, REPO = Path(sys.argv[1]), Path(sys.argv[2])
K = MODELS / 'kokoro-multi-lang-v1_0'
TMP = MODELS / 'spoken'
TMP.mkdir(exist_ok=True)

EN=["Forty years ago, the thorns drank the rivers of the empire dry. The lands behind them were lost, and one by one, we crossed them out on our maps.",
"The Heartstone, under Ashcross, had been dead since the Thornfall. Nobody alive expected to hear it again.",
"Then, one night... it beat. Once.",
"From the crater to the coast, the thorns let go. And the water, remembered the way.",
"It pushed the old borders apart, and out of the dark between them, rose the lost lands. Wet, and silent, as if they had only been asleep.",
"The sea drew back from every shore. Hearthmoor Isle slipped away from the coast, and the far continents are further now.",
"By morning, the masons were out. Every border has a great bridge again, and somebody has to be the first to cross it."]

# Kokoro leaves out a word it does not know, without an error: the names of the game are spelled out here.
NAMES = """heartstone h ˈ ɑ ː t s t ˌ Q n
ashcross ˈ a ʃ k ɹ ɒ s
thornfall θ ˈ ɔ ː n f ɔ ː l
hearthmoor h ˈ ɑ ː θ m ʊ ə
masons m ˈ A s ᵊ n z
"""


def english():
    book = TMP / 'lexicon.txt'
    book.write_text((K / 'lexicon-gb-en.txt').read_text().rstrip() + '\n' + NAMES)
    tts = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(num_threads=4, kokoro=sherpa_onnx.OfflineTtsKokoroModelConfig(
        model=str(K / 'model.onnx'), voices=str(K / 'voices.bin'), tokens=str(K / 'tokens.txt'), data_dir=str(K / 'espeak-ng-data'), dict_dir=str(K / 'dict'), lexicon=str(book)))))
    def say(text):
        a = tts.generate(text, sid=26, speed=0.84)
        return np.array(a.samples, np.float32), a.sample_rate
    return say


def film(src, dst, pitch):
    """A little deeper, warmer, in a small hall."""
    fx = (f'aresample=48000,asetrate=48000*{pitch},aresample=48000,atempo={1 / pitch:.4f},highpass=f=60,bass=g=4:f=130,treble=g=-2:f=7000,'
          'acompressor=threshold=-20dB:ratio=3:attack=8:release=180:makeup=2,apad=pad_dur=0.9,aecho=0.85:0.6:41|73|127|211:0.16|0.12|0.08|0.05,loudnorm=I=-17:TP=-1.5')
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', str(src), '-af', fx, '-c:a', 'libmp3lame', '-b:a', '56k', '-ar', '32000', '-ac', '1', '-map_metadata', '-1', str(dst)], check=True)


say = english()
for i, text in enumerate(EN, 1):
    x, rate = say(text)
    sf.write(TMP / f'en-{i}.wav', x, rate)
    film(TMP / f'en-{i}.wav', REPO / f'src/assets/voice/rivers-en-{i}.mp3', 0.94)
    print(i, round(len(x) / rate, 1), 's')
