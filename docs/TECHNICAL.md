# Defilade Perf: technical notes

How the mod works, how its code replacements were verified, the full measurements, and how to build and release it.
For players, see the [README](../README.md). For the Defilade developers, see
[NOTES_FOR_DEVELOPERS.md](../NOTES_FOR_DEVELOPERS.md).

## What it does

### In the process that runs the battle

This is the single-player game, the split's headless battle process, or a multiplayer host.

| Switch | What | Why |
|---|---|---|
| Vehicles on every core | `HullCrew.mp_on = true`, `here = false`, `min_hulls = 6` | The game can run the vehicles' drive (`Vehicle._tick_b`) on its worker pool, but turns this off on any network host (`HOST_SHIP = false`). The split's battle process counts as a host. |
| Physics 30 → 20 Hz while the match falls behind | `phys_adapt.gd` | The game steps a *puppet* window down to 20 Hz when it falls behind, but never the process that runs the battle. That process then plays in slow motion (0.62–0.85× real time at ~240 men). The mod's step applies only to RTS-like matches (RTS, Survival), never to modes where you steer a man. It goes back to 30 Hz once the frame rate can carry it. |
| Faster mine/trench placement test | `TrenchNet.can_place_surface` override | Removes the 0.1–0.6 s hitches when the AI lays mines late in long RTS matches. |
| Faster machine-gun nests | `MgNest._pick` override | Cost 37 ms of the battle's main thread per second late in a real match. |
| Faster outposts | `OutpostRunners._think`, `OutpostMedics._think` overrides | Cost 49 ms per second late in a real match. |

### In a window that shows a split battle

This applies to single-player RTS, and to a multiplayer host when the split is on.

| Switch | What | Why |
|---|---|---|
| Share the cores between window and battle | The window's `TickCrew/PoseCrew/NetPack.tasks` = 1/3 of the threads | Without this, both processes run a full-size thread pool on the same CPU, and the battle's tick waits on its crews. The game has the hook (`SoloSplit._hold_crews`, `--splitcrews`) but no default value. |
| Window physics at 20 Hz | `WindowTick.hold = 20` | The battle sends snapshots at 20 Hz (`SNAP_HZ`). The window applies them a third fewer times. |
| Cheaper animation when short of frames (visual only) | `Soldier.lab_pose_every = 2` while the window is under 40 fps | Limbs of men away from the camera update at 10 Hz instead of 20. Men near the camera are unchanged. It stays on at least 30 s and turns off after 10 s over 58 fps. It never applies where the battle is simulated. |

### Everywhere

| Switch | What |
|---|---|
| Faster smoke drawing | `PuffBatch._flush` override: one buffer upload per frame instead of 2 RenderingServer calls per smoke puff (about 3000 queued calls a frame in a big fight). |
| Higher Windows priority | The engine gives its window ABOVE_NORMAL priority, but the split's headless battle runs at NORMAL even though it limits the simulation. The mod raises the battle process to ABOVE_NORMAL (never HIGH) and turns off Windows power throttling (EcoQoS) for both processes. |
| Split in single player / multiplayer | Keeps the game's own split on (DefiladeSE v1.1.3 turns the single-player split off by default). |

There are two **experimental** switches, both off by default:

- **Men's sight on every core** (`TickCrew.looks_on`): the game only ships it as a hidden test row.
- **Split in quick-match rooms** (`MpSplit.qm_split_old`): the game turned it off on purpose.

## How the overrides stay safe

Defilade ships its scripts compiled inside an encrypted pack. `GDScript.reload()` recompiles those shipped tokens and
ignores any new source, so a mod cannot patch a game script in place. This mod does not touch the game's files.

Instead, for a game object that exists once per match (or once per nest or outpost), the mod gives that object a
**subclass** of the game's class that overrides one method. It copies every script variable across. GDScript looks
methods up by name at run time, so the game's own calls, from any script, reach the override. The overrides are only
applied on the exact game version they were written for (`OVERRIDES_FOR` in `main.gd`).

- **`TrenchNet.can_place_surface`**
  - The game's version ends by testing the cell against every box the arena created during the match (walls, traps,
    rubble, nests...). Boxes are never removed from that array, only marked dead, so the test slows down all match
    long. The AI pays for it on every cell it tries.
  - The override only reads the boxes that the arena's own grid (`Arena.box_indices_in`) lists around the cell.
    Boxes only shrink or move up after they are listed, so every box the full scan could hit is still in the list.
  - Checked in game: 6 × 3000 random cells with about 2400–3100 boxes gave 0 different answers. Each cell went from
    1.1–1.4 ms to 20–27 µs.
- **`MgNest._pick`, `OutpostRunners._think`, `OutpostMedics._think`** (and `OutpostAid.widen`)
  - All of them call `Game.near(position, radius)` with radii of 55–150 m. `Game.near` visits every 4 m bin of the
    search square, whether or not anyone is in it: 841 to 5929 dictionary lookups per call, several times a second
    per nest and per outpost.
  - The overrides build the same array (same men, same order) from only the bins that hold men. The rest is the
    game's code, line for line.
  - Checked in game: 9 × 400 random queries (radii 7–150 m) gave 0 different arrays, 15–25× faster.
- **`PuffBatch._flush`**: checked in game, about 30,000 flushes compared float by float, 0 different.

To repeat the checks, create an empty file named `selftest` in `%APPDATA%\Godot\app_userdata\Defilade\defilade_perf\`
and play. The log gets `SELFTEST` lines every 30 s. The check is slow, so delete the file afterwards.

## Measured

i7-10750H (6 cores / 12 threads), RTX 2070 Super, Windows 10, MEDIUM settings. Data came from the game's own
benchmark and profiler. "Real time" = simulated seconds per real second; under 1.0 the match plays in slow motion
for everyone.

| Scenario | Game as shipped | With the mod |
|---|---|---|
| Benchmark HEAVY (~240 men, ~55 vehicles), battle process: real time | 0.75× | **0.92×** (about 1.0 in the heavy fights) |
| HEAVY, battle process: vehicles (ms of main thread per second) | 172 | **127–146** |
| HEAVY, battle process: physics tick | 52.9 ms | **48.0 ms** |
| Benchmark STANDARD (~140 men, ~38 vehicles), window: physics per frame | 42.2 ms | **17.5 ms** |
| STANDARD, window: process per frame | 37.4 ms | **24.6 ms** |
| STANDARD, battle process: vehicle drive (ms/s) | 48 | **19** |
| Benchmark LIGHT, window: applying snapshots (ms/s) | 52 | **40** |
| Frontlines (one process): vehicles (ms/s) | 71 | **53** |
| Frontlines: physics | 8.6 ms | **7.3 ms** |
| AI placement test per cell (~3000 boxes) | 1.1–1.4 ms | **0.02–0.03 ms** |
| Real RTS match, ~250 men, battle process: real time | ~0.6–0.7× | **0.95–0.98×** |

Caveats:

- There was one run per case, so differences under about 10% are within run-to-run noise.
- During some runs the window's fps was capped at 60 by the display, so the table compares CPU time instead of fps.
- Results depend heavily on the CPU. The gains are largest on CPUs with many threads.

## What it cannot fix

The battle's main thread still runs most of the tick serially, including:

- men and minds that the game keeps out of its parallel phase (in vehicles, climbing, carrying, under player
  control...);
- the vehicles' `_tick_a` and `_tick_c`;
- the AI queue;
- building the network snapshot.

Moving those means changing the game's code, which only the developers can do. See
[NOTES_FOR_DEVELOPERS.md](../NOTES_FOR_DEVELOPERS.md).

## How a switch reaches the battle process

Settings are one file, `%APPDATA%\Godot\app_userdata\Defilade\defilade_perf\settings.json`. The window writes it
(`settings.gd`, written atomically), and the split's battle process re-reads it every second. A switch therefore
reaches a running battle within a second. Each process writes its state every second to `status_window.json` /
`status_battle.json` in the same folder, and the panel reads both.

Every static the mod changes is remembered with its original value and put back when its switch is turned off or the
situation no longer applies (`_hold` / `_release` in `main.gd`).

Debug triggers (empty files in the same folder):

- `selftest`: compares the overrides with the game's own code and logs `SELFTEST` lines every 30 s. This is slow;
  use it only for testing.
- `debug`: logs the physics step's state every 10 s.

## Repository layout

```
mods/defilade_perf/          the mod (GDScript, loaded by DefiladeSE)
  main.gd                    entry point: static settings, split policy, node overrides, status files
  panel.gd                   the PERF button and panel
  settings.gd                settings file shared by the window and the battle process
  phys_adapt.gd              30/20 Hz physics step for the battle process
  os_tune.gd                 Windows priority and power throttling
  split_badge.gd             the SPLIT line under the match clock
  split_hint.gd              the lobby warning when there is no split
  overrides/                 subclasses of game classes with one faster method each
DefiladeSE/                  DefiladeSE v1.1.3 (MIT), the mod loader
installer/                   Inno Setup script (defilade-perf.iss, steam.iss)
INSTALL.bat, install.ps1     script installer used by the zip
UNINSTALL.bat, uninstall.ps1
tools/make_release.ps1       builds dist/Defilade_Perf_v<version>.zip
tools/build_installer.ps1    builds dist/DefiladePerf-Setup-v<version>.exe (needs Inno Setup 6)
.github/workflows/release.yml  tags and publishes a release when the version changes
```

## The installer

`installer/defilade-perf.iss` (Inno Setup 6):

- finds the game folder through Steam (the registry, then every library in `libraryfolders.vdf`) and refuses a folder
  without `Defilade.exe`;
- refuses to install or uninstall while `Defilade.exe` is running (including the split's battle process);
- deletes the old `mods\defilade_perf` before copying, so files from older versions do not linger;
- keeps the game's own `libsentry.windows.release.x86_64.dll` once in `_defilade_perf\` before DefiladeSE's loader
  replaces it. It recognises the game's DLL by size (~1.6 MB; the loader is ~40 KB), so it never saves the loader as
  the "original". It can also take the original from the script installer's `_defilade_perf_backup\` or from a manual
  DefiladeSE install's `libsentry_orig.dll`;
- on uninstall, removes the mod and DefiladeSE and puts the original DLL back;
- has an install type *Defilade Perf only*, which leaves an existing DefiladeSE and the DLL untouched.

It needs admin rights, because the game can be under `Program Files`. `/CURRENTUSER` installs without them, for a game
folder elsewhere.

## Building and releasing

```powershell
powershell -ExecutionPolicy Bypass -File tools\make_release.ps1      # dist\Defilade_Perf_v<version>.zip
powershell -ExecutionPolicy Bypass -File tools\build_installer.ps1   # dist\DefiladePerf-Setup-v<version>.exe
```

To publish a release:

1. Set the new version in both `mods/defilade_perf/mod.json` and `VERSION` in `mods/defilade_perf/main.gd`.
2. Add a `## <version>` section to `CHANGELOG.md`.
3. Push to `main`.

The **Release** workflow (`.github/workflows/release.yml`) runs when `mod.json` changes on `main`, or by hand from
the Actions tab. It:

1. checks that the two versions match;
2. skips if the tag `v<version>` already exists;
3. builds the zip and the installer;
4. creates the tag and a GitHub release with both files, using the changelog section as the release notes.

## How it was made

The mod was written by reading the game's shipped scripts for v0.1.250 and measuring with the game's own benchmark
and profiler. The `file:line` references in code comments are to that version and may not match the developers'
current source. This repository contains no game files. The only game code in it is the few methods copied into
`mods/defilade_perf/overrides/`, each changed in one place, so that the overrides return the same results as the game.
