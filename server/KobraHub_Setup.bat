@echo off
rem KobraHub Setup - fragt einmal nach Administrator-Rechten (Firewall)
net session >nul 2>&1
if %errorlevel% neq 0 (
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0KobraHub_Setup.ps1"
timeout /t 20
