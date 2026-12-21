# Jarvis — app iOS nativa con Dynamic Island

App SwiftUI per Cristian: carica la pagina Jarvis in una WKWebView e aggiunge
la **Live Activity** vera di iOS (Dynamic Island espansa/compatta/minima +
schermata di blocco) per gli stati: in ascolto, sta pensando, sta parlando,
timer, azione in corso.

> ⚠️ Stato onesto: questo è **codice sorgente**. Non è stato ancora
> compilato né installato. Nessuna password, chiave Groq o token è
> dentro questi file.
>
> **Non serve un Mac tuo.** Il futuro PC di Cristian sarà Windows, quindi
> la strada giusta è: GitHub compila l'app su un suo Mac (gratis, repo
> pubblico) producendo `Jarvis-unsigned.ipa`; poi da Windows, con
> SideStore/AltStore, l'IPA viene firmata con l'Apple ID gratuito e
> installata sull'iPhone. Vedi "Strada senza Mac (Windows)" sotto.
> La strada Xcode resta valida solo se capita un Mac a disposizione.

## Cosa c'è dentro

```
jarvis-ios/
├── Jarvis.xcodeproj/          progetto Xcode (2 target già collegati)
├── Jarvis/                    target app
│   ├── JarvisApp.swift        ingresso app
│   ├── ContentView.swift      pagina Jarvis + barra Ascolto/Timer/Fine + impostazioni URL
│   ├── JarvisWebView.swift    WKWebView + ponte JS window.JarvisNative
│   ├── LiveActivityManager.swift  avvia/aggiorna/chiude la Live Activity
│   ├── Info.plist             permessi microfono/voce/camera/posizione + Live Activities
│   └── Jarvis.entitlements    App Group (opzionale, vedi Problemi)
├── JarvisWidget/              target estensione widget
│   ├── JarvisWidgetBundle.swift
│   ├── JarvisLiveActivity.swift   Dynamic Island espansa/compatta/minima + lock screen
│   ├── Info.plist
│   └── JarvisWidget.entitlements  (opzionale)
└── Shared/
    └── JarvisActivityAttributes.swift   stato condiviso app/widget
```

Requisiti: iOS 17 o superiore. La **Dynamic Island** esiste solo su
iPhone 14 Pro / 14 Pro Max e modelli successivi con Dynamic Island;
sugli altri iPhone la stessa Live Activity compare in schermata di blocco.

## Strada senza Mac (Windows) — quella per Cristian

1. Pubblica nel repo `jarvis-os` la cartella `jarvis-ios/` e il workflow
   `.github/workflows/build-jarvis-ipa.yml` (già pronto in
   `jarvis-ios/.github/workflows/`, va spostato nella radice del repo).
2. Su GitHub: **Actions > Build Jarvis IPA > Run workflow**. Un Mac di
   GitHub compila l'app gratis e produce l'artefatto
   `Jarvis-unsigned.ipa` (scaricabile, resta 90 giorni).
3. Quando ci sarà il PC Windows: installa **SideStore** sull'iPhone
   (setup iniziale una volta dal PC, poi si rinnova da solo sul telefono)
   oppure AltStore con AltServer su Windows.
4. In SideStore/AltStore installa `Jarvis-unsigned.ipa` e, se chiede
   delle **estensioni dell'app, tienile**: l'estensione widget è quella
   che disegna la Dynamic Island. Senza, l'app funziona ma niente isola.
5. Attiva **Modalità sviluppatore** (Impostazioni > Privacy e sicurezza)
   e autorizza l'Apple ID in **VPN e gestione dispositivo**, come sotto.

Limiti veri dell'Apple ID gratuito: firma **7 giorni** (SideStore la
rinnova in automatico), massimo **3 app** firmate così sul telefono
(SideStore conta come una, Jarvis la seconda), 10 App ID a settimana
(Jarvis ne usa 2: app + estensione widget). Le Live Activities **non**
richiedono l'account sviluppatore a pagamento; quello servirebbe solo
per firma di 1 anno/TestFlight/App Store, e va deciso consapevolmente.

## Installarla con un Mac (alternativa, gratis, Apple ID personale)

Serve un **Mac** (tuo o di qualcuno di fiducia) con **Xcode** installato
(gratis dal Mac App Store, è grande: diversi GB).

1. Copia la cartella `jarvis-ios` sul Mac.
2. Apri `Jarvis.xcodeproj` con Xcode. Se chiede di fidarti del progetto, accetta.
3. In Xcode: **Settings > Accounts > +** e accedi con il tuo **Apple ID**
   (va bene quello gratuito, non serve l'abbonamento sviluppatore).
   La password la scrivi tu in Xcode, mai in chat.
4. Nella colonna sinistra seleziona il progetto **Jarvis**, poi il target
   **Jarvis** > scheda **Signing & Capabilities**:
   - spunta **Automatically manage signing**;
   - in **Team** scegli il tuo nome con scritto **(Personal Team)**.
5. Ripeti il passo 4 per il target **JarvisWidgetExtension** (stesso Team).
   - Se Xcode segnala che il Bundle Identifier è già usato, cambialo in
     entrambi i target, es. `com.cristian.jarvis2` e
     `com.cristian.jarvis2.widget` (il widget deve iniziare con quello dell'app).
6. Controlla che `Shared/JarvisActivityAttributes.swift` appartenga a
   **entrambi** i target: seleziona il file, pannello destro
   **Target Membership** > spunte su Jarvis e JarvisWidgetExtension.
   (Nel progetto fornito è già così; ricontrolla se sposti file.)
7. Collega l'iPhone al Mac con il cavo, sbloccalo e tocca **Autorizza**
   se compare la richiesta. In alto in Xcode scegli il tuo iPhone come
   destinazione (accanto allo schema "Jarvis").
8. Se è la prima volta: sull'iPhone **Impostazioni > Privacy e sicurezza >
   Modalità sviluppatore** > attiva, riavvia e conferma. (Compare solo
   dopo aver collegato l'iPhone a Xcode una volta.)
9. In Xcode premi **▶ Run** (Cmd+R). Xcode compila, firma e installa
   Jarvis sull'iPhone.
10. Primo avvio: se iOS blocca l'app ("Sviluppatore non attendibile"),
    vai in **Impostazioni > Generali > VPN e gestione dispositivo**,
    tocca il tuo Apple ID e **Autorizza**.
11. Apri Jarvis, consenti microfono/camera/posizione quando li chiede,
    poi tocca **Ascolto** nella barra in basso: la Dynamic Island deve
    mostrare "Jarvis in ascolto". Tocca **Fine** per chiuderla.
12. Se non compare: **Impostazioni > Jarvis > Live Activities** deve
    essere attiva, e anche **Impostazioni > Face ID e codice** non deve
    nascondere le Live Activities in schermata di blocco.

Per aggiornare l'URL della pagina Jarvis senza ricompilare: ingranaggio
in basso a destra nell'app > incolla il nuovo link pubblicato > Salva.

## Collegare la pagina web alla Dynamic Island

Nella pagina Jarvis (JavaScript) è disponibile:

```js
window.JarvisNative.setState({ mode: "listening" });
window.JarvisNative.setState({ mode: "thinking", detail: "Cerco…" });
window.JarvisNative.setState({ mode: "speaking" });
window.JarvisNative.setState({ mode: "timer", minutes: 10, title: "Timer pasta" });
window.JarvisNative.setState({ mode: "action", title: "Apro Spotify" });
window.JarvisNative.setState({ mode: "end" });   // chiude la Live Activity
```

Fuori dall'app nativa (browser normale) `window.JarvisNative` non esiste:
la pagina deve controllare `if (window.JarvisNative)` prima di chiamarlo.

## Limiti veri (da sapere prima)

- **Firma gratuita = 7 giorni.** Con l'Apple ID gratuito (Personal Team)
  l'app installata **scade dopo 7 giorni** e smette di aprirsi: va
  ricollegata al Mac e reinstallata con Run. Inoltre ci sono limiti sul
  numero di app installabili così contemporaneamente.
- **Permanente / TestFlight = account sviluppatore a pagamento.**
  Per installazioni che durano (fino a 1 anno), TestFlight o App Store
  serve l'**Apple Developer Program** (abbonamento annuale a pagamento;
  verifica il prezzo attuale su developer.apple.com prima di decidere).
  Nessun pagamento va fatto senza averlo deciso consapevolmente.
- **Serve un Mac per compilare**, ma può essere quello gratuito di
  GitHub Actions: da Windows si firma e installa con SideStore/AltStore.
  Dal telefono da solo, senza nessun computer per il primo setup, no.
- La Dynamic Island mostra stato e timer: **non** può contenere pulsanti
  complessi né far girare la pagina web. Le azioni vere restano nell'app.
- Una Live Activity dura al massimo ~8 ore (limite iOS) e può essere
  chiusa dal sistema; gli aggiornamenti arrivano dall'app aperta o,
  in futuro, da notifiche push con server (non incluso qui).
- Microfono in background continuo: iOS lo limita fortemente; l'ascolto
  continuo resta una funzione da usare con l'app aperta.

## Problemi frequenti

- **Errore di firma su App Groups**: i file `.entitlements` non sono
  attivi di default proprio per questo. Lasciali così: la Live Activity
  funziona anche senza App Group. Servirà solo se app e widget dovranno
  condividere dati salvati.
- **"Failed to register bundle identifier"**: cambia i Bundle Identifier
  come al passo 5, in entrambi i target.
- **La pagina carica una versione vecchia**: aggiorna l'URL dal
  ingranaggio in app con l'ultimo link pubblicato.
- **La Dynamic Island non si espande**: tocco prolungato sull'isola;
  la vista espansa è quella con titolo e dettaglio.
