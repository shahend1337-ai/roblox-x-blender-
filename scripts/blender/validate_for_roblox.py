"""
validate_for_roblox.py - pre-export audit of meshes and rigs for Roblox.

Run inside Blender (Scripting tab -> Run Script) or headless:

    blender -b model.blend --python validate_for_roblox.py -- [options]

Options (after the "--"):
    --max-tris N        triangle budget per object            (default 20000)
    --max-dim N         largest allowed bbox side in studs     (default 2048)
    --texture-max N     largest allowed texture side in px     (default 1024)
    --collection NAME   only validate objects in this collection (recursive)
    --selected          only validate selected objects
    --json PATH         also write the report as JSON
    --strict            treat warnings as errors (exit code 1)

Exit code is 1 when errors exist (or warnings with --strict), else 0, so the script can
gate an export in CI. Targets Blender 3.6 LTS and 4.x.
"""
import json
import re
import sys

import bpy
import bmesh

NAME_RE = re.compile(r"^[A-Za-z0-9_]+$")
EPS = 1e-4


def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1:] if "--" in argv else []
    opts = {
        "max_tris": 20000,
        "max_dim": 2048.0,
        "texture_max": 1024,
        "collection": None,
        "selected": False,
        "json": None,
        "strict": False,
    }
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--max-tris":
            opts["max_tris"] = int(argv[i + 1]); i += 2
        elif a == "--max-dim":
            opts["max_dim"] = float(argv[i + 1]); i += 2
        elif a == "--texture-max":
            opts["texture_max"] = int(argv[i + 1]); i += 2
        elif a == "--collection":
            opts["collection"] = argv[i + 1]; i += 2
        elif a == "--json":
            opts["json"] = argv[i + 1]; i += 2
        elif a == "--selected":
            opts["selected"] = True; i += 1
        elif a == "--strict":
            opts["strict"] = True; i += 1
        else:
            i += 1
    return opts


class Report:
    def __init__(self):
        self.items = []  # (level, object, code, message)

    def add(self, level, obj_name, code, msg):
        self.items.append({"level": level, "object": obj_name, "code": code, "message": msg})

    def error(self, obj, code, msg):
        self.add("ERROR", obj, code, msg)

    def warn(self, obj, code, msg):
        self.add("WARN", obj, code, msg)

    def info(self, obj, code, msg):
        self.add("INFO", obj, code, msg)

    def count(self, level):
        return sum(1 for i in self.items if i["level"] == level)


def collect_objects(opts):
    if opts["selected"]:
        objs = list(bpy.context.selected_objects)
    elif opts["collection"]:
        col = bpy.data.collections.get(opts["collection"])
        if col is None:
            print(f"[validate] collection '{opts['collection']}' not found")
            sys.exit(2)
        objs = list(col.all_objects)
    else:
        objs = list(bpy.context.scene.objects)
    return [o for o in objs if o.type in {"MESH", "ARMATURE"}]


def check_scene(rep):
    us = bpy.context.scene.unit_settings
    if abs(us.scale_length - 1.0) > EPS:
        rep.error("<scene>", "UNIT_SCALE",
                  f"Scene unit scale is {us.scale_length}; set to 1.0 so 1 Blender unit = 1 stud.")
    if us.system != "METRIC" and us.system != "NONE":
        rep.warn("<scene>", "UNIT_SYSTEM",
                 f"Unit system is {us.system}; use Metric/None with scale 1.0 to avoid confusion.")


def check_transforms(rep, obj):
    sx, sy, sz = obj.scale
    if any(abs(abs(v) - 1.0) > EPS for v in (sx, sy, sz)):
        rep.error(obj.name, "UNAPPLIED_SCALE",
                  f"Scale is ({sx:.3f}, {sy:.3f}, {sz:.3f}); apply with Ctrl+A > Scale.")
    if sx * sy * sz < 0:
        rep.error(obj.name, "NEGATIVE_SCALE",
                  "Negative scale (mirrored). Apply scale, then recalculate normals outside.")
    if obj.type == "MESH" and obj.parent is None:
        rx, ry, rz = obj.rotation_euler
        if any(abs(v) > EPS for v in (rx, ry, rz)) and obj.rotation_mode != "QUATERNION":
            rep.warn(obj.name, "UNAPPLIED_ROTATION",
                     "Object rotation is not zero; apply rotation unless it is intentional.")


def evaluated_mesh_stats(obj):
    """Triangle count and bmesh health on the evaluated (modifiers applied) mesh."""
    depsgraph = bpy.context.evaluated_depsgraph_get()
    eval_obj = obj.evaluated_get(depsgraph)
    mesh = eval_obj.to_mesh()
    try:
        bm = bmesh.new()
        bm.from_mesh(mesh)
        tris = sum(len(f.verts) - 2 for f in bm.faces)
        ngons = sum(1 for f in bm.faces if len(f.verts) > 4)
        loose_verts = sum(1 for v in bm.verts if not v.link_edges)
        non_manifold = sum(1 for e in bm.edges if not e.is_manifold)
        degenerate = sum(1 for f in bm.faces if f.calc_area() < 1e-10)
        zero_edges = sum(1 for e in bm.edges if e.calc_length() < 1e-8)
        uv_layers = len(mesh.uv_layers)
        uv_out = 0
        if uv_layers:
            uv_layer = bm.loops.layers.uv.active
            if uv_layer:
                for f in bm.faces:
                    for l in f.loops:
                        u, v = l[uv_layer].uv
                        if u < -0.001 or u > 1.001 or v < -0.001 or v > 1.001:
                            uv_out += 1
                            break
        bm.free()
        return {
            "tris": tris,
            "ngons": ngons,
            "loose_verts": loose_verts,
            "non_manifold": non_manifold,
            "degenerate": degenerate,
            "zero_edges": zero_edges,
            "uv_layers": uv_layers,
            "uv_faces_outside": uv_out,
            "verts": len(mesh.vertices),
        }
    finally:
        eval_obj.to_mesh_clear()


def check_mesh(rep, obj, opts):
    if not NAME_RE.match(obj.name):
        rep.warn(obj.name, "NAME",
                 "Use only A-Z a-z 0-9 _ in names (no spaces, dots or non-ASCII); the name becomes an Instance name.")

    check_transforms(rep, obj)
    st = evaluated_mesh_stats(obj)

    rep.info(obj.name, "STATS", f"{st['tris']} tris, {st['verts']} verts, {st['uv_layers']} UV layer(s)")

    if st["tris"] > opts["max_tris"]:
        rep.error(obj.name, "TRI_BUDGET",
                  f"{st['tris']} triangles exceeds budget {opts['max_tris']}. Decimate, split, or bake detail to normal map.")
    elif st["tris"] > opts["max_tris"] * 0.75:
        rep.warn(obj.name, "TRI_NEAR_BUDGET", f"{st['tris']} triangles is >75% of budget {opts['max_tris']}.")
    if st["tris"] == 0:
        rep.error(obj.name, "EMPTY", "Mesh has no faces.")

    if st["ngons"]:
        rep.warn(obj.name, "NGONS", f"{st['ngons']} n-gon face(s); triangulate cleanly to avoid shading artifacts.")
    if st["loose_verts"]:
        rep.error(obj.name, "LOOSE_VERTS", f"{st['loose_verts']} loose vertex(es); Mesh > Clean Up > Delete Loose.")
    if st["degenerate"] or st["zero_edges"]:
        rep.warn(obj.name, "DEGENERATE",
                 f"{st['degenerate']} zero-area face(s), {st['zero_edges']} zero-length edge(s); Merge by Distance.")
    if st["non_manifold"]:
        rep.info(obj.name, "NON_MANIFOLD",
                 f"{st['non_manifold']} non-manifold edge(s) (fine for open shells like leaves/cloth, bad for solid props).")

    if st["uv_layers"] == 0:
        rep.error(obj.name, "NO_UV", "No UV map. Textures and SurfaceAppearance need UVs.")
    elif st["uv_faces_outside"]:
        rep.warn(obj.name, "UV_OUTSIDE",
                 f"{st['uv_faces_outside']} face(s) with UVs outside 0-1; fine for tiling, wrong for baked atlases.")

    # materials
    used = [s.material for s in obj.material_slots if s.material]
    if len(used) > 1:
        rep.warn(obj.name, "MULTI_MATERIAL",
                 f"{len(used)} materials. One MeshPart carries one texture set; atlas them or split the object.")
    if not used:
        rep.warn(obj.name, "NO_MATERIAL", "No material; export will carry no texture reference.")
    for mat in used:
        if mat.use_nodes:
            for node in mat.node_tree.nodes:
                if node.type == "TEX_IMAGE" and node.image:
                    w, h = node.image.size
                    if max(w, h) > opts["texture_max"]:
                        rep.warn(obj.name, "TEXTURE_SIZE",
                                 f"Texture '{node.image.name}' is {w}x{h}; Roblox downsizes above {opts['texture_max']}px.")
                    if w and (w & (w - 1) or h & (h - 1)):
                        rep.warn(obj.name, "TEXTURE_NPOT", f"Texture '{node.image.name}' is {w}x{h}, not power-of-two.")

    # size
    dims = obj.dimensions
    biggest = max(dims)
    rep.info(obj.name, "DIMENSIONS", f"{dims.x:.2f} x {dims.y:.2f} x {dims.z:.2f} studs (X, Y, Z in Blender; Roblox Y-up after export)")
    if biggest > opts["max_dim"]:
        rep.error(obj.name, "TOO_BIG", f"Largest side {biggest:.1f} studs exceeds {opts['max_dim']}; split the mesh.")
    elif biggest < 0.05:
        rep.warn(obj.name, "TOO_SMALL", f"Largest side {biggest:.4f} studs - likely a scale mistake.")

    # origin vs bbox (informational: pivot should be intentional)
    if obj.bound_box:
        zs = [obj.matrix_world @ __import__("mathutils").Vector(c) for c in obj.bound_box]
        min_z = min(v.z for v in zs)
        max_z = max(v.z for v in zs)
        origin_z = obj.matrix_world.translation.z
        if abs(origin_z - min_z) < 0.01:
            where = "at the bottom (good for props/characters)"
        elif abs(origin_z - (min_z + max_z) / 2) < 0.01 * max(1.0, max_z - min_z):
            where = "at vertical center"
        else:
            where = "at a custom height"
        rep.info(obj.name, "PIVOT", f"Origin is {where}. Confirm this is the pivot you want in Studio.")

    # skinning
    arm_mods = [m for m in obj.modifiers if m.type == "ARMATURE" and m.object]
    if arm_mods:
        check_skinning(rep, obj, arm_mods[0].object)


def check_skinning(rep, obj, arm_obj):
    bone_names = {b.name for b in arm_obj.data.bones}
    group_names = {g.index: g.name for g in obj.vertex_groups}
    over4 = 0
    unweighted = 0
    unnormalized = 0
    for v in obj.data.vertices:
        weights = [(group_names.get(g.group), g.weight) for g in v.groups
                   if g.weight > 1e-4 and group_names.get(g.group) in bone_names]
        if not weights:
            unweighted += 1
            continue
        if len(weights) > 4:
            over4 += 1
        total = sum(w for _, w in weights)
        if abs(total - 1.0) > 0.02 and len(weights) <= 4:
            unnormalized += 1
    if unweighted:
        rep.error(obj.name, "UNWEIGHTED_VERTS",
                  f"{unweighted} vertex(es) with no bone weight; they will stay at the origin when animated.")
    if over4:
        rep.error(obj.name, "OVER_4_INFLUENCES",
                  f"{over4} vertex(es) with >4 bone influences; run Weights > Limit Total (4), then Normalize All.")
    if unnormalized:
        rep.warn(obj.name, "UNNORMALIZED", f"{unnormalized} vertex(es) whose weights do not sum to 1; Normalize All.")


def check_armature(rep, obj):
    arm = obj.data
    rep.info(obj.name, "BONES", f"{len(arm.bones)} bone(s)")
    roots = [b for b in arm.bones if b.parent is None]
    if len(roots) != 1:
        rep.warn(obj.name, "BONE_ROOTS", f"{len(roots)} root bones; use a single root so the rig imports as one hierarchy.")
    for b in arm.bones:
        if not NAME_RE.match(b.name):
            rep.warn(obj.name, "BONE_NAME", f"Bone '{b.name}': use only A-Z a-z 0-9 _ (no dots like '.L'; use '_L').")
    sx, sy, sz = obj.scale
    if any(abs(v - 1.0) > EPS for v in (sx, sy, sz)):
        rep.error(obj.name, "ARMATURE_SCALE", "Armature object scale is not 1; apply it (with children selected) before export.")
    if obj.animation_data and obj.animation_data.action:
        act = obj.animation_data.action
        rep.info(obj.name, "ACTION", f"Active action '{act.name}', frames {int(act.frame_range[0])}-{int(act.frame_range[1])}")


def main():
    opts = parse_args()
    rep = Report()
    check_scene(rep)
    objs = collect_objects(opts)
    if not objs:
        rep.error("<scene>", "NO_OBJECTS", "No mesh/armature objects to validate (check --collection/--selected).")
    for obj in objs:
        if obj.type == "MESH":
            check_mesh(rep, obj, opts)
        elif obj.type == "ARMATURE":
            check_armature(rep, obj)

    print("\n=== Roblox validation report ===")
    for it in rep.items:
        if it["level"] == "INFO":
            continue
        print(f"[{it['level']:5}] {it['object']}: {it['code']} - {it['message']}")
    print("--- info ---")
    for it in rep.items:
        if it["level"] == "INFO":
            print(f"[INFO ] {it['object']}: {it['code']} - {it['message']}")
    errors, warns = rep.count("ERROR"), rep.count("WARN")
    print(f"\nObjects checked: {len(objs)} | errors: {errors} | warnings: {warns}")

    if opts["json"]:
        with open(opts["json"], "w", encoding="utf-8") as fh:
            json.dump({"errors": errors, "warnings": warns, "items": rep.items}, fh, indent=2)

    bad = errors > 0 or (opts["strict"] and warns > 0)
    if bpy.app.background:
        sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
