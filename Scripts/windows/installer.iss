; Inno Setup 6 script for AIBar (per-user Windows x64 installer).
; Invoked by Scripts\windows\package-desktop.ps1 -Installer:
;   ISCC.exe /DMyAppVersion=0.85.1.3 /DSourceDir=... /DOutputDir=... /DRepoRoot=... Scripts\windows\installer.iss

#ifndef MyAppVersion
  #define MyAppVersion "0.85.1.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\.build\windows-dist\AIBar"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\.build\windows-dist"
#endif
#ifndef RepoRoot
  #define RepoRoot "..\.."
#endif

[Setup]
AppId={{7E8B6C41-2A94-4F3B-9D15-8C3A4E6F1B20}
AppName=AIBar
AppVersion={#MyAppVersion}
AppVerName=AIBar {#MyAppVersion}
VersionInfoVersion={#MyAppVersion}
AppPublisher=AIBar
AppPublisherURL=https://github.com/gitjay3/AIBar
AppSupportURL=https://github.com/gitjay3/AIBar/issues
AppUpdatesURL=https://github.com/gitjay3/AIBar/releases
DefaultDirName={autopf}\AIBar
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.18362
OutputDir={#OutputDir}
OutputBaseFilename=AIBar-{#MyAppVersion}-windows-x64-setup
SetupIconFile={#RepoRoot}\Integrations\Linux\icon.ico
UninstallDisplayIcon={app}\AIBar.exe
UninstallDisplayName=AIBar
Compression=lzma2
SolidCompression=yes
WizardStyle=modern dynamic
LanguageDetectionMethod=uilanguage
ShowLanguageDialog=no
CloseApplications=yes
CloseApplicationsFilter=*.exe,*.dll
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "korean"; MessagesFile: "compiler:Languages\Korean.isl"

[CustomMessages]
english.StartupGroup=Startup:
korean.StartupGroup=시작 옵션:
english.AutostartTask=Start AIBar when Windows starts
korean.AutostartTask=Windows 시작 시 AIBar 자동 실행

[Tasks]
Name: "autostart"; Description: "{cm:AutostartTask}"; GroupDescription: "{cm:StartupGroup}"
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
; AppUserModelID must match kToastAppId in Integrations/Linux/main.cpp: Windows ties toasts and taskbar
; identity to it. The app also registers the ID under HKCU itself, so the portable zip gets toasts too.
Name: "{autoprograms}\AIBar"; Filename: "{app}\AIBar.exe"; AppUserModelID: "AIBar.Desktop"
Name: "{autodesktop}\AIBar"; Filename: "{app}\AIBar.exe"; AppUserModelID: "AIBar.Desktop"; Tasks: desktopicon

[UninstallDelete]
; Toast icon written by AIBar.exe at startup (its AppUserModelId registry key is removed below).
Type: files; Name: "{localappdata}\codexbar-desktop\toast-icon.png"

[Registry]
; Matches DesktopController::setLaunchAtLogin() so Settings reflects this choice.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "AIBar"; ValueData: """{app}\AIBar.exe"" --background"; Flags: uninsdeletevalue; Tasks: autostart
; Toast registration (AIBar.exe rewrites it at every start); removed on uninstall.
Root: HKCU; Subkey: "Software\Classes\AppUserModelId\AIBar.Desktop"; Flags: uninsdeletekey

[Run]
Filename: "{app}\AIBar.exe"; Parameters: "--settings"; Description: "{cm:LaunchProgram,AIBar}"; Flags: nowait postinstall skipifsilent

[Code]
procedure FixCheckListBox(List: TNewCheckListBox);
begin
  // Prevent TNewCheckListBox checkboxes from clipping at the left edge on High-DPI Windows 11.
  List.Offset := ScaleX(6);
  List.MinItemHeight := ScaleY(24);
end;

procedure InitializeWizard;
begin
  FixCheckListBox(WizardForm.TasksList);
  FixCheckListBox(WizardForm.RunList);
end;

procedure StopRunningAIBar(const AppDir: string);
var
  ExePath: string;
  ResultCode: Integer;
begin
  ExePath := AddBackslash(AppDir) + 'AIBar.exe';
  if FileExists(ExePath) then
  begin
    if Exec(ExePath, '--quit', '', SW_HIDE, ewWaitUntilTerminated, ResultCode) then
      Sleep(400);
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  StopRunningAIBar(ExpandConstant('{app}'));
  Result := '';
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
  begin
    StopRunningAIBar(ExpandConstant('{app}'));
  end
  else if CurUninstallStep = usPostUninstall then
  begin
    RegDeleteValue(HKEY_CURRENT_USER, 'Software\Microsoft\Windows\CurrentVersion\Run', 'AIBar');
    RegDeleteValue(HKEY_CURRENT_USER, 'Software\Microsoft\Windows\CurrentVersion\Run', 'CodexBar');
  end;
end;
