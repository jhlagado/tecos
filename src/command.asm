; The command line and the output's
; name. BAZA takes one argument, the
; source's name, as [d:]name[.typ].
; These routines only build FCB names
; and open no file. Anything else on
; the line, a wildcard, or a name or
; type that is too long, is usage.

; Parse the command tail at 0080h into
; SRCFCB: an optional drive A: to P:, a
; base name of one to eight bytes and an
; optional type of one to three, folded
; to upper case. With no type, BAS is
; filled in. Only spaces may surround
; the name. Anything else is usage.
; Main registers change.

cmdLine:
  ld hl,SRCFCB
  ld b,36        ; the whole FCB
  xor a

zeroFcb:
  ld (hl),a      ; zero the FCB
  inc hl
  djnz zeroFcb   ; no stale FCB state
  ld hl,SRCFCB+1
  ld b,11        ; 8 base + 3 type bytes
  ld a,32        ; blank padding

spaceFcb:
  ld (hl),a      ; blank the name
  inc hl
  djnz spaceFcb
  ld a,($80)     ; the tail's length
  or a           ; no argument at all?
  jp z,usage
  ld b,a         ; tail bytes left
  ld hl,$81      ; the first of them

cmdLead:
  ld a,(hl)
  cp 32          ; a leading space?
  jr nz,cmdDrive
  inc hl
  djnz cmdLead
  jp usage       ; only spaces

; A drive is a letter and a colon, so
; it needs two bytes left.

cmdDrive:
  ld a,b
  cp 2
  jr c,cmdName
  inc hl         ; look at the byte
  ld a,(hl)      ; after this one
  dec hl
  cp ':'         ; a drive prefix?
  jr nz,cmdName
  ld a,(hl)
  call upper
  sub 'A'-1      ; CP/M drives are 1..16
  cp 1
  jp c,usage
  cp 17          ; past drive P
  jp nc,usage
  ld (SRCFCB),a
  inc hl         ; past the letter
  inc hl         ; and the colon
  dec b
  dec b
  jp z,usage     ; no name after it

; The base name is required and is at
; most eight bytes. C counts them.

cmdName:
  ld de,SRCFCB+1
  ld c,0

cmdChar:
  ld a,b
  or a           ; the tail's end?
  jr z,cmdEnd
  ld a,(hl)
  cp 32          ; the name's end
  jr z,cmdRest
  cp '.'         ; the type follows
  jr z,cmdExt
  ld a,c
  cp 8           ; a ninth byte is
  jp nc,usage    ; refused, not cut
  ld a,(hl)
  call upper     ; CP/M names fold case
  call fileChar  ; no wildcard names
  ld (de),a      ; into the base name
  inc de
  inc hl
  inc c          ; its length
  dec b          ; tail bytes left
  jr cmdChar

; A type given is taken as it is.

cmdExt:
  ld a,c
  or a           ; no base before it?
  jp z,usage
  ld a,1         ; the type is given
  ld (EXPLICIT),a
  ld de,SRCFCB+9
  ld c,0         ; type bytes so far
  inc hl         ; past the dot
  dec b

extChar:
  ld a,b
  or a           ; the tail's end?
  jr z,extend
  ld a,(hl)
  cp 32          ; the type's end
  jr z,extRest
  ld a,c
  cp 3           ; a fourth byte is
  jp nc,usage    ; refused, not cut
  ld a,(hl)      ; the type byte
  call upper     ; folded
  call fileChar  ; and checked
  ld (de),a      ; into the type
  inc de
  inc hl
  inc c          ; its length
  dec b          ; tail bytes left
  jr extChar

extRest:
  ld a,c
  or a           ; a dot and no type?
  jp z,usage
  jr restLoop

extend:
  ld a,c
  or a           ; a dot and no type?
  jp z,usage
  ret

cmdRest:
  ld a,c
  or a           ; no base name?
  jp z,usage

; Only spaces may follow the name.

restLoop:
  ld a,(hl)
  cp 32
  jp nz,usage    ; a second argument
  inc hl
  djnz restLoop

; With no type, BAS is tried first.

cmdEnd:
  ld a,c
  or a           ; no base name?
  jp z,usage
  ld a,(EXPLICIT)
  or a           ; a type was given?
  ret nz         ; then keep it
  ld hl,BasType
  ld de,SRCFCB+9
  jp copy3       ; copy three bytes

; Accept a folded name or type byte in
; A: a letter, a digit, an underscore, a
; hyphen or a dollar. Any other byte,
; such as a wildcard, is usage. Returns
; A unchanged. Only the flags change.

fileChar:
  cp '0'         ; below the digits
  jr c,filePunc
  cp '9'+1
  ret c          ; a digit
  cp 'A'         ; between digits and
  jp c,usage     ; letters
  cp 'Z'+1
  ret c          ; a letter

filePunc:
  cp '_'         ; underscore
  ret z
  cp '-'         ; hyphen
  ret z
  cp '$'         ; dollar
  ret z
  jp usage       ; wildcards too

%include "UPPER.ASM"

; Build FINFCB, the final COM's FCB:
; SRCFCB's drive and base name with the
; type COM. Only the name is copied, not
; SRCFCB's extent state. Main registers
; change.

finalNam:
  ld hl,SRCFCB
  ld de,FINFCB
  ld bc,12       ; drive and 8.3 name
  ldir
  ld hl,ComType
  ld de,FINFCB+9
  jp copy3       ; copy three bytes
