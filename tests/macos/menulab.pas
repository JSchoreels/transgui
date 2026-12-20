program MenuLab;
{$mode objfpc}{$H+}
{$modeswitch objectivec2}
{$link lab.o}
uses CocoaAll, MacMenuTracking;

procedure StartObserver(App: Pointer); cdecl; public name '_StartObserver';
begin
  WatchMainMenu(NSApplication(App));
end;

procedure StopObserver; cdecl; public name '_StopObserver';
begin
  StopWatchingMainMenu;
end;

function RunLab(Mode: LongInt): LongInt; cdecl; external name 'RunLab';
begin
  if ParamCount <> 1 then Halt(64);
  if ParamStr(1) = '--headless' then Halt(RunLab(0))
  else if ParamStr(1) = '--visible-menu' then Halt(RunLab(1))
  else Halt(64);
end.
