# Builds dist\DefiladePerf-Setup-v<version>.exe with Inno Setup 6 (https://jrsoftware.org/isinfo.php).
#   powershell -ExecutionPolicy Bypass -File tools\build_installer.ps1
# The version comes from mods\defilade_perf\mod.json and must match VERSION in main.gd.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$version = (Get-Content (Join-Path $root "mods\defilade_perf\mod.json") -Raw | ConvertFrom-Json).version
$m = Select-String (Join-Path $root "mods\defilade_perf\main.gd") -Pattern '^const VERSION := "(.+)"'
if (-not $m -or $m.Matches[0].Groups[1].Value -ne $version) {
    throw "mod.json says $version but main.gd's VERSION does not match"
}

$iscc = @(
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $iscc) { throw "ISCC.exe not found: install Inno Setup 6" }

& $iscc "/DAppVersion=$version" (Join-Path $root "installer\defilade-perf.iss")
if ($LASTEXITCODE -ne 0) { throw "ISCC failed ($LASTEXITCODE)" }
Write-Host "wrote $(Join-Path $root "dist\DefiladePerf-Setup-v$version.exe")" -ForegroundColor Green
