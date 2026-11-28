#Requires -Version 5.1
#Requires -RunAsAdministrator
[CmdletBinding()]
param(
    [ValidateSet('Status', 'Install', 'LabInstall')]
    [string]$Mode = 'Status',
    [switch]$ShowErrors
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
$lab = $Mode -eq 'LabInstall'
$mutex = [Threading.Mutex]::new($false, 'Global\DSWinUnlock.Setup')
$locked = $false
try {
    try { $locked = $mutex.WaitOne(0) }
    catch [Threading.AbandonedMutexException] { $locked = $true }
    if (!$locked) { throw 'Un altro setup di DSWinUnlock e in corso.' }
    if (Get-Service -Name $name -ErrorAction SilentlyContinue) { throw 'Il servizio e gia registrato.' }
    if (Test-Path -LiteralPath $destination) { throw 'La cartella di installazione esiste gia.' }

    $payload = @('DSWinUnlock.exe', 'Service')
    $payload += @(Get-ChildItem -LiteralPath $PSScriptRoot -File | Where-Object {
        $_.Name -in 'LICENSE', 'DEPENDENCIES.md' -or
        $_.Name -match '^(Microsoft\.(NETCore|WindowsDesktop)\.App\.Runtime\.win-x64|System\.(Diagnostics\.EventLog|ServiceProcess\.ServiceController))\.\d+\.\d+\.\d+\.(LICENSE(\.TXT)?|THIRD-PARTY-NOTICES\.TXT)$'
    } | Select-Object -ExpandProperty Name)
    if (!$lab -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Engine') -PathType Container)) {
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

    Write-Output "DSWinUnlock installato in $destination. Il servizio e disattivato."
}
catch {
    if ($ShowErrors) {
        Write-Host $_.Exception.Message -ForegroundColor Red
        $null = Read-Host 'Premi Invio per chiudere'
    }
    throw
}
finally {
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
