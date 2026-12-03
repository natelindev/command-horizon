"""Rebuild Bastion air-combat GLBs, including baked vertex weathering.

With Blender:
  blender --background --factory-startup --python-exit-code 1 --python art/bastion/build_aircraft.py

Without Blender (pure-Python stdlib fallback for SkyhookDropship.glb):
  wsl python3 art/bastion/build_aircraft.py
"""
import math
from pathlib import Path
import runpy
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "art/common"))
import weathering  # noqa: E402

PURE_PALETTES = {
    "bastion": {
        "armor": ("Bastion_Armor", {"color": (0.072, 0.084, 0.074), "metallic": 0.22, "roughness": 0.48}),
        "panel": ("Bastion_Panels", {"color": (0.155, 0.172, 0.150), "metallic": 0.28, "roughness": 0.44}),
        "dark": ("Bastion_Mechanisms", {"color": (0.025, 0.031, 0.033), "metallic": 0.58, "roughness": 0.42}),
        "steel": ("Bastion_Steel", {"color": (0.30, 0.34, 0.35), "metallic": 0.78, "roughness": 0.30}),
        "nozzle": ("Bastion_TitaniumNozzle", {"color": (0.14, 0.135, 0.145), "metallic": 0.88, "roughness": 0.26}),
        "team": ("TeamColor_Bastion", {"color": (0.68, 0.31, 0.02), "metallic": 0.20, "roughness": 0.44}),
        "canopy": ("Bastion_CanopyGlass", {"color": (0.035, 0.072, 0.095), "metallic": 0.55, "roughness": 0.09, "emission": 0.04, "emission_color": (0.12, 0.38, 0.48)}),
        "glass": ("Bastion_Optics", {"color": (0.12, 0.58, 0.72), "metallic": 0.25, "roughness": 0.20, "emission": 0.65}),
        "burn": ("Bastion_Afterburner", {"color": (0.95, 0.48, 0.12), "metallic": 0.10, "roughness": 0.15, "emission": 1.0}),
        "mark": ("Bastion_Markings", {"color": (0.78, 0.77, 0.64), "metallic": 0.10, "roughness": 0.52}),
    },
    "helix": {
        "armor": ("Helix_Ceramic", {"color": (0.70, 0.72, 0.67), "metallic": 0.18, "roughness": 0.36}),
        "panel": ("Helix_Secondary", {"color": (0.36, 0.42, 0.42), "metallic": 0.28, "roughness": 0.42}),
        "dark": ("Helix_Graphite", {"color": (0.024, 0.038, 0.045), "metallic": 0.64, "roughness": 0.34}),
        "steel": ("Helix_Titanium", {"color": (0.24, 0.30, 0.33), "metallic": 0.80, "roughness": 0.28}),
        "nozzle": ("Helix_Nozzle", {"color": (0.09, 0.12, 0.14), "metallic": 0.86, "roughness": 0.24}),
        "team": ("TeamColor_Helix", {"color": (0.015, 0.24, 0.27), "metallic": 0.26, "roughness": 0.40}),
        "canopy": ("Helix_CanopyGlass", {"color": (0.022, 0.085, 0.125), "metallic": 0.68, "roughness": 0.07, "emission": 0.08, "emission_color": (0.08, 0.55, 0.68)}),
        "glass": ("Helix_Optics", {"color": (0.04, 0.70, 0.82), "metallic": 0.25, "roughness": 0.18, "emission": 1.0}),
        "burn": ("Helix_PlasmaCore", {"color": (0.06, 0.82, 0.95), "metallic": 0.10, "roughness": 0.15, "emission": 1.0}),
        "mark": ("Helix_Warning", {"color": (0.92, 0.24, 0.03), "metallic": 0.12, "roughness": 0.48}),
    },
    "frontier": {
        "armor": ("Frontier_Ceramic", {"color": (0.24, 0.29, 0.17), "metallic": 0.16, "roughness": 0.52}),
        "panel": ("Frontier_Secondary", {"color": (0.46, 0.38, 0.25), "metallic": 0.24, "roughness": 0.54}),
        "dark": ("Frontier_Graphite", {"color": (0.028, 0.036, 0.038), "metallic": 0.60, "roughness": 0.44}),
        "steel": ("Frontier_Titanium", {"color": (0.26, 0.30, 0.31), "metallic": 0.76, "roughness": 0.36}),
        "nozzle": ("Frontier_Exhaust", {"color": (0.13, 0.11, 0.095), "metallic": 0.82, "roughness": 0.34}),
        "team": ("TeamColor_Frontier", {"color": (0.72, 0.22, 0.055), "metallic": 0.22, "roughness": 0.46}),
        "canopy": ("Frontier_CanopyGlass", {"color": (0.06, 0.08, 0.055), "metallic": 0.46, "roughness": 0.11, "emission": 0.03, "emission_color": (0.25, 0.36, 0.22)}),
        "glass": ("Frontier_Optics", {"color": (0.62, 0.80, 0.56), "metallic": 0.25, "roughness": 0.20, "emission": 0.9}),
        "burn": ("Frontier_Afterburner", {"color": (0.96, 0.38, 0.08), "metallic": 0.10, "roughness": 0.18, "emission": 1.0}),
        "mark": ("Frontier_Canvas", {"color": (0.70, 0.65, 0.48), "metallic": 0.0, "roughness": 0.86}),
    },
}


def _chine_ring(y, zc, w_top, w_chine, w_bot, h_top, h_bot, cx=0.0):
    pts = [
        (0.0, zc + h_top),
        (w_top * 0.58, zc + h_top * 0.90),
        (w_top, zc + h_top * 0.55),
        (w_chine, zc),
        (w_bot, zc - h_bot * 0.62),
        (w_bot * 0.52, zc - h_bot),
        (0.0, zc - h_bot),
        (-w_bot * 0.52, zc - h_bot),
        (-w_bot, zc - h_bot * 0.62),
        (-w_chine, zc),
        (-w_top, zc + h_top * 0.55),
        (-w_top * 0.58, zc + h_top * 0.90),
    ]
    return [(cx + x, y, z) for x, z in pts]


def _wing_loft(mesh, x0, y0, x1, y1, c0, c1, z0, z1, t0, t1, mat, part):
    prof = [
        (0.0, 0.0),
        (0.25, 0.55),
        (0.68, 0.40),
        (1.0, 0.0),
        (0.68, -0.35),
        (0.25, -0.45),
    ]
    rings = []
    for x, y, c, z, t in ((x0, y0, c0, z0, t0), (x1, y1, c1, z1, t1)):
        ring = [(x, y + (0.5 - fy) * c, z + fz * t) for fy, fz in prof]
        if x1 < x0:
            ring = list(reversed(ring))
        rings.append(ring)
    mesh.add_loft(rings, mat, part=part, closed_caps=True)


def _tail_fin(mesh, x0, x1, y0_le, y0_te, y1_le, y1_te, z0, z1, t0, t1, mat, part):
    prof = [
        (0.0, 0.0),
        (0.28, 0.50),
        (0.68, 0.42),
        (1.0, 0.0),
        (0.68, -0.42),
        (0.28, -0.50),
    ]
    r0 = [(x0 + fx * t0, y0_le + (y0_te - y0_le) * fy, z0) for fy, fx in prof]
    r1 = [(x1 + fx * t1, y1_le + (y1_te - y1_le) * fy, z1) for fy, fx in prof]
    mesh.add_loft([r0, r1], mat, part=part, closed_caps=True)


def _build_rotor_mesh(name, radius, blades, mat_steel, mat_dark, mat_team):
    mesh = weathering.PureMesh(name)
    # Central spinner cone + hub ring
    mesh.add_cyl((0.0, 0.0, 0.0), 0.16, 0.18, mat_dark, axis="Z", segments=16, r_top=0.11, part="Spinner")
    mesh.add_cyl((0.0, 0.0, 0.11), 0.11, 0.10, mat_team, axis="Z", segments=14, r_top=0.04, part="SpinnerCap")
    # Pitched airfoil rotor blades radiating around local Z
    for i in range(blades):
        ang = i * math.tau / blades
        ca, sa = math.cos(ang), math.sin(ang)
        # Blade root arm
        mesh.add_rod((ca * 0.10, sa * 0.10, 0.0), (ca * 0.30, sa * 0.30, 0.0), 0.042, mat_steel, segments=8, part="BladeRoot")
        # Blade span
        bx = ca * (0.28 + (radius - 0.28) * 0.5)
        by = sa * (0.28 + (radius - 0.28) * 0.5)
        blen = radius - 0.26
        mesh.add_box(
            (bx, by, 0.01),
            (blen, 0.17, 0.032),
            mat_dark,
            rot=(0.16, 0.0, ang),
            part="RotorBlade",
            bevel=0.008,
        )
        # Blade tip warning stripe
        tx = ca * (radius - 0.14)
        ty = sa * (radius - 0.14)
        mesh.add_box(
            (tx, ty, 0.012),
            (0.18, 0.175, 0.034),
            mat_team,
            rot=(0.16, 0.0, ang),
            part="RotorTip",
            bevel=0.004,
        )
    return mesh


def build_skyhook_pure(faction="bastion", output_path=None):
    """Build and export a weathered SkyhookDropship.glb without Blender."""
    pal = PURE_PALETTES[faction]
    materials_spec = {name: spec for name, spec in pal.values()}
    m = {k: name for k, (name, _spec) in pal.items()}

    hull = weathering.PureMesh(f"{faction}_SkyhookDropship_Hull")

    # 1. Main armored chined troop-bay fuselage (+Y forward, +Z up)
    stations = [
        (-2.25, 0.96, 0.34, 0.44, 0.36, 0.30, 0.26),
        (-1.45, 0.96, 0.56, 0.72, 0.62, 0.44, 0.38),
        (-0.35, 0.96, 0.64, 0.80, 0.70, 0.48, 0.42),
        (0.75, 0.96, 0.62, 0.78, 0.68, 0.46, 0.40),
        (1.62, 0.92, 0.46, 0.60, 0.52, 0.36, 0.32),
        (2.28, 0.84, 0.26, 0.36, 0.30, 0.24, 0.22),
        (2.64, 0.78, 0.08, 0.12, 0.10, 0.10, 0.08),
    ]
    hull.add_loft([_chine_ring(*st) for st in stations], m["armor"], part="Fuselage")

    # 2. Dorsal armored spine fairing + turbine deck + team-color command band
    spine_stations = [
        (-1.75, 1.44, 0.26, 0.36, 0.44, 0.16, 0.06),
        (-0.45, 1.48, 0.34, 0.46, 0.54, 0.22, 0.08),
        (0.68, 1.46, 0.30, 0.40, 0.48, 0.18, 0.08),
    ]
    hull.add_loft([_chine_ring(*st) for st in spine_stations], m["panel"], part="SpineFairing")
    hull.add_box((0.0, -0.95, 1.69), (0.48, 0.62, 0.045), m["team"], part="DorsalTeamPlate", bevel=0.01)
    hull.add_cyl((0.0, -0.25, 1.72), 0.18, 0.10, m["dark"], axis="Z", segments=16, part="CommsDome")
    hull.add_rod((0.0, -0.25, 1.77), (-0.06, -0.45, 2.22), 0.022, m["steel"], segments=8, part="CommsAntenna")

    # 3. Stepped armored cockpit canopy with recessed structural mullions + nose FLIR turret
    canopy_stations = [
        (0.70, 1.34, 0.34, 0.18),
        (1.22, 1.32, 0.38, 0.28),
        (1.78, 1.18, 0.32, 0.22),
        (2.24, 1.00, 0.18, 0.10),
    ]
    c_rings = []
    for cy, zb, cw, ch in canopy_stations:
        c_rings.append([
            (0.0, cy, zb + ch),
            (cw * 0.62, cy, zb + ch * 0.78),
            (cw, cy, zb),
            (cw * 0.65, cy, zb - 0.04),
            (-cw * 0.65, cy, zb - 0.04),
            (-cw, cy, zb),
            (-cw * 0.62, cy, zb + ch * 0.78),
        ])
    hull.add_loft(c_rings, m["canopy"], part="CanopyGlass")
    # Canopy structural bow frames (dark mullions)
    for by, bz, bw, bh in ((1.18, 1.33, 0.40, 0.30), (1.72, 1.20, 0.34, 0.24)):
        hull.add_box((0.0, by, bz + bh * 0.75), (bw * 1.45, 0.075, 0.065), m["dark"], part="CanopyBow", bevel=0.01)
    # Nose FLIR gimbal turret & optics lens
    hull.add_cyl((0.0, 2.38, 0.62), 0.18, 0.24, m["dark"], axis="Z", segments=14, part="SensorTurret")
    hull.add_cyl((0.0, 2.52, 0.60), 0.11, 0.10, m["glass"], axis="Y", segments=12, part="SensorOptic")
    # Chin twin defensive autocannon blisters
    for side in (-1, 1):
        hull.add_box((side * 0.30, 1.88, 0.56), (0.14, 0.44, 0.14), m["dark"], part="ChinPod", bevel=0.015)
        hull.add_cyl((side * 0.30, 2.22, 0.56), 0.032, 0.36, m["steel"], axis="Y", segments=10, part="ChinBarrel")

    # 4. Recessed troop bay side doors & armored sponson rails (deep pockets for AO)
    for side in (-1, 1):
        # Upper and lower armored door sills creating a genuine recessed bay cavity
        hull.add_box((side * 0.78, 0.12, 1.26), (0.16, 1.56, 0.14), m["panel"], part="BayUpperRail", bevel=0.025)
        hull.add_box((side * 0.80, 0.12, 0.62), (0.20, 1.62, 0.16), m["panel"], part="BayLowerSill", bevel=0.025)
        hull.add_box((side * 0.74, -0.64, 0.94), (0.16, 0.18, 0.62), m["dark"], part="BayPillarAft", bevel=0.015)
        hull.add_box((side * 0.74, 0.88, 0.94), (0.16, 0.18, 0.62), m["dark"], part="BayPillarFwd", bevel=0.015)
        # Half-open recessed armored troop bay shutter + glowing interior strip
        hull.add_box((side * 0.71, 0.12, 0.94), (0.06, 1.26, 0.50), m["dark"], part="BayInterior")
        hull.add_box((side * 0.76, -0.18, 0.94), (0.08, 0.54, 0.46), m["panel"], part="BayDoor", bevel=0.015)
        hull.add_box((side * 0.79, 0.36, 1.14), (0.04, 0.42, 0.05), m["glass"], part="BayLight")
        # External troop-bay team-color armor plate
        hull.add_box((side * 0.86, 0.12, 0.63), (0.05, 0.95, 0.10), m["team"], part="SponsonTeam", bevel=0.008)

    # Rear articulated loading ramp + hydraulic pistons
    hull.add_box((0.0, -2.18, 0.70), (0.86, 0.68, 0.10), m["panel"], rot=(0.42, 0.0, 0.0), part="RearRamp", bevel=0.02)
    for side in (-1, 1):
        hull.add_rod((side * 0.44, -1.78, 1.12), (side * 0.44, -2.28, 0.66), 0.032, m["steel"], segments=8, part="RampStrut")

    # 5. Ventral Skyhook Cargo Winch & 4 Hydraulic Clamp Hooks (underbelly)
    hull.add_box((0.0, 0.10, 0.50), (0.84, 1.32, 0.14), m["dark"], part="WinchFrame", bevel=0.02)
    hull.add_cyl((0.0, 0.10, 0.38), 0.16, 0.58, m["steel"], axis="X", segments=14, part="WinchDrum")
    hull.add_box((0.0, 0.10, 0.22), (0.44, 0.56, 0.12), m["panel"], part="MagLockPlate", bevel=0.02)
    for sx in (-1, 1):
        for sy in (-0.36, 0.56):
            # Articulated upper clamp arm + inward grapple hook
            hull.add_box(
                (sx * 0.48, sy, 0.34),
                (0.11, 0.14, 0.30),
                m["steel"],
                rot=(0.0, sx * 0.25, 0.0),
                part="ClampArm",
                bevel=0.015,
            )
            hull.add_box(
                (sx * 0.38, sy, 0.17),
                (0.20, 0.12, 0.09),
                m["team"],
                rot=(0.0, sx * -0.35, 0.0),
                part="ClampHook",
                bevel=0.01,
            )

    # 6. High-Mounted Airfoil Tilt-Rotor Wings + Wingtip Engine Nacelles
    for side in (-1, 1):
        _wing_loft(
            hull,
            side * 0.52, 0.18,
            side * 2.28, 0.06,
            1.18, 0.78,
            1.36, 1.40,
            0.22, 0.14,
            m["panel"],
            part="TiltWing",
        )
        # Flush team-color insignia band on upper wing
        hull.add_box(
            (side * 1.45, 0.12, 1.50),
            (0.68, 0.34, 0.03),
            m["team"],
            rot=(0.0, side * -0.02, 0.0),
            part="WingTeamBand",
            bevel=0.005,
        )
        # Wingtip tilting turboshaft nacelle pod
        hull.add_lathe(
            [(0.18, -0.72), (0.32, -0.46), (0.38, 0.05), (0.36, 0.52), (0.26, 0.74), (0.15, 0.80)],
            (side * 2.36, 0.06, 1.40),
            (0.0, 0.0, 1.0),
            m["armor"],
            segments=18,
            part="TiltNacelle",
        )
        # Armored nacelle intake cowl, titanium exhaust nozzle & glowing core
        hull.add_box((side * 2.36, 0.36, 1.32), (0.32, 0.34, 0.44), m["dark"], part="NacelleIntake", bevel=0.02)
        hull.add_cyl((side * 2.36, 0.06, 0.66), 0.24, 0.16, m["nozzle"], axis="Z", segments=16, r_top=0.28, part="NacelleNozzle")
        hull.add_cyl((side * 2.36, 0.06, 0.57), 0.16, 0.05, m["burn"], axis="Z", segments=14, part="NacelleCore")
        # Beveled armor collar around upper rotor gearbox
        hull.add_cyl((side * 2.36, 0.06, 2.04), 0.24, 0.14, m["panel"], axis="Z", segments=16, part="GearboxCollar")

    # 7. Tapered Tail Boom, Swept Horizontal Stabilizer & Twin Canted Airfoil Fins
    _wing_loft(hull, 0.0, -2.02, -1.24, -2.26, 0.72, 0.42, 1.12, 1.14, 0.12, 0.06, m["panel"], "TailStabL")
    _wing_loft(hull, 0.0, -2.02, 1.24, -2.26, 0.72, 0.42, 1.12, 1.14, 0.12, 0.06, m["panel"], "TailStabR")
    for side in (-1, 1):
        _tail_fin(
            hull,
            side * 1.18, side * 1.36,
            -1.98, -2.54,
            -2.26, -2.68,
            1.12, 2.02,
            0.10, 0.045,
            m["armor"],
            part="TailFin",
        )
        hull.add_box(
            (side * 1.30, -2.42, 1.80),
            (0.06, 0.34, 0.13),
            m["team"],
            rot=(0.0, side * -0.18, 0.0),
            part="FinTeamStripe",
            bevel=0.005,
        )

    # 8. Wide Armored Landing Skids (keep ventral cargo hooks clear of terrain)
    for side in (-1, 1):
        hull.add_rod((side * 0.92, -1.15, 0.08), (side * 0.92, 1.35, 0.08), 0.052, m["steel"], segments=10, part="Skid")
        hull.add_rod((side * 0.92, 1.35, 0.08), (side * 0.92, 1.62, 0.26), 0.046, m["steel"], segments=10, part="SkidTip")
        hull.add_rod((side * 0.92, 0.78, 0.08), (side * 0.64, 0.78, 0.62), 0.042, m["dark"], segments=8, part="SkidStrutFwd")
        hull.add_rod((side * 0.92, -0.68, 0.08), (side * 0.64, -0.68, 0.62), 0.042, m["dark"], segments=8, part="SkidStrutAft")

    # Twin articulated rotor meshes (each centered at local origin, mounted on RotorLeft / RotorRight pivots)
    rotor_l_pos = (-2.36, 0.06, 2.24)
    rotor_r_pos = (2.36, 0.06, 2.24)
    rotor_l_mesh = _build_rotor_mesh("Skyhook_Fan_RotorLeft", 1.56, 4, m["steel"], m["dark"], m["team"])
    rotor_l_mesh.offset = rotor_l_pos
    rotor_r_mesh = _build_rotor_mesh("Skyhook_Fan_RotorRight", 1.56, 4, m["steel"], m["dark"], m["team"])
    rotor_r_mesh.offset = rotor_r_pos

    nodes = [
        {"name": f"{faction}_SkyhookDropship_Hull", "mesh": hull, "parent": None},
        {"name": f"{faction}_SkyhookDropship_RotorLeft", "mesh": None, "translation": rotor_l_pos, "parent": None},
        {"name": f"{faction}_SkyhookDropship_Fan_RotorLeft", "mesh": rotor_l_mesh, "parent": 1},
        {"name": f"{faction}_SkyhookDropship_RotorRight", "mesh": None, "translation": rotor_r_pos, "parent": None},
        {"name": f"{faction}_SkyhookDropship_Fan_RotorRight", "mesh": rotor_r_mesh, "parent": 3},
        {"name": f"{faction}_SkyhookDropship_Muzzle", "mesh": None, "translation": (0.0, 2.55, 0.56), "parent": None},
    ]

    if output_path is None:
        if faction == "bastion":
            output_path = ROOT / "assets/models/bastion/air-v1/SkyhookDropship.glb"
        else:
            output_path = ROOT / f"assets/models/{faction}/v1/SkyhookDropship.glb"
    weathering.export_pure_glb(output_path, "SkyhookDropship", nodes, materials_spec)
    print(f"Exported pure-Python weathered GLB: {output_path}")
    return Path(output_path)


if __name__ == "__main__":
    if weathering.HAS_BLENDER and "--skyhook-only" not in sys.argv:
        runpy.run_path(
            str(Path(__file__).resolve().parents[1] / "air-combat/build_aircraft.py"),
            init_globals={"BUILD_FACTION": "bastion"},
            run_name="__main__",
        )
    else:
        build_skyhook_pure("bastion")
