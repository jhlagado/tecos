; Arrays. An element is an expression
; primary: the parser stacks the array
; when it meets a name and bracket,
; counts subscripts at commas and calls
; xpArray at the closing bracket. An
; assignment target and each DIM item
; are parsed the same way, cut off after
; their closing bracket, and the
; outermost array then yields its
; element's address or its dimensions
; instead of a value.

; The arrays module in src/runtime does
; the work. Each entry but AR_SUB takes
; HL, the array's cell, DE, the first
; subscript slot, B the subscript count
; and C the element size: 4 for f32, 2
; for an integer and 3 for a string
; descriptor.

; Compile DIM with HL after its token,
; for each item in its list. A name
; without brackets is an ordinary
; scalar, as in Microsoft BASIC, and is
; only bound. Jumps on to the next
; statement. Main registers change.

tryDim:
  rst $20
  ld (ARSTART),hl
  call nameKs    ; A = the kind
  ld b,a         ; kept for vCell
  ld a,(hl)
  cp '('         ; an array?
  jr z,dimArr
  ld a,b         ; the kind
  call vCell     ; a plain scalar
  jr dimNext

; Another array's subscripts reset the
; slot top as they are parsed, so an
; array before a comma needs no reset.
; The statement's last item resets it,
; so the top is back at the arena's
; base when the next statement starts.

dimArr:
  ld a,2         ; dimension mode
  call arParse   ; emits CALL AR_DIM

dimNext:
  rst $20
  cp ','         ; another item?
  jr z,dimMore
  push hl
  call xpEmpty   ; reset the slot top
  pop hl
  jp nextStmt

dimMore:
  inc hl         ; past the comma
  jr tryDim

; Compile an assignment to an array
; element, from tryLet with HL at its
; bracket, the name at ARSTART and its
; kind in TARGTYPE. The element's
; address is pushed at run time while
; the value is computed. A missing = is
; SYNTAX and a value of the other type
; TYPE MISMATCH. A string element takes
; a copy of the descriptor. Jumps on to
; the next statement. Main registers
; change.

tryArLet:
  ld a,1         ; address mode
  call arParse   ; emits PUSH address
  call expect    ; the = token
  DB $B2
  ld a,(TARGTYPE)
  cp 1           ; an integer element?
  call z,pLetE   ; the pipeline's?
  call fXprAny   ; value to slot 0
  push hl        ; the source cursor
  ld a,(XPRTYPE)
  ld c,a         ; 1 for a string
  ld a,(TARGTYPE)
  cp 2           ; string element?
  ld a,1
  jr z,arLType
  xor a          ; a numeric element

arLType:
  cp c           ; types agree?
  jp nz,typErr
  ld b,3         ; descriptor bytes
  or a           ; a string?
  jr nz,arLCopy
  ld a,(TARGTYPE)
  or a           ; an integer element?
  jr nz,arLInt
  ld b,4         ; one f32 value

; POP DE, the element, then LD HL,slot,
; LD BC,size and LDIR copy the value.

arLCopy:
  rst $18
  DB 2,$D1,$21
  rst $10        ; the slot
  ld a,b         ; its bytes
  call lDirA     ; LD BC,size: LDIR
  jr arLDone

; An integer element takes the floored
; value. F32I16 writes it over the slot
; or raises ILLEGAL QUANTITY.

arLInt:
  rst $28        ; LD HL,slot
  rst $18        ; LD D,H and LD E,L
  DB 2,$54,$5D
  push de        ; the slot
  ld hl,(NOUTI16)
  ld de,I6_TOI
  call callRel   ; CALL F32I16
  ld a,$D1       ; POP DE: element
  rst $08
  pop de         ; the slot
  ld a,$2A       ; LD HL,(slot)
  call emitW

; EX DE,HL, LD (HL),E, INC HL and LD
; (HL),D store the integer.

  rst $18
  DB 4,$EB,$73,$23,$72

arLDone:
  jp xpEmpnx     ; next statement

; Parse the array named at ARSTART, with
; HL at its bracket, in mode A: 1 to
; push the element's address, 2 to DIM
; it. The source is cut after the
; matching bracket, so the parser sees
; the array alone, and put back whatever
; status the parser returns. An error
; raised inside the parser leaves it
; cut, but compilation has ended, so
; nothing reads the line again. A line
; that ends first is SYNTAX. Return HL
; after the bracket. Main registers
; change.

arParse:
  ld (XPAMODE),a
  ld b,0         ; bracket depth

arScan:
  ld a,(hl)      ; next source byte
  or a           ; the line's end?
  jp z,synErr
  cp 34          ; a quoted string
  jr z,arQuote
  inc hl
  cp '('         ; one deeper
  jr nz,arSClose
  inc b
  jr arScan

arSClose:
  cp ')'         ; one shallower
  jr nz,arScan
  djnz arScan    ; until balanced
  ld (ARCUT),hl
  ld a,(hl)      ; the byte after it
  ld (ARCUTB),a
  ld (hl),0      ; cut the source
  ld hl,(ARSTART)
  ld (XPSOURCE),hl
  call pArr      ; the pipeline's
  push af        ; the parser status
  ld hl,(ARCUT)
  ld a,(ARCUTB)
  ld (hl),a      ; restore the source
  xor a          ; back to value mode
  ld (XPAMODE),a
  pop af
  call xpStat    ; its errors
  ld hl,(ARCUT)
  ret

; A bracket inside a string literal
; does not count.

arQuote:
  inc hl         ; past the quote

arQSkip:
  ld a,(hl)      ; next quoted byte
  or a           ; open at the line end?
  jp z,synErr
  inc hl
  cp 34          ; the closing quote?
  jr nz,arQSkip
  jr arScan

; Parser callback at each subscript's
; end, at a comma or the closing
; bracket: RANGE.ASM's rgSub records
; it. Return status A as xpReduce does.

xpSubCv:
  call xSave     ; callback ABI
  jp rgSub       ; RANGE.ASM

; Parser callback at an array's closing
; bracket: RGTYPE.ASM's rgArr records
; the element. Return status A as
; xpReduce does.

xpArray:
  call xSave     ; callback ABI
  jp rgArr       ; RGTYPE.ASM
