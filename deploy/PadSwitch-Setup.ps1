#Requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('Status', 'Activate', 'Deactivate', 'Rollback')]
    [string]$Mode = 'Status',
    [switch]$ShowErrors
)

$ErrorActionPreference = 'Stop'
$taskPath = '\'
$oldTaskName = 'DS4Windows-Manager'
$newTaskName = 'PadSwitch-Manager'
$startupTaskName = 'DS4Windows-Startup'
$programFiles = [Environment]::GetFolderPath([Environment+SpecialFolder]::ProgramFiles)
$installPathPattern = '^' + [regex]::Escape($programFiles.TrimEnd('\')) +
    '\\PadSwitch-Manager-[a-f0-9]{32}\\PadSwitch\.Manager\.exe$'

function Find-Task([string]$Name) {
    Get-ScheduledTask -TaskPath $taskPath | Where-Object TaskName -eq $Name
}

function Require-Task([string]$Name) {
    $task = Find-Task $Name
    if (!$task) { throw "Attivita richiesta assente: $Name" }
    $task
}

function Assert-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Apri PowerShell a 64 bit come amministratore.'
    }
    if (![Environment]::Is64BitProcess) { throw 'Apri PowerShell a 64 bit.' }
}

function Wait-Stopped([string]$Name) {
    $deadline = [Diagnostics.Stopwatch]::StartNew()
    do {
        $state = (Require-Task $Name).State
        $running = if ($Name -eq $newTaskName) {
            Get-Process -Name 'PadSwitch.Manager' -ErrorAction SilentlyContinue | Where-Object SessionId -eq 0
        } else {
            Get-CimInstance Win32_Process -Filter 'SessionId = 0' | Where-Object {
                $_.Name -in 'powershell.exe', 'pwsh.exe' -and
                $_.CommandLine -match 'DS4Windows-Switch\\Manager\.ps1'
            }
        }
        if ($state -notin 'Running', 'Queued' -and !$running) { return }
        Start-Sleep -Milliseconds 250
    } while ($deadline.Elapsed.TotalSeconds -lt 15)
    throw "L'attivita $Name non si e fermata entro 15 secondi."
}

function Disable-AndStop([string]$Name) {
    $state = (Require-Task $Name).State
    Disable-ScheduledTask -TaskPath $taskPath -TaskName $Name | Out-Null
    if ($state -in 'Running', 'Queued') {
        Stop-ScheduledTask -TaskPath $taskPath -TaskName $Name
    }
    Wait-Stopped $Name
}

function Get-PadSwitchTask {
    $newTask = Require-Task $newTaskName
    $actions = @($newTask.Actions)
    if ($actions.Count -ne 1 -or
        $actions[0].Execute.Trim('"') -notmatch $installPathPattern -or
        $actions[0].Arguments -ne '--run') {
        throw "L'attivita $newTaskName non risulta creata da questo script."
    }
    $newTask
}

function Restore-Legacy {
    $null = Get-PadSwitchTask
    $null = Require-Task $oldTaskName
    Disable-AndStop $newTaskName
    Enable-ScheduledTask -TaskPath $taskPath -TaskName $oldTaskName | Out-Null
    Start-ScheduledTask -TaskPath $taskPath -TaskName $oldTaskName
    Unregister-ScheduledTask -TaskPath $taskPath -TaskName $newTaskName -Confirm:$false
}

function Start-PadSwitch([string]$Worker) {
    $logPath = Join-Path (Split-Path -Parent $Worker) 'PadSwitch.Manager.log'
    $requested = [DateTime]::UtcNow
    Enable-ScheduledTask -TaskPath $taskPath -TaskName $newTaskName | Out-Null
    Start-ScheduledTask -TaskPath $taskPath -TaskName $newTaskName
    $deadline = [Diagnostics.Stopwatch]::StartNew()
    do {
        if ((Require-Task $newTaskName).State -eq 'Running' -and (Test-Path -LiteralPath $logPath)) {
            $logFile = Get-Item -LiteralPath $logPath
            if ($logFile.LastWriteTimeUtc -ge $requested) {
                $tail = (Get-Content -LiteralPath $logPath -Tail 60) -join "`n"
                $runs = $tail -split ' Manager avviato\.'
                if ($runs.Count -gt 1 -and $runs[-1] -match ' ModeApplied: ') {
                    Write-Output "PadSwitch Manager avviato. Log: $logPath"
                    return
                }
            }
        }
        Start-Sleep -Milliseconds 250
    } while ($deadline.Elapsed.TotalSeconds -lt 45)
    throw "Il primo cambio di modalita non e stato confermato. Log: $logPath"
}

function Disable-Switching {
    $newTask = Get-PadSwitchTask
    $wasEnabled = $newTask.Settings.Enabled
    $legacy = Require-Task $oldTaskName
    if ($legacy.Settings.Enabled -or $legacy.State -in 'Running', 'Queued') {
        throw 'Il Manager PowerShell deve essere inattivo.'
    }
    $null = Require-Task $startupTaskName
    $hidHide = Join-Path $programFiles 'Nefarius Software Solutions\HidHide\x64\HidHideCLI.exe'
    if (!(Test-Path -LiteralPath $hidHide -PathType Leaf)) { throw 'HidHide CLI non disponibile.' }

    try {
        Disable-AndStop $newTaskName
        $startup = Require-Task $startupTaskName
        if ($startup.State -in 'Running', 'Queued') {
            Stop-ScheduledTask -TaskPath $taskPath -TaskName $startupTaskName
        }
        $deadline = [Diagnostics.Stopwatch]::StartNew()
        do {
            $ds4 = Get-Process -Name 'DS4Windows' -ErrorAction SilentlyContinue | Where-Object SessionId -eq 0
            if (!$ds4) {
                & $hidHide --cloak-off
                if ($LASTEXITCODE -ne 0) { throw 'Disattivazione di HidHide fallita.' }
                Write-Output 'Commutazione disattivata. Il controller fisico resta visibile.'
                return
            }
            Start-Sleep -Milliseconds 250
        } while ($deadline.Elapsed.TotalSeconds -lt 15)
        throw 'DS4Windows non si e fermato in Sessione 0.'
    }
    catch {
        $deactivationError = $_
        if ($wasEnabled) {
            try { Start-PadSwitch ($newTask.Actions[0].Execute.Trim('"')) }
            catch { throw "Disattivazione fallita: $deactivationError. Anche la riattivazione e fallita: $_" }
        }
        throw "Disattivazione fallita: $deactivationError"
    }
}

if ($Mode -eq 'Status') {
    Get-ScheduledTask -TaskPath $taskPath |
        Where-Object TaskName -In $oldTaskName, $newTaskName, $startupTaskName |
        Select-Object TaskName, State, @{ Name = 'Enabled'; Expression = { $_.Settings.Enabled } }
    return
}

function Enable-Switching {
    $legacy = Require-Task $oldTaskName
    $null = Require-Task $startupTaskName
    $source = Join-Path $PSScriptRoot 'Manager'
    $worker = Join-Path $source 'PadSwitch.Manager.exe'
    if (!(Test-Path -LiteralPath $worker -PathType Leaf)) { throw 'Cartella Manager del pacchetto assente.' }
    & $worker --check
    if ($LASTEXITCODE -ne 0) { throw 'Verifica prerequisiti fallita. La configurazione operativa non e stata modificata.' }

    if (Find-Task $newTaskName) {
        $installed = Get-PadSwitchTask
        if ($installed.Settings.Enabled -or $legacy.Settings.Enabled) {
            throw 'Verifica lo stato dei Manager prima di riattivare PadSwitch.'
        }
        Wait-Stopped $oldTaskName
        $installedWorker = $installed.Actions[0].Execute.Trim('"')
        if (!(Test-Path -LiteralPath $installedWorker -PathType Leaf)) { throw 'Manager installato assente. Esegui il ripristino.' }
        try { Start-PadSwitch $installedWorker }
        catch {
            Disable-AndStop $newTaskName
            throw
        }
        return
    }

    if (!$legacy.Settings.Enabled) { throw "Prima di procedere, verifica lo stato di $oldTaskName." }
    $installDir = Join-Path $programFiles ('PadSwitch-Manager-' + [guid]::NewGuid().ToString('N'))
    # Use a new directory under Program Files so SYSTEM runs a protected copy.
    $null = New-Item -Path $installDir -ItemType Directory
    Get-ChildItem -LiteralPath $source -Force | Copy-Item -Destination $installDir -Recurse
    $installedWorker = Join-Path $installDir 'PadSwitch.Manager.exe'
    $action = New-ScheduledTaskAction -Execute $installedWorker -Argument '--run' -WorkingDirectory $installDir
    $trigger = New-ScheduledTaskTrigger -AtStartup
    $principal = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet -Disable -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew `
        -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)

    Register-ScheduledTask -TaskPath $taskPath -TaskName $newTaskName -Action $action -Trigger $trigger `
        -Principal $principal -Settings $settings | Out-Null
    try {
        Disable-AndStop $oldTaskName
        Start-PadSwitch $installedWorker
    }
    catch {
        $activationError = $_
        try { Restore-Legacy }
        catch { throw "Attivazione fallita: $activationError. Anche il ripristino e fallito: $_" }
        throw "Attivazione fallita. Manager PowerShell ripristinato. $activationError"
    }
}

$mutex = $null
$ownsMutex = $false
try {
    Assert-Admin
    $mutex = [Threading.Mutex]::new($false, 'Global\PadSwitch.Setup')
    try { $ownsMutex = $mutex.WaitOne(0) }
    catch [Threading.AbandonedMutexException] { $ownsMutex = $true }
    if (!$ownsMutex) { throw 'Un altro cambio di configurazione e in corso.' }
    switch ($Mode) {
        Activate { Enable-Switching }
        Deactivate { Disable-Switching }
        Rollback {
            Restore-Legacy
            Write-Output 'Manager PowerShell riattivato. I file e il log di PadSwitch restano in Program Files.'
        }
    }
}
catch {
    if ($ShowErrors) {
        Add-Type -AssemblyName System.Windows.Forms
        $null = [Windows.Forms.MessageBox]::Show($_.Exception.Message, 'PadSwitch', 'OK', 'Error')
    }
    throw
}
finally {
    if ($ownsMutex) { $mutex.ReleaseMutex() }
    if ($mutex) { $mutex.Dispose() }
}
