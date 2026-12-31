# Dead Waves

A first-person zombie shooter in the desert, for macOS. Hold out against endless, growing waves, earn money for every hit,
and spend it on guns, turrets, perks and a way up the old factory beside the highway. Made with [Godot](https://godotengine.org) 4.7.2.

![A zombie in the sights](assets/loading/headshot.jpg)

| | |
|---|---|
| ![The old factory](assets/loading/building.jpg) | ![The Sherman tank](assets/loading/tank.jpg) |
| ![A turret at work](assets/loading/turret.jpg) | ![Night](assets/loading/night.jpg) |

**Contains a lot of blood and gore.**

**[Download the Mac app](https://github.com/hampfisch/dead-waves/releases/latest)**, alone or with a friend.

## What is in it
- Two players over the internet with a five-letter room code: shared waves, turrets and tank, and helping each other up
- Nine guns with simulated bullets: drop, wind and flight time, never hitscan
- Up to 250 zombies at once, each wave half as big again as the last
- An old brick factory with a mystery box, wall guns, perk machines and barriers, beside a water tower and a parking lot
- A shot-up white church across the highway, with stairs up to an open belfry
- Auto, 20 mm and minigun turrets, which zombies can break
- A Sherman tank to drive, which zombies can climb into
- Day turning to night as the waves go by, and gas lamps to buy

## Play it from source
You need a Mac with Apple Silicon and Godot 4.7.2 (the standard version, not .NET).

1. Clone this repository. It is several hundred megabytes.
2. Open `project.godot` in Godot. The first import takes about five minutes and shows a few font errors.
   They are harmless: close and reopen the project once if the lettering looks plain.
3. Press play. The very first start prepares the graphics and can freeze for a minute or two. That happens once.

Only macOS has been tested. The target is 60 fps on a base M1 MacBook Air, but it has not yet been measured on one.

## Play with a friend
Choose **Play together** in the menu. One of you hosts and reads out the code, the other types it in. Both need the same version.

Your Macs never connect to each other directly: a small relay server in between passes the messages on. It stores nothing, but the
connection is not encrypted, and the server is a small hobby one that may be full or switched off. To run your own, start
`relay/relay.gd` with Godot (the command is at the top of the file) and put its address in `data/online.cfg`.

## Controls
| Key | Does |
|---|---|
| W A S D, Shift, Space | move, sprint, jump |
| C, Z | crouch, lie down |
| Mouse left, right, wheel | fire, aim, zoom |
| Shift while aiming | hold your breath |
| R | reload |
| E, F | buy or use (hold E to help a fallen friend up), buy ammo |
| L | gas lamp, between waves |
| 1, 2, 3 | change guns |
| Tab | god mode menu, for testing (such a run keeps no records) |
| Escape | pause |

Every key can be changed in the menu.

## Change it
- `data/` holds every balance number, each with a plain comment. Start there.
- `game/` is the logic, `ui/` the screens, `world/` the terrain and shaders, `assets/` the models, textures and sounds.
- `tools/` builds the models, textures and sounds with Blender 5.2 and Python. You only need it to remake them.
  `tools/fetch_assets.py` and `tools/fetch_people.py` download the source material.
- `tools/run.sh` looks for Godot in `~/Applications`. Set `GODOT` to use another place.
- `CLAUDE.md` has the technical notes: how things work, the test commands and the traps already hit.

Unit tests, without a window:

```bash
tools/run.sh 30 --headless -s tests/run_tests.gd
```

Export an app and a zip into `build/` (needs Godot's export templates):

```bash
tools/export.sh
```

## License
The code, and the models, textures, sounds and pictures made for this project, are under the [MIT license](LICENSE).
Outside assets keep their own licenses (CC0, MIT and SIL Open Font License); all are listed in [CREDITS.md](CREDITS.md).

Names of real vehicles and firearms belong to their owners. This project is not connected to or endorsed by any of them.

Built with the help of [Claude Code](https://claude.com/claude-code).
