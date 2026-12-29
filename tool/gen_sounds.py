#!/usr/bin/env python3
"""Generates the Match Centre celebration sounds (four / six / wicket).

Every sample is synthesised here from sine partials and filtered noise, so
the clips are original works with no third-party copyright. Re-run to
rebuild (macOS, needs `afconvert`):

    python3 tool/gen_sounds.py

Writes assets/sounds/{four,six,wicket}.m4a (AAC, mono, 44.1 kHz).
Design: smooth and exciting. A commentator voice calls the moment ("Four!",
"Six!", "Out!") over a musical stinger: soft attacks, bell-like decays, a
short reverb tail, every clip fades to silence.

The voice clips in tool/voice/ were made with Kokoro TTS (Apache-2.0, voice
bm_george) by tool/gen_voice.py; this script only needs ffmpeg + afconvert.
"""

import math
import os
import random
import struct
import subprocess
import tempfile
import wave

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sounds')
VOICE = os.path.join(os.path.dirname(__file__), 'voice')


def note(n):
    """Frequency of a MIDI note number."""
    return 440.0 * 2 ** ((n - 69) / 12)


def buf(seconds):
    return [0.0] * int(SR * seconds)


def bell(out, start, freq, dur, amp, attack=0.012, bright=1.0):
    """Warm bell / mallet tone: a few harmonics, each decaying faster."""
    partials = [(1, 1.0), (2, 0.45 * bright), (3, 0.18 * bright), (4.2, 0.08 * bright)]
    s0 = int(start * SR)
    n = int(dur * SR)
    for i in range(n):
        if s0 + i >= len(out):
            break
        t = i / SR
        env = min(1.0, t / attack) * math.exp(-t * 3.2 / dur)
        v = 0.0
        for mult, a in partials:
            v += a * math.exp(-t * mult * 1.4 / dur) * math.sin(2 * math.pi * freq * mult * t)
        out[s0 + i] += amp * env * v


def pad(out, start, freqs, dur, amp, attack=0.15):
    """Soft sustained chord with gentle vibrato; slow attack, smooth release."""
    s0 = int(start * SR)
    n = int(dur * SR)
    for i in range(n):
        if s0 + i >= len(out):
            break
        t = i / SR
        env = min(1.0, t / attack) * min(1.0, (dur - t) / (dur * 0.55))
        vib = 1 + 0.003 * math.sin(2 * math.pi * 5.5 * t)
        v = 0.0
        for f in freqs:
            v += math.sin(2 * math.pi * f * vib * t) + 0.25 * math.sin(4 * math.pi * f * vib * t)
        out[s0 + i] += amp * env * v / len(freqs)


def swell(out, start, dur, amp, cutoff=0.06, seed=7):
    """Crowd-like "whoosh": low-passed noise rising then fading."""
    rnd = random.Random(seed)
    s0 = int(start * SR)
    n = int(dur * SR)
    y1 = y2 = 0.0
    for i in range(n):
        if s0 + i >= len(out):
            break
        t = i / n
        env = math.sin(math.pi * t) ** 1.5
        x = rnd.uniform(-1, 1)
        y1 += cutoff * (x - y1)  # two one-pole low-passes: soft, never hissy
        y2 += cutoff * (y1 - y2)
        out[s0 + i] += amp * env * y2 * 6


def boom(out, start, amp):
    """Soft low thud: a pitch-dropping sine, no click."""
    s0 = int(start * SR)
    n = int(0.7 * SR)
    phase = 0.0
    for i in range(n):
        if s0 + i >= len(out):
            break
        t = i / SR
        f = 55 + 70 * math.exp(-t * 9)
        phase += 2 * math.pi * f / SR
        env = min(1.0, t / 0.008) * math.exp(-t * 5)
        out[s0 + i] += amp * env * math.sin(phase)


def reverb(x, mix=0.22):
    """Small room: a few feedback combs, mixed under the dry signal."""
    y = list(x)
    for delay_ms, fb in [(29.7, 0.55), (37.1, 0.5), (41.1, 0.47), (43.7, 0.44)]:
        d = int(SR * delay_ms / 1000)
        comb = [0.0] * len(x)
        for i in range(len(x)):
            comb[i] = x[i] + (fb * comb[i - d] if i >= d else 0.0)
        for i in range(len(x)):
            y[i] += mix * comb[i] / 4
    return y


def finish(x, peak_db=-5.0, fade=0.25):
    x = reverb(x)
    # Gentle tilt low-pass so nothing is shrill on phone speakers.
    y, out = 0.0, []
    for v in x:
        y += 0.55 * (v - y)
        out.append(y)
    n = int(fade * SR)
    for i in range(n):
        out[-1 - i] *= i / n
    m = max(abs(v) for v in out) or 1.0
    out = [math.tanh(3.0 * v / m) for v in out]  # squash the crack, lift the crowd
    m = max(abs(v) for v in out) or 1.0
    g = 10 ** (peak_db / 20) / m
    return [v * g for v in out]


def load_voice(word, pitch=1.0):
    """The spoken word, lifted for energy: a touch higher and brighter,
    compressed for punch, with a short stadium-PA echo. Peak 1.0."""
    src = os.path.join(VOICE, word + '.wav')
    with tempfile.TemporaryDirectory() as tmp:
        dst = os.path.join(tmp, 'v.wav')
        af = ','.join([
            f'asetrate=24000*{pitch}', 'aresample=44100',
            f'atempo={1 / pitch:.4f}',
            'highpass=f=110', 'equalizer=f=3000:t=q:w=1:g=4',
            'acompressor=threshold=-20dB:ratio=5:attack=4:release=90:makeup=6',
            'aecho=0.85:0.55:85|170:0.28|0.14',
        ])
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', src, '-af', af,
                        '-ac', '1', '-ar', str(SR), '-c:a', 'pcm_s16le', dst], check=True)
        with wave.open(dst) as w:
            raw = w.readframes(w.getnframes())
    v = [s / 32768 for s in struct.unpack('<%dh' % (len(raw) // 2), raw)]
    m = max(abs(s) for s in v) or 1.0
    return [s / m for s in v]


def with_voice(music, word, at, pitch=1.0, music_db=-12.0, voice_db=-3.5):
    """Voice over the (already finished) music; music ducks under it."""
    v = load_voice(word, pitch)
    s0 = int(at * SR)
    n = max(len(music), s0 + len(v))
    mg = 10 ** ((music_db + 5.0) / 20)  # music arrives at -5 dBFS peak
    vg = 10 ** (voice_db / 20)
    out = [0.0] * n
    for i, s in enumerate(music):
        out[i] += s * mg
    for i, s in enumerate(v):
        out[s0 + i] += s * vg
    # Soft limiter: never clips, keeps the shout loud.
    out = [math.tanh(1.3 * s) / math.tanh(1.3) for s in out]
    m = max(abs(s) for s in out) or 1.0
    g = 10 ** (-1.5 / 20) / m
    fade = int(0.2 * SR)
    for i in range(fade):
        out[-1 - i] *= i / fade
    return [s * g for s in out]


def write(name, samples):
    os.makedirs(OUT, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, name + '.wav')
        with wave.open(wav, 'wb') as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(b''.join(struct.pack('<h', int(max(-1, min(1, v)) * 32767)) for v in samples))
        dst = os.path.join(OUT, name + '.m4a')
        subprocess.run(['afconvert', '-f', 'm4af', '-d', 'aac', '-b', '128000', wav, dst], check=True)
        print('wrote', os.path.normpath(dst))


def crowd(out, start, dur, amp, peak=0.35, seed=1, lo=0.03, hi=0.35):
    """Stadium roar: band-limited noise with slow uneven swelling, plus
    scattered hand-claps. Sounds like a real crowd, not a synth pad."""
    rnd = random.Random(seed)
    s0 = int(start * SR)
    n = int(dur * SR)
    a = b = c = 0.0
    wob = 0.0
    for i in range(n):
        if s0 + i >= len(out):
            break
        t = i / n
        # fast rise to the peak, long natural fade
        env = (t / peak) ** 1.2 if t < peak else math.exp(-(t - peak) * 3.2 / (1 - peak) * 0.9)
        wob += 0.0004 * (rnd.uniform(-1, 1) - wob * 6)
        x = rnd.uniform(-1, 1)
        a += hi * (x - a)          # low-pass
        b += lo * (a - b)          # subtract slow part => band-pass
        c = a - b
        out[s0 + i] += amp * env * (1 + 6 * wob) * c * 3
    for _ in range(int(dur * 38)):          # claps, denser near the peak
        tt = rnd.random()
        w = math.exp(-((tt - peak) ** 2) / 0.08)
        if rnd.random() > w:
            continue
        clap(out, start + tt * dur, amp * 0.5 * w * rnd.uniform(0.4, 1.0), rnd)


def clap(out, start, amp, rnd):
    s0 = int(start * SR)
    n = int(0.03 * SR)
    y = 0.0
    for i in range(n):
        if s0 + i >= len(out):
            break
        t = i / SR
        y += 0.5 * (rnd.uniform(-1, 1) - y)
        out[s0 + i] += amp * math.exp(-t * 110) * y


def bat_hit(out, start, amp):
    """Cricket bat on ball: a sharp wooden crack and a short hollow thump."""
    rnd = random.Random(3)
    s0 = int(start * SR)
    n = int(0.25 * SR)
    y = 0.0
    for i in range(n):
        if s0 + i >= len(out):
            break
        t = i / SR
        y += 0.35 * (rnd.uniform(-1, 1) - y)
        crack = y * math.exp(-t * 90)
        thump = math.sin(2 * math.pi * 210 * math.exp(-t * 6) * t) * math.exp(-t * 28)
        tock = math.sin(2 * math.pi * 1450 * t) * math.exp(-t * 60) * 0.25
        out[s0 + i] += amp * (1.1 * crack + 0.9 * thump + tock)


def stumps(out, start, amp):
    """Wooden stumps and bails clattering."""
    rnd = random.Random(11)
    hits = [0.0, 0.035, 0.07, 0.13, 0.21, 0.30, 0.42]
    for k, h in enumerate(hits):
        s0 = int((start + h) * SR)
        f = rnd.choice([620, 780, 940, 1180])
        n = int(0.12 * SR)
        for i in range(n):
            if s0 + i >= len(out):
                break
            t = i / SR
            out[s0 + i] += amp * (0.8 ** k + 0.15) * math.sin(2 * math.pi * f * t) * math.exp(-t * 55) \
                + amp * 0.5 * rnd.uniform(-1, 1) * math.exp(-t * 160)


def four():
    x = buf(3.4)
    bat_hit(x, 0.05, 0.6)
    crowd(x, 0.15, 3.1, 1.3, peak=0.30, seed=4)
    return finish(x, peak_db=-4.0)


def six():
    x = buf(4.4)
    bat_hit(x, 0.05, 0.7)
    crowd(x, 0.15, 4.1, 1.5, peak=0.32, seed=6)
    boom(x, 0.3, 0.12)
    return finish(x, peak_db=-3.5)


def wicket():
    x = buf(3.8)
    stumps(x, 0.02, 0.6)
    crowd(x, 0.20, 3.5, 1.2, peak=0.22, seed=9, lo=0.05, hi=0.30)
    return finish(x, peak_db=-4.0)


if __name__ == '__main__':
    # The spoken word must be clearly heard: voice up front, crowd underneath.
    write('four', with_voice(four(), 'four', at=0.12, pitch=1.0, music_db=-13.0, voice_db=-1.0))
    write('six', with_voice(six(), 'six', at=0.12, pitch=1.0, music_db=-13.0, voice_db=-1.0))
    write('wicket', with_voice(wicket(), 'out', at=0.12, pitch=0.98, music_db=-13.0, voice_db=-1.0))
