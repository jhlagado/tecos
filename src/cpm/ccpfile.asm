; Print a field from HL with positive
; B=1..255. Current callers use 8 or 3.
; Examine exactly B bytes, mask bit 7
; and skip every SPACE, including
; internal ones. Increment C per output
; from its incoming value.
; Return HL advanced by original B and
; B=0. Changes AF/DE. B=0 would iterate
; 256 times, not perform a zero-length
; operation.

PUTTRIM:
  ld a,(hl)
  and $7F        ; ignore attribute bit
  cp SPACE
  jr z,PUTTSK    ; skip every SPACE
  ld e,a
  call PUTCHAR   ; keeps BC/HL
  inc c          ; accumulate width

PUTTSK:
  inc hl
  djnz PUTTRIM   ; positive-B loop
  ret

