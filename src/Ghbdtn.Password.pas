unit Ghbdtn.Password;

interface

uses
  Winapi.Windows;

function LooksLikePasswordControl(AStyle: NativeInt; APasswordChar: Integer): Boolean;
function IsClassicEditClass(const AClassName: string): Boolean;
function AutomationPasswordProbeApplies(const AClassName: string): Boolean;
function IsFocusedPasswordField: Boolean;

implementation

uses
  System.SysUtils,
  Ghbdtn.FieldWatch;

const
  PasswordParentDepth = 3;

function LooksLikePasswordControl(AStyle: NativeInt; APasswordChar: Integer): Boolean;
begin
  Result := ((AStyle and ES_PASSWORD) <> 0) or (APasswordChar <> 0);
end;

function IsClassicEditClass(const AClassName: string): Boolean;
begin
  Result := SameText(AClassName, 'Edit') or
    SameText(AClassName, 'RichEdit20W') or
    SameText(AClassName, 'RichEdit20A') or
    SameText(AClassName, 'RICHEDIT50W');
end;

function AutomationPasswordProbeApplies(const AClassName: string): Boolean;
begin
  // Classic edit controls expose ES_PASSWORD directly.
  Result := not IsClassicEditClass(AClassName);
end;

function FocusWindow(out AForeground: HWND): HWND;
var
  Info: TGUIThreadInfo;
  ThreadId: DWORD;
begin
  Result := 0;
  AForeground := GetForegroundWindow;
  if AForeground = 0 then
    Exit;
  ThreadId := GetWindowThreadProcessId(AForeground, nil);
  ZeroMemory(@Info, SizeOf(Info));
  Info.cbSize := SizeOf(Info);
  if GetGUIThreadInfo(ThreadId, Info) and (Info.hwndFocus <> 0) then
    Result := Info.hwndFocus
  else
    Result := AForeground;
end;

function WindowStyleIsPassword(AWindow: HWND): Boolean;
begin
  Result := (AWindow <> 0) and IsWindow(AWindow) and
    LooksLikePasswordControl(GetWindowLong(AWindow, GWL_STYLE), 0);
end;

{ Called from the low-level keyboard hook: never performs cross-process
  SendMessageTimeout or COM/UIA calls on the hook stack. Modern controls
  (browsers, Electron, WPF, Qt) are tracked asynchronously by TFieldWatcher,
  which updates per-element even when multiple fields share one HWND. }
function IsFocusedPasswordField: Boolean;
var
  Foreground, Current: HWND;
  Steps: Integer;
begin
  Current := FocusWindow(Foreground);
  if IsTrackedPasswordField(Foreground) then
    Exit(True);
  Steps := 0;
  while (Current <> 0) and (Steps < PasswordParentDepth) do
  begin
    if WindowStyleIsPassword(Current) then
      Exit(True);
    Current := GetParent(Current);
    Inc(Steps);
  end;
  Result := False;
end;

end.
