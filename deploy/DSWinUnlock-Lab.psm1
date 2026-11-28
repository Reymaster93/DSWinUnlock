#Requires -Version 5.1
Set-StrictMode -Version Latest

function Get-LabProfileFiles {
    $profileName = 'DSWinUnlock-PIN'
    $slots = (1..8 | ForEach-Object { "<Controller$_>$profileName</Controller$_>" }) -join [Environment]::NewLine
    [ordered]@{
        'Profiles.xml' = @"
<Profile app_version="3.9.9" config_version="2">
  <useExclusiveMode>False</useExclusiveMode>
  <startMinimized>True</startMinimized>
  <CheckWhen>0</CheckWhen>
  <DownloadLang>False</DownloadLang>
  <Notifications>0</Notifications>
  <DisconnectBTAtStop>False</DisconnectBTAtStop>
  <SwipeProfiles>False</SwipeProfiles>
  <UseOSCServer>False</UseOSCServer>
  <UseOSCSender>False</UseOSCSender>
  <UseUDPServer>False</UseUDPServer>
  $slots
  <DeviceOptions>
    <DS4SupportSettings><Enabled>True</Enabled></DS4SupportSettings>
    <DualSenseSupportSettings><Enabled>True</Enabled></DualSenseSupportSettings>
    <DS3SupportSettings><Enabled>False</Enabled></DS3SupportSettings>
    <SwitchProSupportSettings><Enabled>False</Enabled></SwitchProSupportSettings>
    <JoyConSupportSettings><Enabled>False</Enabled></JoyConSupportSettings>
  </DeviceOptions>
</Profile>
"@
        'Auto Profiles.xml' = '<Programs />'
        'Actions.xml' = '<Actions />'
        'ControllerConfigs.xml' = '<Controllers />'
        'LinkedProfiles.xml' = '<LinkedControllers />'
        'OutputSlots.xml' = '<OutputSlots />'
        "Profiles/$profileName.xml" = @'
<DS4Windows app_version="3.9.9" config_version="5">
  <OutputContDevice>X360</OutputContDevice>
  <DinputOnly>False</DinputOnly>
  <TouchpadOutputMode>Passthru</TouchpadOutputMode>
  <GyroOutputMode>None</GyroOutputMode>
  <touchToggle>False</touchToggle>
  <idleDisconnectTimeout>0</idleDisconnectTimeout>
  <LaunchProgram />
  <ProfileActions />
</DS4Windows>
'@
    }
}

function Assert-LabHost([object]$Windows, [int]$Architecture, [string[]]$LegacyTasks) {
    if ($Architecture -ne 9 -or $Windows.ProductType -ne 1 -or [int]$Windows.BuildNumber -lt 26100) {
        throw 'Il pacchetto di laboratorio richiede Windows 11 x64 versione 24H2 o successiva.'
    }
    if ($LegacyTasks.Count -gt 0) {
        throw 'Rilevata la configurazione DS4Windows-Switch. Usa un PC di prova separato per questo pacchetto.'
    }
}

function Assert-LabAsset([hashtable]$Asset, [string]$Path) {
    if ((Get-Item -LiteralPath $Path).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Collegamento imprevisto nel download: $($Asset.Name)."
    }
    if ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ine $Asset.Sha256) {
        throw "Impronta SHA-256 non valida per $($Asset.Name)."
    }
    if ($Asset.ContainsKey('Organization')) {
        $signature = Get-AuthenticodeSignature -LiteralPath $Path
        $publisher = [regex]::Escape($Asset.Organization)
        if ($signature.Status -ne 'Valid' -or !$signature.SignerCertificate -or
            $signature.SignerCertificate.Subject -notmatch ('(?:^|,\s*)O=' + $publisher + '(?:,|$)')) {
            throw "Firma o editore non validi per $($Asset.Name)."
        }
    }
}

function Get-LabAsset([hashtable]$Asset, [string]$Cache) {
    $file = Join-Path $Cache $Asset.Name
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) {
        $pending = Join-Path $Cache ('download-' + [Guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $pending -ItemType Directory
        $download = Join-Path $pending $Asset.Name
        try {
            Invoke-WebRequest -Uri $Asset.Url -UseBasicParsing -OutFile $download -TimeoutSec 180
            Assert-LabAsset $Asset $download
            [IO.File]::Move($download, $file)
        }
        finally {
            if ([IO.File]::Exists($download)) { [IO.File]::Delete($download) }
            [IO.Directory]::Delete($pending)
        }
    }
    Assert-LabAsset $Asset $file
    $file
}

function Get-LabDependencyStatus([string]$Name, [hashtable]$Asset, [string]$ProgramFiles) {
    switch ($Name) {
        'VisualCpp' {
            $path = 'HKLM:\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64'
            if (!(Test-Path -LiteralPath $path)) { return 'Missing' }
            $item = Get-ItemProperty -LiteralPath $path
            $version = $null
            if ($item.PSObject.Properties['Installed'] -and $item.Installed -eq 1 -and
                $item.PSObject.Properties['Version'] -and
                [version]::TryParse(([string]$item.Version).TrimStart([char[]]'vV'), [ref]$version) -and
                $version -ge [version]$Asset.MinimumVersion) { return 'Ready' }
            return 'Conflict'
        }
        'DesktopRuntime' {
            $dotnet = Join-Path $ProgramFiles 'dotnet\shared'
            $framework = Join-Path $dotnet 'Microsoft.WindowsDesktop.App'
            if (!(Test-Path -LiteralPath $framework)) { return 'Missing' }
            $runtime8 = @(Get-ChildItem -Directory -LiteralPath $framework -Filter '8.*')
            if (!$runtime8.Count) { return 'Missing' }
            foreach ($item in $runtime8) {
                $version = $null
                if ([version]::TryParse($item.Name, [ref]$version) -and $version -ge [version]$Asset.MinimumVersion -and
                    (Test-Path -LiteralPath (Join-Path $item.FullName 'PresentationFramework.dll') -PathType Leaf) -and
                    (Test-Path -LiteralPath (Join-Path $dotnet "Microsoft.NETCore.App\$($item.Name)\coreclr.dll") -PathType Leaf)) {
                    return 'Ready'
                }
            }
            return 'Conflict'
        }
        default {
            $driver = Get-CimInstance -ClassName Win32_SystemDriver -Filter "Name='$Name'"
            $image = Join-Path $env:SystemRoot "System32\drivers\$Name.sys"
            $binaryExists = Test-Path -LiteralPath $image -PathType Leaf
            $cli = Join-Path $ProgramFiles 'Nefarius Software Solutions\HidHide'
            $cliExists = (Test-Path -LiteralPath (Join-Path $cli 'x64\HidHideCLI.exe') -PathType Leaf) -or
                         (Test-Path -LiteralPath (Join-Path $cli 'HidHideCLI.exe') -PathType Leaf)
            if (!$driver -and !$binaryExists -and ($Name -ne 'HidHide' -or !$cliExists)) { return 'Missing' }
            if ($driver -and $driver.State -eq 'Running' -and $binaryExists -and ($Name -ne 'HidHide' -or $cliExists)) {
                $file = [Diagnostics.FileVersionInfo]::GetVersionInfo($image)
                $version = [version]::new($file.FileMajorPart,$file.FileMinorPart,$file.FileBuildPart,$file.FilePrivatePart)
                if ($version -eq [version]$Asset.DriverVersion) { return 'Ready' }
            }
            return 'Conflict'
        }
    }
}

function Get-LabSetupPlan([string[]]$Order, [hashtable]$Status) {
    foreach ($name in $Order) {
        if ($Status[$name] -notin 'Ready', 'Missing') {
            throw "$name e gia presente ma non corrisponde al riferimento di prova o non e operativo. Il setup non modifica questo componente."
        }
    }
    $Order | Where-Object { $Status[$_] -eq 'Missing' }
}

function Test-LabRebootRequired([int]$ExitCode, [bool]$IsDriver) {
    if ($ExitCode -notin 0, 3010, 1641) { throw "Installer terminato con codice $ExitCode." }
    $IsDriver -or ($ExitCode -in 3010, 1641)
}

function Initialize-LabPrerequisites([string]$ProgramFiles) {
    $windows = Get-CimInstance -ClassName Win32_OperatingSystem
    $cpu = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1
    $legacyTasks = @(Get-ScheduledTask | Where-Object TaskName -In 'DS4Windows-Manager', 'DS4Windows-Startup' |
        Select-Object -ExpandProperty TaskName)
    Assert-LabHost $windows $cpu.Architecture $legacyTasks

    $systemProfile = Join-Path $env:SystemRoot 'System32\config\systemprofile\AppData\Roaming\DS4Windows'
    if ((Test-Path -LiteralPath (Join-Path $systemProfile 'Profiles.xml')) -or
        (Test-Path -LiteralPath (Join-Path $systemProfile 'Auto Profiles.xml'))) {
        throw 'Esiste gia una configurazione DS4Windows per LocalSystem. Il pacchetto di prova la conserva.'
    }

    $assets = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'Lab.Dependencies.psd1')
    $cache = Join-Path $ProgramFiles 'DSWinUnlock-LabCache'
    $boot = $windows.LastBootUpTime.ToUniversalTime().Ticks.ToString([Globalization.CultureInfo]::InvariantCulture)
    $marker = Join-Path $cache 'reboot-needed.txt'
    if (Test-Path -LiteralPath $cache) {
        if ((Get-Item -LiteralPath $cache).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw 'La cartella di verifica non puo essere un collegamento.'
        }
        if (Test-Path -LiteralPath $marker -PathType Leaf) {
            if ((Get-Content -Raw -LiteralPath $marker).Trim() -eq $boot) {
                return @{ Reboot = $true; Engine = $null }
            }
            Remove-Item -LiteralPath $marker
        }
    }

    $order = @('VisualCpp','DesktopRuntime','ViGEmBus','HidHide')
    $status = @{}
    foreach ($name in $order) { $status[$name] = Get-LabDependencyStatus $name $assets[$name] $ProgramFiles }
    $plan = @(Get-LabSetupPlan $order $status)
    if (!(Test-Path -LiteralPath $cache)) { $null = New-Item -Path $cache -ItemType Directory }
    $engine = Get-LabAsset $assets.Engine $cache
    $installers = @{}
    foreach ($name in $plan) { $installers[$name] = Get-LabAsset $assets[$name] $cache }

    foreach ($name in $plan) {
        Write-Host "Preparazione di $name..."
        Assert-LabAsset $assets[$name] $installers[$name]
        $process = Start-Process -FilePath $installers[$name] -ArgumentList $assets[$name].Arguments -PassThru -Wait -WindowStyle Hidden
        if (Test-LabRebootRequired $process.ExitCode ($name -in 'ViGEmBus', 'HidHide')) {
            Set-Content -LiteralPath $marker -Value $boot -Encoding Ascii
            return @{ Reboot = $true; Engine = $null }
        }
        if ((Get-LabDependencyStatus $name $assets[$name] $ProgramFiles) -ne 'Ready') {
            throw "$name non risulta pronto dopo il setup. Controlla i log del relativo installer."
        }
    }
    @{ Reboot = $false; Engine = $engine }
}

function Expand-LabEngine([string]$Archive, [string]$Engine) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $assets = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'Lab.Dependencies.psd1')
    Assert-LabAsset $assets.Engine $Archive

    $null = New-Item -Path $Engine -ItemType Directory
    $root = [IO.Path]::GetFullPath($Engine).TrimEnd('\') + '\'
    $zip = [IO.Compression.ZipFile]::OpenRead($Archive)
    try {
        foreach ($entry in $zip.Entries) {
            if (!$entry.FullName.StartsWith('DS4Windows/', [StringComparison]::Ordinal) -or
                $entry.FullName -match '[:\\]' -or $entry.FullName -match '(^|/)\.\.(/|$)') {
                throw 'Percorso inatteso nell''archivio DS4Windows.'
            }
            if (!$entry.Name -or $entry.Name -like 'DS4Updater.*') { continue }
            $relative = $entry.FullName.Substring('DS4Windows/'.Length)
            $target = [IO.Path]::GetFullPath((Join-Path $root $relative))
            if (!$target.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
                throw 'Percorso esterno alla cartella Engine.'
            }
            $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $false)
        }
    }
    finally { $zip.Dispose() }

    if (!(Test-Path -LiteralPath (Join-Path $Engine 'DS4Windows.exe') -PathType Leaf)) {
        throw 'Eseguibile DS4Windows assente nell''archivio verificato.'
    }
    $encoding = [Text.UTF8Encoding]::new($false)
    foreach ($profile in (Get-LabProfileFiles).GetEnumerator()) {
        $target = Join-Path $Engine $profile.Key
        $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
        if (Test-Path -LiteralPath $target) { throw "Configurazione inattesa nell'archivio: $($profile.Key)." }
        [IO.File]::WriteAllText($target, $profile.Value, $encoding)
    }
}

Export-ModuleMember -Function Initialize-LabPrerequisites, Expand-LabEngine
