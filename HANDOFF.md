# HANDOFF – FamilyRecipes (29/11/2026)

Passaggio di consegne tra sessioni di Claude Code. Niente segreti qui: chiavi e password le ha Gianluca.

## Dove lavorare
- Repository **privato** `ViperoneDodge/FamilyRecipes`. Ramo di sviluppo: `claude/familyrecipes-app-7nxavy`.
- **La 1.11.3 è solo sul ramo di sviluppo**, NON su `main` (3 commit avanti: c3e5213, ff174ea, 632c615).
  Su `main` c'è la 1.11.2 (44a37dc). Un push su `main` avvia la build Android e crea una Release:
  **non pubblicare senza l'OK esplicito di Gianluca** (il 29/11 ha detto: oggi niente).
- Per rilasciare: `git push origin HEAD:main` dal ramo di sviluppo, poi avviare a mano il workflow iPhone.

## Stato delle versioni
| Versione | Dove | Note |
|---|---|---|
| 1.10.2 (build iOS 7) | TestFlight | inviata/da inviare in revisione Apple, senza Pro |
| 1.11.2 (Android build 29, iOS build 10) | Release GitHub, TestFlight | ultima su `main`; niente AAB (mancano i Secrets) |
| 1.11.3 (+23) | ramo di sviluppo | pronta, 398 test verdi, mai compilata in CI |

1.11.3 = pagine pubbliche su Firebase Hosting (repo privato), limiti a zip/xlsx "gonfiati", test del codice
sviluppatore senza la parola vera, workflow `sito.yml` e `firestore-rules.yml`.

## Decisioni già prese da Gianluca
- Codice sviluppatore **PUZZOLO non si cambia** (rischio accettato; la parola è nella cronologia git).
  Pressione di 5 s su «Colore del ricettario» (Impostazioni → Aspetto), solo Android, scade a ogni versione.
  Nel codice c'è solo l'sha256 (`AppState._devCodeHash`); nei test si usa `devCodeHashForTest`.
- Repository **privato**; pagine `docs/` (privacy, join, index) su **Firebase Hosting**
  `https://familyrecipes-46e1a.web.app` come MyFleetManager. I vecchi link `viperonedodge.github.io/...`
  dei QR restano accettati dall'app, ma le pagine GitHub non esistono più.
- **Pro** = acquisto una tantum `familyrecipes_pro` (Play + App Store). Gratis: Aperitivi/Primi/Secondi/Dolci,
  max 3 ricette per categoria per ricettario (anche gruppi); suggerimento dello chef solo Pro;
  pianificazione: prova di 2 settimane qualsiasi, poi Pro. Ricette oltre i limiti: proprie in sola lettura.
- Solo telefono: niente nome utente/password («Inizia su questo telefono», chiave `device`).
- Pianificazione: pranzo e cena fissi + fino a 4 pasti extra; più ricette per pasto con porzioni; piano solo
  sul telefono (entra nei backup). Lista spesa: dispensa (sale, pepe, spezie, olio, aceto, acqua) in una voce;
  uova = intere + max(tuorli, albumi), a peso 50/18/32 g, per eccesso.
- Excel ricette: un foglio per ricetta (righe 1–10 dati, riga 12 ingredienti, riga «N.» passaggi).
- Esporta: un pulsante, si sceglie PDF/Excel, si salva sul telefono e poi si può condividere.
- Store: scheda App Store in **inglese** (testi in `STORE.md`; Matt aggiorna la descrizione con la pianificazione).

## Cosa manca per pubblicare (azioni di Gianluca)
1. **4 Secrets Google Play** (chiave di caricamento nuova, solo FamilyRecipes, già consegnata in un file):
   `UPLOAD_KEY_ALIAS`, `UPLOAD_STORE_PASSWORD`, `UPLOAD_KEY_PASSWORD`, `UPLOAD_KEYSTORE_B64`.
   Senza, `build.yml` scrive «appbundle saltato» e non c'è l'AAB.
2. **Firebase Hosting**: progetto familyrecipes → Hosting → Inizia; Secret `FIREBASE_SERVICE_ACCOUNT`
   (JSON dell'account di servizio). Poi `sito.yml` pubblica `docs/` a ogni push su `main`.
3. **Link negli store** (da `STORE.md`): privacy `https://familyrecipes-46e1a.web.app/privacy.html`,
   cancellazione account `…/privacy.html#delete`, assistenza `…/privacy.html`.
4. **Prodotto in-app** `familyrecipes_pro` (non consumabile) su Play Console e App Store Connect; accordo
   «App a pagamento» Apple. Dopo il primo AAB: SHA-1 di firma Play + caricamento in Firebase (accesso Google).
5. **Regole Firestore**: pubblicare `firestore.rules` (ora anche con Actions → «Pubblica le regole Firestore»,
   serve lo stesso Secret). Le regole della 1.10.1 erano da incollare in console: verificare che siano attive.

## Problemi aperti / idee
- `BACKLOG.md` → «Prossima release»: iPhone (avvisi gruppi ad app chiusa, Condividi da Safari, iPad),
  riassunto con AI, migliorie OCR.
- Salvare-poi-condividere anche per PDF ricetta/ricettario ed export ricette: chiesto, nessuna risposta.
- Pro su iPhone: nessun controllo dei rimborsi (servirebbe un server).
- Limiti regole (da `tool/tests/rules_test.mjs`): chi ha il codice legge i membri prima di entrare; un admin
  può aggiungere membri e cambiarne l'email mostrata; gruppo eliminato lascia ricette orfane.

## Build e rilascio
- Flutter **3.38.x** (Dart 3.10). Locale: `flutter analyze` (deve dire «No issues») e `flutter test`
  (398 test, ~40 s). I test dei bug corretti sono `test/regressioni_*`.
- **Android** (`.github/workflows/build.yml`): a ogni push su `main`. `flutter create` + `tool/patch_android.py`,
  analyze, test, APK firmato (chiave di prova) + AAB se ci sono i Secrets → Release `vX.Y.Z-buildN`.
- **iPhone** (`.github/workflows/ios.yml`): solo a mano (workflow_dispatch, macOS 26). `tool/patch_ios.py`,
  test, firma con certificato temporaneo creato dalla chiave API App Store Connect (codemagic-cli-tools),
  caricamento su TestFlight, poi revoca del certificato. Secrets `APPSTORE_*`, `APPLE_TEAM_ID` già presenti.
- Errori 500/502 di GitHub nella creazione della Release: rilanciare una volta il job.
- Regole Firestore in locale: emulatore (`npx firebase emulators:exec --only firestore --project demo-fr
  "node tool/tests/rules_test.mjs firestore.rules"`, serve `@firebase/rules-unit-testing`).
- Versione: `pubspec.yaml` (`X.Y.Z+N`) e `lib/version.dart` insieme; voce in `BACKLOG.md`.
- Lingue: 36 file `assets/l10n/*.json`, stesse chiavi in tutti (c'è un test). Ogni testo nuovo va tradotto.

## Dove sono le cose nel codice
- `lib/services/app_state.dart` — stato centrale: ricette, gruppi, Pro/limiti (`withinFree`, `canPlace`,
  `canPlanWeek`), codice sviluppatore, backup/ripristino, pianificazione.
- `lib/services/sync_service.dart` — Firestore (books/{id}/recipes, photos); `firestore.rules`.
- `lib/services/backup_service.dart` — backup `.zip` (backup.json + photos/), legge anche i vecchi `.json`.
- `lib/services/shopping_list.dart` — lista della spesa (unità, dispensa, uova).
- `lib/services/xlsx.dart` (lettura/scrittura .xlsx senza librerie) e `excel_form.dart` (modulo ricette/settimana).
- `lib/services/pro_service.dart` — acquisti (`familyrecipes_pro`), revoca su Android dopo rimborso.
- `lib/services/pdf_export.dart` — PDF ricette, ricettario, settimana e lista della spesa.
- Schermate: `lib/screens/` (home, planner, settings a 5 schede, backup, pro, login, import…).
- Firebase: `lib/firebase_config.dart` (progetto `familyrecipes-46e1a`, app Android e iOS).
- Store: `STORE.md` (testi, questionari, passi), materiali in `store/`.
- MyFleetManager (`ViperoneDodge/myfleetmanager`) è l'app sorella da cui vengono backup, Pro, sito e test.
