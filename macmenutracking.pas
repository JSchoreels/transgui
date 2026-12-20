unit MacMenuTracking;

{$mode objfpc}{$H+}
{$modeswitch objectivec2}

interface

uses CocoaAll;

procedure WatchMainMenu(App: NSApplication);
procedure StopWatchingMainMenu;

implementation

type
  TTransguiMenuObserver = objcclass(NSObject)
    App: NSApplication;
    TrackedMenu: NSMenu;
    procedure TrackingBegan(Note: NSNotification); message 'trackingBegan:';
    procedure TrackingEnded(Note: NSNotification); message 'trackingEnded:';
    procedure WillResign(Note: NSNotification); message 'willResign:';
  end;

var
  Observer: TTransguiMenuObserver;

procedure TTransguiMenuObserver.TrackingBegan(Note: NSNotification);
begin
  if Note.object_ = App.mainMenu then
    TrackedMenu := App.mainMenu;
end;

procedure TTransguiMenuObserver.TrackingEnded(Note: NSNotification);
begin
  if Note.object_ = TrackedMenu then
    TrackedMenu := nil;
end;

procedure TTransguiMenuObserver.WillResign(Note: NSNotification);
var
  Menu: NSMenu;
begin
  Menu := TrackedMenu;
  // Cancellation can synchronously post another notification.
  TrackedMenu := nil;
  if (Menu <> nil) and (Menu = App.mainMenu) then
    Menu.cancelTracking;
end;

procedure WatchMainMenu(App: NSApplication);
var
  Center: NSNotificationCenter;
begin
  if (App = nil) or (Observer <> nil) then Exit;
  Observer := TTransguiMenuObserver.alloc.init;
  Observer.App := App;
  Center := NSNotificationCenter.defaultCenter;
  Center.addObserver_selector_name_object(Observer, ObjCSelector('trackingBegan:'),
    NSMenuDidBeginTrackingNotification, nil);
  Center.addObserver_selector_name_object(Observer, ObjCSelector('trackingEnded:'),
    NSMenuDidEndTrackingNotification, nil);
  Center.addObserver_selector_name_object(Observer, ObjCSelector('willResign:'),
    NSApplicationWillResignActiveNotification, App);
end;

procedure StopWatchingMainMenu;
begin
  if Observer = nil then Exit;
  NSNotificationCenter.defaultCenter.removeObserver(Observer);
  Observer.release;
  Observer := nil;
end;

end.
