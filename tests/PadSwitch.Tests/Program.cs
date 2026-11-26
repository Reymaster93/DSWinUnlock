using PadSwitch.Core;

var tests = new (string Name, Func<Task> Run)[]
{
    ("Locked e Unknown attivano il cloak prima del task", LockedAndUnknown),
    ("Unlock attende il processo e riprova senza duplicare l'errore", UnlockWaits),
    ("Ricontrollo a 10 secondi e correzione della deriva", CorrectsDrift),
    ("Sblocco e nuovo blocco vengono applicati al poll successivo", Transitions),
    ("Cloak fallito impedisce l'avvio e il poll successivo riprova", CloakFailure),
    ("Stato già conforme non produce mutazioni", Idempotent),
    ("Un poll annullato non legge il sistema", Cancellation)
};

var failures = 0;
foreach (var (name, run) in tests)
{
    try
    {
        await run();
        Console.WriteLine($"PASS {name}");
    }
    catch (Exception error)
    {
        failures++;
        Console.Error.WriteLine($"FAIL {name}: {error}");
    }
}
Console.WriteLine($"{tests.Length - failures}/{tests.Length} superati");
return failures == 0 ? 0 : 1;

static async Task LockedAndUnknown()
{
    foreach (var state in new[] { SessionState.Locked, SessionState.Unknown })
    {
        var fixture = new Fixture { State = state };
        await fixture.Manager.PollAsync();
        fixture.Expect("get-cloak", "get-task", "cloak-on", "start");
    }
}

static async Task UnlockWaits()
{
    var fixture = new Fixture
    {
        State = SessionState.Unlocked, Cloaked = true, Running = true, SessionZero = true
    };
    await fixture.Manager.PollAsync();
    await fixture.Manager.PollAsync();
    fixture.Expect("get-cloak", "get-task", "stop", "process", "get-cloak", "get-task", "process");
    Check(fixture.Cloaked, "Cloak disabilitato prima della fine del processo.");
    Check(fixture.Events.Count(e => e.Kind == ManagerEventKind.Error) == 1, "Errore duplicato.");
    fixture.SessionZero = false;
    await fixture.Manager.PollAsync();
    fixture.Expect("get-cloak", "get-task", "process", "cloak-off");
    Check(fixture.Events.Any(e => e.Kind == ManagerEventKind.Recovered), "Recupero non registrato.");
}

static async Task CorrectsDrift()
{
    var fixture = new Fixture { Cloaked = true, Running = true };
    await fixture.Manager.PollAsync();
    fixture.Expect("get-cloak", "get-task");
    fixture.State = SessionState.Locked;
    fixture.Cloaked = false;
    fixture.Running = false;
    fixture.Clock.Advance(9);
    await fixture.Manager.PollAsync();
    fixture.Expect();
    Check(fixture.SessionReads == 2, "Il poll deve leggere sempre la sessione.");
    fixture.Clock.Advance(1);
    await fixture.Manager.PollAsync();
    fixture.Expect("get-cloak", "get-task", "cloak-on", "start");
}

static async Task Transitions()
{
    var fixture = new Fixture { State = SessionState.Locked };
    await fixture.Manager.PollAsync();
    fixture.Expect("get-cloak", "get-task", "cloak-on", "start");
    fixture.State = SessionState.Unlocked;
    await fixture.Manager.PollAsync();
    fixture.Expect("get-cloak", "get-task", "stop", "process", "cloak-off");
    fixture.State = SessionState.Locked;
    await fixture.Manager.PollAsync();
    fixture.Expect("get-cloak", "get-task", "cloak-on", "start");
}

static async Task CloakFailure()
{
    var fixture = new Fixture { FailCloak = true };
    await fixture.Manager.PollAsync();
    fixture.Expect("get-cloak", "get-task", "cloak-on");
    fixture.FailCloak = false;
    await fixture.Manager.PollAsync();
    fixture.Expect("get-cloak", "get-task", "cloak-on", "start");
}

static async Task Idempotent()
{
    var fixture = new Fixture { State = SessionState.Unlocked };
    await fixture.Manager.PollAsync();
    fixture.Expect("get-cloak", "get-task", "process");
    fixture.Clock.Advance(10);
    await fixture.Manager.PollAsync();
    fixture.Expect("get-cloak", "get-task", "process");
}

static async Task Cancellation()
{
    var fixture = new Fixture();
    try
    {
        await fixture.Manager.PollAsync(new CancellationToken(canceled: true));
        throw new Exception("L'annullamento deve interrompere il poll.");
    }
    catch (OperationCanceledException)
    {
        Check(fixture.SessionReads == 0, "La sessione è stata letta dopo l'annullamento.");
        fixture.Expect();
    }
}

static void Check(bool condition, string message)
{
    if (!condition)
        throw new InvalidOperationException(message);
}

sealed class Fixture : ISessionReader, IControllerSystem
{
    private readonly List<string> calls = [];
    public List<ManagerEvent> Events { get; } = [];
    public ManualClock Clock { get; } = new();
    public ControllerManager Manager { get; }
    public SessionState State { get; set; }
    public int SessionReads { get; private set; }
    public bool Cloaked { get; set; }
    public bool Running { get; set; }
    public bool SessionZero { get; set; }
    public bool FailCloak { get; set; }

    public Fixture() => Manager = new(this, this, Clock, Events.Add);

    public SessionState Read()
    {
        SessionReads++;
        return State;
    }

    public Task<bool> ReadCloakAsync(CancellationToken token)
    {
        calls.Add("get-cloak");
        return Task.FromResult(Cloaked);
    }

    public Task<bool> IsTaskRunningAsync(CancellationToken token)
    {
        calls.Add("get-task");
        return Task.FromResult(Running);
    }

    public Task SetCloakAsync(bool enabled, CancellationToken token)
    {
        calls.Add(enabled ? "cloak-on" : "cloak-off");
        if (FailCloak)
            throw new InvalidOperationException("HidHide non disponibile.");
        Cloaked = enabled;
        return Task.CompletedTask;
    }

    public Task StartTaskAsync(CancellationToken token)
    {
        calls.Add("start");
        Running = true;
        return Task.CompletedTask;
    }

    public Task StopTaskAsync(CancellationToken token)
    {
        calls.Add("stop");
        Running = false;
        return Task.CompletedTask;
    }

    public bool HasSessionZeroProcess()
    {
        calls.Add("process");
        return SessionZero;
    }

    public void Expect(params string[] expected)
    {
        if (!calls.SequenceEqual(expected))
            throw new InvalidOperationException(
                $"Atteso [{string.Join(", ", expected)}], ottenuto [{string.Join(", ", calls)}].");
        calls.Clear();
    }
}

sealed class ManualClock : TimeProvider
{
    private long seconds;
    public override long TimestampFrequency => 1;
    public override long GetTimestamp() => seconds;
    public void Advance(long elapsedSeconds) => seconds += elapsedSeconds;
}
