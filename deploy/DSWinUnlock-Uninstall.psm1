#Requires -Version 5.1
Set-StrictMode -Version Latest

function Assert-InstallTree([IO.FileSystemInfo]$Item) {
    if ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Collegamento non consentito nella cartella di installazione: $($Item.FullName)."
    }
    if ($Item.PSIsContainer) {
        foreach ($child in Get-ChildItem -LiteralPath $Item.FullName -Force) {
            Assert-InstallTree $child
        }
    }
}

function Get-DSWinUnlockService {
    Get-CimInstance -ClassName Win32_Service -Filter "Name='DSWinUnlock'"
}

function Stop-DSWinUnlockService {
    $controller = Get-Service -Name 'DSWinUnlock'
    try {
        Set-Service -Name 'DSWinUnlock' -StartupType Disabled
        $timeout = [TimeSpan]::FromSeconds(45)
        if ($controller.Status -eq 'StartPending') {
            $controller.WaitForStatus('Running', $timeout)
        }
        $controller.Refresh()
        if ($controller.Status -notin 'Stopped', 'StopPending') {
            $sc = Join-Path ([Environment]::SystemDirectory) 'sc.exe'
            $output = & $sc stop DSWinUnlock
            if ($LASTEXITCODE -notin 0, 1062) { throw ($output -join [Environment]::NewLine) }
        }
        $controller.WaitForStatus('Stopped', $timeout)
    }
    finally { $controller.Dispose() }
}

function Remove-DSWinUnlockService {
    $sc = Join-Path ([Environment]::SystemDirectory) 'sc.exe'
    $output = & $sc delete DSWinUnlock
    if ($LASTEXITCODE -notin 0, 1060, 1072) { throw ($output -join [Environment]::NewLine) }

    # SCM defers deletion while other programs hold a service handle.
    $deadline = [Diagnostics.Stopwatch]::StartNew()
    while (Get-DSWinUnlockService) {
        if ($deadline.Elapsed.TotalSeconds -ge 5) { return $false }
        Start-Sleep -Milliseconds 250
    }
    $true
}

function Get-RunningImagePath([Diagnostics.Process]$Process) {
    try {
        if (!$Process.HasExited) { $Process.MainModule.FileName }
    }
    catch [InvalidOperationException] {
        if (!$Process.HasExited) { throw }
    }
    catch [ComponentModel.Win32Exception] {
        if (!$Process.HasExited) { throw }
    }
}

function Wait-ForInstalledApp([int]$ProcessId, [string]$Executable) {
    if ($ProcessId) {
        try { $app = [Diagnostics.Process]::GetProcessById($ProcessId) }
        catch [ArgumentException] { $app = $null }
        if ($app) {
            try {
                if ((Get-RunningImagePath $app) -ieq $Executable -and !$app.WaitForExit(30000)) {
                    throw 'Chiudi DSWinUnlock e riprova la disinstallazione.'
                }
            }
            finally { $app.Dispose() }
        }
    }
    foreach ($app in [Diagnostics.Process]::GetProcessesByName('DSWinUnlock')) {
        try {
            if ((Get-RunningImagePath $app) -ieq $Executable) {
                throw 'Chiudi le altre finestre di DSWinUnlock e riprova la disinstallazione.'
            }
        }
        finally { $app.Dispose() }
    }
}

function Restore-DSWinUnlockVisibility([string]$PackagePath) {
    $helper = Join-Path $PackagePath 'Service\DSWinUnlock.Service.exe'
    if (!(Test-Path -LiteralPath $helper -PathType Leaf)) {
        throw 'Eseguibile di ripristino mancante. Riprova dal pacchetto DSWinUnlock estratto.'
    }
    $result = Start-Process -FilePath $helper -ArgumentList '--restore-native' -NoNewWindow -PassThru -Wait
    if ($result.ExitCode -ne 0) {
        throw 'Ripristino del controller incompleto. Correggi il problema indicato e riprova la disinstallazione.'
    }
}

function Remove-DSWinUnlockFiles([string]$Destination, [string]$OwnerFile) {
    Assert-InstallTree (Get-Item -LiteralPath $Destination -Force)
    # Keep the app and setup available while removing the payload, in case a file is locked.
    $launchers = @('DSWinUnlock.exe', 'DSWinUnlock-Setup.ps1', 'DSWinUnlock-Uninstall.psm1')
    $children = Get-ChildItem -LiteralPath $Destination -Force |
        Where-Object { $_.FullName -ine $OwnerFile } |
        Sort-Object { [Array]::IndexOf($launchers, $_.Name) }
    foreach ($child in $children) { Remove-Item -LiteralPath $child.FullName -Recurse -Force }
    Remove-Item -LiteralPath $OwnerFile -Force
    [IO.Directory]::Delete($Destination)
}

function Remove-DSWinUnlockInstallation([string]$ProgramFiles, [string]$PackagePath, [int]$WaitForProcessId) {
    $destination = Join-Path $ProgramFiles 'DSWinUnlock'
    $executable = Join-Path $destination 'DSWinUnlock.exe'
    $serviceExe = Join-Path $destination 'Service\DSWinUnlock.Service.exe'
    $ownerFile = Join-Path $destination 'installation-owner.txt'
    $ownerText = 'DSWinUnlock'
    $directory = Get-Item -LiteralPath $destination -Force -ErrorAction SilentlyContinue
    $legacy = $false
    if ($directory) {
        Assert-InstallTree $directory
        if (Test-Path -LiteralPath $ownerFile) {
            if ([IO.File]::ReadAllText($ownerFile) -cne $ownerText) {
                throw "Il contrassegno di installazione di DSWinUnlock non e valido: $destination."
            }
        }
        elseif ((Test-Path -LiteralPath $executable -PathType Leaf) -and
            (Test-Path -LiteralPath $serviceExe -PathType Leaf)) {
            $legacy = Test-Path -LiteralPath (Join-Path $destination 'Engine\DS4Windows.exe') -PathType Leaf
        }
        else { throw "Impossibile verificare la cartella di installazione: $destination." }
        Wait-ForInstalledApp $WaitForProcessId $executable
    }

    $service = Get-DSWinUnlockService
    if ($service) {
        if ($service.PathName -ine ('"' + $serviceExe + '" --service')) {
            throw 'Il servizio DSWinUnlock usa un percorso diverso da quello registrato dal setup.'
        }
        if ($service.State -ne 'Stopped' -or $service.StartMode -ne 'Disabled') { Stop-DSWinUnlockService }
    }
    if ($directory -and ((Test-Path -LiteralPath $serviceExe -PathType Leaf) -or
        (Test-Path -LiteralPath (Join-Path $destination 'Service\visibility.json') -PathType Leaf))) {
        Restore-DSWinUnlockVisibility $PackagePath
    }
    if ($service -and !(Remove-DSWinUnlockService)) { return 3010 }

    $cache = Join-Path $ProgramFiles 'DSWinUnlock-LabCache'
    $preserved = $legacy
    if (Test-Path -LiteralPath $cache) {
        $labModule = Join-Path $PackagePath 'DSWinUnlock-Lab.psm1'
        if (!(Test-Path -LiteralPath $labModule -PathType Leaf)) {
            throw 'Apri il pacchetto DSWinUnlock con le dipendenze di installazione e riprova.'
        }
        Import-Module $labModule -ErrorAction Stop
        $result = Undo-LabPrerequisites -ProgramFiles $ProgramFiles
        if ($result.Reboot) { return 3010 }
        $preserved = $preserved -or $result.Preserved
    }

    if ($directory) {
        if (!(Test-Path -LiteralPath $ownerFile -PathType Leaf)) { [IO.File]::WriteAllText($ownerFile, $ownerText) }
        Remove-DSWinUnlockFiles $destination $ownerFile
    }
    if ($preserved) { return 2 }
    0
}

Export-ModuleMember -Function Remove-DSWinUnlockInstallation
