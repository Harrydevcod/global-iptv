; Instalador Windows da Global IPTV (Inno Setup 6).
; Gerado no GitHub Actions (.github/workflows/windows-installer.yml):
;   iscc /DAppVersion=0.1.0 global_iptv.iss
; O AppId identifica a app para atualizacoes: NUNCA mudar.

#ifndef AppVersion
  #define AppVersion "0.1.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif
#define AppName "Global IPTV"
#define AppExe "global_iptv.exe"

[Setup]
AppId={{6D93FB55-20D2-4180-B5B7-B50A51C591C1}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppName}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
; Instala so para o utilizador (sem pedir administrador); quem quiser pode
; escolher "para todos os utilizadores".
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir=..\..\build\installer
OutputBaseFilename=GlobalIPTV-Setup-{#AppVersion}
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
; Pergunta a lingua no inicio; a app usa a mesma (language.txt).
ShowLanguageDialog=yes
UsePreviousLanguage=no

[Languages]
Name: "pt"; MessagesFile: "compiler:Languages\Portuguese.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
; Tudo o que o flutter build windows produz (exe, DLLs, pasta data) e o
; runtime do Visual C++ copiado ao lado do exe pelo workflow.
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: files; Name: "{app}\language.txt"

[Code]
// Guarda a lingua escolhida no instalador ("pt" ou "en") ao lado do .exe:
// a app le-a no arranque e usa-a como lingua da interface.
procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
    SaveStringToFile(ExpandConstant('{app}\language.txt'), ActiveLanguage, False);
end;
