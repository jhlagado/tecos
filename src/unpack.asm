; The self-extracting front of BAZA.COM.
; The file holds this loader, then the
; packed compiler, then the decoder.
; The loader moves the packed bytes and
; the decoder up to their working place,
; and the decoder rebuilds the compiler
; at 0100h, byte for byte as the plain
; BAZA.COM would load, and enters it at
; its start. tools/pack-com.mjs packs
; the image and sets the constants
; below. Its assembly has two parts:
; LOADER 1 for the loader, at 0100h,
; and LOADER 0 for the decoder, which
; runs at DECADDR.

LOADER    EQU   1

; The compiler's stack top, the image's
; end, the moved bytes' first address,
; the decoder's address and end, the
; moved bytes' count and the file's end.

STKTOP    EQU   $51C3
OUTEND    EQU   $4380
PACKED    EQU   $1000
DECADDR   EQU   $4380
DECEND    EQU   $43C0
BODYLEN   EQU   1
FILEEND   EQU   $0200

%IF LOADER
  ORG $0100

; Check that the compiler's image and
; stack fit below the BDOS, else warm
; boot, since no message is unpacked
; yet. Move the packed bytes and the
; decoder up, the last byte first, as
; the two places overlap. Show the
; first progress mark, |, with the
; cursor left on it, as the compiler
; shows the next, and run the decoder.

unLoad:
  ld hl,(6)      ; the BDOS's base
  ld de,STKTOP   ; the compiler's top
  or a
  sbc hl,de
  jp c,0         ; it does not fit
  ld sp,STKTOP   ; the compiler's stack
  ld hl,FILEEND-1
  ld de,DECEND-1
  ld bc,BODYLEN
  lddr           ; to the working place
  ld e,124       ; the first mark
  ld c,6         ; BDOS direct console
  call 5
  ld e,8         ; then a backspace
  ld c,6
  call 5
  jp DECADDR     ; rebuild the compiler
%ENDIF

; TAS output starts at 0100h, so the
; decoder's assembly fills up to
; DECADDR, and the packer keeps the
; bytes from there.

%IF LOADER-1
  ORG $0100
  DS DECADDR-$0100

; Rebuild the compiler from PACKED to
; 0100h, up to OUTEND. The packed form
; is a bit stream with whole bytes
; between its bits. A 0 bit starts a run
; of literal bytes, its count in gamma
; code. A 1 bit starts a copy of earlier
; output: its length less one in gamma
; code, then its distance less one, the
; high byte plus one in gamma code and
; the low byte whole. HL reads, DE
; writes and A holds the bits not yet
; used, with a marker bit after them.

dePack:
  ld hl,PACKED   ; the packed bytes
  ld de,$0100    ; the compiler's place
  ld a,$80       ; no bits held

dpNext:
  push hl
  ld hl,OUTEND   ; all rebuilt?
  or a
  sbc hl,de
  pop hl
  jr z,dpDone
  call dpBit     ; literal or copy?
  jr c,dpCopy
  call dpGamma   ; the literal count
  ldir           ; the literal bytes
  jr dpNext

dpCopy:
  call dpGamma   ; the length less one
  inc bc
  push bc
  call dpGamma   ; the high byte plus 1
  ld b,c
  dec b
  ld c,(hl)      ; the low byte
  inc hl
  inc bc         ; BC = the distance
  ex (sp),hl     ; HL = the length
  push hl
  ld h,d
  ld l,e
  or a
  sbc hl,bc      ; the earlier output
  pop bc         ; the length
  ldir           ; copied forward
  pop hl         ; the packed bytes
  jr dpNext

; The compiler's first instruction
; jumps to start, so its operand is
; start's address.

dpDone:
  ld hl,($0101)  ; start
  jp (hl)

; Read a gamma code into BC: a 1 bit
; ends it, and a 0 bit is followed by
; the next bit of the value, high bit
; first, after a leading 1. A and HL
; move on, DE survives.

dpGamma:
  ld bc,1        ; the leading 1

dpgLoop:
  call dpBit     ; the end?
  ret c
  call dpBit     ; the next bit
  rl c
  rl b
  jr dpgLoop

; Return the next bit in carry. Refill A
; from (HL) once its marker bit leaves:
; RLA brings in the byte's high bit and
; puts a new marker at bit 0.

dpBit:
  add a,a        ; the next bit
  ret nz
  ld a,(hl)      ; the next byte
  inc hl
  rla
  ret

%ENDIF
