# Changelog

## 1.0.0
First public release.
- Windows installer (`DefiladePerf-Setup-v1.0.0.exe`): finds the game through Steam, installs the mod with or
  without the DefiladeSE loader, keeps the game's own DLL and puts it back on uninstall (Windows Settings > Apps).
- Everything in English: panel, installer, docs. `INSTALAR.bat`/`DESINSTALAR.bat` are now `INSTALL.bat`/`UNINSTALL.bat`.
- Panel: the battle section also shows the faster nests and outposts.
- Fixed: reading a settings or status file while another process swapped it in could log "Parse JSON failed" and,
  for settings, briefly bring back the defaults in the battle process.
- Repository: README, technical notes, notes for the developers, license, release workflow (tag + GitHub release
  with the installer and the zip when the version changes).

## 0.7.0
- Faster machine-gun nests (`MgNest._pick`) and outposts (`OutpostRunners._think`, `OutpostMedics._think`): they find
  nearby men from the occupied bins only, with the same array as `Game.near`. Were 37 and 49 ms/s late in a real match.
- Cheaper limb animation in a split window under 40 fps (visual only).
- The node overrides only apply on the game version they were written for (v0.1.250).

## 0.6.0
- Own floating PERF button and panel: live status of the window and the split battle, every switch, button opacity.
- Settings in one file, read every second by the split's battle process, so switches reach a running battle.

## 0.5.0
- Fixed: 0.4 set `HullCrew.here = true`, which ran the vehicles one at a time on the main thread. Now the vehicles'
  drive runs on the worker pool.
- Rewritten physics 30 -> 20 Hz step for the battle process (the 0.4 version never triggered).
- Faster mine/trench placement test (`TrenchNet.can_place_surface`) and smoke drawing (`PuffBatch._flush`).
- The window shares the cores with the split battle; window physics at the 20 Hz snapshot rate.
- Above-normal priority and no power throttling for the headless battle process.
- One-step installer through Steam.

## 0.4 and earlier
- First versions: vehicles and men's sight on every core on the host, the SPLIT line under the match clock, split
  diagnostics.
