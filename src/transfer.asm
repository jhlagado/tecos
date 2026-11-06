; Native transfer lowering. Every GOTO
; uses a fixed nine-byte template so
; unresolved forward addresses cannot
; change sizing. Missing targets become
; terminal errors only when executed.

; Lower GOTO with HL after its token.
; Resolve a historical decimal target
; and emit a fixed-width transfer.
; Missing targets fail when executed.
; NUMBER supplies the fault line. Main
; registers change; continue at SCAN.

TRYGOTO:
  ld a,1         ; bind optional helper
  ld (MODGO),a
  jr GOTARGET

; Lower GO with HL after its token.
; The next nonspace byte must be TO.
; Otherwise emit deferred SYNTAX. Uses
; the same helper and clobbers as GOTO.

TRYGO:
  ld a,1         ; bind optional helper
  ld (MODGO),a
  call SPACES
  cp $A4         ; historical TO token
  jr nz,GOSYNTAX
  inc hl         ; consume TO token

GOTARGET:

; approved ASCII profile

  call SPACES
  cp '0'         ; decimal target begins
  jr c,GOZERO    ; missing first digit
  cp '9'+1
  jr nc,GOZERO   ; not a target digit

; spaces may join digits

  call EDLINE
  jr c,GOSYNTAX  ; overflow is deferred
  jr GOLOOK      ; key, not expression

GOZERO:
  ld de,0        ; no digits means line0

GOLOOK:

; absent returns HL zero

  call LLOOKUP

; absolute target or zero

  ex de,hl
  jr GOEMIT

GOSYNTAX:

; deferred target syntax

  ld de,$FFFF

GOEMIT:
  push de        ; survive line encoding

; LD HL,BASIC fault line

  ld a,$21
  call EMIT
  ld de,(NUMBER)
  call WORDOUT   ; fixed width word
  ld a,$11       ; LD DE,native target
  call EMIT
  pop de
  call WORDOUT   ; fixed width word
  ld a,$C3       ; tail JP to helper
  call EMIT
  ld de,GOTOADDR
  call WORDOUT   ; fixed width word
  jp SCAN        ; discard the line tail

