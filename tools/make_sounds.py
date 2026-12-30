"""Makes every sound from scratch:  python3 tools/make_sounds.py

Written to assets/sound_N.wav, in the order of GPSound.h. Standard library only.
"""
import math
import random
import struct
import wave
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "assets"
RATE = 22050
TAU = 2 * math.pi


class Sound:
    def __init__(self, seconds, seed):
        self.out = [0.0] * int(RATE * seconds)
        self.random = random.Random(seed)  # the same sound every time

    def tone(self, start, seconds, pitch, loud, shape=math.sin):
        """pitch and loud: functions of 0 to 1 over the tone"""
        phase, first, n = 0.0, int(start * RATE), int(seconds * RATE)
        for i in range(n):
            if first + i >= len(self.out):
                break
            x = i / n
            phase += TAU * pitch(x) / RATE
            self.out[first + i] += shape(phase) * loud(x)

    def noise(self, start, seconds, center, width, loud):
        """Noise through a band filter whose center moves"""
        first, n, low, band = int(start * RATE), int(seconds * RATE), 0.0, 0.0
        for i in range(n):
            if first + i >= len(self.out):
                break
            x = i / n
            f = 2 * math.sin(math.pi * min(center(x), RATE / 6) / RATE)
            high = self.random.uniform(-1, 1) - low - width * band
            band += f * high
            low += f * band
            self.out[first + i] += band * loud(x)

    def save(self, number, peak=0.7):
        top = max(map(abs, self.out)) or 1
        fade = int(RATE * 0.012)
        n = len(self.out)
        data = [v / top * peak * min(1, i / 40, (n - 1 - i) / fade) for i, v in enumerate(self.out)]
        with wave.open(str(OUT / f"sound_{number}.wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(b"".join(struct.pack("<h", round(v * 32767)) for v in data))


def line(a, b, power=1.0):
    return lambda x: a + (b - a) * x ** power


def hump(loud, at=0.3):  # up until `at`, then down
    return lambda x: loud * (x / at if x < at else (1 - x) / (1 - at)) ** 1.5


def fall(loud, speed=5.0):
    return lambda x: loud * math.exp(-speed * x) * (1 - x)


def square(p):
    return 0.6 if math.sin(p) > 0 else -0.6


def buzz(p):
    return sum(math.sin(p * k) / k for k in range(1, 7)) * 0.6


OUT.mkdir(exist_ok=True)

s = Sound(0.36, 1)  # Liquid: a gulp
s.tone(0.00, 0.13, line(330, 150, 0.6), hump(0.8, 0.2))
s.tone(0.11, 0.20, lambda x: 130 + 420 * x ** 2.2, hump(1.0, 0.45))
s.noise(0.02, 0.2, line(900, 300), 0.5, hump(0.12))
s.save(0)

s = Sound(0.55, 2)  # Vortex: wind that spins up
s.noise(0, 0.55, lambda x: 350 + 1700 * x + 260 * math.sin(TAU * 7 * x * (1 + x)), 0.18, hump(1.0, 0.7))
s.save(1, 0.6)

s = Sound(0.5, 3)  # Noodles: a slurp
s.noise(0, 0.42, lambda x: 700 + 1900 * x ** 1.5, 0.22, lambda x: hump(1.0, 0.75)(x) * (0.55 + 0.45 * math.sin(TAU * 26 * x)))
s.tone(0.40, 0.08, line(500, 1500), hump(0.9))
s.save(2, 0.6)

s = Sound(0.55, 4)  # Pixels: an old arcade game
for i, note in enumerate((988, 784, 1175, 880, 1319, 1047, 1568, 2093)):
    s.tone(i * 0.058, 0.055, line(note, note), fall(0.7, 2), square)
s.save(3, 0.35)

s = Sound(0.62, 5)  # Ink: drops
for at, low, loud in ((0.00, 420, 0.7), (0.16, 330, 0.9), (0.27, 510, 0.6), (0.42, 250, 1.0)):
    s.tone(at, 0.12, lambda x, low=low: low * (1 + 1.3 * x ** 1.6), fall(loud, 4))
s.save(4)

s = Sound(0.6, 6)  # Fold: paper, three times
for at in (0.0, 0.18, 0.36):
    s.noise(at, 0.13, line(2300, 3300), 0.9, lambda x: hump(1.0, 0.35)(x) * (0.6 + 0.4 * math.sin(97 * x) * math.sin(41 * x)))
s.save(5, 0.5)

s = Sound(0.85, 7)  # Burn: a crackling fire
s.noise(0, 0.85, line(260, 520), 0.7, hump(0.5, 0.35))
for i in range(46):
    s.noise(s.random.uniform(0.02, 0.78), s.random.uniform(0.004, 0.014), line(s.random.uniform(1200, 3400), 900), 0.5, fall(s.random.uniform(0.4, 2.2), 4))
s.save(6, 0.65)

s = Sound(0.75, 8)  # Shatter: glass
s.noise(0, 0.05, line(3500, 2500), 0.6, fall(2.5, 5))
for i in range(34):
    at = 0.012 + s.random.random() ** 1.7 * 0.5
    pitch = s.random.uniform(2300, 7400)
    s.tone(at, s.random.uniform(0.05, 0.2), line(pitch, pitch * 0.995), fall(s.random.uniform(0.15, 0.6) * (1.1 - at), 6))
s.save(7, 0.55)

s = Sound(0.55, 9)  # Genie: a magic whoosh
s.noise(0, 0.5, line(500, 2600, 1.6), 0.3, hump(0.7, 0.6))
for i, note in enumerate((1047, 1319, 1568, 2093, 2637)):
    s.tone(0.1 + i * 0.06, 0.2, line(note, note), fall(0.35, 4))
s.save(8, 0.55)

s = Sound(0.5, 10)  # Glitch: a broken signal
at = 0.0
while at < 0.44:
    long, pitch = s.random.uniform(0.018, 0.055), s.random.choice((95, 190, 440, 1240, 2480, 3300))
    if s.random.random() < 0.65:
        s.tone(at, long, line(pitch, pitch), line(0.7, 0.7), square)
    else:
        s.noise(at, long, line(pitch * 1.5 + 400, 900), 0.8, line(1.2, 1.2))
    at += long + s.random.uniform(0, 0.022)
s.save(9, 0.32)

s = Sound(0.7, 11)  # Smoke: a breath in
s.noise(0, 0.7, line(420, 1500, 1.4), 0.55, hump(1.0, 0.72))
s.save(10, 0.45)

s = Sound(0.5, 12)  # The burp
s.tone(0, 0.46, lambda x: 118 - 42 * x + 9 * math.sin(TAU * 11 * x), lambda x: hump(1.0, 0.22)(x) * (0.72 + 0.28 * math.sin(TAU * 17 * x)), buzz)
s.noise(0, 0.42, line(520, 300), 0.4, hump(0.35, 0.3))
s.save(11, 0.75)

s = Sound(0.14, 13)  # Out it pops
s.tone(0, 0.12, line(260, 900, 0.7), fall(1.0, 3))
s.save(12, 0.6)
print("sounds:", sum(f.stat().st_size for f in OUT.glob("sound_*.wav")) // 1024, "KB")
