; Virevent — Inno Setup 6 Per-User Windows x64 Installer Script
; Compiles via: ISCC.exe "/DMyAppVersion=0.4.0" "/DMyAppTag=v0.4.0" installer/inno/virevent.iss

#ifndef MyAppVersion
  #define MyAppVersion "0.4.0"
#endif

#ifndef MyAppTag
  #define MyAppTag "v" + MyAppVersion
#endif

#define MyAppName "Virevent"
#define MyAppPublisher "Sixelav"
#define MyAppURL "https://github.com/Sixelav/virevent"
#define MyAppGuiExeName "virevent-gui.exe"
#define MyAppTrayExeName "virevent-tray.exe"
#define MyAppCliExeName "virevent.exe"

[Setup]
; Immutable GUID identifying Virevent across upgrades — DO NOT CHANGE
AppId={{8F6D4A3E-7C2B-4E91-A5D8-3B19C0F4E27A}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}/issues
AppUpdatesURL={#MyAppURL}/releases
AppCopyright=Copyright (C) Alexis (MIT License)

; Per-User install (%LOCALAPPDATA%\Programs\Virevent) — Zero UAC / Zero admin rights required
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=commandline
DefaultDirName={autopf}\{#MyAppName}
DisableProgramGroupPage=yes

; Native 64-bit Windows 10 / 11
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0

; Visuals, licensing & solid LZMA2 deduplication across the 3 binaries
WizardStyle=modern
LicenseFile=..\..\LICENSE
SetupIconFile=..\..\assets\virevent.ico
UninstallDisplayIcon={app}\{#MyAppGuiExeName}
UninstallDisplayName={#MyAppName}
Compression=lzma2/ultra64
SolidCompression=yes

; Broadcast WM_SETTINGCHANGE ("Environment") when user PATH or registry changes
ChangesEnvironment=yes
CloseApplications=yes
RestartApplications=no

OutputDir=..\..\target\dist
OutputBaseFilename=virevent-{#MyAppTag}-windows-x64-setup

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "french"; MessagesFile: "compiler:Languages\French.isl"

[CustomMessages]
english.TaskAutostart=Start Virevent automatically when Windows starts
french.TaskAutostart=Lancer Virevent automatiquement au démarrage de Windows
english.TaskAddToPath=Add "virevent" (CLI) to your user PATH
french.TaskAddToPath=Ajouter « virevent » (CLI) au PATH utilisateur
english.RunLaunchVirevent=Launch Virevent
french.RunLaunchVirevent=Lancer Virevent
english.UninstallRemoveUserData=Do you also want to delete your saved Virevent display presets and settings (%APPDATA%\virevent)?
french.UninstallRemoveUserData=Souhaitez-vous également supprimer vos presets d'affichage et paramètres enregistrés (%APPDATA%\virevent) ?
english.DowngradeWarning=A newer version of Virevent (v%1) is already installed.%n%nDo you really want to replace it with this older version (v%2)?
french.DowngradeWarning=Une version plus récente de Virevent (v%1) est déjà installée.%n%nVoulez-vous vraiment la remplacer par cette version antérieure (v%2) ?

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked
Name: "autostart"; Description: "{cm:TaskAutostart}"; Flags: unchecked
Name: "addtopath"; Description: "{cm:TaskAddToPath}"; Flags: unchecked

[Files]
Source: "..\..\target\release\{#MyAppCliExeName}"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\target\release\{#MyAppTrayExeName}"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\target\release\{#MyAppGuiExeName}"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\CHANGELOG.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\SECURITY.md"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppGuiExeName}"; WorkingDir: "{app}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppGuiExeName}"; WorkingDir: "{app}"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Virevent"; ValueData: """{app}\{#MyAppTrayExeName}"" --background"; Flags: uninsdeletevalue; Tasks: autostart

[Run]
; Interactive install: opens the visual editor (which automatically starts virevent-tray.exe --background)
Filename: "{app}\{#MyAppGuiExeName}"; Description: "{cm:RunLaunchVirevent}"; Flags: nowait postinstall skipifsilent
; Silent install / upgrade (/SILENT or /VERYSILENT): quietly resumes the background System Tray agent & hotkeys
Filename: "{app}\{#MyAppTrayExeName}"; Parameters: "--background"; Flags: nowait skipifnotsilent

[Code]
const
  WM_CLOSE = $0010;
  TRAY_WINDOW_CLASS = 'VireventTrayMessageWindow';
  VIREVENT_MUTEXES = 'Local\VireventTray,Local\VireventGui';
  UNINSTALL_REG_SUBKEY = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\{8F6D4A3E-7C2B-4E91-A5D8-3B19C0F4E27A}_is1';
  RUN_REG_SUBKEY = 'Software\Microsoft\Windows\CurrentVersion\Run';
  RUN_REG_VALUENAME = 'Virevent';
  ENV_REG_SUBKEY = 'Environment';

function StripVersionDecorations(const V: String): String;
var
  SepIdx: Integer;
begin
  Result := Trim(V);
  if (Length(Result) > 0) and ((Result[1] = 'v') or (Result[1] = 'V')) then
    Delete(Result, 1, 1);
  SepIdx := Pos('-', Result);
  if SepIdx > 0 then
    Result := Copy(Result, 1, SepIdx - 1);
  SepIdx := Pos('+', Result);
  if SepIdx > 0 then
    Result := Copy(Result, 1, SepIdx - 1);
end;

function PopNextVersionNumber(var S: String): Integer;
var
  DotPos: Integer;
  Part: String;
begin
  if S = '' then
  begin
    Result := 0;
    Exit;
  end;

  DotPos := Pos('.', S);
  if DotPos > 0 then
  begin
    Part := Copy(S, 1, DotPos - 1);
    Delete(S, 1, DotPos);
  end
  else
  begin
    Part := S;
    S := '';
  end;

  Result := StrToIntDef(Trim(Part), 0);
end;

// Returns < 0 if V1 < V2, 0 if equal, > 0 if V1 > V2
function CompareSemVer(const V1, V2: String): Integer;
var
  S1, S2: String;
  I, N1, N2: Integer;
begin
  S1 := StripVersionDecorations(V1);
  S2 := StripVersionDecorations(V2);
  for I := 1 to 4 do
  begin
    N1 := PopNextVersionNumber(S1);
    N2 := PopNextVersionNumber(S2);
    if N1 < N2 then
    begin
      Result := -1;
      Exit;
    end
    else if N1 > N2 then
    begin
      Result := 1;
      Exit;
    end;
  end;
  Result := 0;
end;

function GetInstalledVireventVersion(): String;
begin
  Result := '';
  if not RegQueryStringValue(HKA, UNINSTALL_REG_SUBKEY, 'DisplayVersion', Result) then
  begin
    if not RegQueryStringValue(HKEY_CURRENT_USER, UNINSTALL_REG_SUBKEY, 'DisplayVersion', Result) then
      RegQueryStringValue(HKEY_LOCAL_MACHINE, UNINSTALL_REG_SUBKEY, 'DisplayVersion', Result);
  end;
  Result := Trim(Result);
end;

function InitializeSetup(): Boolean;
var
  InstalledVer: String;
  SetupVer: String;
begin
  Result := True;
  InstalledVer := GetInstalledVireventVersion();
  SetupVer := '{#MyAppVersion}';

  if (InstalledVer <> '') and (CompareSemVer(SetupVer, InstalledVer) < 0) then
  begin
    if SuppressibleMsgBox(
         FmtMessage(CustomMessage('DowngradeWarning'), [InstalledVer, SetupVer]),
         mbConfirmation,
         MB_YESNO or MB_DEFBUTTON2,
         IDNO
       ) <> IDYES then
    begin
      Result := False;
    end;
  end;
end;

procedure CloseRunningVirevent();
var
  ExistingTrayExe: String;
  ResultCode: Integer;
  TrayWnd: HWND;
  Attempts: Integer;
begin
  // Ask an existing installation's tray binary to gracefully close both virevent-gui.exe
  // (verified by process image name, never colliding with editors/Explorer) and virevent-tray.exe.
  ExistingTrayExe := ExpandConstant('{app}\{#MyAppTrayExeName}');
  if FileExists(ExistingTrayExe) then
    Exec(ExistingTrayExe, '--quit-all', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);

  TrayWnd := FindWindowByClassName(TRAY_WINDOW_CLASS);
  if TrayWnd <> 0 then
    PostMessage(TrayWnd, WM_CLOSE, 0, 0);

  Attempts := 0;
  while CheckForMutexes(VIREVENT_MUTEXES) and (Attempts < 30) do
  begin
    Sleep(100);
    Attempts := Attempts + 1;
  end;
end;

function NormalizeDirPath(const P: String): String;
begin
  Result := Trim(P);
  while (Length(Result) > 3) and (Result[Length(Result)] = '\') do
    Delete(Result, Length(Result), 1);
end;

procedure EnvAddPath(const PathToAdd: String);
var
  Target, Paths, Entry, Remaining: String;
  SepPos: Integer;
  AlreadyPresent: Boolean;
begin
  Target := NormalizeDirPath(PathToAdd);
  if Target = '' then
    Exit;

  if not RegQueryStringValue(HKEY_CURRENT_USER, ENV_REG_SUBKEY, 'Path', Paths) then
    Paths := '';

  AlreadyPresent := False;
  Remaining := Paths;
  while Remaining <> '' do
  begin
    SepPos := Pos(';', Remaining);
    if SepPos > 0 then
    begin
      Entry := Copy(Remaining, 1, SepPos - 1);
      Delete(Remaining, 1, SepPos);
    end
    else
    begin
      Entry := Remaining;
      Remaining := '';
    end;

    if CompareText(NormalizeDirPath(Entry), Target) = 0 then
    begin
      AlreadyPresent := True;
      Break;
    end;
  end;

  if not AlreadyPresent then
  begin
    if (Paths <> '') and (Paths[Length(Paths)] <> ';') then
      Paths := Paths + ';';
    Paths := Paths + Target;
    RegWriteExpandStringValue(HKEY_CURRENT_USER, ENV_REG_SUBKEY, 'Path', Paths);
  end;
end;

procedure EnvRemovePath(const PathToRemove: String);
var
  Target, Paths, NewPaths, Entry, Remaining: String;
  SepPos: Integer;
  Changed: Boolean;
begin
  Target := NormalizeDirPath(PathToRemove);
  if Target = '' then
    Exit;

  if not RegQueryStringValue(HKEY_CURRENT_USER, ENV_REG_SUBKEY, 'Path', Paths) then
    Exit;

  NewPaths := '';
  Changed := False;
  Remaining := Paths;
  while Remaining <> '' do
  begin
    SepPos := Pos(';', Remaining);
    if SepPos > 0 then
    begin
      Entry := Copy(Remaining, 1, SepPos - 1);
      Delete(Remaining, 1, SepPos);
    end
    else
    begin
      Entry := Remaining;
      Remaining := '';
    end;

    if CompareText(NormalizeDirPath(Entry), Target) = 0 then
    begin
      Changed := True;
    end
    else if Trim(Entry) <> '' then
    begin
      if NewPaths <> '' then
        NewPaths := NewPaths + ';';
      NewPaths := NewPaths + Entry;
    end;
  end;

  if Changed then
    RegWriteExpandStringValue(HKEY_CURRENT_USER, ENV_REG_SUBKEY, 'Path', NewPaths);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  NeedsRestart := False;
  CloseRunningVirevent();
  Result := '';
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
  begin
    if WizardIsTaskSelected('addtopath') then
      EnvAddPath(ExpandConstant('{app}'));
  end;
end;

function InitializeUninstall(): Boolean;
begin
  CloseRunningVirevent();
  Result := True;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  LocalCacheDir: String;
  RoamingConfigDir: String;
begin
  if CurUninstallStep = usUninstall then
  begin
    CloseRunningVirevent();
    // Guarantee cleanup even if Start with Windows was enabled inside Virevent's UI post-install
    RegDeleteValue(HKEY_CURRENT_USER, RUN_REG_SUBKEY, RUN_REG_VALUENAME);
    EnvRemovePath(ExpandConstant('{app}'));
  end
  else if CurUninstallStep = usPostUninstall then
  begin
    LocalCacheDir := ExpandConstant('{localappdata}\virevent');
    if DirExists(LocalCacheDir) then
      DelTree(LocalCacheDir, True, True, True);

    RoamingConfigDir := ExpandConstant('{userappdata}\virevent');
    if DirExists(RoamingConfigDir) and (not UninstallSilent()) then
    begin
      if SuppressibleMsgBox(
           ExpandConstant('{cm:UninstallRemoveUserData}'),
           mbConfirmation,
           MB_YESNO or MB_DEFBUTTON2,
           IDNO
         ) = IDYES then
      begin
        DelTree(RoamingConfigDir, True, True, True);
      end;
    end;
  end;
end;
