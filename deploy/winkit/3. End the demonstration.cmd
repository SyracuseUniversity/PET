@echo off
rem PET: the record list saved, then everything stopped (.\PET end), in a
rem window that stays open. Safe to run again.
title PET 3. End the demonstration
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0pet-win.ps1" end -Hold
