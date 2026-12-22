; Point RST 1 to 5 at the calls made
; most while the program runs, as BAZC
; points them at a compiled program's:
; RST 1 expr, RST 2 numTop, RST 3
; varCell, RST 4 dropSlot and RST 5 the
; jump to stmtEnd. The runtime gives
; them back at every exit and around
; each BDOS call, as for a compiled
; program. The tokeniser leaves the
; vectors alone. Main registers change.

; Each statement's routine, for tokens
; 80h to 99h, notImpl for those BAZ
; does not run.

StmtTab:  DW    xEnd,xFor,xNext,xData
          DW    xInFile,xInput,xDim
          DW    xRead,xLetV,xGoto
          DW    notImpl,xIfInt,xRest
          DW    xGosub,xReturn,nextLine
          DW    xEnd,xOn,xWait,notImpl
          DW    notImpl,notImpl,xDef
          DW    xPoke,xPrFile,xPrint

xcls:
  push hl
  call clrScr
  pop hl
  rst $28
clrScr:
  ld hl,Clear    ; without its $
  ld b,7
  call RT_PRINT
  xor a          ; column 0
  ld (RT_COL),a
  ret

; RANDOMIZE n seeds RND from n made
; negative, as BAZC's code does it, and
; RANDOMIZE alone is RANDOM.

xRandZ:
  call atEnd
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
  ld hl,Seed+3
  xor (hl)       ; mixed in
  ld (hl),a
  pop hl
  rst $28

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
