unit TorrentView;

{$mode objfpc}{$H+}{$J-}

interface

uses Classes, SysUtils, Variants, VarList;

const
  // Torrents list
  idxName = 0;
  idxSize = 1;
  idxDone = 2;
  idxStatus = 3;
  idxSeeds = 4;
  idxPeers = 5;
  idxDownSpeed = 6;
  idxUpSpeed = 7;
  idxETA = 8;
  idxRatio = 9;
  idxDownloaded = 10;
  idxUploaded = 11;
  idxTracker = 12;
  idxTrackerStatus = 13;
  idxAddedOn = 14;
  idxCompletedOn = 15;
  idxLastActive = 16;
  idxPath = 17;
  idxPriority = 18;
  idxSizeToDowload = 19;
  idxTorrentId = 20;
  idxQueuePos = 21;
  idxSeedingTime = 22;
  idxSizeLeft = 23;
  idxPrivate = 24;
  idxLabels = 25;

  idxTag = -1;
  idxSeedsTotal = -2;
  idxLeechersTotal = -3;
  idxStateImg = -4;
  idxDeleted = -5;
  idxDownSpeedHistory = -6;
  idxUpSpeedHistory = -7;
  idxLabelsData = -8;
  TorrentsExtraColumns = 8;

  // Filter indices
  fltAll      = 0;
  fltDown     = 1;
  fltDone     = 2;
  fltActive   = 3;
  fltInactive = 4;
  fltStopped  = 5;
  fltError  = 6;
  fltWaiting = 7;

  // Status images
  imgDown      = 9;
  imgSeed      = 10;
  imgDownError = 11;
  imgSeedError = 12;
  imgError     = 13;
  imgDone      = 14;
  imgStopped   = 29;
  imgDownQueue = 16;
  imgSeedQueue = 17;
  imgAll       = 19;
  imgActive    = 20;
  imgInactive  = 15;
  imgWaiting   = 42;

  StatusFiltersCount = 8;

type
  TTorrentTotals = record
    Size, Wanted, Done, Remaining: Double;
  end;
  TRowMask = array of Boolean;
  TViewChange = (vcNone, vcCells, vcSort, vcRows);

  // The key is the exact final component, independent of the UI locale.
  TFolderNames = class(TStringList)
  protected
    function CompareStrings(const S1, S2: string): Integer; override;
  public
    constructor Create(Paths: TStrings);
    function DisplayName(const Path: string): string;
  end;

procedure AddTorrentSizes(var Totals: TTorrentTotals; Grid: TVarList; Row: Integer);

function MatchingRows(Source: TVarList; Filter: Integer;
  const Tracker, Path, LabelText, Text: string;
  Download, Seed, Checking, CheckWait, DownloadWait: Integer): TRowMask;

// Source is sorted by ID. The grid retains its own sort order and row options.
// When only cells changed the caller invalidates just the returned rows.
function ProjectTorrents(Source, Grid: TVarList; const Visible: TRowMask;
  SortCol: Integer; Descending: Boolean; out Dirty: TRowMask): TViewChange;

implementation

uses StrUtils, LazUTF8;

procedure AddTorrentSizes(var Totals: TTorrentTotals; Grid: TVarList; Row: Integer);
var
  size, wanted, done: Double;
begin
  // Use the current grid row directly. It already contains every displayed value.
  if VarIsNull(Grid[idxSize,Row]) or VarIsEmpty(Grid[idxSize,Row]) then size:=-1
  else size:=Grid[idxSize,Row];
  if (size < 0) or (Totals.Size < 0) then Totals.Size:=-1
  else Totals.Size:=Totals.Size + size;
  if Totals.Wanted < 0 then exit;
  if VarIsNull(Grid[idxSizeToDowload,Row]) or VarIsEmpty(Grid[idxSizeToDowload,Row]) then
    wanted:=-1
  else wanted:=Grid[idxSizeToDowload,Row];
  if wanted < 0 then begin
    Totals.Wanted:=-1;
    Totals.Done:=-1;
    Totals.Remaining:=-1;
    exit;
  end;
  done:=Round(wanted * (Double(Grid[idxDone,Row]) / 100));
  Totals.Wanted:=Totals.Wanted + wanted;
  Totals.Done:=Totals.Done + done;
  Totals.Remaining:=Totals.Wanted - Totals.Done;
end;


function MatchingRows(Source: TVarList; Filter: Integer;
  const Tracker, Path, LabelText, Text: string;
  Download, Seed, Checking, CheckWait, DownloadWait: Integer): TRowMask;
var
  i, status, state: Integer;
  active: Boolean;
  search: string;
  folder: WideString;
begin
  Result:=nil;
  SetLength(Result, Source.Count);
  search:=UTF8UpperCase(Text);
  folder:=UTF8Decode(Path);
  for i:=0 to Source.Count-1 do begin
    if (Tracker <> '') and not VarIsEmpty(Source[idxTracker,i]) and
       (UTF8Encode(WideString(Source[idxTracker,i])) <> Tracker) then continue;
    if (Path <> '') and not VarIsEmpty(Source[idxPath,i]) and
       (folder <> Source[idxPath,i]) then continue;
    if (LabelText <> '') and (VarIsEmpty(Source[idxLabels,i]) or
       VarIsNull(Source[idxLabels,i]) or
       not AnsiContainsStr(String(Source[idxLabels,i]), LabelText)) then continue;
    if Filter <> fltAll then begin
      status:=Source[idxStatus,i];
      state:=Source[idxStateImg,i];
      active:=(Source[idxDownSpeed,i] <> 0) or (Source[idxUpSpeed,i] <> 0);
      case Filter of
        fltActive: if not active then continue;
        fltInactive: if active or (state in [imgStopped,imgDone]) then continue;
        fltDown: if status <> Download then continue;
        fltDone: if (state <> imgDone) and (status <> Seed) then continue;
        fltStopped: if not (state in [imgStopped,imgDone]) then continue;
        fltError: if not (state in [imgDownError,imgSeedError,imgError]) then continue;
        fltWaiting: if (status <> Checking) and (status <> CheckWait) and
          (status <> DownloadWait) then continue;
      end;
    end;
    Result[i]:=(search = '') or
      (Pos(search, UTF8UpperCase(UTF8Encode(WideString(Source[idxName,i])))) > 0);
  end;
end;

function TFolderNames.CompareStrings(const S1, S2: string): Integer;
begin
  Result:=CompareStr(S1, S2);
end;

constructor TFolderNames.Create(Paths: TStrings);
var
  i, j: Integer;
  leaf: string;
begin
  inherited Create;
  CaseSensitive:=True;
  Sorted:=True;
  for i:=0 to Paths.Count - 1 do begin
    leaf:=ExtractFileName(Paths[i]);
    if Find(leaf, j) then
      Objects[j]:=TObject(1)
    else
      Add(leaf);
  end;
end;

function TFolderNames.DisplayName(const Path: string): string;
var
  j: Integer;
begin
  Result:=ExtractFileName(Path);
  if (Result = '') or (Find(Result, j) and (Objects[j] <> nil)) then
    Result:=Path;
end;

function SameValue(const A, B: Variant): Boolean;
begin
  if VarType(A) <> VarType(B) then exit(False);
  case VarType(A) of
    varEmpty, varNull: Result:=True;
    varString: Result:=AnsiString(A) = AnsiString(B);
    varOleStr: Result:=WideString(A) = WideString(B);
    varUString: Result:=UnicodeString(A) = UnicodeString(B);
    else Result:=A = B;
  end;
end;

function UpdateRow(Source, Grid: TVarList; Src, Dest: Integer): Boolean;
var
  c: Integer;
  a, b: PVariant;
begin
  Result:=False;
  // Skip raw labels and both speed history arrays. Row options belong to the view.
  a:=Source.ItemPtrs[idxDeleted, Src];
  b:=Grid.ItemPtrs[idxDeleted, Dest];
  for c:=idxDeleted to Source.ColCnt - 1 do begin
    if not SameValue(a^, b^) then begin
      b^:=a^;
      Result:=True;
    end;
    Inc(a);
    Inc(b);
  end;
end;

function ProjectTorrents(Source, Grid: TVarList; const Visible: TRowMask;
  SortCol: Integer; Descending: Boolean; out Dirty: TRowMask): TViewChange;
var
  i, j, count: Integer;
  indices: array of Integer;
  sameRows: Boolean;

begin
  Assert(Length(Visible) = Source.Count);
  Assert(Source.ColCnt = Grid.ColCnt);
  count:=0;
  for i:=0 to High(Visible) do
    if Visible[i] then Inc(count);
  indices:=nil;
  sameRows:=Grid.Count = count;
  if sameRows then begin
    SetLength(indices, count);
    for i:=0 to count - 1 do
      if not Source.Find(idxTorrentId, Grid[idxTorrentId,i], indices[i])
         or not Visible[indices[i]] then begin
        sameRows:=False;
        break;
      end;
  end;

  if sameRows then begin
    Result:=vcNone;
    SetLength(Dirty, count);
    for i:=0 to count - 1 do begin
      Dirty[i]:=UpdateRow(Source, Grid, indices[i], i);
      if Dirty[i] then Result:=vcCells;
    end;
    if (Result = vcCells) and (SortCol <> -1) then
      for i:=1 to count - 1 do
        if (Dirty[i-1] or Dirty[i]) and
           (Grid.CompareRows(Grid.Rows[i-1], Grid.Rows[i], SortCol, Descending) > 0) then
          exit(vcSort);
    exit;
  end;

  // Merge by ID only when membership changes. Surviving rows keep selection.
  Result:=vcRows;
  Grid.Sort(idxTorrentId);
  j:=0;
  for i:=0 to Source.Count - 1 do
    if Visible[i] then begin
      while (j < Grid.Count) and
        (Integer(Grid[idxTorrentId,j]) < Integer(Source[idxTorrentId,i])) do
        Grid.Delete(j);
      if (j = Grid.Count) or
        (Integer(Grid[idxTorrentId,j]) <> Integer(Source[idxTorrentId,i])) then
        Grid.InsertRow(j);
      UpdateRow(Source, Grid, i, j);
      Inc(j);
    end;
  Grid.RowCnt:=j;
end;

end.
