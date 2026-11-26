# Istruzioni per DSWinUnlock

- Mantieni DSWinUnlock.Core indipendente da Windows e da WPF. Usa sostituti in memoria per verificare gli effetti di sistema.
- Verifica con `dotnet build DSWinUnlock.slnx` e `dotnet run --project tests/DSWinUnlock.Tests`.
- Tratta l'installazione operativa DS4Windows, task, HidHide, driver e backup come risorse in sola lettura. Chiedi autorizzazione esplicita prima di attivare integrazioni, modificare configurazioni, installare driver o pubblicare.
- Prima di redistribuire, identifica versione e origine di ogni componente, verifica la licenza della release specifica e documenta gli avvisi richiesti. Evita di includere binari, configurazioni, log o backup locali nel repository.
