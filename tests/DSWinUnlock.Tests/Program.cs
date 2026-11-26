using DSWinUnlock.Core;

var tests = new (string Name, Func<Task> Run)[]
{
    ("Blocco e accesso prima del login attivano il PIN", LoginStates),
    ("Sblocco ripristina subito la modalità nativa", Unlock),
    ("Stato Windows incerto ripristina la modalità nativa", Unknown),
    ("Hotplug ricontrollato dopo cinque secondi", Refresh),
    ("Conflitto riportato e ritentato", Retry),
    ("Filtro già attivo preservato", ExistingFilter),
    ("Regole di altri dispositivi preservate", ForeignRules),
    ("Filtro invertito o pad già nascosto bloccano l'attivazione", ConflictingRules)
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

static async Task LoginStates()
{
    foreach (var state in new[] { SessionState.SignIn, SessionState.Locked })
    {
        var fixture = new Fixture { Session = state };
        Check((await fixture.Next()).Contains("pronto") && fixture.PinCalls == 1);
    }
}

static async Task Unlock()
{
    var fixture = new Fixture { Session = SessionState.Locked };
    await fixture.Next();
    fixture.Session = SessionState.Unlocked;
    Check((await fixture.Next()).Contains("nativa") && fixture.NativeCalls == 1);
}

static async Task Unknown()
{
    var fixture = new Fixture { Session = SessionState.Unknown };
    Check((await fixture.Next()).Contains("console") && fixture.PinCalls == 0 && fixture.NativeCalls == 1);
}

static async Task Refresh()
{
    var fixture = new Fixture { Session = SessionState.SignIn, Present = false };
    Check((await fixture.Next()).Contains("attesa"));
    fixture.Present = true;
    fixture.Clock.Advance(4);
    Check((await fixture.Next()).Contains("attesa") && fixture.PinCalls == 1);
    fixture.Clock.Advance(1);
    Check((await fixture.Next()).Contains("pronto") && fixture.PinCalls == 2);
}

static async Task Retry()
{
    var fixture = new Fixture { Session = SessionState.Locked, Fail = true };
    Check(await fixture.Next() == "Conflitto");
    fixture.Fail = false;
    fixture.Clock.Advance(5);
    Check((await fixture.Next()).Contains("pronto"));
}

static Task ExistingFilter()
{
    var lease = VisibilityLease.Acquire("sony", true, false, Devices("terzi"), true);
    Check(!lease.EnableCloak && !lease.RegisterEngine);
    return Task.CompletedTask;
}

static Task ForeignRules()
{
    var lease = VisibilityLease.Acquire("sony", false, false, Devices(), false);
    Check(lease.CanRestoreGlobalCloak(Devices("SONY")));
    Check(!lease.CanRestoreGlobalCloak(Devices("sony", "terzi")));
    ExpectConflict(() => VisibilityLease.Acquire("sony", false, false, Devices("terzi"), false));
    return Task.CompletedTask;
}

static Task ConflictingRules()
{
    ExpectConflict(() => VisibilityLease.Acquire("sony", true, true, Devices(), false));
    ExpectConflict(() => VisibilityLease.Acquire("sony", true, false, Devices("SONY"), false));
    return Task.CompletedTask;
}

static HashSet<string> Devices(params string[] values) => new(values, StringComparer.OrdinalIgnoreCase);

static void Check(bool result)
{
    if (!result)
        throw new InvalidOperationException("Risultato inatteso.");
}

static void ExpectConflict(Action action)
{
    try { action(); }
    catch (InvalidOperationException) { return; }
    throw new InvalidOperationException("Conflitto non rilevato.");
}

sealed class Fixture : ISessionReader, IManagedController
{
    private readonly ControllerManager manager;
    public ManualClock Clock { get; } = new();
    public SessionState Session { get; set; }
    public bool Present { get; set; } = true;
    public bool Fail { get; set; }
    public int PinCalls { get; private set; }
    public int NativeCalls { get; private set; }

    public Fixture() => manager = new(this, this, Clock);
    public SessionState Read() => Session;
    public Task<string> Next() => manager.ReconcileAsync(CancellationToken.None);

    public Task<bool> EnterPinModeAsync(CancellationToken token)
    {
        PinCalls++;
        if (Fail)
            throw new InvalidOperationException("Conflitto");
        return Task.FromResult(Present);
    }

    public Task RestoreNativeAsync(CancellationToken token)
    {
        NativeCalls++;
        return Task.CompletedTask;
    }
}

sealed class ManualClock : TimeProvider
{
    private long seconds;
    public override long TimestampFrequency => 1;
    public override long GetTimestamp() => seconds;
    public void Advance(long elapsedSeconds) => seconds += elapsedSeconds;
}
