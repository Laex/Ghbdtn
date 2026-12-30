unit Ghbdtn.InputWorker;

interface

uses
  Winapi.Windows,
  System.Classes,
  Winapi.UIAutomation,
  Ghbdtn.InputQueue;

type
  TRememberCaseCallback = reference to procedure(const AText: string);
  TRememberSelectionCallback = reference to procedure(
    const AOriginal, AConverted: string);

  TInputWorker = class(TThread)
  private
    FQueue: TInputQueue;
    FUiaClient: IUIAutomation;
    FOnRememberCase: TRememberCaseCallback;
    FOnRememberSelection: TRememberSelectionCallback;
    function EnsureUiaClient: IUIAutomation;
    function TryUiaCaretRead(out ARead: Pointer): Boolean;
    procedure ExecuteWork(const AItem: TInputWorkItem);
    procedure RunWork(const AItem: TInputWorkItem);
    procedure ExecuteWordReplacement(const AItem: TInputWorkItem);
    procedure ExecuteSelectionReplacement(const AItem: TInputWorkItem);
    procedure ExecuteReplaceBeforeCaret(const AItem: TInputWorkItem);
  protected
    procedure Execute; override;
  public
    constructor Create(AQueue: TInputQueue;
      const AOnRememberCase: TRememberCaseCallback = nil;
      const AOnRememberSelection: TRememberSelectionCallback = nil);
  end;

implementation

uses
  Winapi.Messages,
  Winapi.ActiveX,
  System.SysUtils,
  Ghbdtn.Analyzer,
  Ghbdtn.CaretHint,
  Ghbdtn.Clipboard,
  Ghbdtn.Fixer,
  Ghbdtn.Layout,
  Ghbdtn.Learning,
  Ghbdtn.Sound,
  Ghbdtn.Translit,
  Ghbdtn.Diagnostics,
  Ghbdtn.Settings;

const
  CopyPollMs = 8;
  CopyWaitMs = 110;
  PasteSettleDelayMs = 80;
  PasteProbeTimeoutMs = 250;
  PasteHungDelayMs = 400;
  ActivateWaitMs = 500;
  ActivateSettleMs = 40;
  SelectionCopyAttempts = 2;
  LayoutSwitchWaitMs = 250;
  MaxSelectionChars = 4096;
  MaxCaretWordChars = 128;
  ProcessQueryLimitedInfo = $1000;

function QueryFullProcessImageNameW(AProcess: THandle; AFlags: DWORD;
  AExeName: PWideChar; var ASize: DWORD): BOOL; stdcall;
  external kernel32 name 'QueryFullProcessImageNameW';

function WindowProcessExeName(AWindow: HWND): string;
var
  Pid, Size: DWORD;
  Handle: THandle;
  Buf: array[0..MAX_PATH] of Char;
begin
  Result := '';
  if AWindow = 0 then
    Exit;
  Pid := 0;
  GetWindowThreadProcessId(AWindow, Pid);
  if Pid = 0 then
    Exit;
  Handle := OpenProcess(ProcessQueryLimitedInfo, False, Pid);
  if Handle = 0 then
    Exit;
  try
    Size := Length(Buf);
    if QueryFullProcessImageNameW(Handle, 0, Buf, Size) then
      Result := LowerCase(ExtractFileName(string(Buf)));
  finally
    CloseHandle(Handle);
  end;
end;

type
  { Standard IUIAutomationTextRange with an explicit BSTR out parameter for
    GetText (Winapi.UIAutomation declares PChar). }
  IUIAutomationTextRangeText = interface(IUnknown)
    ['{A543CC6A-F4AE-494B-8239-C814481187A8}']
    function Clone(out clonedRange: IUIAutomationTextRange): HRESULT; stdcall;
    function Compare(const range: IUIAutomationTextRange;
      out areSame: Integer): HRESULT; stdcall;
    function CompareEndpoints(srcEndPoint: TextPatternRangeEndpoint;
      const range: IUIAutomationTextRange;
      targetEndPoint: TextPatternRangeEndpoint;
      out compValue: Integer): HRESULT; stdcall;
    function ExpandToEnclosingUnit(textUnit: TextUnit): HRESULT; stdcall;
    function FindAttribute(attr: Integer; val: OleVariant;
      backward: Integer; out found: IUIAutomationTextRange): HRESULT; stdcall;
    function FindText(const text: WideString; backward: Integer;
      ignoreCase: Integer; out found: IUIAutomationTextRange): HRESULT; stdcall;
    function GetAttributeValue(attr: Integer;
      out value: OleVariant): HRESULT; stdcall;
    function GetBoundingRectangles(out boundingRects: PSafeArray): HRESULT; stdcall;
    function GetEnclosingElement(out enclosingElement: IUIAutomationElement): HRESULT; stdcall;
    function GetText(maxLength: Integer; out text: WideString): HRESULT; stdcall;
  end;

  TCaretSource = (csNone, csSelected, csUiaWord, csEditWord);

  PCaretRead = ^TCaretRead;
  TCaretRead = record
    Source: TCaretSource;
    Text: string;
    Range: IUIAutomationTextRange;
    EditWindow: HWND;
    EditStart: Integer;
    EditEnd: Integer;
  end;

constructor TInputWorker.Create(AQueue: TInputQueue;
  const AOnRememberCase: TRememberCaseCallback;
  const AOnRememberSelection: TRememberSelectionCallback);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FQueue := AQueue;
  FOnRememberCase := AOnRememberCase;
  FOnRememberSelection := AOnRememberSelection;
end;

function TInputWorker.EnsureUiaClient: IUIAutomation;
begin
  if FUiaClient = nil then
    if Failed(CoCreateInstance(CLSID_CUIAutomation, nil, CLSCTX_INPROC_SERVER,
      IUIAutomation, FUiaClient)) then
      FUiaClient := nil;
  Result := FUiaClient;
end;

function IsItemCurrent(const AItem: TInputWorkItem): Boolean;
begin
  if not IsTargetWindowValid(AItem.TargetWindow) then
    Exit(False);
  Result := IsWorkItemCurrent(AItem.TargetFocus, ForegroundFocusWindow,
    AItem.EnqueuedTick, GetTickCount64);
  if not Result then
    LogDiagnostic(dlInfo, deStaleWorkDropped);
end;

{ The error-level entry names the program whose window kept its layout, so a
  Release log shows where the switch request is not applied. }
procedure SwitchTargetLayout(ALang: TLangKind; APlaySound: Boolean);
begin
  if not SwitchForegroundLayoutConfirmed(ALang, LayoutSwitchWaitMs) then
    LogDiagnostic(dlError, deLayoutSwitchFailed, 0, 'process=' +
      WindowProcessExeName(GetForegroundWindow));
  if APlaySound then
    PlaySwitchBeep(ALang);
end;

procedure TInputWorker.ExecuteWordReplacement(const AItem: TInputWorkItem);
begin
  if not IsItemCurrent(AItem) then
    Exit;
  if not SendMarkedWordReplacement(AItem.OldWordLength, AItem.NewText,
    AItem.TrailingKey, AItem.TargetWindow) then
    Exit;
  if not IsTargetWindowValid(AItem.TargetWindow) then
    Exit;
  if AItem.CaseCycle then
  begin
    if AItem.Translit = tdNone then
    begin
      if Assigned(FOnRememberCase) then
        FOnRememberCase(AItem.NewText);
    end
    else if Assigned(FOnRememberSelection) then
      FOnRememberSelection(AItem.ExpectedText, AItem.NewText);
    Exit;
  end;
  if AItem.ToggleCapsLock and ((GetKeyState(VK_CAPITAL) and 1) <> 0) then
    SendMarkedKeyPress(VK_CAPITAL);
  if AItem.KeepLayout then
    Exit;
  SwitchTargetLayout(AItem.TargetLang, AItem.PlaySwitchSound);
end;

function LayoutForConvertedText(const AText: string): TLangKind;
var
  I, Latin, Cyrillic: Integer;
  C: Char;
begin
  Latin := 0;
  Cyrillic := 0;
  for I := 1 to Length(AText) do
  begin
    C := AText[I];
    if CharInSet(C, ['a'..'z', 'A'..'Z']) then
      Inc(Latin)
    else if ((C >= 'А') and (C <= 'я')) or (C = 'Ё') or (C = 'ё') then
      Inc(Cyrillic);
  end;
  if (Latin = 0) and (Cyrillic = 0) then
    Result := lkUnknown
  else if Cyrillic >= Latin then
    Result := lkRU
  else
    Result := lkEN;
end;

function WaitForClipboardText(ABeforeSeq: DWORD; out AText: string;
  out ATruncated: Boolean): Boolean;
var
  Deadline: UInt64;
begin
  Deadline := GetTickCount64 + CopyWaitMs;
  repeat
    if (ClipboardSequence <> ABeforeSeq) and
       TryPeekClipboardText(AText, MaxSelectionChars, ATruncated) then
      Exit(True);
    Sleep(CopyPollMs);
  until GetTickCount64 >= Deadline;
  Result := TryPeekClipboardText(AText, MaxSelectionChars, ATruncated);
end;

function RangeText(const ARange: IUIAutomationTextRange;
  AMaxLength: Integer): string;
var
  Reader: IUIAutomationTextRangeText;
  Raw: WideString;
begin
  Result := '';
  if ARange = nil then
    Exit;
  if not Supports(ARange, IUIAutomationTextRangeText, Reader) then
    Exit;
  Raw := '';
  if Failed(Reader.GetText(AMaxLength, Raw)) then
    Exit;
  Result := string(Raw);
end;

procedure TrimRangeEdges(const ARange: IUIAutomationTextRange;
  var AText: string);
var
  Lead, Trail, I, Moved: Integer;
begin
  if (ARange = nil) or (AText = '') then
    Exit;
  Trail := 0;
  I := Length(AText);
  while (I >= 1) and (AText[I] <= ' ') do
  begin
    Inc(Trail);
    Dec(I);
  end;
  Lead := 0;
  I := 1;
  while (I <= Length(AText) - Trail) and (AText[I] <= ' ') do
  begin
    Inc(Lead);
    Inc(I);
  end;
  if Trail > 0 then
    ARange.MoveEndpointByUnit(TextPatternRangeEndpoint_End,
      TextUnit_Character, -Trail, Moved);
  if Lead > 0 then
    ARange.MoveEndpointByUnit(TextPatternRangeEndpoint_Start,
      TextUnit_Character, Lead, Moved);
  if (Lead > 0) or (Trail > 0) then
    AText := RangeText(ARange, MaxCaretWordChars + 1);
end;

function TInputWorker.TryUiaCaretRead(out ARead: Pointer): Boolean;
var
  Client: IUIAutomation;
  Element: IUIAutomationElement;
  Pattern: IUIAutomationTextPattern2;
  PatternPtr: Pointer;
  PatternId: TGUID;
  Ranges: IUIAutomationTextRangeArray;
  Range: IUIAutomationTextRange;
  Count, Index: Integer;
  Active: BOOL;
  Text: string;
  Dest: PCaretRead;
begin
  Result := False;
  Dest := PCaretRead(ARead);
  Dest^ := Default(TCaretRead);
  Client := EnsureUiaClient;
  if Client = nil then
    Exit;
  Element := nil;
  if Failed(Client.GetFocusedElement(Element)) or (Element = nil) then
    Exit;
  PatternId := IUIAutomationTextPattern2;
  PatternPtr := nil;
  if Failed(Element.GetCurrentPatternAs(UIA_TextPattern2Id, @PatternId,
    PatternPtr)) or (PatternPtr = nil) then
    Exit;
  Pointer(Pattern) := PatternPtr;
  Ranges := nil;
  if Succeeded(Pattern.GetSelection(Ranges)) and (Ranges <> nil) and
     Succeeded(Ranges.get_Length(Count)) then
    for Index := 0 to Count - 1 do
    begin
      Range := nil;
      if Failed(Ranges.GetElement(Index, Range)) or (Range = nil) then
        Continue;
      Text := RangeText(Range, MaxSelectionChars + 1);
      if (Text = '') or (Length(Text) > MaxSelectionChars) then
        Continue;
      Dest^.Source := csSelected;
      Dest^.Text := Text;
      Dest^.Range := nil;
      Exit(True);
    end;

  Range := nil;
  if Failed(Pattern.GetCaretRange(Active, Range)) or (Range = nil) then
    Exit;
  if Failed(Range.ExpandToEnclosingUnit(TextUnit_Word)) then
    Exit;
  Text := RangeText(Range, MaxCaretWordChars + 16);
  TrimRangeEdges(Range, Text);
  if (Text = '') or (Length(Text) > MaxCaretWordChars) or (Pos(' ', Text) > 0) or
     (Pos(#10, Text) > 0) or (Pos(#13, Text) > 0) then
    Exit;
  Dest^.Source := csUiaWord;
  Dest^.Text := Text;
  Dest^.Range := Range;
  Result := True;
end;

function TryEditCaretRead(AWindow: HWND; out ARead: TCaretRead): Boolean;
const
  EditQueryTimeoutMs = 40;
var
  ClassName: array[0..63] of Char;
  Len, Got, Sel: DWORD_PTR;
  Buffer: TArray<Char>;
  Text: string;
  SelStart, SelEnd, WordStart, WordEnd: Integer;
begin
  Result := False;
  ARead := Default(TCaretRead);
  if (AWindow = 0) or (GetClassName(AWindow, ClassName, Length(ClassName)) = 0) or
     not SameText(ClassName, 'Edit') then
    Exit;
  Len := 0;
  if SendMessageTimeout(AWindow, WM_GETTEXTLENGTH, 0, 0,
    SMTO_ABORTIFHUNG or SMTO_NORMAL, EditQueryTimeoutMs, @Len) = 0 then
    Exit;
  if (Len = 0) or (Len > 65535) then
    Exit;
  SetLength(Buffer, Len + 1);
  Got := 0;
  if SendMessageTimeout(AWindow, WM_GETTEXT, WPARAM(Len + 1), LPARAM(@Buffer[0]),
    SMTO_ABORTIFHUNG or SMTO_NORMAL, EditQueryTimeoutMs, @Got) = 0 then
    Exit;
  Text := PChar(Buffer);
  Sel := 0;
  if SendMessageTimeout(AWindow, EM_GETSEL, 0, 0,
    SMTO_ABORTIFHUNG or SMTO_NORMAL, EditQueryTimeoutMs, @Sel) = 0 then
    Exit;
  SelStart := Integer(Sel and $FFFF);
  SelEnd := Integer((Sel shr 16) and $FFFF);
  if SelEnd < SelStart then
    Exit;
  if SelStart <> SelEnd then
  begin
    if (SelEnd > Length(Text)) or (SelEnd - SelStart > MaxSelectionChars) then
      Exit;
    ARead.Source := csSelected;
    ARead.Text := Copy(Text, SelStart + 1, SelEnd - SelStart);
    Result := ARead.Text <> '';
    Exit;
  end;
  if not TryWordAtCaret(Text, SelStart, WordStart, WordEnd) then
    Exit;
  ARead.Source := csEditWord;
  ARead.Text := Copy(Text, WordStart + 1, WordEnd - WordStart);
  ARead.EditWindow := AWindow;
  ARead.EditStart := WordStart;
  ARead.EditEnd := WordEnd;
  Result := ARead.Text <> '';
end;

function SelectCaretRead(const ARead: TCaretRead): Boolean;
var
  Sent: DWORD_PTR;
begin
  case ARead.Source of
    csSelected:
      Result := True;
    csUiaWord:
      Result := (ARead.Range <> nil) and Succeeded(ARead.Range.Select);
    csEditWord:
      begin
        Sent := 0;
        Result := SendMessageTimeout(ARead.EditWindow, EM_SETSEL,
          WPARAM(ARead.EditStart), LPARAM(ARead.EditEnd),
          SMTO_ABORTIFHUNG or SMTO_NORMAL, 40, @Sent) <> 0;
      end;
  else
    Result := False;
  end;
end;

function ConvertForProcess(const AProcess, AText: string): string;
var
  Profile: TApplicationProfile;
  Process: string;
begin
  Process := AProcess;
  Profile := AppSettings.ResolveProfile(Process);
  Result := ConvertManualSelection(AText, Profile.HeuristicMode,
    function(const AWord: string): Boolean
    begin
      Result := AppSettings.IsNeverSwitchWord(AWord, Process);
    end,
    function(const AWord: string): Boolean
    begin
      Result := AppSettings.IsPreferSwitchWord(AWord, Process);
    end);
end;

procedure RememberManualWord(const AProcess, AWord: string);
begin
  if (AWord = '') or (Pos(' ', AWord) > 0) or (Pos(#10, AWord) > 0) or
     (Pos(#13, AWord) > 0) then
    Exit;
  if AppSettings.ObserveLearning(AWord, laManualSwitch, AProcess) then
    AppSettings.SaveToFile;
end;

{ The target application reads the clipboard some time after Ctrl+V is
  delivered. A short settle delay plus a probe of its message loop keeps the
  original content from being put back before the paste has been consumed. }
procedure WaitForPasteConsumed(ATargetWindow: HWND);
var
  Reply: DWORD_PTR;
begin
  Sleep(PasteSettleDelayMs);
  Reply := 0;
  if SendMessageTimeout(ATargetWindow, WM_NULL, 0, 0,
    SMTO_ABORTIFHUNG or SMTO_NORMAL, PasteProbeTimeoutMs, @Reply) = 0 then
    Sleep(PasteHungDelayMs);
end;

{ A command chosen from the tray menu starts with the menu's own window in
  front; the text lives in the window that was active before. }
procedure ActivateTargetWindow(ATarget: HWND);
var
  Deadline: UInt64;
begin
  if (ATarget = 0) or not IsWindow(ATarget) or
     (GetForegroundWindow = ATarget) then
    Exit;
  SetForegroundWindow(ATarget);
  Deadline := GetTickCount64 + ActivateWaitMs;
  while (GetForegroundWindow <> ATarget) and (GetTickCount64 < Deadline) do
    Sleep(10);
  Sleep(ActivateSettleMs);
end;

{ The text a tray command produces: a transliteration or a case change. }
function TransformCommandText(const AText: string;
  const AItem: TInputWorkItem): string;
begin
  if AItem.Translit <> tdNone then
    Result := ApplyTranslit(AText, AItem.Translit)
  else
    Result := ApplyCaseMode(AText, AItem.CaseMode);
end;

procedure NoteNothingToConvert(ATargetWindow: HWND);
begin
  if IsTargetWindowValid(ATargetWindow) then
    ShowCaretNote('Нечего конвертировать');
end;

procedure NoteClipboardRefused(AResult: TClipboardCaptureResult);
begin
  case AResult of
    ccTooLarge:
      ShowCaretNote('Буфер обмена слишком большой');
    ccUnsupported:
      ShowCaretNote('Буфер обмена нельзя сохранить');
  else
    ShowCaretNote('Буфер обмена занят');
  end;
end;

procedure TInputWorker.ExecuteSelectionReplacement(const AItem: TInputWorkItem);
var
  Snapshot: TClipboardSnapshot;
  CaptureResult: TClipboardCaptureResult;
  OwnedSequence, BeforeCopySeq: DWORD;
  ClipboardTouched: Boolean;
  SelectedText: string;
  ConvertedText: string;
  Attempt: Integer;
  Copied, Truncated, Prepared, CaretOk: Boolean;
  TargetLang: TLangKind;
  Caret: TCaretRead;
  CaretPtr: Pointer;
begin
  if AItem.ActivateTarget then
    ActivateTargetWindow(AItem.TargetWindow);
  if not IsItemCurrent(AItem) then
    Exit;
  if not EnsureModifiersReleased then
    Exit;

  Prepared := False;
  SelectedText := '';
  Caret := Default(TCaretRead);
  if AItem.FromCaret then
  begin
    CaretPtr := @Caret;
    try
      CaretOk := TryUiaCaretRead(CaretPtr);
    except
      CaretOk := False;
      Caret := Default(TCaretRead);
    end;
    if not CaretOk then
    try
      CaretOk := TryEditCaretRead(AItem.TargetWindow, Caret);
    except
      CaretOk := False;
      Caret := Default(TCaretRead);
    end;
    if CaretOk then
    begin
      if AItem.CaseCycle then
        ConvertedText := TransformCommandText(Caret.Text, AItem)
      else
        ConvertedText := ConvertForProcess(AItem.LearningProcess, Caret.Text);
      if (ConvertedText = '') or (ConvertedText = Caret.Text) then
      begin
        NoteNothingToConvert(AItem.TargetWindow);
        Exit;
      end;
      if not IsTargetWindowValid(AItem.TargetWindow) then
        Exit;
      if SelectCaretRead(Caret) then
      begin
        SelectedText := Caret.Text;
        Prepared := True;
      end;
    end;
  end;

  // The clipboard is replaced below, so content that cannot be put back in
  // full must not be touched.
  if not TryCaptureClipboard(Snapshot, CaptureResult) then
  begin
    NoteClipboardRefused(CaptureResult);
    Exit;
  end;

  ClipboardTouched := False;
  OwnedSequence := 0;
  try
    ClipboardTouched := True;
    if not TryClearClipboard then
    begin
      LogDiagnostic(dlError, deClipboardWriteFailed);
      NoteClipboardRefused(ccUnavailable);
      Exit;
    end;
    OwnedSequence := ClipboardSequence;

    if not Prepared then
    begin
      Copied := False;
      Truncated := False;
      SelectedText := '';
      for Attempt := 1 to SelectionCopyAttempts do
      begin
        BeforeCopySeq := ClipboardSequence;
        if not TryCopySelection(AItem.TargetWindow) then
          Break;
        Copied := WaitForClipboardText(BeforeCopySeq, SelectedText, Truncated);
        if Copied then
        begin
          OwnedSequence := ClipboardSequence;
          Break;
        end;
        // If the target changed the clipboard (e.g. non-text content), do not
        // send a second Ctrl+C.
        if ClipboardSequence <> BeforeCopySeq then
          Break;
      end;

      if not Copied then
      begin
        LogDiagnostic(dlError, deClipboardReadFailed);
        if IsTargetWindowValid(AItem.TargetWindow) then
          ShowCaretNote('Нет текста для конвертации');
        Exit;
      end;
      if Truncated then
      begin
        if IsTargetWindowValid(AItem.TargetWindow) then
          ShowCaretNote('Выделение больше ' + IntToStr(MaxSelectionChars) +
            ' символов');
        Exit;
      end;

      if AItem.CaseCycle then
        ConvertedText := TransformCommandText(SelectedText, AItem)
      else
        ConvertedText := ConvertForProcess(AItem.LearningProcess, SelectedText);
      if (ConvertedText = '') or (ConvertedText = SelectedText) then
      begin
        NoteNothingToConvert(AItem.TargetWindow);
        Exit;
      end;
      if not IsTargetWindowValid(AItem.TargetWindow) then
        Exit;
    end;

    if not TryWriteClipboardText(ConvertedText) then
      Exit;
    OwnedSequence := ClipboardSequence;
    if not TryPasteClipboard(AItem.TargetWindow) then
      Exit;
    WaitForPasteConsumed(AItem.TargetWindow);
    if AItem.CaseCycle then
    begin
      // A case change is repeated by double Right Shift; a transliteration
      // is taken back by double Left Shift.
      if AItem.Translit = tdNone then
      begin
        if Assigned(FOnRememberCase) then
          FOnRememberCase(ConvertedText);
      end
      else if Assigned(FOnRememberSelection) then
        FOnRememberSelection(SelectedText, ConvertedText);
    end
    else
    begin
      if Prepared and (Caret.Source <> csSelected) then
        RememberManualWord(AItem.LearningProcess, SelectedText);
      if Assigned(FOnRememberSelection) then
        FOnRememberSelection(SelectedText, ConvertedText);
    end;
    if not AItem.CaseCycle and AppSettings.SwitchLayoutAfterSelection then
    begin
      TargetLang := LayoutForConvertedText(ConvertedText);
      if (TargetLang <> lkUnknown) and IsTargetWindowValid(AItem.TargetWindow) then
        SwitchTargetLayout(TargetLang, AItem.PlaySwitchSound);
    end;
  finally
    if ClipboardTouched then
      TryRestoreClipboardIfOwned(Snapshot, OwnedSequence, SelectedText,
        ConvertedText);
  end;
end;

{ Puts the text of the previous conversion back. The converted text is selected
  backwards from the caret and read before it is replaced, so an edit made in
  the meantime leaves the document untouched. }
procedure TInputWorker.ExecuteReplaceBeforeCaret(const AItem: TInputWorkItem);
var
  Snapshot: TClipboardSnapshot;
  CaptureResult: TClipboardCaptureResult;
  OwnedSequence, BeforeCopySeq: DWORD;
  ClipboardTouched, Copied, Truncated: Boolean;
  Selected: string;
  Attempt: Integer;
  TargetLang: TLangKind;
begin
  if not IsItemCurrent(AItem) then
    Exit;
  if not EnsureModifiersReleased then
    Exit;
  if not TryCaptureClipboard(Snapshot, CaptureResult) then
  begin
    NoteClipboardRefused(CaptureResult);
    Exit;
  end;

  ClipboardTouched := False;
  OwnedSequence := 0;
  Selected := '';
  try
    ClipboardTouched := True;
    if not TryClearClipboard then
    begin
      LogDiagnostic(dlError, deClipboardWriteFailed);
      NoteClipboardRefused(ccUnavailable);
      Exit;
    end;
    OwnedSequence := ClipboardSequence;
    if not SendMarkedArrow(VK_LEFT, AItem.OldWordLength, True) then
      Exit;
    Copied := False;
    Truncated := False;
    for Attempt := 1 to SelectionCopyAttempts do
    begin
      BeforeCopySeq := ClipboardSequence;
      if not TryCopySelection(AItem.TargetWindow) then
        Break;
      Copied := WaitForClipboardText(BeforeCopySeq, Selected, Truncated);
      if Copied then
      begin
        OwnedSequence := ClipboardSequence;
        Break;
      end;
      if ClipboardSequence <> BeforeCopySeq then
        Break;
    end;
    if not Copied or Truncated or
       (NormalizeLineBreaks(Selected) <> NormalizeLineBreaks(AItem.ExpectedText)) then
    begin
      // Collapse the selection back to the caret and leave the text alone.
      SendMarkedArrow(VK_RIGHT, 1, False);
      if IsTargetWindowValid(AItem.TargetWindow) then
        if AItem.SwitchLayoutAfter then
          ShowCaretNote('Набранный текст не найден перед кареткой')
        else
          ShowCaretNote('Текст изменился, отмена невозможна');
      Exit;
    end;
    if not TryWriteClipboardText(AItem.NewText) then
      Exit;
    OwnedSequence := ClipboardSequence;
    if not TryPasteClipboard(AItem.TargetWindow) then
      Exit;
    WaitForPasteConsumed(AItem.TargetWindow);
    if Assigned(FOnRememberSelection) then
      FOnRememberSelection(AItem.ExpectedText, AItem.NewText);
    if AItem.SwitchLayoutAfter and AppSettings.SwitchLayoutAfterSelection then
    begin
      TargetLang := LayoutForConvertedText(AItem.NewText);
      if (TargetLang <> lkUnknown) and IsTargetWindowValid(AItem.TargetWindow) then
        SwitchTargetLayout(TargetLang, AItem.PlaySwitchSound);
    end;
  finally
    if ClipboardTouched then
      TryRestoreClipboardIfOwned(Snapshot, OwnedSequence, Selected, AItem.NewText);
  end;
end;

procedure TInputWorker.RunWork(const AItem: TInputWorkItem);
begin
  try
    ExecuteWork(AItem);
  except
    on E: Exception do
      LogDiagnostic(dlError, deWorkerFailure, ExceptionErrorCode(E),
        E.ClassName + ': ' + E.Message);
  end;
end;

procedure TInputWorker.ExecuteWork(const AItem: TInputWorkItem);
var
  TargetLang: TLangKind;
begin
  case AItem.Kind of
    iwReplaceWord:
      ExecuteWordReplacement(AItem);
    iwReplaceSelection:
      ExecuteSelectionReplacement(AItem);
    iwReplaceBeforeCaret:
      ExecuteReplaceBeforeCaret(AItem);
    iwSwitchLayout:
      begin
        if AItem.ActivateTarget then
          ActivateTargetWindow(AItem.TargetWindow);
        if not IsTargetWindowValid(AItem.TargetWindow) then
          Exit;
        TargetLang := AItem.TargetLang;
        if AItem.ActivateTarget then
        begin
          // The tray may have had a different layout from the target.
          if GetForegroundLangKind = lkRU then
            TargetLang := lkEN
          else
            TargetLang := lkRU;
        end;
        SwitchTargetLayout(TargetLang, AItem.PlaySwitchSound);
      end;
    iwPersistSettings:
      begin
        if AItem.LearningWord = '' then
          AppSettings.SaveToFile
        else if AppSettings.ObserveLearning(AItem.LearningWord,
          AItem.LearningAction, AItem.LearningProcess) then
          AppSettings.SaveToFile;
      end;
  end;
end;

procedure TInputWorker.Execute;
var
  Work: TInputWorkItem;
  Captured: TQueuedInput;
  Init: HRESULT;
begin
  Init := CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
  try
    try
      while not Terminated do
      begin
        if FQueue.IsStopping then
        begin
          // Only flush pending settings saves on shutdown; never inject
          // SendInput into other windows after the hook is removed.
          while FQueue.TryDequeueBackground(Work) do
            RunWork(Work);
          Break;
        end;
        if FQueue.TryDequeueWork(Work) then
        begin
          RunWork(Work);
          Continue;
        end;
        if FQueue.TryDequeueReplay(Captured) then
        begin
          SendMarkedReplay(Captured.VirtualKey, Captured.ScanCode,
            Captured.Flags);
          Continue;
        end;
        if FQueue.TryCompleteIfIdle then
        begin
          if FQueue.TryDequeueBackground(Work) then
          begin
            RunWork(Work);
            Continue;
          end;
          if FQueue.IsStopping then
            Break;
          FQueue.WaitForWork(250);
        end;
      end;
    finally
      FUiaClient := nil;
    end;
  finally
    if (Init = S_OK) or (Init = S_FALSE) then
      CoUninitialize;
  end;
end;

end.
