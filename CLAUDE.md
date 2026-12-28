# Dead Meridian (working title)

Single-level desert zombie sniper FPS for macOS. Godot 4.7.2, GDScript. The full brief is `docs/brief.md`.
**The user owns design, look and feel. Ask before changing anything in the brief's "Game design".**
Claude owns technical decisions. Stop after each milestone and say what to playtest.

## Commands
Godot: `~/Applications/Godot.app`. Blender 5.2: `~/Applications/Blender.app`. No Homebrew, no `timeout`.
- Play: `tools/run.sh 3600`. With any further argument `run.sh` mutes the game: **the user wants test runs silent.**
  When testing the exported app directly, pass `--audio-driver Dummy` before the `--`.
- Unit tests: `tools/run.sh 30 --headless -s tests/run_tests.gd`
- In-game tests (need a screen): `tools/run.sh 60 --windowed --resolution 1280x800 -- --window --playtest`
  (real menu and input path, death, restart), `--selftest` (headshots at 100-450 m in three winds, map border),
  `--zombietest` (every body part, paths around rocks, pooling), `--wavetest` (a bot plays waves 1, 2, 3, 6, 11, 16 at
  10x speed, 75 s), `--guntest` (60 Uzi reloads mid-wave), `--trialtest=/folder` (every box gun: size, rate, reload, sound level, pictures),
  `--boxtest=/folder` (money and the gun box through real keys), `--trialspeed`. `tools/balance.sh`: pretend players of three skill levels, no window; `--shops` lets them buy. One window at a time: two starve each other.
- Speed at MacBook Air resolution: same, with `--preset=low|medium|high --bench=20`; `--ablate` prices each feature,
  `--crowd` is the worst case with 60 zombies on screen, `--zombies=N` sets the crowd for `--bench`
- Screenshots: same, with `--shots=/absolute/folder` `--zombieshots=`, `--waveshots=`, `--typeshots=` or `--worldshots=`
- Rebuild terrain and scatter: `tools/build_world.sh`. Export app and zip: `tools/export.sh`
- Rebuild the stand-in wrecks: Blender `-P tools/make_standin_wrecks.py`, then `tools/build_world.sh`. Icon: `-P tools/make_icon.py`
- Rebuild the stand-in zombie: Blender `-P tools/make_standin_zombie.py`; stand-in guns: `python3 tools/make_standin_models.py`
- After adding textures: `python3 tools/fix_imports.py`, then `tools/run.sh 300 --headless --import`
- Never run two graphics benchmarks at once; they share the GPU.

## Layout
`data/` balance numbers. `game/` logic. `assets/` swappable models, textures, sounds. `ui/` screens.
`world/` terrain, shaders, level. `tools/` offline bakes. `assets_src/` raw downloads (not in git; `tools/fetch_assets.py`).

## Rules
- Target: 60 fps on a base M1 MacBook Air (8 GB, no fan) with 60 zombies after 20 minutes. This dev Mac is an
  M1 Pro with about twice the GPU: aim for about 6-7 ms per frame here. Only a real Air proves the target.
- No loading, shader compiling or avoidable allocation during play. New effects go in pools and in `Game.warm_up`.
- **The user plays on this Mac.** Never move or edit `best.cfg`, `settings.cfg` or `controls.cfg` in the game's user folder
  (`~/Library/Application Support/Godot/app_userdata/Dead Meridian`). For a clean first start, copy them out and back.
- Every balance number goes in `data/*.cfg` with a plain comment.
- Bullets are simulated and swept, never hitscan. Never show a predicted impact point.
- HUD stays minimal. The 3D view is a capped SubViewport; HUD and scope reticle draw at native resolution.
- Rifle model scenes need only nodes named Bolt, Magazine and Muzzle.
- Zombies have no physics bodies. `Horde` ticks them all; bullets are swept against capsules on the animated bones.
- Severed parts are folded away by the shader from a bit mask, using part numbers `tools/cut_zombie.py` writes to UV2.
- A new zombie model needs a run through `cut_zombie.py` and a `.cfg` beside it naming bones and clips. No code.
- Blood and dust: one shared emitter each, fed with `emit_particle`. Never one emitter per zombie.
- Path searches stay on the worker thread (one took 17 ms).
- `game/waves/`: `WavePlan` and `Score` are pure rules with unit tests; `WaveLoop` runs them; `Crates` is a fixed pool.
- Wrecks, tyres, barrels and barriers are placed by `bake_terrain.py`; things under `MetalBody` ring when shot.
- Scoped, `Game.focus_shadows` spends one sun-shadow split on the distance looked at. That is what keeps shadows sharp.
- Players rebind keys in `user://controls.cfg`, copied from `data/controls.cfg` on first launch.
- A new zombie type needs a section in `zombies.cfg`, a line in `[types]` of `waves.cfg` and points in `score.cfg`.
- Zombies start only where `Horde.hidden` or `unseen` says so. Debug keys set `WaveLoop.tested`: no records that run.
- **User rule: a stuck zombie must never hold up a wave.** `WaveLoop._free_stuck` respawns it nearer once, then it dies.
- `--window` marks a test run: it ignores the real mouse and keyboard, never captures the pointer. Always pass it.
- Test runs keep records in `user://test_best.cfg`, never `best.cfg`.
- List every outside asset in `CREDITS.md`.

- Money: `Wallet` (pure rules) and `data/economy.cfg`, built on the user's $5 a hit, $50 a kill and $100 a headshot (all in). `GunBox` sells a random gun
  (E) and ammo for the gun in hand (F). At most three guns, keys 1-3; a fourth trades out the one in hand (user rule). One run only.
- Box guns: numbers in `data/box_guns.cfg` over `rifle.cfg`; `BoxGuns.build` fits the models. The one `Rifle` node holds each carried gun
  in turn (`hold`); `Weapons.guns` is the list. Start gun: `economy.cfg` `[start] gun` (M40, Claude's choice). Crates feed the gun in hand.
- The first rifle and the pistol are out of the game for now (user, 27 Dec 2026); their files stay. `BoxGuns.HANDS` turns hands back on.
- The BAR's own sights are cut from our copy by `tools/clear_bar_sight.py`; `BoxGuns._open_sight` fits a ring and post.
- Keys G (gun), M (money), 0 (ammo) work only in test runs or with `-- --cheats`: the user pressed them by accident and thought the box was free.
- The gloved hands (now off) come from the gun session's code: `node tools/export_gun_hands.mjs FOLDER`.
- The Uzi and Barrett sounds must stay credited in the menu (CC BY-SA, CC BY).

## Traps already hit
- Imported glTF materials may ignore vertex colours (guns turned white): set `vertex_color_use_as_albedo`, not sRGB.
- Losing window focus releases held buttons and opens the pause menu; test windows skip the pause.
- Textures default to uncompressed without mipmaps when imported headless: tripled ground cost.
- Headless runs drop MultiMesh positions and skip shader baking. Use a windowed run for both.
- Texture-reading full-screen effects hide transparent things drawn before them; heat shimmer draws first.
- 4.8 was skipped for reported Metal slowdowns (godot issues 126382, 126383). GPU timers read 0 on Metal;
  use `--ablate`, or `--rendering-driver vulkan --gpu-profile`.

- Imported vertex colours arrive display-encoded; the zombie shader decodes them.
- A pooled body can be reused in the frame it sinks: `Horde.spawn` must take it off `_dead`, or the new zombie sinks too.
- Exports sometimes bake an empty Metal shader; `export.sh` checks the log and builds again.
- `emit_particle` colours are ignored by ParticleProcessMaterial; tint the mesh material.
- `duplicate()` re-reads an instanced file unless `scene_file_path` is cleared.

## Agreed design additions
- **No tank zombies** (user, 27 Dec 2026), so no helmet or armour rules. Roster: shambler, crawler, runner.
- Money and a random-gun box (user, 27 Dec 2026). Claude chose: $500 first spin, +$100 each, ammo $250-600, red marker smoke.
- Dust trails behind distant moving zombies, so they can be spotted at 450 m (approved 27 Dec 2026).

## Status
Milestones 1 to 6 built (27 Dec 2026), on a stand-in zombie and wrecks; five guns are in. The user approved the range (M1);
milestones 2 to 6 await their playtest. 20-minute run on this Mac: 112-126 fps, no slowdown. Next: hands, real zombie models, 20-minute test on a real Air.
The name "Dead Meridian" and the icon (`tools/make_icon.py`) are proposals; the user has not confirmed them.
Balance bot with shopping: beginner dies around wave 4-6, decent shot 6-11, expert 14-15 (no pistol).
Poly Haven has a CC0 scanned `bolt_action_rifle_7_62` and `service_pistol` that could replace the stand-in guns.
