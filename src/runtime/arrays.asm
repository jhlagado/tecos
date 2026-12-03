; Arrays. An array's cell is a word,
; the address of its block, or zero
; until it is dimensioned. Blocks are
; laid end to end from context word 20,
; just past the control arena, up to
; word 10, the free end, and must stay
; below word 12, the strings' low end.
; A block that does not fit runs the
; string collector, when context word
; 22 names one, and is tried once more.
; A block is:
;
;   +0  the subscript count, n
;   +1  the element size: 4 for f32, 2
;       for an integer, 3 for a string
;       descriptor
;   +2  n size words, each the upper
;       bound plus one
;   +2+2n the elements, all zero when
;       made, the first subscript
;       varying fastest
;
; The imports are the console context,
; the transfer module's error raise and
; the integer conversions. Errors are
; at the current line.

; AR_DIM, AR_GET and AR_ADR take HL,
; the array's cell, DE, the first of B
; subscript slots, already words from
; AR_SUB, and C, the element size.
; Slots are 5 bytes apart. Main
; registers change.

; Floor the f32 subscript in the slot
; at HL to a word in place, as soon as
; it is computed and before the next
; one is. Beyond 32767
; is F32I16's ILLEGAL QUANTITY, and a
; negative subscript is the same here.

AR_SUB:
  ld d,h
  ld e,l         ; result in place
  push hl
  call F32I16    ; floor to a word
  pop hl
  inc hl         ; its high byte
  bit 7,(hl)     ; negative?
  jp nz,ARIQ
  ret

; DIM: make the block, with each bound
; from its subscript. An array already
; made, by DIM or by use, is REDIM'D
; ARRAY.

AR_DIM:
  call ARSAVE    ; keep the arguments
  ld a,(hl)      ; the block address
  inc hl
  or (hl)        ; made already?
  jp nz,ARREDIM
  xor a          ; bounds from the slots
  jp ARALLOC

; Load the element into the first slot:
; an f32 value, an integer made f32, or
; a string's descriptor.

AR_GET:
  call AR_ADR    ; HL = the element
  ld de,(ARSLOT)
  ld a,(ARSIZE)
  cp 2           ; an integer?
  jp z,I16F32
  ld c,a
  ld b,0         ; 4 or 3 bytes
  ldir
  ret

; Return HL at the element of the
; integer array whose cell is HL, for
; the subscripts DE and BC, signed
; words, the first in DE. A negative
; one is ILLEGAL QUANTITY. An array made
; with two, both inside their bounds,
; is answered here: block + 6 + (second
; * first size + first) * 2, the
; product by the second's bits when it
; is a byte, the subscripts kept in
; registers. Else AR_ADR, for the array
; to be made or the error raised. Main
; registers change.

AR_TWO:
  ld a,d
  or b           ; either negative?
  jp m,ARIQ
  push hl        ; the cell
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; HL = the block
  or h           ; made yet?
  jr z,ARTWOG
  ld a,(hl)
  cp 2           ; made with two?
  jr nz,ARTWOG
  push de        ; the first
  inc hl
  inc hl         ; the first size
  ld a,e
  sub (hl)
  ld e,(hl)      ; flags kept
  inc hl
  ld a,d
  sbc a,(hl)     ; first - size
  ld d,(hl)      ; DE = first size
  jr nc,ARTWOX   ; outside
  inc hl
  ld a,c
  sub (hl)       ; the second size
  inc hl
  ld a,b
  sbc a,(hl)     ; second - size
  jr nc,ARTWOX   ; outside
  inc hl         ; the elements
  ex (sp),hl     ; HL = the first
  ld a,b
  or a           ; the second a byte?
  jr nz,ARTWOW   ; no: the long way
  or c           ; A = the second

; The product of the second and the
; size, added to the first in HL, one
; bit of the second at a time from the
; right while any are left: SRL sets Z
; with the last, which ADD HL,DE keeps.

ARTWOL:
  srl a          ; the next bit
  jr nc,ARTWOS   ; clear
  add hl,de      ; set: the size

ARTWOS:
  jr z,ARTWOD    ; no bits left
  sla e
  rl d           ; the size doubles
  jr ARTWOL

ARTWOW:
  push hl        ; the first
  ld h,b
  ld l,c         ; the second
  call ARMUL     ; times the size
  pop de
  add hl,de      ; plus the first

ARTWOD:
  add hl,hl      ; two bytes each
  pop de         ; the elements
  add hl,de      ; the element
  pop de         ; drop the cell
  ret

ARTWOX:
  pop de         ; the first

ARTWOG:
  pop hl         ; the cell
  ld (ARSUBS),de
  ld (ARSUBS+5),bc
  ld de,ARSUBS   ; two slots
  ld bc,$0202    ; two, size 2
  jp AR_ADR

; Return HL at the element of the
; integer array whose cell is HL, for
; the one subscript in DE, a signed
; word. A negative subscript is ILLEGAL
; QUANTITY. An array already made with
; one subscript, and a subscript inside
; its bound, is answered here. Anything
; else goes to AR_ADR, for the array to
; be made or the error raised. Main
; registers change.

AR_ONE:
  bit 7,d        ; negative?
  jp nz,ARIQ
  push hl        ; the cell
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; HL = the block
  or h           ; made yet?
  jr z,ARONEGEN
  ld a,(hl)
  dec a          ; one subscript?
  jr nz,ARONEGEN
  inc hl
  inc hl         ; its size word
  ld c,(hl)
  inc hl
  ld b,(hl)      ; BC = the size
  inc hl         ; the elements
  ex de,hl       ; HL = the subscript

; Subscript - size borrows when the
; subscript is inside the bound. Adding
; the size back then passes FFFFh, so
; the ADD's carry says the same, and HL
; is the subscript again.

  or a           ; no borrow in
  sbc hl,bc      ; inside the bound?
  add hl,bc      ; CF: inside
  jr nc,ARONEOUT
  add hl,hl      ; two bytes each
  add hl,de      ; the element
  pop de         ; drop the cell
  ret

ARONEOUT:
  ex de,hl       ; DE = the subscript

ARONEGEN:
  pop hl         ; the cell
  ld (ARWORD),de
  ld de,ARWORD   ; as a slot's word
  ld bc,$0102    ; one subscript, size 2

; AR_ADR follows.

; Return HL at the element. An array not
; yet made is made first with a bound of
; 10 for each subscript, as in Microsoft
; BASIC. The wrong number of subscripts,
; or one past its bound, is BAD
; SUBSCRIPT.

AR_ADR:
  call ARSAVE    ; keep the arguments

; One subscript, inside the bound of an
; array already made with one, is the
; usual case and is answered at once:
; block + 4 + subscript * size.

  dec b          ; one subscript?
  jr nz,ARAGEN
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; HL = the block
  or h           ; made yet?
  jr z,ARAGEN
  ld a,(hl)
  dec a          ; made with one?
  jr nz,ARAGEN
  ld b,h
  ld c,l         ; BC = the block
  inc hl
  inc hl         ; its size word
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; HL = the size
  ex de,hl       ; HL = the slot
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; HL = the subscript
  ex de,hl       ; DE = it, HL = size
  scf            ; size - subscript - 1
  sbc hl,de      ; borrows when outside
  jr c,ARAGEN    ; the general error
  ld h,d
  ld l,e
  add hl,hl      ; twice the subscript
  ld a,(ARSIZE)
  cp 3           ; flags for the size
  jr c,ARAONE    ; 2: an integer
  add hl,de      ; 3: a descriptor
  jr z,ARAONE
  add hl,de      ; 4: an f32

ARAONE:
  add hl,bc      ; from the block
  ld bc,4        ; past its header
  add hl,bc
  ret

ARAGEN:
  ld hl,(ARCELL)
  ld a,(hl)      ; the block address
  inc hl
  or (hl)        ; made yet?
  ld a,1         ; no: bounds of 10
  call z,ARALLOC
  ld hl,(ARCELL)
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the block
  ld (ARBLOCK),de
  ld a,(de)      ; its subscript count
  ld hl,ARN
  cp (hl)        ; as many as given?
  jp nz,ARBAD

; Horner's rule from the last subscript:
; index = index * size + subscript.

  ld hl,0        ; nothing folded yet
  ld (ARACC),hl  ; the index so far
  ld b,a         ; subscripts to fold
  ld c,b         ; C = last + 1

ARAFOLD:
  dec c          ; the next one down
  push bc
  call ARSLOTK   ; DE = subscript C
  push de
  call ARSIZEK   ; HL = its size
  pop de
  push hl
  or a           ; clear borrow
  sbc hl,de      ; subscript < size?
  pop hl
  jp c,ARBAD
  jp z,ARBAD

; The block fitted in memory, so the
; index cannot pass FFFFh.

  push de        ; the subscript
  ex de,hl       ; DE = the size
  ld hl,(ARACC)
  ld a,h
  or l           ; nothing folded yet?
  call nz,ARMUL  ; index * size
  pop de
  add hl,de      ; plus the subscript
  ld (ARACC),hl
  pop bc
  djnz ARAFOLD

; Address = block + 2 + 2n + index*size.
; The size is 2, 3 or 4, so the index
; is doubled, then added once or twice
; more.

  ld hl,(ARACC)
  ld d,h
  ld e,l         ; DE = the index
  add hl,hl      ; twice it
  ld a,(ARSIZE)
  cp 3           ; flags for the size
  jr c,ARAOFF    ; 2: an integer
  add hl,de      ; 3: a descriptor
  jr z,ARAOFF
  add hl,de      ; 4: an f32

ARAOFF:
  ex de,hl       ; DE = byte offset
  ld a,(ARN)     ; n
  ld l,a
  ld h,0
  inc hl         ; n + 1 header words
  add hl,hl      ; header bytes
  add hl,de
  ld de,(ARBLOCK)
  add hl,de      ; the element
  ret

; Keep the arguments HL, DE, B and C.
; HL, DE and BC survive, A changes.

ARSAVE:
  ld (ARCELL),hl
  ld (ARSLOT),de
  ld a,b         ; subscript count
  ld (ARN),a
  ld a,c         ; element size
  ld (ARSIZE),a
  ret

; Return HL at the payload of slot C.
; BC survives, DE changes.

ARSLOTP:
  ld l,c         ; slot number
  ld h,0
  ld e,l
  ld d,h         ; DE = the same
  add hl,hl
  add hl,hl      ; four times it
  add hl,de      ; five bytes a slot
  ld de,(ARSLOT)
  add hl,de      ; its payload
  ret

; Return DE, the subscript word in slot
; C. BC survives, HL changes.

ARSLOTK:
  call ARSLOTP   ; HL = slot C
  ld e,(hl)      ; the subscript
  inc hl
  ld d,(hl)
  ret

; Return HL, size word C of the block
; at ARBLOCK. BC survives, A and DE
; change.

ARSIZEK:
  ld l,c         ; subscript number
  ld h,0
  add hl,hl      ; two bytes a word
  inc hl
  inc hl         ; past n and the size
  ld de,(ARBLOCK)
  add hl,de      ; its address
  ld a,(hl)      ; size low byte
  inc hl
  ld h,(hl)
  ld l,a         ; HL = the size
  ret

; Make the block for the array saved by
; ARSAVE and store its address in the
; cell. A is zero to take each bound
; from its subscript, or nonzero for a
; bound of 10. A block too large for
; memory, even after collecting the
; strings, is OUT OF MEMORY. Main
; registers change.

ARALLOC:
  ld (ARAUTO),a
  ld hl,1        ; the element count
  ld (ARACC),hl
  ld a,(ARN)
  ld c,a         ; subscripts to size

ARCOUNT:
  dec c          ; the next one down
  call ARSIZEC   ; DE = its size
  push bc
  ld hl,(ARACC)
  call ARMUL     ; count * size
  pop bc
  jp c,AROOM     ; past FFFFh
  ld (ARACC),hl
  inc c
  dec c          ; any more?
  jr nz,ARCOUNT
  ld a,(ARSIZE)
  ld e,a
  ld d,0         ; the element size
  call ARMUL     ; the elements' bytes
  jp c,AROOM
  ld a,(ARN)     ; n
  ld e,a
  ld d,0
  inc de         ; n + 1 header words
  ex de,hl
  add hl,hl      ; header bytes
  add hl,de      ; the block's bytes
  jp c,AROOM
  ld (ARBYTES),hl
  xor a          ; not collected yet
  ld (ARTRIED),a

ARROOM:
  ld hl,(RT_CTX+10)
  ld de,(ARBYTES)
  add hl,de      ; the block's end
  jr c,ARGC
  ex de,hl       ; DE = the block's end
  ld hl,(RT_CTX+12)
  or a           ; clear borrow
  sbc hl,de      ; below the strings?
  jr nc,ARFITS

; No room: collect the strings once,
; when there is a collector, and look
; again.

ARGC:
  ld a,(ARTRIED)
  or a           ; collected already?
  jp nz,AROOM
  inc a          ; only once
  ld (ARTRIED),a
  ld hl,(RT_CTX+22)
  ld a,h
  or l           ; a collector?
  jp z,AROOM
  call ARHOOK    ; collect strings
  jr ARROOM      ; and try again

; Take the block from the free end.

ARFITS:
  ld hl,(RT_CTX+10)
  ld (ARBLOCK),hl
  ld (RT_CTX+10),de

; Zero the block by copying its first
; byte along it. It has at least 6
; bytes, so the count is not zero. Then
; write its header.

  ld (hl),0      ; the first byte
  ld d,h
  ld e,l
  inc de         ; one byte behind
  ld bc,(ARBYTES)
  dec bc         ; the rest
  ldir
  ld hl,(ARBLOCK)
  ld a,(ARN)
  ld (hl),a      ; n
  inc hl
  ld a,(ARSIZE)
  ld (hl),a      ; the element size
  ld c,0         ; first subscript

ARHEAD:
  push bc        ; subscript number
  call ARSIZEC   ; DE = its size
  ld l,c
  ld h,0
  add hl,hl      ; two bytes a word
  inc hl
  inc hl         ; past n and the size
  ld bc,(ARBLOCK)
  add hl,bc      ; its size word
  ld (hl),e
  inc hl
  ld (hl),d
  pop bc
  inc c          ; the next subscript
  ld a,(ARN)
  cp c           ; all written?
  jr nz,ARHEAD
  ld hl,(ARCELL)
  ld de,(ARBLOCK)
  ld (hl),e      ; the cell names it
  inc hl
  ld (hl),d
  ret

; Return DE, the size for subscript C:
; 11 for a bound of 10, or the
; subscript word plus one. BC survives,
; A and HL change.

ARSIZEC:
  ld de,11       ; 0 to 10
  ld a,(ARAUTO)
  or a           ; the default bound?
  ret nz
  push bc
  call ARSLOTK   ; DE = the subscript
  pop bc
  inc de         ; 0 to the subscript
  ret

; A CALL here calls the collector at HL.

ARHOOK:
  jp (hl)

; Return HL = HL * DE, with carry set
; when the product passes FFFFh. A, BC
; and DE change.

ARMUL:
  ld b,h
  ld c,l         ; BC = multiplicand
  ld hl,0        ; the product
  ld a,16        ; multiplier bits

ARMLOOP:
  add hl,hl      ; product doubles
  ret c          ; too wide
  ex de,hl
  add hl,hl      ; next multiplier bit
  ex de,hl
  jr nc,ARMSKIP
  add hl,bc      ; add multiplicand
  ret c          ; too wide

; DEC leaves the carry clear from the
; last ADD.

ARMSKIP:
  dec a
  jr nz,ARMLOOP
  ret            ; carry clear

ARIQ:
  ld de,ARIQM    ; ILLEGAL QUANTITY
  ld b,ARIQN
  jr ARRAISE

ARBAD:
  ld de,ARBADM   ; BAD SUBSCRIPT
  ld b,ARBADN
  jr ARRAISE

ARREDIM:
  ld de,ARREDM   ; REDIM'D ARRAY
  ld b,ARREDN
  jr ARRAISE

AROOM:
  ld de,AROOMM   ; OUT OF MEMORY
  ld b,AROOMN

ARRAISE:
  ld hl,(RT_CTX)
  jp GORAIS      ; never returns

ARIQM:    DB    "?ILLEGAL QUANTITY"
          DB    " ERROR IN "
ARIQN     EQU   $-ARIQM
ARBADM:   DB    "?BAD SUBSCRIPT"
          DB    " ERROR IN "
ARBADN    EQU   $-ARBADM
ARREDM:   DB    "?REDIM'D ARRAY"
          DB    " ERROR IN "
ARREDN    EQU   $-ARREDM
AROOMM:   DB    "?OUT OF MEMORY"
          DB    " ERROR IN "
AROOMN    EQU   $-AROOMM
ARWORD:   DW    0
ARSUBS:   DB    0,0,0,0,0,0,0
ARCELL:   DW    0
ARSLOT:   DW    0
ARBLOCK:  DW    0
ARACC:    DW    0
ARBYTES:  DW    0
ARN:      DB    0
ARSIZE:   DB    0
ARAUTO:   DB    0
ARTRIED:  DB    0
