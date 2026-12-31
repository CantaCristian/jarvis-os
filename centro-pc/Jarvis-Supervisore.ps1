# Jarvis Supervisore - tiene vivi ponte e barra, uno solo (mutex)
$ErrorActionPreference = "SilentlyContinue"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$mutex = New-Object Threading.Mutex($false, "Local\JarvisCentroSupervisore")
if (-not $mutex.WaitOne(0)) { exit }
$LogFile = Join-Path $Root "supervisore.log"
function Log($m) {
  $line = (Get-Date -Format "yyyy-MM-dd HH:mm:ss") + " " + $m
  Add-Content -Path $LogFile -Value $line -Encoding UTF8
  if ((Get-Item $LogFile -ErrorAction SilentlyContinue).Length -gt 262144) {
    Get-Content $LogFile -Tail 200 | Set-Content $LogFile -Encoding UTF8
  }
}
function Bridge-Alive {
  # /health senza token e senza dati: la sonda non consuma tentativi
  # e non puo' far bloccare l'IP (niente 401 a raffica).
  try {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:8765/health" -TimeoutSec 3 -UseBasicParsing
    return ($r.StatusCode -eq 200)
  } catch { return $false }
}
function Telegram-Alive {
  $byCmd = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -match 'Jarvis-Telegram' }
  return [bool]$byCmd
}
function Bar-Alive {
  # barra vera, non la pagina browser intitolata JARVIS
  $byTitle = Get-Process -ErrorAction SilentlyContinue |
    Where-Object { $_.MainWindowTitle -eq "JARVIS BARRA" }
  if ($byTitle) { return $true }
  $byCmd = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -match 'Jarvis-Barra' }
  return [bool]$byCmd
}
function Test-StopFlag($name) { return (Test-Path (Join-Path $Root $name)) }
$bridgeFails = 0; $barFails = 0; $tgFails = 0
$bridgeRestarts = @(); $barRestarts = @(); $tgRestarts = @()
$MaxRestartsPerHour = 10
Log "Supervisore avviato (sonda /health, riavvio dopo 3 sonde fallite)"
while ($true) {
  if (Test-StopFlag "ferma-centro.txt") {
    Log "Flag ferma-centro presente: supervisore si ferma (stop voluto)"
    break
  }
  $now = Get-Date
  $bridgeRestarts = @($bridgeRestarts | Where-Object { ($now - $_).TotalMinutes -lt 60 })
  $barRestarts = @($barRestarts | Where-Object { ($now - $_).TotalMinutes -lt 60 })
  $tgRestarts = @($tgRestarts | Where-Object { ($now - $_).TotalMinutes -lt 60 })
  if (-not (Test-StopFlag "ferma-ponte.txt")) {
    if (-not (Bridge-Alive)) {
      $bridgeFails++
      if ($bridgeFails -ge 3) {
        if ($bridgeRestarts.Count -ge $MaxRestartsPerHour) {
          Log "Ponte: tetto riavvii raggiunto ($MaxRestartsPerHour/ora), aspetto senza martellare"
        } else {
          Log "Ponte non risponde dopo $bridgeFails sonde: lo riavvio su 127.0.0.1"
          Start-Process powershell -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-File",(Join-Path $Root "Jarvis-Ponte.ps1") -WindowStyle Minimized
          $bridgeRestarts += $now
        }
        $bridgeFails = 0
      } else {
        Log "Ponte non risponde (sonda $bridgeFails/3): aspetto prima di riavviare"
      }
    } else { $bridgeFails = 0 }
  }
  if (-not (Test-StopFlag "ferma-barra.txt")) {
    if (-not (Bar-Alive)) {
      $barFails++
      if ($barFails -ge 3) {
        if ($barRestarts.Count -ge $MaxRestartsPerHour) {
          Log "Barra: tetto riavvii raggiunto ($MaxRestartsPerHour/ora), aspetto senza martellare"
        } else {
          Log "Barra non trovata dopo $barFails controlli: la riavvio"
          Start-Process powershell -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-WindowStyle","Hidden","-File",(Join-Path $Root "Jarvis-Barra.ps1")
          $barRestarts += $now
        }
        $barFails = 0
      } else {
        Log "Barra non trovata (controllo $barFails/3): aspetto prima di riavviare"
      }
    } else { $barFails = 0 }
  }
  # Telegram centro: solo se configurato (setup fatto), mai loop a vuoto
  if (-not (Test-StopFlag "ferma-telegram.txt") -and
      (Test-Path (Join-Path $Root "telegram-config.json"))) {
    if (-not (Telegram-Alive)) {
      $tgFails++
      if ($tgFails -ge 3) {
        if ($tgRestarts.Count -ge $MaxRestartsPerHour) {
          Log "Telegram centro: tetto riavvii raggiunto, aspetto senza martellare"
        } else {
          Log "Telegram centro non gira: lo riavvio (ascolto H24 dal PC)"
          Start-Process powershell -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-File",(Join-Path $Root "Jarvis-Telegram.ps1") -WindowStyle Hidden
          $tgRestarts += $now
        }
        $tgFails = 0
      }
    } else { $tgFails = 0 }
  }
  $wait = 20
  if ($bridgeRestarts.Count -gt 3 -or $barRestarts.Count -gt 3) { $wait = 60 }
  Start-Sleep -Seconds $wait
}
