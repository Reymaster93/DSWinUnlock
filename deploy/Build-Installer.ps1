#Requires -Version 5.1
[CmdletBinding()]
param(
    [string]$Dotnet = 'dotnet',
    [string]$Iscc,
    [string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
if (!$OutputDirectory) {
    $OutputDirectory = Join-Path $repo 'artifacts\installer'
}
if (!$Iscc) {
    $Iscc = (Get-Command ISCC.exe -CommandType Application -ErrorAction SilentlyContinue).Source
}
if (!$Iscc) {
    $locations = @(
        (Join-Path $env:ProgramFiles 'Inno Setup 7\ISCC.exe')
        (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe')
    )
    $Iscc = $locations | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
}
if (!$Iscc) { throw 'Installa Inno Setup oppure indica il percorso di ISCC.exe con -Iscc.' }

$compiler = Get-Command $Iscc -CommandType Application -ErrorAction Stop
$compilerLicense = Join-Path (Split-Path $compiler.Source -Parent) 'license.txt'
if (!(Test-Path -LiteralPath $compilerLicense -PathType Leaf)) {
    throw 'Licenza di Inno Setup mancante accanto a ISCC.exe.'
}
$buildProps = [xml](Get-Content -Raw -LiteralPath (Join-Path $repo 'Directory.Build.props'))
$version = $buildProps.Project.PropertyGroup.VersionPrefix
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw 'VersionPrefix non valido.' }

$output = (New-Item -ItemType Directory -Path $OutputDirectory -Force).FullName
$stage = Join-Path ([IO.Path]::GetTempPath()) ('DSWinUnlock-build-' + [Guid]::NewGuid().ToString('N'))
try {
    & (Join-Path $PSScriptRoot 'Build-Package.ps1') -Dotnet $Dotnet -OutputDirectory $stage -Lab
    Copy-Item -LiteralPath $compilerLicense -Destination (Join-Path $stage 'InnoSetup.LICENSE.txt')
    & $compiler.Source "/DAppVersion=$version" "/DPayloadDir=$stage" "/DInstallerOutput=$output" (
        Join-Path $PSScriptRoot 'DSWinUnlock.iss'
    )
    if ($LASTEXITCODE -ne 0) { throw 'Compilazione del setup fallita.' }
}
finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
