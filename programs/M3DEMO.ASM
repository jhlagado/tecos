; MON-3 LCD demo. Build it with
; TAS M3DEMO M3DEMO.MN3, then enter
; MON3.SVC and M3DEMO.MN3. RET returns
; to Tecos.
  ORG $4000

Start:
  LD B,$80       ; first LCD row
  LD C,15        ; commandToLCD
  RST $10
  LD HL,Message
  LD C,13        ; stringToLCD
  RST $10
  RET

Message:
  DB "MON3 DEMO AT 4000H  ",0
