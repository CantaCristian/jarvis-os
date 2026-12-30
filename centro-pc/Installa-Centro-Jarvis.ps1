# Jarvis Centro PC - installazione sull'HP (reversibile)
# Registra avvio automatico al login, ponte raggiungibile in rete privata
# col token, PC sempre sveglio da collegato alla corrente, coperchio chiuso
# senza sospensione. Chiede amministratore solo per firewall/riserva porta.
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""; exit }
# Riserva porta per ascoltare oltre localhost + firewall solo rete privata
netsh http delete urlacl url=http://+:8765/ 2>$null | Out-Null
netsh http add urlacl url=http://+:8765/ user=$env:USERNAME | Out-Null
Remove-NetFirewallRule -DisplayName 'Jarvis Ponte 8765' -ErrorAction SilentlyContinue
New-NetFirewallRule -DisplayName 'Jarvis Ponte 8765' -Direction Inbound -Protocol TCP -LocalPort 8765 -Action Allow -Profile Private -RemoteAddress LocalSubnet | Out-Null
# Sempre sveglio da corrente: niente sospensione/ibernazione, coperchio chiuso = resta acceso, schermo si spegne dopo 5 minuti
powercfg /change standby-timeout-ac 0
powercfg /change hibernate-timeout-ac 0
powercfg /change monitor-timeout-ac 5
powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION 0
powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP RTCWAKE 1
powercfg /setactive SCHEME_CURRENT
# salva energia originale per disinstallazione pulita
powercfg /getactivescheme | Set-Content (Join-Path $Root 'energia-originale.txt') -Encoding ASCII
# Avvio centro: ponte in rete privata + barra + Jarvis locale
$bat = @(
  '@echo off',
  'cd /d %~dp0',
  'start "Jarvis Supervisore" powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0Jarvis-Supervisore.ps1"',
  'timeout /t 2 /nobreak >nul',
  'start "" "%~dp0Jarvis-locale.html"'
) -join "`r`n"
Set-Content -Path (Join-Path $Root 'Avvia-Centro-Jarvis.bat') -Value $bat -Encoding ASCII
$action = New-ScheduledTaskAction -Execute (Join-Path $Root 'Avvia-Centro-Jarvis.bat')
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName 'Jarvis Centro' -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
Write-Host 'Centro Jarvis installato: parte da solo a ogni login Windows.'
Write-Host 'Ora avvia Avvia-Centro-Jarvis.bat, leggi il TOKEN nella finestra del ponte e mettilo in Jarvis > Collegamenti sul telefono e sul PC.'
$ips = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } | ForEach-Object { $_.IPAddress }
Write-Host ('IP di questo PC: ' + ($ips -join ', '))
Write-Host 'IMPORTANTE dal telefono: Jarvis e in HTTPS, il browser blocca http://IP:8765 (mixed content). Strada vera: installa Tailscale su PC e telefono, poi sul PC: tailscale serve --https=443 http://127.0.0.1:8765 e in Jarvis > Collegamenti metti https://NOME-PC.tailnet.ts.net col token.'
Write-Host 'Mai aprire la porta 8765 su internet.'
Read-Host 'Premi Invio per chiudere'