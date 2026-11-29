# Architettura

| Progetto | Responsabilità |
| --- | --- |
| DSWinUnlock.Core | Decisione in base allo stato della console e regole di proprietà delle modifiche HidHide |
| DSWinUnlock.Windows | Lettura WTS e controllo del servizio tramite le API del Gestore servizi di Windows |
| DSWinUnlock.App | Stato del servizio e comandi Attiva e Disattiva. Il pacchetto ZIP offre anche Installa e Disinstalla. |
| DSWinUnlock.Manager | Eseguibile DSWinUnlock.Service, orchestrazione in Sessione 0 e adattatori per DS4Windows e HidHide |
| DSWinUnlock.Tests | Scenari con controller, sessione e clock in memoria |

L’installer Inno Setup richiama lo script PowerShell che prepara i prerequisiti, copia l’app in Programmi e registra il servizio disabilitato. Inno Setup aggiunge i collegamenti e la voce in **App installate**, che richiama lo stesso script per la rimozione.

L'interfaccia legge lo stato e il tipo di avvio dal Gestore servizi. Il cambio avviene tramite la stessa applicazione avviata con elevazione, solo dopo la scelta dell'utente. Il tipo di avvio in Windows rende persistente la scelta. L'arresto del servizio prova a rimuovere l'emulazione e ripristinare la visibilità prima di confermare la disattivazione.

Il servizio legge la console fisica ogni secondo con WTS. Lo stato di accesso senza utente e quello bloccato richiedono la modalità PIN. Lo sblocco e lo stato WTS incerto richiedono il ripristino. A stato invariato, il servizio ricontrolla ogni cinque secondi. Il percorso prima del primo accesso va verificato su Windows pulito. [API WTS](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-wtsgetactiveconsolesessionid)

L'adattatore cerca un singolo pad Sony supportato e avvia solo l'istanza DS4Windows dedicata in Program Files. Se trova un'altra istanza in esecuzione o più di un pad compatibile segnala il conflitto. La presenza di un nuovo slot Xbox è una verifica preliminare. Rimane da convalidare l'associazione all'istanza dedicata e l'input nella schermata PIN.

Il servizio registra su disco le proprie modifiche prima di cambiare HidHide. Il ripristino rimuove soltanto la voce dispositivo e l'eventuale autorizzazione introdotte da DSWinUnlock. Il filtro globale viene riportato a spento solo se era stato acceso da DSWinUnlock e nessuna regola di un altro dispositivo dipende da quel filtro. Le liste preesistenti in conflitto impediscono l'attivazione. [Comandi e portata delle regole HidHide](https://docs.nefarius.at/projects/HidHide/CLI-Usage/)
