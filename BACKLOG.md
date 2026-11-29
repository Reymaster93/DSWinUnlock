# Backlog

## Servizio e interfaccia

- [x] Leggere lo stato reale del servizio e mostrare Attiva e Disattiva.
- [x] Rendere persistente la scelta tramite il tipo di avvio del servizio.
- [x] Implementare il registro di ripristino HidHide e la separazione dell'istanza DS4Windows.
- [ ] Collaudare i cambi di stato, lo stop e il recupero dopo crash su una macchina di prova.

## Installazione autonoma

- [x] Verificare staticamente provenienza, firme, impronte e licenze degli asset candidati e fissare le versioni di laboratorio. [Rapporto dipendenze](DEPENDENCIES.md)
- [ ] Qualificare una combinazione distribuibile con runtime supportato e backend mantenibile. Verificare firme dei driver, caricamento e input prima dell'accesso in laboratorio.
- [x] Preparare il setup di laboratorio, con profilo dedicato e ripresa rieseguibile dopo un riavvio.
- [x] Aggiungere il comando Installa all’eseguibile del pacchetto Windows e documentare la combinazione della v1.0.0.
- [ ] Collaudare il setup di laboratorio e adattarlo alle dipendenze approvate per la distribuzione.
- [x] Aggiungere la disinstallazione conservando i componenti preesistenti e quelli di origine incerta.
- [ ] Completare il flusso di aggiornamento.
- [ ] Collaudare su una macchina pulita e su una con DS4Windows e HidHide già in uso.

## Controller e accesso

- [ ] Verificare DualShock 4 e DualSense via USB e Bluetooth prima dell'accesso, dopo blocco e sospensione.
- [ ] Collegare con certezza l'output Xbox al processo dedicato e verificare input semplice sul tastierino.
- [ ] Verificare la visibilità del dispositivo in Steam e nei giochi dopo lo sblocco.
- [ ] Gestire più controller compatibili nello stesso momento.
