; The expression callbacks: what
; xpParse calls for each value and
; operation, which PIPE.ASM's pRec
; records in RGRECS for the range
; pipeline and F32LET.ASM, and the
; module selection and evaluation
; slots their code uses. The f32 and
; string temporaries are five-byte
; slots of the arena at NOUTEVL: a tag
; byte, 1 for a live string, then a
; four-byte payload. A DEF body's are a
; region of their own, from slot
; XPSBASE. At run time evalTop, word 8
; of the runtime context, is just past
; the last live slot, and the string
; collector keeps the strings in the
; tagged slots below it.

; Code goes out through emit, wordOut,
; emits, ldHlw and emitW (RST 1, 2, 3, 5
; and 6), and a full record is written
; through the BDOS, which may change
; IX, IY and the alternates. So every
; callback starts with xSave and leaves
; through xpCbRet, which restore them
; for the parser.

; A callback returns status A: 0 for
; success, 1 SYNTAX, 2 a form not
; implemented and 4 a literal out of
; range; xpAtom's 5 opens an array or
; FN. A type mismatch is typErr and a
; value too long FORMULA TOO COMPLEX,
; each jumped to at once.

; Select the 16-bit conversions and the
; floor they use, as xpSelect does.

selCv:
  ld a,64+8      ; conversions, floor
  jr xpSelect

; Select the runtime modules in mask A,
; MODMATH's bits: 1 arithmetic, 2 unary,
; 4 the loader and slots, 8 floor, 16
; compare, 32 logic and 64 the 16-bit
; conversions. Pass 1 adds them. Later
; passes have a fixed layout, so a new
; one is changed. A, B, C and F change.

xpSelect:
  ld b,a         ; the request
  ld a,(MODMATH)
  ld c,a
  or b           ; add it
  cp c           ; nothing new?
  ret z
  ld c,a         ; the new mask
  ld a,(PASS)
  cp 1           ; pass 1?
  jp nz,changed  ; no: too late
  ld a,c
  ld (MODMATH),a
  ret

; A = 1 with NZ and NC, a shared tail.

retNz1:
  ld a,1         ; A = 1
  or a           ; NZ, NC
  ret            ; done

; HL = XPSOURCE and B the bytes from
; there to the zero that ends the line.
; A and F change.

xpSpan:
  ld hl,(XPSOURCE)
  push hl        ; the start
  ld b,0         ; its length

xpCountL:
  ld a,(hl)
  or a           ; the line's end?
  jr z,xpSpEnd
  inc hl
  inc b          ; one more byte
  jr xpCountL

xpSpEnd:
  pop hl         ; the start
  ret

; The parser's value callback, with HL
; and B at a number, string literal,
; variable, INKEY$, ERR, ERL, REG, or
; an array or FN name: RANGE.ASM's
; rgAtom records it. Status 0 with HL
; and B after it. An array or FN
; returns status 5, its cell in XPARCEL,
; its marker in XPAMARK and HL and B at
; its bracket. A bad FN is 1, a literal
; out of range 4 and any other form 2.

xpAtom:
  call xSave     ; the callback ABI
  jp rgAtom      ; RANGE.ASM

xpAtomOk:
  ld hl,(XPTAIL)
  ld a,(XPREST)  ; the tail
  ld b,a
  jp xpCbOk      ; success

; An array name: return status 5 with
; its cell in XPARCEL, marker F0h in
; XPAMARK and HL and B at its bracket,
; for the parser to push.

xpAOpen:
  ld a,$F0       ; an array's marker
  ld (XPAMARK),a
  ld a,(XPAKIND)
  call aCell     ; DE = the array's cell
  ld (XPARCEL),de

xpAOpen2:
  call xpATail   ; the tail at (
  ld hl,(XPTAIL)
  ld a,(XPREST)
  ld b,a         ; HL, B at it
  ld a,5         ; it opens
  jp xpCbRet

; FN name( opens as an array does, with
; the function's cell and marker F2h. A
; string name, or no bracket, is
; SYNTAX.

xpAFn:
  inc hl         ; past FN
  rst $20        ; spaces may follow
  call nameKey   ; the function's name
  jr c,xpAFnBad
  cp 2           ; numeric only
  jr nc,xpAFnBad
  ld a,(hl)
  cp '('         ; its argument
  jr nz,xpAFnBad
  call fCell     ; DE = its cell
  ld (XPARCEL),de
  ld a,$F2       ; FN's marker
  ld (XPAMARK),a
  jr xpAOpen2

xpAFnBad:

xpCbsyn:
  ld a,1         ; SYNTAX
  jp xpCbRet

; Record the tail at HL in XPTAIL, and
; in XPREST its count of bytes left,
; from the parser's cursor at this
; value. A tail outside the span is
; capacity. B survives; A, C, DE and HL
; change.

xpATail:
  ld (XPTAIL),hl
  ld de,(XpInput)
  or a
  sbc hl,de      ; bytes consumed
  ld a,h
  or a           ; over 255?
  jp nz,capacity
  ld c,l
  ld a,(XpLeft)  ; the span left
  sub c
  jp c,capacity  ; past its end
  ld (XPREST),a  ; the tail's count
  ret

xpAunsUp:
  ld a,2         ; not implemented
  jp xpCbRet

; The parser's operation callback, for
; operator A, with XpDepth already
; lowered for a binary one: RANGE.ASM's
; rgRed records it. Numbers take every
; operator, and strings + and the
; relations, which give a number.
; Return status A, 2 for a form not
; implemented. A type mismatch is
; typErr.

xpReduce:
  ld (XPGOP),a   ; the operator
  call xSave     ; the callback ABI
  jp rgRed       ; RANGE.ASM

xpCbOk:
  xor a          ; success

xpCbRet:
  ex af,af'      ; keep the status
  pop af         ; the saved AF'
  ex af,af'      ; back in place

xRestore:
  exx
  pop hl         ; HL'
  pop de         ; DE'
  pop bc         ; BC'
  exx
  pop iy         ; the caller's IY
  pop ix         ; and IX
  ret

; Save IX, IY, BC', DE', HL' and AF' in
; the order xpCbRet restores them, above
; the callback's return to the parser.
; IX is left holding xSave's return
; address. AF and the main registers
; survive.

xSave:
  ex (sp),ix     ; IX = the return
  push iy        ; the caller's IY
  exx
  push bc        ; the alternates
  push de
  push hl
  exx
  ex af,af'
  push af        ; AF'
  ex af,af'
  jp (ix)        ; back to the callback

; Emit RST 5, which sets evalTop to the
; arena's base and so frees every slot.
; A changes.

xpEmpty:
  ld a,$EF       ; RST 5
  rst $08
  ret
