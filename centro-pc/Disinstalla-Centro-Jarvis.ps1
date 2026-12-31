# Rimuove avvio automatico del Centro Jarvis (file e token restano)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""; exit }
# stop voluto prima di tutto: il supervisore non deve riavviare niente
Set-Content -Path (Join-Path $Root 'ferma-centro.txt') -Value 'stop voluto' -Encoding ASCII
Start-Sleep -Seconds 2
Unregister-ScheduledTask -TaskName 'Jarvis Centro' -Confirm:$false -ErrorAction SilentlyContinue
Get-ScheduledTask -TaskName 'JarvisMissione-*' -ErrorAction SilentlyContinue | Unregister-ScheduledTask -Confirm:$false -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match 'Jarvis-(Ponte|Barra|Supervisore)' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Remove-NetFirewallRule -DisplayName 'Jarvis Ponte 8765' -ErrorAction SilentlyContinue
netsh http delete urlacl url=http://+:8765/ 2>$null | Out-Null
$task = Get-ScheduledTask -TaskName 'Jarvis Centro' -ErrorAction SilentlyContinue
if ($task) { throw 'Verifica fallita: attivita Jarvis Centro ancora presente' }
Write-Host 'Centro Jarvis disinstallato e verificato: niente parte piu da solo. Energia originale in energia-originale.txt, impostazioni energia restano come sono finche non le rimetti tu.'
Read-Host 'Premi Invio per chiudere'
