# Jarvis TV Bridge - controllo TV smart dalla rete locale, dal centro HP.
# Niente dipendenze: solo PowerShell/.NET gia' presenti su Windows.
# Config e token/pairing SOLO su questo PC (tv-config.json accanto a
# questo file): mai nel file pubblicato, mai in chat.
# Il ponte Jarvis ascolta solo su 127.0.0.1; e' questo componente, sul PC,
# a parlare alla TV in LAN. Il telefono raggiunge il ponte via Tailscale.
# Protocolli locali per marca, dove esistono davvero:
#  Samsung Tizen: REST 8001 + websocket remote control (token da pairing)
#  LG webOS: SSAP websocket 3000 (client-key da pairing a schermo)
#  Philips: JointSpace HTTP 1925 (pairing digest sui modelli nuovi)
#  Android TV/Google TV/TCL Android: ADB 5555 se abilitato sulla TV
#  Roku/TCL Roku: ECP HTTP 8060
#  YouTube: DIAL (POST /apps/YouTube) dove la TV lo espone
# Accensione: Wake-on-LAN col MAC salvato (TV in standby di rete) o
# tasto power del protocollo. CEC da PC Windows non e' disponibile:
# non lo fingiamo.
param([string]$Action = "", [string]$Room = "", [string]$Brand = "",
      [string]$Ip = "", [string]$Name = "", [string]$Mac = "")
$ErrorActionPreference = "SilentlyContinue"
$script:TvRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $script:TvRoot) { $script:TvRoot = (Get-Location).Path }
$script:TvConfigFile = Join-Path $script:TvRoot "tv-config.json"

function Load-TvConfig {
  if (Test-Path $script:TvConfigFile) {
    try {
      $raw = Get-Content $script:TvConfigFile -Raw
      if ($raw) { return @($raw | ConvertFrom-Json) }
    } catch {}
  }
  return @()
}
function Save-TvConfig($list) {
  $json = ConvertTo-Json -InputObject @($list) -Depth 6
  $tmp = $script:TvConfigFile + ".tmp"
  Set-Content -Path $tmp -Value $json -Encoding UTF8
  Move-Item $tmp $script:TvConfigFile -Force
}
function Find-Tv($room, $name) {
  $list = @(Load-TvConfig)
  if (-not $list.Count) { return $null }
  if ($name) {
    $hit = $list | Where-Object { $_.name -eq $name } | Select-Object -First 1
    if ($hit) { return $hit }
  }
  if ($room) {
    $r = ([string]$room).ToLower()
    $hit = $list | Where-Object { ([string]$_.room).ToLower() -eq $r } | Select-Object -First 1
    if ($hit) { return $hit }
    return $null
  }
  return $list[0]
}
function Test-TvPort($ip, $port, $timeoutMs) {
  if (-not $timeoutMs) { $timeoutMs = 900 }
  $client = New-Object Net.Sockets.TcpClient
  try {
    $iar = $client.BeginConnect($ip, $port, $null, $null)
    if (-not $iar.AsyncWaitHandle.WaitOne($timeoutMs)) { return $false }
    $client.EndConnect($iar)
    return $true
  } catch { return $false } finally { $client.Close() }
}
function Tv-Ports($brand) {
  switch (([string]$brand).ToLower()) {
    "samsung" { return @(8001, 8002) }
    "lg" { return @(3000, 3001) }
    "philips" { return @(1925, 1926) }
    "android" { return @(5555, 8008, 8009) }
    "tcl" { return @(5555, 8060, 8008) }
    "roku" { return @(8060) }
    default { return @(8001, 3000, 1925, 5555, 8060, 8008) }
  }
}
function Test-TvReachable($tv) {
  foreach ($port in (Tv-Ports $tv.brand)) {
    if (Test-TvPort $tv.ip $port 900) { return $true }
  }
  return $false
}
function Send-Wol($mac) {
  $clean = ([string]$mac) -replace "[^0-9A-Fa-f]", ""
  if ($clean.Length -ne 12) { throw "MAC non valido per Wake-on-LAN" }
  $bytes = New-Object byte[] 102
  for ($i = 0; $i -lt 6; $i++) { $bytes[$i] = 0xFF }
  $macBytes = for ($i = 0; $i -lt 12; $i += 2) { [Convert]::ToByte($clean.Substring($i, 2), 16) }
  for ($r = 0; $r -lt 16; $r++) {
    for ($i = 0; $i -lt 6; $i++) { $bytes[6 + $r * 6 + $i] = $macBytes[$i] }
  }
  $udp = New-Object Net.Sockets.UdpClient
  try {
    $udp.EnableBroadcast = $true
    $udp.Send($bytes, $bytes.Length, (New-Object Net.IPEndPoint ([Net.IPAddress]::Broadcast, 9))) | Out-Null
  } finally { $udp.Close() }
}
function Invoke-TvHttp($method, $url, $body, $contentType, $timeoutSec) {
  if (-not $timeoutSec) { $timeoutSec = 6 }
  $params = @{ Method = $method; Uri = $url; TimeoutSec = $timeoutSec; UseBasicParsing = $true }
  if ($body) { $params.Body = $body }
  if ($contentType) { $params.ContentType = $contentType }
  try {
    $r = Invoke-WebRequest @params
    return @{ ok = $true; status = [int]$r.StatusCode; body = [string]$r.Content }
  } catch {
    $status = 0
    if ($_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode }
    return @{ ok = $false; status = $status; body = [string]$_.Exception.Message }
  }
}
function Send-TvWebSocket($url, $messages, $waitMs) {
  # messaggi JSON in sequenza, raccoglie le risposte per waitMs totale
  if (-not $waitMs) { $waitMs = 4000 }
  try { [Net.ServicePointManager]::ServerCertificateValidationCallback = { $true } } catch {}
  $ws = New-Object Net.WebSockets.ClientWebSocket
  $cts = New-Object Threading.CancellationTokenSource
  $cts.CancelAfter(12000)
  $replies = @()
  try {
    $ws.ConnectAsync([Uri]$url, $cts.Token).GetAwaiter().GetResult() | Out-Null
    foreach ($msg in $messages) {
      $buf = [Text.Encoding]::UTF8.GetBytes([string]$msg)
      $seg = New-Object ArraySegment[byte] -ArgumentList (, $buf)
      $ws.SendAsync($seg, [Net.WebSockets.WebSocketMessageType]::Text, $true, $cts.Token).GetAwaiter().GetResult() | Out-Null
      Start-Sleep -Milliseconds 350
    }
    $deadline = (Get-Date).AddMilliseconds($waitMs)
    $rbuf = New-Object byte[] 16384
    while ((Get-Date) -lt $deadline -and $ws.State -eq [Net.WebSockets.WebSocketState]::Open) {
      $rcts = New-Object Threading.CancellationTokenSource
      $rcts.CancelAfter(700)
      try {
        $seg = New-Object ArraySegment[byte] -ArgumentList (, $rbuf)
        $res = $ws.ReceiveAsync($seg, $rcts.Token).GetAwaiter().GetResult()
        if ($res.Count -gt 0) {
          $replies += [Text.Encoding]::UTF8.GetString($rbuf, 0, $res.Count)
        }
        if ($res.MessageType -eq [Net.WebSockets.WebSocketMessageType]::Close) { break }
      } catch { break }
    }
    try { $ws.CloseAsync([Net.WebSockets.WebSocketCloseStatus]::NormalClosure, "", [Threading.CancellationToken]::None).GetAwaiter().GetResult() | Out-Null } catch {}
    return @{ ok = $true; replies = $replies }
  } catch {
    return @{ ok = $false; replies = $replies; error = [string]$_.Exception.Message }
  } finally { $ws.Dispose() }
}
function Save-TvToken($tv, $token) {
  if (-not $token) { return }
  $list = @(Load-TvConfig)
  foreach ($item in $list) {
    if ($item.ip -eq $tv.ip -and $item.room -eq $tv.room) {
      $item | Add-Member -NotePropertyName token -NotePropertyValue ([string]$token) -Force
    }
  }
  Save-TvConfig $list
  $tv | Add-Member -NotePropertyName token -NotePropertyValue ([string]$token) -Force
}
# ---- Samsung Tizen ----
function Samsung-Url($tv) {
  $name64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("Jarvis"))
  $url = "ws://" + $tv.ip + ":8001/api/v2/channels/samsung.remote.control?name=" + $name64
  if ($tv.token) { $url += "&token=" + [Uri]::EscapeDataString([string]$tv.token) }
  return $url
}
function Samsung-Key($tv, $key) {
  $msg = @{ method = "ms.remote.control"; params = @{ Cmd = "Click"; DataOfCmd = $key; Option = "false"; TypeOfRemote = "SendRemoteKey" } } | ConvertTo-Json -Compress
  $res = Send-TvWebSocket (Samsung-Url $tv) @($msg) 2500
  foreach ($reply in $res.replies) {
    try {
      $j = $reply | ConvertFrom-Json
      if ($j.event -eq "ms.channel.connect" -and $j.data.token) { Save-TvToken $tv $j.data.token }
      if ($j.event -eq "ms.channel.unauthorized") {
        throw "Samsung chiede conferma a schermo: accetta il pairing sulla TV e riprova"
      }
    } catch {
      if ($_.Exception.Message -match "pairing") { throw }
    }
  }
  if (-not $res.ok) { throw ("websocket Samsung non raggiunto: " + $res.error) }
  return "tasto $key inviato via websocket Tizen"
}
function Samsung-Launch($tv, $app) {
  $ids = @{ youtube = "111299001912"; netflix = "11101200001"; spotify = "3201606009684" }
  $id = $ids[([string]$app).ToLower()]
  if (-not $id) { throw "app $app non in elenco Samsung" }
  $r = Invoke-TvHttp "POST" ("http://" + $tv.ip + ":8001/api/v2/applications/" + $id) $null $null 6
  if (-not $r.ok) { throw ("lancio app Samsung fallito (HTTP " + $r.status + ")") }
  Start-Sleep -Seconds 2
  $check = Invoke-TvHttp "GET" ("http://" + $tv.ip + ":8001/api/v2/applications/" + $id) $null $null 6
  return "app $app lanciata su Samsung (HTTP " + $r.status + ", verifica " + $check.status + ")"
}
# ---- LG webOS SSAP ----
function Lg-Request($tv, $uri, $payload) {
  $register = @{
    type = "register"; id = "register_0"
    payload = @{
      forcePairing = $false; pairingType = "PROMPT"
      manifest = @{
        manifestVersion = 1; appVersion = "1.0"
        permissions = @("LAUNCH", "CONTROL_AUDIO", "CONTROL_POWER", "CONTROL_MEDIA_PLAYBACK", "READ_CURRENT_CHANNEL", "READ_RUNNING_APPS")
      }
    }
  }
  if ($tv.token) { $register.payload["client-key"] = [string]$tv.token }
  $msgs = @(($register | ConvertTo-Json -Depth 6 -Compress))
  if ($uri) {
    $req = @{ type = "request"; id = "req_1"; uri = $uri; payload = $payload }
    $msgs += ($req | ConvertTo-Json -Depth 6 -Compress)
  }
  $res = Send-TvWebSocket ("ws://" + $tv.ip + ":3000") $msgs 5000
  $paired = $false; $answer = $null
  foreach ($reply in $res.replies) {
    try {
      $j = $reply | ConvertFrom-Json
      if ($j.type -eq "registered" -and $j.payload."client-key") {
        Save-TvToken $tv $j.payload."client-key"; $paired = $true
      }
      if ($j.id -eq "req_1") { $answer = $j }
    } catch {}
  }
  if (-not $res.ok) { throw ("websocket LG non raggiunto: " + $res.error) }
  if (-not $paired -and -not $tv.token) {
    throw "LG chiede pairing a schermo: accetta la richiesta sulla TV e riprova"
  }
  if ($uri -and $answer -and $answer.type -eq "error") {
    throw ("LG ha rifiutato " + $uri + ": " + [string]$answer.error)
  }
  return @{ paired = $paired; answer = $answer }
}
function Lg-Launch($tv, $app, $query) {
  $ids = @{ youtube = "youtube.leanback.v4"; netflix = "netflix"; spotify = "spotify-beehive" }
  $id = $ids[([string]$app).ToLower()]
  if (-not $id) { throw "app $app non in elenco LG" }
  $payload = @{ id = $id }
  if ($query -and $app -eq "youtube") { $payload.params = @{ query = [string]$query } }
  Lg-Request $tv "ssap://system.launcher/launch" $payload | Out-Null
  Start-Sleep -Seconds 2
  $fg = Lg-Request $tv "ssap://com.webos.applicationManager/getForegroundAppInfo" @{}
  $fgId = ""
  try { $fgId = [string]$fg.answer.payload.appId } catch {}
  if ($fgId -and $fgId -ne $id) { throw "app in primo piano diversa ($fgId), lancio non verificato" }
  return "app $app lanciata su LG" + $(if ($fgId) { " e verificata in primo piano" } else { " (verifica primo piano non disponibile)" })
}
# ---- Philips JointSpace ----
function Philips-Key($tv, $key) {
  $body = @{ key = $key } | ConvertTo-Json -Compress
  $r = Invoke-TvHttp "POST" ("http://" + $tv.ip + ":1925/6/input/key") $body "application/json" 6
  if ($r.status -eq 401) { throw "Philips chiede pairing (digest): va fatto una volta dal PC con la guida Philips, poi riprova" }
  if (-not $r.ok) { throw ("JointSpace Philips fallito (HTTP " + $r.status + ")") }
  return "tasto $key inviato via JointSpace"
}
function Philips-Launch($tv, $app) {
  $r = Invoke-TvHttp "GET" ("http://" + $tv.ip + ":1925/6/applications") $null $null 6
  if ($r.status -eq 401) { throw "Philips chiede pairing (digest): va fatto una volta dal PC, poi riprova" }
  if (-not $r.ok) { throw ("elenco app Philips non letto (HTTP " + $r.status + ")") }
  $apps = $null
  try { $apps = ($r.body | ConvertFrom-Json).applications } catch {}
  $hit = $apps | Where-Object { ([string]$_.label).ToLower() -match ([string]$app).ToLower() } | Select-Object -First 1
  if (-not $hit) { throw "app $app non trovata sulla Philips" }
  $body = @{ intent = $hit.intent } | ConvertTo-Json -Depth 6 -Compress
  $launch = Invoke-TvHttp "POST" ("http://" + $tv.ip + ":1925/6/activities/launch") $body "application/json" 6
  if (-not $launch.ok) { throw ("lancio app Philips fallito (HTTP " + $launch.status + ")") }
  return "app $app lanciata su Philips"
}
# ---- Roku ECP ----
function Roku-Key($tv, $key) {
  $r = Invoke-TvHttp "POST" ("http://" + $tv.ip + ":8060/keypress/" + $key) $null $null 6
  if (-not $r.ok) { throw ("ECP Roku fallito (HTTP " + $r.status + ")") }
  return "tasto $key inviato via ECP"
}
function Roku-Launch($tv, $app, $query) {
  $ids = @{ youtube = "837"; netflix = "12"; spotify = "22297" }
  $id = $ids[([string]$app).ToLower()]
  if (-not $id) { throw "app $app non in elenco Roku" }
  $url = "http://" + $tv.ip + ":8060/launch/" + $id
  if ($query) { $url += "?contentId=" + [Uri]::EscapeDataString([string]$query) }
  $r = Invoke-TvHttp "POST" $url $null $null 6
  if (-not $r.ok) { throw ("lancio app Roku fallito (HTTP " + $r.status + ")") }
  return "app $app lanciata su Roku"
}
# ---- Android TV via ADB (solo se abilitato sulla TV) ----
function Android-Adb($tv, $argsList) {
  $adb = Get-Command adb -ErrorAction SilentlyContinue
  if (-not $adb) {
    throw "Android TV: serve adb sul PC o debug ADB abilitato sulla TV (Impostazioni > Sistema > Opzioni sviluppatore). Senza, non comando la TV e non fingo"
  }
  $target = [string]$tv.ip + ":5555"
  & $adb.Source connect $target | Out-Null
  $out = & $adb.Source -s $target shell @argsList 2>&1
  if ($LASTEXITCODE -ne 0) { throw ("ADB fallito: " + ($out -join " ")) }
  return ($out -join " ")
}
function Android-Key($tv, $code) {
  Android-Adb $tv @("input", "keyevent", [string]$code) | Out-Null
  return "keyevent $code inviato via ADB"
}
function Android-Launch($tv, $app, $query) {
  $pkgs = @{ youtube = "com.google.android.youtube.tv"; netflix = "com.netflix.ninja"; spotify = "com.spotify.tv.android" }
  $pkg = $pkgs[([string]$app).ToLower()]
  if (-not $pkg) { throw "app $app non in elenco Android TV" }
  if ($query -and $app -eq "youtube") {
    $url = "https://www.youtube.com/results?search_query=" + [Uri]::EscapeDataString([string]$query)
    Android-Adb $tv @("am", "start", "-a", "android.intent.action.VIEW", "-d", $url, $pkg) | Out-Null
    return "YouTube aperto su Android TV con ricerca «$query» (risultati a schermo)"
  }
  Android-Adb $tv @("monkey", "-p", $pkg, "-c", "android.intent.category.LAUNCHER", "1") | Out-Null
  return "app $app lanciata su Android TV"
}
# ---- DIAL YouTube (cerca -> riproduci un video preciso) ----
function Find-YoutubeVideoId($query) {
  $url = "https://www.youtube.com/results?search_query=" + [Uri]::EscapeDataString([string]$query)
  try {
    $r = Invoke-WebRequest -Uri $url -TimeoutSec 10 -UseBasicParsing -Headers @{ "User-Agent" = "Mozilla/5.0" }
    $m = [regex]::Match([string]$r.Content, '"videoId":"([A-Za-z0-9_-]{11})"')
    if ($m.Success) { return $m.Groups[1].Value }
  } catch {}
  return $null
}
function Dial-Youtube($tv, $videoId) {
  foreach ($port in @(8008, 8080, 8009)) {
    $r = Invoke-TvHttp "POST" ("http://" + $tv.ip + ":" + $port + "/apps/YouTube") ("v=" + $videoId) "text/plain" 6
    if ($r.ok -or $r.status -eq 201) { return "YouTube DIAL avviato sul video $videoId (porta $port)" }
  }
  throw "DIAL YouTube non esposto da questa TV"
}
function Tv-KeyFor($tv, $action) {
  $brand = ([string]$tv.brand).ToLower()
  switch ($brand) {
    "samsung" {
      $map = @{ "power-off" = "KEY_POWER"; "volume-up" = "KEY_VOLUP"; "volume-down" = "KEY_VOLDOWN"; "mute" = "KEY_MUTE"; "pause" = "KEY_PAUSE"; "play" = "KEY_PLAY" }
      return Samsung-Key $tv $map[$action]
    }
    "lg" {
      $map = @{ "power-off" = "ssap://system/turnOff"; "volume-up" = "ssap://audio/volumeUp"; "volume-down" = "ssap://audio/volumeDown"; "mute" = "ssap://audio/setMute"; "pause" = "ssap://media.controls/pause"; "play" = "ssap://media.controls/play" }
      $payload = @{}
      if ($action -eq "mute") { $payload = @{ mute = $true } }
      Lg-Request $tv $map[$action] $payload | Out-Null
      return "comando $action inviato via SSAP LG"
    }
    "philips" {
      $map = @{ "power-off" = "Standby"; "volume-up" = "VolumeUp"; "volume-down" = "VolumeDown"; "mute" = "Mute"; "pause" = "Pause"; "play" = "Play" }
      return Philips-Key $tv $map[$action]
    }
    "roku" {
      $map = @{ "power-off" = "PowerOff"; "volume-up" = "VolumeUp"; "volume-down" = "VolumeDown"; "mute" = "VolumeMute"; "pause" = "Play"; "play" = "Play" }
      return Roku-Key $tv $map[$action]
    }
    default {
      $map = @{ "power-off" = 26; "volume-up" = 24; "volume-down" = 25; "mute" = 164; "pause" = 127; "play" = 126 }
      return Android-Key $tv $map[$action]
    }
  }
}
function Tv-LaunchApp($tv, $app, $query) {
  $brand = ([string]$tv.brand).ToLower()
  switch ($brand) {
    "samsung" { return Samsung-Launch $tv $app }
    "lg" { return Lg-Launch $tv $app $query }
    "philips" { return Philips-Launch $tv $app }
    "roku" { return Roku-Launch $tv $app $query }
    default { return Android-Launch $tv $app $query }
  }
}
function Invoke-TvSequence($body) {
  $steps = @()
  $addStep = {
    param($name, $ok, $detail)
    $script:steps += @{ step = $name; ok = [bool]$ok; detail = [string]$detail }
  }
  $script:steps = @()
  $action = [string]$body.action
  $room = [string]$body.room
  $app = [string]$body.app
  $query = [string]$body.query
  $tv = Find-Tv $room ([string]$body.name)
  if (-not $tv) {
    $list = @(Load-TvConfig)
    $msg = if ($list.Count) {
      "Nessuna TV configurata per la stanza «$room». TV note: " + (($list | ForEach-Object { $_.name + " (" + $_.room + ", " + $_.brand + ")" }) -join ", ")
    } else {
      "Nessuna TV configurata sul centro HP: non simulo niente. Di' «collega tv» e la configuriamo insieme (marca, stanza, IP), poi pairing a schermo."
    }
    return @{ ok = $false; configured = ($list.Count -gt 0); steps = @(); message = $msg;
              alternative = "«collega tv» per il setup guidato, oppure «cerca tv in rete» dal centro HP" }
  }
  $label = [string]$tv.name + " (" + [string]$tv.room + ", " + [string]$tv.brand + ")"
  try {
    if ($action -eq "status") {
      $reach = Test-TvReachable $tv
      & $addStep "raggiungibile" $reach $(if ($reach) { "risponde in rete locale" } else { "non risponde: spenta, standby senza rete o IP cambiato" })
      return @{ ok = $reach; configured = $true; reachable = $reach; tv = $label; steps = $script:steps;
                message = "TV $label configurata, " + $(if ($reach) { "raggiungibile adesso" } else { "non raggiungibile adesso" }) }
    }
    if ($action -eq "pair") {
      switch (([string]$tv.brand).ToLower()) {
        "samsung" { Samsung-Key $tv "KEY_HOME" | Out-Null }
        "lg" { Lg-Request $tv $null @{} | Out-Null }
        default { throw "pairing per $($tv.brand): segui la guida a schermo della TV (ADB/JointSpace), poi riprova «stato tv»" }
      }
      & $addStep "pairing" $true "token salvato solo sul PC"
      return @{ ok = $true; configured = $true; tv = $label; steps = $script:steps;
                message = "Pairing TV $label riuscito, token salvato solo sul centro HP" }
    }
    # accensione quando serve
    $needsOn = @("power-on", "launch-app", "play-query", "play") -contains $action
    if ($needsOn -and -not (Test-TvReachable $tv)) {
      if ($tv.mac) {
        Send-Wol $tv.mac
        & $addStep "accendi (Wake-on-LAN)" $true "pacchetto magico inviato al MAC salvato"
        $deadline = (Get-Date).AddSeconds(25)
        $up = $false
        while ((Get-Date) -lt $deadline) {
          Start-Sleep -Seconds 2
          if (Test-TvReachable $tv) { $up = $true; break }
        }
        & $addStep "verifica accensione" $up $(if ($up) { "TV risponde in rete" } else { "TV ancora non risponde dopo WoL" })
        if (-not $up) { throw "accensione non verificata: standby di rete/WoL da abilitare nelle impostazioni TV" }
      } else {
        & $addStep "accendi" $false "TV non raggiungibile e MAC non salvato: niente Wake-on-LAN"
        throw "TV spenta o irraggiungibile e MAC non configurato: accendila col telecomando una volta, poi «collega tv» per salvare il MAC"
      }
    } elseif ($needsOn) {
      & $addStep "accendi" $true "TV gia' raggiungibile in rete"
    }
    switch ($action) {
      "power-on" {
        return @{ ok = $true; configured = $true; tv = $label; steps = $script:steps;
                  message = "TV $label accesa e verificata in rete" }
      }
      "play-query" {
        if (-not $app) { $app = "youtube" }
        if ($app -eq "youtube" -and $query) {
          $videoId = Find-YoutubeVideoId $query
          if ($videoId) {
            try {
              $detail = Dial-Youtube $tv $videoId
              & $addStep "apri YouTube e riproduci" $true $detail
              return @{ ok = $true; configured = $true; tv = $label; steps = $script:steps;
                        message = "In riproduzione su TV $label: «$query» via YouTube" }
            } catch {
              & $addStep "DIAL YouTube" $false $_.Exception.Message
            }
          } else {
            & $addStep "cerca su YouTube" $false "nessun video trovato per «$query»"
          }
        }
        $detail = Tv-LaunchApp $tv $app $query
        & $addStep "apri app" $true $detail
        if ($query -and $app -ne "youtube") {
          & $addStep "cerca" $false "ricerca dentro $app non disponibile via protocollo locale"
          return @{ ok = $false; configured = $true; tv = $label; steps = $script:steps;
                    message = "Mi sono fermato alla ricerca: $app e' aperta su TV $label, ma cercare «$query» dentro $app non si puo' dal protocollo locale. Alternativa: telecomando vocale della TV, o «metti $query su YouTube sulla tv»" }
        }
        if ($query) {
          & $addStep "cerca e riproduci" $false "app aperta con ricerca, riproduzione non verificata dal protocollo"
          return @{ ok = $false; configured = $true; tv = $label; steps = $script:steps;
                    message = "YouTube e' aperta su TV $label con la ricerca «$query», ma la riproduzione non e' verificata: premi OK sul telecomando o dimmi «play tv»" }
        }
        return @{ ok = $true; configured = $true; tv = $label; steps = $script:steps;
                  message = "App $app aperta su TV $label" }
      }
      "launch-app" {
        $detail = Tv-LaunchApp $tv $app $query
        & $addStep "apri app" $true $detail
        return @{ ok = $true; configured = $true; tv = $label; steps = $script:steps;
                  message = "App $app aperta su TV $label" }
      }
      default {
        $detail = Tv-KeyFor $tv $action
        & $addStep $action $true $detail
        return @{ ok = $true; configured = $true; tv = $label; steps = $script:steps;
                  message = "Fatto su TV $label: $action ($detail)" }
      }
    }
  } catch {
    $failed = [string]$_.Exception.Message
    & $addStep "fallito" $false $failed
    return @{ ok = $false; configured = $true; tv = $label; steps = $script:steps;
              message = "Non l'ho fatto, Cristian: mi sono fermato qui - $failed";
              alternative = "controlla TV accesa e stessa rete dell'HP, poi «diagnosi tv»" }
  }
}
function Discover-Tvs {
  # SSDP M-SEARCH: raccoglie LOCATION e legge nome/marca dalla descrizione
  $found = @{}
  $udp = New-Object Net.Sockets.UdpClient
  try {
    $udp.Client.ReceiveTimeout = 2500
    $crlf = [string][char]13 + [char]10
    $msg = "M-SEARCH * HTTP/1.1" + $crlf + "HOST: 239.255.255.250:1900" + $crlf + 'MAN: "ssdp:discover"' + $crlf + "MX: 2" + $crlf + "ST: ssdp:all" + $crlf + $crlf
    $buf = [Text.Encoding]::ASCII.GetBytes($msg)
    $ep = New-Object Net.IPEndPoint ([Net.IPAddress]::Parse("239.255.255.250"), 1900)
    $udp.Send($buf, $buf.Length, $ep) | Out-Null
    $deadline = (Get-Date).AddSeconds(4)
    while ((Get-Date) -lt $deadline) {
      try {
        $remote = New-Object Net.IPEndPoint ([Net.IPAddress]::Any, 0)
        $data = $udp.Receive([ref]$remote)
        $text = [Text.Encoding]::ASCII.GetString($data)
        $loc = [regex]::Match($text, "(?im)^LOCATION:\s*(\S+)")
        if ($loc.Success -and -not $found.ContainsKey($remote.Address.ToString())) {
          $found[$remote.Address.ToString()] = $loc.Groups[1].Value
        }
      } catch { break }
    }
  } finally { $udp.Close() }
  $results = @()
  foreach ($ip in $found.Keys) {
    $name = ""; $brand = "sconosciuta"; $model = ""
    try {
      $desc = Invoke-WebRequest -Uri $found[$ip] -TimeoutSec 4 -UseBasicParsing
      $xml = [string]$desc.Content
      $name = [regex]::Match($xml, "<friendlyName>([^<]+)</friendlyName>").Groups[1].Value
      $man = [regex]::Match($xml, "<manufacturer>([^<]+)</manufacturer>").Groups[1].Value
      $model = [regex]::Match($xml, "<modelName>([^<]+)</modelName>").Groups[1].Value
      $all = ($name + " " + $man + " " + $model).ToLower()
      if ($all -match "samsung") { $brand = "samsung" }
      elseif ($all -match "lg|webos") { $brand = "lg" }
      elseif ($all -match "philips") { $brand = "philips" }
      elseif ($all -match "tcl") { $brand = "tcl" }
      elseif ($all -match "roku") { $brand = "roku" }
      elseif ($all -match "android|google|sony|hisense") { $brand = "android" }
    } catch {}
    $results += @{ ip = $ip; name = $name; brand = $brand; model = $model; location = $found[$ip] }
  }
  return $results
}
function Tv-StatusSummary {
  $list = @(Load-TvConfig)
  if (-not $list.Count) { return @{ configured = $false; tvs = @(); message = "nessuna TV configurata sul centro HP" } }
  $tvs = @()
  foreach ($tv in $list) {
    $tvs += @{ name = [string]$tv.name; room = [string]$tv.room; brand = [string]$tv.brand;
               ip = [string]$tv.ip; paired = [bool]$tv.token; reachable = (Test-TvReachable $tv) }
  }
  return @{ configured = $true; tvs = $tvs;
            message = (($tvs | ForEach-Object {
              $_.name + " (" + $_.room + ", " + $_.brand + "): " +
              $(if ($_.reachable) { "raggiungibile" } else { "non raggiungibile" }) +
              $(if ($_.paired) { ", pairing salvato" } else { ", pairing da fare" })
            }) -join "; ") }
}
# CLI solo se chiamato con -Action (dot-source dal ponte definisce e basta)
if ($Action) {
  switch ($Action.ToLower()) {
    "discover" {
      $found = @(Discover-Tvs)
      if (-not $found.Count) { Write-Host "Nessuna TV trovata via SSDP: controlla che sia accesa e sulla stessa rete dell'HP." }
      $found | ForEach-Object { Write-Host ($_.ip + "  " + $_.brand + "  " + $_.name + "  " + $_.model) }
    }
    "config" {
      if (-not $Brand -or -not $Ip -or -not $Room) {
        Write-Host "Uso: Jarvis-TV.ps1 -Action config -Brand samsung|lg|philips|android|tcl|roku -Ip 192.168.1.x -Room salotto [-Name TV] [-Mac AA:BB:CC:DD:EE:FF]"
        break
      }
      $list = @(Load-TvConfig | Where-Object { $_.room -ne $Room })
      $list += [pscustomobject]@{ name = $(if ($Name) { $Name } else { "TV $Room" }); room = $Room;
                                 brand = $Brand.ToLower(); ip = $Ip; mac = $Mac; token = "" }
      Save-TvConfig $list
      Write-Host "TV $Room ($Brand, $Ip) salvata solo su questo PC. Ora: -Action pair -Room $Room e accetta a schermo."
    }
    "pair" {
      $res = Invoke-TvSequence @{ action = "pair"; room = $Room }
      Write-Host $res.message
    }
    "status" {
      $sum = Tv-StatusSummary
      Write-Host $sum.message
    }
    default { Write-Host "Azioni: discover, config, pair, status" }
  }
}
