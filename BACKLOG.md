# Backlog

Cose da sistemare nelle prossime release.

## Versione 1.1.0

Pubblicata l'8 ottobre 2026:

- [x] Tolta la scheda **Indice** (doppione di "Le mie"): restano "Le mie" e "Gruppi".
- [x] **Linguette per categoria in stile rubrica**, su due righe, in cima alle ricette (anche nel
  ricettario dei gruppi), con il numero di ricette per categoria.
- [x] **Nuova icona dell'app** (pentola con la famiglia) e **nuova schermata di avvio** su fondo crema
  con il logo; icona delle notifiche e splash Android aggiornati.
- [x] **Logo corretto**: "recipes" al posto di "recips" (stesse lettere del disegno). Il logo sorgente è
  `tool/branding/logo_source.png`; icone e logo si rigenerano con `python3 tool/make_icons.py tool/branding/logo_source.png .`
- [x] **Impostazione linguette** (Impostazioni → Aspetto → Linguette delle categorie): *In alto* (due
  righe), *A destra* (verticali sul bordo del foglio, testo ruotato: comodo su tablet e schermi larghi)
  oppure *Nessuna* (la categoria si sceglie da un menu sopra l'elenco).
- [x] **Rotazione bloccata sui telefoni**: su schermi con lato corto sotto i 600 dp l'app resta sempre
  verticale; tablet e pieghevoli aperti continuano a ruotare (si ricontrolla quando il pieghevole si
  apre o si chiude).

- [x] **Schermata di avvio impaginata male** (segnalato su 1.0.2, Android): lo sfondo sfumato
  e il contenuto occupano solo la parte sinistra dello schermo (circa 3/4); a destra resta il
  colore pieno. Causa: in `lib/screens/intro_screen.dart` il `Container` con la sfumatura non ha
  larghezza, quindi prende quella della `Column` (il testo più largo) invece di tutto lo schermo.
  Correzione: dare al `Container` `width: double.infinity` (o `SizedBox.expand`) e alla `Column`
  `crossAxisAlignment: CrossAxisAlignment.center` su tutta la larghezza. Da ricontrollare anche
  il contrasto di titolo e sottotitolo e la visibilità del vapore sopra la pentola.
  → Risolto con la nuova schermata di avvio a tutto schermo.

## Versione 1.2.0

Pubblicata il 9 ottobre 2026:

- [x] **Linguette leggibili in modalità scura**: colori più profondi e testo chiaro (prima quasi invisibili).
- [x] **Nuova scheda "Cosa mangio stasera?"** (in basso, "Stasera"), con tre modi:
  - *Ricettario*: si scelgono le portate (categorie) e qualche filtro (tempo massimo, solo facili,
    da quale ricettario); l'app pesca una ricetta a caso per ogni portata, con "Un'altra" per cambiarla.
  - *Ingredienti*: fino a 3 ingredienti (con suggerimenti da quelli già nel ricettario); ricette del
    ricettario che li usano tutti o in parte, e ricerca anche su internet.
  - *Internet*: una ricetta a sorpresa da TheMealDB (gratuito, in inglese); si legge e si può salvare
    nel ricettario passando dall'editor, con la foto. Ingredienti italiani comuni tradotti in inglese
    per la ricerca. Privacy aggiornata.
- [x] Scheda rinominata **"Suggerimento dello chef"** (su due righe nella barra in basso); il titolo della
  pagina è "Cosa mangio oggi?".
- [x] **Ricette da internet tradotte** nella lingua dell'app, sul telefono, con Google ML Kit Translation
  (gratuito, senza chiavi; la prima volta scarica il pacchetto della lingua, ~30 MB, poi funziona offline).
  Si traducono titolo, categoria, cucina, ingredienti, dosi (abbreviazioni inglesi espanse prima) e
  passaggi; c'è "Mostra originale". **La fonte è sempre in fondo** (TheMealDB, link alla ricetta
  originale, "Tradotta automaticamente dall'inglese") e, salvando, finisce nei consigli della ricetta.
- [x] **Linguette senza numeri**: tolto il conteggio delle ricette da ogni linguetta (in alto e a destra);
  le categorie vuote restano più chiare.

## Versione 1.3.0

- [x] **Nuova ricetta letta da foto o PDF**: *Nuova ricetta* chiede se scriverla a mano, fotografarla
  (anche più pagine, una dopo l'altra), sceglierla dalla galleria o aprire un PDF (prime 6 pagine).
  - Testo letto **sul telefono** con Google ML Kit Text Recognition: niente invio a server, funziona
    offline. I PDF vengono trasformati in immagini pagina per pagina; testo su due colonne riordinato.
  - Riconosciuti titolo, ingredienti con dose (g, kg, ml, cucchiai, pizzico, q.b., frazioni…),
    passaggi (numerati o dopo "Preparazione"/"Procedimento"), dosi, tempi, difficoltà, consigli;
    categoria proposta dalle parole chiave.
  - Si apre l'editor già compilato con un avviso "controlla e correggi" prima di salvare.
- [x] **36 lingue** come MyFleetManager: frasi in comune riprese dall'altra app, frasi nuove (ricette,
  categorie, linguette, suggerimento dello chef, lettura da foto) tradotte in tutte le lingue; menu
  Lingua con tutte le 36 lingue; nel PDF font per cinese, giapponese, coreano, hindi e thai (il font
  a mano dei titoli resta per le lingue con alfabeto latino). Test automatico: ogni lingua ha tutte le
  frasi e gli stessi segnaposto.

## Versione 1.4.0

- [x] **Importazione ricette da file** (per caricare il primo ricettario):
  - Modulo web condiviso **"Ricettario da compilare"** (pagina su claude.ai): si scrivono le ricette anche
    in più persone (categoria, titolo, presentazione, difficoltà, costo, tempi, dosi, ingredienti con dose,
    passaggi, consigli, autore, foto del piatto rimpicciolita); incollando un elenco di ingredienti o un
    testo a paragrafi si divide da solo in righe e passaggi. Con *Scarica il file per l'app* si ottiene
    un `.json` con tutte le ricette e le foto.
  - Nell'app: *Nuova ricetta → Importa un file di ricette* (o Impostazioni → *Importa ricette*): si sceglie
    il file e il ricettario di destinazione (Le mie o un gruppo dove si può modificare); anteprima con le
    ricette trovate, quelle già presenti (stesso titolo e categoria) deselezionate; salvataggio normale
    (foto ridimensionate, sincronizzazione, avvisi al gruppo). Le ricette restano dell'account di chi
    importa, con "Scritta da" il nome indicato nel modulo.
  - Il file accetta anche valori in italiano ("Primi", "Media"…) e un elenco semplice, così si può
    preparare a mano o da OneNote.

## Versione 1.5.0

- [x] **Sfogliare le ricette con lo swipe**: nella ricetta, swipe da destra a sinistra → ricetta successiva,
  da sinistra a destra → precedente, nell'ordine dell'elenco da cui la si è aperta (ricettario, categoria,
  ricerca e ordinamento scelti). Il foglio gira attorno agli anelli in alto, come un bloc-notes; sotto la
  categoria compare la posizione (es. "3 / 12"). Funziona anche nella vista a due colonne del tablet.
- [x] **Ingredienti senza caselle** nella lettura della ricetta: solo nome e dose.
- [x] **Ricette dai siti nella lingua dell'app**: il Suggerimento dello chef (sorpresa e per ingredienti)
  usa GialloZafferano in italiano, Marmiton in francese, Chefkoch in tedesco, BBC Good Food in inglese,
  Cookpad in spagnolo; la ricetta arriva com'è scritta, senza traduzione automatica, con la fonte in fondo.
  Per le altre lingue resta TheMealDB tradotto. La ricetta si legge dai dati schema.org/Recipe della pagina.
- [x] **Ricetta da un link**: *Nuova ricetta → Da un link* (incolla l'indirizzo, preso anche dagli appunti)
  oppure *Condividi → FamilyRecipes* dal browser: si apre la ricetta, pronta da salvare nel ricettario.
- [x] **Dosi ricalcolate**: nella ricetta, − e + accanto a "Dosi per N persone" ricalcolano le quantità
  (anche frazioni e intervalli; "q.b." e simili restano com'è).
- [x] **Schermo sempre acceso** mentre una ricetta è aperta.
- [x] **Esporta ricettario** (Impostazioni): un file `.json` con ricette e foto, lo stesso formato
  dell'importazione, da conservare o passare ad altri.
- [x] Semplificazioni: un solo elenco di parole (categorie, difficoltà, costo in più lingue) per lettura da
  foto, importazione e siti; PDF e schermate invariati.

## Versione 1.5.1

- [x] **Ricette raggruppate per categoria**: con la linguetta "Tutte" (Le mie e ricettario del gruppo) le
  ricette sono divise per categoria, con un titolo per ogni gruppo, nello stesso ordine delle linguette
  (Aperitivi, Antipasti, Primi…); dentro ogni gruppo resta l'ordinamento scelto (alfabetico o più
  recenti). Lo swipe tra le ricette segue lo stesso ordine.
- [x] **Versioni dei pacchetti bloccate**: `pubspec.lock` è nel repository, così ogni build usa le versioni
  provate (nella 1.5.0 GitHub aveva preso da solo `image` 4.11.0, incompatibile). I pacchetti si aggiornano
  solo di proposito, con i test.
- [x] **Pulizia del codice**: schermate, servizi e widget semplificati (codice ripetuto raccolto in piccoli
  aiuti, un solo download HTTP per TheMealDB e siti di ricette, una sola "lapide" per le ricette eliminate,
  switch expression); nessun cambiamento visibile, schermate di prova identiche pixel per pixel.

## Versione 1.6.0

- [x] **Ricetta da internet con link o QR**: *Nuova ricetta → Da un link o un QR* (anche in Impostazioni):
  si scrive o si incolla il link (pulsante Incolla, e il link copiato viene proposto da solo) oppure si
  inquadra un QR con la fotocamera o da una foto; resta anche *Condividi → FamilyRecipes* dal browser.
- [x] **Importati tutti i dati della ricetta**: titolo, presentazione, categoria, tempi (anche solo il tempo
  totale), dosi, ingredienti con quantità, passaggi divisi, consigli e fonte; **foto del piatto e foto dei
  singoli passaggi** vengono scaricate e rimpicciolite come quelle scattate; immagini con indirizzo relativo
  riconosciute. Prima di salvare si controlla tutto nell'editor.

## Versione 1.6.1

- [x] **Link che davano errore** (es. galbani.it): molti siti di grandi marchi rifiutano le richieste che non
  arrivano da un browser. Ora l'app si presenta come un browser e, se il sito rifiuta lo stesso o la ricetta
  non c'è nella pagina scaricata, apre la pagina nel browser invisibile del telefono e la legge da lì
  (dati schema.org in JSON-LD oppure microdati). Dal link si tolgono i parametri di tracciamento
  delle pubblicità (gclid, gad_…, utm_…).

## Versione 1.6.2

- [x] **Pagine di ricette senza dati strutturati** (es. Galbani): se la pagina non ha schema.org, la si legge
  dal testo con lo stesso riconoscimento delle ricette fotografate (ingredienti, preparazione, dosi, tempi),
  con titolo e foto della pagina. Il browser del telefono controlla la pagina ogni 2 secondi e si ferma
  appena è pronta; messaggio giusto se la pagina si apre ma la ricetta non c'è.
- [x] **Link non più ricordato**: aprendo "Da un link o un QR" il campo è vuoto; il link copiato si mette
  con Incolla.

## Versione 1.7.0

- [x] **Preferiti e pagina iniziale**: nuova scheda *Preferiti* (prima nella barra in basso) con le ricette
  preferite e le linguette delle categorie, raggruppate come in Le mie. In Impostazioni → *Pagina iniziale*
  si sceglie se l'app si apre su Le mie o su Preferiti.
  - Ricette: stella nella ricetta, oppure tenendo premuta una ricetta (Le mie, Gruppi, Preferiti) →
    *Aggiungi ai preferiti* (nello stesso menu resta *Sposta in un gruppo*).
  - Gruppi interi: tenendo premuto il gruppo nella pagina Gruppi oppure con l'interruttore nelle impostazioni
    del gruppo; i gruppi preferiti compaiono in alto nei Preferiti e si tolgono con la ×.
  - I preferiti restano sul telefono (non si sincronizzano tra dispositivi).

- [x] **Invito a ricontrollare** le ricette prese da internet: l'editor si apre con l'avviso "Ricetta letta
  dalla pagina web: ricontrolla titolo, ingredienti, dosi e passaggi prima di salvare".
- [x] **Ricette senza pubblicità né marchio**: dalle ricette lette dai siti si tolgono le frasi promozionali
  (scopri, acquista, iscriviti alla newsletter, leggi anche, ricette correlate…), il nome del sito/marchio e
  i simboli ® ™ da titolo, ingredienti e passaggi ("Mascarpone Galbani®" → "Mascarpone"); la presentazione
  si accorcia a due frasi.

## Versione 1.8.0 (prima versione per gli store)

- [x] **iPhone**: progetto iOS preparato da `tool/patch_ios.py` (nome, permessi, 36 lingue, solo verticale,
  solo iPhone, iOS 15.5+, icona senza trasparenza, notifiche push e Accedi con Apple) e workflow
  *Compila app iPhone* su GitHub (Mac di GitHub): compila sempre, firma e carica su TestFlight se ci sono
  le chiavi di App Store Connect.
- [x] **Accedi con Apple** su iPhone (obbligatorio per l'App Store quando c'è l'accesso con Google);
  cancellando l'account si revoca anche l'accesso Apple.
- [x] Firebase e accesso con Google configurabili anche per iPhone (`lib/firebase_config.dart`).
- [x] **Materiali per gli store** in `store/` (schermate Android e iPhone in italiano e inglese, icona 512,
  copertina 1024×500) e guida `STORE.md` con testi delle schede, questionari e passi da fare.
- [x] Informativa privacy aggiornata (Apple, App Store).

## Versione 1.9.0
- Impostazioni divise in 5 schede: Aspetto, Ricette, Gruppi, Notifiche, Account.
- Backup e ripristino (come in MyFleetManager): copie complete sul telefono (ultime 3) con tutte le ricette,
  le foto dei piatti e dei passaggi e i preferiti; backup automatico prima di ogni importazione e prima di
  un ripristino; salva su file, condividi, carica da file.
- Regole Firestore: libri personali leggibili solo dal proprietario, email dei membri protette, campo
  `personal` non modificabile dagli amministratori dei gruppi, ID dei gruppi di 10 caratteri.

## Versione 1.10.0
- **FamilyRecipes Pro** (acquisto una tantum `familyrecipes_pro`, come MyFleetManager Pro).
  Gratis: Aperitivi, Primi, Secondi e Dolci, al massimo 3 ricette per categoria in ogni ricettario
  (anche nei gruppi). Le altre categorie e il Suggerimento dello chef richiedono Pro. Le ricette già
  presenti oltre i limiti restano: le proprie in sola lettura (si possono eliminare), quelle dei gruppi
  scritte da altri con il lucchetto. Importazione: le ricette oltre i limiti vengono saltate.
- Schermata Pro (Impostazioni → Account), acquisto, ripristino dell'acquisto; l'amministratore ha Pro.

## Versione 1.10.1
Correzioni dei 22 bug trovati dal tester (test in `test/regressioni_*_test.dart`, 340 test in tutto):
- **Regole Firestore**: chi esce da un gruppo non può più aggiungere admin o membri (sé stesso o un complice);
  chi entra con il codice non può togliere gli altri dalla sola lettura; tipi dei campi dei gruppi controllati.
- **Account solo sul telefono**: nomi simili («mario.rossi» / «mario_rossi», nomi in altri alfabeti) non
  condividono più file dati e backup (i file vecchi vengono ripresi); file locali rovinati non bloccano l'avvio.
- **Gruppi**: un campo del tipo sbagliato non blocca più l'elenco gruppi; ricette senza id non si duplicano;
  date di modifica nel futuro ignorate.
- **Backup e ripristino**: ricette di un altro account ripristinate tra le mie; niente doppioni dopo uno
  spostamento o senza id; una ricetta rovinata non rende illeggibile tutto il file; id delle foto ripuliti.
- **PDF**: testi lunghi (introduzione, passaggi, consigli) divisi tra le pagine invece dell'errore.
- **Dosi**: «1.000 g», «1 1/2», «1½», «2–3», dosi piccole; punto decimale per ja, zh, ko, th, hi, ga, mt.
- **Lettura del testo e importazione**: «Ingredienti per 4 persone», «1 ora e 30 minuti», «1h30», persone
  oltre 99, categorie (ripieni, tortellini, crema di zucca), tempi scritti a mano nei file, ricette scritte
  male saltate invece di rifiutare il file, entità HTML non valide.
- **Preferiti**: la stella resta spostando una ricetta in un gruppo.
- **Ricerca**: più parole in qualunque ordine, senza accenti, spazi doppi.
- **Lingue**: i segnaposto non vengono più sostituiti dentro i testi dell'utente.
- **Schermate**: schede delle Impostazioni con il testo grande, chiusura di una ricetta eliminata;
  nella scheda Gruppi il pulsante per passare all'account online.

## Versione 1.10.2
- **Backup in formato `.zip`**: `backup.json` (ricette e preferiti) più `photos/<id>.jpg`. Le foto si scrivono e
  si ripristinano una alla volta, quindi anche un ricettario con centinaia di foto non esaurisce la memoria
  (prima il file .json con le foto in base64 veniva decodificato tutto insieme). I backup `.json` della
  1.9–1.10.1 si leggono ancora, fino a 60 MB.
- **Pro dopo un rimborso**: su Android, all'avvio, se Google Play non elenca più `familyrecipes_pro` tra gli
  acquisti (risposta valida, non offline) Pro si spegne. Su iPhone resta com'è (nessuna verifica server).

## Versione 1.11.0
- **Pianificazione** (scheda al posto di Preferiti, versione Pro): settimana da lunedì a domenica, pranzo e cena
  sempre, fino a 4 pasti in più (colazione, spuntino, merenda, dopocena). Per ogni pasto una o più ricette con
  le porzioni. Il piano resta sul telefono ed entra nei backup.
- **Lista della spesa**: ingredienti di tutte le ricette della settimana scalati sulle porzioni e sommati
  (stesso ingrediente in ricette e giorni diversi; g/kg e ml/l convertiti; «q.b.» a parte), da spuntare;
  PDF (settimana in tabella + lista) ed Excel.
- **Modulo Excel** (.xlsx scritto e letto dall'app, senza librerie esterne): fogli Ricette, Ingredienti,
  Passaggi, Settimana e Valori. Esporta ricette, modulo vuoto con esempio, importa ricette (Impostazioni →
  Ricette) e la settimana (Pianificazione → altre azioni).
- **Preferiti**: dalla stella in alto in «Le mie» e «Gruppi»; la pagina iniziale può essere la Pianificazione.

## Versione 1.11.1
- **Lista della spesa**: sale, pepe, spezie, acqua, olio e aceto in una sola voce «Da controllare in dispensa»
  (senza quantità, in fondo). Uova contate insieme a tuorli e albumi: uova intere + il maggiore tra tuorli e
  albumi, arrotondato all'uovo intero (4 tuorli e 3 albumi = 4; 4 tuorli e 6 albumi = 6; 4 uova e 3 tuorli = 7).
  Dosi a peso convertite con un uovo medio senza guscio: intero 50 g, tuorlo 18 g, albume 32 g (per eccesso).
- **Esportazione in vista**: pulsanti PDF ed Excel nella Pianificazione e in basso nella lista della spesa.

## Versione 1.11.2
- **Codice sviluppatore**: come in MyFleetManager, tenendo premuto 5 secondi
  «Colore del ricettario» (Impostazioni → Aspetto) compare il campo del codice; con la parola d'ordine si
  sblocca Pro. Solo Android (regole dell'App Store), vale per la versione in cui è inserito; nel sorgente c'è
  solo l'impronta sha256 del codice.
- **Prova della pianificazione**: senza Pro si possono riempire 2 settimane
  qualsiasi (lista della spesa ed esportazione comprese); dalla terza, invito a Pro. Svuotare una settimana non
  restituisce la prova; le settimane già usate restano modificabili.
- **Solo telefono senza registrazione**: un pulsante «Inizia su questo telefono»
  al posto di nome utente e password; chi ha già un account solo-telefono può ancora accedere con «Hai già un
  account con nome utente?». Nuovi account con nome utente e password solo online.
- **Esporta**: nella Pianificazione e nella lista della spesa un solo pulsante
  «Esporta» che chiede il formato (PDF o Excel). Il file prima si salva sul telefono (si sceglie dove), poi un
  avviso offre «Condividi»; se il salvataggio viene annullato si può comunque condividere.
- **Modulo Excel delle ricette**: un foglio per ricetta (nome = titolo) con in alto titolo, categoria, porzioni,
  difficoltà, costo, tempi, autore, introduzione e consigli; poi gli ingredienti; poi i passaggi (riga «N.»).
  Per aggiungere ricette si copia un foglio. Ultimo foglio «Valori» con i valori ammessi.

## Versione 1.11.3 (in preparazione)
- **Repository privato**: le pagine pubbliche (`docs/`: privacy, inviti ai gruppi) passano da GitHub Pages a
  **Firebase Hosting** (`https://familyrecipes-46e1a.web.app`), come MyFleetManager. Workflow `sito.yml` (a ogni
  modifica di `docs/`) e `firestore-rules.yml` (pubblica le regole, a mano). Serve il Secret
  `FIREBASE_SERVICE_ACCOUNT`. I QR già condivisi con l'indirizzo GitHub restano validi.
- Test del codice sviluppatore con un codice di prova; limiti alla dimensione decompressa di zip e xlsx.
- Da fare prima del rilascio: nuovo codice sviluppatore.

## Versione 1.12.0 (build 24)

Compilata il 30/11/2026 (AAB Android e iPhone), dal ramo di sviluppo; dentro le voci qui sotto segnate [x]
(menù degli eventi, QR, gruppi, Excel con menù e settimana, avvisi a tempo).

## Versione 1.13.0 (build 25) – in preparazione sul ramo di sviluppo

- [x] **Pubblicità come in MyFleetManager** (solo versione gratuita, mai con Pro):
  - **pagina all'apertura** con lo sfondo scuro di MFM (`AdInterlude`: banda «Pubblicità», chiudi dopo 3 s,
    «Togli la pubblicità con la Pro»), annuncio nativo o «apertura app» AdMob; al massimo una ogni 2 ore e 5
    al giorno; vale anche il ritorno nell'app dopo 20 minuti fuori.
  - **video con premio** (schermata Pro → «Più spazio con la pubblicità»): **10 video** = una ricetta in più per
    categoria e **una categoria in più a scelta** (definitiva); **20 video** = altre 2 ricette per categoria e
    **2 menù in più**. Per sempre; con l'account online valgono su tutti i telefoni (`users/{uid}`).
    Limiti: ricette 3 → 4 → 6 per categoria, menù 3 → 3 → 5.
  - consenso GDPR di Google (UMP) e voce «Privacy della pubblicità» nelle Impostazioni quando serve.
  - `lib/ads_config.dart`: **ID AdMob ancora vuoti → annunci di prova di Google**. Vanno messi quelli veri.
  - patch Android (APPLICATION_ID nel manifest) e iOS (GADApplicationIdentifier, NSUserTrackingUsageDescription,
    SKAdNetwork); informativa privacy (`docs/privacy.html`) aggiornata con AdMob.
  - Test: `test/pubblicita_test.dart` (regole, limiti, scelta categoria, schermate in 36 lingue).

## Versione 1.14.0 (build 27)
- [x] Pubblicità con gli ID AdMob veri (Android e iOS), `app-ads.txt` sul sito.
- [x] Gruppi: l'elenco si aggiorna anche se la copia sul telefono è uguale al server; dopo un errore riascolta.
- [x] Gruppi: chi è tolto e rientra col codice resta in sola lettura (non torna amministratore); un admin non
  può retrocedere un altro admin (regole pubblicate il 04/12).
- [x] Gruppo → «Esporta in Excel»: tutte le ricette e i menù del gruppo nel modulo.
- [x] QR del menù leggibile anche da un'immagine della galleria.

## Versione 1.16.0 (build 30)
- [x] Versione Windows come MyFleetManager 2.7: finestra, icona, Esc, file salvati sul computer, testi «computer».
- [x] **Codice per il PC** (Pro, per chi entra con Google/Apple): Impostazioni → Account sul telefono.
- [x] Impostazioni salvate sull'account (tema, lingua, ordine, preferiti, pagina iniziale): comanda il telefono.
- [x] Impostazioni → Account: si vede se l'accesso è con Google, Apple o email.

## Versione 1.15.1 (build 29)
- [x] Commensali: tocco sul nome = confermato (spunta), «Confermati N su M»; con i nomi il totale è quanti
  sono (si cambia aggiungendo o togliendo nomi). Anche nel PDF.

## Versione 1.15.0 (build 28)
- [x] Gruppo: «Nuovo menù» accanto a «Nuova ricetta» (come in «Le mie»), con il gruppo già scelto.
- [x] Gruppo: nella linguetta «Menù» anche i menù assegnati al gruppo.
- [x] Menù: nomi dei commensali (facoltativi; il numero sale da solo), anche nel PDF, nei gruppi e nel QR.

## Prossima release

- [x] **Codice sviluppatore come MFM**: controllato su Firestore `unlock/{codice}` (documento creato a mano,
  `active: false` per disattivarlo), serve account online; niente su iPhone e Windows. Regola `unlock` pubblicata.
- [x] **Menù: chiede se salvare** uscendo con modifiche (Scarta / Annulla / Salva), come le ricette.
- [x] Testi Play EN aggiornati alla 1.16 (pubblicità, commensali, menù nei gruppi).
- [x] **Menù di gruppo «non sincronizzato»** (segnalazione dell'agente test, MEDIO 1): se il server rifiuta
  un menù condiviso nel gruppo (regole non pubblicate, non più nel gruppo…) prima l'errore era ignorato e
  il menù spariva al primo aggiornamento del gruppo. Ora resta sul telefono, con l'icona nell'elenco e
  l'avviso «Non sincronizzato» con **Riprova** nella scheda. Test in `test/eventi_test.dart`.
- [x] **Salvataggi ravvicinati dello stesso file**: due scritture insieme si rubavano il file temporaneo
  («Cannot rename file»); ora `LocalStore` le mette in fila. Test: `test/salvataggi_in_fila_test.dart`.
- [x] Lista della spesa: in inglese «black pepper», «olive oil», «sea salt»… vanno nella dispensa.

- [x] **Avviso dopo l'esportazione che non spariva** (PDF/Excel: «Salvato sul telefono… Condividi»): con
  Flutter 3.38 un avviso con un pulsante resta finché non lo si chiude. Ora `persist: false`, si chiude da solo
  dopo 8 s (e con la X prima); anche `showSnack` ha durata esplicita (4 s). Controllati tutti gli avvisi:
  era l'unico con un pulsante. Test: `test/avvisi_a_tempo_test.dart`.
- [x] **Modulo Excel con menù e pianificazione**: *Esporta in Excel* di «Le mie» aggiunge il foglio
  «Settimana» (tutta la pianificazione) e un foglio per ogni menù solo sul telefono; di un gruppo, i menù del
  gruppo. Il *Modulo Excel da compilare* ha anche una settimana e un menù d'esempio. *Importa* legge pure
  menù (piatti ritrovati per titolo tra le ricette, gli altri a nome) e settimana, dopo le ricette e con
  conferma; reimportare lo stesso file non crea doppioni. Senza Pro valgono i limiti (3 menù, 2 settimane).
  Test: `test/excel_menu_settimana_test.dart`.
- [x] **Menù degli eventi, separati dalle ricette** (richiesta di Gianluca del 30/11, sul ramo di sviluppo):
  tre ambienti distinti: *ricette* per categoria, *Menù* (un evento: nome, data, luogo, commensali, piatti
  presi dall'app o scritti a nome, ognuno con chi lo prepara, note) e *Settimana* (pianificazione).
  - «Nuovo menù» accanto a «Nuova ricetta»; nuova scheda *Menù* in basso (prossimi, senza data, passati).
  - La categoria «Menù completi» non si sceglie più per le ricette nuove; i vecchi menù-ricetta restano
    leggibili e la loro linguetta si vede solo se ce ne sono.
  - Esportazione PDF/Excel: prima il menù (data, luogo, commensali, piatto, tipo, chi prepara, note), poi la
    lista della spesa dei soli piatti presi dall'app, sulle porzioni dei commensali, divisa per persona se
    a preparare sono in più.
  - Salvati sul telefono insieme alla pianificazione (`MealPlan.events`, entrano nei backup e nel ripristino).
  - Pianificazione tornata semplice (tocco = porzioni): il «chi prepara cosa» ora è nei menù.
  - Linguette delle categorie: con testo grande si rimpiccioliscono invece di uscire dal bordo.
  - **Gratis al massimo 3 menù** (in tutto, una volta sola: eliminarli non libera posti, `MealPlan.eventsMade`),
    poi Pro. I menù ricevuti (QR o gruppo) e le modifiche non contano.
  - **Condivisione nei gruppi**: «Condiviso con» nel menù; si salvano in `books/{gruppo}/menus/{id}` e si
    sincronizzano a tutti i membri (chi è «solo lettura» li vede ma non li modifica). Regole Firestore
    aggiornate (`match /menus/{menuId}`), provate con l'emulatore: 89 ok, 0 buchi.
    **Da pubblicare le regole** prima di usare i menù nei gruppi.
  - **QR del singolo menù**: tutto il menù dentro il QR (compresso, senza internet), con chi prepara e gli
    ingredienti dei piatti dell'app, così chi lo riceve ha anche la lista della spesa; se non ci sta, solo
    i piatti. Si condivide come immagine; si legge da «Menù → Leggi QR di un menù» (fotocamera o foto).

- [x] **Menù diviso tra più persone** (sul ramo di sviluppo, non ancora in una versione): nella pianificazione
  si tocca una voce e si sceglie *chi prepara cosa* (tutto il menù o portata per portata; senza un nome suo
  la portata va a chi prepara il menù). La lista della spesa si filtra per persona (*Tutti*, ogni nome,
  *Senza nome*); il PDF della settimana aggiunge una pagina di spesa per persona e l'Excel un foglio per
  persona. Corretto anche un difetto: un menù nel piano non portava nessun ingrediente nella spesa, ora le
  portate entrano con le porzioni del pasto. Nomi salvati nel piano (`PlanEntry.cooks`, anche nei backup).
  Test: `test/menu_diviso_test.dart`, `test/planner_screen_test.dart`.
- [x] **Portate dei menù da tutte le ricette o a nome** (segnalato sull'APK di prova: non si riusciva a
  scegliere il piatto, perché l'elenco mostrava solo le ricette dello stesso ricettario). Ora si cerca tra
  tutte le ricette che si possono aprire, di ogni categoria e ricettario, oppure si scrive solo il nome del
  piatto (`MenuCourse`; nel JSON `menu` con id e titolo, `courses` con i soli id resta per le versioni
  precedenti). Chi non vede la ricetta di un altro ricettario ne vede il titolo.
- [x] **Modulo dei menù** nel PDF (settimana e lista della spesa) e nell'Excel: data, pasto, menù, portata e
  chi prepara, senza ingredienti.
- [x] **Spesa divisa per persona** quando il menù è diviso: in app (scelta *Per persona*, *Tutti insieme* o un
  nome), nel PDF (una pagina per persona) e nell'Excel (un foglio per persona).
- [x] Schede store: scelta la proposta D, «FamilyRecipes: Menù di Casa» (`STORE.md`, `STORE-PROPOSTE.md`).

- [ ] iPhone: avvisi dei gruppi ad app chiusa (servizio push su Firebase), Condividi da Safari, piano B per
  i siti di ricette protetti, versione iPad.

- [ ] Riassunto vero dei passaggi lunghi (riscrittura più breve): servirebbe un'intelligenza artificiale
  online (es. Claude), con una chiave e un costo per ricetta; da valutare.
- [ ] **Lettura da foto o PDF, migliorie**: se il PDF contiene già il testo usarlo direttamente
  (più preciso della lettura dall'immagine); proporre la foto letta come foto del piatto; lettura
  della scrittura a mano (ora riconosce bene soprattutto il testo stampato).
