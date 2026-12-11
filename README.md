<p align="center">
  <img src="assets/banner.svg" alt="Roblox × Blender Pro — AI-Assisted Game Development Toolkit" width="100%">
</p>

# Roblox X Blender Pro

**Roblox × Blender — AI-assisted game development toolkit for Roblox Studio.**

Roblox X Blender Pro is a Blender-to-Roblox workflow and AI agent skill hosted on GitHub. It combines Python tools for 3D mesh and rig validation, FBX/GLB export, Roblox Open Cloud asset uploads, and a Rojo/Luau game template for AI-assisted game development. The repository includes source code, documentation, tests, and a downloadable ZIP package.

## Core Features

| Module | Purpose |
|---|---|
| Mesh Validator | Validate 3D geometry before export |
| Rig Validator | Validate character rigs |
| FBX / GLB Exporter | Streamline asset export |
| Open Cloud Uploader | Integrate Roblox asset uploading |
| Rojo + Luau | Structured game development workflow |
| AI Agent Skill | Guide compatible AI development agents |

## Workflow

Blender → Validation → Export → Roblox Studio → Game Development → Testing

## Quick Start

Read the [Setup Guide](SETUP_GUIDE.md) for installation, Blender export, Rojo setup and offline checks. See the [Changelog](CHANGELOG.md) for the planned initial alpha release.

## Downloads

- [AI Agent Skill](SKILL.md)
- [Development Toolkit](https://github.com/shahend1337-ai/roblox-x-blender-/blob/main/roblox-blender-pro-github.zip)

## Repository Structure

| Path | Contents |
|---|---|
| [SKILL.md](SKILL.md) | AI agent instructions |
| [references/](references/) | Game design, Blender pipeline, rigging, Luau and QA guides |
| [scripts/blender/](scripts/blender/) | Blender validation and export scripts |
| [scripts/tools/](scripts/tools/) | Open Cloud upload and development utilities |
| [scripts/tests/](scripts/tests/) | Included test scripts |
| [assets/rojo-template/](assets/rojo-template/) | Rojo project template with Luau modules |
| [docs/](docs/) | Original package documentation |

The original ZIP is retained for convenience. The source files above are extracted from that package. Tests are included, but their execution has not been verified here.

## Roadmap

- [x] Initial installation documentation
- [ ] Automated validation tests
- [ ] Character and environment examples
- [ ] Performance benchmarks
- [ ] Example Roblox experience
- [ ] Versioned releases
- [ ] Expanded AI agent compatibility

## Contributing

Feature requests, bug reports, and contributions are welcome.

## Disclaimer

This is an independent project and is not affiliated with Roblox Corporation or the Blender Foundation.
