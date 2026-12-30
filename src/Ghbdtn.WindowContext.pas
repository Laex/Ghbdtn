unit Ghbdtn.WindowContext;

interface

uses
  Winapi.Windows,
  Ghbdtn.Settings;

type
  { Tracks the active foreground window, the last external application window,
    and caches per-process settings keyed by AppSettings.ConfigStamp so the
    low-level keyboard hook avoids lock acquisitions and wildcard scans on
    every keystroke. }
  TWindowContext = record
  private
    FLastWindow: HWND;
    FCurrentProcess: string;
    FLastExternalWindow: HWND;
    FLastExternalProcess: string;
    FReady: Boolean;
    FTemporarilyDisabledProcess: string;
    FCachedStamp: Integer;
    FCachedExcluded: Boolean;
    FCachedProfile: TApplicationProfile;
    FCachedPauseInFullscreen: Boolean;
    FCachedLearningProcess: string;
    procedure EnsureCache;
  public
    { Updates window and process tracking when AWindow changed. Returns True
      when AWindow differs from LastWindow so the caller can reset per-window
      typing state. }
    function Sync(AWindow: HWND): Boolean;
    function IsExcluded: Boolean;
    function Profile: TApplicationProfile;
    function IsFullscreenPaused: Boolean;
    function IsApplicationEnabled: Boolean;
    function LearningProcessName: string;
    function ToggleTemporarilyDisabled: Boolean;
    function IsTemporarilyDisabled: Boolean;
    function ToggleExternalAutoSwitchRule: Boolean;
    function IsExternalAutoSwitchEnabled: Boolean;
    function AddExternalToExclusions: Boolean;
    property LastWindow: HWND read FLastWindow;
    property CurrentProcess: string read FCurrentProcess;
    property LastExternalWindow: HWND read FLastExternalWindow;
    property LastExternalProcess: string read FLastExternalProcess;
    property Ready: Boolean read FReady;
  end;

{ The full path of the executable that owns AWindow, or '' when the process
  cannot be opened. }
function QueryWindowProcessImagePath(AWindow: HWND): string;
function IsOwnProcessWindow(AWindow: HWND): Boolean;

implementation

uses
  System.SysUtils,
  Ghbdtn.Fullscreen,
  Ghbdtn.KeyState;

const
  ProcessQueryLimitedInformation = $1000;

function QueryFullProcessImageNameW(AProcess: THandle; AFlags: DWORD;
  AExeName: PWideChar; var ASize: DWORD): BOOL; stdcall;
  external kernel32 name 'QueryFullProcessImageNameW';

function QueryWindowProcessImagePath(AWindow: HWND): string;
var
  ProcessId: DWORD;
  ProcessHandle: THandle;
  Buffer: array[0..MAX_PATH] of Char;
  Size: DWORD;
begin
  Result := '';
  GetWindowThreadProcessId(AWindow, ProcessId);
  // The limited right is enough for QueryFullProcessImageName and, unlike
  // PROCESS_VM_READ, is granted for elevated processes too.
  ProcessHandle := OpenProcess(ProcessQueryLimitedInformation, False,
    ProcessId);
  if ProcessHandle = 0 then
    Exit;
  try
    Size := Length(Buffer);
    if QueryFullProcessImageNameW(ProcessHandle, 0, Buffer, Size) then
      SetString(Result, Buffer, Size);
  finally
    CloseHandle(ProcessHandle);
  end;
end;

function IsOwnProcessWindow(AWindow: HWND): Boolean;
var
  ProcessId: DWORD;
begin
  ProcessId := 0;
  GetWindowThreadProcessId(AWindow, ProcessId);
  Result := ProcessId = GetCurrentProcessId;
end;

procedure TWindowContext.EnsureCache;
var
  Stamp: Integer;
begin
  Stamp := AppSettings.ConfigStamp;
  if FCachedStamp = Stamp then
    Exit;
  FCachedExcluded := AppSettings.IsProcessExcluded(FCurrentProcess);
  FCachedProfile := AppSettings.ResolveProfile(FCurrentProcess);
  FCachedPauseInFullscreen := AppSettings.PauseInFullscreen;
  FCachedLearningProcess := LowerCase(ExtractFileName(FCurrentProcess));
  if FCachedLearningProcess = '' then
    FCachedLearningProcess := LowerCase(ExtractFileName(FLastExternalProcess));
  FCachedStamp := Stamp;
end;

function TWindowContext.Sync(AWindow: HWND): Boolean;
var
  ProcessId: DWORD;
  WindowClass: array[0..255] of Char;
begin
  Result := False;
  if (AWindow = FLastWindow) and FReady then
    Exit;
  if AWindow <> FLastWindow then
  begin
    FLastWindow := AWindow;
    Result := True;
  end;
  FCurrentProcess := QueryWindowProcessImagePath(AWindow);
  FReady := True;
  FCachedStamp := 0;
  ProcessId := 0;
  GetWindowThreadProcessId(AWindow, ProcessId);
  WindowClass[0] := #0;
  GetClassName(AWindow, WindowClass, Length(WindowClass));
  if IsUsableExternalTarget(ProcessId, GetCurrentProcessId, WindowClass) then
  begin
    FLastExternalWindow := AWindow;
    FLastExternalProcess := FCurrentProcess;
  end;
end;

function TWindowContext.IsExcluded: Boolean;
begin
  EnsureCache;
  Result := FCachedExcluded;
end;

function TWindowContext.Profile: TApplicationProfile;
begin
  EnsureCache;
  Result := FCachedProfile;
end;

function TWindowContext.IsFullscreenPaused: Boolean;
begin
  EnsureCache;
  if not FCachedPauseInFullscreen then
    Exit(False);
  // Read the cached state updated by the periodic timer so WH_KEYBOARD_LL
  // never invokes shell RPCs.
  Result := IsForegroundFullscreenCached;
end;

function TWindowContext.IsApplicationEnabled: Boolean;
begin
  if not FReady then
    Exit(False);
  EnsureCache;
  Result := (not FCachedExcluded) and
    not SameText(FCurrentProcess, FTemporarilyDisabledProcess) and
    not IsFullscreenPaused;
end;

function TWindowContext.LearningProcessName: string;
begin
  EnsureCache;
  Result := FCachedLearningProcess;
end;

function TWindowContext.ToggleTemporarilyDisabled: Boolean;
begin
  Result := False;
  if (FLastExternalProcess = '') or not IsWindow(FLastExternalWindow) then
    Exit;
  if SameText(FLastExternalProcess, FTemporarilyDisabledProcess) then
    FTemporarilyDisabledProcess := ''
  else
    FTemporarilyDisabledProcess := FLastExternalProcess;
  Result := True;
end;

function TWindowContext.IsTemporarilyDisabled: Boolean;
begin
  Result := (FLastExternalProcess <> '') and
    IsWindow(FLastExternalWindow) and
    SameText(FLastExternalProcess, FTemporarilyDisabledProcess);
end;

function TWindowContext.ToggleExternalAutoSwitchRule: Boolean;
begin
  Result := False;
  if (FLastExternalProcess = '') or not IsWindow(FLastExternalWindow) then
    Exit;
  AppSettings.SetApplicationRule(FLastExternalProcess,
    not AppSettings.IsAutoSwitchEnabledFor(FLastExternalProcess));
  FCachedStamp := 0;
  Result := True;
end;

function TWindowContext.IsExternalAutoSwitchEnabled: Boolean;
begin
  Result := (FLastExternalProcess <> '') and
    IsWindow(FLastExternalWindow) and
    AppSettings.IsAutoSwitchEnabledFor(FLastExternalProcess);
end;

function TWindowContext.AddExternalToExclusions: Boolean;
var
  ProcessName: string;
begin
  Result := False;
  if not IsWindow(FLastExternalWindow) then
    Exit;
  ProcessName := LowerCase(ExtractFileName(FLastExternalProcess));
  if (ProcessName = '') or AppSettings.IsProcessExcluded(ProcessName) then
    Exit;
  AppSettings.AddExclusion(ProcessName);
  FCachedStamp := 0;
  Result := True;
end;

end.
