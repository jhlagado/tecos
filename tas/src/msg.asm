; The messages. msgOut prints number A,
; counting along the list.

; msgOut prints message A, from 1.

msgOut:
  ld b,a
  ld hl,Msgs

; msgFind passes B-1 messages at HL,
; then prints the next.

msgFind:
  dec b
  jr z,msgShow

.skip:
  bit 7,(hl)     ; Bit 7 marks each
                 ; message's last byte.
  inc hl
  jr z,.skip
  jr msgFind

; msgShow prints the message at HL,
; each code through msgTok.

msgShow:
  ld a,(hl)
  and $7F        ; The mark is not
                 ; printed.
  push hl
  call msgTok
  pop hl
  bit 7,(hl)     ; Tested before the
                 ; INC, which leaves Z.
  inc hl
  jr z,msgShow
  ret

; msgTok prints code A: a character, or
; below 32 the pair it stands for, each
; of which may be a pair again.

msgTok:
  cp 32
  jp nc,prCh
  add a,a        ; Two bytes a pair.
  ld l,a
  ld h,0
  ld de,MsgPair
  add hl,de
  ld a,(hl)
  push hl
  call msgTok
  pop hl
  inc hl
  ld a,(hl)
  jr msgTok

; The pairs, code 0 first. The tool
; tools/msgs.mjs writes them and each
; message's DB line from the text in its
; comment: change the text, then run it.

MsgPair:
  DB "re"        ; $00: "re"
  DB "d "        ; $01: "d "
  DB "e "        ; $02: "e "
  DB "t "        ; $03: "t "
  DB "in"        ; $04: "in"
  DB "ct"        ; $05: "ct"
  DB "al"        ; $06: "al"
  DB "be"        ; $07: "be"
  DB "on"        ; $08: "on"
  DB "an"        ; $09: "an"
  DB "le"        ; $0A: "le"
  DB "iv"        ; $0B: "iv"
  DB "no"        ; $0C: "no"
  DB "ex"        ; $0D: "ex"
  DB "e",$01     ; $0E: "ed "
  DB "la"        ; $0F: "la"
  DB "or"        ; $10: "or"
  DB "de"        ; $11: "de"
  DB $0D,"p"     ; $12: "exp"
  DB $0F,$07     ; $13: "labe"
  DB $13,"l"     ; $14: "label"
  DB "i",$08     ; $15: "ion"
  DB "to"        ; $16: "to"
  DB $16,"o"     ; $17: "too"
  DB $17," "     ; $18: "too "
  DB "v",$06     ; $19: "val"
  DB "ou"        ; $1A: "ou"
  DB $0C,$03     ; $1B: "not "
  DB "st"        ; $1C: "st"
  DB $15," "     ; $1D: "ion "
  DB "di"        ; $1E: "di"
  DB "un"        ; $1F: "un"

; Messages follow the error numbers in
; err.asm. Bit 7 marks the last byte of
; each message.

Msgs:

; 1: erUse
; "usage: TAS INPUT.ASM [OUTPUT.TYP]"

  DB "usage: TAS INPUT.ASM [OUTPUT.TYP",']'+$80

; 2: erBeg
; "expected a label, instruction or
; directive"

  DB $12,"e",$05,$0E,"a ",$14,", ",$04,$1C,"ru",$05,$1D,$10," ",$1E,$00,$05,$0B,'e'+$80

; 3: erUnk
; "unknown instruction or directive"

  DB $1F,"k",$0C,"wn ",$04,$1C,"ru",$05,$1D,$10," ",$1E,$00,$05,$0B,'e'+$80

; 4: erLong
; "name too long"

  DB "nam",$02,$18,"l",$08,'g'+$80

; 5: erNum
; "invalid number"

  DB $04,$19,"i",$01,"num",$07,'r'+$80

; 6: erStr
; "invalid string or character"

  DB $04,$19,"i",$01,$1C,"r",$04,"g ",$10," chara",$05,"e",'r'+$80

; 7: erExpr
; "expected an expression"

  DB $12,"e",$05,$0E,$09," ",$12,$00,"ss",$15+$80

; 8: erRng
; "value out of range"

  DB $19,"u",$02,$1A,$03,"of r",$09,"g",'e'+$80

; 9: erFwd
; "forward reference too complex"

  DB "f",$10,"war",$01,$00,"fe",$00,"nc",$02,$18,"comp",$0A,'x'+$80

; 10: erKnow
; "must be known here"

  DB "mus",$03,"b",$02,"k",$0C,"wn he",$00+$80

; 11: erDup
; "symbol already defined"

  DB "symbol ",$06,$00,"ady ",$11,"f",$04,"e",'d'+$80

; 12: erUnd
; "undefined symbol"

  DB $1F,$11,"f",$04,$0E,"symbo",'l'+$80

; 13: erPriv
; "private label not defined before this
; global label"

  DB "pr",$0B,"at",$02,$14," ",$1B,$11,"f",$04,$0E,$07,"fo",$00," this glob",$06," ",$14+$80

; 14: erScop
; "private label before any global
; label"

  DB "pr",$0B,"at",$02,$14," ",$07,"fo",$00," ",$09,"y glob",$06," ",$14+$80

; 15: erFar
; "relative jump out of range"

  DB $00,$0F,"t",$0B,$02,"jump ",$1A,$03,"of r",$09,"g",'e'+$80

; 16: erText
; "unexpected text"

  DB $1F,$12,"e",$05,$0E,"t",$0D,'t'+$80

; 17: erFull
; "out of memory"

  DB $1A,$03,"of mem",$10,'y'+$80

; 18: erLine
; "line too long"

  DB "l",$04,$02,$18,"l",$08,'g'+$80

; 19: erFile
; "cannot read file"

  DB "c",$09,$1B,$00,"a",$01,"fi",$0A+$80

; 20: erIncl
; "invalid %INCLUDE"

  DB $04,$19,"i",$01,"%INCLUD",'E'+$80

; 21: erCyc
; "include cycle"

  DB $04,"clud",$02,"cyc",$0A+$80

; 22: erInc2
; "includes too deep"

  DB $04,"clu",$11,"s ",$18,$11,"e",'p'+$80

; 23: erDir
; "directive not supported"

  DB $1E,$00,$05,$0B,$02,$1B,"supp",$10,"te",'d'+$80

; 24: erDiv0
; "division by zero"

  DB "d",$0B,"is",$1D,"by zer",'o'+$80

; 25: erDeep
; "expression too deep"

  DB $12,$00,"ss",$1D,$18,$11,"e",'p'+$80

; 26: erDisk
; "disk write failed"

  DB $1E,"sk writ",$02,"fai",$0A,'d'+$80

; 27: erRel
; "not relocatable"

  DB $1B,$00,"locatab",$0A+$80

; 28: erBase
; "COM output selected. COM must start
; at 0100H."

  DB "COM ",$1A,"tpu",$03,"se",$0A,$05,"ed. COM mus",$03,$1C,"ar",$03,"a",$03,"0100H",'.'+$80

; 29: erBack
; "ORG goes backward"

  DB "ORG goes backwar",'d'+$80

; 30: erNeed
; "INIT and REMOVE required"

  DB "INIT ",$09,$01,"REMOVE ",$00,"qui",$00,'d'+$80

; 31: erForm
; "operands are not valid"

  DB "oper",$09,"ds a",$00," ",$1B,$19,"i",'d'+$80

; 32: erCond
; "unbalanced %IF"

  DB $1F,"b",$06,$09,"c",$0E,"%I",'F'+$80

; 33: an output or debug file
; marked read-only
; "read-only"

  DB $00,"ad-",$08,"l",'y'+$80

; 34: a source read failed
; "source read failed"

  DB "s",$1A,"rc",$02,$00,"a",$01,"fai",$0A,'d'+$80

; 35: a rename failed
; "rename failed"

  DB $00,"nam",$02,"fai",$0A,'d'+$80
