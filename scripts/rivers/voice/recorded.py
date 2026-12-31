#!/usr/bin/env python3
"""The Ukrainian storyteller of the night the rivers came back (v0.45.6): makes src/assets/voice/rivers-uk-<part>.mp3 from seven recordings by Arsen.

  python3 recorded.py <folder with 1.mp3 to 7.mp3> <folder of the repository>        (needs ffmpeg)

The voice keeps its pitch. It gets a little warmth, clearer consonants and the echo of a hall, and a longer silence after the beat (part 3) and before
the water (part 4). Another recording needs other places for these two silences.
"""
import subprocess, sys
from pathlib import Path

SRC, REPO = Path(sys.argv[1]), Path(sys.argv[2])
SILENCE = {3: (2.45, 0.55), 4: (3.78, 0.35)}   # part: (where, how much longer), in seconds
FX = ('highpass=f=55,equalizer=f=280:t=q:w=1:g=-2,bass=g=2.5:f=110,equalizer=f=3200:t=q:w=1:g=2,'
      'silenceremove=start_periods=1:start_threshold=-45dB:start_silence=0.03,areverse,silenceremove=start_periods=1:start_threshold=-60dB:start_silence=0.05,areverse,'
      'apad=pad_dur=0.6,aecho=0.9:0.6:47|83|139|229:0.17|0.13|0.09|0.055,loudnorm=I=-17:TP=-1.5')
for i in range(1, 8):
    graph = f'[0:a]aresample=48000,{FX}[o]'
    if i in SILENCE:
        at, more = SILENCE[i]
        graph = (f'[0:a]aresample=48000,asplit[a][b];[a]atrim=0:{at},apad=pad_dur={more}[a1];[b]atrim={at},asetpts=N/SR/TB[b1];'
                 f'[a1][b1]concat=n=2:v=0:a=1,{FX}[o]')
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', str(SRC / f'{i}.mp3'), '-filter_complex', graph, '-map', '[o]', '-c:a', 'libmp3lame', '-b:a', '56k',
                    '-ar', '32000', '-ac', '1', '-map_metadata', '-1', str(REPO / f'src/assets/voice/rivers-uk-{i}.mp3')], check=True)
