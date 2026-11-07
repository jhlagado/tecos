; Native BASIC transfers. GOTO drops its
; physical line tail. GOSUB saves a
; native continuation after a checked
; seven-byte frame push; RETURN uses a
; helper then jumps to its result.

; Lower GOTO with HL after its token.
; Resolve its decimal target, emitting
; runtime faults only when executed.
; Main registers change; resume SCAN.

TRYGOTO:
  xor a          ; no continuation frame
  ld (GSFLAG),a  ; GOTO/GOSUB mode
  jr XFER

; Lower GOSUB with HL after its token.
; Push before resolving runtime faults,
; preserving historical OOM precedence.
; Emit same-line continuation after its
; first unquoted colon. Main registers
; change; no compiler recursion occurs.

TRYGSUB:
  ld a,1         ; select frame helpers
  ld (GSFLAG),a  ; GOTO/GOSUB mode

; select frame helpers

  ld (MODCTRL),a

XFER:
  ld a,1         ; faults use transfer
  ld (MODGO),a   ; select error helper
  push hl        ; original source tail
  call GETDEST   ; absolute target in DE
  jr GENXFER

; Lower GO with HL after its token.
; Require the historical TO token next,
; or defer SYNTAX. Main registers
; change; original tail is discarded.

TRYGO:
  xor a          ; no continuation frame
  ld (GSFLAG),a  ; GOTO/GOSUB mode
  ld a,1
  ld (MODGO),a   ; select error helper
  push hl        ; balance common path
  call SPACES
  cp $A4         ; historical TO token
  jr nz,BADGO
  inc hl         ; consume TO token
  call GETDEST
  jr GENXFER

BADGO:
  ld de,$FFFF    ; deferred SYNTAX
  jr GENXFER

; Resolve decimal prefix at HL through
; line table; return native target DE.
; Zero means undefined, FFFFh syntax.
; Missing first digits select line0.
; Source suffix is opaque/tokenized.
; Main registers change; no allocation.

GETDEST:
  call SPACES
  cp '0'         ; first decimal digit
  jr c,DESTZERO
  cp '9'+1
  jr nc,DESTZERO
  call EDLINE    ; space/TAB join digits
  jr c,DESTBAD
  jr DESTLOOK

DESTZERO:
  ld de,0        ; missing digits:line0

DESTLOOK:
  call LLOOKUP   ; absent returns zero
  ex de,hl       ; native address result
  ret

DESTBAD:
  ld de,$FFFF    ; target syntax fault
  ret

; The saved source pointer is below all
; temporary compiler helper frames. The
; GOSUB body ends at its continuation,
; after the source context stamp.

GENXFER:

; keep resolved target

  ld (GODEST),de
  ld a,(GSFLAG)  ; transfer form
  or a           ; GOTO skips frame push
  jr z,XFERJUMP
  ld hl,(POS)    ; first body byte
  ld de,18       ; fixed GOSUB width
  add hl,de
  ex de,hl       ; native continuation
  ld a,$21       ; LD HL,continuation
  call EMIT
  call WORDOUT
  ld a,$11       ; LD DE,BASIC line
  call EMIT
  ld de,(NUMBER)
  call WORDOUT
  ld a,$CD       ; CALL frame push
  call EMIT
  ld de,CT_PUSH
  call WORDOUT

XFERJUMP:
  ld a,$21       ; LD HL,fault line
  call EMIT
  ld de,(NUMBER)
  call WORDOUT
  ld a,$11       ; LD DE,native target
  call EMIT
  ld de,(GODEST)
  call WORDOUT
  ld a,$C3       ; tail JP, no CPU frame
  call EMIT
  ld de,GOTOADDR
  call WORDOUT
  pop hl         ; original source tail
  ld a,(GSFLAG)  ; transfer form
  or a           ; GOTO discards tail
  jp z,SCAN
  call TAILCOL   ; RETURN resumes here
  jp NEXTSTMT

; Lower RETURN with HL after its token.
; Require statement end before checking
; the control stack, preserving SYNTAX
; precedence. Valid RETURN calls helper,
; then jumps to the returned HL. Main
; registers change; unreachable trailing
; statements still receive fixed layout.

TRYRET:
  ld a,1         ; checked control arena

; select frame helpers

  ld (MODCTRL),a
  ld (MODGO),a   ; select error helper
  call SPACES
  or a           ; physical line end
  jr z,RETGOOD
  cp ':'         ; next stmt boundary
  jr z,RETGOOD
  xor a          ; syntax before stack
  ld (GSFLAG),a  ; GOTO/GOSUB mode
  push hl        ; common transfer path
  ld de,$FFFF
  jr GENXFER

RETGOOD:
  ld a,$CD       ; CALL RETURN helper
  call EMIT
  ld de,CT_RET
  call WORDOUT
  ld a,$E9       ; JP continuation
  call EMIT
  jp NEXTSTMT

; Scan HL to first unquoted colon or
; zero. Historical GOSUB saves its text
; cursor before target parsing; RETURN
; scans that tail quote-aware, ignoring
; REM's token meaning. Raw REM bytes
; remain raw, never keyword-rematched.
; Changes AF/B/HL; no writes or IO.

TAILCOL:
  ld b,0         ; outside quoted region

TAILBYTE:
  ld a,(hl)
  or a           ; physical line end
  ret z
  cp 34          ; quote boundary
  jr z,TAILQUOT
  cp ':'
  jr nz,TAILNEXT
  bit 0,b        ; colon active outside
  ret z

TAILNEXT:
  inc hl         ; next tail byte
  jr TAILBYTE

TAILQUOT:
  ld a,b
  xor 1          ; enter/leave quotation
  ld b,a
  jr TAILNEXT

; Emit a deferred SYNTAX fault at the
; active source context. Enter by JP,
; with HL at malformed statement text.
; Preserve emitted prefix effects. The
; fatal tail drops this physical line.
; No compiler helper frame may be live.
; Main registers change; no allocation.

DEFSYNT:
  ld a,1         ; shared error helper
  ld (MODGO),a   ; select error module
  xor a          ; no GOSUB frame
  ld (GSFLAG),a
  push hl        ; common transfer path
  ld de,$FFFF    ; deferred SYNTAX code
  jp GENXFER     ; fatal tail drops line
