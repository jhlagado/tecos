prepNote:
  ld hl,PrepRow
  ld bc,$0302
  jp TEC_SVC
PrepRow:  DB    "Preparing...        "

fill:
  ld (de),a
  inc de
  djnz fill
  ret

; The Editor receives the final 16
; bytes after Debug validates disk.

BpTab     EQU   SESSION+496
BpFlag:   DB    0

; A changed layout invalidates
; address breakpoints.

clearPts:
  ld hl,BpTab
  ld b,16

.scan:
  ld (hl),0
  inc hl
  djnz .scan
  or h           ; NZ, NC
  ld (BpFlag),a
  ret

; Compare HL with DE: carry when below,
; zero when equal.
; In HL, DE. Out carry, Z. Keeps BC, DE,
; HL.

cpHD:
  or a           ; Clear carry.
  sbc hl,de      ; HL - DE.
  add hl,de      ; HL again, carry kept.
  ret            ; Flags set.

; Also run on a direct ioAsk quit
; during the line map scan.

ptReset:
  ld de,$80
  ld c,F_DMA
  call BDOS
  ld e,0
  ld c,45
  jp BDOS

crcBytes:

.byte:
  ld a,(de)
  inc de
  xor h
  ld b,a
  rrca
  rrca
  rrca
  rrca
  and 15
  xor b          ; x ^= x >> 4
  ld b,a
  rlca
  rlca
  rlca
  rlca
  and $F0
  xor l
  ld h,a
  ld a,b
  rlca
  rlca
  rlca
  rlca
  rlca
  ld l,a
  and 31
  xor h
  ld h,a
  ld a,l
  and $E0
  xor b
  ld l,a
  dec c
  jr nz,.byte
  ret

StepEnd:
