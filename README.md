# DSWinUnlock

DSWinUnlock ti permette di usare un controller PlayStation sul tastierino del PIN di Windows 11. Quando la console è bloccata o attende il primo accesso, il servizio presenta il controller come un pad Xbox virtuale. Dopo lo sblocco ripristina la modalità nativa per i giochi. Inserisci il PIN sul tastierino di Windows Hello, che gestisce l’autenticazione.

## Scarica e installa

**[Scarica DSWinUnlock v1.1.0 per Windows 11 x64](https://github.com/Reymaster93/DSWinUnlock/releases/download/v1.1.0/DSWinUnlock-1.1.0-win-x64.zip)** · [Note di rilascio](https://github.com/Reymaster93/DSWinUnlock/releases/tag/v1.1.0) · [Impronta SHA-256](https://github.com/Reymaster93/DSWinUnlock/releases/download/v1.1.0/DSWinUnlock-1.1.0-win-x64.zip.sha256)

Servono **Windows 11 x64 24H2 o successivo** con il tastierino gamepad di Windows Hello PIN già disponibile, un account amministratore, Internet durante il setup e un solo DualShock 4 originale o DualSense standard. Tieni disponibili tastiera e mouse o un altro metodo di accesso mentre provi il controller.

1. Scarica lo ZIP dagli asset della release. Per verificarlo, confronta il valore nel file `.sha256` con `Get-FileHash -Algorithm SHA256 .\DSWinUnlock-1.1.0-win-x64.zip`.
2. Nelle **Proprietà** dello ZIP, seleziona **Sblocca** se Windows mostra l’opzione, poi usa **Estrai tutto**. Il pacchetto include l’eseguibile e i file necessari al setup. L’eseguibile DSWinUnlock è privo di firma Authenticode.
3. Apri **`DSWinUnlock.exe`** nella cartella estratta, premi **Installa** e conferma la richiesta di Windows. Il setup scarica le dipendenze mancanti dai rispettivi manutentori, verifica i file e registra il servizio con l’avvio disabilitato.
4. Se il setup richiede un riavvio, riavvia Windows, riapri lo stesso eseguibile dalla cartella estratta e premi di nuovo **Installa**. Ripeti finché l’installazione è completata. L’app installata si trova in `C:\Program Files\DSWinUnlock\DSWinUnlock.exe`.
5. Collega il controller e premi **Attiva**. Usa `Win+L` e attendi che il controller sia pronto prima di aprire il tastierino del PIN.

<details>
<summary>Scarica da PowerShell</summary>

Esegui questi comandi nella cartella in cui vuoi salvare lo ZIP.

```powershell
$url = 'https://github.com/Reymaster93/DSWinUnlock/releases/download/v1.1.0/DSWinUnlock-1.1.0-win-x64.zip'
Invoke-WebRequest -Uri $url -UseBasicParsing -OutFile '.\DSWinUnlock-1.1.0-win-x64.zip'
```

Dopo il download, estrai lo ZIP, apri `DSWinUnlock.exe` e premi **Installa**.

</details>

## Disinstalla

Apri **DSWinUnlock.exe**, premi **Disinstalla** e conferma la richiesta di Windows. Il setup arresta il servizio, ripristina le regole HidHide modificate da DSWinUnlock e rimuove il servizio, il profilo dedicato e i file del setup. Se viene richiesto un riavvio, riapri l’app dopo il riavvio e premi di nuovo **Disinstalla**.

Il setup rimuove i driver e i runtime solo quando ha registrato di averli installati e può ancora identificare gli stessi componenti. Le dipendenze preesistenti, sostituite o di origine incerta vengono conservate.

Per annullare un’installazione interrotta, premi **Disinstalla** dall’eseguibile nella cartella estratta. Per aggiornare dalla **v1.0.0**, chiudi la vecchia app, apri l’eseguibile della **v1.1.0** dalla cartella estratta e premi **Disinstalla**, poi **Installa**. I driver e i runtime della v1.0.0 vengono conservati perché quella versione non ne registrava la provenienza. La v1.1.0 riutilizza quelli compatibili.

## Uso e compatibilità

![Schermata del tastierino PIN di Windows](https://learn-attachment.microsoft.com/api/attachments/df99959d-4288-47d3-98c7-d0c14e786b8a?platform=QnA)

*Schermata di riferimento da Microsoft Q&A.*

```mermaid
flowchart TD
    A["Primo accesso o Windows bloccato"] --> B["DSWinUnlock presenta il controller PlayStation come pad Xbox virtuale"]
    B --> C["Inserisci il PIN con il controller"]
    C --> D["Windows Hello verifica il PIN e sblocca la sessione"]
    D --> E["DSWinUnlock ripristina il controller PlayStation per i giochi"]
```

- **Attiva** avvia il servizio e abilita l’avvio automatico. Puoi chiudere la finestra dopo aver attivato il servizio.
- **Disattiva** ripristina le modifiche alla visibilità del controller, arresta il servizio e disabilita l’avvio automatico. Puoi riattivarlo in seguito.
- Se il setup segnala un conflitto con un driver, un runtime o DS4Windows-Switch, segui il messaggio mostrato. Chiudi eventuali altre istanze di DS4Windows prima di provare la commutazione.
- Se il controller non risponde sul tastierino, accedi con il metodo alternativo. Controlla lo stato nella finestra e, se serve, il log in `C:\Program Files\DSWinUnlock\Service\service.log`.

La combinazione di questa release usa **DS4Windows 3.9.9, HidHide 1.5.230 e ViGEmBus 1.22.0**. Il motore richiede .NET Desktop Runtime 8.0.34 e Visual C++ Redistributable x64. **.NET 8 e ViGEmBus sono fuori supporto.** Il pacchetto include il runtime .NET 10 dell’app e del servizio. Le dipendenze del controller arrivano dai download originali. [Versioni, fonti e licenze](DEPENDENCIES.md)

I test automatici coprono la commutazione, il ripristino delle regole HidHide e i flussi simulati di installazione e disinstallazione. Il protocollo per verificare una combinazione specifica di PC, controller e collegamento USB o Bluetooth è incluso nello ZIP come `LAB.md`. [Protocollo su PC fisico](https://github.com/Reymaster93/DSWinUnlock/blob/v1.1.0/deploy/LAB.md)

<details>
<summary>Installazione da PowerShell o diagnosi del setup</summary>

Apri Windows PowerShell a 64 bit come amministratore nella cartella estratta ed esegui lo stesso setup richiamato dall’app.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\DSWinUnlock-Setup.ps1 -Mode LabInstall
```

Il codice di uscita `3010` indica un riavvio richiesto. Il setup riusa le dipendenze compatibili già installate.

</details>

## Compila dai sorgenti

Installa il [SDK .NET 10](https://dotnet.microsoft.com/download/dotnet/10.0) ed esegui questi comandi su Windows.

```powershell
dotnet build DSWinUnlock.slnx
dotnet run --project tests/DSWinUnlock.Tests
.\tests\Setup.Tests.ps1
.\deploy\Build-Package.ps1 -Lab
```

L’ultimo comando genera il pacchetto installabile in `artifacts/DSWinUnlock-lab-win-x64`. Compilarlo o estrarlo lascia il servizio fermo. [Architettura](ARCHITECTURE.md) · [Licenza MIT](LICENSE)
