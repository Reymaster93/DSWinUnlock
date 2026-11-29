# DSWinUnlock · collaudo su un PC fisico

Usa un PC di prova separato con Windows 11 x64 (24H2 o successivo), Windows Hello PIN con tastierino gamepad disponibile, accesso da amministratore e connessione Internet. Per il primo giro scegli un PC senza una configurazione operativa DS4Windows-Switch. Conserva un modo alternativo per accedere a Windows e prepara un'immagine di ripristino del PC prima di installare. La combinazione di laboratorio usa .NET 8 e ViGEmBus fuori supporto.

## Preparazione e installazione

1. Copia l’installer EXE sul PC di prova insieme al file `.sha256`. Prima di avviarlo, confronta l’impronta indicata con quella restituita da `Get-FileHash -Algorithm SHA256 -LiteralPath 'PERCORSO_DELL_INSTALLER'`.
2. Annota edizione e build (`winver`). Collega il solo DualShock 4 con un cavo dati USB direttamente al PC e verifica in `joy.cpl` che i pulsanti rispondano. Con `Win+L`, verifica che il tastierino gamepad sia disponibile nella schermata PIN. Accedi di nuovo con tastiera e mouse.
3. Dopo aver autorizzato l’installazione sul PC di prova, avvia l’installer EXE. Verifica che **Apri DSWinUnlock** sia deselezionato in partenza e che **Fine** con la casella deselezionata chiuda il setup. Annota se hai richiesto il collegamento sul desktop.
4. Quando il setup segnala un riavvio, riavvia Windows e accedi con un account amministratore. Verifica che il setup riprenda dai prerequisiti mancanti e mantenga la scelta sul collegamento desktop. Se Windows chiede di autorizzare il setup, conferma. Se il setup non riparte, avvia di nuovo lo stesso installer. Il setup rilegge lo stato e riusa i componenti già installati e compatibili. Si ferma se trova una dipendenza incompatibile, un profilo DS4Windows di LocalSystem o attività di DS4Windows-Switch. Un Visual C++ Redistributable x64 preesistente sotto `14.50.35719.0` viene segnalato come conflitto. In quel caso annota il messaggio e valuta nella chat di collaudo l’aggiornamento ufficiale indicato in `DEPENDENCIES.md`.
5. Apri DSWinUnlock dal menu Start. Verifica che il servizio sia disattivato. Dopo aver autorizzato l’attivazione sul PC di prova, premi **Attiva** e verifica che il servizio risulti attivo.

Il setup scarica i pacchetti dai rispettivi manutentori e verifica il catalogo di impronte SHA-256. Per gli installer controlla anche firma Windows ed editore. Il motore e il profilo dedicato vengono preparati in `C:\Program Files\DSWinUnlock\Engine`. Il setup non avvia il servizio e non rimuove driver condivisi.

## Primo giro con il DualShock 4 USB

1. Premi `Win+L` e rimani sulla schermata con l'orologio per circa 30 secondi. Annota l'ora in cui apri la schermata PIN, con precisione al secondo. Prova due pulsanti che il tastierino associa a cifre e verifica che ogni pressione aggiunga una sola cifra. Svuota il campo prima della prova di accesso. Il criterio di riuscita è inserire il PIN e sbloccare Windows con il solo controller. In caso di mancata risposta, usa il metodo di accesso alternativo. Annota risposta e orari senza conservare il PIN o le cifre premute.
2. Dopo l'accesso apri **Log → Servizio** nell’app e confronta l'ora di apertura del PIN con `Controller pronto per il PIN.`. Questo messaggio indica che il servizio ha rilevato l'Xbox virtuale e ha completato la commutazione. Se manca la conferma che il messaggio preceda l'apertura del tastierino, la prova sull'effetto dell'attesa resta inconclusiva. Annota eventuali timeout e tentativi successivi. Ripeti aprendo il PIN appena possibile per confrontare i due casi.
3. Con il servizio attivo, riavvia il PC. Al primo accesso ripeti la prova dal controller e controlla il log al rientro. Dopo lo sblocco, verifica in `joy.cpl` che il DS4 risponda in modalità nativa e che l'Xbox virtuale dedicato sia scomparso.
4. Premi **Disattiva** e riavvia. Verifica che lo stato del servizio sia `Stopped` e il tipo di avvio `Disabled`.

   ```powershell
   Get-Service -Name DSWinUnlock | Select-Object Status, StartType
   Get-Content -LiteralPath 'C:\Program Files\DSWinUnlock\Service\service.log' -Encoding UTF8 -Tail 100
   ```

Per confrontare i risultati, conserva insieme all'esito l'impronta del pacchetto, la build Windows, modello e collegamento del controller, l'ora di apertura del tastierino e quella della commutazione. Nelle prove VMware con DS4 USB sono stati rilevati input XInput in una sessione utente bloccata, mentre il tastierino non riceveva cifre. Si sono verificati anche timeout intermittenti dell'Xbox virtuale. La prova su PC fisico raccoglie un secondo riscontro in un ambiente diverso.

## Prove successive

| Caso | Risultato atteso |
| --- | --- |
| DualShock 4 Bluetooth, DualSense USB, DualSense Bluetooth | Per ciascuno, accedi con il PIN al primo accesso e dopo un blocco. Ogni pressione produce un solo input. |
| Sblocco e riattivazione dopo sospensione | L'Xbox virtuale dedicato scompare allo sblocco. Il controller fisico torna disponibile. La commutazione si ripete quando la console si blocca. |
| Driver o runtime già compatibile | Il setup riutilizza il componente. Ripeti con DS4Windows e regole HidHide preesistenti, usando un'immagine della macchina di prova. |
| Due controller supportati o un altro DS4Windows in esecuzione | DSWinUnlock segnala il conflitto. La configurazione preesistente continua a funzionare. |

## Disinstallazione

1. Chiudi l’app e seleziona **Disinstalla** da **Impostazioni → App → App installate → DSWinUnlock**. Se il setup richiede un riavvio, torna in **App installate** dopo il riavvio e seleziona di nuovo **Disinstalla**.
2. Verifica la rimozione della voce in **App installate**, dei collegamenti, del servizio `DSWinUnlock` e delle cartelle `DSWinUnlock`, `DSWinUnlock Setup` e `DSWinUnlock-LabCache` in Programmi. Controlla in `joy.cpl` che il controller fisico risponda e confronta driver, runtime e regole HidHide con quelli presenti prima dell’installazione.
3. Ripeti la prova con alcune dipendenze già presenti e verifica che rimangano installate.
