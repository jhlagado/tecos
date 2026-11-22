; The display at every stop and the
; breakpoint table's lookup.

;@ROUTINE
; Show the stop on the LCD. First note
; a breakpoint the program stored over
; on the message row.
;
; Where the program stands.

showStop:
  ld hl,(owAt)   ; A breakpoint stored
                 ; over?
  ld a,h         ; Its address is 0100h
                 ; or more,
  or a           ; so its high byte is
                 ; not 0.
  jr z,.kept     ; None.
  call say       ; Say where.

; The program's byte stays.

  DB "Overwritten ",0
  call hex4      ; The address.

; Show the stop on the LCD.

.kept:
  jp lcdStop

;@ROUTINE IN HL OUT HL,CARRY
; Find the breakpoint slot holding HL
; (zero finds a free one). HL is the
; slot; carry if there is none.
;
; A slot.

bpFind:
  ex de,hl       ; DE the value.
  ld hl,bpTab    ; The table.
  ld b,NBP       ; All slots.

; One slot.

.one:
  ld a,(hl)      ; Low byte.
  cp e           ; Same?
  inc hl         ; High byte.
  jr nz,.next    ; No.
  ld a,(hl)      ; High byte.
  cp d           ; Same?
  jr nz,.next    ; No.
  dec hl         ; The slot.
  or a           ; Found.
  ret            ; Return.

; The next.

.next:
  inc hl         ; Past it.
  djnz .one      ; All.
  scf            ; None.
  ret            ; Return.