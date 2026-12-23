@echo off
cd /d "%~dp0"
set "engine=.runtime\Godot.exe"
if not exist "%engine%" set "engine=godot"
if not exist ".godot\imported\Jersey10.ttf-*.fontdata" "%engine%" --headless --import
"%engine%" --path . %*
