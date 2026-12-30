# Rimuove avvio automatico e regola firewall del Centro Jarvis (file e token restano)
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""; exit }
Unregister-ScheduledTask -TaskName 'Jarvis Centro' -Confirm:$false -ErrorAction SilentlyContinue
Remove-NetFirewallRule -DisplayName 'Jarvis Ponte 8765' -ErrorAction SilentlyContinue
netsh http delete urlacl url=http://+:8765/ | Out-Null
Write-Host 'Centro Jarvis disinstallato: niente parte piu da solo. Le impostazioni energia restano come sono.'
Read-Host 'Premi Invio per chiudere'