; Starter help, with lines that fit
; the 20-column character LCD.

%INCLUDE "../src/abi.inc"

  ORG $0100

start:
  ld hl,$0080
  ld a,(hl)      ; exact startup tail?
  cp 3
  jr nz,listing
  inc hl
  ld a,(hl)
  cp ' '
  jr nz,listing
  inc hl
  ld a,(hl)
  cp '/'
  jr nz,listing
  inc hl
  ld a,(hl)
  cp 'S'
  jr nz,listing
  ld de,Hint
  ld c,9
  jp $0005       ; print and return

listing:
  ld hl,HelpText

.next:
  ld e,(hl)
  inc hl
  ld a,e
  or a
  ret z          ; end of the text
  push hl
  ld c,TN_PAGE
  call TEC_SVC  ; pause at screen end
  pop hl
  ret c          ; Esc, Q or Ctrl+C
  jr .next

Hint:     DB    "Type HELP",13,10,"$"

HelpText:
  DB "Tecos shell help",13,10
  DB "DIR  List files",13,10
  DB "CD ? List volumes",13,10
  DB "B:   Work drive",13,10
  DB "CMDR File manager",13,10
  DB "TED  Edit text",13,10
  DB "LIVE HELLO  Demo",13,10
  DB "F1   App help",13,10
  DB "Fn+1 sends F1",13,10
  DB "TED: F1 next hint",13,10
  DB "CMDR: Up/Down scroll",13,10
  DB "LIVE: Left/Right",13,10
  DB "Esc: CMDR/LIVE back",13,10
  DB "CON LCD / GLCD",13,10
  DB "CON VDP 40",13,10
  DB "Esc ends help",13,10,0
