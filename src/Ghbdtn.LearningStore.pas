unit Ghbdtn.LearningStore;

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  Ghbdtn.Learning;

const
  AllApplicationsLearning = '*';

type
  TLearningDecision = (ldNone, ldNeverSwitch, ldPreferSwitch);

  TLearningView = record
    Process: string;
    Word: string;
    Reject: Integer;
    Prefer: Integer;
    Blocks: Boolean;
    Forces: Boolean;
  end;

  TLearningSnapshotItem = record
    Process: string;
    Word: string;
    Reject: Integer;
    Prefer: Integer;
  end;

  TLearningStore = class
  private
    FLearning: TDictionary<string, TLearningEntry>;
    FAppLearning: TObjectDictionary<string, TDictionary<string, TLearningEntry>>;
    FLearningStemIndex: TObjectDictionary<TDictionary<string, TLearningEntry>,
      TDictionary<string, TLearningEntry>>;
    FLearningFamilyIndex: TObjectDictionary<TDictionary<string, TLearningEntry>,
      TDictionary<Integer, TLearningEntry>>;
    FLearningStamp: Integer;
    procedure InvalidateIndex(ADict: TDictionary<string, TLearningEntry>);
    procedure EnsureIndex(ADict: TDictionary<string, TLearningEntry>;
      out AStemMap: TDictionary<string, TLearningEntry>;
      out AFamilyMap: TDictionary<Integer, TLearningEntry>);
    procedure BoundDictionary(ADict: TDictionary<string, TLearningEntry>);
    function AppDictionary(const AProcess: string;
      ACreate: Boolean): TDictionary<string, TLearningEntry>;
    function FindPromoted(ADict: TDictionary<string, TLearningEntry>;
      const AWord: string; out AEntry: TLearningEntry): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure StoreLoaded(const AWord: string; AReject, APrefer: Integer;
      const AProcess: string = '');
    procedure FinalizeLoad;
    function Lookup(const AWord, AProcess: string;
      out AEntry: TLearningEntry): Boolean;
    function LookupDecision(const AWord, AProcess: string): TLearningDecision;
    function IsNeverSwitch(const AWord, AProcess: string): Boolean;
    function IsPreferSwitch(const AWord, AProcess: string): Boolean;
    function LearningCount(const AWord, AProcess: string): Integer;
    function EntryCount: Integer;
    function Observe(const AWord: string; AAction: TLearningAction;
      const AProcess: string = ''): Boolean;
    function ListAll: TArray<TLearningView>;
    function ExportSnapshot: TArray<TLearningSnapshotItem>;
    procedure Forget(const AProcess, AWord: string);
  end;

implementation

uses
  Ghbdtn.Analyzer;

function EntryBeats(const ACandidate, ACurrent: TLearningEntry): Boolean;
var
  CandWeight, CurrWeight: Integer;
begin
  CandWeight := LearningEntryWeight(ACandidate);
  CurrWeight := LearningEntryWeight(ACurrent);
  Result := (CandWeight > CurrWeight) or
    ((CandWeight = CurrWeight) and (ACandidate.Stamp > ACurrent.Stamp));
end;

constructor TLearningStore.Create;
begin
  inherited Create;
  FLearning := TDictionary<string, TLearningEntry>.Create;
  FAppLearning := TObjectDictionary<string, TDictionary<string, TLearningEntry>>.Create([doOwnsValues]);
  FLearningStemIndex := TObjectDictionary<TDictionary<string, TLearningEntry>,
    TDictionary<string, TLearningEntry>>.Create([doOwnsValues]);
  FLearningFamilyIndex := TObjectDictionary<TDictionary<string, TLearningEntry>,
    TDictionary<Integer, TLearningEntry>>.Create([doOwnsValues]);
  FLearningStamp := 0;
end;

destructor TLearningStore.Destroy;
begin
  FLearningFamilyIndex.Free;
  FLearningStemIndex.Free;
  FAppLearning.Free;
  FLearning.Free;
  inherited Destroy;
end;

procedure TLearningStore.Clear;
begin
  FLearning.Clear;
  FAppLearning.Clear;
  FLearningStemIndex.Clear;
  FLearningFamilyIndex.Clear;
  FLearningStamp := 0;
end;

procedure TLearningStore.InvalidateIndex(
  ADict: TDictionary<string, TLearningEntry>);
begin
  if ADict = nil then
    Exit;
  FLearningStemIndex.Remove(ADict);
  FLearningFamilyIndex.Remove(ADict);
end;

procedure TLearningStore.EnsureIndex(
  ADict: TDictionary<string, TLearningEntry>;
  out AStemMap: TDictionary<string, TLearningEntry>;
  out AFamilyMap: TDictionary<Integer, TLearningEntry>);
var
  Pair: TPair<string, TLearningEntry>;
  LowerKey, Stem: string;
  FamId: Integer;
  Existing: TLearningEntry;
begin
  if FLearningStemIndex.TryGetValue(ADict, AStemMap) and
     FLearningFamilyIndex.TryGetValue(ADict, AFamilyMap) then
    Exit;
  AStemMap := TDictionary<string, TLearningEntry>.Create;
  AFamilyMap := TDictionary<Integer, TLearningEntry>.Create;
  for Pair in ADict do
  begin
    if not (LearningBlocksSwitch(Pair.Value) or LearningForcesSwitch(Pair.Value)) then
      Continue;
    LowerKey := Pair.Key.ToLower;
    Stem := LearningWordStem(LowerKey);
    if Length(Stem) >= MinLearningStemLength then
      if (not AStemMap.TryGetValue(Stem, Existing)) or
         EntryBeats(Pair.Value, Existing) then
        AStemMap.AddOrSetValue(Stem, Pair.Value);
    FamId := LearningFamilyId(LowerKey);
    if FamId > 0 then
      if (not AFamilyMap.TryGetValue(FamId, Existing)) or
         EntryBeats(Pair.Value, Existing) then
        AFamilyMap.AddOrSetValue(FamId, Pair.Value);
  end;
  FLearningStemIndex.AddOrSetValue(ADict, AStemMap);
  FLearningFamilyIndex.AddOrSetValue(ADict, AFamilyMap);
end;

procedure TLearningStore.BoundDictionary(
  ADict: TDictionary<string, TLearningEntry>);
var
  Pair: TPair<string, TLearningEntry>;
  VictimKey: string;
  VictimWeight: Integer;
  VictimStamp: Integer;
  Weight: Integer;
  RemovedAny: Boolean;
begin
  if ADict = nil then
    Exit;
  RemovedAny := False;
  while ADict.Count > MaxLearningEntries do
  begin
    VictimKey := '';
    VictimWeight := MaxInt;
    VictimStamp := MaxInt;
    for Pair in ADict do
    begin
      Weight := LearningEntryWeight(Pair.Value);
      if (Weight < VictimWeight) or
         ((Weight = VictimWeight) and (Pair.Value.Stamp < VictimStamp)) then
      begin
        VictimKey := Pair.Key;
        VictimWeight := Weight;
        VictimStamp := Pair.Value.Stamp;
      end;
    end;
    if VictimKey = '' then
      Break;
    ADict.Remove(VictimKey);
    RemovedAny := True;
  end;
  if RemovedAny then
    InvalidateIndex(ADict);
end;

function TLearningStore.AppDictionary(const AProcess: string;
  ACreate: Boolean): TDictionary<string, TLearningEntry>;
var
  Key: string;
begin
  Key := LowerCase(ExtractFileName(AProcess));
  if Key = '' then
    Exit(FLearning);
  if not FAppLearning.TryGetValue(Key, Result) then
  begin
    Result := nil;
    if not ACreate then
      Exit;
    Result := TDictionary<string, TLearningEntry>.Create;
    FAppLearning.Add(Key, Result);
  end;
end;

function TLearningStore.FindPromoted(
  ADict: TDictionary<string, TLearningEntry>; const AWord: string;
  out AEntry: TLearningEntry): Boolean;
var
  StemMap: TDictionary<string, TLearningEntry>;
  FamilyMap: TDictionary<Integer, TLearningEntry>;
  LowerWord, Stem: string;
  FamId: Integer;
  Best: TLearningEntry;
  Have: Boolean;
begin
  Result := False;
  if (ADict = nil) or (ADict.Count = 0) or (AWord = '') then
    Exit;
  if ADict.TryGetValue(AWord, AEntry) and
     (LearningBlocksSwitch(AEntry) or LearningForcesSwitch(AEntry)) then
    Exit(True);
  EnsureIndex(ADict, StemMap, FamilyMap);
  if (StemMap.Count = 0) and (FamilyMap.Count = 0) then
    Exit;
  Have := False;
  Best := Default(TLearningEntry);
  LowerWord := AWord.ToLower;
  if StemMap.Count > 0 then
  begin
    Stem := LearningWordStem(LowerWord);
    if (Length(Stem) >= MinLearningStemLength) and
       StemMap.TryGetValue(Stem, AEntry) then
    begin
      Best := AEntry;
      Have := True;
    end;
  end;
  if FamilyMap.Count > 0 then
  begin
    FamId := LearningFamilyId(LowerWord);
    if (FamId > 0) and FamilyMap.TryGetValue(FamId, AEntry) then
      if (not Have) or EntryBeats(AEntry, Best) then
      begin
        Best := AEntry;
        Have := True;
      end;
  end;
  if Have then
  begin
    AEntry := Best;
    Result := True;
  end;
end;

procedure TLearningStore.StoreLoaded(const AWord: string;
  AReject, APrefer: Integer; const AProcess: string);
var
  Key: string;
  Entry: TLearningEntry;
  Dict: TDictionary<string, TLearningEntry>;
begin
  Key := NormalizeAnalyzedWord(AWord);
  if Key = '' then
    Exit;
  if AReject < 0 then
    AReject := 0;
  if APrefer < 0 then
    APrefer := 0;
  if AReject > LearningScoreCap then
    AReject := LearningScoreCap;
  if APrefer > LearningScoreCap then
    APrefer := LearningScoreCap;
  if (AReject = 0) and (APrefer = 0) then
    Exit;
  Dict := AppDictionary(AProcess, True);
  if not Dict.TryGetValue(Key, Entry) then
    Entry := Default(TLearningEntry);
  if AReject > Entry.Reject then
    Entry.Reject := AReject;
  if APrefer > Entry.Prefer then
    Entry.Prefer := APrefer;
  Inc(FLearningStamp);
  Entry.Stamp := FLearningStamp;
  Dict.AddOrSetValue(Key, Entry);
end;

procedure TLearningStore.FinalizeLoad;
var
  AppPair: TPair<string, TDictionary<string, TLearningEntry>>;
begin
  BoundDictionary(FLearning);
  for AppPair in FAppLearning do
    BoundDictionary(AppPair.Value);
  FLearningStemIndex.Clear;
  FLearningFamilyIndex.Clear;
end;

function TLearningStore.Lookup(const AWord, AProcess: string;
  out AEntry: TLearningEntry): Boolean;
var
  Key, ProcessKey: string;
  AppDict: TDictionary<string, TLearningEntry>;
begin
  Result := False;
  Key := NormalizeAnalyzedWord(AWord);
  if Key = '' then
    Exit;
  ProcessKey := LowerCase(ExtractFileName(AProcess));
  if ProcessKey <> '' then
  begin
    // The application entry wins. "*" is an explicit choice for every
    // application that has no entry of its own. The legacy table is not
    // consulted while a process name is known.
    if FAppLearning.TryGetValue(ProcessKey, AppDict) then
      Result := FindPromoted(AppDict, Key, AEntry);
    if Result then
      Exit;
    if (ProcessKey <> AllApplicationsLearning) and
       FAppLearning.TryGetValue(AllApplicationsLearning, AppDict) then
      Result := FindPromoted(AppDict, Key, AEntry);
    Exit;
  end;
  Result := FindPromoted(FLearning, Key, AEntry);
end;

function TLearningStore.LookupDecision(const AWord,
  AProcess: string): TLearningDecision;
var
  Entry: TLearningEntry;
begin
  if not Lookup(AWord, AProcess, Entry) then
    Exit(ldNone);
  if LearningBlocksSwitch(Entry) then
    Result := ldNeverSwitch
  else if LearningForcesSwitch(Entry) then
    Result := ldPreferSwitch
  else
    Result := ldNone;
end;

function TLearningStore.IsNeverSwitch(const AWord, AProcess: string): Boolean;
begin
  Result := LookupDecision(AWord, AProcess) = ldNeverSwitch;
end;

function TLearningStore.IsPreferSwitch(const AWord, AProcess: string): Boolean;
begin
  Result := LookupDecision(AWord, AProcess) = ldPreferSwitch;
end;

function TLearningStore.LearningCount(const AWord, AProcess: string): Integer;
var
  Key, ProcessKey: string;
  Entry: TLearningEntry;
  Dict: TDictionary<string, TLearningEntry>;
begin
  Result := 0;
  Key := NormalizeAnalyzedWord(AWord);
  if Key = '' then
    Exit;
  ProcessKey := LowerCase(ExtractFileName(AProcess));
  if (ProcessKey <> '') and FAppLearning.TryGetValue(ProcessKey, Dict) and
     Dict.TryGetValue(Key, Entry) then
    Exit(Entry.Reject);
  if FLearning.TryGetValue(Key, Entry) then
    Result := Entry.Reject;
end;

function TLearningStore.EntryCount: Integer;
begin
  Result := FLearning.Count;
end;

function TLearningStore.Observe(const AWord: string; AAction: TLearningAction;
  const AProcess: string): Boolean;
var
  Key, ProcessKey: string;
  Entry, Updated: TLearningEntry;
  Dict: TDictionary<string, TLearningEntry>;
  Exists: Boolean;
begin
  Result := False;
  Key := NormalizeAnalyzedWord(AWord);
  if Key = '' then
    Exit;
  ProcessKey := LowerCase(ExtractFileName(AProcess));
  if ProcessKey = '' then
    Dict := FLearning
  else if not FAppLearning.TryGetValue(ProcessKey, Dict) then
    Dict := nil;
  Exists := (Dict <> nil) and Dict.TryGetValue(Key, Entry);
  if not Exists then
    Entry := Default(TLearningEntry);
  Updated := ApplyLearningAction(Entry, AAction);
  if (Updated.Reject = Entry.Reject) and (Updated.Prefer = Entry.Prefer) then
  begin
    // The score is already at the cap. Keep the entry recent in memory
    // without rewriting the file or rebuilding the stem/family indices.
    if Exists and (AAction <> laAccept) then
    begin
      Inc(FLearningStamp);
      Entry.Stamp := FLearningStamp;
      Dict.AddOrSetValue(Key, Entry);
    end;
    Exit;
  end;
  if (Updated.Reject = 0) and (Updated.Prefer = 0) then
  begin
    if Exists then
    begin
      Dict.Remove(Key);
      InvalidateIndex(Dict);
      if (ProcessKey <> '') and (Dict.Count = 0) then
        FAppLearning.Remove(ProcessKey);
      Result := True;
    end;
    Exit;
  end;
  if Dict = nil then
    Dict := AppDictionary(AProcess, True);
  Inc(FLearningStamp);
  Updated.Stamp := FLearningStamp;
  Dict.AddOrSetValue(Key, Updated);
  InvalidateIndex(Dict);
  BoundDictionary(Dict);
  Result := True;
end;

function TLearningStore.ListAll: TArray<TLearningView>;
var
  Items: TList<TLearningView>;
  Pair: TPair<string, TLearningEntry>;
  AppPair: TPair<string, TDictionary<string, TLearningEntry>>;

  procedure AddPair(const AProcess: string;
    const APair: TPair<string, TLearningEntry>);
  var
    View: TLearningView;
  begin
    if (APair.Value.Reject <= 0) and (APair.Value.Prefer <= 0) then
      Exit;
    View.Process := AProcess;
    View.Word := APair.Key;
    View.Reject := APair.Value.Reject;
    View.Prefer := APair.Value.Prefer;
    View.Blocks := LearningBlocksSwitch(APair.Value);
    View.Forces := LearningForcesSwitch(APair.Value);
    Items.Add(View);
  end;

begin
  Items := TList<TLearningView>.Create;
  try
    for Pair in FLearning do
      AddPair('', Pair);
    for AppPair in FAppLearning do
      for Pair in AppPair.Value do
        AddPair(AppPair.Key, Pair);
    Result := Items.ToArray;
  finally
    Items.Free;
  end;
end;

function TLearningStore.ExportSnapshot: TArray<TLearningSnapshotItem>;
var
  Items: TList<TLearningSnapshotItem>;
  Pair: TPair<string, TLearningEntry>;
  AppPair: TPair<string, TDictionary<string, TLearningEntry>>;

  procedure AddPair(const AProcess: string;
    const APair: TPair<string, TLearningEntry>);
  var
    Item: TLearningSnapshotItem;
  begin
    if (APair.Value.Reject <= 0) and (APair.Value.Prefer <= 0) then
      Exit;
    Item.Process := AProcess;
    Item.Word := APair.Key;
    Item.Reject := APair.Value.Reject;
    Item.Prefer := APair.Value.Prefer;
    Items.Add(Item);
  end;

begin
  Items := TList<TLearningSnapshotItem>.Create;
  try
    for Pair in FLearning do
      AddPair('', Pair);
    for AppPair in FAppLearning do
      for Pair in AppPair.Value do
        AddPair(AppPair.Key, Pair);
    Result := Items.ToArray;
  finally
    Items.Free;
  end;
end;

procedure TLearningStore.Forget(const AProcess, AWord: string);
var
  Key, ProcessKey: string;
  Dict: TDictionary<string, TLearningEntry>;
begin
  Key := NormalizeAnalyzedWord(AWord);
  if Key = '' then
    Exit;
  ProcessKey := LowerCase(ExtractFileName(AProcess));
  if ProcessKey = '' then
  begin
    FLearning.Remove(Key);
    InvalidateIndex(FLearning);
  end
  else if FAppLearning.TryGetValue(ProcessKey, Dict) then
  begin
    Dict.Remove(Key);
    InvalidateIndex(Dict);
    if Dict.Count = 0 then
      FAppLearning.Remove(ProcessKey);
  end;
end;

end.
