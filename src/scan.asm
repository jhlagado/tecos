; The initial numbered-line parser.
; PRINT, END and transfers become fixed
; native templates. General expressions,
; general lowering and deferred
; historical errors remain
; implementation work; unsupported forms
; are diagnosed.

; Parse numbered lines from the open
; source and feed supported statements
; to EMIT. Return at EOF. This initial
; slice reads canonical sorted lines
; and accepts PRINT, END, REM and GOTO;
; other forms terminate through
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
  call EDLINE    ; shared header parser
  jp c,SLICE
  cp 2           ; blank has no effect
  jp z,SCAN
  or a           ; deletions removed
  jp z,CHANGED

; editor numeric key

  ld (NUMBER),de
  ld bc,0        ; IDs restart per line
  ld (STMTID),bc
  push hl        ; keep first body byte

; line 0 may be first
; prior line exists?

  ld a,(LINSEEN)
  or a           ; prior numbered line?
  jr z,FIRSTLIN  ; line 0 may be first

; BASIC line number
; canonical line key

  ld hl,(NUMBER)

; ascending slice order

  ld de,(LASTLINE)
  or a           ; clear compare borrow
  sbc hl,de      ; compare line order
  jp c,SLICE     ; descending source
  ld a,h
  or l           ; equal line is invalid
  jp z,SLICE     ; duplicate source line

FIRSTLIN:

; BASIC line number
; canonical line key

  ld hl,(NUMBER)

; ascending slice order

  ld (LASTLINE),hl
  ld a,1         ; first line recorded

; Remember that a numbered line exists.

  ld (LINSEEN),a
  pop hl
  push hl        ; line table uses HL
  call LNOTE
  pop hl
  call CRUNCH    ; transient token body
  call SPACES
  or a
  jp z,SLICE     ; bare line not handled

; Dispatch historical token bytes. Raw
; REM/DATA/string bytes are never
; reconsidered as statement keywords.

STATEMEN:
  call SPACES
  or a           ; physical line end
  jp z,SCAN
  cp $8F         ; REM has no effects
  jp z,SCAN
  call GENCTX    ; record BASIC location
  inc hl         ; consume token once
  cp $89         ; GOTO
  jp z,TRYGOTO
  cp $8D         ; GOSUB
  jp z,TRYGSUB
  cp $8E         ; RETURN
  jp z,TRYRET
  cp $CB         ; separated GO TO
  jp z,TRYGO
  cp $99         ; PRINT, including ?
  jr z,PRINT
  cp $80         ; END
  jp nz,SLICE
  call SPACES
  or a           ; END at line end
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
  cp ':'         ; colon ends PRINT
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

