; The initial numbered-line parser.
; Quoted PRINT text and END become fixed
; native templates. General expressions,
; source normalization and deferred
; historical errors remain
; implementation work; unsupported forms
; are diagnosed.

; Parse numbered lines from the open
; source and feed supported statements
; to EMIT. Return at EOF. This initial
; slice requires ascending unique lines
; and accepts quoted PRINT items and
; END; other forms terminate through
; SLICE. Uses line, number and literal
; state; changes AF, BC, DE and HL. BDOS
; can change other registers.

SCAN:
  call READLINE

; Empty physical lines do not need a
; BASIC line number.

  ld a,(LINELEN)
  or a           ; empty fragment or EOF
  jr nz,NONEMPTY
  ld a,(EOFLAG)  ; EOF stays latched
  or a           ; EOF without more text
  ret nz         ; no text left at EOF
  jr SCAN

; Read the BASIC line number before
; recognizing any statement keyword.

NONEMPTY:
  ld hl,LINEBUF
  call SPACES
  or a           ; blank line ignored
  jp z,SCAN
  ld de,0        ; new BASIC line value

; BASIC line number

  ld (NUMBER),de
  ld c,0         ; at least one digit

; Accumulate decimal with carry checks
; at every multiply and addition.

NUMLOOP:
  ld a,(hl)
  sub '0'        ; decimal BASIC digit
  cp 10          ; keyword begins next
  jr nc,NUMEND
  ld (DIGIT),a   ; digit in checked sum
  push hl

; BASIC line number

  ld hl,(NUMBER)
  ld d,h         ; keep prior line value
  ld e,l
  add hl,hl      ; double partial value
  jp c,CAPACITY  ; line product wrapped
  add hl,hl      ; four times the value
  jp c,CAPACITY  ; line product wrapped
  add hl,de      ; checked times five
  jp c,CAPACITY  ; line sum wrapped
  add hl,hl      ; ten times the value
  jp c,CAPACITY  ; line product wrapped
  ld a,(DIGIT)   ; digit in checked sum
  ld e,a
  ld d,0
  add hl,de      ; add decimal digit
  jp c,CAPACITY  ; line digit overflow
  ld a,h
  cp $FA         ; 64000 is not a line
  jp nc,CAPACITY

; BASIC line number

  ld (NUMBER),hl
  pop hl         ; resume source cursor
  inc hl
  inc c          ; line number present
  jr NUMLOOP

; This slice has no source normalizer.
; Reject repeated or descending line
; numbers.

NUMEND:
  ld a,c
  or a           ; line number required
  jp z,SLICE     ; no digits before text
  push hl

; line 0 may be first

  ld a,(LINSEEN)
  or a           ; prior numbered line?
  jr z,FIRSTLIN  ; line 0 may be first

; BASIC line number

  ld hl,(NUMBER)

; ascending slice order

  ld de,(LASTLINE)
  or a           ; clear compare borrow
  sbc hl,de      ; compare line order
  jp c,SLICE     ; descending source
  ld a,h
  or l
  jp z,SLICE     ; duplicate source line

FIRSTLIN:

; BASIC line number

  ld hl,(NUMBER)

; ascending slice order

  ld (LASTLINE),hl
  ld a,1         ; first line recorded

; Remember that a numbered line exists.

  ld (LINSEEN),a
  pop hl
  call SPACES
  or a
  jp z,SLICE     ; bare line not handled

; Keyword recognition folds only the
; bytes being compared, never literal
; data.

STATEMEN:
  call SPACES
  or a
  jp z,SCAN
  cp '?'         ; PRINT abbreviation
  jr z,QUESTION
  call UPPER
  cp 'P'         ; the PRINT candidate
  jr nz,TRYEND
  ld de,KWPRINT
  call MATCH
  jp c,SLICE     ; unsupported keyword
  jr PRINT

QUESTION:
  inc hl
  jr PRINT       ; same literal parser

TRYEND:
  ld de,KWEND
  call MATCH     ; END is the other form
  jp c,SLICE
  call SPACES
  or a
  jr z,GENSTOP
  cp ':'         ; boundary after END
  jp nz,SLICE

; END transfers directly to runtime
; exit; later emitted code is
; unreachable.

GENSTOP:
  ld a,$C3       ; absolute runtime exit
  call EMIT
  ld de,RT_EXIT  ; shared termination
  call WORDOUT
  jr NEXTSTMT

; Compile a PRINT list with HL after its
; keyword or question mark. Literal text
; stays byte-exact; a semicolon
; suppresses the final newline, and a
; colon ends the list. Continues through
; NEXTSTMT rather than returning. Uses
; LITPTR and LITLEN; changes AF, BC, DE
; and HL.

PRINT:
  call SPACES
  cp ';'         ; separator may trail
  jr z,SEMICOL
  or a
  jr z,NEWLINE
  cp ':'         ; end of this PRINT
  jr z,NEWLINE
  cp 34          ; quoted items only
  jp nz,SLICE
  inc hl

; root in source line

  ld (LITPTR),hl
  ld b,0

; A closing quote or the line terminator
; ends this literal.

STRSCAN:
  ld a,(hl)
  or a           ; line ends open quote
  jr z,STREND
  cp 34          ; closing quote
  jr z,CLOSESTR
  inc hl
  inc b
  jr STRSCAN

CLOSESTR:
  inc hl         ; past closing quote

STREND:
  ld a,b         ; literal bytes only
  ld (LITLEN),a  ; number of text bytes
  push hl        ; keep scan position
  call GENLIT
  pop hl
  call SPACES
  cp ';'         ; no final newline yet
  jr z,SEMICOL
  cp 34          ; adjacent literal item
  jr z,PRINT
  or a
  jr z,NEWLINE
  cp ':'         ; PRINT ends at colon
  jp nz,SLICE

; The generated newline uses the same
; counted literal template as user text.

NEWLINE:
  push hl        ; keep line boundary
  ld hl,CRLF

; This literal is static, so no source
; line lifetime is needed.

  ld (LITPTR),hl
  ld a,2         ; CR LF literal length
  ld (LITLEN),a  ; number of text bytes
  call GENLIT
  pop hl
  jr NEXTSTMT

SEMICOL:
  inc hl         ; consume the separator
  call SPACES
  or a           ; omit final newline
  jr z,NEXTSTMT
  cp ':'
  jr nz,PRINT

NEXTSTMT:
  call SPACES
  or a           ; next physical line
  jp z,SCAN
  cp ':'         ; next statement only
  jp nz,SLICE
  inc hl         ; skip the colon
  jp STATEMEN

; Advance HL past spaces and tabs in the
; source line. Return the first other
; byte in A and leave HL on it. Only AF
; and HL change; no flags result is
; promised.

SPACES:
  ld a,(hl)
  cp 32          ; ordinary source space
  jr z,SPACEINC
  cp 9           ; source tab, not data
  ret nz

SPACEINC:
  inc hl
  jr SPACES      ; keep first other byte

; Compare the keyword at DE with source
; at HL, folding source case only. Carry
; clear means matched, with HL after the
; word; carry set leaves HL unchanged.
; Changes AF, BC and DE. The keyword is
; zero-ended; source literal text is not
; altered.

MATCH:
  push hl        ; rollback on mismatch

MATCHCHR:
  ld a,(de)
  or a           ; zero ends keyword
  jr z,MATCHYES
  ld c,a         ; expected keyword byte
  ld a,(hl)
  call UPPER     ; fold comparison only
  cp c
  jr nz,MATCHNO  ; mismatch uses no text
  inc hl
  inc de
  jr MATCHCHR

; The saved original pointer is
; discarded: the advanced HL is the
; result.

MATCHYES:
  pop bc         ; discard saved cursor
  or a           ; matched, carry clear
  ret

MATCHNO:
  pop hl         ; rollback source
  scf            ; mismatch, carry set
  ret
