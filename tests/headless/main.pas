unit Main;

// Test receiver for the real RPC worker. Never touches a form or a profile.
{$mode objfpc}{$H+}

interface

uses Classes, SysUtils, fpjson, Rpc, RpcQueue;

type
  TConfig = class
    function ReadInteger(const Section, Key: string; Default: Integer): Integer;
    procedure WriteInteger(const Section, Key: string; Value: Integer);
  end;

  TReceiver = class(TComponent)
  public
    Lists, Errors, Details, PeerUpdates, LastId, Completions: Integer;
    LastPath, LastError: string;
    procedure FillTorrentsList(List: TJSONArray);
    procedure FillSessionInfo(Data: TJSONObject);
    procedure FillFilesList(Id: Integer; Files, Priorities, Wanted: TJSONArray; const Dir: WideString);
    procedure FillGeneralInfo(Data: TJSONObject);
    procedure FillTrackersList(Data: TJSONObject);
    procedure FillPeersList(Data: TJSONArray);
    function FillStatistics(Data: TJSONObject): Boolean;
    procedure ClearDetailsInfo;
    procedure CheckStatus(Fatal: boolean = True; const Msg: string = '');
    procedure Completed(Command: TRpcCommand);
  end;

var
  MainForm: TReceiver;
  Ini: TConfig;
  RpcObj: TRpc;

implementation

function TConfig.ReadInteger(const Section, Key: string; Default: Integer): Integer;
begin
  Result:=Default;
end;

procedure TConfig.WriteInteger(const Section, Key: string; Value: Integer);
begin
end;

procedure TReceiver.FillTorrentsList(List: TJSONArray);
begin
  Assert(GetCurrentThreadId = MainThreadID);
  Assert(List.Count = 845);
  LastPath:=List.Objects[0].Strings['downloadDir'];
  Inc(Lists);
end;

procedure TReceiver.FillSessionInfo(Data: TJSONObject);
begin
  Assert(Data.Integers['rpc-version'] = StrToInt(ParamStr(2)));
end;

procedure TReceiver.FillFilesList(Id: Integer; Files, Priorities, Wanted: TJSONArray; const Dir: WideString);
begin
  Inc(Details);
  LastId:=Id;
end;

procedure TReceiver.FillGeneralInfo(Data: TJSONObject);
begin
  Inc(Details);
  LastId:=Data.Integers['id'];
end;

procedure TReceiver.FillTrackersList(Data: TJSONObject);
begin
  Inc(Details);
end;

procedure TReceiver.FillPeersList(Data: TJSONArray);
begin
  Inc(PeerUpdates);
  Inc(Details);
end;

function TReceiver.FillStatistics(Data: TJSONObject): Boolean;
begin
  Result:=True;
  Inc(Details);
end;

procedure TReceiver.ClearDetailsInfo;
begin
  LastId:=-1;
end;

procedure TReceiver.CheckStatus(Fatal: boolean; const Msg: string);
begin
  if RpcObj.Status <> '' then raise Exception.Create(RpcObj.Status);
  if Msg = '' then exit;
  Assert(not Fatal);
  Inc(Errors);
  LastError:=Msg;
end;

procedure TReceiver.Completed(Command: TRpcCommand);
begin
  Assert(GetCurrentThreadId = MainThreadID);
  Inc(Completions);
  Assert(Completions = Command.Context);
  if Command.Context = 2 then Assert(Command.Error = 'synthetic failure')
  else if Command.Context = 4 then Assert(Command.Error = 'busy')
  else begin
    Assert(Command.Error = '');
    Assert(Command.Reply.Objects['arguments'].Integers['counter'] = Command.Context);
  end;
end;

end.
