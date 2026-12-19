; Defilade Perf installer (Inno Setup 6). Build with tools\build_installer.ps1, or:
;   ISCC.exe /DAppVersion=1.0.0 installer\defilade-perf.iss
; Installs into the Defilade game folder (found through Steam):
;   mods\defilade_perf                 the mod
;   mods\DefiladeSE + libsentry...dll  the DefiladeSE mod loader (optional component, for people who already have it)
; The game's own libsentry DLL is kept in _defilade_perf\ and put back on uninstall.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#define Root ".."
#define SentryDll "libsentry.windows.release.x86_64.dll"
#define RepoUrl "https://github.com/kn04nd/defilade-perf-mod"

[Setup]
AppId={{8C1E6A57-2B3D-4F8E-9A61-5D7C0B2E4F13}
AppName=Defilade Perf
AppVersion={#AppVersion}
AppVerName=Defilade Perf {#AppVersion}
AppPublisher=kn04nd
AppPublisherURL={#RepoUrl}
AppSupportURL={#RepoUrl}/issues
AppUpdatesURL={#RepoUrl}/releases
DefaultDirName={code:DefaultGameDir}
AppendDefaultDirName=no
DirExistsWarning=no
UsePreviousAppDir=yes
DisableProgramGroupPage=yes
PrivilegesRequired=admin
; /CURRENTUSER on the command line installs without admin rights (a game folder outside Program Files)
PrivilegesRequiredOverridesAllowed=commandline
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallFilesDir={app}\_defilade_perf
UninstallDisplayName=Defilade Perf {#AppVersion}
OutputDir={#Root}\dist
OutputBaseFilename=DefiladePerf-Setup-v{#AppVersion}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Messages]
WelcomeLabel2=This will install Defilade Perf [ver], a performance mod for Defilade v0.1.250: more of the battle on every CPU core, the same game results.%n%nClose Defilade before you continue.
SelectDirDesc=Where is Defilade installed?
SelectDirLabel3=Setup will add the mod to the Defilade game folder (the folder with Defilade.exe).
SelectDirBrowseLabel=It was found through Steam. If it is wrong, click Browse. (Steam > right-click Defilade > Manage > Browse local files opens it.)
FinishedLabel=Defilade Perf is installed. Start Defilade from Steam: a PERF button shows on the right edge of the screen. Click it for the status and the switches.%n%nTo remove the mod, uninstall "Defilade Perf" from Windows Settings > Apps.

[Types]
Name: "full"; Description: "Defilade Perf + DefiladeSE mod loader (recommended)"
Name: "modonly"; Description: "Defilade Perf only (DefiladeSE already installed)"

[Components]
Name: "perf"; Description: "Defilade Perf {#AppVersion}"; Types: full modonly; Flags: fixed
Name: "loader"; Description: "DefiladeSE 1.1.3 mod loader (needed to load the mod)"; Types: full

[InstallDelete]
; files of an older version of the mod (the player's settings live in %APPDATA%, not here)
Type: filesandordirs; Name: "{app}\mods\defilade_perf"

[Files]
Source: "{#Root}\mods\defilade_perf\*"; DestDir: "{app}\mods\defilade_perf"; Components: perf; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#Root}\README.md"; DestDir: "{app}\_defilade_perf"; Components: perf; Flags: ignoreversion
Source: "{#Root}\LICENSE"; DestDir: "{app}\_defilade_perf"; DestName: "LICENSE.txt"; Components: perf; Flags: ignoreversion
Source: "{#Root}\DefiladeSE\mods\DefiladeSE\*"; DestDir: "{app}\mods\DefiladeSE"; Components: loader; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#Root}\DefiladeSE\LICENSE"; DestDir: "{app}\_defilade_perf"; DestName: "DefiladeSE-LICENSE.txt"; Components: loader; Flags: ignoreversion
Source: "{#Root}\DefiladeSE\{#SentryDll}"; DestDir: "{app}"; Components: loader; Flags: ignoreversion; BeforeInstall: KeepGameDll

[UninstallDelete]
Type: filesandordirs; Name: "{app}\mods\defilade_perf"
Type: filesandordirs; Name: "{app}\mods\DefiladeSE"; Components: loader
Type: dirifempty; Name: "{app}\mods"

[Code]
const
  { the game's own libsentry is ~1.6 MB; the DefiladeSE loader that takes its name is ~30-40 KB }
  GAME_DLL_MIN = 512 * 1024;

#include "steam.iss"

{ Defilade.exe, including the split's headless battle process. }
function GameRunning(): Boolean;
var
  Code: Integer;
begin
  Result := Exec(ExpandConstant('{cmd}'), '/C tasklist /FI "IMAGENAME eq Defilade.exe" /NH | find /I "Defilade.exe" >NUL',
    '', SW_HIDE, ewWaitUntilTerminated, Code) and (Code = 0);
end;

function IsGameDll(Path: String): Boolean;
var
  Size: Integer;
begin
  Result := FileExists(Path) and FileSize(Path, Size) and (Size >= GAME_DLL_MIN);
end;

{ Before the loader DLL replaces it: keep the game's own libsentry once, so uninstall can put it back. Also takes it
  from the backups of the script installer (_defilade_perf_backup) or of a manual DefiladeSE install (libsentry_orig). }
procedure KeepGameDll();
var
  Dll, Bak: String;
begin
  Dll := ExpandConstant('{app}\{#SentryDll}');
  Bak := ExpandConstant('{app}\_defilade_perf\{#SentryDll}.original');
  if FileExists(Bak) then exit;
  ForceDirectories(ExtractFileDir(Bak));
  if IsGameDll(Dll) then
    FileCopy(Dll, Bak, False)
  else if IsGameDll(ExpandConstant('{app}\_defilade_perf_backup\{#SentryDll}')) then
    FileCopy(ExpandConstant('{app}\_defilade_perf_backup\{#SentryDll}'), Bak, False)
  else if IsGameDll(ExpandConstant('{app}\libsentry_orig.dll')) then
    FileCopy(ExpandConstant('{app}\libsentry_orig.dll'), Bak, False);
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID = wpSelectDir) and not FileExists(AddBackslash(WizardDirValue) + 'Defilade.exe') then
  begin
    MsgBox('Defilade.exe is not in this folder. Choose the Defilade game folder.' + #13#10 +
      '(Steam > right-click Defilade > Manage > Browse local files opens it.)', mbError, MB_OK);
    Result := False;
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if GameRunning() then
    Result := 'Defilade is running. Close the game, wait a few seconds for its battle process to end, then click Back and Next.';
end;

function InitializeUninstall(): Boolean;
begin
  Result := True;
  while GameRunning() do
  begin
    if MsgBox('Defilade is running. Close the game, then click OK.', mbError, MB_OKCANCEL) = IDCANCEL then
    begin
      Result := False;
      exit;
    end;
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Dll, Bak: String;
begin
  if CurUninstallStep <> usPostUninstall then exit;
  Dll := ExpandConstant('{app}\{#SentryDll}');
  Bak := ExpandConstant('{app}\_defilade_perf\{#SentryDll}.original');
  if FileExists(Bak) then
  begin
    if FileCopy(Bak, Dll, False) then
      DeleteFile(Bak);
  end;
  if not FileExists(Dll) and not UninstallSilent() then
    MsgBox('The game''s own ' + '{#SentryDll}' + ' could not be put back. In Steam: right-click Defilade > Properties > ' +
      'Installed Files > Verify integrity of game files.', mbInformation, MB_OK);
  RemoveDir(ExpandConstant('{app}\_defilade_perf'));
end;
