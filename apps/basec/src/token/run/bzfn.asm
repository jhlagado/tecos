; DEF FN and FN, the one-argument
; numeric form. The four-byte cell of a
; function holds the address of its
; expression, 0 before its DEF has run,
; and a flag that is 1 while it runs.
; The expression follows its parameter's
; slot, a bracket and =, so the address
; gives the parameter too. The 18 bytes
; that the tokeniser keeps after DEF are
; for DEF CALL.

; DEF FN name(param) = expression, HL
; at the 18 bytes. A string parameter is
; TYPE MISMATCH, another form SYNTAX.
; The tokeniser handles DEFINT, DEFSNG
; and DEFSTR.

xDef:
  ld (FnTpl),hl  ; for DEF CALL
  ld de,18
  add hl,de      ; past them
  ld a,(hl)
  cp $D8         ; DEF CALL
  jp z,xdCall
  cp $A5         ; FN?
  jp nz,synErr
  call fnName    ; DE = its cell
  jp nz,synErr
  inc hl
  ld a,(hl)      ; the parameter
  cp BZVAR+2     ; a string?
  jp z,typeErr
  cp BZVAR       ; an f32 only
  jp nz,synErr
  inc hl
  inc hl         ; past its slot
  call close     ; the bracket
  ld a,$B2       ; =
  call expect
  ex de,hl       ; DE = expression
  ld (hl),e      ; kept in the cell
  inc hl
  ld (hl),d
  ex de,hl

; On past it to the statement's end.

  jp inSLoop

; The name after the token at HL, marker
; 07h and its slot: return DE its cell
; and HL after it, with Z if a bracket
; is there. Another marker is SYNTAX.
; nameAt has HL at the marker. AF
; changes.

fnName:
  inc hl
nameAt:
  ld a,(hl)
  cp BZVAR+6
  jp nz,synErr
  inc hl
  ld a,(hl)      ; its slot
  inc hl
  push hl
  rst $18        ; HL = its cell
  ex de,hl
  pop hl
  ld a,(hl)
  cp '('
  ret

; HL = the cell of the parameter of the
; expression at HL. AF changes.

fnParam:
  dec hl         ; back past =
  dec hl         ; and the bracket
  dec hl
  ld a,(hl)      ; its slot
  rst $18
  ret

; FN name(x) in an expression. The
; argument is worked out in a new slot
; and becomes the parameter, while the
; stack keeps the old value. The value
; of the expression, in the slot after
; it, then takes the argument's place.
; Before the DEF has run the call is
; UNDEF'D FUNCTION. A function calling
; itself is OUT OF MEMORY, and so is a
; chain of calls too deep for the stack,
; which nested finds.

prFn:
  call fnName    ; DE = its cell
  jp nz,synErr
  push de
  call prbrack   ; the argument
  call numTop    ; a number
  ex (sp),hl     ; HL = the cell
  ld c,(hl)      ; BC = expression
  inc hl
  ld b,(hl)
  inc hl         ; the running flag
  ld a,b
  or c           ; has its DEF run?
  jp z,clunDef
  ld a,(hl)
  or a           ; already running?
  jp nz,outMem
  ld (hl),1      ; running now

; A frame on the stack: the frame of the
; caller, then the flag's address. The
; frames form a chain from context word
; 22. The parameter's old value lies in
; the four bytes below its frame.

  push hl
  ld hl,(RT_CTX+22)
  push hl
  ld (RT_CTX+22),sp
  ld h,b
  ld l,c
  call fnParam   ; HL = parameter
  inc hl
  inc hl
  inc hl
  ld d,(hl)
  dec hl
  ld e,(hl)
  dec hl
  push de        ; its high word
  ld d,(hl)
  dec hl
  ld e,(hl)
  push de        ; and its low
  push bc        ; the expression
  call topPay    ; DE = argument
  ex de,hl
  call copy4     ; the parameter now
  pop hl
  rst $08        ; DE = the value
  call numTop    ; a number
  call atEnd     ; and nothing more
  jp nz,synErr
  ex de,hl       ; HL = it
  rst $20        ; its slot freed
  call topPay    ; the argument's
  call copy4     ; has the value
  call fnUndo
  pop hl         ; the old value
  pop hl
  pop hl         ; the frame
  pop hl
  pop hl         ; the source
  ret

; Undo the newest call in progress:
; clear its flag, put the parameter back
; and go to the frame of its caller. The
; stack is left as it is. Main registers
; change.

fnUndo:
  ld hl,(RT_CTX+22)
  ld e,(hl)
  inc hl
  ld d,(hl)      ; the caller's frame
  inc hl
  ld (RT_CTX+22),de
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the flag
  ex de,hl
  ld (hl),0      ; not running
  dec hl
  ld a,(hl)
  dec hl
  ld l,(hl)
  ld h,a         ; HL = expression
  call fnParam   ; HL = parameter
  ex de,hl       ; DE = it
  ld bc,-7       ; below the frame
  add hl,bc
  jp copy4
