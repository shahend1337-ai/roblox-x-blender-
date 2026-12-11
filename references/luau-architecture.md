# Luau architecture

Contents: 1 Layout and lifecycle · 2 Remote contract · 3 Requires without cycles · 4 Typing patterns · 5 State ownership · 6 Events vs polling · 7 Cleanup · 8 Security checklist · 9 Anti-patterns · 10 Tooling

## 1. Layout and lifecycle

Rojo layout (see SKILL.md). Every feature is a **Service** (server) or **Controller** (client): a ModuleScript returning a table with optional `Init()` and `Start()`.

- `Init()` — wire dependencies, create remotes' handlers' state, no yielding, no cross-service calls that need the other to be started.
- `Start()` — begin work: connect events, load data, spawn loops. Each runs in its own thread so one blocked service doesn't stall the rest.
- Optional `Order = n` (lower first) when an `Init` depends on another's `Init`.
- Cross-service calls go through `require(script.Parent.OtherService)` inside functions, or via `Signal`s the other service exposes. Don't call another service from the top level of a module.

The template bootstraps (`init.server.luau`, `init.client.luau`) implement this in ~60 lines each; copy them.

## 2. Remote contract

Write the contract **before** the code, as a table the user can review:

| Remote | Dir | Args | Validation (shape) | Authorization (server decides) | Rate |
|---|---|---|---|---|---|
| `Interact` | C→S | `target: BasePart` | is BasePart, has tag | distance ≤ 14, alive | 4 burst, 2/s |
| `UseAbility` | C→S | `slot: integer 1–4`, `aim: Vector3` | integer in range, finite vector | cooldown, owns ability, enough mana | 6 burst, 3/s |
| `MonsterHit` | S→C | `model: Model` | — | — | — |

Rules:
- Name remotes by intent (`UseAbility`), not mechanism. One remote per action; avoid one giant `RemoteEvent` with a string "command" switch.
- Client → server messages are **requests**. The server computes results (damage, price, position) from its own state. Never accept results, prices, damage, positions-as-truth from the client.
- Server → client messages carry only what the client needs to render.
- `RemoteFunction` invoked **from the server to a client** can hang forever (client never returns). Don't. Use two `RemoteEvent`s or have the client fire back.
- `InvokeServer` from client: add a timeout pattern (spawn + `os.clock` guard) if the UI blocks on it.
- Use `Net.OnServerEvent` (rate limit + validators). `Net.Check.number` rejects NaN/inf — exploiters send them to corrupt physics or break comparisons.

## 3. Requires without cycles

- Dependency direction: `Config` ← `Lib` ← `Services/Controllers`. Config is pure data; Lib has no game knowledge; services may require Lib, Config and (lazily) each other.
- A cycle (`A` requires `B` requires `A`) errors at runtime. Break it by moving the shared piece into a third module, passing a callback/Signal, or requiring lazily inside the function that needs it.
- Use paths with services as anchors: `require(ReplicatedStorage.Shared.Lib.Signal)`. Relative `script.Parent` for siblings.

## 4. Typing patterns

```lua
--!strict
export type Item = { id: string, name: string, stackSize: number, rarity: "Common" | "Rare" | "Epic" }

local Items: { [string]: Item } = { ... }
```

- `export type` at the top of the module; consumers use `Module.Type`.
- Class pattern used in the template: `Class.__index = Class`, constructor returns an **interface type** (`(self :: any) :: IFace`), methods take `self: any` internally. It keeps the public type clean and avoids Luau's metatable-typing friction.
- Narrow with `typeof`, `:IsA`, `if x then`. Cast with `::` only at API boundaries (e.g. `WaitForChild(...) :: Part`).
- Union string literals for states: `type State = "Idle" | "Chase"`.
- For remote args (type `any` from the network) validate then cast.
- Optional chaining: Luau has no `?.`; use `local hum = char and char:FindFirstChildOfClass("Humanoid")`.
- `if expr then a else b` is an expression; string interpolation uses backticks: `` `Hello {name}` ``.

## 5. State ownership

One owner per piece of state. Examples: `DataService` owns saved data; `InventoryService` mutates `data.Inventory` only through `DataService.Update`; UI reads replicated copies (Attributes, ValueObjects, or a `StateChanged` remote) and never writes.

Replicating state to clients:
- Small scalar per-player/per-instance state: **Attributes** (`SetAttribute`, `GetAttributeChangedSignal`). Cheap and automatic.
- Structured/big state: a remote with a snapshot on join + deltas after.
- Don't replicate server-only values (cooldown timestamps, drop tables, hidden loot).

## 6. Events vs polling

- Prefer: `Humanoid.Died`, `Players.PlayerAdded/Removing`, `Instance.AttributeChanged`, `CollectionService:GetInstanceAddedSignal(tag)` + existing-instances loop, `Touched`/`TouchEnded`, `ProximityPrompt.Triggered`, `RunService.Heartbeat` only for continuous simulation.
- Polling loops: throttle with `task.wait(interval)`; AI at 5–10 Hz; UI refresh on change, not per frame.
- `RenderStepped` is client-only and blocks the frame — keep bodies tiny; use `BindToRenderStep` with a priority for camera work.
- `Touched` fires many times per contact: debounce per (part, character).

## 7. Cleanup

- `Janitor` per owner (player session, monster, UI screen). `janitor:Give(connection)`, `Give(instance)`, `Give(function)`.
- Character-scoped logic: create a janitor on `CharacterAdded`, destroy it on `Humanoid.Died`/`CharacterRemoving`.
- Players leaving: destroy their janitor in `PlayerRemoving` (after saving data).
- Tables keyed by Player/Instance leak: remove entries in `PlayerRemoving` / `Destroying`, or use weak tables (`setmetatable({}, { __mode = "k" })`).

## 8. Security checklist (review every PR/system against it)

- [ ] No client-provided number/string used without range/length checks (and NaN checks).
- [ ] No client-provided Instance trusted for ownership/permission — re-derive it server-side (is it where it should be? is the player near it? does it have the tag?).
- [ ] Cooldowns, costs, and cooldown timestamps live on the server.
- [ ] Rate limiting on every remote that causes server work.
- [ ] No `loadstring`, no `require(assetId)` of unknown modules, no `HttpService` calls with secrets in client-visible code.
- [ ] Secrets/config for balance live in `ServerStorage`/`ServerScriptService`; client gets only what it displays.
- [ ] `ProcessReceipt` is idempotent and returns `NotProcessedYet` on any failure.
- [ ] Teleport/`SetPrimaryPartCFrame` of players only by the server; clients never set their own position as truth (movement exploit surface is mitigated by server-side distance/speed checks on privileged actions).
- [ ] Network ownership of dangerous/NPC parts set to server (`SetNetworkOwner(nil)`).
- [ ] No sensitive `RemoteFunction` that the server calls on the client.

## 9. Anti-patterns

| Don't | Do |
|---|---|
| `wait()`, `spawn()`, `delay()` | `task.wait`, `task.spawn`, `task.delay` |
| `while true do wait() ... end` for state | event or throttled `task.wait` loop with cancel |
| `SetAsync` for player data | `UpdateAsync` through `DataService` |
| `Instance.new("Part", parent)` | set properties then `.Parent = parent` last |
| Scripts inside every part | one script + `CollectionService` tags |
| Tracking by instance name (`workspace.Door1`) | tags + attributes |
| Client decides damage / currency | client requests, server computes |
| Global `_G`/`shared` state | module-owned state with an API |
| Huge `RemoteEvent` with a command string | one remote per intent |
| `FindPartOnRay*`, `BodyVelocity`, `Debris` for everything | `workspace:Raycast`, `LinearVelocity`, `Janitor`/`task.delay` |
| Reparenting `Humanoid` parts mid-physics | Use `PivotTo`, `WeldConstraint`, joints |

## 10. Tooling

- **Rojo** syncs the filesystem to Studio (`rojo serve`, then Studio plugin → Connect). Real `rojo sourcemap` output feeds luau-lsp.
- **luau-lsp** (VS Code extension, or `luau-lsp analyze` in CI) with Roblox global types. `scripts/tools/gen_sourcemap.py` is a stand-in for `rojo sourcemap` when Rojo isn't installed.
- **StyLua** formatting (tabs, 120 columns matches the template), **Selene** optional linter.
- **TestEZ/Jest-Lua** for pure logic modules; keep logic in plain functions so it tests without Instances (the template's `scripts/tests` shows the offline approach with the `luau` CLI).
- Studio MCP/Plugins: if connected in the session, use them for inspection (Explorer tree, properties) but keep source of truth in files.
