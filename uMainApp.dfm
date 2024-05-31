object FHProWSApplication: TFHProWSApplication
  Left = 370
  Top = 346
  BorderIcons = [biSystemMenu, biMinimize]
  BorderStyle = bsSingle
  Caption = 'HProWSAPP'
  ClientHeight = 104
  ClientWidth = 412
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -11
  Font.Name = 'Tahoma'
  Font.Style = []
  OldCreateOrder = False
  Position = poScreenCenter
  OnCloseQuery = FormCloseQuery
  OnCreate = FormCreate
  OnShow = FormShow
  PixelsPerInch = 96
  TextHeight = 13
  object Label1: TLabel
    Left = 18
    Top = 13
    Width = 107
    Height = 13
    Caption = 'Pasta da configura'#231#227'o'
  end
  object BDir: TSpeedButton
    Left = 373
    Top = 33
    Width = 21
    Height = 21
    Hint = 'Local de configura'#231#227'o'
    Flat = True
    Glyph.Data = {
      76010000424D7601000000000000760000002800000020000000100000000100
      04000000000000010000120B0000120B00001000000000000000000000000000
      800000800000008080008000000080008000808000007F7F7F00BFBFBF000000
      FF0000FF000000FFFF00FF000000FF00FF00FFFF0000FFFFFF00555555555555
      5555555555555555555555555555555555555555555555555555555555555555
      555555555555555555555555555555555555555FFFFFFFFFF555550000000000
      55555577777777775F55500B8B8B8B8B05555775F555555575F550F0B8B8B8B8
      B05557F75F555555575F50BF0B8B8B8B8B0557F575FFFFFFFF7F50FBF0000000
      000557F557777777777550BFBFBFBFB0555557F555555557F55550FBFBFBFBF0
      555557F555555FF7555550BFBFBF00055555575F555577755555550BFBF05555
      55555575FFF75555555555700007555555555557777555555555555555555555
      5555555555555555555555555555555555555555555555555555}
    NumGlyphs = 2
    ParentShowHint = False
    ShowHint = True
    OnClick = BDirClick
  end
  object Iniciar: TButton
    Left = 18
    Top = 65
    Width = 87
    Height = 25
    Caption = 'Iniciar'
    Default = True
    Enabled = False
    TabOrder = 1
    OnClick = IniciarClick
  end
  object ECfg: TComboBox
    Left = 18
    Top = 32
    Width = 352
    Height = 21
    CharCase = ecLowerCase
    DropDownCount = 20
    Sorted = True
    TabOrder = 0
    OnChange = ECfgChange
  end
  object Editar: TButton
    Left = 243
    Top = 65
    Width = 127
    Height = 25
    Caption = 'Editar configura'#231#227'o'
    Default = True
    TabOrder = 2
    OnClick = EditarClick
  end
end
