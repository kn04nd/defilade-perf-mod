{ Finds the Defilade folder through Steam: the Steam folder, then every library in steamapps\libraryfolders.vdf.
  Included by defilade-perf.iss (and by test_steam.iss). }

function GameDirIn(Lib: String): String;
begin
  Result := '';
  if Lib = '' then exit;
  StringChangeEx(Lib, '/', '\', True);
  Lib := AddBackslash(Lib) + 'steamapps\common\Defilade';
  if FileExists(Lib + '\Defilade.exe') then
    Result := Lib;
end;

{ The Steam folder itself, then every library listed in its steamapps\libraryfolders.vdf. }
function FindInSteam(Steam: String): String;
var
  Vdf: AnsiString;
  S, P: String;
  I: Integer;
begin
  Result := GameDirIn(Steam);
  if (Result <> '') or (Steam = '') then exit;
  StringChangeEx(Steam, '/', '\', True);
  if not LoadStringFromFile(AddBackslash(Steam) + 'steamapps\libraryfolders.vdf', Vdf) then exit;
  S := String(Vdf);
  I := Pos('"path"', S);
  while I > 0 do
  begin
    S := Copy(S, I + 6, MaxInt);
    I := Pos('"', S);
    S := Copy(S, I + 1, MaxInt);
    I := Pos('"', S);
    P := Copy(S, 1, I - 1);
    S := Copy(S, I + 1, MaxInt);
    StringChangeEx(P, '\\', '\', True);
    Result := GameDirIn(P);
    if Result <> '' then exit;
    I := Pos('"path"', S);
  end;
end;

function DefaultGameDir(Param: String): String;
var
  Steam: String;
begin
  Result := '';
  if RegQueryStringValue(HKCU, 'Software\Valve\Steam', 'SteamPath', Steam) then
    Result := FindInSteam(Steam);
  if (Result = '') and RegQueryStringValue(HKLM32, 'SOFTWARE\Valve\Steam', 'InstallPath', Steam) then
    Result := FindInSteam(Steam);
  if (Result = '') and RegQueryStringValue(HKLM64, 'SOFTWARE\Valve\Steam', 'InstallPath', Steam) then
    Result := FindInSteam(Steam);
  if Result = '' then
    Result := ExpandConstant('{commonpf32}\Steam\steamapps\common\Defilade');
end;
