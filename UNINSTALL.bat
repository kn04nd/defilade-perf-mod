@echo off
rem Removes DefiladeSE + Defilade Perf and puts the game's own DLL back. Close the game first.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall.ps1" %*
echo.
pause
