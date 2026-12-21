[Setup]
AppId=com.lanchat.lanChat
AppName=LAN Chat
AppVersion={#ReleaseVersion}
DefaultDirName={localappdata}\Programs\LAN Chat
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
DisableDirPage=yes
UsePreviousAppDir=yes
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\LAN Chat.exe
OutputDir=..\..
OutputBaseFilename=lan-chat-v{#ReleaseVersion}-windows-x64-setup
Compression=lzma2
SolidCompression=yes
CloseApplications=no
RestartApplications=no
WizardStyle=modern

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\LAN Chat"; Filename: "{app}\LAN Chat.exe"

[Run]
Filename: "{app}\LAN Chat.exe"; Description: "Launch LAN Chat"; Flags: nowait postinstall skipifsilent
Filename: "{app}\LAN Chat.exe"; Flags: nowait skipifnotsilent; Check: RestartAfterUpdate

[Code]
function RestartAfterUpdate: Boolean;
begin
  Result := ExpandConstant('{param:RELAUNCH|0}') = '1';
end;

function InitializeSetup: Boolean;
var
  Attempts: Integer;
begin
  { The app starts this installer just before it exits. Never force-close a transfer. }
  Attempts := 0;
  while WizardSilent and CheckForMutexes('LANChatRunning') and (Attempts < 300) do
  begin
    Sleep(100);
    Attempts := Attempts + 1;
  end;
  Result := not CheckForMutexes('LANChatRunning');
  if not Result and not WizardSilent then
    MsgBox('Please close LAN Chat before installing.', mbInformation, MB_OK);
end;
