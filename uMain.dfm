object HProWSService: THProWSService
  OldCreateOrder = False
  OnCreate = ServiceCreate
  DisplayName = 'HProWS'
  OnStart = ServiceStart
  OnStop = ServiceStop
  Height = 150
  Width = 332
  object Timer: TTimer
    Interval = 60000
    OnTimer = TimerTimer
    Left = 24
    Top = 16
  end
end
