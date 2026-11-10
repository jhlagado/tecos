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

; The GEN routines and VPRINT emit code
; through EMIT, WORDOUT, EMITW and EMITS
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

QLIT:
  inc hl         ; past the open quote

; The literal's first byte.

  ld (LITPTR),hl
  ld b,0         ; no bytes yet

QLSCAN:
  ld a,(hl)      ; next source byte
  or a           ; the line's end?
  jr z,QLEND
  cp 34          ; the closing quote?
  jr z,QLCLOSE
  inc hl         ; part of the literal
  inc b
  jr QLSCAN

QLCLOSE:
  inc hl         ; past the quote

QLEND:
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
; Integer targets go to EXPRLET, and so
; does any value with an operator, a
; bracket, NOT, a function or a sign
; before a variable.
; Jumps on to the next statement. Main
; registers change.

TRYLET:
  ld (ARSTART),hl
  call NAMEKS    ; A = the target kind
  ld (TARGTYPE),a
  ld a,(hl)      ; a bracket makes it
  cp '('         ; an array element
  jp z,TRYARLET
  ld a,(TARGTYPE)
  ld a,(hl)
  cp $B2         ; the = token
  jp nz,SLICE
  ld a,(TARGTYPE)
  call VCELL     ; DE = the target cell
  ld (TARGCELL),de
  inc hl         ; past =
  rst $20

; The value's source, which EXPRLET
; parses again from the start.

  ld (XPSOURCE),hl
  cp 34          ; a string literal?
  jp z,VASSLIT

; An integer target floors its value,
; which only the expression path does,
; unless INTLET finds a form it can
; compile as 16-bit code.

  ld a,(TARGTYPE)
  cp 1           ; an integer target?
  jp z,INTLET
  call NGETLIT   ; a numeric literal?
  cp 2           ; no: maybe a name
  jr z,VASSNAME
  or a           ; 1 is out of range
  jp nz,OVERR
  call XPHASOP   ; an operator follows,
  jp nz,EXPRLET  ; so precedence counts
  call VBOUND    ; nothing else follows
  ld a,(TARGTYPE)
  or a           ; a number into a
  jp nz,TYPERR   ; string is refused
  call NGENVAL   ; store the f32 value
  jp NEXTSTMT

; The value is not a literal. A sign
; before it, a bracket, NOT or a
; function all need the expression
; compiler.

VASSNAME:
  ld a,(NUNARY)  ; a sign was read?
  or a
  jp nz,EXPRLET
  ld a,(hl)
  cp '('         ; a bracket
  jp z,EXPRLET
  cp $A8         ; NOT
  jp z,EXPRLET
  call ISFUNC    ; a function?
  jp c,EXPRLET

; A variable. A number goes through the
; expression path too, which loads it
; with the check for an invalid value.
; Only a string variable is copied here.

VANOFUNC:
  call NAMEKEY   ; A = its kind
  jp c,SLICE
  ld (RHSTYPE),a
  ld a,(hl)
  cp '('         ; an array element
  jp z,EXPRLET
  ld a,(RHSTYPE)
  cp 2           ; a string?
  jp nz,EXPRLET
  call VCELL     ; DE = its cell
  ld (SRCCELL),de
  call XPHASOP   ; an operator follows?
  jp nz,EXPRLET
  call VBOUND    ; nothing else follows
  ld a,(RHSTYPE)
  ld c,a
  ld a,(TARGTYPE)
  cp c           ; a string into a
  jp nz,TYPERR   ; number is refused
  call GENCOPY   ; copy the descriptor
  jp NEXTSTMT

; A string literal, unless an operator
; follows it.

VASSLIT:
  call QLIT      ; HL after it
  push hl
  call XPHASOP   ; an operator follows?
  pop hl
  jp nz,EXPRLET
  call VBOUND    ; nothing else follows
  ld a,(TARGTYPE)
  cp 2           ; a string into a
  jp nz,TYPERR   ; number is refused
  push hl        ; POPNXT takes it back
  call GENSTORE
  jp POPNXT      ; next statement

; Return when the statement ends at HL,
; after spaces: the line's end, a colon
; or ELSE. Anything else is a form this
; compiler does not take, SLICE's "Not
; implemented". A and HL change.

VBOUND:
  call SPENDST   ; the statement's end?
  ret z
  jp SLICE

; PRINT of a variable, with HL at its
; name. A string variable's descriptor
; is loaded and printed by RT_PRINT, in
; ten bytes, and returns through
; PRINTEND with HL after the name. A
; number goes to NPRINTC, and an
; integer, an array element or a value
; with an operator to EXPRPNT, which
; finish the item themselves. Main
; registers change.

VPRINT:
  call NAMEKEY   ; A = its kind
  jp c,SLICE
  ld (RHSTYPE),a
  cp 1           ; an integer?
  jp z,EXPRPNT
  ld a,(hl)
  cp '('         ; an array element
  jp z,EXPRPNT

VPSCAL:
  ld a,(RHSTYPE)
  call VCELL     ; DE = its cell
  call XPHASOP   ; an operator follows?
  jp nz,EXPRPNT
  ld a,(RHSTYPE)
  or a           ; a number?
  jp z,NPRINTC
  inc de         ; the pointer word
  ld a,$2A       ; LD HL,(cell+1)
  rst $30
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
  call RTWORD
  jp PRINTEND    ; the rest of PRINT

; Emit the twelve bytes that copy the
; descriptor at SRCCELL to TARGCELL:
; the length, then the pointer. Both
; then point at the same bytes, which is
; safe: a string's bytes never change
; once made. HL and BC survive.

GENCOPY:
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
; of memory is CAPACITY. Main registers
; change.

GENSTORE:
  ld hl,(POS)    ; this code's address
  ld de,14       ; the code before the
  add hl,de      ; literal's bytes
  jp c,CAPACITY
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
  jr nz,VSTRPTR
  ld de,0        ; then no pointer

VSTRPTR:
  rst $10
  ld a,$22       ; LD (target ptr),HL
  rst $08

  ld de,(TARGCELL)
  inc de         ; after the length
  rst $10
  ld a,$C3       ; JP past the bytes
  rst $08

; The address after them.

  ld hl,(STRADDR)
  ld a,(LITLEN)
  ld e,a         ; DE = the length
  ld d,0
  add hl,de
  jp c,CAPACITY
  ex de,hl
  rst $10        ; the JP's target
  ld a,(LITLEN)
  or a           ; no bytes to copy?
  ret z
  ld b,a

; The literal's bytes, from the source
; line.

  ld hl,(LITPTR)

  jp EMITHB      ; the bytes
