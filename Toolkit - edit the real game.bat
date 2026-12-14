@echo off
rem Opens the Bramblemoor Toolkit on the game's own files (not a mods folder).
rem Put Godot 4.3 (the standard Windows download, unzipped) in the "godot" folder next to this file.
cd /d "%~dp0"
set GODOT=
for %%f in (godot\Godot_v4*_win64.exe) do set GODOT=%%f
if not defined GODOT (
  echo Can't find Godot. Unzip Godot 4.3 for Windows into the "godot" folder next to this file.
  pause
  exit /b 1
)
start "" "%GODOT%" --path . -- --toolkit
