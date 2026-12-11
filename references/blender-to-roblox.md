# Blender → Roblox: asset pipeline

Contents: 1 Scale · 2 Axes · 3 Budgets · 4 Modeling rules · 5 UV + textures + baking · 6 Export · 7 Studio import · 8 Post-import checklist · 9 SurfaceAppearance · 10 Reuse/LOD/streaming · 11 Modular kits · 12 Failure table

Limits below (triangle cap, texture size, bone counts) are the values known at the time this skill was written. They change. When a number decides an architecture choice, confirm it at https://create.roblox.com/docs (search "mesh requirements" / "3D importer") before committing.

## 1. Scale and units

Decide once: **1 Blender unit = 1 stud**, scene Unit Scale = 1.0. Model at final size and never rely on scaling in Studio — `MeshPart.Size` scaling bakes into physics, lighting and animation offsets, and non-uniform scaling distorts normal maps.

Reference sizes (studs):

| Thing | Size |
|---|---|
| R15 avatar | ≈ 5 wide-shoulder, 5–6 tall (HRP is 2×2×1) |
| Standard door opening | 4 wide × 7 tall |
| Stair step | ≈ 1 tall or less for smooth walking (test with your Humanoid's `HipHeight`) |
| Default jump height | 7.2 |
| Default walk speed | 16 studs/s |
| Typical room ceiling | 10–14 |
| 1 stud | ≈ 0.28 m |

Block the level with plain cubes in Studio first, then model to those measurements. Matching the reference avatar's height in the .blend (import a 5-stud-high dummy cylinder as a ruler) removes most scale arguments.

## 2. Axes and orientation

- Roblox: **+Y up, -Z is the front face**, right-handed.
- Blender: +Z up. The FBX exporter converts with `axis_forward='-Z'`, `axis_up='Y'` — keep those (script does).
- Model the "front" of characters/vehicles facing **-Y in Blender** (Blender's front view looks along +Y, so the face you see in front view is the front). After export it lands on Roblox -Z, which is `LookVector`. Test: import, then check that `part.CFrame.LookVector` points out of the character's face.
- glTF: Blender's glTF exporter has "+Y Up" on by default; keep it on.

## 3. Budgets (starting points, tune per game)

| Class | Triangles | Texture |
|---|---|---|
| Small prop (cup, key, coin) | 50–500 | 128–256 shared atlas |
| Medium prop (chair, crate, lamp) | 300–2,000 | 256–512 |
| Hero prop / weapon | 2,000–8,000 | 512–1024 |
| Monster / NPC (single mesh or per-part) | 5,000–15,000 total | 1024 |
| Building shell / level chunk | 5,000–20,000 per chunk | tiling + trim sheet |
| Importer hard cap per mesh | ≈ 20,000 (verify) | ≤ 1024 px per map (verify) |

Cheap meshes + good textures + normal maps beat dense meshes on mobile. Think "how many of these are visible at once on a phone", not "what looks good in the viewport".

## 4. Modeling rules that prevent import bugs

1. **Apply Scale and Rotation** (Ctrl+A) on every mesh. Unapplied scale → wrong size, skewed normals, broken skinning.
2. **Origin = pivot.** Door at hinge edge, sword at grip, hanging lamp at the cord, character at feet center. Roblox rotates and positions the part around the mesh origin (the importer recenters to the bounding box in some modes — if you need your authored pivot, import as Model / use `PivotTo` with an offset, and verify).
3. **Outward normals**: Overlay → Face Orientation, everything blue. Recalculate Outside (Shift+N). Inverted faces render invisible or black in Roblox because of backface culling.
4. **Triangulate** (script adds a temporary modifier). Quads/n-gons triangulate differently per tool and can flip shading; control it yourself before baking so bake and runtime match.
5. **Shading**: Shade Smooth plus bevels or Weighted Normal modifier for hard-surface. Blender 4.1+ removed "Auto Smooth" — use *Shade Auto Smooth* / angle-based sharp edges. Hard edges split vertices; count tris after, not before.
6. **No hidden geometry**: delete faces never seen (bottoms, backs against walls). Free triangles.
7. **No doubles / loose verts / zero-area faces** (Mesh → Clean Up). The validator reports these.
8. **Names**: `[A-Za-z0-9_]` only. `Sword_Blade`, not `Sword Blade.001`. Remove `.001` suffixes — they become real Instance names.
9. **One mesh = one material** for something that ships as a single MeshPart. Need more materials → atlas, or split into separate objects (each becomes its own MeshPart in a Model).
10. **Mirror modifier**: apply it before export; export mirrors with negative scale break lighting.
11. **Origin placement for modular pieces**: snap to the grid corner; keep pieces on a 4-stud grid (Blender: Snapping → Increment, grid scale 4).
12. **Keep the .blend source-of-truth**: collections `EXPORT_Props`, `EXPORT_Chars`, `WIP`; only EXPORT_* collections get exported. The export script takes `--collection`.

## 5. UVs, textures, baking

- UV0 only for color/normal/roughness/metalness maps. Island margin ≥ 4 px at target resolution (8 px at 512 and under mip-mapping blurs edges).
- Texel density: pick one (e.g. 256 px per 4 studs for general props, 512 per 4 for hero items) and keep it consistent so adjacent props don't look different in sharpness.
- Tileable surfaces (floors, walls): UVs may exceed 0–1; use `SurfaceAppearance` on a MeshPart or Roblox `Material`/MaterialVariant on Parts for pure tiling.
- Trim sheets: one 1024 texture carrying edges/pipes/panels; map many pieces to it. Best ROI for environments.
- **Bake workflow** (high → low): same UV-unwrapped low-poly; Cycles, Bake type Normal (Tangent space, **OpenGL +Y** from Blender; if Roblox lighting looks inverted on bumps, flip the green channel), plus Diffuse (Color only, no Direct/Indirect), Roughness, and metalness through an Emit bake of the metallic value. Use cage/extrusion to avoid ray misses. Padding 8+ px.
- Color space: ColorMap = sRGB; Normal/Roughness/Metalness = Non-Color.
- Alpha: use `SurfaceAppearance.AlphaMode` (Overlay / Transparency / TintMask) with the alpha channel in ColorMap. Soft alpha sorts poorly; prefer opaque geometry plus cutouts.
- Formats: PNG for maps with alpha or normal data, JPG fine for opaque color. Power-of-two (256/512/1024).

## 6. Export

Use `scripts/blender/export_for_roblox.py` (FBX default; GLB option).

```
# validate, then export every top-level object in a collection as its own file
blender -b game.blend --python scripts/blender/validate_for_roblox.py -- --collection EXPORT_Props --strict
blender -b game.blend --python scripts/blender/export_for_roblox.py -- \
    --out export/props --collection EXPORT_Props --per-object --zero-location --format fbx
```

If exporting by hand, the FBX settings that matter:

| Setting | Value |
|---|---|
| Selected Objects | on |
| Object Types | Mesh (+ Armature for rigs) |
| Scale / Apply Scalings | 1.0 / FBX Units Scale off or "All Local" with unit scale 1.0 |
| Forward / Up | -Z Forward / Y Up |
| Apply Modifiers | on (triangulate first) |
| Smoothing | Face |
| Tangent Space | on (normal maps) |
| Add Leaf Bones | **off** (leaf bones become junk Bones/parts) |
| Only Deform Bones | on |
| Path Mode / Embed Textures | Copy + embed, or ignore textures and upload them separately (recommended: separate) |
| Bake Animation | on only for animation files; off for static meshes |

Per-object export keeps meshes reusable and diff-friendly. Combined export is fine for a single prop with several parts (a Model).

## 7. Studio import (3D Importer)

Option names move between Studio versions; the flow is stable.

1. **Home → Import 3D** (or Asset Manager → Bulk Import). Pick the .fbx/.glb.
2. In the import dialog:
   - *Import as*: **Model** for multi-part things, a single **MeshPart** for one prop.
   - *Upload to Roblox* **on** if the game is published or you need the ids in code; off for pure local testing.
   - *Insert in Workspace* off when you'll move the result into ServerStorage/ReplicatedStorage.
   - *Anchored* on for static props.
   - *Scale*: leave 1.0 (you built it in studs).
   - For rigs: choose the rig type that matches your skeleton (see `rigging-animation.md`).
3. Read the **Warnings/Errors** panel. Triangle-cap, bone-influence and missing-UV messages appear here — fix in Blender and re-import rather than patching.
4. Drag the result to the right container, rename if needed, and run the post-import checklist.

**Re-import tip**: keep the same asset in the Asset Manager and use *Replace* so MeshIds update without rewiring scripts.

## 8. Post-import checklist

- [ ] `Size` equals the Blender dimensions (±rounding). Different → scale/unit mistake, fix in Blender.
- [ ] Pivot/rotation behave (spin a door, rotate a weapon).
- [ ] Front faces -Z (`LookVector` out of the face/muzzle).
- [ ] `Anchored`/`CanCollide`/`CanTouch`/`CanQuery` set deliberately. Decorative: `CanCollide=false, CanTouch=false, CanQuery=false` (cheaper physics and raycasts).
- [ ] `CollisionFidelity`: `Box` for crates/props, `Hull` for roundish solids, `Default` for ordinary shapes, `PreciseConvexDecomposition` only for walkable concave geometry (most expensive; check its tri limit).
- [ ] `RenderFidelity`: `Automatic` (default) for most; `Precise` for hero items; `Performance` for background clutter.
- [ ] `SurfaceAppearance` child present with correct maps; part `Material` left as default (Plastic) unless intended.
- [ ] `Name` is code-friendly; tags added (`CollectionService`) instead of name-matching in scripts.
- [ ] Models have `PrimaryPart` set (`PivotTo`/`:MoveTo` stability).
- [ ] Texture ids are *image* ids; if textures render white/blank, you may be using a Decal asset id instead of an Image id.

## 9. SurfaceAppearance wiring

`MeshPart → SurfaceAppearance` with:
- `ColorMap` (albedo, sRGB), `NormalMap`, `MetalnessMap` (grayscale), `RoughnessMap` (grayscale)
- `AlphaMode`: Overlay (default), Transparency, TintMask (for team-color masks)

Tip for performance: share one SurfaceAppearance texture set across many meshes (atlas) — fewer texture binds. Keep roughness/metalness maps only where they visibly matter; plain `ColorMap` alone is cheapest.

## 10. Reuse, LOD, streaming

- Clone MeshParts with the same `MeshId` — the mesh data is shared in memory. 200 identical trees ≈ cost of one mesh plus instance overhead.
- Enable `Workspace.StreamingEnabled` for any non-tiny map; mark crucial models `ModelStreamingMode = Persistent`, big atomic structures `Atomic`.
- `RenderFidelity` automatic LOD handles distance for MeshParts; for huge props you can also author a coarse proxy and swap in code at distance.
- Split large levels into chunks (256–512 stud cubes) so streaming and occlusion work well and re-import stays fast.

## 11. Modular kits

Grid 4 studs (or 2). Wall = 4×N×0.5 slab pieces, corner pieces, doors/windows as separate prefabs. Pivots at the bottom-left-back corner of the cell. One shared trim/atlas texture. Export each piece per-object. In Studio assemble with the Move/Scale tools at 4-stud snap, tag `Static`, set all `Anchored`.

## 12. Failure table

| Symptom | Likely cause | Fix |
|---|---|---|
| 100× too big/small | Scene unit scale ≠ 1, or exported in cm | Set Unit Scale 1.0, re-export; script's validator flags it |
| Sideways/lying on its back | Wrong axes in FBX export | Forward -Z / Up Y |
| Mesh invisible or half-visible | Flipped normals, negative scale | Recalculate Outside, apply scale |
| Black/over-dark surface | Inverted normals or bad normal map space | Fix normals; flip normal map green channel |
| Textures white | Texture not uploaded / wrong id type | Upload via Asset Manager, use image id |
| Pivot off in Studio | Origin not where expected / importer recentered | Move origin in Blender; import as Model and use PrimaryPart offset |
| "Too many triangles" | Over importer cap | Decimate, split, bake detail |
| Seams visible on baked textures | Padding too small | Increase bake margin; extend island edges |
| Shading looks faceted | Face smoothing without smooth normals | Shade Smooth + angle/bevel normals before triangulating |
| Leaf bones clutter rig | Add Leaf Bones on | Turn off |
| Stretched on animation | Unapplied scale/rotation on mesh or armature | Apply before skinning/export |
