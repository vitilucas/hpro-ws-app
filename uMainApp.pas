unit uMainApp;

interface

uses Windows, Forms, SysUtils, StdCtrls, Classes, Controls, Buttons,
     Dialogs, Registry, ShellAPI, Vcl.ExtCtrls, uServer;

type
  TFHProWSApplication = class(TForm)
    Iniciar: TButton;
    Label1: TLabel;
    ECfg: TComboBox;
    BDir: TSpeedButton;
    Editar: TButton;
    procedure IniciarClick(Sender: TObject);
    procedure BDirClick(Sender: TObject);
    procedure ECfgChange(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure EditarClick(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
  private
    cIni: String;
    procedure LoadConfig;
    procedure SaveConfig;
  public
    Is64bits: Boolean;
  end;

var
  FHProWSApplication: TFHProWSApplication;

implementation

uses uUtils;

{$R *.dfm}

procedure SuccessCallbackFunction;
begin
     with FHProWSApplication do begin
        Iniciar.Caption := 'Parar';
        Iniciar.Enabled := True;

        Editar.Caption := 'Ver configuração';
        ECfg.Enabled := False;
        BDir.Enabled := False;
        SaveConfig;
        Application.Minimize;
     end;
end;

procedure ErrorCallBackFunction;
begin
     Application.MessageBox(PChar('Já existe outro aplicativo utilizando esta porta'),'Erro',MB_ICONERROR + MB_OK);
end;

procedure TFHProWSApplication.BDirClick(Sender: TObject);
var cDir: String;
    cArq: String;
begin
     if DirectoryExists(ECfg.Text) then begin
        cDir := ECfg.Text;
     end else begin
        cDir := ExtractFilePath(ParamStr(0));
     end;

     {$WARN SYMBOL_PLATFORM OFF}
     with TFileOpenDialog.Create(nil) do begin
        Title := 'Local do arquivo de configuração';
        DefaultFolder := cDir;
        try
           Options := [fdoPickFolders];
           if Execute then begin
              cArq := AddBS(FileName);
              if ECfg.Items.IndexOf(cArq) = -1 then begin
                 ECfg.Items.Add(cArq);
              end;
              ECfg.ItemIndex := ECfg.Items.IndexOf(cArq);
              Iniciar.Enabled := trim(ECfg.Text) <> '';
           end;
        finally
           Free;
        end;
     end;
     {$WARN SYMBOL_PLATFORM ON}
end;

procedure TFHProWSApplication.ECfgChange(Sender: TObject);
begin
     Iniciar.Enabled := trim(ECfg.Text) <> '';
end;

procedure TFHProWSApplication.EditarClick(Sender: TObject);
var cAux: String;
    S: TStringList;
begin
     cAux := AddBS(ECfg.Text) + cIni;

     if Editar.Caption = 'Ver configuração' then begin
        if FileExists(cAux) then begin
           S := TStringList.Create;
           try
              S.LoadFromFile(cAux);
              ShowMessage(S.Text);
           finally
              FreeAndNil(S);
           end;
        end else begin
           ShowMessage('Arquivo de configuração não encontrado');
        end;
        exit;
     end;

     if FileExists(cAux) then begin
        ShellExecute(Handle,'open','notepad.exe',PChar(cAux),nil,SW_SHOWMAXIMIZED);
     end else begin
        if Application.MessageBox('Deseja criar um arquivo com a configuração padrão ?','Configuração',mb_IconQuestion + mb_YesNo) = idYes then begin
           S := TStringList.Create;
           try
              S.Add('BaseDir=' + ExtractFilePath(cAux));
              S.Add('DatabaseConfig=local;' + ExtractFilePath(cAux));
              S.Add('ServerPort=80');
              S.Add(';WebService=<endpoint1>');
              S.Add(';WebService=<endpoint2>');
              S.SaveToFile(cAux);
           finally
              FreeAndNil(S);
           end;
           ShellExecute(Handle,'open','notepad.exe',PChar(cAux),nil,SW_SHOWMAXIMIZED);
        end;
     end;
end;

procedure TFHProWSApplication.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
     if Iniciar.Caption = 'Iniciar' then begin
        CanClose := True;
     end else begin
        CanClose := False;
        Application.Minimize;
     end;
end;

procedure TFHProWSApplication.FormCreate(Sender: TObject);
var S: TStringList;
    cAux: String;
begin
     Is64Bits := False;
     IsMultiThread := True;

     Caption := 'HProWS ' + VERSION;

     LoadConfig;

     cAux := ExtractFilePath(ParamStr(0)) + 'hprows.cur';

     if FileExists(cAux) then begin
        S := TStringList.Create;
        try
           S.LoadFromFile(cAux);
           cAux := AddBS(S[0]);
           if ECfg.Items.IndexOf(cAux) = -1 then begin
              ECfg.Items.Add(cAux);
           end;
           ECfg.ItemIndex := ECfg.Items.IndexOf(cAux);
        finally
           FreeAndNil(S);
        end;
     end else begin
        ECfg.Items.Add(ExtractFilePath(ParamStr(0)));
        ECfg.ItemIndex := 0;
        Iniciar.Enabled := True;
     end;
end;

procedure TFHProWSApplication.FormShow(Sender: TObject);
begin
     cIni := 'hprows.ini';
     if Is64bits then begin
        Caption := Caption + ' - 64 bits';
        cIni := 'hprows64.ini';
     end;
     if ECfg.ItemIndex <> -1 then begin
        IniciarClick(self);
     end;
end;

procedure TFHProWSApplication.IniciarClick(Sender: TObject);

   procedure IconActivate;
   var NID: TNotifyIconData;
   begin
        with nid do begin
           cbSize := TNotifyIconData.SizeOf;
           Wnd := Handle;
           uID := 1;
           uFlags := NIF_ICON or NIF_MESSAGE or NIF_TIP;
           hIcon := Application.Icon.Handle;
           StrPCopy(szTip,'HProWS' + #13 + ECfg.Text);
        end;
        Shell_NotifyIcon( NIM_ADD, @nid );
   end;

var S: TStringList;
begin
     if Iniciar.Caption = 'Iniciar' then begin
        if not DirectoryExists(ECfg.Text) then begin
           raise Exception.Create('A pasta "' + ECfg.Text + '" não foi encontrada');
        end;
        if not FileExists(AddBS(ECfg.Text) + cIni) then begin
           raise Exception.Create('O arquivo de configuração "' + UpperCase(cIni) + '" não foi encontrado');
        end;
        S := TStringList.Create;
        try
           S.Add(ECfg.Text);
           S.SaveToFile(ExtractFilePath(ParamStr(0)) + 'hprows.cur');
        finally
           FreeAndNil(S);
        end;

        ReadIni(ECfg.Text);

        SuccessCallback := SuccessCallbackFunction;
        ErrorCallBack := ErrorCallbackFunction;

        Screen.Cursor := -11;
        try
           ServerStart;
        finally
           Screen.Cursor := 0;
        end;
     end else begin
        Screen.Cursor := -11;
        try
           ServerStop;
        finally
           Screen.Cursor := 0;
        end;

        Iniciar.Caption := 'Iniciar';
        Editar.Caption := 'Editar configuração';
        ECfg.Enabled := True;
        BDir.Enabled := True;
     end;
end;

procedure TFHProWSApplication.LoadConfig;
var Reg: TRegistry;
    cAux: String;
    nI: Integer;
begin
     Reg := TRegistry.Create;
     try
        Reg.RootKey := HKEY_LOCAL_MACHINE;
        if Reg.OpenKey('\Software\HPro\HProWS\', True) then begin
           for nI := 0 to 99 do begin
              cAux := Reg.ReadString('BasePath' + format('%.2d',[nI]));
              if cAux = '\' then begin
                 continue;
              end;
              cAux := trim(cAux);
              if (cAux <> '') and SysUtils.DirectoryExists(cAux) then begin
                 cAux := AddBS(cAux);
                 if ECfg.Items.IndexOf(cAux) = -1 then begin
                    ECfg.Items.Add(AddBS(cAux));
                 end;
              end;
           end;
        end;
     finally
        Reg.Free;
     end;
     Iniciar.Enabled := ECfg.Items.Count > 0;
end;

procedure TFHProWSApplication.SaveConfig;
var Reg: TRegistry;
    nI: Integer;
    cArq: String;
begin
     Reg := TRegistry.Create;
     try
        Reg.RootKey := HKEY_LOCAL_MACHINE;
        if Reg.OpenKey('\Software\HPro\HProWS\', True) then begin
           for nI := 0 to 99 do begin
              Reg.DeleteValue('BasePath'+format('%.2d',[nI]));
           end;
           cArq := AddBS(ECfg.Text);
           if ECfg.Items.IndexOf(cArq) = -1 then begin
              ECfg.Items.Add(cArq);
           end;
           for nI := 0 to ECfg.Items.Count-1 do begin
              Reg.WriteString('BasePath' + format('%.2d',[nI]),ECfg.Items[nI]);
           end;
        end;
     finally
        Reg.Free;
     end;
end;

end.
