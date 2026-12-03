"""Generate missing M3 faction research icons using pure Python stdlib.

Outputs 256x256 RGBA PNG icons matching the brushed metallic bevel + faction
glow aesthetic of `assets/ui/research/generated/*.png`.

Usage:
    python3 tools/ui/generate_research_icons.py
"""

import math
import os
import struct
import zlib
from pathlib import Path

SIZE = 256
OUT_DIR = Path(__file__).resolve().parents[2] / "assets" / "ui" / "research" / "generated"

# Faction palettes: (metal_hi, metal_lo, accent, accent_hot, rim)
PALETTES = {
    "bastion": (
        (178.0, 174.0, 166.0),
        (78.0, 76.0, 72.0),
        (235.0, 162.0, 52.0),
        (255.0, 224.0, 128.0),
        (42.0, 40.0, 38.0),
    ),
    "helix": (
        (170.0, 182.0, 194.0),
        (68.0, 82.0, 96.0),
        (46.0, 224.0, 245.0),
        (180.0, 250.0, 255.0),
        (28.0, 38.0, 48.0),
    ),
    "frontier": (
        (174.0, 164.0, 148.0),
        (78.0, 70.0, 58.0),
        (242.0, 134.0, 44.0),
        (255.0, 206.0, 108.0),
        (42.0, 34.0, 28.0),
    ),
}


def clamp(v, lo=0.0, hi=1.0):
    return lo if v < lo else (hi if v > hi else v)


def smoothstep(e0, e1, x):
    t = clamp((x - e0) / (e1 - e0))
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    return a + (b - a) * t


def mix3(c0, c1, t):
    return (mix(c0[0], c1[0], t), mix(c0[1], c1[1], t), mix(c0[2], c1[2], t))


def sd_box(px, py, cx, cy, hx, hy, r=0.0):
    dx = abs(px - cx) - (hx - r)
    dy = abs(py - cy) - (hy - r)
    qx = max(dx, 0.0)
    qy = max(dy, 0.0)
    return math.hypot(qx, qy) + min(max(dx, dy), 0.0) - r


def sd_circle(px, py, cx, cy, r):
    return math.hypot(px - cx, py - cy) - r


def sd_segment(px, py, ax, ay, bx, by, r=0.0):
    pax, pay = px - ax, py - ay
    bax, bay = bx - ax, by - ay
    denom = bax * bax + bay * bay
    h = clamp((pax * bax + pay * bay) / denom) if denom > 1e-8 else 0.0
    return math.hypot(pax - bax * h, pay - bay * h) - r


def sd_hex(px, py, cx, cy, r):
    qx = abs(px - cx)
    qy = abs(py - cy)
    return max(qx * 0.8660254 + qy * 0.5, qy) - r


def sd_octagon(px, py, cx, cy, r):
    qx = abs(px - cx)
    qy = abs(py - cy)
    k = 0.70710678
    return max(qx, qy, (qx + qy) * k) - r


def rot(px, py, cx, cy, deg):
    rad = math.radians(deg)
    c, s = math.cos(rad), math.sin(rad)
    dx, dy = px - cx, py - cy
    return cx + dx * c - dy * s, cy + dx * s + dy * c


def shade_metal(px, py, d, palette, bevel=0.055, brush=True):
    hi, lo, _, _, rim = palette
    # Directional top-left bevel shading + subtle brushed metal grain
    grad = clamp(0.55 - (px - 0.5) * 0.55 - (py - 0.5) * 0.80)
    edge = smoothstep(-bevel, 0.0, d)
    if brush:
        grain = 0.03 * math.sin(px * 220.0 + py * 45.0)
        grad = clamp(grad + grain)
    col = mix3(lo, hi, grad)
    # Bright specular catchlight on upper-left bevel, dark rim on edge
    catch = smoothstep(0.0, -bevel * 0.45, d) * smoothstep(-bevel, -bevel * 0.45, d)
    catch *= clamp(0.65 - (px - 0.5) * 0.8 - (py - 0.5) * 1.1)
    col = mix3(col, (242.0, 245.0, 248.0), catch * 0.55)
    col = mix3(col, rim, edge * 0.72)
    return col


def add_layer(dst_r, dst_g, dst_b, dst_a, r, g, b, a):
    if a <= 0.001:
        return dst_r, dst_g, dst_b, dst_a
    inv = 1.0 - a
    out_a = a + dst_a * inv
    if out_a <= 1e-6:
        return 0.0, 0.0, 0.0, 0.0
    out_r = (r * a + dst_r * dst_a * inv) / out_a
    out_g = (g * a + dst_g * dst_a * inv) / out_a
    out_b = (b * a + dst_b * dst_a * inv) / out_a
    return out_r, out_g, out_b, out_a


def eval_icon(name, px, py):
    aa = 1.5 / SIZE

    def cov(d):
        return 1.0 - smoothstep(-aa, aa, d)

    def glow_layer(r, g, b, a, d, pal, radius=0.045):
        _, _, acc, hot, _ = pal
        if d < radius:
            ga = math.exp(-max(0.0, d) * (2.6 / radius)) * 0.55
            r, g, b, a = add_layer(r, g, b, a, acc[0], acc[1], acc[2], ga)
        c = cov(d)
        if c > 0.0:
            core = smoothstep(0.0, -0.025, d)
            gc = mix3(acc, hot, core * 0.85)
            r, g, b, a = add_layer(r, g, b, a, gc[0], gc[1], gc[2], c)
        return r, g, b, a

    def metal_layer(r, g, b, a, d, pal, bevel=0.055, shadow=0.015):
        if shadow > 0.0:
            sd_sh = d - 0.010
            sa = (1.0 - smoothstep(-0.01, 0.03, sd_sh)) * 0.28
            r, g, b, a = add_layer(r, g, b, a, 12.0, 14.0, 18.0, sa)
        c = cov(d)
        if c > 0.0:
            mc = shade_metal(px, py, d, pal, bevel=bevel)
            r, g, b, a = add_layer(r, g, b, a, mc[0], mc[1], mc[2], c)
        return r, g, b, a

    r = g = b = a = 0.0

    if name == "field_rations":
        pal = PALETTES["bastion"]
        # Armored supply crate + clasp straps + glowing amber cross
        d_body = sd_box(px, py, 0.50, 0.52, 0.36, 0.30, 0.055)
        d_lid = sd_box(px, py, 0.50, 0.29, 0.32, 0.08, 0.03)
        r, g, b, a = metal_layer(r, g, b, a, min(d_body, d_lid), pal, bevel=0.06)
        # Straps
        d_s1 = sd_box(px, py, 0.30, 0.50, 0.045, 0.30, 0.012)
        d_s2 = sd_box(px, py, 0.70, 0.50, 0.045, 0.30, 0.012)
        r, g, b, a = metal_layer(r, g, b, a, min(d_s1, d_s2), pal, bevel=0.025, shadow=0.0)
        # Recessed dark emblem well
        d_well = sd_octagon(px, py, 0.50, 0.53, 0.145)
        r, g, b, a = add_layer(r, g, b, a, 24.0, 26.0, 30.0, cov(d_well))
        # Glowing amber cross/plus
        d_c1 = sd_box(px, py, 0.50, 0.53, 0.095, 0.028, 0.008)
        d_c2 = sd_box(px, py, 0.50, 0.53, 0.028, 0.095, 0.008)
        r, g, b, a = glow_layer(r, g, b, a, min(d_c1, d_c2), pal, radius=0.03)

    elif name == "pressurized_furnaces":
        pal = PALETTES["bastion"]
        # Heavy blast furnace cylinder + dome + side vents + glowing hearth window
        d_flange = sd_box(px, py, 0.50, 0.78, 0.34, 0.065, 0.025)
        d_dome = sd_circle(px, py, 0.50, 0.36, 0.27)
        d_drum = sd_box(px, py, 0.50, 0.54, 0.28, 0.22, 0.03)
        d_chimney = sd_box(px, py, 0.50, 0.17, 0.11, 0.09, 0.02)
        r, g, b, a = metal_layer(r, g, b, a, min(d_flange, min(d_dome, min(d_drum, d_chimney))), pal)
        # Armor ribs
        d_rib1 = sd_box(px, py, 0.27, 0.53, 0.04, 0.19, 0.012)
        d_rib2 = sd_box(px, py, 0.73, 0.53, 0.04, 0.19, 0.012)
        r, g, b, a = metal_layer(r, g, b, a, min(d_rib1, d_rib2), pal, bevel=0.025, shadow=0.0)
        # Hearth dark frame + molten amber core
        d_frame = sd_box(px, py, 0.50, 0.55, 0.14, 0.12, 0.035)
        r, g, b, a = add_layer(r, g, b, a, 22.0, 22.0, 24.0, cov(d_frame))
        d_fire = sd_box(px, py, 0.50, 0.56, 0.095, 0.075, 0.025)
        r, g, b, a = glow_layer(r, g, b, a, d_fire, pal, radius=0.05)

    elif name == "slag_recirculation":
        pal = PALETTES["bastion"]
        # Twin industrial heat-exchanger drums linked by glowing recirculation loop
        d_pipe_u = sd_segment(px, py, 0.28, 0.26, 0.72, 0.26, 0.065)
        d_pipe_l = sd_segment(px, py, 0.28, 0.74, 0.72, 0.74, 0.065)
        d_tank_l = sd_box(px, py, 0.26, 0.50, 0.12, 0.29, 0.05)
        d_tank_r = sd_box(px, py, 0.74, 0.50, 0.12, 0.29, 0.05)
        r, g, b, a = metal_layer(r, g, b, a, min(min(d_pipe_u, d_pipe_l), min(d_tank_l, d_tank_r)), pal)
        # Central heat core ring
        d_core_bg = sd_circle(px, py, 0.50, 0.50, 0.15)
        r, g, b, a = add_layer(r, g, b, a, 22.0, 24.0, 28.0, cov(d_core_bg))
        d_ring = abs(sd_circle(px, py, 0.50, 0.50, 0.115)) - 0.024
        d_slit_l = sd_box(px, py, 0.26, 0.50, 0.035, 0.14, 0.015)
        d_slit_r = sd_box(px, py, 0.74, 0.50, 0.035, 0.14, 0.015)
        r, g, b, a = glow_layer(r, g, b, a, min(d_ring, min(d_slit_l, d_slit_r)), pal, radius=0.04)

    elif name == "prism_calibration":
        pal = PALETTES["helix"]
        # Outer chamfered optical housing ring + central crystal prism + cyan laser line
        d_outer = sd_octagon(px, py, 0.50, 0.50, 0.36)
        d_inner_hole = sd_circle(px, py, 0.50, 0.50, 0.24)
        d_ring = max(d_outer, -d_inner_hole)
        r, g, b, a = metal_layer(r, g, b, a, d_ring, pal, bevel=0.045)
        # Dark optical well
        r, g, b, a = add_layer(r, g, b, a, 14.0, 20.0, 28.0, cov(d_inner_hole))
        # Faceted hex prism inside
        d_prism = sd_hex(px, py, 0.50, 0.50, 0.16)
        r, g, b, a = metal_layer(r, g, b, a, d_prism, pal, bevel=0.04, shadow=0.0)
        # Cyan calibration beam & crosshair notches
        d_beam = sd_segment(px, py, 0.12, 0.50, 0.88, 0.50, 0.016)
        d_vbeam = sd_segment(px, py, 0.50, 0.16, 0.50, 0.84, 0.014)
        d_gem = sd_hex(px, py, 0.50, 0.50, 0.065)
        r, g, b, a = glow_layer(r, g, b, a, min(d_gem, min(d_beam, d_vbeam)), pal, radius=0.04)

    elif name == "harmonic_lattice":
        pal = PALETTES["helix"]
        # Outer hex bezel + 6-node harmonic crystal lattice
        d_bezel = max(sd_hex(px, py, 0.50, 0.50, 0.38), -sd_hex(px, py, 0.50, 0.50, 0.28))
        r, g, b, a = metal_layer(r, g, b, a, d_bezel, pal, bevel=0.045)
        d_well = sd_hex(px, py, 0.50, 0.50, 0.28)
        r, g, b, a = add_layer(r, g, b, a, 12.0, 18.0, 26.0, cov(d_well))
        d_glow = 1.0
        pts = [(0.50, 0.50)]
        for k in range(6):
            ang = math.radians(k * 60.0 - 30.0)
            pts.append((0.50 + math.cos(ang) * 0.20, 0.50 + math.sin(ang) * 0.20))
        for k in range(1, 7):
            nxt = 1 + (k % 6)
            d_glow = min(d_glow, sd_segment(px, py, 0.50, 0.50, pts[k][0], pts[k][1], 0.013))
            d_glow = min(d_glow, sd_segment(px, py, pts[k][0], pts[k][1], pts[nxt][0], pts[nxt][1], 0.013))
            d_glow = min(d_glow, sd_circle(px, py, pts[k][0], pts[k][1], 0.036))
        d_glow = min(d_glow, sd_circle(px, py, 0.50, 0.50, 0.058))
        r, g, b, a = glow_layer(r, g, b, a, d_glow, pal, radius=0.035)

    elif name == "failsafe_capacitors":
        pal = PALETTES["helix"]
        # Twin titanium capacitor towers clamped in central busbar
        d_cap1 = sd_box(px, py, 0.33, 0.50, 0.125, 0.31, 0.05)
        d_cap2 = sd_box(px, py, 0.67, 0.50, 0.125, 0.31, 0.05)
        d_bus = sd_box(px, py, 0.50, 0.50, 0.33, 0.095, 0.025)
        r, g, b, a = metal_layer(r, g, b, a, min(d_bus, min(d_cap1, d_cap2)), pal, bevel=0.045)
        # Dark recessed windows
        d_w1 = sd_box(px, py, 0.33, 0.50, 0.055, 0.20, 0.02)
        d_w2 = sd_box(px, py, 0.67, 0.50, 0.055, 0.20, 0.02)
        r, g, b, a = add_layer(r, g, b, a, 14.0, 20.0, 28.0, cov(min(d_w1, d_w2)))
        # Cyan segmented charge cells + bridge arc
        d_cells = sd_segment(px, py, 0.33, 0.50, 0.67, 0.50, 0.022)
        for cy in (0.37, 0.50, 0.63):
            d_cells = min(d_cells, sd_box(px, py, 0.33, cy, 0.038, 0.032, 0.01))
            d_cells = min(d_cells, sd_box(px, py, 0.67, cy, 0.038, 0.032, 0.01))
        r, g, b, a = glow_layer(r, g, b, a, d_cells, pal, radius=0.035)

    elif name == "exhaust_scrubbers":
        pal = PALETTES["frontier"]
        # Twin angled ribbed catalytic exhaust scrubber canisters
        x1, y1 = rot(px, py, 0.50, 0.50, -18.0)
        d_c1 = sd_box(x1, y1, 0.36, 0.50, 0.115, 0.30, 0.045)
        d_c2 = sd_box(x1, y1, 0.64, 0.50, 0.115, 0.30, 0.045)
        d_br = sd_box(x1, y1, 0.50, 0.60, 0.28, 0.08, 0.02)
        r, g, b, a = metal_layer(r, g, b, a, min(d_br, min(d_c1, d_c2)), pal, bevel=0.045)
        # Cooling vents / glowing catalytic slots
        d_slots = 1.0
        for sy in (0.34, 0.43, 0.52):
            d_slots = min(d_slots, sd_box(x1, y1, 0.36, sy, 0.065, 0.018, 0.006))
            d_slots = min(d_slots, sd_box(x1, y1, 0.64, sy, 0.065, 0.018, 0.006))
        r, g, b, a = glow_layer(r, g, b, a, d_slots, pal, radius=0.028)

    elif name == "turbo_injectors":
        pal = PALETTES["frontier"]
        # Fuel rail + twin angled injector nozzles with glowing orange ignition tips
        d_rail = sd_box(px, py, 0.50, 0.27, 0.32, 0.085, 0.035)
        d_n1 = sd_box(px, py, 0.34, 0.52, 0.095, 0.20, 0.03)
        d_n2 = sd_box(px, py, 0.66, 0.52, 0.095, 0.20, 0.03)
        d_t1 = sd_segment(px, py, 0.34, 0.68, 0.34, 0.80, 0.045)
        d_t2 = sd_segment(px, py, 0.66, 0.68, 0.66, 0.80, 0.045)
        r, g, b, a = metal_layer(r, g, b, a, min(min(d_rail, min(d_n1, d_n2)), min(d_t1, d_t2)), pal)
        # Glowing fuel pressure gauge + injector spray cones
        d_glow = min(
            sd_circle(px, py, 0.50, 0.27, 0.045),
            min(sd_circle(px, py, 0.34, 0.82, 0.045), sd_circle(px, py, 0.66, 0.82, 0.045)),
        )
        r, g, b, a = glow_layer(r, g, b, a, d_glow, pal, radius=0.04)

    elif name == "jury_rigged_plating":
        pal = PALETTES["frontier"]
        # Two overlapping bolted scrap plates + corner hazard chevron
        x1, y1 = rot(px, py, 0.44, 0.44, -8.0)
        d_p1 = sd_box(x1, y1, 0.43, 0.45, 0.25, 0.23, 0.04)
        r, g, b, a = metal_layer(r, g, b, a, d_p1, pal, bevel=0.045)
        x2, y2 = rot(px, py, 0.58, 0.58, 7.0)
        d_p2 = sd_box(x2, y2, 0.58, 0.57, 0.24, 0.22, 0.04)
        r, g, b, a = metal_layer(r, g, b, a, d_p2, pal, bevel=0.045)
        # Rivets
        for rx, ry in [(0.42, 0.42), (0.72, 0.43), (0.41, 0.71), (0.71, 0.72)]:
            r, g, b, a = metal_layer(r, g, b, a, sd_circle(x2, y2, rx, ry, 0.028), pal, bevel=0.015, shadow=0.0)
        # Glowing weld / hazard bar
        d_weld = sd_box(x2, y2, 0.57, 0.57, 0.11, 0.032, 0.012)
        r, g, b, a = glow_layer(r, g, b, a, d_weld, pal, radius=0.035)

    elif name == "battlefield_alchemy":
        pal = PALETTES["frontier"]
        # Pressurized chemical reactor drum / alembic with steel collar & glowing reagent sightglass
        d_neck = sd_box(px, py, 0.50, 0.22, 0.11, 0.10, 0.025)
        d_flask = sd_circle(px, py, 0.50, 0.58, 0.28)
        d_base = sd_box(px, py, 0.50, 0.80, 0.24, 0.06, 0.02)
        r, g, b, a = metal_layer(r, g, b, a, min(d_neck, min(d_flask, d_base)), pal, bevel=0.055)
        # Dark sightglass well
        d_glass = sd_circle(px, py, 0.50, 0.57, 0.165)
        r, g, b, a = add_layer(r, g, b, a, 20.0, 22.0, 18.0, cov(d_glass))
        # Glowing chemical reagent + rising bubble
        d_liq = max(sd_circle(px, py, 0.50, 0.57, 0.135), 0.53 - py)
        d_bub1 = sd_circle(px, py, 0.45, 0.48, 0.032)
        d_bub2 = sd_circle(px, py, 0.55, 0.45, 0.022)
        r, g, b, a = glow_layer(r, g, b, a, min(d_liq, min(d_bub1, d_bub2)), pal, radius=0.04)

    return (
        int(clamp(r / 255.0) * 255.0 + 0.5),
        int(clamp(g / 255.0) * 255.0 + 0.5),
        int(clamp(b / 255.0) * 255.0 + 0.5),
        int(clamp(a) * 255.0 + 0.5),
    )


def write_png(path: Path, width: int, height: int, rgba_rows: bytearray) -> None:
    def chunk(tag: bytes, data: bytes) -> bytes:
        body = tag + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)
        start = y * stride
        raw.extend(rgba_rows[start : start + stride])
    idat = zlib.compress(bytes(raw), level=6)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    path.write_bytes(png)


ICONS = [
    "field_rations",
    "pressurized_furnaces",
    "slag_recirculation",
    "prism_calibration",
    "harmonic_lattice",
    "failsafe_capacitors",
    "exhaust_scrubbers",
    "turbo_injectors",
    "jury_rigged_plating",
    "battlefield_alchemy",
]


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    for name in ICONS:
        buf = bytearray(SIZE * SIZE * 4)
        idx = 0
        for y in range(SIZE):
            py = (y + 0.5) / SIZE
            for x in range(SIZE):
                px = (x + 0.5) / SIZE
                r, g, b, a = eval_icon(name, px, py)
                buf[idx] = r
                buf[idx + 1] = g
                buf[idx + 2] = b
                buf[idx + 3] = a
                idx += 4
        out_path = OUT_DIR / f"{name}.png"
        write_png(out_path, SIZE, SIZE, buf)
        print(f"Generated {out_path.name} ({SIZE}x{SIZE} RGBA)")


if __name__ == "__main__":
    main()
