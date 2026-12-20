{ Console driver. Run only through tests/checkrpc.py in a temporary directory.
  Uses the application's compiled RPC unit, without initializing a form. }
program CheckRpc;
{$mode objfpc}{$H+}
uses cthreads, Interfaces, SysUtils, Classes, Main, Utils, Rpc, fpjson, synsock;
{$R ../transgui.res}
type
  TProbe = class
    Writes: integer;
    procedure Monitor(Sender: TObject; Writing: boolean; const Buffer: TMemory; Len: integer);
  end;

procedure TProbe.Monitor(Sender: TObject; Writing: boolean; const Buffer: TMemory; Len: integer);
begin
  if not Writing then exit;
  Inc(Writes);
  if (Writes = 2) and (ParamStr(3) = 'race') then begin
    // Signal only after Synapse's CanRead(0) check.
    WriteLn('ready');
    Flush(Output);
    ReadLn;
  end;
end;

var
  Client: TRpc;
  Probe: TProbe;
  Scenario, Method: string;
  Port: integer;
procedure Call(const Name: string; Stage: integer);
var
  Req, Response: TJSONObject;
  Timeout: integer;
begin
  Req:=TJSONObject.Create;
  try
    Req.Add('method', Name); Req.Add('tag', Stage);
    if (Stage = 2) and (Scenario = 'upload') then
      Req.Add('mock', StringOfChar('x', 4194304));
    Timeout:=-1;
    if (Stage = 2) and (Scenario = 'timeout') then Timeout:=150;
    Response:=Client.SendRequest(Req, (Name <> 'torrent-remove'), Timeout);
    try
      WriteLn(Stage, ' ', Ord(Assigned(Response)), ' ', Ord(Client.Status <> ''),
        ' ', Ord(Pos(sUnknownOutcome, Client.Status) > 0), ' ', Client.Http.Timeout,
        ' ', Ord(Pos('(32)', Client.Status) > 0));
      Flush(Output);
    finally
      Response.Free;
    end;
  finally
    Req.Free;
  end;
end;
begin
  Port:=StrToInt(ParamStr(1));
  if (Port < 1) or (Port > 65535) then Halt(2);
  Method:=ParamStr(2);
  Scenario:=ParamStr(3);
  Main.Ini:=TIniFileUtf8.Create(GetCurrentDir + '/mock.ini');
  Client:=TRpc.Create;
  Probe:=TProbe.Create;
  try
    Client.Http.Sock.OnMonitor:=@Probe.Monitor;
    Client.Url:='http://127.0.0.1:' + IntToStr(Port);
    Call('session-get', 1);
    if Scenario = 'disconnect' then Client.Disconnect;
    Call(Method, 2);
    Call('session-get', 3);
  finally
    Client.Free;
    Probe.Free;
  end;
end.
