# Rojo template (roblox-blender-pro)

Copy this folder to start a project. Then:

```
rojo serve                 # in this folder; Studio -> Rojo plugin -> Connect
rojo build -o game.rbxlx   # offline build
```

| Path | Becomes | What |
|---|---|---|
| `src/shared/Lib` | `ReplicatedStorage.Shared.Lib` | Signal, Janitor, RateLimiter, Net (validated remotes), AnimationUtil |
| `src/shared/Config` | `ReplicatedStorage.Shared.Config` | `DataTemplate` (save schema) - put balance/item tables here |
| `src/server` | `ServerScriptService.Server` | bootstrap `init.server.luau` -> runs `Services/*` (Init, then Start) |
| `src/server/Services` | | `DataService`, `MonsterService`, `InteractService` |
| `src/server/Monsters` | | `MonsterAI` (state machine + pathfinding + sensing) |
| `src/server/Config/Monsters.luau` | | per-monster tuning + animation ids |
| `src/client` | `StarterPlayerScripts.Client` | bootstrap `init.client.luau` -> runs `Controllers/*` |
| `src/client/Controllers` | | `HitFeedbackController` (camera kick + vignette) |

## First run in Studio

1. Game Settings -> Security -> enable **Studio Access to API Services** (otherwise DataService runs offline and says so).
2. Put a monster Model with a `Humanoid` and `PrimaryPart` in `ServerStorage.Monsters` named `Shambler`, or place one in Workspace, add CollectionService tag `Monster` and attribute `MonsterType = "Shambler"`.
3. Fill animation ids in `src/server/Config/Monsters.luau` (placeholders `rbxassetid://0` are skipped safely).
4. Tag interactable parts `Interactable`; a client sends `Net.FireServer("Interact", part)`.

## Type-check without Studio

```
LUAU_DEFS=/path/to/globalTypes.d.luau scripts/tools/check_luau.sh      # from the skill root
```

## Adding a feature

New service = new ModuleScript in `src/server/Services` returning `{ Init = ..., Start = ... }`. New remote = add a row to your contract table, then `Net.OnServerEvent` with `validate` and `rate`. Mutate saved data only through `DataService.Update`.
