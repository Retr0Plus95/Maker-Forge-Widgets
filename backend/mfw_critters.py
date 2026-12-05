#!/usr/bin/env python3
"""Maker Forge Critters — the cats that stand for each AI in the console.

Original low-poly cats in a late-90s console style (flat-shaded facets lit from the top-left,
dithering, slight vertex wobble, chunky pixels from rendering small and scaling up), with real cat
proportions and coats. The coat tells the AI family; the collar carries the model's own colour.

    ember  Ember — Claude: ginger tabby          fox    Kit — Qwen: calico
    gem    Gemmy — Gemma: grey, green eyes        llama  Lulu — Llama: brown tabby
    owl    Hoot — Phi: tuxedo                     whale  Bubbles — DeepSeek: Siamese, blue eyes
    blob   Blip — anything else: black cat, yellow eyes

Frames: 0 idle, 1 blink, 2 hop, 3 wobble, 4/5 walking steps, 6 asleep, 7/8 tail swish,
9/10 look left/right, 11 yawn, 12 stretch, 13 ear twitch, 14 happy (with a heart).
"""
import math
import re

FRAMES = 15


def kind_for(engine, model=None):
    if engine == "claude":
        return "ember"
    m = (model or "").lower()
    for key, kind in (("qwen", "fox"), ("gemma", "gem"), ("llama", "llama"), ("phi", "owl"),
                      ("deepseek", "whale")):
        if m.startswith(key):
            return kind
    return "blob"


NAMES = {"ember": "Ember", "fox": "Kit", "gem": "Gemmy", "llama": "Lulu", "owl": "Hoot",
         "whale": "Bubbles", "blob": "Blip"}


def _rgb(hex_):
    hex_ = hex_.lstrip("#")
    return tuple(int(hex_[i:i + 2], 16) for i in (0, 2, 4))


def _hex(rgb):
    return "#" + "".join(f"{max(0, min(255, int(c))):02x}" for c in rgb)


def shade(hex_, f):
    """f > 0 mixes towards white, f < 0 towards a deep purple-black (warmer than plain black)."""
    r, g, b = _rgb(hex_)
    if f >= 0:
        return _hex((r + (255 - r) * f, g + (255 - g) * f, b + (255 - b) * f))
    f = -f
    return _hex((r + (24 - r) * f, g + (16 - g) * f, b + (40 - b) * f))


def _jitter(frame, i):
    """PS1-style vertex wobble: tiny, deterministic offsets that change only on the wobble frame."""
    if frame != 3:
        return 0.0, 0.0
    return math.sin(i * 12.9898) * 0.9, math.cos(i * 78.233) * 0.9


def _poly(points, fill, extra=""):
    pts = " ".join(f"{x:.1f},{y:.1f}" for x, y in points)
    return f'<polygon points="{pts}" fill="{fill}" {extra}/>'


# Coat per kind: (pattern, base fur, markings, light fur, eye colour)
COATS = {
    "ember": ("tabby", "#d9853b", "#9c4f1c", "#f4dcb4", "#e0b030"),     # ginger tabby
    "fox":   ("calico", "#f2ece2", "#d9853b", "#f2ece2", "#c9a227"),    # calico (+ black patches)
    "gem":   ("solid", "#8b9099", "#6d727b", "#c7cbd2", "#86d27a"),     # grey
    "llama": ("tabby", "#8a7356", "#3d3226", "#d9c8ad", "#d1a33a"),     # brown tabby
    "owl":   ("tuxedo", "#2a2730", "#2a2730", "#f2efe9", "#9bd36b"),    # tuxedo
    "whale": ("points", "#efe3cf", "#4a3426", "#f7efe2", "#5aa9ff"),    # siamese
    "blob":  ("solid", "#2e2a33", "#24212a", "#45404c", "#f2c94c"),     # black cat
    "snow":  ("solid", "#efeae2", "#d8d0c4", "#fbf8f3", "#5aa9ff"),     # white
    "misty": ("tabby", "#8f97a3", "#545b68", "#dfe3e8", "#86d27a"),     # silver tabby
    "cream": ("tabby", "#e8c893", "#c99a5b", "#fbeed6", "#c9822a"),     # cream
    "socks": ("tuxedo", "#5f646e", "#5f646e", "#f2efe9", "#e0b030"),    # grey with white socks
    "cocoa": ("points", "#d9c4a8", "#6b4a35", "#efe3cf", "#6fc3e8"),    # chocolate point
    "sable": ("calico", "#f0e4d2", "#b5653a", "#f4ece0", "#86d27a"),    # dusky calico
}
CALICO_BLACK = "#2e2a2a"


def _facets(color, frame, cx, cy, rx, ry, sides, seed=0, bottom_wide=0.0):
    """A faceted shape (low-poly): a fan of triangles shaded by facing, lit from the top-left."""
    pts = []
    for i in range(sides):
        a = -math.pi / 2 + i * 2 * math.pi / sides
        jx, jy = _jitter(frame, i + seed)
        widen = 1 + bottom_wide * max(0, math.sin(a))          # pear shapes: wider at the bottom
        pts.append((cx + rx * widen * math.cos(a) + jx, cy + ry * math.sin(a) + jy))
    hub = (cx - rx * 0.2, cy - ry * 0.28)
    out = []
    for i in range(sides):
        p, q = pts[i], pts[(i + 1) % sides]
        mx, my = (p[0] + q[0]) / 2 - cx, (p[1] + q[1]) / 2 - cy
        light = (-mx * 0.7 - my * 0.7) / max(1, math.hypot(mx, my))
        out.append(_poly([hub, p, q], shade(color, 0.3 * light if light > 0 else 0.42 * light)))
    return out, pts


def critter_svg(kind, color, frame=0, size=64):
    """A sitting low-poly cat, front view. `kind` picks the coat; `color` is its collar."""
    pattern, fur, mark, light, eye = COATS.get(kind, COATS["blob"])
    blink = frame in (1, 6, 11)
    hop = frame == 2
    sleep = frame == 6
    yawn = frame == 11
    stretch = frame == 12
    twitch = frame == 13
    happy = frame == 14
    look = {9: -1.3, 10: 1.3}.get(frame, 0)
    step = {4: -1, 5: 1}.get(frame, 0)
    ink = "#141018"
    pink = "#e8949f"
    points = pattern == "points"
    tux = pattern == "tuxedo"
    p = []

    p.append(f'<ellipse cx="32" cy="60" rx="{12 if hop else 15}" ry="2.6" fill="#000" opacity=".35"/>')
    if hop:
        p.append('<g transform="translate(0,-5) translate(32,44) scale(1.03,0.96) translate(-32,-44)">')
    elif sleep:
        p.append('<g transform="translate(0,3) translate(32,44) scale(1.05,0.92) translate(-32,-44)">')
    elif stretch:
        p.append('<g transform="translate(0,4) translate(32,44) scale(1.13,0.86) translate(-32,-44)">')
    elif happy:
        p.append('<g transform="translate(0,-1.5)">')
    else:
        p.append("<g>")

    # --- tail, wrapped round the front paws (sways while walking) -----------------
    sway = {4: -2.5, 5: 2.5, 3: 1, 7: -5, 8: 5, 14: 3}.get(frame, 0)
    tail_col = mark if points else (CALICO_BLACK if pattern == "calico" else fur)
    seg = [(36, 58.5), (45, 58), (51, 54), (54 + sway * 0.4, 47), (54 + sway, 41)]
    for i in range(len(seg) - 1):
        (x1, y1), (x2, y2) = seg[i], seg[i + 1]
        w1, w2 = 2.6 - i * 0.3, 2.6 - (i + 1) * 0.3
        nx, ny = -(y2 - y1), (x2 - x1)
        d = max(1, math.hypot(nx, ny))
        nx, ny = nx / d, ny / d
        p.append(_poly([(x1 + nx * w1, y1 + ny * w1), (x2 + nx * w2, y2 + ny * w2),
                        (x2 - nx * w2, y2 - ny * w2), (x1 - nx * w1, y1 - ny * w1)],
                       shade(tail_col, -0.1 - 0.08 * i)))
        if pattern == "tabby" and i % 1 == 0:                           # tail rings
            p.append(_poly([(x2 + nx * w2, y2 + ny * w2), (x2 - nx * w2, y2 - ny * w2),
                            (x2 - nx * w2 + (x1 - x2) * .3, y2 - ny * w2 + (y1 - y2) * .3)], mark))
    if tux:
        p.append(f'<circle cx="{seg[-1][0]}" cy="{seg[-1][1]}" r="1.6" fill="{light}"/>')

    # --- body: haunches and chest -------------------------------------------------
    body, _ = _facets(fur, frame, 32, 47, 11.5, 11, 10, seed=3, bottom_wide=0.25)
    p += body
    if pattern == "tabby":
        for y in (42, 47, 52):                                          # flank stripes
            p.append(_poly([(21.5, y), (25, y - 1), (24.5, y + 1.6)], mark))
            p.append(_poly([(42.5, y), (39, y - 1), (39.5, y + 1.6)], mark))
    if pattern == "calico":
        p.append(_poly([(36, 40), (43, 43), (43, 51), (37, 48)], CALICO_BLACK))
        p.append(_poly([(21, 46), (27, 44), (27, 53), (22, 54)], mark))
    chest = light if (tux or pattern in ("tabby", "calico")) else shade(fur, 0.18)
    p.append(_poly([(27.5, 37), (36.5, 37), (35, 50), (32, 52), (29, 50)], chest))

    # front legs and paws (one lifts while walking)
    for x, lift in ((27, step < 0), (34, step > 0)):
        top, foot = 44, (55 if lift else 57.5)
        leg = mark if points else fur
        p.append(_poly([(x, top), (x + 3.4, top), (x + 3.2, foot - 1), (x + 0.2, foot - 1)], shade(leg, -0.05)))
        paw = light if (tux or pattern == "calico") else (mark if points else shade(fur, 0.1))
        p.append(_poly([(x - 0.6, foot - 1.6), (x + 4, foot - 1.6), (x + 4.2, foot + 0.6), (x - 0.8, foot + 0.6)], paw))
        p.append(f'<line x1="{x + 1.3}" y1="{foot - 0.6}" x2="{x + 1.3}" y2="{foot + 0.6}" stroke="{shade(paw, -0.4)}" stroke-width=".5"/>')
        p.append(f'<line x1="{x + 2.6}" y1="{foot - 0.6}" x2="{x + 2.6}" y2="{foot + 0.6}" stroke="{shade(paw, -0.4)}" stroke-width=".5"/>')

    # collar in the AI's colour, with a small tag
    p.append(_poly([(25.5, 34.5), (38.5, 34.5), (38, 36.6), (26, 36.6)], color))
    p.append(f'<circle cx="32" cy="38.4" r="1.6" fill="{shade(color, 0.45)}"/>')

    # --- ears: tall triangles, darker rim, pink inside -------------------------------
    ear_col = mark if points else (CALICO_BLACK if pattern == "calico" else fur)
    left_tip = (19.5, 10.5) if twitch else (22.6, 6.5)              # the left ear flicks sideways
    for (a, b, c), lit in ((((21, 21), left_tip, (29.5, 15)), 0.12), (((43, 21), (41.4, 6.5), (34.5, 15)), -0.18)):
        p.append(_poly([a, (b[0] - 0.6 if b[0] < 32 else b[0] + 0.6, b[1] + 1.2), b,
                        (b[0] + 0.8 if b[0] < 32 else b[0] - 0.8, b[1] + 0.8), c], shade(ear_col, lit)))
        inner = [((a[0] * 3 + c[0]) / 4, (a[1] * 3 + c[1]) / 4 - 1), (b[0] + (1.3 if b[0] < 32 else -1.3), b[1] + 4),
                 ((a[0] + c[0] * 2) / 3, (a[1] + c[1] * 2) / 3 + 0.5)]
        p.append(_poly(inner, pink))

    # --- head ----------------------------------------------------------------------
    head_y = 25 + (3 if sleep else 0) + (-1.5 if yawn else 0) + (2 if stretch else 0)
    head, outline = _facets(fur, frame, 32, head_y, 12, 10, 12, bottom_wide=0.12)
    p += head
    clip = " ".join(f"{x:.1f},{y:.1f}" for x, y in outline)
    if pattern == "calico":
        p.append(_poly([outline[0], outline[1], outline[2], outline[3], (33, head_y + 2), (32, head_y - 4)], mark))
        p.append(_poly([outline[9], outline[10], outline[11], (29, head_y - 5)], CALICO_BLACK))
    if points:                                                           # siamese mask
        p.append(f'<ellipse cx="32" cy="{head_y + 3}" rx="7.5" ry="6" fill="{mark}" opacity=".85"/>')
    if pattern == "tabby":                                               # the forehead "M" and cheek stripes
        for x in (29, 32, 35):
            p.append(_poly([(x - 0.9, head_y - 9), (x + 0.9, head_y - 9), (x, head_y - 4.5)], mark))
        for x, d in ((21.5, 1), (42.5, -1)):
            p.append(_poly([(x, head_y + 1), (x + 3.5 * d, head_y + 0.2), (x + 3 * d, head_y + 1.6)], mark))
    p.append(f'<polygon points="{clip}" fill="url(#dither)"/>')

    # muzzle
    muzzle = light if pattern in ("tabby", "calico", "tuxedo") else shade(fur, 0.22)
    if points:
        muzzle = shade(mark, 0.15)
    if tux:
        p.append(_poly([(32, head_y - 2), (37.5, head_y + 6), (32, head_y + 9.5), (26.5, head_y + 6)], light))
    p.append(f'<ellipse cx="29.6" cy="{head_y + 5}" rx="3" ry="2.3" fill="{muzzle}"/>')
    p.append(f'<ellipse cx="34.4" cy="{head_y + 5}" rx="3" ry="2.3" fill="{muzzle}"/>')
    p.append(f'<ellipse cx="32" cy="{head_y + 6.6}" rx="2" ry="1.3" fill="{shade(muzzle, -0.1)}"/>')
    p.append(_poly([(30.6, head_y + 3), (33.4, head_y + 3), (32, head_y + 4.6)], pink))          # nose
    if yawn:                                                            # wide-open mouth and tongue
        p.append(f'<ellipse cx="32" cy="{head_y + 7.4}" rx="2.6" ry="3" fill="{ink}"/>')
        p.append(f'<ellipse cx="32" cy="{head_y + 8.8}" rx="1.6" ry="1.2" fill="{pink}"/>')
    else:
        p.append(f'<path d="M32 {head_y + 4.6} L32 {head_y + 5.6} M32 {head_y + 5.6} Q30.6 {head_y + 7} 29.4 '
                 f'{head_y + 6} M32 {head_y + 5.6} Q33.4 {head_y + 7} 34.6 {head_y + 6}" stroke="{ink}" '
                 f'stroke-width=".7" fill="none" stroke-linecap="round"/>')

    # eyes: almond, coloured iris, slit pupil
    for x in (27.3, 36.7):
        ey = head_y - 0.5
        if happy:                                                       # ^ ^ eyes
            p.append(f'<path d="M{x - 2.6} {ey + 0.8} Q{x} {ey - 2.4} {x + 2.6} {ey + 0.8}" stroke="{ink}" '
                     f'stroke-width="1.2" fill="none" stroke-linecap="round"/>')
            continue
        if blink:
            p.append(f'<path d="M{x - 2.8} {ey} Q{x} {ey + 1.6} {x + 2.8} {ey}" stroke="{ink}" '
                     f'stroke-width="1.1" fill="none" stroke-linecap="round"/>')
            continue
        p.append(_poly([(x - 3, ey), (x - 1.2, ey - 2), (x + 1.6, ey - 1.9), (x + 3, ey - 0.2),
                        (x + 1.4, ey + 1.8), (x - 1.4, ey + 1.7)], eye))
        p.append(_poly([(x - 3, ey), (x - 1.2, ey - 2), (x + 1.6, ey - 1.9), (x + 3, ey - 0.2)],
                       shade(eye, -0.35)))                              # upper-lid shadow
        p.append(f'<ellipse cx="{x + look}" cy="{ey}" rx=".8" ry="1.8" fill="{ink}"/>')
        p.append(f'<rect x="{x - 1.6 + look}" y="{ey - 1.5}" width="1" height="1" fill="#fff"/>')

    # whiskers
    wc = "#f5f2ea" if fur not in ("#f2ece2", "#efe3cf") else "#9a9080"
    for dy, tip in ((-0.6, -2.2), (0.4, 0), (1.4, 2.2)):
        y = head_y + 5 + dy
        p.append(f'<line x1="27" y1="{y}" x2="15.5" y2="{y + tip}" stroke="{wc}" stroke-width=".45" opacity=".9"/>')
        p.append(f'<line x1="37" y1="{y}" x2="48.5" y2="{y + tip}" stroke="{wc}" stroke-width=".45" opacity=".9"/>')

    if happy:                                                           # a little heart
        p.append('<path d="M49 9 C49 6.5 52.5 6 53 8.6 C53.5 6 57 6.5 57 9 C57 11.5 53 13.8 53 14.6 '
                 'C53 13.8 49 11.5 49 9 Z" fill="#ff5d8f"/>')
    if sleep:
        zc = "#c9c2d6"
        p.append(f'<text x="44" y="14" font-family="monospace" font-size="8" font-weight="bold" fill="{zc}">z</text>')
        p.append(f'<text x="50" y="8" font-family="monospace" font-size="5.5" font-weight="bold" fill="{zc}">z</text>')
    p.append("</g>")
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 64 64" '
            f'shape-rendering="crispEdges">'
            '<defs><pattern id="dither" width="2" height="2" patternUnits="userSpaceOnUse">'
            '<rect width="1" height="1" fill="#000" opacity=".1"/>'
            '<rect x="1" y="1" width="1" height="1" fill="#fff" opacity=".05"/></pattern></defs>'
            + "".join(p) + "</svg>")


SIDE_FRAMES = 10      # 0 stand, 1-4 walk, 5 crouch, 6 leap, 7 fall, 8 sit, 9 wash a paw


def _limb(pts, w0, w1, color):
    """A tapering leg or tail through the points."""
    out, n = [], len(pts) - 1
    for i in range(n):
        (x1, y1), (x2, y2) = pts[i], pts[i + 1]
        a, b = w0 + (w1 - w0) * i / n, w0 + (w1 - w0) * (i + 1) / n
        d = max(1, math.hypot(x2 - x1, y2 - y1))
        nx, ny = -(y2 - y1) / d, (x2 - x1) / d
        out.append(_poly([(x1 + nx * a, y1 + ny * a), (x2 + nx * b, y2 + ny * b),
                          (x2 - nx * b, y2 - ny * b), (x1 - nx * a, y1 - ny * a)], shade(color, -0.05 * i)))
    return out


def side_svg(kind, color, frame=0, size=64):
    """The same cats from the side, facing right: standing, walking, jumping (for the bar's platforms)."""
    pattern, fur, mark, light, eye = COATS.get(kind, COATS["blob"])
    points, tux = pattern == "points", pattern == "tuxedo"
    leg, tail = (mark, mark) if points else (fur, CALICO_BLACK if pattern == "calico" else fur)
    paw = light if (tux or pattern == "calico") else (mark if points else shade(fur, 0.1))
    sit, crouch, leap, fall = frame in (8, 9), frame == 5, frame == 6, frame == 7
    by = {5: 46, 6: 38, 7: 40, 8: 45, 9: 45}.get(frame, 42)           # the body's middle
    bob = -0.8 if frame in (2, 4) else 0
    hx, hy = {5: (48, 39), 6: (50, 27), 7: (50, 40), 8: (44, 25), 9: (45, 28)}.get(frame, (49, 30 + bob))
    p = [] if leap or fall else ['<ellipse cx="31" cy="61" rx="19" ry="2" fill="#000" opacity=".3"/>']
    tip = {1: (3, 25), 2: (6, 22), 3: (3, 25), 4: (1, 28), 5: (2, 47), 6: (2, 50), 7: (6, 17), 8: (4, 55), 9: (4, 52)}.get(frame, (5, 23))
    p += _limb([(16, by - 2), (9, by - 4 if not sit else 57), tip], 2.6, 1.5, tail)
    if tux:
        p.append(f'<circle cx="{tip[0]}" cy="{tip[1]}" r="1.6" fill="{light}"/>')
    # where the four feet are: hind far, hind near, front far, front near
    feet = {1: (12, 22, 46, 36), 2: (16, 19, 42, 40), 3: (22, 12, 36, 46), 4: (19, 16, 40, 42),
            5: (17, 21, 41, 45), 8: (20, 24, 38, 42), 9: (20, 24, 38, 42)}.get(frame, (16, 20, 39, 43))
    lift = {2: (0, 3, 0, 3), 4: (3, 0, 3, 0)}.get(frame, (0, 0, 0, 0))
    for i in (0, 2, 1, 3):
        hip = (19 + (i % 2) * 2, by + 3) if i < 2 else (39 + (i % 2) * 2, by + 2)
        foot = (feet[i], 59 - lift[i])
        if leap:
            foot = (6 + i * 3, 56) if i < 2 else (54 + (i - 2) * 4, 45 - (i - 2) * 3)
        elif fall:
            foot = (16 + i * 4, 56) if i < 2 else (46 + (i - 2) * 5, 57)
        elif frame == 9 and i == 3:
            foot = (hx + 6, hy + 5)                                     # the paw it washes
        knee = ((hip[0] + foot[0]) / 2 + (-1.5 if i < 2 else 1), (hip[1] + foot[1]) / 2)
        p += _limb([hip, knee, foot], 3.2, 1.9, shade(leg, -0.22) if i % 2 == 0 else leg)
        p.append(_poly([(foot[0] - 2, foot[1] - 1.8), (foot[0] + 3, foot[1] - 1.6), (foot[0] + 3.6, foot[1] + 1),
                        (foot[0] - 2, foot[1] + 1)], shade(paw, -0.2) if i % 2 == 0 else paw))
    rot = {6: -18, 7: 14, 8: -38, 9: -36}.get(frame, 0)
    p.append(f'<g transform="rotate({rot} 30 {by})">')
    body, _ = _facets(fur, 0, 30, by + bob, 16.5, 8.2 if not crouch else 7, 12, seed=5)
    p += body
    if pattern == "tabby":
        for x in (20, 25, 30, 35):
            p.append(_poly([(x, by - 7.4 + bob), (x + 2.2, by - 7.6 + bob), (x + 0.6, by + 1 + bob)], mark))
    if pattern == "calico":
        p.append(_poly([(18, by - 6), (26, by - 7.6), (27, by), (19, by + 2)], CALICO_BLACK))
        p.append(_poly([(32, by - 7.5), (39, by - 5), (38, by + 2), (33, by)], mark))
    if tux:
        p.append(_poly([(36, by + 6), (45, by - 2), (45.5, by + 3), (40, by + 7)], light))
    p.append("</g>")
    p.append(_poly([(hx - 8, hy + 5), (hx - 2, hy + 9), (hx - 3.4, hy + 11), (hx - 9.4, hy + 7.4)], color))      # collar
    ear = mark if points else (CALICO_BLACK if pattern == "calico" else fur)
    p.append(_poly([(hx - 7, hy - 4), (hx - 6, hy - 13), (hx - 0.5, hy - 7)], shade(ear, -0.2)))
    head, outline = _facets(fur, 0, hx, hy, 8.6, 7.8, 11, seed=2)
    p += head
    p.append(_poly([(hx - 3, hy - 6), (hx + 1, hy - 14), (hx + 4.4, hy - 5.4)], shade(ear, 0.1)))
    p.append(_poly([(hx - 1, hy - 6.6), (hx + 1.2, hy - 11.4), (hx + 2.8, hy - 6.2)], "#e8949f"))
    if pattern == "tabby":
        for dx in (-6, -3.4):
            p.append(_poly([(hx + dx, hy - 0.6), (hx + dx + 3, hy + 0.2), (hx + dx + 0.4, hy + 1.2)], mark))
    if pattern == "calico":
        p.append(_poly([outline[9], outline[10], outline[0], (hx - 1, hy - 1)], mark))
    muzzle = shade(mark, 0.15) if points else light if pattern in ("tabby", "calico", "tuxedo") else shade(fur, 0.22)
    p.append(f'<ellipse cx="{hx + 6.6}" cy="{hy + 3}" rx="3.6" ry="2.7" fill="{muzzle}"/>')
    p.append(_poly([(hx + 8.6, hy + 0.6), (hx + 10.6, hy + 1.2), (hx + 9.4, hy + 2.8)], "#e8949f"))
    if frame == 9:
        p.append(f'<path d="M{hx + 1.4} {hy - 1} Q{hx + 3.4} {hy + 0.8} {hx + 5.4} {hy - 1}" stroke="#141018" stroke-width="1.1" fill="none"/>')
    else:
        p.append(_poly([(hx + 1.4, hy - 1.2), (hx + 3.4, hy - 3), (hx + 5.6, hy - 1.4), (hx + 3.6, hy + 0.6)], eye))
        p.append(f'<ellipse cx="{hx + 4}" cy="{hy - 1.2}" rx=".8" ry="1.6" fill="#141018"/>')
    wc = "#9a9080" if fur in ("#f2ece2", "#efe3cf") else "#f5f2ea"
    for dy in (-1, 1):
        p.append(f'<line x1="{hx + 6}" y1="{hy + 3.4}" x2="{hx + 0.5}" y2="{hy + 4 + dy * 2}" stroke="{wc}" stroke-width=".45"/>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 64 64" '
            f'shape-rendering="crispEdges">' + "".join(p) + "</svg>")


# --------------------------------------------------------------------------
# GTK side: cached pixbufs, chunky up-scaling, and an animated image widget
# --------------------------------------------------------------------------
_cache = {}


def pixbuf(kind, color, frame, size, chunky=2):
    """Render small, then scale up with nearest-neighbour for that chunky low-res look."""
    from gi.repository import GdkPixbuf
    key = (kind, color, frame, size, chunky)
    if key not in _cache:
        base = max(8, size // chunky)
        loader = GdkPixbuf.PixbufLoader.new_with_type("svg")
        loader.write(critter_svg(kind, color, frame, base).encode())
        loader.close()
        pb = loader.get_pixbuf()
        if chunky > 1:
            pb = pb.scale_simple(size, size, GdkPixbuf.InterpType.NEAREST)
        _cache[key] = pb
    return _cache[key]


def sheet(path, color_for, size=96):
    """Save a preview of every critter and frame as one PNG (for docs and checking the look)."""
    from gi.repository import GdkPixbuf
    kinds = list(NAMES)
    out = GdkPixbuf.Pixbuf.new(GdkPixbuf.Colorspace.RGB, True, 8, size * FRAMES, size * len(kinds))
    out.fill(0x1f1e1dff)
    for r, kind in enumerate(kinds):
        for f in range(FRAMES):
            pb = pixbuf(kind, color_for(kind), f, size)
            pb.composite(out, f * size, r * size, size, size, f * size, r * size, 1, 1,
                         GdkPixbuf.InterpType.NEAREST, 255)
    out.savev(path, "png", [], [])


COLLARS = {"ember": "#d97757", "fox": "#e8925a", "gem": "#6ebeb4", "llama": "#f0c674",
           "owl": "#be8cc8", "whale": "#6ea0d2", "blob": "#98be78"}


# the bar's neighbours: cats that visit whatever your level is (mfw_bar.py); no AI has one of these
VISITORS = {"snow": ("Snow", "#e06c60"), "misty": ("Misty", "#6ea0d2"), "cream": ("Biscuit", "#98be78"),
            "socks": ("Socks", "#d97757"), "cocoa": ("Cocoa", "#6ebeb4"), "sable": ("Sable", "#be8cc8")}


def write_svgs(folder, size=64):
    """Every critter and frame as KIND-FRAME.svg (the desktop to-do widget's cats; no GTK needed)."""
    import os
    os.makedirs(folder, exist_ok=True)
    collars = {**COLLARS, **{k: c for k, (_, c) in VISITORS.items()}}
    for kind in collars:
        for f in range(FRAMES):
            with open(os.path.join(folder, f"{kind}-{f}.svg"), "w") as out:
                out.write(critter_svg(kind, collars[kind], f, size))
        for f in range(SIDE_FRAMES):                  # from the side: KIND-sFRAME.svg
            with open(os.path.join(folder, f"{kind}-s{f}.svg"), "w") as out:
                out.write(side_svg(kind, collars[kind], f, size))
    return len(collars) * (FRAMES + SIDE_FRAMES)


if __name__ == "__main__":
    import sys
    if sys.argv[1:2] == ["svgs"] and len(sys.argv) == 3:
        print(write_svgs(sys.argv[2]), "pictures")
        sys.exit(0)
    import gi
    gi.require_version("GdkPixbuf", "2.0")
    sheet(sys.argv[1] if len(sys.argv) > 1 else "critters.png", COLLARS.get)
    print("ok", re.sub(r"\s+", " ", ", ".join(f"{k}={v}" for k, v in NAMES.items())))


class CritterImage:
    """Factory for an animated Gtk.Image; kept as a function-ish class so the module imports
    without GTK. Use CritterImage.new(kind, color, size)."""
    live = []

    @staticmethod
    def new(kind, color, size, chunky=2, tooltip=None):
        from gi.repository import Gtk
        img = Gtk.Image()
        img.critter = {"kind": kind, "color": color, "size": size, "chunky": chunky,
                       "busy": False, "call": False, "hop_until": 0, "frame": -1,
                       "seed": (sum(map(ord, kind + color)) * 7) % 37}
        img.set_from_pixbuf(pixbuf(kind, color, 0, size, chunky))
        if tooltip:
            img.set_tooltip_text(tooltip)
        CritterImage.live.append(img)
        img.connect("destroy", lambda w: w in CritterImage.live and CritterImage.live.remove(w))
        return img

    # little idle routines (frames, played one per tick) and how often each is picked
    ROUTINES = [((1,), 30), ((9, 9, 9, 0, 10, 10, 10), 14), ((7, 8, 7, 8, 0), 14), ((13, 0, 13), 10),
                ((3, 0), 8), ((11, 11, 11, 11, 1), 4), ((12, 12, 12, 12, 0), 4)]
    SLEEP_AFTER = 600          # seconds with nothing happening before a cat dozes off

    @staticmethod
    def tick(n):
        """Advance every critter: busy cats bounce with the tail going, calling ones (Claude waits for a yes) look
        around for you, poked ones are happy, idle ones
        play small routines (look around, swish, ear twitch, yawn, stretch) and doze off when nothing
        has happened for a while."""
        import random
        import time
        now = time.monotonic()
        for img in list(CritterImage.live):
            c = img.critter
            c.setdefault("seq", [])
            c.setdefault("rng", random.Random(c["seed"]))
            c.setdefault("awake_at", now)
            if c["busy"] or c.get("call") or now < c["hop_until"]:
                c["awake_at"], c["seq"] = now, []
            if now < c.get("happy_until", 0):
                frame = (14, 14, 2, 14)[n % 4]
            elif c.get("call"):                                  # waits for you: looks around, now and then a hop
                frame = (9, 9, 9, 10, 10, 10, 0, 2)[n % 8]
            elif c["busy"]:
                frame = (0, 2, 7, 3, 2, 8)[n % 6]
            elif now < c["hop_until"]:
                frame = (0, 2, 0, 3)[n % 4]
            elif now - c["awake_at"] > CritterImage.SLEEP_AFTER:
                frame = 13 if c["rng"].random() < 0.03 else 6        # asleep; an ear twitches now and then
            elif c["seq"]:
                frame = c["seq"].pop(0)
            elif c["rng"].random() < 0.09:
                seqs, weights = zip(*CritterImage.ROUTINES)
                c["seq"] = list(c["rng"].choices(seqs, weights)[0])
                frame = c["seq"].pop(0)
            else:
                frame = 0
            if frame != c["frame"]:
                c["frame"] = frame
                img.set_from_pixbuf(pixbuf(c["kind"], c["color"], frame, c["size"], c["chunky"]))

    @staticmethod
    def poke(img, seconds=1.2):
        """Hovered: a quick hop (and it wakes up)."""
        import time
        now = time.monotonic()
        img.critter["hop_until"] = now + seconds
        img.critter["awake_at"] = now

    @staticmethod
    def pet(img, seconds=1.6):
        """Clicked: happy face and a heart."""
        import time
        now = time.monotonic()
        img.critter["happy_until"] = now + seconds
        img.critter["awake_at"] = now
