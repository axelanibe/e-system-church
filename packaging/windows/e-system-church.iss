#define MyAppName "e-System Church"
#ifndef MyAppVersion
#define MyAppVersion "0.7.0"
#endif
#define MyAppPublisher "e-System Church"
#define MyAppExeName "e_system_church_bureau.exe"

[Setup]
AppId={{8F6E2B7D-4B7A-4C6D-9A2E-1B2C3D4E5F60}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\e-System Church
DefaultGroupName=e-System Church
DisableProgramGroupPage=yes
OutputDir=..\..\dist
OutputBaseFilename=e-System-Church-{#MyAppVersion}-windows-x64
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
SetupIconFile=..\..\app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "french"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "desktopicon"; Description: "Créer un raccourci sur le Bureau"; GroupDescription: "Raccourcis"

[Files]
Source: "..\..\app\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\e-System Church"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\e-System Church"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Ouvrir e-System Church"; Flags: nowait postinstall skipifsilent

; Désinstallation conserve coffre système et données utilisateur.
; Aucune suppression du profil, retour arrière par installateur précédent.
