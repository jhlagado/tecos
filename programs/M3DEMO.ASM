; MON-3 debugger demo. Build with TAS M3DEMO DEMO.BIN.
; Load at 5000h. RET returns to the runner.
  ORG $5000

Start:
  LD B,$80       ; first LCD row
  LD C,15        ; commandToLCD
  RST $10
  LD HL,Message
  LD C,13        ; stringToLCD
  RST $10
  RET

Message:
  DB "MON3 DEMO AT 5000H  ",0
