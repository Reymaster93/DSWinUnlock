# Provenienza e licenze

| Componente | Origine e stato |
| --- | --- |
| .NET 10 e WPF | Runtime Microsoft. WPF è MIT. [Sorgente WPF](https://github.com/dotnet/wpf) |
| System.ServiceProcess.ServiceController 10.0.15 | Pacchetto Microsoft MIT usato per ospitare e controllare il servizio. [Pacchetto](https://www.nuget.org/packages/System.ServiceProcess.ServiceController/10.0.15) |
| System.Diagnostics.EventLog 10.0.15 | Dipendenza transitiva Microsoft MIT del pacchetto del servizio. [Pacchetto](https://www.nuget.org/packages/System.Diagnostics.EventLog/10.0.15) |
| HidHide | CLI ufficiale Nefarius. Il sorgente della release v1.5.230.0 documenta i comandi usati dall'adattatore. [Release e codice](https://github.com/nefarius/HidHide/tree/v1.5.230.0) |
| DS4Windows | Istanza dedicata a DSWinUnlock. La release, la provenienza del binario e la configurazione per la Sessione 0 devono essere qualificate prima di distribuirla. [Licenza GPL-3.0 del fork di riferimento](https://github.com/nefarius/DS4Windows-schmaldeo) |
| Driver Xbox virtuale | La configurazione di riferimento usa ViGEmBus, ritirato a monte. Il backend per una nuova installazione resta da qualificare. [Fine del supporto](https://docs.nefarius.at/projects/ViGEm/End-of-Life/) |

Il pacchetto di sviluppo include solo codice DSWinUnlock, componenti Microsoft e i relativi avvisi. Prima di distribuire dipendenze aggiuntive, verificare release esatta, hash, firma, licenza e obblighi di redistribuzione.
