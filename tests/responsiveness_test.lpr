program ResponsivenessTestRunner;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cthreads, cwstring,{$endif}
  Classes, consoletestrunner, ResponsivenessTest;

var
  runner: TTestRunner;
begin
  runner:=TTestRunner.Create(nil);
  try
    runner.Initialize;
    runner.Run;
  finally
    runner.Free;
  end;
end.
