; FOR and NEXT, and fXpr and xpStat,
; the expression entry the other
; statements share. The loop state lives
; in run-time frames in the control
; arena, as in Microsoft BASIC, so NEXT
; may appear anywhere and finds its loop
; by variable when it runs. A frame
; holds the variable's cell, the body's
; address, the FOR line, the f32 limit
; and the f32 step, as fornext.asm in
; src/runtime describes.

; Code is emitted through emit, wordOut
; and ldHlw (RST 1, 2 and 5). Each
; advances POS and may write a record
; through the BDOS, so IX, IY and the
; alternates may change. Pass 1 writes
; nothing, but every sequence has the
; same length in both passes. xpEmpty
; emits the reset of the run-time slot
; top, so slot 0 is free again.

; Compile FOR with HL after its token.
; The variable is an f32 or integer
; scalar: an element is SYNTAX and a
; string TYPE MISMATCH, as is a string
; start, limit or step. The code stores
; the start, keeps the limit, then
; pushes the frame, whose return enters
; the body, so the body runs at least
; once. A missing = or TO is SYNTAX.
; Jumps on to the next statement. Main
; registers change.

tryFor:
  call nameKs    ; A = the kind
  ld (TARGTYPE),a
  ld a,(hl)
  cp '('         ; an array element
  jp z,synErr
  ld a,(TARGTYPE)
  ld (FORKIND),a
  cp 2           ; a string variable
  jp z,typErr
  ld a,(hl)
  cp $B2         ; the = token
  jp nz,synErr
  ld a,(FORKIND)
  call vCell     ; DE = its cell
  ld (FORCELL),de
  call forUse    ; the FOR module
  inc hl         ; past =
  call forShrt   ; a constant FOR?
  ld a,(FORKIND)
  or a           ; an integer?
  jr nz,forInt
  call fXpr      ; the start in slot 0
  ld (SRCCELL),de
  ld de,(FORCELL)
  ld (TARGCELL),de
  push hl        ; the source cursor
  ld a,(FORKIND)
  or a           ; an integer?
  jr nz,forStI
  call nCopyVal  ; variable = start
  jr forStD

; An integer variable takes the floor
; of the start, which must fit 16 bits
; or it is ILLEGAL QUANTITY.

forStI:
  ld de,(SRCCELL)
  rst $28        ; LD HL,start slot
  ld de,(FORCELL)
  call ldDew     ; LD DE,integer cell
  ld de,I6_TOI   ; CALL F32I16
  call i16Call

; The limit's parse resets the slot top
; before it, so the start's slot needs
; no reset of its own.

forStD:
  pop hl
  call expect    ; the TO token
  DB $A4
  call fXpr      ; the limit in slot 0
  push hl

; FORLIM copies the limit out of the
; slot at run time, so the step can
; use slot 0 after it. The step's parse,
; or forPushE without one, resets the
; slot top.

  rst $28        ; LD HL,limit slot
  ld de,FR_LIM   ; CALL FORLIM
  call forCall
  pop hl
  rst $20
  ld de,0        ; zero means STEP 1
  cp $A9         ; the STEP token?
  jr nz,forPushE
  inc hl         ; past STEP
  call fXpr      ; the step in slot 0

; The body starts with no slots in use.
; Resetting the slot top leaves the
; step's bytes in place for FORPUSH to
; copy.

forPushE:
  push hl
  push de        ; step slot or zero
  call xpEmpty
  pop de
  call ldDew     ; LD DE,step or zero
  ld de,(FORCELL)
  rst $28        ; LD HL,variable cell
  ld de,FR_PSH   ; CALL FORPUSH
  ld a,(FORKIND)
  or a           ; an f32 variable?
  jr z,forPshe
  ld de,FR_PSI   ; CALL FORPUSHI

forPshe:
  call forCall
  jp popNxt      ; next statement

; An integer variable's start and limit
; are stored as V% = value stores them,
; as words, so an integer sum needs no
; f32 work: the start in the variable,
; the limit in T0, made an f32 there for
; FORLIM. A value outside a word is
; ILLEGAL QUANTITY, as F32I16 makes it
; in the f32 form.

forInt:
  ld de,(FORCELL)   ; the start
  call forIVal   ; into the variable
  call expect    ; the TO token
  DB $A4
  push hl        ; the limit
  xor a          ; T0
  call fTAddr    ; DE = T0
  pop hl
  push de
  call forIVal   ; the limit there
  pop de         ; T0
  push hl        ; the source cursor
  ld a,$2A       ; LD HL,(T0)
  call emitW
  rst $18        ; PUSH HL
  DB 1,$E5
  pop hl
  rst $20
  ld de,0        ; zero means STEP 1
  cp $A9         ; the STEP token?
  jr nz,fiStep
  inc hl         ; past STEP
  call fXpr      ; the step in slot 0

; The slot reset, LD BC,step or zero,
; POP DE, the limit, LD HL,cell and
; CALL FORPUSHW.

fiStep:
  push hl        ; popNxt takes it back
  push de        ; step slot or zero
  call xpEmpty
  pop de
  ld a,$01       ; LD BC,step or zero
  call emitW
  rst $18        ; POP DE
  DB 1,$D1
  ld de,(FORCELL)
  rst $28        ; LD HL,variable cell
  ld de,FR_PSW   ; CALL FORPUSHW
  call forCall
  jp popNxt      ; next statement

; Store the integer value at HL, after
; spaces, in the cell DE, as pLet does
; for V% = value. HL after it. Main
; registers change.

forIVal:
  ld (TARGCELL),de  ; the place
  ld a,1         ; an integer
  ld (TARGTYPE),a
  rst $20        ; past spaces
  ld (XPSOURCE),hl  ; the value
  ld a,1         ; an integer store
  ld (PCTX),a
  call pRec      ; recorded
  jp pLetS       ; stored

; The short form, for an integer
; variable whose start is digits up to
; 32767, then TO and a limit of digits
; that ends the statement: the slot
; reset, CALL FORCONST, the cell, the
; start and the limit's f32, 12 bytes
; where the long form takes 45. The
; same values reach the same frame.
; Any other FOR returns with HL after
; the =, for the long form. Main
; registers change.

forShrt:
  ld a,(FORKIND)
  or a           ; an f32 variable?
  ret z
  push hl        ; the cursor after =
  rst $20
  call intDigS   ; DE = the start
  jr c,fsNo
  bit 7,d        ; past 32767?
  jr nz,fsNo
  ld (SRCCELL),de
  rst $20
  cp $A4         ; the TO token?
  jr nz,fsNo
  inc hl
  rst $20
  push hl        ; the limit's digits
  call intDigS
  pop de         ; DE = the first
  jr c,fsNo
  ld a,l
  sub e          ; their count
  ld b,a
  rst $20        ; the byte after
  or a           ; the line's end?
  jr z,fsYes
  cp ':'         ; the next statement?
  jr z,fsYes
  cp $CC         ; ELSE?
  jr nz,fsNo

; This is the whole statement: drop
; the cursor and the return, and keep
; the statement's end for popNxt.

fsYes:
  pop af         ; the cursor after =
  pop af         ; tryFor's return
  push hl        ; the statement's end
  ex de,hl       ; HL = the limit
  call nlParse   ; NlValue = its f32
  call xpEmpty   ; the slot reset
  ld de,FR_CON   ; CALL FORCONST
  call forCall
  ld de,(FORCELL)
  rst $10        ; the cell
  ld de,(SRCCELL)
  rst $10        ; the start
  call nlVOut    ; the limit
  jp popNxt      ; next statement

fsNo:
  pop hl         ; the cursor after =
  ret

; Compile NEXT with HL after its token.
; Bare NEXT closes the innermost loop.
; Each listed variable gets its own
; FORNEXT call, left to right, as NEXT
; I followed by NEXT J would. An element
; is SYNTAX. A variable with no open
; loop is NEXT WITHOUT FOR at run time.
; Jumps on to the next statement. Main
; registers change.

tryNext:
  call forUse    ; the FOR module
  call spendSt   ; no variable?
  jr z,nxBare

nxLoop:
  call nameKs    ; A = the kind
  ld b,a         ; kept for vCell
  ld a,(hl)
  cp '('         ; an array element
  jp z,synErr
  ld a,b         ; the kind
  call vCell     ; DE = its cell
  push hl
  call nxEmit    ; NEXT this variable
  pop hl
  rst $20
  cp ','         ; another variable?
  jp nz,nextStmt
  inc hl         ; past the comma
  rst $20
  jr nxLoop

nxBare:
  push hl        ; popNxt takes it back
  ld de,0        ; the innermost loop
  call nxEmit
  jp popNxt      ; next statement

; Emit LD HL,DE then CALL FORNEXT. DE is
; the variable's cell, or zero for the
; innermost loop. Main registers change.

nxEmit:
  rst $28        ; LD HL,cell or zero
  ld de,FR_NXT   ; CALL FORNEXT

; Emit a CALL to the FOR module's entry
; at offset DE, relocated by its base
; in NOUTFOR. Main registers change.

forCall:
  ld hl,(NOUTFOR)
  jp callRel     ; CALL base+DE

; Select the FOR module and what it
; needs: control frames, the transfer
; module that raises its errors, and the
; math groups below. Pass 1 records
; them. A later pass that asks for more
; is changed, as xpSelect. HL survives.

forUse:
  call setCtrl   ; frames need control

; FOR 128, conversions 64, compare 16,
; floor 8, the slot arena 4 and the
; binary core 1.

  push hl        ; the source cursor
  ld a,128+64+16+8+4+1
  call xpSelect
  pop hl         ; the source cursor
  ret

; Compile the expression at HL, after
; spaces, into slot 0. Return DE at the
; slot's value and HL after the
; expression. A string is TYPE MISMATCH,
; and a parser failure is its error, as
; xpStat. Main registers change.

fXpr:
  call fXprAny
  ld a,(XPRTYPE)
  or a           ; not a number?
  jp nz,typErr
  ret

; As fXpr, of either type, leaving the
; type in XPRTYPE: zero for a number.

fXprAny:
  rst $20
  ld (XPSOURCE),hl
  call pXpr      ; the pipeline: A = 0

; Turn parser status A into its error.
; 4 is a literal out of range, OVERFLOW,
; 1 SYNTAX and 3 a parser limit,
; capacity. Any other nonzero status is
; a form this compiler does not take,
; slice's "Not implemented". Zero
; returns with DE and HL unchanged.

xpStat:
  cp 4           ; a literal too large
  jp z,overR
  cp 1
  jp z,synErr
  cp 3
  jp z,capacity  ; a parser limit
  or a
  jp nz,slice    ; a form not taken
  ret
