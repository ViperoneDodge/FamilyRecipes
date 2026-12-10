# HANDOFF – FamilyRecipes (10/12/2026)

Passaggio di consegne tra sessioni di Claude Code. Niente segreti qui: chiavi e password le ha Gianluca.
Si lavora per Gianluca, in italiano, risposte brevi.

## Dove lavorare
- Repository **privato** `ViperoneDodge/FamilyRecipes`. Dal 02/12/2026 **si lavora solo su `main`** (Gianluca ha
  chiesto un unico ramo). Il vecchio ramo `claude/familyrecipes-app-7nxavy` è tutto dentro `main` e va cancellato
  da GitHub (da qui il proxy non lo permette). `build-log` = solo il log dell'ultimo build Android (lo scrive `build.yml`).
- **Ogni push su `main` avvia il build Android e crea una Release** (e, se cambia `docs/`, pubblica il sito).
  Per salvare senza build (documentazione, lavoro a metà) scrivere **`[skip ci]`** nel messaggio del commit.
  Pushare con build solo con l'OK di Gianluca. Il build iPhone si avvia a mano:
  `gh api -X POST repos/ViperoneDodge/FamilyRecipes/actions/workflows/ios.yml/dispatches -f ref=main`.
- Ramo **`windows-prova`**: serve solo a far partire la build Windows di prova (`windows.yml` parte al push su
  quel ramo). Per una nuova prova: unire `main` in `windows-prova` e pusharlo. Dal 10/12 tutto è su `main`.
- Un'altra sessione («Agente Test & Controlli») rilegge i commit e manda segnalazioni: valutarle e correggerle.

## Stato delle versioni
| Versione | Dove | Note |
|---|---|---|
| 1.12.0 (Android 24) | Release `v1.12.0-build32` | **AAB firmato con la chiave di caricamento** (SHA-1 `43:AF:5C:…:1C:83`) + APK |
| 1.12.0 (iOS build 11) | TestFlight | caricata il 30/11 dal ramo di sviluppo (stesso codice di main) |
| 1.12.0 | **sugli store** (03/12) | prima versione pubblicata, senza pubblicità |
| 1.13.0+26 (iOS build 13) | Release `v1.13.0-build34`, TestFlight | pubblicità con **ID AdMob veri** (03/12); `docs/app-ads.txt` pubblicato |
| 1.14.0+27 (iOS build 14) | Release `v1.14.0-build35`, TestFlight (04/12) | correzioni gruppi, Excel del gruppo, QR menù da galleria |
| 1.15.0+28 | Release `v1.15.0-build36` (solo Android) | build iPhone fermata su richiesta di Gianluca: superata dalla 1.15.1 |
| 1.15.1+29 | Release `v1.15.1-build37`, TestFlight (10/12) | menù nei gruppi, commensali con conferma |
| **1.16.0+30** | Release `v1.16.0-build38`, TestFlight, Windows `v1.16.0_win7-build7` (10/12) | **in revisione Apple** (10/12). Windows completo, codice per il PC, impostazioni sull'account. Play Store a cura di Gianluca |

**Apple 2.3.6 (Accurate Metadata)**: rifiuto perché l'app ha pubblicità ma nella classificazione età
«Advertising» era No. Gianluca l'ha messo su **Yes** il 10/12 (classificazione 4+). Tenerlo così.

## 1.14.0 (04/12) – cosa è cambiato
- **Gruppi che non si aggiornavano** (andromedaryo vedeva «Nessun gruppo», l'admin non vedeva i nuovi membri;
  i dati su Firestore erano giusti): l'ascolto `books where members array-contains` ora usa
  `includeMetadataChanges: true` (prima, se la copia locale era uguale al server, `onGroups` non partiva mai) e
  dopo un errore riparte da solo dopo 30 s (`SyncService.start(onError:)`). Verificato da Gianluca sui telefoni.
- **Ruoli**: chi veniva tolto restava in `admins` e rientrando col codice tornava admin. Ora `removeMember` e
  `joinGroup` lo tolgono da `admins`; in `roleOf` e nelle regole la sola lettura vince su `admins`; un admin non può
  mettere un altro admin in sola lettura. **Regole pubblicate il 04/12** (commit `40178b3`, ripubblicate con
  `2f46adc`): emulatore 103 ok, 0 buchi.
- Gruppo → **«Esporta in Excel»** (tutte le ricette e i menù del gruppo, stesso modulo); QR del menù leggibile
  anche **da un'immagine della galleria**.
- Attenzione: «Elimina account» cancella i gruppi **creati** da quell'account (per tutti i membri).

## Windows (prova, 08/12)
- `.github/workflows/windows.yml` (runner windows-latest): `flutter create --platforms windows`, warning C++ non
  bloccanti (come MFM), zip in una **pre-release**. Serve `CMAKE_POLICY_VERSION_MINIMUM=3.5` (l'SDK C++ di
  firebase_core 3.x dichiara CMake < 3.5). Prima prova riuscita: pre-release `v1.14.0_win2-build2`. Si estrae e si avvia `familyrecipes.exe`.
- Nel codice `isWindows` (`lib/platform.dart`); su PC sono spenti pubblicità (già solo telefono), acquisti
  (`ProService`), push, notifiche locali, accesso Google (resta email/password). Firebase su Windows usa le
  opzioni dell'app Android (non c'è un'app web registrata): se la chiave API è limitata ad Android, l'accesso
  online da PC non funziona → creare un'app **Web** in Firebase e usarne apiKey/appId per Windows (come MFM).
- Senza implementazione su PC: lettura QR con fotocamera, lettura testo da foto (ML Kit), traduzione.

## 1.15–1.16 (10/12) – cosa è cambiato
- Gruppo: «Nuovo menù» accanto a «Nuova ricetta» (come in «Le mie», gruppo già scelto); nella linguetta «Menù»
  del gruppo anche i menù-evento del gruppo (`RecipeBrowser.menus`, `eventCard`).
- Menù: **commensali per nome** (`MenuEvent.people`, `EventGuest{name, confirmed}`): nuovo = non confermato,
  tocco = spunta; con i nomi il totale è quanti sono; «Confermati N su M»; anche nel PDF (non nell'Excel).
  Test `test/commensali_test.dart`.
- 1.16: unito il ramo Windows (sotto) in `main`.

## Windows come MyFleetManager 2.7 (09/12; in `main` dal 10/12, nella 1.16.0)
Richiesta di Gianluca (via Jarvis, confermata in chat): portate le modifiche Windows di MFM (`windows-prova` e
`versione-2.7`). Ultima build Windows di prova: `v1.15.1_win6-build6`.
- Finestra larga quanto la pagina, nome e icona (`tool/patch_windows.py`), Esc per tornare indietro.
- Su PC i file si salvano davvero (`lib/services/save_file.dart`: `saveBytesAs`, `shareOrSaveFile` al posto di
  «Condividi»); dati in AppData invece di Documenti; niente scheda Notifiche.
- Scritte «computer» al posto di «telefono» (`chiave@pc`, 16 chiavi in 36 lingue, usate solo su Windows).
- Impostazioni → Account: tipo di accesso (Google, Apple, email).
- **Impostazioni sull'account** (`users/{uid}.prefs`: tema, lingua, ordine, preferiti, pagina iniziale): il
  telefono comanda, il PC le adotta; `deviceId` per non riprendere le proprie.
- **Codice per il PC** (solo Pro, per chi entra con Google/Apple): Impostazioni → Account sul telefono genera il
  codice (imposta il segreto come password e salva `pccodes/{id}`), sul PC «Entra con il codice del telefono».
  Regole con `pccodes` pubblicate il 09/12 (ora uguali a quelle di `main`). Emulatore: 116 ok, 0 buchi.
- Le app negli store (fino alla 1.15.1) non hanno ancora il codice per il PC: arriva con la prossima versione.
- Non portato (senza equivalente in FR): condivisione del singolo veicolo, valute, campi Excel dei veicoli,
  tipo di accesso dei membri nei gruppi (`memberVia`, richiede regole sui gruppi).

## Cosa c'è nella 1.12.0
- **Tre ambienti**: ricette per categoria · **Menù degli eventi** (scheda «Menù») · **Settimana** (pianificazione).
- **Menù degli eventi** (`MenuEvent`/`EventDish` in `models.dart`, `lib/screens/events_screen.dart`): nome, data,
  luogo, commensali, note; piatti presi dalle ricette (con copia di categoria, dosi e ingredienti per la spesa) o
  scritti a nome, ognuno con chi lo prepara; riordinabili. «Nuovo menù» accanto a «Nuova ricetta».
  Salvati in `MealPlan.events` (stesso file e stessi backup della pianificazione).
  - Esportazione PDF/Excel: prima il menù, poi la spesa (porzioni = commensali), **divisa per persona** se a
    preparare sono in 2 o più.
  - **Gratis 3 menù** in tutto (`MealPlan.eventsMade`: eliminarli non libera posti), poi Pro. Ricevuti e
    modifiche non contano.
  - **Gruppi**: «Condiviso con» → `books/{gruppo}/menus/{id}` (sync in `sync_service.dart`), sola lettura per i
    viewer. Regole Firestore aggiornate e **pubblicate** (01/12).
  - **QR del singolo menù** (`lib/services/menu_qr.dart`): JSON gzip+base64 con prefisso
    `familyrecipes:menu:1:`, max 2900 caratteri; se non ci sta, senza ingredienti. Lettura da «Menù → Leggi QR».
- La categoria «Menù completi» non si sceglie più per le ricette nuove (i vecchi menù-ricetta restano leggibili;
  la loro linguetta appare solo se ce ne sono). Pianificazione tornata semplice (tocco = porzioni).
- **Excel**: «Esporta in Excel» e il modulo da compilare includono anche il foglio «Settimana» e un foglio per
  menù (marcatore `#` nella colonna A); «Importa» li legge dopo le ricette, con conferma e senza doppioni.
- Avvisi in basso sempre a tempo (`persist: false`: con un pulsante Flutter 3.38 li lasciava fissi).
- Linguette delle categorie che si rimpiccioliscono col testo grande.

## 1.13.0+25 con la pubblicità (su main dal 02/12, build Android 33 e iPhone 12)
- Pubblicità come MyFleetManager (codice portato da `ViperoneDodge/myfleetmanager`): `lib/ads_config.dart`,
  `lib/services/ads_service.dart` (AdsRules + AdsService), `lib/widgets/ad_interlude.dart` (pagina scura),
  `lib/widgets/reward_section.dart` (premi nella schermata Pro), `lib/nav.dart`, `lib/platform.dart`.
- Premi: 10 video → +1 ricetta/categoria e 1 categoria a scelta; 20 video → altre 2 ricette e 2 menù
  (`AppState.recipeLimit`, `openCategories`, `eventLimit`; dati in `UserData.reward*` e in `users/{uid}`).
- ID AdMob veri in `lib/ads_config.dart`; messaggi GDPR e IDFA pubblicati in AdMob anche per FamilyRecipes. Da fare: collegare l'app iOS allo store in AdMob quando la trova; App Privacy Apple = tracciamento sì (Device ID, Advertising Data); Play: Annunci sì + Sicurezza dei dati. Pro su App Store: 3,99 € (prezzo scelto il 02/12).
- Cosa cambia nelle schede store: `STORE.md` sezione 6.

## Entrato nella 1.13.0 (oltre alla pubblicità)
- **Menù di gruppo «Non sincronizzato»**: se il server rifiuta il menù resta sul telefono, icona nell'elenco e
  avviso con «Riprova» (`AppState.unsyncedEvents`, `retryEvent`).
- **Salvataggi locali in fila** (`LocalStore._writeJson`): due scritture dello stesso file non si rubano più il `.tmp`.
- Lista della spesa: in inglese «black pepper», «olive oil», «sea salt»… vanno nella dispensa.
- Grafiche e testi store (vedi sotto). Prima del rilascio: alzare la versione (1.12.1+25 o 1.13.0+25).

## Store
- **Nome scelto (proposta D)**: IT «FamilyRecipes: Menù di Casa», EN «FamilyRecipes: Home Menu».
- **Testi pronti** (controllati sui limiti) in `store/testi/`: `google-play-it/en.txt`, `app-store-it/en.txt`.
  `STORE-PROPOSTE.md` è lo storico delle alternative.
- **Grafiche** (rigenerabili): `flutter test tool/screenshots/screenshots_test.dart --update-goldens`, poi
  `SHOTS=ios …` e `python3 tool/make_store_assets.py` (serve `FLUTTER_ROOT`). Escono in `store/`:
  - `android/<lingua>/` 8 schermate 1080×1920 con didascalia; `icon-512.png`; `feature-graphic-<lingua>.png` 1024×500;
  - `ios/<lingua>/` 1290×2796 (6,9"/6,7") e `ios/<lingua>-1206x2622`, `-1179x2556` (6,3"/6,1");
  - `banner/<lingua>-5244x2950|3840x2560|1920x1280.png` (immagini orizzontali richieste da App Store Connect).
  Le schermate usano dati d'esempio nella lingua (inglese per `en`) e `purchasedPro = true`.
- iPhone soltanto (niente iPad: `TARGETED_DEVICE_FAMILY = 1`).

## Pubblicazione su Google Play – a che punto siamo
Fatto:
- Account Play Console (Gianluca).
- **Chiave di caricamento nuova** (01/12): i 4 Secrets `UPLOAD_*` su GitHub; Gianluca ha `upload.jks` e le
  password (le copie nello scratchpad della sessione vanno cancellate quando conferma di averle salvate).
- SHA-1 della chiave di caricamento aggiunto all'app Android in Firebase.
- Secret `FIREBASE_SERVICE_ACCOUNT`; account di servizio con i ruoli in più *Service Usage Viewer* e *Firebase Rules
  Admin* (servono a `firestore-rules.yml`).
- **Sito pubblicato** su Firebase Hosting (privacy.html e join.html verificati da Gianluca il 02/12).
- **Regole Firestore pubblicate** (anche `menus`), provate con l'emulatore: 89 ok, 0 buchi.
Da fare (Gianluca, in Play Console; la guida passo passo è nella chat del 01/12 e in `STORE.md`):
1. Creare l'app, «Contenuti dell'app» (privacy, accesso con account di prova, annunci no, IARC, pubblico 18+,
   sicurezza dei dati, URL cancellazione `…/privacy.html#delete`), scheda dello store con il pacchetto.
2. **Test chiuso** con almeno 12 tester per 14 giorni (account personale), caricare l'AAB 1.12.0.
3. Dopo il primo AAB: prodotto in-app `familyrecipes_pro` (non consumabile) + profilo pagamenti; test delle
   licenze; **SHA-1 della chiave di firma di Google** in Firebase e nuovo `google-services.json` da mettere in
   `lib/firebase_config.dart` / `tool/google-services.json`.
4. Produzione dopo i 14 giorni.

Aggiornamento 08/12: la **1.12.0 è pubblicata su entrambi gli store** (03/12). Per le versioni con pubblicità:
App Store Connect → App Privacy con Device ID e Advertising Data «used for tracking»; Play Console → Annunci sì e
Sicurezza dei dati. In AdMob (stesso account di MFM): app Android e iOS con 3 unità ciascuna, messaggi GDPR e IDFA
estesi a FamilyRecipes; l'app iOS va collegata allo store quando AdMob la trova.

## Decisioni già prese da Gianluca
- Codice sviluppatore **PUZZOLO non si cambia** (rischio accettato). Nel codice solo l'sha256.
- Repository **privato**; pagine `docs/` su **Firebase Hosting** `https://familyrecipes-46e1a.web.app`.
- **Pro** = acquisto una tantum `familyrecipes_pro`. Gratis: Aperitivi/Primi/Secondi/Dolci, max 3 ricette per
  categoria per ricettario; suggerimento dello chef solo Pro; pianificazione 2 settimane di prova; **3 menù**.
- Menù degli eventi separati dalle ricette; condivisibili nei gruppi o con QR.
- Accesso: «Inizia su questo telefono» (solo locale) oppure account online (email/password, Google, Apple su iPhone).
- Scheda App Store principale in **inglese**.

## Build e prove
- Flutter **3.38.x** (Dart 3.10). `flutter analyze` deve dire «No issues»; `flutter test` = **534 test** (~50 s).
- Il container non ha Flutter: si scarica da storage.googleapis.com (3.38.10) nello scratchpad.
  L'SDK Android si scarica da `dl.google.com` (abilitato nell'ambiente FamilyRecipes il 29/11): così si compila
  un **APK di prova in locale** (firmato con `keystore/debug.keystore`, come le APK di prova di GitHub).
- **Android** (`build.yml`): push su `main` o avvio a mano; APK sempre, AAB con i Secrets → Release.
- **iPhone** (`ios.yml`): solo a mano; firma con certificato temporaneo e caricamento su TestFlight.
  Se il job viene annullato senza passi («not acquired by Runner»), GitHub non aveva un Mac: rilanciarlo.
- **Sito** (`sito.yml`, su push di `docs/**` o a mano) e **regole** (`firestore-rules.yml`, a mano).
- Regole in locale: `npx firebase emulators:exec --only firestore --project demo-fr
  "node tool/tests/rules_test.mjs firestore.rules"` (serve `@firebase/rules-unit-testing`; ora 103 prove).
- APK di prova in locale senza Release: copia con `git archive` nello scratchpad, `flutter create`,
  `python3 tool/patch_android.py`, `flutter build apk --release` (l'APK non va nel repository: 169 MB).
- I log dei job Actions si leggono con `gh api repos/…/actions/jobs/<id>/logs`.
- Lingue: 36 file `assets/l10n/*.json`, stesse chiavi (c'è un test). Ogni testo nuovo va tradotto.
- Versione: `pubspec.yaml` (`X.Y.Z+N`) e `lib/version.dart` insieme; voce in `BACKLOG.md`.

## Dove sono le cose nel codice
- `lib/services/app_state.dart` — stato centrale: ricette, gruppi, Pro/limiti, pianificazione, **menù degli eventi**
  (`events`, `saveEvent`, `canCreateEvent`, `canEditEvent`, `receiveEvent`, `_mergeMenus`, `unsyncedEvents`).
- `lib/services/sync_service.dart` — Firestore (`books/{id}/recipes`, `photos`, **`menus`**); `firestore.rules`.
- `lib/services/shopping_list.dart` — spesa (unità, dispensa, uova, `cook` per persona, `menuRows`).
- `lib/services/excel_form.dart` — modulo Excel (ricette, settimana, menù), `xlsx.dart` senza librerie.
- `lib/services/pdf_export.dart` — PDF ricette, ricettario, settimana, spesa, **menù dell'evento** (`buildEvent`).
- `lib/services/menu_qr.dart` — QR del menù. `lib/widgets/dish_picker.dart` — scelta piatto e persona.
- Schermate: `lib/screens/` (home a 5 schede, events, planner, settings, backup, pro, login, import…).
- Store: `STORE.md`, `store/` (immagini e `testi/`), `tool/make_store_assets.py`, `tool/screenshots/`.
- `BACKLOG.md` → «Prossima release»: iPhone (avvisi ad app chiusa, Condividi da Safari, iPad), riassunto con AI, OCR.
