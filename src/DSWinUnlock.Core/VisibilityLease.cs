namespace DSWinUnlock.Core;

public sealed record VisibilityLease(string Device, bool EnableCloak, bool RegisterEngine, bool HideDevice = true)
{
    public static VisibilityLease Acquire(string device, bool cloak, bool inverse,
        IReadOnlySet<string> hidden, bool engineRegistered)
    {
        if (inverse || (!cloak && hidden.Count > 0) || hidden.Contains(device))
            throw new InvalidOperationException("Le regole HidHide esistenti sono in conflitto con DSWinUnlock.");

        return new(device, !cloak, !engineRegistered);
    }

    public bool CanRestoreGlobalCloak(IReadOnlySet<string> hidden) =>
        EnableCloak && hidden.All(value => StringComparer.OrdinalIgnoreCase.Equals(value, Device));
}
