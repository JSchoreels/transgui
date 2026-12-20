{ macOS only. From the project root: sh tests/macos/run.sh
  Uses the real notification center with a simulated application and menus.
  No window, network connection or TransGUI profile is needed. }
program CheckMenu;
{$mode objfpc}{$H+}
{$modeswitch objectivec2}
uses CocoaAll, MacMenuTracking;
type
  TTestMenu = objcclass(NSObject)
    Calls: Integer;
    procedure cancelTracking; message 'cancelTracking';
  end;
  TTestApp = objcclass(NSObject)
    Menu: TTestMenu;
    function mainMenu: NSMenu; message 'mainMenu';
  end;
var
  App: TTestApp;
  M, Popup: TTestMenu;
  Center: NSNotificationCenter;
  Pool: NSAutoreleasePool;
procedure TTestMenu.cancelTracking;
begin
  Inc(Calls);
  Center.postNotificationName_object(NSMenuDidEndTrackingNotification, Self);
end;
function TTestApp.mainMenu: NSMenu;
begin
  Result := NSMenu(id(Menu));
end;
procedure Verify(Expected: Integer; const LabelText: string);
begin
  if (M.Calls <> Expected) or (Popup.Calls <> 0) then begin
    WriteLn('FAIL ',LabelText,' ',M.Calls,' ',Popup.Calls);
    Halt(1);
  end;
  WriteLn('PASS ',LabelText);
end;
procedure Resign;
begin
  Center.postNotificationName_object(NSApplicationWillResignActiveNotification, App);
end;
begin
  Pool := NSAutoreleasePool.alloc.init;
  Center := NSNotificationCenter.defaultCenter;
  M := TTestMenu.alloc.init;
  Popup := TTestMenu.alloc.init;
  App := TTestApp.alloc.init;
  App.Menu := M;
  WatchMainMenu(NSApplication(id(App)));
  WatchMainMenu(NSApplication(id(App)));
  Resign;
  Verify(0,'idle');
  Center.postNotificationName_object(NSMenuDidBeginTrackingNotification, Popup);
  Resign;
  Verify(0,'popup');
  Center.postNotificationName_object(NSMenuDidBeginTrackingNotification, M);
  Center.postNotificationName_object(NSMenuDidEndTrackingNotification, M);
  Resign;
  Verify(0,'normal menu exit');
  Center.postNotificationName_object(NSMenuDidBeginTrackingNotification, M);
  Center.postNotificationName_object(NSApplicationWillResignActiveNotification, Popup);
  Verify(0,'unrelated sender');
  Center.postNotificationName_object(NSMenuDidEndTrackingNotification, Popup);
  Resign;
  Verify(1,'main menu on deactivation');
  Resign;
  Verify(1,'duplicate deactivation');
  Center.postNotificationName_object(NSMenuDidBeginTrackingNotification, M);
  App.Menu := Popup;
  Resign;
  Verify(1,'replaced menu');
  App.Menu := M;
  StopWatchingMainMenu;
  StopWatchingMainMenu;
  Center.postNotificationName_object(NSMenuDidBeginTrackingNotification, M);
  Resign;
  Verify(1,'observer removed');
  WatchMainMenu(NSApplication(id(App)));
  Center.postNotificationName_object(NSMenuDidBeginTrackingNotification, M);
  Resign;
  Verify(2,'observer reinstalled');
  StopWatchingMainMenu;
  App.release;
  M.release;
  Popup.release;
  Pool.release;
end.
