unit Ghbdtn.Fixer;

interface

uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils;

const
  GHBDTN_INPUT_SIGNATURE: ULONG_PTR = ULONG_PTR($47484244544E5632);

function IsOwnInput(AExtraInfo: ULONG_PTR): Boolean;
function IsTargetWindowValid(ATargetWindow: HWND): Boolean;
{ The control that has the keyboard focus in the foreground window, or 0. }
function ForegroundFocusWindow: HWND;

function EnsureModifiersReleased: Boolean;
function SendMarkedKey(AVirtualKey: Word; AKeyUp: Boolean = False;
  AScanCode: Word = 0; AFlags: DWORD = 0): Boolean;
function SendMarkedKeyPress(AVirtualKey: Word): Boolean;
{ Single non-blocking press without sleep retries, safe from a keyboard hook. }
procedure SendMarkedKeyPressNoRetry(AVirtualKey: Word);
{ Presses an arrow key ACount times, with Shift held to extend a selection. }
function SendMarkedArrow(AVirtualKey: Word; ACount: Integer;
  AWithShift: Boolean): Boolean;
function SendMarkedShortcut(AModifier, AKey: Word): Boolean;
function SendMarkedWordReplacement(ABackspaces: Integer; const AText: string;
  ATrailingKey: Word; ATargetWindow: HWND = 0): Boolean;
function SendMarkedReplay(AVirtualKey, AScanCode: Word; AFlags: DWORD): Boolean;
function TryCopySelection(ATargetWindow: HWND): Boolean;
function TryPasteClipboard(ATargetWindow: HWND): Boolean;

implementation

const
  SendRetryCount = 3;
  SendRetryDelayMs = 5;
  UnicodeCharGapMs = 3;
  BackspaceSettleMs = 15;
  ModifierReleaseAttempts = 10;
  ModifierReleaseDelayMs = 10;

function IsOwnInput(AExtraInfo: ULONG_PTR): Boolean;
begin
  Result := AExtraInfo = GHBDTN_INPUT_SIGNATURE;
end;

function IsTargetWindowValid(ATargetWindow: HWND): Boolean;
begin
  Result := (ATargetWindow <> 0) and IsWindow(ATargetWindow) and
    (GetForegroundWindow = ATargetWindow);
end;

function ForegroundFocusWindow: HWND;
var
  Info: TGUIThreadInfo;
  Foreground: HWND;
  ThreadId: DWORD;
begin
  Result := 0;
  Foreground := GetForegroundWindow;
  if Foreground = 0 then
    Exit;
  ThreadId := GetWindowThreadProcessId(Foreground, nil);
  ZeroMemory(@Info, SizeOf(Info));
  Info.cbSize := SizeOf(Info);
  if GetGUIThreadInfo(ThreadId, Info) then
    Result := Info.hwndFocus;
end;

{ Advances past events already accepted by SendInput so a partial delivery
  never replays earlier Backspace or shortcut events. }
function SendInputSliceWithRetry(PFirst: PInput; ACount: Integer): Boolean;
var
  Offset, Remaining, Attempt: Integer;
  Sent: UINT;
begin
  if (PFirst = nil) or (ACount <= 0) then
    Exit(False);
  Offset := 0;
  Remaining := ACount;
  Attempt := 0;
  while Remaining > 0 do
  begin
    Sent := SendInput(UINT(Remaining), PInput(PByte(PFirst) + Offset * SizeOf(TInput))^,
      SizeOf(TInput));
    if Sent > 0 then
    begin
      Inc(Offset, Integer(Sent));
      Dec(Remaining, Integer(Sent));
      Attempt := 0;
      Continue;
    end;
    Inc(Attempt);
    if Attempt >= SendRetryCount then
      Exit(False);
    Sleep(SendRetryDelayMs);
  end;
  Result := True;
end;

function SendInputsWithRetry(var AInputs: array of TInput): Boolean;
begin
  if Length(AInputs) = 0 then
    Exit(False);
  Result := SendInputSliceWithRetry(@AInputs[0], Length(AInputs));
end;

function SendMarkedKey(AVirtualKey: Word; AKeyUp: Boolean;
  AScanCode: Word; AFlags: DWORD): Boolean;
var
  Input: array[0..0] of TInput;
begin
  ZeroMemory(@Input[0], SizeOf(Input[0]));
  Input[0].Itype := INPUT_KEYBOARD;
  Input[0].ki.wVk := AVirtualKey;
  Input[0].ki.wScan := AScanCode;
  Input[0].ki.dwFlags := AFlags;
  if AKeyUp then
    Input[0].ki.dwFlags := Input[0].ki.dwFlags or KEYEVENTF_KEYUP;
  Input[0].ki.dwExtraInfo := GHBDTN_INPUT_SIGNATURE;
  Result := SendInputsWithRetry(Input);
end;

function KeyIsDown(AVirtualKey: Word): Boolean; inline;
begin
  Result := (GetAsyncKeyState(AVirtualKey) and $8000) <> 0;
end;

{ Releases only modifiers that are actually held down, preserving extended-key
  flags for right-side modifiers and Win keys and avoiding spurious Alt key-ups
  that would activate a window's menu bar. }
function EnsureModifiersReleased: Boolean;
var
  Attempt: Integer;
  AnyHeld: Boolean;
begin
  for Attempt := 1 to ModifierReleaseAttempts do
  begin
    AnyHeld := False;
    if KeyIsDown(VK_LSHIFT) then
    begin
      AnyHeld := True;
      SendMarkedKey(VK_LSHIFT, True);
    end;
    if KeyIsDown(VK_RSHIFT) then
    begin
      AnyHeld := True;
      SendMarkedKey(VK_RSHIFT, True);
    end;
    if KeyIsDown(VK_SHIFT) and not AnyHeld then
    begin
      AnyHeld := True;
      SendMarkedKey(VK_SHIFT, True);
    end;
    if KeyIsDown(VK_LCONTROL) then
    begin
      AnyHeld := True;
      SendMarkedKey(VK_LCONTROL, True);
    end;
    if KeyIsDown(VK_RCONTROL) then
    begin
      AnyHeld := True;
      SendMarkedKey(VK_RCONTROL, True, 0, KEYEVENTF_EXTENDEDKEY);
    end;
    if KeyIsDown(VK_LMENU) then
    begin
      AnyHeld := True;
      SendMarkedKey(VK_LMENU, True);
    end;
    if KeyIsDown(VK_RMENU) then
    begin
      AnyHeld := True;
      SendMarkedKey(VK_RMENU, True, 0, KEYEVENTF_EXTENDEDKEY);
    end;
    if KeyIsDown(VK_LWIN) then
    begin
      AnyHeld := True;
      SendMarkedKey(VK_LWIN, True, 0, KEYEVENTF_EXTENDEDKEY);
    end;
    if KeyIsDown(VK_RWIN) then
    begin
      AnyHeld := True;
      SendMarkedKey(VK_RWIN, True, 0, KEYEVENTF_EXTENDEDKEY);
    end;
    if not AnyHeld then
      Exit(True);
    Sleep(ModifierReleaseDelayMs);
  end;
  Result := not (KeyIsDown(VK_SHIFT) or KeyIsDown(VK_LSHIFT) or
    KeyIsDown(VK_RSHIFT) or KeyIsDown(VK_CONTROL) or KeyIsDown(VK_MENU) or
    KeyIsDown(VK_LWIN) or KeyIsDown(VK_RWIN));
end;

function SendMarkedArrow(AVirtualKey: Word; ACount: Integer;
  AWithShift: Boolean): Boolean;
const
  ArrowChunk = 256;
var
  Inputs: TArray<TInput>;
  Done, Count, I, Index: Integer;
begin
  Result := True;
  if ACount <= 0 then
    Exit;
  if AWithShift then
    Result := SendMarkedKey(VK_SHIFT);
  Done := 0;
  while Result and (Done < ACount) do
  begin
    Count := ACount - Done;
    if Count > ArrowChunk then
      Count := ArrowChunk;
    SetLength(Inputs, Count * 2);
    ZeroMemory(@Inputs[0], Length(Inputs) * SizeOf(TInput));
    for I := 0 to Count - 1 do
    begin
      Index := I * 2;
      Inputs[Index].Itype := INPUT_KEYBOARD;
      Inputs[Index].ki.wVk := AVirtualKey;
      Inputs[Index].ki.dwFlags := KEYEVENTF_EXTENDEDKEY;
      Inputs[Index].ki.dwExtraInfo := GHBDTN_INPUT_SIGNATURE;
      Inputs[Index + 1] := Inputs[Index];
      Inputs[Index + 1].ki.dwFlags := KEYEVENTF_EXTENDEDKEY or KEYEVENTF_KEYUP;
    end;
    Result := SendInputsWithRetry(Inputs);
    Inc(Done, Count);
  end;
  if AWithShift then
    SendMarkedKey(VK_SHIFT, True);
end;

function SendMarkedKeyPress(AVirtualKey: Word): Boolean;
var
  Inputs: array[0..1] of TInput;
begin
  ZeroMemory(@Inputs[0], SizeOf(Inputs));
  Inputs[0].Itype := INPUT_KEYBOARD;
  Inputs[0].ki.wVk := AVirtualKey;
  Inputs[0].ki.dwExtraInfo := GHBDTN_INPUT_SIGNATURE;
  Inputs[1] := Inputs[0];
  Inputs[1].ki.dwFlags := KEYEVENTF_KEYUP;
  Result := SendInputsWithRetry(Inputs);
end;

procedure SendMarkedKeyPressNoRetry(AVirtualKey: Word);
var
  Inputs: array[0..1] of TInput;
begin
  ZeroMemory(@Inputs[0], SizeOf(Inputs));
  Inputs[0].Itype := INPUT_KEYBOARD;
  Inputs[0].ki.wVk := AVirtualKey;
  Inputs[0].ki.dwExtraInfo := GHBDTN_INPUT_SIGNATURE;
  Inputs[1] := Inputs[0];
  Inputs[1].ki.dwFlags := KEYEVENTF_KEYUP;
  SendInput(Length(Inputs), Inputs[0], SizeOf(TInput));
end;

function SendMarkedShortcut(AModifier, AKey: Word): Boolean;
var
  Inputs: array[0..3] of TInput;
  I: Integer;
begin
  ZeroMemory(@Inputs[0], SizeOf(Inputs));
  for I := Low(Inputs) to High(Inputs) do
  begin
    Inputs[I].Itype := INPUT_KEYBOARD;
    Inputs[I].ki.dwExtraInfo := GHBDTN_INPUT_SIGNATURE;
  end;
  Inputs[0].ki.wVk := AModifier;
  Inputs[1].ki.wVk := AKey;
  Inputs[2].ki.wVk := AKey;
  Inputs[2].ki.dwFlags := KEYEVENTF_KEYUP;
  Inputs[3].ki.wVk := AModifier;
  Inputs[3].ki.dwFlags := KEYEVENTF_KEYUP;
  Result := SendInputsWithRetry(Inputs);
end;

function SendMarkedWordReplacement(ABackspaces: Integer; const AText: string;
  ATrailingKey: Word; ATargetWindow: HWND): Boolean;
var
  Inputs: TArray<TInput>;
  Count, Index, I, Slice: Integer;
begin
  if ABackspaces < 0 then
    ABackspaces := 0;
  if (ABackspaces = 0) and (AText = '') and (ATrailingKey = 0) then
    Exit(True);
  Count := ABackspaces * 2 + Length(AText) * 2;
  if ATrailingKey <> 0 then
    Inc(Count, 2);
  SetLength(Inputs, Count);
  FillChar(Inputs[0], Count * SizeOf(TInput), 0);
  Index := 0;
  for I := 1 to ABackspaces do
  begin
    Inputs[Index].Itype := INPUT_KEYBOARD;
    Inputs[Index].ki.wVk := VK_BACK;
    Inputs[Index].ki.dwExtraInfo := GHBDTN_INPUT_SIGNATURE;
    Inputs[Index + 1] := Inputs[Index];
    Inputs[Index + 1].ki.dwFlags := KEYEVENTF_KEYUP;
    Inc(Index, 2);
  end;
  for I := 1 to Length(AText) do
  begin
    Inputs[Index].Itype := INPUT_KEYBOARD;
    Inputs[Index].ki.wScan := Word(AText[I]);
    Inputs[Index].ki.dwFlags := KEYEVENTF_UNICODE;
    Inputs[Index].ki.dwExtraInfo := GHBDTN_INPUT_SIGNATURE;
    Inputs[Index + 1] := Inputs[Index];
    Inputs[Index + 1].ki.dwFlags := KEYEVENTF_UNICODE or KEYEVENTF_KEYUP;
    Inc(Index, 2);
  end;
  if ATrailingKey <> 0 then
  begin
    Inputs[Index].Itype := INPUT_KEYBOARD;
    Inputs[Index].ki.wVk := ATrailingKey;
    Inputs[Index].ki.dwExtraInfo := GHBDTN_INPUT_SIGNATURE;
    Inputs[Index + 1] := Inputs[Index];
    Inputs[Index + 1].ki.dwFlags := KEYEVENTF_KEYUP;
  end;

  // A key typed meanwhile is queued by the hook behind the replacement. Each
  // Unicode character is sent on its own: a target that has not yet read the
  // earlier characters of one large batch turns all of them into the last one.
  Result := True;
  Index := 0;
  while Result and (Index < Count) do
  begin
    if (ATargetWindow <> 0) and not IsTargetWindowValid(ATargetWindow) then
      Exit(False);
    if Index < ABackspaces * 2 then
      Slice := ABackspaces * 2
    else
      Slice := 2;
    if Index + Slice > Count then
      Slice := Count - Index;
    Result := SendInputSliceWithRetry(@Inputs[Index], Slice);
    Inc(Index, Slice);
    if Result and (Index < Count) then
      if Index <= ABackspaces * 2 then
        Sleep(BackspaceSettleMs)
      else
        Sleep(UnicodeCharGapMs);
  end;
end;

function SendMarkedReplay(AVirtualKey, AScanCode: Word; AFlags: DWORD): Boolean;
begin
  Result := SendMarkedKey(AVirtualKey, (AFlags and KEYEVENTF_KEYUP) <> 0,
    AScanCode, AFlags and not KEYEVENTF_KEYUP);
end;

function TryCopySelection(ATargetWindow: HWND): Boolean;
begin
  Result := False;
  if not IsTargetWindowValid(ATargetWindow) then
    Exit;
  if not EnsureModifiersReleased then
    Exit;
  Result := SendMarkedShortcut(VK_CONTROL, Ord('C'));
end;

function TryPasteClipboard(ATargetWindow: HWND): Boolean;
begin
  Result := False;
  if not IsTargetWindowValid(ATargetWindow) then
    Exit;
  if not EnsureModifiersReleased then
    Exit;
  Result := SendMarkedShortcut(VK_CONTROL, Ord('V'));
end;

end.
