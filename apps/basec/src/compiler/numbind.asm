; The streaming binder: copy a module's
; bytes to the output through nm_Byte,
; adding a delta to each absolute word
; its fixup table names. The compiler
; binds the library modules and the
; resident wide helpers with it. It is
; not a COM relocation loader.

; nm_Byte belongs to the program that
; includes this file: it takes the byte
; in A and keeps BC, DE, HL, IX, IY and
; the alternates. AF may change.

; Copy BC bytes from HL through nm_Byte.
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

nmStream:
  push ix        ; the table's start
  push iy        ; the deltas' start
  ld a,b
  or c           ; empty: read nothing
  jr z,nmSDone
  xor a          ; offsets count from 0
  ld (NmNext),a
  ld (NmNext+1),a
  ld de,0        ; DE = source offset
  call nmFRead   ; the first fixup

nmSLoop:
  ld a,b
  or c           ; all copied?
  jr z,nmSDone
  ld a,(NmNext)  ; a fixup here?
  cp e
  jr nz,nmSByte

; After the last fixup NmNext is FFFFh,
; which no offset matches.

  ld a,(NmNext+1)
  cp d
  jr nz,nmSByte
  push bc        ; bytes left
  push de        ; the source offset
  ld c,(hl)      ; the word as built
  inc hl
  ld b,(hl)      ; BC = that word
  inc hl
  push hl        ; past it
  ld a,(NmKind)  ; its class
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
  call nm_Byte   ; low byte first
  ld a,h
  call nm_Byte   ; then the high byte
  pop hl         ; the source again
  pop de
  inc de         ; two bytes on
  inc de
  pop bc
  dec bc         ; two fewer left
  dec bc
  call nmFRead   ; the next fixup
  jr nmSLoop

nmSByte:
  ld a,(hl)      ; a plain byte
  call nm_Byte
  inc hl
  inc de         ; one byte on
  dec bc
  jr nmSLoop

nmSDone:
  pop iy         ; the caller's IY, IX
  pop ix
  ret

; Decode the fixup record at IX: its
; offset into NmNext and its class into
; NmKind, with IX moved past it. The
; table's end sets NmNext to FFFFh. BC,
; DE, HL, IY and the alternates survive.
; AF changes.

nmFRead:
  push bc        ; the stream's count
  push hl        ; and source cursor
  ld a,(ix+0)    ; the record's byte
  inc ix
  or a           ; the table's end?
  jr z,nmFEnd
  ld c,a
  and 63         ; the gap
  jr z,nmFabs    ; none: an escape
  ld b,a
  ld a,c
  rlca           ; bits 7-6 to 1-0
  rlca
  and 3
  ld (NmKind),a  ; the class
  ld c,b
  ld b,0         ; BC = the gap
  ld hl,(NmNext)
  add hl,bc      ; from the last offset
  ld (NmNext),hl
  jr nmFRet

nmFabs:
  ld l,(ix+0)    ; the offset word
  ld h,(ix+1)
  ld (NmNext),hl
  ld a,(ix+2)    ; the class byte
  ld (NmKind),a
  inc ix         ; past the three bytes
  inc ix
  inc ix
  jr nmFRet

nmFEnd:
  ld hl,$FFFF    ; past every offset
  ld (NmNext),hl

nmFRet:
  pop hl         ; the cursor
  pop bc
  ret

; Emit BC zero bytes through nm_Byte. A
; work area starts zeroed in the output,
; so nothing of the compiler's own work
; is copied. AF and BC change.

nmZero:
  ld a,b
  or c           ; none left?
  ret z
  xor a          ; no resident work
  call nm_Byte   ; a zero byte
  dec bc
  jr nmZero
NmBEnd:
NmNext:
  DW 0           ; next fixup's offset
NmKind:
  DB 0           ; and its class
NmVEnd:
