# Jarvis Supervisore - tiene vivi ponte e barra, uno solo (mutex)
$ErrorActionPreference = "SilentlyContinue"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$mutex = New-Object Threading.Mutex($false, "Global\JarvisCentroSupervisore")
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
  try {
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:8765/status" -TimeoutSec 3 -UseBasicParsing
    return $true
  } catch {
    # 401 = ponte vivo, token mancante nella sonda: va bene cosi
    if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 401) { return $true }
    return $false
  }
}
function Bar-Alive {
  return [bool](Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -eq "JARVIS" })
}
$bridgeFails = 0; $barFails = 0
Log "Supervisore avviato"
while ($true) {
  if (-not (Bridge-Alive)) {
    $bridgeFails++
    Log "Ponte non risponde (tentativo $bridgeFails): lo riavvio"
    Start-Process powershell -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-File",(Join-Path $Root "Jarvis-Ponte.ps1"),"-Bind","+" -WindowStyle Minimized
  } else { $bridgeFails = 0 }
  if (-not (Bar-Alive)) {
    $barFails++
    Log "Barra non trovata (tentativo $barFails): la riavvio"
    Start-Process powershell -ArgumentList "-NoProfile","-ExecutionPolicy","Bypass","-WindowStyle","Hidden","-File",(Join-Path $Root "Jarvis-Barra.ps1")
  } else { $barFails = 0 }
  $wait = 20
  if ($bridgeFails -gt 3 -or $barFails -gt 3) { $wait = 60 }
  Start-Sleep -Seconds $wait
}
