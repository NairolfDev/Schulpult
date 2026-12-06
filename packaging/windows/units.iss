; Inno Setup script for the Windows installer (built by .github/workflows/release.yml).
;   iscc /DAppVersion=2.0.0 /DSourceDir=<Release folder> /DOutputDir=<dist> packaging\windows\units.iss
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
AppName=Units
AppVersion={#AppVersion}
AppVerName=Units {#AppVersion}
AppPublisher=Units contributors
AppPublisherURL=https://github.com/NairolfDev/Units
AppSupportURL=https://github.com/NairolfDev/Units/issues
AppUpdatesURL=https://github.com/NairolfDev/Units/releases
DefaultDirName={autopf}\Units
DefaultGroupName=Units
DisableProgramGroupPage=yes
; Installs per user without admin rights (can be switched in the dialog).
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir={#OutputDir}
OutputBaseFilename=Units-{#AppVersion}-windows-setup
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\units.exe
UninstallDisplayName=Units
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
Name: "{autoprograms}\Units"; Filename: "{app}\units.exe"
Name: "{autodesktop}\Units"; Filename: "{app}\units.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\units.exe"; Description: "{cm:LaunchProgram,Units}"; Flags: nowait postinstall skipifsilent
