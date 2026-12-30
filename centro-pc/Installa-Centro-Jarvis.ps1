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
if (-not (Get-NetFirewallRule -DisplayName 'Jarvis Ponte 8765' -ErrorAction SilentlyContinue)) {
  New-NetFirewallRule -DisplayName 'Jarvis Ponte 8765' -Direction Inbound -Protocol TCP -LocalPort 8765 -Action Allow -Profile Private | Out-Null
}
# Sempre sveglio da corrente: niente sospensione/ibernazione, coperchio chiuso = resta acceso, schermo si spegne dopo 5 minuti
powercfg /change standby-timeout-ac 0
powercfg /change hibernate-timeout-ac 0
powercfg /change monitor-timeout-ac 5
powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION 0
powercfg /setactive SCHEME_CURRENT
# Avvio centro: ponte in rete privata + barra + Jarvis locale
$bat = @(
  '@echo off',
  'cd /d %~dp0',
  'start "Jarvis Ponte" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Jarvis-Ponte.ps1" -Bind +',
  'timeout /t 1 /nobreak >nul',
  'start "Jarvis Barra" powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0Jarvis-Barra.ps1"',
  'start "" "%~dp0Jarvis-locale.html"'
) -join "`r`n"
Set-Content -Path (Join-Path $Root 'Avvia-Centro-Jarvis.bat') -Value $bat -Encoding ASCII
$action = New-ScheduledTaskAction -Execute (Join-Path $Root 'Avvia-Centro-Jarvis.bat')
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName 'Jarvis Centro' -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
Write-Host 'Centro Jarvis installato: parte da solo a ogni login Windows.'
Write-Host 'Ora avvia Avvia-Centro-Jarvis.bat, leggi il TOKEN nella finestra del ponte e mettilo in Jarvis > Collegamenti sul telefono e sul PC.'
Write-Host 'Indirizzo dal telefono in casa: http://IP-DEL-PC:8765 (di a Jarvis: rete pc). Da fuori casa: Tailscale, mai aprire la porta su internet.'
Read-Host 'Premi Invio per chiudere'