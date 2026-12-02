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
  ld a,(TARGTYPE)
  cp 1           ; an integer element?
  jr nz,arLAny
  push hl        ; the bracket
  call intArLet  ; returns if not its
  pop hl         ; kind of statement

arLAny:
  ld a,1         ; address mode
  call arParse   ; emits PUSH address
  call expect    ; the = token
  DB $B2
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
  call xpRun     ; the array alone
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
; bracket. The top value must be a
; number, or it is TYPE MISMATCH. The
; code floors it to a word in its slot
; before the next subscript is
; evaluated, as Microsoft BASIC does,
; and a negative value or one over 32767
; is ILLEGAL QUANTITY. Return status A
; as xpReduce does.

xpSubCv:
  call xSave     ; callback ABI
  ld a,(RGON)    ; range recording?
  or a
  jp nz,rgSub    ; RANGE.ASM
  ld a,(XpDepth)
  dec a          ; the subscript
  push af
  call xpTyGet
  cp 2           ; a word?
  jr z,xpSubW
  or a           ; a number?
  jp nz,typErr

; The arrays module raises errors
; through transfer and keeps its blocks
; above the control arena.

  call setArr    ; arrays, control and
                 ; transfer for errors
  call selCv     ; the conversions
  pop af
  call xpSlot    ; DE = its value
  rst $28        ; LD HL,slot
  ld hl,(NOUTARR)
  ld de,AR_SBS
  call callRel   ; CALL AR_SUB
  jp xpCbOk      ; success

; A word subscript: LD HL,slot, CALL
; WD_SUB, which leaves a word not
; negative as it is, then CALL C,AR_SUB
; for anything else, as for an f32. The
; slot is a number after it.

xpSubW:
  call setArr    ; as for an f32
  call selCv
  pop af
  call xpSlot    ; DE = its value
  rst $28        ; LD HL,slot
  ld de,WO_SUB
  call wdCall    ; CALL WD_SUB
  ld hl,(NOUTARR)
  ld de,AR_SBS
  add hl,de      ; AR_SUB, relocated
  ex de,hl
  ld a,$DC       ; CALL C,AR_SUB
  call emitW
  xor a          ; a number now
  call xpTySet
  jp xpCbOk      ; success

; Parser callback at an array's closing
; bracket: XPARN subscripts are the top
; values, XPARCEL is the array's cell
; and XPARKND its kind. A string
; subscript is TYPE MISMATCH. The
; outermost array takes XPAMODE, and an
; array inside any other bracket or
; operator gives a value. In value mode
; the element replaces the subscripts.
; Return status A as xpReduce does.

xpArray:
  call xSave     ; callback ABI
  ld a,(RGON)    ; range recording?
  or a
  jp nz,rgArr    ; RANGE.ASM
  ld hl,(XpCount)
  ld a,h         ; operators still
  or l           ; pending?
  ld a,0         ; then a value
  jr nz,xpArMode
  ld a,(XPAMODE)

xpArMode:
  ld (XPAEM),a

; VARPTR marks its array's kind with bit
; 7: the element's address is wanted,
; as a number, whatever surrounds it.

  ld a,(XPARKND)
  bit 7,a        ; inside VARPTR(?
  jr z,xpArNum
  res 7,a
  ld (XPARKND),a
  ld a,1         ; the address mode
  ld (XPAEM),a
  ld (VPFLAG),a

xpArNum:
  ld a,(XPARN)
  ld b,a         ; subscripts

xpArTy:
  ld a,(XpDepth)
  sub b          ; one subscript
  call xpTyGetF
  or a           ; a number?
  jp nz,typErr
  djnz xpArTy
  call setArr    ; arrays, control and
                 ; transfer for errors
  call selCv     ; the conversions
  ld a,(XPARN)   ; subscripts
  ld b,a
  ld a,(XpDepth)
  sub b          ; first subscript
  call xpSlotV   ; its slot, the result
  ld de,(XPARCEL)
  rst $28        ; LD HL,cell
  ld de,(XPVALADR)
  call ldDew     ; LD DE,first slot

; LD BC with B the count and C the
; element's size.

  ld a,$01
  rst $08
  ld a,(XPARKND)
  ld c,4         ; f32 elements
  or a
  jr z,xpArSz
  ld c,2         ; integer elements
  dec a
  jr z,xpArSz
  ld c,3         ; string descriptors

xpArSz:
  ld a,c         ; C = element size
  rst $08
  ld a,(XPARN)   ; B = subscripts
  rst $08
  ld a,$CD       ; CALL the entry
  rst $08
  ld a,(XPAEM)   ; mode picks entry
  or a           ; a value?
  jr nz,xpARnVal
  ld a,(XPARKND)
  dec a          ; an integer's?
  jr nz,xpArGet
  ld a,(XPARN)
  ld b,a
  ld a,(XpDepth)
  sub b          ; the result's slot
  call xpAeWord  ; a word, unless an
  jr nc,xpArOk   ; f32 is wanted

xpArGet:
  xor a          ; value mode
  ld de,AR_GET   ; value
  jr xpArCall

xpARnVal:
  ld a,(XPAEM)
  ld de,AR_ADR   ; address
  dec a
  jr z,xpArCall
  ld de,AR_DIM   ; dimensions

xpArCall:
  ld hl,(NOUTARR)
  add hl,de      ; relocated entry
  ex de,hl
  rst $10
  ld a,(XPAEM)   ; the mode
  or a           ; value mode?
  jr nz,xpArNov
  ld a,(XPARKND)
  cp 2           ; string elements?
  ld a,1         ; tag a string
  jr z,xpArPub
  xor a          ; numeric elements

xpArPub:
  call xpPubT    ; publish the value
  jr xpArOk

; AR_ADR returns the element in HL,
; which tryArLet's code pops into DE.

xpArNov:
  dec a          ; address mode?
  jr nz,xpArOk
  ld a,(VPFLAG)
  or a           ; for VARPTR?
  jp nz,xpArVp
  ld a,$E5       ; PUSH HL
  rst $08

xpArOk:
  jp xpCbOk      ; success
