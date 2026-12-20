unit RpcResponse;

{$mode objfpc}{$H+}

interface

uses Classes, JsonParser;

function CreateRpcJsonParser(Body: TMemoryStream; const ContentEncoding: string): TJSONParser;

implementation

uses SysUtils, Math, JsonScanner, PasZLib;

procedure InvalidResponse;
begin
  raise EStreamError.Create('Invalid server response.');
end;

{ RFC 1952 stores lengths and checksums in little-endian order. }
procedure ReadGzipHeader(Source: TMemoryStream);
const
  FHCRC = 2;
  FEXTRA = 4;
  FNAME = 8;
  FCOMMENT = 16;
var
  Header: array[0..9] of Byte;
  Start: Int64;
  ExtraLength: Word;
  Checksum: LongWord;

  procedure SkipString;
  begin
    repeat
    until Source.ReadByte = 0;
  end;

begin
  Start:=Source.Position;
  Source.ReadBuffer(Header, SizeOf(Header));
  if (Header[0] <> $1F) or (Header[1] <> $8B) or (Header[2] <> 8) or
     (Header[3] and $E0 <> 0) then
    InvalidResponse;
  if Header[3] and FEXTRA <> 0 then begin
    ExtraLength:=LEtoN(Source.ReadWord);
    if ExtraLength > Source.Size - Source.Position then
      InvalidResponse;
    Source.Seek(ExtraLength, soCurrent);
  end;
  if Header[3] and FNAME <> 0 then
    SkipString;
  if Header[3] and FCOMMENT <> 0 then
    SkipString;
  if Header[3] and FHCRC <> 0 then begin
    Checksum:=crc32(0, PChar(Source.Memory) + Start, Source.Position - Start);
    if LEtoN(Source.ReadWord) <> (Checksum and $FFFF) then
      InvalidResponse;
  end;
end;

procedure ReadGzipMember(Source, Dest: TMemoryStream);
var
  Z: TZStream;
  Buffer: array[0..16383] of Byte;
  Status, InputCount, OutputCount: Integer;
  Checksum: LongWord;
  Start: Int64;
begin
  ReadGzipHeader(Source);
  Start:=Dest.Position;
  Checksum:=0;
  Z:=Default(TZStream);
  { PasZLib supports raw DEFLATE. Keep the unconsumed bytes for the trailer
    and any subsequent gzip members in the same HTTP response. }
  if inflateInit2(Z, -15) <> Z_OK then
    InvalidResponse;
  try
    repeat
      Z.next_in:=PByte(Source.Memory) + Source.Position;
      InputCount:=Min(Source.Size - Source.Position, SizeOf(Buffer));
      Z.avail_in:=InputCount;
      Z.next_out:=@Buffer[0];
      Z.avail_out:=SizeOf(Buffer);
      Status:=inflate(Z, Z_NO_FLUSH);
      if (Status <> Z_OK) and (Status <> Z_STREAM_END) then
        InvalidResponse;
      Source.Seek(InputCount - Z.avail_in, soCurrent);
      OutputCount:=SizeOf(Buffer) - Z.avail_out;
      Checksum:=crc32(Checksum, @Buffer[0], OutputCount);
      Dest.WriteBuffer(Buffer, OutputCount);
    until Status = Z_STREAM_END;
  finally
    inflateEnd(Z);
  end;
  if (LEtoN(Source.ReadDWord) <> Checksum) or
     (LEtoN(Source.ReadDWord) <> LongWord(Dest.Position - Start)) then
    InvalidResponse;
end;

function CreateRpcJsonParser(Body: TMemoryStream; const ContentEncoding: string): TJSONParser;
var
  Decoded: TMemoryStream;
begin
  if not SameText(Trim(ContentEncoding), 'gzip') then
    Exit(TJSONParser.Create(Body, [joUTF8]));
  Decoded:=TMemoryStream.Create;
  try
    repeat
      ReadGzipMember(Body, Decoded);
    until Body.Position = Body.Size;
    Decoded.Position:=0;
    Result:=TJSONParser.Create(Decoded, [joUTF8]);
  finally
    Decoded.Free;
  end;
end;

end.
