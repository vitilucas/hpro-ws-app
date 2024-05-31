unit uMain;

// Última alteração: 01/08/2023

interface

uses
  Windows,
  Classes,
  SysUtils,
  SvcMgr,
  ExtCtrls,
  Registry,
  uServer;

type
  THProWSService = class(TService)
    Timer: TTimer;
    procedure ServiceCreate(Sender: TObject);
    procedure ServiceStart(Sender: TService; var Started: Boolean);
    procedure ServiceStop(Sender: TService; var Stopped: Boolean);
    procedure TimerTimer(Sender: TObject);
  public
    function GetServiceController: TServiceController; override;
  end;

const
  Frequencia = 60000;

var
  HProWSService: THProWSService;

implementation

uses uUtils;

{$R *.DFM}

procedure SuccessCallBackFunction;
begin
     HProWSService.Timer.Enabled := True;
end;

procedure ErrorCallBackFunction;
begin
     HProWSService.DoStop;
end;

procedure ServiceController(CtrlCode: DWord); stdcall;
begin
     HProWSService.Controller(CtrlCode);
end;

function THProWSService.GetServiceController: TServiceController;
begin
     Result := ServiceController;
end;

procedure THProWSService.ServiceCreate(Sender: TObject);
var Reg: TRegistry;
begin
     IsMultiThread := True;

     Name := GetServerName;
     DisplayName := 'HPro Web Server (' + Name + ')';

     Reg := TRegistry.Create(KEY_READ or KEY_WRITE);
     try
        Reg.RootKey := HKEY_LOCAL_MACHINE;
        if Reg.OpenKey('\SYSTEM\CurrentControlSet\Services\' + Name,False) then begin
           Reg.WriteString('Description', 'HPro Web Server');
           Reg.CloseKey;
        end;
     finally
        Reg.Free;
     end;

     Timer.Interval := Frequencia;
end;

procedure THProWSService.ServiceStart(Sender: TService; var Started: Boolean);
begin
     if ReadIni then begin
        SuccessCallBack := SuccessCallBackFunction;
        ErrorCallback := ErrorCallbackFunction;

        ServerStart;
     end;
end;

procedure THProWSService.ServiceStop(Sender: TService; var Stopped: Boolean);
begin
     ServerStop;
     Timer.Enabled := False;
end;

procedure THProWSService.TimerTimer(Sender: TObject);

   procedure ClearTemporaryFiles(const cDirName: String);
   var S: TSearchRec;
       nRet: Integer;
   begin
        if not SetCurrentDir(cDirName) then begin
           exit;
        end;

        try
           nRet := SysUtils.FindFirst('*.*',faAnyFile,S);
           while nRet = 0 do begin
              if (S.Name = '.') or (S.Name = '..') then begin
                 nRet := FindNext(S);
                 continue;
              end;
              if (faDirectory and S.Attr) = faDirectory then begin
                 ClearTemporaryFiles(S.Name);
              end else begin
                 if (S.Attr and faReadOnly) <> 0 then begin
                    SetFileAttributes(PChar(S.Name),FILE_ATTRIBUTE_NORMAL);
                 end;
                 DeleteFile(S.Name);
              end;
              nRet := SysUtils.FindNext(S);
           end;
        finally
           SysUtils.FindClose(S);
        end;
        SetCurrentDirectory('..');
   end;

var cNow: String;
begin
     cNow := formatdatetime('hhmm',Now);
     if cNow = '0100' then begin
        ClearTemporaryFiles(FTempPath);
     end;
end;

end.
