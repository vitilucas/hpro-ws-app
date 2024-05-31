program HProWSApp;

uses
  FastMM5,
  Forms,
  HProLicense,
  uMainApp in 'uMainApp.pas' {FHProWSApplication},
  uUtils in 'uUtils.pas',
  uServer in 'uServer.pas';

{$R *.res}

begin
     if not HProLicense.CheckDevelop then begin
        exit;
     end;
     Application.Initialize;
     Application.MainFormOnTaskbar := True;
     Application.CreateForm(TFHProWSApplication, FHProWSApplication);
  FHProWSApplication.Is64bits := False;
     Application.Run;
end.
