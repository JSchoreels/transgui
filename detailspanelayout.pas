unit DetailsPaneLayout;

{$mode objfpc}{$H+}

interface

uses
  Controls, ExtCtrls;

type
  TDetailsPaneLayout = class
  private
    FHost: TWinControl;
    FList, FDetails, FToolbar, FStatus: TControl;
    FSplitter: TSplitter;
    FPreferredHeight: Integer;
    FOpen, FUpdating: Boolean;
    function DetailsBottom: Integer;
    procedure Apply;
    procedure SplitterMoved(Sender: TObject);
    procedure LayoutChanged(Sender: TObject);
  public
    constructor Create(AList, ADetails, AToolbar, AStatus: TControl;
      ASplitter: TSplitter);
    destructor Destroy; override;
    procedure SetOpen(AOpen: Boolean);
    procedure RestorePosition(ATop: Integer);
  end;

implementation

uses
  Math;

constructor TDetailsPaneLayout.Create(AList, ADetails, AToolbar, AStatus: TControl;
  ASplitter: TSplitter);
begin
  inherited Create;
  FHost:=ADetails.Parent;
  FList:=AList;
  FDetails:=ADetails;
  FToolbar:=AToolbar;
  FStatus:=AStatus;
  FSplitter:=ASplitter;
  FOpen:=FDetails.Visible;
  FPreferredHeight:=FDetails.Height;
  FSplitter.OnMoved:=@SplitterMoved;
  FHost.AddHandlerOnResize(@LayoutChanged);
  FToolbar.AddHandlerOnResize(@LayoutChanged);
  FStatus.AddHandlerOnResize(@LayoutChanged);
  FToolbar.AddHandlerOnVisibleChanged(@LayoutChanged);
  FStatus.AddHandlerOnVisibleChanged(@LayoutChanged);
end;

destructor TDetailsPaneLayout.Destroy;
begin
  FSplitter.OnMoved:=nil;
  FHost.RemoveHandlerOnResize(@LayoutChanged);
  FToolbar.RemoveHandlerOnResize(@LayoutChanged);
  FStatus.RemoveHandlerOnResize(@LayoutChanged);
  FToolbar.RemoveHandlerOnVisibleChanged(@LayoutChanged);
  FStatus.RemoveHandlerOnVisibleChanged(@LayoutChanged);
  inherited Destroy;
end;

function TDetailsPaneLayout.DetailsBottom: Integer;
begin
  Result:=FHost.ClientHeight;
  if FStatus.Visible then
    Dec(Result, FStatus.Height);
end;

procedure TDetailsPaneLayout.SplitterMoved(Sender: TObject);
begin
  if not FUpdating and FSplitter.Visible then
    FPreferredHeight:=FDetails.Height;
end;

procedure TDetailsPaneLayout.LayoutChanged(Sender: TObject);
begin
  if FOpen then Apply;
end;

procedure TDetailsPaneLayout.SetOpen(AOpen: Boolean);
begin
  FOpen:=AOpen;
  Apply;
end;

procedure TDetailsPaneLayout.RestorePosition(ATop: Integer);
begin
  if FUpdating then Exit;
  // The existing INI stores a top coordinate. Never move a hidden splitter,
  // which can select the status bar instead of the details pane.
  if ATop >= 0 then
    FPreferredHeight:=DetailsBottom - FSplitter.Height - ATop;
  Apply;
end;

procedure TDetailsPaneLayout.Apply;
var
  Bottom, MinHeight, MaxHeight, Height: Integer;
  ShowPane: Boolean;
begin
  if FUpdating then Exit;
  Bottom:=DetailsBottom;
  MinHeight:=Max(FSplitter.MinSize, FDetails.Constraints.EffectiveMinHeight);
  MaxHeight:=Bottom - FSplitter.Height -
    Max(FSplitter.MinSize, FList.Constraints.EffectiveMinHeight);
  if FToolbar.Visible then
    Dec(MaxHeight, FToolbar.Height + FToolbar.BorderSpacing.Bottom);

  // Keep the requested height while space is limited. If both minima
  // cannot fit together, show the list alone until space becomes available.
  ShowPane:=FOpen and (MaxHeight >= MinHeight);
  FUpdating:=True;
  FHost.DisableAlign;
  try
    if ShowPane then begin
      Height:=EnsureRange(FPreferredHeight, MinHeight, MaxHeight);
      // LCL sorts alBottom siblings by their current bottom edge. Establish
      // all three edges before a hidden control rejoins that ordering.
      if FStatus.Visible then FStatus.Top:=Bottom;
      FDetails.SetBounds(FDetails.Left, Bottom - Height, FDetails.Width, Height);
      FSplitter.Top:=Bottom - Height - FSplitter.Height;
    end;
    FDetails.Visible:=ShowPane;
    FSplitter.Visible:=ShowPane;
  finally
    try
      FHost.EnableAlign;
    finally
      FUpdating:=False;
    end;
  end;
end;

end.
