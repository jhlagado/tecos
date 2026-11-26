; Reading a variable's name. A name is
; a letter, then any letters and
; digits, of which only the first two
; characters count, as in the
; reference, then an optional $ or %.
; Spaces and tabs inside it are
; skipped. The key is the two
; characters folded to upper case. This
; file only reads the name: binding it
; to a cell, and telling an array from a
; scalar, belong to the callers. Keyword
; tokens are not name characters, so a
; name ends at one.

; Read the name at HL, after any spaces,
; in a zero-ended line. Return carry
; clear, with E its first character and
; D its second or zero, A its kind (0
; f32, 1 integer, 2 string) and HL at
; the next byte after spaces. With no $
; or %, the kind is DEFTAB's for its
; first letter, as defInt and the like
; set it. A first byte that is not a
; letter gives A=3 and carry set, with
; HL left at it. The source is not
; changed. AF, DE and HL change.

nameKey:
  call nameChr   ; the first character
  cp 'A'         ; names start with a
  jr c,nameBad   ; letter
  cp 'Z'+1
  jr nc,nameBad
  ld e,a         ; the first key byte
  ld d,0         ; no second yet
  inc hl
  call nameChr
  call isNChar   ; a second character?
  jr nc,nmSuffix
  ld d,a         ; the second key byte

nameEat:
  inc hl         ; the rest of the name
  call nameChr   ; is read but does not
  call isNChar   ; count
  jr c,nameEat

nmSuffix:
  cp '$'         ; a string
  jr z,nmString
  cp '%'         ; an integer
  jr z,nmInt

; No suffix: the default for the first
; letter, from DEFTAB.

  push hl
  push de
  ld d,0         ; DE = the letter
  ld hl,DEFTAB-65
  add hl,de      ; its entry
  ld a,(hl)      ; its kind
  pop de
  pop hl
  or a           ; carry clear
  ret

nmString:
  inc hl         ; past the $
  call spaces
  ld a,2         ; a string
  or a           ; carry clear
  ret

nmInt:
  inc hl         ; past the %
  call spaces
  jp retNz1      ; A 1, NZ, NC

nameBad:
  ld a,3         ; not a name
  scf
  ret

; Return in A the byte at HL after any
; spaces and tabs, folded to upper case,
; with HL at it. The source is not
; changed. Only AF and HL change.

nameChr:
  call spaces    ; HL at the next byte
  jp UPPER       ; folded in A only

; Set carry when A is an upper case
; letter or a digit, which can continue
; a name, and clear it otherwise. A
; keyword token is not one. Only the
; flags change.

isNChar:
  cp '0'
  jr c,nmNotDig
  cp '9'+1
  ret c          ; a digit

nmNotDig:
  cp 'A'
  jr c,nmNotChr
  cp 'Z'+1       ; carry for A to Z
  ret

nmNotChr:
  or a           ; neither: carry clear
  ret
