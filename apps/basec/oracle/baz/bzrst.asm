; Point RST 1 to 5 at the calls made
; most while the program runs, as BAZC
; points them at a compiled program's:
; RST 1 expr, RST 2 numTop, RST 3
; varCell, RST 4 dropSlot and RST 5 the
; jump to stmtEnd. The runtime gives
; them back at every exit and around
; each BDOS call, as for a compiled
; program. The tokenizer and TED's file
; work use none of them. Main registers
; change.

rstSet:
  ld hl,RstTab   ; the routines
  ld de,8        ; RST 1
  ld b,5         ; five of them

rsLoop:
  ld a,$C3       ; JP
  ld (de),a      ; then its address
  inc de
  ld a,(hl)      ; its address
  ld (de),a
  inc hl         ; its low byte
  inc de
  ld a,(hl)
  ld (de),a      ; and high
  inc hl
  ld a,e
  add a,6        ; the next vector
  ld e,a
  djnz rsLoop
  ret

; RST 5's routine: the jump to stmtEnd,
; the return the RST pushed dropped.

rstEnd:
  pop af         ; not returned to
  jp stmtEnd

RstTab:   DW    expr,numTop,varCell
          DW    dropSlot,rstEnd

; Each statement's routine, for tokens
; 80h to A3h, notImpl for those BAZ
; does not run.

StmtTab:  DW    xEnd,xFor,xNext,xData
          DW    notImpl,xInput,xDim
          DW    xRead,xLetV,xGoto
          DW    notImpl,xIfInt,xRest
          DW    xGosub,xReturn,notImpl
          DW    xEnd,xOn,xWait,notImpl
          DW    notImpl,notImpl,xDef
          DW    xPoke,notImpl,xPrint
          DW    notImpl,notImpl,notImpl
          DW    notImpl,notImpl,notImpl
          DW    notImpl,xGet,notImpl
          DW    notImpl

; CLS: ESC [2J ESC [H, as BAZC's code
; prints, then column 0.

xcls:
  push hl
  ld hl,Clsseq   ; the sequence
  ld b,CLSLEN
  call RT_PRINT
  xor a          ; column 0
  ld (RT_COL),a
  pop hl
  rst $28

; RANDOMIZE n seeds RND from n made
; negative, as BAZC's code does it, and
; RANDOMIZE alone is RANDOM.

xRandZ:
  ld a,(hl)
  or a           ; the line's end?
  jr z,xrAnd
  cp ':'         ; the statement's?
  jr z,xrAnd
  cp $CC         ; ELSE?
  jr z,xrAnd
  rst $08        ; DE = the seed
  rst $10        ; a number
  push hl
  ex de,hl       ; HL = it
  push hl
  inc hl
  inc hl
  inc hl         ; sign and exponent
  set 7,(hl)     ; made negative
  pop hl
  ld a,1         ; RND
  call RN_FN     ; seeded
  pop hl
  rst $20
  rst $28

; RANDOM: the R register mixed into the
; top byte of RND's state.

xrAnd:
  ld a,r         ; a varying byte
  push hl
  ld hl,RT_CTX+27
  xor (hl)       ; mixed in
  ld (hl),a
  pop hl
  rst $28

Clsseq:   DB    27,"[2J",27,"[H"
CLSLEN    EQU   $-Clsseq

; END and STOP, with nothing after them,
; else SYNTAX, as BAZC has it.

xEnd:
  call atEnd     ; the statement's end?
  jp nz,synErr
  jp RT_EXIT     ; status 0

; Z when HL is at the statement's end:
; the line's, a colon or ELSE. Only AF
; changes.

atEnd:
  ld a,(hl)
  or a           ; the line's end?
  ret z
  cp ':'         ; a colon?
  ret z
  cp $CC         ; ELSE?
  ret

; Step HL past the token there, with its
; operands. Only AF and HL change.

tokSkip:
  ld a,(hl)
  inc hl         ; past the token
  cp $81         ; FOR and GOSUB keep
  jr z,tsBody    ; nine bytes after
  cp $8D
  jr z,tsBody
  cp $96         ; DEF keeps 18
  jr z,tsDef
  cp 9           ; a register, one
  jr z,tsOne     ; byte after it
  cp BZVAR       ; a name: its slot
  ret c
  cp BZINT       ; 01h to 07h
  jr c,tsOne
  jr z,tsTwo     ; a whole number
  cp BZLADDR     ; a line's address
  jr z,tsTwo
  cp BZSTR       ; 0Ah to 0Ch: a
  ret c          ; length and bytes
  cp BZNUM+1
  jr c,tsLen
  cp BZF32       ; 0Eh: the same
  ret nz         ; any other byte

tsLen:
  push de
  ld e,(hl)      ; the length
  ld d,0
  inc hl
  add hl,de      ; past the bytes
  pop de
  ret

tsBody:
  push de
  ld de,9        ; past the nine
  add hl,de
  pop de
  ret

tsDef:
  push de
  ld de,18       ; past the eighteen
  add hl,de
  pop de
  ret

tsTwo:
  inc hl         ; two bytes

tsOne:
  inc hl         ; one byte
  ret

; A line number above 32767, kept as
; text after 0Ch and its length: its
; line found each time, as it is not
; written over. Return HL at its header.
; No such line, or text that is not
; digits, is UNDEF'D STATEMENT. AF, BC
; and DE change.

lrText:
  inc hl
  ld b,(hl)      ; its length
  ld de,0        ; the number

lrtLoop:
  inc hl
  ld a,(hl)
  sub '0'        ; a digit?
  cp 10
  jp nc,unDefErr
  push hl
  ld h,d
  ld l,e         ; HL = the number
  add hl,hl      ; times 2
  add hl,hl      ; times 4
  add hl,de      ; times 5
  add hl,hl      ; times 10
  ld e,a
  ld d,0
  add hl,de      ; plus the digit
  ex de,hl       ; DE = the number
  pop hl
  djnz lrtLoop
  call findLine  ; HL = its header
  jp c,unDefErr
  ret
