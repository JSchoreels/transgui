unit FileChanges;

{$mode objfpc}{$H+}{$J-}

interface

uses fpjson;

type
  TFileChange = (fcUnchanged, fcValues, fcStructure);
  TFileEntry = record
    Name: UTF8String;
    Size, Completed: Int64;
    Priority, Wanted: Integer;
  end;

  // Indexed by Transmission's file ID, independent of the current UI sort.
  TFileSnapshot = class
  private
    FEntries: array of TFileEntry;
    FTorrentId: Integer;
    FDirty: Boolean;
  public
    procedure Clear;
    procedure InvalidateValues;
    function Update(Id: Integer; Files, Priorities, Wanted: TJSONArray): TFileChange;
  end;

implementation

procedure TFileSnapshot.Clear;
begin
  FTorrentId:=-1;
  FEntries:=nil;
end;

procedure TFileSnapshot.InvalidateValues;
begin
  FDirty:=True;
end;

function TFileSnapshot.Update(Id: Integer; Files, Priorities, Wanted: TJSONArray): TFileChange;
var
  i: Integer;
  entry: TFileEntry;
begin
  if (Id <> FTorrentId) or (Length(FEntries) <> Files.Count) then
    Result:=fcStructure
  else if FDirty then
    Result:=fcValues
  else
    Result:=fcUnchanged;
  SetLength(FEntries, Files.Count);
  FTorrentId:=-1; // An incomplete or malformed reply cannot become a cache hit.
  for i:=0 to Files.Count-1 do begin
    with Files.Objects[i] do begin
      entry.Name:=Strings['name'];
      entry.Size:=Int64s['length'];
      entry.Completed:=Get('bytesCompleted', Int64(0));
    end;
    entry.Priority:=0;
    entry.Wanted:=-1;
    if (Priorities <> nil) and (Wanted <> nil) then begin
      entry.Priority:=Priorities.Integers[i];
      entry.Wanted:=Wanted.Integers[i];
    end;
    with FEntries[i] do begin
      if Name <> entry.Name then Result:=fcStructure
      else if (Result = fcUnchanged) and
        ((Size <> entry.Size) or (Completed <> entry.Completed) or
         (Priority <> entry.Priority) or (Wanted <> entry.Wanted)) then
        Result:=fcValues;
    end;
    FEntries[i]:=entry;
  end;
  FTorrentId:=Id;
  FDirty:=False;
end;

end.
