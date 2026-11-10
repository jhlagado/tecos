; Reading the runtime library. BAZA.RTL
; holds the runtime modules a generated
; program carries. Its directory is
; RTL.INC, assembled into the compiler:
; each entry is DW the module's offset
; in the file, DW its bytes plus its
; fixups, and DW its bytes alone. So the
; file must be the library this
; compiler was built with, which the
; first record's identity checks.
; Pass 1 only counts a module's bytes.
; Pass 2 loads the module and its fixups
; into free memory between the symbols
; and the line table, then streams them
; to the output through NMSTREAM.

; Open BAZA.RTL on the current drive,
; or else on the drive BAZA.COM was
; loaded from, and check its first
; bytes: BZRL, version 1 and the word
; RL_ID. The file is only read, so it is
; never closed. The check reads into
; SRCBUF, so this runs before the source
; is opened, and leaves the DMA there.
; A missing file is LIBMISS and a
; foreign one LIBBAD. Main registers
; change.

LIBOPEN:
  ld hl,LIBNAME  ; current drive
  ld de,LIBFCB
  ld bc,12       ; drive and 8.3 name
  ldir
  ld hl,LIBFCB
  call INITFCB   ; clear extent state
  ld de,LIBFCB
  ld c,15        ; BDOS open
  call BDOSFF    ; Z: not there
  jr nz,LIBFOUND

; Not on the current drive: try the
; drive BAZA.COM was loaded from, which
; TEC-OS's CCP leaves at 0050h, as CP/M
; 3's does. Zero means the current one,
; already tried.

  ld a,($50)     ; the load drive, 1=A
  or a
  jp z,LIBMISS
  ld (LIBFCB),a
  ld hl,LIBFCB
  call INITFCB   ; clear extent state
  ld de,LIBFCB
  ld c,15        ; BDOS open
  call BDOSFF    ; Z: not there either
  jp z,LIBMISS

LIBFOUND:
  ld a,$FF       ; nothing buffered, so
  ld (LIBREC),a  ; the first is read
  ld hl,0        ; from the first byte
  ld (LIBPOS),hl
  ld hl,LIBMAGIC
  ld b,7         ; magic, version, ID
  call LIBCHK

; Source reads reuse SRCBUF, so the
; record read here must not be taken as
; still buffered.

  ld a,$FF
  ld (LIBREC),a
  ret

; Compare the next B library bytes with
; the B bytes at HL. Any difference is
; LIBBAD. Main registers change.

LIBCHK:
  push bc        ; bytes left
  push hl        ; expected byte
  call LIBBYTE   ; the file's byte
  pop hl
  pop bc
  cp (hl)        ; the same?
  jp nz,LIBBAD
  inc hl
  djnz LIBCHK    ; the next byte
  ret

; Copy the module whose RTL.INC entry is
; at HL to the output, its fixups taking
; class deltas from the words at IY. In
; pass 1 this only counts its bytes into
; POS, as LIBGET does. In pass 2 it
; streams them through NMSTREAM. Main
; registers and IX change, and a
; shortage of memory is CAPACITY.

LIBCOPY:
  call LIBGET
  ret c          ; pass 1 has counted
  jp NMSTREAM    ; the relocated bytes

; Prepare the module whose RTL.INC entry
; is at HL. It must fit, with its
; fixups, between SEND and the line
; table at NEND, or it is CAPACITY. In
; pass 1, add its length to POS and
; return carry set. In pass 2, load it
; at SEND and return carry clear with HL
; at its bytes, BC their count and IX
; its fixups. Main registers change,
; and IX in pass 2.

LIBGET:
  ld e,(hl)      ; the file offset
  inc hl
  ld d,(hl)
  inc hl
  ld (LIBPOS),de
  ld c,(hl)      ; BC = bytes plus
  inc hl         ; fixups, the amount
  ld b,(hl)      ; to load
  inc hl
  ld e,(hl)      ; DE = the bytes alone
  inc hl
  ld d,(hl)
  ld (LIBLEN),de

; Both passes check the room, so a
; shortage is found in pass 1, before
; the temporary exists.

  ld hl,(SEND)   ; free memory start
  add hl,bc
  jp c,CAPACITY  ; past the top
  ex de,hl       ; DE = the load's end
  ld hl,(NEND)   ; line table low end
  or a
  sbc hl,de      ; does it fit below?
  jp c,CAPACITY
  ld a,(PASS)
  cp 1           ; pass 1 only counts
  jr nz,LIBLOAD
  ld hl,(POS)
  ld de,(LIBLEN)
  add hl,de      ; the module's place
  jp c,CAPACITY  ; past the top
  ld (POS),hl
  scf            ; nothing to stream
  ret

LIBLOAD:
  ld de,(SEND)   ; load it here

LIBLOOP:
  ld a,b
  or c           ; all loaded?
  jr z,LIBDONE
  push bc        ; bytes left
  push de        ; destination
  call LIBBYTE   ; next library byte
  pop de
  ld (de),a
  inc de
  pop bc
  dec bc         ; one fewer to load
  jr LIBLOOP

; The fixups follow the module's bytes.

LIBDONE:
  ld hl,(SEND)   ; the module's bytes
  ld bc,(LIBLEN)
  push hl
  add hl,bc      ; past them
  push hl
  pop ix         ; the fixups
  pop hl         ; the module's bytes
  or a           ; loaded: carry clear
  ret

; Return in A the library byte at
; LIBPOS, and advance LIBPOS. A record
; not already in SRCBUF is read there at
; random, so the DMA is left at SRCBUF.
; The library is under 32 KiB, so its
; record number fits one byte. A failed
; read is IOERR. Main registers change.

LIBBYTE:
  ld hl,(LIBPOS)
  ld a,l
  rla            ; offset bit 7, then
  ld a,h         ; the offset's high
  rla            ; byte: LIBPOS/128
  ld hl,LIBREC
  cp (hl)        ; already buffered?
  jr z,LIBHAVE
  ld (hl),a      ; it will be

; The random record number: this byte,
; then two zero bytes.

  ld (LIBFCB+33),a
  xor a
  ld (LIBFCB+34),a
  ld (LIBFCB+35),a
  ld de,SRCBUF   ; the record buffer
  ld c,26        ; BDOS set DMA
  call 5
  ld de,LIBFCB
  ld c,33        ; BDOS random read
  call 5
  or a           ; only 0 is a read
  jp nz,IOERR

LIBHAVE:
  ld hl,(LIBPOS)
  ld a,l
  and 127        ; offset in the record
  inc hl         ; advance LIBPOS
  ld (LIBPOS),hl
  ld e,a
  ld d,0
  ld hl,SRCBUF
  add hl,de      ; the byte's place
  ld a,(hl)      ; the library byte
  ret

; Refuse a missing library, or with
; LIBBAD one that is not this
; compiler's. Both end compilation
; through ERROR.

LIBMISS:
  ld de,LIBMMSG  ; BAZA.RTL not found
  jp ERROR

LIBBAD:
  ld de,LIBBMSG  ; wrong library
  jp ERROR

; The library's name, with drive byte 0
; for the current drive, and the first
; seven bytes it must hold.

LIBNAME:  DB    0,"BAZA    RTL"
LIBMAGIC: DB    "BZRL",1
          DW    RL_ID
LIBMMSG:  DB    "Runtime library"
          DB    " BAZA.RTL not"
          DB    " found",13,10,"$"
LIBBMSG:  DB    "Runtime library"
          DB    " BAZA.RTL does"
          DB    " not match",13,10,"$"
