@echo off
rem Opens Project Zomboid through Steam, so the launch options saved there are used
rem (debug mode and ZombieBuddy), and goes straight into your last save (Human Nature's
rem HN_Reload.lua reads the word left below). Double-click it.
rem   test-game.bat menu    stops at the main menu instead
rem   test-game.bat check   only looks
setlocal
set "VER="
for /f "tokens=2 delims==" %%v in ('%SystemRoot%\System32\findstr.exe /b /c:"modversion=" "%~dp0Contents\mods\HumanNature\42\mod.info"') do set "VER=%%v"
echo Human Nature v%VER%

"%SystemRoot%\System32\tasklist.exe" /fi "imagename eq ProjectZomboid64.exe" /nh 2>nul | "%SystemRoot%\System32\find.exe" /i "ProjectZomboid64.exe" >nul
if not errorlevel 1 (
    echo.
    echo Zomboid is already open. Close it first, or it keeps running the old version.
    if /i not "%~1"=="check" pause
    exit /b 1
)

if /i "%~1"=="check" (
    echo Ready: Zomboid is not running.
    exit /b 0
)

if /i not "%~1"=="menu" (
    if not exist "%USERPROFILE%\Zomboid\mod_storage\humannature\" mkdir "%USERPROFILE%\Zomboid\mod_storage\humannature"
    >"%USERPROFILE%\Zomboid\mod_storage\humannature\HumanNature_reload.txt" echo start
)

echo Opening Zomboid...
start "" "steam://rungameid/108600"
exit /b 0
