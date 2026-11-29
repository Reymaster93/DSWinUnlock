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

[Messages]
italian.PrepareToInstallNeedsRestart=Vuoi riavviare Windows ora?

[Tasks]
Name: "desktopicon"; Description: "Crea un collegamento sul desktop per tutti gli utenti"; Flags: unchecked

[Dirs]
Name: "{commonpf64}\DSWinUnlock Setup"; Flags: uninsalwaysuninstall

[Files]
Source: "{#PayloadDir}\*"; DestDir: "{tmp}\payload"; Flags: dontcopy recursesubdirs

[Icons]
Name: "{commonprograms}\DSWinUnlock"; Filename: "{app}\DSWinUnlock.exe"; WorkingDir: "{app}"
Name: "{commondesktop}\DSWinUnlock"; Filename: "{app}\DSWinUnlock.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\DSWinUnlock.exe"; Description: "Apri DSWinUnlock"; WorkingDir: "{app}"; Flags: postinstall nowait skipifsilent unchecked runasoriginaluser

[UninstallDelete]
Type: files; Name: "{commonpf64}\DSWinUnlock Setup\DSWinUnlock-Resume-*.exe"

[Code]
const
  RunOnceKey = 'Software\Microsoft\Windows\CurrentVersion\RunOnce';
  RunOnceValue = 'DSWinUnlock Setup Resume';
  ResumeFilePrefix = 'DSWinUnlock-Resume-';

var
  ResumingSetup: Boolean;

function CopyInstallerFile(const Source, Destination: String; FailIfExists: Integer): Integer;
  external 'CopyFileW@kernel32.dll stdcall setuponly';

function ResumeDirectory: String;
begin
  Result := ExpandConstant('{commonpf64}\DSWinUnlock Setup');
end;

function IsResumeCopy(const FileName: String): Boolean;
begin
  Result := (CompareText(ExtractFileDir(FileName), ResumeDirectory) = 0) and
    (Pos(ResumeFilePrefix, ExtractFileName(FileName)) = 1) and
    (CompareText(ExtractFileExt(FileName), '.exe') = 0);
end;

function PendingResumeCopy: String;
var
  Command: String;
  ClosingQuote: Integer;
begin
  Result := '';
  if not RegQueryStringValue(HKLM64, RunOnceKey, RunOnceValue, Command) then
    exit;
  if Copy(Command, 1, 1) <> '"' then
    exit;
  Delete(Command, 1, 1);
  ClosingQuote := Pos('"', Command);
  if ClosingQuote > 0 then
    Result := Copy(Command, 1, ClosingQuote - 1);
end;

procedure RemoveResumeCopy(const FileName: String);
begin
  if not IsResumeCopy(FileName) or not FileExists(FileName) then
    exit;
  if not DeleteFile(FileName) then
  begin
    try
      RestartReplace(FileName, '');
    except
      Log(GetExceptionMessage);
    end;
  end;
end;

function ScheduleSetupResume: Boolean;
var
  Source, ResumeCopy, PreviousCopy, Command: String;
  Copied: Boolean;
begin
  Result := False;
  Source := ExpandConstant('{srcexe}');
  ResumeCopy := Source;
  Copied := not IsResumeCopy(Source);
  if Copied then
    ResumeCopy := AddBackslash(ResumeDirectory) + ResumeFilePrefix +
      ExtractFileName(ExpandConstant('{tmp}')) + '.exe';
  Command := AddQuotes(ResumeCopy) + ' /SP- /DSWinUnlockResume=1 /TASKS="' +
    WizardSelectedTasks(False) + '"';
  if Length(Command) > 260 then
  begin
    Log('The setup resume command is too long for RunOnce.');
    exit;
  end;

  PreviousCopy := PendingResumeCopy;
  if Copied then
  begin
    { RunOnce must never point to a setup in a user's Downloads folder. }
    if not ForceDirectories(ResumeDirectory) then
    begin
      Log('Could not create the setup resume directory.');
      exit;
    end;
    { The script FileCopy function cannot copy the source setup executable. }
    if CopyInstallerFile(Source, ResumeCopy, 1) = 0 then
    begin
      Log('Could not copy the installer for resume: ' + SysErrorMessage(DLLGetLastError));
      exit;
    end;
  end;
  Result := RegWriteStringValue(HKLM64, RunOnceKey, RunOnceValue, Command);
  if Result then
  begin
    if CompareText(PreviousCopy, ResumeCopy) <> 0 then
      RemoveResumeCopy(PreviousCopy);
  end
  else
  begin
    Log('Could not register the setup resume command.');
    if Copied then
      RemoveResumeCopy(ResumeCopy);
  end;
end;

function InitializeSetup: Boolean;
begin
  ResumingSetup := (ExpandConstant('{param:DSWinUnlockResume|0}') = '1') and
    IsResumeCopy(ExpandConstant('{srcexe}'));
  Result := not RegValueExists(HKLM64,
    'SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\DSWinUnlock.Setup_is1',
    'UninstallString');
  if not Result then
    SuppressibleMsgBox('DSWinUnlock è già installato. Per installare un''altra versione, rimuovi prima quella esistente da Impostazioni > App > App installate.',
      mbInformation, MB_OK, IDOK);
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := ResumingSetup and ((PageID = wpSelectTasks) or (PageID = wpReady));
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  PendingCopy: String;
begin
  if CurStep <> ssDone then
    exit;
  PendingCopy := PendingResumeCopy;
  if IsResumeCopy(PendingCopy) then
    if RegDeleteValue(HKLM64, RunOnceKey, RunOnceValue) then
      RemoveResumeCopy(PendingCopy);
end;

procedure DeinitializeSetup;
var
  Source: String;
begin
  Source := ExpandConstant('{srcexe}');
  if IsResumeCopy(Source) then
    if CompareText(Source, PendingResumeCopy) <> 0 then
      RemoveResumeCopy(Source);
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
          if not WizardSilent then
            if ScheduleSetupResume then
              Result := 'Il setup riprenderà al prossimo accesso a Windows con un account amministratore.';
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
