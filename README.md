# Defilade Perf

**A performance mod for Defilade.** It makes big battles run faster by spreading more of the game's work across all
your CPU cores and removing some of the game's most expensive hidden work. It does not change the game's results:
no AI, rule or balance value changes. Each part that replaces game code was checked in game to give exactly the same
answers as the original.

<img src="docs/panel.png" alt="The Defilade Perf panel" width="380" align="right">

- Big RTS battles stay at real speed for much longer, instead of slowing into slow motion.
- No more half-second freezes when the AI lays mines late in long matches.
- Higher fps in the window when the battle runs split (see [What "split" means](#what-split-means)).
- Its own **PERF** button and panel show what is happening and let you turn every part on or off.

Made for **Defilade v0.1.250** on Windows.

> This is a fan-made mod. It is not made or endorsed by RBGames, the developers of Defilade. If something goes wrong,
> uninstall the mod before you report a bug to them.

**Contents:** [Install](#install) · [How to use it](#how-to-use-it) · [What each switch does](#what-each-switch-does) ·
[Reading the status](#reading-the-status) · [What "split" means](#what-split-means) · [Limitations](#limitations) ·
[DefiladeSE](#defiladese-the-mod-loader) · [Results](#results) · [For developers](#for-developers)

<br clear="right">

## Install

### With the installer (recommended)

1. Download **`DefiladePerf-Setup-v<version>.exe`** from the
   [latest release](https://github.com/kn04nd/defilade-perf-mod/releases/latest).
2. Close Defilade and run the installer. Windows may warn you, because the installer is not code-signed. Click
   *More info → Run anyway*.
3. The installer finds the game through Steam. Check the folder, then pick one of these:
   - **Defilade Perf + DefiladeSE mod loader**: choose this if you have never installed Defilade mods.
   - **Defilade Perf only**: choose this if you already have [DefiladeSE](#defiladese-the-mod-loader) installed.
4. Start Defilade from Steam. A **PERF** button shows on the right edge of the screen.

**To uninstall,** go to Windows Settings → Apps → *Defilade Perf* → Uninstall. This puts the game's original files
back. Your settings stay in `%APPDATA%\Godot\app_userdata\Defilade\defilade_perf\`; delete that folder too if you
want them gone.

### From the zip

Download `Defilade_Perf_v<version>.zip` from the same release. Extract it anywhere, close the game, and double-click
`INSTALL.bat`. To remove the mod, use `UNINSTALL.bat`.

### After a game update

A Steam update can undo the install: run the installer again. If the game's version changes, the parts of the mod
that replace game code turn themselves off until the mod is updated. The rest keeps working, because each part checks
that what it changes still exists.

## How to use it

You don't have to do anything: everything that helps is on by default. The panel is there to look at what the mod is
doing and to turn parts off if you want.

- **Click** the PERF button to open or close the panel.
- **Drag** the button to move it. It remembers where you leave it.
- **Button opacity** (at the bottom of the panel) controls how visible the button is when you are not using it. The
  button is fully visible while your mouse is on it or the panel is open.
- **Button text colour:**
  - green: the battle runs split and keeps real time;
  - orange: the battle is a little behind real time, or it is not split;
  - red: the battle is clearly in slow motion;
  - grey: you are not in a match.
- **Restore defaults (best performance)** turns every performance switch back on and the experimental ones off.
- Switches take effect at once, even in a battle that is already running, unless their description says otherwise.

Under the match clock, a short line tells you whether the battle runs split. You can hide it from the panel.

## What each switch does

### Performance switches (all on by default)

| Switch | What it does | Changes how the game plays? |
|---|---|---|
| **Vehicles on every core** | Runs the vehicles' driving on all CPU cores. The game already can, but keeps it off when the PC hosts a battle, including single-player RTS with the split. | No. |
| **Physics 30 → 20 Hz while the match falls behind** | When the battle can't keep up and starts playing in slow motion, its physics steps 20 times a second instead of 30, so it keeps real speed. It goes back to 30 as soon as the PC can carry it. Only in RTS and Survival, never when you control a soldier. | Steps are coarser while it is active. That is the same rate the game itself uses for the window under load. Turn it off if you prefer slow motion. |
| **Faster mine/trench placement test** | The check "can something be dug or placed here?" stops scanning every object ever built in the match. This removes the freezes when the AI lays mines late in long matches. | No: same answers, about 50× faster. |
| **Faster smoke drawing** | Sends all smoke puffs to the graphics card in one go, instead of 2 calls per puff per frame. | No: same picture. |
| **Faster machine-gun nests** | Nests find nearby soldiers without searching empty ground. | No: same targets, 15–25× cheaper search. |
| **Faster outposts** | The same for outpost runners and medics. | No: same decisions. |
| **Cheaper animation when short of frames (visual)** | With the split, when the window drops under 40 fps, soldiers away from the camera move their arms and legs 10 times a second instead of 20. It turns itself off when fps recovers. | Only how distant soldiers look while the fps is low. |
| **Share the cores between window and battle** | With the split, the window uses about 1/3 of the CPU threads and leaves the rest to the battle, so the two don't fight over the same cores. | No. |
| **Window physics at 20 Hz** | With the split, the window updates at 20 Hz, the rate at which the battle sends it updates. | No. |
| **Split in single player (RTS)** | Keeps the game's own split on for single-player RTS. DefiladeSE turns it off by default. Takes effect next match. | No. |
| **Split in multiplayer (host)** | Keeps the game's split on when you host. Takes effect next match. | No. |
| **Higher Windows priority** | Gives the game's battle process "above normal" priority (never "high") and stops Windows from throttling it to save power. Takes effect at game start. | No. |

### Display switches

| Switch | What it does |
|---|---|
| **Show the SPLIT line under the match clock** | Shows or hides the split line. |
| **Warn in the lobby when there is no split** | When you host and the battle won't be split, shows a notice explaining why. |

### Experimental switches (off by default)

| Switch | What it does |
|---|---|
| **EXPERIMENTAL: men's sight on every core** | Turns on a parallel line-of-sight option the game has but never shipped on. It may have bugs. |
| **EXPERIMENTAL: split in quick-match rooms** | Re-enables the split in quick matches. The developers turned it off on purpose. It may cause problems. |

## Reading the status

The top of the panel is live. When the battle runs split, there are two sections: **Battle** (its own process) and
**Window**. Without the split, there is one section: **This process**.

| Line | Meaning |
|---|---|
| **Split:** | Whether the battle runs in its own process. See [the split line](#the-split-line). |
| **Simulation: 0.97× of real time** | How fast the battle runs compared with real time. 1.00× = full speed; under 1.00× = slow motion for everyone. Green ≥ 0.95, orange ≥ 0.85, red below that. |
| **physics 30 Hz / 20 Hz** | How many times a second the battle steps. *"mod's 20 Hz step ON"* means the mod lowered it because the match was falling behind. |
| **fps · physics ms · men, vehicles** | Frames per second, time spent on each physics step, and how many soldiers and vehicles are alive. |
| **Vehicles on every core: ON · phases/s** | How many times a second the vehicles' driving ran on all cores, and how many vehicles each time. 0 phases = not enough vehicles yet (it starts at 6). |
| **Men in parallel (the game's own)** | Whether the game's own multi-core soldier update is running. The mod does not change this. |
| **Cores for the crews: 4 of 12** | How many CPU threads this process uses for its parallel work. *"shared with the battle"* = the window is leaving the rest to the battle. |
| **Faster placement: ON (N tests)** | The placement test is replaced, and how many times it ran. |
| **Faster nests / outposts: ON (N swapped, M calls)** | How many nests or outposts use the faster version, and how many times it ran. *"none in this match"* = there are none yet. |
| **Windows: above-normal priority** | The priority change was applied. |
| Orange warning about the game version | Your game is not v0.1.250, so the parts that replace game code are off. |

### The split line

| Text | Meaning |
|---|---|
| `SOLO SPLIT ON · battle in its own process` | Single player: the battle runs in a separate process. This is the fastest setup. |
| `SPLIT ON · battle in its own process` | You host a multiplayer match and the battle runs in a separate process. |
| `SPLIT OFF · battle in this window` | The window draws the game and runs the battle too. |
| `battle on the host's PC` | You joined someone else's match. Their PC runs the battle. |
| `SPLIT READY` (in the lobby) | The next battle will be split. |
| `NO SPLIT · ...` (in the lobby) | It won't be split, followed by the reason (Frontlines, another player's lobby, "Runs on" set to another PC, a mode the game doesn't split). |

## What "split" means

For single-player RTS, and when you host multiplayer, Defilade can run the battle in a **second, hidden process**.
The game window then only draws what that process sends it, 20 times a second. This lets the battle and the graphics
use different CPU cores, and it is the biggest performance win the game has. The mod keeps the split on, divides the
cores between the two processes, and gives the hidden battle process the priority that the game only gives its
window.

Frontlines, campaign battles and matches you join do not use the split. The mod still helps there with the vehicles,
smoke and the other faster code.

## Limitations

- **Windows only, made for Defilade v0.1.250.** On other game versions, the parts that replace game code stay off.
- **It speeds up the CPU side only.** If your graphics card is the bottleneck (high resolution or settings, few
  soldiers), expect little change.
- **The battle's main thread is still the limit.** Much of each battle step still runs on one core: soldiers and AI
  that the game keeps out of its parallel phase (in vehicles, climbing, carrying, under your direct control), part of
  the vehicles' update, the AI queue, and building the network update. Only the developers can change that code.
- **The gain depends on your CPU.** It is largest on CPUs with many threads and in big battles. Small battles were
  already fast.
- **In multiplayer, only the host gains.** The battle runs on the host's PC. Players who join don't need the mod; if
  they have it, only the window-side switches apply.
- **The 20 Hz physics step** makes the simulation coarser while it is active (see the switch above). Turn it off if
  you prefer slow motion.
- **Crash reports.** DefiladeSE replaces the game's crash-reporting library (Sentry), so while the mod is installed,
  crashes are not reported to the developers. Uninstall and reproduce a crash before you report it to them.
- **Unsigned installer.** Windows SmartScreen may warn the first time you run it.

If you see a desync, a freeze or a crash: open the panel, turn off **Vehicles on every core** and
**Physics 30 → 20 Hz**, and try again. Please open an [issue](https://github.com/kn04nd/defilade-perf-mod/issues)
describing what happened.

## DefiladeSE: the mod loader

Defilade has no official mod support. Its scripts ship sealed inside the game's encrypted data, and the game does not
load mods by itself. **[DefiladeSE](https://www.nexusmods.com/defilade/mods/3)** (Defilade Script Extender & Mod
Menu, MIT license) is the community framework that makes Defilade mods possible:

- It replaces one small library the game loads at startup (`libsentry.windows.release.x86_64.dll`, the crash
  reporter) with a tiny loader. That loader starts DefiladeSE without modifying `Defilade.exe` or `Defilade.pck`.
- DefiladeSE then loads every mod in the game's `mods\` folder and gives them access to the running game. Defilade
  Perf uses this to find the battle, read its state and adjust it, and to write to the game's log.

Without DefiladeSE, Defilade Perf's scripts would never run. That is why the installer includes **DefiladeSE v1.1.3**
(under its MIT license). If you already use DefiladeSE for other mods, choose *Defilade Perf only*.

DefiladeSE has its own mod menu on **F9**. Defilade Perf doesn't use it: everything is in the PERF panel. One thing
to know: DefiladeSE turns the single-player split off by default so that other mods can change the game directly.
Defilade Perf turns it back on, because the split is where most of the speed comes from. If you use a DefiladeSE mod
that needs single-process play, turn off **Split in single player (RTS)** in the PERF panel.

## Results

Measured on an i7-10750H (6 cores / 12 threads) with an RTX 2070 Super, using the game's own benchmark and profiler:

| | Without the mod | With the mod |
|---|---|---|
| Real RTS match, ~250 soldiers: battle speed | ~0.6–0.7× real time | **0.95–0.98×** |
| Benchmark HEAVY (~240 men, ~55 vehicles): battle speed | 0.75× | **0.92×** (~1.0 in heavy fights) |
| Benchmark STANDARD (~140 men): window physics per frame | 42.2 ms | **17.5 ms** |
| Benchmark STANDARD: window work per frame | 37.4 ms | **24.6 ms** |
| AI mine placement check per cell | 1.1–1.4 ms | **0.02–0.03 ms** |

More numbers and how they were measured are in [docs/TECHNICAL.md](docs/TECHNICAL.md).

## For developers

- [docs/TECHNICAL.md](docs/TECHNICAL.md): how the mod works, how the code replacements were verified, the full
  measurements, the repository layout, and how to build and release.
- [NOTES_FOR_DEVELOPERS.md](NOTES_FOR_DEVELOPERS.md): for the Defilade developers. It lists the performance issues
  we found and how each could be fixed in the game itself.

## Credits and license

- **Defilade** © RBGames. The few game methods copied into `mods/defilade_perf/overrides/` (each changed in one
  place) belong to RBGames, are not covered by this repository's license, and will be removed if RBGames asks.
- **[DefiladeSE](https://www.nexusmods.com/defilade/mods/3)** © DefiladeSE Contributors, MIT license
  (`DefiladeSE/LICENSE`).
- **Defilade Perf** by kn04nd. The mod's own code is under the MIT license (see [LICENSE](LICENSE)).
