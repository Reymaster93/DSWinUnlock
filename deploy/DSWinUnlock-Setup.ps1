#Requires -Version 5.1
#Requires -RunAsAdministrator
[CmdletBinding()]
param(
    [ValidateSet('Status', 'Install')]
    [string]$Mode = 'Status'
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
if (Get-Service -Name $name -ErrorAction SilentlyContinue) { throw 'Il servizio e gia registrato.' }
if (Test-Path -LiteralPath $destination) { throw 'La cartella di installazione esiste gia.' }
$payload = @('DSWinUnlock.exe', 'Service')
foreach ($entry in $payload) {
    if (!(Test-Path -LiteralPath (Join-Path $PSScriptRoot $entry))) { throw "File o cartella mancante: $entry" }
}
if (!(Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Service/DSWinUnlock.Service.exe') -PathType Leaf)) {
    throw 'Eseguibile del servizio mancante.'
}

if (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Engine') -PathType Container) {
    $payload += 'Engine'
}

$stage = Join-Path $programFiles ('DSWinUnlock-Setup-' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -Path $stage -ItemType Directory
$placed = $false
try {
    foreach ($entry in $payload) {
        $inputPath = Join-Path $PSScriptRoot $entry
        $physicalItems = @(Get-Item -LiteralPath $inputPath)
        if ($physicalItems[0].PSIsContainer) {
            $physicalItems += Get-ChildItem -LiteralPath $inputPath -Recurse -Force
        }
        if ($physicalItems | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }) {
            throw "Collegamento non consentito nel pacchetto: $entry"
        }
        Copy-Item -LiteralPath $inputPath -Destination $stage -Recurse
    }
    [IO.Directory]::Move($stage, $destination)
    $placed = $true

    $serviceExe = Join-Path $destination 'Service/DSWinUnlock.Service.exe'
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
Write-Output 'DSWinUnlock installato. Il servizio e disattivato.'
