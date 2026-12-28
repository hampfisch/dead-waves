# Build: desert zombie sniper FPS for Mac

Build a single-level, single-player 3D first-person shooter for my MacBook Air (Apple Silicon). It should look hyper-realistic and still run smoothly on that machine. The player starts on a hilltop in the desert with a military sniper rifle while zombies run at them in endless, growing waves.

**Roles:** You own every technical decision. I own design, look and feel. If you need to change something in "Game design", ask me first. Anything marked *(tunable)* is a starting guess you can adjust during balancing; tell me what you changed.

## Game design

### Level
- One desert map, about 1 km across, in harsh daylight: bleached sky, hard shadows, heat haze in the distance.
- The player spawns on top of a hill with clear sightlines, and can walk anywhere on the map.
- An abandoned highway full of wrecked cars runs through the desert toward the hill. The wrecks are cover, range references and scavenging spots.
- Block the map edge with steep dunes, not an invisible wall.

### Player
- Walk, sprint, jump, crouch, go prone. Crouch and prone steady the aim.
- Health regenerates after about 5 seconds without being hit *(tunable)*. Low health shows as a red screen edge, not a health bar.
- Mouse and keyboard: WASD, Shift sprint, Space jump, C crouch, Z prone, right mouse aim, left mouse fire, R reload, E pick up, 1/2 or scroll wheel swap weapons, Esc pause. While scoped, Shift holds breath and the scroll wheel changes zoom. Everything rebindable in config.

### Sniper rifle
- A bolt-action modeled loosely on the Mk 22, the US Army's modern sniper rifle. No real brand names or markings.
- 10-round magazine, a bolt cycle after each shot, heavy recoil, a loud echoing report.
- Variable-zoom scope with mil markings on the reticle.
- Full ballistics: bullets are simulated projectiles with travel time, gravity drop, air drag and wind drift. No hitscan.
- Scope sway, reduced by holding breath (limited), crouching or going prone.
- While scoped, show distance to the target under the crosshair and wind speed and direction. Never show a predicted impact point.
- Wind changes gradually, never suddenly in the middle of a shot.
- Drop and wind must visibly matter at the game's real engagement distances (roughly 100-450 m). Exaggerate the physics with a multiplier if realistic values feel like nothing.

### Pistol
- Sidearm for close range. Weak, quick to draw, magazine reloads, unlimited reserve ammo so the player is never stuck with nothing to shoot.

### Ammo
- Rifle ammo is limited. Start with 40 rounds *(tunable)*.
- Refill by scavenging crates around the map, mostly along the highway, so the player has to leave the hill.
- Crates restock in different spots each wave. Always place enough that a decent shot can clear the wave.

### Zombies
All zombies pursue the player and attack in melee. A headshot kills everything except a helmeted tank.

| Type | First wave *(tunable)* | Behavior |
|---|---|---|
| Shambler | 1 | Slow, comes in groups |
| Crawler | 3 | Low profile, hard to spot and hit |
| Runner | 5 | Fast, weak, moving-target practice |
| Tank | 8 | Big, slow, armored. Helmet takes one hit to knock off; body armor absorbs several |

- **Dismemberment:** heads burst and arms and legs come off where they are hit. Losing a leg turns a zombie into a crawler. Losing an arm weakens its attacks. Blood sprays and leaves decals.
- Set spawn distances per type so shamblers don't take minutes to arrive. Spawn out of sight, behind dunes or wrecks.

### Waves
- Endless. Each wave has more zombies than the last. The run ends when the player dies.
- 15-second countdown between waves *(tunable)*.
- Directions open up over time *(tunable)*: highway only at first, a second side from wave 6, a third from wave 11, all around from wave 16.
- If a few stragglers are left, make sure they reach the player so a wave never stalls.

### Score
- Points per kill, with bonuses for headshots and long distance. Tougher types are worth more.
- Show score between waves and on the death screen, not during combat.
- Save best score and highest wave locally.

### HUD
- Bare minimum: "WAVE 1", "WAVE 2" and so on, always at the bottom center of the screen, plus current ammo.
- The scope's distance and wind readout appears only while scoped. The countdown appears only between waves.
- A small hit marker and hit sound on every hit, with a distinct version for headshots.

### Look
- Hyper-realistic, as close to photoreal as a MacBook Air can hold at the frame rate below. No stylized or retro effects.
- Photo-scanned materials for sand, rock, asphalt, rusted metal, cloth and skin. Physically based lighting.
- Harsh desert sun with crisp shadows, realistic sky, distance haze, heat shimmer, blowing dust, filmic color.
- Put the most detail where the player looks: the rifle, hands and scope are always on screen, and zombies are seen up close through the scope.
- Zombies need realistic models, torn clothing, wounds, and motion-captured-style animation. Vary bodies, clothes and walk cycles so a crowd doesn't look cloned.
- Zombies must be readable at 450 m, scoped and unscoped.
- Clean, simple font for all text.

### Sound
- Ambient only, no music: wind, distant groans, footsteps in sand, gunshots echoing across the desert.
- Zombie sounds are positional so the player can hear one coming from behind.

### Screens
- Title, pause, settings (mouse sensitivity, scoped sensitivity, volume, fullscreen), death screen with wave, score, bests and restart. Keep them plain; I'll design them later.

## Technical direction

- Recommended: latest stable **Godot 4** with GDScript. Its scenes and scripts are plain text, it runs from the command line, and it exports a native Mac app. If you think something else is clearly better, tell me why before you start.
- **Performance target:** 60 fps on a base M1 MacBook Air (8 GB memory) with 60 zombies alive. It has no fan and slows down as it heats up, so the target must hold after 20 minutes of continuous play, not just at launch.
- **Precompute everything you can. A long load at startup is fine; stutter during play is not.**
  - Bake during development and ship in the app: lighting, ambient occlusion, reflections, terrain, navigation data, detail levels, distant-zombie versions, pre-cut body parts for dismemberment, compressed textures.
  - Do at startup, behind a loading screen with a real progress bar: load the whole level into memory, compile every shader and material combination, and create reusable pools of zombies, body parts, bullets, blood, decals and sounds. Render each effect once off screen so nothing hitches the first time it appears.
  - Cache what can be reused so later launches are faster.
  - During play: no loading from disk, no shader compiling, no creating objects that could have been pooled. Restarting after death must not reload the level.
  - Keep total memory use under about 4 GB so an 8 GB Mac doesn't start swapping.
- Cap how many zombies are alive at once and queue the rest of the wave.
- Get realism from things that are cheap at runtime: scanned textures, baked lighting and ambient occlusion for the static world, one real-time sun, and good color grading. Avoid ray tracing and fully dynamic global illumination.
- Render below native resolution and upscale (MetalFX if the engine supports it, otherwise FSR). Keep the scoped view sharp.
- Use detail levels on everything, much simpler zombies and animation at distance, instanced rocks and scrub, compressed textures, and hard limits on gore pieces, decals and particles.
- When scoped, raise detail on the zombies in view and cut it elsewhere.
- Include Low, Medium and High presets. Default to the best one that holds 60 fps on this machine.
- If looks and frame rate conflict, hold the frame rate and show me the tradeoff with screenshots.
- Fast bullets must not pass through targets between frames. Use swept collision checks.
- Put every balance number (weapons, zombies, waves, wind, score, player) in easy-to-find data files with clear names, so I can tune without touching code.
- Keep models, textures, sounds, fonts and UI separate from game logic, so I can swap any of them without breaking anything.
- Don't try to model realistic zombies or the rifle in code. Use simple stand-ins until real assets are in.
- For the environment, use CC0 scanned assets (Poly Haven and ambientCG are good sources). For zombies, animations, the rifle, wrecks and sounds, give me a shopping list: what to get, where, cost, license, format and polygon budget. I'll choose and download them. Check that zombie models can be cut up for dismemberment.
- List every outside asset and its license in `CREDITS.md`.
- Add debug keys: skip to a wave, spawn each zombie type, toggle god mode, show bullet paths, show fps.
- Write automated tests for ballistics, wave generation, damage and dismemberment, ammo and scoring.

## How to work

1. Check what's installed. Give me a short plan and the project structure, and wait for my OK.
2. Set up git and a `CLAUDE.md` with run, test and export commands plus the design rules above.
3. Build in the milestones below. After each one: run the tests, launch the game and check for errors, take screenshots and look at them yourself, commit, then stop and tell me what to playtest.

**Milestones**
1. **Shooting range:** desert terrain, hill, player movement, rifle with full ballistics, scope with readouts, targets at 100-450 m, and a first pass of the realistic look. Give me the asset shopping list here. The rifle has to feel great, and the frame rate has to hold on my MacBook Air, before we go on.
2. **One zombie:** shambler with pathing, attacks, hit zones and dismemberment, using a real zombie asset. Stress test 60 of them at once before going further. Pistol, player health, death and restart.
3. **Wave loop:** endless waves, countdown, wave number, spawn directions, ammo crates, score and saved bests.
4. **Full roster:** crawler, runner, tank, and difficulty balancing.
5. **World and polish:** highway and wrecks, final lighting and materials, sound, screens, performance.
6. **Ship:** export a standalone `.app` that opens on my Mac by double-clicking, with everything bundled inside. It must run offline, without Godot, a terminal or anything else installed. Give it an app icon and a proper name.

**Done means:** I can open the standalone app, play from wave 1 until I die, restart without relaunching, and my best score is still there next time. No errors in the log, no visible stutter once the loading screen ends, and 60 fps with 60 zombies alive after 20 minutes of play on my MacBook Air.

**Not in this version:** multiplayer, extra levels, upgrades, other weapons, controller support, story.

Start with step 1.
