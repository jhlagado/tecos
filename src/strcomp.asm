; Simple string assignment and display:
; a literal or a string variable copied
; into a string variable, and a string
; variable printed. A string variable's
; cell is a three-byte descriptor, the
; length and then a pointer to the
; bytes. A literal's bytes stay in the
; program image, so none of these forms
; allocates. Every other form goes to
; the expression compiler.

; The GEN routines and vPrint emit code
; through emit, wordOut, emitW and emits
; (RST 1, 2, 6 and 3). Each advances POS
; and the output record, and a full
; record is written through the BDOS, so
; IX, IY and the alternate registers may
; change. Pass 1 writes nothing, and its
; cell addresses are still zero, but
; every sequence has the same length in
; both passes, so the layout agrees.

; Scan the quoted literal at HL: set
; LITPTR to its first byte, LITLEN to
; its length, and return HL after the
; closing quote. A literal left open
; ends with the line, as the reference
; allows. A line holds at most 255
; bytes, so the length fits in B.
; A, B and HL change.

qLit:
  inc hl         ; past the open quote

; The literal's first byte.

  ld (LITPTR),hl
  ld b,0         ; no bytes yet

qlScan:
  ld a,(hl)      ; next source byte
  or a           ; the line's end?
  jr z,qlEnd
  cp 34          ; the closing quote?
  jr z,qlClose
  inc hl         ; part of the literal
  inc b
  jr qlScan

qlClose:
  inc hl         ; past the quote

qlEnd:
  ld a,b         ; the byte count
  ld (LITLEN),a
  ret

; Compile an assignment, with HL at the
; target's name, past LET if it is
; written. The target's cell is bound
; first. The fast paths below emit the
; store directly: a numeric literal, a
; signed one too, into a number, and a
; literal or variable into a string.
; Integer targets go to exprLet, and so
; does any value with an operator, a
; bracket, NOT, a function or a sign
; before a variable.
; Jumps on to the next statement. Main
; registers change.

tryLet:
  ld (ARSTART),hl
  call nameKs    ; A = the target kind
  ld (TARGTYPE),a
  ld a,(hl)      ; a bracket makes it
  cp '('         ; an array element
  jp z,tryArLet
  ld a,(TARGTYPE)
  ld a,(hl)
  cp $B2         ; the = token
  jp nz,slice
  ld a,(TARGTYPE)
  call vCell     ; DE = the target cell
  ld (TARGCELL),de
  inc hl         ; past =
  rst $20

; The value's source, which exprLet
; parses again from the start.

  ld (XPSOURCE),hl
  cp 34          ; a string literal?
  jp z,vAssLit

; An integer target floors its value,
; which only the expression path does,
; unless intLet finds a form it can
; compile as 16-bit code.

  ld a,(TARGTYPE)
  cp 1           ; an integer target?
  jp z,intLet
  call nGetLit   ; a numeric literal?
  cp 2           ; no: maybe a name
  jr z,vAssName
  or a           ; 1 is out of range
  jp nz,overR
  call xpHasOp   ; an operator follows,
  jp nz,exprLet  ; so precedence counts
  call vBound    ; nothing else follows
  ld a,(TARGTYPE)
  or a           ; a number into a
  jp nz,typErr   ; string is refused
  call nGenVal   ; store the f32 value
  jp nextStmt

; The value is not a literal. A sign
; before it, a bracket, NOT or a
; function all need the expression
; compiler.

vAssName:
  ld a,(NUNARY)  ; a sign was read?
  or a
  jp nz,exprLet
  ld a,(hl)
  cp '('         ; a bracket
  jp z,exprLet
  cp $A8         ; NOT
  jp z,exprLet
  call isFunc    ; a function?
  jp c,exprLet

; A variable. A number goes through the
; expression path too, which loads it
; with the check for an invalid value.
; Only a string variable is copied here.

vaNofUnc:
  call nameKey   ; A = its kind
  jp c,slice
  ld (RHSTYPE),a
  ld a,(hl)
  cp '('         ; an array element
  jp z,exprLet
  ld a,(RHSTYPE)
  cp 2           ; a string?
  jp nz,exprLet
  call vCell     ; DE = its cell
  ld (SRCCELL),de
  call xpHasOp   ; an operator follows?
  jp nz,exprLet
  call vBound    ; nothing else follows
  ld a,(RHSTYPE)
  ld c,a
  ld a,(TARGTYPE)
  cp c           ; a string into a
  jp nz,typErr   ; number is refused
  call genCopy   ; copy the descriptor
  jp nextStmt

; A string literal, unless an operator
; follows it.

vAssLit:
  call qLit      ; HL after it
  push hl
  call xpHasOp   ; an operator follows?
  pop hl
  jp nz,exprLet
  call vBound    ; nothing else follows
  ld a,(TARGTYPE)
  cp 2           ; a string into a
  jp nz,typErr   ; number is refused
  push hl        ; popNxt takes it back
  call genStore
  jp popNxt      ; next statement

; Return when the statement ends at HL,
; after spaces: the line's end, a colon
; or ELSE. Anything else is a form this
; compiler does not take, slice's "Not
; implemented". A and HL change.

vBound:
  call spendSt   ; the statement's end?
  ret z
  jp slice

; PRINT of a variable, with HL at its
; name. A string variable's descriptor
; is loaded and printed by RT_PRINT, in
; ten bytes, and returns through
; printEnd with HL after the name. A
; number goes to nPrintC, and an
; integer, an array element or a value
; with an operator to exprPnt, which
; finish the item themselves. Main
; registers change.

vPrint:
  call nameKey   ; A = its kind
  jp c,slice
  ld (RHSTYPE),a
  cp 1           ; an integer?
  jp z,exprPnt
  ld a,(hl)
  cp '('         ; an array element
  jp z,exprPnt

vpscal:
  ld a,(RHSTYPE)
  call vCell     ; DE = its cell
  call xpHasOp   ; an operator follows?
  jp nz,exprPnt
  ld a,(RHSTYPE)
  or a           ; a number?
  jp z,nPrintC
  inc de         ; the pointer word
  ld a,$2A       ; LD HL,(cell+1)
  call emitW
  ld a,$3A       ; LD A,(cell)
  rst $08
  dec de         ; the length byte
  rst $10

; LD B,A then CALL RT_PRINT, which
; prints B bytes from HL.

  rst $18
  DB 2,$47,$CD

; RT_PRINT, relocated with the console.

  ld de,RT_PRINT
  call rtWord
  jp printEnd    ; the rest of PRINT

; Emit the twelve bytes that copy the
; descriptor at SRCCELL to TARGCELL:
; the length, then the pointer. Both
; then point at the same bytes, which is
; safe: a string's bytes never change
; once made. HL and BC survive.

genCopy:
  ld a,$3A       ; LD A,(source len)
  rst $08

  ld de,(SRCCELL)
  rst $10
  ld a,$32       ; LD (target len),A
  rst $08

  ld de,(TARGCELL)
  rst $10
  ld a,$2A       ; LD HL,(source ptr)
  rst $08

  ld de,(SRCCELL)
  inc de         ; after the length
  rst $10
  ld a,$22       ; LD (target ptr),HL
  rst $08

  ld de,(TARGCELL)
  inc de         ; after the length
  rst $10
  ret

; Emit a store of the literal at LITPTR,
; LITLEN bytes long, into the cell at
; TARGCELL: fourteen bytes of code, then
; the literal's bytes, which the code
; jumps over. An empty literal stores a
; zero pointer. A literal past the top
; of memory is capacity. Main registers
; change.

genStore:
  ld hl,(POS)    ; this code's address
  ld de,14       ; the code before the
  add hl,de      ; literal's bytes
  jp c,capacity
  ld (STRADDR),hl
  ld a,$3E       ; LD A,length
  rst $08
  ld a,(LITLEN)  ; the length
  rst $08
  ld a,$32       ; LD (target len),A
  rst $08

; The target cell.

  ld de,(TARGCELL)
  rst $10
  ld a,$21       ; LD HL,literal
  rst $08

; Where the literal's bytes will be.

  ld de,(STRADDR)
  ld a,(LITLEN)
  or a           ; empty?
  jr nz,vStrPtr
  ld de,0        ; then no pointer

vStrPtr:
  rst $10
  ld a,$22       ; LD (target ptr),HL
  rst $08

  ld de,(TARGCELL)
  inc de         ; after the length
  rst $10
  jp litJp       ; JP past the bytes
