; Strings. A value is a three-byte
; descriptor: length, then the address
; of its bytes. Bytes of a computed
; string live in string space, which
; grows down from the CPU stack's
; reservation, at context word 12,
; toward the arrays' end at word 10. A
; full space is compacted to its top
; and tried once more. The roots are
; the string variables, string array
; elements and string values in the
; evaluation arena. Literal bytes stay
; in the image and never move. The
; imports are the console context and
; the transfer module's error raise.

; Record the roots and install the
; collector. HL is the first string
; variable cell, DE their byte count
; and BC the evaluation arena. Main
; registers change.

ST_INIT:
  ld (SRCELLS),hl
  ld (SRLEN),de
  ld (SREVAL),bc
  ld hl,ST_GC    ; the collector
  ld (RT_CTX+22),hl
  ret

; Join the strings in the slot payloads
; at HL and DE into the one at HL. Over
; 255 bytes is STRING TOO LONG. Main
; registers change.

ST_CAT:
  ld (SRLEFT),hl

; Keep the slots: the collector updates
; their descriptors.

  ld (SRRIGHT),de
  ld a,(de)      ; right length
  add a,(hl)     ; plus left length
  jp c,STLONG
  call STALLOC   ; HL = new bytes
  ld (SRNEW),hl
  ex de,hl       ; DE = destination
  ld hl,(SRLEFT)
  call STCOPY    ; left bytes
  ld hl,(SRRIGHT)
  call STCOPY    ; then right bytes
  ld hl,(SRLEFT)
  ld de,(SRRIGHT)
  ld a,(de)      ; right length
  add a,(hl)     ; joined length
  ld (hl),a
  inc hl
  ld de,(SRNEW)  ; zero when empty
  ld (hl),e      ; joined address
  inc hl
  ld (hl),d
  ret

; LEN and ASC: the slot at HL becomes
; the length, or the first byte's code,
; as f32. ASC of an empty string is
; ILLEGAL QUANTITY. Main registers
; change.

ST_LEN:
  ld a,(hl)      ; the length
  jr ST_BYTE

ST_ASC:
  ld a,(hl)
  or a           ; empty?
  jp z,STIQ
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)      ; its bytes
  dec hl
  dec hl
  ld a,(de)      ; the first one

; Store byte A as f32 at HL. Main
; registers change.

ST_BYTE:
  ld (hl),0      ; low mantissa bytes
  inc hl
  ld (hl),0
  inc hl
  ld c,134       ; exponent for bit 7
  or a           ; zero?
  jr nz,STBNORM
  ld (hl),a
  inc hl
  ld (hl),a      ; f32 zero
  ret

STBNORM:
  bit 7,a        ; top bit reached?
  jr nz,STBTOP
  add a,a        ; shift it up
  dec c          ; one less exponent
  jr STBNORM

STBTOP:
  and $7F        ; the hidden bit goes
  ld b,a
  ld a,c
  rrca           ; exponent bit 0
  and $80        ; to bit 7
  or b
  ld (hl),a      ; mantissa top byte
  inc hl
  ld a,c
  srl a          ; exponent bits 7-1
  ld (hl),a      ; sign 0
  ret

; CHR$: the slot at HL holds a byte as a
; 16-bit integer and becomes the
; one-byte string. Main registers
; change.

ST_CHR:
  ld (SRLEFT),hl
  ld c,(hl)      ; the code
  ld b,1         ; once
  jr STGMAKE

; STRING$: HL is the count's slot and DE
; the character's, each a byte as a
; 16-bit integer, or when A is nonzero
; a string whose first byte is used. An
; empty one is ILLEGAL QUANTITY. The
; count's slot becomes the result. Main
; registers change.

ST_STG:
  ld (SRLEFT),hl
  ld b,(hl)      ; the count
  ex de,hl
  ld c,(hl)      ; a code or a length
  or a           ; a string?
  jr z,STGMAKE
  inc c
  dec c          ; empty?
  jp z,STIQ
  inc hl
  ld a,(hl)      ; its address
  inc hl
  ld h,(hl)
  ld l,a         ; its bytes
  ld c,(hl)      ; the first

; Make B copies of byte C the string in
; the slot at SRLEFT.

STGMAKE:
  push bc        ; count and byte
  ld a,b         ; its length
  call STALLOC   ; HL = its place
  pop bc
  ex de,hl       ; DE = its place
  ld hl,(SRLEFT)
  ld (hl),b      ; the length
  inc hl
  ld (hl),e      ; its address
  inc hl
  ld (hl),d
  inc b
  dec b          ; no bytes?
  ret z

STGFILL:
  ld a,c         ; the byte
  ld (de),a
  inc de         ; the next place
  djnz STGFILL
  ret

; INKEY$: the next key, if any, as a
; one-byte string in the slot at DE, or
; "" when none is waiting. Main
; registers change.

ST_KEY:
  ld (SRLEFT),de
  ld e,$FF       ; direct input
  ld c,6         ; direct console
  push ix        ; BDOS may use
  push iy
  call 5         ; poll for a key
  pop iy
  pop ix         ; restored
  ld c,a         ; the key or 0
  ld b,1         ; one byte
  or a           ; none?
  jr nz,STGMAKE
  ld b,a         ; then ""
  jr STGMAKE

; LEFT$, RIGHT$ and MID$: HL is the
; string's slot and DE the next one,
; then the one after it, each holding a
; byte as a 16-bit integer. A is 0 for
; LEFT$, 1 RIGHT$, 2 MID$ with a length
; and 3 MID$ without. A MID$ start of 0
; is ILLEGAL QUANTITY. The string's
; slot becomes the result. Main
; registers change.

ST_SUB:
  ld (SRLEFT),hl
  ld (SRRIGHT),de
  ld c,(hl)      ; its length L
  ld b,a         ; mode
  ld a,(de)      ; first byte argument
  ld l,a
  ld a,b
  cp 2           ; MID$?
  jr nc,STSMID
  ld a,l         ; LEFT$ or RIGHT$ n
  cp c           ; more than L?
  jr c,STSN
  ld a,c         ; at most L

STSN:
  ld e,a         ; the length
  ld d,0         ; LEFT$ starts at 0
  dec b          ; RIGHT$?
  jr nz,STSTAKE
  ld a,c
  sub e          ; starts at L-n
  ld d,a
  jr STSTAKE

STSMID:
  ld a,l         ; the start
  or a           ; 0 is refused
  jp z,STIQ
  dec a          ; from 0
  ld d,a
  ld e,255       ; to the end
  ld a,b
  cp 3           ; no length?
  jr z,STSCLIP
  push de
  ld hl,(SRRIGHT)
  ld de,5        ; the next slot
  add hl,de
  pop de
  ld e,(hl)      ; the length wanted

STSCLIP:
  ld a,c
  sub d          ; bytes after start
  jr nc,STSROOM
  xor a          ; start past the end

STSROOM:
  cp e           ; fewer than wanted?
  jr nc,STSTAKE
  ld e,a

; Take E bytes from offset D.

STSTAKE:
  ld a,e
  ld (SRWANT),a
  ld a,d
  ld (SROFF),a   ; the offset
  ld a,e
  call STALLOC   ; HL = their place
  ex de,hl       ; DE = destination
  ld hl,(SRLEFT)
  inc hl         ; source address
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; source bytes
  ld a,(SROFF)   ; the offset
  ld c,a
  ld b,0
  add hl,bc      ; from the offset
  push de        ; destination
  ld a,(SRWANT)
  ld c,a         ; count
  or a           ; nothing to take?
  jr z,STSDONE
  ldir

STSDONE:
  pop de         ; the new bytes
  ld hl,(SRLEFT)
  ld a,(SRWANT)
  ld (hl),a      ; new length
  inc hl
  ld (hl),e      ; new address
  inc hl
  ld (hl),d
  ret

STIQ:
  ld de,STIQM    ; ILLEGAL QUANTITY
  ld b,STIQN
  jp STRAISE

; STR$: make a string of the B bytes at
; HL, outside string space, in the slot
; at DE. Main registers change.

ST_MAKE:
  ld (SRLEFT),de
  ld (SRRIGHT),hl
  ld a,b         ; its length
  call STALLOC   ; HL = its place
  ex de,hl       ; DE = destination
  push de
  ld hl,(SRRIGHT)
  ld a,(SRWANT)  ; zero when empty
  ld c,a
  ld b,0         ; bytes to copy
  or a
  jr z,STMKD
  ldir

STMKD:
  pop de         ; the new bytes
  ld hl,(SRLEFT)
  ld a,(SRWANT)
  ld (hl),a      ; its length
  inc hl
  ld (hl),e      ; its address
  inc hl
  ld (hl),d
  ret

; Copy the bytes of the descriptor at HL
; to DE, leaving DE after them. Main
; registers change.

STCOPY:
  ld c,(hl)      ; its length
  ld b,0
  inc hl
  ld a,(hl)      ; its address
  inc hl
  ld h,(hl)
  ld l,a         ; HL = its bytes
  ld a,c
  or a           ; nothing to copy?
  ret z
  ldir
  ret

; Compare the strings in the slot
; payloads at HL and DE with relation
; mask A: 1 greater, 2 equal, 4 less.
; The left slot becomes the f32 result,
; -1 when the relation holds and else
; 0, tagged numeric. Bytes compare
; unsigned and a prefix is less. Main
; registers change.

ST_CMP:
  ld (SRLEFT),hl
  ld (SRMASK),a
  ld b,(hl)      ; left length
  inc hl
  ld a,(hl)      ; left address
  inc hl
  ld h,(hl)
  ld l,a         ; left bytes
  ex de,hl
  ld c,(hl)      ; right length
  inc hl
  ld a,(hl)      ; right address
  inc hl
  ld h,(hl)
  ld l,a         ; right bytes
  ex de,hl

STCLOOP:
  ld a,b
  or a           ; left exhausted?
  jr z,STCLEND
  ld a,c
  or a           ; right exhausted?
  jr z,STCGT     ; left is longer
  ld a,(de)      ; right byte
  cp (hl)        ; against left byte
  jr c,STCGT     ; left byte greater
  jr nz,STCLT    ; left byte less
  inc hl         ; next left byte
  inc de
  dec b
  dec c          ; one fewer each
  jr STCLOOP

STCLEND:
  ld a,c
  or a           ; both exhausted?
  ld a,2         ; equal
  jr z,STCSET

STCLT:
  ld a,4         ; less
  jr STCSET

STCGT:
  ld a,1         ; greater

STCSET:
  ld hl,SRMASK
  and (hl)       ; relation holds?
  ld hl,(SRLEFT)
  dec hl
  ld (hl),0      ; numeric tag
  inc hl
  ld (hl),0      ; f32 bytes 0 and 1
  inc hl
  ld (hl),0
  inc hl
  jr z,STCZERO
  ld (hl),$80    ; -1 is BF800000h
  inc hl
  ld (hl),$BF
  ret

STCZERO:
  ld (hl),0      ; zero
  inc hl
  ld (hl),0
  ret

; Return HL at A new bytes, or 0 for
; none. A full space is collected and
; tried again; still full is OUT OF
; MEMORY. Every descriptor stays valid,
; but raw addresses into string space
; may move. Main registers change.

STALLOC:
  ld (SRWANT),a  ; callers read it back
  ld hl,0        ; empty needs no bytes
  or a
  ret z
  call STTRY     ; room now?
  ret nc
  call ST_GC     ; compact the space
  ld a,(SRWANT)
  call STTRY     ; room after it?
  ret nc
  ld de,STROOM   ; OUT OF MEMORY
  ld b,STROOMN
  jr STRAISE

; Take A bytes below string low if they
; stay above the arrays' end. Return HL
; at them with carry clear, or carry
; set and nothing taken.

STTRY:
  ld e,a
  ld d,0         ; bytes wanted
  ld hl,(RT_CTX+12)
  or a           ; clear borrow
  sbc hl,de      ; the new string low
  ret c          ; wrapped
  ex de,hl       ; DE = new low
  ld hl,(RT_CTX+10)
  or a           ; clear borrow
  sbc hl,de      ; arrays end above?
  jr z,STTFIT    ; an exact fit
  ccf            ; carry means no room
  ret c

STTFIT:
  ex de,hl       ; HL = new low
  ld (RT_CTX+12),hl
  ret

STLONG:
  ld de,STLNG    ; STRING TOO LONG
  ld b,STLNGN

STRAISE:
  ld hl,(RT_CTX)
  jp GORAIS      ; never returns

; Compact string space to its top. Move
; the live string with the highest
; address up to the free top, repoint
; every descriptor that names it, and
; repeat until none is left below the
; top. Main registers change.

ST_GC:
  ld hl,(RT_CTX+16)
  ld de,768      ; the CPU stack
  or a           ; clear borrow
  sbc hl,de
  ld (SRTOP),hl  ; new top so far

STGLOOP:
  ld hl,0        ; none found yet
  ld (SRBEST),hl
  ld hl,STFIND   ; search visitor
  ld (SRVISIT),hl
  call STWALK    ; find the highest
  ld hl,(SRBEST)
  ld a,h
  or l           ; any left?
  jr z,STGDONE
  ld a,(SRBLEN)
  ld c,a
  ld b,0         ; its length
  ld hl,(SRTOP)
  or a           ; clear borrow
  sbc hl,bc      ; its new address
  ld (SRTOP),hl
  ex de,hl
  ld hl,(SRBEST)
  or a           ; clear borrow
  sbc hl,de      ; already there?
  jr z,STGFIX
  add hl,de      ; HL = old address
  add hl,bc
  dec hl         ; its last byte
  ex de,hl
  add hl,bc
  dec hl         ; destination last
  ex de,hl
  lddr           ; move it up

STGFIX:
  ld hl,STREPT   ; repoint visitor
  ld (SRVISIT),hl
  call STWALK    ; repoint descriptors
  jr STGLOOP

STGDONE:
  ld hl,(SRTOP)
  ld (RT_CTX+12),hl
  ret

; Visit each root descriptor at HL with
; the routine at SRVISIT, which may
; change AF, BC, DE and HL. Main
; registers change.

STWALK:
  ld hl,(SRCELLS)
  ld de,(SRLEN)

STWCELL:
  ld a,d
  or e           ; cells left?
  jr z,STWSLOT
  call STVISIT
  inc hl
  inc hl
  inc hl         ; next cell
  dec de
  dec de
  dec de         ; three fewer bytes
  jr STWCELL

STWSLOT:
  ld hl,(SREVAL)

; Slots below the frontier are live.

STWSLP:
  ex de,hl
  ld hl,(RT_CTX+8)
  or a           ; clear borrow
  sbc hl,de      ; below the frontier?
  ex de,hl
  jr z,STWARR
  jr c,STWARR
  ld a,(hl)      ; slot tag
  inc hl         ; its payload
  dec a          ; a string?
  call z,STVISIT
  ld de,4
  add hl,de      ; next slot
  jr STWSLP

; Array blocks lie from context word 20,
; zero when there are none, to word 10.

STWARR:
  ld hl,(RT_CTX+20)
  ld a,h
  or l           ; any arrays?
  ret z

STWBLK:
  ex de,hl
  ld hl,(RT_CTX+10)
  or a           ; clear borrow
  sbc hl,de      ; blocks left?
  ex de,hl
  ret z
  ld b,(hl)      ; subscript count
  inc hl
  ld c,(hl)      ; element size
  inc hl
  ld de,1        ; element count

STWDIM:
  push bc
  ld a,(hl)      ; size word
  inc hl
  push hl
  ld h,(hl)
  ld l,a
  call STMUL     ; size * count
  ex de,hl       ; DE = count
  pop hl
  inc hl         ; next size word
  pop bc
  djnz STWDIM
  ld a,c
  cp 3           ; string elements?
  jr nz,STWSKIP

STWELEM:
  ld a,d
  or e           ; elements left?
  jr z,STWBLK
  call STVISIT
  inc hl
  inc hl
  inc hl         ; next element
  dec de
  jr STWELEM

STWSKIP:
  push hl        ; the elements
  ex de,hl       ; HL = count
  ld e,c
  ld d,0         ; element size
  call STMUL     ; their bytes
  pop de         ; the elements
  add hl,de      ; past the elements
  jr STWBLK

; Visit HL, keeping HL, DE and BC.

STVISIT:
  push hl        ; walker state
  push de
  push bc
  call STCALL    ; the visit
  pop bc
  pop de
  pop hl         ; walker state back
  ret

STCALL:
  push hl        ; descriptor
  ld hl,(SRVISIT)
  ex (sp),hl     ; HL back, routine
  ret            ; enter it

; HL = HL * DE, both checked when the
; block was made. A, BC and DE change.

STMUL:
  ld b,h
  ld c,l         ; multiplicand
  ld hl,0        ; product
  ld a,16        ; multiplier bits

STMLOOP:
  add hl,hl      ; product doubles
  ex de,hl
  add hl,hl      ; top multiplier bit
  ex de,hl
  jr nc,STMSKIP
  add hl,bc      ; add multiplicand

STMSKIP:
  dec a
  jr nz,STMLOOP
  ret

; Keep the descriptor at HL if its bytes
; are the highest yet still below the
; free top.

STFIND:
  ld a,(hl)      ; length
  or a           ; empty is skipped
  ret z
  ld c,a
  inc hl         ; its address
  ld e,(hl)
  inc hl
  ld d,(hl)      ; its address
  ld hl,(RT_CTX+12)
  ex de,hl
  or a           ; clear borrow
  sbc hl,de      ; in string space?
  ret c
  add hl,de      ; HL = address
  ex de,hl
  ld hl,(SRTOP)
  scf            ; strictly below
  sbc hl,de      ; the free top?
  ret c
  ld hl,(SRBEST)
  scf            ; strictly above
  sbc hl,de      ; the best so far?
  ret nc
  ld (SRBEST),de
  ld a,c         ; and its length
  ld (SRBLEN),a
  ret

; Repoint the descriptor at HL if it
; names the string just moved.

STREPT:
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)      ; its address
  push hl
  ld hl,(SRBEST)
  or a           ; clear borrow
  sbc hl,de      ; the moved string?
  pop hl
  ret nz
  ld de,(SRTOP)  ; where it went
  ld (hl),d      ; its new address
  dec hl
  ld (hl),e
  ret

STROOM:   DB    "?OUT OF MEMORY"
          DB    " ERROR IN "
STROOMN   EQU   $-STROOM
STIQM:    DB    "?ILLEGAL QUANTITY"
          DB    " ERROR IN "
STIQN     EQU   $-STIQM
STLNG:    DB    "?STRING TOO LONG"
          DB    " ERROR IN "
STLNGN    EQU   $-STLNG
SRCELLS:  DW    0
SRLEN:    DW    0
SREVAL:   DW    0
SRLEFT:   DW    0
SRRIGHT:  DW    0
SRNEW:    DW    0
SRTOP:    DW    0
SRBEST:   DW    0
SRVISIT:  DW    0
SRMASK:   DB    0
SRWANT:   DB    0
SRBLEN:   DB    0
SROFF:    DB    0
