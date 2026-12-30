unit Ghbdtn.Diagnostics;

interface

uses
  System.SysUtils;

type
  TDiagnosticsLevel = (dlOff, dlError, dlInfo, dlVerbose);
  TDiagnosticEvent = (
    deHookInstallFailed,
    deHookUninstallFailed,
    deWorkerFailure,
    deClipboardSnapshotFailed,
    deClipboardRestoreFailed,
    deClipboardReadFailed,
    deClipboardWriteFailed,
    deSettingsLoadFailed,
    deSettingsSaveFailed,
    deSettingsRecovered,
    deTimerFailure,
    deTrayUpdateFailed,
    deSingleInstanceFailed,
    deHeuristicDecision,
    deHookFailure,
    deStaleWorkDropped,
    deUpdateCheckFailed,
    deUpdateCurrent,
    deLayoutSwitchFailed,
    deAutoStartFailed
  );

procedure ConfigureDiagnostics(const AFilePath: string;
  ALevel: TDiagnosticsLevel);
procedure LogDiagnostic(ALevel: TDiagnosticsLevel;
  AEvent: TDiagnosticEvent; AErrorCode: Integer = 0;
  const ADetail: string = '');
procedure ResetDiagnostics;
function EffectiveDiagnosticsLevel: TDiagnosticsLevel;
function DiagnosticEventName(AEvent: TDiagnosticEvent): string;
function ExceptionErrorCode(E: Exception): Integer;

implementation

uses
  Winapi.Windows,
  System.Classes,
  System.IOUtils,
  System.SyncObjs;

const
  // A verbose session writes one line per finished word.
  MaxLogBytes = 512 * 1024;
  MaxRotatedFiles = 2;

var
  DiagnosticsLock: TCriticalSection;
  DiagnosticsPath: string;
  RequestedLevel: TDiagnosticsLevel;
  EffectiveLevelAtomic: Integer;

function ExceptionErrorCode(E: Exception): Integer;
begin
  if E is EOSError then
    Result := Integer(EOSError(E).ErrorCode)
  else
    Result := Integer(GetLastError);
end;

function EffectiveDiagnosticsLevel: TDiagnosticsLevel;
begin
  Result := TDiagnosticsLevel(TInterlocked.CompareExchange(EffectiveLevelAtomic, 0, 0));
end;

function DiagnosticEventName(AEvent: TDiagnosticEvent): string;
begin
  case AEvent of
    deHookInstallFailed: Result := 'hook_install_failed';
    deHookUninstallFailed: Result := 'hook_uninstall_failed';
    deWorkerFailure: Result := 'worker_failure';
    deClipboardSnapshotFailed: Result := 'clipboard_snapshot_failed';
    deClipboardRestoreFailed: Result := 'clipboard_restore_failed';
    deClipboardReadFailed: Result := 'clipboard_read_failed';
    deClipboardWriteFailed: Result := 'clipboard_write_failed';
    deSettingsLoadFailed: Result := 'settings_load_failed';
    deSettingsSaveFailed: Result := 'settings_save_failed';
    deSettingsRecovered: Result := 'settings_recovered';
    deTimerFailure: Result := 'timer_failure';
    deTrayUpdateFailed: Result := 'tray_update_failed';
    deSingleInstanceFailed: Result := 'single_instance_failed';
    deHeuristicDecision: Result := 'heuristic_decision';
    deHookFailure: Result := 'hook_failure';
    deStaleWorkDropped: Result := 'stale_work_dropped';
    deUpdateCheckFailed: Result := 'update_check_failed';
    deUpdateCurrent: Result := 'update_current';
    deLayoutSwitchFailed: Result := 'layout_switch_failed';
    deAutoStartFailed: Result := 'autostart_failed';
  else
    Result := 'unknown';
  end;
end;

procedure ConfigureDiagnostics(const AFilePath: string;
  ALevel: TDiagnosticsLevel);
var
  Effective: TDiagnosticsLevel;
begin
  if DiagnosticsLock = nil then
    Exit;
  DiagnosticsLock.Acquire;
  try
    DiagnosticsPath := AFilePath;
    RequestedLevel := ALevel;
    Effective := ALevel;
{$IFDEF RELEASE}
    if Effective > dlError then
      Effective := dlError;
{$ENDIF}
    TInterlocked.Exchange(EffectiveLevelAtomic, Ord(Effective));
  finally
    DiagnosticsLock.Release;
  end;
end;

procedure RotateIfNeeded;
var
  I: Integer;
  SourcePath: string;
  DestinationPath: string;
begin
  try
    if not FileExists(DiagnosticsPath) or
       (TFile.GetSize(DiagnosticsPath) < MaxLogBytes) then
      Exit;
    for I := MaxRotatedFiles downto 1 do
    begin
      if I = 1 then
        SourcePath := DiagnosticsPath
      else
        SourcePath := DiagnosticsPath + '.' + IntToStr(I - 1);
      DestinationPath := DiagnosticsPath + '.' + IntToStr(I);
      if FileExists(DestinationPath) then
        TFile.Delete(DestinationPath);
      if FileExists(SourcePath) then
        TFile.Move(SourcePath, DestinationPath);
    end;
  except
    // A locked rotated file must not stop logging new entries.
  end;
end;

procedure LogDiagnostic(ALevel: TDiagnosticsLevel;
  AEvent: TDiagnosticEvent; AErrorCode: Integer; const ADetail: string);
var
  Line: string;
begin
  if DiagnosticsLock = nil then
    Exit;
  DiagnosticsLock.Acquire;
  try
    try
      if (DiagnosticsPath <> '') and (ALevel <> dlOff) and
         (ALevel <= EffectiveDiagnosticsLevel) then
      begin
        RotateIfNeeded;
        Line := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss.zzz', Now) + ' level=' +
          IntToStr(Ord(ALevel)) + ' event=' + DiagnosticEventName(AEvent);
        if AErrorCode <> 0 then
          Line := Line + ' code=' + IntToStr(AErrorCode);
        if ADetail <> '' then
          Line := Line + ' ' + ADetail;
        TFile.AppendAllText(DiagnosticsPath, Line + sLineBreak, TEncoding.UTF8);
      end;
    except
      { Diagnostics must never affect input processing or application shutdown. }
    end;
  finally
    DiagnosticsLock.Release;
  end;
end;

procedure ResetDiagnostics;
var
  I: Integer;
  Path: string;
begin
  if DiagnosticsLock = nil then
    Exit;
  DiagnosticsLock.Acquire;
  try
    for I := MaxRotatedFiles downto 0 do
    begin
      if I = 0 then
        Path := DiagnosticsPath
      else
        Path := DiagnosticsPath + '.' + IntToStr(I);
      if (Path <> '') and FileExists(Path) then
      try
        TFile.Delete(Path);
      except
        // A log open in a viewer must not crash the settings dialog.
      end;
    end;
  finally
    DiagnosticsLock.Release;
  end;
end;

initialization
  DiagnosticsLock := TCriticalSection.Create;
  RequestedLevel := dlOff;
  EffectiveLevelAtomic := Ord(dlOff);

finalization
  TInterlocked.Exchange(EffectiveLevelAtomic, Ord(dlOff));
  FreeAndNil(DiagnosticsLock);

end.
