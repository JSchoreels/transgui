program ViewCheck;

{$mode objfpc}{$H+}{$codepage utf8}

uses
  {$ifdef unix}cthreads, cwstring,{$endif}
  Classes, SysUtils, Variants, LazUTF8, VarList, TorrentView;

var
  source, grid: TVarList;
  paths: TStringList;
  mask, dirty: TRowMask;
  names: TFolderNames;

procedure Expect(const Text: string; Expected: Integer; Filter: Integer = fltAll;
  const Path: string = ''; const Tracker: string = ''; const LabelText: string = '');
var
  i, count: Integer;
begin
  mask:=MatchingRows(source,Filter,Tracker,Path,LabelText,Text,4,6,2,1,3);
  count:=0;
  for i:=0 to High(mask) do if mask[i] then Inc(count);
  Assert(count = Expected, Format('filter returned %d, expected %d',[count,Expected]));
end;

procedure Populate(N: Integer);
var
  i: Integer;
begin
  grid.Clear;
  source.Clear;
  for i:=0 to N-1 do begin
    source[idxTorrentId,i]:=i*7+1;
    source[idxName,i]:=UTF8Decode(UTF8String('Été ')+UTF8String(IntToStr(10000+(397*i) mod N)));
    source[idxPath,i]:=UTF8Decode('/test/'+IntToStr(i mod 5));
    source[idxTracker,i]:='host'+IntToStr(i mod 2);
    source[idxLabels,i]:='label'+IntToStr(i mod 3);
    source[idxDownSpeed,i]:=0;
    source[idxUpSpeed,i]:=i mod 2;
    source[idxStateImg,i]:=imgSeed;
    source[idxStatus,i]:=6;
  end;
end;

procedure TestFiltering;
begin
  Populate(845);
  Expect('éTÉ',845);
  Expect('other',0);
  Expect('',169,fltAll,'/test/0');
  Expect('',422,fltAll,'','host1');
  Expect('été',282,fltAll,'','','label0');
  Expect('',423,fltInactive);
  Expect('',422,fltActive);
  Expect('',845,fltDone);
  Expect('',0,fltDown);
  Expect('',0,fltWaiting);
  Expect('',0,fltError);
  Expect('',0,fltStopped);
  source[idxStatus,0]:=3;
  source[idxStateImg,0]:=imgDownQueue;
  source[idxStatus,1]:=4;
  source[idxStateImg,1]:=imgDownError;
  source[idxStatus,2]:=0;
  source[idxStateImg,2]:=imgStopped;
  Expect('',1,fltWaiting);
  Expect('',1,fltStopped);
  Expect('',1,fltDown);
  Expect('',1,fltError);
  Expect('',842,fltDone);
  Expect('',845);
  WriteLn('PASS local search, Unicode, path, tracker, label, all status filters');
end;

procedure Benchmark(N: Integer; Active: Boolean = False);
const
  Repeats = 31;
var
  i, j, k, row: Integer;
  start, oldTime, newTime: QWord;
  change: TViewChange;
begin
  Populate(N);
  Expect('',N);
  change:=ProjectTorrents(source,grid,mask,idxName,False,dirty);
  Assert(change = vcRows);
  grid.Sort(idxName);
  start:=GetTickCount64;
  for k:=1 to Repeats do begin
    if Active then
      for i:=0 to (N-1) div 10 do source[idxDownSpeed,i*10]:=k;
    grid.Sort(idxTorrentId);
    for i:=0 to N-1 do begin
      if not grid.Find(idxTorrentId,source[idxTorrentId,i],row) then halt(3);
      for j:=idxDeleted to idxLabels do grid[j,row]:=source[j,i];
    end;
    grid.Sort(idxName);
  end;
  oldTime:=GetTickCount64-start;
  start:=GetTickCount64;
  for k:=1 to Repeats do begin
    if Active then
      for i:=0 to (N-1) div 10 do source[idxDownSpeed,i*10]:=k;
    change:=ProjectTorrents(source,grid,mask,idxName,False,dirty);
    if Active then Assert(change = vcCells) else Assert(change = vcNone);
  end;
  newTime:=GetTickCount64-start;
  WriteLn('rows=',N,' changing speeds=',Active,' ms per cycle, reference=',oldTime/Repeats:0:2,
    ' current=',newTime/Repeats:0:2);
end;

procedure BenchmarkFolders;
const
  Repeats = 20;
var
  i, j, k: Integer;
  start, oldTime, newTime: QWord;
  s: string;
begin
  for i:=1 to 845 do paths.Add('/test/subfolder-'+IntToStr(i));
  for i:=0 to paths.Count-1 do source[idxPath,i]:=UTF8Decode(paths[i]);
  start:=GetTickCount64;
  for k:=1 to Repeats do
    for i:=0 to paths.Count-1 do begin
      s:=ExtractFileName(paths[i]);
      for j:=0 to i-1 do
        if ExtractFileName(UTF8Encode(WideString(source[idxPath,j])))=s then halt(4);
    end;
  oldTime:=GetTickCount64-start;
  start:=GetTickCount64;
  for k:=1 to Repeats do begin
    names:=TFolderNames.Create(paths);
    try
      for i:=0 to paths.Count-1 do
        if names.DisplayName(paths[i])<>ExtractFileName(paths[i]) then halt(5);
    finally
      names.Free;
    end;
  end;
  newTime:=GetTickCount64-start;
  WriteLn('845 folder names ms per cycle, reference=',oldTime/Repeats:0:2,
    ' current=',newTime/Repeats:0:2);
end;

begin
  source:=TVarList.Create(26,0);
  grid:=TVarList.Create(26,0);
  source.ExtraColumns:=TorrentsExtraColumns;
  grid.ExtraColumns:=TorrentsExtraColumns;
  paths:=TStringList.Create;
  try
    TestFiltering;
    Benchmark(100);
    Benchmark(845);
    Benchmark(845,True);
    Benchmark(2000);
    BenchmarkFolders;
  finally
    paths.Free;
    grid.Free;
    source.Free;
  end;
end.
