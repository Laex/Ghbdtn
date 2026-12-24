unit Ghbdtn.CaretLocator;

interface

uses
  Winapi.Windows,
  System.Types;

{ Returns the screen coordinates of the active text caret (Win32 caret first,
  then UI Automation). Does not fall back to the mouse pointer. }
function TryGetTextCaret(out APoint: TPoint): Boolean;

{ Returns the text caret position, or the mouse pointer position when no text
  caret is available. }
function TryGetCaretScreenPoint(out APoint: TPoint): Boolean;

{ Stops the background UI Automation caret worker before application shutdown. }
procedure ShutdownCaretLocator;

implementation

uses
  Winapi.ActiveX,
  System.Classes,
  System.SysUtils,
  System.SyncObjs,
  Winapi.UIAutomation,
  Ghbdtn.Settings;

const
  AutomationCaretCacheMs = 300;
  // An answer older than this is dropped: it belongs to a caret that has
  // probably moved or to a window that is no longer in front.
  AutomationCaretMaxAgeMs = 1500;
  WorkerShutdownWaitMs = 200;

type
  { Standard IUIAutomationTextRange with the correct out PSafeArray signature
    for GetBoundingRectangles (Winapi.UIAutomation declares SAFEARRAY by value). }
  IUIAutomationTextRangeBounds = interface(IUnknown)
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
  end;

function TryGetWin32Caret(out APoint: TPoint): Boolean;
var
  Foreground: HWND;
  Info: TGUIThreadInfo;
  ThreadId: DWORD;
begin
  Result := False;
  APoint := Point(0, 0);
  Foreground := GetForegroundWindow;
  if Foreground = 0 then
    Exit;
  ThreadId := GetWindowThreadProcessId(Foreground, nil);
  ZeroMemory(@Info, SizeOf(Info));
  Info.cbSize := SizeOf(Info);
  if not GetGUIThreadInfo(ThreadId, Info) then
    Exit;
  if Info.hwndCaret = 0 then
    Exit;
  APoint := Info.rcCaret.TopLeft;
  if not ClientToScreen(Info.hwndCaret, APoint) then
    Exit;
  Result := True;
end;

function CreateAutomationClient: IUIAutomation;
begin
  Result := nil;
  if Failed(CoCreateInstance(CLSID_CUIAutomation, nil, CLSCTX_INPROC_SERVER,
    IUIAutomation, Result)) then
    Result := nil;
end;

{ Reads the first rectangle of a bounding-rectangles array (left, top, width,
  height as doubles). ARightEdge returns its right edge instead of the left. }
function RectFromBoundingArray(Rects: PSafeArray; ARightEdge: Boolean;
  out APoint: TPoint): Boolean;
var
  Lower, Upper, Coord, Index: Integer;
  Value: Double;
  Values: array[0..3] of Double;
begin
  Result := False;
  APoint := Point(0, 0);
  if Rects = nil then
    Exit;
  if Failed(SafeArrayGetLBound(Rects, 1, Lower)) or
     Failed(SafeArrayGetUBound(Rects, 1, Upper)) then
    Exit;
  if Upper - Lower + 1 < 4 then
    Exit;
  for Index := 0 to 3 do
  begin
    Coord := Lower + Index;
    Value := 0;
    if Failed(SafeArrayGetElement(Rects, Coord, Value)) then
      Exit;
    Values[Index] := Value;
  end;
  if (Values[2] <= 0) and (Values[3] <= 0) then
    Exit;
  if ARightEdge then
    APoint := Point(Round(Values[0] + Values[2]), Round(Values[1]))
  else
    APoint := Point(Round(Values[0]), Round(Values[1]));
  Result := True;
end;

function RangePoint(const ARange: IUIAutomationTextRange; ARightEdge: Boolean;
  out APoint: TPoint): Boolean;
var
  Bounds: IUIAutomationTextRangeBounds;
  Rects: PSafeArray;
begin
  Result := False;
  APoint := Point(0, 0);
  if ARange = nil then
    Exit;
  if not Supports(ARange, IUIAutomationTextRangeBounds, Bounds) then
    Exit;
  Rects := nil;
  try
    if Failed(Bounds.GetBoundingRectangles(Rects)) then
      Exit;
    Result := RectFromBoundingArray(Rects, ARightEdge, APoint);
  finally
    if Rects <> nil then
      SafeArrayDestroy(Rects);
  end;
end;

{ TextPattern2 gives the caret range directly. }
function TryCaretRangePoint(const AElement: IUIAutomationElement;
  out APoint: TPoint): Boolean;
var
  Pattern: IUIAutomationTextPattern2;
  Range: IUIAutomationTextRange;
  PatternPtr: Pointer;
  PatternId: TGUID;
  Active: BOOL;
begin
  Result := False;
  APoint := Point(0, 0);
  PatternId := IUIAutomationTextPattern2;
  PatternPtr := nil;
  if Failed(AElement.GetCurrentPatternAs(UIA_TextPattern2Id, @PatternId, PatternPtr)) or
     (PatternPtr = nil) then
    Exit;
  Pointer(Pattern) := PatternPtr;
  Range := nil;
  if Failed(Pattern.GetCaretRange(Active, Range)) or (Range = nil) then
    Exit;
  Result := RangePoint(Range, False, APoint);
end;

{ Elements with TextPattern only (Chromium and Electron fields, terminals):
  the selection is a collapsed range at the caret and has no rectangle of its
  own. The character after it gives the caret's left edge; at the end of the
  text the character before it gives the right edge. }
function TrySelectionPoint(const AElement: IUIAutomationElement;
  out APoint: TPoint): Boolean;
var
  Pattern: IUIAutomationTextPattern;
  Ranges: IUIAutomationTextRangeArray;
  Selection, Probe: IUIAutomationTextRange;
  PatternPtr: Pointer;
  PatternId: TGUID;
  Count, Moved: Integer;
begin
  Result := False;
  APoint := Point(0, 0);
  PatternId := IUIAutomationTextPattern;
  PatternPtr := nil;
  if Failed(AElement.GetCurrentPatternAs(UIA_TextPatternId, @PatternId, PatternPtr)) or
     (PatternPtr = nil) then
    Exit;
  Pointer(Pattern) := PatternPtr;
  Ranges := nil;
  if Failed(Pattern.GetSelection(Ranges)) or (Ranges = nil) then
    Exit;
  if Failed(Ranges.get_Length(Count)) or (Count < 1) then
    Exit;
  Selection := nil;
  if Failed(Ranges.GetElement(0, Selection)) or (Selection = nil) then
    Exit;
  Probe := nil;
  if Succeeded(Selection.Clone(Probe)) and (Probe <> nil) and
     Succeeded(Probe.ExpandToEnclosingUnit(TextUnit_Character)) and
     RangePoint(Probe, False, APoint) then
    Exit(True);
  Probe := nil;
  if Failed(Selection.Clone(Probe)) or (Probe = nil) then
    Exit;
  Moved := 0;
  if Failed(Probe.MoveEndpointByUnit(TextPatternRangeEndpoint_Start,
    TextUnit_Character, -1, Moved)) or (Moved = 0) then
    Exit;
  Result := RangePoint(Probe, True, APoint);
end;

function QueryAutomationCaret(const AClient: IUIAutomation;
  out APoint: TPoint): Boolean;
var
  Element: IUIAutomationElement;
begin
  Result := False;
  APoint := Point(0, 0);
  if AClient = nil then
    Exit;
  Element := nil;
  if Failed(AClient.GetFocusedElement(Element)) or (Element = nil) then
    Exit;
  Result := TryCaretRangePoint(Element, APoint) or
    TrySelectionPoint(Element, APoint);
end;

type
  { Runs the UI Automation caret query off the main thread. Reuses a single
    IUIAutomation instance across queries so every 300 ms poll does not
    recreate COM objects. }
  TAutomationCaretWorker = class(TThread)
  private
    FWake: TEvent;
    FLock: TCriticalSection;
    FBusy: Boolean;
    FPoint: TPoint;
    FFound: Boolean;
    FAnswerTick: UInt64;
    FAnswerWindow: HWND;
  protected
    procedure Execute; override;
    procedure TerminatedSet; override;
  public
    constructor Create;
    destructor Destroy; override;
    function Poll(out APoint: TPoint): Boolean;
  end;

constructor TAutomationCaretWorker.Create;
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FWake := TEvent.Create(nil, False, False, '');
  FLock := TCriticalSection.Create;
end;

destructor TAutomationCaretWorker.Destroy;
begin
  FLock.Free;
  FWake.Free;
  inherited;
end;

procedure TAutomationCaretWorker.TerminatedSet;
begin
  inherited;
  FWake.SetEvent;
end;

procedure TAutomationCaretWorker.Execute;
var
  Init: HRESULT;
  Client: IUIAutomation;
  Window: HWND;
  Point: TPoint;
  Found: Boolean;
begin
  Init := CoInitializeEx(nil, COINIT_MULTITHREADED);
  try
    Client := CreateAutomationClient;
    try
      while not Terminated do
      begin
        FWake.WaitFor(INFINITE);
        if Terminated then
          Break;
        if Client = nil then
          Client := CreateAutomationClient;
        Window := GetForegroundWindow;
        try
          Found := QueryAutomationCaret(Client, Point);
        except
          Found := False;
        end;
        FLock.Acquire;
        try
          FPoint := Point;
          FFound := Found;
          FAnswerWindow := Window;
          FAnswerTick := GetTickCount64;
          FBusy := False;
        finally
          FLock.Release;
        end;
      end;
    finally
      Client := nil;
    end;
  finally
    if (Init = S_OK) or (Init = S_FALSE) then
      CoUninitialize;
  end;
end;

{ Returns the last answer when it is recent and for the window now in front,
  and asks for a fresh one when the answer is stale and no query is running. }
function TAutomationCaretWorker.Poll(out APoint: TPoint): Boolean;
var
  Tick: UInt64;
  Window: HWND;
  Fresh, SameWindow, Wake: Boolean;
begin
  Tick := GetTickCount64;
  Window := GetForegroundWindow;
  FLock.Acquire;
  try
    SameWindow := FAnswerWindow = Window;
    Fresh := (FAnswerTick <> 0) and (Tick - FAnswerTick <= AutomationCaretMaxAgeMs);
    Wake := not FBusy and
      ((FAnswerTick = 0) or not SameWindow or
       (Tick - FAnswerTick > AutomationCaretCacheMs));
    if Wake then
      FBusy := True;
    Result := Fresh and SameWindow and FFound;
    if Result then
      APoint := FPoint
    else
      APoint := Point(0, 0);
  finally
    FLock.Release;
  end;
  if Wake then
    FWake.SetEvent;
end;

var
  AutomationWorker: TAutomationCaretWorker;
  AutomationShuttingDown: Boolean;
  SyncClient: IUIAutomation;
  AutomationCaretTick: UInt64;
  AutomationCaretWindow: HWND;
  AutomationCaretPoint: TPoint;
  AutomationCaretFound: Boolean;

function TryGetCachedAutomationCaret(out APoint: TPoint): Boolean;
var
  Tick: UInt64;
  Window: HWND;
begin
  if AutomationShuttingDown then
  begin
    APoint := Point(0, 0);
    Exit(False);
  end;
  if AppSettings.CaretAutomationBackground then
  begin
    if AutomationWorker = nil then
    begin
      AutomationWorker := TAutomationCaretWorker.Create;
      AutomationWorker.Start;
    end;
    Exit(AutomationWorker.Poll(APoint));
  end;
  Tick := GetTickCount64;
  Window := GetForegroundWindow;
  if (AutomationCaretTick = 0) or
     (Window <> AutomationCaretWindow) or
     (Tick - AutomationCaretTick > AutomationCaretCacheMs) then
  begin
    if SyncClient = nil then
      SyncClient := CreateAutomationClient;
    try
      AutomationCaretFound := QueryAutomationCaret(SyncClient, AutomationCaretPoint);
    except
      AutomationCaretFound := False;
    end;
    AutomationCaretWindow := Window;
    AutomationCaretTick := Tick;
  end;
  APoint := AutomationCaretPoint;
  Result := AutomationCaretFound;
end;

function TryGetTextCaret(out APoint: TPoint): Boolean;
begin
  Result := TryGetWin32Caret(APoint);
  if not Result then
    Result := TryGetCachedAutomationCaret(APoint);
end;

function TryGetCaretScreenPoint(out APoint: TPoint): Boolean;
begin
  Result := TryGetTextCaret(APoint);
  if not Result then
    Result := GetCursorPos(APoint);
end;

procedure ShutdownCaretLocator;
var
  Worker: TAutomationCaretWorker;
begin
  AutomationShuttingDown := True;
  SyncClient := nil;
  Worker := AutomationWorker;
  AutomationWorker := nil;
  if Worker = nil then
    Exit;
  Worker.Terminate;
  if WaitForSingleObject(Worker.Handle, WorkerShutdownWaitMs) = WAIT_OBJECT_0 then
    Worker.Free
  else
    // A hung cross-process UIA call must not block shutdown; let the thread
    // release itself if it ever returns before ExitProcess.
    Worker.FreeOnTerminate := True;
end;

initialization
  AutomationWorker := nil;
  AutomationShuttingDown := False;
  SyncClient := nil;

finalization
  ShutdownCaretLocator;

end.
