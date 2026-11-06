; The one-filename command line, ASCII
; name folding and final output name.
; These routines prepare independent FCB
; names; none performs file I/O.

; Parse one filename at 0080h into
; SRCFCB, including an optional drive
; and explicit type. With no type,
; choose BAS first. Returns the resolved
; initial name; invalid input terminates
; through USAGE. Changes AF, BC, DE and
; HL. Flags are not a result. No file is
; opened here.

CMDLINE:
  ld hl,SRCFCB   ; owned command storage
  ld b,36        ; complete CP/M FCB
  xor a

ZEROFCB:
  ld (hl),a
  inc hl
  djnz ZEROFCB   ; no stale FCB state
  ld hl,SRCFCB+1
  ld b,11        ; 8 base + 3 type bytes
  ld a,32        ; blank name padding

SPACEFCB:
  ld (hl),a
  inc hl
  djnz SPACEFCB  ; blank unused columns
  ld a,($80)     ; length at 0080h
  or a           ; no argument bytes
  jp z,USAGE
  ld b,a         ; remaining tail bytes
  ld hl,$81      ; first argument byte

CMDLEAD:
  ld a,(hl)
  cp 32          ; skip leading spaces
  jr nz,CMDDRIVE
  inc hl         ; seek first argument
  djnz CMDLEAD   ; tail remains bounded
  jp USAGE

CMDDRIVE:
  ld a,b         ; need a 2-byte prefix
  cp 2           ; drive needs a colon
  jr c,CMDNAME
  inc hl         ; test optional drive
  ld a,(hl)
  dec hl         ; retain current name
  cp ':'         ; optional drive prefix
  jr nz,CMDNAME
  ld a,(hl)
  call UPPER
  sub 'A'-1      ; CP/M drives are 1..16
  cp 1
  jp c,USAGE
  cp 17          ; past drive P
  jp nc,USAGE
  ld (SRCFCB),a
  inc hl         ; after drive letter
  inc hl         ; after drive colon
  dec b          ; drive byte consumed
  dec b          ; colon byte consumed
  jp z,USAGE     ; no name after drive

; The base name is required and is at
; most eight bytes.

CMDNAME:
  ld de,SRCFCB+1
  ld c,0         ; base bytes accepted

CMDCHAR:
  ld a,b         ; any argument left
  or a           ; end of command tail
  jr z,CMDEND
  ld a,(hl)      ; next unquoted byte
  cp 32          ; argument ends here
  jr z,CMDREST
  cp '.'         ; type starts here
  jr z,CMDEXT
  ld a,c
  cp 8           ; base has eight slots
  jp nc,USAGE    ; do not truncate name
  ld a,(hl)      ; next unquoted byte
  call UPPER     ; CP/M names fold case
  call FILECHAR  ; no wildcard names
  ld (de),a      ; accepted base byte
  inc de
  inc hl
  inc c          ; accepted base length
  dec b
  jr CMDCHAR

; An explicit type disables BAS/BAZ
; fallback, even when that file is
; absent.

CMDEXT:
  ld a,c         ; base cannot be empty
  or a           ; base before type
  jp z,USAGE
  ld a,1         ; disable fallback

; disable type fallback

  ld (EXPLICIT),a
  ld de,SRCFCB+9
  ld c,0         ; type bytes accepted
  inc hl
  dec b

EXTCHAR:
  ld a,b         ; any argument left
  or a           ; explicit type ends
  jr z,EXTEND
  ld a,(hl)      ; next type character
  cp 32
  jr z,EXTREST
  ld a,c         ; bound type to 3
  cp 3           ; three type slots
  jp nc,USAGE    ; do not truncate type
  ld a,(hl)      ; next type character
  call UPPER     ; explicit type folds
  call FILECHAR  ; validate type byte
  ld (de),a      ; accepted type byte
  inc de
  inc hl
  inc c
  dec b          ; tail remains bounded
  jr EXTCHAR

EXTREST:
  ld a,c         ; type cannot be empty
  or a           ; empty explicit type
  jp z,USAGE
  jr RESTLOOP

EXTEND:
  ld a,c
  or a           ; explicit type needed
  jp z,USAGE
  ret            ; keep explicit type

CMDREST:
  ld a,c         ; require a base name
  or a           ; base name required
  jp z,USAGE

RESTLOOP:
  ld a,(hl)      ; whitespace after name
  cp 32
  jp nz,USAGE    ; no second argument
  inc hl
  djnz RESTLOOP  ; only trailing spaces

; No explicit type: BAS is the first
; lookup, not a replacement for a read
; error.

CMDEND:
  ld a,c
  or a           ; a name was consumed
  jp z,USAGE

; disable type fallback

  ld a,(EXPLICIT)
  or a           ; explicit type given?
  ret nz         ; keep user's extension
  ld hl,BASTYPE
  ld de,SRCFCB+9
  ld bc,3        ; default BAS type
  ldir
  ret

; Validate folded filename byte A. Admit
; letters, digits, underscore, hyphen
; and dollar; reject other bytes through
; USAGE. Returns A unchanged. Only flags
; change; the caller's name pointer and
; length survive.

FILECHAR:
  cp '0'         ; digits or folded text
  jr c,FILEPUNC
  cp '9'+1
  ret c
  cp 'A'         ; folded ASCII letters
  jp c,USAGE
  cp 'Z'+1
  ret c

FILEPUNC:
  cp '_'         ; permitted name marks
  ret z
  cp '-'         ; hyphen in filename
  ret z
  cp '$'         ; dollar in filename
  ret z
  jp USAGE       ; wildcards are invalid

; Fold ASCII lowercase in A for names
; and keywords. Other bytes stay
; unchanged. Only AF changes. String
; literal bytes never pass through this
; entry.

UPPER:
  cp 'a'
  ret c
  cp 'z'+1
  ret nc
  sub 32         ; ASCII case only
  ret

; Build FINFCB from SRCFCB's drive and
; base name, with type COM. No
; arguments; returns the independent
; probe name. Changes AF, BC, DE and HL.
; Extent state is not copied or shared
; with the source.

FINALNAM:
  ld hl,SRCFCB
  ld de,FINFCB
  ld bc,12       ; drive and 8.3 name
  ldir           ; copy drive and name
  ld hl,COMTYPE
  ld de,FINFCB+9
  ld bc,3        ; COM type only
  ldir           ; replace only type
  ret
