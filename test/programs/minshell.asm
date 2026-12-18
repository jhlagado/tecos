; A minimal replacement SHELL.COM.
; With an empty tail it shows a
; prompt, reads one line and hands
; it to the ROM through BDOS 47.
; A tail is a utility request such
; as DIR. This shell has none, so it
; prints the tail and fails.

BDOS      EQU   $0005
DEFDMA    EQU   $0080
LINE      EQU   $0200

  ORG $0100

  ld hl,DEFDMA   ; counted tail
  ld a,(hl)
  or a
  jr nz,refuse   ; utility request
  ld de,Prompt
  ld c,9
  call BDOS      ; show the prompt
  ld de,LINE
  ld a,127
  ld (de),a      ; longest line
  ld c,10
  call BDOS      ; read, with history
  ld hl,LINE+1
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

; Start a row, print the tail and a
; question mark and fail with FF00h.
; The ROM leaves the cursor after the
; typed command.

refuse:
  ld b,a         ; tail length
  push hl        ; keep the pointer
  push bc        ; and the count
  ld de,NewRow
  ld c,9
  call BDOS      ; below the command
  pop bc
  pop hl

word:
  inc hl         ; next tail byte
  push hl
  push bc
  ld e,(hl)
  ld c,2
  call BDOS      ; one character
  pop bc
  pop hl
  djnz word      ; the whole tail
  ld e,'?'
  ld c,2
  call BDOS      ; then the query
  ld de,$FF00    ; a failure code
  ld c,108
  jp BDOS        ; set it and return

Prompt:   DB    13,10,"min>$"
NewRow:   DB    13,10,"$"
