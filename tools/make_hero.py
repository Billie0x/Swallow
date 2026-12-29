"""Draws docs/hero.svg, the moving picture in the README, with the same shape code as the tweak. Needs a C compiler."""
import ctypes as c
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parent.parent
lib = Path(tempfile.mkdtemp()) / "shape.so"
subprocess.run(["cc", "-O2", "-shared", "-fPIC", "-o", lib, root / "src/GPShape.c", "-lm"], check=True)
shape = c.CDLL(str(lib))
D = c.c_double
POINTS = 128


class Point(c.Structure):
    _fields_ = [("x", D), ("y", D)]


class Rect(c.Structure):
    _fields_ = [("x", D), ("y", D), ("w", D), ("h", D)]


class Setup(c.Structure):
    _fields_ = [("card", Rect), ("island", Rect), ("corner", D)]


class Shape(c.Structure):
    _fields_ = [(n, D) for n in "top bottom neck body neckX bodyX attach darkTop darkBottom".split()]


shape.GPShapeAt.restype = Shape
shape.GPShapeAt.argtypes = [c.POINTER(Setup), D]

LOOP = 7.0
ISLAND = Rect(835, 52, 110, 32)


def ease(x):
    x = min(max(x, 0), 1)
    return x * x * (3 - 2 * x)


def progress(time, delay):
    """How far a card is into the island: pulled, held, swallowed, away, poured back."""
    if time < 4.6:
        pulled = 0.32 * ease((time - 1.0) / 0.9)
        gone = (time - 2.3 - delay) / 0.5
        return pulled if gone < 0 else min(0.32 + 0.68 * gone, 1)
    back = min(max((time - 4.6 - (0.3 - delay)) / 0.55, 0), 1)
    return (1 - back) * (1 - back * 0.35)


def card(x, y, w, h, fill, delay):
    setup = Setup(Rect(x, y, w, h), ISLAND, 24)
    frames, paths, dark, seen = [], [], [], None
    for i in range(int(LOOP * 30) + 1):
        time = i / 30
        t = progress(time, delay)
        after = progress(time + 1 / 30, delay)
        if t == seen and after == t and time < LOOP:  # nothing moves here
            continue
        seen = t
        s = shape.GPShapeAt(setup, t)
        edge = (Point * POINTS)()
        shape.GPOutline(c.byref(setup), c.byref(s), edge)
        frames.append(f"{time / LOOP:.4f}")
        paths.append("M" + "L".join(f"{p.x:.0f} {p.y:.0f}" if i % 2 else f"{p.x:.1f} {p.y:.1f}" for i, p in enumerate(edge[::2])) + "Z")
        dark.append(f"{s.darkTop:.2f}")
    frames[-1] = "1"
    times = f'keyTimes="{";".join(frames)}" dur="{LOOP}s" repeatCount="indefinite"'
    moving = f'<animate attributeName="d" values="{";".join(paths)}" {times}/>'
    return (f'<path d="{paths[0]}" fill="{fill}">{moving}</path>'
            f'<path d="{paths[0]}" fill="url(#dark)" opacity="0">{moving}'
            f'<animate attributeName="opacity" values="{";".join(dark)}" {times}/></path>')


def shown(a, b, inner):
    k = [0, a / LOOP, (a + .25) / LOOP, b / LOOP, (b + .25) / LOOP, 1]
    return (f'<g opacity="0">{inner}<animate attributeName="opacity" values="0;0;1;1;0;0" '
            f'keyTimes="{";".join(f"{x:.4f}" for x in k)}" dur="{LOOP}s" repeatCount="indefinite"/></g>')


font = "font-family=\"-apple-system,BlinkMacSystemFont,'Segoe UI',Helvetica,Arial,sans-serif\""
sides = card(562, 150, 188, 400, "url(#side)", 0.13) + card(1030, 150, 188, 400, "url(#side)", 0.26)
middle = card(770, 130, 240, 480, "url(#card)", 0)
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 440" role="img" aria-label="Swallow: app cards are pulled into the Dynamic Island and poured back out">
<defs>
<linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#5c52ed"/><stop offset=".55" stop-color="#7a2b8c"/><stop offset="1" stop-color="#140d29"/></linearGradient>
<linearGradient id="card" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#73c2ff"/><stop offset=".75" stop-color="#ff8cc7"/></linearGradient>
<linearGradient id="side" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#cdb8ff"/><stop offset="1" stop-color="#8f6fe0"/></linearGradient>
<linearGradient id="dark" x1="0" y1="0" x2="0" y2="1"><stop offset="0"/><stop offset=".5" stop-opacity=".4"/><stop offset="1" stop-opacity="0"/></linearGradient>
<clipPath id="all"><rect width="1200" height="440" rx="28"/></clipPath>
<clipPath id="phone"><rect x="620" y="30" width="540" height="600" rx="64"/></clipPath>
</defs>
<g clip-path="url(#all)">
<rect width="1200" height="440" fill="url(#bg)"/>
<text x="70" y="205" {font} font-size="92" font-weight="800" fill="#fff" letter-spacing="-2">Swallow</text>
<text x="74" y="258" {font} font-size="28" fill="#fff" opacity=".8">Feed your apps to the island.</text>
<g {font} font-size="21" font-weight="600" fill="#fff">
{shown(0.7, 2.3, '<text x="74" y="318">Pinch the cards together…</text>')}
{shown(2.6, 4.2, '<text x="74" y="318">…and they are all swallowed.</text>')}
{shown(4.6, 6.4, '<text x="74" y="318">Changed your mind? Bring them back.</text>')}
</g>
<g clip-path="url(#phone)">
<rect x="620" y="30" width="540" height="600" fill="#fff" opacity=".1"/>
{sides}{middle}
</g>
<rect x="620.75" y="30.75" width="538.5" height="600" rx="63" fill="none" stroke="#fff" stroke-opacity=".28" stroke-width="1.5"/>
<rect x="{ISLAND.x}" y="{ISLAND.y}" width="{ISLAND.w}" height="{ISLAND.h}" rx="16"/>
</g>
</svg>'''
(root / "docs/hero.svg").write_text(svg)
print("hero.svg", len(svg) // 1024, "KB")