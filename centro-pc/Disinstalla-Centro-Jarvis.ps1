# Rimuove avvio automatico e regola firewall del Centro Jarvis (file e token restano)
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""; exit }
Unregister-ScheduledTask -TaskName 'Jarvis Centro' -Confirm:$false -ErrorAction SilentlyContinue
Get-ScheduledTask -TaskName 'JarvisMissione-*' -ErrorAction SilentlyContinue | Unregister-ScheduledTask -Confirm:$false -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -match 'Jarvis-(Ponte|Barra|Supervisore)' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Remove-NetFirewallRule -DisplayName 'Jarvis Ponte 8765' -ErrorAction SilentlyContinue
netsh http delete urlacl url=http://+:8765/ | Out-Null
Write-Host 'Centro Jarvis disinstallato: niente parte piu da solo. Le impostazioni energia restano come sono.'
Read-Host 'Premi Invio per chiudere'