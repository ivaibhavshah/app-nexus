#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif

[Setup]
AppId={{8D6E4A2B-9F1C-4E7A-B1C3-2D5E8F9A01B2}
AppName=AppNexus
AppVersion={#MyAppVersion}
AppPublisher=AppNexus
DefaultDirName={autopf}\AppNexus
DefaultGroupName=AppNexus
OutputDir=..\release
OutputBaseFilename=AppNexus-Setup-v{#MyAppVersion}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=admin
DisableProgramGroupPage=yes
SetupIconFile=..\windows\runner\resources\app_icon.ico

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\adb_tools\*"; DestDir: "{app}\adb_tools"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "vc_redist.x64.exe"; DestDir: "{tmp}"; Flags: deleteafterinstall

[Icons]
Name: "{autoprograms}\AppNexus"; Filename: "{app}\appnexus.exe"
Name: "{autodesktop}\AppNexus"; Filename: "{app}\appnexus.exe"; Tasks: desktopicon

[Run]
Filename: "{tmp}\vc_redist.x64.exe"; Parameters: "/install /quiet /norestart"; StatusMsg: "Installing Microsoft Visual C++ Redistributable..."; Flags: waituntilterminated
Filename: "{app}\appnexus.exe"; Description: "{cm:LaunchProgram,AppNexus}"; Flags: nowait postinstall skipifsilent
