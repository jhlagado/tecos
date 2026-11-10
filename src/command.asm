; The command line and the output's
; name. BAZA takes one argument, the
; source's name, as [d:]name[.typ].
; These routines only build FCB names
; and open no file. Anything else on
; the line, a wildcard, or a name or
; type that is too long, is USAGE.

; Parse the command tail at 0080h into
; SRCFCB: an optional drive A: to P:, a
; base name of one to eight bytes and an
; optional type of one to three, folded
; to upper case. With no type, BAS is
; filled in and EXPLICIT stays zero, so
; OPENSRC may still try BAZ. Only spaces
; may surround the name. Anything else
; is USAGE. Main registers change.

CMDLINE:
  ld hl,SRCFCB
  ld b,36        ; the whole FCB
  xor a

ZEROFCB:
  ld (hl),a      ; zero the FCB
  inc hl
  djnz ZEROFCB   ; no stale FCB state
  ld hl,SRCFCB+1
  ld b,11        ; 8 base + 3 type bytes
  ld a,32        ; blank padding

SPACEFCB:
  ld (hl),a      ; blank the name
  inc hl
  djnz SPACEFCB
  ld a,($80)     ; the tail's length
  or a           ; no argument at all?
  jp z,USAGE
  ld b,a         ; tail bytes left
  ld hl,$81      ; the first of them

CMDLEAD:
  ld a,(hl)
  cp 32          ; a leading space?
  jr nz,CMDDRIVE
  inc hl
  djnz CMDLEAD
  jp USAGE       ; only spaces

; A drive is a letter and a colon, so
; it needs two bytes left.

CMDDRIVE:
  ld a,b
  cp 2
  jr c,CMDNAME
  inc hl         ; look at the byte
  ld a,(hl)      ; after this one
  dec hl
  cp ':'         ; a drive prefix?
  jr nz,CMDNAME
  ld a,(hl)
  call UPPER
  sub 'A'-1      ; CP/M drives are 1..16
  cp 1
  jp c,USAGE
  cp 17          ; past drive P
  jp nc,USAGE
  ld (SRCFCB),a
  inc hl         ; past the letter
  inc hl         ; and the colon
  dec b
  dec b
  jp z,USAGE     ; no name after it

; The base name is required and is at
; most eight bytes. C counts them.

CMDNAME:
  ld de,SRCFCB+1
  ld c,0

CMDCHAR:
  ld a,b
  or a           ; the tail's end?
  jr z,CMDEND
  ld a,(hl)
  cp 32          ; the name's end
  jr z,CMDREST
  cp '.'         ; the type follows
  jr z,CMDEXT
  ld a,c
  cp 8           ; a ninth byte is
  jp nc,USAGE    ; refused, not cut
  ld a,(hl)
  call UPPER     ; CP/M names fold case
  call FILECHAR  ; no wildcard names
  ld (de),a      ; into the base name
  inc de
  inc hl
  inc c          ; its length
  dec b          ; tail bytes left
  jr CMDCHAR

; An explicit type rules out the BAZ
; fallback, even when that file is
; absent.

CMDEXT:
  ld a,c
  or a           ; no base before it?
  jp z,USAGE
  ld a,1         ; the type is given
  ld (EXPLICIT),a
  ld de,SRCFCB+9
  ld c,0         ; type bytes so far
  inc hl         ; past the dot
  dec b

EXTCHAR:
  ld a,b
  or a           ; the tail's end?
  jr z,EXTEND
  ld a,(hl)
  cp 32          ; the type's end
  jr z,EXTREST
  ld a,c
  cp 3           ; a fourth byte is
  jp nc,USAGE    ; refused, not cut
  ld a,(hl)      ; the type byte
  call UPPER     ; folded
  call FILECHAR  ; and checked
  ld (de),a      ; into the type
  inc de
  inc hl
  inc c          ; its length
  dec b          ; tail bytes left
  jr EXTCHAR

EXTREST:
  ld a,c
  or a           ; a dot and no type?
  jp z,USAGE
  jr RESTLOOP

EXTEND:
  ld a,c
  or a           ; a dot and no type?
  jp z,USAGE
  ret

CMDREST:
  ld a,c
  or a           ; no base name?
  jp z,USAGE

; Only spaces may follow the name.

RESTLOOP:
  ld a,(hl)
  cp 32
  jp nz,USAGE    ; a second argument
  inc hl
  djnz RESTLOOP

; With no type, BAS is tried first.

CMDEND:
  ld a,c
  or a           ; no base name?
  jp z,USAGE
  ld a,(EXPLICIT)
  or a           ; a type was given?
  ret nz         ; then keep it
  ld hl,BASTYPE
  ld de,SRCFCB+9
  ld bc,3        ; the type BAS
  ldir
  ret

; Accept a folded name or type byte in
; A: a letter, a digit, an underscore, a
; hyphen or a dollar. Any other byte,
; such as a wildcard, is USAGE. Returns
; A unchanged. Only the flags change.

FILECHAR:
  cp '0'         ; below the digits
  jr c,FILEPUNC
  cp '9'+1
  ret c          ; a digit
  cp 'A'         ; between digits and
  jp c,USAGE     ; letters
  cp 'Z'+1
  ret c          ; a letter

FILEPUNC:
  cp '_'         ; underscore
  ret z
  cp '-'         ; hyphen
  ret z
  cp '$'         ; dollar
  ret z
  jp USAGE       ; wildcards too

%include "UPPER.ASM"

; Build FINFCB, the final COM's FCB:
; SRCFCB's drive and base name with the
; type COM. Only the name is copied, not
; SRCFCB's extent state. Main registers
; change.

FINALNAM:
  ld hl,SRCFCB
  ld de,FINFCB
  ld bc,12       ; drive and 8.3 name
  ldir
  ld hl,COMTYPE
  ld de,FINFCB+9
  ld bc,3        ; then the type COM
  ldir
  ret
