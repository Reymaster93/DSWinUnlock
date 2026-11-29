#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$module = Import-Module (Join-Path $repo 'deploy\DSWinUnlock-Lab.psm1') -Force -PassThru

& $module {
    param($Repo)

    function Assert-Test([bool]$Condition, [string]$Message) {
        if (!$Condition) { throw $Message }
    }
    function Assert-Fails([scriptblock]$Action, [string]$Message) {
        $failed = $false
        try { & $Action | Out-Null } catch { $failed = $true }
        Assert-Test $failed $Message
    }

    $profiles = Get-LabProfileFiles
    $settings = [xml]$profiles['Profiles.xml']
    $pin = [xml]$profiles['Profiles/DSWinUnlock-PIN.xml']
    Assert-Test ($settings.Profile.Controller1 -eq 'DSWinUnlock-PIN' -and
        $settings.Profile.Controller8 -eq 'DSWinUnlock-PIN' -and
        $settings.Profile.DeviceOptions.DualSenseSupportSettings.Enabled -eq 'True' -and
        $settings.Profile.DeviceOptions.DS4SupportSettings.Enabled -eq 'True' -and
        $settings.Profile.CheckWhen -eq '0' -and
        $pin.DS4Windows.OutputContDevice -eq 'X360' -and
        $pin.DS4Windows.DinputOnly -eq 'False' -and
        ([xml]$profiles['Auto Profiles.xml']).DocumentElement.Name -eq 'Programs') 'Profilo portatile incompleto.'
    'PASS profilo DS4 e DualSense dedicato con output X360'

    $reference = @{ BuildNumber = '26100'; ProductType = 1 }
    Assert-LabHost $reference 9 @()
    Assert-Fails { Assert-LabHost $reference 9 @('DS4Windows-Manager') } 'Configurazione operativa accettata.'
    Assert-Fails { Assert-LabHost $reference 12 @() } 'ARM64 accettato.'
    'PASS il controllo host rifiuta configurazione operativa e architettura non idonea'

    $order = 'VisualCpp', 'DesktopRuntime', 'ViGEmBus', 'HidHide'
    $state = @{ VisualCpp = 'Ready'; DesktopRuntime = 'Missing'; ViGEmBus = 'Ready'; HidHide = 'Missing' }
    $plan = @(Get-LabSetupPlan $order $state)
    Assert-Test (($plan -join ',') -eq 'DesktopRuntime,HidHide') 'Riutilizzo o ordine errato.'
    $state['HidHide'] = 'Conflict'
    Assert-Fails { Get-LabSetupPlan $order $state } 'Conflitto di un driver ignorato.'
    'PASS pianificazione dei soli componenti mancanti e blocco del conflitto'

    Assert-Test (!(Test-LabRebootRequired 0 $false)) 'Riavvio spurio dopo installazione runtime.'
    Assert-Test (Test-LabRebootRequired 0 $true) 'Riavvio del driver non rilevato.'
    Assert-Test (Test-LabRebootRequired 3010 $false) 'Codice 3010 non rilevato.'
    Assert-Fails { Test-LabRebootRequired 1603 $true } 'Errore installer trattato come successo.'
    'PASS classificazione di successo, richiesta di riavvio ed errore'

    $temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    $fixture = [IO.Path]::GetFullPath((Join-Path $temp ('DSWinUnlock-lab-tests-' + [Guid]::NewGuid().ToString('N'))))
    Assert-Test ($fixture.StartsWith($temp, [StringComparison]::OrdinalIgnoreCase)) 'Percorso di test non valido.'
    $null = New-Item -ItemType Directory -Path $fixture
    try {
        $assets = Import-PowerShellDataFile -LiteralPath (Join-Path $Repo 'deploy\Lab.Dependencies.psd1')
        $shortcut = Join-Path $fixture 'HidHide Configuration Client.lnk'
        $client = Join-Path $fixture 'Nefarius Software Solutions\HidHide\x64\HidHideClient.exe'
        $script:labFixture = @{
            Boot = [datetime]::new(2026, 1, 1)
            Status = @{ VisualCpp = 'Ready'; DesktopRuntime = 'Missing'; ViGEmBus = 'Missing'; HidHide = 'Missing' }
            Registrations = @{ VisualCpp = 'preexisting'; DesktopRuntime = ''; ViGEmBus = ''; HidHide = '' }
            Names = @{}
            Events = [Collections.Generic.List[string]]::new()
            FailRemoval = $false
            Shortcut = $shortcut
            Client = $client
        }
        foreach ($name in $order) { $script:labFixture.Names[$assets[$name].Name] = $name }
        function script:Get-CimInstance([string]$ClassName) {
            if ($ClassName -eq 'Win32_OperatingSystem') {
                return @{ BuildNumber = '26100'; ProductType = 1; LastBootUpTime = $script:labFixture.Boot }
            }
            if ($ClassName -eq 'Win32_Processor') { return @{ Architecture = 9 } }
            throw "Richiesta CIM inattesa nel test: $ClassName"
        }
        function script:Get-ScheduledTask { }
        function script:Test-Path([string]$LiteralPath, [string]$PathType) {
            if ($LiteralPath -like '*\systemprofile\*') { return $false }
            Microsoft.PowerShell.Management\Test-Path @PSBoundParameters
        }
        function script:Get-LabDependencyStatus([string]$Name) { $script:labFixture.Status[$Name] }
        function script:Get-LabRegistration([hashtable]$Asset) {
            $id = $script:labFixture.Registrations[$script:labFixture.Names[$Asset.Name]]
            if ($id) { $id }
        }
        function script:Assert-LabAsset { }
        function script:Get-LabAsset([hashtable]$Asset, [string]$Cache) { Join-Path $Cache $Asset.Name }
        function script:Get-LabHidHideDesktopShortcutPath { $script:labFixture.Shortcut }
        function script:New-Object {
            [CmdletBinding()]
            param([string]$ComObject)
            if ($ComObject -ne 'WScript.Shell') { throw "Oggetto COM inatteso nel test: $ComObject" }
            [pscustomobject]@{} | Add-Member -MemberType ScriptMethod -Name CreateShortcut -PassThru -Value {
                param($Path)
                @{ TargetPath = [IO.File]::ReadAllText($Path) }
            }
        }
        function script:Start-Process($FilePath, $ArgumentList, [switch]$PassThru, [switch]$Wait, $WindowStyle) {
            $name = $script:labFixture.Names[[IO.Path]::GetFileName($FilePath)]
            if ($ArgumentList -match '/uninstall|/x ') {
                $script:labFixture.Events.Add("Remove $name")
                if ($script:labFixture.FailRemoval) { return @{ ExitCode = 1603 } }
                $script:labFixture.Status[$name] = 'Missing'
                $script:labFixture.Registrations[$name] = ''
            }
            else {
                $script:labFixture.Events.Add("Install $name")
                $script:labFixture.Status[$name] = 'Ready'
                $script:labFixture.Registrations[$name] = "installed-$name"
                if ($name -eq 'HidHide' -and ![IO.File]::Exists($script:labFixture.Shortcut)) {
                    [IO.File]::WriteAllText($script:labFixture.Shortcut, $script:labFixture.Client)
                }
            }
            @{ ExitCode = 0 }
        }

        $cache = Join-Path $fixture 'DSWinUnlock-LabCache'
        $receiptPath = Join-Path $cache 'dependencies.json'
        $step = Initialize-LabPrerequisites $fixture
        $receipt = Read-LabReceipt $receiptPath
        Assert-Test ($step.Reboot -and ($script:labFixture.Events -join ',') -eq 'Install DesktopRuntime,Install ViGEmBus' -and
            $receipt.Packages.Count -eq 2 -and !$receipt.Packages.ContainsKey('VisualCpp')) 'Registro delle dipendenze installate incompleto.'

        $script:labFixture.Boot = $script:labFixture.Boot.AddDays(1)
        Assert-Test ((Initialize-LabPrerequisites $fixture).Reboot) 'Il riavvio dopo il secondo driver e stato perso.'
        Assert-Test (!(Test-Path -LiteralPath $shortcut)) 'Collegamento di HidHide creato durante il setup rimasto sul desktop.'
        Assert-Test ((Undo-LabPrerequisites $fixture).Reboot) 'Avvio di una rimozione prima del riavvio richiesto.'
        Assert-Fails { Initialize-LabPrerequisites $fixture } 'Reinstallazione consentita durante una rimozione.'
        'PASS registro delle sole dipendenze aggiunte e ripresa del setup dopo il riavvio'

        $script:labFixture.Boot = $script:labFixture.Boot.AddDays(1)
        $script:labFixture.FailRemoval = $true
        Assert-Fails { Undo-LabPrerequisites $fixture } 'Errore del disinstallatore trattato come successo.'
        Assert-Test ((Read-LabReceipt $receiptPath).Packages.HidHide.State -eq 'Installed') 'Registro perso dopo un errore.'
        $script:labFixture.FailRemoval = $false
        $script:labFixture.Registrations.ViGEmBus = 'changed-ViGEmBus'
        $script:labFixture.Events.Clear()
        Assert-Test ((Undo-LabPrerequisites $fixture).Reboot) 'Riavvio dopo la rimozione del driver non rilevato.'
        Assert-Test ((Undo-LabPrerequisites $fixture).Reboot) 'Rimozione proseguita prima del riavvio.'
        $script:labFixture.Boot = $script:labFixture.Boot.AddDays(1)
        $step = Undo-LabPrerequisites $fixture
        Assert-Test (!$step.Reboot -and $step.Preserved -and !(Test-Path -LiteralPath $cache) -and
            ($script:labFixture.Events -join ',') -eq 'Remove HidHide,Remove DesktopRuntime') 'Rimozione o conservazione delle dipendenze errata.'
        'PASS rimozione in ordine inverso, ripresa dopo errore e conservazione dei componenti preesistenti o cambiati'

        $null = New-Item -ItemType Directory -Path $cache
        $legacyFile = Join-Path $cache $assets.Engine.Name
        $unknownFile = Join-Path $cache 'backup.txt'
        [IO.File]::WriteAllText($legacyFile, 'fixture')
        [IO.File]::WriteAllText($unknownFile, 'fixture')
        $script:labFixture.Events.Clear()
        $step = Undo-LabPrerequisites $fixture
        Assert-Test (!$step.Reboot -and $step.Preserved -and !$script:labFixture.Events.Count -and
            !(Test-Path -LiteralPath $legacyFile) -and (Test-Path -LiteralPath $unknownFile)) 'Pulizia della cache legacy errata.'
        'PASS cache legacy rimossa senza toccare i componenti condivisi o i file estranei'

        [IO.File]::WriteAllText($shortcut, 'AltraApp.exe')
        Remove-LabHidHideDesktopShortcut $shortcut $fixture
        Assert-Test ((Get-Content -Raw -LiteralPath $shortcut) -eq 'AltraApp.exe') 'Rimosso un collegamento omonimo con una destinazione diversa.'
        [IO.File]::WriteAllText($shortcut, $client)
        $script:labFixture.Status.DesktopRuntime = 'Ready'
        $step = Initialize-LabPrerequisites $fixture
        Assert-Test ($step.Reboot -and (Get-Content -Raw -LiteralPath $shortcut) -eq $client) 'Rimosso un collegamento di HidHide preesistente.'
        'PASS rimozione del solo collegamento desktop di HidHide creato dal setup'
    }
    finally { Remove-Item -LiteralPath $fixture -Recurse -Force }
} $repo

Remove-Module $module

$uninstall = Import-Module (Join-Path $repo 'deploy\DSWinUnlock-Uninstall.psm1') -Force -PassThru
$temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
$fixture = [IO.Path]::GetFullPath((Join-Path $temp ('DSWinUnlock-tests-' + [Guid]::NewGuid().ToString('N'))))
if (!$fixture.StartsWith($temp, [StringComparison]::OrdinalIgnoreCase)) { throw 'Percorso di test non valido.' }
$null = New-Item -ItemType Directory -Path $fixture
try {
    & $uninstall {
        param($Root)

        function Assert-Test([bool]$Condition, [string]$Message) {
            if (!$Condition) { throw $Message }
        }
        $destination = Join-Path $Root 'DSWinUnlock'
        $service = Join-Path $destination 'Service\DSWinUnlock.Service.exe'
        $journal = Join-Path $destination 'Service\visibility.json'
        $null = New-Item -Path (Split-Path -Parent $service) -ItemType Directory
        $null = New-Item -Path (Join-Path $destination 'Engine') -ItemType Directory
        foreach ($path in $service, $journal, (Join-Path $destination 'DSWinUnlock.exe'),
            (Join-Path $destination 'Engine\DS4Windows.exe')) {
            [IO.File]::WriteAllText($path, 'fixture')
        }
        $script:fixtureState = @{
            Service = @{ PathName = '"' + $service + '" --service'; State = 'Running'; StartMode = 'Auto' }
            Events = [Collections.Generic.List[string]]::new()
            RestoreFails = $true
            DeletePending = $true
            Journal = $journal
        }
        function script:Wait-ForInstalledApp { }
        function script:Get-DSWinUnlockService { $script:fixtureState.Service }
        function script:Stop-DSWinUnlockService {
            $script:fixtureState.Events.Add('Stop')
            $script:fixtureState.Service.State = 'Stopped'
            $script:fixtureState.Service.StartMode = 'Disabled'
        }
        function script:Restore-DSWinUnlockVisibility {
            $script:fixtureState.Events.Add('Restore')
            if ($script:fixtureState.RestoreFails) { throw 'Recupero simulato non riuscito.' }
            [IO.File]::Delete($script:fixtureState.Journal)
        }
        function script:Remove-DSWinUnlockService {
            $script:fixtureState.Events.Add('Delete')
            if ($script:fixtureState.DeletePending) { return $false }
            $script:fixtureState.Service = $null
            $true
        }

        $expectedCommand = $script:fixtureState.Service.PathName
        $script:fixtureState.Service.PathName = 'other.exe'
        $failed = $false
        try { Remove-DSWinUnlockInstallation $Root $Root 0 | Out-Null } catch { $failed = $true }
        Assert-Test ($failed -and !$script:fixtureState.Events.Count -and (Test-Path -LiteralPath $journal)) `
            'Servizio con nome uguale e percorso diverso accettato.'
        'PASS un servizio omonimo con percorso diverso viene conservato'

        $script:fixtureState.Service.PathName = $expectedCommand
        $failed = $false
        try { Remove-DSWinUnlockInstallation $Root $Root 0 | Out-Null } catch { $failed = $true }
        Assert-Test ($failed -and ($script:fixtureState.Events -join ',') -eq 'Stop,Restore' -and
            (Test-Path -LiteralPath $journal)) 'Registro rimosso dopo ripristino fallito.'
        'PASS ripristino fallito conserva servizio e registro'

        $script:fixtureState.Events.Clear()
        $script:fixtureState.RestoreFails = $false
        $result = Remove-DSWinUnlockInstallation $Root $Root 0
        Assert-Test ($result -eq 3010 -and ($script:fixtureState.Events -join ',') -eq 'Restore,Delete' -and
            (Test-Path -LiteralPath $destination)) 'Rimozione in sospeso non ripetibile dopo il riavvio.'
        'PASS dopo arresto e ripristino i file restano disponibili per completare la rimozione'

        $script:fixtureState.DeletePending = $false
        $result = Remove-DSWinUnlockInstallation $Root $Root 0
        Assert-Test ($result -eq 2 -and !(Test-Path -LiteralPath $destination)) 'Disinstallazione legacy incompleta.'
        Assert-Test ((Remove-DSWinUnlockInstallation $Root $Root 0) -eq 0) 'Disinstallazione non idempotente.'
        'PASS rimozione legacy segnala le dipendenze incerte e puo essere ripetuta'
    } $fixture
}
finally {
    Remove-Module $uninstall
    Remove-Item -LiteralPath $fixture -Recurse -Force
}
