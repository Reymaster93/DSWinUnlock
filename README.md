# DSWinUnlock

<img src="assets/DSWinUnlock.png" alt="Logo DSWinUnlock con controller e lucchetto" width="112">

DSWinUnlock ti permette di inserire il PIN di Windows 11 con un controller PlayStation. Quando il PC è bloccato o in attesa del primo accesso, il servizio traduce i comandi del controller PlayStation in quelli di un pad Xbox virtuale.

Il tastierino del PIN di Windows Hello mostra il tasto Xbox associato a ogni cifra. Premi i pulsanti equivalenti sul controller PlayStation per digitare il PIN. Dopo lo sblocco, il controller torna alla modalità nativa per i giochi.

## Scarica e installa

**[Scarica DSWinUnlock v1.3.0 per Windows 11 x64](https://github.com/Reymaster93/DSWinUnlock/releases/download/v1.3.0/DSWinUnlock-Setup-1.3.0-win-x64.exe)** · [Ultima release stabile](https://github.com/Reymaster93/DSWinUnlock/releases/latest) · [Tutte le versioni](https://github.com/Reymaster93/DSWinUnlock/releases) · [Impronta SHA-256](https://github.com/Reymaster93/DSWinUnlock/releases/download/v1.3.0/DSWinUnlock-Setup-1.3.0-win-x64.exe.sha256)

Servono **Windows 11 x64 24H2 o successivo** con il tastierino gamepad di Windows Hello PIN già disponibile, un account amministratore, Internet durante il setup e un solo DualShock 4 originale o DualSense standard. Tieni disponibili tastiera e mouse o un altro metodo di accesso mentre provi il controller.

1. Scarica l’installer EXE. Per verificarlo, confronta il valore nel file `.sha256` con `Get-FileHash -Algorithm SHA256 .\DSWinUnlock-Setup-1.3.0-win-x64.exe`. L’installer è privo di firma Authenticode.
2. Avvia il setup e conferma la richiesta di Windows. Il setup scarica le dipendenze mancanti dai rispettivi manutentori, verifica i file e registra il servizio con l’avvio disabilitato. Puoi scegliere di aggiungere anche un collegamento sul desktop.
3. Se il setup richiede un riavvio, riavvia Windows e accedi con un account amministratore. Il setup riprende automaticamente dai prerequisiti mancanti e conserva la scelta sul collegamento desktop. Se Windows chiede conferma, autorizza il setup. Se il setup non si riapre, avvia di nuovo l’installer scaricato.
4. Premi **Fine** per chiudere il setup. Se selezioni **Apri DSWinUnlock**, si apre l’app installata in Programmi. Puoi riaprirla dal menu Start.
5. Collega il controller e premi **Attiva** nell’app. Usa `Win+L` e attendi che il controller sia pronto prima di aprire il tastierino del PIN.

<details>
<summary>Scarica da PowerShell</summary>

Esegui questi comandi nella cartella in cui vuoi salvare l’installer.

```powershell
$url = 'https://github.com/Reymaster93/DSWinUnlock/releases/download/v1.3.0/DSWinUnlock-Setup-1.3.0-win-x64.exe'
Invoke-WebRequest -Uri $url -UseBasicParsing -OutFile '.\DSWinUnlock-Setup-1.3.0-win-x64.exe'
```

Dopo il download, avvia `DSWinUnlock-Setup-1.3.0-win-x64.exe`.

</details>

## Disinstalla

Chiudi DSWinUnlock e apri **Impostazioni → App → App installate → DSWinUnlock → Disinstalla**. Il setup arresta il servizio, ripristina le regole HidHide modificate da DSWinUnlock e rimuove il servizio, il profilo dedicato e i collegamenti. Se viene richiesto un riavvio, torna in **App installate** dopo il riavvio e seleziona di nuovo **Disinstalla**.

Il setup rimuove i driver e i runtime solo quando ha registrato di averli installati e può ancora identificare gli stessi componenti. Le dipendenze preesistenti, sostituite o di origine incerta vengono conservate.

## Aggiorna da una versione precedente

Rimuovi la versione installata prima di avviare il nuovo setup.

- **v1.2.0 e successive**. Usa **App installate**.
- **v1.1.0**. Apri l’app e premi **Disinstalla**.
- **v1.0.0**. Chiudi la vecchia app, estrai lo ZIP della v1.1.0, apri `DSWinUnlock.exe` e premi **Disinstalla**. Il setup conserva i driver e i runtime di cui la v1.0.0 non registrava la provenienza. [Scarica la v1.1.0](https://github.com/Reymaster93/DSWinUnlock/releases/tag/v1.1.0)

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
- Se il controller non risponde sul tastierino, accedi con il metodo alternativo e apri **Log → Servizio** nell’app per consultare gli eventi del controller.

La combinazione di questa release usa **DS4Windows 3.9.9, HidHide 1.5.230 e ViGEmBus 1.22.0**. Il motore richiede .NET Desktop Runtime 8.0.34 e Visual C++ Redistributable x64. **.NET 8 e ViGEmBus sono fuori supporto.** Il pacchetto include il runtime .NET 10 dell’app e del servizio. Le dipendenze del controller arrivano dai download originali. [Versioni, fonti e licenze](DEPENDENCIES.md)

I test automatici coprono la commutazione, il ripristino delle regole HidHide e i flussi simulati di installazione e disinstallazione. Il protocollo descrive come verificare una combinazione specifica di PC, controller e collegamento USB o Bluetooth. [Protocollo su PC fisico](deploy/LAB.md)

### Diagnostica

Premi **Log** nella finestra principale. In **Servizio** trovi gli eventi del controller, in **Controllo del servizio** gli esiti di **Attiva** e **Disattiva** e in **Applicazione** gli errori dell’interfaccia. **Aggiorna** rilegge il log selezionato. **Copia** ne copia il contenuto negli appunti.

<details>
<summary>Setup da PowerShell per il pacchetto di sviluppo</summary>

Genera il pacchetto di sviluppo con `Build-Package.ps1 -Lab`. Apri Windows PowerShell a 64 bit come amministratore nella cartella generata ed esegui il setup.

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

### Crea l’installer EXE

Su Windows, installa Inno Setup 6.5 o successivo e compila dalla radice del repository.

```powershell
.\deploy\Build-Installer.ps1
```

L’installer viene creato in `artifacts/installer`. Include l’app, il servizio e gli avvisi di licenza. Scarica i prerequisiti mancanti durante l’installazione.

## Versioni su GitHub

Ogni versione pubblicata ha un tag `vX.Y.Z`, una release con le note, un pacchetto per Windows x64 e la relativa impronta SHA-256. Le release v1.0.0 e v1.1.0 contengono lo ZIP originale. Dalla v1.2.0 il pacchetto pubblicato è l’installer EXE. [Archivio delle release](https://github.com/Reymaster93/DSWinUnlock/releases)

Per preparare una nuova release, aggiorna `VersionPrefix` in `Directory.Build.props`, esegui i test e genera l’installer. Crea il tag sul commit da cui hai compilato, poi allega l’EXE e la relativa impronta alla release. Usa un nuovo tag per ogni aggiornamento.
