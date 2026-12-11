# Game systems cookbook

Contents: 1 Combat · 2 Abilities and cooldowns · 3 Inventory/items · 4 Monster and NPC AI · 5 Obby/checkpoints · 6 Tycoon · 7 Round-based loop · 8 Data saving · 9 Monetization · 10 UI patterns · 11 Camera/input/mobile · 12 Audio and VFX

Every system below: **server authority + validated remotes + data through DataService + cleanup via Janitor**.

## 1. Combat

Server-side hit resolution; client plays effects immediately for responsiveness.

- Melee: client sends `Attack` (no args or an aim direction). Server checks cooldown, picks targets with `workspace:GetPartBoundsInBox` / `GetPartBoundsInRadius` with `OverlapParams` (exclude the attacker), filters by team/alive/angle, applies damage **once per target per swing** (set of already-hit humanoids), then fires a cosmetic remote to nearby clients.
- Ranged hitscan: server raycasts from the character's head toward a client-sent *direction* (normalized, validated), ignoring the shooter. Optionally compare the client's claimed origin to the server's head position (max ~8 studs lag tolerance).
- Projectiles: server spawns a part (or simulates with a Heartbeat loop and raycast per step, FastCast-style) — never let the client own damaging projectiles.
- Damage: `humanoid:TakeDamage(n)` respects ForceFields; custom health systems use attributes (`Health`, `MaxHealth`) with a server-owned death function.
- Lag compensation (optional, advanced): store short position history per player (0.25 s); on hit, rewind targets by the attacker's ping. Only if fairness matters (PvP shooters).
- Anti-exploit: max attack rate (cooldown + rate limit), max reach (`AttackRange + slack`), line-of-sight for ranged, ignore dead attackers.

## 2. Abilities and cooldowns

```
AbilityDef = { id, cooldown, cost, castTime, range, effect(server) }
Server: cooldowns[player][id] = os.clock() + cooldown   -- never replicated as authority
Client: displays cooldown from a replicated *expected ready time*, purely visual
```
`UseAbility(slot, aim)` → validate slot int 1–4, aim finite unit-ish vector → look up the player's equipped ability from data → check cooldown/cost/alive → run effect → deduct cost → fire `AbilityUsed` to clients for VFX.

## 3. Inventory and items

- Item definitions are **static config** in `ReplicatedStorage.Shared.Config.Items` (id → name, icon, stack, rarity, type). Saved data stores only ids and counts: `Inventory = { [itemId] = count }` and `Equipped = { slot = itemId }`.
- Operations (`AddItem`, `RemoveItem`, `Equip`) live in `InventoryService`, mutate through `DataService.Update`, then replicate a snapshot/delta to the owner.
- Equip → tool: create/clone a `Tool` from `ServerStorage.Items[id]` into `Backpack`; never trust the client to say "I have item X".
- Tool animations: `Tool.Equipped` → server or client plays holding animation; swing handled via `Activated` + validated attack remote.
- Trades/gifts: two-phase commit on the server (both sides lock, both confirm, atomic swap), never client-driven.

## 4. Monster and NPC AI

Use `assets/rojo-template/src/server/Monsters/MonsterAI.luau`. Tuning guide:

| Goal | Knob |
|---|---|
| Scarier stalker | `FieldOfView` 90–140, `DetectRange` 40–60, long `LoseSightTime`, `Search` state is the tension |
| Fair-but-deadly | `AttackWindup` 0.5–0.8 s so players can react; `AttackCooldown` ≥ 1.5 s |
| Dumb brute | `FieldOfView` 360, short `LoseSightTime`, high damage |
| Fast hunter | `ChaseSpeed` just above player walk (16) e.g. 18–20; sprint/stamina lets players escape |
| Performance | `TickRate` 5–8; reuse one `Path` per monster; limit simultaneous chasers (e.g. 3) |

Patterns:
- **Sound-driven**: players' footsteps/doors fire a server-side `NoiseEvent(position, loudness)`; monsters in range set `_lastSeenPos` and go to `Search`.
- **Director/AI pacing** (horror): a server `Director` tracks tension, spawns/despawns monsters out of sight, forces breathers after attacks.
- **Safe zones**: tag parts `SafeZone`; `senseTarget` ignores players inside (check `GetPartBoundsInBox` or region membership).
- **Multiple monsters**: each has its own `Janitor`/AI; share a `PathfindingModifier`/costs via `PathfindingModifier` parts to steer around hazards.
- **Hit/attack contract**: monster server code calls `TakeDamage`; the *client effect* is triggered through `MonsterHit` remote (`HitFeedbackController`).
- **Jumpscare/kill**: see `rigging-animation.md` §9; server owns the kill and camera handoff.

Pathfinding caveats: `ComputeAsync` can fail on tiny gaps, moving platforms or when start is inside geometry → fallback to direct `MoveTo` (the template does). Use `PathfindingLink` for ladders/teleports and `PathfindingModifier` (`PassThrough`, `Label`) for doors and hazards. Doors: make them `CanCollide=false` when open and use a modifier so pathfinding treats closed doors as passable-with-cost if monsters can open them.

## 5. Obby and checkpoints

- Stage parts tagged `Checkpoint` with attribute `Stage` (number). `Touched` on server → if `Stage` > player's saved stage → update (via DataService) and set `player.RespawnLocation`.
- Kill bricks: tag `Kill`, server `Touched` with per-character debounce; or `Humanoid.Touched`-less approach: Heartbeat region check at low rate.
- Moving platforms: use `AlignPosition`/tweens on the server with `Anchored=true` and `TweenService` for deterministic paths; players ride via friction/weld on `Touched`, or unanchored with constraints.
- Skips/cosmetics via Developer Products: server grants stage `n+1` only after `ProcessReceipt`.

## 6. Tycoon

- Plot model per player (cloned from `ServerStorage.PlotTemplate`), claimed on join, released on leave.
- Buttons: tagged parts; `Touched` or `ProximityPrompt` → server checks owner == plot owner, cost ≤ coins, `Purchased[buttonId]` false → deduct (DataService.Update), unlock the building (parent from `ServerStorage` to plot), save.
- Income: server loop per plot (1 Hz): `coins += rate * multipliers`. Save `Purchased` set as dictionary `{ [id]=true }`, rebuild the plot from data on join.
- Offline earnings: store `LastSeen` os.time(), grant capped `min(elapsed, cap) * rate` on join.
- Avoid per-dropper physics parts at scale: pool/recycle with `Debris`-free janitor and cap count; consider purely numeric income with cosmetic droppers on the client.

## 7. Round-based loop

State machine on the server: `Intermission → Voting (optional) → Preparing → InRound → Results → Intermission`. Replicate `RoundState` and `TimeLeft` as Attributes on `ReplicatedStorage` or a folder; clients only render. Teleport players with `character:PivotTo(spawnCFrame)`; handle mid-round joins (spectate or next-round queue) and `Humanoid.Died` to remove players from the alive set. Rewards after results through DataService.

## 8. Data saving

Use `DataService` from the template. Practices:
- Template in `Config/DataTemplate.luau`; **add keys, don't rename**; renames/removals go through `DataService.Migrations[n]` and a `SCHEMA_VERSION` bump.
- Only store ids/numbers/strings/booleans/arrays/dicts. Dictionary keys must be strings (numeric keys turn into strings or break arrays).
- Budget: 4 MB per key; DataStore request budget scales with player count — don't save per-event, mark dirty and let autosave batch.
- Use `OrderedDataStore` for leaderboards (separate store keyed by userId, write on change at a low rate), read top N with `GetSortedAsync` and cache for 60 s.
- Studio needs "Enable Studio Access to API Services" or the template runs offline (nothing saved).
- Test the lock: join, close the tab abruptly, rejoin within seconds → load must wait/retry, not duplicate data.
- GDPR/deletion: `DataStore:RemoveAsync` for user data requests (`Players.PlayerRemoving` isn't enough).

## 9. Monetization

- **Game Passes** (one-time, permanent): `MarketplaceService:UserOwnsGamePassAsync`, cache ownership on join, listen to `PromptGamePassPurchaseFinished`.
- **Developer Products** (repeatable): implement `MarketplaceService.ProcessReceipt` once, in one script. It must be **idempotent**: record `receiptInfo.PurchaseId` in the player's data before granting, and return `Enum.ProductPurchaseDecision.PurchaseGranted` only after data is saved/committed; any error → `NotProcessedYet`.

```lua
MarketplaceService.ProcessReceipt = function(info)
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if not player then return Enum.ProductPurchaseDecision.NotProcessedYet end
	local data = DataService.Get(player)
	if not data then return Enum.ProductPurchaseDecision.NotProcessedYet end
	if data.Receipts[tostring(info.PurchaseId)] then return Enum.ProductPurchaseDecision.PurchaseGranted end
	local handler = Products[info.ProductId]
	if not handler then return Enum.ProductPurchaseDecision.NotProcessedYet end
	DataService.Update(player, function(d)
		d.Receipts[tostring(info.PurchaseId)] = true
		handler(player, d)
	end)
	return if DataService.SaveNow(player) then Enum.ProductPurchaseDecision.PurchaseGranted else Enum.ProductPurchaseDecision.NotProcessedYet
end
```
(Add `Receipts = {}` to the template; prune old ids periodically.)

- Subscriptions, private servers, avatar items: see Roblox docs for current APIs.
- **Rules to respect**: paid random items (loot boxes/gacha) must disclose odds per Roblox policy; no pay-for-real-money-gambling mechanics; don't make progression impossible without paying to the point of exploitation of minors. Check the current Roblox Terms/Community Standards when designing a store.
- UX: show the price in Robux on the button, confirm with `PromptProductPurchase`, never grant on prompt open — only in `ProcessReceipt`.

## 10. UI patterns

- Build UI in code or with prefab ScreenGuis cloned from `ReplicatedStorage.UI`; one controller per screen with `Open/Close`, a `Janitor`, and `Visible` toggles rather than constant creation/destruction.
- Mobile first: `UIScale` anchored to a design resolution, `AutomaticSize` + `UIListLayout/UIGridLayout`, safe area via `GuiService:GetGuiInset()`/`IgnoreGuiInset` thoughtfully, buttons ≥ 44×44 px.
- State flows one way: server → remote/attribute → controller → UI.
- Tween with `TweenService`; avoid per-frame label updates.
- Use `ContextActionService` for bindings and mobile touch buttons: `ContextActionService:BindAction(name, fn, true, Enum.KeyCode.E, Enum.KeyCode.ButtonX)`.
- Accessibility: contrast, text size ≥ 16 on mobile, don't encode meaning in color only.

## 11. Camera, input, mobile

- Camera effects via `Humanoid.CameraOffset` for shakes (non-fighting) or `Camera.CameraType = Scriptable` for cutscenes with tween + restore in a `finally`-style guard.
- Input: `UserInputService.InputBegan` with `gameProcessedEvent` check; support gamepad (thumbstick deadzones) and touch (`TouchTap`, virtual buttons).
- Sprint/stamina: server-authoritative speed (`WalkSpeed` set by server, stamina is server number); client only requests `SetSprint(bool)`.

## 12. Audio and VFX

- Spatial sounds parented to parts (`RollOffMaxDistance`), `SoundGroup` for music/SFX volume sliders (stored in data `Settings`).
- Preload with `ContentProvider:PreloadAsync` behind a loading screen for critical assets.
- Particles: cap `Rate`, `Lifetime`; pool and reuse emitters (`:Emit(n)`) instead of cloning. Disable effects at distance on mobile (`QualityLevel`).
