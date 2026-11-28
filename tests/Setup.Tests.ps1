#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$module = Import-Module (Join-Path $repo 'deploy\DSWinUnlock-Lab.psm1') -Force -PassThru

& $module {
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
}

Remove-Module $module
