@echo off
rem Double-click to build dist\DivineDailies-v<version>-<commit>.zip for testers.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0make-zip.ps1"
if errorlevel 1 echo Building the zip failed.
pause
