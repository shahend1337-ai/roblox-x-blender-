# Performance and QA

Contents: 1 Measure first · 2 Budget targets · 3 Rendering · 4 Physics/collision · 5 Scripts · 6 Memory/assets · 7 Network · 8 Mobile · 9 Test matrix · 10 Pre-release smoke test

## 1. Measure first

Never optimize by feel. Tools: **MicroProfiler** (Ctrl+F6 in-game: frame timeline), **Script Performance** (View → Script Performance), **Developer Console** (F9: Memory, Network, Script activity), **Studio Stats** (Render, Physics, Memory, Network), **Instance count** (Workspace descendants). Fix the top offender, re-measure, repeat.

## 2. Budget targets (rule of thumb)

| Resource | Aim |
|---|---|
| Frame time | 16.6 ms desktop (60 fps), ≤ 33 ms low-end mobile (30 fps) |
| Visible triangles | < 1 M desktop; mobile much lower (think 150–300 k) |
| Parts in view / total | Streaming keeps the working set small; unstreamed > ~50 k instances is trouble |
| Lights | Few shadow-casting lights; most `Shadows=false`; `Future` lighting only if needed |
| Script CPU | < 2–3 ms per frame total from your scripts |
| Client memory | Stay under ~1.5 GB on high-end, less on mobile (check Dev Console → Memory) |

## 3. Rendering

- **StreamingEnabled** on; set `StreamingTargetRadius` to match gameplay (e.g. 256–512). Use `ModelStreamingMode` (`Persistent` for essentials, `Atomic` for large buildings, `PersistentPerPlayer` for private content).
- Reduce material variety and texture count; atlas small props. Reuse MeshIds.
- Set decorative parts `CanQuery=false, CanTouch=false, CanCollide=false`.
- `RenderFidelity=Performance` for background clutter; `Precise` rarely.
- Avoid huge transparent overdraw (large glass, big fog particles).
- Lighting: Technology `ShadowMap` or `Voxel` for mobile-heavy games; test `Future` only if art direction needs it. Atmosphere + bloom lightly; avoid stacking many post effects.
- Anchored static geometry stays anchored forever; unanchored small parts everywhere cost physics.
- Count draw calls indirectly: fewer unique materials/meshes in view = fewer batches.

## 4. Physics and collision

- `CollisionFidelity=Box/Hull` unless walkable concave; `PreciseConvexDecomposition` is costly in memory.
- Few unanchored assemblies; weld things you don't need to separate. Debris → `Debris` or janitor with a short life, `CanCollide=false`, `CollisionGroup` that doesn't collide with players.
- Collision Groups for NPC-vs-NPC and projectile filtering instead of per-touch code.
- Network ownership: server owns NPCs/vehicles for fairness; give players ownership only for their own vehicles if you accept the exploit surface.
- Raycasts: use `RaycastParams` filter lists, short distances, and run them at a throttled rate.
- `PathfindingService` is expensive: cache `Path` objects, compute at ≤ 2 Hz per monster, share results between monsters targeting the same player when sensible.

## 5. Scripts

- Replace per-frame loops with events; throttle everything else.
- One script owns many instances (CollectionService + loop) rather than N copies of a script.
- Avoid `GetChildren()`/`GetDescendants()` in hot paths; cache.
- Table churn: reuse tables, avoid string concat in loops (use `table.concat`), avoid `Instance.new` spam (pool).
- `task.defer` to spread heavy one-shot work; `task.wait()` yields until next frame.
- Use `--!strict` plus `--!optimize 2` / `--!native` (native code gen) on math-heavy modules after profiling; verify with MicroProfiler before keeping.
- Parallel Luau (Actors + `task.desynchronize`) for AI sensing/raycasts at scale; only after you proved single-thread cost matters.

## 6. Memory and assets

- Texture memory dominates: 1024² RGBA ≈ 4 MB (+mips). 100 unique 1024 maps = 400+ MB. Atlas and reuse.
- Meshes: reuse MeshIds; avoid unique meshes for what could be instances of one.
- Audio: stream long music, keep one-shots short; unload unused.
- Preload critical assets behind a loading screen (`ContentProvider:PreloadAsync`); don't preload the world.
- Use `Debris`/janitors so spawned VFX/projectiles don't accumulate.

## 7. Network

- Remote traffic: send deltas not snapshots; coalesce multiple updates per tick; avoid firing per-frame remotes.
- Attributes and value objects replicate automatically — lots of changes = lots of traffic.
- Keep remote payloads small (ids not tables of strings). Replicate only to relevant players (`FireClient` to nearby players instead of `FireAllClients` for local effects).
- Large `Workspace` property churn (moving thousands of unanchored parts) is network heavy; move clients' cosmetic parts locally.

## 8. Mobile

- Test on a real low-end phone and tablet; Studio's Device Emulator is not performance-accurate.
- Touch UI sizes, thumb reach, no hover. Reduce particle counts and shadow distance on mobile (`UserGameSettings.SavedQualityLevel` read-only; use heuristics via `UserInputService.TouchEnabled` + performance sampling).
- Keep initial download small; stream heavy content later.

## 9. Test matrix

| Axis | Cases |
|---|---|
| Players | 1, 2, full server (e.g. 20–50) in Studio "Start" with multiple clients |
| Join order | solo join, join mid-round, rejoin quickly (data lock), leave during load |
| Devices | desktop KB/M, gamepad, phone, tablet; low/high graphics |
| Network | Studio network simulation: 200 ms ping, 5% loss |
| Data | new player, old save missing new keys (migration), corrupted/missing store, DataStore outage (simulate by failing calls) |
| Death/respawn | die during every state (attacking, in menu, mid-jumpscare), respawn loops, character reset |
| Exploit mindset | fire each remote with nil, huge numbers, NaN, wrong types, spam; call from far away; call while dead |
| Edge | two players interact simultaneously, same item bought twice, server shutdown with BindToClose |

## 10. Pre-release smoke test (10 minutes)

1. Fresh account/new-player flow: spawn → tutorial → first reward.
2. Play the core loop twice; die once; reset once.
3. Rejoin: data persisted? No duplicate rewards?
4. Mobile emulator layout check; gamepad navigation.
5. Output window: zero red errors, no repeated warnings.
6. Server-side: 2 clients, one leaves mid-action.
7. Buy a Developer Product (test purchase) → granted once; restart server mid-purchase → still granted/consistent.
8. Check MicroProfiler for a hitch > 50 ms in the loop.
