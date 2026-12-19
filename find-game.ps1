# Finds the Defilade install folder from Steam's library list. Used by install.ps1 and uninstall.ps1.
function Find-DefiladeDir {
    $steam = @()
    foreach ($key in @("HKCU:\Software\Valve\Steam", "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam", "HKLM:\SOFTWARE\Valve\Steam")) {
        $p = Get-ItemProperty $key -ErrorAction SilentlyContinue
        if ($p.SteamPath) { $steam += $p.SteamPath }
        if ($p.InstallPath) { $steam += $p.InstallPath }
    }
    $libs = @()
    foreach ($s in ($steam | Select-Object -Unique)) {
        $s = $s -replace "/", "\"
        $libs += $s
        $vdf = Join-Path $s "steamapps\libraryfolders.vdf"
        if (Test-Path $vdf) {
            foreach ($m in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) {
                $libs += ($m.Groups[1].Value -replace "\\\\", "\")
            }
        }
    }
    $libs += "D:\SteamLibrary", "C:\Program Files (x86)\Steam", "E:\SteamLibrary"
    foreach ($l in ($libs | Select-Object -Unique)) {
        $d = Join-Path $l "steamapps\common\Defilade"
        if (Test-Path "$d\Defilade.exe") { return $d }
    }
    return $null
}
