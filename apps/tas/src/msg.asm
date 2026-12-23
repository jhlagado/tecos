; The messages. msgOut prints number A,
; counting along the list.

; msgOut prints message A, from 1.

msgOut:
  ld b,a
  ld hl,Msgs

; msgFind passes B-1 strings at HL,
; then prints the next.

msgFind:
  dec b
  jr z,msgShow

.skip:
  bit 7,(hl)     ; Bit 7 marks each
                 ; string's last byte.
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
; below 32 the string it stands for,
; which may hold such codes again.

msgTok:
  cp 32
  jp nc,prCh
  inc a          ; Counted from 1.
  ld b,a
  ld hl,MsgDict
  jr msgFind

; The strings, code 0 first. The tool
; tools/msgs.mjs writes them and each
; message's DB line from the text in its
; comment: change the text, then run it.

MsgDict:
; $00: "expected "
  DB "expec",$17,$1F+$80
; $01: " instruction or "
  DB " ",$18,"structi",$1A," ",$1D,' '+$80
; $02: "directive"
  DB "di",$16,"ctiv",'e'+$80
; $03: "invalid "
  DB $18,"v",$1B,"i",$1F+$80
; $04: " out of range"
  DB " ",$11,"r",$19,"g",'e'+$80
; $05: "defined"
  DB "def",$18,"e",'d'+$80
  DB "no",$1E+$80   ; $06: "not "
; $07: "expression"
  DB "exp",$16,"ssi",$1A+$80
; $08: "private label "
  DB "priva",$17,$0A,' '+$80
; $09: " global label"
  DB " glob",$1B,$0A+$80
  DB " labe",'l'+$80  ; $0A: " label"
  DB "symbo",'l'+$80  ; $0B: "symbol"
; $0C: "before "
  DB "befo",$16,' '+$80
; $0D: "include"
  DB $18,"clud",'e'+$80
; $0E: "e too long"
  DB "e",$12,"l",$1A,'g'+$80
; $0F: " too deep"
  DB $12,"dee",'p'+$80
; $10: " failed"
  DB " fai",$1C,'d'+$80
; $11: "out of "
  DB "ou",$1E,"of",' '+$80
  DB " too",' '+$80  ; $12: " too "
  DB "know",'n'+$80  ; $13: "known"
  DB $16,"a",'d'+$80  ; $14: "read"
  DB "PUT",'.'+$80  ; $15: "PUT."
  DB "r",'e'+$80    ; $16: "re"
  DB "t",'e'+$80    ; $17: "te"
  DB "i",'n'+$80    ; $18: "in"
  DB "a",'n'+$80    ; $19: "an"
  DB "o",'n'+$80    ; $1A: "on"
  DB "a",'l'+$80    ; $1B: "al"
  DB "l",'e'+$80    ; $1C: "le"
  DB "o",'r'+$80    ; $1D: "or"
  DB "t",' '+$80    ; $1E: "t "
  DB "d",' '+$80    ; $1F: "d "

; Messages follow the error numbers in
; err.asm. Bit 7 marks the last byte of
; each message.

Msgs:

; 1: erUse
; "usage: TAS INPUT.ASM [OUTPUT.TYP]"

  DB "usage: TAS IN",$15,"ASM [OUT",$15,"TYP",']'+$80

; 2: erBeg
; "expected a label, instruction or
; directive"

  DB $00,"a",$0A,",",$01,$02+$80

; 3: erUnk
; "unknown instruction or directive"

  DB "un",$13,$01,$02+$80

; 4: erLong
; "name too long"

  DB "nam",$0E+$80

; 5: erNum
; "invalid number"

  DB $03,"numbe",'r'+$80

; 6: erStr
; "invalid string or character"

  DB $03,"str",$18,"g ",$1D," charac",$17,'r'+$80

; 7: erExpr
; "expected an expression"

  DB $00,$19," ",$07+$80

; 8: erRng
; "value out of range"

  DB "v",$1B,"ue",$04+$80

; 9: erFwd
; "forward reference too complex"

  DB "f",$1D,"war",$1F,$16,"fe",$16,"nce",$12,"comp",$1C,'x'+$80

; 10: erKnow
; "must be known here"

  DB "mus",$1E,"be ",$13," he",$16+$80

; 11: erDup
; "symbol already defined"

  DB $0B," ",$1B,$14,"y ",$05+$80

; 12: erUnd
; "undefined symbol"

  DB "un",$05," ",$0B+$80

; 13: erPriv
; "private label not defined before this
; global label"

  DB $08,$06,$05," ",$0C,"this",$09+$80

; 14: erScop
; "private label before any global
; label"

  DB $08,$0C,$19,"y",$09+$80

; 15: erFar
; "relative jump out of range"

  DB $16,"lative jump",$04+$80

; 16: erText
; "unexpected text"

  DB "un",$00,$17,"x",'t'+$80

; 17: erFull
; "out of memory"

  DB $11,"mem",$1D,'y'+$80

; 18: erLine
; "line too long"

  DB "l",$18,$0E+$80

; 19: erFile
; "cannot read file"

  DB "c",$19,$06,$14," fi",$1C+$80

; 20: erIncl
; "invalid %INCLUDE"

  DB $03,"%INCLUD",'E'+$80

; 21: erCyc
; "include cycle"

  DB $0D," cyc",$1C+$80

; 22: erInc2
; "includes too deep"

  DB $0D,"s",$0F+$80

; 23: erDir
; "directive not supported"

  DB $02," ",$06,"supp",$1D,$17,'d'+$80

; 24: erDiv0
; "division by zero"

  DB "divisi",$1A," by zer",'o'+$80

; 25: erDeep
; "expression too deep"

  DB $07,$0F+$80

; 26: erDisk
; "disk write failed"

  DB "disk wri",$17,$10+$80

; 27: erRel
; "not relocatable"

  DB $06,$16,"locatab",$1C+$80

; 28: erBase
; "COM output selected. COM must start
; at 0100H."

  DB "COM outpu",$1E,"se",$1C,"c",$17,"d. COM mus",$1E,"star",$1E,"a",$1E,"0100H",'.'+$80

; 29: erBack
; "ORG goes backward"

  DB "ORG goes backwar",'d'+$80

; 30: erNeed
; "INIT and REMOVE required"

  DB "INIT ",$19,$1F,"REMOVE ",$16,"qui",$16,'d'+$80

; 31: erForm
; "operands are not valid"

  DB "oper",$19,"ds a",$16," ",$06,"v",$1B,"i",'d'+$80

; 32: erCond
; "unbalanced %IF"

  DB "unb",$1B,$19,"ce",$1F,"%I",'F'+$80

; 33: an output or debug file
; marked read-only
; "read-only"

  DB $14,"-",$1A,"l",'y'+$80

; 34: a source read failed
; "source read failed"

  DB "source ",$14,$10+$80

; 35: a rename failed
; "rename failed"

  DB $16,"name",$10+$80
