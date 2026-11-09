; Level II statements (BZ-31): CLS,
; OUT, RANDOMIZE, RANDOM, DEFINT,
; DEFSNG, DEFSTR, ON ERROR and RESUME,
; with V2's POKE and PRINT's TAB( and
; SPC(.

; CLS clears the screen and homes the
; cursor with ESC [2J ESC [H, which the
; TEC-OS video terminal and a serial
; terminal both obey, then puts PRINT's
; column back to 0. Main registers
; change.

TRYCLS:
  push hl        ; source cursor
  ld hl,CLSSEQ   ; the sequence
  ld (LITPTR),hl
  ld a,CLSLEN    ; its length
  ld (LITLEN),a
  call GENLIT    ; printed as text

; Emit XOR A, LD (column),A.

  call EMITS
  DB 2,175,$32
  ld de,RT_COL
  call RTWORD    ; the console's column
  pop hl
  jp NEXTSTMT

; OUT port,value, each a checked byte,
; with HL after OUT. Main registers
; change.

TRYOUT:
  call OUTARG    ; A = the port
  ld a,$F5       ; PUSH AF
  call EMIT
  call SPACES
  cp ','         ; then the value
  jp nz,SYNERR
  inc hl         ; past the comma
  call OUTARG    ; A = the value

; Emit POP BC: B = port, LD C,B, OUT
; (C),A, second byte.

  call EMITS
  DB 4,$C1,$48,$ED,$79
  jp NEXTSTMT

; Emit the expression at HL as a checked
; byte in A at run time. Return HL after
; it. Main registers change.

OUTARG:
  call FXPR      ; to slot 0
  push hl        ; source cursor
  ld a,1         ; errors use transfer
  ld (MODGO),a
  ld a,64+8      ; the conversions
  call XPSELECT
  xor a          ; slot 0
  call XPBYTE    ; checked in place
  ld a,$3A       ; LD A,(slot)
  call EMIT
  xor a          ; slot 0
  call XPSLOT    ; DE = its payload
  call WORDOUT
  call XPEMPTY   ; release the slot
  pop hl
  ret

; RANDOMIZE n seeds RND from n, as
; RND(-n) does. RANDOMIZE alone, and
; RANDOM, mix the R register into the
; state as RND(0) does. Main registers
; change.

TRYRANDZ:
  call SPACES
  call ENDST     ; no seed given?
  jr z,TRYRAND
  call FXPR      ; the seed to slot 0
  push hl        ; source cursor
  push de        ; its payload
  call MFUSE     ; the maths module
  pop de
  ld a,$21       ; LD HL,slot+3
  call EMIT
  push de        ; the payload
  inc de
  inc de
  inc de         ; sign and exponent
  call WORDOUT
  pop de

; Emit SET 7,(HL): negative, second
; byte, LD HL,slot.

  call EMITS
  DB 3,$CB,$FE,$21
  call WORDOUT

; Emit LD A,1: RND, RND's number, CALL
; MF_FN.

  call EMITS
  DB 3,$3E,1,$CD
  ld hl,(NOUTMF)
  ld de,MF_ENT
  add hl,de      ; relocated entry
  ex de,hl
  call WORDOUT
  call XPEMPTY   ; release the slot
  pop hl
  jp NEXTSTMT

TRYRAND:
  push hl        ; source cursor

; Emit LD A,R, second byte, LD
; HL,state+3.

  call EMITS
  DB 3,$ED,$5F,$21
  ld de,RT_CTX+27
  call RTWORD    ; the state's top byte

; Emit XOR (HL), LD (HL),A.

  call EMITS
  DB 2,$AE,$77
  pop hl
  jp NEXTSTMT

; DEFINT, DEFSNG and DEFSTR, with HL at
; INT or the S after DEF, then letters
; and ranges such as A-C. Names later in
; the source take the kind given their
; first letter; nothing is emitted. Main
; registers change.

DEFINT:
  ld c,1         ; integer
  jr DEFNEXT

DEFS:
  inc hl         ; past the S
  ld c,2         ; STR: a string
  ld de,$5254    ; R and T
  ld a,(hl)
  cp e           ; T?
  jr z,DEFS2
  ld c,0         ; SNG: f32
  ld de,$474E    ; G and N
  cp e           ; N?
  jp nz,SYNERR

DEFS2:
  inc hl
  ld a,(hl)
  cp d           ; R or G
  jp nz,SYNERR

DEFNEXT:
  inc hl         ; past the spelling

DEFLIST:
  call DEFLET    ; A = first letter
  ld b,a
  ld e,a         ; the last, so far
  call SPACES
  cp $AB         ; a range?
  jr nz,DEFSET
  inc hl         ; past the minus
  call DEFLET    ; A = its last letter
  ld e,a
  cp b           ; in order?
  jp c,SYNERR

DEFSET:
  push hl        ; source cursor
  ld a,e
  sub b          ; letters in it
  inc a
  ld e,b
  ld d,0         ; first letter
  ld hl,DEFTAB
  add hl,de      ; its entry
  ld b,a         ; letters to set

DEFFILL:
  ld (hl),c      ; the kind
  inc hl
  djnz DEFFILL
  pop hl
  call SPACES
  cp ','         ; another range?
  jp nz,NEXTSTMT
  inc hl         ; past the comma
  jr DEFLIST

; Return A, 0 to 25, for the letter at
; HL after spaces, and HL past it.
; Anything else is SYNTAX. A and HL
; change.

DEFLET:
  call SPACES
  sub 'A'        ; a letter?
  jp c,SYNERR
  cp 26
  jp nc,SYNERR
  inc hl         ; past it
  ret

; ON ERROR GOTO line, with HL at the ERR
; token: ERROR is ERR then OR. Line 0
; disarms the trap; another must exist.
; The arena's base goes with it, so the
; trap can empty the arena.
; Main registers change.

TRYONERR:
  inc hl         ; past ERR
  call SPACES
  cp $B0         ; OR
  jp nz,SYNERR
  inc hl
  call SPACES
  cp $89         ; GOTO
  jp nz,SYNERR
  inc hl
  call ERLINE    ; DE = the line
  ld a,d
  or e           ; line 0?
  call nz,ONDLOOK
  call LDHLW     ; LD HL,handler
  ld a,$22       ; LD (trap),HL
  ld de,GOTRAP
  call EMITGO
  ld de,(NOUTEVL)
  call LDHLW     ; LD HL,arena base
  ld a,$22       ; LD (GOEVL),HL
  ld de,GOTRAP+2
  call EMITGO
  jp NEXTSTMT

; RESUME line goes to the line, as GOTO
; does. RESUME alone and RESUME NEXT are
; SYNTAX. Main registers change.

TRYRESUM:
  push hl        ; at the number
  call ERLINE    ; one is required
  pop hl
  jp TRYGOTO

; Return DE, the line number at HL after
; spaces, and HL after it. Select the
; transfer module. No digits, or one
; too large, is SYNTAX. Main registers
; change.

ERLINE:
  ld a,1         ; the trap lives there
  ld (MODGO),a
  call SPACES
  cp '0'         ; a digit?
  jp c,SYNERR
  cp '9'+1
  jp nc,SYNERR
  call EDLINE    ; DE = the line
  jp c,SYNERR
  ret

; POKE address,value with HL after POKE:
; the address is -32768 to 65535 and
; the value a checked byte. Main
; registers change.

TRYPOKE:
  call FXPR      ; the address
  push hl
  ld a,1         ; errors use transfer
  ld (MODGO),a
  ld a,64+8      ; the conversions
  call XPSELECT
  xor a          ; slot 0
  call XPSLOT    ; DE = its payload
  push de
  call LDHLW     ; LD HL,slot

; Emit LD D,H, LD E,L, CALL F32ADR.

  call EMITS
  DB 3,$54,$5D,$CD
  ld hl,(NOUTI16)
  ld de,I6_ADR
  add hl,de      ; relocated entry
  ex de,hl
  call WORDOUT
  pop de
  ld a,$2A       ; LD HL,(slot)
  call EMITW
  ld a,$E5       ; PUSH HL: address
  call EMIT
  call XPEMPTY   ; release the slot
  pop hl
  call SPACES
  cp ','         ; then the value
  jp nz,SYNERR
  inc hl         ; past the comma
  call OUTARG    ; A = the value

; Emit POP HL, LD (HL),A.

  call EMITS
  DB 2,$E1,$77
  jp NEXTSTMT

; TAB(n) or SPC(n) in a PRINT list, with
; HL at the token A. n is a checked
; byte. TAB moves to column n, printing
; nothing when PRINT is past it; SPC
; prints n spaces. A semicolon is
; implied after either. Main registers
; change.

PRTAB:
  push af        ; TAB or SPC
  inc hl         ; past the token
  push hl        ; the argument
  ld b,1         ; its bracket open

PTSCAN:
  ld a,(hl)
  or a           ; no closing bracket
  jp z,SYNERR
  inc hl
  cp 34          ; a quoted string
  jr z,PTQUOTE
  cp '('         ; deeper
  jr nz,PTCLOSE
  inc b
  jr PTSCAN

PTQUOTE:
  ld a,(hl)
  or a           ; unclosed
  jp z,SYNERR
  inc hl
  cp 34          ; its end
  jr nz,PTQUOTE
  jr PTSCAN

PTCLOSE:
  cp ')'         ; shallower
  jr nz,PTSCAN
  djnz PTSCAN
  dec hl         ; at the bracket
  ld (hl),0      ; cut the source
  ld (PTCUT),hl
  pop hl         ; the argument
  call OUTARG    ; A = n at run time
  ld a,(hl)
  or a           ; the whole of it?
  jp nz,SYNERR
  ld hl,(PTCUT)
  ld (hl),')'    ; put the bracket back
  inc hl         ; past it
  pop af         ; TAB or SPC
  push hl        ; source cursor
  push af
  call SPRUN     ; the spaces
  ld a,$47       ; LD B,A
  call EMIT
  pop af
  cp $A6         ; SPC?
  jr z,PTSPC
  ld a,$3A       ; LD A,(column)
  ld de,RT_COL
  call EMITRT

; Emit SUB B, JR NC,past the loop, NEG:
; spaces wanted, LD B,A.

  call EMITS
  DB 6,$90,$30,15,$ED,$44,$47
  jr PTLOOP

PTSPC:

; Emit OR A: no spaces?, JR Z,past the
; loop.

  call EMITS
  DB 3,$B7,$28,12

; Print B spaces, one at a time.

PTLOOP:

; Emit PUSH BC, LD HL,a space.

  call EMITS
  DB 2,$C5,$21
  ld de,(PRSPACE)
  call WORDOUT

; Emit LD B,1, CALL counted print.

  call EMITS
  DB 3,$06,1,$CD
  ld de,RT_PRINT
  call RTWORD

; Emit POP BC, DJNZ back.

  call EMITS
  DB 3,$C1,$10,$F4
  pop hl         ; source cursor
  jp SEMIAFT
CLSSEQ:   DB    27,"[2J",27,"[H"
CLSLEN    EQU   $-CLSSEQ
