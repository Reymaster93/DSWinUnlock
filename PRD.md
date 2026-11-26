# Requisiti di prodotto

PadSwitch deve consentire di usare un controller compatibile come Xbox virtuale nella schermata di blocco e come PlayStation nativo dopo lo sblocco. Il punto di partenza è il comportamento osservato con il Manager PowerShell esistente.

## M1 · Manager testabile

- Leggere la sessione console attiva ogni secondo nel contesto operativo previsto, la Sessione 0.
- Applicare immediatamente la modalità quando cambia e riconciliare task e cloak dopo dieci secondi dall'ultimo controllo riuscito.
- Per LOCKED e UNKNOWN, attivare il cloak prima di richiedere l'avvio del task DS4Windows-Startup.
- Per UNLOCKED, richiedere lo stop del task e mantenere il cloak finché esiste un processo DS4Windows in Sessione 0. Disattivare il cloak solo dopo la sua uscita.
- Ritentare dopo gli errori e riferire cambi di stato, errori distinti e recupero.
- Eseguire i casi di accettazione con clock e sistema simulati. La finestra WPF espone solo la diagnostica WTS.

## Evidenze dal sistema esistente

- Il trigger Logon parte troppo presto. Usando solo Unlock si perdono alcuni accessi. Il polling WTS copre entrambi i casi.
- Steam.exe è già autorizzato in HidHide per evitare il mancato rilevamento dopo lo sblocco.
- USB, Bluetooth, sospensione e riavvio sono stati provati sulla soluzione PowerShell. Il Bluetooth intermittente è tornato a funzionare dopo ricarica e riconnessione. La causa resta da accertare.
- Il collaudo storico non attesta la compatibilità del porting C# con hardware reale.
