#define OffcutVersion "0.1.3"

[Setup]
SetupIconFile=Offcut.ico
AppId=OffcutPlaytest
AppName=Offcut
AppVersion={#OffcutVersion}
VersionInfoVersion={#OffcutVersion}.0
ChangesAssociations=yes
DefaultDirName={localappdata}\Programs\Offcut
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
OutputDir=..\dist
OutputBaseFilename=Offcut-Setup-{#OffcutVersion}-x64
UninstallDisplayIcon={app}\Offcut.exe
Compression=lzma2/fast
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: desktopicon; Description: "Create a desktop shortcut"; Flags: unchecked

[Files]
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "Offcut.ico"; DestDir: "{app}"; DestName: "Offcut-Game.ico"; Flags: ignoreversion
Source: "{#Stage}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{userprograms}\Offcut"; Filename: "{app}\Offcut.exe"; WorkingDir: "{app}"; IconFilename: "{app}\Offcut-Game.ico"; AppUserModelID: "Offcut.Game"
Name: "{userdesktop}\Offcut"; Filename: "{app}\Offcut.exe"; WorkingDir: "{app}"; IconFilename: "{app}\Offcut-Game.ico"; AppUserModelID: "Offcut.Game"; Tasks: desktopicon

[Run]
Filename: "{app}\Offcut.exe"; WorkingDir: "{app}"; Description: "Launch Offcut"; Flags: nowait postinstall skipifsilent
