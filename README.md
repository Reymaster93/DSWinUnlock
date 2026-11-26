# PadSwitch

**PadSwitch è uno strumento per usare il joystick o il gamepad con il tastierino del PIN di Windows**, anche quando il controller che hai collegato non è un Xbox. Per esempio, l'obiettivo è poter accendere il PC dal divano, selezionare le cifre del PIN con un DualShock 4 e continuare a giocare con lo stesso controller dopo l'accesso.

## Come funziona

1. **Alla schermata di accesso o di blocco**, la configurazione usa DS4Windows per presentare il controller compatibile come un Xbox 360 virtuale. HidHide nasconde il dispositivo fisico per evitare il doppio input. Con il controller puoi selezionare le cifre sul tastierino a schermo e confermare il PIN.
2. **Dopo lo sblocco**, il gestore ferma l'emulazione Xbox e rende di nuovo visibile il controller fisico in modalità nativa, anche per giochi e Steam Input.
3. **Se cambi controller**, nella configurazione di riferimento devi assegnare al nuovo dispositivo compatibile il profilo Xbox 360 in DS4Windows e aggiungerlo in HidHide. Il rilevamento e la configurazione automatici dei nuovi dispositivi sono in programma. La configurazione PowerShell è stata provata con DualShock 4. Il collaudo con DualSense resta da fare.

Il tastierino fa parte della schermata di accesso di Windows. PadSwitch gestisce la modalità del controller. Il PIN lo inserisci tu e Windows lo verifica.

## Avvio su Windows x64

Estrai tutto il pacchetto e avvia **PadSwitch.exe**. La finestra mostra lo stato della commutazione, della sessione console, dell'attività DS4Windows e di HidHide. Il pacchetto include il runtime .NET 10. Puoi anche eseguire `Manager\PadSwitch.Manager.exe --check` per la diagnostica a riga di comando.

### Attivare il nuovo Manager

La procedura è pensata per il PC in cui funziona già la configurazione di riferimento. Servono DS4Windows e HidHide configurati, il profilo Xbox 360 per il controller e le attività esistenti `DS4Windows-Manager` e `DS4Windows-Startup`. Tieni a disposizione un metodo alternativo per inserire il PIN durante il primo collaudo.

- **Attiva** passa al nuovo Manager. La prima attivazione copia il Manager in Program Files, sospende quello PowerShell e avvia PadSwitch in Sessione 0.
- **Disattiva** ferma PadSwitch, ferma l'emulazione Xbox e lascia visibile il controller fisico. L'impostazione resta disattivata dopo il riavvio. Premi **Attiva** per riabilitarla.
- **Ripristina PowerShell** rimuove l'attività di PadSwitch e riavvia il Manager precedente, ripristinando il comportamento originario. I file installati e i log rimangono in Program Files.

I tre pulsanti chiedono conferma e autorizzazione amministrativa. Puoi anche usare i comandi equivalenti da PowerShell a 64 bit come amministratore nella cartella estratta.

```powershell
.\PadSwitch-Setup.ps1 -Mode Status
.\PadSwitch-Setup.ps1 -Mode Activate
.\PadSwitch-Setup.ps1 -Mode Deactivate
.\PadSwitch-Setup.ps1 -Mode Rollback
```

Il nuovo Manager scrive nella sua cartella `PadSwitch.Manager.log`. Se il primo passaggio al nuovo Manager fallisce, lo script tenta di riattivare quello PowerShell.

La build, i test simulati e la diagnostica sono verificabili separatamente. Il passaggio al nuovo Manager con un controller fisico va collaudato sul PC di destinazione.

## Compilare dal sorgente

Apri la cartella che contiene questo README come progetto locale in Codex. Per compilare e provare su Windows serve il [SDK .NET 10](https://dotnet.microsoft.com/en-us/download/dotnet/10.0). Dalla radice del repository:

```powershell
dotnet build PadSwitch.slnx
dotnet run --project tests/PadSwitch.Tests
dotnet run --project src/PadSwitch.App
.\deploy\Build-Package.ps1
```

Il runner dei test restituisce un codice di uscita diverso da zero se un caso fallisce. Build, test e avvio della finestra non richiedono HidHide, DS4Windows o privilegi amministrativi. La lettura WTS può restituire «Indeterminata» se Windows non fornisce i dati della console al chiamante.

## Documenti

- [PRD](PRD.md)
- [Architettura](ARCHITECTURE.md)
- [Backlog](BACKLOG.md)
- [Provenienza e licenze](DEPENDENCIES.md)
- [Licenza MIT](LICENSE)
