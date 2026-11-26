# DSWinUnlock

**DSWinUnlock consente di usare un controller PlayStation con il tastierino del PIN di Windows.** L'obiettivo è un'installazione autonoma per Windows 11 x64 con tastierino gamepad disponibile. DSWinUnlock gestisce l'emulazione Xbox durante l'accesso e il blocco. Dopo lo sblocco ripristina la visibilità del controller fisico secondo la configurazione del PC. Il PIN viene inserito e verificato nella schermata di Windows.

## Finestra e servizio

All'apertura, la finestra legge dal Gestore servizi di Windows se il servizio **DSWinUnlock** è installato, in esecuzione o disattivato. Aggiorna lo stato anche se il servizio cambia mentre la finestra è aperta.

- **Attiva** avvia il servizio e ne abilita l'avvio automatico.
- **Disattiva** ripristina le modifiche associate alla commutazione e arresta il servizio. La disattivazione persiste dopo il riavvio.

Il cambio di stato richiede l'autorizzazione amministrativa di Windows. La finestra può essere chiusa mentre il servizio è attivo.

## Stato dello sviluppo

La finestra e il servizio Windows sono implementati. Il pacchetto di sviluppo contiene la finestra, il servizio e uno script per registrare il servizio disattivato. Il servizio richiede l'istanza DS4Windows dedicata con il profilo di accesso e una versione compatibile di HidHide e del driver Xbox virtuale. L'installazione automatica e la convalida di questi componenti restano da completare prima della distribuzione.

Il rilevamento include gli identificativi di DualShock 4 e DualSense. Il percorso USB/Bluetooth sulla schermata PIN, il ripristino con regole HidHide preesistenti e il comportamento dei giochi dopo lo sblocco richiedono un collaudo su Windows e controller reali.

## Compilare dal sorgente

Serve il [SDK .NET 10](https://dotnet.microsoft.com/en-us/download/dotnet/10.0).

```powershell
dotnet build DSWinUnlock.slnx
dotnet run --project tests/DSWinUnlock.Tests
.\deploy\Build-Package.ps1
```

I test usano sostituti in memoria. Il servizio resta fermo se il pacchetto viene solo compilato o estratto.
