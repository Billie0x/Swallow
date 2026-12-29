"""Draws the moving pictures in the README, docs/hero.svg and docs/animations.svg, with the same code as the tweak. Needs a C compiler."""
import ctypes as c
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parent.parent
lib = Path(tempfile.mkdtemp()) / "shape.so"
subprocess.run(["cc", "-O2", "-shared", "-fPIC", "-o", lib, root / "src/GPShape.c", root / "src/GPEffect.c", "-lm"], check=True)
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
<linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#3557b8"/><stop offset=".55" stop-color="#152454"/><stop offset="1" stop-color="#04060f"/></linearGradient>
<linearGradient id="card" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff"/><stop offset="1" stop-color="#dfe7ff"/></linearGradient>
<linearGradient id="side" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8fa9f5"/><stop offset="1" stop-color="#4c7dff"/></linearGradient>
<linearGradient id="dark" x1="0" y1="0" x2="0" y2="1"><stop offset="0"/><stop offset=".5" stop-opacity=".4"/><stop offset="1" stop-opacity="0"/></linearGradient>
<clipPath id="all"><rect width="1200" height="440" rx="28"/></clipPath>
<clipPath id="phone"><rect x="620" y="30" width="540" height="600" rx="64"/></clipPath>
</defs>
<g clip-path="url(#all)">
<rect width="1200" height="440" fill="url(#bg)"/>
<text x="70" y="205" {font} font-size="92" font-weight="800" fill="#fff" letter-spacing="-2">Swallow</text>
<text x="74" y="258" {font} font-size="28" fill="#fff" opacity=".8">Swipe it up. Watch it go.</text>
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

# --- All six animations ---

class Vertex(c.Structure):
    _fields_ = [("from_", Point), ("to", Point)]


class Pieces(c.Structure):
    _fields_ = [("vertexCount", c.c_int), ("faceCount", c.c_int), ("vertices", Vertex * 1100), ("faces", c.c_uint * 4 * 420)]


class Drip(c.Structure):
    _fields_ = [(n, D) for n in "root rootHalf top shoulder x y r".split()]


shape.GPPiecesAt.argtypes = [c.c_int, c.POINTER(Setup), D, c.POINTER(Pieces)]
shape.GPDripsAt.argtypes = [c.POINTER(Setup), D, c.POINTER(Drip)]

NAMES = ["Liquid", "Vortex", "Noodles", "Pixels", "Ink", "Fold"]
STEPS, STEP = 26, 0.07  # pictures of each, and how long each one stays
WHOLE = STEPS * STEP
small = Setup(Rect(48, 66, 84, 172), Rect(64, 14, 52, 15), 11)
# What is on the card: (color, x, y, width, height) with the card as 1 x 1
BARS = [("#4c7dff", .5, .3, .38, .055), ("#4c7dff", .4, .56, .48, .055), ("#d3daea", .12, .19, .45, .055), ("#d3daea", .12, .43, .55, .055),
        ("#d3daea", .12, .69, .4, .055), ("#4c7dff", .42, .05, .16, .07)]


def liquid(t):
    s, edge = shape.GPShapeAt(small, t), (Point * POINTS)()
    shape.GPOutline(c.byref(small), c.byref(s), edge)
    d = "M" + "L".join(f"{p.x:.1f} {p.y:.1f}" for p in edge[::2]) + "Z"
    return f'<path d="{d}" fill="#fff"/><path d="{d}" fill="url(#ink)" opacity="{s.darkTop:.2f}"/>'


def pieces(effect, t):
    p = Pieces()
    shape.GPPiecesAt(effect, small, t, p)
    paper, back, colored, shadows = [], [], {}, []
    for face in p.faces[:p.faceCount]:
        v = [p.vertices[i] for i in face]
        d = "M" + "L".join(f"{q.to.x:.1f} {q.to.y:.1f}" for q in v) + "Z"
        at = v[0].from_.y
        if at > 1.05:
            dark = max((sum(q.from_.x for q in v) / 4 - .02) / .96, 0)
            if dark > .06:
                shadows.append((d, dark))
            continue
        if at > 1:
            back.append(d)
            shadows.append((d, 0))
            continue
        paper.append(d)
        # Bars, cut to this piece of the picture
        u0, v0, u1, v1 = v[0].from_.x, v[0].from_.y, v[2].from_.x, v[2].from_.y
        for color, x, y, w, h in BARS:
            a, b, e, f = max(u0, x), max(v0, y), min(u1, x + w), min(v1, y + h)
            if a >= e or b >= f:
                continue

            def on(q, r):
                q, r = (q - u0) / (u1 - u0), (r - v0) / (v1 - v0)
                X = [v[i].to.x for i in range(4)]
                Y = [v[i].to.y for i in range(4)]
                k = ((1 - q) * (1 - r), q * (1 - r), q * r, (1 - q) * r)
                return f"{sum(m * n for m, n in zip(k, X)):.1f} {sum(m * n for m, n in zip(k, Y)):.1f}"
            colored.setdefault(color, []).append("M" + "L".join((on(a, b), on(e, b), on(e, f), on(a, f))) + "Z")
    out = f'<path d="{"".join(paper)}" fill="#fff" stroke="#fff" stroke-width=".4"/>' if paper else ""
    out += "".join(f'<path d="{"".join(d)}" fill="{color}"/>' for color, d in colored.items())
    if back:  # Fold: each sheet with its own shadow
        lit = dict(shadows)
        out += "".join(f'<path d="{d}" fill="#e6eaf4"/><path d="{d}" opacity="{lit[d]:.2f}"/>' for d in back)
    else:
        out += "".join(f'<path d="{d}" opacity="{dark:.2f}"/>' for d, dark in shadows)
    if effect == 4:
        drips = (Drip * 7)()
        for d in drips[:shape.GPDripsAt(small, t, drips)]:
            m, l, r = (d.top + d.shoulder) / 2, d.x - d.r, d.x + d.r
            out += (f'<path d="M{d.root - d.rootHalf:.1f} {d.top:.1f}C{d.root - d.rootHalf:.1f} {m:.1f} {l:.1f} {m:.1f} {l:.1f} {d.shoulder:.1f}V{d.y - d.r:.1f}'
                    f'A{d.r:.1f} {d.r:.1f} 0 0 0 {r:.1f} {d.y - d.r:.1f}V{d.shoulder:.1f}C{r:.1f} {m:.1f} {d.root + d.rootHalf:.1f} {m:.1f} {d.root + d.rootHalf:.1f} {d.top:.1f}Z"/>')
    return out


tiles = ""
for effect, name in enumerate(NAMES):
    frames = ""
    for i in range(STEPS):
        t = min(max((i - 4) / (STEPS - 8), 0), 1)  # rests before and after
        inner = liquid(t) if effect == 0 else pieces(effect, t)
        frames += (f'<g visibility="hidden">{inner}<animate attributeName="visibility" calcMode="discrete" dur="{WHOLE:.2f}s" repeatCount="indefinite" '
                   f'values="{"visible;hidden" if i == 0 else "hidden;visible;hidden"}" '
                   f'keyTimes="{f"0;{1 / STEPS:.4f}" if i == 0 else f"0;{i / STEPS:.4f};{(i + 1) / STEPS:.4f}"}"/></g>')
    tiles += (f'<g transform="translate({10 + effect * 198} 10)"><rect width="190" height="290" rx="22" fill="url(#bg)"/><g transform="translate(5 0)">{frames}'
              f'<rect x="64" y="14" width="52" height="15" rx="7.5" stroke="#fff" stroke-opacity=".19"/></g>'
              f'<text x="95" y="272" {font} font-size="17" font-weight="600" fill="#fff" text-anchor="middle">{name}</text></g>')
svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 310" role="img" aria-label="The six animations: {", ".join(NAMES)}"><defs>'
       f'<linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#3557b8"/><stop offset="1" stop-color="#0c1536"/></linearGradient>'
       f'<linearGradient id="ink" x1="0" y1="0" x2="0" y2="1"><stop offset="0"/><stop offset=".5" stop-opacity=".4"/><stop offset="1" stop-opacity="0"/></linearGradient>'
       f'</defs>{tiles}</svg>')
(root / "docs/animations.svg").write_text(svg)
print("animations.svg", len(svg) // 1024, "KB")