@echo off
rem PET: the phone on its USB cable linked to the servers (.\PET phone), in a
rem window that stays open. Run it again to recover.
title PET 2. Connect the phone
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0pet-win.ps1" phone -Hold
