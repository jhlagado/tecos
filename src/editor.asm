; Reading a line number: the one at the
; head of each source line, and the
; target of GOTO, GOSUB and the like.
; Statements are left to the scan.

; Read the line number in the
; zero-ended text at HL, at most 255
; bytes, which may already be crunched.
; Spaces and tabs before it and among
; its digits are skipped, as the
; reference's CHRGET does. Return carry
; clear with DE the number, 0 to 63999,
; and HL at the next byte after spaces:
; A=1 when text follows, A=0 when none
; does. Blank text returns A=2, carry
; clear. No digit, or a number above
; 63999, returns A=2 with carry set,
; and DE and HL undefined. The text is
; not changed. AF, BC, DE and HL change.

EDLINE:
  ld de,0        ; the number so far
  ld c,0         ; no digit yet

EDLEAD:
  ld a,(hl)
  cp 32          ; a leading space
  jr z,EDSKIP
  cp 9           ; or tab
  jr nz,EDFIRST

EDSKIP:
  inc hl
  jr EDLEAD

EDFIRST:
  or a           ; blank text?
  jr z,EDEMPTY

EDNUM:
  ld a,(hl)
  cp 32          ; a space among the
  jr z,EDNSPACE  ; digits
  cp 9           ; or a tab
  jr z,EDNSPACE
  sub '0'
  cp 10          ; not a digit: the
  jr nc,EDEND    ; number ends
  ld b,a         ; the digit's value
  ld c,1         ; a digit was seen
  push hl
  ld h,d
  ld l,e         ; the number so far
  add hl,hl      ; times two
  jr c,EDOVER
  add hl,hl      ; times four
  jr c,EDOVER
  add hl,de      ; times five
  jr c,EDOVER
  add hl,hl      ; times ten
  jr c,EDOVER
  ld e,b
  ld d,0
  add hl,de      ; plus the digit
  jr c,EDOVER
  ld a,h
  cp $FA         ; 64000 is FA00h, so
  jr nc,EDOVER   ; at most 63999
  ex de,hl       ; DE = the number
  pop hl

EDNSPACE:
  inc hl         ; the next byte
  jr EDNUM

EDEND:
  ld a,c
  or a           ; no digit at all?
  jr z,EDBAD

; EDNUM has already passed every space
; and tab, so the test here never finds
; one.

EDBODY:
  ld a,(hl)
  cp 32          ; a space
  jr z,EDBINC
  or a           ; nothing follows?
  ret z          ; A=0, carry clear
  ld a,1         ; text follows
  or a           ; carry clear
  ret

EDBINC:
  inc hl
  jr EDBODY

; A number above 63999: drop the
; cursor EDNUM saved, then refuse it as
; EDBAD does, A=2 with carry set.

EDOVER:
  pop hl         ; the saved cursor

EDBAD:
  ld a,2         ; not a line number
  scf
  ret

; Blank text: return A=2 with carry
; clear, DE zero and HL at the zero
; byte. It names no line.

EDEMPTY:
  ld a,2         ; blank
  or a           ; carry clear
  ret
