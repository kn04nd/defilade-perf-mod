# Installs DefiladeSE + Defilade Perf into the Defilade folder. Run with the game closed:
#   double-click INSTALL.bat, or: powershell -ExecutionPolicy Bypass -File install.ps1
# The game folder is found from Steam; pass -GameDir "<folder with Defilade.exe>" if it is not.
# Undo with uninstall.ps1 (or Steam > Defilade > Properties > Installed Files > Verify integrity).
param(
    [string]$GameDir = "",
    [string]$SeDir = ""   # DefiladeSE v1.1.3 (MIT); by default the copy shipped next to this script
)
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here "find-game.ps1")
$dll = "libsentry.windows.release.x86_64.dll"
if (-not $SeDir) { $SeDir = Join-Path $here "DefiladeSE" }
if (-not $GameDir) { $GameDir = Find-DefiladeDir }

if (-not $GameDir -or -not (Test-Path "$GameDir\Defilade.exe")) {
    throw "Defilade.exe not found. Run again with -GameDir `"<folder with Defilade.exe>`" (Steam > Defilade > Manage > Browse local files)."
}
if (Get-Process -Name Defilade -ErrorAction SilentlyContinue) { throw "Close Defilade first." }
if (-not (Test-Path "$SeDir\$dll") -or -not (Test-Path "$SeDir\mods\DefiladeSE")) { throw "DefiladeSE not found in $SeDir" }
if (-not (Test-Path "$here\mods\defilade_perf\main.gd")) { throw "mods\defilade_perf not found next to install.ps1" }
Write-Host "game folder: $GameDir"

# Keep the game's own Sentry library once, so uninstall.ps1 can put it back.
$backup = Join-Path $GameDir "_defilade_perf_backup"
New-Item -ItemType Directory -Force $backup | Out-Null
if (-not (Test-Path "$backup\$dll")) {
    Copy-Item "$GameDir\$dll" "$backup\$dll"
    Write-Host "original $dll kept in $backup"
}

Copy-Item "$SeDir\$dll" "$GameDir\$dll" -Force
New-Item -ItemType Directory -Force "$GameDir\mods" | Out-Null
Copy-Item "$SeDir\mods\DefiladeSE" "$GameDir\mods\" -Recurse -Force
Copy-Item "$here\mods\defilade_perf" "$GameDir\mods\" -Recurse -Force
Write-Host "installed: DefiladeSE + mods\defilade_perf in $GameDir" -ForegroundColor Green
Write-Host "start the game from Steam: the PERF button shows on the right edge of the screen; click it for the panel."
