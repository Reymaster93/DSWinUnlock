[Setup]
AppId=DSWinUnlock.Setup
AppName=DSWinUnlock
AppVersion={#AppVersion}
VersionInfoVersion={#AppVersion}
DefaultDirName={commonpf64}\DSWinUnlock
UninstallFilesDir={commonpf64}\DSWinUnlock Setup
UninstallDisplayIcon={app}\DSWinUnlock.exe
OutputDir={#InstallerOutput}
OutputBaseFilename=DSWinUnlock-Setup-{#AppVersion}-win-x64
SetupIconFile=..\assets\DSWinUnlock.ico
ArchitecturesAllowed=x64os
ArchitecturesInstallIn64BitMode=x64os
MinVersion=10.0.26100
PrivilegesRequired=admin
DisableDirPage=yes
DisableProgramGroupPage=yes
CloseApplications=no
SetupMutex=DSWinUnlock.Installer
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "italian"; MessagesFile: "compiler:Languages\Italian.isl"

[Tasks]
Name: "desktopicon"; Description: "Crea un collegamento sul desktop per tutti gli utenti"; Flags: unchecked

[Files]
Source: "{#PayloadDir}\*"; DestDir: "{tmp}\payload"; Flags: dontcopy recursesubdirs

[Icons]
Name: "{commonprograms}\DSWinUnlock"; Filename: "{app}\DSWinUnlock.exe"; WorkingDir: "{app}"
Name: "{commondesktop}\DSWinUnlock"; Filename: "{app}\DSWinUnlock.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\DSWinUnlock.exe"; Description: "Apri DSWinUnlock"; WorkingDir: "{app}"; Flags: postinstall nowait skipifsilent unchecked runasoriginaluser

[Code]
function InitializeSetup: Boolean;
begin
  Result := not RegValueExists(HKLM64,
    'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\DSWinUnlock.Setup_is1',
    'UninstallString');
  if not Result then
    SuppressibleMsgBox('DSWinUnlock è già installato. Per installare un''altra versione, rimuovi prima quella esistente da Impostazioni > App > App installate.',
      mbInformation, MB_OK, IDOK);
end;

function RunSetupScript(const Directory, Mode, Options: String): Integer;
var
  ErrorLog, Parameters, Details: String;
  Lines: TStringList;
begin
  ErrorLog := ExpandConstant('{tmp}\DSWinUnlock-error.txt');
  Parameters := '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File ' +
    AddQuotes(Directory + '\DSWinUnlock-Setup.ps1') + ' -Mode ' + Mode +
    ' -ErrorLog ' + AddQuotes(ErrorLog) + Options;

  if not Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
    Parameters, ExpandConstant('{sys}'), SW_HIDE, ewWaitUntilTerminated, Result) then
    RaiseException('Impossibile avviare PowerShell. ' + SysErrorMessage(Result));

  if (Result <> 0) and (Result <> 2) and (Result <> 3010) then
  begin
    Details := '';
    Lines := TStringList.Create;
    try
      if FileExists(ErrorLog) then
      begin
        Lines.LoadFromFile(ErrorLog);
        Details := Trim(Lines.Text);
      end;
    finally
      Lines.Free;
    end;
    if Details = '' then
      Details := 'Codice di uscita ' + IntToStr(Result) + '.';
    RaiseException(Details);
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  if CompareText(WizardDirValue, ExpandConstant('{commonpf64}\DSWinUnlock')) <> 0 then
  begin
    Result := 'DSWinUnlock deve essere installato nella cartella Programmi.';
    exit;
  end;

  Result := '';
  WizardForm.PreparingLabel.Caption := 'Preparazione di DSWinUnlock. Il setup può scaricare e installare i prerequisiti.';
  WizardForm.PreparingLabel.Update;
  try
    ExtractTemporaryFiles('{tmp}\payload\*');
    case RunSetupScript(ExpandConstant('{tmp}\payload'), 'LabInstall',
                        ' -InstallerVersion {#AppVersion}') of
      0: ;
      3010:
        begin
          NeedsRestart := True;
          Result := 'Riavvia Windows e avvia di nuovo questo installer per completare l''installazione.';
        end;
    else
      Result := 'Impossibile completare l''installazione.';
    end;
  except
    Result := GetExceptionMessage;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep <> usUninstall then
    exit;

  { A previous run may have removed the payload before Inno finished. }
  if not DirExists(ExpandConstant('{app}')) then
    exit;

  case RunSetupScript(ExpandConstant('{app}'), 'Uninstall', '') of
    0: ;
    2: SuppressibleMsgBox('Le dipendenze di origine incerta o sostituite sono state conservate.',
         mbInformation, MB_OK, IDOK);
    3010: RaiseException('Riavvia Windows, poi torna in Impostazioni > App > App installate e seleziona di nuovo Disinstalla.');
  end;
end;
