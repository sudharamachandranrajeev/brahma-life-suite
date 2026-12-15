; Brahma for Windows: Inno Setup script. The release workflow builds the app
; (flutter build windows) and compiles this with
;   iscc /DAppVersion=0.1.0 windows\installer\brahma.iss
; Installs for the current user by default (no admin prompt). Interactive
; uninstall asks whether to also delete local Brahma Suite data in
; %APPDATA%\Brahma\Brahma and %LOCALAPPDATA%\Brahma\Brahma (default No),
; leaving sibling standalone apps untouched. Silent uninstall keeps user data.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#define Release "..\..\build\windows\x64\runner\Release"

[Setup]
AppId={{6DAAFB0C-B2A5-440A-92B9-370050674767}
AppName=Brahma
AppVersion={#AppVersion}
AppVerName=Brahma {#AppVersion}
AppPublisher=Rajeev Sudharamachandran
DefaultDirName={autopf}\Brahma
DefaultGroupName=Brahma
DisableProgramGroupPage=yes
OutputDir=..\..\build\installer
OutputBaseFilename=Brahma-{#AppVersion}-windows-x64-setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\brahma.exe
UninstallDisplayName=Brahma
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
CloseApplications=yes
; Windows 10 1809 or later (and Windows 11)
MinVersion=10.0.17763

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#Release}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Brahma"; Filename: "{app}\brahma.exe"; Comment: "Life management: money, property, career, social and learning"
Name: "{autodesktop}\Brahma"; Filename: "{app}\brahma.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\brahma.exe"; Description: "{cm:LaunchProgram,Brahma}"; Flags: nowait postinstall skipifsilent

[Code]
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  RoamingBase: string;
  LocalBase: string;
  RoamingDir: string;
  LocalDir: string;
  HasRoaming: Boolean;
  HasLocal: Boolean;
begin
  if (CurUninstallStep = usPostUninstall) and (not UninstallSilent) then
  begin
    RoamingBase := ExpandConstant('{userappdata}');
    LocalBase := ExpandConstant('{localappdata}');
    HasRoaming := (RoamingBase <> '') and (Length(RoamingBase) > 3);
    HasLocal := (LocalBase <> '') and (Length(LocalBase) > 3);
    RoamingDir := '';
    LocalDir := '';
    if HasRoaming then
      RoamingDir := RoamingBase + '\Brahma\Brahma';
    if HasLocal then
      LocalDir := LocalBase + '\Brahma\Brahma';
    if (HasRoaming and DirExists(RoamingDir)) or (HasLocal and DirExists(LocalDir)) then
    begin
      if MsgBox(
        'Do you also want to remove your local Brahma encrypted data and settings?' + #13#10 + #13#10 +
        'Choose No to keep your data for future installs.',
        mbConfirmation,
        MB_YESNO or MB_DEFBUTTON2
      ) = IDYES then
      begin
        if HasRoaming and DirExists(RoamingDir) then
        begin
          DelTree(RoamingDir, True, True, True);
          RemoveDir(RoamingBase + '\Brahma');
        end;
        if HasLocal and DirExists(LocalDir) then
        begin
          DelTree(LocalDir, True, True, True);
          RemoveDir(LocalBase + '\Brahma');
        end;
      end;
    end;
  end;
end;
