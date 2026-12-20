unit RpcQueue;

{$mode objfpc}{$H+}{$J-}

interface

uses Classes, SysUtils, fpjson, SyncObjs;

type
  TRefreshTypes = (rtTorrents, rtDetails, rtSession);
  TRefreshType = set of TRefreshTypes;
  TRpcCommand = class;
  TRpcCallback = procedure(Command: TRpcCommand) of object;

  TRpcCommand = class
  public
    Request, Reply: TJSONObject;
    Error: string;
    Callback: TRpcCallback;
    Context: Integer;
    Refresh: TRefreshType;
    Timeout: Integer;
    constructor Create(Payload: TJSONObject; OnDone: TRpcCallback;
      ARefresh: TRefreshType; AContext, ATimeout: Integer);
    destructor Destroy; override;
  end;

  // One consumer (the connection worker). A popped command is owned by the
  // caller until it is handed back via Finish, or freed on cancellation.
  TRpcQueue = class
  private
    FGuard: TCriticalSection;
    FPending, FReady: TList;
    FActive: Boolean;
    function Pop(List: TList): TRpcCommand;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Start;
    procedure Stop;
    function Submit(Command: TRpcCommand): Boolean;
    function Take: TRpcCommand;
    function Finish(Command: TRpcCommand): Boolean;
    function Receive: TRpcCommand;
  end;

implementation

constructor TRpcCommand.Create(Payload: TJSONObject; OnDone: TRpcCallback;
  ARefresh: TRefreshType; AContext, ATimeout: Integer);
begin
  inherited Create;
  Request:=Payload;
  Callback:=OnDone;
  Refresh:=ARefresh;
  Context:=AContext;
  Timeout:=ATimeout;
end;

destructor TRpcCommand.Destroy;
begin
  Request.Free;
  Reply.Free;
  inherited Destroy;
end;

constructor TRpcQueue.Create;
begin
  inherited Create;
  FGuard:=TCriticalSection.Create;
  FPending:=TList.Create;
  FReady:=TList.Create;
end;

destructor TRpcQueue.Destroy;
begin
  Stop;
  FPending.Free;
  FReady.Free;
  FGuard.Free;
  inherited Destroy;
end;

procedure TRpcQueue.Start;
begin
  FGuard.Enter;
  try
    FActive:=True;
  finally
    FGuard.Leave;
  end;
end;

procedure TRpcQueue.Stop;
  procedure Drain(List: TList);
  var i: Integer;
  begin
    for i:=0 to List.Count-1 do TObject(List[i]).Free;
    List.Clear;
  end;
begin
  FGuard.Enter;
  try
    FActive:=False;
    Drain(FPending);
    Drain(FReady);
  finally
    FGuard.Leave;
  end;
end;

function TRpcQueue.Submit(Command: TRpcCommand): Boolean;
begin
  FGuard.Enter;
  try
    Result:=FActive;
    if Result then FPending.Add(Command);
  finally
    FGuard.Leave;
  end;
  if not Result then Command.Free;
end;

function TRpcQueue.Pop(List: TList): TRpcCommand;
begin
  FGuard.Enter;
  try
    if List.Count = 0 then exit(nil);
    Result:=TRpcCommand(List[0]);
    List.Delete(0);
  finally
    FGuard.Leave;
  end;
end;

function TRpcQueue.Take: TRpcCommand;
begin
  Result:=Pop(FPending);
end;

function TRpcQueue.Finish(Command: TRpcCommand): Boolean;
begin
  FGuard.Enter;
  try
    Result:=FActive;
    if Result then begin
      FReady.Add(Command);
    end;
  finally
    FGuard.Leave;
  end;
  if not Result then Command.Free;
end;

function TRpcQueue.Receive: TRpcCommand;
begin
  Result:=Pop(FReady);
end;

end.
