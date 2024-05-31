program hprows64;

uses
  FastMM5,
  SvcMgr,
  SysUtils,
  uUtils in 'uUtils.pas',
  uServer in 'uServer.pas',
  uMain in 'uMain.pas' {HProWSService: TService};

{$R *.RES}

begin
     if ParamStr(1) = '/version' then begin
        WriteLn(VERSION);
        exit;
     end;
     if not Application.DelayInitialize or Application.Installing then begin
        Application.Initialize;
     end;
     Application.CreateForm(THProWSService, HProWSService);
     Application.Run;
end.
