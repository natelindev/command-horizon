"""Build weathered procedural GLB for the CANTOR Hexapod Arbiter campaign Behemoth.

Pure-Python stdlib (uses art/common/weathering.py PureMesh + bake_pure + export_pure_glb):
  wsl python3 art/helix/build_behemoth_arbiter.py
"""
import math
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "art/common"))
import weathering  # noqa: E402

MATERIALS = {
    "Helix_Ceramic": {"color": (0.72, 0.74, 0.69), "metallic": 0.18, "roughness": 0.36},
    "Helix_Secondary": {"color": (0.36, 0.42, 0.43), "metallic": 0.30, "roughness": 0.42},
    "Helix_Graphite": {"color": (0.03, 0.045, 0.055), "metallic": 0.66, "roughness": 0.34},
    "Helix_Titanium": {"color": (0.25, 0.31, 0.34), "metallic": 0.80, "roughness": 0.28},
    "Helix_PlasmaCore": {
        "color": (0.10, 0.86, 0.96),
        "metallic": 0.12,
        "roughness": 0.14,
        "emission": 1.0,
        "emission_color": (0.10, 0.86, 0.98),
    },
    "Helix_Warning": {"color": (0.90, 0.24, 0.04), "metallic": 0.14, "roughness": 0.46},
    "TeamColor_Helix": {"color": (0.02, 0.28, 0.32), "metallic": 0.26, "roughness": 0.40},
}


def build_arbiter(output_path=None):
    hull = weathering.PureMesh("ArbiterHull")

    # 1. Central elevated hexagonal dreadnought hull (+Y forward, +Z up)
    hull.add_cyl((0.0, 0.0, 2.25), 2.85, 1.35, "Helix_Graphite", axis="Z", segments=6, r_top=3.15, part="UnderChassis")
    hull.add_cyl((0.0, 0.0, 3.05), 3.15, 0.78, "Helix_Ceramic", axis="Z", segments=6, r_top=2.75, part="MainCarapace")
    hull.add_box((0.0, 0.35, 3.55), (2.75, 3.45, 0.72), "Helix_Ceramic", part="CommandDeck", bevel=0.08)
    hull.add_box((0.0, 1.75, 3.15), (1.75, 1.45, 0.68), "Helix_Secondary", rot=(-0.18, 0.0, 0.0), part="ForwardProw", bevel=0.06)
    hull.add_box((0.0, 2.38, 3.10), (0.92, 0.22, 0.20), "Helix_PlasmaCore", part="VisorSlit")
    hull.add_box((0.0, -1.55, 3.38), (2.15, 1.25, 0.56), "Helix_Secondary", part="AftReactor", bevel=0.05)

    # Dorsal twin emitter pods (left cannon + right drone bay housings)
    for side in (-1, 1):
        hull.add_box((side * 1.95, 0.25, 3.45), (0.95, 2.35, 0.85), "Helix_Secondary", part="DorsalPod", bevel=0.06)
        hull.add_box((side * 1.95, 0.25, 3.92), (0.58, 1.65, 0.14), "TeamColor_Helix", part="PodTeamPlate", bevel=0.02)
        # Recessed vent gills under dorsal pods for deep cavity AO
        for vy in (-0.55, 0.05, 0.65):
            hull.add_box((side * 2.40, vy, 3.42), (0.14, 0.32, 0.42), "Helix_Graphite", part="PodVent")
        if side < 0:
            hull.add_cyl((side * 1.95, 1.75, 3.42), 0.18, 1.45, "Helix_Titanium", axis="Y", segments=12, part="IonBarrel")
            hull.add_cyl((side * 1.95, 2.50, 3.42), 0.22, 0.18, "Helix_PlasmaCore", axis="Y", segments=12, part="IonMuzzle")
        else:
            hull.add_box((side * 1.95, 1.45, 3.48), (0.62, 0.22, 0.44), "Helix_Graphite", part="DroneBayGate")
            hull.add_box((side * 1.95, 1.54, 3.48), (0.44, 0.08, 0.20), "Helix_Warning", part="BayWarning")

    # Ventral EMP oscillator dome under chassis
    hull.add_cyl((0.0, 0.0, 1.48), 0.92, 0.36, "Helix_Titanium", axis="Z", segments=12, r_top=1.12, part="EmpHousing")
    hull.add_cyl((0.0, 0.0, 1.28), 0.65, 0.18, "Helix_PlasmaCore", axis="Z", segments=12, part="EmpCore")

    # 2. 6 articulated hexapod walking legs resting firmly on Z = 0
    for i in range(6):
        ang = (i * math.tau / 6.0) + math.pi / 6.0
        ca, sa = math.cos(ang), math.sin(ang)
        hip = (ca * 2.55, sa * 2.55, 2.35)
        knee = (ca * 3.85, sa * 3.85, 2.72)
        ankle = (ca * 4.45, sa * 4.45, 0.48)
        # Hip armored socket
        hull.add_cyl(hip, 0.48, 0.56, "Helix_Graphite", axis="Z", segments=10, part=f"LegHip_{i}")
        # Upper femur strut + armor sheath
        hull.add_rod(hip, knee, 0.22, "Helix_Titanium", segments=10, part=f"LegFemur_{i}")
        mid_fk = ((hip[0] + knee[0]) * 0.5, (hip[1] + knee[1]) * 0.5, (hip[2] + knee[2]) * 0.5 + 0.12)
        hull.add_box(mid_fk, (1.15, 0.44, 0.40), "Helix_Ceramic", rot=(0.0, -0.25, ang), part=f"FemurArmor_{i}", bevel=0.04)
        # Knee joint + lower tibia strut
        hull.add_cyl(knee, 0.34, 0.48, "Helix_Secondary", axis="Z", segments=10, part=f"LegKnee_{i}")
        hull.add_rod(knee, ankle, 0.19, "Helix_Titanium", segments=10, part=f"LegTibia_{i}")
        mid_ka = ((knee[0] + ankle[0]) * 0.5, (knee[1] + ankle[1]) * 0.5, (knee[2] + ankle[2]) * 0.5)
        hull.add_box(mid_ka, (0.42, 0.46, 1.45), "Helix_Secondary", rot=(0.0, 0.26, ang), part=f"TibiaArmor_{i}", bevel=0.04)
        # Armored foot pad
        hull.add_cyl((ankle[0], ankle[1], 0.20), 0.58, 0.40, "Helix_Graphite", axis="Z", segments=8, r_top=0.40, part=f"LegFoot_{i}")

    # 3. Rotating Central Harmonic Shield Ring (separate node)
    ring_z = 4.18
    ring = weathering.PureMesh("ArbiterShieldRing", offset=(0.0, 0.0, ring_z))
    for i in range(12):
        ang = i * math.tau / 12.0
        ca, sa = math.cos(ang), math.sin(ang)
        ring.add_box((ca * 1.28, sa * 1.28, 0.0), (0.30, 0.72, 0.26), "Helix_Secondary", rot=(0.0, 0.0, ang), part="ShieldArc", bevel=0.03)
        if i % 3 == 0:
            ring.add_box((ca * 1.42, sa * 1.42, 0.06), (0.24, 0.28, 0.34), "Helix_PlasmaCore", rot=(0.0, 0.0, ang), part="ShieldNode")

    # 4. Subsystem Module Housing Template
    sub = weathering.PureMesh("SubsystemHousingTemplate", offset=(0.0, 0.0, 0.0))
    sub.add_box((0.0, 0.0, 0.0), (1.05, 1.05, 0.68), "Helix_Secondary", part="SubHousing", bevel=0.05)
    sub.add_cyl((0.0, 0.0, 0.40), 0.36, 0.26, "Helix_PlasmaCore", axis="Z", segments=10, part="SubCore")
    sub.add_box((0.0, 0.0, 0.56), (0.64, 0.64, 0.14), "Helix_Warning", part="SubCap", bevel=0.02)

    nodes = [
        {"name": "ArbiterHull", "mesh": hull, "parent": None},
        {"name": "ArbiterShieldRing", "mesh": ring, "translation": (0.0, 0.0, ring_z), "parent": None},
        {"name": "SubsystemHousingTemplate", "mesh": sub, "translation": (0.0, 0.0, 0.0), "parent": None},
    ]

    if output_path is None:
        output_path = ROOT / "assets/models/helix/behemoth/HexapodArbiter.glb"
    weathering.export_pure_glb(output_path, "HexapodArbiter", nodes, MATERIALS)
    print(f"Exported weathered GLB: {output_path}")
    return Path(output_path)


if __name__ == "__main__":
    build_arbiter()
