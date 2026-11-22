;@ROUTINE
; Format the instruction at lsAt through
; putc, or one DB byte when no
; instruction fits before lsLim. The
; LCD Code view sends putc into a row.
;
; One instruction.

stCode:
  ld hl,(lsAt)   ; Decode
  ld ix,decRec   ; into the record.
  call TDECODE   ; Its length in A,
                 ; carry if none.
  jr c,stDb1     ; None.
  ld e,a         ; The length.
  ld d,0         ; As a word.
  ld hl,(lsLim)  ; Within the room?
  or a           ; Compare:
  sbc hl,de      ; carry when not.
  jr c,stDb1     ; It runs past.

; The mnemonic.

  ld a,(decRec+1)
  ld hl,mnTab    ; Its name.
  call tabStr    ; Printed; B its
                 ; length.

; Operands?

  ld a,(decRec+4)
  or a           ; Test.
  jr z,.done     ; None.
  ld a,5         ; Pad to four, then a
                 ; space.
  sub b          ; Spaces.
  jr z,.one      ; At least
  jr nc,.pad     ; one:

; one for a long name.

.one:
  ld a,1         ; One.

; Spaces.

.pad:
  ld b,a         ; Their count.
  call spN       ; Printed.

; The first operand.

  ld ix,decRec+5
  ld c,0         ; Operand 0.

; One operand.

.op:
  ld a,c         ; The first?
  or a           ; Test.
  ld a,','       ; A comma
  call nz,putc   ; between.
  push bc        ; Keep the count.
  call opPrint   ; Printed.
  pop bc         ; The count.
  ld de,4        ; The next operand.
  add ix,de      ; There.
  inc c          ; Its number.

; All?

  ld a,(decRec+4)
  cp c           ; Test.
  jr nz,.op      ; No.

; Past it.

.done:
  ld a,(decRec)  ; The length.
  jr stPast      ; On.

;@ROUTINE
; DB of the one byte at lsAt.
;
; One byte.

stDb1:
  call sayDB     ; DB, padded.
  ld hl,(lsAt)   ; The byte.
  ld a,(hl)      ; It.
  call hexA      ; As $xx.
  ld a,1         ; One byte.
  jr stPast

;@ROUTINE
; Print DB and its padding.
;
; DB.

sayDB:
  call say       ; DB,
  DB "DB   ",0   ; padded.
  ret            ; Return.

;@ROUTINE IN A
; Move lsAt past A bytes.
;
; On.

stPast:
  ld hl,(lsAt)   ; The address.
  call addA      ; Plus A.
  ld (lsAt),hl   ; Kept.
  ret            ; Return.

;@ROUTINE IN A
; Print A as $xx.
;
; A byte in hex.

hexA:
  push af        ; Keep it.
  ld a,'$'       ; The prefix.
  call putc      ; Printed.
  pop af         ; The byte.
  jp hex2        ; Printed.