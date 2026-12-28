# Asset shopping list

Prices come from store listings or search results on 27 Dec 2026. Most stores block automated
reading, so I could not open every page. **Check** marks what to confirm on the page before paying.
Buy the zombie first: milestone 2 needs it. Everything else can wait, because stand-ins are in place.

## 1. Zombie (needed for milestone 2)

Must have:
- Photoreal, not stylised. Rigged humanoid skeleton, FBX or GLB, PBR textures at 2K or more.
- 15,000-40,000 triangles per zombie. I make the simpler distant versions.
- Licence allows use in any game engine, including Godot. Avoid "Unity only" or "Unreal only".
- **Can be cut up.** Best: head, arms and legs are separate meshes with wound caps. Fine: one clean,
  closed body mesh with clothes that follow the skeleton; I cut it and add wounds in Blender.
  Bad: loose cloth, long coats, very long hair, or only a sculpt with no rig.
- Three or more bodies or outfits, so crowds do not look cloned.

| Candidate | Where | Price seen | Status |
|---|---|---|---|
| Modular Zombie Dismemberment Pack | [CGTrader search](https://www.cgtrader.com/rigged-3d-models/zombie) | $7-50, varied between pages | Closest match: FBX, PBR, rigged, made for dismemberment. **Check** realism, triangles, licence |
| Realistic Zombie (Deep Play Studio) | search the name on [Fab](https://www.fab.com) | not seen | FBX. The link I found is dead. **Check** price, rig, separate parts |

Send me the page link before paying and I will check it against this list.

## 2. Zombie animations (milestone 2)

| Item | Where | Price | Notes |
|---|---|---|---|
| Zombie walks (3 or more), run, crawl, attacks, hit reactions, deaths | [Mixamo](https://www.mixamo.com) | free, needs an Adobe account | Motion capture. Search results quote Adobe's FAQ as allowing royalty-free game use, but not sharing the raw files. **Check** the FAQ. Download as FBX, 30 fps, "in place" where offered |

## 3. Rifle and first-person arms (any time; replaces the grey stand-in)

Must have:
- Bolt-action, modern chassis style like the Mk 22, no brand names or markings.
- Bolt, magazine and trigger as separate parts. Scope separate or removable.
- 20,000-60,000 triangles, 4K PBR textures, FBX or GLB.
- Gloved arms with a finger rig. These can be a separate purchase.

| Candidate | Where | Price seen | Status |
|---|---|---|---|
| LONGBOW-7 Sniper Rifle | [itch.io](https://itzninjafool.itch.io/longbow-7-sniper-rifle-game-ready-3d-weapon) | not seen | Working bolt cycle; FBX, GLB and Blender source. **Check** realism, PBR textures, licence |
| Game Ready Sniper SPX 4K | [Fab](https://www.fab.com/listings/c3cc22e5-e1bb-4541-9739-a41e402e6d74) | $9.99 | FBX and GLB, rigged, 2 animations. **Its custom licence has wording that restricts "game creation software and products": ask the seller first** |
| First Person Rifle Animations V2 | [Superhive](https://superhivemarket.com/products/first-person-rifle-animations-v2) | not seen | For the arms only; its gun is an AR. **Check** licence and glove style |

## 4. Pistol (milestone 2)

Modern 9 mm, no markings, separate slide and magazine, 10,000-25,000 triangles, 2K PBR, FBX or GLB.
No candidate yet. Buying one from the rifle's seller would keep the style consistent.

## 5. Car wrecks (milestone 5)

6-10 different burnt or rusted cars plus a truck or bus. 8,000-25,000 triangles each, 2K PBR,
FBX or GLB, no real car badges.

| Candidate | Where | Price seen | Status |
|---|---|---|---|
| Damaged and Rusty Wrecked Cars Collection 01 | [CGTrader](https://www.cgtrader.com/3d-models/car/car/damaged-and-rusty-wrecked-cars-collection-1) | $30 | Listing names Godot as compatible. FBX and Blender. **Check** triangles, badges |
| Abandoned Rusty Vehicles Pack, 13 in 1 | [CGTrader](https://www.cgtrader.com/3d-models/vehicle/truck/abandoned-rusty-vehicles-pack-13-in-1) | $3.99 | FBX, PBR. **Check** quality closely at this price |

## 6. Sounds (milestone 5; the rifle shot is worth doing sooner)

WAV, 44.1 or 48 kHz. Mono for anything heard from a place in the world.

| Item | Where | Price | Notes |
|---|---|---|---|
| Wind, footsteps, metal, possibly gunshots | [Sonniss GDC 2026 bundle](https://gdc.sonniss.com/) | free, 7.5 GB | Reported as royalty-free with no credit needed. I have not confirmed it contains rifle shots |
| Zombie voices | [Fusehive](https://fusehive.itch.io/zombie-voice-samples-creepy-horror-game-character-humanoid-monster-sound-effects) | $39.99 | 330 files, royalty-free |
| Zombie voices, cheaper | [Dark Fantasy Studio](https://darkfantasystudio.itch.io/zombie-voices) | free pack | 40 sounds, commercial licence included |
| Sniper shot, bolt, magazine | not found yet | | Needs an outdoor recording with a natural echo |

## Delivery

Put each download in its own folder under `assets_src/`, with its licence or receipt. That folder is
never shipped. I convert the files and add them to `CREDITS.md`.
