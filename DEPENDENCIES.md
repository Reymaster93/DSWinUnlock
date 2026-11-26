# Provenienza e licenze

| Componente | Origine verificata e stato |
| --- | --- |
| .NET 10 | SDK e runtime Microsoft. Microsoft documenta .NET come open source con licenze MIT e Apache 2.0 a seconda del materiale. [Provenienza](https://dotnet.microsoft.com/en-us/platform/open-source) |
| WPF | Sorgente .NET Foundation su GitHub, licenza MIT. [Licenza](https://github.com/dotnet/wpf/blob/main/LICENSE.TXT) |
| HidHide | Repository ufficiale Nefarius, licenza MIT del sorgente. L'adattatore usa la CLI già installata. [Licenza](https://github.com/nefarius/HidHide/blob/master/LICENSE) |
| DS4Windows | L'adattatore usa l'attività già esistente. Il fork upstream Nefarius documenta GPL-3.0. Identità, fork, versione e provenienza del binario installato restano da verificare. [Repository Nefarius](https://github.com/nefarius/DS4Windows-schmaldeo) |
| API WTS e ScheduledTasks | Componenti forniti da Windows, invocati localmente. [API WTS](https://learn.microsoft.com/en-us/windows/win32/api/wtsapi32/nf-wtsapi32-wtsquerysessioninformationw) · [ScheduledTasks](https://learn.microsoft.com/en-us/powershell/module/scheduledtasks/) |

Il repository contiene il sorgente di PadSwitch e non dichiara pacchetti NuGet di terzi. Per eventuali artefatti redistribuiti, verificare release, hash e firma dove disponibili, licenze applicabili al binario e agli eventuali componenti inclusi, nonché avvisi e obblighi di disponibilità del sorgente. La licenza del repository a monte da sola non stabilisce la provenienza dell'installazione locale.

Il pacchetto Windows x64 viene compilato con l'SDK ufficiale Microsoft e include i runtime Microsoft.NETCore.App e Microsoft.WindowsDesktop.App ripristinati con l'SDK. Il pacchetto include gli avvisi di licenza Microsoft e non contiene DS4Windows, HidHide o driver.
