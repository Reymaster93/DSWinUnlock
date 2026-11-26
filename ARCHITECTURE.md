# Architettura

| Progetto | Responsabilità |
| --- | --- |
| PadSwitch.Core | Policy, orchestrazione, interfacce di sistema, clock monotono e notifiche |
| PadSwitch.Windows | Lettore WTS e adattatore per task, processi e HidHide |
| PadSwitch.App | Finestra WPF per diagnostica e comandi espliciti di attivazione, disattivazione e ripristino |
| PadSwitch.Manager | Worker Windows in Sessione 0 e diagnostica da terminale |
| PadSwitch.Tests | Runner di scenari deterministici con clock e sistema in memoria |

Il core usa un solo ciclo seriale. Ogni iterazione legge WTS e, se serve, osserva cloak e task prima di agire. Il secondo di attesa decorre dalla fine di ogni iterazione. Un errore invalida la modalità applicata e consente un nuovo tentativo al poll successivo. Durante lo sblocco, il controllo del processo è ripetuto a ogni tentativo finché può essere disattivato il cloak.

Il lettore Windows usa WTSGetActiveConsoleSessionId e WTSQuerySessionInformationW con WTSSessionInfoEx. Verifica dimensione, livello e identificatore del buffer prima di leggere i flag. L'adattatore mutante interpreta solo le due risposte attese da HidHide, usa il modulo ScheduledTasks per leggere e comandare l'attività esistente e rileva i soli processi DS4Windows in Sessione 0. I comandi esterni hanno un timeout di 15 secondi.

All'apertura la finestra esegue solo letture. I comandi di configurazione avviano lo script del pacchetto dopo la conferma e l'elevazione. PadSwitch.Manager usa un mutex per garantire un'unica istanza, registra gli eventi in un log con rotazione e rifiuta la modalità operativa fuori dalla Sessione 0. L'adattatore del worker verifica che il Manager PowerShell sia inattivo prima di riconciliare lo stato o comandare il task.

Lo script di attivazione copia il worker in una nuova cartella sotto Program Files e registra l'attività PadSwitch-Manager. Disabilita e attende l'arresto del Manager PowerShell prima dell'avvio del nuovo task. Per la disattivazione lo script ferma PadSwitch, attende che DS4Windows termini in Sessione 0 e disattiva il filtro. Il rollback ferma e rimuove la nuova attività e avvia di nuovo quella precedente. Il riferimento locale è il Manager.ps1 dell'installazione DS4Windows-Switch.

Riferimento per i flag WTS. [Microsoft Learn](https://learn.microsoft.com/en-us/windows/win32/api/wtsapi32/ns-wtsapi32-wtsinfoex_level1_w)
