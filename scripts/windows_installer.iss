#ifndef AppVersion
  #define AppVersion "1.0.10"
#endif
#ifndef BuildDir
  #define BuildDir "..\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{8D6B2A1E-5D4F-4E9B-8C77-90E1B64D7721}
AppName=MsmBooks
AppVersion={#AppVersion}
AppVerName=MsmBooks v{#AppVersion}
AppPublisher=msm.movin
DefaultDirName={autopf}\MsmBooks
DefaultGroupName=MsmBooks
AllowNoIcons=yes
OutputDir=..\build\windows\x64\installer
OutputBaseFilename=MsmBooks-Setup-v{#AppVersion}-windows-x64
SetupIconFile=..\windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\msm_books.exe

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\MsmBooks"; Filename: "{app}\msm_books.exe"
Name: "{group}\Uninstall MsmBooks"; Filename: "{uninstallexe}"
Name: "{autodesktop}\MsmBooks"; Filename: "{app}\msm_books.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\msm_books.exe"; Description: "{cm:LaunchProgram,MsmBooks}"; Flags: nowait postinstall skipifsilent
