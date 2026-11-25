; Two of the tokenizer's helpers. KTAB
; is the table of the first two
; letters that may begin a keyword: a
; bit for each pair, four bytes a first
; letter, filled by BZKINIT and read by
; KWMAY. It lies in the evaluation
; slots, unused until the program runs.

; KTAB's byte and bit for first letter C
; and second B, 0 to 26: HL at the byte,
; A the bit's mask. Four bytes a letter.
; AF, DE and HL change.

KTBIT:
  ld a,b         ; the second
  rrca           ; the second over 8
  rrca
  rrca
  and 3          ; its byte, 0 to 3
  ld l,a         ; kept
  ld a,c         ; the first
  add a,a        ; four for a letter
  add a,a
  add a,l        ; plus the second's
  ld l,a
  ld h,0         ; HL = its offset
  ld de,KTAB     ; the table
  add hl,de      ; the byte
  ld a,b
  and 7          ; the bit
  ld e,a
  ld d,0         ; DE = the bit
  push hl
  ld hl,KTMASK   ; the masks
  add hl,de      ; its mask
  ld a,(hl)      ; A = the mask
  pop hl         ; the byte again
  ret


; Keep the first DATA line's place, as
; its offset from TAILBASE, where the
; tokens load: PEND is its header. So
; READ need not look for it from the
; first line. Only F changes.

TKDFIRST:
  push hl
  push de
  push af
  ld hl,(FIRSTD)
  inc hl         ; FFFFh: none yet?
  ld a,h
  or l
  jr nz,TKDFDONE
  ld hl,(PEND)   ; this line
  ld de,TAILBASE
  or a           ; clear borrow
  sbc hl,de      ; its offset
  ld (FIRSTD),hl

TKDFDONE:
  pop af
  pop de         ; the writer
  pop hl
  ret

; Note the tail needed for keyword A,
; by its bit in TAILBM, one for each
; token from 80h. Only F changes.

TKMATH:
  push hl
  push de
  push bc
  cp $CC         ; ELSE ends CALL's
  call z,TKNOCALL
  cp $D8         ; CALL
  call z,TKISCALL
  ld c,a         ; the token
  sub $80        ; from 80h?
  jr c,TKMDONE
  ld b,a
  rrca           ; over eight
  rrca
  rrca
  and 15         ; its byte
  ld e,a
  ld d,0
  ld hl,TAILBM
  add hl,de      ; HL = the byte
  ld a,b
  and 7          ; its bit
  ld e,a
  push hl
  ld hl,KTMASK
  add hl,de      ; the bit's mask
  ld a,(hl)
  pop hl
  and (hl)       ; set?
  jr z,TKMDONE
  ld a,1         ; the tail needed
  ld (TAILUSED),a

TKMDONE:
  ld a,c         ; the token again
  pop bc
  pop de
  pop hl
  ret

; The tail's keywords, a bit each from
; 80h: PEEK, POKE, OUT, WAIT, INP, FRE,
; POS, ERR, ERL, RESUME, DEF, FN, SWAP,
; HEX$, VARPTR, CALL and REG, and SQR,
; LOG, EXP, COS, SIN, TAN and ATN.

TAILBM:   DB    $00,$00,$C4,$00
          DB    $20,$00,$00,$F7
          DB    $07,$C0,$38,$CB
          DB    $00,$00,$00,$00

; DEFINT, DEFSNG and DEFSTR, at HL after
; DEF, with letters and ranges such as
; A-C: as BAZA has them, later names
; take the kind given their first
; letter, and nothing is kept. Return Z
; with HL at the statement's end, or NZ
; with HL and A kept for any other DEF.
; A bad letter or range is SYNTAX. BC
; changes.

TKDEFTY:
  push hl        ; at the type
  push de        ; the writer
  call TDSPACE   ; spaces go
  push hl        ; before the type
  call KWORD     ; INT?
  pop bc         ; BC = there
  jr c,TDNOINT   ; no keyword
  cp $B5         ; INT?
  jr nz,TDNOINT
  ld c,1         ; an integer
  jr TDLIST

TDNOINT:
  ld h,b         ; back to the type
  ld l,c
  ld a,(hl)      ; its first letter
  or 32          ; folded
  cp 's'         ; SNG or STR?
  jr nz,TDOTHER
  inc hl
  ld a,(hl)      ; its second
  or 32
  ld c,0         ; SNG: f32
  cp 'n'
  jr z,TDS2
  ld c,2         ; STR: a string
  cp 't'
  jr nz,TDOTHER

TDS2:
  inc hl
  ld a,(hl)      ; its third
  or 32
  cp 'g'         ; SNG's G
  jr z,TDS3
  cp 'r'         ; STR's R
  jr nz,TDOTHER

TDS3:
  inc hl         ; past the type

; Each letter or range: DEFTAB's entry
; for each letter is the kind C.

TDLIST:
  call TDSPACE
  call TDLETTER  ; B = the first
  jp c,CVBAD     ; none: SYNTAX
  ld e,b         ; and the last
  call TDSPACE
  ld a,(hl)      ; what follows
  cp '-'         ; a range?
  jr nz,TDSET
  inc hl         ; past the -
  call TDSPACE
  push bc
  call TDLETTER  ; B = its last
  ld a,b
  pop bc
  jp c,CVBAD     ; none: SYNTAX
  ld e,a         ; E = the last
  cp b           ; not below the first?
  jp c,CVBAD     ; SYNTAX

TDSET:
  push hl        ; the source
  ld a,b
  sub 'A'        ; its letter
  ld l,a
  ld h,0
  push de        ; the writer
  ld de,DEFTAB
  add hl,de      ; the first's entry
  pop de

TDSLOOP:
  ld (hl),c      ; its kind
  inc hl         ; the next entry
  ld a,b
  inc b          ; the next letter
  cp e           ; the last done?
  jr nz,TDSLOOP
  pop hl         ; the source
  call TDSPACE
  ld a,(hl)      ; what follows
  cp ','         ; another?
  jr nz,TDEND
  inc hl         ; past the comma
  jr TDLIST

; Only the statement's end may follow.

TDEND:
  cp ':'         ; the statement's end?
  jr z,TDDONE
  cp 32          ; a control: the end
  jp nc,CVBAD

TDDONE:
  pop de         ; the writer
  pop bc         ; drop the start
  xor a          ; Z: done
  ret

TDOTHER:
  pop de         ; the writer
  pop hl         ; at the type again
  ld a,$96       ; DEF
  or a           ; NZ
  ret

; Skip spaces and tabs at HL. Only AF
; and HL change.

TDSPACE:
  ld a,(hl)      ; the byte
  cp 32          ; a space?
  jr z,TDSPC
  cp 9           ; or a tab
  ret nz

TDSPC:
  inc hl         ; past it
  jr TDSPACE

; The letter at HL, folded, into B, with
; HL past it and carry clear, or carry
; set when there is none.

TDLETTER:
  ld a,(hl)      ; the byte
  and $DF        ; folded to upper
  cp 'A'         ; below A?
  ret c          ; not a letter
  cp 'Z'+1       ; past Z?
  ccf            ; carry: not one
  ret c
  ld b,a         ; the letter
  inc hl         ; past it
  ret

; A syntax error found while loading,
; in the line being read: its message
; as BAZA and the runtime give it,
; ?SYNTAX ERROR IN and the line number.
; Never returns.

CVBAD:
  ld hl,MSGSYB   ; the message's text
  ld de,MSGSYN
  ld bc,MSGSYBN
  ldir
  ld hl,(LASTNO)
  call WDEC      ; its digits
  ex de,hl
  ld (hl),13     ; CR LF and $
  inc hl         ; then LF
  ld (hl),10
  inc hl         ; then the end
  ld (hl),'$'
  ld de,MSGSYN   ; the message
  jp FAIL        ; print and end

MSGSYB:   DB    "?SYNTAX ERROR IN "
MSGSYBN   EQU   $-MSGSYB
MSGSYN:   DS    26

; CALL: its name next, then registers
; until the statement ends. Only F
; changes.

TKISCALL:
  push af
  ld a,1
  ld (CALLMD),a  ; registers may come
  ld (CALLNM),a  ; the name first
  pop af
  ret

; The statement's end: no more CALL
; registers. Only F changes.

TKNOCALL:
  push af        ; the token kept
  xor a          ; off
  ld (CALLMD),a
  pop af         ; the token again
  ret

; A colon: the statement ends.

TKCOLON:
  call TKNOCALL
  ld a,':'
  jp TKCOPY      ; written

; A name's kind, from C, 0 or FN's 6:
; 7 for the name after CALL, in its own
; name space. Return it in A. Only AF
; changes.

TKCNAME:
  ld a,(CALLNM)  ; after CALL?
  or a           ; CALL's name?
  ld a,c
  ret z
  xor a
  ld (CALLNM),a  ; just the one
  ld a,7         ; its own kind
  ret

; In a CALL, a register name before =,
; A, B, C, D, E, H, L, BC, DE or HL,
; with no suffix, is written as 09h and
; its number, 0 to 9, instead of as a
; variable. HL is at what follows the
; name, E and D its letters, CVOUT the
; writer. Return Z with it written and
; DE after it, or NZ. AF and BC change.

TKREG:
  ld a,(CALLMD)
  or a           ; in a CALL?
  jr z,TKRNO
  ld a,(FKIND)
  cp 3           ; an array, a call
  jr nc,TKRNO    ; name or FN: no
  ld a,(hl)
  cp '='         ; before =?
  jr nz,TKRNO
  push hl        ; the source
  dec hl         ; before the =

TKRBACK:
  ld a,(hl)      ; a byte before it
  dec hl
  cp 32          ; spaces after it
  jr z,TKRBACK
  cp 9
  jr z,TKRBACK
  pop hl
  and $DF        ; a letter, not $ or %
  sub 'A'
  cp 26
  jr nc,TKRNO
  push hl
  ld hl,TKRTAB   ; the register names
  ld b,10
  ld c,0         ; its number

TKRLOOP:
  ld a,(hl)
  inc hl
  cp e           ; the first letter?
  ld a,(hl)
  inc hl
  jr nz,TKRNEXT
  cp d           ; and the second?
  jr z,TKRHIT

TKRNEXT:
  inc c
  djnz TKRLOOP
  pop hl

TKRNO:
  or 1           ; NZ: not one
  ret

TKRHIT:
  pop hl
  ld de,(CVOUT)
  ld a,9         ; a register
  ld (de),a
  inc de
  ld a,c         ; its number
  ld (de),a
  inc de
  xor a          ; Z: written
  ret

TKRTAB:   DB    "A",0,"B",0,"C",0
          DB    "D",0,"E",0,"H",0
          DB    "L",0,"BC","DE","HL"
CALLMD:   DB    0
CALLNM:   DB    0

KTMASK:   DB    1,2,4,8,16,32,64,128
KTAB      EQU   VSTK
