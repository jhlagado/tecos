; Native TAS console template.
; Generated from console.asm by
; prepare-console-runtime.mjs.
; Edit that source, not these bytes.
; Addresses below belong to output COMs.
; RTDATA is compiler-owned template data.

; Source SHA256:
; bb6b5492624e0fec7e984e3b6ee1b476
; 3e64d2557e18cbb5e9aea1c75b69d681

; Template SHA256:
; e37bffb8fdb308f2b40d1cfa80e10e09
; 1534dd746fc79c3bae0d70b61ed0e5e9

RT_APP EQU $262
RT_PRINT EQU $105
RT_EXIT EQU $14D
RTPTR EQU $3
RTSTART EQU $160
RTLEN EQU $162
RT_FAIL EQU $1FF
RTENTRY EQU $FD
RT_COL EQU $258
RT_CTX EQU $246
RT_SRC EQU $22E
RTDATA:
  DB $C3,$60,$01,$00,$00,$78,$B7,$C8
  DB $C5,$E5,$7E,$CD,$14,$01,$E1,$23
  DB $C1,$10,$F5,$C9,$32,$45,$02,$5F
  DB $0E,$06,$FE,$FF,$20,$02,$0E,$02
  DB $CD,$12,$02,$3A,$45,$02,$FE,$0D
  DB $28,$1E,$FE,$0A,$28,$1A,$3A,$58
  DB $02,$3C,$FE,$50,$30,$04,$32,$58
  DB $02,$C9,$1E,$0D,$0E,$06,$CD,$12
  DB $02,$1E,$0A,$0E,$06,$CD,$12,$02
  DB $AF,$32,$58,$02,$C9,$11,$80,$00
  DB $0E,$1A,$CD,$12,$02,$11,$00,$00
  DB $0E,$6C,$CD,$12,$02,$C3,$00,$00
  DB $2A,$06,$00,$F9,$ED,$5B,$03,$01
  DB $7A,$B7,$CA,$FF,$01,$ED,$52,$DA
  DB $FF,$01,$01,$0A,$00,$B7,$ED,$42
  DB $DA,$FF,$01,$2A,$03,$01,$11,$41
  DB $02,$06,$04,$1A,$BE,$C2,$FF,$01
  DB $23,$13,$10,$F7,$5E,$23,$56,$23
  DB $E5,$2A,$03,$01,$01,$0A,$00,$09
  DB $B7,$ED,$52,$C2,$FF,$01,$E1,$4E
  DB $23,$46,$78,$FE,$03,$DA,$FF,$01
  DB $D5,$23,$5E,$23,$56,$21,$60,$01
  DB $B7,$ED,$52,$C2,$FF,$01,$D1,$D5
  DB $E1,$09,$DA,$FF,$01,$EB,$2A,$06
  DB $00,$B7,$ED,$52,$DA,$FF,$01,$21
  DB $46,$02,$06,$1C,$AF,$77,$23,$10
  DB $FC,$2A,$06,$00,$22,$56,$02,$01
  DB $00,$03,$B7,$ED,$42,$22,$52,$02
  DB $2A,$03,$01,$01,$0A,$00,$09,$22
  DB $54,$02,$22,$50,$02,$22,$4E,$02
  DB $21,$34,$12,$22,$5E,$02,$21,$4A
  DB $5A,$22,$60,$02,$C3,$62,$02,$11
  DB $80,$00,$0E,$1A,$CD,$12,$02,$11
  DB $01,$00,$0E,$6C,$CD,$12,$02,$C3
  DB $00,$00,$DD,$E5,$FD,$E5,$08,$F5
  DB $08,$D9,$C5,$D5,$E5,$D9,$CD,$05
  DB $00,$D9,$E1,$D1,$C1,$D9,$08,$F1
  DB $08,$FD,$E1,$DD,$E1,$C9,$E3,$5E
  DB $23,$56,$23,$4E,$23,$46,$23,$E3
  DB $ED,$53,$46,$02,$ED,$43,$48,$02
  DB $C9,$42,$5A,$30,$31,$00,$00,$00
  DB $00,$00,$00,$00,$00,$00,$00,$00
  DB $00,$00,$00,$00,$00,$00,$00,$00
  DB $00,$00,$00,$00,$00,$00,$00,$00
  DB $00,$00

; Payload SHA256:
; 03dadd3573842cbb7bf247215d683420
; c4930ed327d5421992ab347f68e57af9
