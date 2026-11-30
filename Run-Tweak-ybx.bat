@echo off
setlocal
set "SCRIPT=%~dp0PC-Tweak-Assistant.ps1"
if not exist "%SCRIPT%" (
  echo PC-Tweak-Assistant.ps1 was not found beside this launcher.
  pause
  exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%"
endlocal
