@echo off
rem Startet WinDebloat (fordert automatisch Administratorrechte an)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0WinDebloat.ps1"
