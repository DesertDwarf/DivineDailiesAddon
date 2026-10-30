@echo off
rem Double-click to install the current build into the AddOns folders in deploy-targets.txt.
rem Add -WhatIf to only show what would happen.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0deploy.ps1" %*
if errorlevel 1 echo Deploying failed.
pause
