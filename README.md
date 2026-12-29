# Stato Sistema — Fotografa e Confronta

Utility portatile per Windows (solo lettura sul sistema operativo) pensata per scattare istantanee dello stato del sistema e confrontarle nel tempo, così da individuare rapidamente modifiche sospette o anomalie (es. prima e dopo l'esecuzione di un programma). Include una whitelist locale configurabile e un modulo facoltativo per verificare i file sospetti su VirusTotal.

## Struttura del progetto

- **`avvia.bat`**: unico punto di avvio. Chiede i privilegi di amministratore e apre la finestra `interfaccia.ps1`.
- **`interfaccia.ps1`**: interfaccia grafica **WPF** moderna a 3 schede (*Riepilogo confronto*, *Fotografie del sistema*, *Dettagli tecnici e log*). Consente di scattare fotografie, confrontarle scegliendo *Prima* e *Dopo* (*Prima* parte dalla più vecchia, *Dopo* si aggiorna automaticamente sull'istantanea appena scattata), gestire la whitelist locale, rinominare l'etichetta ed eliminare le fotografie che non servono più, creare/copiare `resoconto.txt`, inviarlo a Gemini con **Invia resoconto IA** (rigenera automaticamente `resoconto.txt` dall'ultimo confronto prima di inviarlo), aprire la cartella `fotografie/` e avviare la verifica multi-livello dei file sospetti.
- **`stato-sistema.ps1`**: script PowerShell principale. Esegue le fotografie di sistema (`.json` + `.md`) e genera il report di confronto (`confronto_ultimo.md`; ogni nuovo confronto sovrascrive il precedente), applicando la whitelist e i filtri anti-rumore. Non fa chiamate di rete.
- **`spiega-confronto.ps1`**: legge il report di confronto e mostra un esito semplice e deduplicato (nessun cambiamento / nella norma / elementi sospetti o da verificare).
  - Con `-Automatico` mostra solo l'esito (usato dall'interfaccia grafica); con `-Dettagli` include i dettagli tecnici.
- **`crea-resoconto.ps1`**: prende il report di confronto e scrive `resoconto.txt`, un file pronto da incollare in una chat con un'AI (contiene istruzioni di analisi, riepilogo e report tecnico completo).
- **`invia-gemini.ps1`**: invio online facoltativo del `resoconto.txt` alle API di Google Gemini. La chiave si legge, in ordine, dal parametro `-ApiKey`, da un file nella cartella del programma (`gemini api.txt`, `chiave-gemini.txt`, `gemini-api-key.txt`) o dalla variabile d'ambiente `GEMINI_API_KEY`. Usa di default il modello `gemini-3.5-flash-lite`; se non risponde passa da solo agli altri modelli Gemini "flash" disponibili. La chiave non viene mai stampata nei log.
- **`verifica-virustotal.ps1`**: controllo online facoltativo con **pipeline di triage multi-livello ("a imbuto")**. Estrae dal report **solo le voci nuove** marcate `DA VERIFICARE` o `SOSPETTO`, esclude ciò che è in `whitelist.txt`, calcola l'hash SHA-256 locale e deduplica, controlla la cache locale (scadenza 7 giorni) e la firma digitale Authenticode (vendor affidabili saltano il cloud), poi interroga in cascata solo per hash (**nessun file viene caricato**): **MalwareBazaar (abuse.ch)** → **MetaDefender Cloud (OPSWAT)** → fallback **VirusTotal API v3** (pausa minima 16 secondi/richiesta, retry `429`, gestione `404`). Se la chiave di un provider è vuota/assente, quel livello viene saltato automaticamente. Al termine chiede conferma esplicita (`S/N` da console o finestra con checkbox in GUI) prima di aggiungere i file puliti/affidabili a `whitelist.txt`. Con `-IncludiGiaPresenti` include anche le voci `Ancora presenti...`.
- **`whitelist.txt`**: elenco locale di programmi, percorsi, cartelle o publisher specifici del PC da considerare affidabili (anche senza firma digitale o in `AppData`/`Downloads`). Modificabile a mano o dall'interfaccia grafica.
- **`fotografie/`**: cartella con le fotografie (`foto_*.json`/`.md`), il report di confronto (`confronto_ultimo.md`, uno solo), la cache di VirusTotal (`virustotal-cache.json`) e i riepiloghi delle verifiche (`virustotal-risultati_*.json`/`.csv`).
- **`resoconto.txt`**: file generato dal pulsante *Crea resoconto per AI* (si può cancellare e rigenerare quando serve).
- **`prompt.txt`**: promemoria di ripresa del progetto (contesto, vincoli, stato attuale e sviluppi futuri).
- **`da fare.txt`**: specifica della pipeline di triage multi-livello (ora implementata in `verifica-virustotal.ps1`).

## Come si usa

1. Doppio clic su **`avvia.bat`**. Se compare la richiesta di Windows, conferma i privilegi di amministratore.
2. Nella sezione **1. Nuova fotografia**, inserisci un'etichetta (es. `prima`) e premi **Scatta fotografia**.
3. Esegui il programma o l'operazione da controllare, poi scatta una seconda fotografia (es. `dopo`).
4. Nella sezione **2. Confronta fotografie**, verifica **Prima** (impostata sulla più vecchia o su quella che scegli) e **Dopo** (si aggiorna automaticamente sull'istantanea appena scattata), poi premi **Confronta selezionate**.
5. Nella scheda **Riepilogo confronto**:
   - in alto compare il banner del verdetto (*Tutto nella norma* in verde, *Da controllare* in giallo, *ATTENZIONE* in rosso) con l'intervallo e le foto confrontate;
   - a sinistra trovi **Da guardare per prime** (solo novità significative e raggruppate, senza ripetizioni per connessioni multiple dello stesso programma né rumore ordinario di Windows);
   - a destra trovi **Cambiamenti per area** e il conteggio delle aree rimaste invariate.
6. Nella scheda **Fotografie del sistema** puoi vedere tutte le istantanee salvate (data/ora, etichetta, flag admin, dimensione e numero di elementi acquisiti), rinominare l'etichetta della fotografia selezionata con **Rinomina etichetta** (vale solo per una fotografia alla volta; il nome del file resta invariato), aprire il relativo `.md` oppure eliminarle con **Elimina selezionate** (anche più di una, tenendole selezionate con Ctrl o Shift) o **Elimina tutte**. L'eliminazione cancella sia il `.json` sia il `.md` e chiede sempre conferma.
7. Nella scheda **Dettagli tecnici e log** consulti l'elenco tecnico completo e i log delle operazioni. In `fotografie/` resta un solo report di confronto (`confronto_ultimo.md`): ogni nuovo confronto sostituisce il precedente.
8. Se vuoi un parere esperto, premi **Invia resoconto IA**: `resoconto.txt` viene rigenerato automaticamente dall'ultimo confronto e inviato a Gemini, con la risposta mostrata in una finestra dedicata (puoi copiarla o salvarla come `.txt` in `fotografie/`). Puoi comunque usare **Crea resoconto per AI** e **Copia resoconto per AI** per incollarlo manualmente in un'altra chat.

## Whitelist locale e filtri anti-rumore

Per evitare falsi allarmi nei test prima/dopo:
- I contatori interni di Explorer (`UEME_CTLSESSION`), le normali porte aperte da programmi firmati `OK`, i cambi di stato ordinari dei servizi già noti (`Stopped` ↔ `Running`) e i programmi che erano già attivi prima del test (`Ancora presenti...`) **non** affollano il riquadro *Da guardare per prime*.
- Più connessioni esterne dello stesso eseguibile vengono raggruppate in una sola segnalazione chiara.
- Se compare un tuo programma legittimo specifico di questo PC, premi direttamente il pulsante **`+ Whitelist`** sulla sua riga in *Da guardare per prime* (oppure selezionalo e premi **Metti selezionato in whitelist**): la regola viene aggiunta a `whitelist.txt` e il confronto si aggiorna automaticamente. Puoi anche usare il pulsante **Whitelist** in alto per gestire tutte le regole. La whitelist si applica immediatamente anche confrontando fotografie già salvate.

Formati supportati in `whitelist.txt` (una regola per riga):
- Nome eseguibile: `MioProgramma.exe`
- Percorso completo: `D:\Tools\MioTool\app.exe`
- Cartella (con `\` finale): `C:\Users\Utente\AppData\Local\Programs\MioTool\`
- Publisher firmato: `publisher:Nome Azienda`

## Verifica multi-livello file sospetti (facoltativa)

Lo script `verifica-virustotal.ps1` applica una pipeline **"a imbuto"** (solo lookup per hash SHA-256, **nessun file viene mai caricato**):
1. **Hash SHA-256 e deduplica locale**: elimina i duplicati prima di qualsiasi controllo.
2. **Cache locale (7 giorni)**: riusa gli esiti recenti salvati in `fotografie\virustotal-cache.json` (`sha256`, `esito`, `sorgente`, `dettagli`, `timestamp`).
3. **Firma digitale Authenticode**: se `Valid` e di un vendor affidabile (es. Microsoft, Google, NVIDIA, Intel, AMD, ecc.), marca il file come `trusted` e salta le API cloud.
4. **MalwareBazaar (abuse.ch)**: file chiave `abusech MalwareBazaar api.txt` (o env `MALWAREBAZAAR_API_KEY`).
5. **MetaDefender Cloud (OPSWAT)**: file chiave `OPSWAT MetaDefender api.txt` (o env `METADEFENDER_API_KEY`).
6. **VirusTotal API v3 (fallback finale)**: file chiave `vt api.txt` / `chiave-virustotal.txt` (o env `VT_API_KEY`), pausa minima di **16 secondi** tra le richieste, gestione `HTTP 429` (attesa/retry) e `HTTP 404` (*Mai visto / Da valutare manualmente*).

Se la chiave di un provider manca o è vuota, quel livello viene saltato automaticamente. Al termine, solo i file `clean` / `trusted` vengono proposti per l'aggiunta a `whitelist.txt` (con conferma esplicita via checkbox in GUI o `S/N` da console); i file dubbi (`404`), sospetti o malevoli restano fuori.

Come si legge il risultato:
- **`trusted`**: firma digitale valida di vendor affidabile (API cloud saltate).
- **`clean`**: nessun motore rileva problemi (es. `0/68`).
- **`malicious`** / **`suspicious`**: rilevamenti positivi da MalwareBazaar, MetaDefender o VirusTotal; verifica il link del report per escludere falsi positivi.
- **`not_found`**: hash mai analizzato prima nei database consultati.
- **`skipped`** / **`error`**: saltato (file mancante, duplicato, quota esaurita) o errore di rete/chiave non valida (`401`/`403`).

## Invia resoconto IA (facoltativa)

1. Prendi una chiave API gratuita da [Google AI Studio](https://aistudio.google.com/app/apikey).
2. Salvala in un file di testo nella cartella del programma chiamato `gemini api.txt` (dentro solo la chiave) oppure impostala con `setx GEMINI_API_KEY la-tua-chiave` e riavvia `avvia.bat`.
3. Dopo aver premuto **Crea resoconto per AI**, premi **Invia resoconto IA**: il resoconto viene mandato a Gemini e la risposta compare in una finestra "Risposta IA - Gemini", con i pulsanti **Copia risposta**, **Salva come .txt** e **Chiudi**.

Note:
- È una chiamata di rete in uscita verso Google: il resoconto contiene dati del PC (programmi, percorsi, nomi). Con il piano gratuito i dati possono essere usati da Google per migliorare i suoi prodotti.
- Il piano gratuito ha limiti di richieste al minuto e al giorno; l'errore `429` significa limite raggiunto.
- In caso di chiave mancante o non valida la finestra mostra il motivo e i pulsanti Copia/Salva restano nascosti.

## Uso da console (facoltativo)

```powershell
powershell -ExecutionPolicy Bypass -File .\stato-sistema.ps1 -Azione fotografa -Nome istantanea
powershell -ExecutionPolicy Bypass -File .\stato-sistema.ps1 -Azione confronta -Prima foto1.json -Dopo foto2.json
powershell -ExecutionPolicy Bypass -File .\spiega-confronto.ps1
powershell -ExecutionPolicy Bypass -File .\crea-resoconto.ps1
powershell -ExecutionPolicy Bypass -File .\verifica-virustotal.ps1
powershell -ExecutionPolicy Bypass -File .\invia-gemini.ps1 -Resoconto resoconto.txt
```

## Note e possibili miglioramenti

La pipeline di triage multi-livello descritta in `da fare.txt` è stata completata in `verifica-virustotal.ps1`. Restano come possibili ritocchi futuri la scelta di un modello flash di default aggiornato in `invia-gemini.ps1` (così da evitare un eventuale `404` iniziale prima del fallback automatico via `ListModels`).

## Requisiti

- Windows 11 / Windows PowerShell 5.1 (con .NET WPF e Windows Forms, già presenti)
- Privilegi di amministratore consigliati (necessari per raccogliere tutti i dati di sistema)
- Per la verifica su VirusTotal o l'invio a Gemini: connessione internet e la rispettiva chiave API gratuita
