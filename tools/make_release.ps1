# Builds dist\Defilade_Perf_v<version>.zip from the repository: the mod, DefiladeSE, the installers and the docs.
#   powershell -ExecutionPolicy Bypass -File tools\make_release.ps1
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$version = (Get-Content (Join-Path $root "mods\defilade_perf\mod.json") -Raw | ConvertFrom-Json).version
$dist = Join-Path $root "dist"
New-Item -ItemType Directory -Force $dist | Out-Null
$out = Join-Path $dist "Defilade_Perf_v$version.zip"
if (Test-Path $out) { Remove-Item $out }

$include = @("mods", "DefiladeSE", "docs", "INSTALL.bat", "UNINSTALL.bat", "install.ps1", "uninstall.ps1", "find-game.ps1",
    "README.md", "NOTES_FOR_DEVELOPERS.md", "CHANGELOG.md", "LICENSE")
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::Open($out, "Create")
try {
    foreach ($item in $include) {
        $path = Join-Path $root $item
        $files = if (Test-Path $path -PathType Container) { Get-ChildItem $path -Recurse -File } else { Get-Item $path }
        foreach ($f in $files) {
            $rel = $f.FullName.Substring($root.Length + 1).Replace("\", "/")
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, $rel, "Optimal")
        }
    }
} finally { $zip.Dispose() }
Write-Host "wrote $out" -ForegroundColor Green
