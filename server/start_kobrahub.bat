@echo off
title KobraHub Server
cd /d "%~dp0"
:loop
".venv\Scripts\python.exe" kobrahub_server.py
echo Server beendet - Neustart in 5 Sekunden...
timeout /t 5 >nul
goto loop
