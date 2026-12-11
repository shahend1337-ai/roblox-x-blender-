#!/usr/bin/env python3
"""
gen_sourcemap.py - tiny stand-in for `rojo sourcemap` (Rojo itself is preferred when installed).

Reads a Rojo default.project.json, walks every "$path", and writes sourcemap.json in the format
luau-lsp expects, so `luau-lsp analyze --sourcemap=sourcemap.json` can resolve
require(ReplicatedStorage.Shared.Lib.X) and give real types instead of `any`.

File mapping (same as Rojo defaults):
    init.server.luau / init.client.luau / init.luau  -> the folder itself becomes Script / LocalScript / ModuleScript
    *.server.luau -> Script, *.client.luau -> LocalScript, *.luau -> ModuleScript, directory -> Folder
Only what this template uses is supported (no .meta.json, .json, .txt models).

Usage: python gen_sourcemap.py [project_dir] [-o sourcemap.json]
"""
import argparse
import json
import os


def script_class(fname):
    if fname.endswith(".server.luau") or fname.endswith(".server.lua"):
        return "Script", fname.rsplit(".server.", 1)[0]
    if fname.endswith(".client.luau") or fname.endswith(".client.lua"):
        return "LocalScript", fname.rsplit(".client.", 1)[0]
    if fname.endswith(".luau") or fname.endswith(".lua"):
        return "ModuleScript", fname.rsplit(".", 1)[0]
    return None, None


def node_from_dir(path, name, root):
    init = None
    for cand, cls in (("init.server.luau", "Script"), ("init.client.luau", "LocalScript"), ("init.luau", "ModuleScript"),
                      ("init.server.lua", "Script"), ("init.client.lua", "LocalScript"), ("init.lua", "ModuleScript")):
        if os.path.isfile(os.path.join(path, cand)):
            init = (cand, cls)
            break
    node = {"name": name, "className": init[1] if init else "Folder", "children": []}
    files = []
    if init:
        files.append(os.path.relpath(os.path.join(path, init[0]), root))
    for entry in sorted(os.listdir(path)):
        if init and entry == init[0]:
            continue
        full = os.path.join(path, entry)
        if os.path.isdir(full):
            node["children"].append(node_from_dir(full, entry, root))
        else:
            cls, nm = script_class(entry)
            if cls:
                node["children"].append({"name": nm, "className": cls,
                                         "filePaths": [os.path.relpath(full, root)]})
    if files:
        node["filePaths"] = files
    return node


def node_from_tree(name, spec, root):
    cls = spec.get("$className", "Folder")
    node = {"name": name, "className": cls, "children": []}
    if "$path" in spec:
        p = os.path.join(root, spec["$path"])
        sub = node_from_dir(p, name, root)
        sub["name"] = name
        return sub
    for k, v in spec.items():
        if k.startswith("$"):
            continue
        node["children"].append(node_from_tree(k, v, root))
    return node


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("project_dir", nargs="?", default=".")
    ap.add_argument("-o", "--out", default="sourcemap.json")
    args = ap.parse_args()
    root = os.path.abspath(args.project_dir)
    with open(os.path.join(root, "default.project.json"), "r", encoding="utf-8") as fh:
        proj = json.load(fh)
    tree = node_from_tree(proj["name"], proj["tree"], root)
    out = os.path.join(root, args.out)
    with open(out, "w", encoding="utf-8") as fh:
        json.dump(tree, fh, indent=2)
    print(f"wrote {out}")


if __name__ == "__main__":
    main()
