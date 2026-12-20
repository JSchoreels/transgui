unit ResponsivenessTest;

{$mode objfpc}{$H+}{$J-}

interface

uses Classes, SysUtils, Variants, fpcunit, testregistry, fpjson, VarList,
  TorrentView, FileChanges, RpcQueue, TorrentCommands;

type
  TResponsiveness = class(TTestCase)
  published
    procedure FolderNamesAndCollisions;
    procedure ReleaseEveryVariant;
    procedure SparseIdsSelectionAndDirtyRows;
    procedure SortParity;
    procedure DetailChanges;
    procedure QueueLifecycle;
    procedure CommandTargets;
    procedure ResizeVariants;
    procedure LargeSizeSort;
    procedure SizeTotals;
    procedure HiddenMetadata;
  end;

implementation

function NewList: TVarList;
begin
  Result:=TVarList.Create(idxLabels+1, 0);
  Result.ExtraColumns:=TorrentsExtraColumns;
end;

procedure TResponsiveness.FolderNamesAndCollisions;
var
  paths: TStringList;
  names: TFolderNames;
begin
  paths:=TStringList.Create;
  try
    paths.Add('/one/a');
    paths.Add('/two/a');
    paths.Add('/three/a');
    paths.Add('/four/A');
    paths.Add('/four/b');
    names:=TFolderNames.Create(paths);
    try
      AssertEquals('/one/a', names.DisplayName(paths[0]));
      AssertEquals('/two/a', names.DisplayName(paths[1]));
      AssertEquals('/three/a', names.DisplayName(paths[2]));
      AssertEquals('A', names.DisplayName(paths[3]));
      AssertEquals('b', names.DisplayName(paths[4]));
    finally
      names.Free;
    end;
  finally
    paths.Free;
  end;
end;

procedure TResponsiveness.ReleaseEveryVariant;
var
  list: TVarList;
  i, pass: Integer;
  before: Int64;
begin
  list:=NewList;
  try
    for pass:=0 to 20 do begin
      for i:=0 to 999 do begin
        list[idxName,i]:=UTF8Decode('synthetic-'+IntToStr(i));
        list[idxPath,i]:=UTF8Decode('/test/'+IntToStr(i));
        list[idxUpSpeedHistory,i]:=VarArrayCreate([0,20],varInteger);
        list[idxLabels,i]:='label-'+IntToStr(i);
      end;
      list.Delete(10);
      list.Clear;
      AssertEquals(0, list.Count);
      if pass = 0 then before:=GetFPCHeapStatus.CurrHeapUsed;
    end;
    AssertTrue('live heap grew after clearing rows',
      Int64(GetFPCHeapStatus.CurrHeapUsed) - before < 65536);
  finally
    list.Free;
  end;
end;

procedure TResponsiveness.SparseIdsSelectionAndDirtyRows;
var
  source, grid: TVarList;
  visible, dirty: TRowMask;
  i: Integer;
  function Apply: TViewChange;
  begin
    grid.BeginUpdate;
    try
      Result:=ProjectTorrents(source,grid,visible,idxName,False,dirty);
      if Result in [vcRows,vcSort] then grid.Sort(idxName);
    finally
      grid.EndUpdate;
    end;
  end;
begin
  source:=NewList;
  grid:=NewList;
  try
    SetLength(visible,3);
    for i:=0 to 2 do begin
      source[idxTorrentId,i]:=10+100000*i;
      source[idxName,i]:=UTF8Decode(Chr(67-i));
      source[idxPath,i]:=Null;
      visible[i]:=i<>2;
    end;
    AssertTrue(Apply=vcRows);
    grid.RowOptions[0]:=42;
    AssertTrue(Apply=vcNone);
    source[idxPath,1]:=UTF8Decode('/new');
    AssertTrue(Apply=vcCells);
    AssertTrue(dirty[0] and not dirty[1]);
    AssertEquals('/new',String(grid[idxPath,0]));
    source[idxName,1]:=UTF8Decode('z');
    AssertTrue(Apply=vcSort);
    AssertEquals(42,grid.RowOptions[1]);
    visible[0]:=False;
    visible[2]:=True;
    AssertTrue(Apply=vcRows);
    AssertEquals(42,grid.RowOptions[1]);
    AssertEquals(200010,Integer(grid[idxTorrentId,0]));
    visible[1]:=False;
    visible[2]:=False;
    AssertTrue(Apply=vcRows);
    AssertEquals(0,grid.Count);
    AssertTrue(Apply=vcNone);
  finally
    grid.Free;
    source.Free;
  end;
end;

procedure TResponsiveness.SortParity;
const
  columns: array[0..5] of Integer =
    (idxName,idxStatus,idxPath,idxSeedsTotal,idxDone,idxTorrentId);
var
  source, grid, reference: TVarList;
  visible, dirty: TRowMask;
  change: TViewChange;
  direction: Boolean;
  i, j, k, col, pass: Integer;
begin
  source:=NewList;
  grid:=NewList;
  reference:=NewList;
  try
    SetLength(visible,845);
    for i:=0 to High(visible) do begin
      source[idxTorrentId,i]:=i*7+9;
      source[idxName,i]:=UTF8Decode('row-'+IntToStr((i*397) mod 53));
      source[idxStatus,i]:=i mod 4;
      source[idxDone,i]:=Double(i mod 33)/3;
      source[idxSeedsTotal,i]:=i mod 7;
      if Odd(i) then source[idxPath,i]:=Null
      else source[idxPath,i]:=UTF8Decode('/test/'+IntToStr(i mod 5));
    end;
    for direction:=False to True do
      for col in columns do begin
        grid.Clear;
        for pass:=0 to 5 do begin
          reference.Clear;
          for i:=0 to High(visible) do begin
            visible[i]:=(pass < 3) or ((i+pass) mod 3 <> 0);
            if (i mod 23 = 0) and (pass <> 1) then begin
              source[idxStatus,i]:=(pass+i) mod 5;
              source[idxDone,i]:=Double(pass+i)/10;
              source[idxName,i]:=UTF8Decode('changed-'+IntToStr(pass+i));
            end;
            if not visible[i] then continue;
            j:=reference.Count;
            for k:=idxDeleted to idxLabels do reference[k,j]:=source[k,i];
          end;
          reference.Sort(col,direction);
          change:=ProjectTorrents(source,grid,visible,col,direction,dirty);
          if change in [vcRows,vcSort] then grid.Sort(col,direction);
          AssertEquals(reference.Count,grid.Count);
          for i:=0 to grid.Count-1 do
            AssertEquals(Integer(reference[idxTorrentId,i]), Integer(grid[idxTorrentId,i]));
        end;
      end;
  finally
    reference.Free;
    grid.Free;
    source.Free;
  end;
end;

procedure TResponsiveness.DetailChanges;
var
  snapshot: TFileSnapshot;
  files, pri, wanted: TJSONArray;
begin
  snapshot:=TFileSnapshot.Create;
  files:=TJSONArray.Create;
  pri:=TJSONArray.Create([0]);
  wanted:=TJSONArray.Create([1]);
  try
    files.Add(TJSONObject.Create(['name','a/part','length',Int64(8000000000),'bytesCompleted',0]));
    AssertTrue(snapshot.Update(1,files,pri,wanted)=fcStructure);
    AssertTrue(snapshot.Update(1,files,pri,wanted)=fcUnchanged);
    files.Objects[0].Integers['bytesCompleted']:=10;
    AssertTrue(snapshot.Update(1,files,pri,wanted)=fcValues);
    pri.Integers[0]:=1;
    AssertTrue(snapshot.Update(1,files,pri,wanted)=fcValues);
    wanted.Integers[0]:=0;
    AssertTrue(snapshot.Update(1,files,pri,wanted)=fcValues);
    files.Objects[0].Strings['name']:='b/part';
    AssertTrue(snapshot.Update(1,files,pri,wanted)=fcStructure);
    AssertTrue(snapshot.Update(2,files,pri,wanted)=fcStructure);
    snapshot.InvalidateValues;
    AssertTrue(snapshot.Update(2,files,pri,wanted)=fcValues);
    snapshot.Clear;
    AssertTrue(snapshot.Update(2,files,nil,nil)=fcStructure);
    files.Clear;
    AssertTrue(snapshot.Update(2,files,nil,nil)=fcStructure);
  finally
    wanted.Free;
    pri.Free;
    files.Free;
    snapshot.Free;
  end;
end;

procedure TResponsiveness.QueueLifecycle;
var
  q: TRpcQueue;
  cmd: TRpcCommand;
  i: Integer;
begin
  q:=TRpcQueue.Create;
  try
    q.Start;
    for i:=1 to 3 do
      AssertTrue(q.Submit(TRpcCommand.Create(TJSONObject.Create,nil,[rtDetails],i,1000)));
    cmd:=q.Take;
    AssertEquals(1,cmd.Context);
    AssertTrue(q.Finish(cmd));
    cmd:=q.Receive;
    AssertEquals(1,cmd.Context);
    cmd.Free;
    cmd:=q.Take;
    AssertEquals(2,cmd.Context);
    q.Stop;
    AssertFalse(q.Finish(cmd));
    AssertFalse(q.Submit(TRpcCommand.Create(TJSONObject.Create,nil,[],4,1)));
    q.Start;
    AssertTrue(q.Take=nil);
    AssertTrue(q.Receive=nil);
    q.Stop;
  finally
    q.Free;
  end;
end;

procedure TResponsiveness.CommandTargets;
var
  ids: Variant;
  req: TJSONObject;
begin
  AssertTrue(TorrentRequest(Unassigned,'torrent-start')=nil);
  AssertTrue(TorrentRequest(0,'torrent-start')=nil);
  AssertTrue(TorrentRequest(Null,'torrent-remove',TJSONObject.Create)=nil);
  ids:=VarArrayCreate([1,2],varInteger);
  ids[1]:=99;
  ids[2]:=0;
  AssertTrue(TorrentRequest(ids,'torrent-remove')=nil);
  ids[2]:=10;
  req:=TorrentRequest(ids,'torrent-remove',TJSONObject.Create(['delete-local-data',False]));
  try
    ids[2]:=11;
    AssertEquals('torrent-remove', req.Strings['method']);
    AssertEquals(99,req.Objects['arguments'].Arrays['ids'].Integers[0]);
    AssertEquals(10,req.Objects['arguments'].Arrays['ids'].Integers[1]);
    AssertFalse(req.Objects['arguments'].Booleans['delete-local-data']);
  finally
    req.Free;
  end;
  req:=TorrentRequest(Null,'torrent-stop');
  try
    AssertEquals(-1,req.Objects['arguments'].IndexOfName('ids'));
  finally
    req.Free;
  end;
end;

procedure TResponsiveness.ResizeVariants;
var
  list: TVarList;
begin
  list:=NewList;
  try
    list[0,0]:='retained';
    list[idxLabels,0]:='removed';
    list.RowCnt:=10; // Also shrink rows that were never materialized.
    list.ColCnt:=1;
    list.ColCnt:=100;
    AssertEquals('retained',String(list[0,0]));
    AssertTrue(VarIsEmpty(list[idxLabels,0]));
  finally
    list.Free;
  end;
end;

procedure TResponsiveness.LargeSizeSort;
var
  list: TVarList;
begin
  list:=NewList;
  try
    list[idxSize,0]:=Int64(8000000000);
    list[idxSize,1]:=Int64(4);
    list[idxSize,2]:=Int64(4294967300);
    list.Sort(idxSize);
    AssertEquals(Int64(4),Int64(list[idxSize,0]));
    AssertEquals(Int64(4294967300),Int64(list[idxSize,1]));
    AssertEquals(Int64(8000000000),Int64(list[idxSize,2]));
  finally
    list.Free;
  end;
end;

procedure TResponsiveness.SizeTotals;
var
  list: TVarList;
  totals: TTorrentTotals;
begin
  list:=NewList;
  try
    list[idxSize,0]:=Int64(8000000000);
    list[idxSizeToDowload,0]:=Int64(6000000000);
    list[idxDone,0]:=25;
    list[idxSize,1]:=500;
    list[idxSizeToDowload,1]:=300;
    list[idxDone,1]:=50;
    totals:=Default(TTorrentTotals);
    AddTorrentSizes(totals,list,1);
    AssertEquals(150,Round(totals.Done));
    AddTorrentSizes(totals,list,0);
    AssertEquals(Int64(8000000500),Round(totals.Size));
    AssertEquals(Int64(6000000300),Round(totals.Wanted));
    AssertEquals(Int64(1500000150),Round(totals.Done));
    AssertEquals(Int64(4500000150),Round(totals.Remaining));
    list[idxSize,2]:=Null;
    list[idxSizeToDowload,2]:=-1;
    AddTorrentSizes(totals,list,2);
    AssertEquals(-1,Round(totals.Size));
    AssertEquals(-1,Round(totals.Remaining));
  finally
    list.Free;
  end;
end;

procedure TResponsiveness.HiddenMetadata;
var
  source, grid: TVarList;
  visible, dirty: TRowMask;
begin
  source:=NewList;
  grid:=NewList;
  try
    SetLength(visible,1);
    visible[0]:=True;
    source[idxTorrentId,0]:=5;
    source[idxLabelsData,0]:='["x"]';
    source[idxDownSpeedHistory,0]:=VarArrayOf([1,2]);
    source[idxLabels,0]:='x';
    AssertTrue(ProjectTorrents(source,grid,visible,-1,False,dirty)=vcRows);
    AssertTrue(VarIsEmpty(grid[idxLabelsData,0]));
    AssertTrue(VarIsEmpty(grid[idxDownSpeedHistory,0]));
    source[idxDownSpeedHistory,0]:=VarArrayOf([2,3]);
    AssertTrue(ProjectTorrents(source,grid,visible,-1,False,dirty)=vcNone);
    source[idxLabels,0]:='y';
    AssertTrue(ProjectTorrents(source,grid,visible,-1,False,dirty)=vcCells);
    AssertEquals('y',String(grid[idxLabels,0]));
  finally
    grid.Free;
    source.Free;
  end;
end;

initialization
  RegisterTest(TResponsiveness);
end.
