; A replacement SHELL.COM whose line
; buffer holds 20 characters. It
; shows a prompt, reads one line and
; hands it to the ROM through BDOS
; 47. A tail is ignored.

BDOS      EQU   $0005

  ORG $0100

  ld de,Prompt
  ld c,9
  call BDOS      ; show the prompt
  ld de,Line
  ld c,10
  call BDOS      ; read, with history
  ld hl,Line+1
  ld e,(hl)      ; typed length
  ld d,0
  inc hl         ; first character
  push hl
  add hl,de
  ld (hl),d      ; zero ends the line
  pop de
  ld c,26
  call BDOS      ; DMA is the line
  ld c,47
  call BDOS      ; submit, warm boot
  ret            ; refused: leave

; The 20 characters and the zero that
; ends a full line.

Prompt:   DB    13,10,"short>$"
Line:     DB    20,0
          DS    21
