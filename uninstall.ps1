# Removes DefiladeSE + Defilade Perf and puts the game's own Sentry library back. Run with the game closed:
#   double-click UNINSTALL.bat, or: powershell -ExecutionPolicy Bypass -File uninstall.ps1
param([string]$GameDir = "")
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $here "find-game.ps1")
if (-not $GameDir) { $GameDir = Find-DefiladeDir }
if (-not $GameDir -or -not (Test-Path "$GameDir\Defilade.exe")) {
    throw "Defilade.exe not found. Run again with -GameDir `"<folder with Defilade.exe>`"."
}
$dll = "libsentry.windows.release.x86_64.dll"
$backup = Join-Path $GameDir "_defilade_perf_backup"

if (Get-Process -Name Defilade -ErrorAction SilentlyContinue) { throw "Close Defilade first." }
Write-Host "game folder: $GameDir"
if (Test-Path "$backup\$dll") {
    Copy-Item "$backup\$dll" "$GameDir\$dll" -Force
    Remove-Item $backup -Recurse -Force
    Write-Host "original $dll restored"
} else {
    Write-Host "no backup found: use Steam > Verify integrity of game files to restore $dll"
}
foreach ($m in @("defilade_perf", "DefiladeSE")) {
    if (Test-Path "$GameDir\mods\$m") { Remove-Item "$GameDir\mods\$m" -Recurse -Force; Write-Host "removed mods\$m" }
}
if ((Test-Path "$GameDir\mods") -and -not (Get-ChildItem "$GameDir\mods")) { Remove-Item "$GameDir\mods" }
Write-Host "done" -ForegroundColor Green
