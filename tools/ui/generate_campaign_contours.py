#!/usr/bin/env python3
"""Generate 16 tactical contour briefing maps under assets/ui/campaign/contours/
and enrich assets/audio/campaign/briefings.json with timeline directives."""
import json
import math
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
CONTOUR_DIR = ROOT / "assets/ui/campaign/contours"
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
    "bastion": ((18, 22, 24), (74, 68, 46), (226, 193, 128)),
    "helix": ((12, 20, 28), (34, 78, 96), (118, 224, 240)),
    "frontier": ((26, 18, 14), (92, 56, 36), (232, 152, 86)),
}


def generate_contours():
    CONTOUR_DIR.mkdir(parents=True, exist_ok=True)
    w, h = 512, 320
    for mid, fac, seed in MISSIONS:
        bg, line_dim, accent = PALETTES[fac]
        img = Image.new("RGB", (w, h), bg)
        px = img.load()
        for y in range(h):
            ny = y / float(h)
            for x in range(w):
                nx = x / float(w)
                elev = (
                    math.sin(nx * 6.2 + seed * 0.3) * math.cos(ny * 4.8 - seed * 0.2) * 0.5
                    + math.sin((nx + ny) * 9.0 + seed) * 0.25
                    + math.cos((nx * 1.4 - ny * 1.1) * 5.0 + seed * 0.7) * 0.25
                )
                band = (elev + 1.0) * 6.0
                frac = abs(band - round(band))
                if frac < 0.055:
                    px[x, y] = accent if int(round(band)) % 3 == 0 else line_dim
                else:
                    shade = max(0.0, min(1.0, (elev + 1.0) * 0.5))
                    px[x, y] = (
                        int(bg[0] + shade * 14),
                        int(bg[1] + shade * 16),
                        int(bg[2] + shade * 18),
                    )
        draw = ImageDraw.Draw(img)
        for gx in range(0, w, 64):
            draw.line([(gx, 0), (gx, h)], fill=line_dim, width=1)
        for gy in range(0, h, 64):
            draw.line([(0, gy), (w, gy)], fill=line_dim, width=1)
        out = CONTOUR_DIR / f"{mid}.png"
        img.save(out, "PNG")
    print(f"Generated {len(MISSIONS)} contour maps in {CONTOUR_DIR}")


def enrich_briefings():
    data = json.loads(BRIEFINGS_JSON.read_text(encoding="utf-8"))
    for idx, (mid, fac, seed) in enumerate(MISSIONS):
        if mid not in data or not isinstance(data[mid], dict):
            data[mid] = {
                "segments": [
                    {
                        "id": f"{mid}.briefing.01",
                        "en": f"Tactical deployment briefing for operation {mid}.",
                        "zh": f"行动 {mid} 战术部署简报。",
                        "stream": "",
                        "duration": 10.0,
                    },
                    {
                        "id": f"{mid}.briefing.02",
                        "en": "Secure forward positions and prepare for hostile counterattacks.",
                        "zh": "稳固前沿阵地，准备迎击敌军反扑。",
                        "stream": "",
                        "duration": 10.0,
                    },
                ],
                "duration": 20.0,
            }
        segs = data[mid].get("segments", [])
        for s_idx, seg in enumerate(segs):
            if float(seg.get("duration", 0.0)) <= 0.0:
                seg["duration"] = 10.0
            px = round(0.18 + ((idx * 7 + s_idx * 17) % 64) / 100.0, 2)
            py = round(0.22 + ((idx * 11 + s_idx * 13) % 56) / 100.0, 2)
            tx = round(min(0.88, px + 0.24), 2)
            ty = round(min(0.84, py + 0.18), 2)
            if s_idx == 0:
                seg["directives"] = [
                    {"verb": "pan_to", "x": px, "y": py},
                    {"verb": "pulse_zone", "x": px, "y": py, "radius": 0.11},
                ]
            elif s_idx == 1:
                seg["directives"] = [
                    {"verb": "pan_to", "x": tx, "y": ty},
                    {"verb": "draw_arrow", "from": [px, py], "to": [tx, ty]},
                ]
            elif s_idx == 2:
                seg["directives"] = [
                    {"verb": "artillery_ring", "x": tx, "y": ty, "radius": 0.14},
                    {"verb": "draw_arrow", "from": [px, py], "to": [tx, ty]},
                ]
            else:
                seg["directives"] = [
                    {"verb": "pan_to", "x": 0.5, "y": 0.48},
                    {"verb": "pulse_zone", "x": tx, "y": ty, "radius": 0.12},
                ]
    BRIEFINGS_JSON.write_text(
        json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(f"Enriched {len(MISSIONS)} missions in {BRIEFINGS_JSON}")


if __name__ == "__main__":
    generate_contours()
    enrich_briefings()
