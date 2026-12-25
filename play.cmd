@echo off
rem Refreshes Godot's class list, then starts the game. A plain "godot --path game"
rem skips the refresh, so new class_name scripts fail with "not declared" errors.
rem
rem Usage: play [extra Godot arguments]
rem   set GODOT=C:\path\to\godot_console.exe   to use another Godot 4.8
setlocal
if not defined GODOT set "GODOT=D:\tools\godot\Godot_v4.8-stable_win64_console.exe"
if not exist "%GODOT%" (
  echo Godot was not found at "%GODOT%". Set GODOT to your Godot 4.8 console exe.
  pause
  exit /b 1
)
set "IMPORT_LOG=%TEMP%\harbor-hook-import.log"

echo Preparing the project...
"%GODOT%" --headless --import --path "%~dp0game" >"%IMPORT_LOG%" 2>&1
if errorlevel 1 (
  type "%IMPORT_LOG%"
  echo The import failed, so the game was not started.
  pause
  exit /b 1
)

"%GODOT%" --path "%~dp0game" %*
