unit TorrentCommands;

{$mode objfpc}{$H+}{$J-}

interface

uses Variants, fpjson;

// Takes ownership of Args. Only an explicit Null means "all torrents".
// An empty selection never becomes an unscoped request.
function TorrentRequest(const Ids: Variant; const Method: string;
  Args: TJSONObject = nil): TJSONObject;

implementation

function TorrentRequest(const Ids: Variant; const Method: string;
  Args: TJSONObject): TJSONObject;
var
  targets: TJSONArray;
  i, id: Integer;
  req: TJSONObject;
begin
  Result:=nil;
  req:=TJSONObject.Create;
  try
    if Args = nil then Args:=TJSONObject.Create;
    req.Add('arguments', Args);
    req.Add('method', Method);
    if VarIsEmpty(Ids) then exit;
    if VarIsNull(Ids) then begin
      if (Method <> 'torrent-start') and (Method <> 'torrent-stop') then exit;
    end
    else begin
      targets:=TJSONArray.Create;
      Args.Add('ids', targets);
      if VarIsArray(Ids) then begin
        for i:=VarArrayLowBound(Ids, 1) to VarArrayHighBound(Ids, 1) do begin
          id:=Ids[i];
          if id <= 0 then exit;
          targets.Add(id);
        end;
      end else begin
        id:=Ids;
        if id <= 0 then exit;
        targets.Add(id);
      end;
      if targets.Count = 0 then exit;
    end;
    Result:=req;
    req:=nil;
  finally
    req.Free;
  end;
end;

end.
