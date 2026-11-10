; The streaming binder: copy a module's
; bytes to the output through NM_BYTE,
; adding a delta to each absolute word
; its fixup table names. The compiler
; binds the library modules and the
; resident wide helpers with it. It is
; not a COM relocation loader.

; NM_BYTE belongs to the program that
; includes this file: it takes the byte
; in A and keeps BC, DE, HL, IX, IY and
; the alternates. AF may change.

; Copy BC bytes from HL through NM_BYTE.
; IX is the fixup table. A record is one
; byte, the class in bits 7-6 and in
; bits 5-0 the gap from the previous
; fixup's offset (from 0 for the first),
; or 40h then the offset as a word and
; the class as a byte. Zero ends it. A
; fixup word is emitted plus the delta
; word of its class from the table at
; IY. Records ascend and each word lies
; inside the span. No span may overlap
; the binder, its state or the stack.
; Not reentrant. IX and IY survive.
; Main registers change.

NMSTREAM:
  push ix        ; the table's start
  push iy        ; the deltas' start
  ld a,b
  or c           ; empty: read nothing
  jr z,NMSDONE
  xor a          ; offsets count from 0
  ld (NMNEXT),a
  ld (NMNEXT+1),a
  ld de,0        ; DE = source offset
  call NMFREAD   ; the first fixup

NMSLOOP:
  ld a,b
  or c           ; all copied?
  jr z,NMSDONE
  ld a,(NMNEXT)  ; a fixup here?
  cp e
  jr nz,NMSBYTE

; After the last fixup NMNEXT is FFFFh,
; which no offset matches.

  ld a,(NMNEXT+1)
  cp d
  jr nz,NMSBYTE
  push bc        ; bytes left
  push de        ; the source offset
  ld c,(hl)      ; the word as built
  inc hl
  ld b,(hl)      ; BC = that word
  inc hl
  push hl        ; past it
  ld a,(NMKIND)  ; its class
  add a,a        ; two bytes a delta
  ld e,a
  ld d,0
  push iy        ; the delta table
  pop hl
  add hl,de      ; the class's delta
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the delta
  ld h,b
  ld l,c         ; HL = the word
  add hl,de      ; its bound address
  ld a,l
  call NM_BYTE   ; low byte first
  ld a,h
  call NM_BYTE   ; then the high byte
  pop hl         ; the source again
  pop de
  inc de         ; two bytes on
  inc de
  pop bc
  dec bc         ; two fewer left
  dec bc
  call NMFREAD   ; the next fixup
  jr NMSLOOP

NMSBYTE:
  ld a,(hl)      ; a plain byte
  call NM_BYTE
  inc hl
  inc de         ; one byte on
  dec bc
  jr NMSLOOP

NMSDONE:
  pop iy         ; the caller's IY, IX
  pop ix
  ret

; Decode the fixup record at IX: its
; offset into NMNEXT and its class into
; NMKIND, with IX moved past it. The
; table's end sets NMNEXT to FFFFh. BC,
; DE, HL, IY and the alternates survive.
; AF changes.

NMFREAD:
  push bc        ; the stream's count
  push hl        ; and source cursor
  ld a,(ix+0)    ; the record's byte
  inc ix
  or a           ; the table's end?
  jr z,NMFEND
  ld c,a
  and 63         ; the gap
  jr z,NMFABS    ; none: an escape
  ld b,a
  ld a,c
  rlca           ; bits 7-6 to 1-0
  rlca
  and 3
  ld (NMKIND),a  ; the class
  ld c,b
  ld b,0         ; BC = the gap
  ld hl,(NMNEXT)
  add hl,bc      ; from the last offset
  ld (NMNEXT),hl
  jr NMFRET

NMFABS:
  ld l,(ix+0)    ; the offset word
  ld h,(ix+1)
  ld (NMNEXT),hl
  ld a,(ix+2)    ; the class byte
  ld (NMKIND),a
  inc ix         ; past the three bytes
  inc ix
  inc ix
  jr NMFRET

NMFEND:
  ld hl,$FFFF    ; past every offset
  ld (NMNEXT),hl

NMFRET:
  pop hl         ; the cursor
  pop bc
  ret

; Emit BC zero bytes through NM_BYTE. A
; work area starts zeroed in the output,
; so nothing of the compiler's own work
; is copied. AF and BC change.

NMZERO:
  ld a,b
  or c           ; none left?
  ret z
  xor a          ; no resident work
  call NM_BYTE   ; a zero byte
  dec bc
  jr NMZERO
NMBEND:
NMNEXT:
  DW 0           ; next fixup's offset
NMKIND:
  DB 0           ; and its class
NMVEND:
