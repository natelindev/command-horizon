"""Build weathered procedural GLB for the Iron Anvil War-Train campaign Behemoth.

Pure-Python stdlib (uses art/common/weathering.py PureMesh + bake_pure + export_pure_glb):
  wsl python3 art/frontier/build_behemoth_wartrain.py
"""
import math
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "art/common"))
import weathering  # noqa: E402

MATERIALS = {
    "Frontier_Ceramic": {"color": (0.34, 0.25, 0.18), "metallic": 0.22, "roughness": 0.52},
    "Frontier_Secondary": {"color": (0.48, 0.36, 0.24), "metallic": 0.28, "roughness": 0.50},
    "Frontier_Graphite": {"color": (0.04, 0.04, 0.045), "metallic": 0.65, "roughness": 0.44},
    "Frontier_Titanium": {"color": (0.28, 0.30, 0.31), "metallic": 0.78, "roughness": 0.36},
    "Frontier_Exhaust": {"color": (0.14, 0.11, 0.095), "metallic": 0.82, "roughness": 0.34},
    "Frontier_Furnace": {
        "color": (0.98, 0.42, 0.08),
        "metallic": 0.10,
        "roughness": 0.16,
        "emission": 0.95,
        "emission_color": (1.0, 0.44, 0.08),
    },
    "TeamColor_Frontier": {"color": (0.72, 0.22, 0.055), "metallic": 0.22, "roughness": 0.46},
}


def _add_bogie_wheels(mesh, y_positions, half_track=1.18, part_prefix="Wheel"):
    for wy in y_positions:
        mesh.add_cyl((0.0, wy, 0.38), 0.14, half_track * 2.1, "Frontier_Graphite", axis="X", segments=10, part=f"{part_prefix}Axle")
        for side in (-1, 1):
            mesh.add_cyl((side * half_track, wy, 0.38), 0.38, 0.18, "Frontier_Titanium", axis="X", segments=14, part=f"{part_prefix}Rim")
            mesh.add_cyl((side * (half_track + 0.08), wy, 0.38), 0.20, 0.08, "Frontier_Exhaust", axis="X", segments=10, part=f"{part_prefix}Hub")


def build_wartrain(output_path=None):
    loco = weathering.PureMesh("LocomotiveHull")

    # 1. Undercarriage rail chassis + 6 heavy driving wheels (+Y forward -> -Z Godot)
    loco.add_box((0.0, 0.0, 0.62), (2.75, 7.60, 0.56), "Frontier_Graphite", part="Underframe", bevel=0.05)
    _add_bogie_wheels(loco, [-2.75, -1.65, -0.45, 0.75, 1.95, 2.95], part_prefix="LocoWheel")

    # 2. Sloped armored cowcatcher plow at front (+Y)
    loco.add_box((0.0, 4.15, 0.62), (3.15, 1.25, 0.95), "Frontier_Titanium", rot=(-0.38, 0.0, 0.0), part="CowcatcherMain", bevel=0.06)
    for sx in (-1.05, -0.35, 0.35, 1.05):
        loco.add_box((sx, 4.42, 0.42), (0.28, 1.05, 0.55), "Frontier_Graphite", rot=(-0.22, 0.0, 0.0), part="PlowTooth", bevel=0.03)

    # 3. Boiler armor casing, recessed firebox vents, smokestack & rear armored cab
    loco.add_cyl((0.0, 1.15, 1.65), 1.08, 4.55, "Frontier_Ceramic", axis="Y", segments=14, part="BoilerDrum")
    loco.add_box((0.0, 1.15, 1.48), (2.85, 4.35, 1.25), "Frontier_Secondary", part="BoilerArmor", bevel=0.08)
    loco.add_box((0.0, 1.15, 2.22), (1.75, 3.85, 0.36), "Frontier_Ceramic", part="DorsalSpine", bevel=0.04)
    # Recessed firebox & radiator slots along flanks for dark AO
    for side in (-1, 1):
        loco.add_box((side * 1.48, 0.85, 1.28), (0.14, 3.80, 0.45), "Frontier_Graphite", part="SideSkirtRecess")
        for vy in (-0.35, 0.55, 1.45, 2.35):
            loco.add_box((side * 1.52, vy, 1.48), (0.16, 0.42, 0.56), "Frontier_Titanium", part="ArmorRib", bevel=0.02)
            loco.add_box((side * 1.46, vy + 0.44, 1.38), (0.08, 0.32, 0.24), "Frontier_Furnace", part="FireboxGlow")
        loco.add_box((side * 1.50, -1.85, 1.55), (0.12, 1.45, 0.45), "TeamColor_Frontier", part="CabTeamPlate", bevel=0.02)

    # Armored locomotive cab (-Y rear) & twin exhaust stacks (+Y front)
    loco.add_box((0.0, -2.25, 1.88), (2.95, 2.35, 1.95), "Frontier_Ceramic", part="ArmoredCab", bevel=0.08)
    loco.add_box((0.0, -2.25, 2.95), (3.15, 2.55, 0.28), "Frontier_Titanium", part="CabRoof", bevel=0.04)
    loco.add_box((0.0, -1.06, 2.32), (1.85, 0.14, 0.26), "Frontier_Furnace", part="CabVisor")
    for sx in (-0.65, 0.65):
        loco.add_cyl((sx, 2.75, 2.68), 0.24, 0.88, "Frontier_Exhaust", axis="Z", segments=12, r_top=0.32, part="Smokestack")
        loco.add_cyl((sx, 2.75, 3.16), 0.20, 0.12, "Frontier_Furnace", axis="Z", segments=10, part="StackGlow")

    # 4. Flak Turret (mounted atop forward boiler)
    flak_pos = (0.0, 1.65, 2.45)
    flak = weathering.PureMesh("FlakTurret", offset=flak_pos)
    flak.add_cyl((0.0, 0.0, 0.16), 0.72, 0.32, "Frontier_Graphite", axis="Z", segments=12, part="FlakRing")
    flak.add_box((0.0, -0.08, 0.48), (1.15, 1.25, 0.56), "Frontier_Secondary", part="FlakHousing", bevel=0.05)
    for sx in (-0.24, 0.24):
        flak.add_cyl((sx, 0.92, 0.54), 0.075, 1.35, "Frontier_Titanium", axis="Y", segments=10, part="FlakBarrel")

    # 5. Siege Howitzer Turret (mounted atop armored cab roof)
    how_pos = (0.0, -2.15, 3.12)
    howitzer = weathering.PureMesh("HowitzerTurret", offset=how_pos)
    howitzer.add_cyl((0.0, 0.0, 0.18), 0.86, 0.36, "Frontier_Graphite", axis="Z", segments=12, part="HowitzerRing")
    howitzer.add_box((0.0, -0.15, 0.62), (1.45, 1.65, 0.72), "Frontier_Ceramic", part="HowitzerCasemate", bevel=0.06)
    howitzer.add_cyl((0.0, 1.15, 0.78), 0.18, 1.85, "Frontier_Titanium", axis="Y", segments=12, r_top=0.22, part="HowitzerBarrel")
    howitzer.add_box((0.0, -0.98, 0.65), (0.88, 0.32, 0.42), "TeamColor_Frontier", part="HowitzerBustle", bevel=0.02)

    # 6. Coupled Armored Car Template
    car = weathering.PureMesh("ArmoredCarTemplate", offset=(0.0, 0.0, 0.0))
    car.add_box((0.0, 0.0, 0.56), (2.65, 5.80, 0.48), "Frontier_Graphite", part="CarChassis", bevel=0.04)
    _add_bogie_wheels(car, [-2.05, -1.15, 1.15, 2.05], half_track=1.14, part_prefix="CarWheel")
    car.add_box((0.0, 0.0, 1.38), (2.78, 5.55, 1.18), "Frontier_Ceramic", part="CarHull", bevel=0.07)
    car.add_box((0.0, 0.0, 2.08), (2.35, 4.95, 0.28), "Frontier_Secondary", part="CarDeck", bevel=0.04)
    car.add_cyl((0.0, 0.0, 2.42), 0.68, 0.48, "Frontier_Titanium", axis="Z", segments=12, part="CarTurret")
    car.add_cyl((0.0, 0.72, 2.48), 0.09, 1.05, "Frontier_Exhaust", axis="Y", segments=10, part="CarBarrel")
    for side in (-1, 1):
        car.add_box((side * 1.42, 0.0, 1.32), (0.12, 4.65, 0.36), "Frontier_Titanium", part="CarSkirt", bevel=0.02)
        car.add_box((side * 1.44, 0.0, 1.62), (0.10, 1.40, 0.24), "TeamColor_Frontier", part="CarTeamStripe", bevel=0.01)
    # Front/rear rail coupler buffers
    for sy in (-3.05, 3.05):
        car.add_box((0.0, sy, 0.68), (0.62, 0.45, 0.32), "Frontier_Exhaust", part="Coupler")

    nodes = [
        {"name": "LocomotiveHull", "mesh": loco, "parent": None},
        {"name": "FlakTurret", "mesh": flak, "translation": flak_pos, "parent": None},
        {"name": "HowitzerTurret", "mesh": howitzer, "translation": how_pos, "parent": None},
        {"name": "ArmoredCarTemplate", "mesh": car, "translation": (0.0, 0.0, 0.0), "parent": None},
    ]

    if output_path is None:
        output_path = ROOT / "assets/models/frontier/behemoth/IronAnvilWarTrain.glb"
    weathering.export_pure_glb(output_path, "IronAnvilWarTrain", nodes, MATERIALS)
    print(f"Exported weathered GLB: {output_path}")
    return Path(output_path)


if __name__ == "__main__":
    build_wartrain()
