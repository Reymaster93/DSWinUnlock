# PadSwitch

PadSwitch è un progetto Windows in C# e WPF su .NET 10 LTS. Riproduce la commutazione tra controller virtuale Xbox in schermata di blocco e controller PlayStation nativo a sessione sbloccata.

## Prima milestone

La finestra legge su richiesta lo stato della sessione console. Il core esegue la logica del Manager con sostituti in memoria nei test. L'adattatore Windows per HidHide e l'attività DS4Windows-Startup è presente nel codice e rimane scollegato dalla finestra.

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
