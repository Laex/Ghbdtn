unit Ghbdtn.Clipboard;

interface

uses
  Winapi.Windows,
  System.SysUtils;

type
  TClipboardFormatData = record
    Format: UINT;
    Bytes: TBytes;
  end;

  TClipboardSnapshot = record
    Items: TArray<TClipboardFormatData>;
  end;

  TClipboardCaptureResult = (ccOk, ccUnavailable, ccUnsupported, ccTooLarge);

const
  // Formats that keep content out of the clipboard history and the cloud
  // clipboard; clipboard managers honor the first one too.
  HistoryMarkerNames: array[0..2] of string = (
    'ExcludeClipboardContentFromMonitorProcessing',
    'CanIncludeInClipboardHistory',
    'CanUploadToCloudClipboard');
  // The ones whose DWORD value 0 means "no".
  HistoryDeniedNames: array[0..1] of string = (
    'CanIncludeInClipboardHistory',
    'CanUploadToCloudClipboard');

function OpenClipboardWithRetry: Boolean;
function TryPeekClipboardText(out AText: string; AMaxChars: NativeUInt;
  out ATruncated: Boolean): Boolean;
function TryWriteClipboardText(const AText: string): Boolean;
function TryClearClipboard: Boolean;
function ClipboardSequence: DWORD;
function ClipboardHoldsText(const AText: string): Boolean;

{ Copies every format on the clipboard. The capture is refused (and nothing is
  changed) when some format cannot be copied as plain bytes (GDI handles
  without a DIB, OLE objects) or when the content exceeds the size cap, so
  the caller never clears a clipboard it cannot put back. }
function TryCaptureClipboard(out ASnapshot: TClipboardSnapshot;
  out AResult: TClipboardCaptureResult): Boolean;
function TryRestoreClipboard(const ASnapshot: TClipboardSnapshot): Boolean;
{ Restores ASnapshot atomically inside a single OpenClipboard session only if
  the clipboard still belongs to this conversion (matching sequence number or
  matching text), avoiding a TOCTOU race against another app writing in between. }
function TryRestoreClipboardIfOwned(const ASnapshot: TClipboardSnapshot;
  AOwnedSequence: DWORD; const ASelectedText, AConvertedText: string): Boolean;

implementation

uses
  System.SyncObjs,
  Ghbdtn.Diagnostics;

const
  ClipboardRetryCount = 8;
  ClipboardRetryDelayMs = 15;
  MaxSnapshotBytes = 64 * 1024 * 1024;
  MaxSnapshotFormats = 64;
  CF_DSPFIRST = $0080;
  CF_DSPLAST = $008E;
  // OLE formats whose raw bytes break or trigger heavy delayed rendering when
  // copied across processes.
  UnsupportedOleFormats: array[0..7] of string = (
    'Ole Private Data',
    'Object Descriptor',
    'Link Source Descriptor',
    'Native',
    'OwnerLink',
    'ObjectLink',
    'Embed Source',
    'Embedded Object');

var
  ClipboardOwnerLock: TCriticalSection;
  ClipboardOwnerWnd: HWND;

function ClipboardOwnerWindow: HWND;
begin
  if ClipboardOwnerLock = nil then
    Exit(0);
  ClipboardOwnerLock.Acquire;
  try
    if (ClipboardOwnerWnd = 0) or not IsWindow(ClipboardOwnerWnd) then
      ClipboardOwnerWnd := CreateWindowEx(0, 'STATIC', nil, 0, 0, 0, 0, 0,
        HWND_MESSAGE, 0, HInstance, nil);
    Result := ClipboardOwnerWnd;
  finally
    ClipboardOwnerLock.Release;
  end;
end;

function OpenClipboardWithRetry: Boolean;
var
  Attempt: Integer;
  Owner: HWND;
begin
  Owner := ClipboardOwnerWindow;
  for Attempt := 1 to ClipboardRetryCount do
  begin
    if OpenClipboard(Owner) then
      Exit(True);
    Sleep(ClipboardRetryDelayMs);
  end;
  Result := False;
end;

function ClipboardSequence: DWORD;
begin
  Result := GetClipboardSequenceNumber;
end;

function ClipboardHandleToString(Data: THandle; AMaxChars: NativeUInt;
  out ATruncated: Boolean): string;
var
  Ptr: PWideChar;
  Available: NativeUInt;
  Len: NativeUInt;
begin
  Result := '';
  ATruncated := False;
  Ptr := GlobalLock(Data);
  if Ptr = nil then
    Exit;
  try
    Available := GlobalSize(Data) div SizeOf(WideChar);
    if Available = 0 then
      Exit;
    if Available > AMaxChars + 1 then
      Available := AMaxChars + 1;
    Len := 0;
    while (Len < Available) and (Ptr[Len] <> #0) do
      Inc(Len);
    if Len > AMaxChars then
    begin
      Len := AMaxChars;
      ATruncated := True;
    end;
    SetString(Result, Ptr, Len);
  finally
    GlobalUnlock(Data);
  end;
end;

function OpenClipboardHoldsText(const AText: string): Boolean;
var
  Data: THandle;
  Truncated: Boolean;
begin
  Result := False;
  if AText = '' then
    Exit;
  Data := GetClipboardData(CF_UNICODETEXT);
  if Data <> 0 then
    Result := ClipboardHandleToString(Data, Length(AText) + 1,
      Truncated) = AText;
end;

function ClipboardHoldsText(const AText: string): Boolean;
begin
  Result := False;
  if not OpenClipboardWithRetry then
    Exit;
  try
    Result := OpenClipboardHoldsText(AText);
  finally
    CloseClipboard;
  end;
end;

{ One attempt, no log: callers poll this while an application is still
  filling the clipboard. ATruncated is set when the clipboard text is longer
  than AMaxChars. A truncated selection must not be pasted back: the paste
  would replace the whole selection with only its head. }
function TryPeekClipboardText(out AText: string; AMaxChars: NativeUInt;
  out ATruncated: Boolean): Boolean;
var
  Data: THandle;
begin
  AText := '';
  ATruncated := False;
  Result := False;
  if not OpenClipboard(ClipboardOwnerWindow) then
    Exit;
  try
    Data := GetClipboardData(CF_UNICODETEXT);
    if Data <> 0 then
    begin
      AText := ClipboardHandleToString(Data, AMaxChars, ATruncated);
      Result := AText <> '';
    end;
  finally
    CloseClipboard;
  end;
end;

{ Adds the history markers to the open clipboard. A marker already there keeps
  its value. Without them the temporary text of a conversion, and the content
  put back after it, pile up in Win+V. }
procedure HideOpenClipboardFromHistory;
var
  Name: string;
  Format: UINT;
  Data: THandle;
  Ptr: PDWORD;
begin
  for Name in HistoryMarkerNames do
  begin
    Format := RegisterClipboardFormat(PChar(Name));
    if (Format = 0) or IsClipboardFormatAvailable(Format) then
      Continue;
    Data := GlobalAlloc(GMEM_MOVEABLE, SizeOf(DWORD));
    if Data = 0 then
      Continue;
    Ptr := GlobalLock(Data);
    if Ptr = nil then
    begin
      GlobalFree(Data);
      Continue;
    end;
    Ptr^ := 0;
    GlobalUnlock(Data);
    if SetClipboardData(Format, Data) = 0 then
      GlobalFree(Data);
  end;
end;

function TryWriteClipboardText(const AText: string): Boolean;
var
  Attempt: Integer;
  Data: THandle;
  Ptr: Pointer;
  ByteCount: NativeUInt;
  Text: string;
  Owner: HWND;
begin
  Text := AText;
  Owner := ClipboardOwnerWindow;
  for Attempt := 1 to ClipboardRetryCount do
  begin
    if OpenClipboard(Owner) then
    try
      ByteCount := (Length(Text) + 1) * SizeOf(WideChar);
      Data := GlobalAlloc(GMEM_MOVEABLE, ByteCount);
      if Data <> 0 then
      begin
        Ptr := GlobalLock(Data);
        if Ptr <> nil then
        begin
          try
            if Text <> '' then
              Move(PWideChar(Text)^, Ptr^, ByteCount)
            else
              PWideChar(Ptr)^ := #0;
          finally
            GlobalUnlock(Data);
          end;
          EmptyClipboard;
          if SetClipboardData(CF_UNICODETEXT, Data) <> 0 then
          begin
            HideOpenClipboardFromHistory;
            Exit(True);
          end;
        end;
        GlobalFree(Data);
      end;
    finally
      CloseClipboard;
    end;
    if Attempt < ClipboardRetryCount then
      Sleep(ClipboardRetryDelayMs);
  end;
  LogDiagnostic(dlError, deClipboardWriteFailed);
  Result := False;
end;

function TryClearClipboard: Boolean;
begin
  Result := False;
  if not OpenClipboardWithRetry then
    Exit;
  try
    EmptyClipboard;
    Result := True;
  finally
    CloseClipboard;
  end;
end;

function IsGdiOrPrivateFormat(AFormat: UINT): Boolean;
begin
  Result := (AFormat = CF_METAFILEPICT) or (AFormat = CF_ENHMETAFILE) or
    (AFormat = CF_OWNERDISPLAY) or
    ((AFormat >= CF_DSPFIRST) and (AFormat <= CF_DSPLAST)) or
    ((AFormat >= CF_GDIOBJFIRST) and (AFormat <= CF_GDIOBJLAST)) or
    ((AFormat >= CF_PRIVATEFIRST) and (AFormat <= CF_PRIVATELAST));
end;

function IsUnsupportedOleFormat(AFormat: UINT): Boolean;
var
  Buf: array[0..127] of Char;
  Len: Integer;
  Name, Item: string;
begin
  if AFormat < $C000 then
    Exit(False);
  Len := GetClipboardFormatName(AFormat, Buf, Length(Buf));
  if Len <= 0 then
    Exit(False);
  SetString(Name, Buf, Len);
  for Item in UnsupportedOleFormats do
    if SameText(Name, Item) then
      Exit(True);
  Result := False;
end;

function TryCaptureClipboardOpen(out ASnapshot: TClipboardSnapshot;
  out AResult: TClipboardCaptureResult): Boolean;
var
  Formats: TArray<UINT>;
  Format: UINT;
  Data: THandle;
  Ptr: Pointer;
  Size: NativeUInt;
  Total: UInt64;
  HasDib, HasBitmapOnly: Boolean;
  Count, I: Integer;
begin
  Result := False;
  ASnapshot.Items := nil;
  AResult := ccOk;
  SetLength(Formats, 0);
  Format := EnumClipboardFormats(0);
  while Format <> 0 do
  begin
    if Length(Formats) >= MaxSnapshotFormats then
    begin
      AResult := ccUnsupported;
      Exit;
    end;
    // Refuse OLE payloads before GetClipboardData triggers delayed rendering.
    if IsUnsupportedOleFormat(Format) then
    begin
      AResult := ccUnsupported;
      Exit;
    end;
    SetLength(Formats, Length(Formats) + 1);
    Formats[High(Formats)] := Format;
    Format := EnumClipboardFormats(Format);
  end;

  HasDib := False;
  for I := 0 to High(Formats) do
    if (Formats[I] = CF_DIB) or (Formats[I] = CF_DIBV5) then
      HasDib := True;

  SetLength(ASnapshot.Items, Length(Formats));
  Count := 0;
  Total := 0;
  for I := 0 to High(Formats) do
  begin
    Format := Formats[I];
    // CF_BITMAP and CF_PALETTE are GDI handles that Windows rebuilds from a
    // DIB; without one they cannot be copied.
    HasBitmapOnly := (Format = CF_BITMAP) or (Format = CF_PALETTE);
    if HasBitmapOnly and HasDib then
      Continue;
    if HasBitmapOnly or IsGdiOrPrivateFormat(Format) then
    begin
      AResult := ccUnsupported;
      Exit;
    end;
    Data := GetClipboardData(Format);
    if Data = 0 then
    begin
      AResult := ccUnsupported;
      Exit;
    end;
    Size := GlobalSize(Data);
    if Size = 0 then
    begin
      AResult := ccUnsupported;
      Exit;
    end;
    Inc(Total, Size);
    if Total > MaxSnapshotBytes then
    begin
      AResult := ccTooLarge;
      Exit;
    end;
    Ptr := GlobalLock(Data);
    if Ptr = nil then
    begin
      AResult := ccUnsupported;
      Exit;
    end;
    try
      SetLength(ASnapshot.Items[Count].Bytes, Size);
      Move(Ptr^, ASnapshot.Items[Count].Bytes[0], Size);
    finally
      GlobalUnlock(Data);
    end;
    ASnapshot.Items[Count].Format := Format;
    Inc(Count);
  end;
  SetLength(ASnapshot.Items, Count);
  Result := True;
end;

function TryCaptureClipboard(out ASnapshot: TClipboardSnapshot;
  out AResult: TClipboardCaptureResult): Boolean;
begin
  ASnapshot.Items := nil;
  AResult := ccUnavailable;
  if not OpenClipboardWithRetry then
  begin
    LogDiagnostic(dlError, deClipboardSnapshotFailed);
    Exit(False);
  end;
  try
    Result := TryCaptureClipboardOpen(ASnapshot, AResult);
  finally
    CloseClipboard;
  end;
  if not Result then
  begin
    ASnapshot.Items := nil;
    LogDiagnostic(dlError, deClipboardSnapshotFailed);
  end;
end;

function RestoreClipboardOpen(const ASnapshot: TClipboardSnapshot): Boolean;
var
  Item: TClipboardFormatData;
  Data: THandle;
  Ptr: Pointer;
begin
  EmptyClipboard;
  Result := True;
  for Item in ASnapshot.Items do
  begin
    Data := GlobalAlloc(GMEM_MOVEABLE, Length(Item.Bytes));
    if Data = 0 then
    begin
      Result := False;
      Continue;
    end;
    Ptr := GlobalLock(Data);
    if Ptr = nil then
    begin
      GlobalFree(Data);
      Result := False;
      Continue;
    end;
    try
      Move(Item.Bytes[0], Ptr^, Length(Item.Bytes));
    finally
      GlobalUnlock(Data);
    end;
    if SetClipboardData(Item.Format, Data) = 0 then
    begin
      GlobalFree(Data);
      Result := False;
    end;
  end;
  // An empty snapshot stays an empty clipboard.
  if Length(ASnapshot.Items) > 0 then
    HideOpenClipboardFromHistory;
end;

function TryRestoreClipboard(const ASnapshot: TClipboardSnapshot): Boolean;
begin
  Result := False;
  if not OpenClipboardWithRetry then
  begin
    LogDiagnostic(dlError, deClipboardRestoreFailed);
    Exit;
  end;
  try
    Result := RestoreClipboardOpen(ASnapshot);
  finally
    CloseClipboard;
  end;
  if not Result then
    LogDiagnostic(dlError, deClipboardRestoreFailed);
end;

function TryRestoreClipboardIfOwned(const ASnapshot: TClipboardSnapshot;
  AOwnedSequence: DWORD; const ASelectedText, AConvertedText: string): Boolean;
begin
  Result := False;
  if not OpenClipboardWithRetry then
  begin
    LogDiagnostic(dlError, deClipboardRestoreFailed);
    Exit;
  end;
  try
    if (GetClipboardSequenceNumber = AOwnedSequence) or
       OpenClipboardHoldsText(ASelectedText) or
       OpenClipboardHoldsText(AConvertedText) then
      Result := RestoreClipboardOpen(ASnapshot)
    else
      Exit(True);
  finally
    CloseClipboard;
  end;
  if not Result then
    LogDiagnostic(dlError, deClipboardRestoreFailed);
end;

initialization
  ClipboardOwnerLock := TCriticalSection.Create;
  ClipboardOwnerWnd := 0;

finalization
  if (ClipboardOwnerWnd <> 0) and IsWindow(ClipboardOwnerWnd) then
    DestroyWindow(ClipboardOwnerWnd);
  ClipboardOwnerWnd := 0;
  FreeAndNil(ClipboardOwnerLock);

end.
