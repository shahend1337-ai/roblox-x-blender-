# Publishing and live operations

Contents: 1 Before publishing · 2 Experience settings · 3 Ratings and policy · 4 Publishing flow · 5 Open Cloud automation · 6 Versioning and rollouts · 7 Live ops · 8 Analytics · 9 Moderation and safety · 10 Release checklist

## 1. Before publishing

- Game runs from a clean start in Studio "Play" and in a published server (some APIs differ: DataStore, MarketplaceService, TeleportService).
- All animations/sounds/meshes are uploaded under the creator that owns the experience (user or group). Assets owned by someone else may fail in production.
- Remove debug: print spam, test commands, `Studio-only` shortcuts (`RunService:IsStudio()` guards).

## 2. Experience settings (Game Settings in Studio / Creator Hub)

- **Name/description/thumbnails/icon**: first impression drives click-through. Icon readable at small size; thumbnails show gameplay and the monster/hook.
- **Access**: Public, or Private while testing.
- **Max players**, **Server fill**, **Devices** (Computer/Phone/Tablet/Console/VR as supported), **Allow Third-party Sales/Teleports**, **Studio Access to API Services** (for DataStore in Studio testing).
- **Security**: `Allow HTTP Requests` only if used; keep API keys on the server and out of replicated storage.
- **Avatar**: R15/R6 setting matches your rigs.
- **Chat/voice**: set according to your audience and rating.

## 3. Ratings and policy

- Complete the **maturity/content questionnaire** truthfully (violence, fear/horror, etc.). Horror and monster games are normal on Roblox but must be rated correctly and avoid excessive gore, real-world violence, hate, sexual content, and similar prohibited material. Jumpscares need appropriate age rating and ideally a settings toggle for reduced intensity.
- Monetization policy: disclose odds for paid random items; follow rules for ads/paid access/limited items; no misleading store UI.
- Child-safety and privacy rules apply to all experiences; do not collect personal info.
- Re-read Roblox Community Standards and Terms when adding chat, UGC, trading, or real-money mechanics — policies change.

## 4. Publishing flow

1. File → **Publish to Roblox**; pick the experience/group.
2. Test in a **published private** server: DataStore, purchases, teleports.
3. Set the experience public when ready; keep `Studio Access to API` on only for dev.
4. For updates: publish → shutdown servers (all or gradually, depending on risk) in Creator Hub so players get the new version; consider "Update on next server start" for low-risk changes and graceful shutdown messaging.

## 5. Open Cloud automation

- `scripts/tools/upload_open_cloud.py`: uploads FBX/GLB as Model assets and generates `AssetIds.luau`. Requires an API key with asset read/write scope and the creator id. Keys are secrets: environment variables only, never committed.
- Other Open Cloud APIs of interest: Place publishing (`universes/.../places/.../versions`), DataStore/OrderedDataStore access for tooling, Messaging Service for cross-server admin events, Luau Execution (when available) for batch scripts. Check the docs for current endpoints and permissions.
- CI idea: on tag → validate Blender files (headless) → export → upload → regenerate `AssetIds.luau` → Rojo build → publish place. Keep each step individually runnable.
- Rojo: `rojo build -o game.rbxlx` for CI artifacts; `rojo upload` can publish with an API key.

## 6. Versioning and rollouts

- Source control (git): code + `.blend` (git-lfs) + exported assets + `manifest.json`. Don't commit API keys.
- Data schema version in code (`SCHEMA_VERSION`); migrations are forward-only and tested on a copy of old data.
- Feature flags: a server Attribute/DataStore flag (`Config.Flags`) enables features gradually or kills a broken one without republishing; poll with `MessagingService` or on a timer.
- Keep a rollback: Creator Hub keeps versions; know how to revert and notify.

## 7. Live ops

- Update cadence: small frequent updates beat rare large ones. Announce with an in-game news panel (server-driven from DataStore/HttpService/MessagingService).
- Events: limited-time modes use server clock (`os.time()`), data-driven definitions, safe fallbacks if an event config is missing.
- Economy tuning: log sinks/sources of currency; adjust via config, not code.
- Bug triage: capture client/server errors (`ScriptContext.Error`, `LogService.MessageOut`) with throttling to an analytics sink; group by message and place version.
- Handle server shutdown: `BindToClose` saves, show "server restarting, progress saved" via a remote.

## 8. Analytics

- Roblox Creator Hub Analytics (retention, session time, funnels via custom events through `AnalyticsService` where available).
- Define 5–8 events: `FirstJoin`, `TutorialComplete`, `Stage/LevelReached`, `Death(cause)`, `PurchasePrompted`, `PurchaseCompleted`, `Quit(sessionLength)`. Rate-limit and batch.
- Key metrics: D1/D7 retention, average session length, tutorial completion, death hot-spots, monetization conversion.

## 9. Moderation and safety

- Text: Roblox filters chat; for any player-generated text shown to others, filter with `TextService:FilterStringAsync`.
- Admin tools: server-side, allow-list of UserIds from a config only the server reads; log actions.
- Exploit response: server-side sanity checks (speed/teleport/range), kick + log; don't rely on client anti-cheat.
- Reporting & parental controls: keep age-appropriate defaults; horror intensity toggles.

## 10. Release checklist

- [ ] All remotes validated and rate-limited; security checklist in `luau-architecture.md` passes.
- [ ] Data: new-player and migration paths tested; BindToClose works.
- [ ] Purchases: ProcessReceipt idempotent, tested with test purchases.
- [ ] Assets uploaded under the correct owner; no `rbxassetid://0` left except intentional.
- [ ] Performance: low-end mobile test, MicroProfiler spot checks.
- [ ] Ratings questionnaire completed; description/thumbnails/icon ready.
- [ ] Analytics events firing; error reporting live.
- [ ] Rollback plan and hotfix path known.
- [ ] Private-server dry run with 3+ real clients.
