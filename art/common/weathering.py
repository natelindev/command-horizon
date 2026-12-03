"""Bake per-corner ambient occlusion and an edge-wear mask into vertex colors.

Call `bake(objects)` on the joined export meshes of one asset, before glTF
export with `export_vertex_color="ACTIVE"`. RGB holds occlusion (1 is open sky,
darker in crevices, under overhangs and where parts meet the ground) and alpha
holds 1 - wear, where wear marks narrow convex bevel faces. Both default to 1
on meshes without vertex colors, which therefore stay unweathered. Godot
multiplies the occlusion into imported and team-color albedo; the armor shaders
also use the wear mask.

When Blender (`bpy` / `bmesh` / `mathutils`) is unavailable, this module also
provides a deterministic pure-Python stdlib mesh builder, raycast AO + edge-wear
baker, and glTF 2.0 `.glb` binary exporter (`PureAssetBuilder`) producing the
exact same `COLOR_0` RGBA `[0.38, 0.98]` weathering contract and `TEXCOORD_1`
trim UVs.

Results are deterministic: ray directions are fixed and the scene is static.
"""

import json
import math
import random
import struct
from pathlib import Path

try:
    import bmesh
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree

    HAS_BLENDER = True
except ImportError:
    HAS_BLENDER = False

ATTRIBUTE = "Weathering"
RAYS = 40
# Faces narrower than this (metres) on a convex edge are treated as worn bevels.
BEVEL_WIDTH = 0.09
CONVEX_ANGLE = 0.2
# Darkest stored occlusion; fully blocked corners stay readable as dark paint.
FLOOR = 0.35
CONTRAST = 1.8
# Corner samples move this share toward the face center, capped in metres.
INSET = 0.3
INSET_LIMIT = 0.2
# Faces wider than SPAN_PANEL metres shade evenly; below SPAN_DETAIL per corner.
SPAN_DETAIL = 0.25
SPAN_PANEL = 0.8


def _hemisphere(count, seed=7):
    """Stratified cosine-weighted directions around +Z."""
    rng = random.Random(seed)
    directions = []
    for index in range(count):
        u = (index + rng.random()) / count
        phi = 2.0 * math.pi * rng.random()
        radius = math.sqrt(u)
        if HAS_BLENDER:
            directions.append(
                Vector((radius * math.cos(phi), radius * math.sin(phi), math.sqrt(1.0 - u)))
            )
        else:
            directions.append(
                (radius * math.cos(phi), radius * math.sin(phi), math.sqrt(1.0 - u))
            )
    return directions


def _frame(normal):
    helper = Vector((1, 0, 0)) if abs(normal.z) > 0.9 else Vector((0, 0, 1))
    tangent = helper.cross(normal).normalized()
    return tangent, normal.cross(tangent)


def _openness(tree, point, normal, bias, reach, directions):
    """Share of the hemisphere around `normal` that reaches open sky."""
    origin = point + normal * bias
    tangent, bitangent = _frame(normal)
    blocked = 0.0
    for d in directions:
        hit = tree.ray_cast(origin, tangent * d.x + bitangent * d.y + normal * d.z, reach)
        if hit[0] is not None:
            blocked += 1.0 - hit[3] / reach
    return 1.0 - blocked / len(directions)


def _worn_faces(obj):
    """Indices of narrow, elongated faces that sit on a convex edge."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.transform(obj.matrix_world)
    bm.faces.ensure_lookup_table()
    worn = set()
    for face in bm.faces:
        edges = [edge.calc_length() for edge in face.edges]
        longest = max(edges)
        if longest <= 0.0:
            continue
        width = 2.0 * face.calc_area() / longest if len(face.verts) == 3 else min(edges)
        if width >= BEVEL_WIDTH or longest < width * 2.0:
            continue
        for edge in face.edges:
            if len(edge.link_faces) == 2 and edge.calc_face_angle_signed(0.0) > CONVEX_ANGLE:
                worn.add(face.index)
                break
    bm.free()
    return worn


def bake(objects):
    if not HAS_BLENDER:
        bake_pure(objects)
        return
    meshes = [obj for obj in objects if obj.type == "MESH" and obj.data.polygons]
    if not meshes:
        return
    points = []
    polygons = []
    for obj in meshes:
        offset = len(points)
        points.extend(obj.matrix_world @ vertex.co for vertex in obj.data.vertices)
        polygons.extend([offset + index for index in poly.vertices] for poly in obj.data.polygons)
    low = Vector([min(point[axis] for point in points) for axis in range(3)])
    high = Vector([max(point[axis] for point in points) for axis in range(3)])
    size = max(high - low)
    reach = min(max(size * 0.35, 0.35), 2.5)
    # The battlefield plane occludes undersides and grounds every asset.
    margin = size * 4.0 + reach
    offset = len(points)
    points.extend(
        [
            Vector((low.x - margin, low.y - margin, 0.0)),
            Vector((high.x + margin, low.y - margin, 0.0)),
            Vector((high.x + margin, high.y + margin, 0.0)),
            Vector((low.x - margin, high.y + margin, 0.0)),
        ]
    )
    polygons.append([offset, offset + 1, offset + 2, offset + 3])
    tree = BVHTree.FromPolygons(points, polygons, epsilon=0.0)
    directions = _hemisphere(RAYS)
    bias = max(size * 0.0015, 0.002)
    for obj in meshes:
        mesh = obj.data
        matrix = obj.matrix_world
        normal_matrix = matrix.to_3x3().inverted().transposed()
        worn = _worn_faces(obj)
        for existing in list(mesh.color_attributes):
            mesh.color_attributes.remove(existing)
        attribute = mesh.color_attributes.new(ATTRIBUTE, "BYTE_COLOR", "CORNER")
        mesh.color_attributes.active_color = attribute
        mesh.color_attributes.render_color_index = 0
        corner_normals = mesh.corner_normals
        edge_faces = {}
        for poly in mesh.polygons:
            for key in poly.edge_keys:
                edge_faces.setdefault(key, []).append(poly)
        cache = {}
        for poly in mesh.polygons:
            wear = 1.0 if poly.index in worn else 0.0
            center = matrix @ poly.center
            # Triangulation splits quads along their longest edge; both halves sample
            # that edge's midpoint (the quad center) so they shade identically.
            longest = max(
                poly.edge_keys,
                key=lambda key: (mesh.vertices[key[0]].co - mesh.vertices[key[1]].co).length,
            )
            partners = [
                other
                for other in edge_faces[longest]
                if other != poly and other.normal.dot(poly.normal) > 0.999
            ]
            if len(poly.vertices) == 3 and partners:
                a, b = (mesh.vertices[index].co for index in longest)
                middle_point = matrix @ ((a + b) * 0.5)
            else:
                middle_point = center
            # Large faces take their center's occlusion: a few corners interpolated
            # across metres would otherwise smear one dark corner as a diagonal ramp.
            corners = [matrix @ mesh.vertices[index].co for index in poly.vertices]
            span = max((a - b).length for a in corners for b in corners)
            uniform = min(max((span - SPAN_DETAIL) / (SPAN_PANEL - SPAN_DETAIL), 0.0), 1.0)
            face_normal = (normal_matrix @ poly.normal).normalized()
            middle = 1.0
            if uniform > 0.0:
                middle = _openness(tree, middle_point, face_normal, bias, reach, directions)
                if middle < 0.6:
                    middle = max(
                        middle,
                        _openness(tree, middle_point, -face_normal, bias, reach, directions),
                    )
            for corner in poly.loop_indices:
                vertex = mesh.loops[corner].vertex_index
                normal = (normal_matrix @ corner_normals[corner].vector).normalized()
                key = (poly.index, vertex)
                if key not in cache:
                    # Sample slightly inside the face: low-poly faces interpolate a
                    # few corners across metres, so an edge rail touching one corner
                    # must not darken the whole panel.
                    point = matrix @ mesh.vertices[vertex].co
                    inward = center - point
                    if inward.length > 0.0:
                        point += inward.normalized() * min(inward.length * INSET, INSET_LIMIT)
                    openness = _openness(tree, point, normal, bias, reach, directions)
                    # Single-sided sheets (roofs, canopies) render double-sided and may
                    # face inward; their visible side is whichever one is open.
                    if openness < 0.6:
                        openness = max(
                            openness, _openness(tree, point, -normal, bias, reach, directions)
                        )
                    openness += (middle - openness) * uniform
                    # The curve keeps open panels bright while crevices read from a distance.
                    exposure = openness**CONTRAST
                    cache[key] = FLOOR + (1.0 - FLOOR) * exposure
                occlusion = cache[key]
                attribute.data[corner].color = (occlusion, occlusion, occlusion, 1.0 - wear)


# ---------------------------------------------------------------------------
# Pure-Python stdlib fallback (Blender-free procedural geometry, AO & .glb)
# ---------------------------------------------------------------------------

_PROTECTED_TRIM = (
    "teamcolor", "marking", "optic", "glass", "window", "emission", "canvas",
    "concrete", "foundation", "rock", "ore", "silicon", "rubber", "warning",
    "afterburner", "plasmacore",
)
_PAINT_TRIM = (
    "armor", "panel", "ceramic", "secondary", "steel", "titanium",
    "mechanism", "cast", "olive",
)


def _v_add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def _v_sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _v_mul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def _v_dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def _v_cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def _v_len(a):
    return math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


def _v_norm(a):
    l = _v_len(a)
    return (a[0] / l, a[1] / l, a[2] / l) if l > 1e-9 else (0.0, 0.0, 1.0)


def _rotate_euler_xyz(p, rot):
    if not rot or (rot[0] == 0.0 and rot[1] == 0.0 and rot[2] == 0.0):
        return p
    x, y, z = p
    rx, ry, rz = rot
    if rx:
        cx, sx = math.cos(rx), math.sin(rx)
        y, z = y * cx - z * sx, y * sx + z * cx
    if ry:
        cy, sy = math.cos(ry), math.sin(ry)
        x, z = x * cy + z * sy, -x * sy + z * cy
    if rz:
        cz, sz = math.cos(rz), math.sin(rz)
        x, y = x * cz - y * sz, x * sz + y * cz
    return (x, y, z)


def _frame_tuple(normal):
    helper = (1.0, 0.0, 0.0) if abs(normal[2]) > 0.9 else (0.0, 0.0, 1.0)
    tangent = _v_norm(_v_cross(helper, normal))
    return tangent, _v_cross(normal, tangent)


class _TriAccel:
    """Uniform 3D grid with 3D DDA traversal + analytical ground plane for fast AO."""

    def __init__(self, triangles, ground_z=0.0):
        self.tris = triangles
        self.ground_z = ground_z
        if not triangles:
            self.cell = 1.0
            self.grid = {}
            return
        xs = [v[0] for t in triangles for v in t]
        ys = [v[1] for t in triangles for v in t]
        zs = [v[2] for t in triangles for v in t]
        span = max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs), 1.0)
        self.cell = max(0.22, span / 16.0)
        inv = 1.0 / self.cell
        self.grid = {}
        for idx, (v0, v1, v2) in enumerate(triangles):
            x0 = math.floor(min(v0[0], v1[0], v2[0]) * inv)
            x1 = math.floor(max(v0[0], v1[0], v2[0]) * inv)
            y0 = math.floor(min(v0[1], v1[1], v2[1]) * inv)
            y1 = math.floor(max(v0[1], v1[1], v2[1]) * inv)
            z0 = math.floor(min(v0[2], v1[2], v2[2]) * inv)
            z1 = math.floor(max(v0[2], v1[2], v2[2]) * inv)
            for gx in range(x0, x1 + 1):
                for gy in range(y0, y1 + 1):
                    for gz in range(z0, z1 + 1):
                        self.grid.setdefault((gx, gy, gz), []).append(idx)

    def ray_cast(self, origin, direction, reach):
        ox, oy, oz = origin
        dx, dy, dz = direction
        best_t = reach
        hit = False
        tris = self.tris

        # Analytical ground-plane occlusion check (z = self.ground_z)
        if self.ground_z is not None and dz < -1e-6:
            tg = (self.ground_z - oz) / dz
            if 1e-5 < tg < best_t:
                best_t = tg
                hit = True

        cell = self.cell
        inv = 1.0 / cell
        gx = math.floor(ox * inv)
        gy = math.floor(oy * inv)
        gz = math.floor(oz * inv)

        step_x = 1 if dx > 0.0 else (-1 if dx < 0.0 else 0)
        step_y = 1 if dy > 0.0 else (-1 if dy < 0.0 else 0)
        step_z = 1 if dz > 0.0 else (-1 if dz < 0.0 else 0)

        t_delta_x = (cell / abs(dx)) if abs(dx) > 1e-8 else 1e30
        t_delta_y = (cell / abs(dy)) if abs(dy) > 1e-8 else 1e30
        t_delta_z = (cell / abs(dz)) if abs(dz) > 1e-8 else 1e30

        t_max_x = (((gx + (1 if step_x > 0 else 0)) * cell - ox) / dx) if step_x != 0 else 1e30
        t_max_y = (((gy + (1 if step_y > 0 else 0)) * cell - oy) / dy) if step_y != 0 else 1e30
        t_max_z = (((gz + (1 if step_z > 0 else 0)) * cell - oz) / dz) if step_z != 0 else 1e30

        grid = self.grid
        checked = set()
        t_cur = 0.0
        steps = 0
        while t_cur <= best_t and steps < 48:
            steps += 1
            bucket = grid.get((gx, gy, gz))
            if bucket:
                for idx in bucket:
                    if idx not in checked:
                        checked.add(idx)
                        t = _ray_tri(origin, direction, tris[idx], best_t)
                        if t is not None and t < best_t:
                            best_t = t
                            hit = True
            if t_max_x < t_max_y:
                if t_max_x < t_max_z:
                    t_cur = t_max_x
                    t_max_x += t_delta_x
                    gx += step_x
                else:
                    t_cur = t_max_z
                    t_max_z += t_delta_z
                    gz += step_z
            else:
                if t_max_y < t_max_z:
                    t_cur = t_max_y
                    t_max_y += t_delta_y
                    gy += step_y
                else:
                    t_cur = t_max_z
                    t_max_z += t_delta_z
                    gz += step_z

        return best_t if hit else None


def _ray_tri(origin, direction, tri, max_t):
    v0, v1, v2 = tri
    e1 = _v_sub(v1, v0)
    e2 = _v_sub(v2, v0)
    h = _v_cross(direction, e2)
    a = _v_dot(e1, h)
    if -1e-7 < a < 1e-7:
        return None
    f = 1.0 / a
    s = _v_sub(origin, v0)
    u = f * _v_dot(s, h)
    if u < 0.0 or u > 1.0:
        return None
    q = _v_cross(s, e1)
    v = f * _v_dot(direction, q)
    if v < 0.0 or u + v > 1.0:
        return None
    t = f * _v_dot(e2, q)
    if 1e-5 < t < max_t:
        return t
    return None


class PureMesh:
    """In-memory Z-up mesh with polygons, materials, UV1 trim, and baked vertex colors."""

    def __init__(self, name, offset=(0.0, 0.0, 0.0)):
        self.name = name
        self.offset = tuple(float(c) for c in offset)  # world offset in Blender Z-up
        self.polygons = []  # list of dict(verts=[v0,v1,...], mat=str, part=str, wear=bool)

    def add_poly(self, verts, mat, part="", wear=False):
        if len(verts) < 3:
            return
        self.polygons.append(
            {
                "verts": [tuple(float(c) for c in v) for v in verts],
                "mat": mat,
                "part": part or self.name,
                "wear": bool(wear),
            }
        )

    def add_box(self, center, size, mat, rot=None, part="", bevel=0.0):
        cx, cy, cz = center
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        b = min(bevel, hx * 0.35, hy * 0.35, hz * 0.35) if bevel > 0.0 else 0.0
        if b <= 1e-4:
            pts = [
                (-hx, -hy, -hz), (hx, -hy, -hz), (hx, hy, -hz), (-hx, hy, -hz),
                (-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz),
            ]
            faces = [
                (0, 3, 2, 1), (4, 5, 6, 7),
                (0, 1, 5, 4), (1, 2, 6, 5),
                (2, 3, 7, 6), (3, 0, 4, 7),
            ]
            xformed = [_v_add(_rotate_euler_xyz(p, rot), (cx, cy, cz)) for p in pts]
            for f in faces:
                self.add_poly([xformed[i] for i in f], mat, part, wear=False)
            return
        # Beveled box: 6 main faces + 12 narrow bevel strips + 8 corner triangles
        ix, iy, iz = hx - b, hy - b, hz - b
        # 24 vertices (4 per face inset by bevel)
        quads = [
            # Top (+Z)
            ([(-ix, -iy, hz), (ix, -iy, hz), (ix, iy, hz), (-ix, iy, hz)], False),
            # Bottom (-Z)
            ([(-ix, iy, -hz), (ix, iy, -hz), (ix, -iy, -hz), (-ix, -iy, -hz)], False),
            # Front (+Y)
            ([(-ix, hy, -iz), (-ix, hy, iz), (ix, hy, iz), (ix, hy, -iz)], False),
            # Back (-Y)
            ([(ix, -hy, -iz), (ix, -hy, iz), (-ix, -hy, iz), (-ix, -hy, -iz)], False),
            # Right (+X)
            ([(hx, -iy, -iz), (hx, -iy, iz), (hx, iy, iz), (hx, iy, -iz)], False),
            # Left (-X)
            ([(-hx, iy, -iz), (-hx, iy, iz), (-hx, -iy, iz), (-hx, -iy, -iz)], False),
        ]
        # 12 convex bevel strips (marked wear=True)
        bevels = [
            # Top 4 edges
            [(-ix, -iy, hz), (ix, -iy, hz), (ix, -hy, iz), (-ix, -hy, iz)],
            [(ix, -iy, hz), (ix, iy, hz), (hx, iy, iz), (hx, -iy, iz)],
            [(ix, iy, hz), (-ix, iy, hz), (-ix, hy, iz), (ix, hy, iz)],
            [(-ix, iy, hz), (-ix, -iy, hz), (-hx, -iy, iz), (-hx, iy, iz)],
            # Bottom 4 edges
            [(-ix, -hy, -iz), (ix, -hy, -iz), (ix, -iy, -hz), (-ix, -iy, -hz)],
            [(hx, -iy, -iz), (hx, iy, -iz), (ix, iy, -hz), (ix, -iy, -hz)],
            [(ix, hy, -iz), (-ix, hy, -iz), (-ix, iy, -hz), (ix, iy, -hz)],
            [(-hx, iy, -iz), (-hx, -iy, -iz), (-ix, -iy, -hz), (-ix, iy, -hz)],
            # 4 vertical corner edges
            [(ix, -hy, -iz), (hx, -iy, -iz), (hx, -iy, iz), (ix, -hy, iz)],
            [(hx, iy, -iz), (ix, hy, -iz), (ix, hy, iz), (hx, iy, iz)],
            [(-ix, hy, -iz), (-hx, iy, -iz), (-hx, iy, iz), (-ix, hy, iz)],
            [(-hx, -iy, -iz), (-ix, -hy, -iz), (-ix, -hy, iz), (-hx, -iy, iz)],
        ]
        # 8 corner triangles
        corners = [
            [(ix, -iy, hz), (ix, -hy, iz), (hx, -iy, iz)],
            [(ix, iy, hz), (hx, iy, iz), (ix, hy, iz)],
            [(-ix, iy, hz), (-ix, hy, iz), (-hx, iy, iz)],
            [(-ix, -iy, hz), (-hx, -iy, iz), (-ix, -hy, iz)],
            [(ix, -iy, -hz), (hx, -iy, -iz), (ix, -hy, -iz)],
            [(ix, iy, -hz), (ix, hy, -iz), (hx, iy, -iz)],
            [(-ix, iy, -hz), (-hx, iy, -iz), (-ix, hy, -iz)],
            [(-ix, -iy, -hz), (-ix, -hy, -iz), (-hx, -iy, -iz)],
        ]
        for pts, is_wear in quads:
            self.add_poly(
                [_v_add(_rotate_euler_xyz(p, rot), (cx, cy, cz)) for p in pts],
                mat, part, wear=is_wear,
            )
        for pts in bevels + corners:
            self.add_poly(
                [_v_add(_rotate_euler_xyz(p, rot), (cx, cy, cz)) for p in pts],
                mat, part, wear=True,
            )

    def add_loft(self, rings, mat, part="", closed_caps=True):
        if len(rings) < 2:
            return
        n = len(rings[0])
        for r_idx in range(len(rings) - 1):
            r0 = rings[r_idx]
            r1 = rings[r_idx + 1]
            for i in range(n):
                j = (i + 1) % n
                self.add_poly([r0[i], r0[j], r1[j], r1[i]], mat, part)
        if closed_caps and n >= 3:
            self.add_poly(list(reversed(rings[0])), mat, part)
            self.add_poly(list(rings[-1]), mat, part)

    def add_cyl(self, center, radius, depth, mat, axis="Z", segments=16, r_top=None, part=""):
        cx, cy, cz = center
        rt = radius if r_top is None else r_top
        hd = depth * 0.5
        r0, r1 = [], []
        for i in range(segments):
            a = i * math.tau / segments
            ca, sa = math.cos(a), math.sin(a)
            if axis == "Z":
                r0.append((cx + ca * radius, cy + sa * radius, cz - hd))
                r1.append((cx + ca * rt, cy + sa * rt, cz + hd))
            elif axis == "Y":
                r0.append((cx + ca * radius, cy - hd, cz + sa * radius))
                r1.append((cx + ca * rt, cy + hd, cz + sa * rt))
            else:
                r0.append((cx - hd, cy + ca * radius, cz + sa * radius))
                r1.append((cx + hd, cy + ca * rt, cz + sa * rt))
        self.add_loft([r0, r1], mat, part, closed_caps=True)

    def add_rod(self, a, b, radius, mat, segments=10, part=""):
        delta = _v_sub(b, a)
        length = _v_len(delta)
        if length < 1e-5:
            return
        axis = _v_mul(delta, 1.0 / length)
        t, bt = _frame_tuple(axis)
        r0, r1 = [], []
        for i in range(segments):
            ang = i * math.tau / segments
            ca, sa = math.cos(ang) * radius, math.sin(ang) * radius
            off = _v_add(_v_mul(t, ca), _v_mul(bt, sa))
            r0.append(_v_add(a, off))
            r1.append(_v_add(b, off))
        self.add_loft([r0, r1], mat, part, closed_caps=True)

    def add_lathe(self, profile, origin, axis_dir, mat, segments=16, part=""):
        axis = _v_norm(axis_dir)
        t, bt = _frame_tuple(axis)
        rings = []
        for r, h in profile:
            rad = max(float(r), 0.004)
            ring = []
            for i in range(segments):
                ang = i * math.tau / segments
                off = _v_add(_v_mul(t, math.cos(ang) * rad), _v_mul(bt, math.sin(ang) * rad))
                ring.append(_v_add(_v_add(origin, _v_mul(axis, float(h))), off))
            rings.append(ring)
        self.add_loft(rings, mat, part, closed_caps=True)


def _poly_normal(verts):
    n = (0.0, 0.0, 0.0)
    count = len(verts)
    for i in range(count):
        v0 = verts[i]
        v1 = verts[(i + 1) % count]
        n = (
            n[0] + (v0[1] - v1[1]) * (v0[2] + v1[2]),
            n[1] + (v0[2] - v1[2]) * (v0[0] + v1[0]),
            n[2] + (v0[0] - v1[0]) * (v0[1] + v1[1]),
        )
    return _v_norm(n)


def _poly_area(verts):
    if len(verts) < 3:
        return 0.0
    total = (0.0, 0.0, 0.0)
    v0 = verts[0]
    for i in range(1, len(verts) - 1):
        c = _v_cross(_v_sub(verts[i], v0), _v_sub(verts[i + 1], v0))
        total = _v_add(total, c)
    return 0.5 * _v_len(total)


def _trim_uv1_for_poly(verts, normal, mat_name, part_name, area):
    label = mat_name.lower()
    if any(w in label for w in _PROTECTED_TRIM) or not any(w in label for w in _PAINT_TRIM):
        return [(0.0, 0.0)] * len(verts)
    t, bt = _frame_tuple(normal)
    proj = [(_v_dot(p, t), _v_dot(p, bt)) for p in verts]
    us = [p[0] for p in proj]
    vs = [p[1] for p in proj]
    min_u, max_u = min(us), max(us)
    min_v, max_v = min(vs), max(vs)
    span_u = max_u - min_u
    span_v = max_v - min_v
    if min(span_u, span_v) < 0.14 or area < 0.035:
        return [(0.0, 0.0)] * len(verts)
    pname = part_name.lower()
    band = 1 if ("vent" in pname or "grille" in pname) else 2 if ("strap" in pname or "rail" in pname) else 3 if ("tread" in pname or "track" in pname) else 0
    columns = max(1, min(4, round(span_u / max(span_v, 0.3)))) if band == 0 else 4
    col_offset = (len(verts) + int(round((min_u + min_v) * 10.0))) % 4 if (band == 0 and columns == 1) else 0
    out = []
    for pu, pv in proj:
        u = (pu - min_u) / span_u
        v = (pv - min_v) / span_v
        u_coord = col_offset * 0.25 + 0.002 + u * (0.246 if columns == 1 else (columns * 0.25 - 0.004))
        v_coord = band * 0.25 + 0.002 + v * 0.246
        out.append((u_coord, v_coord))
    return out


def bake_pure(meshes):
    """Bake deterministic raycast AO and edge wear onto a list of PureMesh instances."""
    world_tris = []
    all_pts = []
    poly_world = []
    for mesh in meshes:
        off = mesh.offset
        m_polys = []
        for poly in mesh.polygons:
            wverts = [_v_add(v, off) for v in poly["verts"]]
            n = _poly_normal(wverts)
            area = _poly_area(wverts)
            center = tuple(
                sum(v[axis] for v in wverts) / len(wverts) for axis in range(3)
            )
            m_polys.append((wverts, n, area, center, poly))
            all_pts.extend(wverts)
            for i in range(1, len(wverts) - 1):
                world_tris.append((wverts[0], wverts[i], wverts[i + 1]))
        poly_world.append(m_polys)

    if not all_pts:
        return

    low = [min(p[a] for p in all_pts) for a in range(3)]
    high = [max(p[a] for p in all_pts) for a in range(3)]
    size = max(high[a] - low[a] for a in range(3))
    reach = min(max(size * 0.35, 0.35), 2.5)

    accel = _TriAccel(world_tris, ground_z=0.0)
    directions = _hemisphere(12)
    bias = max(size * 0.0015, 0.002)
    op_cache = {}

    def openness(pt, normal):
        key = (
            round(pt[0] * 25.0), round(pt[1] * 25.0), round(pt[2] * 25.0),
            round(normal[0] * 10.0), round(normal[1] * 10.0), round(normal[2] * 10.0),
        )
        cached = op_cache.get(key)
        if cached is not None:
            return cached
        orig = _v_add(pt, _v_mul(normal, bias))
        t, bt = _frame_tuple(normal)
        blocked = 0.0
        for dx, dy, dz in directions:
            ray_d = (
                t[0] * dx + bt[0] * dy + normal[0] * dz,
                t[1] * dx + bt[1] * dy + normal[1] * dz,
                t[2] * dx + bt[2] * dy + normal[2] * dz,
            )
            hit_t = accel.ray_cast(orig, ray_d, reach)
            if hit_t is not None:
                blocked += 1.0 - hit_t / reach
        res = 1.0 - blocked / len(directions)
        op_cache[key] = res
        return res

    for m_polys in poly_world:
        for wverts, n, area, center, poly in m_polys:
            wear = 1.0 if poly.get("wear", False) else 0.0
            span = max(_v_len(_v_sub(a, b)) for a in wverts for b in wverts)
            uniform = min(max((span - SPAN_DETAIL) / (SPAN_PANEL - SPAN_DETAIL), 0.0), 1.0)
            middle = 1.0
            if uniform > 0.0 or span < SPAN_DETAIL:
                middle = openness(center, n)
                if middle < 0.6:
                    middle = max(middle, openness(center, (-n[0], -n[1], -n[2])))
            colors = []
            if span < SPAN_DETAIL:
                exposure = max(0.0, min(1.0, middle)) ** CONTRAST
                occ = max(0.38, min(0.98, FLOOR + (1.0 - FLOOR) * exposure))
                colors = [(occ, occ, occ, 1.0 - wear)] * len(wverts)
            else:
                for pt in wverts:
                    inward = _v_sub(center, pt)
                    ilen = _v_len(inward)
                    sample = (
                        _v_add(pt, _v_mul(inward, min(ilen * INSET, INSET_LIMIT) / ilen))
                        if ilen > 1e-6
                        else pt
                    )
                    op = openness(sample, n)
                    if op < 0.6:
                        op = max(op, openness(sample, (-n[0], -n[1], -n[2])))
                    op += (middle - op) * uniform
                    exposure = max(0.0, min(1.0, op)) ** CONTRAST
                    occ = max(0.38, min(0.98, FLOOR + (1.0 - FLOOR) * exposure))
                    colors.append((occ, occ, occ, 1.0 - wear))
            poly["normal"] = n
            poly["uv1"] = _trim_uv1_for_poly(wverts, n, poly["mat"], poly["part"], area)
            poly["colors"] = colors


def export_pure_glb(filepath, root_name, nodes, materials_spec):
    """Export PureMesh/pivot node hierarchy to a valid glTF 2.0 binary `.glb` file.

    `nodes`: list of dicts:
      - `name`: str
      - `mesh`: PureMesh | None
      - `translation`: (x, y, z) in Blender Z-up (converted to glTF Y-up)
      - `children`: list of indices into `nodes` (optional)
      - `parent`: int index into `nodes` or None
    `materials_spec`: dict of mat_name -> dict(color=(r,g,b), metallic=float, roughness=float, emission=float, emission_color=tuple|None)
    """
    meshes = [n["mesh"] for n in nodes if n.get("mesh") is not None and n["mesh"].polygons]
    bake_pure(meshes)

    mat_names = []
    mat_index_map = {}
    gltf_materials = []
    for n in nodes:
        m = n.get("mesh")
        if m is None:
            continue
        for poly in m.polygons:
            mn = poly["mat"]
            if mn not in mat_index_map:
                mat_index_map[mn] = len(mat_names)
                mat_names.append(mn)
                spec = materials_spec.get(mn, {})
                col = spec.get("color", (0.5, 0.5, 0.5))
                mat_entry = {
                    "name": mn,
                    "doubleSided": True,
                    "pbrMetallicRoughness": {
                        "baseColorFactor": [float(col[0]), float(col[1]), float(col[2]), 1.0],
                        "metallicFactor": float(spec.get("metallic", 0.25)),
                        "roughnessFactor": float(spec.get("roughness", 0.5)),
                    },
                }
                em = float(spec.get("emission", 0.0))
                if em > 0.0:
                    ec = spec.get("emission_color", col)
                    scale = min(em, 1.0)
                    mat_entry["emissiveFactor"] = [
                        float(ec[0]) * scale,
                        float(ec[1]) * scale,
                        float(ec[2]) * scale,
                    ]
                gltf_materials.append(mat_entry)

    bin_buf = bytearray()
    buffer_views = []
    accessors = []
    gltf_meshes = []

    def append_bytes(raw_bytes, target=None):
        while len(bin_buf) % 4 != 0:
            bin_buf.append(0)
        offset = len(bin_buf)
        bin_buf.extend(raw_bytes)
        bv = {"buffer": 0, "byteOffset": offset, "byteLength": len(raw_bytes)}
        if target is not None:
            bv["target"] = target
        idx = len(buffer_views)
        buffer_views.append(bv)
        return idx

    def to_yup(v):
        # Blender Z-up (+Y forward) -> glTF Y-up (-Z forward)
        return (v[0], v[2], -v[1])

    for n in nodes:
        m = n.get("mesh")
        if m is None or not m.polygons:
            continue
        by_mat = {}
        for poly in m.polygons:
            by_mat.setdefault(poly["mat"], []).append(poly)
        primitives = []
        for mat_name, polys in by_mat.items():
            pos_data = []
            norm_data = []
            uv0_data = []
            uv1_data = []
            col_data = []
            indices = []
            for poly in polys:
                verts = poly["verts"]
                normal = to_yup(poly["normal"])
                uv1s = poly["uv1"]
                cols = poly["colors"]
                base = len(pos_data)
                for k, v in enumerate(verts):
                    p = to_yup(v)
                    pos_data.append(p)
                    norm_data.append(normal)
                    uv0_data.append((0.0, 0.0))
                    uv1_data.append(uv1s[k])
                    col_data.append(cols[k])
                for i in range(1, len(verts) - 1):
                    indices.extend((base, base + i, base + i + 1))

            vcount = len(pos_data)
            p_bytes = b"".join(struct.pack("<fff", *p) for p in pos_data)
            n_bytes = b"".join(struct.pack("<fff", *nr) for nr in norm_data)
            u0_bytes = b"".join(struct.pack("<ff", *u) for u in uv0_data)
            u1_bytes = b"".join(struct.pack("<ff", *u) for u in uv1_data)
            c_bytes = b"".join(
                struct.pack(
                    "<HHHH",
                    max(0, min(65535, round(c[0] * 65535.0))),
                    max(0, min(65535, round(c[1] * 65535.0))),
                    max(0, min(65535, round(c[2] * 65535.0))),
                    max(0, min(65535, round(c[3] * 65535.0))),
                )
                for c in col_data
            )
            use_u32 = vcount > 65535
            idx_bytes = b"".join(
                struct.pack("<I" if use_u32 else "<H", i) for i in indices
            )

            bv_pos = append_bytes(p_bytes, 34962)
            bv_norm = append_bytes(n_bytes, 34962)
            bv_uv0 = append_bytes(u0_bytes, 34962)
            bv_uv1 = append_bytes(u1_bytes, 34962)
            bv_col = append_bytes(c_bytes, 34962)
            bv_idx = append_bytes(idx_bytes, 34963)

            mins = [min(p[a] for p in pos_data) for a in range(3)]
            maxs = [max(p[a] for p in pos_data) for a in range(3)]

            acc_pos = len(accessors)
            accessors.append(
                {
                    "bufferView": bv_pos,
                    "componentType": 5126,
                    "count": vcount,
                    "type": "VEC3",
                    "min": mins,
                    "max": maxs,
                }
            )
            acc_norm = len(accessors)
            accessors.append(
                {"bufferView": bv_norm, "componentType": 5126, "count": vcount, "type": "VEC3"}
            )
            acc_uv0 = len(accessors)
            accessors.append(
                {"bufferView": bv_uv0, "componentType": 5126, "count": vcount, "type": "VEC2"}
            )
            acc_uv1 = len(accessors)
            accessors.append(
                {"bufferView": bv_uv1, "componentType": 5126, "count": vcount, "type": "VEC2"}
            )
            acc_col = len(accessors)
            accessors.append(
                {
                    "bufferView": bv_col,
                    "componentType": 5123,
                    "normalized": True,
                    "count": vcount,
                    "type": "VEC4",
                }
            )
            acc_idx = len(accessors)
            accessors.append(
                {
                    "bufferView": bv_idx,
                    "componentType": 5125 if use_u32 else 5123,
                    "count": len(indices),
                    "type": "SCALAR",
                }
            )
            primitives.append(
                {
                    "attributes": {
                        "POSITION": acc_pos,
                        "NORMAL": acc_norm,
                        "TEXCOORD_0": acc_uv0,
                        "TEXCOORD_1": acc_uv1,
                        "COLOR_0": acc_col,
                    },
                    "indices": acc_idx,
                    "material": mat_index_map[mat_name],
                }
            )
        n["_mesh_idx"] = len(gltf_meshes)
        gltf_meshes.append({"name": m.name, "primitives": primitives})

    gltf_nodes = []
    child_lists = {i: [] for i in range(len(nodes))}
    root_children = []
    for i, n in enumerate(nodes):
        parent_idx = n.get("parent")
        if parent_idx is None:
            root_children.append(i)
        else:
            child_lists[parent_idx].append(i)

    for i, n in enumerate(nodes):
        gn = {"name": n["name"]}
        if "_mesh_idx" in n:
            gn["mesh"] = n["_mesh_idx"]
        tr = n.get("translation")
        if tr is not None:
            yt = to_yup(tr)
            gn["translation"] = [float(yt[0]), float(yt[1]), float(yt[2])]
        if child_lists[i]:
            gn["children"] = child_lists[i]
        gltf_nodes.append(gn)

    root_idx = len(gltf_nodes)
    gltf_nodes.append({"name": root_name, "children": root_children})

    while len(bin_buf) % 4 != 0:
        bin_buf.append(0)

    gltf = {
        "asset": {"version": "2.0", "generator": "CommandHorizon PureGLB 1.0"},
        "scene": 0,
        "scenes": [{"name": "Scene", "nodes": [root_idx]}],
        "nodes": gltf_nodes,
        "meshes": gltf_meshes,
        "materials": gltf_materials,
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{"byteLength": len(bin_buf)}],
    }
    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(json_bytes) % 4 != 0:
        json_bytes += b" "

    total_length = 12 + 8 + len(json_bytes) + 8 + len(bin_buf)
    out = Path(filepath)
    out.parent.mkdir(parents=True, exist_ok=True)
    with out.open("wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total_length))
        f.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
        f.write(json_bytes)
        f.write(struct.pack("<II", len(bin_buf), 0x004E4942))
        f.write(bin_buf)
