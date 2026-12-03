#!/usr/bin/env python3
"""Pure-stdlib RGBA PNG generator for the 2.5D Command Deck 3-layer parallax art.

Generates 9 layered RGBA textures:
  assets/ui/art/deck_{bastion,helix,frontier}_{far,mid,near}.png

Uses only Python stdlib (math, struct, zlib, pathlib) with zero external packages.
"""
from __future__ import annotations

import math
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "assets" / "ui" / "art"
WIDTH = 960
HEIGHT = 540


def _clamp_byte(v: float) -> int:
    return 0 if v <= 0.0 else (255 if v >= 255.0 else int(v))


def _write_rgba_png(path: Path, width: int, height: int, buf: bytearray) -> None:
    stride = width * 4
    raw = bytearray((stride + 1) * height)
    for y in range(height):
        dst = y * (stride + 1)
        src = y * stride
        raw[dst] = 0  # Filter type 0 (None)
        raw[dst + 1 : dst + 1 + stride] = buf[src : src + stride]

    def chunk(tag: bytes, payload: bytes) -> bytes:
        crc = zlib.crc32(tag + payload) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=6)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    path.write_bytes(png)


class Canvas:
    def __init__(self, width: int = WIDTH, height: int = HEIGHT) -> None:
        self.w = width
        self.h = height
        self.buf = bytearray(width * height * 4)

    def blend_px(self, x: int, y: int, r: int, g: int, b: int, a: int) -> None:
        if x < 0 or y < 0 or x >= self.w or y >= self.h or a <= 0:
            return
        idx = (y * self.w + x) * 4
        if a >= 255:
            self.buf[idx] = r
            self.buf[idx + 1] = g
            self.buf[idx + 2] = b
            self.buf[idx + 3] = 255
            return
        sa = a / 255.0
        da = self.buf[idx + 3] / 255.0
        out_a = sa + da * (1.0 - sa)
        if out_a <= 0.0:
            return
        inv = 1.0 - sa
        self.buf[idx] = _clamp_byte((r * sa + self.buf[idx] * da * inv) / out_a)
        self.buf[idx + 1] = _clamp_byte((g * sa + self.buf[idx + 1] * da * inv) / out_a)
        self.buf[idx + 2] = _clamp_byte((b * sa + self.buf[idx + 2] * da * inv) / out_a)
        self.buf[idx + 3] = _clamp_byte(out_a * 255.0)

    def fill_gradient_v(self, top: tuple[int, int, int, int], bot: tuple[int, int, int, int]) -> None:
        h1 = max(1, self.h - 1)
        for y in range(self.h):
            t = y / h1
            r = int(top[0] + (bot[0] - top[0]) * t)
            g = int(top[1] + (bot[1] - top[1]) * t)
            b = int(top[2] + (bot[2] - top[2]) * t)
            a = int(top[3] + (bot[3] - top[3]) * t)
            row = bytes((r, g, b, a)) * self.w
            start = y * self.w * 4
            self.buf[start : start + self.w * 4] = row

    def fill_rect(self, x0: int, y0: int, x1: int, y1: int, col: tuple[int, int, int, int]) -> None:
        xa = max(0, min(x0, x1))
        xb = min(self.w, max(x0, x1))
        ya = max(0, min(y0, y1))
        yb = min(self.h, max(y0, y1))
        r, g, b, a = col
        if a <= 0 or xa >= xb or ya >= yb:
            return
        if a >= 255:
            span = bytes((r, g, b, 255)) * (xb - xa)
            for y in range(ya, yb):
                idx = (y * self.w + xa) * 4
                self.buf[idx : idx + (xb - xa) * 4] = span
            return
        for y in range(ya, yb):
            for x in range(xa, xb):
                self.blend_px(x, y, r, g, b, a)

    def stroke_rect(self, x0: int, y0: int, x1: int, y1: int, col: tuple[int, int, int, int], t: int = 2) -> None:
        self.fill_rect(x0, y0, x1, y0 + t, col)
        self.fill_rect(x0, y1 - t, x1, y1, col)
        self.fill_rect(x0, y0, x0 + t, y1, col)
        self.fill_rect(x1 - t, y0, x1, y1, col)

    def draw_line(self, x0: int, y0: int, x1: int, y1: int, col: tuple[int, int, int, int], width: int = 1) -> None:
        dx = x1 - x0
        dy = y1 - y0
        steps = max(1, int(max(abs(dx), abs(dy))))
        r, g, b, a = col
        half = width // 2
        for i in range(steps + 1):
            t = i / steps
            px = int(round(x0 + dx * t))
            py = int(round(y0 + dy * t))
            if width <= 1:
                self.blend_px(px, py, r, g, b, a)
            else:
                for oy in range(-half, half + 1):
                    for ox in range(-half, half + 1):
                        self.blend_px(px + ox, py + oy, r, g, b, a)

    def fill_circle(self, cx: int, cy: int, radius: int, col: tuple[int, int, int, int], soft: bool = False) -> None:
        r, g, b, a = col
        r2 = radius * radius
        ya = max(0, cy - radius)
        yb = min(self.h, cy + radius + 1)
        xa = max(0, cx - radius)
        xb = min(self.w, cx + radius + 1)
        for y in range(ya, yb):
            dy = y - cy
            dy2 = dy * dy
            for x in range(xa, xb):
                dx = x - cx
                d2 = dx * dx + dy2
                if d2 <= r2:
                    if soft:
                        falloff = 1.0 - math.sqrt(d2) / max(1.0, float(radius))
                        self.blend_px(x, y, r, g, b, int(a * falloff * falloff))
                    else:
                        self.blend_px(x, y, r, g, b, a)

    def fill_poly(self, pts: list[tuple[int, int]], col: tuple[int, int, int, int]) -> None:
        if len(pts) < 3:
            return
        min_y = max(0, min(p[1] for p in pts))
        max_y = min(self.h - 1, max(p[1] for p in pts))
        r, g, b, a = col
        n = len(pts)
        for y in range(min_y, max_y + 1):
            xs: list[float] = []
            for i in range(n):
                x1, y1 = pts[i]
                x2, y2 = pts[(i + 1) % n]
                if (y1 <= y < y2) or (y2 <= y < y1):
                    xs.append(x1 + (y - y1) * (x2 - x1) / (y2 - y1))
            xs.sort()
            for j in range(0, len(xs) - 1, 2):
                xa = max(0, int(math.ceil(xs[j])))
                xb = min(self.w - 1, int(math.floor(xs[j + 1])))
                if xa <= xb:
                    if a >= 255:
                        span = bytes((r, g, b, 255)) * (xb - xa + 1)
                        idx = (y * self.w + xa) * 4
                        self.buf[idx : idx + len(span)] = span
                    else:
                        for x in range(xa, xb + 1):
                            self.blend_px(x, y, r, g, b, a)


def _draw_bastion() -> None:
    # FAR: Ochre industrial sky, distant mesas, smelter stacks, canyon poles
    far = Canvas()
    far.fill_gradient_v((24, 18, 16, 255), (68, 42, 26, 255))
    far.fill_circle(720, 140, 140, (232, 148, 62, 55), soft=True)
    # Distant ridge silhouettes
    ridge1 = [(0, 320), (140, 255), (270, 285), (420, 230), (590, 275), (760, 220), (960, 265), (960, 540), (0, 540)]
    far.fill_poly(ridge1, (38, 25, 20, 255))
    ridge2 = [(0, 385), (180, 330), (340, 355), (520, 315), (710, 350), (960, 320), (960, 540), (0, 540)]
    far.fill_poly(ridge2, (25, 19, 17, 255))
    # Distant foundry smokestacks & pylons
    for sx, sw, sh in [(170, 24, 120), (210, 18, 145), (740, 28, 130), (780, 20, 110)]:
        far.fill_rect(sx, 330 - sh, sx + sw, 360, (22, 18, 18, 255))
        far.fill_circle(sx + sw // 2, 326 - sh, 42, (120, 92, 72, 42), soft=True)
        far.fill_rect(sx + 4, 332 - sh, sx + sw - 4, 338 - sh, (236, 138, 52, 180))
    for px in range(80, 920, 110):
        far.fill_rect(px, 345, px + 4, 415, (18, 15, 14, 220))
        far.fill_circle(px + 2, 345, 5, (240, 175, 78, 180), soft=True)

    # MID: Armored War-Train command car interior + 3 interactive silhouettes
    mid = Canvas()
    # Armored deck floor & sloped side walls
    mid.fill_poly([(0, 415), (960, 415), (960, 540), (0, 540)], (22, 24, 27, 255))
    mid.fill_poly([(0, 0), (140, 90), (140, 420), (0, 450)], (28, 30, 33, 245))
    mid.fill_poly([(960, 0), (820, 90), (820, 420), (960, 450)], (28, 30, 33, 245))
    mid.fill_rect(0, 0, 960, 74, (22, 24, 28, 245))
    mid.fill_rect(0, 72, 960, 78, (180, 128, 56, 210))
    # Window mullions
    for wx in (290, 670):
        mid.fill_rect(wx - 10, 74, wx + 10, 415, (24, 26, 30, 240))
    # Left Hotspot (1): Armory Heavy Gantry & Tank Bay
    mid.fill_rect(72, 162, 290, 410, (36, 39, 43, 240))
    mid.stroke_rect(72, 162, 290, 410, (224, 172, 82, 190), 2)
    mid.fill_rect(95, 175, 268, 195, (195, 142, 62, 220))
    mid.fill_rect(122, 195, 134, 250, (70, 75, 80, 255))
    # Tank hull silhouette inside gantry
    mid.fill_poly([(100, 345), (255, 345), (270, 385), (88, 385)], (54, 58, 62, 255))
    mid.fill_poly([(135, 315), (218, 315), (230, 345), (125, 345)], (68, 72, 76, 255))
    mid.fill_rect(218, 324, 278, 333, (88, 92, 96, 255))
    mid.fill_circle(185, 255, 36, (255, 185, 78, 95), soft=True)

    # Center Hotspot (0): Operations Holographic Sandtable
    mid.fill_poly([(372, 285), (588, 285), (618, 395), (342, 395)], (34, 38, 42, 255))
    mid.fill_rect(395, 395, 565, 430, (24, 27, 30, 255))
    mid.fill_poly([(386, 292), (574, 292), (595, 344), (365, 344)], (48, 86, 92, 220))
    mid.fill_circle(480, 280, 78, (238, 188, 92, 70), soft=True)
    mid.draw_line(405, 326, 470, 304, (242, 200, 108, 220), 2)
    mid.draw_line(470, 304, 545, 324, (242, 200, 108, 220), 2)

    # Right Hotspot (2): Encrypted Comms Radio Cabinet
    mid.fill_rect(662, 174, 884, 410, (32, 35, 40, 245))
    mid.stroke_rect(662, 174, 884, 410, (224, 172, 82, 190), 2)
    mid.fill_rect(682, 196, 864, 258, (18, 28, 32, 255))
    for rx in range(694, 854, 16):
        amp = int(12 + 16 * abs(math.sin(rx * 0.25)))
        mid.fill_rect(rx, 228 - amp, rx + 8, 228 + amp, (232, 180, 78, 210))
    for dy in (282, 316, 350):
        mid.fill_rect(686, dy, 860, dy + 22, (46, 50, 56, 255))
        mid.fill_circle(706, dy + 11, 5, (118, 218, 138, 220), soft=False)
        mid.fill_circle(726, dy + 11, 5, (238, 165, 68, 220), soft=False)

    # NEAR: Foreground riveted steel framing & warm amber dust motes
    near = Canvas()
    near.fill_poly([(0, 0), (110, 0), (45, 540), (0, 540)], (12, 13, 16, 225))
    near.fill_poly([(960, 0), (850, 0), (915, 540), (960, 540)], (12, 13, 16, 225))
    near.fill_rect(0, 0, 960, 26, (10, 11, 14, 230))
    near.fill_rect(0, 504, 960, 540, (10, 11, 14, 235))
    near.fill_circle(480, 48, 190, (240, 168, 68, 45), soft=True)
    for i in range(28):
        px = (i * 137 + 41) % 920 + 20
        py = (i * 89 + 67) % 440 + 40
        near.fill_circle(px, py, 3 + (i % 3), (244, 190, 98, 90), soft=True)

    _write_rgba_png(OUT_DIR / "deck_bastion_far.png", WIDTH, HEIGHT, far.buf)
    _write_rgba_png(OUT_DIR / "deck_bastion_mid.png", WIDTH, HEIGHT, mid.buf)
    _write_rgba_png(OUT_DIR / "deck_bastion_near.png", WIDTH, HEIGHT, near.buf)


def _draw_helix() -> None:
    # FAR: Deep blue-black orbital spires + ascending cyan plasma streams
    far = Canvas()
    far.fill_gradient_v((6, 12, 22, 255), (14, 34, 48, 255))
    far.fill_circle(480, 210, 220, (56, 196, 232, 48), soft=True)
    for tx, tw, th in [(130, 54, 320), (260, 40, 270), (445, 70, 380), (650, 46, 295), (785, 58, 340)]:
        far.fill_rect(tx, 460 - th, tx + tw, 500, (14, 26, 38, 255))
        far.fill_rect(tx + tw // 2 - 3, 465 - th, tx + tw // 2 + 3, 495, (92, 224, 245, 165))
        far.fill_circle(tx + tw // 2, 460 - th, 26, (92, 224, 245, 70), soft=True)
    # Orbital ring arc
    for deg in range(195, 345):
        ang = math.radians(deg)
        rx = int(480 + math.cos(ang) * 410)
        ry = int(430 + math.sin(ang) * 235)
        far.fill_circle(rx, ry, 2, (118, 228, 245, 130), soft=False)

    # MID: Suspended clean orbital command deck + 3 hotspots
    mid = Canvas()
    mid.fill_poly([(0, 418), (960, 418), (960, 540), (0, 540)], (18, 28, 38, 250))
    mid.fill_rect(0, 416, 960, 421, (101, 214, 236, 195))
    # Overhead deck arch
    mid.fill_poly([(0, 0), (960, 0), (960, 68), (830, 96), (130, 96), (0, 68)], (16, 24, 34, 240))
    mid.draw_line(130, 96, 830, 96, (101, 214, 236, 190), 2)

    # Left Hotspot (1): Nano Reconstruction Matrix Bay
    mid.fill_rect(76, 168, 294, 412, (22, 36, 48, 225))
    mid.stroke_rect(76, 168, 294, 412, (101, 214, 236, 195), 2)
    mid.fill_circle(185, 290, 68, (88, 222, 245, 75), soft=True)
    mid.fill_poly([(128, 325), (242, 325), (222, 265), (148, 265)], (42, 92, 114, 230))
    mid.draw_line(185, 185, 185, 265, (140, 238, 255, 210), 2)

    # Center Hotspot (0): Holographic Orbital Star-Ring Table
    mid.fill_poly([(374, 290), (586, 290), (612, 396), (348, 396)], (24, 38, 50, 250))
    mid.fill_circle(480, 265, 86, (95, 224, 248, 72), soft=True)
    for r in (36, 56):
        for deg in range(0, 360, 4):
            a = math.radians(deg)
            mid.blend_px(int(480 + math.cos(a) * r), int(265 + math.sin(a) * (r * 0.45)), 125, 235, 255, 215)
    mid.fill_poly([(464, 240), (480, 216), (496, 240), (480, 264)], (145, 242, 255, 225))

    # Right Hotspot (2): Memory Crystal Archive & Comms Pillar
    mid.fill_rect(666, 168, 884, 412, (20, 34, 46, 230))
    mid.stroke_rect(666, 168, 884, 412, (101, 214, 236, 195), 2)
    for cx in (718, 775, 832):
        mid.fill_rect(cx - 12, 206, cx + 12, 376, (34, 86, 108, 210))
        mid.fill_rect(cx - 4, 214, cx + 4, 368, (130, 236, 252, 220))
        mid.fill_circle(cx, 290, 24, (98, 224, 245, 70), soft=True)

    # NEAR: Translucent holographic ruler ticks & cool cyan edge vignette
    near = Canvas()
    near.fill_rect(0, 0, 960, 20, (8, 14, 22, 210))
    near.fill_rect(0, 512, 960, 540, (8, 14, 22, 225))
    for tx in range(40, 920, 40):
        h_tick = 12 if tx % 120 == 0 else 6
        near.fill_rect(tx, 22, tx + 2, 22 + h_tick, (105, 222, 242, 130))
        near.fill_rect(tx, 508 - h_tick, tx + 2, 508, (105, 222, 242, 130))
    for i in range(24):
        px = (i * 113 + 71) % 900 + 30
        py = (i * 97 + 29) % 440 + 45
        near.fill_circle(px, py, 3, (125, 234, 250, 95), soft=True)

    _write_rgba_png(OUT_DIR / "deck_helix_far.png", WIDTH, HEIGHT, far.buf)
    _write_rgba_png(OUT_DIR / "deck_helix_mid.png", WIDTH, HEIGHT, mid.buf)
    _write_rgba_png(OUT_DIR / "deck_helix_near.png", WIDTH, HEIGHT, near.buf)


def _draw_frontier() -> None:
    # FAR: Sunset dust storm canyon + distant scrapyard cranes & signal pennants
    far = Canvas()
    far.fill_gradient_v((38, 20, 14, 255), (124, 62, 30, 255))
    far.fill_circle(270, 175, 165, (245, 165, 78, 70), soft=True)
    canyon = [(0, 310), (130, 248), (290, 292), (460, 238), (640, 282), (810, 232), (960, 275), (960, 540), (0, 540)]
    far.fill_poly(canyon, (54, 30, 20, 255))
    fore_ridge = [(0, 390), (220, 342), (440, 370), (690, 336), (960, 368), (960, 540), (0, 540)]
    far.fill_poly(fore_ridge, (32, 20, 15, 255))
    # Scrapyard crane & flag poles
    far.draw_line(680, 355, 770, 215, (28, 18, 14, 255), 4)
    far.draw_line(770, 215, 865, 235, (28, 18, 14, 255), 3)
    far.fill_poly([(180, 272), (222, 282), (180, 294)], (218, 112, 46, 220))
    far.fill_rect(177, 270, 181, 355, (26, 17, 14, 255))

    # MID: Open tracked convoy rig hangar + 3 hotspots
    mid = Canvas()
    mid.fill_poly([(0, 412), (960, 412), (960, 540), (0, 540)], (30, 23, 18, 250))
    mid.fill_poly([(0, 0), (125, 0), (85, 420), (0, 435)], (38, 28, 22, 245))
    mid.fill_poly([(960, 0), (835, 0), (875, 420), (960, 435)], (38, 28, 22, 245))
    mid.fill_rect(0, 0, 960, 60, (28, 21, 17, 240))

    # Left Hotspot (1): Scrapyard Jib Crane & Distiller Tank Rig
    mid.fill_rect(72, 165, 294, 412, (44, 34, 26, 235))
    mid.stroke_rect(72, 165, 294, 412, (227, 143, 82, 195), 2)
    mid.draw_line(98, 390, 145, 195, (92, 68, 48, 255), 5)
    mid.draw_line(145, 195, 268, 205, (92, 68, 48, 255), 4)
    mid.fill_rect(142, 275, 262, 362, (148, 92, 44, 255))
    mid.fill_rect(152, 285, 252, 305, (224, 152, 68, 220))
    mid.fill_circle(202, 250, 38, (245, 158, 72, 75), soft=True)

    # Center Hotspot (0): Ammo-Crate Tactical Map Table
    mid.fill_poly([(372, 295), (588, 295), (608, 405), (352, 405)], (48, 38, 28, 255))
    mid.fill_rect(386, 302, 574, 355, (196, 172, 128, 235))
    mid.draw_line(405, 340, 485, 315, (194, 62, 42, 230), 2)
    mid.draw_line(485, 315, 554, 336, (194, 62, 42, 230), 2)
    mid.fill_circle(480, 295, 65, (238, 162, 84, 62), soft=True)

    # Right Hotspot (2): Intercepted Shortwave Radio Rig
    mid.fill_rect(666, 172, 884, 412, (38, 32, 26, 240))
    mid.stroke_rect(666, 172, 884, 412, (227, 143, 82, 195), 2)
    mid.fill_rect(688, 194, 862, 270, (24, 32, 26, 255))
    mid.draw_line(702, 232, 848, 232, (132, 224, 138, 210), 2)
    mid.fill_circle(730, 318, 22, (74, 66, 54, 255))
    mid.fill_circle(786, 318, 22, (74, 66, 54, 255))
    mid.fill_circle(838, 318, 14, (236, 142, 62, 220))
    mid.fill_rect(856, 102, 862, 194, (130, 118, 102, 240))

    # NEAR: Foreground tarp corners, sunset Tyndall beams & ember motes
    near = Canvas()
    near.fill_poly([(0, 0), (195, 0), (0, 125)], (18, 13, 10, 225))
    near.fill_poly([(960, 0), (765, 0), (960, 125)], (18, 13, 10, 225))
    near.fill_rect(0, 506, 960, 540, (14, 10, 8, 235))
    near.fill_poly([(180, 0), (320, 0), (540, 540), (350, 540)], (245, 168, 86, 24))
    for i in range(32):
        px = (i * 149 + 55) % 920 + 20
        py = (i * 73 + 85) % 440 + 40
        near.fill_circle(px, py, 3 + (i % 3), (248, 152, 68, 110), soft=True)

    _write_rgba_png(OUT_DIR / "deck_frontier_far.png", WIDTH, HEIGHT, far.buf)
    _write_rgba_png(OUT_DIR / "deck_frontier_mid.png", WIDTH, HEIGHT, mid.buf)
    _write_rgba_png(OUT_DIR / "deck_frontier_near.png", WIDTH, HEIGHT, near.buf)


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    _draw_bastion()
    _draw_helix()
    _draw_frontier()
    print(f"Generated 9 3-layer parallax deck PNGs in {OUT_DIR}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
