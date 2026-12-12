@echo off
title Path of Exile 2 helper
rem Double-click this file. It runs the PowerShell helper next to it.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0windows\poe2.ps1" %*
if errorlevel 1 pause
