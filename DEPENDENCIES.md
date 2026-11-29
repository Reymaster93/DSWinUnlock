# Provenienza e licenze

| Componente | Origine e stato |
| --- | --- |
| Microsoft.NETCore.App.Runtime.win-x64, Microsoft.NETCore.App.Host.win-x64 e Microsoft.WindowsDesktop.App.Runtime.win-x64 10.0.15 | Runtime, app host e WPF Microsoft MIT. [Sorgente della build Microsoft](https://github.com/dotnet/dotnet/tree/8e0f8ed2312954727f8919d7d1c2f78b483b4ee7) |
| System.ServiceProcess.ServiceController 10.0.15 | Pacchetto Microsoft MIT usato per ospitare e controllare il servizio. [Pacchetto](https://www.nuget.org/packages/System.ServiceProcess.ServiceController/10.0.15) |
| System.Diagnostics.EventLog 10.0.15 | Dipendenza transitiva Microsoft MIT del pacchetto del servizio. [Pacchetto](https://www.nuget.org/packages/System.Diagnostics.EventLog/10.0.15) |

Le release dalla v1.0.0 alla v1.2.0 sono compilate con il SDK .NET 10.0.404. Lo ZIP delle prime due release e l’installer EXE della v1.2.0 contengono le licenze MIT e gli avvisi copiati dai pacchetti Microsoft usati per la build. La licenza e gli avvisi di AppHost 10.0.15 coincidono con quelli del runtime .NET 10.0.15. Il setup li conserva con i binari installati. Il catalogo `Lab.Dependencies.psd1` identifica le versioni, le origini e le impronte dei download per il motore, i driver e i relativi prerequisiti. [Pacchetto AppHost](https://www.nuget.org/packages/Microsoft.NETCore.App.Host.win-x64/10.0.15)

L’installer della v1.2.0 è compilato con Inno Setup 6.5.4. L’EXE incorpora il motore di installazione di Jordan Russell e Martijn Laan con i suoi avvisi di copyright e include il testo completo della licenza in `InnoSetup.LICENSE.txt`. Il setup copia il file in Programmi insieme agli altri avvisi. [Release Inno Setup 6.5.4](https://github.com/jrsoftware/issrc/releases/tag/is-6_5_4) · [Licenza](https://github.com/jrsoftware/issrc/blob/is-6_5_4/license.txt)

## Dipendenze del controller

Verifica statica del 26 novembre 2026 su asset scaricati dalle release dei rispettivi manutentori. Windows ha verificato la firma Authenticode dei due **installer** Nefarius, entrambi firmati da Nefarius Software Solutions e con marca temporale DigiCert. La firma degli installer non sostituisce la verifica dei cataloghi driver e il collaudo del caricamento su Windows 11. Per i due ZIP, la colonna firma si riferisce a `DS4Windows.exe` estratto.

| Componente e versione | Firma osservata | Licenza del sorgente | Fonte |
| --- | --- | --- | --- |
| DS4Windows 3.9.9 x64, fork schmaldeo | Eseguibile senza firma | GPL-3.0 | [Release](https://github.com/schmaldeo/DS4Windows/releases/tag/v3.9.9) · [Sorgente e licenza](https://github.com/schmaldeo/DS4Windows/blob/722c561c3d7aa65dcf063e716c04ca69e4ca33bd/COPYING) |
| DS4Windows 4.0.2.3 x64, fork hbashton | Eseguibile senza firma | GPL-3.0 | [Release](https://github.com/hbashton/DS4Windows/releases/tag/v4.0.2.3) · [Sorgente e licenza](https://github.com/hbashton/DS4Windows/blob/ba4bdcb79e4f009c8850d2b99c976b20ae1b34e9/COPYING) |
| HidHide 1.5.230 x64, tag v1.5.230.0 | Installer valido | MIT | [Release](https://github.com/nefarius/HidHide/releases/tag/v1.5.230.0) · [Licenza](https://github.com/nefarius/HidHide/blob/722d997ce75db58f5aa36e40ca920f99022c020a/LICENSE) |
| ViGEmBus Setup 1.22.0 | Installer valido | BSD-3-Clause | [Release](https://github.com/nefarius/ViGEmBus/releases/tag/v1.22.0) · [Licenza](https://github.com/nefarius/ViGEmBus/blob/d986e1d93708ec9b11049542fa6027272cce716c/LICENSE) |

Impronte SHA-256 degli asset integrali. L'impronta di DS4Windows 3.9.9 coincide con il [manifest Scoop](https://github.com/ScoopInstaller/Extras/blob/b72d65c7096f7f5fb0ff6fbe0267b64953d260d9/bucket/ds4windows.json). Quella di 4.0.2.3 coincide con il digest della [release API](https://api.github.com/repos/hbashton/DS4Windows/releases/tags/v4.0.2.3). Gli altri due valori sono calcolati sugli installer firmati e identificano i file esaminati.

```text
70c4fe79ef63c039e603e298f73dc41a971a9884348288c8a7eb9dc739c4cb9f  DS4Windows_3.9.9_x64.zip
c78c1b2a6aa83e55e3ca16cc49a30c259b5c0e19dc20e616b3d775f1e69329bc  DS4Windows_4.0.2.3_x64.zip
f4bbbcb82e6258641b887c74bc81c4c5f66e4aa811808dfc304347687b7605f6  HidHide_1.5.230_x64.exe
89220a7865076b342892f98865f3499fb7c4cfd673159e89d352c360fd014c6a  ViGEmBus_1.22.0_x64_x86_arm64.exe
```

### Decisione

- **Riferimento di laboratorio** — DS4Windows 3.9.9 x64, HidHide 1.5.230 x64 e ViGEmBus 1.22.0. Il sorgente 3.9.9 dichiara il supporto a DualSense e usa ViGEm. All'avvio cerca la configurazione e può mostrare una finestra se manca o è ambigua. Il pacchetto di prova dovrà quindi predisporre e verificare il profilo dedicato prima dell'avvio in Sessione 0. La release Ryochan7 3.3.3 ha restituito HTTP 404 dall'API e resta esclusa dalla selezione. [Rilevamento dei controller in 3.9.9](https://github.com/schmaldeo/DS4Windows/blob/722c561c3d7aa65dcf063e716c04ca69e4ca33bd/DS4Windows/DS4Library/DS4Devices.cs) · [Avvio in 3.9.9](https://github.com/schmaldeo/DS4Windows/blob/722c561c3d7aa65dcf063e716c04ca69e4ca33bd/DS4Windows/App.xaml.cs)
- **Perimetro delle release dalla v1.0.0 alla v1.2.0** — Il setup scarica la combinazione di riferimento dalle fonti originali. Entrambi i motori esaminati richiedono il Desktop Runtime .NET 8 in base ai file `runtimeconfig.json` e documentano il redistribuibile Visual C++ 2015–2022. Il supporto Microsoft per .NET 8 è terminato il 10 novembre 2026. Il fork schmaldeo è archiviato e ViGEmBus è a fine vita. Il setup ViGEmBus 1.22.0 rimuove l’updater e segnala un problema con l’aggiornamento sul posto. La migrazione a un motore con runtime supportato e a un backend Xbox mantenibile resta aperta. [Ciclo di supporto .NET](https://dotnet.microsoft.com/en-us/platform/support/policy/dotnet-core) · [Requisiti DS4Windows 3.9.9](https://github.com/schmaldeo/DS4Windows/blob/722c561c3d7aa65dcf063e716c04ca69e4ca33bd/README.md) · [Fine del supporto ViGEmBus](https://docs.nefarius.at/projects/ViGEm/End-of-Life/)
- **Alternativa da rivalutare** — Il tag hbashton `VIIPERRC4.6.7` è marcato prerelease, usa VIIPER e il suo progetto sorgente dichiara ancora .NET 8. La firma Git del commit e il digest pubblicato del pacchetto non attestano la firma Windows dei binari. Il pacchetto VIIPER non è stato eseguito né verificato a livello binario in questa fase. [Prerelease](https://github.com/hbashton/DS4Windows/releases/tag/VIIPERRC4.6.7) · [Target del progetto](https://github.com/hbashton/DS4Windows/blob/VIIPERRC4.6.7/DS4Windows/DS4WinWPF.csproj)

### Verifiche ancora aperte

- Su Windows 11 x64 di prova, verificare i cataloghi dei driver, il caricamento con le normali protezioni Windows, lo startup in Sessione 0 prima del primo accesso e il ripristino dopo lo stop.
- Provare DualShock 4 e DualSense via USB e Bluetooth. Per ciascuno verificare input singolo sul tastierino e ritorno del controller fisico dopo lo sblocco. Verificare anche che l'Xbox virtuale sia quello creato dall'istanza dedicata.
- Ripetere con DS4Windows e regole HidHide preesistenti. L'installazione deve conservare profili, dispositivi, autorizzazioni e driver condivisi. Le note di HidHide 1.5.230 segnalano la necessità di disinstallare la versione precedente e riavviare durante l'aggiornamento. [Note di rilascio HidHide](https://github.com/nefarius/HidHide/releases/tag/v1.5.230.0)

Il pacchetto di rilascio redistribuisce DSWinUnlock e i componenti Microsoft elencati sopra. L’installer EXE include anche il motore Inno Setup. Per DS4Windows, HidHide e ViGEmBus il setup usa i file offerti dai rispettivi progetti e le versioni del catalogo. [GPL versione 3](https://www.gnu.org/licenses/gpl-3.0.html)

### Prerequisiti Microsoft del setup da laboratorio

Il catalogo di laboratorio include il Desktop Runtime .NET 8.0.34 x64 e Visual C++ Redistributable 14.50.35719.0 x64. Sul PC usato per la verifica, entrambe le firme Microsoft risultano valide. Il runtime .NET 8 resta circoscritto al collaudo del motore esistente. Il setup scarica i file dai link ufficiali e verifica le impronte nel catalogo locale prima di utilizzarli. Il pacchetto DSWinUnlock non ridistribuisce questi installer. [Metadati ufficiali .NET 8](https://dotnetcli.blob.core.windows.net/dotnet/release-metadata/8.0/releases.json) · [Redistribuibile Visual C++](https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist)

Il numero del setup può differire dalla versione del driver. Per HidHide, l'INF x64 al tag 1.5.230.0 dichiara 1.4.181.0. Il setup ViGEmBus 1.22.0 conserva il driver della release 1.21.442. Il confronto esatto sul PC di prova resta parte del collaudo. [INF HidHide](https://github.com/nefarius/HidHide/blob/v1.5.230.0/drivers/x64/HidHide/HidHide.inf) · [Note ViGEmBus 1.22.0](https://github.com/nefarius/ViGEmBus/releases/tag/v1.22.0)
