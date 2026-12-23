[Setup]
SetupIconFile=Offcut.ico
AppId=OffcutPlaytest
AppName=Offcut
AppVersion=0.1.2
DefaultDirName={localappdata}\Programs\Offcut
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
OutputDir=..\dist
OutputBaseFilename=Offcut-Setup-0.1.2-x64
UninstallDisplayIcon={app}\Offcut.exe
Compression=lzma2/fast
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: desktopicon; Description: "Create a desktop shortcut"; Flags: unchecked

[Files]
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "Offcut.ico"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Stage}\*"; DestDir: "{app}"; Excludes: "import.log,\.godot\editor\*,*.md5"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{userprograms}\Offcut"; Filename: "{app}\Offcut.exe"; WorkingDir: "{app}"; IconFilename: "{app}\Offcut.ico"
Name: "{userdesktop}\Offcut"; Filename: "{app}\Offcut.exe"; WorkingDir: "{app}"; IconFilename: "{app}\Offcut.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\Offcut.exe"; WorkingDir: "{app}"; Description: "Launch Offcut"; Flags: nowait postinstall skipifsilent
