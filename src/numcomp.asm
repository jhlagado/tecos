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
; emit, wordOut, emits, ldHlw and emitW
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
; mLayout places the arithmetic. With
; neither selected it returns at once.
; HL ends past them. capacity if they
; pass the top of memory. Main
; registers change.

nLayout:
  ld a,(MODNUM)  ; printing a number?
  ld b,a
  ld a,(MODMATH)
  or b           ; or arithmetic?
  ret z

nlBase:
  ld (NOUTERR),hl
  ld de,11+NIQLEN
  call mAdd      ; code and message
  ld a,(MODNUM)
  or a           ; nothing printed?
  jp z,mLayout
  ld (NOUTWID),hl
  ld de,147      ; the wide helpers
  call mAdd
  ld (NOUTFMT),hl
  ld de,769      ; the formatter
  call mAdd
  ld (NOUTWRK),hl
  ld de,128      ; the formatter's work
  call mAdd
  jp mLayout     ; then the arithmetic

; Emit the group nLayout placed, in the
; same order, then mpRef's arithmetic.
; The wide helpers are copied from the
; compiler's own, the formatter comes
; from the library, and its work is
; zeroed, so none of the compiler's
; work reaches the file. Main
; registers, IX and IY change.

numPRef:
  ld a,(MODNUM)
  ld b,a
  ld a,(MODMATH)
  or b           ; neither selected?
  ret z

npError:
  ld hl,NiqMsg   ; ILLEGAL QUANTITY
  ld b,NIQLEN
  call ngenhed   ; the hook
  ld a,(MODNUM)
  or a           ; nothing printed?
  jp z,mpRef

; The formatter's fixups use four class
; deltas, each a group's address less
; its base in the library: 0 the
; formatter, 1 the wide helpers, 2 its
; work and 3 the hook.

  ld hl,(NOUTFMT)
  ld de,CB_FMT   ; carry is clear
  sbc hl,de      ; class 0
  ld (NDELTAS),hl

  ld hl,(NOUTWID)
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
  ld hl,NwBase   ; the wide helpers
  ld bc,147
  ld ix,Nw_Fix   ; with no fixups
  ld iy,NWDELTA  ; never read
  call nmStream
  ld hl,RL_NF    ; the formatter
  ld iy,NDELTAS  ; with its classes
  call libCopy
  ld bc,128      ; its work, zeroed
  call nmZero
  jp mpRef       ; then the arithmetic

; The binder's byte callback: emit A
; through emit with every register
; kept. emit keeps AF and the main
; registers, but a record written
; through the BDOS may change IX, IY
; and the alternates, which nmStream
; holds live. xSave pushes them, twelve
; bytes with its own IX, and they are
; restored here.

nm_Byte:
  call xSave     ; IX, IY, alternates
  rst $08        ; the byte
  ex af,af'      ; AF aside
  pop af         ; the saved AF'
  ex af,af'      ; AF back
  jp xRestore    ; restore and return

; Read a numeric literal at HL, after
; any unary + and - tokens. NUNARY is 1
; when a sign was read. A 0: NlValue is
; the signed f32. A 1: it is too large.
; Both leave HL after it. A 2: not a
; literal, and HL is as it was. A minus
; leaves zero positive. Main registers
; change.

nGetLit:
  push hl        ; HL if no literal
  xor a
  ld (NSIGN),a   ; positive
  ld (NUNARY),a  ; and no sign yet

ngSign:
  rst $20        ; A = the next byte
  cp $AA         ; a + token
  jr z,ngPlus
  cp $D0         ; a negative constant
  jr z,ngMinus
  cp $AB         ; a - token
  jr nz,ngCount

ngMinus:
  ld a,(NSIGN)
  xor $80        ; flips the sign bit
  ld (NSIGN),a

ngPlus:
  ld a,1         ; a sign was read
  ld (NUNARY),a
  inc hl         ; past it
  jr ngSign

; nlParse takes a counted span: the
; bytes to the line's zero end.

ngCount:
  push hl        ; the literal's start
  ld b,0

ngCLoop:
  ld a,(hl)
  or a           ; the line's end?
  jr z,ngConv
  inc hl
  inc b
  jr ngCLoop

ngConv:
  pop hl         ; the literal's start
  call nlParse
  cp 2           ; not a literal?
  jr nz,ngValue
  pop hl         ; HL as it was
  ld a,2
  ret

ngValue:
  pop de         ; drop the saved HL
  or a           ; too large?
  ret nz
  ld a,(NSIGN)
  or a           ; positive?
  ret z

; Negate, unless the value is zero:
; there is no negative zero.

  ld a,(NlValue)
  ld c,a         ; OR the four bytes
  ld a,(NlValue+1)
  or c
  ld c,a
  ld a,(NlValue+2)
  or c           ; three so far
  ld c,a
  ld a,(NlValue+3)
  or c           ; zero?
  ret z
  ld a,(NlValue+3)
  xor $80        ; the sign bit
  ld (NlValue+3),a
  xor a          ; a value
  ret

; PRINT of an item that is not a string
; literal, with HL at it. A numeric
; literal is printed from a copy of its
; f32 in the program, unless an operator
; follows. A sign before a name, a
; bracket, NOT, a function or an
; operator goes to exprPnt, and
; anything else to vPrint as a
; variable. Each finishes the item. A
; literal too large is OVERFLOW. Main
; registers change.

nPrint:
  ld (XPSOURCE),hl
  call nGetLit
  cp 2           ; not a literal?
  jr z,npName
  or a           ; too large?
  jp nz,overR
  call xpHasOp   ; an operator follows?
  jp nz,exprPnt
  push hl        ; after the literal
  call nGenLit
  jp prPopEnd    ; end the PRINT item

npName:
  ld a,(NUNARY)  ; a sign was read?
  or a
  jp nz,exprPnt
  ld a,(hl)
  cp '('         ; a bracket
  jp z,exprPnt
  cp $A8         ; NOT
  jp z,exprPnt
  call isFunc    ; a function?
  jp c,exprPnt

npNofUnc:
  jp vPrint      ; a variable

; PRINT of the number variable whose
; cell is at DE, from vPrint, with HL
; after its name: emit the display,
; then go on to printEnd with HL kept.
; Main registers change.

nPrintC:
  push hl        ; the source
  call nGenDisp
  jp prPopEnd    ; end the PRINT item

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

nGenDisp:
  call setGo     ; transfer for errors
  ld (MODNUM),a  ; and this one
  rst $28        ; LD HL,the value
  ld a,$CD       ; CALL the formatter
  ld de,(NOUTFMT)
  call emitW

; CALL RT_PRINT, relocated with the
; console.

  ld a,$CD
  rst $08
  ld de,RT_PRINT
  call rtWord

; Emit LD (HL),space, LD B,1.

  rst $18
  DB 4,$36,32,$06,1
  ld a,$CD       ; CALL RT_PRINT
  rst $08
  ld de,RT_PRINT
  jp rtWord

; Emit the display of the literal in
; NlValue: the sixteen display bytes for
; a copy of its f32 placed after them,
; a JP over that copy, then its four
; bytes. capacity if they pass the top
; of memory. Main registers change.

nGenLit:
  ld hl,(POS)    ; this code's address
  ld de,19       ; display and JP come
  add hl,de      ; before the copy
  jp c,capacity
  ld (NVALADR),hl
  ex de,hl       ; DE = the copy
  call nGenDisp
  ld a,$C3       ; JP past the copy
  rst $08
  ld hl,(NVALADR)
  ld de,4        ; the f32's four bytes
  add hl,de
  jp c,capacity
  ex de,hl
  rst $10        ; the JP's target

nlVOut:
  ld hl,NlValue
  ld b,4         ; the f32

  jp emitHb      ; the bytes

; Emit an error hook at POS: eleven
; bytes of code, then the message, B
; bytes at HL. The code is LD HL,(line)
; from the context, LD DE,message, LD
; B,its length and JP to the transfer
; module's error raise, which reports
; it. Selects the transfer module.
; capacity if the message passes the
; top of memory. Main registers change.

ngenhed:
  push hl        ; the message
  push bc        ; and its length
  call setGo     ; the error raise
  ld a,$2A       ; LD HL,(line)
  ld de,RT_CTX   ; in the context
  call emitRt    ; relocated with it
  ld hl,(POS)
  ld de,8        ; the message follows
  call mAdd      ; the next 8 bytes
  ex de,hl
  call ldDew     ; LD DE,message
  pop bc
  push bc
  ld a,$06       ; LD B,its length
  rst $08
  ld a,b
  rst $08
  ld a,$C3       ; JP the error raise
  ld de,GORAIS
  call emitGo    ; relocated with it
  pop bc         ; the length
  pop hl         ; and the message
  ld a,b
  sub ERRINLEN   ; its own part
  ld b,a
  call emitHb    ; the bytes
  ld hl,ErrIn    ; then " error IN "
  ld b,ERRINLEN
  jp emitHb

; Emit CALL NUMLIT, the slot's tag
; address and the literal's four f32
; bytes from NlValue, and record the
; slot as a number. Main registers
; change.

nGenNum:
  ld a,$CD       ; CALL NUMLIT
  ld de,RT_NUM
  call emitRt    ; with the console
  ld de,(XPVALADR)
  dec de         ; the slot's tag
  rst $10
  ld hl,NlValue  ; the f32 bytes
  ld b,4
  call emitHb
  xor a          ; a number
  jp xpTySet     ; in XPTYPES

; Emit the twelve bytes that store the
; f32 in NlValue at TARGCELL through
; HL, low word first. HL and BC
; survive. AF and DE change.

nGenVal:
  push hl        ; the source
  ld de,(NlValue)
  rst $28        ; LD HL,low word
  ld a,$22       ; LD (cell),HL
  ld de,(TARGCELL)
  call emitW
  ld de,(NlValue+2)
  rst $28        ; LD HL,high word

ngStPtr:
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

nCopyVal:
  push hl        ; the source
  ld a,$2A       ; LD HL,(slot)
  rst $08
  ld de,(SRCCELL)
  rst $10
  ld a,$22       ; LD (cell),HL
  ld de,(TARGCELL)
  call emitW
  ld a,$2A       ; LD HL,(slot+2)
  rst $08
  ld de,(SRCCELL)
  inc de         ; the high word
  inc de
  rst $10
  jp ngStPtr     ; the pointer word
