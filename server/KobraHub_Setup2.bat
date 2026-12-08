@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0KobraHub_Setup2.ps1"
timeout /t 30
