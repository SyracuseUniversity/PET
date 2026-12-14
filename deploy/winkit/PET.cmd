@echo off
rem PET's Windows kit (D115, 2): the one entry point. In a Terminal opened in
rem this folder, type .\PET and a command (.\PET help lists them). PowerShell's
rem execution policy is bypassed for pet-win.ps1 only, in this one run;
rem nothing about Windows' own policy changes.
if "%~1"=="" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0pet-win.ps1" help -Hold
    exit /b
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0pet-win.ps1" %*
exit /b
