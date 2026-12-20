{ From the project root, with an existing units directory:
  fpc -Fu. -FUunits -FEunits -Cr -Co -Ci tests/rpcresponse_test.lpr
  ./units/rpcresponse_test }
program RpcResponseTest;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cwstring,{$endif}
  Classes, SysUtils, FpJson, JsonParser, RpcResponse;

const
  { Independent gzip fixtures generated with Python gzip.compress(..., mtime=0). }
  Plain = '{"value":"ok"}';
  Header = '1f8b0800000000000213';
  Payload = 'ab562a4bcc294d55b252cacf56aa0500a95604fc0e000000';
  { FTEXT, FEXTRA, FNAME, FCOMMENT and FHCRC. }
  Optional = '1f8b081f0000000000000500616201006366696c652e6a736f6e00636f6d6d656e74003a9c';

function Bytes(const Hex: string): RawByteString;
var
  I: Integer;
begin
  SetLength(Result, Length(Hex) div 2);
  for I:=1 to Length(Result) do
    Result[I]:=Chr(StrToInt('$' + Copy(Hex, 2 * I - 1, 2)));
end;

function Parse(const Data: RawByteString; const Encoding: string): string;
var
  Body: TMemoryStream;
  Parser: TJSONParser;
  Json: TJSONData;
begin
  Body:=TMemoryStream.Create;
  try
    if Data <> '' then
      Body.WriteBuffer(Data[1], Length(Data));
    Body.Position:=0;
    Parser:=CreateRpcJsonParser(Body, Encoding);
  finally
    { TRpc releases the shared HTTP document before calling Parse. }
    Body.Free;
  end;
  try
    Json:=Parser.Parse;
    try
      Result:=Json.FindPath('value').AsString;
    finally
      Json.Free;
    end;
  finally
    Parser.Free;
  end;
end;

procedure Check(const Data: RawByteString; const Encoding, Expected: string);
begin
  if Parse(Data, Encoding) <> Expected then
    raise Exception.CreateFmt('Unexpected result for %d bytes (%s)', [Length(Data), Encoding]);
end;

procedure Reject(const Data: RawByteString);
begin
  try
    Parse(Data, 'gzip');
  except
    on E: EStreamError do Exit;
  end;
  raise Exception.CreateFmt('Accepted invalid gzip (%d bytes)', [Length(Data)]);
end;

procedure Corrupt(Data: RawByteString; Index: Integer);
begin
  Data[Index]:=Chr(Ord(Data[Index]) xor $80);
  Reject(Data);
end;

var
  Data: RawByteString;
  I: Integer;
begin
  Check(Plain, '', 'ok');
  Check(Plain, 'identity', 'ok');
  Check(Bytes(Header + Payload), 'gzip', 'ok');
  Check(Bytes(Header + Payload), #9'GZip  ', 'ok');
  Check(Bytes(Header + 'ab562a4bcc294d5502003df6335b08000000' +
              Header + 'b352cacf56aa05003971e30106000000'), 'gzip', 'ok');
  Check(Bytes(Header + 'ab562a4bcc294d55b2523abcf2d99e451fe6cf6850aa0500fdbc85fe15000000'),
        'gzip', #$C3#$A9#$E6#$BC#$A2#$F0#$9F#$98#$80);
  { Exactly one output buffer, then more than two. }
  Check(Bytes(Header + 'edc1310d00201004302f2703370c6cac904f08de91c1d2f664f7b9465a0a' +
              '000000000000000000000000000000f822f7014aedfe5500400000'), 'gzip', StringOfChar('x', 16372));
  Check(Bytes(Header + 'edc1310d00201004302f2703370c6cac904f08deb1c1d0f664f7b9465a0a' +
              '00000000000000000000000000000000000000000000000000000000000000000000f846ee0313f255ceac8c0000'),
        'gzip', StringOfChar('x', 36000));
  Data:=Bytes(Optional + Payload);
  Check(Data, 'gzip', 'ok');
  for I:=0 to Length(Data) - 1 do
    Reject(Copy(Data, 1, I));
  Corrupt(Data, 1);  // magic
  Corrupt(Data, 3);  // compression method
  Corrupt(Data, 4);  // reserved flags
  Corrupt(Data, 12); // extra length
  Corrupt(Data, Length(Optional) div 2); // header CRC
  Corrupt(Data, Length(Data) - 7); // data CRC
  Corrupt(Data, Length(Data)); // original size
  Reject(Bytes(Header + '07')); // reserved DEFLATE block type
  Reject(Data + #1);
  WriteLn('RPC response tests passed');
end.
