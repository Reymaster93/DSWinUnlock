#Requires -Version 5.1
Set-StrictMode -Version Latest
$script:labDependencyOrder = 'VisualCpp', 'DesktopRuntime', 'ViGEmBus', 'HidHide'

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

function Get-LabHidHideDesktopShortcutPath {
    $desktop = [Environment]::GetFolderPath([Environment+SpecialFolder]::CommonDesktopDirectory)
    if ($desktop) { Join-Path $desktop 'HidHide Configuration Client.lnk' }
}

function Remove-LabHidHideDesktopShortcut([string]$Path, [string]$ProgramFiles) {
    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        if (!$item -or $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return }

        $client = Join-Path $ProgramFiles 'Nefarius Software Solutions\HidHide\x64\HidHideClient.exe'
        $shell = New-Object -ComObject WScript.Shell -ErrorAction Stop
        if ($shell.CreateShortcut($item.FullName).TargetPath -ieq $client) {
            Remove-Item -LiteralPath $item.FullName -ErrorAction Stop
        }
    }
    catch {
        Write-Warning "Impossibile rimuovere il collegamento di HidHide dal desktop: $($_.Exception.Message)"
    }
}

function Get-LabCachePath([string]$ProgramFiles) {
    $path = Join-Path ([IO.Path]::GetFullPath($ProgramFiles)) 'DSWinUnlock-LabCache'
    $item = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    if ($item -and (!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint))) {
        throw 'La cartella del setup non puo essere un collegamento o un file.'
    }
    $path
}

function Get-LabBoot([datetime]$BootTime) {
    $BootTime.ToUniversalTime().Ticks.ToString([Globalization.CultureInfo]::InvariantCulture)
}

function Get-LabRegistration([hashtable]$Asset) {
    $uninstallKey = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
    foreach ($view in 'Registry64', 'Registry32') {
        $machine = [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', $view)
        try {
            $uninstall = $machine.OpenSubKey($uninstallKey)
            if (!$uninstall) { continue }
            try {
                foreach ($id in $uninstall.GetSubKeyNames()) {
                    $product = $uninstall.OpenSubKey($id)
                    if (!$product) { continue }
                    try {
                        $name = [string]$product.GetValue('DisplayName')
                        $version = [string]$product.GetValue('DisplayVersion')
                        if ($name -notmatch $Asset.RegistrationName -or $version -notmatch $Asset.RegistrationVersion -or
                            $product.GetValue('Publisher') -ne $Asset.Organization) { continue }

                        $bundle = [string]$product.GetValue('BundleCachePath')
                        if ($Asset.ContainsKey('DriverVersion')) {
                            if ($product.GetValue('WindowsInstaller') -ne 1) { continue }
                        }
                        elseif ([IO.Path]::GetFileName($bundle) -ne $Asset.Name) { continue }

                        $date = [string]$product.GetValue('InstallDate')
                        "$view|$id|$name|$version|$date|$bundle"
                    }
                    finally { $product.Dispose() }
                }
            }
            finally { $uninstall.Dispose() }
        }
        finally { $machine.Dispose() }
    }
}

function Read-LabReceipt([string]$Path) {
    $file = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if (!$file) { return }
    if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Registro del setup non valido.'
    }
    $data = Get-Content -Raw -LiteralPath $Path | ConvertFrom-Json
    if ($data.Version -ne 1) { throw 'Versione del registro del setup non riconosciuta.' }
    $packages = @{}
    foreach ($entry in $data.Packages.PSObject.Properties) {
        if ($entry.Name -notin $script:labDependencyOrder -or $entry.Value.State -notin 'Pending', 'Installed', 'Removed') {
            throw 'Dipendenza inattesa nel registro del setup.'
        }
        $packages[$entry.Name] = $entry.Value
    }
    @{ Version = 1; Preserved = [bool]$data.Preserved; Uninstalling = [bool]$data.Uninstalling
       RebootBoot = [string]$data.RebootBoot; Packages = $packages }
}

function Save-LabReceipt([string]$Path, [hashtable]$Receipt) {
    $temporary = Join-Path ([IO.Path]::GetDirectoryName($Path)) ('receipt-' + [Guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [IO.File]::WriteAllText($temporary, (ConvertTo-Json $Receipt -Depth 4), [Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($temporary, $Path, [NullString]::Value) }
        else { [IO.File]::Move($temporary, $Path) }
    }
    finally { [IO.File]::Delete($temporary) }
}

function Get-LabRemovalDecision($Entry, [string[]]$Registrations, [string]$Status, [hashtable]$Asset) {
    if (!$Registrations.Count -and $Status -eq 'Missing') { return 'Absent' }
    if ($Entry.State -eq 'Installed' -and $Entry.Sha256 -eq $Asset.Sha256 -and
        $Registrations.Count -eq 1 -and $Registrations[0] -eq $Entry.Identity -and $Status -ne 'Conflict') {
        return 'Remove'
    }
    'Preserve'
}

function Remove-LabCache([string]$Cache, [hashtable]$Assets) {
    $assetNames = @($Assets.Values | ForEach-Object { $_.Name })
    $ownedFiles = $assetNames + @('dependencies.json', 'reboot-needed.txt')
    foreach ($item in Get-ChildItem -LiteralPath $Cache -Force) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        if (!$item.PSIsContainer -and ($item.Name -in $ownedFiles -or $item.Name -match '^receipt-[0-9a-f]{32}\.tmp$')) {
            [IO.File]::Delete($item.FullName)
        }
        elseif ($item.PSIsContainer -and $item.Name -match '^download-[0-9a-f]{32}$') {
            foreach ($download in Get-ChildItem -LiteralPath $item.FullName -Force) {
                if (!$download.PSIsContainer -and $download.Name -in $assetNames -and
                    !($download.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                    [IO.File]::Delete($download.FullName)
                }
            }
            if (!(Get-ChildItem -LiteralPath $item.FullName -Force | Select-Object -First 1)) {
                [IO.Directory]::Delete($item.FullName)
            }
        }
    }
    if (Get-ChildItem -LiteralPath $Cache -Force | Select-Object -First 1) { return $false }
    [IO.Directory]::Delete($Cache)
    $true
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
    $cache = Get-LabCachePath $ProgramFiles
    $boot = Get-LabBoot $windows.LastBootUpTime
    $receiptPath = Join-Path $cache 'dependencies.json'
    $receipt = Read-LabReceipt $receiptPath
    if ($receipt -and $receipt.Uninstalling) { throw 'Completa la disinstallazione prima di reinstallare.' }
    if ($receipt -and $receipt.RebootBoot -eq $boot) { return @{ Reboot = $true; Engine = $null } }

    # Resume setups started before dependency receipts were introduced.
    $marker = Join-Path $cache 'reboot-needed.txt'
    if (Test-Path -LiteralPath $marker -PathType Leaf) {
        if ((Get-Item -LiteralPath $marker -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw 'Registro di riavvio non valido.'
        }
        if ((Get-Content -Raw -LiteralPath $marker).Trim() -eq $boot) { return @{ Reboot = $true; Engine = $null } }
        Remove-Item -LiteralPath $marker
    }

    $status = @{}
    foreach ($name in $script:labDependencyOrder) {
        $status[$name] = Get-LabDependencyStatus $name $assets[$name] $ProgramFiles
    }
    $plan = @(Get-LabSetupPlan $script:labDependencyOrder $status)
    if (!$receipt) {
        $existingCache = Test-Path -LiteralPath $cache -PathType Container
        if (!$existingCache) { $null = New-Item -Path $cache -ItemType Directory }
        $receipt = @{ Version = 1; Preserved = $existingCache; Uninstalling = $false; RebootBoot = ''; Packages = @{} }
    }
    $receipt.RebootBoot = ''
    Save-LabReceipt $receiptPath $receipt
    $engine = Get-LabAsset $assets.Engine $cache
    $installers = @{}
    foreach ($name in $plan) { $installers[$name] = Get-LabAsset $assets[$name] $cache }

    foreach ($name in $plan) {
        $asset = $assets[$name]
        if (@(Get-LabRegistration $asset).Count -or
            (Get-LabDependencyStatus $name $asset $ProgramFiles) -ne 'Missing') {
            throw "$name risulta gia registrato. Completa o ripristina la sua installazione prima di riprovare."
        }

        Write-Host "Preparazione di $name..."
        Assert-LabAsset $asset $installers[$name]
        $receipt.Packages[$name] = @{ State = 'Pending'; Identity = ''; Sha256 = $asset.Sha256 }
        Save-LabReceipt $receiptPath $receipt
        $desktopShortcut = $null
        if ($name -eq 'HidHide') {
            $candidate = Get-LabHidHideDesktopShortcutPath
            if ($candidate -and !(Test-Path -LiteralPath $candidate)) { $desktopShortcut = $candidate }
        }
        $process = Start-Process -FilePath $installers[$name] -ArgumentList $asset.Arguments -PassThru -Wait -WindowStyle Hidden
        $reboot = Test-LabRebootRequired $process.ExitCode $asset.ContainsKey('DriverVersion')
        $registrations = @(Get-LabRegistration $asset)
        if ($registrations.Count -eq 1) {
            $receipt.Packages[$name] = @{ State = 'Installed'; Identity = $registrations[0]; Sha256 = $asset.Sha256 }
        }
        if ($reboot) { $receipt.RebootBoot = $boot }
        Save-LabReceipt $receiptPath $receipt
        if ($desktopShortcut) { Remove-LabHidHideDesktopShortcut $desktopShortcut $ProgramFiles }
        if ($reboot) { return @{ Reboot = $true; Engine = $null } }
        if ((Get-LabDependencyStatus $name $asset $ProgramFiles) -ne 'Ready') {
            throw "$name non risulta pronto dopo il setup. Controlla i log del relativo installer."
        }
    }
    @{ Reboot = $false; Engine = $engine }
}

function Undo-LabPrerequisites([string]$ProgramFiles) {
    $cache = Get-LabCachePath $ProgramFiles
    if (!(Test-Path -LiteralPath $cache -PathType Container)) { return @{ Reboot = $false; Preserved = $false } }

    $assets = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'Lab.Dependencies.psd1')
    $receiptPath = Join-Path $cache 'dependencies.json'
    $receipt = Read-LabReceipt $receiptPath
    if (!$receipt) {
        $null = Remove-LabCache $cache $assets
        return @{ Reboot = $false; Preserved = $true }
    }

    $windows = Get-CimInstance -ClassName Win32_OperatingSystem
    $boot = Get-LabBoot $windows.LastBootUpTime
    $receipt.Uninstalling = $true
    if ($receipt.RebootBoot -eq $boot) {
        Save-LabReceipt $receiptPath $receipt
        return @{ Reboot = $true; Preserved = $receipt.Preserved }
    }
    $receipt.RebootBoot = ''
    Save-LabReceipt $receiptPath $receipt

    $order = $script:labDependencyOrder.Clone()
    [Array]::Reverse($order)
    foreach ($name in $order) {
        if (!$receipt.Packages.ContainsKey($name)) { continue }
        $asset = $assets[$name]
        $entry = $receipt.Packages[$name]
        $registrations = @(Get-LabRegistration $asset)
        $status = Get-LabDependencyStatus $name $asset $ProgramFiles
        $decision = Get-LabRemovalDecision $entry $registrations $status $asset
        if ($entry.State -eq 'Removed' -and $registrations -contains $entry.Identity) {
            $entry.State = 'Installed'
            Save-LabReceipt $receiptPath $receipt
            throw "$name risulta ancora registrato dopo il riavvio. Riprova la disinstallazione."
        }
        if ($decision -eq 'Remove') {
            Write-Host "Rimozione di $name..."
            $installer = Get-LabAsset $asset $cache
            $process = Start-Process -FilePath $installer -ArgumentList $asset.UninstallArguments -PassThru -Wait -WindowStyle Hidden
            $reboot = Test-LabRebootRequired $process.ExitCode $asset.ContainsKey('DriverVersion')
            if ($reboot) {
                $entry.State = 'Removed'
                $receipt.RebootBoot = $boot
                Save-LabReceipt $receiptPath $receipt
                return @{ Reboot = $true; Preserved = $receipt.Preserved }
            }
            if (@(Get-LabRegistration $asset) -contains $entry.Identity) {
                throw "$name risulta ancora registrato dopo la disinstallazione."
            }
        }
        if ($decision -eq 'Preserve') {
            Write-Host "Conservato $name. L'installazione registrata dal setup non corrisponde allo stato attuale."
            $receipt.Preserved = $true
        }
        $receipt.Packages.Remove($name)
        Save-LabReceipt $receiptPath $receipt
    }
    $cacheRemoved = Remove-LabCache $cache $assets
    @{ Reboot = $false; Preserved = $receipt.Preserved -or !$cacheRemoved }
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

Export-ModuleMember -Function Initialize-LabPrerequisites, Expand-LabEngine, Undo-LabPrerequisites
