program DetailsPaneTest;

{$mode objfpc}{$H+}

uses
  SysUtils, Types, Forms, InterfaceBase, NoGUIInt, NoGUIWSFactory, Controls, ExtCtrls,
  ComCtrls, DetailsPaneLayout;

type
  // NoGUI has no parent window. Drive the normal LCL layout and resize
  // notification explicitly, without creating any native handles.
  THost = class(TPanel)
    procedure Layout;
    procedure ResizeTo(H: Integer; AlignFirst: Boolean);
  end;

  TTestToolbar = class(TPanel)
    procedure ChangeHeight(H: Integer);
  end;

  TTestSplitter = class(TSplitter)
    procedure Drag(Offset: Integer);
  end;

procedure THost.Layout;
var
  R: TRect;
begin
  R:=ClientRect;
  AlignControls(nil, R);
end;

procedure THost.ResizeTo(H: Integer; AlignFirst: Boolean);
begin
  Height:=H;
  if AlignFirst then Layout;
  DoOnResize;
  Layout;
end;

procedure TTestSplitter.Drag(Offset: Integer);
begin
  MoveSplitter(Offset);
  THost(Parent).Layout;
  OnMoved(Self);
end;

procedure TTestToolbar.ChangeHeight(H: Integer);
begin
  Height:=H;
  DoOnResize;
end;

var
  Host: THost;
  List: TPanel;
  Toolbar: TTestToolbar;
  Page: TPageControl;
  Status: TStatusBar;
  Splitter: TTestSplitter;
  Pane: TDetailsPaneLayout;
  Cases: Integer;

procedure Check(Condition: Boolean; const Message: string);
begin
  if not Condition then
    raise Exception.CreateFmt('%s: client=%d list=%d+%d split=%d page=%d+%d status=%d+%d',
      [Message, Host.ClientHeight, List.Top, List.Height, Splitter.Top, Page.Top,
       Page.Height, Status.Top, Status.Height]);
end;

procedure BuildFixture(AutoStatus, WithStatus: Boolean);
begin
  Host:=THost.Create(nil);
  Host.BevelOuter:=bvNone;
  Host.SetBounds(0, 0, 984, 702);
  List:=TPanel.Create(Host);
  List.Parent:=Host;
  List.Align:=alClient;
  List.Constraints.MinHeight:=80;
  Status:=TStatusBar.Create(Host);
  Status.Parent:=Host;
  Status.AutoSize:=AutoStatus;
  Status.SetBounds(0, 679, 984, 23);
  Status.Visible:=WithStatus;
  Page:=TPageControl.Create(Host);
  Page.Parent:=Host;
  Page.Align:=alBottom;
  Page.SetBounds(0, 353, 984, 326);
  Page.Constraints.MinHeight:=50;
  Splitter:=TTestSplitter.Create(Host);
  Splitter.Parent:=Host;
  Splitter.Align:=alBottom;
  Splitter.SetBounds(0, 348, 984, 5);
  Splitter.AutoSnap:=False;
  Splitter.MinSize:=80;
  Splitter.ResizeAnchor:=akBottom;
  Toolbar:=TTestToolbar.Create(Host);
  Toolbar.Parent:=Host;
  Toolbar.Align:=alTop;
  Toolbar.Height:=25;
  Toolbar.BorderSpacing.Bottom:=2;
  Host.Layout;
  Pane:=TDetailsPaneLayout.Create(List, Page, Toolbar, Status, Splitter);
end;

procedure CheckLayout(Preferred: Integer);
var
  Top, Bottom, Expected: Integer;
begin
  Host.Layout;
  Check(Page.Visible and Splitter.Visible, 'pane visibility');
  Check(Splitter.ResizeControl=Page, 'wrong target');
  Check(Splitter.GetOtherResizeControl=List, 'wrong opposite control');
  Top:=0;
  if Toolbar.Visible then Top:=Toolbar.Height + 2;
  Bottom:=Host.ClientHeight;
  if Status.Visible then begin
    Dec(Bottom, Status.Height);
    Check(Status.Top=Bottom, 'status order');
  end;
  Check((List.Top=Top) and (List.Height>=80), 'list space');
  Check(List.BoundsRect.Bottom=Splitter.Top, 'list overlap');
  Check(Splitter.BoundsRect.Bottom=Page.Top, 'splitter order');
  Check(Page.BoundsRect.Bottom=Bottom, 'page order');
  Expected:=Preferred;
  if Expected>Bottom-Top-85 then Expected:=Bottom-Top-85;
  if Expected<80 then Expected:=80;
  Check(Page.Height=Expected, 'unexpected height');
end;

procedure Sweep(AutoStatus, WithStatus, HideFirst, AlignFirst: Boolean);
var
  H, Before: Integer;
begin
  for H:=300 to 900 do begin
    BuildFixture(AutoStatus, WithStatus);
    try
      if HideFirst then Pane.SetOpen(False);
      Host.ResizeTo(H, AlignFirst);
      if HideFirst then Pane.SetOpen(True);
      CheckLayout(326);
      Host.ResizeTo(702, AlignFirst);
      CheckLayout(326);
      Host.ResizeTo(H, AlignFirst);
      Before:=Page.Height;
      Splitter.Drag(40);
      CheckLayout(Before-40);
      Pane.SetOpen(False);
      Host.ResizeTo(702, AlignFirst);
      Check(not Page.Visible and not Splitter.Visible, 'hidden resize');
      Pane.SetOpen(True);
      CheckLayout(Before-40);
      Splitter.Drag(5000);
      CheckLayout(80);
      Splitter.Drag(-5000);
      CheckLayout(5000);
      Inc(Cases);
    finally
      Pane.Free;
      Host.Free;
    end;
  end;
end;

procedure CheckTransitions;
var
  I: Integer;
begin
  BuildFixture(False, True);
  try
    Pane.SetOpen(False);
    Pane.RestorePosition(450);
    Host.Layout;
    Check(not Page.Visible and (Status.Height=23), 'restore while hidden');
    Pane.SetOpen(True);
    CheckLayout(224);
    for I:=1 to 10 do begin
      Pane.SetOpen(False);
      Host.ResizeTo(550, True);
      Pane.SetOpen(True);
      CheckLayout(224);
      Host.ResizeTo(702, False);
      CheckLayout(224);
    end;
    Pane.RestorePosition(0);
    CheckLayout(674);
    Host.ResizeTo(300, True);
    CheckLayout(674);
    Toolbar.ChangeHeight(66);
    CheckLayout(674);
    Toolbar.ChangeHeight(25);
    CheckLayout(674);
    Toolbar.Visible:=False;
    CheckLayout(674);
    Status.Visible:=False;
    CheckLayout(674);
    Toolbar.Visible:=True;
    Status.Visible:=True;
    CheckLayout(674);
    Host.ResizeTo(200, True);
    Check(not Page.Visible and not Splitter.Visible, 'insufficient space');
    Host.ResizeTo(215, True);
    CheckLayout(80);
    Host.ResizeTo(214, False);
    Check(not Page.Visible and not Splitter.Visible, 'one unit short');
    Pane.SetOpen(False);
    Host.ResizeTo(702, True);
    Check(not Page.Visible and not Splitter.Visible, 'keep manual close');
    Pane.SetOpen(True);
    CheckLayout(674);
    Pane.RestorePosition(High(Integer));
    CheckLayout(80);
    Pane.Free;
    Pane:=nil;
    Host.ResizeTo(550, True);
    Check(not Assigned(Splitter.OnMoved), 'event cleanup');
  finally
    Pane.Free;
    Host.Free;
  end;
end;

var
  AutoStatus, WithStatus, HideFirst, AlignFirst: Boolean;
begin
  CreateWidgetset(TNoGUIWidgetSet);
  try
    for AutoStatus:=False to True do
      for WithStatus:=False to True do
        for HideFirst:=False to True do
          for AlignFirst:=False to True do
            Sweep(AutoStatus, WithStatus, HideFirst, AlignFirst);
    CheckTransitions;
    WriteLn('PASS: ', Cases, ' layouts and transition checks');
  finally
    FreeWidgetset;
  end;
end.
