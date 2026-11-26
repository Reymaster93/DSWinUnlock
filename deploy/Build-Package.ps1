#Requires -Version 5.1
[CmdletBinding()]
param(
    [string]$Dotnet = 'dotnet',
    [string]$OutputDirectory = (Join-Path (Split-Path $PSScriptRoot -Parent) 'artifacts\PadSwitch-win-x64')
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
if (Test-Path -LiteralPath $OutputDirectory) {
    throw 'Scegli una nuova cartella di destinazione.'
}
$output = (New-Item -ItemType Directory -Path $OutputDirectory).FullName
$options = @('-c', 'Release', '-r', 'win-x64', '--self-contained', 'true', '-p:DebugType=None')

Push-Location -LiteralPath $repo
try {
    $appOptions = $options + @('-p:PublishSingleFile=true', '-p:IncludeNativeLibrariesForSelfExtract=true')
    & $Dotnet publish 'src/PadSwitch.App/PadSwitch.App.csproj' @appOptions -o $output
    if ($LASTEXITCODE -ne 0) { throw 'Creazione eseguibile WPF fallita.' }
    & $Dotnet publish 'src/PadSwitch.Manager/PadSwitch.Manager.csproj' @options -o (Join-Path $output 'Manager')
    if ($LASTEXITCODE -ne 0) { throw 'Creazione eseguibile Manager fallita.' }
}
finally {
    Pop-Location
}

Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'PadSwitch-Setup.ps1') -Destination $output
foreach ($file in 'README.md', 'LICENSE', 'DEPENDENCIES.md', 'PRD.md', 'ARCHITECTURE.md', 'BACKLOG.md') {
    Copy-Item -LiteralPath (Join-Path $repo $file) -Destination $output
}
# Copy notices from the exact Microsoft runtime packages used during publish.
$appProject = Join-Path $repo 'src/PadSwitch.App'
$assets = Get-Content -Raw -LiteralPath (Join-Path $appProject 'obj/project.assets.json') | ConvertFrom-Json
$deps = Get-Content -Raw -LiteralPath (Join-Path $appProject 'bin/Release/net10.0-windows/win-x64/PadSwitch.deps.json') |
    ConvertFrom-Json
$noticeFiles = @{
    'Microsoft.NETCore.App.Runtime.win-x64' = @('LICENSE.TXT', 'THIRD-PARTY-NOTICES.TXT')
    'Microsoft.WindowsDesktop.App.Runtime.win-x64' = @('LICENSE')
}
foreach ($pack in $noticeFiles.Keys) {
    $prefix = "runtimepack.$pack/"
    $dependency = $deps.libraries.PSObject.Properties.Name | Where-Object { $_.StartsWith($prefix) }
    if (!$dependency) { throw "Pacchetto runtime non trovato: $pack" }
    $version = $dependency.Substring($prefix.Length)
    foreach ($name in $noticeFiles[$pack]) {
        $notice = $assets.packageFolders.PSObject.Properties.Name | ForEach-Object {
            Join-Path $_ (Join-Path $pack.ToLowerInvariant() (Join-Path $version $name))
        } | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
        if (!$notice) { throw "Avviso di licenza runtime assente: $pack/$version/$name" }
        Copy-Item -LiteralPath $notice -Destination (Join-Path $output "$pack.$version.$name")
    }
}

Write-Output $output
