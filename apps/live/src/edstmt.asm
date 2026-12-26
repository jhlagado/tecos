; Z if the name at AsDefN is hex digits
; alone, so would read as a number.

; "EQU", in " EQU ".

EquWord   EQU   EquTxt+1

; Errors: A the number, back to asLine's
; caller with carry.

synErr:
  ld a,1
  jr asErr

rngErr:
  ld a,2

asErr:
  ld sp,(AsSp)
  scf
  ret

; HL past the text at HL, ended by bit
; 7; NZ. Keeps all else.

strSkip:
  bit 7,(hl)
  inc hl
  jr z,strSkip
  ret

; Z if the B characters at HL are hex
; digits. Keeps BC and HL.

hexAll:
  push bc
  push hl

.each:
  ld a,(hl)
  call hexVal
  jr c,.no
  inc hl
  djnz .each
  xor a
  jr .out

.no:
  or 1

.out:
  pop hl
  pop bc
  ret

; B digits at HL to value IX's number.

hexRun:
  ld c,16
  jr digRun

binRun:
  ld c,2
  jr digRun

decRun:
  ld c,10

digRun:
  ex de,hl
  ld hl,0

.next:
  ld a,(de)
  call hexVal
  jp c,synErr    ; Not a digit, or not
  cp c           ; one in this base.
  jp nc,synErr
  push de
  call mulAdd
  pop de
  inc de
  djnz .next
  ld (ix+3),l
  ld (ix+4),h
  ret

; HL = HL times C, plus A. An overflow
; marks value IX too big. Keeps BC.

mulAdd:
  push bc
  push af
  ex de,hl       ; DE times C, a bit at
  ld hl,0        ; a time from the top.
  ld b,8

.bit:
  add hl,hl
  call c,setBig
  rl c
  jr nc,.next
  add hl,de
  call c,setBig

.next:
  djnz .bit
  pop af
  pop bc
  add a,l
  ld l,a
  ret nc
  inc h
  ret nz

setBig:
  ld (ix+2),1
  ret

; Digit A's value; carry if not one.

hexVal:
  sub '0'
  ret c
  cp 10
  ccf
  ret nc
  sub 'A'-'0'
  ret c
  cp 6
  ccf
  ret c
  add a,10
  ret

; Value IX to the number 0.

vZero:
  push af
  push bc
  push hl
  push ix
  pop hl
  ld b,5
  call zeroB
  pop hl
  pop bc
  pop af
  ret

; NC if A may be in a name, or (nmStart)
; begin one.

nmChar:
  cp '0'
  ret c
  cp '9'+1
  ccf
  ret nc

nmStart:
  cp '_'
  ret z
  cp 'A'
  ret c
  cp 'Z'+1
  ccf
  ret
