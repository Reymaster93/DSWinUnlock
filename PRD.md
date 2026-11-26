# Requisiti di prodotto

DSWinUnlock porta su un PC pulito il flusso di accesso con controller compatibile e ritorno al controller nativo dopo lo sblocco. La configurazione DS4Windows-Switch già collaudata è un riferimento in sola lettura.

## Flusso utente

- Installare DSWinUnlock, collegare con USB o abbinare a Windows un controller e scegliere **Attiva**.
- Riavviare o bloccare Windows. Il controller presenta l'output Xbox virtuale al tastierino PIN.
- Dopo lo sblocco il controller fisico torna disponibile secondo le regole dell'utente.
- Aprire la finestra per leggere lo stato effettivo del servizio. Usare **Attiva** o **Disattiva** per cambiarlo. La scelta persiste dopo il riavvio.

## Compatibilità e recupero

- Prima matrice di collaudo su Windows 11 x64 con DualShock 4 USB e Bluetooth e DualSense USB e Bluetooth.
- Conservare profili, attività, driver e impostazioni di controller appartenenti ad altre applicazioni. Segnalare conflitti senza interrompere processi altrui.
- Gestire installazione interrotta, riavvio richiesto, controller assente, riconnessione, blocco e sblocco ravvicinati e ripristino dopo crash.
- Distinguere servizio attivo da controller pronto per il tastierino. Windows gestisce il PIN.
