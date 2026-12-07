; SHELL.SVC's input and output: the
; prompt and console helpers. Included
; by shell.asm.

; Past spaces at HL. A is the byte.

SKIPSP:
  ld a,(hl)      ; the byte
  cp SPACE
  ret nz         ; not a space
  inc hl         ; past it
  jr SKIPSP

; Past blanks, spaces and tabs, and !
; at HL: Z at the line's end, else A
; the first other byte.

SKIPSB:
  ld a,(hl)      ; the byte
  cp '!'         ; ! is passed over
  jr z,SKB1
  cp SPACE
  jr z,SKB1      ; a space
  cp TAB
  jr z,SKB1      ; a tab
  or a           ; Z: the line's end
  ret

SKB1:
  inc hl
  jr SKIPSB

; The prompt: the drive at 0004h, its
; volume and >. The mask keeps it right
; on a ROM that leaves a user there.

PROMPT:
  ld a,(CURDSK)  ; 0004h: the drive
  and $0F        ; without the user
  ld e,a
  ld c,TN_PRMPT
  call TEC_SVC   ; drive and volume
  ld e,'>'       ; then >

; E through BDOS 2, keeping BC and HL.

PUTC:
  push bc
  push hl        ; both kept over BDOS
  ld c,2         ; 2: output E
  call BDOS
  pop hl
  pop bc
  ret

; CR and LF. Keeps BC and HL.

CRLF:
  ld e,CR        ; a carriage return
  call PUTC
  ld e,LF        ; then a line feed
  jr PUTC

; The dollar-ended string at DE.

PUTS:
  ld c,9         ; 9: output to $
  jp BDOS

; The zero-ended string at HL. Returns
; HL at its zero.

PUTZ:
  ld a,(hl)      ; the next byte
  or a
  ret z          ; zero: the end
  ld e,a
  call PUTC      ; print it
  inc hl
  jr PUTZ

; DMA at 0080h.

SETDMA:
  ld de,DEFDMA
  ld c,26        ; 26: set the DMA
  jp BDOS

