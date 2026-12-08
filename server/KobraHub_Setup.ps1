# KobraHub Komplett-Setup fuer den Claude-PC
# Installiert: KobraHub-Server (C:\KobraHub), Python falls noetig, FarolPrint (Drucker-Bruecke),
# Firewall-Regel, Autostart. Protokoll landet in Downloads\KobraHub_Setup.log
$ErrorActionPreference = "Continue"
$ProgressPreference = "SilentlyContinue"
$dl = Join-Path $env:USERPROFILE "Downloads"
Start-Transcript -Path (Join-Path $dl "KobraHub_Setup.log") -Force | Out-Null
$dir = "C:\KobraHub"
function Step($t) { Write-Host ""; Write-Host "== $t ==" -ForegroundColor Cyan }

Step "1/6 KobraHub-Server herunterladen"
New-Item -ItemType Directory -Force $dir | Out-Null
$zip = Join-Path $env:TEMP "KobraHub-Server.zip"
Invoke-WebRequest "https://github.com/Eren2524/kobrahub-app/releases/latest/download/KobraHub-Server.zip" -OutFile $zip -UseBasicParsing
Expand-Archive $zip $dir -Force
Write-Host "OK: $dir"

Step "2/6 Python"
function Find-Python {
  $c = @("$env:LOCALAPPDATA\Programs\Python\Python312\python.exe", "C:\Program Files\Python312\python.exe",
         "$env:LOCALAPPDATA\Programs\Python\Python313\python.exe", "C:\Program Files\Python313\python.exe",
         "$env:LOCALAPPDATA\Programs\Python\Python311\python.exe", "C:\Program Files\Python311\python.exe")
  foreach ($p in $c) { if (Test-Path $p) { return $p } }
  $py = Get-Command py -ErrorAction SilentlyContinue
  if ($py) { $v = & py -3 -c "import sys;print(sys.executable)" 2>$null; if ($v -and (Test-Path $v)) { return $v } }
  return $null
}
$python = Find-Python
if (-not $python) {
  winget install -e --id Python.Python.3.12 --scope machine --silent --accept-source-agreements --accept-package-agreements
  $python = Find-Python
}
if (-not $python) { Write-Host "FEHLER: Python nicht gefunden" -ForegroundColor Red } else { Write-Host "OK: $python" }

Step "3/6 Pakete installieren"
Set-Location $dir
if (-not (Test-Path ".venv\Scripts\python.exe")) { & $python -m venv .venv }
& .\.venv\Scripts\python.exe -m pip install --upgrade pip -q 2>&1 | Out-Null
& .\.venv\Scripts\python.exe -m pip install -r requirements.txt -q
Write-Host "OK"

Step "4/6 Slicer suchen und Konfiguration"
$slicer = Get-ChildItem "C:\Program Files", "C:\Program Files (x86)", "$env:LOCALAPPDATA\Programs" -Recurse -Depth 2 -Include "AnycubicSlicerNext.exe","AnycubicSlicer*.exe","orca-slicer.exe","OrcaSlicer.exe" -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -notmatch "uninst|setup" } | Select-Object -First 1
if ($slicer) { Write-Host "Slicer: $($slicer.FullName)" } else { Write-Host "WARNUNG: kein Slicer gefunden" -ForegroundColor Yellow }
$cfgPath = Join-Path $dir "config.json"
if (Test-Path $cfgPath) { $cfg = Get-Content $cfgPath -Raw | ConvertFrom-Json } else { $cfg = [pscustomobject]@{} }
if (-not $cfg.api_key) { $cfg | Add-Member -Force api_key ([guid]::NewGuid().ToString("N").Substring(0,24)) }
if ($slicer) { $cfg | Add-Member -Force slicer_exe $slicer.FullName }
[IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
Write-Host "OK: config.json"

Step "5/6 FarolPrint (Drucker-Bruecke)"
$farol = Get-ChildItem "$env:LOCALAPPDATA\Programs", "C:\Program Files" -Recurse -Depth 2 -Filter "FarolPrint*.exe" -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -notmatch "uninst" } | Select-Object -First 1
if (-not $farol) {
  try {
    $rel = Invoke-RestMethod "https://api.github.com/repos/riccardoalv/farolprint/releases/latest" -Headers @{ "User-Agent" = "KobraHub" }
    $asset = $rel.assets | Where-Object { $_.name -match "\.exe$" -and $_.name -notmatch "blockmap" } | Select-Object -First 1
    Write-Host "Lade $($asset.name) ($($rel.tag_name))"
    $inst = Join-Path $env:TEMP $asset.name
    Invoke-WebRequest $asset.browser_download_url -OutFile $inst -UseBasicParsing
    Start-Process $inst -ArgumentList "/S" -Wait
    Start-Sleep 3
    $farol = Get-ChildItem "$env:LOCALAPPDATA\Programs", "C:\Program Files" -Recurse -Depth 2 -Filter "FarolPrint*.exe" -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -notmatch "uninst" } | Select-Object -First 1
  } catch { Write-Host "FEHLER FarolPrint: $_" -ForegroundColor Red }
}
if ($farol) { Write-Host "OK: $($farol.FullName)"; Start-Process explorer.exe $farol.FullName }

Step "6/6 Firewall, Autostart, Start"
foreach ($p in 8939, 7100) {
  if (-not (Get-NetFirewallRule -DisplayName "KobraHub $p" -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -DisplayName "KobraHub $p" -Direction Inbound -Protocol TCP -LocalPort $p -Action Allow -Profile Any | Out-Null
  }
}
New-NetFirewallRule -DisplayName "KobraHub Python" -Direction Inbound -Program (Join-Path $dir ".venv\Scripts\python.exe") -Action Allow -Profile Any -ErrorAction SilentlyContinue | Out-Null
$startup = [Environment]::GetFolderPath("Startup")
$ws = New-Object -ComObject WScript.Shell
$s = $ws.CreateShortcut((Join-Path $startup "KobraHub Server.lnk"))
$s.TargetPath = Join-Path $dir "start_kobrahub.bat"; $s.WorkingDirectory = $dir; $s.WindowStyle = 7; $s.Save()
Get-Process python -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$dir*" } | Stop-Process -Force
Start-Process explorer.exe (Join-Path $dir "start_kobrahub.bat")
Start-Sleep 8

$key = (Get-Content $cfgPath -Raw | ConvertFrom-Json).api_key
$ts = $null
$tsExe = "C:\Program Files\Tailscale\tailscale.exe"
if (Test-Path $tsExe) { $ts = (& $tsExe ip -4 2>$null | Select-Object -First 1) }
try { $ping = Invoke-RestMethod "http://127.0.0.1:8939/api/ping"; Write-Host "Server laeuft: $($ping.name) $($ping.version)" -ForegroundColor Green }
catch { Write-Host "Server antwortet noch nicht: $_" -ForegroundColor Yellow }
try { $chk = Invoke-RestMethod "http://127.0.0.1:8939/api/slicer/check?key=$key"; Write-Host "SLICERCHECK: $($chk | ConvertTo-Json -Compress -Depth 4)" } catch { Write-Host "Slicer-Check fehlgeschlagen: $_" }

$info = "KobraHub-App Einstellungen`r`nServer:  http://$($ts):8939`r`nSchluessel: $key"
Set-Content (Join-Path $dl "KobraHub_Zugang.txt") $info -Encoding UTF8
Write-Host ""; Write-Host $info -ForegroundColor Green
Write-Host "SETUP FERTIG"
Stop-Transcript | Out-Null
