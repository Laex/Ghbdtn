unit Ghbdtn.Update;

interface

uses
  System.SysUtils;

type
  TUpdateRelease = record
    Tag: string;
    Version: string;
    HtmlUrl: string;
    AssetName: string;
    AssetUrl: string;
    AssetSize: Int64;
    AssetSha256: string;
    ChecksumUrl: string;
  end;

function TryParseVersion(const AText: string;
  out AMajor, AMinor, APatch, ABuild: Integer): Boolean;
function CompareVersions(const ALeft, ARight: string): Integer;
function IsNewerVersion(const ACandidate, ACurrent: string): Boolean;
function ParseLatestReleaseJson(const AJson: string;
  out ARelease: TUpdateRelease): Boolean;
function ParseChecksumText(const AText, AFileName: string): string;
function IsValidSha256(const AHash: string): Boolean;
function IsAllowedUpdateUrl(const AUrl: string): Boolean;
function IsAllowedPackageEntry(const ARelativePath: string): Boolean;
function ExtractUpdate(const AZipFile, AStagingDir: string;
  out AError: string): Boolean;
function ApplyStagedUpdate(const AStagingDir, AAppDir: string;
  out AError: string): Boolean;
function AppVersionString: string;

{ The replacement process is started while this one still owns the
  single-instance mutex, so it must wait here before creating that mutex. }
procedure WaitForPreviousInstance;
procedure CleanupOldFiles(const AAppDir: string);

{ upQuiet is the marker file alone. --check-update is upInteractive
  even when the marker is also present. }
type
  TUpdatePrompt = (upNone, upQuiet, upInteractive);

function UpdatePromptMode(ASwitch, AMarker: Boolean): TUpdatePrompt;

{ --check-update shows every outcome. Ghbdtn.update next to the executable
  checks quietly: a window appears only when a newer release is available. }
function UpdateCheckRequested: Boolean;
procedure StartUpdateCheck;
{ A check started from the settings dialog: every outcome is shown, and the
  marker file and --check-update are not needed. }
procedure CheckForUpdatesNow;
procedure CancelUpdateCheck;

implementation

uses
  Winapi.Windows,
  System.Classes,
  System.Generics.Collections,
  System.Hash,
  System.IOUtils,
  System.JSON,
  System.Net.HttpClient,
  System.Net.URLClient,
  System.SyncObjs,
  System.Zip,
  Vcl.Forms,
  Ghbdtn.Diagnostics;

const
  cUpdateRepo = 'Laex/Ghbdtn';
  cAssetPrefix = 'Ghbdtn-';
  cAssetSuffix = '-win64.zip';
  cChecksumSuffix = '.sha256';
  cExeName = 'Ghbdtn.exe';
  cStagingDirName = '.update-staging';
  cWaitPidSwitch = '--wait-pid';
  cCheckUpdateSwitch = '--check-update';
  cUpdateMarkerName = 'Ghbdtn.update';
  cMaxRedirects = 5;
  cMaxPackageBytes = Int64(64) * 1024 * 1024;
  cMaxExtractedBytes = Int64(128) * 1024 * 1024;
  cMaxPackageFiles = 64;
  cAllowedHosts: array[0..4] of string = (
    'github.com',
    'api.github.com',
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
    'codeload.github.com'
  );

type
  TDownloadGuard = class
  private
    FMaxBytes: Int64;
    FExceeded: Boolean;
  public
    constructor Create(AMaxBytes: Int64);
    procedure ReceiveData(const Sender: TObject; AContentLength: Int64;
      AReadCount: Int64; var AAbort: Boolean);
    property Exceeded: Boolean read FExceeded;
  end;

var
  GCheckStarted: Integer;
  GCancel: Integer;
  GPromptLock: TCriticalSection;
  GPromptEvent: TEvent;

function Cancelled: Boolean;
begin
  Result := TInterlocked.CompareExchange(GCancel, 0, 0) <> 0;
end;

procedure CancelUpdateCheck;
begin
  TInterlocked.Exchange(GCancel, 1);
  if GPromptLock <> nil then
  begin
    GPromptLock.Acquire;
    try
      if GPromptEvent <> nil then
        GPromptEvent.SetEvent;
    finally
      GPromptLock.Release;
    end;
  end;
end;

constructor TDownloadGuard.Create(AMaxBytes: Int64);
begin
  inherited Create;
  FMaxBytes := AMaxBytes;
  FExceeded := False;
end;

procedure TDownloadGuard.ReceiveData(const Sender: TObject;
  AContentLength, AReadCount: Int64; var AAbort: Boolean);
begin
  if Cancelled then
  begin
    AAbort := True;
    Exit;
  end;
  if (FMaxBytes > 0) and
     (((AContentLength > 0) and (AContentLength > FMaxBytes)) or
      (AReadCount > FMaxBytes)) then
  begin
    FExceeded := True;
    AAbort := True;
  end;
end;

function IsValidSha256(const AHash: string): Boolean;
var
  I: Integer;
begin
  if Length(AHash) <> 64 then
    Exit(False);
  for I := 1 to 64 do
    if not CharInSet(AHash[I], ['0'..'9', 'a'..'f', 'A'..'F']) then
      Exit(False);
  Result := True;
end;

function IsAllowedUpdateUrl(const AUrl: string): Boolean;
var
  Uri: TURI;
  Host, Allowed: string;
begin
  Result := False;
  if Trim(AUrl) = '' then
    Exit;
  try
    Uri := TURI.Create(AUrl);
  except
    Exit;
  end;
  if not SameText(Uri.Scheme, 'https') then
    Exit;
  Host := LowerCase(Uri.Host);
  if Host = '' then
    Exit;
  for Allowed in cAllowedHosts do
    if Host = Allowed then
      Exit(True);
end;

function IsAllowedPackageEntry(const ARelativePath: string): Boolean;
var
  Norm, Name, Ext: string;
begin
  Result := False;
  Norm := StringReplace(Trim(ARelativePath), '/', PathDelim, [rfReplaceAll]);
  if Norm = '' then
    Exit;
  // Never allow a release package to overwrite user config or backup files.
  Name := ExtractFileName(Norm);
  if (Name = '') or SameText(Name, 'config.json') or
     Name.StartsWith('config.json.', True) then
    Exit;
  if SameText(Norm, cExeName) then
    Exit(True);
  Ext := LowerCase(ExtractFileExt(Name));
  Result := (Ext = '.dll') or (Ext = '.pdb') or (Ext = '.txt') or
    (Ext = '.md') or SameText(Name, 'LICENSE');
end;

function TryParseVersion(const AText: string;
  out AMajor, AMinor, APatch, ABuild: Integer): Boolean;
var
  S: string;
  Parts: TArray<string>;
  I, N: Integer;
begin
  Result := False;
  AMajor := 0;
  AMinor := 0;
  APatch := 0;
  ABuild := 0;
  S := Trim(AText);
  if S.StartsWith('v', True) then
    Delete(S, 1, 1);
  if S = '' then
    Exit;
  Parts := S.Split(['.']);
  if (Length(Parts) < 1) or (Length(Parts) > 4) then
    Exit;
  for I := 0 to High(Parts) do
  begin
    if (Parts[I] = '') or not TryStrToInt(Parts[I], N) or (N < 0) then
      Exit;
    case I of
      0: AMajor := N;
      1: AMinor := N;
      2: APatch := N;
      3: ABuild := N;
    end;
  end;
  Result := True;
end;

function CompareVersions(const ALeft, ARight: string): Integer;
var
  L1, L2, L3, L4, R1, R2, R3, R4: Integer;
begin
  if not TryParseVersion(ALeft, L1, L2, L3, L4) or
     not TryParseVersion(ARight, R1, R2, R3, R4) then
    Exit(0);
  if L1 <> R1 then Exit(Ord(L1 > R1) * 2 - 1);
  if L2 <> R2 then Exit(Ord(L2 > R2) * 2 - 1);
  if L3 <> R3 then Exit(Ord(L3 > R3) * 2 - 1);
  if L4 <> R4 then Exit(Ord(L4 > R4) * 2 - 1);
  Result := 0;
end;

function IsNewerVersion(const ACandidate, ACurrent: string): Boolean;
var
  M, N, P, B: Integer;
begin
  Result := TryParseVersion(ACandidate, M, N, P, B) and
    TryParseVersion(ACurrent, M, N, P, B) and
    (CompareVersions(ACandidate, ACurrent) > 0);
end;

function VersionText(AMajor, AMinor, APatch, ABuild: Integer): string;
begin
  Result := Format('%d.%d.%d', [AMajor, AMinor, APatch]);
  if ABuild <> 0 then
    Result := Result + '.' + IntToStr(ABuild);
end;

function FileVersionString(const AExeFile: string): string;
var
  Handle, Size, Len: DWORD;
  Buf: TBytes;
  Info: PVSFixedFileInfo;
begin
  Result := '';
  Handle := 0;
  Size := GetFileVersionInfoSize(PChar(AExeFile), Handle);
  if Size = 0 then
    Exit;
  SetLength(Buf, Size);
  if not GetFileVersionInfo(PChar(AExeFile), 0, Size, @Buf[0]) then
    Exit;
  if not VerQueryValue(@Buf[0], '\', Pointer(Info), Len) or
     (Len < SizeOf(TVSFixedFileInfo)) then
    Exit;
  Result := VersionText(HiWord(Info.dwFileVersionMS), LoWord(Info.dwFileVersionMS),
    HiWord(Info.dwFileVersionLS), LoWord(Info.dwFileVersionLS));
end;

function AppVersionString: string;
begin
  Result := FileVersionString(ParamStr(0));
end;

function ParseLatestReleaseJson(const AJson: string;
  out ARelease: TUpdateRelease): Boolean;
var
  Val: TJSONValue;
  Root, Asset: TJSONObject;
  Assets: TJSONArray;
  I, M, N, P, B: Integer;
  Digest, PackageName, Name: string;
begin
  Result := False;
  ARelease := Default(TUpdateRelease);
  Val := TJSONObject.ParseJSONValue(AJson);
  if Val = nil then
    Exit;
  try
    if not (Val is TJSONObject) then
      Exit;
    Root := TJSONObject(Val);
    if Root.GetValue<Boolean>('draft', False) or
       Root.GetValue<Boolean>('prerelease', False) then
      Exit;
    ARelease.Tag := Root.GetValue<string>('tag_name', '');
    if not TryParseVersion(ARelease.Tag, M, N, P, B) then
      Exit;
    ARelease.Version := VersionText(M, N, P, B);
    ARelease.HtmlUrl := Root.GetValue<string>('html_url', '');
    if not Root.TryGetValue<TJSONArray>('assets', Assets) then
      Exit;
    PackageName := cAssetPrefix + ARelease.Tag + cAssetSuffix;
    for I := 0 to Assets.Count - 1 do
    begin
      if not (Assets.Items[I] is TJSONObject) then
        Continue;
      Asset := TJSONObject(Assets.Items[I]);
      Name := Asset.GetValue<string>('name', '');
      if SameText(Name, PackageName + cChecksumSuffix) then
        ARelease.ChecksumUrl := Asset.GetValue<string>('browser_download_url', '')
      else if SameText(Name, PackageName) then
      begin
        ARelease.AssetName := Name;
        ARelease.AssetUrl := Asset.GetValue<string>('browser_download_url', '');
        ARelease.AssetSize := Asset.GetValue<Int64>('size', 0);
        Digest := Asset.GetValue<string>('digest', '');
        if Digest.StartsWith('sha256:', True) then
          ARelease.AssetSha256 := LowerCase(Copy(Digest, 8, MaxInt));
      end;
    end;
    Result := ARelease.AssetUrl <> '';
  finally
    Val.Free;
  end;
end;

{ Accepts "<64 hex>" or "<64 hex> *<file>" lines (sha256sum format). When the
  text names several files, the line for AFileName is used. }
function ParseChecksumText(const AText, AFileName: string): string;
var
  Line, Hash, Rest: string;
  Lines: TArray<string>;
begin
  Result := '';
  Lines := AText.Replace(#13, '').Split([#10]);
  for Line in Lines do
  begin
    Hash := Trim(Line);
    if Length(Hash) < 64 then
      Continue;
    Rest := Trim(Copy(Hash, 65, MaxInt));
    Hash := LowerCase(Copy(Hash, 1, 64));
    if not IsValidSha256(Hash) then
      Continue;
    if Rest.StartsWith('*') then
      Rest := Copy(Rest, 2, MaxInt);
    if (Rest = '') or SameText(ExtractFileName(Rest), AFileName) then
      Exit(Hash);
  end;
end;

function NewHttpClient(AResponseTimeoutMs: Integer): THTTPClient;
begin
  Result := THTTPClient.Create;
  Result.UserAgent := 'Ghbdtn';
  if AppVersionString <> '' then
    Result.UserAgent := Result.UserAgent + '/' + AppVersionString;
  Result.ConnectionTimeout := 15000;
  Result.ResponseTimeout := AResponseTimeoutMs;
  // Redirects are followed manually so every hop is checked against the HTTPS
  // allowlist and cannot downgrade to HTTP.
  Result.HandleRedirects := False;
end;

{ Follows up to cMaxRedirects HTTPS redirects while keeping every hop within
  the GitHub host allowlist. }
function SafeHttpGet(AHttp: THTTPClient; const AUrl: string;
  AStream: TStream; const AHeaders: TNetHeaders;
  out AResp: IHTTPResponse; out AError: string): Boolean;
var
  CurrentUrl, NextUrl: string;
  Hops: Integer;
begin
  Result := False;
  AResp := nil;
  AError := '';
  CurrentUrl := AUrl;
  for Hops := 0 to cMaxRedirects do
  begin
    if Cancelled then
      Exit;
    if not IsAllowedUpdateUrl(CurrentUrl) then
    begin
      AError := 'untrusted update URL';
      Exit;
    end;
    if AStream <> nil then
    begin
      AStream.Position := 0;
      AStream.Size := 0;
    end;
    AResp := AHttp.Get(CurrentUrl, AStream, AHeaders);
    if (AResp.StatusCode = 301) or (AResp.StatusCode = 302) or
       (AResp.StatusCode = 303) or (AResp.StatusCode = 307) or
       (AResp.StatusCode = 308) then
    begin
      NextUrl := Trim(AResp.HeaderValue['Location']);
      if NextUrl = '' then
      begin
        AError := Format('HTTP %d without Location', [AResp.StatusCode]);
        Exit;
      end;
      CurrentUrl := NextUrl;
      Continue;
    end;
    Exit(True);
  end;
  AError := 'too many redirects';
end;

function FetchLatestRelease(out ARelease: TUpdateRelease; out AError: string): Boolean;
var
  Http: THTTPClient;
  Guard: TDownloadGuard;
  Resp: IHTTPResponse;
  Url: string;
begin
  Result := False;
  AError := '';
  ARelease := Default(TUpdateRelease);
  Url := Format('https://api.github.com/repos/%s/releases/latest', [cUpdateRepo]);
  Http := NewHttpClient(20000);
  Guard := TDownloadGuard.Create(2 * 1024 * 1024);
  try
    Http.OnReceiveData := Guard.ReceiveData;
    try
      if not SafeHttpGet(Http, Url, nil,
        [TNetHeader.Create('Accept', 'application/vnd.github+json')],
        Resp, AError) then
        Exit;
      if Guard.Exceeded then
      begin
        AError := 'GitHub response is too large';
        Exit;
      end;
      if Resp.StatusCode <> 200 then
      begin
        AError := Format('GitHub: HTTP %d', [Resp.StatusCode]);
        Exit;
      end;
      Result := ParseLatestReleaseJson(Resp.ContentAsString(TEncoding.UTF8), ARelease);
      if not Result then
        AError := 'GitHub: no suitable release package'
      else if not IsAllowedUpdateUrl(ARelease.AssetUrl) then
      begin
        Result := False;
        AError := 'GitHub: untrusted asset URL';
      end;
    except
      on E: Exception do
        AError := E.Message;
    end;
  finally
    Guard.Free;
    Http.Free;
  end;
end;

function FileSha256(const AFileName: string): string;
begin
  Result := LowerCase(THashSHA2.GetHashStringFromFile(AFileName, SHA256));
end;

function FetchChecksum(const ARelease: TUpdateRelease; out AHash,
  AError: string): Boolean;
var
  Http: THTTPClient;
  Guard: TDownloadGuard;
  Resp: IHTTPResponse;
begin
  AHash := '';
  AError := '';
  if IsValidSha256(ARelease.AssetSha256) then
  begin
    AHash := LowerCase(ARelease.AssetSha256);
    Exit(True);
  end;
  if ARelease.ChecksumUrl <> '' then
  begin
    Http := NewHttpClient(20000);
    Guard := TDownloadGuard.Create(256 * 1024);
    try
      Http.OnReceiveData := Guard.ReceiveData;
      try
        if SafeHttpGet(Http, ARelease.ChecksumUrl, nil, nil, Resp, AError) and
           (Resp.StatusCode = 200) and not Guard.Exceeded then
          AHash := ParseChecksumText(Resp.ContentAsString(TEncoding.UTF8),
            ARelease.AssetName);
      except
        on E: Exception do
          AError := E.Message;
      end;
    finally
      Guard.Free;
      Http.Free;
    end;
  end;
  Result := IsValidSha256(AHash);
  if not Result and (AError = '') then
    AError := 'no checksum published for the release package';
end;

function DownloadAsset(const ARelease: TUpdateRelease;
  const AExpectedSha256, ADestFile: string; out AError: string): Boolean;
var
  Http: THTTPClient;
  Guard: TDownloadGuard;
  Resp: IHTTPResponse;
  Stream: TFileStream;
  Actual: string;
begin
  AError := '';
  if not IsAllowedUpdateUrl(ARelease.AssetUrl) then
  begin
    AError := 'untrusted asset URL';
    Exit(False);
  end;
  if (ARelease.AssetSize > cMaxPackageBytes) then
  begin
    AError := 'package exceeds size limit';
    Exit(False);
  end;
  ForceDirectories(ExtractFileDir(ADestFile));
  Http := NewHttpClient(120000);
  Guard := TDownloadGuard.Create(cMaxPackageBytes);
  try
    Http.OnReceiveData := Guard.ReceiveData;
    Stream := TFileStream.Create(ADestFile, fmCreate);
    try
      try
        if SafeHttpGet(Http, ARelease.AssetUrl, Stream, nil, Resp, AError) then
        begin
          if Guard.Exceeded then
            AError := 'package exceeds size limit'
          else if Resp.StatusCode <> 200 then
            AError := Format('HTTP %d', [Resp.StatusCode]);
        end;
      except
        on E: Exception do
          if Guard.Exceeded then
            AError := 'package exceeds size limit'
          else if not Cancelled then
            AError := E.Message;
      end;
    finally
      Stream.Free;
    end;
  finally
    Guard.Free;
    Http.Free;
  end;
  if (AError = '') and not Cancelled then
  begin
    Actual := FileSha256(ADestFile);
    if not SameText(Actual, AExpectedSha256) then
      AError := 'sha256 mismatch'
    else if (ARelease.AssetSize > 0) and (TFile.GetSize(ADestFile) <> ARelease.AssetSize) then
      AError := 'size mismatch';
  end;
  Result := (AError = '') and not Cancelled;
  if not Result then
    System.SysUtils.DeleteFile(ADestFile);
end;

function ExtractUpdate(const AZipFile, AStagingDir: string; out AError: string): Boolean;
var
  Zip: TZipFile;
  I: Integer;
  TotalUncompressed: Int64;
  EntryName, Name, Full, Root: string;
begin
  Result := False;
  AError := '';
  try
    if TDirectory.Exists(AStagingDir) then
      TDirectory.Delete(AStagingDir, True);
    ForceDirectories(AStagingDir);
    Root := IncludeTrailingPathDelimiter(TPath.GetFullPath(AStagingDir));
    Zip := TZipFile.Create;
    try
      Zip.Open(AZipFile, zmRead);
      if Zip.FileCount > cMaxPackageFiles then
      begin
        AError := 'package has too many entries';
        Exit;
      end;
      TotalUncompressed := 0;
      for I := 0 to Zip.FileCount - 1 do
      begin
        EntryName := Zip.FileNames[I];
        Name := StringReplace(EntryName, '/', PathDelim, [rfReplaceAll]);
        Full := TPath.GetFullPath(TPath.Combine(Root, Name));
        if not Full.StartsWith(Root, True) then
        begin
          AError := 'unsafe path in package: ' + EntryName;
          Exit;
        end;
        // Skip directory entries when checking file allowlist.
        if (Name <> '') and (Name[Length(Name)] <> PathDelim) then
        begin
          if not IsAllowedPackageEntry(Name) then
          begin
            AError := 'unexpected file in package: ' + EntryName;
            Exit;
          end;
          Inc(TotalUncompressed, Zip.FileInfos[I].UncompressedSize);
          if TotalUncompressed > cMaxExtractedBytes then
          begin
            AError := 'package exceeds uncompressed size limit';
            Exit;
          end;
        end;
      end;
      Zip.ExtractAll(AStagingDir);
    finally
      Zip.Free;
    end;
    if not TFile.Exists(TPath.Combine(AStagingDir, cExeName)) then
    begin
      AError := 'package has no ' + cExeName;
      Exit;
    end;
    Result := True;
  except
    on E: Exception do
      AError := E.Message;
  end;
  if not Result and TDirectory.Exists(AStagingDir) then
    try
      TDirectory.Delete(AStagingDir, True);
    except
      // leftover staging is removed on the next start
    end;
end;

type
  TAppliedFile = record
    Target: string;
    Backup: string;
  end;

function FreeBackupName(const ATarget: string): string;
var
  N: Integer;
begin
  Result := ATarget + '.old';
  if not FileExists(Result) or System.SysUtils.DeleteFile(Result) then
    Exit;
  // The previous backup can still be mapped by the process that loaded it.
  for N := 1 to 99 do
  begin
    Result := ATarget + '.old' + IntToStr(N);
    if not FileExists(Result) or System.SysUtils.DeleteFile(Result) then
      Exit;
  end;
  Result := '';
end;

function ApplyStagedUpdate(const AStagingDir, AAppDir: string; out AError: string): Boolean;
var
  Files: TArray<string>;
  Done: TArray<TAppliedFile>;
  Src, Rel, Root: string;
  Item: TAppliedFile;
  I: Integer;
begin
  Result := False;
  AError := '';
  Root := IncludeTrailingPathDelimiter(TPath.GetFullPath(AStagingDir));
  Files := TDirectory.GetFiles(AStagingDir, '*', TSearchOption.soAllDirectories);
  SetLength(Done, 0);
  try
    for Src in Files do
    begin
      if Cancelled then
      begin
        AError := '';
        Exit;
      end;
      Rel := Copy(TPath.GetFullPath(Src), Length(Root) + 1, MaxInt);
      if not IsAllowedPackageEntry(Rel) then
      begin
        AError := 'unexpected staged file: ' + Rel;
        Exit;
      end;
      Item.Target := TPath.Combine(AAppDir, Rel);
      Item.Backup := '';
      ForceDirectories(ExtractFileDir(Item.Target));
      if FileExists(Item.Target) then
      begin
        Item.Backup := FreeBackupName(Item.Target);
        if (Item.Backup = '') or
           not MoveFileEx(PChar(Item.Target), PChar(Item.Backup), 0) then
        begin
          AError := Format('%s: %s', [Rel, SysErrorMessage(GetLastError)]);
          Exit;
        end;
      end;
      if not MoveFileEx(PChar(Src), PChar(Item.Target),
        MOVEFILE_REPLACE_EXISTING or MOVEFILE_COPY_ALLOWED) then
      begin
        AError := Format('%s: %s', [Rel, SysErrorMessage(GetLastError)]);
        if Item.Backup <> '' then
          MoveFileEx(PChar(Item.Backup), PChar(Item.Target), 0);
        Exit;
      end;
      SetLength(Done, Length(Done) + 1);
      Done[High(Done)] := Item;
    end;
    Result := True;
  finally
    if not Result then
    begin
      for I := High(Done) downto 0 do
      begin
        System.SysUtils.DeleteFile(Done[I].Target);
        if Done[I].Backup <> '' then
          MoveFileEx(PChar(Done[I].Backup), PChar(Done[I].Target), 0);
      end;
    end
    else
      try
        TDirectory.Delete(AStagingDir, True);
      except
        // leftover staging is removed on the next start
      end;
  end;
end;

function AppDir: string;
begin
  Result := ExtractFileDir(ParamStr(0));
end;

function StagingDir: string;
begin
  Result := TPath.Combine(AppDir, cStagingDirName);
end;

function RestartApplication(const AExeFile: string; out AError: string): Boolean;
var
  Cmd: string;
  Si: TStartupInfo;
  Pi: TProcessInformation;
begin
  AError := '';
  Cmd := Format('"%s" %s %d', [AExeFile, cWaitPidSwitch, GetCurrentProcessId]);
  UniqueString(Cmd);
  ZeroMemory(@Si, SizeOf(Si));
  Si.cb := SizeOf(Si);
  Result := CreateProcess(nil, PChar(Cmd), nil, nil, False, 0, nil,
    PChar(ExtractFileDir(AExeFile)), Si, Pi);
  if Result then
  begin
    CloseHandle(Pi.hThread);
    CloseHandle(Pi.hProcess);
  end
  else
    AError := SysErrorMessage(GetLastError);
end;

function InstallRelease(const ARelease: TUpdateRelease; out AError: string): Boolean;
var
  DownloadDir, ZipFile, ExpectedSha256: string;
  Guid: TGUID;
begin
  Result := False;
  AError := '';
  // An update without a published checksum is never installed.
  if not FetchChecksum(ARelease, ExpectedSha256, AError) then
    Exit;
  CreateGUID(Guid);
  DownloadDir := TPath.Combine(AppDir, '.update-dl-' +
    GUIDToString(Guid).Trim(['{', '}']));
  ZipFile := TPath.Combine(DownloadDir, 'package.zip');
  try
    if not DownloadAsset(ARelease, ExpectedSha256, ZipFile, AError) then
      Exit;
    if Cancelled then
      Exit;
    if not ExtractUpdate(ZipFile, StagingDir, AError) then
      Exit;
    if Cancelled then
      Exit;
    if not ApplyStagedUpdate(StagingDir, AppDir, AError) then
      Exit;
    // Files are already replaced on disk; always restart even if cancellation
    // arrived in the final millisecond.
    Result := RestartApplication(ParamStr(0), AError);
    if not Result then
      AError := 'Файлы обновлены, но перезапуск не удался: ' + AError;
  finally
    if TDirectory.Exists(DownloadDir) then
      try
        TDirectory.Delete(DownloadDir, True);
      except
        // best effort cleanup
      end;
  end;
end;

procedure CleanupOldFiles(const AAppDir: string);
var
  F, Suffix: string;
  P, N: Integer;
  Dir: string;
begin
  if not TDirectory.Exists(AAppDir) then
    Exit;
  try
    for F in TDirectory.GetFiles(AAppDir, '*.old*', TSearchOption.soAllDirectories) do
    begin
      P := F.LastIndexOf('.old');
      if P <= 0 then
        Continue;
      Suffix := Copy(F, P + 5, MaxInt);
      if (Suffix <> '') and not TryStrToInt(Suffix, N) then
        Continue;
      if FileExists(Copy(F, 1, P)) then
        System.SysUtils.DeleteFile(F);
    end;
    if TDirectory.Exists(TPath.Combine(AAppDir, cStagingDirName)) then
      TDirectory.Delete(TPath.Combine(AAppDir, cStagingDirName), True);
    for Dir in TDirectory.GetDirectories(AAppDir, '.update-dl-*',
      TSearchOption.soTopDirectoryOnly) do
      TDirectory.Delete(Dir, True);
  except
    // best effort: a locked backup can be removed on the next start
  end;
end;

procedure WaitForPreviousInstance;
var
  I: Integer;
  Pid: Cardinal;
  H: THandle;
begin
  for I := 1 to ParamCount - 1 do
    if SameText(ParamStr(I), cWaitPidSwitch) and
       TryStrToUInt(ParamStr(I + 1), Pid) and (Pid <> 0) then
    begin
      H := OpenProcess(SYNCHRONIZE, False, Pid);
      if H <> 0 then
      begin
        WaitForSingleObject(H, 30000);
        CloseHandle(H);
      end;
      Exit;
    end;
end;

function SwitchPresent(const ASwitch: string): Boolean;
var
  I: Integer;
begin
  for I := 1 to ParamCount do
    if SameText(ParamStr(I), ASwitch) then
      Exit(True);
  Result := False;
end;

function UpdateSwitchRequested: Boolean;
begin
  Result := SwitchPresent(cCheckUpdateSwitch);
end;

function UpdateMarkerPresent: Boolean;
begin
  Result := TFile.Exists(TPath.Combine(ExtractFileDir(ParamStr(0)),
    cUpdateMarkerName));
end;

function UpdatePromptMode(ASwitch, AMarker: Boolean): TUpdatePrompt;
begin
  if ASwitch then
    Exit(upInteractive);
  if AMarker then
    Exit(upQuiet);
  Result := upNone;
end;

function UpdateCheckRequested: Boolean;
begin
  Result := UpdatePromptMode(UpdateSwitchRequested, UpdateMarkerPresent) <> upNone;
end;

function SingleLine(const AText: string): string;
begin
  Result := StringReplace(StringReplace(AText, #13, ' ', [rfReplaceAll]),
    #10, ' ', [rfReplaceAll]);
end;

procedure ShowUpdateMessage(const AText: string; AFlags: UINT);
begin
  TThread.Queue(nil,
    procedure
    begin
      if Cancelled or (AText = '') then
        Exit;
      Application.MessageBox(PChar(AText), 'Ghbdtn',
        MB_OK or AFlags or MB_SETFOREGROUND);
    end);
end;

{ Prompts on the main thread without blocking on TThread.Synchronize so
  CancelUpdateCheck can wake the worker immediately during shutdown. }
function AskUpdateConfirmation(const AText: string): Boolean;
var
  Done: TEvent;
  Accepted: Integer;
begin
  Result := False;
  if Cancelled or (GPromptLock = nil) then
    Exit;
  Accepted := 0;
  Done := TEvent.Create(nil, True, False, '');
  GPromptLock.Acquire;
  try
    GPromptEvent := Done;
  finally
    GPromptLock.Release;
  end;
  try
    TThread.Queue(nil,
      procedure
      begin
        try
          if not Cancelled then
            if Application.MessageBox(PChar(AText), 'Ghbdtn',
              MB_YESNO or MB_ICONQUESTION or MB_SETFOREGROUND) = IDYES then
              TInterlocked.Exchange(Accepted, 1);
        finally
          Done.SetEvent;
        end;
      end);
    Done.WaitFor(INFINITE);
    Result := (not Cancelled) and (TInterlocked.CompareExchange(Accepted, 0, 0) <> 0);
  finally
    GPromptLock.Acquire;
    try
      if GPromptEvent = Done then
        GPromptEvent := nil;
    finally
      GPromptLock.Release;
    end;
    Done.Free;
  end;
end;

procedure RunUpdateCheck(AInteractive: Boolean);
var
  Interactive: Boolean;
begin
  Interactive := AInteractive;
  if AppVersionString = '' then
  begin
    if Interactive then
      ShowUpdateMessage('Не удалось определить версию программы.',
        MB_ICONERROR);
    Exit;
  end;
  if TInterlocked.CompareExchange(GCheckStarted, 1, 0) <> 0 then
  begin
    if Interactive then
      ShowUpdateMessage('Проверка обновлений уже выполняется.',
        MB_ICONINFORMATION);
    Exit;
  end;
  with TThread.CreateAnonymousThread(
    procedure
    var
      Release: TUpdateRelease;
      Error: string;
      Current, Text: string;
    begin
      try
        try
          if Cancelled then
            Exit;
          if not FetchLatestRelease(Release, Error) then
          begin
            if Interactive then
              ShowUpdateMessage('Не удалось проверить обновления.' + sLineBreak +
                Error, MB_ICONERROR)
            else
              LogDiagnostic(dlError, deUpdateCheckFailed, 0, SingleLine(Error));
            Exit;
          end;
          if not IsNewerVersion(Release.Version, AppVersionString) then
          begin
            if Interactive then
              ShowUpdateMessage('Установлена последняя версия (' +
                AppVersionString + ').', MB_ICONINFORMATION)
            else
              LogDiagnostic(dlInfo, deUpdateCurrent, 0, AppVersionString);
            Exit;
          end;
          if Cancelled then
            Exit;
          Current := AppVersionString;
          Text := Format('Доступна версия %s (сейчас %s).' + sLineBreak +
            'Обновить и перезапустить?', [Release.Version, Current]);
          if not AskUpdateConfirmation(Text) or Cancelled then
            Exit;
          if not InstallRelease(Release, Error) then
          begin
            if not Cancelled then
              ShowUpdateMessage('Не удалось обновить.' + sLineBreak + Error,
                MB_ICONERROR);
            Exit;
          end;
          TThread.Queue(nil,
            procedure
            begin
              Application.Terminate;
            end);
        except
          // The check must not take the process down.
          on E: Exception do
          begin
            if Interactive then
              ShowUpdateMessage('Не удалось проверить обновления.' + sLineBreak +
                E.Message, MB_ICONERROR)
            else
              LogDiagnostic(dlError, deUpdateCheckFailed, 0,
                SingleLine(E.Message));
          end;
        end;
      finally
        TInterlocked.Exchange(GCheckStarted, 0);
      end;
    end) do
  begin
    FreeOnTerminate := True;
    Start;
  end;
end;

procedure StartUpdateCheck;
begin
  if not UpdateCheckRequested then
    Exit;
  RunUpdateCheck(UpdatePromptMode(UpdateSwitchRequested,
    UpdateMarkerPresent) = upInteractive);
end;

procedure CheckForUpdatesNow;
begin
  RunUpdateCheck(True);
end;

initialization
  GPromptLock := TCriticalSection.Create;
  GPromptEvent := nil;

finalization
  CancelUpdateCheck;
  FreeAndNil(GPromptLock);

end.
