; Arrays grow up from the end of the
; control arena, at context word 10,
; toward the strings, whose low end is
; context word 12. A block that does not
; fit runs the string collector, when
; there is one at context word 22, and
; is tried once more. A block holds the
; subscript count, the element size, a
; size word for each subscript and the
; elements, all zero. The imports are
; the console context, the transfer
; module's error raise and the
; conversions.

; Each entry takes HL, the array's cell,
; DE, the first of B subscript slots,
; and C, the element size. Slots are 5
; bytes apart. Main registers change.

; DIM the array. One already dimensioned
; is REDIM'D ARRAY.

AR_DIM:
  call ARSAVE    ; keep the arguments
  ld a,(hl)      ; block address
  inc hl
  or (hl)        ; dimensioned already?
  jp nz,ARREDIM
  call ARINDEX   ; subscripts to words
  xor a          ; sizes from subscripts
  jp ARALLOC

; Load the element into the first slot.

AR_GET:
  call AR_ADR    ; HL = the element
  ld de,(ARSLOT)
  ld a,(ARSIZE)
  cp 4           ; f32 element
  jp nz,I16F32   ; integer element
  ld bc,4        ; one f32 value
  ldir
  ret

; Return HL at the element. An array not
; yet dimensioned gets 11 elements per
; subscript first. A subscript count or
; value that does not fit is BAD
; SUBSCRIPT.

AR_ADR:
  call ARSAVE    ; keep the arguments
  call ARINDEX   ; subscripts to words
  ld hl,(ARCELL)
  ld a,(hl)      ; block address
  inc hl
  or (hl)        ; dimensioned yet?
  ld a,1         ; sizes of 11
  call z,ARALLOC
  ld hl,(ARCELL)
  ld e,(hl)
  inc hl
  ld d,(hl)      ; the block
  ld (ARBLOCK),de
  ld a,(de)      ; its subscript count
  ld hl,ARN
  cp (hl)        ; as many as given?
  jp nz,ARBAD

; Horner's rule from the last subscript:
; index = index * size + subscript.

  ld hl,0        ; nothing folded yet
  ld (ARACC),hl  ; index so far
  ld b,a         ; subscripts to fold
  ld c,b         ; C = last + 1

ARAFOLD:
  dec c          ; next subscript down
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
  push de        ; subscript
  ex de,hl       ; DE = size
  ld hl,(ARACC)
  call ARMUL     ; index * size
  pop de
  add hl,de      ; plus the subscript
  ld (ARACC),hl
  pop bc
  djnz ARAFOLD

; Address = block + 2 + 2n + index*size.

  ld hl,(ARACC)
  ld a,(ARSIZE)
  ld e,a
  ld d,0         ; element size
  call ARMUL
  ex de,hl       ; DE = byte offset
  ld a,(ARN)     ; subscript count
  ld l,a
  ld h,0
  inc hl         ; header words
  add hl,hl      ; header bytes
  add hl,de
  ld de,(ARBLOCK)
  add hl,de      ; the element
  ret

; Keep HL, DE, B and C. HL survives.

ARSAVE:
  ld (ARCELL),hl
  ld (ARSLOT),de
  ld a,b         ; subscript count
  ld (ARN),a
  ld a,c         ; element size
  ld (ARSIZE),a
  ret

; Floor each subscript slot to a word in
; place. Beyond 32767 is ILLEGAL
; QUANTITY from F32I16, and so is a
; negative subscript.

ARINDEX:
  ld a,(ARN)
  ld b,a         ; slots to convert

ARILOOP:
  dec b          ; next slot down
  push bc
  ld c,b
  call ARSLOTP   ; HL = slot C
  ld d,h
  ld e,l         ; result in place
  push hl
  call F32I16    ; floor to a word
  pop hl
  inc hl         ; its high byte
  bit 7,(hl)     ; negative?
  jp nz,ARIQ
  pop bc
  inc b          ; undo for DJNZ
  djnz ARILOOP
  ret

; HL at the payload of slot C.

ARSLOTP:
  ld l,c         ; slot number
  ld h,0
  ld e,l
  ld d,h         ; slot number
  add hl,hl
  add hl,hl      ; four times it
  add hl,de      ; five bytes a slot
  ld de,(ARSLOT)
  add hl,de      ; its payload
  ret

; DE = the word in slot C. BC survives.

ARSLOTK:
  call ARSLOTP   ; HL = slot C
  ld e,(hl)      ; the subscript
  inc hl
  ld d,(hl)
  ret

; HL = the block's size word C.

ARSIZEK:
  ld l,c         ; subscript number
  ld h,0
  add hl,hl      ; two bytes a word
  inc hl
  inc hl         ; after count, size
  ld de,(ARBLOCK)
  add hl,de      ; its address
  ld a,(hl)      ; size low byte
  inc hl
  ld h,(hl)
  ld l,a         ; size word
  ret

; Take a zeroed block and store it in
; the cell. A is zero when sizes come
; from the subscript words and nonzero
; for 11 each.

ARALLOC:
  ld (ARAUTO),a
  ld hl,1        ; element count
  ld (ARACC),hl
  ld a,(ARN)
  ld c,a         ; subscripts to size

ARCOUNT:
  dec c          ; next subscript down
  call ARSIZEC   ; DE = its size
  push bc
  ld hl,(ARACC)
  call ARMUL     ; count * size
  pop bc
  jp c,AROOM
  ld (ARACC),hl
  inc c
  dec c          ; any more?
  jr nz,ARCOUNT
  ld a,(ARSIZE)
  ld e,a
  ld d,0         ; element size
  call ARMUL     ; element bytes
  jp c,AROOM
  ld a,(ARN)     ; subscript count
  ld e,a
  ld d,0
  inc de         ; header words
  ex de,hl
  add hl,hl      ; header bytes
  add hl,de      ; block bytes
  jp c,AROOM
  ld (ARBYTES),hl
  xor a          ; not collected yet
  ld (ARTRIED),a

ARROOM:
  ld hl,(RT_CTX+10)
  ld de,(ARBYTES)
  add hl,de      ; the block's end
  jr c,ARGC
  ex de,hl       ; DE = block end
  ld hl,(RT_CTX+12)
  or a           ; clear borrow
  sbc hl,de      ; below the strings?
  jr nc,ARFITS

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

ARFITS:
  ld hl,(RT_CTX+10)
  ld (ARBLOCK),hl
  ld (RT_CTX+10),de

; Zero the block, then write its header.

  ld (hl),0      ; first byte
  ld d,h
  ld e,l
  inc de         ; spread it on
  ld bc,(ARBYTES)
  dec bc         ; the rest
  ldir
  ld hl,(ARBLOCK)
  ld a,(ARN)
  ld (hl),a      ; subscript count
  inc hl
  ld a,(ARSIZE)
  ld (hl),a      ; element size
  ld c,0         ; first subscript

ARHEAD:
  push bc        ; subscript number
  call ARSIZEC   ; DE = its size
  ld l,c
  ld h,0
  add hl,hl      ; two bytes a word
  inc hl
  inc hl         ; after count, size
  ld bc,(ARBLOCK)
  add hl,bc      ; its size word
  ld (hl),e      ; the size word
  inc hl
  ld (hl),d
  pop bc
  inc c          ; next subscript
  ld a,(ARN)
  cp c           ; all written?
  jr nz,ARHEAD
  ld hl,(ARCELL)
  ld de,(ARBLOCK)
  ld (hl),e      ; cell names block
  inc hl
  ld (hl),d
  ret

; DE = the size for subscript C: 11, or
; the subscript word plus one. BC
; survives.

ARSIZEC:
  ld de,11       ; 0 to 10
  ld a,(ARAUTO)
  or a
  ret nz
  push bc
  call ARSLOTK   ; DE = the subscript
  pop bc
  inc de         ; 0 to the subscript
  ret

; Call the collector at HL.

ARHOOK:
  jp (hl)

; HL = HL * DE with carry set when the
; product passes FFFFh. A, BC and DE
; change.

ARMUL:
  ld b,h
  ld c,l         ; multiplicand
  ld hl,0        ; product
  ld a,16        ; multiplier bits

ARMLOOP:
  add hl,hl      ; product doubles
  ret c          ; too wide
  ex de,hl
  add hl,hl      ; top multiplier bit
  ex de,hl
  jr nc,ARMSKIP
  add hl,bc      ; add multiplicand
  ret c          ; too wide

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
ARCELL:   DW    0
ARSLOT:   DW    0
ARBLOCK:  DW    0
ARACC:    DW    0
ARBYTES:  DW    0
ARN:      DB    0
ARSIZE:   DB    0
ARAUTO:   DB    0
ARTRIED:  DB    0
