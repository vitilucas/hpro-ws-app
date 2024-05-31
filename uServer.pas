unit uServer;

///////////////////////////////////////////////////////////
//
// Última alteração: 29/05/2024
//
// OpenSSL: https://www.firedaemon.com/get-openssl
//
///////////////////////////////////////////////////////////

interface

uses SysUtils,
     Classes,
     blcksock,
     Generics.Collections,
     Windows,
     winsock,
     SyncObjs,
     DateUtils;

type

  TAuthenticateResult = (arYes,arNo,arLogoff);

  TDLLResponse = record
     nResponseCode: Integer;
     cResponse: AnsiString;
  end;

  TVariable = record
     Variable: String;
     Content: String;
     FileContent: AnsiString;
     FileVariable: Boolean;
  end;

  TCallBack = procedure;
  TDLLStart = function(cAux: AnsiString): TDLLResponse; stdcall;

  TClientThread = class;

  TServerThread = class(TThread)
  private
    FThreadList: TThreadList<TClientThread>;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Execute; override;
  end;

  TClientThread = class(TThread)
  private
    FClientID: AnsiString;
    FClientIP: AnsiString;
    FHost: AnsiString;
    FBody: AnsiString;
    FVars: array of TVariable;
    FContentType: AnsiString;
    FContentLength: Integer;
    FMethod: AnsiString;
    FProtocol: AnsiString;
    FResource: AnsiString;
    FExtension: AnsiString;
    FUpload: Boolean;
    ClientSock: TTCPBlockSocket;
    FLastModified: AnsiString;
    FQueryString: AnsiString;
    Finished: Boolean;
    FResponseCode: Integer;

    function DLLExecute(const cCmd: AnsiString; const cAdd: AnsiString = ''; const cArq: AnsiString = ''): AnsiString;
    function GetContentType: AnsiString;
    function GetVar(cVariable: AnsiString): AnsiString;
    function PrepareRequest(bDLL: Boolean): Boolean;

    procedure HandleDLL;
    procedure HandleLog;
    procedure HandleRequest;
    procedure HandleRedirect;
    procedure PrepareVars;
    procedure ResponseHeader(nRet: Integer; cHeader: AnsiString = '');
    procedure ResponseFile(const cHeader: AnsiString = '');
    procedure ResponseText(const cRet: AnsiString);
    procedure SetVar(cVar: AnsiString; cVal: AnsiString; const cFile: AnsiString = ''; bFile: Boolean = False);
  public
    constructor Create(HSock: TSocket);
    destructor Destroy; override;
    procedure Execute; override;
  end;

  procedure DLLLoad;
  procedure DLLUnload;
  procedure ServerStart;
  procedure ServerStop;
  
  const TIMEOUT = 60000;

  var SuccessCallBack: TCallback;
      ErrorCallBack: TCallBack;
      FServer: TServerThread;
      DLLHandle: THandle;
      DLLStartPointer: Pointer;
      DLLStart: TDLLStart;

implementation

uses ssl_openssl3,
     ssl_openssl3_lib,
     uUtils;

///////////////////////////////////////////////////////////////////////////////
//
// DLL
//
///////////////////////////////////////////////////////////////////////////////

procedure DLLLoad;
var cAux: String;
begin
     if DLLHandle <> 0 then begin
        // DLL já está carregada
        exit;
     end;

     cAux := FDLLPath + FDLLName;

     if not FileExists(cAux) then begin
        exit;
     end;

     DLLHandle := LoadLibrary(PWideChar(cAux));
     if DLLHandle = 0 then begin
        raise Exception.Create('DLL: Erro durante a carga do arquivo "' + cAux + '"');
     end;

     DLLStartPointer := GetProcAddress(DLLHandle,'DLLStart');
     if DLLStartPointer = nil then begin
        raise Exception.Create('DLL: Função DLLStart não encontrada em "' + cAux + '"');
     end;

     // Funções obrigatórias na DLL
     DLLStart := TDLLStart(DLLStartPointer);
end;

procedure DLLUnload;
begin
     if DLLHandle <> 0 then begin
        FreeLibrary(DLLHandle);
        DLLHandle := 0;
     end;
end;

///////////////////////////////////////////////////////////////////////////////
//
// SERVER
//
///////////////////////////////////////////////////////////////////////////////

procedure ServerStart;
begin
     DLLLoad;

     FLock := TCriticalSection.Create;
     FServer := TServerThread.Create;
end;

procedure ServerStop;
begin
     if FServer <> nil then begin
        FServer.Terminate;
        FServer.WaitFor;
     end;
     FreeAndNil(FServer);
     FreeAndNil(FLock);

     DLLUnload;
end;

constructor TServerThread.Create;
begin
     inherited Create(False);
     FreeOnTerminate := False;
     FThreadList := TThreadList<TClientThread>.Create;
end;

destructor TServerThread.Destroy;
var nT: Integer;
    xL: TList<TClientThread>;
begin
     xL := FThreadList.LockList;
     try
        for nT := 0 to xL.Count-1 do begin
           xL[nT].Terminate;
           xL[nT].ClientSock.CloseSocket;
           xL[nT].Free;
        end;
     finally
        FThreadList.UnlockList;
     end;
     FreeAndNil(FThreadList);
     inherited Destroy;
end;

procedure TServerThread.Execute;
var ServerSock: TTCPBlockSocket;
    ClientThread: TClientThread;
    nT: Integer;
    xL: TList<TClientThread>;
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
        if FSSL then begin
           if FPort = '80' then begin
              FPort := '443';
           end;
        end else begin
           DestroySSLInterface;
           SSLImplementation := TSSLNone;
        end;
     end;

     ServerSock := TTCPBlockSocket.Create;
     try
        with ServerSock do begin

           CreateSocket;
           SetLinger(True,10000);
           bind(FBindIP, FPort);

           if LastError <> 0 then begin
              Terminate;
              if Assigned(ErrorCallBack) then begin
                 ErrorCallBack;
              end;
              exit;
           end;

           if Assigned(SuccessCallBack) then begin
              Synchronize(SuccessCallBack);
           end;

           listen;
           if LastError <> 0 then begin
              Terminate;
              if Assigned(ErrorCallBack) then begin
                 ErrorCallBack;
              end;
              exit;
           end;

           while not Terminated do begin
              if CanRead(250) then begin
                 if LastError = 0 then begin
                    ClientThread := TClientThread.Create(Accept);
                    FThreadList.Add(ClientThread);
                    ClientThread.Start;
                 end else begin
                    AddLog('LastError (001): ' + IntToStr(LastError) + ' - ' + LastErrorDesc);
                 end;
              end;

              nT := 0;
              xL := FThreadList.LockList;
              try
                 while nT < xL.Count do begin
                    if xL[nT].Finished then begin
                       xL[nT].ClientSock.CloseSocket;
                       xL[nT].Free;
                       xL.Delete(nT);
                       continue;
                    end;
                    nT := nT + 1;
                 end;
              finally
                 FThreadList.UnlockList;
              end;
           end;
        end;
     finally
        ServerSock.CloseSocket;
        FreeAndNil(ServerSock);
     end;
end;

///////////////////////////////////////////////////////////////////////////////
//
// CLIENT
//
///////////////////////////////////////////////////////////////////////////////

constructor TClientThread.Create(HSock: TSocket);
begin
     ClientSock := TTCPBlockSocket.Create;
     ClientSock.Socket := HSock;

     Finished := False;
     FreeOnTerminate := False;
     inherited Create(True);
end;

destructor TClientThread.Destroy;
begin
     ClientSock.CloseSocket;
     FreeAndNil(ClientSock);
     inherited Destroy;
end;

procedure TClientThread.Execute;
var bDLL: Boolean;
    bRed: Boolean;
    cLin: AnsiString;
    cVar: AnsiString;
    cVal: AnsiString;
    xUpl: TStringStream;
    nI: Integer;
begin
     Finished := False;

     try
        if FSSL then begin
           if (FCertificateFile <> '') and (FCertificateKeyFile <> '') then begin
              // Arquivos PEM
              ClientSock.SSL.CertificateFile := FCertificateFile;
              ClientSock.SSL.PrivateKeyFile := FCertificateKeyFile;
           end else if (FCertificateFile <> '') and (FCertificatePassword <> '') then begin
              // Arquivo PFX
              ClientSock.SSL.PFXfile := FCertificateFile;
              ClientSock.SSL.Password := FCertificatePassword;
           end;
           ClientSock.SSL.SSLType := LT_TLSv1_2;

           try
              if (not ClientSock.SSLAcceptConnection) or (ClientSock.SSL.LastError <> 0) then begin
                 exit;
              end;
           except
              exit;
           end;
        end;

        if ClientSock.LastError <> 0 then begin
           AddLog('LastError (006): ' + IntToStr(ClientSock.LastError) + ' - ' + ClientSock.LastErrorDesc);
           exit;
        end;

        cLin := ClientSock.RecvString(TIMEOUT);

        try
           if ClientSock.LastError <> 0 then begin
              // AddLog('LastError (002): ' + IntToStr(ClientSock.LastError) + ' - ' + ClientSock.LastErrorDesc);
              exit;
           end;
        except
           on E: Exception do begin
              AddLog('Erro desconhecido: ' + E.Message);
           end;
        end;

        if cLin = '' then begin
           exit;
        end;

        FClientIP := ClientSock.GetRemoteSinIP;
        FMethod := Parse(cLin,' ');
        FResource := Parse(cLin,' ');
        FResource := Copy(FResource,2);

        if FSSL then begin
           FProtocol := 'https://';
        end else begin
           FProtocol := 'http://';
        end;

        FContentType := '';
        FContentLength := 0;
        FLastModified := '';
        FQueryString := '';
        FHost := '';
        FBody := '';

        while True do begin
           cLin := ClientSock.RecvString(TIMEOUT);
           if ClientSock.LastError <> 0 then begin
              // AddLog('LastError (003): ' + IntToStr(ClientSock.LastError) + ' - ' + ClientSock.LastErrorDesc);
              exit;
           end;
           if cLin = '' then begin
              break;
           end;

           cVar := Parse(cLin,' ');
           cVar := UpperCase(cVar);
           cVal := cLin;
           if cVar = 'CONTENT-LENGTH:' then begin
              FContentLength := StrToIntDef(cVal,0);
           end else if cVar = 'CONTENT-TYPE:' then begin
              FContentType := cVal;
           end else if cVar = 'HOST:' then begin
              FHost := cVal;
           end else if cVar = 'IF-MODIFIED-SINCE:' then begin
              if Pos(';',cVal) > 0 then begin
                 cVal := Copy(cVal,1,Pos(';',cVal)-1);
              end;
              FLastModified := cVal;
           end;
        end;

        if FContentLength > 0 then begin
           try
              xUpl := TStringStream.Create('');
              ClientSock.RecvStreamSize(xUpl,TIMEOUT,FContentLength);
              FBody := xUpl.DataString;
           finally
              FreeAndNil(xUpl);
           end;
        end;

        bDLL := (FResource <> '') and (FResource[1] = '$');

        for nI := 0 to High(FWebService) do begin
           if UpperCase(FWebService[nI]) = UpperCase(FResource) then begin
              bDLL := True;
              break;
           end;
        end;

        if FDomain <> '' then begin
           if Pos(UpperCase(FDomain),UpperCase(FHost)) = 0 then begin
              ResponseHeader(404);
              exit;
           end;
        end;

        bRed := FRedirect <> '';
        if FSSL and bRed then begin
           if Pos('.well-known\acme-challenge',FResource) > 0 then begin
              bRed := False;
           end;
        end;

        try
           if FResource = '$log' then begin
              HandleLog;
           end else if bRed then begin
              HandleRedirect;
           end else if bDLL then begin
              HandleDLL;
           end else begin
              HandleRequest;
           end;
        except
           on E: Exception do begin
              AddLog('Erro: ' + E.Message);
           end;
        end;
     finally
        Finished := True;
     end;
end;

// ResponseHeader
/////////////////
procedure TClientThread.ResponseHeader(nRet: Integer; cHeader: AnsiString = '');
var cHea: AnsiString;
begin
     (*
     200 OK
     301 Moved Permanently
     304 Not modified
     403 Forbidden
     404 Not found
     413 Payload Too Large
     *)

     if IsContido(IntToStr(nRet),['301','304','403','404','413']) then begin
        FContentType := 'text/html';
        FLastModified := '';
     end;

     cHea := '';
     cHea := cHea + 'HTTP/1.1 ' + IntToStr(nRet) + #13#10;
     if FContentType <> '' then begin
        cHea := cHea + 'Content-Type: ' + FContentType + #13#10;
     end;
     if FContentLength > 0 then begin
        cHea := cHea + 'Content-Length: ' + IntToStr(FContentLength) + #13#10;
     end;
     cHea := cHea + 'Access-Control-Allow-Origin: *' + #13#10;
     if FLastModified <> '' then begin
        cHea := cHea + 'Last-modified: ' + FLastModified + #13#10;
     end;
     while cHeader <> '' do begin
        cHea := cHea + Parse(cHeader) + #13#10;
     end;

     if FSSL then begin
        cHea := cHea + 'Strict-Transport-Security: max-age=63072000; includeSubDomains; preload' + #13#10;
     end;

     if nRet = 301 then begin
        cHea := cHea + 'Cache-control: public, no-cache, no-store, must-revalidate' + #13#10;
     end else begin
        cHea := cHea + 'Cache-control: public, no-cache, must-revalidate' + #13#10;
     end;
     cHea := cHea + 'Connection: close' + #13#10;
     cHea := cHea + #13#10;

     // Envia o HEADER
     ClientSock.SendString(cHea);
end;

// ResponseFile
///////////////
procedure TClientThread.ResponseFile(const cHeader: AnsiString = '');
var F: TFileStream;
begin
     F := TFileStream.Create(FResource,fmOpenRead + fmShareDenyNone);
     try
        FContentLength := F.Seek(0,2);
        F.Seek(0,0);

        // Envia o HEADER
        ResponseHeader(200,cHeader);

        // Envia o BODY
        if FMethod <> 'HEAD' then begin
           ClientSock.SendStreamRaw(F);
        end;
     finally
        FreeAndNil(F);
     end;
end;

// ResponseText
///////////////
procedure TClientThread.ResponseText(const cRet: AnsiString);
begin
     // Envia o HEADER
     FContentLength := Length(cRet);

     ResponseHeader(FResponseCode);

     // Enviar o BODY
     ClientSock.SendString(cRet);
end;

function TClientThread.PrepareRequest(bDLL: Boolean): Boolean;
var cAux: AnsiString;
    cVal: AnsiString;
    cVar: AnsiString;
    nPos: Integer;
begin
     if FResource = '' then begin
        FResource := 'index.htm';
     end;

     nPos := Pos('?',FResource);

     if nPos > 0 then begin
        FQueryString := Copy(FResource,nPos+1,Length(FResource));
        FResource := Copy(FResource,1,nPos-1);
        cAux := FQueryString;
        while cAux <> '' do begin
           cVal := Parse(cAux,'&');
           cVar := Parse(cVal,'=');
           cVal := WebUnescape(cVal);
           SetVar(cVar,cVal);
        end;
     end;

     if bDLL then begin
        Result := True;
        exit;
     end;

     Result := False;

     // Mecanismo de segurança
     if Pos('\\',FResource) > 0 then begin
        ResponseHeader(404);
        exit;
     end else if Pos(':',FResource) > 0 then begin
        ResponseHeader(404);
        exit;
     end else if Pos('..',FResource) > 0 then begin
        ResponseHeader(404);
        exit;
     end;

     FResource := WebUnescape(FResource);
     FResource := strtran(FResource,'/','\');

     // Prepara o caminho completo do recurso
     FResource := FBasePath + FResource;

     // Extensão do arquivo
     FExtension := ExtractFileExt(FResource);
     FExtension := UpperCase(FExtension);

     if FExtension = '' then begin
        if DirectoryExists(FResource) then begin
           // Se não houver extensão e existir pasta redireciona
           FResource := strtran(FResource,FBasePath,'');
           ResponseHeader(301,'Location: ' + FProtocol + AddBS(FHost,True) + AddBS(FResource,True) + 'index.htm');
           exit;
        end else if not FileExists(FResource) then begin
           FResource := FResource + '.htm';
           FExtension := '.HTM';
        end;
     end;

     Result := True;
end;

// PrepareVars
//////////////
procedure TClientThread.PrepareVars;
var cVar: AnsiString;
    cVal: AnsiString;
    cTmp: AnsiString;
    nAux: Integer;
begin
     SetLength(FVars,0);

     for nAux := 1 to 2 do begin

        if nAux = 1 then begin
           // Lê QueryString
           cTmp := FQueryString;
        end else begin
           // Lê Body
           cTmp := FBody;
        end;

        while cTmp <> '' do begin
           cVal := Parse(cTmp,'&');
           cVar := Parse(cVal,'=');
           if nAux = 1 then begin
              cVal := WebUnescape(cVal);
           end else if Pos('multipart',FContentType) = 0 then begin
              cVal := WebUnescape(cVal,True);
           end;
           SetVar(cVar,cVal);
        end;
     end;
end;

// SetVar
/////////
procedure TClientThread.SetVar(cVar: AnsiString; cVal: AnsiString; const cFile: AnsiString = ''; bFile: Boolean = False);
var nI: Integer;
    nK: Integer;
begin
     cVar := UpperCase(cVar);
     nK := -1;
     for nI := 0 to High(FVars) do begin
        if FVars[nI].Variable = cVar then begin
           nK := nI;
           break;
        end;
     end;
     if nK = -1 then begin
        SetLength(FVars,Length(FVars)+1);
        nK := High(FVars);
     end;

     if (Pos(#10,cVal) > 0) and (Pos(#13#10,cVal) = 0) then begin
        cVal := strtran(cVal,#10,#13#10);
     end;

     FVars[nK].Variable := cVar;
     FVars[nK].Content := cVal;
     FVars[nK].FileContent := cFile;
     FVars[nK].FileVariable := bFile;

     if cVar = 'clientID' then begin
        FClientID := cVal;
     end;
end;

// GetVar
/////////
function TClientThread.GetVar(cVariable: AnsiString): AnsiString;
var nI: Integer;
begin
     cVariable := UpperCase(cVariable);
     Result := '';

     for nI := 0 to High(FVars) do begin
        if cVariable = FVars[nI].Variable then begin
           Result := FVars[nI].Content;
           break;
        end;
     end;
end;

// GetContentType
/////////////////
function TClientThread.GetContentType: AnsiString;
var bAux: Boolean;
begin
     bAux := True;

     if FExtension = '.BMP' then begin
        Result := 'image/bmp';
     end else if FExtension = '.CSS' then begin
        Result := 'text/css';
     end else if FExtension = '.DOC' then begin
        Result := 'application/msword';
     end else if FExtension = '.DOCX' then begin
        Result := 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
     end else if FExtension = '.GIF' then begin
        Result := '';
     end else if isContido(FExtension,['.HTM','.HTML']) then begin
        Result := 'text/html';
     end else if FExtension = '.ICO' then begin
        Result := 'image/x-icon';
        bAux := False;
     end else if FExtension = '.JS' then begin
        Result := 'text/javascript';
     end else if FExtension = '.PNG' then begin
        Result := 'image/png';
        bAux := False;
     end else if FExtension = '.PNG' then begin
        Result := 'image/png';
        bAux := False;
     end else if IsContido(FExtension,['.JPG','.JPEG']) then begin
        Result := 'image/jpeg';
        bAux := False;
     end else if FExtension = '.PDF' then begin
        Result := 'application/pdf';
        bAux := False;
     end else if FExtension = '.ODS' then begin
        Result := 'application/octet-stream';
        bAux := False;
     end else if FExtension = '.WEBP' then begin
        Result := 'image/webp';
     end else if FExtension = '.XLS' then begin
        Result := 'application/excel';
     end else if FExtension = '.XLSX' then begin
        Result := 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
     end else begin
        Result := '';
     end;

     if bAux then begin
        if FEncoding = 'UTF8' then begin
           Result := Result + ';charset=utf-8';
        end;
     end;
end;

// DLLExecute
/////////////
function TClientThread.DLLExecute(const cCmd: AnsiString; const cAdd: AnsiString = ''; const cArq: AnsiString = ''): AnsiString;

   function Parameters: AnsiString;
   var nI: Integer;
       nJ: Integer;
       cAne: AnsiString;
       S: TStringStream;
   begin
        // Encoding
        Result := Result + FEncoding + #8;

        // Pasta de configuração do banco de dados
        Result := Result + FDatabaseConfig + #8;

        // Pasta de arquivos temporários
        Result := Result + FTempPath + #8;

        // Pasta base do servidor
        Result := Result + FBasePath + #8;

        // Comando
        Result := Result + cCmd + #8;

        // Endereço origem
        Result := Result + FClientIP + '|' + FHost + #8;

        // Dados adicionais
        Result := Result + cAdd + #8;

        if FUpload then begin
           FLock.Acquire;
        end;

        try
           // Envia a quantidade de variáveis
           Result := Result + IntToStr(Length(FVars)) + #8 ;

           // Envia as variáveis e seus conteúdos
           for nI := 0 to High(FVars) do begin
              if FVars[nI].FileVariable then begin
                 nJ := 1;
                 while True do begin
                    cAne := FTempPath + 'anexo_' + IntToStr(nJ) + '.tmp';
                    if not FileExists(cAne) then begin
                       S := TStringStream.Create('');
                       try
                          S.WriteString(FVars[nI].FileContent);
                          S.SaveToFile(cAne);
                       finally
                          FreeAndNil(S);
                       end;
                       FVars[nI].FileContent := cAne;
                       break;
                    end;
                    nJ := nJ + 1;
                 end;
              end;
              Result := Result + FVars[nI].Variable + #8;
              Result := Result + FVars[nI].Content + #8;
              Result := Result + FVars[nI].FileContent + #8;
           end;
        finally
           if FUpload then begin
              FLock.Release;
           end;
        end;

        // Nome do arquivo
        Result := Result + ExtractFileName(cArq);
   end;

var P: TDLLResponse;
begin
     P := DLLStart(Parameters);
     try
        FResponseCode := P.nResponseCode;
        Result := P.cResponse;
     finally
        SetLength(P.cResponse,0);
     end;

     if cCmd <> '' then begin
        if FEncoding = 'UTF8' then begin
           Result := AnsiToUtf8(Result);
        end;
     end;
end;

///////////////////////////////////////////////////////////////////////////////
//
// REQUEST
//
///////////////////////////////////////////////////////////////////////////////

procedure TClientThread.HandleRequest;

   function ReadHtml(const cFile: String): AnsiString;
   var S: TStringStream;
   begin
        S := TStringStream.Create('');
        try
           S.LoadFromFile(cFile);
           Result := S.DataString;
        finally
           FreeAndNil(S);
        end;
   end;

   function HandleAuthenticate: TAuthenticateResult;
   var cArq: AnsiString;
       cAux: AnsiString;
       cCli: AnsiString;
       cIde: AnsiString;
       dCli: TDateTime;
       dNow: TDateTime;
   begin
        Result := arNo;

        cArq := ExtractFileName(FResource);

        if IsContido(UpperCase(cArq),['INDEX.HTM',
                                      'INDEX.HTML',
                                      'MAINHEADER.HTM',
                                      'MAINMENU.HTM',
                                      'MAINMENUNFE.HTM',
                                      'MAINWORK.HTM',
                                      'MAINUSERSPASSWORD.HTM',
                                      'MAINLOGOFF.HTM']) then begin
           // Exceções para a regra de autenticação de usuário
           Result := arYes;
           exit;
        end;

        if cArq[1] = '$' then begin
           Parse(cArq,'$');
           cCli := Parse(cArq,'$');
           cCli := UnProtectString(cCli,False);
           dCli := StrToDateTime(cCli);
           dNow := StrToDateTime(formatdatetime('dd/mm/yyyy - hh:mm:ss',Now));
           if MinutesBetween(dCli,dNow) > 10 then begin
              exit;
           end;
        end;

        PrepareVars;

        // Verifica se a autenticação é válida ou não
        cAux := GetVar('auth');
        if cAux <> '' then begin
           // Autenticação sob demanda (será validada no backend)
           cAux := 'OK';
        end else begin
           // Autenticação padrão com token
           cAux := GetVar('token');
           cIde := GetVar('clientID');
           if trim(cAux) = '' then begin
              exit;
           end;
           cAux := DLLExecute('$loginvalidate','token=' + cAux + '&clientID=' + cIde);
        end;

        if cAux = 'OK' then begin
           Result := arYes;
        end else begin
           Result := arLogoff;
        end;
   end;

var nPos: Integer;
    cMod: AnsiString;
    cAdd: AnsiString;
    cAux: AnsiString;
    cRet: AnsiString;
    bAut: Boolean;
    xAut: TAuthenticateResult;
begin
     if not PrepareRequest(False) then begin
        exit;
     end;

     if FAuth then begin
        bAut := True;
        if LowerCase(ExtractFilePath(FResource)) = LowerCase(FTempPath) then begin
           // Arquivo na pasta temporária não precisa de autenticação
           bAut := False;
        end else if Copy(FResource,1,1) = '_' then begin
           // Arquivo iniciando com _ (underline) não precisa de autenticação
           bAut := False;
        end;
     end else begin
        bAut := False;
     end;

     FContentType := GetContentType;

     if not FileExists(FResource) then begin
        ResponseHeader(404);
        exit;
     end;

     if FileForbidden(FResource) then begin
        ResponseHeader(404);
        exit;
     end;

     cMod := GetLastModified(FResource);

     if not IsContido(FExtension,['.HTM','.HTML']) then begin
        if cMod = FLastModified then begin
           // O arquivo NÃO foi modificado desde o último envio para o cliente
           ResponseHeader(304);
           exit;
        end;
        FLastModified := cMod;
        ResponseFile;
        exit;
     end;

     if bAut then begin
        xAut := HandleAuthenticate;

        if xAut = arLogoff then begin
           ResponseHeader(301,'Location: mainlogoff.htm');
           exit;
        end else if xAut = arNo then begin
           ResponseHeader(404);
           exit;
        end;
     end;

     cRet := ReadHtml(FResource);
     cAdd := '';

     if Length(FVars) > 0 then begin

        cAdd := DLLExecute('','',FResource);

        nPos := Pos('@theme:',cAdd);
        if nPos > 0 then begin
           cAux := Copy(cAdd,nPos,Length(cAdd));
           cAdd := Copy(cAdd,1,nPos-1);
           nPos := Pos(':',cAux);
           cAux := Copy(cAux,nPos+1,Length(cAux));
           if cAux = 'Padrão' then begin
              cAux := 'default';
           end;
           cRet := strtran(cRet,'hpro.css','hpro_' + LowerCase(cAux) + '.css');
        end;

        if cAdd <> '' then begin
           if FEncoding = 'UTF8' then begin
              cAdd := AnsiToUtf8(cAdd);
           end;

           if Copy(cAdd,1,3) = 'NOK' then begin
              cRet := ReadHtml(ExtractFilePath(FResource) + 'mainErro.htm');
              cAdd := Copy(cAdd,4);
              cAdd := strtran(cAdd,'<pre>','',True);
              cAdd := strtran(cAdd,'</pre>','',True);
              cAdd := 'erro.text(''' + cAdd + ''')';
           end;

           nPos := Pos('</script></html>',cRet);
           if nPos = 0 then begin
              nPos := Pos('</html>',cRet);
              cAdd := '<script>' + #13#10 + cAdd + #13#10 + '</script>' + #13#10;
           end;
           cRet := Copy(cRet,1,nPos-1) + cAdd + Copy(cRet,nPos,Length(cRet));
        end;
     end;

     FLastModified := cMod;

     ResponseText(cRet);
end;

///////////////////////////////////////////////////////////////////////////////
//
// DLL
//
///////////////////////////////////////////////////////////////////////////////

procedure TClientThread.HandleDll;

   function AnaliseRequest: Integer;
   var cReq: AnsiString;
       cAux: AnsiString;
       cDel: AnsiString;
       cVar: AnsiString;
       cVal: AnsiString;
       cCon: AnsiString;

      function Extrair(cRef: AnsiString): AnsiString;
      var nIni: Integer;
      begin
           cRef := cRef + '="';
           nIni := Pos(cRef,cVal);
           cVal := Copy(cVal,nIni + Length(cRef));
           Result := Parse(cVal,'"');
      end;

   begin
        Result := 0;

        SetLength(FVars,0);

        if Pos('multipart',FContentType) = 0 then begin
           PrepareVars;
           exit;
        end;

        cReq := FBody;
        FBody := '';

        // Decompõe o multipart
        if Copy(cReq,1,2) = #13#10 then begin
           cReq := Copy(cReq,3);
        end;

        // Delimitador
        cDel := Parse(cReq,#13#10);
        cDel := cDel + #13#10;

        // Extrai as partes do MultiForm (arquivos e/ou variáveis)
        while Length(cReq) > 4 do begin
           cAux := Parse(cReq,cDel);
           cVal := Parse(cAux,#13#10#13#10);

           if Pos('FILENAME=',AnsiUpperCase(cVal)) = 0 then begin
              // Variável
              cVar := Extrair('name');
              cVal := Parse(cAux,#13#10);
              cVal := WebUnescape(cVal);
              SetVar(cVar,cVal);
           end else begin
              // Arquivo
              FUpload := True;

              cVar := Extrair('name');
              cVal := Extrair('filename');
              cVal := Utf8ToAnsi(cVal);
              if FUploadBlockExtension <> '' then begin
                 cCon := FUploadBlockExtension;
                 while cCon <> '' do begin
                    if UpperCase('.' + Parse(cCon)) = UpperCase(ExtractFileExt(cVal)) then begin
                       Result := 403; // Proibido
                       exit;
                    end;
                 end;
              end;
              cCon := Parse(cAux,cDel);
              if Length(cCon) > (1024 * 1024 * FUploadMaxSize) then begin
                 Result := 413; // Payload too large
                 exit;
              end;
              SetLength(cCon,Length(cCon)-2);
              cVal := WebUnescape(cVal);
              SetVar(cVar,cVal,cCon,True);
           end;
        end;
   end;

var nRet: Integer;
    cRet: AnsiString;
    cExt: AnsiString;
begin
     if DLLHandle = 0 then begin
        raise Exception.Create('DLL não foi carregada corretamente');
     end;

     FUpload := False;

     if FContentLength > 0 then begin
        nRet := AnaliseRequest;
        if nRet > 0 then begin
           ResponseHeader(nRet);
           exit;
        end;
     end;

     PrepareRequest(True);

     cRet := FResource;
     if FQueryString <> '' then begin
        cRet := cRet + '?' + FQueryString;
     end;
     cRet := DLLExecute(cRet,FBody);

     if FResource = '$arquivo' then begin
        FResource := cRet;

        cExt := ExtractFileExt(FResource);
        cExt := UpperCase(cExt);
        if IsContido(cExt,['.BMP','.PDF','.JPG','.JPEG','.PNG']) then begin
           ResponseFile;
        end else begin
           ResponseFile('Content-Disposition: attachment; filename=' + ExtractFileName(FResource));
        end;

        exit;
     end;

     if IsContido(Copy(cRet,1,1), ['{', '[']) then begin
        FContentType := 'application/json';
     end else if Copy(cRet,1,5) = '<?xml' then begin
        FContentType := 'text/xml';
     end else if Copy(cRet,1,5) = '<?XML' then begin
        FContentType := 'text/xml';
     end else begin
        FContentType := 'text/plain';
     end;

     if FEncoding = 'UTF8' then begin
        FContentType := FContentType + ';charset=utf-8';
     end;

     ResponseText(cRet);
end;

///////////////////////////////////////////////////////////////////////////////
//
// LOG
//
///////////////////////////////////////////////////////////////////////////////

procedure TClientThread.HandleLog;
begin
     FLock.Acquire;
     try
        if FLogFile = nil then begin
           CreateLog;
        end;

        FContentLength := FLogFile.Seek(0,2);
        FLogFile.Seek(0,0);

        // Envia o HEADER
        if FEncoding = 'UTF8' then begin
           FContentType := 'text/plain; charset=utf-8';
        end else begin
           FContentType := 'text/plain; charset=iso-8859-1';
        end;
        ResponseHeader(200);

        // Envia o BODY
        ClientSock.SendStreamRaw(FLogFile);
     finally
        FLock.Release;
     end;
end;

///////////////////////////////////////////////////////////////////////////////
//
// REDIRECT
//
///////////////////////////////////////////////////////////////////////////////

procedure TClientThread.HandleRedirect;
var cAux: String;
begin
     if FDomain <> '' then begin
        if Pos(UpperCase(FDomain),UpperCase(FHost)) = 0 then begin
           ResponseHeader(404);
           exit;
        end;
     end;

     cAux := AddBS(FRedirect,True) + FResource;
     if FQueryString <> '' then begin
        cAux := cAux + '?' + FQueryString;
     end;

     AddLog('Redirecionado para ' + cAux);
     ResponseHeader(301,'Location: ' + cAux);
end;

end.

