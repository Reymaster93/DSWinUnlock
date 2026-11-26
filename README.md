# PadSwitch

**PadSwitch è uno strumento per usare il joystick o il gamepad con il tastierino del PIN di Windows**, anche quando il controller che hai collegato non è un Xbox. Per esempio, l'obiettivo è poter accendere il PC dal divano, selezionare le cifre del PIN con un DualShock 4 e continuare a giocare con lo stesso controller dopo l'accesso.

## Come funziona

1. **Alla schermata di accesso o di blocco**, la configurazione usa DS4Windows per presentare il controller compatibile come un Xbox 360 virtuale. HidHide nasconde il dispositivo fisico per evitare il doppio input. Con il controller puoi selezionare le cifre sul tastierino a schermo e confermare il PIN.
2. **Dopo lo sblocco**, il gestore ferma l'emulazione Xbox e rende di nuovo visibile il controller fisico in modalità nativa, anche per giochi e Steam Input.
3. **Se cambi controller**, nella configurazione di riferimento devi assegnare al nuovo dispositivo compatibile il profilo Xbox 360 in DS4Windows e aggiungerlo in HidHide. Il rilevamento e la configurazione automatici dei nuovi dispositivi sono in programma. La configurazione PowerShell è stata provata con DualShock 4. Il collaudo con DualSense resta da fare.

Il tastierino fa parte della schermata di accesso di Windows. PadSwitch gestisce la modalità del controller. Il PIN lo inserisci tu e Windows lo verifica.

## Prima milestone

Questa prima versione in C# e WPF su .NET 10 LTS è un prototipo. La finestra legge su richiesta lo stato della sessione console e i test simulano la commutazione. La finestra non attiva il cambio di modalità. Sul PC in cui è già configurato, lo sblocco con il controller continua a dipendere dal Manager PowerShell.

Apri la cartella che contiene questo README come progetto locale in Codex. Per compilare e provare su Windows serve il [SDK .NET 10](https://dotnet.microsoft.com/en-us/download/dotnet/10.0). Dalla radice del repository:

```powershell
dotnet build PadSwitch.slnx
dotnet run --project tests/PadSwitch.Tests
dotnet run --project src/PadSwitch.App
```

Il runner dei test restituisce un codice di uscita diverso da zero se un caso fallisce. Build, test e avvio della finestra non richiedono HidHide, DS4Windows o privilegi amministrativi. La lettura WTS può restituire «Indeterminata» se Windows non fornisce i dati della console al chiamante.

## Documenti

- [PRD](PRD.md)
- [Architettura](ARCHITECTURE.md)
- [Backlog](BACKLOG.md)
- [Provenienza e licenze](DEPENDENCIES.md)
- [Licenza MIT](LICENSE)
