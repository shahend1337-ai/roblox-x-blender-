# Rigging and animation (Blender → Roblox)

Contents: 1 Choose a rig type · 2 Skinned mesh rigs · 3 Motor6D rigs · 4 Blender rigging rules · 5 Animation authoring in Blender · 6 Getting animations into Roblox · 7 Priorities and blending · 8 Markers and gameplay sync · 9 Monster recipes · 10 Troubleshooting

Check current import-option names and bone limits in the Roblox docs ("skinned meshes", "animation import"); the engine's rigging feature set expands every year.

## 1. Choose a rig type

| Goal | Use |
|---|---|
| Player avatar-like humanoid (R15) | R15 rig, default animation system, Animation Editor |
| Custom humanoid-shaped NPC with Humanoid logic (health, walk, pathfinding) | Humanoid + custom rig |
| Monster/creature that deforms (tentacles, cloth, soft body) | Skinned MeshPart with `Bone` instances, `Animator` under an `AnimationController` or `Humanoid` |
| Mechanical/rigid things (robot arm, turret, door, vehicle parts) | Motor6D/Weld rig of separate MeshParts |
| Simple props that move (chest lid, lever) | Tween a `Motor6D`/`Hinge` or `PivotTo`, no skeleton needed |

Rule of thumb: **rigid pieces → Motor6D; organic deformation → skinned mesh.** Motor6D rigs are cheaper to run and easier to author; skinned rigs look better on soft bodies.

## 2. Skinned mesh rigs

- One MeshPart with `Bone` children in a hierarchy; `Animator` drives bone `Transform`.
- Max **4 bone influences per vertex**; weights normalized. More influences are dropped/renormalized unpredictably.
- Keep the bone count moderate (tens, not hundreds) for mobile. Props/secondary motion bones add cost per animated instance.
- Humanoid-shaped skinned characters still work with a `Humanoid`; non-humanoid creatures use `AnimationController` + `Animator` and you move them yourself (the template's MonsterAI expects a Humanoid; for AnimationController monsters drive a root part with `AlignPosition`/`LinearVelocity` or tweens).

## 3. Motor6D rigs

- Each body part is a separate MeshPart; `Motor6D` joints with `Part0`/`Part1` and `C0`/`C1` define pivots. The importer builds these from the object hierarchy when rigging is enabled.
- Set the root part as `PrimaryPart` (`HumanoidRootPart`-like, usually invisible, `CanCollide=false` on the visual parts, true only where intended).
- Animate with the Animation Editor (RigEdit plugin lineage) or import FBX animations.

## 4. Blender rigging rules

1. Rest pose: **T-pose or relaxed A-pose**, arms/legs not bent; the rest pose is what Roblox treats as zero.
2. Single root bone at the pelvis/feet; every other bone parented under it. Names: `Root`, `Hips`, `Spine`, `Chest`, `Neck`, `Head`, `Upper_Arm_L`, … — no dots, no spaces (`.L` → `_L`).
3. Apply Scale/Rotation on mesh and armature **before** parenting/skinning; scale 1 everywhere, bone roll consistent.
4. **No scale animation** on bones (squash/stretch) unless you've tested it; scaled bones import inconsistently.
5. Weight paint: automatic weights then clean-up; `Weights → Limit Total (4)` then `Normalize All`. Check every joint by posing extremes.
6. Only deform bones export (`use_armature_deform_only`). Put IK targets/pole bones/controls in non-deform layers so they stay out of the FBX.
7. Keep controls separate from deform bones; bake IK/constraints to deform bones before export (`Bake Action` with visual keying, "Clear Constraints", only deform bones).
8. Test pose library: idle, arms-up, crouch, lunge. If any twists badly, fix weights now.

## 5. Animation authoring in Blender

- Frame rate 30 or 60 fps (Roblox plays animation time-based; 30 fps is plenty for most games). Set scene fps once and keep it.
- One action per animation: `Idle`, `Walk`, `Run`, `Jump`, `Attack_1`, `Hurt`, `Death`, `Jumpscare`, `Kill_Victim`. Name with ASCII only.
- Loops: first and last frame identical (or last = first+1 interval) for `Idle/Walk/Run`. Use the Graph Editor's Cycles modifier while authoring, bake loop-clean for export.
- Root motion: for Humanoid walk/run **do not move the root** — the game moves the character; animation is in-place. Exception: scripted cutscenes/jumpscares where the animation owns the position (then play on an anchored rig).
- Keep animations short and purposeful: attack 0.6–1.2 s, jumpscare 1.5–3 s, death 1–2 s.
- Add timing marks: note frames for hit/impact/footstep. Convert to **animation events** (keyframe markers) in Roblox (section 8).

## 6. Getting animations into Roblox

Two routes; pick one per project.

**A. Import FBX into the Animation Editor** (best for custom rigs):
1. Export one FBX per animation with `--animation` (script bakes only the active action: set the action on the armature first, or loop through actions with your own wrapper).
2. In Studio, select the rig Model → Animation Editor → ⋯ menu → **Import → From FBX** → choose file.
3. Check/clean the keyframes, set **Priority**, **Looped**, name it, **Publish to Roblox** (ownership: your user or group; game must be able to use it).
4. Copy the animation id (`rbxassetid://…`) into `Config/Monsters.luau` (or your animation table).

**B. Author in the Animation Editor** directly on the imported rig — slower but trivially stays compatible. Mix: import rough motion from Blender, polish in Studio.

Animations published to a **group** can be used by all games that group owns; animations published by a user only run in that user's experiences. Publish to the group that owns the game or you'll see "animation fails to load" in other places.

## 7. Priorities and blending

`Enum.AnimationPriority`, lowest → highest: Core, Idle, Movement, Action, Action2, Action3, Action4.

| Animation | Priority |
|---|---|
| Idle | Idle |
| Walk/Run | Movement |
| Attack, hurt reaction | Action |
| Jumpscare, kill, death | Action4 (must override everything) |

Fade times: locomotion changes 0.15–0.25 s; attacks 0.05 s; death 0.05 s. Use `AnimationTrack:AdjustWeight` for blends (upper-body attack over locomotion needs the attack to key only upper-body joints, with higher priority).

## 8. Markers and gameplay sync

In the Animation Editor add **Animation Events** (named markers) on frames: `Hit`, `Footstep`, `ShakeCamera`, `SpawnProjectile`. In code:

```lua
anims:OnMarker("Attack", "Hit", function() applyDamage() end)
```

Damage should be applied in the marker callback **on the server** (or at a server-timed `task.delay` equal to the marker time, like `AttackWindup` in `MonsterAI`). Don't gate server logic on a client-played animation.

## 9. Monster recipes

**Chase monster with jumpscare kill (horror):**
- Animations: Idle, Walk, Run, Jump, Attack, Jumpscare, Death.
- On first contact: server sets `player.Character` Humanoid `WalkSpeed=0`, anchors the victim's `HumanoidRootPart`, `PivotTo` a spot in front of the monster, fires `Net.FireClient("Jumpscare", player, monsterModel)`. Client points the camera at the monster face (`Camera.CameraType = Scriptable` + tween), plays scream, adds screen shake; server plays monster `Jumpscare` animation (Action4, no loop); at animation end (marker `End`) the server calls `humanoid.Health = 0` and restores camera on the client via a second remote.
- Never trust the client to decide the kill.

**Boss with phases:** `StateChanged` signal from MonsterAI → switch config table (speed/attack) and animation set; telegraph attacks with 0.5–1 s windups (marker or `AttackWindup`).

**Crawler/spider (non-humanoid):** `AnimationController` + `Animator`, drive a `PrimaryPart` with `AlignPosition + AlignOrientation` toward waypoints; animate legs by skinned animation, no Humanoid.

## 10. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Animation doesn't play, no error | Not published to an owner the game can use / wrong id / placeholder `rbxassetid://0` | Publish to the game owner (group), recheck id |
| Plays but wrong pose | Rest pose ≠ T/A pose, or armature has scale | Fix rest pose, apply transforms, re-import |
| Mesh explodes/stretches | >4 influences, unweighted verts, scaled bones | Limit total 4, normalize, apply scale |
| Feet slide | Anim speed ≠ move speed | Set `AnimationTrack:AdjustSpeed(humanoid.WalkSpeed / designSpeed)` |
| Animation overridden by default Animate script | Priority too low / default `Animate` running | Raise priority or remove/replace `Animate` for custom NPCs |
| Plays on server but not seen by others | Played via client `LoadAnimation` on an NPC | Load/play NPC animations on the server's Animator |
| Jittery NPC | Network ownership flips | `root:SetNetworkOwner(nil)` |
| Looping pops | First/last frames differ | Make loop-clean in Blender |
