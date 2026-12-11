# Setup Guide — Roblox X Blender Pro

## Requirements

- Blender 3.6 or 4.x for the supplied Blender scripts.
- Roblox Studio and Rojo for the game template.
- Python 3 for development utilities.
- A compatible Claude Skills client or Claude Code for the agent instructions.
- Luau CLI and Bash for offline Luau tests.

## Get the toolkit

Clone this repository or download [the original ZIP package](roblox-blender-pro-github.zip).

```bash
git clone https://github.com/shahend1337-ai/roblox-x-blender-.git
cd roblox-x-blender-
```

## Claude Skill

Extract the original ZIP. Copy its `roblox-blender-pro` folder into your Claude Code skills directory (for example, `.claude/skills/roblox-blender-pro/` in your project). Confirm that `SKILL.md`, `references/`, `scripts/` and `assets/` are present.

For a compatible Claude client accepting uploaded skills, package the skill folder contents into a ZIP skill and upload it through the client's Skills settings. Availability depends on the client.

## Blender to Roblox

Read the [Blender-to-Roblox pipeline](references/blender-to-roblox.md) and [rigging guide](references/rigging-animation.md). The Blender scripts are in [scripts/blender/](scripts/blender/). Test asset scale, geometry, rigging and animation in Studio after export.

## Rojo game template

Copy [assets/rojo-template/](assets/rojo-template/) to a new game project. From that directory, run:

```bash
rojo serve
```

Connect using the Rojo plugin in Roblox Studio. Alternatively, build a place with `rojo build -o game.rbxlx`. Follow the [template setup instructions](assets/rojo-template/README.md) for monster models, animation IDs, and interactable objects.

## Offline checks

From the toolkit root:

```bash
python3 scripts/tests/test_upload_mock.py
bash scripts/tests/run_tests.sh
LUAU_DEFS=/path/to/globalTypes.d.luau bash scripts/tools/check_luau.sh
```

Keep API credentials private; use a dedicated test experience and minimal permissions when testing uploads or data persistence.

## Validation status

The original package reports offline type-checking and logic tests. Live Blender execution and Roblox Studio integration have not been independently verified here. See [troubleshooting](references/troubleshooting.md) and [performance/QA](references/performance-qa.md).
