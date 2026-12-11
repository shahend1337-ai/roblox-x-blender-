"""
export_for_roblox.py - deterministic FBX/GLB export for Roblox with a manifest.

    blender -b model.blend --python export_for_roblox.py -- --out ./export [options]

Options (after the "--"):
    --out DIR           output directory (required)
    --format fbx|glb    default fbx
    --collection NAME   export only objects in this collection (recursive)
    --selected          export only selected objects
    --per-object        one file per top-level object (default: one file for the whole set)
    --name NAME         file base name for a combined export (default: .blend file name)
    --zero-location     temporarily move each top-level object to world origin while exporting
                        (per-object mode only; restores afterwards)
    --animation         bake and export the active action (use for animation-only files)
    --no-triangulate    skip the temporary Triangulate modifier
    --validate          run validate_for_roblox.py first and abort on errors

Writes <out>/manifest.json:
    {"files": [{"name", "file", "format", "tris", "dimensions": [x,y,z], "has_armature"}]}
which scripts/tools/upload_open_cloud.py consumes.

Blender 3.6 LTS / 4.x. Nothing in the scene is modified permanently: temporary modifiers and
locations are restored in `finally` blocks.
"""
import json
import os
import sys

import bpy
from mathutils import Vector


def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1:] if "--" in argv else []
    o = {
        "out": None, "format": "fbx", "collection": None, "selected": False,
        "per_object": False, "name": None, "zero_location": False,
        "animation": False, "triangulate": True, "validate": False,
    }
    i = 0
    while i < len(argv):
        a = argv[i]
        if a == "--out":
            o["out"] = argv[i + 1]; i += 2
        elif a == "--format":
            o["format"] = argv[i + 1].lower(); i += 2
        elif a == "--collection":
            o["collection"] = argv[i + 1]; i += 2
        elif a == "--name":
            o["name"] = argv[i + 1]; i += 2
        elif a == "--selected":
            o["selected"] = True; i += 1
        elif a == "--per-object":
            o["per_object"] = True; i += 1
        elif a == "--zero-location":
            o["zero_location"] = True; i += 1
        elif a == "--animation":
            o["animation"] = True; i += 1
        elif a == "--no-triangulate":
            o["triangulate"] = False; i += 1
        elif a == "--validate":
            o["validate"] = True; i += 1
        else:
            i += 1
    if not o["out"]:
        print("[export] --out is required"); sys.exit(2)
    if o["format"] not in {"fbx", "glb"}:
        print("[export] --format must be fbx or glb"); sys.exit(2)
    return o


def pick_objects(o):
    if o["selected"]:
        objs = list(bpy.context.selected_objects)
    elif o["collection"]:
        col = bpy.data.collections.get(o["collection"])
        if col is None:
            print(f"[export] collection '{o['collection']}' not found"); sys.exit(2)
        objs = list(col.all_objects)
    else:
        objs = list(bpy.context.scene.objects)
    return [x for x in objs if x.type in {"MESH", "ARMATURE"} and not x.hide_get() and x.visible_get()]


def top_level(objs):
    s = set(objs)
    return [x for x in objs if x.parent is None or x.parent not in s]


def with_descendants(root, pool):
    out = [root]
    for c in root.children_recursive:
        if c in pool:
            out.append(c)
    return out


def select_only(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objs:
        ob.select_set(True)
    if objs:
        bpy.context.view_layer.objects.active = objs[0]


def add_temp_triangulate(objs):
    added = []
    for ob in objs:
        if ob.type != "MESH":
            continue
        if any(m.type == "TRIANGULATE" for m in ob.modifiers):
            continue
        m = ob.modifiers.new("__rbx_tri", "TRIANGULATE")
        m.quad_method = "BEAUTY"
        m.ngon_method = "BEAUTY"
        m.keep_custom_normals = True
        added.append((ob, m))
    return added


def remove_temp_modifiers(added):
    for ob, m in added:
        try:
            ob.modifiers.remove(m)
        except Exception as exc:  # modifier already gone
            print(f"[export] warn: could not remove temp modifier on {ob.name}: {exc}")


def count_tris_and_dims(objs):
    depsgraph = bpy.context.evaluated_depsgraph_get()
    tris = 0
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    for ob in objs:
        if ob.type != "MESH":
            continue
        ev = ob.evaluated_get(depsgraph)
        me = ev.to_mesh()
        try:
            tris += sum(len(p.vertices) - 2 for p in me.polygons)
            for corner in ob.bound_box:
                w = ob.matrix_world @ Vector(corner)
                mins = Vector((min(mins.x, w.x), min(mins.y, w.y), min(mins.z, w.z)))
                maxs = Vector((max(maxs.x, w.x), max(maxs.y, w.y), max(maxs.z, w.z)))
        finally:
            ev.to_mesh_clear()
    dims = (maxs - mins) if tris else Vector((0, 0, 0))
    return tris, [round(dims.x, 4), round(dims.y, 4), round(dims.z, 4)]


def do_export(path, fmt, animation):
    if fmt == "fbx":
        bpy.ops.export_scene.fbx(
            filepath=path,
            use_selection=True,
            object_types={"MESH", "ARMATURE"},
            global_scale=1.0,
            apply_unit_scale=True,
            apply_scale_options="FBX_SCALE_NONE",
            axis_forward="-Z",
            axis_up="Y",
            use_mesh_modifiers=True,
            mesh_smooth_type="FACE",
            use_tspace=True,
            add_leaf_bones=False,
            primary_bone_axis="Y",
            secondary_bone_axis="X",
            use_armature_deform_only=True,
            path_mode="COPY",
            embed_textures=True,
            bake_anim=animation,
            bake_anim_use_all_actions=False,
            bake_anim_use_nla_strips=False,
            bake_anim_simplify_factor=0.0 if animation else 1.0,
        )
    else:
        bpy.ops.export_scene.gltf(
            filepath=path,
            export_format="GLB",
            use_selection=True,
            export_apply=True,
            export_yup=True,
            export_tangents=True,
            export_skins=True,
            export_animations=animation,
            export_image_format="AUTO",
        )


def export_set(name, objs, o, outdir, manifest):
    ext = "fbx" if o["format"] == "fbx" else "glb"
    path = os.path.join(outdir, f"{name}.{ext}")
    tris, dims = count_tris_and_dims(objs)

    moved = []
    if o["zero_location"] and o["per_object"]:
        for ob in objs:
            if ob.parent is None:
                moved.append((ob, ob.location.copy()))
                ob.location = (0.0, 0.0, 0.0)
        bpy.context.view_layer.update()

    added = add_temp_triangulate(objs) if o["triangulate"] else []
    try:
        select_only(objs)
        do_export(path, o["format"], o["animation"])
    finally:
        remove_temp_modifiers(added)
        for ob, loc in moved:
            ob.location = loc
        if moved:
            bpy.context.view_layer.update()

    manifest.append({
        "name": name,
        "file": os.path.basename(path),
        "format": o["format"],
        "tris": tris,
        "dimensions": dims,
        "has_armature": any(x.type == "ARMATURE" for x in objs),
        "animation": o["animation"],
    })
    print(f"[export] wrote {path} ({tris} tris, dims {dims})")


def main():
    o = parse_args()
    if bpy.context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")

    if o["validate"]:
        here = os.path.dirname(os.path.abspath(__file__))
        val = os.path.join(here, "validate_for_roblox.py")
        ns = {"__name__": "__rbx_validate__"}
        with open(val, "r", encoding="utf-8") as fh:
            code = compile(fh.read(), val, "exec")
        exec(code, ns)
        old_argv = sys.argv
        sys.argv = ["blender", "--"] + (["--collection", o["collection"]] if o["collection"] else []) \
            + (["--selected"] if o["selected"] else [])
        try:
            ns["main"]()
        except SystemExit as se:
            if se.code not in (0, None):
                print("[export] validation failed; aborting"); sys.exit(1)
        finally:
            sys.argv = old_argv

    objs = pick_objects(o)
    if not objs:
        print("[export] nothing to export"); sys.exit(2)

    outdir = os.path.abspath(o["out"])
    os.makedirs(outdir, exist_ok=True)
    manifest = []

    if o["per_object"]:
        pool = set(objs)
        for root in top_level(objs):
            export_set(root.name, with_descendants(root, pool), o, outdir, manifest)
    else:
        base = o["name"] or os.path.splitext(os.path.basename(bpy.data.filepath or "scene"))[0] or "scene"
        export_set(base, objs, o, outdir, manifest)

    with open(os.path.join(outdir, "manifest.json"), "w", encoding="utf-8") as fh:
        json.dump({"files": manifest}, fh, indent=2)
    print(f"[export] manifest: {os.path.join(outdir, 'manifest.json')}")


if __name__ == "__main__":
    main()
