#Requires -Version 5.1
[CmdletBinding()]
param(
    [string]$Dotnet = 'dotnet',
    [string]$OutputDirectory,
    [switch]$Lab
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
if (!$OutputDirectory) {
    $name = if ($Lab) { 'DSWinUnlock-lab-win-x64' } else { 'DSWinUnlock-dev-win-x64' }
    $OutputDirectory = Join-Path (Join-Path $repo 'artifacts') $name
}
if (Test-Path -LiteralPath $OutputDirectory) {
    throw 'Scegli una nuova cartella di destinazione.'
}
$output = (New-Item -ItemType Directory -Path $OutputDirectory).FullName
$options = @('-c', 'Release', '-r', 'win-x64', '--self-contained', 'true', '-p:DebugType=None', '-p:UseSharedCompilation=false')

Push-Location -LiteralPath $repo
try {
    $appOptions = $options + @('-p:PublishSingleFile=true', '-p:IncludeNativeLibrariesForSelfExtract=true')
    & $Dotnet publish 'src/DSWinUnlock.App/DSWinUnlock.App.csproj' @appOptions -o $output
    if ($LASTEXITCODE -ne 0) { throw 'Creazione eseguibile WPF fallita.' }
    & $Dotnet publish 'src/DSWinUnlock.Manager/DSWinUnlock.Manager.csproj' @options -o (Join-Path $output 'Service')
    if ($LASTEXITCODE -ne 0) { throw 'Creazione eseguibile del servizio fallita.' }
}
finally {
    Pop-Location
}

foreach ($file in 'DSWinUnlock-Setup.ps1', 'DSWinUnlock-Uninstall.psm1') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $output
}
if ($Lab) {
    foreach ($file in 'DSWinUnlock-Lab.psm1', 'Lab.Dependencies.psd1', 'LAB.md') {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $output
    }
}
foreach ($file in 'README.md', 'LICENSE', 'DEPENDENCIES.md', 'PRD.md', 'ARCHITECTURE.md', 'BACKLOG.md') {
    Copy-Item -LiteralPath (Join-Path $repo $file) -Destination $output
}
# Copy notices from the exact Microsoft runtime packages used during publish.
$appProject = Join-Path $repo 'src/DSWinUnlock.App'
$assets = Get-Content -Raw -LiteralPath (Join-Path $appProject 'obj/project.assets.json') | ConvertFrom-Json
$deps = Get-Content -Raw -LiteralPath (Join-Path $appProject 'bin/Release/net10.0-windows/win-x64/DSWinUnlock.deps.json') |
    ConvertFrom-Json
$serviceDeps = Get-Content -Raw -LiteralPath (Join-Path $output 'Service/DSWinUnlock.Service.deps.json') |
    ConvertFrom-Json
$libraryNames = @($deps.libraries.PSObject.Properties.Name) + @($serviceDeps.libraries.PSObject.Properties.Name)
$noticeFiles = @{
    'runtimepack.Microsoft.NETCore.App.Runtime.win-x64' = @('LICENSE.TXT', 'THIRD-PARTY-NOTICES.TXT')
    'runtimepack.Microsoft.WindowsDesktop.App.Runtime.win-x64' = @('LICENSE')
    'System.ServiceProcess.ServiceController' = @('THIRD-PARTY-NOTICES.TXT')
    'System.Diagnostics.EventLog' = @('THIRD-PARTY-NOTICES.TXT')
}
foreach ($library in $noticeFiles.Keys) {
    $prefix = "$library/"
    $pack = $library -replace '^runtimepack\.', ''
    $dependency = @($libraryNames | Where-Object { $_.StartsWith($prefix) } | Select-Object -Unique)
    if ($dependency.Count -ne 1) { throw "Versione di pacchetto non univoca: $pack" }
    $version = $dependency[0].Substring($prefix.Length)
    foreach ($name in $noticeFiles[$library]) {
        $notice = $assets.packageFolders.PSObject.Properties.Name | ForEach-Object {
            Join-Path $_ (Join-Path $pack.ToLowerInvariant() (Join-Path $version $name))
        } | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
        if (!$notice) { throw "Avviso di licenza runtime assente: $pack/$version/$name" }
        Copy-Item -LiteralPath $notice -Destination (Join-Path $output "$pack.$version.$name")
    }
}

Write-Output $output
