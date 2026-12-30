unit Ghbdtn.Layout;

interface

uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils;

const
  LANGID_RU = $0419;
  LANGID_EN = $0409;
  INPUTLANGCHANGE_FORWARD = $0002;

type
  TLangKind = (lkUnknown, lkRU, lkEN);

function GetForegroundKeyboardLayout: HKL;
function GetForegroundLangKind: TLangKind;
function LangKindToString(ALang: TLangKind): string;
{ The badge label: RU and EN in capitals while Caps Lock is on, ru and en
  otherwise. Any other layout keeps its system name. }
function LangLabel(ALang: TLangKind; ACaps: Boolean): string;
{ Whether Caps Lock is switched on (the toggle state, not the key position). }
function IsCapsLockOn: Boolean;
function HKLToLangKind(AHKL: HKL): TLangKind;
function GetHKLForLang(ALang: TLangKind): HKL;
procedure SwitchForegroundKeyboardLayout(ATargetLang: TLangKind = lkUnknown);
{ Waits until the foreground window reports ALang as its layout. The switch
  request is asynchronous: a key typed before the window applies it is typed
  on the old layout. }
function WaitForForegroundLang(ALang: TLangKind; ATimeoutMs: Cardinal): Boolean;
{ Calls ARequest until AConfirmed reports the change, at most AAttempts
  times. A window busy with input may drop a switch request, and a request
  for an explicit layout is harmless to repeat. }
function RequestUntilConfirmed(const ARequest: TProc;
  const AConfirmed: TFunc<Boolean>; AAttempts: Integer): Boolean;
{ Switches the foreground window to ALang and waits for it to apply the
  switch. False when the window still reports another layout. }
function SwitchForegroundLayoutConfirmed(ALang: TLangKind;
  ATimeoutMs: Cardinal): Boolean;

{ Shared character predicates so every module agrees on Cyrillic (including
  Ё/ё), ASCII Latin and Russian-letter punctuation keys. }
function IsCyrillicLetter(C: Char): Boolean; inline;
function IsLatinLetter(C: Char): Boolean; inline;
function IsShiftedRussianLetterKey(C: Char): Boolean; inline;
{ Folds 'ё' to 'е' and 'Ё' to 'Е' without allocating when absent. }
function FoldYo(const AText: string): string;

{ Directional conversion between English and Russian layouts. Handles the six
  characters shared by both tables (. , ; : " ?) unambiguously when AFromLang
  is known; falls back to ConvertCharSwap for lkUnknown. }
function ConvertChar(AChar: Char; AFromLang: TLangKind): Char;
function ConvertString(const AText: string; AFromLang: TLangKind): string;

function ConvertCharSwap(AChar: Char): Char;
function ConvertStringSwap(const AText: string): string;
function MapVirtualKeyToChar(VKCode: DWORD; IsShift: Boolean; ALang: TLangKind): Char;

// Whether a character of the English layout is typed by a key that is a
// Russian letter on the Russian layout: , . ; ' [ ] ` and the shifted forms
// of those, including ":" (Shift+;, the capital "Ж"). Such a character is
// punctuation or part of a Russian word.
function IsRussianLetterKey(AChar: Char): Boolean;

implementation

const
  EnLower = 'qwertyuiop[]asdfghjkl;''zxcvbnm,./`';
  RuLower = 'йцукенгшщзхъфывапролджэячсмитьбю.ё';

  EnUpper = 'QWERTYUIOP{}ASDFGHJKL:"ZXCVBNM<>?~@#$%^&*()_+';
  RuUpper = 'ЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮ,Ё"№;%:?*()_+';

  VKOrder: array[0..33] of DWORD = (
    $51, $57, $45, $52, $54, $59, $55, $49, $4F, $50, VK_OEM_4, VK_OEM_6,
    $41, $53, $44, $46, $47, $48, $4A, $4B, $4C, VK_OEM_1, VK_OEM_7,
    $5A, $58, $43, $56, $42, $4E, $4D, VK_OEM_COMMA, VK_OEM_PERIOD, VK_OEM_2, VK_OEM_3
  );

  CyrTableLow = $0401;
  CyrTableHigh = $0451;

var
  GEnToRuAscii: array[0..127] of Char;
  GRuToEnAscii: array[0..127] of Char;
  GSwapAscii: array[0..127] of Char;
  GRuToEnCyr: array[CyrTableLow..CyrTableHigh] of Char;
  GRussianLetterKeyAscii: array[0..127] of Boolean;
  GVKToIndex: array[0..255] of ShortInt;

function IsCyrillicLetter(C: Char): Boolean;
begin
  Result := ((C >= 'А') and (C <= 'я')) or (C = 'Ё') or (C = 'ё');
end;

function IsLatinLetter(C: Char): Boolean;
begin
  Result := ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z'));
end;

function IsShiftedRussianLetterKey(C: Char): Boolean;
begin
  Result := CharInSet(C, [':', '<', '>', '"', '{', '}', '~']);
end;

function FoldYo(const AText: string): string;
var
  I: Integer;
  HasYo: Boolean;
begin
  HasYo := False;
  for I := 1 to Length(AText) do
    if (AText[I] = 'ё') or (AText[I] = 'Ё') then
    begin
      HasYo := True;
      Break;
    end;
  if not HasYo then
    Exit(AText);
  Result := AText;
  UniqueString(Result);
  for I := 1 to Length(Result) do
    if Result[I] = 'ё' then
      Result[I] := 'е'
    else if Result[I] = 'Ё' then
      Result[I] := 'Е';
end;

function GetForegroundKeyboardLayout: HKL;
var
  TargetWnd: HWND;
  Info: TGUIThreadInfo;
  ThreadId: DWORD;
begin
  // Do not AttachThreadInput here. Doing that from the keyboard hook or while
  // another thread is sending input to the foreground window deadlocks and
  // Windows terminates the process with no dialog.
  Result := GetKeyboardLayout(0);
  TargetWnd := GetForegroundWindow;
  if TargetWnd = 0 then
    Exit;
  ThreadId := GetWindowThreadProcessId(TargetWnd, nil);
  ZeroMemory(@Info, SizeOf(Info));
  Info.cbSize := SizeOf(Info);
  if GetGUIThreadInfo(ThreadId, Info) then
  begin
    if Info.hwndFocus <> 0 then
      ThreadId := GetWindowThreadProcessId(Info.hwndFocus, nil)
    else if Info.hwndCaret <> 0 then
      ThreadId := GetWindowThreadProcessId(Info.hwndCaret, nil);
  end;
  if ThreadId <> 0 then
    Result := GetKeyboardLayout(ThreadId);
end;

function HKLToLangKind(AHKL: HKL): TLangKind;
var
  PrimaryLangID: WORD;
begin
  PrimaryLangID := WORD(UIntPtr(AHKL) and $03FF);
  case PrimaryLangID of
    $19: Result := lkRU; // LANG_RUSSIAN
    $09: Result := lkEN; // LANG_ENGLISH
  else
    Result := lkUnknown;
  end;
end;

function GetForegroundLangKind: TLangKind;
begin
  Result := HKLToLangKind(GetForegroundKeyboardLayout);
end;

function LangLabel(ALang: TLangKind; ACaps: Boolean): string;
begin
  Result := LangKindToString(ALang);
  if (ALang <> lkUnknown) and not ACaps then
    Result := LowerCase(Result);
end;

function IsCapsLockOn: Boolean;
begin
  Result := (GetKeyState(VK_CAPITAL) and 1) <> 0;
end;

function LangKindToString(ALang: TLangKind): string;
var
  CurHKL: HKL;
  LangID: LCID;
  Buffer: array[0..9] of Char;
begin
  case ALang of
    lkRU: Exit('RU');
    lkEN: Exit('EN');
  end;

  CurHKL := GetForegroundKeyboardLayout;
  LangID := LCID(WORD(UIntPtr(CurHKL) and $FFFF));
  if GetLocaleInfo(LangID, LOCALE_SISO639LANGNAME, Buffer, Length(Buffer)) > 0 then
    Result := UpperCase(String(Buffer))
  else
    Result := '??';

  if Length(Result) > 2 then
    Result := Copy(Result, 1, 2);
end;

function GetHKLForLang(ALang: TLangKind): HKL;
var
  Count, I: Integer;
  Layouts: array[0..31] of HKL;
  TargetID: string;
begin
  if not (ALang in [lkRU, lkEN]) then
    Exit(0);
  // Prefer an already installed layout (for example EN-GB $0809) without
  // mutating the thread's own active layout via KLF_ACTIVATE.
  Count := GetKeyboardLayoutList(Length(Layouts), Layouts[0]);
  for I := 0 to Count - 1 do
    if HKLToLangKind(Layouts[I]) = ALang then
      Exit(Layouts[I]);
  if ALang = lkRU then
    TargetID := '00000419'
  else
    TargetID := '00000409';
  Result := LoadKeyboardLayout(PChar(TargetID), 0);
end;

procedure SwitchForegroundKeyboardLayout(ATargetLang: TLangKind);
var
  ForegroundWnd: HWND;
  FocusRoot: HWND;
  TargetHKL: HKL;
  Info: TGUIThreadInfo;
begin
  ForegroundWnd := GetForegroundWindow;
  if ForegroundWnd = 0 then Exit;

  if ATargetLang = lkUnknown then
  begin
    // A cycle request is sent once: every extra copy would step again.
    PostMessage(ForegroundWnd, WM_INPUTLANGCHANGEREQUEST, 0,
      INPUTLANGCHANGE_FORWARD);
    Exit;
  end;

  TargetHKL := GetHKLForLang(ATargetLang);
  PostMessage(ForegroundWnd, WM_INPUTLANGCHANGEREQUEST, 0, LPARAM(TargetHKL));

  // A control with the focus is a child window and ignores the request; the
  // top-level window above it takes it. When that window is not the
  // foreground one (a host window of another thread), it gets the request
  // too. Repeating an explicit layout is harmless.
  ZeroMemory(@Info, SizeOf(Info));
  Info.cbSize := SizeOf(Info);
  if GetGUIThreadInfo(GetWindowThreadProcessId(ForegroundWnd, nil), Info) and
     (Info.hwndFocus <> 0) then
  begin
    FocusRoot := GetAncestor(Info.hwndFocus, GA_ROOT);
    if (FocusRoot <> 0) and (FocusRoot <> ForegroundWnd) then
      PostMessage(FocusRoot, WM_INPUTLANGCHANGEREQUEST, 0, LPARAM(TargetHKL));
  end;
end;

function WaitForForegroundLang(ALang: TLangKind; ATimeoutMs: Cardinal): Boolean;
var
  Deadline: UInt64;
begin
  Deadline := GetTickCount64 + ATimeoutMs;
  repeat
    if GetForegroundLangKind = ALang then
      Exit(True);
    Sleep(4);
  until GetTickCount64 >= Deadline;
  Result := False;
end;

function RequestUntilConfirmed(const ARequest: TProc;
  const AConfirmed: TFunc<Boolean>; AAttempts: Integer): Boolean;
var
  Attempt: Integer;
begin
  for Attempt := 1 to AAttempts do
  begin
    ARequest();
    if AConfirmed() then
      Exit(True);
  end;
  Result := False;
end;

function SwitchForegroundLayoutConfirmed(ALang: TLangKind;
  ATimeoutMs: Cardinal): Boolean;
const
  SwitchAttempts = 2;
begin
  Result := RequestUntilConfirmed(
    procedure
    begin
      SwitchForegroundKeyboardLayout(ALang);
    end,
    function: Boolean
    begin
      Result := WaitForForegroundLang(ALang, ATimeoutMs);
    end, SwitchAttempts);
end;

function ConvertChar(AChar: Char; AFromLang: TLangKind): Char;
var
  Code: Word;
begin
  Code := Ord(AChar);
  if AFromLang = lkEN then
  begin
    if Code <= 127 then
      Exit(GEnToRuAscii[Code]);
    Exit(AChar);
  end;
  if AFromLang = lkRU then
  begin
    if Code <= 127 then
      Exit(GRuToEnAscii[Code]);
    if (Code >= CyrTableLow) and (Code <= CyrTableHigh) then
      Exit(GRuToEnCyr[Code]);
    if AChar = #$2116 then
      Exit('#');
    Exit(AChar);
  end;
  Result := ConvertCharSwap(AChar);
end;

function ConvertString(const AText: string; AFromLang: TLangKind): string;
var
  I, Len: Integer;
begin
  Len := Length(AText);
  if Len = 0 then
    Exit('');
  SetLength(Result, Len);
  for I := 1 to Len do
    Result[I] := ConvertChar(AText[I], AFromLang);
end;

function ConvertCharSwap(AChar: Char): Char;
var
  Code: Word;
begin
  Code := Ord(AChar);
  if Code <= 127 then
    Exit(GSwapAscii[Code]);
  if (Code >= CyrTableLow) and (Code <= CyrTableHigh) then
    Exit(GRuToEnCyr[Code]);
  if AChar = #$2116 then
    Exit('#');
  Result := AChar;
end;

function ConvertStringSwap(const AText: string): string;
var
  I, Len: Integer;
begin
  Len := Length(AText);
  if Len = 0 then
    Exit('');
  SetLength(Result, Len);
  for I := 1 to Len do
    Result[I] := ConvertCharSwap(AText[I]);
end;

function IsRussianLetterKey(AChar: Char): Boolean;
begin
  Result := (Ord(AChar) <= 127) and GRussianLetterKeyAscii[Ord(AChar)];
end;

function MapVirtualKeyToChar(VKCode: DWORD; IsShift: Boolean; ALang: TLangKind): Char;
var
  Idx: ShortInt;
begin
  Result := #0;
  if VKCode <= 255 then
  begin
    Idx := GVKToIndex[VKCode];
    if Idx >= 0 then
    begin
      if ALang = lkRU then
      begin
        if IsShift then
          Exit(RuUpper[Idx + 1]);
        Exit(RuLower[Idx + 1]);
      end;
      if IsShift then
        Exit(EnUpper[Idx + 1]);
      Exit(EnLower[Idx + 1]);
    end;
  end;

  if VKCode = VK_OEM_MINUS then
  begin
    if IsShift then
      Exit('_')
    else
      Exit('-');
  end;
  if VKCode = VK_OEM_PLUS then
  begin
    if IsShift then
      Exit('+')
    else
      Exit('=');
  end;
  if VKCode = VK_OEM_5 then
  begin
    if not IsShift then
      Exit('\');
    if ALang = lkRU then
      Exit('/')
    else
      Exit('|');
  end;

  if (VKCode >= Ord('0')) and (VKCode <= Ord('9')) then
    Result := Char(VKCode);
end;

procedure InitLayoutTables;
var
  I: Integer;
  Code: Word;
begin
  for I := 0 to 127 do
  begin
    GEnToRuAscii[I] := Char(I);
    GRuToEnAscii[I] := Char(I);
    GSwapAscii[I] := Char(I);
    GRussianLetterKeyAscii[I] := False;
  end;
  for I := CyrTableLow to CyrTableHigh do
    GRuToEnCyr[I] := Char(I);
  for I := 0 to 255 do
    GVKToIndex[I] := -1;

  // Fill in reverse priority order so earlier entries win just like Pos().
  for I := Length(EnUpper) downto 1 do
  begin
    Code := Ord(EnUpper[I]);
    if Code <= 127 then
      GEnToRuAscii[Code] := RuUpper[I];
  end;
  for I := Length(EnLower) downto 1 do
  begin
    Code := Ord(EnLower[I]);
    if Code <= 127 then
      GEnToRuAscii[Code] := RuLower[I];
  end;

  for I := Length(RuUpper) downto 1 do
  begin
    Code := Ord(RuUpper[I]);
    if Code <= 127 then
      GRuToEnAscii[Code] := EnUpper[I]
    else if (Code >= CyrTableLow) and (Code <= CyrTableHigh) then
      GRuToEnCyr[Code] := EnUpper[I];
  end;
  for I := Length(RuLower) downto 1 do
  begin
    Code := Ord(RuLower[I]);
    if Code <= 127 then
      GRuToEnAscii[Code] := EnLower[I]
    else if (Code >= CyrTableLow) and (Code <= CyrTableHigh) then
      GRuToEnCyr[Code] := EnLower[I];
  end;

  // ConvertCharSwap priority: EnLower > EnUpper > RuLower > RuUpper.
  for I := Length(RuUpper) downto 1 do
  begin
    Code := Ord(RuUpper[I]);
    if Code <= 127 then
      GSwapAscii[Code] := EnUpper[I];
  end;
  for I := Length(RuLower) downto 1 do
  begin
    Code := Ord(RuLower[I]);
    if Code <= 127 then
      GSwapAscii[Code] := EnLower[I];
  end;
  for I := Length(EnUpper) downto 1 do
  begin
    Code := Ord(EnUpper[I]);
    if Code <= 127 then
      GSwapAscii[Code] := RuUpper[I];
  end;
  for I := Length(EnLower) downto 1 do
  begin
    Code := Ord(EnLower[I]);
    if Code <= 127 then
      GSwapAscii[Code] := RuLower[I];
  end;

  for I := 0 to 127 do
    if CharInSet(AnsiChar(I), [',', '.', ';', '''', '[', ']', '`', ':', '<',
      '>', '"', '{', '}', '~']) then
      GRussianLetterKeyAscii[I] := True;

  for I := Low(VKOrder) to High(VKOrder) do
    if VKOrder[I] <= 255 then
      GVKToIndex[VKOrder[I]] := ShortInt(I);
end;

initialization
  InitLayoutTables;

end.
