#!/usr/bin/env python3
"""Generate 16 tactical contour briefing maps under assets/ui/campaign/contours/
using pure-stdlib Python PNG encoding (zlib + struct, zero PIL/numpy) derived
directly from the aligned battlefields/*.gd terrain definitions."""
import math
import re
import struct
import sys
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONTOUR_DIR = ROOT / "assets/ui/campaign/contours"
CATALOG_GD = ROOT / "source/match/campaign/CampaignCatalog.gd"
BRIEFINGS_JSON = ROOT / "assets/audio/campaign/briefings.json"

MISSIONS = [
    ("supply_line", "bastion", 11),
    ("first_orders", "bastion", 17),
    ("split_signal", "bastion", 23),
    ("bastion_cinder_ford", "bastion", 29),
    ("broken_foundry", "bastion", 37),
    ("command_horizon", "bastion", 43),
    ("helix_quiet_streets", "helix", 53),
    ("helix_the_gate", "helix", 59),
    ("helix_cinder_ford", "helix", 67),
    ("helix_pruning", "helix", 73),
    ("helix_severance", "helix", 79),
    ("frontier_drainage", "frontier", 89),
    ("frontier_cinder_ford", "frontier", 97),
    ("frontier_salvage", "frontier", 103),
    ("frontier_wren", "frontier", 109),
    ("frontier_the_coalition", "frontier", 113),
]

PALETTES = {
    "bastion": {
        "bg": (16, 20, 22),
        "hill": (32, 36, 30),
        "line_dim": (68, 64, 44),
        "accent": (226, 193, 128),
        "water": (22, 46, 58),
        "road": (118, 102, 68),
        "rail": (166, 128, 72),
    },
    "helix": {
        "bg": (11, 18, 26),
        "hill": (20, 40, 52),
        "line_dim": (34, 78, 96),
        "accent": (118, 224, 240),
        "water": (16, 56, 78),
        "road": (56, 128, 146),
        "rail": (94, 186, 206),
    },
    "frontier": {
        "bg": (24, 16, 12),
        "hill": (44, 30, 22),
        "line_dim": (92, 56, 36),
        "accent": (232, 152, 86),
        "water": (28, 44, 52),
        "road": (132, 84, 52),
        "rail": (196, 126, 68),
    },
}


def write_png_rgb(path: Path, width: int, height: int, pixels: bytearray) -> None:
    """Encode an RGB bytearray (len == width*height*3) into a valid PNG file."""
    raw = bytearray()
    stride = width * 3
    for y in range(height):
        raw.append(0)
        start = y * stride
        raw.extend(pixels[start : start + stride])
    compressed = zlib.compress(bytes(raw), 6)

    def chunk(tag: bytes, data: bytes) -> bytes:
        body = tag + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", compressed) + chunk(b"IEND", b"")
    path.write_bytes(png)


def parse_mission_maps() -> dict:
    text = CATALOG_GD.read_text(encoding="utf-8")
    m = re.search(r"const\s+MISSION_MAPS\s*=\s*\{(.*?)\n\}", text, re.S)
    if not m:
        return {}
    block = m.group(1)
    result = {}
    for mid, tscn in re.findall(r'"([^"]+)"\s*:\s*"(res://[^"]+\.tscn)"', block):
        rel = tscn.replace("res://", "").replace(".tscn", ".gd")
        result[mid] = ROOT / rel
    return result


def _vec2_list(body: str) -> list:
    return [(float(x), float(y)) for x, y in re.findall(r"Vector2\(\s*([-0-9.]+)\s*,\s*([-0-9.]+)\s*\)", body)]


def _extract_section(text: str, key: str) -> str:
    m = re.search(rf'"{key}"\s*:\s*\n?\s*\[', text)
    if not m:
        return ""
    start = m.end() - 1
    depth = 0
    for i in range(start, len(text)):
        ch = text[i]
        if ch == "[":
            depth += 1
        elif ch == "]":
            depth -= 1
            if depth == 0:
                return text[start : i + 1]
    return ""


def _extract_dict_section(text: str, key: str) -> str:
    m = re.search(rf'"{key}"\s*:\s*\n?\s*\{{', text)
    if not m:
        return ""
    start = m.end() - 1
    depth = 0
    for i in range(start, len(text)):
        ch = text[i]
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return text[start : i + 1]
    return ""


def _split_top_dicts(arr_text: str) -> list:
    out = []
    depth = 0
    start = -1
    for i, ch in enumerate(arr_text):
        if ch == "{":
            if depth == 0:
                start = i
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0 and start >= 0:
                out.append(arr_text[start : i + 1])
                start = -1
    return out


def _transform_pt(pt, size, symmetry: str, player_idx: int, players: int):
    x, y = pt
    w, h = size
    if symmetry == "mirror_x":
        return (w - x, y) if player_idx % 2 == 1 else (x, y)
    if symmetry == "mirror_y":
        return (x, h - y) if player_idx % 2 == 1 else (x, y)
    cx, cy = w * 0.5, h * 0.5
    ang = player_idx * math.tau / max(1, players)
    ca, sa = math.cos(ang), math.sin(ang)
    dx, dy = x - cx, y - cy
    return (cx + dx * ca - dy * sa, cy + dx * sa + dy * ca)


def parse_battlefield(gd_path: Path) -> dict:
    if not gd_path.exists():
        return {"size": (192.0, 160.0), "tiers": [], "waters": [], "roads": [], "rails": [], "bases": []}
    text = gd_path.read_text(encoding="utf-8")
    sz_m = re.search(r'"size"\s*:\s*Vector2\(\s*([-0-9.]+)\s*,\s*([-0-9.]+)\s*\)', text)
    size = (float(sz_m.group(1)), float(sz_m.group(2))) if sz_m else (192.0, 160.0)
    pl_m = re.search(r'"players"\s*:\s*(\d+)', text)
    players = int(pl_m.group(1)) if pl_m else 2
    sym_m = re.search(r'"symmetry"\s*:\s*"([^"]+)"', text)
    symmetry = sym_m.group(1) if sym_m else "rotate"

    shared_text = _extract_dict_section(text, "shared")
    local_text = text.replace(shared_text, "") if shared_text else text

    tiers = []
    waters = []
    roads = []
    rails = []
    bases = []

    def add_polys_from(src_text: str, replicate: bool):
        reps = range(players) if replicate else [0]
        for blk in _split_top_dicts(_extract_section(src_text, "tiers")):
            hm = re.search(r'"height"\s*:\s*([-0-9.]+)', blk)
            height = float(hm.group(1)) if hm else 3.0
            poly_s = _extract_section(blk, "polygon")
            line_s = _extract_section(blk, "line")
            pts = _vec2_list(poly_s)
            if pts:
                for p_idx in reps:
                    tpts = [_transform_pt(pt, size, symmetry, p_idx, players) for pt in pts]
                    xs = [p[0] for p in tpts]
                    ys = [p[1] for p in tpts]
                    tiers.append((height, tpts, (min(xs), min(ys), max(xs), max(ys))))
            elif line_s:
                lpts = _vec2_list(line_s)
                wm = re.search(r'"width"\s*:\s*([-0-9.]+)', blk)
                half_w = (float(wm.group(1)) if wm else 5.0) * 0.5
                for p_idx in reps:
                    tl = [_transform_pt(pt, size, symmetry, p_idx, players) for pt in lpts]
                    waters_or = (height, tl, half_w)
                    # Store line-based tier as road-style ribbon height
                    tiers.append((height, tl, None, half_w))

        for blk in _split_top_dicts(_extract_section(src_text, "water")):
            poly_s = _extract_section(blk, "polygon")
            line_s = _extract_section(blk, "line")
            pts = _vec2_list(poly_s)
            if pts:
                for p_idx in reps:
                    tpts = [_transform_pt(pt, size, symmetry, p_idx, players) for pt in pts]
                    xs = [p[0] for p in tpts]
                    ys = [p[1] for p in tpts]
                    waters.append(("poly", tpts, (min(xs), min(ys), max(xs), max(ys))))
            elif line_s:
                lpts = _vec2_list(line_s)
                wm = re.search(r'"width"\s*:\s*([-0-9.]+)', blk)
                half_w = (float(wm.group(1)) if wm else 8.0) * 0.5
                for p_idx in reps:
                    tl = [_transform_pt(pt, size, symmetry, p_idx, players) for pt in lpts]
                    waters.append(("line", tl, half_w))

        for blk in _split_top_dicts(_extract_section(src_text, "roads")):
            lpts = _vec2_list(_extract_section(blk, "line"))
            if len(lpts) >= 2:
                wm = re.search(r'"width"\s*:\s*([-0-9.]+)', blk)
                half_w = (float(wm.group(1)) if wm else 4.0) * 0.5
                for p_idx in reps:
                    roads.append(([_transform_pt(pt, size, symmetry, p_idx, players) for pt in lpts], half_w))

        for blk in _split_top_dicts(_extract_section(src_text, "rails")):
            lpts = _vec2_list(_extract_section(blk, "line"))
            if len(lpts) >= 2:
                for p_idx in reps:
                    rails.append([_transform_pt(pt, size, symmetry, p_idx, players) for pt in lpts])

        for blk in _split_top_dicts(_extract_section(src_text, "bases")):
            sm = re.search(r'"start"\s*:\s*Vector2\(\s*([-0-9.]+)\s*,\s*([-0-9.]+)\s*\)', blk)
            if sm:
                pt = (float(sm.group(1)), float(sm.group(2)))
                for p_idx in reps:
                    bases.append(_transform_pt(pt, size, symmetry, p_idx, players))

    add_polys_from(local_text, True)
    if shared_text:
        add_polys_from(shared_text, False)

    return {
        "size": size,
        "tiers": tiers,
        "waters": waters,
        "roads": roads,
        "rails": rails,
        "bases": bases,
    }


def _point_in_poly(x: float, y: float, poly: list) -> bool:
    inside = False
    n = len(poly)
    j = n - 1
    for i in range(n):
        xi, yi = poly[i]
        xj, yj = poly[j]
        if ((yi > y) != (yj > y)) and (x < (xj - xi) * (y - yi) / ((yj - yi) if abs(yj - yi) > 1e-9 else 1e-9) + xi):
            inside = not inside
        j = i
    return inside


def _dist_seg(px: float, py: float, a, b) -> float:
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    lsq = dx * dx + dy * dy
    if lsq <= 1e-9:
        return math.hypot(px - ax, py - ay)
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / lsq))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


def _dist_polyline(px: float, py: float, pts: list) -> float:
    best = 1e9
    for i in range(len(pts) - 1):
        d = _dist_seg(px, py, pts[i], pts[i + 1])
        if d < best:
            best = d
    return best


def _set_px(buf: bytearray, w: int, h: int, x: int, y: int, col) -> None:
    if 0 <= x < w and 0 <= y < h:
        idx = (y * w + x) * 3
        buf[idx] = col[0]
        buf[idx + 1] = col[1]
        buf[idx + 2] = col[2]


def _draw_line(buf: bytearray, w: int, h: int, x0: float, y0: float, x1: float, y1: float, col, thickness: int = 1) -> None:
    steps = max(1, int(math.hypot(x1 - x0, y1 - y0) * 1.5))
    r = max(0, thickness // 2)
    for s in range(steps + 1):
        t = s / steps
        px = int(round(x0 + (x1 - x0) * t))
        py = int(round(y0 + (y1 - y0) * t))
        for oy in range(-r, r + 1):
            for ox in range(-r, r + 1):
                _set_px(buf, w, h, px + ox, py + oy, col)


def _draw_ring(buf: bytearray, w: int, h: int, cx: int, cy: int, radius: int, col) -> None:
    segs = max(24, radius * 6)
    for i in range(segs):
        a = i * math.tau / segs
        _set_px(buf, w, h, int(round(cx + math.cos(a) * radius)), int(round(cy + math.sin(a) * radius)), col)


def generate_contours():
    CONTOUR_DIR.mkdir(parents=True, exist_ok=True)
    mission_maps = parse_mission_maps()
    w, h = 512, 320
    cache = {}

    for mid, fac, seed in MISSIONS:
        gd_path = mission_maps.get(mid)
        key = str(gd_path) if gd_path else mid
        if key not in cache:
            cache[key] = parse_battlefield(gd_path) if gd_path else parse_battlefield(Path("__missing__"))
        bf = cache[key]
        mw, mh = bf["size"]
        pal = PALETTES[fac]
        bg = pal["bg"]
        hill = pal["hill"]
        line_dim = pal["line_dim"]
        accent = pal["accent"]
        water_col = pal["water"]

        # Sample coarse elevation grid (256x160) then bilinearly upsample + draw isolines
        gw, gh = 256, 160
        elev_grid = [0.0] * (gw * gh)
        water_mask = bytearray(gw * gh)

        # Normalize heights
        for gy in range(gh):
            wy = (gy + 0.5) / gh * mh
            for gx in range(gw):
                wx = (gx + 0.5) / gw * mw
                # Smooth natural micro-relief so flat zones still have subtle tactical contours
                e = (
                    math.sin(wx * 0.065 + seed * 0.13) * math.cos(wy * 0.055 - seed * 0.09) * 0.45
                    + math.sin((wx + wy) * 0.09 + seed * 0.21) * 0.25
                )
                for item in bf["tiers"]:
                    if len(item) == 3:
                        th, poly, (bx0, by0, bx1, by1) = item
                        if bx0 <= wx <= bx1 and by0 <= wy <= by1 and _point_in_poly(wx, wy, poly):
                            e += th * 0.65
                    else:
                        th, pts, _, hw = item
                        if _dist_polyline(wx, wy, pts) <= hw:
                            e += th * 0.55

                is_w = False
                for witem in bf["waters"]:
                    if witem[0] == "poly":
                        _, poly, (bx0, by0, bx1, by1) = witem
                        if bx0 <= wx <= bx1 and by0 <= wy <= by1 and _point_in_poly(wx, wy, poly):
                            is_w = True
                            e -= 1.2
                            break
                    else:
                        _, pts, hw = witem
                        if _dist_polyline(wx, wy, pts) <= hw:
                            is_w = True
                            e -= 1.2
                            break
                idx = gy * gw + gx
                elev_grid[idx] = e
                if is_w:
                    water_mask[idx] = 1

        e_min = min(elev_grid)
        e_max = max(elev_grid)
        e_span = max(1.0, e_max - e_min)

        pixels = bytearray(w * h * 3)
        for py in range(h):
            gyf = (py + 0.5) / h * (gh - 1)
            gy0 = int(gyf)
            gy1 = min(gh - 1, gy0 + 1)
            fy = gyf - gy0
            for px in range(w):
                gxf = (px + 0.5) / w * (gw - 1)
                gx0 = int(gxf)
                gx1 = min(gw - 1, gx0 + 1)
                fx = gxf - gx0

                e00 = elev_grid[gy0 * gw + gx0]
                e10 = elev_grid[gy0 * gw + gx1]
                e01 = elev_grid[gy1 * gw + gx0]
                e11 = elev_grid[gy1 * gw + gx1]
                e = (e00 * (1 - fx) + e10 * fx) * (1 - fy) + (e01 * (1 - fx) + e11 * fx) * fy
                norm = (e - e_min) / e_span

                is_water = water_mask[gy0 * gw + gx0] != 0
                band = norm * 9.0
                frac = abs(band - round(band))
                pidx = (py * w + px) * 3
                if is_water:
                    if frac < 0.08:
                        pixels[pidx : pidx + 3] = bytes(line_dim)
                    else:
                        pixels[pidx : pidx + 3] = bytes(water_col)
                elif frac < 0.075:
                    col = accent if int(round(band)) % 3 == 0 else line_dim
                    pixels[pidx : pidx + 3] = bytes(col)
                else:
                    pixels[pidx] = int(bg[0] + norm * (hill[0] - bg[0]))
                    pixels[pidx + 1] = int(bg[1] + norm * (hill[1] - bg[1]))
                    pixels[pidx + 2] = int(bg[2] + norm * (hill[2] - bg[2]))

        # Tactical gridlines
        for gx in range(0, w, 64):
            _draw_line(pixels, w, h, gx, 0, gx, h - 1, line_dim, 1)
        for gy in range(0, h, 64):
            _draw_line(pixels, w, h, 0, gy, w - 1, gy, line_dim, 1)

        # Roads & rails mapped from battlefield coordinates
        sx = (w - 1) / mw
        sy = (h - 1) / mh
        for rpts, _hw in bf["roads"]:
            for i in range(len(rpts) - 1):
                _draw_line(pixels, w, h, rpts[i][0] * sx, rpts[i][1] * sy, rpts[i + 1][0] * sx, rpts[i + 1][1] * sy, pal["road"], 2)
        for rpts in bf["rails"]:
            for i in range(len(rpts) - 1):
                _draw_line(pixels, w, h, rpts[i][0] * sx, rpts[i][1] * sy, rpts[i + 1][0] * sx, rpts[i + 1][1] * sy, pal["rail"], 2)

        # Base / sector tactical rings
        for bx, by in bf["bases"]:
            _draw_ring(pixels, w, h, int(round(bx * sx)), int(round(by * sy)), 9, accent)

        out = CONTOUR_DIR / f"{mid}.png"
        write_png_rgb(out, w, h, pixels)
    print(f"Generated {len(MISSIONS)} pure-stdlib contour maps in {CONTOUR_DIR}")


if __name__ == "__main__":
    generate_contours()
    if "--enrich-briefings" in sys.argv:
        import json
        data = json.loads(BRIEFINGS_JSON.read_text(encoding="utf-8"))
        for idx, (mid, _fac, _seed) in enumerate(MISSIONS):
            segs = data.get(mid, {}).get("segments", [])
            for s_idx, seg in enumerate(segs):
                px = round(0.18 + ((idx * 7 + s_idx * 17) % 64) / 100.0, 2)
                py = round(0.22 + ((idx * 11 + s_idx * 13) % 56) / 100.0, 2)
                tx = round(min(0.88, px + 0.24), 2)
                ty = round(min(0.84, py + 0.18), 2)
                if s_idx == 0:
                    seg["directives"] = [{"verb": "pan_to", "x": px, "y": py}, {"verb": "pulse_zone", "x": px, "y": py, "radius": 0.11}]
                elif s_idx == 1:
                    seg["directives"] = [{"verb": "pan_to", "x": tx, "y": ty}, {"verb": "draw_arrow", "from": [px, py], "to": [tx, ty]}]
                elif s_idx == 2:
                    seg["directives"] = [{"verb": "artillery_ring", "x": tx, "y": ty, "radius": 0.14}, {"verb": "draw_arrow", "from": [px, py], "to": [tx, ty]}]
                else:
                    seg["directives"] = [{"verb": "pan_to", "x": 0.5, "y": 0.48}, {"verb": "pulse_zone", "x": tx, "y": ty, "radius": 0.12}]
        BRIEFINGS_JSON.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
