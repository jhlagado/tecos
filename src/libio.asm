; Runtime library input. BAZA.RTL holds
; the runtime modules that generated
; programs copy (BZ-22). In pass2 the
; compiler reads only the modules a
; program selects into free table
; memory and streams them through
; NMSTREAM. Offsets and lengths come
; from RTL.INC, so the file must be the
; library this compiler was built with.

; Open BAZA.RTL on the current drive, or
; else on the load drive, and check its
; first record: magic BZRL,
; version 1 and the identity RL_ID. The
; file is only read, so it is never
; closed. Uses SRCBUF before any source
; read. Missing or mismatched files end
; compilation. Main registers change.

LIBOPEN:
  ld hl,LIBNAME  ; default drive name
  ld de,LIBFCB
  ld bc,12       ; drive and 8.3 name
  ldir
  ld hl,LIBFCB
  call INITFCB   ; clear extent state
  ld de,LIBFCB
  ld c,15        ; BDOS open
  call BDOSFF    ; FFh is failure
  jr nz,LIBFOUND

; Not on the current drive: try the
; drive BAZA.COM was loaded from, which
; TEC-OS's CCP leaves at 0050h, as CP/M
; 3's does. Zero means the current one.

  ld a,($50)     ; the load drive, 1=A
  or a
  jp z,LIBMISS
  ld (LIBFCB),a
  ld hl,LIBFCB
  call INITFCB   ; clear extent state
  ld de,LIBFCB
  ld c,15        ; BDOS open
  call BDOSFF    ; FFh is failure
  jp z,LIBMISS

LIBFOUND:
  ld a,$FF       ; no record buffered
  ld (LIBREC),a  ; force a first read
  ld hl,0
  ld (LIBPOS),hl
  ld hl,LIBMAGIC
  ld b,7         ; magic, version, ID
  call LIBCHK

; Source reads reuse SRCBUF, so no
; library record stays cached.

  ld a,$FF
  ld (LIBREC),a
  ret

LIBCHK:
  push bc        ; bytes left
  push hl        ; expected byte
  call LIBBYTE   ; file byte in A
  pop hl
  pop bc
  cp (hl)        ; header agrees?
  jp nz,LIBBAD
  inc hl
  djnz LIBCHK    ; next header byte
  ret

; Copy module HL of the directory to the
; output. Pass1 only counts its bytes;
; pass2 loads bytes and fixups and
; streams them with delta directory IY.
; Main and IX registers change.

LIBCOPY:
  call LIBGET
  ret c          ; pass1 has counted
  jp NMSTREAM    ; relocated bytes

; Prepare module HL: DW library offset,
; total bytes with fixups, module bytes.
; In pass1 add its length to POS and
; return carry set. In pass2 load it at
; SEND, below the line table, and return
; carry clear with HL at its bytes, BC
; its length and IX its fixups. Too
; little free memory ends compilation.

LIBGET:
  ld e,(hl)      ; directory entry
  inc hl
  ld d,(hl)      ; library offset
  inc hl
  ld (LIBPOS),de
  ld c,(hl)      ; total length
  inc hl
  ld b,(hl)      ; bytes and fixups
  inc hl
  ld e,(hl)      ; byte length
  inc hl
  ld d,(hl)      ; module bytes alone
  ld (LIBLEN),de

; Both passes require room to load it,
; so a shortage is found before the
; temporary exists.

  ld hl,(SEND)   ; free memory start
  add hl,bc
  jp c,CAPACITY  ; refuse address wrap
  ex de,hl
  ld hl,(NEND)   ; line table low end
  or a
  sbc hl,de      ; module fits below?
  jp c,CAPACITY
  ld a,(PASS)
  cp 1           ; pass1 counts only
  jr nz,LIBLOAD
  ld hl,(POS)    ; counted image end
  ld de,(LIBLEN)
  add hl,de      ; image grows by module
  jp c,CAPACITY  ; refuse address wrap
  ld (POS),hl
  scf            ; nothing to stream
  ret

LIBLOAD:
  ld de,(SEND)   ; load destination

LIBLOOP:
  ld a,b
  or c           ; all bytes loaded?
  jr z,LIBDONE
  push bc        ; bytes left
  push de        ; destination
  call LIBBYTE   ; next library byte
  pop de
  ld (de),a      ; store loaded byte
  inc de
  pop bc
  dec bc         ; one fewer to load
  jr LIBLOOP

LIBDONE:
  ld hl,(SEND)   ; module bytes
  ld bc,(LIBLEN)
  push hl        ; keep bytes address
  add hl,bc      ; fixups follow bytes
  push hl
  pop ix         ; fixup table
  pop hl         ; module bytes
  or a           ; loaded, carry clear
  ret

; Return in A the library byte at LIBPOS
; and advance it. A new 128-byte record
; is read at random into SRCBUF. The
; library is under 32 KiB, so its record
; number fits one byte. Main registers
; change; a read failure ends
; compilation.

LIBBYTE:
  ld hl,(LIBPOS)
  ld a,l
  rla            ; offset bit 7
  ld a,h
  rla            ; record number
  ld hl,LIBREC
  cp (hl)        ; already buffered?
  jr z,LIBHAVE
  ld (hl),a      ; now buffered

; Set the random record, then read it.

  ld (LIBFCB+33),a
  xor a          ; high record bytes
  ld (LIBFCB+34),a
  ld (LIBFCB+35),a
  ld de,SRCBUF   ; record buffer
  ld c,26        ; select DMA record
  call 5
  ld de,LIBFCB
  ld c,33        ; random read
  call 5
  or a           ; only zero is a read
  jp nz,IOERR

LIBHAVE:
  ld hl,(LIBPOS)
  ld a,l
  and 127        ; offset in record
  inc hl
  ld (LIBPOS),hl
  ld e,a
  ld d,0         ; offset word
  ld hl,SRCBUF   ; record buffer
  add hl,de
  ld a,(hl)      ; library byte
  ret

; Refuse a missing or foreign library.
; DE changes before ERROR takes over.

LIBMISS:
  ld de,LIBMMSG  ; BAZA.RTL not found
  jp ERROR

LIBBAD:
  ld de,LIBBMSG  ; wrong library
  jp ERROR

LIBNAME:  DB    0,"BAZA    RTL"
LIBMAGIC: DB    "BZRL",1
          DW    RL_ID
LIBMMSG:  DB    "Runtime library"
          DB    " BAZA.RTL not"
          DB    " found",13,10,"$"
LIBBMSG:  DB    "Runtime library"
          DB    " BAZA.RTL does"
          DB    " not match",13,10,"$"
