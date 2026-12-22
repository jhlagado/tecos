; Console output and the calls to Tecos.

; Print CR and LF.
RT_EOL:
  ld hl,Newline
  ld b,2

; Print the B bytes at HL, which returns
; past them.
RT_PRINT:
  ld a,b
  or a           ; nothing to print?
  ret z
rtLoop:
  push bc
  push hl
  ld a,(hl)
  call rtOut
  pop hl
  inc hl
  pop bc
  djnz rtLoop
  ret
Newline:  DB    13,10

; Send byte A. The column counts bytes
; since the last CR or LF, and the line
; wraps after the 80th. Function 6 sends
; TAB as it is but reads a key for FFh,
; which goes through function 2.
rtOut:
  ld (SavChar),a
  ld e,a
  ld c,6
  cp $FF
  call z,rtFF
  call nz,rtCall ; any other byte
  ld a,(SavChar)
  cp 13
  jr z,rtCol0
  cp 10
  jr z,rtCol0
  ld a,(RT_COL)
  inc a
  cp 80
  jr nc,rtWrap
  ld (RT_COL),a
  ret
rtWrap:
  ld e,13
  ld c,6
  call rtCall
  ld e,10
  ld c,6
  call rtCall
rtCol0:
  xor a
  ld (RT_COL),a
  ret

; Call the BDOS, keeping IX, IY and the
; alternate registers.
rtCall:
  push ix
  push iy
  ex af,af'
  push af
  ex af,af'
  exx
  push bc
  push de
  push hl
  exx
  call 5
  exx
  pop hl
  pop de
  pop bc
  exx
  ex af,af'
  pop af
  ex af,af'
  pop iy
  pop ix
  ret

; Function 2, or function C from RT_BDS,
; with the restart vectors given back
; first. A is 0 after it, with Z, and the
; vectors are claimed again.
rtFF:
  ld c,2
RT_BDS:
  call RT_RSW
  call rtCall
  xor a

; Swap the calls at RST 1 to 5 with the
; vectors of Tecos.
RT_RSW:
  push bc
  push de
  ld hl,8
  ld de,RstTab
  ld b,5
rtSwap:
  push bc
  ld b,3
rtByte:
  ld a,(de)
  ld c,(hl)
  ld (hl),a
  ld a,c
  ld (de),a
  inc hl
  inc de
  djnz rtByte
  ld bc,5
  add hl,bc
  pop bc
  djnz rtSwap
  pop de
  pop bc
  ret
RstTab:
  jp expr
  jp numTop
  jp varCell
  jp dropSlot
  jp rstEnd
SavChar:  DB    0

; Call the BDOS with the vectors of Tecos
; in place, and keep its result.
runCall:
  push de
  push bc
  call RT_RSW
  pop bc
  pop de
  call 5
  push af
  call RT_RSW
  pop af
  ret

; The run-time context.
RT_CTX:   DS    24

; Errors the arithmetic raises.
QHOOK:
  call rtMsg
          DB    5
DHOOK:
  call rtMsg
          DB    11
OHOOK:
  call rtMsg
          DB    6
