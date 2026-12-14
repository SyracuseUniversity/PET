@echo off
rem PET: BlueStacks' instance linked to the servers (.\PET bluestacks), in a
rem window that stays open. Run it again to recover.
title PET 2. Connect BlueStacks
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0pet-win.ps1" bluestacks -Hold
