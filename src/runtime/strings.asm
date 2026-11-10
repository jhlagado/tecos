; The string functions and the string
; collector. A string value is a
; three-byte descriptor: the length,
; then the address of its bytes, which
; is zero for an empty string. Literal
; bytes stay in the program image and
; never move. A computed string's bytes
; live in string space, which grows
; down from 768 bytes below the ceiling
; (context word 16) toward the arrays.
; Context word 12 is its low end and
; word 10 the arrays' end. A string's
; bytes never change once made, so two
; descriptors may share them.

; An evaluation slot is five bytes: a
; tag, 1 for a string and 0 for a
; number, then four bytes of payload,
; a descriptor or an f32. Slots from
; the arena's base up to context word 8
; are live. The entries that take a
; slot are given its payload, and those
; that make a string write only the
; descriptor: the compiled code sets
; the tag. ST_CMP also writes its own.

; A full space is compacted to its top
; and tried once more. The collector's
; roots are the string variables, the
; live string slots and the string
; array elements. Each allocation may
; move any string's bytes, so the
; entries keep slot addresses, never
; byte addresses, across one. The
; imports are the console context and
; the transfer module's error raise.

; Record the roots and install the
; collector at context word 22, where
; DIM finds it. HL is the first string
; variable cell, DE the cells' byte
; count and BC the evaluation arena's
; base. Main registers change.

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

; Keep the slots, not the bytes: the
; collector updates the descriptors.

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

; LEN and ASC: the string in the slot
; payload at HL becomes its length, or
; its first byte's code, as f32. ASC of
; an empty string is ILLEGAL QUANTITY.
; Main registers change.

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
  ld d,(hl)      ; DE = its bytes
  dec hl
  dec hl         ; back to the slot
  ld a,(de)      ; the first one

; Store byte A as f32 at HL, as PEEK,
; INP, POS and GET's digit also use.
; A byte has at most eight significant
; bits, so the two low mantissa bytes
; are zero. Main registers change.

ST_BYTE:
  ld (hl),0      ; low mantissa bytes
  inc hl
  ld (hl),0
  inc hl
  ld c,134       ; 127 bias plus 7
  or a           ; zero?
  jr nz,STBNORM
  ld (hl),a
  inc hl
  ld (hl),a      ; f32 zero
  ret

; Shift the top set bit to bit 7, one
; less exponent each step.

STBNORM:
  bit 7,a        ; top bit reached?
  jr nz,STBTOP
  add a,a
  dec c
  jr STBNORM

STBTOP:
  and $7F        ; drop the hidden bit
  ld b,a
  ld a,c
  rrca           ; exponent bit 0
  and $80        ; goes to bit 7
  or b
  ld (hl),a      ; mantissa top byte
  inc hl
  ld a,c
  srl a          ; exponent bits 7-1
  ld (hl),a      ; and sign 0
  ret

; CHR$: the slot payload at HL holds a
; checked byte as a 16-bit integer and
; becomes the one-byte string. Main
; registers change.

ST_CHR:
  ld (SRLEFT),hl
  ld c,(hl)      ; the code
  ld b,1         ; once
  jr STGMAKE

; STRING$: HL is the count's slot
; payload and DE the character's. The
; count is a checked byte as a 16-bit
; integer. The character is one too
; when A is zero, or else a string,
; whose first byte is used. An empty
; one is ILLEGAL QUANTITY. The count's
; slot becomes the result. Main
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

; Make the string of B copies of byte C
; in the slot at SRLEFT. C is held in a
; register across the allocation, so it
; may move the string it came from.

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
; one-byte string in the slot payload
; at DE, or "" when none is waiting. It
; does not wait. IX and IY survive the
; BDOS. Main registers change.

ST_KEY:
  ld (SRLEFT),de
  ld e,$FF       ; input, no echo
  ld c,6         ; direct console I/O
  push ix
  push iy
  call 5         ; A = the key or 0
  pop iy
  pop ix
  ld c,a         ; the key
  ld b,1         ; one byte
  or a           ; none?
  jr nz,STGMAKE
  ld b,a         ; then ""
  jr STGMAKE

; LEFT$, RIGHT$ and MID$: HL is the
; string's slot payload, DE the next
; slot's and the length is in the one
; after, each a checked byte as a
; 16-bit integer. A is 0 for LEFT$, 1
; RIGHT$, 2 MID$ with a length and 3
; MID$ without. A count past the end
; takes what there is. A MID$ start of
; 0 is ILLEGAL QUANTITY. The string's
; slot becomes the result. Main
; registers change.

ST_SUB:
  ld (SRLEFT),hl
  ld (SRRIGHT),de
  ld c,(hl)      ; its length L
  ld b,a         ; mode
  ld a,(de)      ; the n or the start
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
  dec a          ; from 1 to offset 0
  ld d,a
  ld e,255       ; all the rest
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
  ld e,a         ; then all of those

; Take E bytes from offset D.

STSTAKE:
  ld a,e
  ld (SRWANT),a
  ld a,d
  ld (SROFF),a   ; the offset
  ld a,e
  call STALLOC   ; HL = their place
  ex de,hl       ; DE = destination

; The source descriptor, read again
; after the allocation.

  ld hl,(SRLEFT)
  inc hl         ; its address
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

; STR$, INPUT and GET: make a string of
; the B bytes at HL in the slot payload
; at DE. The bytes must lie outside
; string space, where the collector
; cannot move them. Main registers
; change.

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
; to DE, leaving DE after them. A, BC
; and HL change.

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
; 0, and is tagged a number. Bytes
; compare unsigned and a prefix is the
; lesser. Main registers change.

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

; Z after the AND means the relation
; fails. Nothing below changes flags.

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

; Return HL at A new bytes, or 0 when A
; is 0, and leave A in SRWANT. A full
; space is collected and tried again.
; Still full is OUT OF MEMORY. Every
; root descriptor stays valid, but any
; byte address into string space may be
; stale. Main registers change.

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

; Take A bytes below the string low end
; if that stays at or above the arrays'
; end. Return HL at them with carry
; clear, or carry set and nothing taken.
; DE changes.

STTRY:
  ld e,a
  ld d,0         ; bytes wanted
  ld hl,(RT_CTX+12)
  or a           ; for the SBC
  sbc hl,de      ; the new low end
  ret c          ; below address 0
  ex de,hl       ; DE = new low
  ld hl,(RT_CTX+10)
  or a           ; for the SBC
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

; GORAIS takes the message at DE, its
; length in B and the BASIC line in HL.

STRAISE:
  ld hl,(RT_CTX)
  jp GORAIS      ; never returns

; Compact string space to its top: move
; the live string with the highest
; address up to the free top, repoint
; every root that names it, and repeat
; until none is left below the top. The
; low end then becomes the top. A
; string named by several roots moves
; once. Main registers change.

ST_GC:
  ld hl,(RT_CTX+16)
  ld de,768      ; the CPU stack
  or a           ; for the SBC
  sbc hl,de
  ld (SRTOP),hl  ; string space's top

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
  or a           ; for the SBC
  sbc hl,bc      ; its new address
  ld (SRTOP),hl
  ex de,hl
  ld hl,(SRBEST)
  or a           ; for the SBC
  sbc hl,de      ; already there?
  jr z,STGFIX
  add hl,de      ; HL = old address

; The move is upward and may overlap,
; so copy from the last byte down.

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

; Call the routine at SRVISIT with HL at
; each root descriptor: the string
; variable cells, then each live slot
; tagged a string, then the elements of
; each string array. The visitor may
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

; Slots below the frontier at context
; word 8 are live.

STWSLP:
  ex de,hl
  ld hl,(RT_CTX+8)
  or a           ; for the SBC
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
; A block is the subscript count, the
; element size, a size word for each
; subscript, then the elements.

STWARR:
  ld hl,(RT_CTX+20)
  ld a,h
  or l           ; any arrays?
  ret z

STWBLK:
  ex de,hl
  ld hl,(RT_CTX+10)
  or a           ; for the SBC
  sbc hl,de      ; blocks left?
  ex de,hl
  ret z
  ld b,(hl)      ; subscript count
  inc hl
  ld c,(hl)      ; element size
  inc hl
  ld de,1        ; element count

; DE = the product of the size words.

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

; Call the visitor with HL, keeping HL,
; DE and BC for the walk.

STVISIT:
  push hl        ; walker state
  push de
  push bc
  call STCALL    ; the visit
  pop bc
  pop de
  pop hl         ; walker state back
  ret

; Swap the visitor's address in for HL
; on the stack and return into it.

STCALL:
  push hl        ; descriptor
  ld hl,(SRVISIT)
  ex (sp),hl     ; HL back, routine
  ret            ; enter it

; HL = HL * DE, low 16 bits. DIM
; checked the products for overflow
; when it made the block. A, BC and DE
; change.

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

; Visitor: keep the descriptor at HL in
; SRBEST and SRBLEN if its bytes lie in
; string space, below the free top and
; at or above the best so far. Empty
; strings and literals are passed over.

STFIND:
  ld a,(hl)      ; length
  or a           ; empty is skipped
  ret z
  ld c,a         ; kept for SRBLEN
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)      ; its address
  ld hl,(RT_CTX+12)
  ex de,hl
  or a           ; for the SBC
  sbc hl,de      ; in string space?
  ret c
  add hl,de      ; HL = address
  ex de,hl
  ld hl,(SRTOP)
  scf            ; strictly below
  sbc hl,de      ; the free top?
  ret c
  ld hl,(SRBEST)
  scf            ; not below the best
  sbc hl,de      ; found so far?
  ret nc
  ld (SRBEST),de
  ld a,c         ; and its length
  ld (SRBLEN),a
  ret

; Visitor: repoint the descriptor at HL
; to SRTOP if it names the string just
; moved, from SRBEST.

STREPT:
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)      ; its address
  push hl
  ld hl,(SRBEST)
  or a           ; for the SBC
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

; The roots ST_INIT records, and the
; working state of one call.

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
