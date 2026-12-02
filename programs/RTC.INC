; RTC: B=0 reads, B=1 writes seven bytes
; at HL: seconds, minutes, hours, date,
; month, weekday, year. Other B: TN_EBAD
; before port I/O. Probe NZ gives
; TN_ENODV before buffer transfer.
; Write protection is disabled for the
; burst and enabled by its control byte.
; Chip disabled on completion. No BCD
; validation or rollback. HL advances 7.
; Changes AF/BC/D, also E when writing.

RtcClock:
  ld a,b
  cp 2
  jr nc,RtcBad
  push bc
  call RTCHAS
  pop bc
  jr nz,RtcNoDev
  ld a,b
  or a
  jr nz,HWSRW
  ld d,$BF
  call RTCCMD
  ld b,7

HWSRR:
  call RTCRD
  ld (hl),d
  inc hl
  djnz HWSRR
  jr RTCEND

HWSRW:
  ld de,$8E00    ; write protect off
  call RTCPUT
  ld d,$BE       ; burst write: 7 bytes
                 ; and the control
  call RTCCMD
  ld b,7

HWSRV:
  ld d,(hl)
  call RTCWR
  inc hl
  djnz HWSRV
  ld d,$80       ; the control byte:
                 ; write protect on
                 ; again
  call RTCWR

RTCEND:
  xor a
  out (RTCPORT),a
  ret            ; A=0 from XOR A

; Write register command D with value E
; then disable the chip. BC/E/HL stay.
; Changes AF/D. No data validation.

RTCPUT:
  call RTCCMD
  ld d,e
  call RTCWR
  xor a
  out (RTCPORT),a
  ret

RtcBad:
  ld a,1
  scf
  ret

RtcNoDev:
  ld a,2
  scf
  ret

; DS1302 wire primitives and local clock probe.
RTCPORT EQU $FC

; Probe seconds using command 81h and
; disable the chip. Unsigned byte <60h:
; A=0, Z and carry set. Otherwise A=1,
; NZ, carry clear. This is not full BCD
; validation. BC/E/HL stay. Changes
; AF/D. Callers use Z/NZ.

RTCHAS:
  ld d,$81
  call RTCCMD
  call RTCRD
  xor a
  out (RTCPORT),a
  ld a,d
  cp $60
  sbc a,a        ; below 60h: FFh
  inc a          ; Z present, else A=1
  ret

; Enable the chip, clock low, then fall
; through RTCWR to send command D.
; Chip stays enabled. BC/E/HL stay.
; Changes AF/D.

RTCCMD:
  ld a,$10
  out (RTCPORT),a

; Send D, eight bits LSB first. Data is
; set with clock low before each rising
; edge. Ends enabled, clock high, D=0.
; BC/E/HL stay. Changes AF.

RTCWR:
  push bc
  ld b,8

RTCW1:
  srl d
  ld a,$20
  rra

  out (RTCPORT),a
  or $40         ; clock high
  out (RTCPORT),a
  djnz RTCW1
  pop bc
  ret

; Read eight bits LSB first into D from
; an enabled chip, sampling input bit 0
; after each falling clock edge. Ends
; enabled, clock low. BC/E/HL stay.
; Changes AF.

RTCRD:
  push bc
  ld bc,8*256+RTCPORT
  ld d,0

RTCR1:
  ld a,$70       ; clock high, read,
                 ; enabled
  out (c),a
  and $BF        ; clock low: the chip
                 ; puts out the next bit
  out (c),a
  in a,(c)
  rra
  rr d
  djnz RTCR1
  pop bc
  ret

