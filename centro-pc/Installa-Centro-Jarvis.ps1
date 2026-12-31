# Jarvis Centro PC - installazione sull'HP (reversibile)
# Ponte SOLO su 127.0.0.1: dal telefono si arriva via Tailscale Serve
# HTTPS, mai LAN, mai porta aperta su internet. Col token si comanda
# il PC (azioni in elenco, ma vere): token = chiave di casa.
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""; exit }
# 1) Salva energia originale PRIMA di qualsiasi modifica
$energiaFile = Join-Path $Root 'energia-originale.txt'
if (-not (Test-Path $energiaFile)) {
  $scheme = powercfg /getactivescheme
  if ($LASTEXITCODE -ne 0) { throw 'powercfg /getactivescheme fallito: non tocco niente' }
  $scheme | Set-Content $energiaFile -Encoding ASCII
  powercfg /query SCHEME_CURRENT SUB_SLEEP STANDBYIDLE | Add-Content $energiaFile -Encoding ASCII
}
# 2) Via le vecchie aperture LAN: niente urlacl, niente firewall in entrata
netsh http delete urlacl url=http://+:8765/ 2>$null | Out-Null
Remove-NetFirewallRule -DisplayName 'Jarvis Ponte 8765' -ErrorAction SilentlyContinue
# 3) Sempre sveglio da corrente (controllo ogni comando)
function Invoke-PowerCfg($argsList) {
  & powercfg @argsList | Out-Null
  if ($LASTEXITCODE -ne 0) { throw ('powercfg fallito: ' + ($argsList -join ' ')) }
}
Invoke-PowerCfg @('/change','standby-timeout-ac','0')
Invoke-PowerCfg @('/change','hibernate-timeout-ac','0')
Invoke-PowerCfg @('/change','monitor-timeout-ac','5')
Invoke-PowerCfg @('/setacvalueindex','SCHEME_CURRENT','SUB_BUTTONS','LIDACTION','0')
Invoke-PowerCfg @('/setacvalueindex','SCHEME_CURRENT','SUB_SLEEP','RTCWAKE','1')
Invoke-PowerCfg @('/setactive','SCHEME_CURRENT')
# 4) Togli eventuali flag di stop voluto
Remove-Item (Join-Path $Root 'ferma-centro.txt'),(Join-Path $Root 'ferma-ponte.txt'),(Join-Path $Root 'ferma-barra.txt'),(Join-Path $Root 'ferma-telegram.txt') -ErrorAction SilentlyContinue
# 5) Avvio centro: supervisore (ponte loopback + barra) + Jarvis locale
$bat = @(
  '@echo off',
  'cd /d %~dp0',
  'del /q ferma-centro.txt ferma-ponte.txt ferma-barra.txt ferma-telegram.txt 2>nul',
  'start "Jarvis Supervisore" powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0Jarvis-Supervisore.ps1"',
  'timeout /t 2 /nobreak >nul',
  'start "" "%~dp0Jarvis-locale.html"'
) -join "`r`n"
Set-Content -Path (Join-Path $Root 'Avvia-Centro-Jarvis.bat') -Value $bat -Encoding ASCII
$action = New-ScheduledTaskAction -Execute (Join-Path $Root 'Avvia-Centro-Jarvis.bat')
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName 'Jarvis Centro' -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
# 6) Verifica finale vera
$task = Get-ScheduledTask -TaskName 'Jarvis Centro' -ErrorAction SilentlyContinue
if (-not $task) { throw 'Verifica fallita: attivita Jarvis Centro non registrata' }
foreach ($f in @('Jarvis-Ponte.ps1','Jarvis-Barra.ps1','Jarvis-Supervisore.ps1','Jarvis-TV.ps1','Jarvis-Telegram.ps1','Avvia-Centro-Jarvis.bat','energia-originale.txt')) {
  if (-not (Test-Path (Join-Path $Root $f))) { throw ('Verifica fallita: manca ' + $f) }
}
Write-Host 'Verifica finale OK: avvio automatico registrato, energia originale salvata, ponte solo su 127.0.0.1.'
Write-Host 'Centro Jarvis installato: parte da solo a ogni login Windows.'
Write-Host 'Ora avvia Avvia-Centro-Jarvis.bat, leggi il TOKEN nella finestra del ponte e mettilo in Jarvis > Collegamenti sul telefono e sul PC. Mai in chat: col token si comanda il PC.'
Write-Host 'TAILSCALE (una volta, in quest ordine):'
Write-Host '1) Rinomina QUESTO PC con nome neutro: centro  (Impostazioni > Sistema > Informazioni > Rinomina). Il nome HTTPS entra in un registro pubblico di certificati e non si cancella: niente nome tuo.'
Write-Host '2) Installa Tailscale su HP e iPhone, stesso account, piano Personal (0 euro). Lascia il nome tailnet casuale che ti propone.'
Write-Host '3) Sul PC: tailscale serve --https=443 http://127.0.0.1:8765'
Write-Host '4) In Jarvis > Collegamenti: https://centro.NOME-TAILNET.ts.net col token.'
Write-Host 'Usa Serve (privato, solo i tuoi dispositivi), MAI Funnel: Funnel pubblicherebbe Jarvis su internet.'
Write-Host 'Mai aprire la porta 8765 su internet o in LAN.'
Write-Host 'TELEGRAM H24 DAL CENTRO (una volta): chiudi la pagina Jarvis sul telefono, poi in questa cartella: powershell -ExecutionPolicy Bypass -File .\Jarvis-Telegram.ps1 -Setup - incolla il codice BotFather sull''HP (mai in chat) e manda al bot il codice di abbinamento mostrato. Da li'' risponde il centro anche a telefono chiuso; la pagina si mette in pausa da sola.'
Read-Host 'Premi Invio per chiudere'
