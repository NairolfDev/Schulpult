; Inno Setup script for the Windows installer (built by .github/workflows/release.yml).
;   iscc /DAppVersion=2.0.0 /DSourceDir=<Release folder> /DOutputDir=<dist> packaging\windows\schulpult.iss
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\dist"
#endif

[Setup]
; Never change the AppId: Windows uses it to find the installed app for updates.
AppId={{2E3F0CE0-FD63-48CA-B273-11999BD694BC}
AppName=Schulpult
AppVersion={#AppVersion}
AppVerName=Schulpult {#AppVersion}
AppPublisher=Schulpult contributors
AppPublisherURL=https://github.com/NairolfDev/Schulpult
AppSupportURL=https://github.com/NairolfDev/Schulpult/issues
AppUpdatesURL=https://github.com/NairolfDev/Schulpult/releases
DefaultDirName={autopf}\Schulpult
DefaultGroupName=Schulpult
DisableProgramGroupPage=yes
; Installs per user without admin rights (can be switched in the dialog).
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir={#OutputDir}
OutputBaseFilename=Schulpult-{#AppVersion}-windows-setup
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\schulpult.exe
UninstallDisplayName=Schulpult
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; Updates: close the running app instead of asking for a reboot.
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "german"; MessagesFile: "compiler:Languages\German.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Schulpult"; Filename: "{app}\schulpult.exe"
Name: "{autodesktop}\Schulpult"; Filename: "{app}\schulpult.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\schulpult.exe"; Description: "{cm:LaunchProgram,Schulpult}"; Flags: nowait postinstall skipifsilent
; Updated from within the app (/VERYSILENT /relaunch=1): start it again.
Filename: "{app}\schulpult.exe"; Flags: nowait runasoriginaluser; Check: Relaunch

[Code]
function Relaunch: Boolean;
begin
  Result := ExpandConstant('{param:relaunch|0}') = '1';
end;

function FindWindow(ClassName, WindowName: String): HWND;
  external 'FindWindowW@user32.dll stdcall';

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Window: HWND;
  Waited: Integer;
begin
  if CurUninstallStep <> usUninstall then exit;
  // Schulpult keeps running in the notification area, and unlike Setup the
  // uninstaller does not close it (its files would stay): quit it the way
  // signing out does, and wait until it is gone (its mutex), 5 s at most.
  Window := FindWindow('FLUTTER_RUNNER_WIN32_WINDOW', 'Schulpult');
  if Window <> 0 then
    PostMessage(Window, $0016 { WM_ENDSESSION }, 1, 0);
  Waited := 0;
  while CheckForMutexes('Local\NairolfDev.Schulpult') and (Waited < 50) do begin
    Sleep(100);
    Waited := Waited + 1;
  end;
  // "Mit Windows starten" (set by the app) goes with the app.
  RegDeleteValue(HKEY_CURRENT_USER, 'Software\Microsoft\Windows\CurrentVersion\Run', 'Schulpult');
end;
