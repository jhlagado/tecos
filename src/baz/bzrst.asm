; Point RST 1 to 5 at the calls made
; most while the program runs, as BAZA
; points them at a compiled program's:
; RST 1 EXPR, RST 2 NUMTOP, RST 3
; VARCELL, RST 4 DROPSLOT and RST 5 the
; jump to STMTEND. The runtime gives
; them back at every exit and around
; each BDOS call, as for a compiled
; program. The tokenizer and TED's file
; work use none of them. Main registers
; change.

RSTSET:
  ld hl,RSTTAB   ; the routines
  ld de,8        ; RST 1
  ld b,5         ; five of them

RSLOOP:
  ld a,$C3       ; JP
  ld (de),a      ; then its address
  inc de
  ld a,(hl)      ; its address
  ld (de),a
  inc hl         ; its low byte
  inc de
  ld a,(hl)
  ld (de),a      ; and high
  inc hl
  ld a,e
  add a,6        ; the next vector
  ld e,a
  djnz RSLOOP
  ret

; RST 5's routine: the jump to STMTEND,
; the return the RST pushed dropped.

RSTEND:
  pop af         ; not returned to
  jp STMTEND

RSTTAB:   DW    EXPR,NUMTOP,VARCELL
          DW    DROPSLOT,RSTEND

; Each statement's routine, for tokens
; 80h to A3h, NOTIMPL for those BAZ
; does not run.

STMTTAB:  DW    XEND,XFOR,XNEXT,XDATA
          DW    NOTIMPL,XINPUT,XDIM
          DW    XREAD,XLETV,XGOTO
          DW    NOTIMPL,XIFINT,XREST
          DW    XGOSUB,XRETURN,NOTIMPL
          DW    XEND,XON,XWAIT,NOTIMPL
          DW    NOTIMPL,NOTIMPL,XDEF
          DW    XPOKE,NOTIMPL,XPRINT
          DW    NOTIMPL,NOTIMPL,NOTIMPL
          DW    NOTIMPL,NOTIMPL,NOTIMPL
          DW    NOTIMPL,XGET,NOTIMPL
          DW    NOTIMPL

; CLS: ESC [2J ESC [H, as BAZA's code
; prints, then column 0.

XCLS:
  push hl
  ld hl,CLSSEQ   ; the sequence
  ld b,CLSLEN
  call RT_PRINT
  xor a          ; column 0
  ld (RT_COL),a
  pop hl
  rst $28

; RANDOMIZE n seeds RND from n made
; negative, as BAZA's code does it, and
; RANDOMIZE alone is RANDOM.

XRANDZ:
  ld a,(hl)
  or a           ; the line's end?
  jr z,XRAND
  cp ':'         ; the statement's?
  jr z,XRAND
  cp $CC         ; ELSE?
  jr z,XRAND
  rst $08        ; DE = the seed
  rst $10        ; a number
  push hl
  ex de,hl       ; HL = it
  push hl
  inc hl
  inc hl
  inc hl         ; sign and exponent
  set 7,(hl)     ; made negative
  pop hl
  ld a,1         ; RND
  call RN_FN     ; seeded
  pop hl
  rst $20
  rst $28

; RANDOM: the R register mixed into the
; top byte of RND's state.

XRAND:
  ld a,r         ; a varying byte
  push hl
  ld hl,RT_CTX+27
  xor (hl)       ; mixed in
  ld (hl),a
  pop hl
  rst $28

CLSSEQ:   DB    27,"[2J",27,"[H"
CLSLEN    EQU   $-CLSSEQ

; END and STOP, with nothing after them,
; else SYNTAX, as BAZA has it.

XEND:
  call ATEND     ; the statement's end?
  jp nz,SYNERR
  jp RT_EXIT     ; status 0

; Z when HL is at the statement's end:
; the line's, a colon or ELSE. Only AF
; changes.

ATEND:
  ld a,(hl)
  or a           ; the line's end?
  ret z
  cp ':'         ; a colon?
  ret z
  cp $CC         ; ELSE?
  ret

; Step HL past the token there, with its
; operands. Only AF and HL change.

TOKSKIP:
  ld a,(hl)
  inc hl         ; past the token
  cp $81         ; FOR and GOSUB keep
  jr z,TSBODY    ; nine bytes after
  cp $8D
  jr z,TSBODY
  cp $96         ; DEF keeps 18
  jr z,TSDEF
  cp 9           ; a register, one
  jr z,TSONE     ; byte after it
  cp BZVAR       ; a name: its slot
  ret c
  cp BZINT       ; 01h to 07h
  jr c,TSONE
  jr z,TSTWO     ; a whole number
  cp BZLADDR     ; a line's address
  jr z,TSTWO
  cp BZSTR       ; 0Ah to 0Ch: a
  ret c          ; length and bytes
  cp BZNUM+1
  ret nc         ; any other byte
  push de
  ld e,(hl)      ; the length
  ld d,0
  inc hl
  add hl,de      ; past the bytes
  pop de
  ret

TSBODY:
  push de
  ld de,9        ; past the nine
  add hl,de
  pop de
  ret

TSDEF:
  push de
  ld de,18       ; past the eighteen
  add hl,de
  pop de
  ret

TSTWO:
  inc hl         ; two bytes

TSONE:
  inc hl         ; one byte
  ret

; A line number above 32767, kept as
; text after 0Ch and its length: its
; line found each time, as it is not
; written over. Return HL at its header.
; No such line, or text that is not
; digits, is UNDEF'D STATEMENT. AF, BC
; and DE change.

LRTEXT:
  inc hl
  ld b,(hl)      ; its length
  ld de,0        ; the number

LRTLOOP:
  inc hl
  ld a,(hl)
  sub '0'        ; a digit?
  cp 10
  jp nc,UNDEFERR
  push hl
  ld h,d
  ld l,e         ; HL = the number
  add hl,hl      ; times 2
  add hl,hl      ; times 4
  add hl,de      ; times 5
  add hl,hl      ; times 10
  ld e,a
  ld d,0
  add hl,de      ; plus the digit
  ex de,hl       ; DE = the number
  pop hl
  djnz LRTLOOP
  call FINDLINE  ; HL = its header
  jp c,UNDEFERR
  ret
