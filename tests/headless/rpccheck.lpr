program RpcCheck;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cthreads, cwstring,{$endif}
  Interfaces, Classes, SysUtils, Forms, fpjson, Main, Rpc, RpcQueue, TorrentCommands, Variants;

type
  TTestApplication = class(TApplication);

procedure Pump;
begin
  CheckSynchronize(1);
  TTestApplication(Application).ProcessAsyncCallQueue;
end;

procedure WaitFor(var Actual: Integer; Expected: Integer);
var
  start: QWord;
begin
  start:=GetTickCount64;
  while Actual < Expected do begin
    Pump;
    if GetTickCount64-start > 6000 then
      raise Exception.CreateFmt('Timed out waiting for %d, received %d (%s)',[Expected,Actual,RpcObj.Status]);
  end;
end;

// The mock writes a marker only after receiving the actual HTTP request.
procedure WaitInFlight(const Marker: string);
var
  start: QWord;
begin
  start:=GetTickCount64;
  while not FileExists(Marker) do begin
    Pump;
    if GetTickCount64-start > 6000 then raise Exception.Create('Missing '+Marker);
  end;
end;

procedure Submit(Index: Integer);
var
  req: TJSONObject;
begin
  req:=TorrentRequest(VarArrayOf([7,845]), 'torrent-set',
    TJSONObject.Create(['counter',Index]));
  try
    if not RpcObj.Enqueue(req, [rtTorrents], @MainForm.Completed, Index) then
      raise Exception.Create('command rejected');
    req.Objects['arguments'].Integers['counter']:=-1;
    req.Objects['arguments'].Arrays['ids'].Integers[0]:=99;
  finally
    req.Free;
  end;
end;

procedure SelectFilePage(Id: Integer);
begin
  RpcObj.Lock;
  try
    RpcObj.CurTorrentId:=Id;
    RpcObj.AdvInfo:=aiFiles;
  finally
    RpcObj.Unlock;
  end;
  RpcObj.RequestRefresh([rtDetails]);
end;

var
  start: QWord;
  count, pass: Integer;
begin
  Ini:=TConfig.Create;
  MainForm:=TReceiver.Create(nil);
  RpcObj:=TRpc.Create;
  try
    RpcObj.RefreshInterval:=30/SecsPerDay;
    RpcObj.Url:='http://127.0.0.1:'+IntToStr(StrToInt(ParamStr(1)));
    RpcObj.TorrentFields:='labels,downloadDir';
    RpcObj.Connect;
    WaitFor(MainForm.Lists,1);
    Assert(MainForm.LastPath='/synthetic/a');
    RpcObj.RequestRefresh([rtTorrents]);
    WaitFor(MainForm.Lists,2);
    Assert(MainForm.LastPath='/synthetic/b');
    start:=GetTickCount64;
    Submit(1);
    Submit(2);
    Submit(3);
    Assert(GetTickCount64-start < 150);
    count:=0;
    while GetTickCount64-start < 150 do begin
      Pump;
      Inc(count);
    end;
    Assert((count>5) and (MainForm.Completions=0));
    WaitFor(MainForm.Completions,3);
    Assert(MainForm.Errors=1);
    Assert(MainForm.LastError='synthetic failure');
    WaitFor(MainForm.Lists,3);
    Submit(4);
    Submit(5);
    WaitFor(MainForm.Completions,5);
    Assert(MainForm.Errors=2);
    Assert(MainForm.LastError='busy');
    Assert(RpcObj.Connected);
    SelectFilePage(1);
    WaitInFlight('files-1');
    SelectFilePage(2);
    WaitFor(MainForm.Details,1);
    Assert(MainForm.LastId=2);
    Assert(MainForm.Details=1);
    SelectFilePage(3);
    WaitInFlight('files-3');
    RpcObj.Lock;
    try
      RpcObj.AdvInfo:=aiPeers;
    finally
      RpcObj.Unlock;
    end;
    RpcObj.RequestRefresh([rtDetails]);
    WaitFor(MainForm.Details,2);
    Assert(MainForm.LastId=2); // No file callback for the previous page.
    Assert(MainForm.PeerUpdates=1);
    SelectFilePage(4);
    WaitInFlight('files-4');
    RpcObj.FileDetailsChanged;
    WaitFor(MainForm.Details,3);
    Assert(MainForm.LastId=4);
    Assert(MainForm.Details=3);
    Submit(6);
    Submit(7);
    WaitInFlight('command-6');
    Assert(MainForm.Details=3);
    RpcObj.Disconnect;
    Assert(not RpcObj.Connected);
    for pass:=1 to 3 do begin
      RpcObj.AdvInfo:=aiNone;
      count:=MainForm.Lists;
      RpcObj.Connect;
      WaitFor(MainForm.Lists,count+1);
      Assert(MainForm.Completions=5);
      RpcObj.Disconnect;
    end;
    WriteLn('PASS rpc=',ParamStr(2),' list=',MainForm.Lists,' callbacks=',MainForm.Completions,
      ' errors=',MainForm.Errors,' stale details discarded, reconnect clean');
  finally
    RpcObj.Free;
    MainForm.Free;
    Ini.Free;
  end;
end.
