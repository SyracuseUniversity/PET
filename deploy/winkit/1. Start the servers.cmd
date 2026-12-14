@echo off
rem PET: the servers for a demonstration (.\PET up: TAK Server, the chain and
rem the gateway), in a window that stays open until you close it.
title PET 1. Start the servers
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0pet-win.ps1" up -Hold
