; Test-only argument echo for bare-ROM
; command and startup probes. Print the
; command tail, minus leading spaces,
; then return through normal warm boot.

BDOS      EQU   $0005
TAIL      EQU   $0080

          ORG   $0100

; Preserve the tail cursor and count
; across BDOS, which may change them.

start:
  ld a,(TAIL)    ; tail length
  ld b,a         ; bytes still to print
  ld hl,TAIL+1   ; first tail character

.skip:
  ld a,b         ; empty tail?
  or a
  jr z,.done     ; only its newline
  ld a,(hl)
  cp ' '         ; omit leading blanks
  jr nz,.text
  inc hl
  dec b
  jr .skip

.text:
  ld e,(hl)      ; next output character
  push bc        ; remaining count
  push hl        ; tail cursor
  ld c,2         ; BDOS character output
  call BDOS
  pop hl         ; resume the tail
  pop bc
  inc hl
  djnz .text     ; exact counted bytes

.done:
  ld de,CrLf     ; end the marker line
  ld c,9
  call BDOS
  ret            ; ordinary COM exit

CrLf:     DB    13,10,'$'
