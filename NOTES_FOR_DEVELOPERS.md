# Notes for the Defilade developers

Hi! These are the performance issues we found while making Defilade Perf for **v0.1.250**, with how the mod works
around each one and how it could be fixed properly in the game. The mod can only do what a GDScript mod can do from
the outside: change static variables, and swap a node's script for a subclass. A fix in the game itself would be
simpler and safer.

About the references:

- `file:line` references are to the v0.1.250 scripts as we read them. Line numbers may not match your source;
  function names will.
- "ms/s" means milliseconds of the battle's main thread per second of play.
- All measurements were taken on an i7-10750H (6 cores / 12 threads) with the game's own profiler and benchmark.

## 1. `Game.near` visits every bin of the search square (biggest single win)

`Game.near(at, radius)` (`game.gd:37088`) loops over every 4 m bin of the `(2r+1)²` square around `at`, whether or not
anyone is in it.

| Caller | Radius | Bin lookups per call |
|---|---|---|
| `MgNest._pick` (every `LOOK` = 0.55 s per manned nest) | 78 m | 1,681 |
| `OutpostRunners._think` (twice a second per outpost) | 55 m | 841 |
| `OutpostMedics._think` | 75 m | 1,521 |
| `OutpostAid.widen`, called by the medics' `_think` | 150 m | 5,929 |

In a 30-minute RTS match at about 335 men, the profiler showed **"nest" at 37 ms/s and "outposts" at 49 ms/s**.

**Suggested fix:** when the square has more bins than `_bins` has entries, loop over the occupied bins instead.
Collect the keys that fall inside the square, sort them by `(dz, dx)` to keep today's order, and concatenate. The mod's
version (`overrides/runners_fast.gd`, `_dp_near`) returns the exact same array: 9 × 400 random queries with radii of
7–150 m gave 0 differences and ran 15–25× faster. Putting that logic inside `Game.near` itself would speed up every
caller, not only the four that the mod can reach.

## 2. `TrenchNet.can_place_surface` scans every box ever made

At the end, `can_place_surface` (`trench.gd:4492`) tests the cell against all of `arena.boxes`. Boxes are only marked
dead, never removed, so the scan grows all match long. The AI pays for it on every candidate cell:
`RtsMines._ring` tries up to 35 cells per flag and base, and the engineer tries every cell of its arcs. This causes
the **120–580 ms hitches** logged as `[mines] ... stakes a mine` late in long RTS matches.

**Suggested fix:** test only the boxes that `Arena.box_indices_in(Rect2(...))` returns around the cell. Boxes only
shrink or move up after they are listed, so the result is identical. Measured: 6 × 3000 random cells with about
2400–3100 boxes gave 0 differences, and each cell went from 1.1–1.4 ms to 20–27 µs. Compacting `arena.boxes`, or
skipping dead boxes early, would also help everywhere else that walks the array.

## 3. Vehicles' parallel drive is off on every network host, including the split's battle

`HullCrew` keeps `Vehicle._tick_b` off the worker pool on any network host (`HOST_SHIP = false`, `hull_crew.gd:83`).
The SoloSplit headless battle is a host, so single-player RTS with the split never gets the parallel drive.

With `mp_on = true`, `here = false` and `min_hulls = 6`, vehicle cost in the HEAVY benchmark went from 172 to
127–146 ms/s, and the drive part in STANDARD went from 48 to 19 ms/s. We saw no problems in solo-split play, but we
have only tested online multiplayer lightly.

Note that `here = true` runs the same work one vehicle at a time on the main thread (`hull_crew.gd:221-223`). An early
version of the mod made that mistake.

**Suggested fix:** allow the parallel drive on hosts, at least on the SoloSplit battle, if there is no known reason
against it.

## 4. The battle process never steps physics down; only the puppet window does

When a puppet window falls behind, the game drops it to 20 Hz. The process that actually simulates the battle stays at
30 Hz and plays in slow motion instead: **0.62–0.85× real time at about 240 men**, which every player in the match
feels.

The mod (`phys_adapt.gd`) steps RTS-like battles (RTS, Survival) down to 20 Hz after 3 s under 0.9× real time. It goes
back to 30 Hz after 10 s when the frame rate has 25% headroom. With that, HEAVY went from 0.75× to 0.92× real time
(about 1.0 in the heaviest fights), and a real 250-man match went from about 0.65× to 0.95–0.98×.

**Suggested fix:** use the same adaptive step for the authoritative process in large RTS-like matches.

## 5. Both split processes use a full-size worker pool

The window and the headless battle each run a 12-thread pool on a 12-thread CPU, so the battle's tick waits on crews
that compete with the window's. `SoloSplit._hold_crews` / `--splitcrews` exist, but nothing sets them by default.

The mod limits the window's `TickCrew/PoseCrew/NetPack.tasks` to about a third of the threads (minimum 2) while it
shows a split battle, and puts the values back afterwards.

**Suggested fix:** give `--splitcrews` a default, such as one third for the window and the rest for the battle.

## 6. The headless battle runs at normal priority

The engine raises its window to ABOVE_NORMAL, but the split's headless battle, which is the process that limits the
simulation, stays at NORMAL. Windows can also apply EcoQoS power throttling to it.

The mod sets ABOVE_NORMAL and turns off power throttling (`SetProcessInformation(ProcessPowerThrottling)`) for both
processes.

**Suggested fix:** do the same for the headless child.

## 7. The puppet window runs physics at 30 Hz with 20 Hz snapshots

The battle sends snapshots at `SNAP_HZ` = 20, but the puppet window applies them at 30 Hz until it falls behind.
Setting `WindowTick.hold = 20` gave the window a third fewer ticks without a visible difference. Window physics in the
STANDARD benchmark went from 42.2 to 17.5 ms/frame, together with item 5.

## 8. `PuffBatch._flush` makes two RenderingServer calls per smoke puff per frame

`set_instance_transform` and `set_instance_color` are each queued to the render thread separately, which comes to
about 3000 queued calls a frame in a big fight. Writing the rows into one `PackedFloat32Array` and setting
`MultiMesh.buffer` once gives the same picture. Checked on about 30,000 flushes, float by float.

## 9. Limb animation in a puppet window under load

At about 336 men, animation was the puppet window's second-largest cost (about 125 ms/s). The mod sets
`Soldier.lab_pose_every = 2` while the window is under 40 fps, which updates limbs at 10 Hz instead of 20 for men who
are not frame-posed. This could be an automatic quality step in the game.

## 10. What we could not touch: the serial part of the battle tick

These still run serially on the battle's main thread and are the largest remaining costs at 300+ men:

- men and minds that are kept out of the parallel phase (in vehicles, climbing, carrying, under player micro...;
  `soldier.gd:10297`, `soldier_brain.gd:4363`);
- `Vehicle._tick_a` and `_tick_c`;
- the AI queue;
- building the network snapshot (`NetPack` helps, but assembling the snapshot is still serial).

Thank you for Defilade, and for building `DefiladeCrew`, `TickCrew` and the split in the first place. They are what
made most of this possible. We are happy to share more measurements or test builds.
