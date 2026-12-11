# roblox-blender-pro

Claude skill for building complete Roblox Studio games: Luau architecture, Blender → Roblox asset pipeline, rigs/animation, gameplay systems, data saving, performance, publishing.

## Contents

| Path | What |
|---|---|
| `SKILL.md` | Skill entry point (triggers, phases, rules, Blender→Roblox contract) |
| `references/` | 8 deep-dive docs (pipeline, rigging, architecture, systems, perf/QA, publishing, design, troubleshooting) |
| `scripts/blender/` | `validate_for_roblox.py`, `export_for_roblox.py` (Blender 3.6 / 4.x) |
| `scripts/tools/` | Open Cloud uploader, type-check script, sourcemap generator |
| `scripts/tests/` | Offline tests (Luau libs, uploader mock) |
| `assets/rojo-template/` | Working Rojo project (services, MonsterAI, DataService, Net, ...) |

## Install as a Claude skill

Zip the `roblox-blender-pro/` folder contents as `roblox-blender-pro.skill` (a zip) and upload it under Settings → Skills, or place the folder in your Claude Code skills directory.

## Checks

```
PATH=/path/to/luau:$PATH scripts/tests/run_tests.sh
python3 scripts/tests/test_upload_mock.py
LUAU_DEFS=/path/to/globalTypes.d.luau scripts/tools/check_luau.sh
```

Status: type-checked and logic-tested offline; not yet verified inside Roblox Studio or a live Blender run.
