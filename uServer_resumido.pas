unit uServer;

interface

uses SysUtils,
     Classes,
     blcksock,
     winsock;

type

  TServerThread = class(TThread)
  private
    ServerSock: TTCPBlockSocket;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Execute; override;
  end;

  TClientThread = class(TThread)
  private
    ClientSock: TTCPBlockSocket;
  public
    constructor Create(const TempSock: TTCPBlockSocket);
    destructor Destroy; override;
    procedure Execute; override;
  end;

  procedure DefineCertificate(const S: TTCPBlockSocket);
  procedure ServerStart;
  procedure ServerStop;
  
  const TIMEOUT = 2000;

  var FServer: TServerThread;
      FStopped: Boolean;

implementation

uses ssl_openssl3;

///////////////////////////////////////////////////////////////////////////////
//
// GENERIC
//
///////////////////////////////////////////////////////////////////////////////
procedure DefineCertificate(const S: TTCPBlockSocket);
begin
     if (FCertificateFile <> '') and (FCertificateKeyFile <> '') then begin
        // Arquivos PEM
        S.SSL.CertificateFile := FCertificateFile;
        S.SSL.PrivateKeyFile := FCertificateKeyFile;
     end else if (FCertificateFile <> '') and (FCertificatePassword <> '') then begin
        // Arquivo PFX
        S.SSL.PFXfile := FCertificateFile;
        S.SSL.Password := FCertificatePassword;
     end;
     S.SSL.SSLType := LT_TLSv1_3;
end;

///////////////////////////////////////////////////////////////////////////////
//
// SERVER
//
///////////////////////////////////////////////////////////////////////////////

procedure ServerStart;
begin
     FServer := TServerThread.Create;
end;

procedure ServerStop;
begin
     FStopped := True;

     if FServer <> nil then begin
        FServer.Terminate;
        FServer.WaitFor;
     end;
     FreeAndNil(FServer);
end;

constructor TServerThread.Create;
begin
     FSSL := SSLImplementation = TSSLOpenSSL3;

     if FSSL then begin
        if (FCertificateFile <> '') and (FCertificateKeyFile <> '') then begin
           // Arquivos PEM
           FSSL := FileExists(FCertificateFile) and FileExists(FCertificateKeyFile);
        end else if (FCertificateFile <> '') and (FCertificatePassword <> '') then begin
           // Arquivo PFX
           FSSL := FileExists(FCertificateFile);
        end else begin
           FSSL := False;
        end;
     end;

     inherited Create(False);
     ServerSock := TTCPBlockSocket.Create;

     if FSSL then begin
        DefineCertificate(ServerSock);
        if FPort = '80' then begin
           FPort := '443';
        end;
     end;

     FreeOnTerminate := False;
end;

destructor TServerThread.Destroy;
begin
     FreeAndNil(ServerSock);
     inherited;
end;

procedure TServerThread.Execute;
var TempSock: TTCPBlockSocket;
begin
     with ServerSock do begin

        CreateSocket;

        SetLinger(True,1000);

        bind(FBindIP, FPort);

        if LastError <> 0 then begin
           CloseSocket;
           Terminate;
           exit;
        end;

        listen;
        if LastError <> 0 then begin
           CloseSocket;
           Terminate;
           exit;
        end;

        FStopped := False;

        while True do begin

           if FStopped then begin
              break;
           end;

           if CanRead(TIMEOUT) then begin

              TempSock := TTCPBlockSocket.create;
              TempSock.Socket := Accept;
              TempSock.RaiseExcept := True;

              if FSSL then begin
                 DefineCertificate(TempSock);
                 try
                    TempSock.SSLAcceptConnection;
                 except
                    TempSock.CloseSocket;
                    FreeAndNil(TempSock);
                    continue;
                 end;
              end;

              if LastError = 0 then begin
                 TClientThread.Create(TempSock);
              end else begin
                 FreeAndNil(TempSock);
              end;
           end;
        end;

        CloseSocket;
     end;
end;

///////////////////////////////////////////////////////////////////////////////
//
// CLIENT
//
///////////////////////////////////////////////////////////////////////////////

constructor TClientThread.Create(const TempSock: TTCPBlockSocket);
begin
     ClientSock := TempSock;
     FreeOnTerminate := True;
     inherited Create(False);
end;

destructor TClientThread.Destroy;
begin
     ClientSock.CloseSocket;
     FreeAndNil(ClientSock);
     inherited;
end;

procedure TClientThread.Execute;
var cLin: AnsiString;
begin
     try
        cLin := ClientSock.RecvString(TIMEOUT);
     except
        exit;
     end;    
end;

end.
