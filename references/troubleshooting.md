# Troubleshooting: symptom → cause → fix

Ask for: the **Output window text** (with script names and line numbers), whether it's a **Script (server)** or **LocalScript (client)** error, and whether it happens in Studio, a published server, or both. Many bugs are about *where* code runs and *when* things replicate.

## Script and runtime errors

| Message / symptom | Cause | Fix |
|---|---|---|
| `X is not a valid member of Y` | Child not replicated yet, wrong name, or code runs on the wrong side | `WaitForChild(name, timeout)` on the client; check tree on server vs client; use attributes/tags |
| `attempt to index nil with 'X'` | Missing child, `Character` not loaded, player left | Guard nils; wait for `CharacterAdded`; use `:FindFirstChild` and early return |
| `Infinite yield possible on ...` | `WaitForChild` of something that never exists (typo, server-only instance) | Fix path/name; ensure the server creates it; add timeout |
| Remote does nothing | Server handler not registered before the client fired, or validate rejects | Register at `Start`; client waits for remote; log in validators while debugging |
| `FireServer` works in Studio, not live | Client script not in a client container (e.g. Script in ReplicatedStorage doesn't run) | LocalScripts only run under PlayerGui/StarterPlayerScripts/Character/Backpack, etc. |
| `Script timeout: exhausted allowed execution time` | Tight loop without yield | Add `task.wait()`; chunk work |
| `Players.LocalPlayer is nil` | Code on server | Use server APIs (`Players.PlayerAdded`) |
| `Cannot require a non-ModuleScript` / `Module code did not return exactly one value` | Wrong path or module missing `return` | Fix path/return a table |
| `Requested module experienced an error while loading` | Error at module top level or a cycle | Read the line; break cycles; move work to Init/Start |
| Values reset each respawn | Stored on the character | Store in DataService/attributes on Player; re-apply `CharacterAdded` |
| Code runs twice after respawn | Connections made per-character not cleaned | Janitor per character |
| Touched fires many times | No debounce | Per-character debounce table cleared on `TouchEnded`/time |
| `HTTP 403` / DataStore `403` | Studio API access off / not published | Enable Studio Access to API Services; publish the place |
| `DataStore request was added to queue` warnings | Too many requests | Batch/lower frequency; autosave only dirty sessions |
| `ProcessReceipt` re-fires | Returned wrong decision or errored | Always return a decision; idempotent receipts by `PurchaseId` |

## Assets and import

See also the failure table in `blender-to-roblox.md` §12.

| Symptom | Cause | Fix |
|---|---|---|
| Mesh invisible in game, visible in Studio | Not uploaded / moderation pending / owner mismatch | Upload under the experience owner; wait for moderation; check Asset Manager |
| Mesh shows as grey/`rbxassetid://0` placeholder | Asset not available to the game | Re-upload; publish to group; check permissions |
| Texture low-res/blurry | Downscaled above cap or low texel density | ≤ cap per map; raise density where it matters |
| Wrong lighting on bumps | Normal map green channel flipped | Invert G in the bake/export |
| Tiny seams on meshes | Smoothing groups/UV splits not accounted | Merge verts; consistent normals; bevels |
| Rig explodes after publish | Re-import changed bone names/hierarchy | Keep bone names stable; re-import via Replace |

## Physics and movement

| Symptom | Cause | Fix |
|---|---|---|
| NPC jitters/rubber-bands | Network ownership flipping | `root:SetNetworkOwner(nil)` on server |
| NPC stuck at doors/corners | Path failure, agent too wide | Increase waypoint spacing/lower `AgentRadius`; `PathfindingLink`; fallback `MoveTo` |
| Player gets flung | Overlapping CanCollide parts, unanchored welds | Fix collisions, set `CanCollide=false` where decorative; use collision groups |
| Players walk through thin walls | Fast movement/low tick | Thicker walls; avoid `CanCollide=false` on structure; cap velocities |
| Monster passes through walls | Hull/precise collision wrong, or anchored/Transparency tricks | Check `CollisionFidelity`, `CanCollide` |
| Animation foot slide | Speed mismatch | Scale `AnimationTrack` speed with velocity |

## UI

| Symptom | Cause | Fix |
|---|---|---|
| UI missing on respawn | `ResetOnSpawn=true` | Set false for persistent GUIs |
| UI looks different per device | Offset sizing | Use scale + `UIAspectRatioConstraint`/`UIScale` |
| Buttons unclickable | Another full-screen frame on top/`Active` | Check ZIndex/DisplayOrder; `Active=false` on background frames |
| Mobile controls overlap | Manually placed in corners | Use `ContextActionService` buttons or respect safe area |

## Debug techniques

- `print(debug.traceback())` at suspicious points; `warn` with context (player, remote name).
- Run Studio **Start** with 2 players to test server/client separation; use **Server/Client view** toggle in the Explorer.
- Binary search: disable half the services; the template's bootstrap isolates failures with `pcall` per service.
- Attributes as live debug flags: `workspace:SetAttribute("DebugAI", true)`; read in code; visible in Properties.
- `RunService:IsStudio()` guards for debug-only visualizers (draw rays/paths with parts or `Highlight`/`Beam`).
