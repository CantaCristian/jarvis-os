# Jarvis Centro PC (HP 255 G7 interim)

Il PC è il centro di Jarvis: barra Comando/Detta/Scrivi, moduli completi,
ponte con azioni in elenco e token, coda/missioni, Telegram e Alexa come
telecomandi verso il centro. Telefono leggero, scelta manuale TELEFONO/PC.

## Installazione vera (una volta, sull'HP)
1. Apri il link Jarvis sull'HP, scegli **PC**, di' **«scarica barra Windows»**
   e scarica `Jarvis-Windows.zip`.
2. Estrai lo zip in una cartella fissa (es. `Documenti\Jarvis`).
3. Tasto destro su `Installa-Centro-Jarvis.ps1` → **Esegui con PowerShell**
   (chiede amministratore una volta: avvio automatico al login, firewall
   solo rete privata, niente sospensione da corrente, coperchio chiuso
   senza spegnersi, schermo spento dopo 5 minuti).
4. Avvia `Avvia-Centro-Jarvis.bat`, leggi il **TOKEN** nella finestra del
   ponte e mettilo in Jarvis → Collegamenti su telefono e PC.
   Mai in chat, mai nel file pubblicato.
5. Dal telefono in casa: indirizzo ponte `http://IP-DEL-PC:8765`
   (di' a Jarvis «rete pc»). Da fuori casa: **Tailscale**.
   Mai aprire la porta 8765 su internet.
6. Prova dal telefono: «sul PC apri Word», «salute pc», «centro pc».

Sull'HP (AMD A4, 4 GB RAM, SSD) di' «profilo hp»: orb alleggerita,
stessa grafica, funzioni intatte.

## Limiti veri
- H24 solo con HP acceso, collegato alla corrente e utente loggato.
- La pagina da sola, a scheda chiusa, non resta sveglia: il centro è il PC.
- Terminale dal telefono: solo comandi sicuri in elenco
  (`whoami`, `hostname`, `ipconfig`, `dir download/documenti/desktop/immagini`,
  `tasklist`, `disco`). Niente comandi liberi, niente password.
- Per togliere l'avvio automatico: `Disinstalla-Centro-Jarvis.ps1`.
