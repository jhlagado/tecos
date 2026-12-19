; DEF FN and FN, the one-argument
; numeric form, through the runtime's
; FN_CALL, as BAZC's code calls it.
; Running DEF writes a body in the 18
; bytes the tokenizer keeps after DEF,
; and puts its address in the
; function's cell. The body begins as
; BAZC's does, PUSH DE, LD HL,(param),
; PUSH HL, LD HL,(param+2), PUSH HL, so
; that an ON ERROR trap puts the
; parameter back as it does in a
; compiled program. Then LD HL with the
; expression, LD BC with the parameter
; and JP fnBody.

; DEF FN name(param) = expression, HL
; at the 18 bytes. A string parameter is
; TYPE MISMATCH, another form SYNTAX.
; The tokeniser handles DEFINT, DEFSNG
; and DEFSTR.

xDef:
  ld (FnTpl),hl  ; the body's place
  ld de,18
  add hl,de      ; past it
  ld a,(hl)
  cp $D8         ; DEF CALL
  jp z,xdCall
  cp $A5         ; FN?
  jp nz,synErr
  inc hl
  ld a,(hl)
  cp BZVAR+6     ; the function
  jp nz,synErr
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ld (FnCellV),hl
  pop hl
  ld a,(hl)
  cp '('         ; the parameter
  jp nz,synErr
  inc hl
  ld a,(hl)
  cp BZVAR+2     ; a string?
  jp z,typeErr
  cp BZVAR       ; an f32 only
  jp nz,synErr
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ld (FnParV),hl
  pop hl
  call close     ; the bracket
  ld a,(hl)
  cp $B2         ; =
  jp nz,synErr
  inc hl         ; the expression
  push hl
  ex de,hl       ; DE = it
  ld hl,(FnTpl)  ; the body
  ld bc,(FnParV)
  ld (hl),$D5    ; PUSH DE
  inc hl
  call fnLdHl    ; LD HL,(param)
  inc bc
  inc bc         ; its high word
  call fnLdHl    ; LD HL,(param+2)
  dec bc
  dec bc         ; the parameter
  ld (hl),$21    ; LD HL,expression
  inc hl
  ld (hl),e      ; its low byte
  inc hl
  ld (hl),d      ; and high
  inc hl
  ld (hl),$01    ; LD BC,param
  inc hl
  ld (hl),c      ; its low byte
  inc hl
  ld (hl),b      ; and high
  inc hl
  ld (hl),$C3    ; JP fnBody
  inc hl
  ld de,fnBody   ; its low byte
  ld (hl),e
  inc hl
  ld (hl),d      ; and high
  ld hl,(FnCellV)
  ld de,(FnTpl)
  ld (hl),e      ; the body's address
  inc hl
  ld (hl),d
  pop hl         ; the expression

; On past it to the statement's end.

xdSkip:
  ld a,(hl)
  or a           ; the line's end?
  jp z,stmtEnd
  cp ':'         ; the statement's?
  jp z,stmtEnd
  cp $CC         ; ELSE?
  jp z,stmtEnd
  call tokSkip   ; past a token
  jr xdSkip

; Write LD HL,(BC) then PUSH HL at HL.
; Return HL past them. Only HL changes.

fnLdHl:
  ld (hl),$2A    ; LD HL,(nn)
  inc hl
  ld (hl),c
  inc hl         ; its high
  ld (hl),b
  inc hl
  ld (hl),$E5    ; PUSH HL
  inc hl
  ret

; FN name(x) in an expression: x into a
; new slot, then FN_CALL with the cell,
; which runs the body and leaves the
; value in that slot.

prFn:
  inc hl         ; past FN
  ld a,(hl)
  cp BZVAR+6     ; the function
  jp nz,synErr
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ex (sp),hl     ; kept, HL = source
  ld a,(hl)
  cp '('         ; its bracket
  jp nz,synErr
  call prbrack   ; DE = the argument
  rst $10        ; a number
  ex (sp),hl     ; HL = the cell
  call FN_CALL   ; the value in DE's
  pop hl         ; the source
  ret

; The body, from its JP: HL the
; expression, BC the parameter, and on
; the stack the parameter's two words
; and the argument's slot. The argument
; becomes the parameter, the expression
; is evaluated in a new slot and copied
; to the argument's, and the parameter
; is put back. Returns to FN_CALL.

fnBody:
  push bc        ; the parameter
  push hl        ; the expression
  ld hl,8
  add hl,sp      ; the argument's slot
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = it
  ex de,hl       ; HL = it
  ld d,b
  ld e,c         ; DE = the parameter
  ld bc,4
  ldir           ; the argument in it
  pop hl         ; the expression
  rst $08        ; DE = its value
  rst $10        ; a number
  ld hl,6
  add hl,sp      ; the argument's slot
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; HL = it
  ex de,hl       ; DE = it, HL = value
  ld bc,4
  ldir           ; the value there
  rst $20        ; its own slot freed
  pop bc         ; the parameter
  pop hl         ; its high word
  inc bc
  inc bc
  ld a,l
  ld (bc),a      ; put back
  inc bc
  ld a,h
  ld (bc),a
  dec bc         ; back to the
  dec bc
  dec bc         ; its low word
  pop hl
  ld a,l
  ld (bc),a      ; put back
  inc bc
  ld a,h
  ld (bc),a
  pop de         ; the argument's slot
  ret            ; to FN_CALL

FnCellV:  DW    0
FnParV:   DW    0

; Each call in progress keeps a frame on
; the CPU stack: the caller's frame, so
; the frames form a chain from context
; word 22, then the running flag's
; address. The body saves the parameter
; variable's old value just below it.
; An ON ERROR trap walks the chain to
; clear each flag and put each parameter
; back in RGFNUN.

; A body may use a whole source line.
; Its operators can recurse before
; they allocate any value slots. Leave
; room for the evaluator as well as
; the arithmetic and error routines.

FNROOM    EQU   2048

; Call the function whose cell is HL
; with its argument in the f32 slot DE.
; The body leaves the result in the
; same slot. Before the DEF has run the
; call is UNDEF'D FUNCTION. A function
; that calls itself, or a chain of calls
; too deep for the CPU stack, is OUT OF
; MEMORY, which is where the reference's
; endless recursion ends up. Both go
; through GORAIS and never return.
; Main registers change.

FN_CALL:
  ld c,(hl)      ; BC = the body
  inc hl
  ld b,(hl)
  inc hl         ; the running flag
  ld a,b
  or c           ; has its DEF run?
  jp z,clunDef
  ld a,(hl)
  or a           ; already running?
  jp nz,outMem

; Keep FNROOM bytes below this call
; for the evaluator and its helpers.

  push de        ; argument slot
  push hl        ; running flag
  ld de,BzStack+FNROOM
  ld hl,0
  add hl,sp      ; SP now
  or a           ; for the SBC
  sbc hl,de      ; below the floor?
  pop hl
  pop de
  jp c,outMem
  ld (hl),1      ; running now
  push hl        ; its flag

; The frame: the caller's frame, then
; the running flag. The body saves the
; parameter just below it.

  ld hl,(RT_CTX+22)
  push hl
  ld (RT_CTX+22),sp
  ld h,b
  ld l,c         ; HL = the body
  call FNJUMP    ; DE = argument slot
  pop hl         ; the caller's frame
  ld (RT_CTX+22),hl
  pop hl
  ld (hl),0      ; finished
  ret

; A CALL to here enters the body at HL
; with the return to FN_CALL stacked.

FNJUMP:
  jp (hl)        ; enter the body
