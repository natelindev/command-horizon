"""Rebuild Frontier air-combat GLBs, including baked vertex weathering.

With Blender:
  blender --background --factory-startup --python-exit-code 1 --python art/frontier/build_aircraft.py

Without Blender (pure-Python stdlib fallback for SkyhookDropship.glb):
  wsl python3 art/frontier/build_aircraft.py
"""
from pathlib import Path
import runpy
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "art/common"))
import weathering  # noqa: E402

if __name__ == "__main__":
    if weathering.HAS_BLENDER and "--skyhook-only" not in sys.argv:
        runpy.run_path(
            str(Path(__file__).resolve().parents[1] / "air-combat/build_aircraft.py"),
            init_globals={"BUILD_FACTION": "frontier"},
            run_name="__main__",
        )
    else:
        sys.path.insert(0, str(ROOT / "art/bastion"))
        import build_aircraft as bastion_air  # noqa: E402

        bastion_air.build_skyhook_pure("frontier")
