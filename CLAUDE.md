# Dead Waves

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
  10x speed, 75 s; `--quick` for less), `--guntest` (60 Uzi reloads mid-wave), `--trialtest=/folder` (every box gun: size, rate, reload, sound level, pictures),
  `--tanktest`, `--tankshots=/folder` (the Sherman), `--boxtest=/folder` (money and the gun box through real keys), `--trialspeed`,
  `--nighttest` (sun, lamps, whom zombies go for, ray gun, tank shells), `--nightshots=/folder` and `--glassshots=/folder` (light, casino, Barrett, ray gun, scope),
  `--perktest=/folder` (1.8: Beretta start, machines, badges, wall guns, shotgun, 20 mm, 25 turrets), `--bloodshots=/folder`, `--stress` with `--most=N` (crowd size), `--newtest=/folder` (1.7: menu, keys page, wave show, payout, trail, arrow, lantern board), `--throwtest` (blast victims fly true parabolas), `--trailshots=/folder`, `--buildingbench`,
  `--boardtest=/folder` (zombies into the tank), `--minitest=/folder` (minigun against 80 zombies), `--loadshots=/folder` (loading screen filmed from beside the game),
  `--buildingtest`, `--climbtest` (12 zombies up to the deck and down), `--turrettest`, `--buildingshots=/folder`. `tools/balance.sh`: pretend players of three skill levels, no window; `--shops` lets them buy. One window at a time: two starve each other.
- Speed at MacBook Air resolution: same, with `--preset=low|medium|high --bench=20`; `--ablate` prices each feature,
  `--crowd` is the worst case with 60 zombies on screen, `--zombies=N` sets the crowd for `--bench`
- Screenshots: same, with `--shots=/absolute/folder` `--zombieshots=`, `--waveshots=`, `--typeshots=` or `--worldshots=`
- Rebuild terrain and scatter: `tools/build_world.sh`. Export app and zip: `tools/export.sh`
- Rebuild the stand-in wrecks: Blender `-P tools/make_standin_wrecks.py`, then `tools/build_world.sh`. Icon: `-P tools/make_icon.py`
- Rebuild the zombies: `tools/make_people.sh` (twelve bodies, 2 min) and Blender `-P tools/make_moves.py` (all movements); both need `tools/fetch_people.py` first. Sounds: Blender `-P tools/make_sounds.py`
- Stats page: `tools/render_catalogue.gd` (the `gore_*` pictures are cropped from `--goreshots`), then `python3 tools/stats_page.py` (numbers come from `data/`)
- After adding textures: `python3 tools/fix_imports.py`, then `tools/run.sh 300 --headless --import`
- Never run two graphics benchmarks at once; they share the GPU.

## Layout
`data/` balance numbers. `game/` logic. `assets/` swappable models, textures, sounds. `ui/` screens.
`world/` terrain, shaders, level. `tools/` offline bakes. `assets_src/` raw downloads (not in git; `tools/fetch_assets.py`).

## Rules
- Target: 60 fps on a base M1 MacBook Air (8 GB, no fan) with a full crowd after 20 minutes. This dev Mac is an
  M1 Pro with about twice the GPU: aim for about 6-7 ms per frame here. Only a real Air proves the target.
- No loading, shader compiling or avoidable allocation during play. New effects go in pools and in `Game.warm_up`.
- **The user plays on this Mac.** Never move or edit `best.cfg`, `settings.cfg` or `controls.cfg` in the game's user folder
  (`~/Library/Application Support/Godot/app_userdata/Dead Meridian`, the old name, kept on purpose so nothing is lost: `custom_user_dir_name`). For a clean first start, copy them out and back.
- Every balance number goes in `data/*.cfg` with a plain comment.
- Bullets are simulated and swept, never hitscan. Never show a predicted impact point.
- HUD stays minimal. The 3D view is a capped SubViewport; HUD and scope reticle draw at native resolution.
- Rifle model scenes need only nodes named Bolt, Magazine and Muzzle.
- Zombies have no physics bodies. `Horde` ticks them all; bullets are swept against capsules on the animated bones.
- Severed parts are folded away by the shader from a bit mask, using part numbers `tools/cut_zombie.py` writes to UV2.
- Zombies: one shared skeleton and clip set (`moves.glb`), twelve people who wear it (`ZombieRig.Person`: mesh, skin, own proportions, one paint sheet). `people.cfg` names people, clips and their recorded paces; a wrong pace makes feet slide.
- A paint sheet's alpha is gloss, except in the bottom right cell, where it cuts out hair.
- Mist and dust: one shared emitter each, fed with `emit_particle`. Never one emitter per zombie.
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

- Money: `Wallet` (pure rules) and `data/economy.cfg`, built on the user's $5 a hit, $50 a kill and $100 a headshot (all in, **only when that bullet kills**; a head hit it survives pays $5: user, 29 Dec 2026). `GunBox` sells a random gun
  (E) and ammo for the gun in hand (F). Every spin is $1500 (user, 28 Dec 2026). Every gun is in the box, the start pistol too. At most three guns, keys 1-3; a fourth trades out the one in hand (user rule). One run only.
- Box guns: numbers in `data/box_guns.cfg` over `rifle.cfg`; `BoxGuns.build` fits the models. The one `Rifle` node holds each carried gun
  in turn (`hold`); `Weapons.guns` is the list. Start gun: `economy.cfg` `[start] gun`: the Beretta M9 (user, 28 Dec 2026). Tests other than `--playtest` and `--perktest` start with the M40. Crates feed the gun in hand.
- The Sherman (`game/tank/`, numbers in `data/tank.cfg`): user's request 28 Dec 2026, slow reload; **20 shells, refilled only by max ammo** (user, 28 Dec 2026; wherever it stands), and it says when it is empty. `TankDrive` pure rules, `TankRig` moving parts
  (79 shoes a side as a MultiMesh), `Tank` riding, camera, gun, crushing; `Blast` explosions; `ui/tank_view.gd` sights. Rebuild: Blender `-P tools/make_tank.py`.
  The hull has no vertex colours (the exporter drops them): UV2.x packs material number and worn edge. **User rule: zombies run over get crushed.**
- The building (`game/building/`, user's request 28 Dec 2026): `tools/make_building.py` makes the models and `world/building/layout.json` (place, yaw, floor plan, stairs,
  box, tank and shop spots). `build_world.gd` levels the ground from it, so after moving it: Blender, import, `build_world.gd`, `bake_walk_grid.gd`. `Building` answers for floors (`Ground.below`), walls (`stops`, `slide`) and
  routes (on the worker thread: never read node positions there). User rules (2.0): beside the highway with the tank next to it; **three floors, flat on three sides, stepping back like stairs at the front**, one staircase right through to an observation deck; mystery box on the deck, no smoke; three $1000 barriers. The old five floors: `tools/old/`.
  **30 Dec 2026 (user): brick, a more interesting shape, a water tower and a parking lot next door.** Claude chose: the floors, stairs and shops stay as they were; added are the engine hall (walk-in, sawtooth roof), chimney, tower (not climbable), pay hut and wrecks.
  In `layout.json`: `wings` rooms outside the main walls, `reach`/`middle` how far the zombies' plan goes, `pads` levelled ground, `yard` what blocks walkers outside it, `cars` parked by `build_world.gd`. `--workstest`. The plaster version: `tools/old/`.
- **Building 2, the church** (user's photos: outside 30 Dec, inside 31 Dec 2026): across the highway. `tools/make_church.py` (helpers `tools/masonry.py`) makes `church.glb` and `world/building/church.json`; shader `church.gdshader`.
  Three floors, a room inside the roof, and the open belfry 19.2 m up. **User rules: no columns where people walk; the stairs contained** (a closed shaft with one door a floor). Inside after the photo of it whole: blue vault, chancel arch, gold and stars, stained glass, marble, dark pews. No barriers, nothing sold there (user). After moving it: Blender, import, `build_world.gd`, `bake_walk_grid.gd`.
  `Game.buildings` (`Buildings`) finds the building for a place; never ask `game.building` about floors. `--churchtest`, `--churchshots=/folder`.
- **Ladders on both sides of the church (user, 31 Dec 2026), so zombies get on the roof and follow you up.** `RoofWay` (`roof_way.gd`) holds the ladders, the roof as one more level, the iron stairs from the roof into the tower room (Claude's choice) and
  the shortest ways between them all; `church.json` `ladders`, `roof`, `climbs`. Zombies: state LADDER (`climb_ladder`), clip `ladder`, numbers in `zombies.cfg` `[ladder]`; crawlers take the stairs; a queue at a ladder counts as extra metres, so the rest go elsewhere. No ladder is a safe place: they strike from below.
  Player: walk into one and keep going (`player.cfg` `[ladder]`), Space lets go. `--laddertest=/folder[=hands|player|zombies|falls|crowd]`.
- **User rules (31 Dec 2026): no shooting while sprinting or climbing** (`Player.may_shoot`); **on a ladder the hands move from rung to rung** (`ClimbHands`), the gun is away.
- **The factory's barriers stand at the top of each stairs** (user, 31 Dec 2026), not at the foot: zombies come up as far as the barrier.
- In the building scripts a new block belongs in a function: a loop variable named like one used further down (`i_`) once stretched the loft floor through the walls.
- **Flicker (user complaint, 30 Dec 2026) is two surfaces in one plane.** `masonry.settle` finds and nudges them apart in both building scripts and prints `FLICKER places in all`: keep it near 0.
- Pictures from a test camera must set the eyes (`_eyes`), or rooms look as dark as seen from outside.
- `Turrets` (`data/turrets.cfg`): the small one is bought on the ground floor, 90 degrees, unlimited ammo, set down on flat ground. **User rule: zombies beside one break it**, with a breaking-machine sound. `Bullets` marks their shots with `by`.
- Waves (user rule): each has 50% more zombies than the last, with 25% more health (was 10%). Half of each wave rushes at once, the rest over 5 minutes (3 minutes in waves 1-5). Limit 250 alive; at the limit a killed zombie is replaced at once (all user, 28 Dec 2026).
- **User rule: zombies go for the nearest turret or human, whichever is closer** (`Horde._choose`, `Zombie.quarry`). On another floor the real walk counts (`Building.walk_length`), and a zombie without a way waits: they used to gather under turrets on the stairs (user, 28 Dec 2026). `--stairtest` checks it.
- The day (user): noon at wave 1, two hours later each wave, 18 h light and 6 h dark. `data/daylight.cfg`, `DayClock` (pure), `DayTime`. The sky reads global shader
  parameters on purpose: changing a sky material or its light normally re-renders the reflections and stutters.
- Gas lamps (user): `data/lamps.cfg`, `Lamps`, L in the break between waves, or the board in the building. $250 each, no rise (user, 28 Dec 2026), at most 12, no shadows, zombies ignore them.
- **User wants "horror casino vibes"**: `ui/casino.gd` draws the money counter, flying amounts and the turret ledger (dead turrets turn red, fall apart, go when the wave clears).
  Lettering is Pirata One (user's pick). Its capital L reads as a bracket: key letters use `Hud._key`.
- **User rule: every muzzle flash lights its surroundings**, the turrets' and the player's.
- The Grave Ray (`[ray]` in `box_guns.cfg`, `Rays`): the user's six pictures show Call of Duty's Ray Gun; they asked for it close to those, with rainbow lights turning in the side window. Keep our own name and markings.
- The Barrett = its model + `m82_extra_LOD*.glb` (`tools/make_m82_extra.py`). `BoxGuns` swaps materials called `gun_glass` and `rainbow` for shaders in `world/shaders/`.
- **User rule: outside the scope picture is blurred, never black** (`ui/scope_blur.gdshader`), with light on the glass. The tank's sight keeps `scope_edge`.
- The building's inside is darker seen from outside (`indoor_eyes`), as the user's photos show.
- 1.7 (user, 28 Dec 2026): bullets fly at two thirds of real speed (M40: 0.95 s and 5 m drop at 450 m); `AirTrails` + `air_trail.gdshader` draw the bent air behind the player's own bullets, **no smoke**, the real path only.
- `WaveShow`: firecrackers and the number when the break begins (`WaveLoop.coming`), then it flies to the Wave label at the bottom left. **Turrets hold what they earn (`Book.earned`) and pay out at that moment; a broken one loses it** (user accepted).
- `LastOnes`: faint red arrow to the nearest crawler when only crawlers are left. `KeysPage`: rebinding in the menu; every on-screen key name comes from `Controls.key(action)`, never a written letter.
- Lanterns are also sold at the board on the ground floor (`lamps.cfg` `[wall]`, `tools/make_lamp_rack.py`), any time.
- `WallGun` (user, 28 Dec 2026), one for each `[wall_gun*]` of `economy.cfg`: Uzi $800 and SPAS-12 $1200 on the ground floor, M4 $2000 on the second. Ammo there too; only the nearer board answers ( the box still fills it for its own price). The player's own footsteps were too loud for the user: `player.cfg` `[footsteps]`.
- **User rule: bodies thrown by a blast fly up and come down on a real parabola.** `Zombie._free` is the flight; never read a position back from the turned pose (that made them circle the map).
- **1.8 (user, 28 Dec 2026).** Map: `EDGE` 320, zombies arrive in about 70 s. Crowd limit `zombies.cfg` `most_alive`: 250 measured 17.2 ms on High, 13.7 on Medium with `--stress` on this M1 Pro. An Air will manage fewer.
- Guns all wear `gun.gdshader` (grime, scratches, chips; `look/*` per gun, texture from `tools/make_gun_grime.py`). User: ray gun the filthiest, sights clean enough to aim. `BoxGuns._used` picks the kind of surface from the material's name.
  Models: `tools/gun_parts.py` (`Kit`) with `make_m9.py`, `make_m4.py`, `make_spas12.py`, and `make_gun_details.py` for the extras of M40, MG 42, BAR and Uzi (after `clear_sights.py`). MG 42: 300 rounds, 1.22 times life size, ring sight (`reflex.gdshader`).
- SPAS-12 (user's three pictures): `box/pellets` in `box_guns.cfg`; a shell pays for one hit (`Zombie.last_shot`), and a spent pellet bursts no head.
- `Perks` (`data/perks.cfg`, `tools/make_perk_machine.py`): five vending machines, one a floor, last for the run; badges above the money. User set the effects, Claude the names, prices and floors.
- 20 mm turret (`turrets.cfg` `[heavy.*]`, `tools/make_20mm.py`, after the user's picture): sold on the deck, at most 10 of the 25. User: big flash, brass that rings on the floor (`Turrets._fly_cases`, `case_drop_*`), and its shot sounds great as it is. Kinds in `Turrets`: "", "heavy", "mini".
- **User: the turret list hugs the left edge and is see-through** (`casino.gd` `EDGE`, `SEE_THROUGH`, `LETTERS`, `LIST_SIZE`: made smaller and fainter again on 30 Dec 2026). Two columns past 13.
- Blood trail from the ground floor to the roof: `tools/make_blood_trail.py`, `blood_trail.gdshader`. **User wants it just barely visible.**
- Building surfaces: `tools/make_wall_textures.py` paints plaster and brick; details in `make_building.py` use their own dice so `layout.json` stays the same. The whole building costs at most 0.6 ms. User: go back if it gets costly.
- `Crosshair`: faint ticks for hip fire only (user, 28 Dec 2026), as wide as the shots scatter.
- **1.9: first-person hands** (`game/weapons/hands.gd`, `skin.gdshader`, `sleeve.gdshader`). `tools/make_hands.py` (jobs paint, model, sleeve) builds them, `tools/grips.py` holds first guesses for every grip,
  `tools/fit_grips.py` (`-- gun... draw=/folder`) settles the fingers on the gun without cutting into it and writes `assets/models/hands/grips.json`. Refit a gun whenever its model changes.
  `handling/reload_style` in `box_guns.cfg` picks the movement (mag, rack, pull, rounds, shells). `--handshots=/folder[=m9,m4]` photographs hip, aim and the whole reload.
- Loading screen (`ui/loading.gd`, words in `data/loading.cfg`, pictures in `assets/loading`): names what is really loading. **User: words dead simple.** `--loadpics=/folder[=headshot,night]` stages the pictures in the game.
- The first start of a build freezes about 80 s on this M1 Pro while macOS compiles the shaders (all cores busy; later starts 6 s). `LoadingScreen.first_start` says so. To test it, move `com.deadwaves.game` out of the Metal cache folder (`getconf DARWIN_USER_CACHE_DIR`).
- Test options in zsh: `$W` holding several options must be written `${=W}`, or the game starts as a normal game and waits at "Enter the desert".
- The first rifle and the first pistol are out of the game for now (user, 27 Dec 2026); their files stay. `BoxGuns.HANDS` turns hands back on.
- **User rule: the BAR and Uzi keep their standard sights**, no added rings. `tools/clear_sights.py` only lowers what blocked them; `BoxGuns._leaf` is the BAR's peep hole.
- `Drops`: a killed zombie may leave max ammo (`economy.cfg` `[max_ammo]`): green beam, walk over it. **It fills only the spare ammo of every gun: never the magazine, never stops a reload** (user, 29 Dec 2026; `Rifle.fill_spare`). Ammo bought at the box or a wall still fills the whole gun.
- The boot menu always runs, so `boot.gd` sets the game and HUD to pausable. `--playtest` checks that nothing moves while paused.
- Keys G (gun), M (money), 0 (ammo) work only in test runs or with `-- --cheats`: the user pressed them by accident and thought the box was free.
- The old gloved hands (off) come from the gun session's code: `node tools/export_gun_hands.mjs FOLDER`.
- The Rocketbox notice (MIT) must stay in the menu.
- **User wants guns to sound like firecrackers: snappy and scary, not like a war documentary.** `tools/make_sounds.py` builds them from non-gun recordings (hard snap in the first 0.1 ms, then short).

## Version 2.0 (user, 28 Dec 2026)
- **Headshots do 3x damage and are no sure kill**; if the last bullet hits the head it is a headshot. **Falls**: from the third floor you keep half your health; with half or less you die (`player.cfg` `[fall]`).
- **Zombies climb onto a slow tank, prise the hatch open and fall in: then you are dead.** `tank.cfg` `[boarding]`, stages in `Zombie` (CLIMBING, CRAWLING, PRYING, FALLING_IN), movements in `make_moves.py`. At most three; driving fast or a shot shakes them off. No .50 cal on the tank.
- Map edge: "Turn around" from 325 m, nobody gets past 350. Mountains: `far_land.gdshader`.
- **Minigun turret** (`[mini.*]`, `make_minigun.py`, the user's picture): 8 s to spin up, 220 m. Price $11,000. **User, 30 Dec 2026: the 20 mm has the same damage a minute and price as the minigun, the auto turret the same damage for its money at $1500; each further one costs 25/1500 more.** Sums in `turrets.cfg`. It sweeps: `Turret.served` leaves zombies to rounds already flying.
- **User rule: no turret ever moves in jerks.** `Turrets._glide` gives every head weight (`quickness`, `heave`, `turn_degrees`).
- **User rule: nobody arrives crawling; crawlers are only zombies that lost a leg.** Runners take 20% of wave 3 and 5% more each wave, up to 70% (`waves.cfg` `[types]`). The crawler's section in `zombies.cfg` stays for tests.
- **User rule: stuck = in the same spot (1.5 m) for more than 5 s without doing damage to anything**: moved into cover once, then it dies (`WaveLoop._free_stuck`, `Zombie.harmed`). Climbing the tank does not count.
- Hands: `fit_grips.py` couples the fingers (neighbours alike, no backward bending). Guns sway a little: `rifle.cfg` `[drift]`, more in reloads, none when aiming.
- **Loading screen: `native/smooth_loading.m`** (class `SmoothLoading`, built by `tools/build_native.sh` into `addons/`) lets macOS animate pages, zoom and bar, so they glide while the game is stuck compiling. `ui/loading.gd` is the fallback and takes over once ready.
  It needs the pictures as `assets/loading/raw/*.bin`: `fix_imports.py` copies them.

- `--wildtest` (`--seed=N`): random real keys, deaths, pauses, restarts for 100 s, with sanity checks. `--weigh` (`--all`): what each thing in the world costs.
- `--scaletest` (`--looks=/folder`): price of each graphics feature with 250 zombies, and pictures of the visible savings.
- **Far zombies glide** (`Zombie.coast`, `think_*` in `zombies.cfg`): a full `tick` only every 0.03-0.1 s, each in its own slot, so the work is even over the frames. Its speed is measured from thought to thought; measured from the glide it once grew until zombies flew off to infinity.
- Edge smoothing (user, 29 Dec 2026): `edge_smoothing` in `graphics.cfg`, "simple" = TAA with plain scaling, "full" = MetalFX, 2 to 3 ms dearer. Contact shading and distant models stay as they are (user).
- Changing the render scale in play freezes 110 ms (new buffers): no automatic resolution.
- Heat shimmer (2 ms) is drawn only when zoomed in (`Game._process`): unzoomed it moves the picture a fifth of a pixel.

## 29 Dec 2026
- **God mode menu** (`game/debug/cheats.gd`, `ui/god_page.gd`): Tab in play, or a button in the menus. Waves by number, money, health, one-hit kills, spawns, places, time of day. Such a run keeps no records. `--godtest=/folder`.
- **The Beretta is traced from the user's photo** (`make_m9.py`: outlines in that photo's pixels); our own badge and words. Cleaner than the other guns on purpose. The first one: `tools/old/`.
- Runs begin beside the building (`player.cfg` `[start]`, user). Tests start out in the open instead (`Game.start_at()`).
- **Hands, after watching how people hold guns**: fingers lie against each other (`WIDE` in `fit_grips.py`), the free hand wraps over the firing hand, the magazine sits in the palm. `grips.json` `ready` = the first finger straight along the frame; `Hands._on_trigger` puts it on the trigger when aiming or firing, never delaying a shot. `-- gun show draw=/folder` draws the grips without fitting.
- **User rule: no cranked wrists, and the pistol's thumbs never cut into each other or the gun.** `Hands` caps the wrist at 25 degrees by moving the elbow; `--handshots` prints `WRISTS` for every gun. `careful` in `grips.py` makes a cutting thumb cost more.
- **No staged trailer** (user, 29 Dec 2026: "too staged"): they will record their own play, and the reel is cut from that.

- **Blood and blasts (user, 29 Dec 2026: "much more", "really fluid", full dismemberment by tank shells, .50 cal heavy damage, blasts very accurate).** `Gore`: sheets of liquid (`blood_sheet`, played from pictures), drops, flesh bits: each is told its whole flight once and moved by its shader from `now`; `_landing` works out where and when it comes down and lays the stain there, unseen until then. Limbs, chest halves and innards are `_parts` on the CPU.
  Pictures: `tools/make_gore_textures.py`; models: `tools/make_gore.py` (rebuild `torsos` after `make_people.sh`). Numbers: `zombies.cfg` `[gore]`, `tank.cfg` `tears_radius`. Damage and money are unchanged by all this.
  Wounds on the skin: `Zombie._wound` gives `zombie.gdshader` a place on the unposed body (CUSTOM0, added by `ZombieRig._with_home`), four at most. `Zombie.take_hit` `force`: BULLET, HEAVY (.50 cal, `heavy_from`), CANNON (20 mm).
  `Blast` follows films of real shells: flash under 0.1 s, jet, black lobes with fire in the folds, dust skirt, brown cloud 8 s; `small` is the 20 mm hit. Smoke fades at the ground plane it began on (`smoke.gdshader` `ground`), no depth reads. Check with `--goreshots=/folder[,tank,small,...]` and `--goretest` (frame times in carnage).
  **User, 30 Dec 2026: blood was too bright, contrasty and slightly too much; tank smoke hid the view.** Now `blood_shade`, `stain_size`, `splash_*` in `zombies.cfg` `[gore]` and `dust`, `muzzle_smoke` in `tank.cfg` `[blast]`. Keep stains nearly opaque: see-through ones look like clay on the sand.

## Two players (user, 31 Dec 2026)
- **User's answers**: join by room code; 2 players first, 4 later; co-op waves; each keeps their own money, no sharing; go down, then be revived (about 30 s, can still fire a pistol; otherwise out until the next wave; both down = over);
  about 50% more zombies a wave for two, same health, still 250 alive at most; the Sherman one at a time. Solo stays exactly as it is.
  Claude chose: no friendly fire, the menu does not stop the game, joining only before a run (later: between waves), a barrier opens for both, max ammo for both, no voice, host leaves = over, no records.
- **Public since 2.3 (user, 31 Dec 2026: "App and code")**, server address included. The private repository (remote `private`) keeps the branch `multiplayer` with its history, which holds server notes: **never push that branch or its commits to `origin`**; the public side gets one clean commit per version.
- **All of it is built (user, 31 Dec 2026: "build the whole game").** Claude chose: only your own turrets can be picked up, any lamp by either; crates, box, wall guns and perks are each player's own; helping up takes 4 s, bleeding stops meanwhile, up with half health; down you crawl and hold a loaded Beretta, zombies leave you alone;
  the last one standing being down = over; caught in the tank = down, not dead; a leaver's turrets go to the host. Numbers: `player.cfg` `[together]`, `waves.cfg` `per_friend`.
- `SharedThings` (`shared_things.gd`): turrets, barriers, lamps, max ammo, tank. A guest asks, the host answers. The host only names each turret's target (`aim_at`); the guest's Mac turns the head and fires harmless rounds, so it glides. The driver's own Mac moves the tank (`Tank.taken` = the friend inside, `manned` = this player), the other follows (`_follow`).
  `Downed` (pure) and `Fallen`: down, helped up, out until the break. `ui/fallen_view.gd`: its words.
- **A broken connection**: the guest keeps money, guns, perks (`Coop._keep`) and tries for 45 s to get back in; the host lets anybody into a run under way (`_let_in`, `_catch_up`), knows them by their ticket, and gives turrets back. The host's own line breaks: they play on alone.
- `game/net/`: `Coop` (autoload, every message, checks all that arrives), `CrowdNews` (zombies packed small), `Friend` (their soldier), `Human` (whom zombies go for; `Horde.humans[0]` is this Mac's player). Page: `ui/together_page.gd`.
  The host's Mac runs zombies and waves. A guest's zombies only act out the news (`Zombie.act`, `mirror`, `show_hit`); a guest's bullets hit what the guest sees, the host works out damage and pays (`Horde.credit`).
  Anything new a zombie does must be told in `CrowdNews`, or the guest never sees it. Raise `Coop.SPEAKS` when messages change.
- The soldier: `tools/make_soldier.py` (needs `make_moves.py`). Bones the clips leave alone must be reset every frame, or turning them adds up to nonsense.
- **Room codes (step 4, done before steps 2 and 3 at the user's wish)**: `relay/relay.gd` runs on the user's $4 server (Godot without a window), `game/net/relay_peer.gd` is the game's side, address in `data/online.cfg` (empty = this Mac only, `--here` forces that).
  The server has run since 31 Dec 2026; how to reach it stands in `docs/private/server.md` (not in git). **Ask the user before logging in.** `tools/coop_test.sh FOLDER live` plays through it, `tools/coop_crowd.sh FOLDER` with 250 zombies and a friend whose game dies.
  `SPEAKS` stands in both files: raise both together. The relay stores nothing and logs no addresses. The connection is not encrypted. The code is shown in a plain letter, because Pirata One's capitals are easily mixed up.
  Server setup: `python3 tools/make_server_setup.py > build/server-setup.txt`, pasted as the server's "User data". Godot's `service(timeout)` never waits: the relay sleeps by its frame limit, or it burns a whole core.
  Tests: `tools/coop_test.sh FOLDER online [DELAY JITTER LOSS]` (through a relay and `tools/bad_internet.py`), `relay/test_relay.gd` (rude visitors).
- Tests: `WHAT=share tools/coop_test.sh FOLDER online` (turrets, lamp, tank) and `WHAT=sharefall ... online` (falling, helping, connections that break); `tools/coop_test.sh FOLDER` (two copies check each other, 1 min; the only time two windows may run), `--coop=poses=/folder`. By hand: `tools/play_together.sh` (a robot friend joins you) or `tools/play_together.sh two`.

## Traps already hit
- Through the relay a player's first message can overtake the news that they are there: `RelayPeer._early` holds it, or they wait for ever.
- A tank whose place jumps is thrown into the sky by its springs: set `_height` with it.
- On battery this Mac holds its graphics back (an empty scene reads 8.3 ms instead of 2.7): compare speeds only on the charger, or within one run.
- A turret aiming at moving targets needs the target's own speed fed forward, or a heavy head trails behind and misses at 190 m.
- Preparing shaders in the background (low-priority tasks, empty first scene) does not free the main thread on Metal: tried and dropped.
- Imported glTF materials may ignore vertex colours (guns turned white): set `vertex_color_use_as_albedo`, not sRGB.
- Losing window focus releases held buttons and opens the pause menu; test windows skip the pause.
- Textures default to uncompressed without mipmaps when imported headless: tripled ground cost.
- Headless runs drop MultiMesh positions and skip shader baking. Use a windowed run for both.
- Texture-reading full-screen effects hide transparent things drawn before them; heat shimmer draws first.
- 4.8 was skipped for reported Metal slowdowns (godot issues 126382, 126383). GPU timers read 0 on Metal;
  use `--ablate`, or `--rendering-driver vulkan --gpu-profile`.

- Imported vertex colours arrive display-encoded; the zombie shader decodes them.
- A pooled body can be reused in the frame it sinks: `Horde.spawn` must take it off `_dead`, or the new zombie sinks too.
- Only listed non-resource files are exported: a new `.json` or `.cfg` outside `data/` needs a place in `include_filter` of `export_presets.cfg`.
- Exports sometimes bake an empty Metal shader; `export.sh` checks the log and builds again.
- `emit_particle` colours are ignored by ParticleProcessMaterial; tint the mesh material.
- `_fire_burst` once built a mirrored basis, so every sand hit and muzzle puff sprayed backwards (fixed 28 Dec 2026).
- `set_anchors_preset` in code leaves size zero; use `set_anchors_and_offsets_preset`.
- `pow` of a number a hair below zero draws white streaks: clamp first (the sky did it opposite the sun).
- `duplicate()` re-reads an instanced file unless `scene_file_path` is cleared.

## Agreed design additions
- **No tank zombies** (user, 27 Dec 2026), so no helmet or armour rules. Roster: shambler, crawler, runner.
- Money and a random-gun box (user, 27 Dec 2026). Zombies drop max ammo (user, 28 Dec 2026; 4% cut to 2.4% on their word; Claude chose two a wave, 60 s).
  Claude chose: ammo $150-800, red marker smoke, first turret $1500 ($25 a kill, 200 health). User: up to 25 turrets.
- Dust trails behind distant moving zombies, so they can be spotted at 450 m (approved 27 Dec 2026).

## Status
Milestones 1 to 6 and versions 1.3 to 2.0 are built (28 Dec 2026), on stand-in wrecks, and are in play by the user. Open source since 30 Dec 2026 (MIT), at the user's wish. **The repository is public: no names, email addresses, private links or home folders in files or commits.** Private notes go in `docs/private/` (not in git). Next: more graphics work, a 20-minute test on a real Air.
The user named the game **Dead Waves** (28 Dec 2026). The icon (`tools/make_icon.py`) is a proposal.
Balance bot with the Beretta (28 Dec 2026; it buys nothing, uses no turrets or tank): beginner dies in wave 3-4, decent shot 5, expert 5-6.
Poly Haven has a CC0 scanned `bolt_action_rifle_7_62` and `service_pistol` that could replace the stand-in guns.
