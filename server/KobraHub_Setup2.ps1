# KobraHub Setup Teil 2: Slicer-Profile korrigieren + FarolPrint (Drucker-Bruecke) ohne Docker
$ErrorActionPreference = "Continue"
$ProgressPreference = "SilentlyContinue"
$dl = Join-Path $env:USERPROFILE "Downloads"
Start-Transcript -Path (Join-Path $dl "KobraHub_Setup2.log") -Force | Out-Null
$dir = "C:\KobraHub"
function Step($t) { Write-Host ""; Write-Host "== $t ==" -ForegroundColor Cyan }

Step "1/4 Slicer-Profile"
$names = @{}
foreach ($root in "$env:APPDATA\AnycubicSlicerNext\system", "$env:APPDATA\AnycubicSlicerNext\user", "C:\Program Files\AnycubicSlicerNext\resources\profiles") {
  Get-ChildItem $root -Recurse -Filter *.json -ErrorAction SilentlyContinue | ForEach-Object {
    try { $j = Get-Content $_.FullName -Raw | ConvertFrom-Json } catch { return }
    if ($j.name -and $j.type -eq "filament") { $names[$j.name] = 1 }
  }
}
$pla = $names.Keys | Where-Object { $_ -match "^Anycubic PLA" -and $_ -match "Kobra 4" -and $_ -notmatch "Silk|Matte|\+|Glow|HS" } | Sort-Object | Select-Object -First 1
if (-not $pla) { $pla = $names.Keys | Where-Object { $_ -match "^Anycubic PLA" -and $_ -notmatch "Silk|Matte|\+|Glow" } | Sort-Object | Select-Object -First 1 }
if (-not $pla) { $pla = $names.Keys | Where-Object { $_ -match "Generic PLA" } | Select-Object -First 1 }
Write-Host "PLA-Profile gefunden:"; $names.Keys | Where-Object { $_ -match "PLA" -and $_ -match "Kobra 4|Generic PLA$|^Anycubic PLA$" } | Sort-Object | ForEach-Object { Write-Host "  $_" }
Write-Host "Gewaehlt: $pla"
$cfgPath = Join-Path $dir "config.json"
$cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json
$cfg | Add-Member -Force filament_profile $pla
$cfg | Add-Member -Force process_profiles ([pscustomobject]@{
  fein     = "0.12mm High Quality @Anycubic Kobra 4 0.4 nozzle"
  standard = "0.20mm Standard @Anycubic Kobra 4 0.4 nozzle"
  schnell  = "0.28mm Standard @Anycubic Kobra 4 0.4 nozzle"
})
[IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding $false))
Write-Host "OK"

Step "2/4 Bun installieren"
$bun = Join-Path $env:USERPROFILE ".bun\bin\bun.exe"
if (-not (Test-Path $bun)) { powershell -NoProfile -ExecutionPolicy Bypass -Command "irm bun.sh/install.ps1 | iex" }
if (Test-Path $bun) { Write-Host "OK: $(& $bun --version)" } else { Write-Host "FEHLER: Bun fehlt" -ForegroundColor Red }
$env:Path = (Split-Path $bun) + ";" + $env:Path

Step "3/4 FarolPrint herunterladen und bauen (dauert ein paar Minuten)"
$fp = "C:\FarolPrint"
$rel = Invoke-RestMethod "https://api.github.com/repos/riccardoalv/farolprint/releases/latest" -Headers @{ "User-Agent" = "KobraHub" }
$tag = $rel.tag_name
Write-Host "Version $tag"
$zip = Join-Path $env:TEMP "farolprint.zip"
Invoke-WebRequest "https://codeload.github.com/riccardoalv/farolprint/zip/refs/tags/$tag" -OutFile $zip -UseBasicParsing
$tmp = Join-Path $env:TEMP "farolprint_src"
Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
Expand-Archive $zip $tmp -Force
$src = Get-ChildItem $tmp | Select-Object -First 1
New-Item -ItemType Directory -Force $fp | Out-Null
robocopy $src.FullName $fp /E /NFL /NDL /NJH /NJS /XD data | Out-Null
Set-Location $fp
$env:HUSKY = "0"
& $bun install 2>&1 | Select-Object -Last 5
& $bun run --filter "@farolprint/shared" --filter "@farolprint/kobra-protocol" --filter "@farolprint/i18n" build 2>&1 | Select-Object -Last 5
& $bun run --filter "@farolprint/web" build 2>&1 | Select-Object -Last 5
Set-Location "$fp\apps\api"
& $bun x prisma generate 2>&1 | Select-Object -Last 3
if (Test-Path "$fp\apps\web\dist\index.html") { Write-Host "OK: Web gebaut" } else { Write-Host "WARNUNG: Web-Oberflaeche nicht gebaut" -ForegroundColor Yellow }

Step "4/4 Starter + Autostart"
$ts = $null; $tsExe = "C:\Program Files\Tailscale\tailscale.exe"
if (Test-Path $tsExe) { $ts = (& $tsExe ip -4 2>$null | Select-Object -First 1) }
$starter = @"
@echo off
title FarolPrint (Kobra-Bruecke)
set NODE_ENV=production
set FAROLPRINT_DATA_DIR=$fp\data
set FAROLPRINT_PORT=7100
set FAROLPRINT_WEB_DIR=$fp\apps\web\dist
set BETTER_AUTH_URL=http://localhost:7100
set FAROLPRINT_EXTRA_ORIGINS=http://$($ts):7100,http://127.0.0.1:7100
cd /d "$fp\apps\api"
:loop
"$bun" src/main.ts
echo FarolPrint beendet - Neustart in 5 Sekunden...
timeout /t 5 >nul
goto loop
"@
New-Item -ItemType Directory -Force "$fp\data" | Out-Null
Set-Content "$fp\start_farolprint.bat" $starter -Encoding ASCII
$startup = [Environment]::GetFolderPath("Startup")
$ws = New-Object -ComObject WScript.Shell
$s = $ws.CreateShortcut((Join-Path $startup "FarolPrint.lnk"))
$s.TargetPath = "$fp\start_farolprint.bat"; $s.WorkingDirectory = "$fp\apps\api"; $s.WindowStyle = 7; $s.Save()

Get-Process bun -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Process "$fp\start_farolprint.bat"
# KobraHub-Server mit neuer Konfiguration neu starten (Schleife im Fenster startet ihn automatisch neu)
Get-Process python -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$dir*" } | Stop-Process -Force
Start-Sleep 20
try { Invoke-WebRequest "http://127.0.0.1:7100" -UseBasicParsing -TimeoutSec 10 | Out-Null; Write-Host "FarolPrint laeuft: http://localhost:7100" -ForegroundColor Green }
catch { Write-Host "FarolPrint antwortet noch nicht: $_" -ForegroundColor Yellow }
$key = (Get-Content $cfgPath -Raw | ConvertFrom-Json).api_key
try { $chk = Invoke-RestMethod "http://127.0.0.1:8939/api/slicer/check?key=$key"; Write-Host "FEHLENDE PROFILE: $($chk.missing -join ', ')" } catch { Write-Host "Slicer-Check: $_" }
Write-Host "SETUP2 FERTIG"
Stop-Transcript | Out-Null
Start-Process "http://localhost:7100"
