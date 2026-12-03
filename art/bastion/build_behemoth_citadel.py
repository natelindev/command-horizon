"""Build weathered procedural GLB for the Apex Prism Citadel campaign Behemoth.

Pure-Python stdlib (uses art/common/weathering.py PureMesh + bake_pure + export_pure_glb):
  wsl python3 art/bastion/build_behemoth_citadel.py
"""
import math
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "art/common"))
import weathering  # noqa: E402

MATERIALS = {
    "Bastion_Armor": {"color": (0.12, 0.16, 0.18), "metallic": 0.35, "roughness": 0.46},
    "Bastion_Panels": {"color": (0.24, 0.30, 0.34), "metallic": 0.42, "roughness": 0.40},
    "Bastion_Mechanisms": {"color": (0.04, 0.05, 0.06), "metallic": 0.65, "roughness": 0.42},
    "Bastion_Steel": {"color": (0.36, 0.42, 0.46), "metallic": 0.80, "roughness": 0.30},
    "Bastion_Optics": {
        "color": (0.22, 0.78, 0.96),
        "metallic": 0.15,
        "roughness": 0.14,
        "emission": 0.95,
        "emission_color": (0.28, 0.86, 1.0),
    },
    "Bastion_PrismCore": {
        "color": (0.62, 0.94, 1.0),
        "metallic": 0.10,
        "roughness": 0.10,
        "emission": 1.0,
        "emission_color": (0.58, 0.92, 1.0),
    },
    "TeamColor_Bastion": {"color": (0.72, 0.34, 0.04), "metallic": 0.25, "roughness": 0.42},
}


def build_citadel(output_path=None):
    hull = weathering.PureMesh("CitadelBase")

    # 1. Stepped octagonal armored fortress plinth with recessed radiator vents
    hull.add_cyl((0.0, 0.0, 0.45), 3.7, 0.90, "Bastion_Mechanisms", axis="Z", segments=8, r_top=3.45, part="PlinthBase")
    hull.add_cyl((0.0, 0.0, 1.20), 3.1, 0.70, "Bastion_Armor", axis="Z", segments=8, r_top=2.75, part="UpperPlinth")
    hull.add_cyl((0.0, 0.0, 1.72), 2.35, 0.40, "Bastion_Panels", axis="Z", segments=8, r_top=2.10, part="TierCollar")

    # 8 heavy radial armored buttresses + recessed heat-sink louver bays (strong AO pockets)
    for i in range(8):
        ang = i * math.tau / 8.0
        ca, sa = math.cos(ang), math.sin(ang)
        hull.add_box(
            (ca * 2.85, sa * 2.85, 0.95),
            (1.15, 0.62, 1.55),
            "Bastion_Armor",
            rot=(0.0, -0.22, ang),
            part="Buttress",
            bevel=0.06,
        )
        hull.add_box(
            (ca * 2.25, sa * 2.25, 1.55),
            (0.75, 0.44, 0.90),
            "Bastion_Panels",
            rot=(0.0, -0.15, ang),
            part="UpperButtress",
            bevel=0.04,
        )
        # Recessed vent louver & glowing cooling conduit between buttresses
        vang = ang + math.tau / 16.0
        vc, vs = math.cos(vang), math.sin(vang)
        hull.add_box(
            (vc * 2.55, vs * 2.55, 0.82),
            (0.45, 0.85, 0.70),
            "Bastion_Mechanisms",
            rot=(0.0, 0.0, vang),
            part="VentRecess",
            bevel=0.02,
        )
        hull.add_box(
            (vc * 2.72, vs * 2.72, 0.82),
            (0.10, 0.54, 0.22),
            "Bastion_Optics",
            rot=(0.0, 0.0, vang),
            part="VentGlow",
        )
        if i % 2 == 0:
            hull.add_box(
                (ca * 3.12, sa * 3.12, 1.12),
                (0.32, 0.42, 0.35),
                "TeamColor_Bastion",
                rot=(0.0, 0.0, ang),
                part="TeamPlate",
                bevel=0.02,
            )

    # 2. Central prism spire tower with fluted structural ribs & emitter rings
    hull.add_lathe(
        [
            (1.70, 1.75),
            (1.52, 2.20),
            (1.36, 2.85),
            (1.22, 3.60),
            (1.06, 4.35),
            (0.92, 4.95),
            (1.12, 5.20),
        ],
        (0.0, 0.0, 0.0),
        (0.0, 0.0, 1.0),
        "Bastion_Panels",
        segments=8,
        part="PrismSpire",
    )
    # Glowing plasma core bands inside ribbed spire
    for rz in (2.35, 3.25, 4.15):
        hull.add_cyl((0.0, 0.0, rz), 1.30 - (rz - 2.0) * 0.14, 0.24, "Bastion_PrismCore", axis="Z", segments=8, part="CoreRing")
    # 4 vertical spire armor ribs forming deep shadowed slots
    for i in range(4):
        ang = i * math.tau / 4.0 + math.pi * 0.25
        ca, sa = math.cos(ang), math.sin(ang)
        hull.add_box(
            (ca * 1.42, sa * 1.42, 3.45),
            (0.38, 0.42, 3.15),
            "Bastion_Steel",
            rot=(0.0, -0.10, ang),
            part="SpireRib",
            bevel=0.03,
        )
        hull.add_rod((ca * 2.15, sa * 2.15, 1.85), (ca * 1.32, sa * 1.32, 4.65), 0.11, "Bastion_Mechanisms", segments=8, part="SpireStrut")

    # 3. Rotating Prism Emitter Crown (separate node for runtime rotation)
    crown_z = 5.45
    crown = weathering.PureMesh("CitadelCrown", offset=(0.0, 0.0, crown_z))
    crown.add_cyl((0.0, 0.0, 0.0), 1.75, 0.42, "Bastion_Armor", axis="Z", segments=8, r_top=1.55, part="CrownRing")
    crown.add_cyl((0.0, 0.0, 0.42), 0.68, 0.65, "Bastion_PrismCore", axis="Z", segments=8, r_top=0.28, part="CrownCrystal")
    crown.add_cyl((0.0, 0.0, 0.92), 0.18, 0.55, "Bastion_Steel", axis="Z", segments=8, r_top=0.04, part="CrownFinial")
    for i in range(4):
        ang = i * math.tau / 4.0
        ca, sa = math.cos(ang), math.sin(ang)
        crown.add_box(
            (ca * 1.72, sa * 1.72, 0.15),
            (0.92, 0.46, 0.72),
            "Bastion_Panels",
            rot=(0.0, 0.18, ang),
            part="EmitterProng",
            bevel=0.04,
        )
        crown.add_box(
            (ca * 2.08, sa * 2.08, 0.10),
            (0.30, 0.22, 0.26),
            "Bastion_Optics",
            rot=(0.0, 0.0, ang),
            part="EmitterLens",
        )

    # 4. Satellite Geothermal Cooling Station pylon mesh (instanced by CoolingStations)
    pylon = weathering.PureMesh("CoolingPylon", offset=(0.0, 0.0, 0.0))
    pylon.add_cyl((0.0, 0.0, 0.30), 0.95, 0.60, "Bastion_Mechanisms", axis="Z", segments=8, r_top=0.82, part="PylonFoot")
    pylon.add_cyl((0.0, 0.0, 1.15), 0.62, 1.15, "Bastion_Panels", axis="Z", segments=8, r_top=0.52, part="PylonCore")
    pylon.add_cyl((0.0, 0.0, 1.85), 0.72, 0.26, "Bastion_Optics", axis="Z", segments=8, part="PylonGlow")
    pylon.add_cyl((0.0, 0.0, 2.25), 0.60, 0.52, "Bastion_Armor", axis="Z", segments=8, r_top=0.38, part="PylonCap")
    for i in range(4):
        ang = i * math.tau / 4.0
        ca, sa = math.cos(ang), math.sin(ang)
        pylon.add_box((ca * 0.72, sa * 0.72, 1.15), (0.28, 0.24, 1.55), "Bastion_Steel", rot=(0.0, 0.0, ang), part="PylonFin", bevel=0.02)

    nodes = [
        {"name": "CitadelBase", "mesh": hull, "parent": None},
        {"name": "CitadelCrown", "mesh": crown, "translation": (0.0, 0.0, crown_z), "parent": None},
        {"name": "CoolingPylonTemplate", "mesh": pylon, "translation": (0.0, 0.0, 0.0), "parent": None},
    ]

    if output_path is None:
        output_path = ROOT / "assets/models/bastion/behemoth/ApexPrismCitadel.glb"
    weathering.export_pure_glb(output_path, "ApexPrismCitadel", nodes, MATERIALS)
    print(f"Exported weathered GLB: {output_path}")
    return Path(output_path)


if __name__ == "__main__":
    build_citadel()
