@echo off
rem Installs DefiladeSE + Defilade Perf. Close the game first.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
echo.
pause
