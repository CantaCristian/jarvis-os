# Jarvis Telegram CENTRO HP - polling H24 dal computer sempre acceso.
# Il token del bot sta SOLO su questo PC in telegram-config.json
# (permessi solo utente corrente): mai nel file pubblicato, mai in chat.
# Setup una volta sull'HP, con la pagina Jarvis sul telefono CHIUSA
# (due ascoltatori sullo stesso bot si rubano i messaggi, errore 409):
#   powershell -ExecutionPolicy Bypass -File .\Jarvis-Telegram.ps1 -Setup
# Incolla il codice BotFather quando lo chiede (non si vede mentre
# scrivi), poi manda al bot il codice di abbinamento mostrato a schermo.
# Da li' il supervisore tiene vivo questo componente: i messaggi
# arrivano qui anche a telefono chiuso, il comando va nella coda del
# ponte (POST /queue), Jarvis sul PC lo esegue e l'ack torna qui,
# che risponde su Telegram. Niente ack = dico che e' in coda, non
# fingo "fatto". Stop voluto: file ferma-telegram.txt.
param([switch]$Setup)
$ErrorActionPreference = "SilentlyContinue"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $Root) { $Root = (Get-Location).Path }
$CfgFile = Join-Path $Root "telegram-config.json"
$StateFile = Join-Path $Root "telegram-stato.json"
$LogFile = Join-Path $Root "telegram.log"
$TokenFile = Join-Path $Root "token.txt"
$Bridge = "http://127.0.0.1:8765"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Log($m) {
  $line = (Get-Date -Format "yyyy-MM-dd HH:mm:ss") + " " + $m
  Add-Content -Path $LogFile -Value $line -Encoding UTF8
  if ((Get-Item $LogFile -ErrorAction SilentlyContinue).Length -gt 262144) {
    Get-Content $LogFile -Tail 200 | Set-Content $LogFile -Encoding UTF8
  }
}
function Save-Cfg($cfg) {
  $json = ConvertTo-Json -InputObject $cfg -Depth 6
  $tmp = $CfgFile + ".tmp"
  Set-Content -Path $tmp -Value $json -Encoding UTF8
  Move-Item $tmp $CfgFile -Force
  # solo l'utente corrente puo' leggere il token
  try {
    $acl = Get-Acl $CfgFile
    $acl.SetAccessRuleProtection($true, $false)
    $rule = New-Object Security.AccessControl.FileSystemAccessRule(
      [Security.Principal.WindowsIdentity]::GetCurrent().Name,
      "FullControl", "Allow")
    $acl.SetAccessRule($rule)
    Set-Acl -Path $CfgFile -AclObject $acl
  } catch {}
}
function Load-Cfg {
  if (Test-Path $CfgFile) {
    try {
      $raw = Get-Content $CfgFile -Raw
      if ($raw) { return ($raw | ConvertFrom-Json) }
    } catch {}
  }
  return $null
}
function Save-State($listening, $msg) {
  $st = @{ listening = [bool]$listening; message = [string]$msg
           at = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }
  try { ($st | ConvertTo-Json) | Set-Content -Path $StateFile -Encoding UTF8 } catch {}
}
function Tg-Api($token, $method, $body, $timeoutSec) {
  $uri = "https://api.telegram.org/bot" + $token + "/" + $method
  $json = ConvertTo-Json -InputObject $body -Depth 6 -Compress
  $r = Invoke-RestMethod -Uri $uri -Method Post -Body $json -ContentType "application/json" -TimeoutSec $timeoutSec
  if (-not $r.ok) { throw ("Telegram " + $method + ": " + $r.description) }
  return $r.result
}
function Tg-Send($token, $chatId, $text) {
  $clean = ([string]$text).Trim()
  if (-not $clean) { $clean = "Fatto, Cristian." }
  for ($i = 0; $i -lt $clean.Length; $i += 4000) {
    $chunk = $clean.Substring($i, [Math]::Min(4000, $clean.Length - $i))
    Tg-Api $token "sendMessage" @{ chat_id = $chatId; text = $chunk;
      disable_web_page_preview = $true } 20 | Out-Null
  }
}
function Bridge-Token {
  if (Test-Path $TokenFile) {
    return (Get-Content $TokenFile -Raw).Trim()
  }
  return ""
}
function Bridge-Call($path, $body) {
  $headers = @{ "X-Jarvis-Token" = (Bridge-Token) }
  $json = ConvertTo-Json -InputObject $body -Depth 6 -Compress
  return Invoke-RestMethod -Uri ($Bridge + $path) -Method Post -Body $json -ContentType "application/json" -Headers $headers -TimeoutSec 15
}

if ($Setup) {
  Write-Host "Setup Telegram sul centro HP. Chiudi prima la pagina Jarvis sul telefono."
  $secure = Read-Host "Incolla il codice del bot (BotFather), non si vede mentre scrivi" -AsSecureString
  $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
  $token = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr).Trim()
  [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
  if ($token -notmatch "^\d{5,}:[A-Za-z0-9_-]{20,}$") {
    Write-Host "Codice non valido: ricopialo tutto intero da BotFather e riprova."
    exit 1
  }
  try {
    Tg-Api $token "deleteWebhook" @{ drop_pending_updates = $false } 15 | Out-Null
    $me = Tg-Api $token "getMe" @{} 15
  } catch {
    Write-Host ("Bot non verificato: " + $_.Exception.Message)
    exit 1
  }
  $chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
  $pair = -join (1..12 | ForEach-Object { $chars[(Get-Random -Maximum $chars.Length)] })
  Write-Host ("Bot verificato: @" + $me.username)
  Write-Host "Apri il bot su Telegram e mandagli esattamente questo codice:"
  Write-Host ("  " + $pair)
  Write-Host "Aspetto il messaggio (max 5 minuti)..."
  $deadline = (Get-Date).AddMinutes(5)
  $offset = 0; $chatId = $null
  while ((Get-Date) -lt $deadline -and -not $chatId) {
    try {
      $updates = @(Tg-Api $token "getUpdates" @{
        offset = $offset; timeout = 20; allowed_updates = @("message") } 30)
      foreach ($u in $updates) {
        $offset = [long]$u.update_id + 1
        $txt = ""
        if ($u.message) { $txt = ([string]$u.message.text).Trim().ToUpper() }
        if ($txt -eq $pair -or $txt -eq ("/START " + $pair)) {
          $chatId = $u.message.chat.id
        }
      }
    } catch {
      Write-Host ("Attesa interrotta: " + $_.Exception.Message)
      Start-Sleep -Seconds 3
    }
  }
  if (-not $chatId) {
    Write-Host "Codice non arrivato: riprova il setup, pagina Jarvis sul telefono chiusa."
    exit 1
  }
  $cfg = [pscustomobject]@{
    token = $token; chatId = $chatId; botUser = [string]$me.username
    offset = $offset; seen = @(); pending = @()
  }
  Save-Cfg $cfg
  Remove-Item (Join-Path $Root "ferma-telegram.txt") -ErrorAction SilentlyContinue
  try {
    Tg-Send $token $chatId "Centro HP collegato, Cristian: da adesso ti rispondo da qui anche a telefono chiuso, finche' l'HP resta acceso e collegato alla corrente. La pagina sul telefono si mette in pausa da sola per non rubare i messaggi."
  } catch {}
  Write-Host "Fatto: token salvato solo su questo PC. Il supervisore tiene vivo l'ascolto."
  exit 0
}

$cfg = Load-Cfg
if (-not $cfg -or -not $cfg.token -or -not $cfg.chatId) {
  Log "Telegram centro non configurato: esegui Jarvis-Telegram.ps1 -Setup sull'HP"
  Save-State $false "Telegram centro non configurato: setup da fare sull'HP"
  exit 0
}
$mutex = New-Object Threading.Mutex($false, "Local\JarvisCentroTelegram")
if (-not $mutex.WaitOne(0)) { exit 0 }
Log ("Ascolto Telegram dal centro HP (@" + $cfg.botUser + ")")
$failStreak = 0
while ($true) {
  if (Test-Path (Join-Path $Root "ferma-telegram.txt")) {
    Log "Flag ferma-telegram presente: ascolto fermato (stop voluto)"
    Save-State $false "Telegram centro fermato da te"
    break
  }
  if (Test-Path (Join-Path $Root "ferma-centro.txt")) {
    Save-State $false "Centro fermato"
    break
  }
  try {
    Save-State $true "in ascolto dal centro HP"
    $updates = @(Tg-Api $cfg.token "getUpdates" @{
      offset = [long]$cfg.offset; timeout = 10
      allowed_updates = @("message", "callback_query") } 20)
    $failStreak = 0
    foreach ($u in $updates) {
      $uid = [long]$u.update_id
      if (@($cfg.seen) -contains $uid) {
        if ($uid -ge [long]$cfg.offset) { $cfg.offset = $uid + 1; Save-Cfg $cfg }
        continue
      }
      $chatId = $null; $text = ""
      if ($u.message) {
        $chatId = $u.message.chat.id
        $text = ([string]$u.message.text).Trim()
        if (-not $text -and $u.message.voice) { $text = "" }
      } elseif ($u.callback_query -and $u.callback_query.message) {
        $chatId = $u.callback_query.message.chat.id
        $map = @{ "tg:briefing" = "/briefing"; "tg:promemoria" = "/promemoria"
                  "tg:note" = "/note"; "tg:settimana" = "/settimana"
                  "tg:missioni" = "/missioni"; "tg:stato" = "/stato" }
        $text = [string]$map[[string]$u.callback_query.data]
        try { Tg-Api $cfg.token "answerCallbackQuery" @{
          callback_query_id = $u.callback_query.id } 8 | Out-Null } catch {}
      }
      # offset/seen salvati PRIMA di eseguire: niente duplicati a riavvio
      $cfg.seen = @(@($cfg.seen) + $uid | Select-Object -Last 200)
      if ($uid -ge [long]$cfg.offset) { $cfg.offset = $uid + 1 }
      Save-Cfg $cfg
      if ([string]$chatId -ne [string]$cfg.chatId) { continue }
      if (-not $text) {
        try { Tg-Send $cfg.token $chatId "Dal centro HP leggo il testo, Cristian: vocali e foto per ora passano dalla pagina sul telefono. Scrivimi pure il comando." } catch {}
        continue
      }
      if ($text -match "^/(stato|start|aiuto|help)(@\w+)?\s*$") {
        try { Tg-Send $cfg.token $chatId "Sono Jarvis sul centro HP, Cristian: in ascolto H24 finche' il computer resta acceso e collegato alla corrente, anche a telefono chiuso. Scrivimi un comando vero: promemoria, note, settimana, missioni PC, briefing." } catch {}
        continue
      }
      $taskId = "tg-" + $uid
      try {
        $task = @{ id = $taskId
                   at = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
                   text = $text; notBefore = 0; priority = "alta"
                   approved = $false; schedId = ""; repeat = ""
                   notifyCall = $false }
        Bridge-Call "/queue" @{ tasks = @($task) } | Out-Null
        $cfg.pending = @(@($cfg.pending) + [pscustomobject]@{
          taskId = $taskId; chatId = $chatId; text = $text
          at = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
          warned = $false })
        Save-Cfg $cfg
        Log ("Comando Telegram in coda centro: " + $taskId)
      } catch {
        Log ("Ponte non raggiungibile per " + $taskId + ": " + $_.Exception.Message)
        try { Tg-Send $cfg.token $chatId "Messaggio ricevuto sul centro, Cristian, ma il ponte Jarvis sul PC non risponde adesso: controlla che il centro sia avviato sull'HP e rimandamelo." } catch {}
      }
    }
    # risposte in attesa di ack dalla pagina Jarvis sul PC
    if (@($cfg.pending).Count) {
      try {
        $status = Bridge-Call "/queue-status" @{}
        $still = @()
        foreach ($p in @($cfg.pending)) {
          $t = @($status.tasks) | Where-Object { $_.id -eq $p.taskId } |
            Select-Object -First 1
          $ageMin = ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() -
            [long]$p.at) / 60000
          if ($t -and $t.status -eq "fatto") {
            $out = ([string]$t.result).Trim()
            if (-not $out) { $out = "Fatto, Cristian." }
            try { Tg-Send $cfg.token $p.chatId $out } catch {}
          } elseif ($t -and $t.status -eq "errore") {
            try { Tg-Send $cfg.token $p.chatId ("Non ci sono riuscito, Cristian: " + [string]$t.result) } catch {}
          } elseif ($ageMin -gt 10) {
            try { Tg-Send $cfg.token $p.chatId "Il comando e' ancora in coda sul centro, Cristian: Jarvis sul PC non ha confermato. Appena il centro risponde te lo esegue, senza duplicarlo." } catch {}
          } else {
            if ($ageMin -gt 2 -and -not $p.warned) {
              $p | Add-Member -NotePropertyName warned -NotePropertyValue $true -Force
              try { Tg-Send $cfg.token $p.chatId "Ricevuto, Cristian: lo sta eseguendo il centro HP, ti rispondo appena conferma." } catch {}
            }
            $still += $p
          }
        }
        $cfg.pending = $still
        Save-Cfg $cfg
      } catch {
        Log ("Controllo ack fallito: " + $_.Exception.Message)
      }
    }
  } catch {
    $failStreak++
    $wait = [Math]::Min(60, [Math]::Pow(2, [Math]::Min($failStreak, 6)))
    Log ("Errore ascolto (tentativo " + $failStreak + ", riprovo tra " +
      $wait + "s): " + $_.Exception.Message)
    Save-State $false ("errore rete Telegram, riprovo da solo (tentativo " + $failStreak + ")")
    Start-Sleep -Seconds $wait
  }
}
