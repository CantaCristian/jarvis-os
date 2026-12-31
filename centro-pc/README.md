# Jarvis Centro PC (HP 255 G7 interim)

Il PC è il centro di Jarvis: barra Comando/Detta/Scrivi, moduli completi,
ponte con azioni in elenco e token, coda/missioni, Telegram e Alexa come
telecomandi verso il centro. Telefono leggero, scelta manuale TELEFONO/PC.

Sicurezza, detta dritta: il ponte ascolta **solo su 127.0.0.1**, mai LAN,
mai internet. **Col token si comanda il PC** (azioni in elenco, ma vere):
trattalo come una chiave di casa, mai in chat, mai nel file pubblicato.
Dal telefono si arriva via **Tailscale Serve** HTTPS verso il loopback.

## Installazione vera (una volta, sull'HP)
1. Apri il link Jarvis sull'HP, scegli **PC**, di' **«scarica barra Windows»**
   e scarica `Jarvis-Windows.zip`.
2. Estrai lo zip in una cartella fissa (es. `Documenti\Jarvis`).
3. Tasto destro su `Installa-Centro-Jarvis.ps1` → **Esegui con PowerShell**
   (chiede amministratore una volta: salva prima l'energia originale,
   avvio automatico al login, niente sospensione da corrente, coperchio
   chiuso senza spegnersi, schermo spento dopo 5 minuti, verifica finale.
   Niente firewall in entrata, niente riserva porta LAN).
4. Avvia `Avvia-Centro-Jarvis.bat`, leggi il **TOKEN** nella finestra del
   ponte e mettilo in Jarvis → Collegamenti su telefono e PC.
   Mai in chat, mai nel file pubblicato.
5. Tailscale, in quest'ordine:
   - **Prima** rinomina l'HP con nome neutro **`centro`**
     (Impostazioni → Sistema → Informazioni → Rinomina) e lascia il nome
     tailnet casuale che Tailscale propone: il nome HTTPS entra in un
     registro pubblico di certificati e non si cancella, quindi niente
     nome tuo.
   - Installa **Tailscale** su HP e iPhone, stesso account, piano
     **Personal (0 euro)**.
   - Sul PC, una volta: `tailscale serve --https=443 http://127.0.0.1:8765`
   - In Jarvis → Collegamenti: `https://centro.NOME-TAILNET.ts.net` + token.
   - **Serve (privato) sì, Funnel mai**: Funnel pubblicherebbe Jarvis
     su internet. Mai aprire la porta 8765 su internet o in LAN.
6. Prova dal telefono: «sul PC apri Word», «salute pc», «centro pc»,
   «come sta l'HP?», «il pc è acceso?».

Sull'HP (AMD A4, 4 GB RAM, SSD) di' «profilo hp»: orb alleggerita,
stessa grafica, funzioni intatte.

## Limiti veri
- H24 solo con HP acceso, collegato alla corrente e utente loggato.
- La pagina da sola, a scheda chiusa, non resta sveglia: il centro è il PC.
- Terminale dal telefono: solo comandi sicuri in elenco
  (`whoami`, `hostname`, `ipconfig`, `dir download/documenti/desktop/immagini`,
  `tasklist`, `disco`). Niente comandi liberi, niente password.
- File dal ponte: solo cartella utente, mai `AppData`, `.ssh`, `token.txt`.
- Coda compiti: `consegnato` ≠ `fatto`; diventa `fatto` solo con ack
  della pagina Jarvis sul PC (`/queue-ack`).
- Per togliere l'avvio automatico: `Disinstalla-Centro-Jarvis.ps1`
  (flag di stop voluto, verifica finale).

## Telefono → centro PC (HTTPS obbligatorio)
Jarvis sul telefono è servito in HTTPS: il browser blocca le chiamate a
`http://IP-DEL-PC:8765` (mixed content), quindi quell'indirizzo dal telefono
NON funziona anche se l'HP è acceso, e il ponte non ascolta in LAN.
Strada vera: Tailscale Serve come sopra. Da fuori casa funziona uguale,
senza aprire porte su internet.

## Supervisore
`Jarvis-Supervisore.ps1` (mutex `Local\`, uno solo) tiene vivi ponte e
barra: sonda `/health` senza token e senza dati (non consuma tentativi,
niente blocco IP), riavvia dopo **3 sonde fallite**, tetto 10 riavvii/ora
per componente con log in `supervisore.log`, rispetta i flag di stop
voluto (`ferma-centro.txt`, `ferma-ponte.txt`, `ferma-barra.txt`).
La barra si riconosce dal titolo `JARVIS BARRA`, non dalla pagina browser.
L'installer registra il supervisore all'avvio, non il .bat.
