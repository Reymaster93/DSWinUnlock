#Requires -Version 5.1
#Requires -RunAsAdministrator
[CmdletBinding()]
param(
    [ValidateSet('Status', 'Install', 'LabInstall', 'Uninstall')]
    [string]$Mode = 'Status',
    [switch]$ShowErrors,
    [switch]$ShowResult,
    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string]$InstallerVersion,
    [string]$ErrorLog,
    [ValidateRange(0, [int]::MaxValue)]
    [int]$WaitForProcessId
)

$ErrorActionPreference = 'Stop'
$name = 'DSWinUnlock'
if ($Mode -eq 'Status') {
    Get-Service -Name $name -ErrorAction SilentlyContinue
    return
}

if (![Environment]::Is64BitProcess) { throw 'Usa PowerShell a 64 bit.' }
$programFiles = [Environment]::GetFolderPath([Environment+SpecialFolder]::ProgramFiles)
$destination = Join-Path $programFiles $name
$installerMarker = 'installer-version.txt'
$lab = $Mode -eq 'LabInstall'
$mutex = [Threading.Mutex]::new($false, 'Global\DSWinUnlock.Setup')
$locked = $false
try {
    try { $locked = $mutex.WaitOne(0) }
    catch [Threading.AbandonedMutexException] { $locked = $true }
    if (!$locked) { throw 'Un altro setup di DSWinUnlock e in corso.' }
    if ($Mode -eq 'Uninstall') {
        Import-Module (Join-Path $PSScriptRoot 'DSWinUnlock-Uninstall.psm1') -ErrorAction Stop
        $serviceGate = [Threading.Mutex]::new($false, 'Global\DSWinUnlock.ServiceControl')
        $serviceLocked = $false
        try {
            try { $serviceLocked = $serviceGate.WaitOne(0) }
            catch [Threading.AbandonedMutexException] { $serviceLocked = $true }
            if (!$serviceLocked) { throw 'Attendi la fine del cambio di stato del servizio e riprova.' }
            $result = Remove-DSWinUnlockInstallation $programFiles $PSScriptRoot $WaitForProcessId
        }
        finally {
            if ($serviceLocked) { $serviceGate.ReleaseMutex() }
            $serviceGate.Dispose()
        }
        switch ($result) {
            0 { Write-Host 'DSWinUnlock e stato disinstallato.' }
            2 { Write-Host 'DSWinUnlock e stato disinstallato. Le dipendenze di origine incerta o cambiate sono state conservate.' }
            3010 { Write-Host 'Riavvia Windows, riapri DSWinUnlock e premi di nuovo Disinstalla.' }
        }
        if ($ShowResult) {
            $mutex.ReleaseMutex()
            $locked = $false
            $null = Read-Host 'Premi Invio per chiudere'
        }
        exit $result
    }

    $service = Get-Service -Name $name -ErrorAction SilentlyContinue
    if ($service -and $lab -and $InstallerVersion) {
        # Setup may have installed the payload before registration of the uninstaller was interrupted.
        $versionFile = Join-Path $destination $installerMarker
        $serviceExe = Join-Path $destination 'Service\DSWinUnlock.Service.exe'
        if ((Test-Path -LiteralPath $versionFile -PathType Leaf) -and
            [IO.File]::ReadAllText($versionFile) -ceq $InstallerVersion -and
            (Test-Path -LiteralPath (Join-Path $destination 'DSWinUnlock.exe') -PathType Leaf) -and
            (Test-Path -LiteralPath $serviceExe -PathType Leaf) -and
            (Get-CimInstance -ClassName Win32_Service -Filter "Name='DSWinUnlock'").PathName -ieq ('"' + $serviceExe + '" --service')) {
            Write-Output "DSWinUnlock e gia pronto in $destination. Il setup puo completare la registrazione."
            exit 0
        }
    }
    if ($service) { throw 'DSWinUnlock e gia installato. Disinstalla la versione esistente prima di continuare.' }
    if (Test-Path -LiteralPath $destination) { throw 'La cartella di installazione esiste gia.' }

    $payload = @('DSWinUnlock.exe', 'Service', 'DSWinUnlock-Setup.ps1', 'DSWinUnlock-Uninstall.psm1')
    $payload += @(Get-ChildItem -LiteralPath $PSScriptRoot -File | Where-Object {
        $_.Name -in 'LICENSE', 'DEPENDENCIES.md', 'InnoSetup.LICENSE.txt' -or
        $_.Name -match '^(Microsoft\.(NETCore|WindowsDesktop)\.App\.Runtime\.win-x64|System\.(Diagnostics\.EventLog|ServiceProcess\.ServiceController))\.\d+\.\d+\.\d+\.(LICENSE(\.TXT)?|THIRD-PARTY-NOTICES\.TXT)$'
    } | Select-Object -ExpandProperty Name)
    if ($lab) {
        $payload += 'DSWinUnlock-Lab.psm1', 'Lab.Dependencies.psd1'
    }
    elseif (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Engine') -PathType Container) {
        $payload += 'Engine'
    }

    foreach ($entry in $payload) {
        $inputPath = Join-Path $PSScriptRoot $entry
        $items = @(Get-Item -LiteralPath $inputPath -Force)
        if ($items[0].PSIsContainer) {
            $items += Get-ChildItem -LiteralPath $inputPath -Recurse -Force
        }
        if ($items | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }) {
            throw "Collegamento non consentito nel pacchetto: $entry"
        }
    }
    if (!(Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Service\DSWinUnlock.Service.exe') -PathType Leaf)) {
        throw 'Eseguibile del servizio mancante.'
    }

    if ($lab) {
        Import-Module (Join-Path $PSScriptRoot 'DSWinUnlock-Lab.psm1') -ErrorAction Stop
        $prerequisites = Initialize-LabPrerequisites $programFiles
        if ($prerequisites.Reboot) {
            Write-Host 'Riavvia Windows e rilancia lo stesso comando. Il setup riparte dai componenti mancanti.'
            exit 3010
        }
    }

    $stage = Join-Path $programFiles ('DSWinUnlock-Setup-' + [Guid]::NewGuid().ToString('N'))
    $null = New-Item -Path $stage -ItemType Directory
    $placed = $false
    try {
        foreach ($entry in $payload) {
            Copy-Item -LiteralPath (Join-Path $PSScriptRoot $entry) -Destination $stage -Recurse
        }
        if ($lab) {
            Expand-LabEngine $prerequisites.Engine (Join-Path $stage 'Engine')
        }

        [IO.File]::WriteAllText((Join-Path $stage 'installation-owner.txt'), $name)
        if ($lab -and $InstallerVersion) {
            [IO.File]::WriteAllText((Join-Path $stage $installerMarker), $InstallerVersion)
        }
        [IO.Directory]::Move($stage, $destination)
        $placed = $true
        $serviceExe = Join-Path $destination 'Service\DSWinUnlock.Service.exe'
        $command = '"' + $serviceExe + '" --service'
        New-Service -Name $name -DisplayName $name -BinaryPathName $command -StartupType Disabled |
            Out-Null
    }
    catch {
        if ($placed -and !(Get-Service -Name $name -ErrorAction SilentlyContinue)) {
            [IO.Directory]::Move($destination, $stage)
        }
        throw
    }
    finally {
        if ([IO.Directory]::Exists($stage)) { Remove-Item -LiteralPath $stage -Recurse -Force }
    }

    Write-Output "DSWinUnlock installato in $destination. Il servizio e disattivato."
}
catch {
    if ($ErrorLog) { Set-Content -LiteralPath $ErrorLog -Value $_.Exception.Message -Encoding Unicode }
    if ($ShowErrors -or $ShowResult) {
        Write-Host $_.Exception.Message -ForegroundColor Red
        if ($locked) {
            $mutex.ReleaseMutex()
            $locked = $false
        }
        $null = Read-Host 'Premi Invio per chiudere'
    }
    throw
}
finally {
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
