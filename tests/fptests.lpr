program fptests;

{$mode objfpc}{$H+}

uses
{$IFDEF UNIX}
  cthreads,
{$ENDIF}
  consoletestrunner,
  tlex,
  tparse,
  tobjfpc,
  tfpc,
  tsemafpc,
  tinc,
  tfmt,
  tfmtfpc,
  ttpu,
  tsema,
  tindex,
  ttyperules,
  tstubs,
  ttpuobj,
  tlsp,
  tchain;

var
  App: TTestRunner;

begin
  DefaultFormat := fPlain;
  DefaultRunAllTests := True;
  App := TTestRunner.Create(nil);
  try
    App.Initialize;
    App.Title := 'fpls tests';
    App.Run;
  finally
    App.Free;
  end;
end.
