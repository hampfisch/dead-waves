# Dead Meridian (working title)

Single-level desert zombie sniper FPS for macOS. Godot 4.7.2, GDScript. The full brief is `docs/brief.md`.
**The user owns design, look and feel. Ask before changing anything in the brief's "Game design".**
Claude owns technical decisions. Stop after each milestone and say what to playtest.

## Commands
Godot: `~/Applications/Godot.app`. Blender 5.2: `~/Applications/Blender.app`. No Homebrew, no `timeout`.
- Play: `tools/run.sh 3600`
- Unit tests: `tools/run.sh 30 --headless -s tests/run_tests.gd`
- In-game tests (need a screen): `tools/run.sh 60 --windowed --resolution 1280x800 -- --window --playtest`
  (real menu and input path) or `--selftest` (bullets at every target, map border)
- Speed at MacBook Air resolution: same, with `--preset=low|medium|high --bench=20`; `--ablate` prices each feature
- Screenshots: same, with `--shots=/absolute/folder`
- Rebuild terrain and scatter: `tools/build_world.sh`. Export app and zip: `tools/export.sh`
- After adding textures: `python3 tools/fix_imports.py`, then `tools/run.sh 300 --headless --import`
- Never run two graphics benchmarks at once; they share the GPU.

## Layout
`data/` balance numbers. `game/` logic. `assets/` swappable models, textures, sounds. `ui/` screens.
`world/` terrain, shaders, level. `tools/` offline bakes. `assets_src/` raw downloads (not in git; `tools/fetch_assets.py`).

## Rules
- Target: 60 fps on a base M1 MacBook Air (8 GB, no fan) with 60 zombies after 20 minutes. This dev Mac is an
  M1 Pro with about twice the GPU: aim for about 6-7 ms per frame here. Only a real Air proves the target.
- No loading, shader compiling or avoidable allocation during play. New effects go in pools and in `Game.warm_up`.
- Every balance number goes in `data/*.cfg` with a plain comment.
- Bullets are simulated and swept, never hitscan. Never show a predicted impact point.
- HUD stays minimal. The 3D view is a capped SubViewport; HUD and scope reticle draw at native resolution.
- Rifle model scenes need only nodes named Bolt, Magazine and Muzzle.
- List every outside asset in `CREDITS.md`.

## Traps already hit
- Textures default to uncompressed without mipmaps when imported headless: tripled ground cost.
- Headless runs drop MultiMesh positions and skip shader baking. Use a windowed run for both.
- Texture-reading full-screen effects hide transparent things drawn before them; heat shimmer draws first.
- 4.8 was skipped for reported Metal slowdowns (godot issues 126382, 126383). GPU timers read 0 on Metal;
  use `--ablate`, or `--rendering-driver vulkan --gpu-profile`.

## Agreed design additions
- Dust trails behind distant moving zombies, so they can be spotted at 450 m (approved 27 Dec 2026).

## Status
Milestone 1 (shooting range) built. Next: user playtest and Air speed test, then milestone 2 (one zombie).
