#define MyAppName "e-System Church"
#ifndef MyAppVersion
#define MyAppVersion "0.8.0"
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
ShowLanguageDialog=yes
LanguageDetectionMethod=uilanguage
SetupIconFile=..\..\app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "french"; MessagesFile: "compiler:Languages\French.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "portuguese"; MessagesFile: "compiler:Languages\Portuguese.isl"
Name: "brazilianportuguese"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"
Name: "german"; MessagesFile: "compiler:Languages\German.isl"
Name: "italian"; MessagesFile: "compiler:Languages\Italian.isl"
Name: "dutch"; MessagesFile: "compiler:Languages\Dutch.isl"
Name: "polish"; MessagesFile: "compiler:Languages\Polish.isl"
Name: "swedish"; MessagesFile: "compiler:Languages\Swedish.isl"
Name: "danish"; MessagesFile: "compiler:Languages\Danish.isl"
Name: "norwegian"; MessagesFile: "compiler:Languages\Norwegian.isl"
Name: "finnish"; MessagesFile: "compiler:Languages\Finnish.isl"
Name: "czech"; MessagesFile: "compiler:Languages\Czech.isl"
Name: "hungarian"; MessagesFile: "compiler:Languages\Hungarian.isl"
Name: "catalan"; MessagesFile: "compiler:Languages\Catalan.isl"
Name: "corsican"; MessagesFile: "compiler:Languages\Corsican.isl"
Name: "slovak"; MessagesFile: "compiler:Languages\Slovak.isl"
Name: "slovenian"; MessagesFile: "compiler:Languages\Slovenian.isl"
Name: "bulgarian"; MessagesFile: "compiler:Languages\Bulgarian.isl"
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"
Name: "ukrainian"; MessagesFile: "compiler:Languages\Ukrainian.isl"
Name: "turkish"; MessagesFile: "compiler:Languages\Turkish.isl"
Name: "hebrew"; MessagesFile: "compiler:Languages\Hebrew.isl"
Name: "japanese"; MessagesFile: "compiler:Languages\Japanese.isl"
Name: "korean"; MessagesFile: "compiler:Languages\Korean.isl"
Name: "armenian"; MessagesFile: "compiler:Languages\Armenian.isl"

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

[Code]
{ Langue choisie a l'installation, transmise au premier lancement.
  Interface traduite francais anglais seulement, repli annonce
  dans le logiciel, aucun texte invente. }
function CodeLangueInstallation(): String;
begin
  case ExpandConstant('{language}') of
    'french': Result := 'fr';
    'english': Result := 'en';
    'spanish': Result := 'es';
    'portuguese': Result := 'pt';
    'brazilianportuguese': Result := 'pt';
    'german': Result := 'de';
    'italian': Result := 'it';
    'dutch': Result := 'nl';
    'polish': Result := 'pl';
    'swedish': Result := 'sv';
    'danish': Result := 'da';
    'norwegian': Result := 'nb';
    'finnish': Result := 'fi';
    'czech': Result := 'cs';
    'hungarian': Result := 'hu';
    'russian': Result := 'ru';
    'ukrainian': Result := 'uk';
    'turkish': Result := 'tr';
    'hebrew': Result := 'he';
    'japanese': Result := 'ja';
    'korean': Result := 'ko';
  else
    Result := 'fr';
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Dossier: String;
begin
  if CurStep = ssPostInstall then
  begin
    Dossier := ExpandConstant('{userappdata}\e-System Church');
    ForceDirectories(Dossier);
    SaveStringToFile(Dossier + '\langue_installation.txt',
      CodeLangueInstallation(), False);
  end;
end;
