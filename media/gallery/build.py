#!/usr/bin/env python3
"""Builds the CurseForge gallery images from the in-game crops.

Run:  python3 build.py
Reads crops/window.png and crops/bar-fill.png, bar-filling.png and
bar-active.png (replace them with fresh in-game crops to update), writes 1600x900 PNGs into out/. Renders through macOS
Quick Look, so system fonts (Avenir Next) work.
"""
import base64
import os
import shutil
import subprocess
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
W, H = 1600, 900
FONT = "Avenir Next, Avenir, Helvetica Neue, sans-serif"
ACCENT = "#45a0ff"


def img(name):
    path = os.path.join(HERE, "crops", name)
    out = subprocess.run(["magick", "identify", "-format", "%w %h", path],
                         capture_output=True, text=True, check=True).stdout.split()
    with open(path, "rb") as f:
        data = base64.b64encode(f.read()).decode()
    return f"data:image/png;base64,{data}", int(out[0]), int(out[1])


def frame(inner):
    return f"""<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"
     width="{W}" height="{W}" viewBox="0 {-(W - H) // 2} {W} {W}">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#1c2029"/><stop offset="1" stop-color="#0c0d11"/>
    </linearGradient>
    <radialGradient id="halo" cx="0.5" cy="0.5" r="0.5">
      <stop offset="0" stop-color="{ACCENT}" stop-opacity="0.35"/>
      <stop offset="1" stop-color="{ACCENT}" stop-opacity="0"/>
    </radialGradient>
    <filter id="shadow" x="-20%" y="-20%" width="140%" height="140%">
      <feDropShadow dx="0" dy="14" stdDeviation="18" flood-color="#000" flood-opacity="0.6"/>
    </filter>
  </defs>
  <rect width="{W}" height="{H}" fill="url(#bg)"/>
{inner}
</svg>"""


def text(x, y, s, size, color="#ffffff", weight=600, anchor="start"):
    return (f'<text x="{x}" y="{y}" font-family="{FONT}" font-size="{size}" '
            f'font-weight="{weight}" fill="{color}" text-anchor="{anchor}">{s}</text>')


def wordmark(x, y, size):
    return (f'<text x="{x}" y="{y}" font-family="{FONT}" font-size="{size}" font-weight="700">'
            f'<tspan fill="#ffffff">May</tspan><tspan fill="{ACCENT}">Fill</tspan></text>')


def shot(href, x, y, w, h):
    return (f'<rect x="{x - 3}" y="{y - 3}" width="{w + 6}" height="{h + 6}" rx="10" fill="#000" '
            f'filter="url(#shadow)"/>'
            f'<image xlink:href="{href}" x="{x}" y="{y}" width="{w}" height="{h}" '
            f'preserveAspectRatio="none"/>'
            f'<rect x="{x - 3}" y="{y - 3}" width="{w + 6}" height="{h + 6}" rx="10" fill="none" '
            f'stroke="#ffffff" stroke-opacity="0.12" stroke-width="2"/>')


def bullets(x, y, items, gap=62, size=30):
    out = []
    for i, (head, sub) in enumerate(items):
        yy = y + i * gap * (2 if sub else 1)
        out.append(f'<circle cx="{x + 8}" cy="{yy - 10}" r="7" fill="{ACCENT}"/>')
        out.append(text(x + 32, yy, head, size))
        if sub:
            out.append(text(x + 32, yy + 40, sub, 22, "#9aa3b5", 500))
    return "\n".join(out)


def fit(h_target, h):
    return h_target / h


def card_hero():
    win, ww, wh = img("window.png")
    bar, bw, bh = img("bar-active.png")
    s = fit(680, wh)
    wx, wy = W - 110 - int(ww * s), 110
    b = fit(96, bh)
    inner = [
        f'<circle cx="{wx + ww * s / 2}" cy="{wy + wh * s / 2}" r="520" fill="url(#halo)"/>',
        wordmark(110, 250, 150),
        text(114, 330, "Fills your bags by splitting stacks,", 40, "#dfe3ea", 500),
        text(114, 382, "so Warplate of Burden keeps Weight of Duty.", 40, "#dfe3ea", 500),
        bullets(114, 490, [("One click fills every empty slot", None),
                           ("Restack before you loot", None),
                           ("Refills on its own when the buff drops", None),
                           ("Works with Baganator", None)]),
        shot(bar, 118, 725, int(bw * b), int(bh * b)),
        text(W - 40, H - 30, "WoW: Forever", 22, "#6b7383", 500, "end"),
        shot(win, wx, wy, int(ww * s), int(wh * s)),
    ]
    return frame("\n".join(inner))


def card_window():
    win, ww, wh = img("window.png")
    s = fit(760, wh)
    wx, wy = W - 130 - int(ww * s), (H - int(wh * s)) // 2
    inner = [
        f'<circle cx="{wx + ww * s / 2}" cy="{H / 2}" r="560" fill="url(#halo)"/>',
        text(110, 190, "Pick what to split", 64, "#ffffff", 700),
        text(112, 245, "Everything in one small window: /fill", 30, "#9aa3b5", 500),
        bullets(112, 360, [
            ("Up to 8 items, in your order", "Drag from your bags, or Add from bags"),
            ("Then any stackable item", "Optional fallback, never quest items"),
            ("Fill bags and Restack", "One move at a time, never in combat"),
        ], gap=70),
        shot(win, wx, wy, int(ww * s), int(wh * s)),
    ]
    return frame("\n".join(inner))


def card_bar():
    states = [
        ("bar-fill.png", "1", "Free slots?", "Click the Warplate to fill"),
        ("bar-filling.png", "2", "Filling", "One move at a time, click to stop"),
        ("bar-active.png", "3", "Weight of Duty active", "Bags full, buff up"),
    ]
    inner = [
        f'<circle cx="{W / 2 - 200}" cy="{H / 2 + 60}" r="560" fill="url(#halo)"/>',
        text(110, 150, "The quick bar", 64, "#ffffff", 700),
        text(112, 205, "Fill, restack and auto-refill without opening anything", 30, "#9aa3b5", 500),
    ]
    y = 270
    for name, num, head, sub in states:
        bar, bw, bh = img(name)
        s = fit(150, bh)
        w, h = int(bw * s), int(bh * s)
        inner.append(shot(bar, 110, y, w, h))
        tx = 110 + w + 70
        inner.append(f'<circle cx="{tx + 26}" cy="{y + h / 2}" r="26" fill="none" stroke="{ACCENT}" '
                     f'stroke-width="3"/>')
        inner.append(text(tx + 26, y + h / 2 + 11, num, 30, ACCENT, 700, "middle"))
        inner.append(text(tx + 80, y + h / 2 - 6, head, 34))
        inner.append(text(tx + 80, y + h / 2 + 34, sub, 24, "#9aa3b5", 500))
        y += h + 40
    inner.append(text(W - 110, H - 40, "Shift-click: restack  ·  Right-click: window  ·  Auto: refill when the buff drops",
                      22, "#6b7383", 500, "end"))
    return frame("\n".join(inner))


def render(name, svg):
    out_dir = os.path.join(HERE, "out")
    os.makedirs(out_dir, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        src = os.path.join(tmp, name + ".svg")
        with open(src, "w") as f:
            f.write(svg)
        subprocess.run(["qlmanage", "-t", "-s", str(W), "-o", tmp, src],
                       capture_output=True, check=True)
        png = src + ".png"
        # Quick Look renders a square, so the card sits in the middle band
        # of a square canvas; cut that band out.
        subprocess.run(["magick", png, "-gravity", "center", "-crop", f"{W}x{H}+0+0", "+repage",
                        os.path.join(out_dir, name + ".png")], check=True)
        shutil.copy(src, os.path.join(out_dir, name + ".svg"))


if __name__ == "__main__":
    for name, fn in [("1-hero", card_hero), ("2-window", card_window), ("3-quick-bar", card_bar)]:
        render(name, fn())
        print("wrote out/" + name + ".png")
