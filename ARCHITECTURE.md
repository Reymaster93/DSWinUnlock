# Architettura

| Progetto | Responsabilità |
| --- | --- |
| PadSwitch.Core | Policy, orchestrazione, interfacce di sistema, clock monotono e notifiche |
| PadSwitch.Windows | Lettore WTS e adattatore per task, processi e HidHide |
| PadSwitch.App | Finestra WPF per leggere lo stato console |
| PadSwitch.Tests | Runner di scenari deterministici con clock e sistema in memoria |

Il core usa un solo ciclo seriale. Ogni iterazione legge WTS e, se serve, osserva cloak e task prima di agire. Il secondo di attesa decorre dalla fine di ogni iterazione. Un errore invalida la modalità applicata e consente un nuovo tentativo al poll successivo. Durante lo sblocco, il controllo del processo è ripetuto a ogni tentativo finché può essere disattivato il cloak.

Il lettore Windows usa WTSGetActiveConsoleSessionId e WTSQuerySessionInformationW con WTSSessionInfoEx. Verifica dimensione, livello e identificatore del buffer prima di leggere i flag. L'adattatore mutante interpreta solo le due risposte attese da HidHide, usa il modulo ScheduledTasks per leggere e comandare l'attività esistente e rileva i soli processi DS4Windows in Sessione 0. I comandi esterni hanno un timeout di 15 secondi.

La finestra istanzia esclusivamente il lettore WTS. Il futuro host in Sessione 0 dovrà collegare l'adattatore mutante, garantire un'unica istanza e aggiungere persistenza e rotazione dei log. In M1 il core emette eventi consumabili dal chiamante e riproduce il comportamento operativo del Manager senza un host attivo. Il riferimento locale è il Manager.ps1 dell'installazione DS4Windows-Switch, consultato in sola lettura.

Riferimento per i flag WTS. [Microsoft Learn](https://learn.microsoft.com/en-us/windows/win32/api/wtsapi32/ns-wtsapi32-wtsinfoex_level1_w)
