#!/usr/bin/env python3
"""Generate the retro 8-bit "title screen" README logo as a pixel-art SVG.

Usage: python3 assets/make-logo.py <current-release> [rollback ...] > assets/fedora-retro-logo.svg

scripts/new-release.sh runs this automatically when the release window moves.
"""
import random
import sys

# 5x7 bitmap font -------------------------------------------------------------
FONT = {
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    "C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    "G": ["01111", "10000", "10000", "10011", "10001", "10001", "01111"],
    "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
    "J": ["00111", "00010", "00010", "00010", "00010", "10010", "01100"],
    "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    "Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
    "W": ["10001", "10001", "10001", "10101", "10101", "10101", "01010"],
    "X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
    "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
    "Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
    "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
    "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
    "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
    "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
    " ": ["00000"] * 7,
    ":": ["00000", "00100", "00100", "00000", "00100", "00100", "00000"],
    "-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
    ".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
    "/": ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
    "!": ["00100", "00100", "00100", "00100", "00100", "00000", "00100"],
    ">": ["01000", "00100", "00010", "00001", "00010", "00100", "01000"],
    "(": ["00010", "00100", "01000", "01000", "01000", "00100", "00010"],
    ")": ["01000", "00100", "00010", "00010", "00010", "00100", "01000"],
}


def bold(glyph):
    """Faux-bold a glyph by OR-ing each row with itself shifted one pixel right."""
    out = []
    for row in glyph:
        a = row + "0"
        b = "0" + row
        out.append("".join("1" if x == "1" or y == "1" else "0" for x, y in zip(a, b)))
    return out

# 20x20 pixel homage to the Fedora "f" bubble --------------------------------
# W = white "f" stroke; everything else inside the bubble is blue.
F_MASK = [
    "....................",
    "....................",
    "....................",
    "...........WWWW.....",
    "..........WWWWWW....",
    ".........WWW..WW....",
    ".........WW.........",
    ".........WW.........",
    "......WWWWWWWW......",
    ".....WWWWWWWWW......",
    "....WWW..WW.........",
    "....WW...WW.........",
    "....WW...WW.........",
    "....WWW.WWW.........",
    ".....WWWWWW.........",
    "......WWWW..........",
    "....................",
    "....................",
    "....................",
    "....................",
]


def rect(x, y, w, h, fill, extra=""):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{fill}"{extra}/>'


def text_pixels(s, ox, oy, scale, heavy=False):
    """Yield (x, y) top-left corners of every lit pixel of string s."""
    adv = 7 if heavy else 6
    for i, ch in enumerate(s.upper()):
        glyph = FONT.get(ch, FONT[" "])
        if heavy:
            glyph = bold(glyph)
        for gy, row in enumerate(glyph):
            for gx, bit in enumerate(row):
                if bit == "1":
                    yield ox + (i * adv + gx) * scale, oy + gy * scale


def text_width(s, scale, heavy=False):
    adv = 7 if heavy else 6
    return (len(s) * adv - 1) * scale


def pixel_text(s, ox, oy, scale, fill, outline=None, shadow=None, heavy=False):
    out = []
    px = list(text_pixels(s, ox, oy, scale, heavy))
    if shadow:
        out += [rect(x + scale, y + scale, scale, scale, shadow) for x, y in px]
    if outline:
        o = max(1, scale // 3)
        for dx, dy in ((-o, 0), (o, 0), (0, -o), (0, o)):
            out += [rect(x + dx, y + dy, scale, scale, outline) for x, y in px]
    out += [rect(x, y, scale, scale, fill) for x, y in px]
    return "\n".join(out)


def fedora_badge(ox, oy, s):
    out = []
    n = 20
    cx = cy = (n - 1) / 2
    r = n / 2
    inside = set()
    for y in range(n):
        for x in range(n):
            in_circle = (x - cx) ** 2 + (y - cy) ** 2 <= r * r - 2
            in_corner = x <= cx and y >= cy  # squared-off speech-bubble corner
            if in_circle or in_corner:
                inside.add((x, y))
    # dark outline for that 8-bit pop
    for x, y in inside:
        for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            if (x + dx, y + dy) not in inside:
                out.append(rect(ox + (x + dx) * s, oy + (y + dy) * s, s, s, "#07103a"))
    for x, y in sorted(inside):
        if F_MASK[y][x] == "W":
            color = "#ffffff"
        elif (x - cx) ** 2 + (y - cy) ** 2 < 30 and x < cx - 3 and y < cy - 3:
            color = "#79c3f5"  # highlight
        elif x + y > 30:
            color = "#2a6db3"  # shade
        else:
            color = "#51a2da"  # Fedora blue
        out.append(rect(ox + x * s, oy + y * s, s, s, color))
    return "\n".join(out)


def main():
    current = sys.argv[1] if len(sys.argv) > 1 else "45"
    rollbacks = sys.argv[2:] or [str(int(current) - 1), str(int(current) - 2)]
    W, H = 960, 420
    random.seed(int(current))
    parts = [
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" '
        f'shape-rendering="crispEdges" role="img" aria-label="Fedora Linux {current} upgrade kit, retro 8-bit title screen">',
        "<title>Fedora Linux upgrade kit - retro title screen</title>",
        "<defs>",
        '<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">'
        '<stop offset="0" stop-color="#05061a"/><stop offset="0.6" stop-color="#14104a"/>'
        '<stop offset="1" stop-color="#3a1460"/></linearGradient>',
        # classic chrome title gradient with a hard horizon line
        '<linearGradient id="chrome" gradientUnits="userSpaceOnUse" x1="0" y1="82" x2="0" y2="180">'
        '<stop offset="0" stop-color="#ffffff"/><stop offset="0.35" stop-color="#9fe8ff"/>'
        '<stop offset="0.5" stop-color="#3d8bff"/><stop offset="0.5" stop-color="#0b2a9c"/>'
        '<stop offset="0.75" stop-color="#3f8ff0"/><stop offset="1" stop-color="#d8f3ff"/></linearGradient>',
        '<linearGradient id="fire" gradientUnits="userSpaceOnUse" x1="0" y1="212" x2="0" y2="254">'
        '<stop offset="0" stop-color="#fff36b"/><stop offset="0.5" stop-color="#ffb000"/>'
        '<stop offset="0.5" stop-color="#ff6a00"/><stop offset="1" stop-color="#ff2d55"/></linearGradient>',
        '<pattern id="scan" width="4" height="4" patternUnits="userSpaceOnUse">'
        '<rect width="4" height="2" fill="#000" fill-opacity="0.22"/></pattern>',
        "</defs>",
        rect(0, 0, W, H, "url(#sky)"),
    ]
    # starfield
    for _ in range(90):
        x, y = random.randrange(0, W, 4), random.randrange(0, 260, 4)
        sz = random.choice((2, 2, 2, 4))
        col = random.choice(("#ffffff", "#9fe8ff", "#ffd6ff"))
        dur = random.choice(("1.6s", "2.2s", "3s"))
        parts.append(
            f'<rect x="{x}" y="{y}" width="{sz}" height="{sz}" fill="{col}">'
            f'<animate attributeName="opacity" values="1;0.2;1" dur="{dur}" '
            f'begin="{random.random() * 2:.2f}s" repeatCount="indefinite"/></rect>'
        )
    # perspective grid floor
    horizon = 300
    parts.append(rect(0, horizon, W, H - horizon, "#12052c"))
    y, step = horizon, 4
    while y < H:
        parts.append(rect(0, y, W, 2, "#ff3fd0", ' fill-opacity="0.55"'))
        y += step
        step = int(step * 1.45) + 2
    for i in range(-12, 13):
        x_top = W / 2 + i * 26
        x_bot = W / 2 + i * 150
        parts.append(
            f'<line x1="{x_top:.0f}" y1="{horizon}" x2="{x_bot:.0f}" y2="{H}" '
            f'stroke="#ff3fd0" stroke-opacity="0.45" stroke-width="2"/>'
        )
    # pixel mountains on the horizon
    random.seed(7)
    x = -20
    while x < W:
        h = random.choice((16, 24, 32, 40, 28))  # peak height, in 4px steps
        for k in range(0, h, 4):  # stepped pyramid: each row 8px wider
            half = k * 2 + 4
            parts.append(rect(x - half, horizon - h + k, half * 2, 4, "#3d1d80"))
        x += random.choice((48, 64, 80))
    parts.append(rect(0, horizon - 2, W, 2, "#ff9cf0"))

    # logo + title
    parts.append(fedora_badge(70, 66, 10))
    title = "FEDORA"
    parts.append(pixel_text(title, 300, 82, 14, "url(#chrome)", outline="#07103a", shadow="#ff3fd0", heavy=True))
    parts.append(pixel_text("LINUX", 304, 212, 6, "url(#fire)", outline="#2a0010"))
    # release badge
    bx = 304 + text_width("LINUX", 6) + 30
    label = f"RELEASE {current}"
    bw = text_width(label, 4) + 28
    parts.append(rect(bx + 4, 208, bw, 48, "#000000", ' fill-opacity="0.5"'))
    parts.append(rect(bx, 204, bw, 48, "#e4002b"))
    parts.append(rect(bx, 204, bw, 4, "#ff6a7d"))
    parts.append(rect(bx, 248, bw, 4, "#8a0019"))
    parts.append(pixel_text(label, bx + 14, 214, 4, "#ffffff", shadow="#5a0010"))

    # blinking PRESS START
    ps = "PRESS START BUTTON"
    psx = (W - text_width(ps, 4)) // 2
    parts.append('<g><animate attributeName="opacity" values="1;1;0;0" keyTimes="0;0.5;0.5;1" dur="1.1s" repeatCount="indefinite"/>')
    parts.append(pixel_text(ps, psx, 326, 4, "#ffffff", shadow="#e4002b"))
    parts.append("</g>")
    # save slots
    slots = "UPGRADE: " + current + "   ROLLBACK SAVES: " + " ".join(rollbacks)
    sx = (W - text_width(slots, 3)) // 2
    parts.append(pixel_text(slots, sx, 368, 3, "#9fe8ff", shadow="#07103a"))
    foot = "(C) DRBESS  -  1 PLAYER  -  SUDO REQUIRED"
    fx = (W - text_width(foot, 2)) // 2
    parts.append(pixel_text(foot, fx, 398, 2, "#ffd6ff"))

    parts.append(rect(0, 0, W, H, "url(#scan)"))
    parts.append(f'<rect x="2" y="2" width="{W-4}" height="{H-4}" fill="none" stroke="#07103a" stroke-width="4"/>')
    parts.append("</svg>")
    print("\n".join(parts))


if __name__ == "__main__":
    main()
