"""Synthesises the board's sound effects (no recordings, so nothing to license).

python tools/sound/make_sounds.py
Writes assets/sounds/isles_*.wav: short cues at 44.1 kHz mono, and a rain-and-surf loop.
"""
import os
import wave

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'sounds')
rng = np.random.default_rng(7)


def t(seconds):
    return np.arange(int(SR * seconds)) / SR


def noise(seconds):
    return rng.standard_normal(int(SR * seconds))


def env(n, attack, decay, curve=4.0):
    """An attack-then-exponential-decay envelope over n samples."""
    x = np.arange(n) / SR
    a = np.clip(x / max(attack, 1e-4), 0, 1)
    d = np.exp(-curve * np.clip(x - attack, 0, None) / max(decay, 1e-4))
    return a * d


def band(x, lo, hi, order=4):
    sos = signal.butter(order, [lo, hi], btype='band', fs=SR, output='sos')
    return signal.sosfilt(sos, x)


def low(x, hz, order=4):
    return signal.sosfilt(signal.butter(order, hz, btype='low', fs=SR, output='sos'), x)


def high(x, hz, order=2):
    return signal.sosfilt(signal.butter(order, hz, btype='high', fs=SR, output='sos'), x)


def place(dst, src, at):
    i = int(at * SR)
    n = min(len(src), len(dst) - i)
    if n > 0:
        dst[i:i + n] += src[:n]


def hall(x, room=0.35, tail=1.2):
    """The sound in a cheap hall: a decaying noise impulse response, tail appended."""
    n = int(SR * tail)
    ir = rng.standard_normal(n) * np.exp(-np.arange(n) / SR * (6 / tail))
    ir = low(ir, 5000)
    ir[0] = 1 / room
    wet = np.pad(signal.fftconvolve(x, ir), (0, 1))[:len(x) + n] * room * 0.08
    dry = np.concatenate([x, np.zeros(n)])
    return dry + wet[:len(dry)]


def save(name, x, gain_db=-3.0):
    x = x / (np.max(np.abs(x)) + 1e-9) * 10 ** (gain_db / 20)
    fade = min(len(x), int(SR * 0.01))
    x[-fade:] *= np.linspace(1, 0, fade)
    pcm = (x * 32767).astype(np.int16)
    path = os.path.join(OUT, f'isles_{name}.wav')
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print('wrote', path, '%.2fs' % (len(x) / SR))


def clack(pitch=1.0):
    """One bone die striking wood: a click plus two short resonances."""
    n = int(SR * 0.09)
    click = band(noise(0.09), 1800 * pitch, 7000) * env(n, 0.0005, 0.012)
    body = sum(np.sin(2 * np.pi * f * pitch * t(0.09)) * env(n, 0.001, d) * a
               for f, d, a in [(820, 0.04, 0.5), (1430, 0.025, 0.35), (2650, 0.015, 0.2)])
    return click * 0.8 + body


def dice():
    x = np.zeros(int(SR * 1.1))
    at = 0.0
    for i, gap in enumerate([0.0, 0.07, 0.05, 0.11, 0.06, 0.13, 0.09, 0.16, 0.12, 0.2]):
        at += gap
        loud = 1.0 * (0.93 ** i)
        place(x, clack(rng.uniform(0.85, 1.2)) * loud, at)
        if i % 2 == 0:
            place(x, clack(rng.uniform(0.9, 1.15)) * loud * 0.7, at + rng.uniform(0.01, 0.03))
    # felt-and-wood rumble of the roll
    roll = low(noise(0.75), 900) * env(int(SR * 0.75), 0.05, 0.5, 2.5) * 0.25
    place(x, roll, 0.0)
    save('dice', hall(x, 0.25, 0.5))


def build():
    """A stone block set down: a deep thud and a scatter of grit."""
    d = 0.9
    n = int(SR * d)
    sweep = 2 * np.pi * np.cumsum(np.linspace(95, 48, n)) / SR
    thud = np.sin(sweep) * env(n, 0.002, 0.28, 5)
    knock = low(noise(d), 600) * env(n, 0.001, 0.06, 5) * 0.9
    grit = high(noise(d), 2500) * env(n, 0.01, 0.35, 4) * 0.12
    x = thud + knock + grit
    save('build', hall(x, 0.3, 0.8))


def harvest():
    """A soft warm chime: two bell tones a fifth apart."""
    d = 1.6
    n = int(SR * d)
    x = np.zeros(n)
    for start, base in [(0.0, 523.25), (0.09, 783.99)]:
        part = sum(np.sin(2 * np.pi * base * r * t(d)) * a * env(n, 0.003, d * dk, 4)
                   for r, a, dk in [(1, 1.0, 0.8), (2.0, 0.35, 0.45), (2.76, 0.22, 0.3), (5.4, 0.08, 0.15)])
        place(x, part * 0.6, start)
    save('harvest', hall(x, 0.35, 1.4), -6)


def thunder():
    """Distant thunder: a crack, then a long rolling rumble."""
    d = 4.5
    n = int(SR * d)
    crack = band(noise(d), 300, 3000) * env(n, 0.005, 0.25, 6) * 0.5
    rumble = low(noise(d), 160, 2)
    wobble = 0.6 + 0.4 * np.abs(low(noise(d), 3, 1)) * 30
    rumble = rumble * env(n, 0.25, 3.4, 3) * np.clip(wobble, 0, 2)
    x = crack + rumble * 2.0
    save('thunder', hall(x, 0.4, 2.0))


def flood():
    """A wave surging in and dragging back over shingle."""
    d = 3.2
    n = int(SR * d)
    swell = np.sin(np.pi * np.clip(t(d) / 1.4, 0, 1)) ** 2
    drag = np.exp(-np.clip(t(d) - 1.2, 0, None) * 1.4) * (t(d) > 1.2)
    water = band(noise(d), 250, 4000, 2) * (swell + drag * 0.6)
    grains = np.clip(low(noise(d), 14, 2) * 25 + 0.4, 0, 1.2)
    hiss = band(noise(d), 2500, 7000, 2) * drag * 0.3 * grains
    boom = low(noise(d), 120) * env(n, 0.6, 1.0, 3) * 1.5
    x = water + hiss + boom
    save('flood', hall(x, 0.3, 1.5))


def volcano():
    """An eruption: a deep blast, then crackling falling rock."""
    d = 3.6
    n = int(SR * d)
    blast = low(noise(d), 90, 2) * env(n, 0.02, 1.6, 3) * 3
    roar = band(noise(d), 120, 900) * env(n, 0.05, 2.2, 3)
    x = blast + roar
    for i in range(40):
        at = rng.uniform(0.3, 3.0)
        pop = band(noise(0.05), 900, 6000) * env(int(SR * 0.05), 0.0005, 0.01, 5) * rng.uniform(0.1, 0.4)
        place(x, pop, at)
    save('volcano', hall(x, 0.35, 1.8))


def ruin():
    """A building falling: a crash and settling rubble."""
    d = 2.4
    n = int(SR * d)
    crash = band(noise(d), 80, 2500) * env(n, 0.005, 0.7, 4) * 1.4
    x = crash
    for i in range(30):
        at = rng.uniform(0.05, 1.8)
        place(x, build_piece(rng.uniform(0.6, 1.4)) * rng.uniform(0.15, 0.5) * (1 - at / 2), at)
    save('ruin', hall(x, 0.35, 1.5))


def build_piece(pitch):
    n = int(SR * 0.12)
    return band(noise(0.12), 400 * pitch, 3000 * pitch) * env(n, 0.001, 0.03, 5)


def turn():
    """Your turn: a low bronze bell."""
    d = 2.2
    n = int(SR * d)
    base = 196.0
    x = sum(np.sin(2 * np.pi * base * r * t(d)) * a * env(n, 0.002, d * dk, 4)
            for r, a, dk in [(1, 1.0, 1.0), (2.0, 0.5, 0.6), (2.4, 0.35, 0.5), (3.0, 0.25, 0.35), (4.2, 0.12, 0.2)])
    save('turn', hall(x, 0.35, 1.6), -6)


def seven():
    """A seven: a low ominous drum and a hiss of wind."""
    d = 2.0
    n = int(SR * d)
    sweep = 2 * np.pi * np.cumsum(np.linspace(70, 38, n)) / SR
    drum = np.sin(sweep) * env(n, 0.003, 0.9, 4)
    wind = band(noise(d), 400, 1600, 2) * np.sin(np.pi * np.clip(t(d) / d, 0, 1)) * 0.25
    x = drum + wind
    save('seven', hall(x, 0.4, 1.6))


def ambience():
    """A seamless loop: steady rain, surf breaking on the cliffs now and then, wind."""
    d = 24.0
    n = int(SR * d)
    rain = low(band(noise(d), 900, 7000, 2), 4500, 2) * 0.22
    drops = np.zeros(n)
    for i in range(1800):
        at = rng.uniform(0, d - 0.03)
        place(drops, band(noise(0.02), 2500, 8000) * env(int(SR * 0.02), 0.0005, 0.004, 5) * rng.uniform(0.05, 0.25), at)
    surf = np.zeros(n)
    for at in np.arange(0.5, d, 6.0):
        k = int(SR * 5.0)
        shape = np.sin(np.pi * np.clip(np.arange(k) / k, 0, 1)) ** 3
        place(surf, low(noise(5.0), 700, 2) * shape * 0.9, at + rng.uniform(-0.4, 0.4))
    wind = band(noise(d), 200, 700, 2) * (0.5 + 0.5 * np.sin(2 * np.pi * t(d) / 12)) * 0.35
    x = rain + drops + surf + wind
    # crossfade the ends so the loop has no seam
    k = int(SR * 2.0)
    x[:k] = x[:k] * np.linspace(0, 1, k) + x[-k:] * np.linspace(1, 0, k)
    x = x[:-k]
    save('ambience', x, -14)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for f in (dice, build, harvest, thunder, flood, volcano, ruin, turn, seven, ambience):
        f()
