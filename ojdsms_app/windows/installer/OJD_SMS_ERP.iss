; OJD SMS ERP - Production Windows Installer (Inno Setup 6)
; Build via:
;   ISCC.exe /DAppVersion=1.0.0 /DBuildDir=..\..\build\windows\x64\runner\Release /DOutputDir=..\..\..\applications\windows OJD_SMS_ERP.iss

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

#ifndef AppName
  #define AppName "OJD SMS ERP"
#endif

#ifndef AppExeName
  #define AppExeName "OJD_SMS_ERP.exe"
#endif

#ifndef AppPublisher
  #define AppPublisher "OJD IT Consulting Pvt. Ltd."
#endif

#ifndef BuildDir
  #define BuildDir "..\..\build\windows\x64\runner\Release"
#endif

#ifndef OutputDir
  #define OutputDir "..\..\..\applications\windows"
#endif

#ifndef IconPath
  #define IconPath "..\runner\resources\app_icon.ico"
#endif

[Setup]
; NEVER change AppId across releases - upgrades rely on this GUID to replace in place.
AppId={{B8E7A2D1-4F3C-4A9E-9D6B-2C1E5F8A7B30}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
AppComments=OJD SMS ERP Desktop Application
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
; Per-user default install enables silent auto-updates without UAC prompts.
; Admins can still choose all-users during interactive installation.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDir}
OutputBaseFilename=OJD_SMS_ERP_Setup_{#AppVersion}
SetupIconFile={#IconPath}
UninstallDisplayIcon={app}\{#AppExeName}
UninstallDisplayName={#AppName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
CloseApplicationsFilter={#AppExeName}
RestartApplications=no
VersionInfoVersion={#AppVersion}.0
VersionInfoCompany={#AppPublisher}
VersionInfoDescription={#AppName} Setup
VersionInfoProductName={#AppName}
VersionInfoProductVersion={#AppVersion}

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExeName}"; IconFilename: "{app}\{#AppExeName}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; IconFilename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Run]
; Interactive installs offer a launch checkbox.
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(AppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
  RelaunchFlag: String;
  AppExe: String;
begin
  // Silent auto-updates pass /RELAUNCH=1 so the updated app restarts automatically.
  if CurStep = ssPostInstall then
  begin
    RelaunchFlag := ExpandConstant('{param:RELAUNCH|0}');
    if RelaunchFlag = '1' then
    begin
      AppExe := ExpandConstant('{app}\{#AppExeName}');
      if FileExists(AppExe) then
      begin
        Exec(AppExe, '', ExpandConstant('{app}'), SW_SHOWNORMAL, ewNoWait, ResultCode);
      end;
    end;
  end;
end;

