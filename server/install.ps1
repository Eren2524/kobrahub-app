# KobraHub Server - Einrichtung auf dem Claude-PC (Windows)
# Ausfuehren in PowerShell:  powershell -ExecutionPolicy Bypass -File install.ps1
$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $here

Write-Host "== KobraHub Einrichtung ==" -ForegroundColor Cyan

# 1) Python pruefen
$py = (Get-Command python -ErrorAction SilentlyContinue)
if (-not $py) {
    Write-Host "Python fehlt - wird per winget installiert..." -ForegroundColor Yellow
    winget install -e --id Python.Python.3.12 --accept-source-agreements --accept-package-agreements
    $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
}

# 2) Virtuelle Umgebung + Pakete
if (-not (Test-Path ".venv")) { python -m venv .venv }
& .\.venv\Scripts\python.exe -m pip install --upgrade pip -q
& .\.venv\Scripts\python.exe -m pip install -r requirements.txt -q

# 3) Slicer suchen
$slicers = @(
  "C:\Program Files\AnycubicSlicerNext\AnycubicSlicerNext.exe",
  "C:\Program Files\OrcaSlicer\orca-slicer.exe"
)
$found = $slicers | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($found) { Write-Host "Slicer gefunden: $found" -ForegroundColor Green }
else {
  Write-Host "Kein Slicer gefunden - OrcaSlicer wird installiert..." -ForegroundColor Yellow
  winget install -e --id SoftFever.OrcaSlicer --accept-source-agreements --accept-package-agreements
}

# 4) Firewall fuer die App (nur privates Netz / Tailscale)
if (-not (Get-NetFirewallRule -DisplayName "KobraHub 8939" -ErrorAction SilentlyContinue)) {
  New-NetFirewallRule -DisplayName "KobraHub 8939" -Direction Inbound -Protocol TCP -LocalPort 8939 -Action Allow -Profile Private | Out-Null
}

# 5) Autostart beim Anmelden
$startup = [Environment]::GetFolderPath("Startup")
$lnk = Join-Path $startup "KobraHub Server.lnk"
$ws = New-Object -ComObject WScript.Shell
$s = $ws.CreateShortcut($lnk)
$s.TargetPath = Join-Path $here "start_kobrahub.bat"
$s.WorkingDirectory = $here
$s.WindowStyle = 7
$s.Save()

Write-Host ""
Write-Host "Fertig! Server startet jetzt. Den API-Schluessel aus dem Fenster in der App eintragen." -ForegroundColor Green
Start-Process (Join-Path $here "start_kobrahub.bat")
