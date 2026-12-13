@echo off
title Path of Exile 2 helper
rem Double-click this file. It runs the PowerShell helper next to it.
rem Everything is on ONE line so updating this file while it runs is safe.
(powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0windows\poe2.ps1" %* && exit /b 0) || (pause & exit /b 1)
