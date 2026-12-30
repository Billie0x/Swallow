"""Draws the moving pictures in the README, docs/hero.svg, animations.svg and motions.svg, with the same code as the tweak. Needs a C compiler."""
import ctypes as c
import subprocess
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parent.parent
lib = Path(tempfile.mkdtemp()) / "shape.so"
subprocess.run(["cc", "-O2", "-shared", "-fPIC", "-o", lib, root / "src/GPShape.c", root / "src/GPEffect.c", root / "src/GPMotion.c", "-lm"], check=True)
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

# --- All the animations ---

class Vertex(c.Structure):
    _fields_ = [("from_", Point), ("to", Point)]


class Pieces(c.Structure):
    _fields_ = [("vertexCount", c.c_int), ("faceCount", c.c_int), ("vertices", Vertex * 1800), ("faces", c.c_uint * 4 * 500)]


class Drip(c.Structure):
    _fields_ = [(n, D) for n in "root rootHalf top shoulder x y r".split()]


shape.GPPiecesAt.argtypes = [c.c_int, c.POINTER(Setup), D, c.POINTER(Pieces)]
shape.GPDripsAt.argtypes = [c.POINTER(Setup), D, c.POINTER(Drip)]

NAMES = ["Liquid", "Vortex", "Noodles", "Pixels", "Ink", "Fold", "Burn", "Shatter", "Genie", "Glitch", "Smoke"]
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


PAINTS = ["url(#p0)", "url(#p1)", "url(#p2)", "url(#p3)", "#ff1a40bf", "#00e6ffbf", "#ffffff73", "#ff8c1a"]


def bars(v):  # what is on the card, cut to this piece of it
    u0, v0, u1, v1 = v[0].from_.x, v[0].from_.y, v[2].from_.x, v[2].from_.y
    for color, x, y, w, h in BARS:
        a, b, e, f = max(u0, x), max(v0, y), min(u1, x + w), min(v1, y + h)
        if a >= e or b >= f:
            continue

        def on(q, r):
            q, r = (q - u0) / (u1 - u0), (r - v0) / (v1 - v0)
            k = ((1 - q) * (1 - r), q * (1 - r), q * r, (1 - q) * r)
            return f"{sum(m * n.to.x for m, n in zip(k, v)):.1f} {sum(m * n.to.y for m, n in zip(k, v)):.1f}"
        yield color, "M" + "L".join((on(a, b), on(e, b), on(e, f), on(a, f))) + "Z"


def loose(effect, t):  # the animations that need their own colors, piece by piece in order
    p = Pieces()
    shape.GPPiecesAt(effect, small, t, p)
    out, run, fill = "", "", None

    def flush():
        nonlocal out, run
        if run:
            out += f'<path d="{run}" fill="{fill}"/>'
        run = ""
    for face in p.faces[:p.faceCount]:
        v = [p.vertices[i] for i in face]
        at = v[0].from_
        d = "M" + "L".join(f"{q.to.x:.1f} {q.to.y:.1f}" for q in v) + "Z"
        if at.y > 1.095:
            color = PAINTS[int(at.x * 8)]
            if color[0] == "u":
                flush()
                x, y, size = (v[0].to.x + v[2].to.x) / 2, (v[0].to.y + v[2].to.y) / 2, (v[2].to.x - v[0].to.x) / 2
                out += f'<circle cx="{x:.0f}" cy="{y:.0f}" r="{size:.1f}" fill="{color}"/>'
                continue
        elif at.y > 1.055:
            dark = max((sum(q.from_.x for q in v) / 4 - .02) / .96, 0)
            if dark < .06:
                continue
            color = f"#000000{int(min(dark, 1) * 15) * 17:02x}"
        elif effect == 7:  # a shard has one color
            x, y = sum(q.from_.x for q in v) / 4, sum(q.from_.y for q in v) / 4
            color = next((b[0] for b in BARS if b[1] - .06 < x < b[1] + b[3] + .06 and b[2] - .02 < y < b[2] + b[4] + .02), "#fff")
        else:
            color = "#fff"
        if color != fill:
            flush()
            fill = color
        run += d
        if at.y <= 1 and color == "#fff" and effect in (6, 8):  # hides the seams between its pieces
            flush()
            out = out[:-2] + ' stroke="#fff" stroke-width=".5"/>'
        if at.y <= 1 and effect != 7:
            for tint, inner in bars(v):
                flush()
                out += f'<path d="{inner}" fill="{tint}"/>'
    flush()
    return out


def pieces(effect, t):
    if effect > 5:
        return loose(effect, t)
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


soft = "".join(f'<radialGradient id="p{i}"><stop offset="0" stop-color="{a}" stop-opacity="{o}"/><stop offset=".45" stop-color="{a}" stop-opacity="{o * .55:.2f}"/><stop offset="1" stop-color="{a}" stop-opacity="0"/></radialGradient>' for i, (a, o) in enumerate((("#ff730d", 1), ("#ffd959", 1), ("#cccfd6", .62), ("#80828c", .6))))
tiles = ""
for effect, name in enumerate(NAMES):
    frames = ""
    for i in range(STEPS):
        t = min(max((i - 4) / (STEPS - 8), 0), 1)  # rests before and after
        inner = liquid(t) if effect == 0 else pieces(effect, t)
        frames += (f'<g visibility="hidden">{inner}<animate attributeName="visibility" calcMode="discrete" dur="{WHOLE:.2f}s" repeatCount="indefinite" '
                   f'values="{"visible;hidden" if i == 0 else "hidden;visible;hidden"}" '
                   f'keyTimes="{f"0;{1 / STEPS:.4f}" if i == 0 else f"0;{i / STEPS:.4f};{(i + 1) / STEPS:.4f}"}"/></g>')
    tiles += (f'<g transform="translate({10 + (effect % 6) * 198 + (effect // 6) * 99} {10 + effect // 6 * 300})"><rect width="190" height="290" rx="22" fill="url(#bg)"/><g transform="translate(5 0)">{frames}'
              f'<rect x="64" y="14" width="52" height="15" rx="7.5" stroke="#fff" stroke-opacity=".19"/></g>'
              f'<text x="95" y="272" {font} font-size="17" font-weight="600" fill="#fff" text-anchor="middle">{name}</text></g>')
svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 610" role="img" aria-label="The animations: {", ".join(NAMES)}"><defs>'
       f'<linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#3557b8"/><stop offset="1" stop-color="#0c1536"/></linearGradient>'
       f'<linearGradient id="ink" x1="0" y1="0" x2="0" y2="1"><stop offset="0"/><stop offset=".5" stop-opacity=".4"/><stop offset="1" stop-opacity="0"/></linearGradient>'
       f'{soft}</defs>{tiles}</svg>')
(root / "docs/animations.svg").write_text(svg)
print("animations.svg", len(svg) // 1024, "KB")

# --- The four motions, closing and coming back ---

class Pose(c.Structure):
    _fields_ = [(n, D) for n in "t down wide tall".split()]


class Spring(c.Structure):
    _fields_ = [("bulge", D), ("speed", D)]


shape.GPSeconds.restype, shape.GPSeconds.argtypes = D, [c.c_int, c.c_int, c.c_int, D]
shape.GPPoseAt.restype, shape.GPPoseAt.argtypes = Pose, [c.c_int, c.c_int, c.c_int, D, D]
shape.GPPosed.restype, shape.GPPosed.argtypes = Rect, [Rect, Pose]
shape.GPSpringStep.argtypes = [c.POINTER(Spring), c.c_int, D, D]
shape.GPSpringKick.argtypes = [c.POINTER(Spring), c.c_int]

MOTIONS = ["Smooth", "Bounce", "Elastic", "Snap"]
RATE, SLOW, TURN = 25, 1.7, 5.2  # pictures a second, how much slower than on the phone, seconds for one round
tiles = ""
for motion, name in enumerate(MOTIONS):
    spring, was = Spring(0, 0), 0
    times, paths, dark, island = [], [], [], {"x": [], "width": [], "height": []}
    for i in range(int(TURN * RATE) + 1):
        now = i / RATE
        go, back = now - 0.5, now - 2.5
        if back > 0:
            pose = shape.GPPoseAt(motion, 0, 1, 0, back / SLOW / shape.GPSeconds(motion, 0, 1, 0))
        else:
            pose = shape.GPPoseAt(motion, 0, 0, 0, max(go, 0) / SLOW / shape.GPSeconds(motion, 0, 0, 0))
        if (was < .45) != (pose.t < .45):
            shape.GPSpringKick(c.byref(spring), motion)
        was = pose.t
        shape.GPSpringStep(c.byref(spring), motion, .45 < pose.t < 1, 1 / RATE / SLOW)
        setup = Setup(shape.GPPosed(Rect(103, 66, 84, 172), pose), Rect(119, 14, 52, 15), 11)
        s, edge = shape.GPShapeAt(setup, pose.t), (Point * POINTS)()
        shape.GPOutline(c.byref(setup), c.byref(s), edge)
        times.append(f"{min(now / TURN, 1):.4f}")
        paths.append("M" + "L".join(f"{p.x:.1f} {p.y:.1f}" for p in edge[::3]) + "Z")
        dark.append(f"{s.darkTop:.2f}")
        b = spring.bulge
        for key, value in (("x", 119 - 3 * b), ("width", 52 + 6 * b), ("height", 15 + 3 * b)):
            island[key].append(f"{value:.1f}")
    timing = f'keyTimes="{";".join(times)}" dur="{TURN}s" repeatCount="indefinite"'
    moving = f'<animate attributeName="d" values="{";".join(paths)}" {timing}/>'
    mouth = "".join(f'<animate attributeName="{key}" values="{";".join(v)}" {timing}/>' for key, v in island.items())
    tiles += (f'<g transform="translate({10 + motion * 298} 10)"><rect width="286" height="310" rx="22" fill="url(#bg)"/>'
              f'<path d="{paths[0]}" fill="#fff">{moving}</path><path d="{paths[0]}" fill="url(#ink)" opacity="0">{moving}'
              f'<animate attributeName="opacity" values="{";".join(dark)}" {timing}/></path>'
              f'<rect x="119" y="14" width="52" height="15" rx="7.5" stroke="#fff" stroke-opacity=".19">{mouth}</rect>'
              f'<text x="143" y="290" {font} font-size="19" font-weight="600" fill="#fff" text-anchor="middle">{name}</text></g>')
svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1200 330" role="img" aria-label="The four motions: {", ".join(MOTIONS)}"><defs>'
       f'<linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#3557b8"/><stop offset="1" stop-color="#0c1536"/></linearGradient>'
       f'<linearGradient id="ink" x1="0" y1="0" x2="0" y2="1"><stop offset="0"/><stop offset=".5" stop-opacity=".4"/><stop offset="1" stop-opacity="0"/></linearGradient>'
       f'</defs>{tiles}</svg>')
(root / "docs/motions.svg").write_text(svg)
print("motions.svg", len(svg) // 1024, "KB")
