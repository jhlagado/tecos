; Numeric literals and number variables
; in LET and PRINT, without the
; expression compiler, and the numeric
; display group that follows the other
; runtime modules in a program: an
; ILLEGAL QUANTITY hook, the wide
; helpers (147 bytes), the formatter
; (769) and its work (128). A value is
; an f32, four bytes, low byte first.

; The GEN routines emit code through
; EMIT, WORDOUT, EMITS, LDHLW and EMITW
; (RST 1, 2, 3, 5 and 6). Each advances
; POS and the output record, and a full
; record is written through the BDOS, so
; IX, IY and the alternate registers may
; change. Pass 1 writes nothing and its
; addresses are still zero, but every
; sequence has the same length in both
; passes.

; Lay out the numeric group from HL, the
; POS after the other runtime modules,
; when a number is printed or computed:
; the hook, then for printing the wide
; helpers, the formatter and its work,
; each address in its NOUT word. Then
; MLAYOUT places the arithmetic. With
; neither selected it returns at once.
; HL ends past them. CAPACITY if they
; pass the top of memory. Main
; registers change.

NLAYOUT:
  push hl
  ld a,(MODNUM)  ; printing a number?
  ld b,a
  ld a,(MODMATH)
  or b           ; or arithmetic?
  pop hl
  ret z

NLBASE:
  ld (NOUTERR),hl
  ld de,11+NIQLEN
  call MADD      ; code and message
  ld a,(MODNUM)
  or a           ; nothing printed?
  jp z,MLAYOUT
  ld (NOUTWID),hl
  ld de,147      ; the wide helpers
  call MADD
  ld (NOUTFMT),hl
  ld de,769      ; the formatter
  call MADD
  ld (NOUTWRK),hl
  ld de,128      ; the formatter's work
  call MADD
  jp MLAYOUT     ; then the arithmetic

; Emit the group NLAYOUT placed, in the
; same order, then MPREF's arithmetic.
; The wide helpers are copied from the
; compiler's own, the formatter comes
; from the library, and its work is
; zeroed, so none of the compiler's
; work reaches the file. Main
; registers, IX and IY change.

NUMPREF:
  ld a,(MODNUM)
  ld b,a
  ld a,(MODMATH)
  or b           ; neither selected?
  ret z

NPERROR:
  ld hl,NIQMSG   ; ILLEGAL QUANTITY
  ld b,NIQLEN
  ld a,$2A       ; LD HL,(running line)
  ld de,RT_CTX   ; in the context
  call NGENHED   ; the hook
  ld a,(MODNUM)
  or a           ; nothing printed?
  jp z,MPREF

; The formatter's fixups use four class
; deltas, each a group's address less
; its base in the library: 0 the
; formatter, 1 the wide helpers, 2 its
; work and 3 the hook.

  ld hl,(NOUTFMT)
  ld de,CB_FMT
  or a
  sbc hl,de      ; class 0
  ld (NDELTAS),hl

; NWDELTA moves the compiler's copy of
; the wide helpers. NW_FIX is empty, so
; NMSTREAM never reads it.

  ld hl,(NOUTWID)
  push hl
  ld de,NWBASE   ; the compiler's copy
  or a
  sbc hl,de
  ld (NWDELTA),hl
  pop hl
  ld de,CB_WIDE  ; the library's base
  or a
  sbc hl,de      ; class 1
  ld (NDELTAS+2),hl
  ld hl,(NOUTWRK)
  ld de,CB_WORK
  or a
  sbc hl,de      ; class 2
  ld (NDELTAS+4),hl
  ld hl,(NOUTERR)
  ld de,CB_QTY
  or a
  sbc hl,de      ; class 3
  ld (NDELTAS+6),hl
  ld hl,NWBASE   ; the wide helpers
  ld bc,147
  ld ix,NW_FIX   ; with no fixups
  ld iy,NWDELTA
  call NMSTREAM
  ld hl,RL_NF    ; the formatter
  ld iy,NDELTAS  ; with its classes
  call LIBCOPY
  ld bc,128      ; its work, zeroed
  call NMZERO
  jp MPREF       ; then the arithmetic

; The binder's byte callback: emit A
; through EMIT with every register
; kept. EMIT keeps AF and the main
; registers, but a record written
; through the BDOS may change IX, IY
; and the alternates, which NMSTREAM
; holds live. XSAVE pushes them, twelve
; bytes with its own IX, and they are
; restored here.

NM_BYTE:
  call XSAVE     ; IX, IY, alternates
  rst $08        ; the byte
  ex af,af'      ; AF aside
  pop af         ; the saved AF'
  ex af,af'      ; AF back
  exx
  pop hl         ; the saved HL', DE'
  pop de
  pop bc         ; and BC'
  exx
  pop iy
  pop ix         ; as XSAVE took them
  ret

; Read a numeric literal at HL, after
; any unary + and - tokens. NUNARY is 1
; when a sign was read. A 0: NLVALUE is
; the signed f32. A 1: it is too large.
; Both leave HL after it. A 2: not a
; literal, and HL is as it was. A minus
; leaves zero positive. Main registers
; change.

NGETLIT:
  push hl        ; HL if no literal
  xor a
  ld (NSIGN),a   ; positive
  ld (NUNARY),a  ; and no sign yet

NGSIGN:
  rst $20        ; A = the next byte
  cp $AA         ; a + token
  jr z,NGPLUS
  cp $AB         ; a - token
  jr nz,NGCOUNT
  ld a,(NSIGN)
  xor $80        ; flips the sign bit
  ld (NSIGN),a

NGPLUS:
  ld a,1         ; a sign was read
  ld (NUNARY),a
  inc hl         ; past it
  jr NGSIGN

; NLPARSE takes a counted span: the
; bytes to the line's zero end.

NGCOUNT:
  push hl        ; the literal's start
  ld b,0

NGCLOOP:
  ld a,(hl)
  or a           ; the line's end?
  jr z,NGCONV
  inc hl
  inc b
  jr NGCLOOP

NGCONV:
  pop hl         ; the literal's start
  call NLPARSE
  cp 2           ; not a literal?
  jr nz,NGVALUE
  pop hl         ; HL as it was
  ld a,2
  ret

NGVALUE:
  pop de         ; drop the saved HL
  or a           ; too large?
  ret nz
  ld a,(NSIGN)
  or a           ; positive?
  ret z

; Negate, unless the value is zero:
; there is no negative zero.

  ld a,(NLVALUE)
  ld c,a         ; OR the four bytes
  ld a,(NLVALUE+1)
  or c
  ld c,a
  ld a,(NLVALUE+2)
  or c           ; three so far
  ld c,a
  ld a,(NLVALUE+3)
  or c           ; zero?
  ret z
  ld a,(NLVALUE+3)
  xor $80        ; the sign bit
  ld (NLVALUE+3),a
  xor a          ; a value
  ret

; PRINT of an item that is not a string
; literal, with HL at it. A numeric
; literal is printed from a copy of its
; f32 in the program, unless an operator
; follows. A sign before a name, a
; bracket, NOT, a function or an
; operator goes to EXPRPNT, and
; anything else to VPRINT as a
; variable. Each finishes the item. A
; literal too large is OVERFLOW. Main
; registers change.

NPRINT:
  ld (XPSOURCE),hl
  call NGETLIT
  cp 2           ; not a literal?
  jr z,NPNAME
  or a           ; too large?
  jp nz,OVERR
  call XPHASOP   ; an operator follows?
  jp nz,EXPRPNT
  push hl        ; after the literal
  call NGENLIT
  pop hl
  jp PRINTEND    ; the rest of PRINT

NPNAME:
  ld a,(NUNARY)  ; a sign was read?
  or a
  jp nz,EXPRPNT
  ld a,(hl)
  cp '('         ; a bracket
  jp z,EXPRPNT
  cp $A8         ; NOT
  jp z,EXPRPNT
  call ISFUNC    ; a function?
  jp c,EXPRPNT

NPNOFUNC:
  jp VPRINT      ; a variable

; PRINT of the number variable whose
; cell is at DE, from VPRINT, with HL
; after its name: emit the display,
; then go on to PRINTEND with HL kept.
; Main registers change.

NPRINTC:
  push hl        ; the source
  call NGENDISP
  pop hl
  jp PRINTEND    ; the rest of PRINT

; Emit the sixteen bytes that print the
; f32 at address DE as PRINT does, with
; a trailing space: LD HL,DE, CALL the
; formatter, CALL RT_PRINT, LD (HL),' ',
; LD B,1 and CALL RT_PRINT. The console
; leaves HL on the zero after the text,
; a byte of the formatter's work, so it
; can hold the space. Selects the
; display group and the transfer
; module. Main registers change.

NGENDISP:
  ld a,1
  ld (MODNUM),a  ; the display group
  ld (MODGO),a   ; its error raise
  rst $28        ; LD HL,the value
  ld a,$CD       ; CALL the formatter
  ld de,(NOUTFMT)
  rst $30

; CALL RT_PRINT, relocated with the
; console.

  ld a,$CD
  rst $08
  ld de,RT_PRINT
  call RTWORD

; Emit LD (HL),space, LD B,1.

  rst $18
  DB 4,$36,32,$06,1
  ld a,$CD       ; CALL RT_PRINT
  rst $08
  ld de,RT_PRINT
  jp RTWORD

; Emit the display of the literal in
; NLVALUE: the sixteen display bytes for
; a copy of its f32 placed after them,
; a JP over that copy, then its four
; bytes. CAPACITY if they pass the top
; of memory. Main registers change.

NGENLIT:
  ld hl,(POS)    ; this code's address
  ld de,19       ; display and JP come
  add hl,de      ; before the copy
  jp c,CAPACITY
  ld (NVALADR),hl
  ex de,hl       ; DE = the copy
  call NGENDISP
  ld a,$C3       ; JP past the copy
  rst $08
  ld hl,(NVALADR)
  ld de,4        ; the f32's four bytes
  add hl,de
  jp c,CAPACITY
  ex de,hl
  rst $10        ; the JP's target
  ld hl,NLVALUE
  ld b,4         ; the f32

  jp EMITHB      ; the bytes

; Emit an error hook at POS: eleven
; bytes of code, then the message, B
; bytes at HL. The code loads HL with
; the line with opcode A and operand
; DE. With A 2Ah, LD HL,(nn), DE is a
; console address, as RT_CTX holds the
; running line. Then it loads DE with
; the message, B with its length and
; jumps to the transfer module's error
; raise, which reports it. Selects the
; transfer module. CAPACITY if the
; message passes the top of memory.
; Main registers change.

NGENHED:

; Keep the arguments: the code that
; follows needs every register.

  ld (NERRCOD),a
  ld (NERRLIN),de
  ld (NERRTXT),hl
  ld a,b         ; the message length
  ld (NERRLEN),a
  call SETGO     ; the error raise
  ld hl,(POS)    ; the hook's address
  ld de,11       ; its code comes
  add hl,de      ; before the message
  jp c,CAPACITY
  ld (NERRADR),hl
  ld a,(NERRCOD)
  rst $08        ; the line's load
  ld de,(NERRLIN)
  cp $2A         ; from the console?
  jr nz,NHLINE
  call RTWORD    ; relocated with it
  jr NHNEXT

NHLINE:
  rst $10        ; the word as given

NHNEXT:
  ld de,(NERRADR)
  call LDDEW     ; LD DE,message
  ld a,$06       ; LD B,its length
  rst $08
  ld a,(NERRLEN)
  rst $08
  ld a,$C3       ; JP the error raise
  ld de,GORAIS
  call EMITGO    ; relocated with it
  ld hl,(NERRTXT)
  ld a,(NERRLEN)
  ld b,a         ; the message

  jp EMITHB      ; the bytes

; Emit the twelve bytes that store the
; f32 in NLVALUE at TARGCELL through
; HL, low word first. HL and BC
; survive. AF and DE change.

NGENVAL:
  push hl        ; the source
  ld de,(NLVALUE)
  rst $28        ; LD HL,low word
  ld a,$22       ; LD (cell),HL
  ld de,(TARGCELL)
  rst $30
  ld de,(NLVALUE+2)
  rst $28        ; LD HL,high word
  ld a,$22       ; LD (cell+2),HL
  rst $08
  ld de,(TARGCELL)
  inc de         ; the high word
  inc de
  rst $10
  pop hl
  ret

; Emit the twelve bytes that copy the
; f32 at SRCCELL to TARGCELL through
; HL, low word first. The callers copy
; an evaluated result slot, which the
; compiled code wrote, so the value
; needs no check. HL and BC survive.
; AF and DE change.

NCOPYVAL:
  push hl        ; the source
  ld a,$2A       ; LD HL,(slot)
  rst $08
  ld de,(SRCCELL)
  rst $10
  ld a,$22       ; LD (cell),HL
  ld de,(TARGCELL)
  rst $30
  ld a,$2A       ; LD HL,(slot+2)
  rst $08
  ld de,(SRCCELL)
  inc de         ; the high word
  inc de
  rst $10
  ld a,$22       ; LD (cell+2),HL
  rst $08
  ld de,(TARGCELL)
  inc de         ; the high word
  inc de
  rst $10
  pop hl
  ret
