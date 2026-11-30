; TaskManagerPlus installer (Inno Setup 6). Build with tools\installer\build-installer.ps1,
; which passes AppVersion and SourceDir. Nothing here downloads anything.
;
; Install modes (chosen on the first wizard page, or /CURRENTUSER and /ALLUSERS):
;   Just me (default, no admin): installs to %LOCALAPPDATA%\Programs\TaskManagerPlus. The
;     "portable" task (on by default) creates SystemInformer.exe.settings.json in the install
;     folder, which puts the app in portable mode: settings and the plugin data files
;     (tmp-rules.json, tmp-history.bin, tmp-trends.bin, ...) all live next to the exe.
;     Existing files from %APPDATA%\TaskManagerPlus are copied in once; the originals are
;     left as they are.
;   All users (admin): installs to Program Files. Program Files is not writable for normal
;     users, so there settings and data stay per user in %APPDATA%\TaskManagerPlus. If the
;     folder is changed to one outside Program Files and Windows (for example C:\Utilities),
;     the "portable" task is offered in this mode too.
; In both modes the install folder can be changed on the "Select Destination Location" page
; or with /DIR="...".

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\bin\Release64"
#endif
#ifndef RepoDir
  #define RepoDir "..\.."
#endif
#ifndef OutputDir
  #define OutputDir "..\..\build\output"
#endif

#define AppName "TaskManagerPlus"
#define AppExe "SystemInformer.exe"
#define PortableSettings "SystemInformer.exe.settings.json"
#define IfeoKey "SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\taskmgr.exe"

#ifndef AppGuid
  #define AppGuid "6B1E3C52-8F0A-4D47-9C2E-5A7D0F3B91C4"
#endif

[Setup]
; "{{" is a literal "{" in Inno, so the closing "}" must be written too: the AppId must stay
; exactly {6B1E3C52-...} or upgrades from 0.1.0 register as a second app.
AppId={{{#AppGuid}}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=sethdtwigg
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
DisableDirPage=no
UsePreviousAppDir=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog commandline
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
CloseApplications=yes
RestartApplications=no
SetupIconFile={#RepoDir}\SystemInformer\resources\application.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
LicenseFile={#RepoDir}\LICENSE.txt
OutputDir={#OutputDir}
OutputBaseFilename={#AppName}-{#AppVersion}-setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "portable"; Description: "Keep settings and data in the install folder (recommended)"; Check: PortableAllowed
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\{#AppExe}"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#SourceDir}\plugins\*.dll"; DestDir: "{app}\plugins"; Flags: ignoreversion
Source: "{#SourceDir}\Resources\*"; DestDir: "{app}\Resources"; Flags: ignoreversion recursesubdirs
Source: "{#RepoDir}\README.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#RepoDir}\LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#RepoDir}\COPYRIGHT.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#RepoDir}\NOTICE.txt"; DestDir: "{app}"; Flags: ignoreversion

; One-time copy of existing per-user settings and data into the install folder (portable task
; only). Never overwrites, never deletes the originals, and is not removed by the uninstaller
; automatically (it asks; see [Code]).
Source: "{userappdata}\{#AppName}\settings.json"; DestDir: "{app}"; DestName: "{#PortableSettings}"; Tasks: portable; Flags: external skipifsourcedoesntexist onlyifdoesntexist uninsneveruninstall
Source: "{userappdata}\{#AppName}\usernotesdb.xml"; DestDir: "{app}"; Tasks: portable; Flags: external skipifsourcedoesntexist onlyifdoesntexist uninsneveruninstall
Source: "{userappdata}\{#AppName}\tmp-*.json"; DestDir: "{app}"; Tasks: portable; Flags: external skipifsourcedoesntexist onlyifdoesntexist uninsneveruninstall
Source: "{userappdata}\{#AppName}\tmp-*.bin"; DestDir: "{app}"; Tasks: portable; Flags: external skipifsourcedoesntexist onlyifdoesntexist uninsneveruninstall

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[Code]
const
  EmptySettings = '{}';

function IsUnder(const Path, Root: String): Boolean;
var
  R: String;
begin
  R := AddBackslash(Lowercase(Root));
  Result := (Length(R) > 1) and (Copy(AddBackslash(Lowercase(Path)), 1, Length(R)) = R);
end;

// Portable mode needs a folder the user can write to. Per-user installs always qualify. An
// all-users install qualifies only outside Program Files and Windows: folders created at the
// root of a drive (such as C:\Utilities) are writable for signed-in users by default.
function PortableAllowed(): Boolean;
var
  Dir: String;
begin
  Result := not IsAdminInstallMode();
  if Result then
    Exit;
  Dir := WizardDirValue();
  Result := not (IsUnder(Dir, ExpandConstant('{commonpf64}')) or
                 IsUnder(Dir, ExpandConstant('{commonpf32}')) or
                 IsUnder(Dir, ExpandConstant('{win}')));
end;

function IfeoPointsHere(): Boolean;
var
  Debugger: String;
begin
  Result := False;
  if RegQueryStringValue(HKLM, '{#IfeoKey}', 'Debugger', Debugger) then
    Result := Pos(Lowercase(ExpandConstant('{app}\')), Lowercase(Debugger)) > 0;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  SettingsFile: String;
begin
  if (CurStep = ssPostInstall) and WizardIsTaskSelected('portable') then
  begin
    // Portable mode needs the settings file to exist; '{}' is what the app itself writes on reset.
    SettingsFile := ExpandConstant('{app}\{#PortableSettings}');
    if not FileExists(SettingsFile) then
      SaveStringToFile(SettingsFile, EmptySettings, False);
  end;
end;

function InitializeUninstall(): Boolean;
begin
  Result := True;
  // Ctrl+Shift+Esc replacement is an HKLM value; a per-user uninstall cannot remove it.
  if IfeoPointsHere() and not IsAdminInstallMode() and not UninstallSilent() then
    Result := MsgBox('Ctrl+Shift+Esc is currently set to open TaskManagerPlus from this folder.' + #13#10#13#10 +
      'Before uninstalling, open TaskManagerPlus > Options and choose "Restore default..." ' +
      'so Task Manager keeps working.' + #13#10#13#10 +
      'Uninstall anyway?', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  DataDir: String;
  Portable: Boolean;
begin
  if (CurUninstallStep = usUninstall) and IsAdminInstallMode() and IfeoPointsHere() then
    RegDeleteValue(HKLM, '{#IfeoKey}', 'Debugger');

  if CurUninstallStep = usPostUninstall then
  begin
    Portable := FileExists(ExpandConstant('{app}\{#PortableSettings}'));
    if Portable then
      DataDir := ExpandConstant('{app}')
    else
      DataDir := ExpandConstant('{userappdata}\{#AppName}');

    if DirExists(DataDir) and not UninstallSilent() then
      if MsgBox('Also delete your TaskManagerPlus settings and data (rules, history, trends) in' + #13#10 +
        DataDir + '?', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
      begin
        if Portable then
        begin
          // The install folder may be shared (the user picked it), so delete only our own files.
          DeleteFile(DataDir + '\{#PortableSettings}');
          DeleteFile(DataDir + '\usernotesdb.xml');
          DelTree(DataDir + '\tmp-*.json', False, True, False);
          DelTree(DataDir + '\tmp-*.bin', False, True, False);
          RemoveDir(DataDir); // only succeeds when empty
        end
        else
          DelTree(DataDir, True, True, True); // %APPDATA%\TaskManagerPlus belongs to the app
      end;
  end;
end;
