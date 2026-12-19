# DefiladeSE — Defilade Script Extender & Mod Menu (v1.1.3)

**DefiladeSE** is a lightweight, open Script Extender, Mod Loader, Mod Configuration Menu (MCM), and Live Inspector framework for **Defilade Early Access (`v0.1.238+`)** and **Defilade Demo** (Godot Engine 4.7.1).

Built strictly on Godot's official GDExtension C ABI — **zero `Defilade.exe` patching, zero `Defilade.pck` modification, zero `.bat` installers**, 100% Vortex and Manual drag-and-drop compatible.

---

## Installation (Vortex or Manual)

### Option A — Vortex (Recommended)
1. Click **Mod Manager Download** (or drag `DefiladeSE_v1.1.3.zip` into Vortex) and enable the mod.
2. Vortex automatically deploys the files to your Defilade root directory and backs up the original `libsentry.windows.release.x86_64.dll` for clean one-click uninstall.
3. Launch Defilade and press **`F9`** in-game to open the Mod Menu.

### Option B — Manual Installation (Drag & Drop)
1. Open your Defilade installation folder (e.g. `C:\Program Files (x86)\Steam\steamapps\common\Defilade` for Early Access, or `...\Defilade Demo` for the Demo).
2. *(Optional)* To keep original Sentry crash telemetry active alongside DefiladeSE, rename the existing `libsentry.windows.release.x86_64.dll` to `libsentry_orig.dll` first. (Not required—DefiladeSE also runs cleanly standalone.)
3. Extract the contents of `DefiladeSE_v1.1.3.zip` directly into your Defilade root folder (overwrite `libsentry.windows.release.x86_64.dll` when prompted).
4. Launch Defilade via Steam and press **`F9`** in-game.

### Uninstallation
- **Vortex:** Disable or Remove the mod in Vortex.
- **Manual:** Delete `mods\DefiladeSE` and `libsentry.windows.release.x86_64.dll`, then either rename `libsentry_orig.dll` back or click **Steam → Properties → Installed Files → Verify integrity of game files**.

## What's New in v1.1.3
- **Fixed False Online MP Detection in Early Access Solo / Skirmish (`SoloSplit` Loopback):** Defilade Early Access spawns a local headless worker process (`SoloSplit`) connected over `127.0.0.1:24850..24873` even during solo Skirmish & RTS matches. `DefiladeSE v1.1.3` now automatically switches single-player matches to authoritative single-process mode (`SoloSplit.on = false`, toggleable in `F9` settings) so mods apply changes directly without being overwritten by child-process snapshots, and explicitly excludes all `SoloSplit` loopback states from `api.is_online_mp()` (plus verifies `MP_SPLIT.i.active` before flagging split MP).
- **New Modder API Helper:** Added `api.is_solo_split_active() -> bool` so mods can distinguish Early Access local `SoloSplit` loopback from genuine Online/LAN Multiplayer.

## What's New in v1.1.2
- **Defilade Early Access (`v0.1.238`, Godot `4.7.1-stable`) Full Compatibility:** Verified native Windows Zero-CRT DLL + macOS Universal dylib chaining and core runtime across all 13 Early Access game modes including **Campaign** 3D battles.
- **Improved Match Lifecycle Detection (`api.is_in_match()`):** Accurately detects active 3D battles across Skirmish, RTS, Conquest, Trenches, Operations, Survival, Siege, Sandbox, Battle Royale, Search & Destroy, and Campaign live battles while excluding Main Menu backdrops and the Campaign Strategic War Map.
- **Official Online Multiplayer Detection (`api.is_online_mp()`):** Added a unified multiplayer detection helper powered by Early Access's `NetSession` (`res://scripts/core/net.gd`), `NetGame`, and Godot's `MultiplayerAPI` so mods can safely lock single-player cheats/physics tweaks during real Online/LAN multiplayer with zero false positives in Solo Skirmish, RTS, or Campaign.

## What's New in v1.1.1
- **Universal Windows 10 / 11 Compatibility (Zero-CRT Native Bootstrap):** Rebuilt `libsentry.windows.release.x86_64.dll` (`29 KB`) with **zero C Runtime / UCRT / VC++ Redistributable dependencies** (imports `KERNEL32.dll` only, baseline `x86-64` ISA) — fixes silent load failures on Windows 10 systems missing updated UCRT / VC++ runtimes.
- **Full UTF-16 Unicode Path Support:** Switched the native bootstrap from ANSI to full wide-character Win32 APIs (`*W`) so non-English / Cyrillic / Turkish / Polish / CJK / accented Steam folders and Windows usernames load cleanly without silent failures.
- **Read-Only / UAC Folder Fallback:** If `Program Files (x86)` blocks log writes on Windows 10, both native and runtime logs automatically fall back to `%APPDATA%\Godot\app_userdata\Defilade\` instead of failing silently, and the bootstrap now searches DLL dir, EXE dir, and `%APPDATA%` for `DefiladeSE.gd`.

## What's New in v1.1.0
- **Centralized Collapsible & Draggable Mod Dock:** Replaces bulky per-mod top-left badges with one compact `Mods (N) v` pill positioned clear of Defilade's `MENU / TIPS / PAUSE` bar and Unit Roster. Drag it anywhere on screen (saved persistently), auto-fades when idle, opens a clean quick-action drawer for all registered mods, right-click opens F9 directly, or click **Hide Dock** for 0 px hotkeys-only mode.
- **Centralized Toast Notification Stack:** Click-through top-center notification stack (`api.notify(...)` / `api.show_toast(...)`, max 4 concurrent toasts with smooth fade-out) so mod alerts never pile up or block combat clicks.
- **New Modder API (API v2):** `api.register_quick_button(id, label, hotkey, callback, order)`, `api.unregister_quick_button(id)`, `api.notify(msg, kind, duration)`, `api.show_toast(...)`.

See `docs/MODDER_SDK_GUIDE.md` for the full Modder API reference.
