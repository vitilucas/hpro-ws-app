unit uUtils;

// Última alteração: 29/05/2024

interface

uses Classes,
     Windows,
     SysUtils,
     NetEncoding,
     SyncObjs;

var FAuth: Boolean;
    FBasePath: String;
    FCertificateFile: String;
    FCertificatePassword: String;
    FCertificateKeyFile: String;
    FSSL: Boolean;
    FDatabaseConfig: String;
    FTempPath: String;
    FPort: String;
    FBindIP: String;
    FDomain: String;
    FRedirect: String;
    FDLLName: String;
    FDLLPath: String;
    FLock: TCriticalSection;
    FBlackList: array of String;
    FWhiteList: array of String;
    FWebservice: array of String;
    FEncoding: String;
    FTimeOut: Integer;
    FUploadBlockExtension: String;
    FUploadMaxSize: Integer;
    FLogFile: TFileStream;
    FLogCount: Integer;

function AddBS(const cPath: String; IsWeb: Boolean = False): String;
function ChaveSimetrica(const Action: String; const Src: String; cKey: String = ''): String;
function DecodeBase64(const S: String): String;
function FileForbidden(const cFile: String): Boolean;
function GetLastModified(const cFileName: String): String;
function GetServerName: String;
function IsBlocked(cIP: String): Boolean;
function IsContido(const cValor: String; aValores: array of String): Boolean;
function Parse(var S: AnsiString; const cChar: String = ';'; bTrimSpaces: Boolean = False): AnsiString; // overload;
function ReadIni(const cDir: String = ''): Boolean;
function StrTran(const S: AnsiString; const c1: AnsiString; const c2: AnsiString = ''; CaseInSensitive: Boolean = False; OnlyFirst: Boolean = False): AnsiString;
function UnprotectString(const cValue: String; bError: Boolean = True): AnsiString;
function WebUnescape(const S: String; IsPlus: Boolean = False): String;

procedure AddLog(cMsg: AnsiString);
procedure CreateLog;

const VERSION = '4.21';

implementation

// AddBS
////////
function AddBS(const cPath: String; IsWeb: Boolean = False): String;
var cLet: String;
begin
     if IsWeb then begin
        cLet := '/';
     end else begin
        cLet := '\';
     end;
     Result := cPath;
     if Copy(cPath,Length(cPath),1) <> cLet then begin
        Result := Result + cLet;
     end;
end;

// AddLog
/////////
procedure AddLog(cMsg: AnsiString);
begin
     if FLock = nil then begin
        exit;
     end;

     FLock.Acquire;
     try
        if FLogFile = nil then begin
           CreateLog;
        end;

        cMsg := formatdatetime('dd/mm/yyyy hh:nn:ss',Now) + ' ' + cMsg + #13#10;
        if FEncoding = 'UTF8' then begin
           cMsg := AnsiToUtf8(cMsg);
        end;

        FLogFile.Seek(0,2);
        FLogFile.Write(cMsg[1], Length(cMsg));

        FLogCount := FLogCount + 1;
        if FLogCount > 10 then begin
           FlushFileBuffers(FLogFile.Handle);
           FLogCount := 0;
        end;
     finally
        FLock.Release;
     end;
end;

// CreateLog
////////////
procedure CreateLog;
var cArq: String;
begin
     cArq := ExtractFilePath(ParamStr(0)) + 'server.log';
     if FileExists(cArq) then begin
        FLogFile := TFileStream.Create(cArq,fmOpenReadWrite + fmExclusive);
     end else begin
        FLogFile := TFileStream.Create(cArq,fmCreate + fmExclusive);
     end;
end;

// ChaveSimetrica
/////////////////
function ChaveSimetrica(const Action: String; const Src: String; cKey: String = ''): String;
var KeyLen : Integer;
    KeyPos : Integer;
    OffSet : Integer;
    SrcPos : Integer;
    SrcAsc : Integer;
    TmpAsc : Integer;
    Range : Integer;
begin
     Result := '';
     if (Action <> 'C') and (Action <> 'D') then begin
        exit;
     end;
     if trim(Src) = '' then begin
        exit;
     end;

     if cKey = '' then begin
        cKey := 'HPRO CONSULTORIA EM INFORMATICA';
     end;
     KeyLen := Length(cKey);
     KeyPos := 0;
     Range := 256;
     if Action = 'C' then begin
        Randomize;
        OffSet := Random(Range);
        Result := Format('%1.2x',[OffSet]);
        for SrcPos := 1 to Length(Src) do begin
           SrcAsc := (Ord(Src[SrcPos]) + OffSet) Mod 255;
           if KeyPos < KeyLen then begin
              KeyPos := KeyPos + 1
           end else begin
              KeyPos := 1;
           end;
           SrcAsc := SrcAsc xor Ord(cKey[KeyPos]);
           Result := Result + Format('%1.2x',[SrcAsc]);
           OffSet := SrcAsc;
        end;
     end else if Action = 'D' then begin
        OffSet := StrToInt('$' + copy(Src,1,2));
        SrcPos := 3;
        repeat
           try
              SrcAsc := StrToInt('$' + copy(Src,SrcPos,2));
           except
              SrcAsc := 65;
           end;
           if (KeyPos < KeyLen) then begin
              KeyPos := KeyPos + 1;
           end else begin
              KeyPos := 1;
           end;
           TmpAsc := SrcAsc Xor Ord(cKey[KeyPos]);
           if TmpAsc <= OffSet then begin
              TmpAsc := 255 + TmpAsc - OffSet
           end else begin
              TmpAsc := TmpAsc - OffSet;
           end;
           Result := Result + Chr(TmpAsc);
           OffSet := SrcAsc;
           SrcPos := SrcPos + 2;
        until (SrcPos >= Length(Src));
     end;
end;

// DecodeBase64
///////////////
function DecodeBase64(const S: String): String;
var i: Integer;
    a: Integer;
    x: Integer;
    b: Integer;
begin
     Result := '';

     a := 0;
     b := 0;
     for i := 1 to Length(s) do begin
        x := Pos(s[i], 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/') - 1;
        if x >= 0 then begin
           b := b * 64 + x;
           a := a + 6;
           if a >= 8 then begin
              a := a - 8;
              x := b shr a;
              b := b mod (1 shl a);
              x := x mod 256;
              Result := Result + chr(x);
           end;
        end else begin
           exit;
        end;
     end;
end;

// FileForbidden
////////////////
function FileForbidden(const cFile: String): Boolean;
var cDir: String;
    cAux: String;
    cSrv: String;
begin
     cDir := ExtractFilePath(cFile);
     cDir := AnsiUpperCase(cDir);
     cAux := ExtractFileName(cFile);
     cAux := AnsiUpperCase(cAux);
     cSrv := AnsiUpperCase(GetServerName);

     Result := False;
     Result := Result or (cAux = cSrv + '.INI');
     Result := Result or (cAux = cSrv + '.PWD');
     Result := Result or (Pos('\PRIVATE\',cDir) > 0);
end;

// GetLastModified
//////////////////
function GetLastModified(const cFileName: String): String;
const aWeek: array[0..6] of String = ('Sun','Mon','Tue','Wed','Thu','Fri','Sat');
      aMonth: array[0..11] of String = ('Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec');
var dRef: TDateTime;
    nYear: Word;
    nMonth: Word;
    nDay: Word;
    nHour: Word;
    nMin: Word;
    nSec: Word;
    nMSec: Word;
begin
     if cFileName = '' then begin
        dRef := Date;
     end else begin
        FileAge(cFileName,dRef);
     end;
     DecodeDate(dRef,nYear,nMonth,nDay);
     DecodeTime(dRef,nHour,nMin,nSec,nMSec);

     Result := aWeek[DayOfWeek(dRef)-1];
     Result := Result + ', ';
     Result := Result + IntToStr(nDay)+' ';
     Result := Result + aMonth[nMonth-1]+' ';
     Result := Result + IntToStr(nYear)+' ';
     Result := Result + format('%.2d',[nHour])+':';
     Result := Result + format('%.2d',[nMin])+':';
     Result := Result + format('%.2d',[nSec])+' GMT';
     // Thu, 15 Apr 2004 19:45:21 GMT'
end;

// GetServerName
////////////////
function GetServerName: String;
begin
     Result := ExtractFileName(ParamStr(0));
     Result := Copy(Result,1,Pos('.',Result)-1);
     Result := LowerCase(Result);
end;

// IsBlocked
////////////
function IsBlocked(cIP: String): Boolean;
var nI: Integer;
begin
     Result := False;

     if (Length(FBlackList) = 0) and (Length(FWhiteList) = 0) then begin
        exit;
     end;

     if Pos(':',cIP) > 0 then begin
        cIP := Copy(cIP,1,Pos(':',cIP)-1);
     end;

     // Verifica IP bloqueado
     for nI := 0 to High(FBlackList) do begin
        if FBlackList[nI] = cIP then begin
           Result := True;
           break;
        end;
     end;

     if (not Result) and (Length(FWhiteList) > 0) then begin
        Result := True;
        // Verifica IP liberado
        for nI := 0 to High(FWhiteList) do begin
           if FWhiteList[nI] = cIP then begin
              Result := False;
              break;
           end;
        end;
     end;
end;

// IsContido
////////////
function IsContido(const cValor: String; aValores: array of String): Boolean;
var nI: Integer;
begin
     Result := False;
     for nI := 0 to High(aValores) do begin
        if cValor = aValores[nI] then begin
           Result := True;
           break;
        end;
     end;
end;

function Parse(var S: AnsiString; const cChar: String = ';'; bTrimSpaces: Boolean = False): AnsiString;
var nP: Integer;
begin
     nP := Pos(cChar,S);
     if nP > 0 then begin
        Result := Copy(S,1,nP-1);
        if bTrimSpaces then begin
           Result := trim(Result);
        end;
        S := Copy(S,nP+Length(cChar),Length(S));
        if bTrimSpaces then begin
           S := trim(S);
        end;
     end else begin
        Result := S;
        S := '';
        if bTrimSpaces then begin
           S := trim(S);
        end;
     end;
end;

// ReadIni
//////////
function ReadIni(const cDir: String = ''): Boolean;
var S: TStringList;
    nI: Integer;
    cAux: String;
    cVal: String;
    cVar: String;
begin
     Result := True;

     // Configurações diversas padrão
     FDatabaseConfig := '';
     FTempPath := '';
     FPort := '80';
     FEncoding := 'UTF8';
     FTimeOut := 10;
     FUploadBlockExtension := '';
     FUploadMaxSize := 10;
     FSSL := False;
     FAuth := False;
     FBindIP := '0.0.0.0';
     FRedirect := '';
     FDomain := '';
     FLogCount := 0;

     // Configurações base do serviço
     FBasePath := ExtractFilePath(ParamStr(0));

     // Configurações do certificado digital
     FCertificateFile := '';
     FCertificatePassword := '';
     FCertificateKeyFile := '';

     // Informações sobre a DLL
     FDLLName := ExtractFileName(ParamStr(0));
     if LowerCase(FDLLName) = 'hprowsapp.exe' then begin
        FDLLName := 'hprows.exe';
     end else if LowerCase(FDLLName) = 'hprowsapp64.exe' then begin
        FDLLName := 'hprows64.exe';
     end;
     FDLLName := strtran(FDLLName,'.exe','.dll');
     FDLLPath := '';

     SetLength(FBlackList,0);
     SetLength(FWhiteList,0);
     SetLength(FWebService,0);

     if cDir = '' then begin
        cAux := ExtractFilePath(ParamStr(0)) + GetServerName + '.ini';
     end else begin
        cAux := AddBS(cDir) + strtran(FDLLName,'.dll','.ini');
     end;

     if not FileExists(cAux) then begin
        Result := False;
        exit;
     end;

     S := TStringList.Create;
     try
        S.LoadFromFile(cAux);
        for nI := 0 to S.Count-1 do begin
           if Copy(S[nI],1,2) = '//' then begin
              continue;
           end;
           if Copy(S[nI],1,1) = ';' then begin
              continue;
           end;
           if Pos('=',S[nI]) > 0 then begin
              cVar := Copy(S[nI],1,Pos('=',S[nI])-1);
              cVar := UpperCase(cVar);
              cVal := Copy(S[nI],Pos('=',S[nI])+1,Length(S[nI]));

              if IsContido(cVar,['PORT','SERVERPORT']) then begin
                 FPort := trim(cVal)
              end else if IsContido(cVar,['BASEDIR','BASEPATH']) then begin
                 if DirectoryExists(AddBS(cVal)) then begin
                    FBasePath := AddBS(cVal);
                 end;
              end else if cVar = 'BINDIP' then begin
                 FBindIP := trim(cVal);
              end else if cVar = 'BLACK-LIST' then begin
                 SetLength(FBlackList,Length(FBlackList)+1);
                 FBlackList[High(FBlackList)] := cVal;
              end else if cVar = 'CERTIFICATEFILE' then begin
                 FCertificateFile := cVal;
              end else if cVar = 'CERTIFICATEKEYFILE' then begin
                 FCertificateKeyFile := cVal;
              end else if cVar = 'CERTIFICATEPRIVATEKEY' then begin
                 FCertificateKeyFile := cVal;
              end else if cVar = 'CERTIFICATEPASSWORD' then begin
                 FCertificatePassword := cVal;
              end else if IsContido(cVar,['DATADIR','DATABASEDIR','DATABASECONFIG']) then begin
                 if Pos(';',cVal) > 0 then begin
                    FDatabaseConfig := cVal;
                 end else begin
                    FDatabaseConfig := AddBS(cVal);
                 end;
              end else if cVar = 'DLLNAME' then begin
                 FDLLName := cVal;
                 if Pos('.',FDLLName) = 0 then begin
                    FDLLName := FDLLName + '.dll';
                 end;
              end else if cVar = 'DLLPATH' then begin
                 FDLLPath := AddBS(cVal);
              end else if cVar = 'DOMAIN' then begin
                 FDomain := AddBS(cVal);
              end else if cVar = 'ENCODING' then begin
                 FEncoding := UpperCase(cVal);
              end else if IsContido(cVar,['AUTH','NEWWEB']) then begin
                 FAuth := cVal = '1';
              end else if cVar = 'REDIRECT' then begin
                 FRedirect := cVal;
              end else if IsContido(cVar,['TEMPDIR','TEMPPATH']) then begin
                 FTempPath := AddBS(cVal);
              end else if cVar = 'TIMEOUT' then begin
                 FTimeOut := StrToIntDef(cVal,10);
              end else if cVar = 'UPLOADBLOCKEXTENSION' then begin
                 FUploadBlockExtension := cVal;
              end else if cVar = 'UPLOADMAXSIZE' then begin
                 FUploadMaxSize := StrToIntDef(cVal,10);
              end else if cVar = 'WEBSERVICE' then begin
                 SetLength(FWebService,Length(FWebService)+1);
                 FWebService[High(FWebService)] := cVal;
              end else if cVar = 'WHITE-LIST' then begin
                 SetLength(FWhiteList,Length(FWhiteList)+1);
                 FWhiteList[High(FWhiteList)] := cVal;
              end;
           end;
        end;
     finally
        FreeAndNil(S);
     end;

     if FDLLPath = '' then begin
        FDLLPath := FBasePath;
     end;

     if FTempPath = '' then begin
        FTempPath := FBasePath + 'temp\';
     end;

     SetCurrentDir(FBasePath);

     // Cria pasta TEMP (se não existir)
     if not DirectoryExists(FTempPath) then begin
        ForceDirectories(FTempPath);
     end;

     // Cria pasta PRIVATE (se não existir)
     cAux := FBasePath + 'private\';
     if not DirectoryExists(cAux) then begin
        ForceDirectories(cAux);
     end;
end;

// Strtran
//////////
function StrTran(const S: AnsiString; const c1: AnsiString; const c2: AnsiString = ''; CaseInSensitive: Boolean = False; OnlyFirst: Boolean = False): AnsiString;
var nP: Integer;
    nO: Integer;
    US: AnsiString;
begin
     nO := 1;
     Result := '';
     if CaseInSensitive then begin
        US := AnsiUpperCase(S);
     end;
     while True do begin
        if CaseInSensitive then begin
           nP := Pos(AnsiUpperCase(c1),US,nO);
        end else begin
           nP := Pos(c1,S,nO);
        end;
        if nP = 0 then begin
           Result := Result + Copy(S,nO,Length(S));
           exit;
        end;
        Result := Result + Copy(S,nO,nP-nO) + c2;
        nO := nP + Length(c1);
        if OnlyFirst then begin
           Result := Result + Copy(S,nO,Length(S));
           exit;
        end;
     end;
end;

function UnprotectString(const cValue: String; bError: Boolean = True): AnsiString;

   function HashString(const cValue: String): Integer;
   var nI: Integer;
       nX: Integer;
   begin
        Result := 0;
        for nI := 1 to Length(cValue) do begin
           Result := (Result shl 4) + Ord(cValue[nI]);
           nX := Result and $F0000000;
           if (nX <> 0) then begin
              Result := Result xor (nX shr 24);
           end;
           Result := Result and (not nX);
        end;
   end;

var cAux: AnsiString;
    cMod: AnsiString;
begin
     cAux := DecodeBase64(cValue);
     cAux := ChaveSimetrica('D',cAux);
     cMod := Parse(cAux,#8);
     if cMod = IntToStr(HashString(cAux)) then begin
        Result := cAux;
     end else begin
        if bError then begin
           raise Exception.Create('Ocorreu um erro interno no servidor');
        end else begin
           Result := '';
        end;
     end;
end;

function WebUnescape(const S: String; IsPlus: Boolean = False): String;

   type TSubstituicao = record
      Original: string;
      Substituto: string;
   end;

const TabelaSubstituicao: array[0..36] of TSubstituicao = (
    (Original: '“'; Substituto: '"'),
    (Original: '”'; Substituto: '"'),
    (Original: '–'; Substituto: '-'),
    (Original: '’'; Substituto: ''''),
    (Original: '…'; Substituto: '...'),
    (Original: '‘'; Substituto: ''''),
    (Original: '•'; Substituto: '*'),
    (Original: '—'; Substituto: '--'),
    (Original: '¡'; Substituto: '!'),
    (Original: '¿'; Substituto: '?'),
    (Original: '‹'; Substituto: '<'),
    (Original: '›'; Substituto: '>'),
    (Original: '™'; Substituto: '(TM)'),
    (Original: '°'; Substituto: 'o'),
    (Original: '±'; Substituto: '+-'),
    (Original: '×'; Substituto: 'x'),
    (Original: '÷'; Substituto: '/'),
    (Original: '§'; Substituto: '§'),
    (Original: '®'; Substituto: '(R)'),
    (Original: '½'; Substituto: '1/2'),
    (Original: '¼'; Substituto: '1/4'),
    (Original: '¾'; Substituto: '3/4'),
    (Original: '¥'; Substituto: 'yen'),
    (Original: '¢'; Substituto: 'cent'),
    (Original: '£'; Substituto: 'pound'),
    (Original: '¤'; Substituto: 'currency'),
    (Original: '©'; Substituto: '(C)'),
    (Original: '™'; Substituto: '(TM)'),
    (Original: '«'; Substituto: '<<'),
    (Original: '»'; Substituto: '>>'),
    (Original: '¬'; Substituto: 'not'),
    (Original: '¦'; Substituto: '|'),
    (Original: '¯'; Substituto: '-'),
    (Original: 'ˆ'; Substituto: '^'),
    (Original: '¨'; Substituto: ''),
    (Original: '˜'; Substituto: '~'),
    (Original: ' '; Substituto: ' ')
  );

var nI: Integer;
begin
     if IsPlus then begin
        Result := TNetEncoding.URL.Decode(S, [TURLEncoding.TDecodeOption.PlusAsSpaces]);
     end else begin
        Result := TNetEncoding.URL.Decode(S);
     end;

     for nI := Low(TabelaSubstituicao) to High(TabelaSubstituicao) do begin
        Result := Result.Replace(TabelaSubstituicao[nI].Original,TabelaSubstituicao[nI].Substituto);
     end;
end;

end.
